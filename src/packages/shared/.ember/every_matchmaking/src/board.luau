--!strict

const clock = require("./clock")

export type Entry = {
	server: string,
	joined: number,
	seen: number,
	rating: number,
	region: string?,
	users: { number },
	cancelled: boolean?,
	match: string?,
	held: number?,
}

export type Match = {
	id: string,
	queue: string,
	teams: { { number } },
	rating: number,
	created: number,

	size: number?,
	region: string?,
	data: any,

	open: boolean?,
	expected: { [string]: number }?,
}

export type Opening = {
	id: string,
	seen: number,
	rating: number,
	region: string?,
	free: { number },
}

export type Stats = { players: number, wait: number }

type Maps = { tickets: any, matches: any, stats: any, openings: any }

export type Board = {
	name: string,
	_service: () -> any,
	_maps: Maps?,
}

const TICKET_LIFETIME = 45
const STATS_LIFETIME = 60

const MATCH_LIFETIME = 6 * 3600

const HOLD_TIME = 15

const HOLD_LIMIT = 8

const STALE = 30

const OPENING_LIFETIME = 30
const ARRIVAL = 60

const PAGE = 200
const PAGES = 5

const board = {}

function board.new(service: () -> any, name: string): Board
	return { name = name, _service = service, _maps = nil }
end

const function maps_of(self: Board): Maps
	const known = self._maps
	if known then
		return known
	end

	const service = self._service()
	const maps: Maps = {
		tickets = service:GetSortedMap(`EveryMatchmaking/{self.name}`),
		matches = service:GetHashMap("EveryMatches"),
		stats = service:GetHashMap("EveryMatchmakingStats"),
		openings = service:GetSortedMap(`EveryMatchmakingOpen/{self.name}`),
	}

	self._maps = maps
	return maps
end

const function is_held(entry: Entry, now: number): boolean
	return entry.match ~= nil and now - (entry.held or 0) < HOLD_TIME
end

function board.renew(self: Board, id: string, fresh: Entry): Entry
	return (maps_of(self).tickets:UpdateAsync(id, function(entry: Entry?): (Entry, number)
		const kept = entry or fresh
		kept.seen = clock.now()

		return kept, kept.joined
	end, TICKET_LIFETIME))
end

function board.read(self: Board, id: string): Entry?
	return (maps_of(self).tickets:GetAsync(id))
end

function board.remove(self: Board, id: string)
	maps_of(self).tickets:RemoveAsync(id)
end

function board.cancel(self: Board, id: string): boolean
	local cancelled = true
	maps_of(self).tickets:UpdateAsync(id, function(entry: Entry?): (Entry?, number?)
		cancelled = true

		if not entry then
			return nil, nil
		elseif is_held(entry, clock.now()) then
			cancelled = false
			return nil, nil
		end

		entry.cancelled = true
		return entry, entry.joined
	end, TICKET_LIFETIME)

	return cancelled
end

function board.list(self: Board): { { id: string, entry: Entry } }
	const now = clock.now()
	const free = {}
	local after: any = nil

	for _ = 1, PAGES do
		const page = maps_of(self).tickets:GetRangeAsync(Enum.SortDirection.Ascending, PAGE, after)
		for _, item in page do
			const entry: Entry = item.value
			if not entry.cancelled and not is_held(entry, now) and now - entry.seen < STALE then
				table.insert(free, { id = item.key, entry = entry })
			end
		end

		if #page < PAGE then
			break
		end

		const last = page[#page]
		after = { key = last.key, sortKey = last.sortKey }
	end

	return free
end

const function hold(self: Board, id: string, match_id: string): boolean
	local held = false
	maps_of(self).tickets:UpdateAsync(id, function(entry: Entry?): (Entry?, number?)
		held = false
		const now = clock.now()

		if not entry or entry.cancelled or is_held(entry, now) then
			return nil, nil
		end

		held = true
		entry.match = match_id
		entry.held = now

		return entry, entry.joined
	end, TICKET_LIFETIME)

	return held
end

const function release(self: Board, id: string, match_id: string)
	maps_of(self).tickets:UpdateAsync(id, function(entry: Entry?): (Entry?, number?)
		if not entry or entry.match ~= match_id then
			return nil, nil
		end

		entry.match = nil
		entry.held = nil

		return entry, entry.joined
	end, TICKET_LIFETIME)
end

function board.take(self: Board, ids: { string }, match: Match): boolean
	const started = clock.now()
	const held = {}
	const ok, taken = pcall(function(): boolean
		for _, id in ids do
			if not hold(self, id, match.id) then
				return false
			end

			table.insert(held, id)
		end

		if clock.now() - started > HOLD_LIMIT then
			return false
		end

		maps_of(self).matches:SetAsync(match.id, match, MATCH_LIFETIME)
		return true
	end)

	if ok and taken then
		return true
	elseif not ok and #held == #ids then
		return false
	end

	for _, id in held do
		pcall(release, self, id, match.id)
	end

	return false
end

const function write_opening(self: Board, match: Match)
	const free = {}
	for index, team in match.teams do
		free[index] = math.max((match.size or 0) - #team, 0)
	end

	const opening: Opening = {
		id = match.id,
		seen = clock.now(),
		rating = match.rating,
		region = match.region,
		free = free,
	}

	maps_of(self).openings:SetAsync(match.id, opening, OPENING_LIFETIME, match.created)
end

function board.list_openings(self: Board): { Opening }
	const now = clock.now()
	const openings = {}

	for _, item in maps_of(self).openings:GetRangeAsync(Enum.SortDirection.Ascending, PAGE) do
		if now - item.value.seen < OPENING_LIFETIME then
			table.insert(openings, item.value)
		end
	end

	return openings
end

function board.seat(self: Board, id: string, users: { number }, match_id: string, team: number): boolean
	if not hold(self, id, match_id) then
		return false
	end

	local seated = false
	const ok, match = pcall(function(): Match?
		return maps_of(self).matches:UpdateAsync(match_id, function(match: Match?): Match?
			seated = false

			const members = if match and match.open then match.teams[team] else nil
			if not match or not members or #members + #users > (match.size or 0) then
				return nil
			end

			const expected = match.expected or {}
			for _, user in users do
				table.insert(members, user)
				expected[tostring(user)] = clock.now()
			end

			match.expected = expected
			seated = true

			return match
		end, MATCH_LIFETIME)
	end)

	if not ok then
		return false
	elseif not seated then
		pcall(release, self, id, match_id)
		return false
	end

	pcall(write_opening, self, match :: any)
	return true
end

function board.set_open(self: Board, id: string, open: boolean, present: { number }): Match?
	const match: Match? = maps_of(self).matches:UpdateAsync(id, function(match: Match?): Match?
		if not match or not match.size then
			return nil
		end

		match.open = open

		if not open then
			return match
		end

		const now = clock.now()
		const known = match.expected or {}
		const expected = {}

		for index, team in match.teams do
			const kept = {}
			for _, user in team do
				const key = tostring(user)
				const seen = if table.find(present, user) then now else known[key] or match.created

				if now - seen < ARRIVAL then
					table.insert(kept, user)
					expected[key] = seen
				end
			end

			match.teams[index] = kept
		end

		match.expected = expected
		return match
	end, MATCH_LIFETIME)

	if match and open then
		write_opening(self, match)
	else
		maps_of(self).openings:RemoveAsync(id)
	end

	return match
end

function board.has(match: Match, user: number): boolean
	for _, team in match.teams do
		if table.find(team, user) then
			return true
		end
	end

	return false
end

function board.read_match(self: Board, id: string): Match?
	return maps_of(self).matches:GetAsync(id)
end

function board.write_stats(self: Board, stats: Stats)
	maps_of(self).stats:SetAsync(self.name, stats, STATS_LIFETIME)
end

function board.read_stats(self: Board): Stats?
	return maps_of(self).stats:GetAsync(self.name)
end

return board
