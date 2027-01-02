--!strict
--- Game passes, products, experience configs and assets, from cloud.toml to
--- Roblox. See README.md.
---
--- Run by lune, never by larvae and never in the game, so this is plain Luau.

local fs = require("@lune/fs")
local process = require("@lune/process")
local stdio = require("@lune/stdio")
local task = require("@lune/task")

local client = require("./roblox/client")
local codegen = require("./core/codegen")
local doctor = require("./commands/doctor")
local import = require("./commands/import")
local key = require("./core/key")
local lock = require("./core/lock")
local manifest = require("./core/manifest")
local project = require("./core/project")
local report = require("./core/report")
local show_plan = require("./commands/plan")
local sync = require("./commands/sync")
local watch = require("./commands/watch")

local SECONDS_BETWEEN_LOOKS = 30

local USAGE = [[
embr run cloud <command> [--env name]

  plan       shows what would change
  sync       does it, publishes the configs, writes the modules
  generate   only writes the modules, without Roblox
  check      fails when cloud.toml is wrong or a module is not up to date
  import     adds what the experience already has to cloud.toml
  doctor     checks the setup
  watch      writes the modules at each save, and sends it with auto_sync.
             embr dev runs it

options of sync
  --yes              does not ask, for CI
  --wait             stays until the places are published, then does what waited
  --now              does what waits for a publish right away
  --released a,b     counts these places as published, for the release workflow
  --message "text"   the note next to the configs in the Creator Hub
  --gradual          rolls the configs out bit by bit
  --draft            stages the configs without publishing them
  --overwrite-draft  drops config changes left unpublished on the Creator Hub
  --archive          archives the assets that left the project
]]

local COMMANDS = { "plan", "sync", "generate", "check", "import", "doctor", "watch" }
local FLAGS = { "yes", "wait", "now", "gradual", "draft", "overwrite-draft", "archive" }
local VALUES = { "env", "message", "released" }

local function read_arguments(arguments: { string }): (string?, { [string]: any })
	local command: string? = nil
	local options: { [string]: any } = {}
	local index = 1

	while index <= #arguments do
		local argument = arguments[index]
		local name = string.match(argument, "^%-%-(.+)$")

		if name and table.find(FLAGS, name) then
			options[name] = true
		elseif name and table.find(VALUES, name) then
			index += 1
			options[name] = arguments[index] or error(`--{name} needs a value`, 0)
		elseif not name and not command then
			command = argument
		elseif argument ~= "--" then
			error(`unknown argument {argument}\n\n{USAGE}`, 0)
		end

		index += 1
	end

	return command, options
end

local function need_roblox(self: project.Project, api_key: string?)
	if self.manifest.universe == 0 then
		error(`set the universe of {self.manifest.env} in {manifest.FILE} first`, 0)
	elseif not api_key then
		error(`put {key.NAME} in .env first, see .env.example`, 0)
	end
end

local function run_sync(self: project.Project, options: { [string]: any })
	if options.released then
		project.release(self, string.split(options.released, ","))
	end

	local planned = project.plan(self, options.now)
	local sync_options: sync.Options = {
		message = options.message,
		draft = options.draft,
		gradual = options.gradual,
		archive = options.archive,
		save = lock.save,
	}

	report.plan(planned)

	if project.changes(planned) > 0 then
		if planned.draft and #(planned.configs or {}) > 0 and not options["overwrite-draft"] then
			error("publish or drop these changes on the Creator Hub, or add --overwrite-draft", 0)
		elseif not options.yes and not stdio.prompt("confirm", `Do it on {self.manifest.env} ({self.manifest.universe})?`) then
			print("nothing was changed")
			return
		end
	end

	sync.apply(self, planned, sync_options)
	codegen.write(self.manifest, self.lock)

	if not project.waits(planned) then
		return
	elseif not options.wait then
		print("publish the places, then sync again. --wait does it by itself")
		return
	end

	print("waiting for the places to be published, Ctrl+C to stop: the next sync goes on from here")
	sync.wait(function()
		return project.new(manifest.load(self.manifest.env), lock.load(), self.send)
	end, sync_options, function()
		task.wait(SECONDS_BETWEEN_LOOKS)
	end)
end

local function run(arguments: { string }): number
	local command, options = read_arguments(arguments)
	if not command or not table.find(COMMANDS, command) then
		print(USAGE)
		return if command then 1 else 0
	end

	if command == "watch" then
		watch()
	end

	local wanted = manifest.load(options.env)
	local known = lock.load()
	local api_key = key.read()
	local online = api_key ~= nil and wanted.universe ~= 0 and command ~= "generate" and command ~= "check"
	local self = project.new(wanted, known, if online then client.new(api_key :: string) else nil)

	if command == "generate" then
		codegen.write(wanted, known)
	elseif command == "check" then
		local stale = codegen.stale(wanted, known)
		if #stale > 0 then
			error(`run embr run cloud generate, not up to date: {table.concat(stale, ", ")}`, 0)
		end

		print("cloud.toml and its modules are fine")
	elseif command == "doctor" then
		return if doctor(self, api_key ~= nil) then 0 else 1
	elseif command == "plan" then
		if not online then
			print("Compared with cloud.lock.json only: no universe or no API key. Configs are left out.\n")
		end

		show_plan(self)
	elseif command == "sync" then
		need_roblox(self, api_key)
		run_sync(self, options)
	elseif command == "import" then
		need_roblox(self, api_key)

		local added = import.collect(self)
		if added == "" then
			print("nothing new to import")
			return 0
		end

		fs.writeFile(manifest.FILE, fs.readFile(manifest.FILE) .. added)
		lock.save(known)
		codegen.write(manifest.load(options.env), known)
		print(`added to {manifest.FILE}:\n{added}`)
	end

	return 0
end

local ok, result = pcall(run, process.args)
if not ok then
	stdio.ewrite(`{report.paint("red", "error")} {result}\n`)
end

process.exit(if ok then result :: number else 1)
