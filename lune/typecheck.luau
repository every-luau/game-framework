--!strict
--- Runs luau-lsp over the project the same way the editor does.
---
---   lpm run typecheck
---
--- luau-lsp needs three things the editor gives it for free: the Roblox API
--- definitions, a fresh sourcemap, and the project's aliases. This fetches the
--- first once, regenerates the second, and points at .luaurc for the third.

local fs = require("@lune/fs")
local net = require("@lune/net")
local process = require("@lune/process")

local DEFINITIONS_DIR = ".luau-lsp"
local DEFINITIONS = DEFINITIONS_DIR .. "/globalTypes.d.luau"
local DEFINITIONS_URL = "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.PluginSecurity.d.luau"

-- The realms are named one by one so framework/packages/ stays out: nobody
-- needs a wall of diagnostics from a dependency.
local TARGETS = { "framework/client", "framework/server", "framework/shared", "src", "lune", "tests" }

local function run(program: string, params: { string })
	local result = process.exec(program, params, { stdio = "forward" })

	if not result.ok then
		process.exit(result.code)
	end
end

local function fetchDefinitions()
	print(`fetching Roblox API definitions into {DEFINITIONS}`)

	local reached, response = pcall(net.request, DEFINITIONS_URL)

	if not reached then
		local message = table.concat(
			{
				`could not reach {DEFINITIONS_URL}: {response}`,
				"If that is a TLS error, an antivirus is intercepting HTTPS. Exclude",
				"raw.githubusercontent.com from its SSL scanning, or download the file",
				`to {DEFINITIONS} by hand.`,
			},
			"\n"
		)

		error(message, 0)
	end

	if not response.ok then
		error(`could not fetch definitions: {response.statusCode} {response.statusMessage}`, 0)
	end

	if not fs.isDir(DEFINITIONS_DIR) then
		fs.writeDir(DEFINITIONS_DIR)
	end

	fs.writeFile(DEFINITIONS, response.body)
end

if not fs.isFile(DEFINITIONS) then
	fetchDefinitions()
end

run("rojo", { "sourcemap", "default.project.json", "-o", "sourcemap.json" })

local params = {
	"analyze",
	"--sourcemap=sourcemap.json",
	`--definitions={DEFINITIONS}`,
	"--base-luaurc=.luaurc",
	"--settings=.vscode/settings.json",
	-- Lest writes its own framework here for the editor; it is not our code.
	"--ignore=**/.lest/**",
}

for _, target in TARGETS do
	table.insert(params, target)
end

run("luau-lsp", params)
print("no type errors")
