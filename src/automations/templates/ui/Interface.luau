--!strict

const Interface = require("@addons/client/interface")
const stream = require("@addons/client/stream")
const Design = require("@pkg/design")
const Signal = require("@pkg/signal")

const UI = stream.ui("__UI__")
export type UI = stream.InstanceOf<typeof(UI)>

const __NAME__Interface = {}
__NAME__Interface.__index = __NAME__Interface

__NAME__Interface.window = true

function __NAME__Interface.new(ui: UI)
	const self = setmetatable({
		text = Design.atom("__NAME__"),
		clicked = Signal.new(),
		closed = Signal.new(),
	}, __NAME__Interface)

	return self
end

function __NAME__Interface.on_start(self: __NAME__Interface, ui: UI)
	self.closed:connect(function()
		self:close()
	end)
end

function __NAME__Interface.destroy(self: __NAME__Interface)
end

export type __NAME__Interface = typeof(__NAME__Interface.new(...)) & Interface.Interface<typeof(UI)>
return Interface.new(__NAME__Interface, UI) :: __NAME__Interface
