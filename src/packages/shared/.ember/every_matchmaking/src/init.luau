--!strict
--[=[
	@class Matchmaking

	Matchmaking puts players of every server in a queue, makes fair teams by rating, and sends each match to a server of its own

	a player or a party joins a queue from any server. one server of the game
	makes the matches for all of them: the ones who waited the longest go first,
	with the closest ratings, in a range that widens as they wait. a party is
	never split, and teams are evened out by rating

	```lua
	local Matchmaking = require(path.to.Matchmaking)

	local ranked = Matchmaking.new("Ranked")
		:set_teams(2, 4) -- 4 against 4
		:set_range(100, 5, 600) -- 100 points apart at first, 5 more per second
		:set_portal(Portal.new(ARENA_PLACE):build())
		:build()

	local ticket = ranked:join(player, rating)
	ticket.changed:connect(function(status)
		show_status(player, status)
	end)
	```

	in the place of the arena, each server reads its match

	```lua
	local match = Matchmaking.get_match():await()
	if match then
		for team, user_ids in match.teams do
			print(team, user_ids)
		end
	end
	```

	:::info
	it runs on the server only, and uses MemoryStore. in Studio without access
	to it, the queue is kept in memory, so a match of one team of one player can
	be tried alone
	:::
]=]

const Players = game:GetService("Players")
const RunService = game:GetService("RunService")

const Future = require("./packages/roblox/Future")
const Person = require("./packages/roblox/Person")
const Retryer = require("./packages/roblox/Retryer")
const Signal = require("./packages/roblox/Signal")

const boards = require("@self/board")
const queues = require("@self/queue")
const service = require("@self/service")
const tickets = require("@self/ticket")

export type Future<T...> = Future.Future<T...>
export type Person = Person.Person
export type Signal<T...> = Signal.Signal<T...>

export type MatchQueue = queues.MatchQueue
export type QueueTicket = tickets.QueueTicket

--[=[
	@within Matchmaking
	@interface Status
	.Searching "SEARCHING" -- it waits for a match
	.Matched "MATCHED" -- a match took it, and its players are on their way. it stays at that when the queue has no portal
	.Sent "SENT" -- they left for the server of the match
	.Cancelled "CANCELLED" -- it was cancelled, or a player of the party left
	.Failed "FAILED" -- someone could not be sent

	where a ticket is, in `Matchmaking.Status`, from [QueueTicket:get_status] and
	[QueueTicket.changed]

	```lua
	ticket.changed:connect(function(status, why)
		if status == Matchmaking.Status.Failed then
			notify(player, why)
		end
	end)
	```
]=]
export type Status = tickets.Status

--[=[
	@within Matchmaking
	@interface Match
	.id string -- also the id of the reserved server it is played in
	.queue string -- the name of the queue it comes from
	.teams { { number } } -- the UserIds of each team
	.rating number -- the average of its players
	.created number -- seconds since 1970
	.size number? -- how many players each team can have
	.region string? -- when they all have the same
	.data any -- what [Builder:set_setup] returned

	players put together by a queue. MemoryStore keeps it for 6 hours
]=]
export type Match = tickets.MatchInfo

--[=[
	@within Matchmaking
	@interface QueueInfo
	.players number -- who waits now, in every server
	.wait number -- seconds the last matches took to find, on average

	what a queue shows before a player joins
]=]
export type QueueInfo = queues.QueueInfo

export type Builder = {
	set_teams: (self: Builder, count: number, size: number) -> Builder,
	set_range: (self: Builder, start: number, growth: number, most: number?) -> Builder,
	set_minimum: (self: Builder, players: number, seconds: number) -> Builder,
	set_portal: (self: Builder, portal: any) -> Builder,
	set_region_wait: (self: Builder, seconds: number) -> Builder,
	set_setup: (self: Builder, callback: (match: Match) -> any) -> Builder,
	set_data: (self: Builder, callback: (match: Match) -> any) -> Builder,
	set_mock: (self: Builder, mock: boolean) -> Builder,
	build: (self: Builder) -> MatchQueue,
}

type Fields = {
	_name: string,
	_teams: number?,
	_size: number,
	_range: number,
	_growth: number,
	_most: number,
	_minimum: number?,
	_patience: number,
	_region_patience: number?,
	_setup: ((match: Match) -> any)?,
	_portal: any,
	_data: ((match: Match) -> any)?,
	_mock: boolean?,
}

const LONGEST_NAME = 50

const built: { [string]: MatchQueue } = {}

const BuilderClass = {}
BuilderClass.__index = BuilderClass

const function check_whole(value: any, least: number, said: string)
	if type(value) ~= "number" or value % 1 ~= 0 or value < least then
		error(`[Matchmaking] {said} needs a whole number from {least}, got {tostring(value)}`, 3)
	end
end

const function check_positive(value: any, said: string)
	if type(value) ~= "number" or not (value >= 0) then
		error(`[Matchmaking] {said} needs a number from 0, got {tostring(value)}`, 3)
	end
end

--[=[
	@within MatchQueue
	@interface Builder

	the settings of a queue, from [Matchmaking.new], made into a [MatchQueue]
	with [Builder:build]
]=]

--[=[
	@within MatchQueue
	@category Builder
	@method set_teams
	@param count number
	@param size number -- the players of each team
	@return Builder
	@error "set_teams needs a whole number"

	sets the teams of a match: `(2, 4)` is 4 against 4, `(12, 1)` is 12 players
	on their own, and `(1, 4)` is a group of 4 who play together. every queue
	needs it
]=]
function BuilderClass.set_teams(self: Fields, count: number, size: number): any
	check_whole(count, 1, "set_teams")
	check_whole(size, 1, "set_teams")

	self._teams = count
	self._size = size

	return self
end

--[=[
	@within MatchQueue
	@category Builder
	@method set_range
	@param start number -- how far apart two ratings can be at first
	@param growth number -- added for each second of waiting
	@param most number? -- never further than this, no limit by default
	@return Builder
	@error "set_range needs a number from 0"

	sets how close ratings must be. two players fit when the gap between them is
	under the average of both ranges. without it, the closest ratings still go
	together but any gap is fine

	a start that is too small makes everyone wait, and a growth that is too big
	makes unfair matches when few players are online
]=]
function BuilderClass.set_range(self: Fields, start: number, growth: number, most: number?): any
	check_positive(start, "set_range")
	check_positive(growth, "set_range")

	if most ~= nil then
		check_positive(most, "set_range")
	end

	self._range = start
	self._growth = growth
	self._most = most or math.huge

	return self
end

--[=[
	@within MatchQueue
	@category Builder
	@method set_minimum
	@param players number -- in the whole match
	@param seconds number -- how long to wait for a full match first
	@return Builder
	@error "set_minimum needs a whole number"
	@error "set_minimum needs a number from 0"

	allows a match that is not full once its oldest player waited `seconds`. it
	takes as many players as it can, in teams with one player of difference at
	most. without it, a match is always full
]=]
function BuilderClass.set_minimum(self: Fields, players: number, seconds: number): any
	check_whole(players, 1, "set_minimum")
	check_positive(seconds, "set_minimum")

	self._minimum = players
	self._patience = seconds

	return self
end

--[=[
	@within MatchQueue
	@category Builder
	@method set_region_wait
	@param seconds number
	@return Builder
	@error "set_region_wait needs a number from 0"

	allows a match between two regions once both sides waited `seconds`. without
	it, players who gave [MatchQueue:join] a region never meet those of another,
	so a quiet region can wait for a long time
]=]
function BuilderClass.set_region_wait(self: Fields, seconds: number): any
	check_positive(seconds, "set_region_wait")

	self._region_patience = seconds
	return self
end

--[=[
	@within MatchQueue
	@category Builder
	@method set_setup
	@param callback (match: Match) -> any
	@return Builder
	@error "set_setup needs a function"

	chooses what the whole match shares, such as its map. it runs once for each
	match, on the server that makes it, and what it returns is `match.data`
	everywhere: on the tickets, and in the arena. it must be a value MemoryStore
	can keep

	when it errors, the players stay in the queue. a match can still be dropped
	after it, if a player cancels at that moment, so do not count matches in it

	```lua
	:set_setup(function(match)
		return { map = MAPS[math.random(#MAPS)] }
	end)
	```
]=]
function BuilderClass.set_setup(self: Fields, callback: (match: Match) -> any): any
	if type(callback) ~= "function" then
		error(`[Matchmaking] set_setup needs a function, got {typeof(callback)}`, 2)
	end

	self._setup = callback
	return self
end

--[=[
	@within MatchQueue
	@category Builder
	@method set_portal
	@param portal Portal -- the place of the match, from the Portal library
	@return Builder
	@error "set_portal needs a Portal"

	sends the players of each match to a reserved server of this place. without
	it, the game does it itself from [QueueTicket.matched]
]=]
function BuilderClass.set_portal(self: Fields, portal: any): any
	if type(portal) ~= "table" or type(portal.reserve) ~= "function" then
		error(`[Matchmaking] set_portal needs a Portal, got {typeof(portal)}`, 2)
	end

	self._portal = portal
	return self
end

--[=[
	@within MatchQueue
	@category Builder
	@method set_data
	@param callback (match: Match) -> any
	@return Builder
	@error "set_data needs a function"

	sets what the players carry through the portal, for one that has a schema.
	the arena does not need it to know the teams, see [Matchmaking.get_match]
]=]
function BuilderClass.set_data(self: Fields, callback: (match: Match) -> any): any
	if type(callback) ~= "function" then
		error(`[Matchmaking] set_data needs a function, got {typeof(callback)}`, 2)
	end

	self._data = callback
	return self
end

--[=[
	@within MatchQueue
	@category Builder
	@method set_mock
	@param use_mock boolean
	@return Builder
	@error "set_mock needs a boolean"

	keeps the queue in memory instead of MemoryStore, so only the players of
	this server are in it. by default it does so only in Studio without access
]=]
function BuilderClass.set_mock(self: Fields, use_mock: boolean): any
	if type(use_mock) ~= "boolean" then
		error(`[Matchmaking] set_mock needs a boolean, got {typeof(use_mock)}`, 2)
	end

	self._mock = use_mock
	return self
end

--[=[
	@within MatchQueue
	@category Builder
	@method build
	@return MatchQueue
	@error "needs set_teams"
	@error "is already built" -- another queue has this name
	@error "the minimum is over a full match"

	opens the queue. do it on every server as it starts, so that any of them can
	make the matches
]=]
function BuilderClass.build(self: Fields): MatchQueue
	const name = self._name
	const count = self._teams

	if not count then
		error(`[Matchmaking] the queue {name} needs set_teams`, 2)
	elseif built[name] then
		error(`[Matchmaking] the queue {name} is already built, use that one`, 2)
	elseif self._minimum and self._minimum > count * self._size then
		error(`[Matchmaking] the minimum is over a full match, {count * self._size} players`, 2)
	end

	const use_mock = self._mock
	const queue = queues.new({
		name = name,
		settings = {
			teams = count,
			size = self._size,
			range = self._range,
			growth = self._growth,
			most = self._most,
			minimum = self._minimum,
			patience = self._patience,
			region_patience = self._region_patience,
		},
		portal = self._portal,
		data = self._data,
		setup = self._setup,
		mock = use_mock,
	}, function(): any
		return service.pick(use_mock)
	end) :: any

	built[name] = queue
	return queue
end

--[=[
	@within Matchmaking
	@function new
	@param name string -- the same on every server. up to 50 characters
	@return Builder
	@error "Matchmaking runs on the server only"
	@error "new needs a name"

	starts a queue, to set up then to open with `build`. make one for each mode,
	and one for each thing players cannot agree on, like a map
]=]
const function new(name: string): Builder
	if not RunService:IsServer() then
		error("[Matchmaking] Matchmaking runs on the server only", 2)
	elseif type(name) ~= "string" or name == "" or #name > LONGEST_NAME or string.find(name, "/", 1, true) then
		error(`[Matchmaking] new needs a name of 1 to {LONGEST_NAME} characters without /, got {tostring(name)}`, 2)
	end

	return setmetatable({
		_name = name,
		_size = 1,
		_range = math.huge,
		_growth = 0,
		_most = math.huge,
		_patience = 0,
	}, BuilderClass) :: any
end

--[=[
	@within Matchmaking
	@function find_ticket
	@param player Player
	@return QueueTicket?

	returns the ticket `player` waits with, in any queue, or nil
]=]
const function find_ticket(player: Player): QueueTicket?
	return tickets.find(player) :: any
end

const BEAT = 10

local match: Future<Match?>? = nil
local opened: {}? = nil

const function read(id: string): Match?
	const found = boards.read_match(boards.new(function(): any
		return service.pick(nil)
	end, ""), id)

	return if found then tickets.info_of(found) else nil
end

--[=[
	@within Matchmaking
	@function get_match
	@return Future<Match?>
	@yields

	returns a `Future` of the [Match] this server was reserved for, or nil when
	it is any other server. it comes from MemoryStore rather than from the
	players, so they cannot change their team

	someone may never arrive, so do not wait for everyone forever

	```lua
	local match = Matchmaking.get_match():await()
	```
]=]
const function get_match(): Future<Match?>
	if match then
		return match
	end

	const id = game.PrivateServerId
	if id == "" then
		return Future.resolve(nil) :: any
	end

	const future = Future.new(function(pass: (Match?) -> (), fail: (any) -> ())
		const ok, result = Retryer.exp(0, 2, 5, read, id)
		if ok then
			pass(result)
		else
			match = nil
			fail(`[Matchmaking] could not read the match of this server: {result}`)
		end
	end) :: any

	if future:get_status() ~= Future.Status.Rejected then
		match = future
	end

	return future
end

const function team_of(found: Match?, user_id: any): number?
	for team, users in if found then found.teams else {} do
		if table.find(users, user_id) then
			return team
		end
	end

	return nil
end

--[=[
	@within Matchmaking
	@function get_team
	@param player Person
	@return Future<number?>
	@yields
	@error "get_team needs a Player, a User or a UserId"

	returns a `Future` of the team of `player` in the match of this server, from
	1, or nil when they are not in it

	```lua
	Players.PlayerAdded:Connect(function(player)
		local team = Matchmaking.get_team(player):await()
		if team then
			player.Team = TEAMS[team]
		else
			spectate(player)
		end
	end)
	```
]=]
const function get_team(player: Person): Future<number?>
	Person.check(player, "[Matchmaking] get_team", 2)
	const user_id = Person.get_user_id(player)

	return Future.new(function(pass: (number?) -> ())
		const found: Match? = get_match():await()
		const team = team_of(found, user_id)

		if team or not found then
			pass(team)
			return
		end

		match = nil
		pass(team_of(get_match():await(), user_id))
	end) :: any
end

--[=[
	@within Matchmaking
	@function set_open
	@param open boolean
	@return Future<boolean>
	@yields
	@error "set_open needs a boolean"

	opens the match of this server to the queue, which then fills its empty
	places with waiting players before it makes a new match, with the same rules
	for the rating, the region and parties. call it with false once it is too
	late to join. returns a `Future` of whether this server has a match

	while it is open, whoever left, or never came, loses their place after a
	minute. ask [Matchmaking.get_team] for each player who joins

	```lua
	Matchmaking.set_open(true)
	task.delay(120, Matchmaking.set_open, false)
	```
]=]
const function set_open(open: boolean): Future<boolean>
	if type(open) ~= "boolean" then
		error(`[Matchmaking] set_open needs a boolean, got {typeof(open)}`, 2)
	end

	const run = {}
	opened = run

	return Future.new(function(pass: (boolean) -> (), fail: (any) -> ())
		const found: Match? = get_match():await()
		if not found or not found.size then
			pass(false)
			return
		end

		const board = boards.new(function(): any
			return service.pick(nil)
		end, found.queue)

		const function beat(): boolean
			const present = {}
			for _, player in Players:GetPlayers() do
				table.insert(present, player.UserId)
			end

			const now = boards.set_open(board, found.id, open, present)
			if now and opened == run then
				match = Future.resolve(tickets.info_of(now)) :: any
			end

			return now ~= nil
		end

		const ok, result = Retryer.exp(0, 2, 5, beat)
		if ok then
			pass(result)
		else
			fail(`[Matchmaking] could not {if open then "open" else "close"} the match: {result}`)
		end

		while open and opened == run do
			task.wait(BEAT)

			if opened == run then
				pcall(beat)
			end
		end
	end) :: any
end

return table.freeze({
	new = new,
	find_ticket = find_ticket,
	get_match = get_match,
	get_team = get_team,
	set_open = set_open,
	Status = tickets.Status,
})
