--!strict

local fs = require("@lune/fs")
local process = require("@lune/process")

local NAME = "ROBLOX_API_KEY"

local key = { NAME = NAME }

function key.read(): string?
	local value = process.env[NAME]
	if not value and fs.isFile(".env") then
		value = string.match(`\n{fs.readFile(".env")}`, `\n{NAME}=([^\r\n]*)`)
	end

	value = string.match(value or "", "^%s*[\"']?(.-)[\"']?%s*$")
	return if value ~= "" then value else nil
end

return key
