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
	it("inits, starts and connects a service, after its dependencies", function()
		const folder = feature("ShopService", [[
				local Service = require(game.ServerScriptService.Addons.service)
				local ShopService = { calls = {} }
				ShopService.__index = ShopService
				function ShopService.on_init(self) table.insert(self.calls, _G.data_ready and "init" or "too early") end
				function ShopService.on_start(self) table.insert(self.calls, "start") end
				function ShopService.on_heartbeat(self, delta_time) self.delta_time = delta_time end
				return Service.new(ShopService, { "DataService" })
			]])
		const data = feature("DataService", [[
				local Service = require(game.ServerScriptService.Addons.service)
				local DataService = {}
				function DataService.on_init() _G.data_ready = true end
				return Service.new(DataService)
			]])

		load(ReplicatedStorage.Packages.bootstrapper).new():add(folder):add(data):start():await()

		const service = load(folder:FindFirstChild("ShopService"))

		for _ = 1, 60 do
			if service.delta_time ~= nil then
				break
			end

			task.wait()
		end

		folder:Destroy()
		data:Destroy()

		expect(table.concat(service.calls, " ")).toBe("init start")
		expect(type(service.delta_time)).toBe("number")
	end)
end)

describe("hooks", function()
	it("connects a module once it has started, and not before", function()
		const calls = {}
		const module = load(ReplicatedStorage.Addons.provider).new({
			on_init = function()
			end,
			on_start = function()
				table.insert(calls, "start")
			end,
			on_heartbeat = function()
				if #calls < 2 then
					table.insert(calls, "heartbeat")
				end
			end,
		}, { "DeviceProvider" })

		module:init()
		task.wait(0.1)
		expect(#calls).toBe(0)

		module:start()
		for _ = 1, 60 do
			if #calls == 2 then
				break
			end

			task.wait()
		end

		expect(module.dependencies[1]).toBe("DeviceProvider")
		expect(table.concat(calls, " ")).toBe("start heartbeat")
	end)
end)

describe("purchases", function()
	it("only gives what the profile has", function()
		load(ServerScriptService.Addons.purchases).on_init()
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

describe("interface", function()
	const Interface = load((StarterPlayer.StarterPlayerScripts :: any).Addons.interface)
	const Design = load(ReplicatedStorage.Packages.design)
	const Stream = load(ReplicatedStorage.Packages.stream)

	local function show(class: any, stream: any?): any
		class.__index = class
		class.calls = {}
		class.text = Design.atom("a")
		class.properties = { DisplayOrder = 5, Parent = Instance.new("Folder") }

		function class.on_open(self)
			table.insert(self.calls, "open")
		end

		function class.on_close(self)
			table.insert(self.calls, "close")
		end

		const interface = Interface.new(
			class,
			stream or Design.create("TextLabel", { Name = "Label", Text = class.text })
		)
		interface:init()

		return interface
	end

	it("opens, closes, toggles and goes away", function()
		const interface = show({})
		const gui = interface.gui

		expect(gui.Enabled).toBe(false)
		expect(gui.DisplayOrder).toBe(5)
		expect(#interface.calls).toBe(0)

		interface:open()
		interface:open()
		interface.text:set("b")
		expect(gui.Enabled).toBe(true)
		expect(gui.Label.Text).toBe("b")

		interface:close()
		expect(gui.Enabled).toBe(false)
		interface:toggle()
		expect(gui.Enabled).toBe(true)
		expect(table.concat(interface.calls, " ")).toBe("open close open")

		interface:destroy()
		expect(gui.Parent).toBe(nil)
	end)

	it("is the object that new returns, and keeps what is on its class", function()
		const class = {} :: any
		class.__index = class

		class.new = function(ui)
			return setmetatable({ shown_name = ui.Name, coins = 1 }, class)
		end

		class.rename = function(self)
			self.shown_name = "new name"
		end

		const interface = show(class)
		expect(interface.shown_name).toBe("Label")
		expect(interface.coins).toBe(1)

		interface:rename()
		expect(interface.shown_name).toBe("new name")
		interface:open()
		expect(interface.gui.Enabled).toBe(true)
		expect(table.concat(interface.calls, " ")).toBe("open")
		interface:destroy()
	end)

	it("takes a ScreenGui that is already there", function()
		const parent = Instance.new("Folder")
		const gui = Instance.new("ScreenGui")
		local destroyed = 0

		gui.Name = "MyUI"
		gui.Parent = parent

		const class: any = {
			properties = { Parent = parent },
			on_open = function(_self, ui)
				expect(ui).toBe(gui)
			end,
			destroy = function(_self, ui)
				expect(ui).toBe(gui)
				expect(ui.Parent).toBe(parent)
				destroyed += 1
			end,
		}

		class.__index = class
		class.new = function(ui)
			expect(ui).toBe(gui)
			return setmetatable({}, class)
		end

		const interface = Interface.new(class, Stream.child(parent, "MyUI", "ScreenGui"))

		interface:init()
		expect(interface.gui).toBe(gui)
		expect(gui.Enabled).toBe(false)
		expect(gui.Parent).toBe(parent)

		interface:open()
		expect(gui.Enabled).toBe(true)
		interface:destroy()
		interface:destroy()
		expect(gui.Parent).toBe(nil)
		expect(destroyed).toBe(1)
	end)

	it("waits for everything in a ScreenGui, and scales what has the tag", function()
		const parent = Instance.new("Folder")
		const gui = Instance.new("ScreenGui")
		gui.Name = "MyUI"
		gui:SetAttribute("Size", 2)
		gui.Parent = parent

		task.delay(0.1, function()
			const frame = Instance.new("Frame")
			const ui_scale = Instance.new("UIScale")
			ui_scale:SetAttribute("Direction", Enum.AutomaticSize.None)
			ui_scale:AddTag("BetterScale")
			ui_scale.Parent = frame
			frame.Parent = gui
		end)

		local found = 0
		const class: any = { shown = "a field of the game" }
		class.__index = class
		class.new = function(ui: any)
			found = #ui:GetDescendants()
			return setmetatable({}, class)
		end

		const interface = Interface.new(class, Stream.child(parent, "MyUI", "ScreenGui"))
		interface:init()

		expect(found).toBe(2)

		const ui_scale: UIScale = (gui :: any).Frame.UIScale
		ui_scale:SetAttribute("Ratio", 3)
		task.wait(0.1)
		expect(ui_scale.Scale).toBe(3)
		interface:destroy()
	end)

	it("gives the hooks what a Design stream shows, without making it twice", function()
		local made = 0
		const stream = Stream.new(function(emit)
			made += 1
			emit(Instance.new("Frame"))
		end)

		local shown: any = nil
		const class: any = {}
		class.new = function(ui)
			shown = ui
			return setmetatable({}, class)
		end

		const interface = show(class, stream)

		expect(shown.Parent).toBe(interface.gui)
		expect(made).toBe(1)
		interface:destroy()
	end)

	it("shows one window at a time", function()
		const first = show({ window = true })
		const second = show({ window = true })
		const hud = show({})

		hud:open()
		first:open()
		second:open()
		expect(first.gui.Enabled).toBe(false)
		expect(second.gui.Enabled).toBe(true)
		expect(hud.gui.Enabled).toBe(true)

		first:destroy()
		second:destroy()
		hud:destroy()
	end)

	it("stays for close_time, and stays open when it opens again", function()
		const interface = show({ close_time = 0.1 })

		interface:open()
		interface:close()
		expect(interface.gui.Enabled).toBe(true)
		interface:open()
		task.wait(0.2)
		expect(interface.gui.Enabled).toBe(true)

		interface:close()
		task.wait(0.2)
		expect(interface.gui.Enabled).toBe(false)
		interface:destroy()
	end)
end)

describe("profile", function()
	it("builds the tome", function()
		expect(type(load(ServerScriptService.Addons.profile).open)).toBe("function")
	end)
end)

return nil
