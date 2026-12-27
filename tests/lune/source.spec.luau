--!strict

local Lest = require("@lest")
local map = require("../../src/automations/core/map")

local describe, it, expect = Lest.describe, Lest.it, Lest.expect

local TREE: map.Node = {
	name = "game",
	children = {
		{
			name = "ServerScriptService",
			children = {
				{
					name = "Shop",
					filePaths = { "src/features/Shop/init.luau" },
					children = { { name = "Shop.old", filePaths = { "src/features/Shop/Shop.old.luau" } } },
				},
				{ name = "Rock", filePaths = { "assets/Rock.rbxm" } },
			},
		},
	},
}

describe("the files of the scripts", function()
	it("finds a script by its full name", function()
		expect(map.find(TREE, "ServerScriptService.Shop")).toBe("src/features/Shop/init.luau")
	end)

	it("finds a name that has a dot", function()
		expect(map.find(TREE, "ServerScriptService.Shop.Shop.old")).toBe("src/features/Shop/Shop.old.luau")
	end)

	it("skips what is not a script, and what is not there", function()
		expect(map.find(TREE, "ServerScriptService.Rock")).toBe(nil)
		expect(map.find(TREE, "ServerScriptService.Sho")).toBe(nil)
		expect(map.find(TREE, "Workspace.Shop")).toBe(nil)
	end)
end)
