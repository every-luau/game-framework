--!strict
--- Universe and place settings, through Open Cloud v2.
---
--- Roblox has no endpoint for *creating* a place, only for updating one, so a
--- new place is made in the dashboard and its id recorded under
--- [environments.<env>.places]. Everything else is declared and pushed here.

local Http = require("../common/http")
local Game = require("../common/game")

local BASE = "https://apis.roblox.com/cloud/v2"

local Places = {}

--- v2 follows the update-mask convention: only the fields named in the mask are
--- touched, so leaving a key out of .hive.toml leaves it alone on Roblox.
local function maskOf(body: { [string]: unknown }): string
	local fields: { string } = {}

	for key in body do
		table.insert(fields, key)
	end

	table.sort(fields)
	return table.concat(fields, ",")
end

function Places.updateUniverse(http: Http.Http, universeId: number, universe: Game.Universe): boolean
	local body: { [string]: unknown } = {}

	if universe.displayName then
		body.displayName = universe.displayName
	end
	if universe.description then
		body.description = universe.description
	end

	if next(body) == nil then
		return false
	end

	http:request("PATCH", `{BASE}/universes/{universeId}?updateMask={maskOf(body)}`, { json = body })
	return true
end

function Places.updatePlace(http: Http.Http, universeId: number, placeId: number, place: Game.Place): boolean
	local body: { [string]: unknown } = {}

	if place.displayName then
		body.displayName = place.displayName
	end
	if place.description then
		body.description = place.description
	end
	if place.serverSize then
		body.serverSize = place.serverSize
	end

	if next(body) == nil then
		return false
	end

	http:request("PATCH", `{BASE}/universes/{universeId}/places/{placeId}?updateMask={maskOf(body)}`, { json = body })
	return true
end

return Places
