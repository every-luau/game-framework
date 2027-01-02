--!strict

local framework = require("../core/framework")
local project = require("../core/project")

local CLI = "0.1.0"

local function show()
	print(`every {CLI}`)

	local root = project.find()
	if not root then
		return
	end

	local reached, problem = pcall(framework.fetch :: any, root)
	local lock = project.read_lock(root)
	if not reached then
		print(`game-framework {if lock then framework.name(lock) else "unknown"}`)
		print(`the newest version could not be read: {problem}`)
		return
	end

	local base = framework.base(root)
	print(`game-framework {framework.name(base)}`)

	local ok, newest = pcall(framework.target, root)
	if not ok then
		print("no version is published yet")
	elseif framework.has(root, base.commit, newest.commit) then
		print("up to date")
	else
		print(`{framework.name(newest)} is out: every update`)
	end
end

return table.freeze({ CLI = CLI, show = show })
