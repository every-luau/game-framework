--!strict

const Players = game:GetService("Players")

const Future = require("../packages/roblox/Future")
const Retryer = require("../packages/roblox/Retryer")
const Signal = require("../packages/roblox/Signal")

const boards = require("./board")
const clock = require("./clock")

type Future<T...> = Future.Future<T...>
type Signal<T...> = Signal.Signal<T...>

export type Status = "SEARCHING" | "MATCHED" | "SENT" | "CANCELLED" | "FAILED"

const Status = table.freeze({
	Searching = "SEARCHING" :: "SEARCHING",
	Matched = "MATCHED" :: "MATCHED",
	Sent = "SENT" :: "SENT",
	Cancelled = "CANCELLED" :: "CANCELLED",
	Failed = "FAILED" :: "FAILED",
})

export type MatchInfo = {
	id: string,
	queue: string,
	teams: { { number } },
	rating: number,
	created: number,
	size: number?,
	region: string?,
	data: any,
}

export type QueueTicket = {
	matched: Signal<MatchInfo>,
	changed: Signal<Status, string?>,
	get_status: (self: QueueTicket) -> (Status, string?),
	get_players: (self: QueueTicket) -> { Player },
	get_match: (self: QueueTicket) -> MatchInfo?,
	get_wait: (self: QueueTicket) -> number,
	get_rating: (self: QueueTicket) -> number,
	cancel: (self: QueueTicket) -> Future<boolean>,
}

export type Self = {
	matched: Signal<MatchInfo>,
	changed: Signal<Status, string?>,
	_board: boards.Board,
	_id: string,
	_players: { Player },
	_users: { number },
	_rating: number,
	_region: string?,
	_joined: number,
	_ended: number?,
	_status: Status,
	_why: string?,
	_match: MatchInfo?,
	_send: ((match: MatchInfo, players: { Player }) -> (boolean, string?))?,
}

const LOOK = 3
const RENEW = 15

const ATTEMPTS = 4

const tickets: { [Player]: Self } = {}

const QueueTicket = {}
QueueTicket.__index = QueueTicket

--[=[
	@class QueueTicket

	a player or a party that waits for a match, from [MatchQueue:join]

	```lua
	local ticket = ranked:join(player, rating)

	ticket.changed:connect(function(status, why)
		show_status(player, status, why) -- MATCHED, SENT...
	end)
	```
]=]

--[=[
	@within QueueTicket
	@prop matched Signal<Match>
	@readonly

	fires once with the [Match] that took the ticket
]=]

--[=[
	@within QueueTicket
	@prop changed Signal<Status, string?>
	@readonly

	fires with each new status, and why for `Cancelled` and `Failed`
]=]

const ticket = {
	Status = Status,
}

function ticket.info_of(match: boards.Match): MatchInfo
	return table.freeze({
		id = match.id,
		queue = match.queue,
		teams = match.teams,
		rating = match.rating,
		created = match.created,
		size = match.size,
		region = match.region,
		data = match.data,
	}) :: any
end

const function set_status(self: Self, status: Status, why: string?)
	self._status = status
	self._why = why

	if status ~= Status.Searching and not self._ended then
		self._ended = clock.now()
	end

	if status ~= Status.Searching and (status ~= Status.Matched or not self._send) then
		for _, player in self._players do
			if tickets[player] == self then
				tickets[player] = nil
			end
		end
	end

	self.changed:fire(status, why)
end

const function try(callback: () -> ())
	task.spawn(function()
		const ok, why: any = Retryer.exp(0, 2, ATTEMPTS, function(): any
			callback()
			return nil
		end)

		if not ok then
			warn(`[Matchmaking] a ticket could not be taken off the queue, it will expire: {why}`)
		end
	end)
end

const function entry_of(self: Self): boards.Entry
	return {
		server = game.JobId,
		joined = self._joined,
		seen = self._joined,
		rating = self._rating,
		region = self._region,
		users = self._users,
	}
end

const function found(self: Self, match: MatchInfo)
	self._match = match
	set_status(self, Status.Matched)
	self.matched:fire(match :: any)

	try(function()
		boards.remove(self._board, self._id)
	end)

	if not self._send then
		return
	end

	const ok, sent, why = pcall(self._send :: any, match, self._players)
	if ok and sent then
		set_status(self, Status.Sent)
	else
		set_status(self, Status.Failed, if ok then why else tostring(sent))
	end
end

const function search(self: Self)
	local renewed = -math.huge
	local quiet = false

	while self._status == Status.Searching do
		const ok, result = pcall(function(): MatchInfo?
			const now = clock.now()
			local entry: boards.Entry? = nil

			if now - renewed >= RENEW then
				entry = boards.renew(self._board, self._id, entry_of(self))
				renewed = now
			else
				entry = boards.read(self._board, self._id)

				if not entry then
					renewed = -math.huge
				end
			end

			const match = if entry and entry.match then boards.read_match(self._board, entry.match) else nil
			return if match and boards.has(match, self._users[1]) then ticket.info_of(match) else nil
		end)

		if self._status ~= Status.Searching then
			try(function()
				boards.remove(self._board, self._id)
			end)

			return
		elseif ok and result then
			found(self, result :: any)
			return
		elseif not ok and not quiet then
			warn(`[Matchmaking] the queue {self._board.name} cannot be reached, still trying: {result}`)
		end

		quiet = not ok
		task.wait(LOOK)
	end
end

--[=[
	@within QueueTicket
	@method get_status
	@return (Status, string?)

	returns its [Status], and why for `Cancelled` and `Failed`
]=]
function QueueTicket.get_status(self: Self): (Status, string?)
	return self._status, self._why
end

--[=[
	@within QueueTicket
	@method get_players
	@return { Player }

	returns the players who wait with it
]=]
function QueueTicket.get_players(self: Self): { Player }
	return table.clone(self._players)
end

--[=[
	@within QueueTicket
	@method get_match
	@return Match?

	returns the [Match] that took it, or nil while it waits
]=]
function QueueTicket.get_match(self: Self): MatchInfo?
	return self._match
end

--[=[
	@within QueueTicket
	@method get_wait
	@return number

	returns how many seconds it has waited, or waited in all once it is over
]=]
function QueueTicket.get_wait(self: Self): number
	return math.max((self._ended or clock.now()) - self._joined, 0)
end

--[=[
	@within QueueTicket
	@method get_rating
	@return number

	returns the rating it searches with
]=]
function QueueTicket.get_rating(self: Self): number
	return self._rating
end

const function cancel(self: Self, why: string): Future<boolean>
	if self._status ~= Status.Searching then
		return Future.resolve(false) :: any
	end

	return Future.new(function(pass: (boolean) -> (), fail: (any) -> ())
		const ok, result = Retryer.exp(0, 2, ATTEMPTS, boards.cancel, self._board, self._id)

		if self._status ~= Status.Searching then
			pass(self._status == Status.Cancelled)
		elseif not ok then
			fail(`[Matchmaking] could not cancel: {result}`)
		elseif result then
			set_status(self, Status.Cancelled, why)
			try(function()
				boards.remove(self._board, self._id)
			end)

			pass(true)
		else
			pass(false)
		end
	end) :: any
end

--[=[
	@within QueueTicket
	@method cancel
	@return Future<boolean>
	@yields

	stops waiting, and returns a `Future` of whether it was in time. it is false
	when a match is taking the ticket: the status says what comes next

	```lua
	if not ticket:cancel():await() then
		notify(player, "too late, the match is starting")
	end
	```
]=]
function QueueTicket.cancel(self: Self): Future<boolean>
	return cancel(self, "cancelled")
end

function QueueTicket.__tostring(self: Self): string
	return `QueueTicket({self._board.name}, {self._status})`
end

function ticket.find(player: Player): Self?
	return tickets[player]
end

function ticket.new(
	board: boards.Board,
	id: string,
	players: { Player },
	rating: number,
	region: string?,
	send: ((match: MatchInfo, players: { Player }) -> (boolean, string?))?
): Self
	const users = {}
	for index, player in players do
		users[index] = player.UserId
	end

	const self: Self = setmetatable({
		matched = Signal.new(),
		changed = Signal.new(),
		_board = board,
		_id = id,
		_players = players,
		_users = users,
		_rating = rating,
		_region = region,
		_joined = clock.now(),
		_status = Status.Searching,
		_send = send,
	}, QueueTicket) :: any

	for _, player in players do
		tickets[player] = self
	end

	task.defer(search, self)
	return self
end

Players.PlayerRemoving:Connect(function(player: Player)
	const self = tickets[player]
	if self then
		tickets[player] = nil
		cancel(self, `{player.Name} left`):catch(function(): any
			if self._status == Status.Searching then
				set_status(self, Status.Cancelled, `{player.Name} left`)
			end

			return true
		end)
	end
end)

return ticket
