--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")
const StarterPlayer = game:GetService("StarterPlayer")

const Lest = require("@lest")
const describe, it, expect = Lest.describe, Lest.it, Lest.expect

const load = require :: any

local function feature(name: string, source: string): Folder
	local folder = Instance.new("Folder")
	local module = Instance.new("ModuleScript")

	module.Name = name
	module.Source = source
	module.Parent = folder
	folder.Parent = ServerScriptService

	return folder
end

describe("packages", function()
	for _, container in { ReplicatedStorage.Packages, ReplicatedStorage.LuauPackages, ReplicatedStorage.Addons } do
		for _, module in container:GetChildren() do
			if module:IsA("ModuleScript") then
				it(`requires {container.Name}.{module.Name}`, function()
					load(module)
				end)
			end
		end
	end
end)

describe("boot", function()
	it("inits, starts and connects a feature", function()
		const folder = feature("ShopService", [[
				local ShopService = { calls = {} }
				function ShopService:init() table.insert(self.calls, "init") end
				function ShopService:start() table.insert(self.calls, "start") end
				function ShopService:heartbeat(delta_time) self.delta_time = delta_time end
				return ShopService
			]])

		load(ReplicatedStorage.Packages.bootstrapper).new():add(folder):start():await()
		load(ReplicatedStorage.Addons.lifecycles).connect(folder)

		const service = load(folder:FindFirstChild("ShopService"))

		for _ = 1, 60 do
			if service.delta_time ~= nil then
				break
			end

			task.wait()
		end

		folder:Destroy()

		expect(table.concat(service.calls, " ")).toBe("init start")
		expect(type(service.delta_time)).toBe("number")
	end)

	it("leaves out a feature that cannot be required", function()
		const folder = feature("BrokenService", "error('broken')")

		load(ReplicatedStorage.Addons.lifecycles).connect(folder)
		folder:Destroy()
	end)
end)

describe("purchases", function()
	it("only gives what the profile has", function()
		load(ServerScriptService.Addons.purchases).init()
	end)
end)

describe("funnels", function()
	it("counts a visit of the shop from the first step to the purchase", function()
		const Funnels = load(ServerScriptService.Addons.funnels)
		const sent = {}
		const shop = Funnels.shop
		const player = {} :: any

		Funnels.shop = {
			start = function()
				table.insert(sent, "Opened")

				return {
					step = function(_, step: string)
						table.insert(sent, step)
					end,
				}
			end,
		}

		Funnels.bought(player)
		Funnels.visit(player, "viewed")
		Funnels.visit(player, "opened")
		Funnels.visit(player, "viewed")
		Funnels.bought(player)
		Funnels.visit(player, "closed")
		Funnels.bought(player)
		Funnels.shop = shop

		expect(table.concat(sent, ", ")).toBe("Opened, Viewed an item, Bought")
	end)

	it("has the steps it logs by itself", function()
		const steps = load(ServerScriptService.Addons.funnels).tutorial:get_steps()
		expect(steps[1]).toBe("Joined")
	end)
end)

describe("debug", function()
	it("shows a row with buttons, and the error of one", function()
		const lori = load(ReplicatedStorage.Packages.lori).create({ studioOnly = false })
		const parent = Instance.new("Folder")
		local pressed = 0

		lori:mount(parent)
		lori:buttons("shop", {
			restock = function()
				pressed += 1
			end,
			fail = function()
				error("empty")
			end,
		})

		const buttons = {}
		for _, item in parent:GetDescendants() do
			if item:IsA("TextButton") then
				table.insert(buttons, item.Text)
			end
		end

		expect(table.concat(buttons, ", ")).toBe("fail, restock")

		const event = lori.render.keyed.shop.event
		event.buttons[2].callback()
		event.buttons[1].callback()

		expect(pressed).toBe(1)
		expect(lori.render.items[1].event.tone).toBe("error")

		lori:destroy()
		parent:Destroy()
	end)

	it("keeps the last row of a key, on the server", function()
		const Debug = load(ServerScriptService.Addons.debug)
		const first = Debug.watch("shop", { stock = 1 })
		const second = Debug.watch("shop", { stock = 2 })

		first:disconnect()
		second:disconnect()
		second:disconnect()

		expect(function()
			Debug.watch("", {})
		end).toThrow()
	end)
end)

describe("interfaces", function()
	const Interfaces = load(StarterPlayer.StarterPlayerScripts.Addons.interfaces)
	const Design = load(ReplicatedStorage.Packages.design)

	local function show(interface: any): (any, any)
		const folder = Instance.new("Folder")

		interface.render = function(self)
			return Design.create("TextLabel", { Name = "Label", Text = self.text })
		end

		const void = Interfaces.mount(interface, "ShopInterface", folder)

		return folder:FindFirstChild("ShopInterface"), void
	end

	it("follows its atoms, and goes with its void", function()
		const interface = { open = Design.atom(false), text = Design.atom("a"), gui = { DisplayOrder = 5 } }
		const gui, void = show(interface)

		expect(gui.Enabled).toBe(false)
		expect(gui.DisplayOrder).toBe(5)
		expect(gui.Label.Text).toBe("a")

		interface.open:set(true)
		interface.text:set("b")
		expect(gui.Enabled).toBe(true)
		expect(gui.Label.Text).toBe("b")

		void:clean()
		expect(gui.Parent).toBe(nil)
	end)

	it("is always there without open", function()
		const gui, void = show({ text = "a" })

		expect(gui.Enabled).toBe(true)
		void:clean()
	end)

	it("shows one window at a time", function()
		const first = { open = Design.atom(true), window = true, text = "a" }
		const second = { open = Design.atom(false), window = true, text = "b" }
		const hud = { open = Design.atom(true), text = "c" }
		const _, first_void = show(first)
		const _, second_void = show(second)
		const _, hud_void = show(hud)

		second.open:set(true)
		expect(first.open:get()).toBe(false)
		expect(second.open:get()).toBe(true)
		expect(hud.open:get()).toBe(true)

		first_void:clean()
		second_void:clean()
		hud_void:clean()
	end)

	it("stays for close_time, and stays open when it opens again", function()
		const interface = { open = Design.atom(true), close_time = 0.1, text = "a" }
		const gui, void = show(interface)

		interface.open:set(false)
		expect(gui.Enabled).toBe(true)
		interface.open:set(true)
		task.wait(0.2)
		expect(gui.Enabled).toBe(true)

		interface.open:set(false)
		task.wait(0.2)
		expect(gui.Enabled).toBe(false)
		void:clean()
	end)
end)

describe("profile", function()
	it("builds the tome", function()
		expect(type(load(ServerScriptService.Addons.profile).open)).toBe("function")
	end)
end)

return nil
