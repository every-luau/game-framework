--!strict

const Controller = require("@addons/client/controller")
const DemoInterface = require("@features/Demo/DemoInterface")
const DemoNetwork = require("@features/Demo/DemoNetwork")

const DemoController = {}
DemoController.__index = DemoController

function DemoController.on_init(self: DemoController)
	DemoNetwork.Changed:connect(function(value)
		DemoInterface.text:set(value)
	end)

	DemoInterface.clicked:connect(function()
		DemoNetwork.Request:fire("Hello!")
	end)
end

function DemoController.on_start(self: DemoController)
	DemoInterface:open()
end

export type DemoController = typeof(DemoController)
return Controller.new(DemoController, { "DemoInterface" }) :: DemoController
