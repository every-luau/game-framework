--!strict

const Interface = require("@addons/client/interface")
const Design = require("@pkg/design")
const Signal = require("@pkg/signal")

--[=[
	@class DemoHudInterface
	@client

	what is always on the screen: it is not a window, so opening one does not close it
]=]
const DemoHudInterface = {}
DemoHudInterface.__index = DemoHudInterface

DemoHudInterface.properties = { DisplayOrder = -1 }

DemoHudInterface.coins = Design.atom(0)
DemoHudInterface.health = Design.atom(100)
DemoHudInterface.message = Design.atom("")

DemoHudInterface.opened_shop = Signal.new()
DemoHudInterface.waved = Signal.new()

const function button(text: string, on_click: () -> ())
	return Design.create("TextButton", {
		Size = UDim2.new(1, 0, 0, 36),
		Text = text,
		TextSize = 18,
		Activated = on_click,
	})
end

const function label(text: any)
	return Design.create("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 24),
		Text = text,
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 18,
		TextStrokeTransparency = 0.5,
	})
end

const stream = Design.create("Frame", {
	AnchorPoint = Vector2.new(0, 0.5),
	BackgroundTransparency = 1,
	Position = UDim2.new(0, 16, 0.5, 0),
	Size = UDim2.fromOffset(180, 200),

	[Design.children] = {
		Interface.fit(),
		Design.create("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),

		label(
			Design.computed(DemoHudInterface.coins, function(coins)
				return `{coins} coins`
			end)
		),

		label(
			Design.computed(DemoHudInterface.health, function(health)
				return `{math.round(health)} health`
			end)
		),

		button("Shop", function()
			DemoHudInterface.opened_shop:fire()
		end),

		button("Wave", function()
			DemoHudInterface.waved:fire()
		end),

		label(DemoHudInterface.message),
	},
})

export type DemoHudInterface = typeof(DemoHudInterface) & Interface.Interface
return Interface.new(DemoHudInterface, stream) :: DemoHudInterface
