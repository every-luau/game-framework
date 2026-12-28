--!strict

local fs = require("@lune/fs")

local Lest = require("@lest")
local fill = require("../../src/automations/core/fill")
local key = require("../../src/automations/core/key")
local manifest = require("../../src/automations/core/manifest")

local describe, it, expect = Lest.describe, Lest.it, Lest.expect

describe("setup", function()
	it("fills cloud.toml, and leaves the test game alone", function()
		local text = "[experience]\n# help\nuniverse = 0\n# repository = \"owner/name\"\n\n[env.test]\nuniverse = 0\n"
		local filled = fill.repository(fill.universe(text, 55), "me/my.game")

		expect(manifest.parse(filled).universe).toBe(55)
		expect(manifest.parse(filled).repository).toBe("me/my.game")
		expect(manifest.parse(filled, "test").universe).toBe(0)
		expect(string.find(filled, "# help", 1, true) ~= nil).toBe(true)
	end)

	it("adds the repository when its line is gone, and keeps Windows line ends", function()
		local text = "[experience]\r\nuniverse = 0\r\n"
		expect(manifest.parse(fill.repository(text, "me/game")).repository).toBe("me/game")
		expect(fill.universe(text, 5)).toBe("[experience]\r\nuniverse = 5\r\n")
	end)

	it("fits the real files", function()
		local cloud = fill.repository(fill.universe(fs.readFile("cloud.toml"), 7), "a/b")
		expect(manifest.parse(cloud).universe).toBe(7)
		expect(manifest.parse(cloud).repository).toBe("a/b")
		expect(string.find(fill.name(fs.readFile("default.rogen.json"), 'My "Game"'), '"name": "My \\"Game\\"",', 1, true) ~= nil).toBe(true)
	end)

	it("reads a repository from any link", function()
		for _, url in { "https://github.com/me/my.game.git", "git@github.com:me/my.game.git\n", "me/my.game", "https://github.com/me/my.game/releases" } do
			expect(fill.repository_of(url)).toBe("me/my.game")
		end

		expect(fill.repository_of("game")).toBe(nil)
	end)

	it("makes the link of a key for the game and its owner", function()
		local link = key.link(55, 7)
		expect(string.find(link, "?prefill=1&scope=game-pass%3A55%3Aread%2Cwrite&", 1, true) ~= nil).toBe(true)
		expect(string.find(link, "scope=asset%3AG7%3Aread%2Cwrite", 1, true) ~= nil).toBe(true)
		expect(string.find(link, "scope=legacy-asset%3A%3Amanage", 1, true) ~= nil).toBe(true)
		expect(string.find(key.link(55), "scope=asset%3AU%3Aread%2Cwrite", 1, true) ~= nil).toBe(true)
	end)
end)
