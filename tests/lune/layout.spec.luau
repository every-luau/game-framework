--!strict

local Lest = require("@lest")
local environment = require("../../src/automations/core/environment")
local fill = require("../../src/automations/core/fill")
local layout = require("../../src/automations/core/layout")
local manifest = require("../../src/automations/core/manifest")
local places = require("../../src/automations/roblox/places")
local ship = require("../../src/automations/core/ship")

local describe, it, expect = Lest.describe, Lest.it, Lest.expect

local CLOUD = "[experience]\nuniverse = 7\nplaces = { lobby = 70, arena = 80 }\n"

local function send(request: any): any
	return { rootPlace = "universes/7/places/70", path = request.path }
end

describe("places", function()
	it("builds one project for a game of one place, and one for each named place", function()
		local alone = layout.places(manifest.parse("[experience]\nuniverse = 7\n"))
		expect(#alone).toBe(1)
		expect(alone[1].build).toBe("game.rbxl")

		local both = layout.places(manifest.parse(CLOUD))
		expect(both[1].project).toBe(".places/arena.project.json")
		expect(both[2].name).toBe("lobby")
		expect(layout.pick(both, { "lobby" })[1].name).toBe("lobby")
		expect((pcall(layout.pick, both, { "shop" }))).toBe(false)
	end)

	it("gives a place the framework, common and its own folder", function()
		local default = { name = "x", tree = { A = { ["$path"] = "src/addons" }, B = { ["$path"] = { optional = "src/b" } } } }
		local config = layout.config(default, "arena", { 80, 90 })

		expect(table.concat(config.sourcePaths, " ")).toBe("../src/features/common ../src/features/arena")
		expect(table.concat(config.servePlaceIds, " ")).toBe("80 90")
		expect(config.tree.A["$path"]).toBe("../dist/src/addons")
		expect(config.tree.B["$path"].optional).toBe("../dist/src/b")
		expect(default.tree.A["$path"]).toBe("src/addons")
	end)

	it("lets Rojo connect to the place of each environment", function()
		local wanted = manifest.parse(`{CLOUD}\n[env.ana]\nuniverse = 8\nplaces = \{ lobby = 71, arena = 81 }\n[env.empty]\nuniverse = 0\n`)

		expect(table.concat(layout.ids(wanted, "lobby"), " ")).toBe("71 70")
		expect(table.concat(environment.names(wanted), " ")).toBe("prod ana")
		expect(manifest.parse(CLOUD, "prod").env).toBe("main")
	end)

	it("takes the environment out of the arguments", function()
		local rest, env = environment.split({ "lobby", "--env", "ana", "arena" })
		expect(table.concat(rest, " ")).toBe("lobby arena")
		expect(env).toBe("ana")
		expect((pcall(environment.split, { "--env" }))).toBe(false)
	end)

	it("lists the folders in default.rogen.json, and changes nothing else", function()
		local text = '{\n\t"name": "x",\n\t"sourcePaths": [\n\t\t"old"\n\t],\n\t"routes": {}\n}'
		local edited = layout.set_sources(text, layout.sources({}))

		expect(edited).toBe('{\n\t"name": "x",\n\t"sourcePaths": [\n\t\t"src/features"\n\t],\n\t"routes": {}\n}')
		expect(layout.set_sources(edited, layout.sources({}))).toBe(edited)
	end)

	it("finds what would break in the game", function()
		local names = { "arena", "lobby" }
		local function problems(folders: { string }, code: { [string]: string }): string
			return table.concat(layout.problems(names, folders, code), "\n")
		end

		expect(problems({ "arena", "common" }, {
			["common/Shop/ShopService.luau"] = 'require("@features/common/Shop/ShopConstants")',
			["arena/Race/RaceService.luau"] = 'require("@features/common/Shop/ShopConstants") require("@features/arena/Race/X")',
		})).toBe("")

		for _, wrong in {
			problems({ "Shop" }, {}),
			problems({ "garage" }, {}),
			problems({}, { ["Shop.luau"] = "" }),
			problems({}, { ["common/A/A.luau"] = 'require("@features/arena/Race/Race")' }),
			problems({}, { ["lobby/A/A.luau"] = 'require("@features/arena/Race/Race")' }),
			problems({}, { ["lobby/A/A.luau"] = 'require("@features/Shop/ShopConstants")' }),
			problems({}, { ["common/A/A.luau"] = "", ["lobby/A/A.luau"] = "" }),
		} do
			expect(wrong ~= "").toBe(true)
		end
	end)

	it("keeps the features right in src/features for a game of one place", function()
		expect(#layout.problems({}, { "Shop" }, { ["Shop/Shop.luau"] = 'require("@features/Pets/Pets")' })).toBe(0)
		expect(#layout.problems({}, { "common" }, {})).toBe(1)
		expect(layout.to_common('require("@features/Pets/Pets") -- "@pkg/x"')).toBe('require("@features/common/Pets/Pets") -- "@pkg/x"')
	end)

	it("refuses what a provider may not have yet", function()
		local function count(text: string): number
			return #layout.provider_problems({ ["Load/LoadProvider.luau"] = text })
		end

		expect(count('require("@pkg/signal") require("@features/common/Intro/IntroProvider")')).toBe(0)
		expect(count('require("@addons/client/interface")')).toBe(1)
		expect(count('require("@features/Load/LoadInterface")')).toBe(1)
		expect(#layout.provider_problems({ ["Load/LoadController.luau"] = 'require("@features/Load/LoadInterface")' })).toBe(0)
	end)

	it("knows where players start, and puts it last", function()
		local targets = places.targets(send, manifest.parse(CLOUD))
		expect(targets[2].root).toBe(true)
		expect(places.pick(targets, { "root" })[1].name).toBe("lobby")
		expect(ship.names(ship.root_last(targets))).toBe("arena,lobby,root")
		expect((pcall(places.targets, send, manifest.parse("[experience]\nuniverse = 7\nplaces = { arena = 80 }")))).toBe(false)
	end)

	it("writes the places of the game, and leaves the test game alone", function()
		local text = "[experience]\nuniverse = 7\n\n# places = { lobby = 0 }\n\n[env.test]\nuniverse = 8\nplaces = { arena = 9 }\n"
		local filled = fill.places(text, { lobby = 70, arena = 80 })

		expect(manifest.parse(filled).places.arena).toBe(80)
		expect(manifest.parse(filled, "test").places.arena).toBe(9)
		expect(string.find(filled, "#", 1, true)).toBe(nil)
		expect(manifest.parse(fill.places(filled, { lobby = 1 })).places.lobby).toBe(1)
		expect(manifest.parse(fill.places("[experience]\nuniverse = 7\n\n[env.test]\nuniverse = 8\n", { lobby = 70 })).places.lobby).toBe(70)
	end)
end)
