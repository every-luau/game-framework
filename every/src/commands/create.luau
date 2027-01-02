--!strict

local fs = require("@lune/fs")

local framework = require("../core/framework")
local kona = require("../kona")
local project = require("../core/project")
local shell = require("../core/shell")

local ROGEN = "default.rogen.json"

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

	print(`\n  cd {name}\n  every setup\n  every dev`)
end

return create
