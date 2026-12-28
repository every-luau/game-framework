--!strict

local ask = require("./core/ask")
local shell = require("./core/shell")

local ACTIONS = {
	{ text = "Work on the game", command = { "dev" } },
	{ text = "Make a feature", command = { "run", "new" } },
	{ text = "Add a place", command = { "run", "place" } },
	{ text = "See what would change on Roblox (passes, products, configs)", command = { "run", "plan" } },
	{ text = "Send passes, products and configs to Roblox", command = { "run", "sync" } },
	{ text = "Publish the game", command = { "run", "publish" } },
	{ text = "Go back to an older version", command = { "run", "rollback" } },
	{ text = "Check the code before a push", command = { "run", "verify" } },
	{ text = "Finish the setup", command = { "run", "setup" } },
}

shell.main(function()
	local options = {}
	for _, action in ACTIONS do
		table.insert(options, action.text)
	end

	local index = ask.choose("What do you want to do?", options)
	if not index then
		for _, action in ACTIONS do
			print(`embr {table.concat(action.command, " ")}   {action.text}`)
		end

		return
	end

	shell.run("embr", ACTIONS[index].command)
end)
