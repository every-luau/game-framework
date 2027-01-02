--!strict

local framework = require("../core/framework")
local kona = require("../kona")
local project = require("../core/project")
local shell = require("../core/shell")

local function ci()
	local root = project.need()

	local added = {}
	if #framework.missing_ci(root) > 0 then
		framework.fetch(root)
		added = framework.add_ci(root, framework.base(root))
	end

	for _, path in added do
		print(`{kona.style:green("added")}  {path}`)
	end

	print(if #added == 0 then "the CI is there already" else "\nCommit these files and push them.")

	if not shell.try("git", { "remote", "get-url", "origin" }, { cwd = root }).ok then
		print("This game is not on GitHub yet: the CI runs there, at each push on main and on each pull request.")
	end

	print("A release also updates the game once the repository has the secret ROBLOX_API_KEY:")
	print("  gh secret set ROBLOX_API_KEY")
end

return ci
