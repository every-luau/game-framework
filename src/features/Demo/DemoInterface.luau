--!strict

const Interface = require("@addons/client/interface")
const stream = require("@addons/client/stream")

const UI = stream.ui("MyUI")
export type UI = stream.InstanceOf<typeof(UI)>

const DemoInterface = {}
DemoInterface.__index = DemoInterface

function DemoInterface.new(ui: UI)
	const self = setmetatable({}, DemoInterface)

	return self
end

function DemoInterface.destroy(self: DemoInterface)
end

export type DemoInterface = typeof(DemoInterface.new(...)) & Interface.Interface<typeof(UI)>
return Interface.new(DemoInterface, UI) :: DemoInterface
