--!strict

local client = require("./client")

local HISTORY = "/place-version-history-api/v1/%d/history"

local places = {}

function places.root(send: client.Client, universe: number): number
	local answer = send({ method = "GET", path = `/cloud/v2/universes/{universe}` })
	local id = tonumber(string.match(answer.rootPlace or "", "/places/(%d+)$"))

	return id or error(`Roblox answered without the root place of {universe}`, 0)
end

function places.published_version(send: client.Client, place: number): number
	local path = string.format(HISTORY, place)
	local newest = 0
	local cursor: string? = nil

	repeat
		local query: { [string]: string } = { isPublished = "true", pageSize = "50" }

		if cursor then
			query.cursor = cursor
		end

		local page = send({ method = "GET", path = path, query = query })
		local first: number?, last: number? = nil, nil

		for _, raw in page.placeVersions or {} do
			local version = tonumber(raw.version)
			if not version then
				error(`Roblox answered without the number of a version of the place {place}`, 0)
			end

			first = first or version
			last = version

			if raw.isPublished ~= false then
				newest = math.max(newest, version)
			end
		end

		local newest_first = first ~= nil and last ~= nil and first > last
		cursor = if page.hasMore and not newest_first then page.nextCursor else nil
	until not cursor or cursor == ""

	return newest
end

return places
