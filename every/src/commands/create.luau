--!strict

local fs = require("@lune/fs")

local framework = require("../core/framework")
local kona = require("../kona")
local project = require("../core/project")
local shell = require("../core/shell")

local ROGEN = "default.rogen.json"

--- The shim of `every` only runs the version the game asks for, and refuses when embr does
--- not have it yet. This gets it without the packages, which need a login.
local function install_every(root: string): boolean
	local wanted = string.match(fs.readFile(`{root}/ember.toml`), '\nevery = "[^"]+"')
	if not wanted then
		return true
	end

	local folder = `{root}/.every`
	fs.writeDir(folder)
	fs.writeFile(`{folder}/ember.toml`, `[tools]{wanted}\n`)

	local result = shell.try("embr", { "install" }, { cwd = folder })
	fs.removeDir(folder)

	return result.ok
end

local function create(name: string, main: boolean)
	if not string.match(name, "^[%w][%w_%-]*$") then
		error(`{name} can only have letters, digits, - and _`, 0)
	end

	local here = project.here()
	if project.find() then
		error("this is already the folder of a game: go to the one above", 0)
	end

	local root = `{here}/{name}`
	if fs.isFile(root) or fs.isDir(root) then
		error(`{name} exists already`, 0)
	end

	fs.writeDir(root)

	local target = framework.start(root, function()
		return framework.target(root, nil, main)
	end)

	if fs.isDir(`{root}/{framework.CLI}`) then
		fs.removeDir(`{root}/{framework.CLI}`)
	end

	local config = string.gsub(fs.readFile(`{root}/{ROGEN}`), '("name"%s*:%s*)"[^"]*"', `%1"{name}"`, 1)
	fs.writeFile(`{root}/{ROGEN}`, config)

	local installed = install_every(root)

	shell.run("git", { "add", "--all" }, { cwd = root })
	local saved = shell.try(
		"git",
		{ "commit", "--quiet", "--no-verify", "-m", `Start from game-framework {framework.name(target)}` },
		{ cwd = root }
	)

	print(`{kona.style:green(name)} is ready, with game-framework {framework.name(target)}`)
	if not saved.ok then
		print("git could not make the first commit: say who you are with git config, then commit")
	end

	if not installed then
		print("every could not be installed for this game: run embr install in its folder")
	end

	print(`\n  cd {name}\n  every login\n  every setup\n  every dev`)
end

return create
