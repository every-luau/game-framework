--!strict
--- Finds the Open Cloud key, from the process environment or a .env file.

local fs = require("@lune/fs")
local process = require("@lune/process")

local VARIABLE = "ROBLOX_API_KEY"
local FILE = ".env"

local SCOPES = {
	"game-pass:read",
	"game-pass:write",
	"legacy-badge:manage",
	"legacy-universe.badge:write",
	"legacy-universe.badge:manage-and-spend-robux",
}

local Env = {}

Env.variable = VARIABLE

local function fromFile(): string?
	if not fs.isFile(FILE) then
		return nil
	end

	for line in string.gmatch(fs.readFile(FILE), "[^\r\n]+") do
		local trimmed = string.match(line, "^%s*(.-)%s*$") or line

		if string.sub(trimmed, 1, 1) ~= "#" then
			local key, value = string.match(trimmed, "^([%w_]+)%s*=%s*(.*)$")

			if key == VARIABLE and value then
				-- Tolerate the quoted form people copy out of dashboards.
				local unquoted = string.match(value, '^"(.*)"$') or string.match(value, "^'(.*)'$")
				return unquoted or value
			end
		end
	end

	return nil
end

function Env.apiKey(): string
	local key = process.env[VARIABLE]

	if not key or key == "" then
		key = fromFile()
	end

	if not key or key == "" then
		local message = table.concat(
			{
				`{VARIABLE} is not set. Put it in your environment or in a {FILE} file:`,
				`  {VARIABLE}=your-open-cloud-key`,
				"",
				"Create the key at https://create.roblox.com/dashboard/credentials,",
				"scoped to the universe, with these permissions:",
				"  " .. table.concat(SCOPES, "\n  "),
				"",
				`{FILE} is gitignored. Never commit a key.`,
			},
			"\n"
		)

		error(message, 0)
	end

	return key
end

return Env
