--!strict

const Interface = require("@addons/client/interface")
const Design = require("@pkg/design")
const Signal = require("@pkg/signal")

const __NAME__Interface = {}
__NAME__Interface.__index = __NAME__Interface

__NAME__Interface.window = true
__NAME__Interface.text = Design.atom("__NAME__")
__NAME__Interface.clicked = Signal.new()
__NAME__Interface.closed = Signal.new()

function __NAME__Interface.on_start(self: __NAME__Interface)
	self.closed:connect(function()
		self:close()
	end)
end

const stream = Design.create("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(400, 240),

	[Design.children] = {
		Interface.fit(),

		Design.create("TextLabel", {
			Size = UDim2.new(1, 0, 0, 60),
			Text = __NAME__Interface.text,
			TextSize = 28,
		}),

		Design.create("TextButton", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -20),
			Size = UDim2.fromOffset(160, 50),
			Text = "Say hello",
			TextSize = 20,
			Activated = function()
				__NAME__Interface.clicked:fire()
			end,
		}),

		Design.create("TextButton", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -10, 0, 10),
			Size = UDim2.fromOffset(40, 40),
			Text = "X",
			TextSize = 20,
			Activated = function()
				__NAME__Interface.closed:fire()
			end,
		}),
	},
})

export type __NAME__Interface = typeof(__NAME__Interface) & Interface.Interface
return Interface.new(__NAME__Interface, stream) :: __NAME__Interface
