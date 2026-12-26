--!strict

local fs = require("@lune/fs")
local process = require("@lune/process")

local NAME = "ROBLOX_API_KEY"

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

return key
