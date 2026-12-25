--!strict

const Interfaces = require("@addons/client/interfaces")
const Design = require("@pkg/design")
const Signal = require("@pkg/signal")

const __NAME__Interface = {
	open = Design.atom(false),
	window = true,

	text = Design.atom("__NAME__"),
	clicked = Signal.new(),
}

function __NAME__Interface:render(_void: Design.Void)
	return Design.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(400, 240),

		[Design.children] = {
			Interfaces.fit(),

			Design.create("TextLabel", {
				Size = UDim2.new(1, 0, 0, 60),
				Text = self.text,
				TextSize = 28,
			}),

			Design.create("TextButton", {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -20),
				Size = UDim2.fromOffset(160, 50),
				Text = "Say hello",
				TextSize = 20,
				Activated = function()
					self.clicked:fire()
				end,
			}),

			Design.create("TextButton", {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -10, 0, 10),
				Size = UDim2.fromOffset(40, 40),
				Text = "X",
				TextSize = 20,
				Activated = function()
					self.open:set(false)
				end,
			}),
		},
	})
end

return __NAME__Interface
