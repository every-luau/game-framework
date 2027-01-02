--!strict

const Controller = require("@addons/client/controller")
const DemoScreenInterface = require("@features/__PLACE__/Demo/DemoScreenInterface")
const Input = require("@pkg/input")

const KEY = "N"

--[=[
	@class DemoScreenController
	@client

	opens the window drawn in Studio with N, and counts the clicks on its button
]=]
const DemoScreenController = {}
DemoScreenController.__index = DemoScreenController

DemoScreenController.clicks = 0

function DemoScreenController.on_init(self: DemoScreenController)
	DemoScreenInterface.clicked:connect(function()
		self.clicks += 1
		DemoScreenInterface.title:set(`{self.clicks} clicks`)
	end)
end

function DemoScreenController.on_start(self: DemoScreenController)
	Input.new(KEY).pressed:connect(function()
		DemoScreenInterface:toggle()
	end)
end

export type DemoScreenController = typeof(DemoScreenController)
return Controller.new(DemoScreenController, { "DemoScreenInterface" }) :: DemoScreenController
