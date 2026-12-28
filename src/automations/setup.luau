--!strict

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local fill = require("./core/fill")
local key = require("./core/key")
local manifest = require("./core/manifest")
local open = require("./core/open")
local public = require("./roblox/public")

local FRAMEWORK = "every-luau/game-framework"
local ROGEN = "default.rogen.json"
local ENV = ".env"
local KEYS = "https://create.roblox.com/dashboard/credentials"

local function ask(question: string, default: string?): string?
	local answer = stdio.prompt("text", if default then question else `{question} (Enter to skip)`, default)
	local text = string.match(answer or "", "^%s*(.-)%s*$")

	return if text ~= "" then text else nil
end

local function set_name(name: string)
	fs.writeFile(ROGEN, fill.name(fs.readFile(ROGEN), name))
	print(`the project is called {name}`)
end

local function ask_game(): string?
	while true do
		local answer = ask("Your game: its link, or its Universe ID")
		if not answer then
			return nil
		end

		local ok, found = pcall(public.find, answer)
		if not ok then
			print(tostring(found))
		elseif not found then
			print("no game was found there")
		elseif stdio.prompt("confirm", `Is it "{found.name}"?`) then
			fs.writeFile(manifest.FILE, fill.universe(fs.readFile(manifest.FILE), found.universe))
			print(`{manifest.FILE}: universe = {found.universe}`)

			return found.name
		end
	end
end

local function ask_repository()
	local remote = process.exec("git", { "remote", "get-url", "origin" })
	local here = if remote.ok then fill.repository_of(remote.stdout) else nil

	if here and string.lower(here) == FRAMEWORK then
		here = nil
	end

	print("\nWith your GitHub repository, a release updates the game, and publishing the game makes a release.")

	while true do
		local answer = if here and stdio.prompt("confirm", `Link the game with {here}?`)
			then here
			else ask("GitHub repository, like owner/name")

		if not answer then
			return
		end

		local repository = fill.repository_of(answer)
		if repository then
			fs.writeFile(manifest.FILE, fill.repository(fs.readFile(manifest.FILE), repository))
			print(`{manifest.FILE}: repository = "{repository}"`)

			return
		end

		here = nil
		print("it has to look like owner/name")
	end
end

local function ask_key()
	if not fs.isFile(ENV) then
		fs.writeFile(ENV, fs.readFile(".env.example"))
	end

	print(`\nThe Roblox key goes in the file {ENV}, never in the terminal.`)

	local universe = manifest.load().universe
	local ok, found = pcall(public.game, universe)

	if universe ~= 0 and ok and found then
		local link = key.link(found.universe, found.group)
		print(`This link makes one for {found.name}, with everything ticked already:\n\n{link}\n`)

		if stdio.prompt("confirm", "Open it in your browser?") and not pcall(open, link) then
			print("the browser did not open, copy the link")
		end

		print(`Give the key a name, press Create, and paste it in {ENV} after {key.NAME}=`)
	else
		print(`Make one on {KEYS}, {ENV} says what to tick, and paste it after {key.NAME}=`)
	end

	while not key.read() do
		if not stdio.prompt("confirm", "Is it done? (n to do it later)") then
			return
		elseif not key.read() then
			print(`{ENV} has no key yet. Did you save the file?`)
		end
	end
end

local function run()
	if process.env.CI then
		return
	end

	local wanted = manifest.load()
	local name = (serde.decode("json", fs.readFile(ROGEN)) :: any).name
	local found: string? = nil

	if wanted.universe == 0 then
		found = ask_game()
	end

	if name == "game-framework" then
		local chosen = ask("Name of the project", found)
		if chosen then
			set_name(chosen)
		end
	end

	if not wanted.repository then
		ask_repository()
	end

	if manifest.load().universe ~= wanted.universe then
		process.exec("lune", { "run", "src/automations/cloud", "generate" }, { stdio = "forward" })
	end

	if not key.read() then
		ask_key()
	end

	if key.read() and manifest.load().universe ~= 0 then
		print("")
		process.exec("lune", { "run", "src/automations/cloud", "doctor" }, { stdio = "forward" })
	end

	print("\nReady. Start with: embr run dev")
end

local done, problem = pcall(run)
if not done and string.find(tostring(problem), "not a terminal", 1, true) then
	print("open a terminal and run embr run setup to link your game")
elseif not done then
	stdio.ewrite(`{problem}\n`)
	process.exit(1)
end
