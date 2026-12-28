--!strict

local fs = require("@lune/fs")
local net = require("@lune/net")
local process = require("@lune/process")

local NAME = "ROBLOX_API_KEY"

local PAGE = "https://create.roblox.com/dashboard/credentials?prefill=1"

local SCOPES: { { system: string, owner: ("game" | "creator")?, operations: string } } = {
	{ system = "game-pass", owner = "game", operations = "read,write" },
	{ system = "developer-product", owner = "game", operations = "read,write" },
	{ system = "universe", owner = "game", operations = "read,write,publish" },
	{ system = "universe.place", owner = "game", operations = "read" },
	{ system = "universe-places", owner = "game", operations = "write" },
	{ system = "badge", owner = "game", operations = "read" },
	{ system = "asset", owner = "creator", operations = "read,write" },
	{ system = "legacy-asset", operations = "manage" },
	{ system = "legacy-universe.badge", operations = "write,manage-and-spend-robux" },
}

local key = { NAME = NAME }

--[=[
	@within key
	@function read
	@param name string? -- `ROBLOX_API_KEY` by default
	@return string?

	A secret, from the environment first, then from `.env`.
]=]
function key.read(name: string?): string?
	local wanted = name or NAME
	local value = process.env[wanted]

	if not value and fs.isFile(".env") then
		value = string.match(`\n{fs.readFile(".env")}`, `\n{wanted}=([^\r\n]*)`)
	end

	value = string.match(value or "", "^%s*[\"']?(.-)[\"']?%s*$")
	return if value ~= "" then value else nil
end

--[=[
	@within key
	@function link
	@param universe number
	@param group number? -- the group that owns the game, or nil when a player does
	@return string

	The page of Roblox that makes a key, with everything the framework uses ticked already.
]=]
function key.link(universe: number, group: number?): string
	local targets = { game = tostring(universe), creator = if group then `G{group}` else "U" }
	local link = PAGE

	for _, scope in SCOPES do
		local target = if scope.owner then targets[scope.owner] else ""
		link ..= `&scope={net.urlEncode(`{scope.system}:{target}:{scope.operations}`)}`
	end

	return link
end

return key
