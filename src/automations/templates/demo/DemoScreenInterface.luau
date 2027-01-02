--!strict

const Interface = require("@addons/client/interface")
const stream = require("@addons/client/stream")
const Atom = require("@pkg/atom")
const Signal = require("@pkg/signal")

const UI = stream.ui("DemoUI")
export type UI = stream.InstanceOf<typeof(UI)>

--[=[
	@class DemoScreenInterface
	@client

	a window drawn in Studio: the ScreenGui `DemoUI` of StarterGui, with the type of
	everything in it. `self` is made in `new`, and uses the window from `on_start` on
]=]
const DemoScreenInterface = {}
DemoScreenInterface.__index = DemoScreenInterface

DemoScreenInterface.window = true

function DemoScreenInterface.new(_ui: UI)
	const self = setmetatable(
		{
			title = Atom.new("Drawn in Studio"),
			clicked = Signal.new(),
		},
		DemoScreenInterface
	)

	return self
end

function DemoScreenInterface.on_start(self: DemoScreenInterface, ui: UI)
	self.void:add(
		self.title:observe(function(title)
			ui.Title.Text = title
		end)
	)

	self.void:add(
		ui.Button.Activated:Connect(function()
			self.clicked:fire()
		end)
	)
end

function DemoScreenInterface.on_open(self: DemoScreenInterface, ui: UI)
	print(`[Demo] {ui.Name} is open`)
end

function DemoScreenInterface.on_close(self: DemoScreenInterface, ui: UI)
	print(`[Demo] {ui.Name} is closed`)
end

function DemoScreenInterface.destroy(self: DemoScreenInterface, _ui: UI)
	print("[Demo] gone for good")
end

export type DemoScreenInterface = typeof(DemoScreenInterface.new(...)) & Interface.Interface<typeof(UI)>
return Interface.new(DemoScreenInterface, UI) :: DemoScreenInterface
