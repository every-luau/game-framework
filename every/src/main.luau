--!strict

local process = require("@lune/process")

local ci = require("./commands/ci")
local create = require("./commands/create")
local doctor = require("./commands/doctor")
local embr = require("./commands/embr")
local framework = require("./core/framework")
local kona = require("./kona")
local project = require("./core/project")
local scripts = require("./commands/scripts")
local stdio = require("@lune/stdio")
local update = require("./commands/update")
local version = require("./commands/version")

local Command = kona.Command
local FRAMEWORK = "Framework"

local function attempt(body: () -> boolean?)
	local ok, result = pcall(body)
	if not ok then
		stdio.ewrite(`{kona.style:red("error")} {result}\n`)
	end

	if not ok or result == false then
		process.exit(1)
	end
end

local function wants_help(arguments: { string }): boolean
	return table.find(arguments, "--help") ~= nil or table.find(arguments, "-h") ~= nil
end

local function make(): any
	local app = Command.new("every", {
		version = version.CLI,
		description = "Makes, checks and updates the games built on game-framework.",
	})

	app:subcommand(Command.new("create", {
		description = "makes a new game in a folder",
		group = FRAMEWORK,
		arguments = { name = kona.string({ required = true, description = "the name of its folder" }) },
		options = { main = kona.boolean({ default = false, description = "the last commit, even unpublished" }) },
	}):action(function(arguments, options)
		attempt(function()
			create(arguments.name, options.main)
			return true
		end)
	end))

	app:subcommand(Command.new("update", {
		description = "moves the game to the newest version of the framework, after asking",
		group = FRAMEWORK,
		options = {
			to = kona.string({ description = "a version, like 0.2.0" }),
			main = kona.boolean({ default = false, description = "the last commit, even unpublished" }),
			["dry-run"] = kona.boolean({ default = false, description = "only shows what would change" }),
			yes = kona.boolean({ short = "y", default = false, description = "does not ask" }),
			verify = kona.boolean({ default = true, description = "checks the game at the end" }),
		},
	}):action(function(_, options)
		attempt(function()
			update({
				to = options.to,
				main = options.main,
				check = options["dry-run"],
				yes = options.yes,
				verify = options.verify,
			})
			return true
		end)
	end))

	app:subcommand(Command.new("login", {
		description = "logs in to ember, which has the every-luau libraries",
		group = FRAMEWORK,
	}):action(function()
		attempt(embr.login)
	end))

	app:subcommand(Command.new("install", {
		description = "installs the packages and the tools of the game",
		group = FRAMEWORK,
	}):action(function()
		attempt(embr.install)
	end))

	app:subcommand(Command.new("version", {
		description = "the version of the game, and the newest one",
		group = FRAMEWORK,
	}):action(function()
		attempt(function()
			version.show()
			return true
		end)
	end))

	app:subcommand(Command.new("diff", {
		description = "what this game changed in the framework",
		group = FRAMEWORK,
		options = { full = kona.boolean({ default = false, description = "with the lines" }) },
	}):action(function(_, options)
		attempt(function()
			local root = project.need()
			framework.fetch(root)
			return framework.changed(root, framework.base(root).commit, options.full)
		end)
	end))

	app:subcommand(Command.new("ci", {
		description = "puts back the checks of GitHub when the game does not have them",
		group = FRAMEWORK,
	}):action(function()
		attempt(function()
			ci()
			return true
		end)
	end))

	app:subcommand(Command.new("doctor", {
		description = "finds what is wrong on this computer and in the game",
		group = FRAMEWORK,
	}):action(function()
		attempt(doctor)
	end))

	for _, script in scripts.all do
		app:subcommand(Command.new(script.name, {
			description = script.about,
			group = script.group,
			arguments = { arguments = kona.string({ variadic = true, description = `given to {script.name}` }) },
		}):action(function() end))
	end

	return app
end

local arguments = table.clone(process.args) :: { string }
local script = scripts.find(arguments[1])

if script and not wants_help(arguments) then
	table.remove(arguments, 1)
	attempt(function()
		return scripts.run(script.name, arguments)
	end)
else
	if #arguments == 0 then
		table.insert(arguments, "--help")
	end

	make():run(kona.adapter(arguments))
end
