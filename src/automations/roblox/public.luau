--!strict

local net = require("@lune/net")
local serde = require("@lune/serde")

export type Game = { universe: number, root: number, name: string, group: number? }

local public = {}

local function get(url: string): any?
	local sent, response = pcall(net.request, url)
	if sent and (response.statusCode == 400 or response.statusCode == 404) then
		return nil
	elseif not sent or not response.ok then
		error("Roblox did not answer, try again in a moment", 0)
	end

	return serde.decode("json", response.body)
end

--[=[
	@within public
	@function game
	@param universe number
	@return Game?

	What anybody can see of a game, without an API key. It finds private games too, which
	`games.roblox.com` hides.
]=]
function public.game(universe: number): Game?
	local found = get(`https://develop.roblox.com/v1/universes/{universe}`)
	if not found then
		return nil
	end

	return {
		universe = found.id,
		root = found.rootPlaceId,
		name = found.name,
		group = if found.creatorType == "Group" then found.creatorTargetId else nil,
	}
end

function public.universe_of(place: number): number?
	local found = get(`https://apis.roblox.com/universes/v1/places/{place}/universe`)
	return if found then tonumber(found.universeId) else nil
end

function public.places(universe: number): { { id: number, name: string } }
	local found = get(`https://develop.roblox.com/v1/universes/{universe}/places?limit=100`)
	return if found then found.data else {}
end

--[=[
	@within public
	@function find
	@param text string -- a link of the game or of its dashboard, a Universe ID or a Place ID
	@return Game?
]=]
function public.find(text: string): Game?
	local place = string.match(text, "/games/(%d+)") or string.match(text, "/places/(%d+)")
	local universe = string.match(text, "/experiences/(%d+)")
	local id = tonumber(string.match(text, "^%s*(%d+)%s*$"))

	if place then
		local owner = public.universe_of(tonumber(place) :: number)
		return if owner then public.game(owner) else nil
	elseif universe then
		return public.game(tonumber(universe) :: number)
	elseif not id then
		return nil
	end

	local found = public.game(id)
	if found then
		return found
	end

	local owner = public.universe_of(id)
	return if owner then public.game(owner) else nil
end

return public
