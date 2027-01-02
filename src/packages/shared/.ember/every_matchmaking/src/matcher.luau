--!strict

export type Ticket = {
	id: string,
	joined: number,
	rating: number,
	size: number,
	region: string?,
}

export type Opening = {
	id: string,
	rating: number,
	region: string?,
	free: { number },
}

export type Seat = { ticket: Ticket, match: string, team: number }

export type Settings = {
	teams: number,
	size: number,
	range: number,
	growth: number,
	most: number,
	minimum: number?,
	patience: number,
	region_patience: number?,
}

export type Group = { { Ticket } }

const CANDIDATES = 80

const STEPS = 3000

const SWAPS = 100

const matcher = {}

function matcher.reach(ticket: Ticket, settings: Settings, now: number): number
	const waited = math.max(now - ticket.joined, 0)
	return math.min(settings.range + settings.growth * waited, settings.most)
end

const function agrees(one: Ticket, region: string?, joined: number, settings: Settings, now: number): boolean
	if one.region == nil or region == nil or one.region == region then
		return true
	end

	const patience = settings.region_patience or math.huge
	return now - one.joined >= patience and now - joined >= patience
end

function matcher.party_rating(ratings: { number }): number
	local sum, best = 0, -math.huge
	for _, rating in ratings do
		sum += rating
		best = math.max(best, rating)
	end

	return (sum / #ratings + best) / 2
end

const function sort_by_wait(tickets: { Ticket }): { Ticket }
	const queue = table.clone(tickets)
	table.sort(queue, function(a: Ticket, b: Ticket): boolean
		return if a.joined == b.joined then a.id < b.id else a.joined < b.joined
	end)

	return queue
end

function matcher.backfill(tickets: { Ticket }, openings: { Opening }, settings: Settings, now: number): { Seat }
	const free: { [Opening]: { number } } = {}
	for _, opening in openings do
		free[opening] = table.clone(opening.free)
	end

	const seats = {}
	for _, ticket in sort_by_wait(tickets) do
		const reach = matcher.reach(ticket, settings, now)
		local best: Opening? = nil
		local best_gap, best_team = math.huge, 0

		for _, opening in openings do
			const gap = math.abs(opening.rating - ticket.rating)
			if gap > reach or gap >= best_gap or not agrees(ticket, opening.region, -math.huge, settings, now) then
				continue
			end

			local team, room = 0, ticket.size - 1
			for index, count in free[opening] do
				if count > room then
					team, room = index, count
				end
			end

			if team > 0 then
				best, best_gap, best_team = opening, gap, team
			end
		end

		if best then
			free[best][best_team] -= ticket.size
			table.insert(seats, { ticket = ticket, match = best.id, team = best_team })
		end
	end

	return seats
end

const function fill(tickets: { Ticket }, slots: { number }): Group?
	const left = table.clone(slots)
	const teams: Group = {}

	for index in slots do
		teams[index] = {}
	end

	local missing = 0
	for _, count in slots do
		missing += count
	end

	local steps = 0

	const function try(index: number): boolean
		if missing == 0 then
			return true
		end

		const ticket = tickets[index]
		steps += 1

		if not ticket or steps > STEPS then
			return false
		end

		const seen: { [number]: boolean } = {}
		for team, room in left do
			if room >= ticket.size and not seen[room] then
				seen[room] = true
				left[team] -= ticket.size
				missing -= ticket.size
				table.insert(teams[team], ticket)

				if try(index + 1) then
					return true
				end

				table.remove(teams[team])
				left[team] += ticket.size
				missing += ticket.size
			end
		end

		return index > 1 and try(index + 1)
	end

	return if try(1) then teams else nil
end

const function average(team: { Ticket }): number
	local sum, count = 0, 0
	for _, ticket in team do
		sum += ticket.rating * ticket.size
		count += ticket.size
	end

	return if count > 0 then sum / count else 0
end

function matcher.spread_of(teams: Group): number
	local low, high = math.huge, -math.huge
	for _, team in teams do
		if #team > 0 then
			const rating = average(team)
			low, high = math.min(low, rating), math.max(high, rating)
		end
	end

	return if high >= low then high - low else 0
end

const function balance(teams: Group)
	for _ = 1, SWAPS do
		const current = matcher.spread_of(teams)
		local best = current - 1e-6
		local swap: { number }? = nil

		for a = 1, #teams do
			for b = a + 1, #teams do
				const one, two = teams[a], teams[b]
				for i, first in one do
					for j, second in two do
						if first.size == second.size and first.rating ~= second.rating then
							one[i], two[j] = second, first
							const spread = matcher.spread_of(teams)
							one[i], two[j] = first, second

							if spread < best then
								best = spread
								swap = { a, i, b, j }
							end
						end
					end
				end
			end
		end

		if not swap then
			return
		end

		const a, i, b, j = swap[1], swap[2], swap[3], swap[4]
		teams[a][i], teams[b][j] = teams[b][j], teams[a][i]
	end
end

const function slots_for(players: number, teams: number): { number }
	const slots = {}
	for index = 1, teams do
		const count = players // teams + (if index <= players % teams then 1 else 0)
		if count > 0 then
			table.insert(slots, count)
		end
	end

	return slots
end

function matcher.find(tickets: { Ticket }, settings: Settings, now: number): { Group }
	const queue = sort_by_wait(tickets)
	const used: { [Ticket]: boolean } = {}
	const matches = {}

	for _, oldest in queue do
		if used[oldest] or oldest.size > settings.size then
			continue
		end

		const reach = matcher.reach(oldest, settings, now)
		const close: { Ticket } = {}

		for _, other in queue do
			const limit = (reach + matcher.reach(other, settings, now)) / 2
			const near = math.abs(other.rating - oldest.rating) <= limit

			if other ~= oldest and not used[other] and near and agrees(oldest, other.region, other.joined, settings, now) then
				table.insert(close, other)
			end
		end

		table.sort(close, function(a: Ticket, b: Ticket): boolean
			if (a.region == oldest.region) ~= (b.region == oldest.region) then
				return a.region == oldest.region
			end

			const one, two = math.abs(a.rating - oldest.rating), math.abs(b.rating - oldest.rating)
			if one ~= two then
				return one < two
			end

			return if a.joined == b.joined then a.id < b.id else a.joined < b.joined
		end)

		const candidates = { oldest }
		local players = oldest.size

		for index = 1, math.min(#close, CANDIDATES) do
			const other = close[index]
			local fits = true

			for _, one in candidates do
				if not agrees(one, other.region, other.joined, settings, now) then
					fits = false
					break
				end
			end

			if fits then
				table.insert(candidates, other)
				players += other.size
			end
		end

		const full = settings.teams * settings.size
		local teams: Group? = nil

		if players >= full then
			teams = fill(candidates, slots_for(full, settings.teams))
		end

		const minimum = settings.minimum
		if not teams and minimum and now - oldest.joined >= settings.patience then
			for count = math.min(players, full - 1), minimum, -1 do
				teams = fill(candidates, slots_for(count, settings.teams))

				if teams then
					break
				end
			end
		end

		if teams then
			for _, team in teams do
				for _, ticket in team do
					used[ticket] = true
				end
			end

			balance(teams)
			table.insert(matches, teams)
		end
	end

	return matches
end

return matcher
