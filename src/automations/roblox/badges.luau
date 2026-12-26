--!strict

local fs = require("@lune/fs")

local client = require("./client")
local files = require("../core/files")
local manifest = require("../core/manifest")

export type Remote = { id: number, name: string, description: string, enabled: boolean }

local READ_HOST = "https://badges.roblox.com"
local USER_FUNDS = "1"
local GROUP_FUNDS = "2"

local badges = {}

function badges.list(send: client.Client, universe: number): { Remote }
	local found = {}
	local cursor: string? = nil

	repeat
		local query: { [string]: string } = { limit = "100", sortOrder = "Asc" }

		if cursor then
			query.cursor = cursor
		end

		local page = send({ method = "GET", host = READ_HOST, path = `/v1/universes/{universe}/badges`, query = query })
		for _, raw in page.data or {} do
			table.insert(found, {
				id = raw.id,
				name = raw.name or "",
				description = if type(raw.description) == "string" then raw.description else "",
				enabled = raw.enabled == true,
			})
		end

		cursor = if type(page.nextPageCursor) == "string" then page.nextPageCursor else nil
	until not cursor or cursor == ""

	return found
end

--[=[
	@within badges
	@function free
	@param send Client
	@param universe number
	@return number -- how many more badges are free today
]=]
function badges.free(send: client.Client, universe: number): number
	local answer = send({ method = "GET", host = READ_HOST, path = `/v1/universes/{universe}/free-badges-quota` })
	return tonumber(answer) or error("Roblox answered without the number of free badges", 0)
end

function badges.price(send: client.Client): number
	local answer = send({ method = "GET", host = READ_HOST, path = "/v1/badges/metadata" })
	return tonumber(answer.badgeCreationPrice) or error("Roblox answered without the price of a badge", 0)
end

function badges.matches(remote: Remote, badge: manifest.Badge): boolean
	return remote.name == badge.name and remote.description == badge.description and remote.enabled == badge.enabled
end

--[=[
	@within badges
	@function create
	@param send Client
	@param universe number
	@param badge Badge
	@param cost number -- Roblox refuses the badge when it costs anything else
	@param creator Creator? -- a group pays with its own funds
	@return number
]=]
function badges.create(
	send: client.Client,
	universe: number,
	badge: manifest.Badge,
	cost: number,
	creator: manifest.Creator?
): number
	local parts: { client.Part } = {
		{ name = "name", value = badge.name },
		{ name = "description", value = badge.description },
		{ name = "isActive", value = tostring(badge.enabled) },
		{ name = "expectedCost", value = tostring(cost) },
		{ name = "paymentSourceType", value = if creator and creator.group then GROUP_FUNDS else USER_FUNDS },
	}

	if badge.icon then
		table.insert(parts, {
			name = "files",
			value = fs.readFile(badge.icon),
			file = `icon.{files.extension(badge.icon)}`,
			mime = "application/octet-stream",
		})
	end

	local answer = send({ method = "POST", path = `/legacy-badges/v1/universes/{universe}/badges`, form = parts })
	return tonumber(answer.id) or error(`Roblox answered without the id of the badge {badge.name}`, 0)
end

function badges.update(send: client.Client, id: number, badge: manifest.Badge)
	send({
		method = "PATCH",
		path = `/legacy-badges/v1/badges/{id}`,
		json = { name = badge.name, description = badge.description, enabled = badge.enabled },
	})
end

function badges.disable(send: client.Client, id: number)
	send({ method = "PATCH", path = `/legacy-badges/v1/badges/{id}`, json = { enabled = false } })
end

return badges
