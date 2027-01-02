--!strict

const Players = game:GetService("Players")
const Workspace = game:GetService("Workspace")

const Controller = require("@addons/client/controller")
const Debug = require("@addons/client/debug")
const Constants = require("@features/__PLACE__/Demo/DemoConstants")
const DemoHudInterface = require("@features/__PLACE__/Demo/DemoHudInterface")
const DemoInterface = require("@features/__PLACE__/Demo/DemoInterface")
const DemoNetwork = require("@features/__PLACE__/Demo/DemoNetwork")
const Input = require("@pkg/input")
const Stream = require("@pkg/stream")
const Tome = require("@pkg/tome")

--[=[
	@class DemoController
	@client

	links the network, the keys and the saved data to the two interfaces. it never makes an
	instance of the screen
]=]
const DemoController = {}
DemoController.__index = DemoController

--[ STARTING ]--

function DemoController.on_init(self: DemoController)
	DemoNetwork.Waved:connect(function(name)
		DemoHudInterface.message:set(`{name} waves!`)
	end)

	DemoNetwork.Spark:connect(function(position)
		self:show_spark(position)
	end)

	DemoHudInterface.opened_shop:connect(function()
		DemoInterface:toggle()
	end)

	DemoHudInterface.waved:connect(function()
		DemoNetwork.Wave:fire()
	end)

	DemoInterface.buy:connect(function(item)
		self:buy(item)
	end)
end

function DemoController.on_start(self: DemoController)
	DemoHudInterface:open()

	Input.new(Constants.KEY).pressed:connect(function()
		DemoInterface:toggle()
	end)

	Stream.character(Players.LocalPlayer):child("Humanoid"):property("Health"):listen(function(health)
		DemoHudInterface.health:set(health or 0)
	end)

	Debug.watch("demo.client", {
		coins = function()
			return DemoHudInterface.coins:get()
		end,
	})

	const data = Tome.client("PlayerData"):await()
	data:observe("coins", function(coins)
		DemoHudInterface.coins:set(coins)
		DemoInterface.coins:set(coins)
	end)
end

function DemoController.on_loaded(self: DemoController)
	DemoHudInterface.message:set(`Press {Constants.KEY} for the shop`)
end

--[ EVERY FRAME ]--

function DemoController.on_pre_render(self: DemoController, _delta_time: number)
	const camera = Workspace.CurrentCamera
	if camera and DemoInterface.opened:get() then
		DemoNetwork.Aim:fire(camera.CFrame.LookVector)
	end
end

--[ SHOP ]--

function DemoController.buy(self: DemoController, item: string)
	DemoNetwork.Buy:call(item):and_then(function(is_bought)
		DemoInterface.status:set(
			if is_bought
				then `You have the {item}`
				else "You need more coins"
		)
	end):catch(function()
		DemoInterface.status:set("The server did not answer")
	end)
end

function DemoController.show_spark(self: DemoController, position: Vector3)
	const spark = Instance.new("Explosion")
	spark.BlastPressure = 0
	spark.DestroyJointRadiusPercent = 0
	spark.Position = position
	spark.Parent = Workspace
end

export type DemoController = typeof(DemoController)
return Controller.new(DemoController, { "DemoInterface", "DemoHudInterface" }) :: DemoController
