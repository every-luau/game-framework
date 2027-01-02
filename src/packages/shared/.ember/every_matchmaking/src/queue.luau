--!strict

const HttpService = game:GetService("HttpService")

const Future = require("../packages/roblox/Future")
const Global = require("../packages/roblox/Global")

const boards = require("./board")
const clock = require("./clock")
const matcher = require("./matcher")
const tickets = require("./ticket")

type Future<T...> = Future.Future<T...>

export type QueueInfo = { players: number, wait: number }

export type MatchQueue = {
	join: (self: MatchQueue, players: Player | { Player }, rating: (number | { number })?, region: string?) -> tickets.QueueTicket,
	get_info: (self: MatchQueue) -> Future<QueueInfo>,
	get_name: (self: MatchQueue) -> string,
}

export type Config = {
	name: string,
	settings: matcher.Settings,
	portal: any,
	data: ((match: tickets.MatchInfo) -> any)?,
	setup: ((match: tickets.MatchInfo) -> any)?,
	mock: boolean?,
}

type Self = {
	_config: Config,
	_board: boards.Board,
}

const ROUND = 3

const WAIT_WEIGHT = 0.2

const MatchQueue = {}
MatchQueue.__index = MatchQueue

--[=[
	@class MatchQueue

	a queue that players of every server wait in, from [Matchmaking.new]
]=]

const function make_match(self: Self, group: matcher.Group, entries: { [string]: boards.Entry }, now: number): (boards.Match, { string }, number)
	const ids, teams = {}, {}
	const region = group[1][1].region
	local sum, count = 0, 0
	local same_region = true

	for index, team in group do
		teams[index] = {}
		for _, ticket in team do
			table.insert(ids, ticket.id)
			sum += ticket.rating * ticket.size
			count += ticket.size
			same_region = same_region and ticket.region == region

			for _, user in entries[ticket.id].users do
				table.insert(teams[index], user)
			end
		end
	end

	const match: boards.Match = {
		id = HttpService:GenerateGUID(false),
		queue = self._config.name,
		teams = teams,
		rating = sum / count,
		created = now,
		size = self._config.settings.size,
		region = if same_region then region else nil,
		data = nil,
	}

	return match, ids, count
end

const function set_up(self: Self, match: boards.Match): boolean
	const setup = self._config.setup
	if not setup then
		return true
	end

	const ok, data = pcall(setup, tickets.info_of(match))
	if not ok then
		warn(`[Matchmaking] set_setup of the queue {self._config.name} failed, its match waits: {data}`)
		return false
	end

	match.data = data
	return true
end

const function run_round(self: Self): { number }
	const now = clock.now()
	const free = boards.list(self._board)

	const entries: { [string]: boards.Entry } = {}
	const list: { matcher.Ticket } = {}
	local players = 0

	for _, item in free do
		entries[item.id] = item.entry
		players += #item.entry.users
		table.insert(list, {
			id = item.id,
			joined = item.entry.joined,
			rating = item.entry.rating,
			size = #item.entry.users,
			region = item.entry.region,
		})
	end

	const waits: { number } = {}
	const making = {}

	const function take(ids: { string }, count: number, try: () -> boolean)
		table.insert(making, Future.new(function(pass: () -> ())
			if try() then
				players -= count
				for _, id in ids do
					table.insert(waits, now - entries[id].joined)
				end
			end

			pass()
		end))
	end

	const openings = if #list > 0 then boards.list_openings(self._board) else {}
	for _, seat in matcher.backfill(list, openings :: any, self._config.settings, now) do
		const id = seat.ticket.id
		table.remove(list, table.find(list, seat.ticket))

		take({ id }, seat.ticket.size, function(): boolean
			return boards.seat(self._board, id, entries[id].users, seat.match, seat.team)
		end)
	end

	for _, group in matcher.find(list, self._config.settings, now) do
		const match, ids, count = make_match(self, group, entries, now)

		take(ids, count, function(): boolean
			return set_up(self, match) and boards.take(self._board, ids, match)
		end)
	end

	for _, one in making :: { any } do
		one:await()
	end

	const before = boards.read_stats(self._board)
	local wait = if before then before.wait else 0

	for _, waited in waits do
		wait = if wait == 0 then waited else wait + (waited - wait) * WAIT_WEIGHT
	end

	boards.write_stats(self._board, { players = players, wait = wait })
	return waits
end

--[=[
	@within MatchQueue
	@method join
	@param players Player | { Player } -- a party stays in the same team
	@param rating number | { number }? -- 0 by default. a list has one for each player of the party
	@param region string? -- where they play best, like `"EU"`
	@return QueueTicket
	@error "join needs a Player or a list of them"
	@error "join needs a rating"
	@error "join needs a region"
	@error "is already in a queue"
	@error "a team takes" -- the party is bigger than a team

	puts a player or a party in the queue, and returns their [QueueTicket]. they
	are sent to the server of their match as soon as there is one. it ends on
	its own if one of them leaves

	with a list of ratings, a party searches halfway between their average and
	the best of them, since a strong player carries the others. a game with a
	rule of its own gives one number instead. when every match is fine, leave it
	out

	players of the same region go together first. see [Builder:set_region_wait]
	for when nobody else is there

	```lua
	local ticket = ranked:join({ player, friend }, { 1250, 900 }, "EU")
	```
]=]
function MatchQueue.join(self: Self, players: Player | { Player }, rating: (number | { number })?, region: string?): any
	const list: { Player } = if typeof(players) == "Instance"
		then { players :: Player }
		elseif type(players) == "table" then table.clone(players :: any)
		else {}
	if #list == 0 then
		error(`[Matchmaking] join needs a Player or a list of them, got {typeof(players)}`, 2)
	end

	for index, player in list :: { any } do
		if typeof(player) ~= "Instance" or not (player :: any):IsA("Player") then
			error(`[Matchmaking] join needs a Player or a list of them, got {typeof(player)}`, 2)
		elseif tickets.find(player) then
			error(`[Matchmaking] {player.Name} is already in a queue`, 2)
		elseif table.find(list, player) ~= index then
			error(`[Matchmaking] {player.Name} is twice in the party`, 2)
		end
	end

	const size = self._config.settings.size
	if #list > size then
		error(`[Matchmaking] a team takes {size} players, the party has {#list}`, 2)
	elseif region ~= nil and (type(region) ~= "string" or region == "") then
		error(`[Matchmaking] join needs a region that is a string, got {tostring(region)}`, 2)
	end

	const ratings: { number } = if type(rating) == "table" then rating else { (rating or 0) :: number }
	if type(rating) == "table" and #ratings ~= #list then
		error(`[Matchmaking] join needs a rating for each player, got {#ratings} for {#list}`, 2)
	end

	for _, one in ratings :: { any } do
		if type(one) ~= "number" or one ~= one or math.abs(one) == math.huge then
			error(`[Matchmaking] join needs a rating that is a number, got {tostring(one)}`, 2)
		end
	end

	const portal = self._config.portal
	local send = nil

	if portal then
		send = function(match: tickets.MatchInfo, sent: { Player }): (boolean, string?)
			const data = if self._config.data then self._config.data(match) else nil
			const result = portal:reserve(match.id):send(sent, data):await()
			const failure = result.failed[1]

			return failure == nil, if failure then failure.message else nil
		end
	end

	return tickets.new(self._board, HttpService:GenerateGUID(false), list, matcher.party_rating(ratings), region, send)
end

--[=[
	@within MatchQueue
	@method get_info
	@return Future<QueueInfo>
	@yields

	returns a `Future` of how many players wait in every server, and how many
	seconds the last ones waited on average, to show next to the button. it is
	a few seconds old
]=]
function MatchQueue.get_info(self: Self): Future<QueueInfo>
	return Future.new(function(pass: (QueueInfo) -> ())
		const stats = boards.read_stats(self._board)
		pass(table.freeze({
			players = if stats then stats.players else 0,
			wait = if stats then stats.wait else 0,
		}) :: any)
	end) :: any
end

--[=[
	@within MatchQueue
	@method get_name
	@return string

	returns the name it was built with
]=]
function MatchQueue.get_name(self: Self): string
	return self._config.name
end

function MatchQueue.__tostring(self: Self): string
	return `MatchQueue({self._config.name})`
end

const queue = {}

function queue.new(config: Config, service: () -> any): Self
	const self: Self = setmetatable({ _config = config, _board = boards.new(service, config.name) }, MatchQueue) :: any

	local role = Global.new(`Matchmaking {config.name}`)

	if config.mock ~= nil then
		role = role:set_mock(config.mock)
	end

	role:build():lead(function(void: any)
		local leading = true
		void:add(function()
			leading = false
		end)

		local quiet = false
		while leading do
			const ok, why = pcall(run_round, self)
			if not ok and not quiet then
				warn(`[Matchmaking] the queue {config.name} cannot be reached, still trying: {why}`)
			end

			quiet = not ok
			task.wait(ROUND)
		end
	end)

	return self
end

queue.run_round = run_round

return queue
