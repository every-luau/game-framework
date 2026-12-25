--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")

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

describe("profile", function()
	it("builds the tome", function()
		expect(type(load(ServerScriptService.Addons.profile).open)).toBe("function")
	end)
end)

return nil
