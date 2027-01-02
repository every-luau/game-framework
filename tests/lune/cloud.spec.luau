--!strict

local serde = require("@lune/serde")

local Lest = require("@lest")
local auto = require("../../src/automations/core/auto")
local codegen = require("../../src/automations/core/codegen")
local import = require("../../src/automations/commands/import")
local lock = require("../../src/automations/core/lock")
local manifest = require("../../src/automations/core/manifest")
local plan = require("../../src/automations/core/plan")
local project = require("../../src/automations/core/project")
local sync = require("../../src/automations/commands/sync")

local describe, it, expect = Lest.describe, Lest.it, Lest.expect

local GAME = [[
[experience]
universe = 7

[env.test]
universe = 8

[passes.vip]
name = "VIP"
price = 99

[products.coins]
name = "Coins"
description = "1,000 of them"
price = 49
gives = { coins = 1000 }

[configs.Health]
description = "Of the boss"
value = 100
]]

--- Roblox, in memory. `log` has what was asked to change.
local function fake_roblox(): (any, any)
	local state = { passes = {}, products = {}, configs = nil :: any, draft = nil :: any, badges = {}, free = 5, log = {}, next_id = 100, versions = {} }

	local function fields(request: any): { [string]: string }
		local read = {}
		for _, part in request.form do
			read[part.name] = part.value
		end

		return read
	end

	local function answer(item: any, id_field: string): any
		return {
			[id_field] = item.id,
			name = item.name,
			description = item.description,
			isForSale = item.isForSale == "true",
			isManagedPricingEnabled = item.isManagedPricingEnabled == "true",
			priceInformation = { defaultPriceInRobux = tonumber(item.price) },
		}
	end

	local function send(request: any): any
		if request.method ~= "GET" then
			table.insert(state.log, `{request.method} {request.path}`)
		end

		if request.path == "/cloud/v2/universes/7" then
			return { rootPlace = "universes/7/places/70" }
		elseif string.find(request.path, "/place-version-history-api", 1, true) then
			local place = tonumber(string.match(request.path, "/v1/(%d+)/")) :: number
			local version = state.versions[place]
			return { placeVersions = if version then { { version = tostring(version), isPublished = true } } else {} }
		end

		if string.find(request.path, "free-badges-quota", 1, true) then
			return state.free
		elseif request.path == "/v1/badges/metadata" then
			return { badgeCreationPrice = 100 }
		elseif string.find(request.path, "badges", 1, true) then
			if request.method == "GET" then
				local list = {}
				for _, badge in state.badges do
					table.insert(list, badge)
				end

				return { data = list }
			elseif request.method == "POST" then
				local sent = fields(request)
				local id = state.next_id + 1
				state.next_id = id
				state.badges[id] = {
					id = id,
					name = sent.name,
					description = sent.description,
					enabled = sent.isActive == "true",
					cost = sent.expectedCost,
				}
				return { id = id }
			end

			local badge = state.badges[tonumber(string.match(request.path, "(%d+)$")) :: number]
			for name, value in request.json do
				badge[name] = value
			end

			return {}
		end

		if string.find(request.path, "/creator-configs", 1, true) then
			if string.find(request.path, "overwrite", 1, true) then
				state.draft = request.json.entries
				return { draftHash = "hash" }
			elseif string.find(request.path, "/publish", 1, true) then
				state.configs, state.draft = state.draft, nil
				return {}
			elseif string.find(request.path, "/draft", 1, true) then
				return if state.draft then { entries = state.draft, draftHash = "old" } else nil
			end

			if not state.configs and not request.missing_ok then
				error("404: no published configuration yet", 0)
			end

			return if state.configs then { entries = state.configs } else nil
		end

		local passes = string.find(request.path, "game%-passes/v1") ~= nil
		local items = if passes then state.passes else state.products
		local id_field = if passes then "gamePassId" else "productId"

		if request.method == "GET" then
			local list = {}
			for _, item in items do
				table.insert(list, answer(item, id_field))
			end

			return { [if passes then "gamePasses" else "developerProducts"] = list }
		elseif request.method == "POST" then
			local item: any = fields(request)
			state.next_id += 1
			item.id = state.next_id
			items[item.id] = item
			return answer(item, id_field)
		end

		local item = items[tonumber(string.match(request.path, "(%d+)$")) :: number]
		for name, value in fields(request) do
			item[name] = value
		end

		return {}
	end

	return state, send
end

local function run_sync(text: string, known: any, send: any): project.Project
	local self = project.new(manifest.parse(text, nil), known, send)
	sync.apply(self, project.plan(self), { save = function() end })
	return self
end

local function actions(steps: { any }): string
	local names = {}
	for _, step in steps do
		table.insert(names, `{step.key}:{step.action}`)
	end

	return table.concat(names, " ")
end

local function fails(text: string, with: string)
	local ok, why = pcall(manifest.parse, text, nil)
	expect(ok).toBe(false)
	expect(string.find(tostring(why), with, 1, true) ~= nil).toBe(true)
end

describe("manifest", function()
	it("reads an environment", function()
		expect(manifest.parse(GAME).universe).toBe(7)
		expect(manifest.parse(GAME, "test").universe).toBe(8)
	end)

	it("refuses mistakes, and says where", function()
		fails("[passes.vip]\nprice = 5", "passes.vip needs a name")
		fails('[passes.vip]\nname = "a"\ncost = 5', 'unknown field "cost"')
		fails('[passes.vip]\nname = "a"\nprice = 0', "passes.vip.price")
		fails('[passes.vip]\nname = "a"\ngives = { coins = 5 }', 'unknown field "gives"')
		fails('[products.a]\nname = "a"\ngives = { coins = "5" }', "products.a.gives.coins")
		fails('[products.a]\nname = "a"\n[products.b]\nname = "a"', "same name")
		fails("[configs.A]\nvalue = {}", "configs.A.value is empty")
		fails('[passes.vip]\nname = "a"\nicon = "nowhere.png"', "there is no file")
		fails("[product.a]", 'unknown field "product"')
	end)
end)

describe("lock", function()
	it("comes back the same, with its keys sorted", function()
		local known: any = { assets = { b = { id = 2, hash = "y" }, a = { id = 1, hash = "x" } }, envs = {} }
		local text = lock.render(known)

		expect(lock.render(lock.parse(text))).toBe(text)
		expect((string.find(text, '"a"', 1, true) :: number) < (string.find(text, '"b"', 1, true) :: number)).toBe(true)
	end)
end)

describe("plan of the assets", function()
	local function only_models(kind: string?): boolean
		return kind == "Model"
	end

	local function diff(wanted: { any }, known: any): string
		return actions(plan.assets(wanted, known, only_models))
	end

	it("keeps, creates and removes", function()
		local known = { a = { id = 1, hash = "1", kind = "Image" }, old = { id = 2, hash = "2", kind = "Image" } }
		local wanted = { { key = "a", hash = "1", kind = "Image" }, { key = "b", hash = "3", kind = "Image" } }

		expect(diff(wanted, known)).toBe("a:keep b:create old:remove")
	end)

	it("follows a renamed file, and uploads twins once", function()
		local known = { old = { id = 1, hash = "1", kind = "Image" } }
		local wanted = {
			{ key = "new", hash = "1", kind = "Image" },
			{ key = "x", hash = "2", kind = "Image" },
			{ key = "y", hash = "2", kind = "Image" },
		}

		expect(diff(wanted, known)).toBe("new:move x:create y:share")
	end)

	it("only updates a model that is alone on its id", function()
		local wanted = { { key = "a", hash = "2", kind = "Model" }, { key = "b", hash = "1", kind = "Model" } }
		local alone = { a = { id = 1, hash = "1", kind = "Model" }, b = { id = 2, hash = "1", kind = "Model" } }
		local shared = { a = { id = 1, hash = "1", kind = "Model" }, b = { id = 1, hash = "1", kind = "Model" } }

		expect(diff(wanted, alone)).toBe("a:update b:keep")
		expect(diff(wanted, shared)).toBe("a:replace b:keep")
		expect(diff({ { key = "a", hash = "2", kind = "Image" } }, { a = { id = 1, hash = "1", kind = "Image" } })).toBe(
			"a:replace"
		)
	end)
end)

describe("sync", function()
	it("creates everything once", function()
		local roblox, send = fake_roblox()
		local self = run_sync(GAME, lock.parse("{}"), send)

		expect(roblox.products[self.env.products.coins.id].name).toBe("Coins")
		expect(roblox.configs.Health).toBe(100)

		local again = project.new(self.manifest, lock.parse(lock.render(self.lock)), send)
		expect(project.changes(project.plan(again))).toBe(0)
	end)

	it("puts back what was changed on the website", function()
		local roblox, send = fake_roblox()
		local self = run_sync(GAME, lock.parse("{}"), send)
		roblox.passes[self.env.passes.vip.id].price = "5"

		expect(actions(project.plan(self).passes)).toBe("vip:update")
		run_sync(GAME, self.lock, send)
		expect(roblox.passes[self.env.passes.vip.id].price).toBe("99")
	end)

	it("leaves a live config as it is on the website", function()
		local text = `{GAME}\n[configs.Closed]\nvalue = false\nlive = true\n`
		local roblox, send = fake_roblox()
		local self = run_sync(text, lock.parse("{}"), send)
		expect(roblox.configs.Closed).toBe(false)

		roblox.configs = { Closed = true, Health = 5 }
		expect(#(project.plan(self).configs :: any)).toBe(1)

		run_sync(text, self.lock, send)
		expect(roblox.configs.Closed).toBe(true)
		expect(roblox.configs.Health).toBe(100)
	end)

	it("takes over an item made by hand", function()
		local roblox, send = fake_roblox()
		roblox.passes[5] = { id = 5, name = "VIP", description = "", isForSale = "true", price = "10" }
		local self = run_sync(GAME, lock.parse("{}"), send)

		expect(self.env.passes.vip.id).toBe(5)
		expect(roblox.passes[5].price).toBe("99")
	end)

	it("takes a removed item off sale", function()
		local roblox, send = fake_roblox()
		local self = run_sync(GAME, lock.parse("{}"), send)
		local id = self.env.passes.vip.id

		run_sync((string.gsub(GAME, "%[passes.-\n\n", "")), self.lock, send)
		expect(roblox.passes[id].isForSale).toBe("false")
		expect(self.env.passes.vip).toBe(nil)
	end)

	it("sees a draft nobody published", function()
		local roblox, send = fake_roblox()
		local self = run_sync(GAME, lock.parse("{}"), send)
		roblox.draft = { Health = 1 }

		expect(#(project.plan(self).draft :: any)).toBe(1)
	end)

	it("keeps each environment apart", function()
		local _, send = fake_roblox()
		local known = lock.parse("{}")
		run_sync(GAME, known, send)

		expect(next(lock.env(known, "test").passes)).toBe(nil)
	end)
end)

describe("after_publish", function()
	local PLACES = string.gsub(GAME, "universe = 7", "universe = 7\nplaces = { arena = 71 }")

	local function vip(price: number, after: string): string
		return (string.gsub(PLACES, "price = 99", `price = {price}\nafter_publish = {after}`))
	end

	local function start(): (any, any, any, number)
		local roblox, send = fake_roblox()
		roblox.versions = { [70] = 10, [71] = 3 }
		local self = run_sync(PLACES, lock.parse("{}"), send)

		return roblox, send, self.lock, self.env.passes.vip.id
	end

	it("holds a change until the root place is published", function()
		local roblox, send, known, id = start()

		run_sync(vip(149, "true"), known, send)
		run_sync(vip(149, "true"), lock.parse(lock.render(known)), send)
		roblox.versions[71] = 4
		run_sync(vip(149, "true"), known, send)
		expect(roblox.passes[id].price).toBe("99")

		roblox.versions[70] = 11
		local self = run_sync(vip(149, "true"), known, send)
		expect(roblox.passes[id].price).toBe("149")
		expect(self.env.passes.vip.waiting).toBe(nil)
		expect(project.changes(project.plan(self))).toBe(0)
	end)

	it("waits for another place, or for all of them", function()
		local roblox, send, known, id = start()

		run_sync(vip(149, '"arena"'), known, send)
		roblox.versions[70] = 11
		run_sync(vip(149, '"arena"'), known, send)
		expect(roblox.passes[id].price).toBe("99")

		roblox.versions[71] = 4
		run_sync(vip(149, '"arena"'), known, send)
		expect(roblox.passes[id].price).toBe("149")

		run_sync(vip(199, '["root", "arena"]'), known, send)
		roblox.versions[71] = 5
		run_sync(vip(199, '["root", "arena"]'), known, send)
		expect(roblox.passes[id].price).toBe("149")

		roblox.versions[70] = 12
		run_sync(vip(199, '["root", "arena"]'), known, send)
		expect(roblox.passes[id].price).toBe("199")
	end)

	it("starts again when the change is edited or taken back", function()
		local roblox, send, known, id = start()

		run_sync(vip(149, "true"), known, send)
		roblox.versions[70] = 11
		run_sync(vip(199, "true"), known, send)
		expect(roblox.passes[id].price).toBe("99")

		run_sync(vip(99, "true"), known, send)
		roblox.versions[70] = 12
		run_sync(vip(199, "true"), known, send)
		expect(roblox.passes[id].price).toBe("99")
	end)

	it("creates a new item off sale", function()
		local roblox, send = fake_roblox()
		local self = run_sync(vip(149, "true"), lock.parse("{}"), send)
		local id = self.env.passes.vip.id
		expect(roblox.passes[id].isForSale).toBe("false")

		roblox.versions[70] = 1
		run_sync(vip(149, "true"), self.lock, send)
		expect(roblox.passes[id].isForSale).toBe("true")
		expect(roblox.passes[id].price).toBe("149")
	end)

	it("takes over an item made by hand without changing it yet", function()
		local roblox, send = fake_roblox()
		roblox.passes[5] = { id = 5, name = "VIP", description = "", isForSale = "true", price = "10" }

		local self = run_sync(vip(149, "true"), lock.parse("{}"), send)
		expect(self.env.passes.vip.id).toBe(5)
		expect(roblox.passes[5].price).toBe("10")

		roblox.versions[70] = 1
		run_sync(vip(149, "true"), self.lock, send)
		expect(roblox.passes[5].price).toBe("149")
	end)

	it("puts back a change of the website at once, and --now does not wait", function()
		local roblox, send, known, id = start()
		roblox.passes[id].price = "5"
		run_sync(vip(99, "true"), known, send)
		expect(roblox.passes[id].price).toBe("99")

		local self = project.new(manifest.parse(vip(149, "true")), known, send)
		sync.apply(self, project.plan(self, true), { save = function() end })
		expect(roblox.passes[id].price).toBe("149")
	end)

	it("does not wait for the root place once it is released, but waits for the others", function()
		local roblox, send, known, id = start()

		local function release(text: string)
			local self = project.new(manifest.parse(text), known, send)
			project.release(self, { "root" })
			sync.apply(self, project.plan(self), { save = function() end })
		end

		run_sync(vip(149, "true"), known, send)
		release(vip(149, "true"))
		expect(roblox.passes[id].price).toBe("149")

		run_sync(vip(199, '["root", "arena"]'), known, send)
		release(vip(199, '["root", "arena"]'))
		expect(roblox.passes[id].price).toBe("149")

		roblox.versions[71] = 4
		release(vip(199, '["root", "arena"]'))
		expect(roblox.passes[id].price).toBe("199")
	end)

	it("waits by itself, and only does what was held", function()
		local roblox, send, known, id = start()
		local self = run_sync(vip(149, "true"), known, send)
		local coins = self.env.products.coins.id
		local pauses = 0

		sync.wait(function()
			return project.new(self.manifest, known, send)
		end, { save = function() end }, function()
			pauses += 1
			roblox.products[coins].price = "1"

			if pauses == 2 then
				roblox.versions[70] = 11
			end
		end)

		expect(pauses).toBe(2)
		expect(roblox.passes[id].price).toBe("149")
		expect(roblox.products[coins].price).toBe("1")
	end)

	it("refuses a place that is not listed", function()
		fails(vip(149, '"lobby"'), 'no place "lobby"')
		fails(vip(149, "[]"), "passes.vip.after_publish")
		fails("[experience]\nplaces = { root = 5 }", "experience.places.root")
	end)
end)

describe("auto sync", function()
	local function save(before: string, after: string, known: any, send: any): (project.Project, { string })
		local self = project.new(manifest.parse(after), known, send)
		local edited = auto.edited(manifest.parse(before), self.manifest)
		local planned, left = auto.narrow(project.plan(self), edited, project.published_configs(self))
		sync.apply(self, planned, { save = function() end })

		return self, left
	end

	it("sends what was edited, and leaves the changes of the website", function()
		local roblox, send = fake_roblox()
		local self = run_sync(GAME, lock.parse("{}"), send)
		local vip, coins = self.env.passes.vip.id, self.env.products.coins.id

		roblox.passes[vip].price = "5"
		roblox.configs.Health = 1
		roblox.configs.Website = true

		local after = string.gsub(GAME, "price = 49", "price = 59") .. "\n[configs.Speed]\nvalue = 16\n"
		local _, left = save(GAME, after, self.lock, send)

		expect(#left).toBe(0)
		expect(roblox.products[coins].price).toBe("59")
		expect(roblox.passes[vip].price).toBe("5")
		expect(roblox.configs.Speed).toBe(16)
		expect(roblox.configs.Health).toBe(1)
		expect(roblox.configs.Website).toBe(true)
	end)

	it("sends nothing when nothing was edited", function()
		local roblox, send = fake_roblox()
		local self = run_sync(GAME, lock.parse("{}"), send)
		roblox.configs.Health = 1
		table.clear(roblox.log)

		save(GAME, GAME, self.lock, send)
		expect(#roblox.log).toBe(0)
	end)

	it("takes nothing away, pays nothing, and says so", function()
		local roblox, send = fake_roblox()
		local self = run_sync(GAME, lock.parse("{}"), send)
		local vip = self.env.passes.vip.id
		roblox.free = 0
		table.clear(roblox.log)

		local after = '[experience]\nuniverse = 7\n[settings]\nuse_robux = true\n[badges.a]\nname = "A"\n'
		local again, left = save(GAME, after, self.lock, send)

		expect(#left).toBe(4)
		expect(#roblox.log).toBe(0)
		expect(again.env.passes.vip.id).toBe(vip)
		expect(roblox.passes[vip].isForSale).toBe("true")
	end)

	it("keeps a draft of the Creator Hub", function()
		local roblox, send = fake_roblox()
		local self = run_sync(GAME, lock.parse("{}"), send)
		roblox.draft = { Health = 7 }

		local _, left = save(GAME, (string.gsub(GAME, "value = 100", "value = 200")), self.lock, send)
		expect(#left).toBe(1)
		expect(roblox.draft.Health).toBe(7)
		expect(roblox.configs.Health).toBe(100)
	end)

	it("is off by default, and only takes a game it knows", function()
		expect(manifest.parse(GAME).auto_sync).toBe(nil)
		expect(manifest.parse(`{GAME}\n[settings]\nauto_sync = true`).auto_sync).toBe("main")
		expect(manifest.parse(`{GAME}\n[settings]\nauto_sync = "test"`).auto_sync).toBe("test")
		expect(manifest.parse(`{GAME}\n[settings]\nauto_sync = true`, "test").auto_sync).toBe("test")
		expect(manifest.parse(`{GAME}\n[settings]\nauto_sync = "prod"`, "test").auto_sync).toBe("main")
		fails(`{GAME}\n[settings]\nauto_sync = "arena"`, "settings.auto_sync")
	end)
end)

describe("badges", function()
	local BADGES = '[experience]\nuniverse = 7\n[badges.a]\nname = "A"\n[badges.b]\nname = "B"\n'
	local RICH = `{BADGES}[settings]\nuse_robux = true\n`

	it("makes the free ones, and leaves the rest for another day", function()
		local roblox, send = fake_roblox()
		roblox.free = 1

		local self = run_sync(BADGES, lock.parse("{}"), send)
		expect(roblox.badges[self.env.badges.a.id].cost).toBe("0")
		expect(self.env.badges.b).toBe(nil)

		roblox.free = 0
		expect(actions(project.plan(self).badges)).toBe("a:keep b:limit")
		expect(project.changes(project.plan(self))).toBe(0)

		roblox.free = 5
		run_sync(BADGES, self.lock, send)
		expect(roblox.badges[self.env.badges.b.id].cost).toBe("0")
	end)

	it("pays only with use_robux, and only past the free ones", function()
		local roblox, send = fake_roblox()
		roblox.free = 1

		local self = run_sync(RICH, lock.parse("{}"), send)
		expect(roblox.badges[self.env.badges.a.id].cost).toBe("0")
		expect(roblox.badges[self.env.badges.b.id].cost).toBe("100")
	end)

	it("takes over, updates and disables", function()
		local roblox, send = fake_roblox()
		roblox.badges[5] = { id = 5, name = "A", description = "old", enabled = false }

		local self = run_sync(BADGES, lock.parse("{}"), send)
		expect(self.env.badges.a.id).toBe(5)
		expect(roblox.badges[5].enabled).toBe(true)
		expect(project.changes(project.plan(self))).toBe(0)

		run_sync("[experience]\nuniverse = 7", self.lock, send)
		expect(roblox.badges[5].enabled).toBe(false)
		expect(self.env.badges.a).toBe(nil)
	end)

	it("refuses mistakes", function()
		fails("[badges.a]\ndescription = 'x'", "badges.a needs a name")
		fails("[badges.a]\nname = 'x'\nprice = 5", 'unknown field "price"')
		fails("[settings]\nuse_robux = 1", "settings.use_robux")
	end)
end)

describe("import", function()
	it("adds what is missing, in a file that reads back", function()
		local roblox, send = fake_roblox()
		roblox.products[9] = { id = 9, name = "2x \"Luck\"!", description = "a\nb", isForSale = "true", price = "25" }
		roblox.products[10] = { id = 10, name = "Old", description = "", isForSale = "false" }
		roblox.configs = { Drops = { rare = 0.5, names = { "a", "b" } } }

		local self = project.new(manifest.parse(GAME), lock.parse("{}"), send)
		local text = import.collect(self)
		local read = manifest.parse(GAME .. text)

		expect(read.products.item_2x_luck.name).toBe('2x "Luck"!')
		expect(read.products.item_2x_luck.description).toBe("a\nb")
		expect(serde.encode("json", read.configs.Drops.value.names)).toBe('["a","b"]')
		expect(self.env.products.item_2x_luck.id).toBe(9)
		expect(string.find(text, "Old", 1, true)).toBe(nil)
		expect(#roblox.log).toBe(0)
	end)
end)

describe("codegen", function()
	it("has the ids of every environment", function()
		local known = lock.parse('{"envs":{"test":{"passes":{"vip":{"id":55,"hash":""}}}}}')
		local text = codegen.products(manifest.parse(GAME), known)

		expect(string.find(text, "[8] = { -- test\n\t\t[\"passes.vip\"] = 55", 1, true) ~= nil).toBe(true)
	end)

	it("names the environments that are not the main one", function()
		local text = codegen.products(manifest.parse(GAME), lock.parse("{}"))

		expect(string.find(text, 'ENVIRONMENTS: { [number]: string } = {\n\t[8] = "test",\n}', 1, true) ~= nil).toBe(true)
		expect(string.find(text, 'environment = ENVIRONMENTS[game.GameId] or "main"', 1, true) ~= nil).toBe(true)
	end)

	it("has the places of every environment, by their name", function()
		local text = codegen.products(
			manifest.parse('[experience]\nuniverse = 7\nplaces = { arena = 71, lobby = 70 }\n[env.test]\nuniverse = 8\nplaces = { arena = 81, lobby = 80 }'),
			lock.parse("{}")
		)

		expect(string.find(text, "[8] = {\n\t\tarena = 81,\n\t\tlobby = 80,\n\t}, -- test", 1, true) ~= nil).toBe(true)
		expect(string.find(text, "places = PLACES[game.GameId] or PLACES[7]", 1, true) ~= nil).toBe(true)
		expect(string.find(text, 'arena = places["arena"],', 1, true) ~= nil).toBe(true)
		expect(string.find(codegen.products(manifest.parse(GAME), lock.parse("{}")), "PLACES", 1, true)).toBe(nil)
	end)

	it("has no ids for a game that sells nothing", function()
		local text = codegen.products(manifest.parse("[experience]\nuniverse = 1"), lock.parse("{}"))

		expect(string.find(text, "IDS", 1, true)).toBe(nil)
		expect(string.find(text, "ids", 1, true)).toBe(nil)
	end)

	it("names assets by their path", function()
		local wanted = manifest.parse('[assets]\npaths = ["assets"]')
		local known = lock.parse('{"assets":{"assets/icons/coin-2.png":{"id":3,"hash":""},"other/a.png":{"id":4,"hash":""}}}')
		local text = codegen.assets(wanted, known) :: string

		expect(string.find(text, 'coin_2 = "rbxassetid://3"', 1, true) ~= nil).toBe(true)
		expect(string.find(text, "other", 1, true)).toBe(nil)
	end)
end)

return nil
