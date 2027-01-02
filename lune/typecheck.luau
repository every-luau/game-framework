--!strict
--- Runs luau-lsp over the project the same way the editor does.
---
---   embr run typecheck
---
--- luau-lsp needs three things the editor gives it for free: the Roblox API
--- definitions, a fresh sourcemap, and the project's aliases. This fetches the
--- first once, regenerates the second with `embr run sourcemap`, and points at .luaurc for the third.
---
--- Like every other script under lune/, this one is run straight by lune and is
--- never processed by larvae, so it is plain Luau: no `const`, no dialect.

local fs = require("@lune/fs")
local net = require("@lune/net")
local process = require("@lune/process")
local serde = require("@lune/serde")
local task = require("@lune/task")

local DEFINITIONS_DIR = ".luau-lsp"
local DEFINITIONS = DEFINITIONS_DIR .. "/globalTypes.d.luau"
local SCRIPTS = "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp"
local DEFINITIONS_FILE = "scripts/globalTypes.PluginSecurity.d.luau"
--- The newest API, then the one of a release, for when GitHub has no answer.
local DEFINITIONS_URLS = { `{SCRIPTS}/main/{DEFINITIONS_FILE}`, `{SCRIPTS}/1.69.0/{DEFINITIONS_FILE}` }
local ATTEMPTS = 3

--- The ones of .vscode/settings.json that change the errors. They are here too because
--- each person may change their editor, and the checks must not follow.
local SETTINGS_FILE = DEFINITIONS_DIR .. "/settings.json"
local SETTINGS = {
	["luau-lsp.require.mode"] = "rojo",
	["luau-lsp.fflags.enableNewSolver"] = true,
	["luau-lsp.diagnostics.strictDatamodelTypes"] = true,
	["luau-lsp.types.robloxSecurityLevel"] = "PluginSecurity",
	["luau-lsp.ignoreGlobs"] = { "**/.lest/**", "**/packages/**/.ember/**", "**/packages/luau/**" },
}

-- The realms are named one by one so packages/ stays out: nobody needs a wall
-- of diagnostics from a dependency. Entries that are absent or hold no Luau
-- (the addons/{client,server} placeholders start life as a lone .gitkeep) are
-- dropped below rather than handed to luau-lsp, which errors on an empty target.
local CANDIDATES =
	{ "src/addons/client", "src/addons/server", "src/addons/shared", "src/bootstrap", "src/features", "lune", "tests" }

local function run(program: string, params: { string })
	local result = process.exec(program, params, { stdio = "forward" })

	if not result.ok then
		process.exit(result.code)
	end
end

local function fetchDefinitions()
	print(`fetching Roblox API definitions into {DEFINITIONS}`)

	local response: any, problem = nil, nil
	for _, url in DEFINITIONS_URLS do
		for attempt = 1, ATTEMPTS do
			local reached, result = pcall(net.request, url)
			if reached and result.ok then
				response = result
				break
			end

			problem = if reached then `{result.statusCode} {result.statusMessage}` else result
			task.wait(attempt)
		end

		if response then
			break
		end
	end

	if not response then
		local message = table.concat(
			{
				`could not reach {DEFINITIONS_URLS[1]}: {problem}`,
				"If that is a TLS error, an antivirus is intercepting HTTPS. Exclude",
				"raw.githubusercontent.com from its SSL scanning, or download the file",
				`to {DEFINITIONS} by hand.`,
			},
			"\n"
		)

		error(message, 0)
	end

	if not fs.isDir(DEFINITIONS_DIR) then
		fs.writeDir(DEFINITIONS_DIR)
	end

	fs.writeFile(DEFINITIONS, response.body)
end

--- True when `path` holds at least one .luau file, directly or nested.
local function hasLuau(path: string): boolean
	if fs.isFile(path) then
		return string.sub(path, -5) == ".luau"
	end

	if not fs.isDir(path) then
		return false
	end

	for _, entry in fs.readDir(path) do
		if hasLuau(`{path}/{entry}`) then
			return true
		end
	end

	return false
end

if not fs.isFile(DEFINITIONS) then
	fetchDefinitions()
end

-- The lune/ scripts require @lune/*, which .luaurc aliases to the type
-- definitions `lune setup` writes under ~/.lune. An editor has run that; a fresh
-- CI runner has not, so do it here (the defs are bundled in the binary, so this
-- is offline and idempotent).
run("lune", { "setup" })

run("lune", { "run", "src/automations/sourcemap" })

fs.writeFile(SETTINGS_FILE, serde.encode("json", SETTINGS, true))

local params = {
	"analyze",
	"--sourcemap=sourcemap.json",
	`--definitions={DEFINITIONS}`,
	"--definitions=@game=.luau-lsp/game.d.luau",
	"--base-luaurc=.luaurc",
	`--settings={SETTINGS_FILE}`,
	-- Lest writes its own framework here for the editor; it is not our code.
	"--ignore=**/.lest/**",
}

local targets = 0

for _, candidate in CANDIDATES do
	if hasLuau(candidate) then
		table.insert(params, candidate)
		targets += 1
	end
end

if targets == 0 then
	print("no source directories to check")
	return
end

run("luau-lsp", params)
print("no type errors")
