--!strict

const Interface = require("@addons/client/interface")
const Constants = require("@features/__PLACE__/Demo/DemoConstants")
const Design = require("@pkg/design")
const Signal = require("@pkg/signal")

--[=[
	@class DemoInterface
	@client

	a window made in code, with [Design](https://every-luau.github.io/libraries/design). what
	it shows comes in through atoms, and what the player does goes out through signals

	`close_time` leaves it on the screen while it slides out
]=]
const DemoInterface = {}
DemoInterface.__index = DemoInterface

DemoInterface.window = true
DemoInterface.close_time = 0.3

DemoInterface.is_shown = Design.atom(false)
DemoInterface.coins = Design.atom(0)
DemoInterface.status = Design.atom("")

DemoInterface.buy = Signal.new()
DemoInterface.closed = Signal.new()

function DemoInterface.on_start(self: DemoInterface)
	self.closed:connect(function()
		self:close()
	end)
end

function DemoInterface.on_open(self: DemoInterface)
	self.is_shown:set(true)
	self.status:set("")
end

function DemoInterface.on_close(self: DemoInterface)
	self.is_shown:set(false)
end

const function row(item: string, price: number)
	return Design.create("TextButton", {
		LayoutOrder = price,
		Size = UDim2.new(1, 0, 0, 44),
		Text = `{item}: {price} coins`,
		TextSize = 20,

		TextColor3 = Design.computed(DemoInterface.coins, function(coins)
			return if coins >= price
				then Color3.fromRGB(30, 120, 60)
				else Color3.fromRGB(150, 50, 50)
		end),

		Activated = function()
			DemoInterface.buy:fire(item)
		end,
	})
end

const rows: { any } = {
	Design.create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
}

for item, price in Constants.PRICES do
	table.insert(rows, row(item, price))
end

const position = Design.computed(DemoInterface.is_shown, function(is_shown)
	return if is_shown
		then UDim2.fromScale(0.5, 0.5)
		else UDim2.fromScale(0.5, 1.5)
end)

const stream = Design.create("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = Color3.fromRGB(35, 35, 50),
	Position = Design.spring(position, 25, 0.9),
	Size = UDim2.fromOffset(400, 260),

	[Design.children] = {
		Interface.fit(),
		Design.create("UICorner", { CornerRadius = UDim.new(0, 12) }),

		Design.create("TextLabel", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 50),
			Text = "Demo shop",
			TextColor3 = Color3.new(1, 1, 1),
			TextSize = 26,
		}),

		Design.create("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(20, 60),
			Size = UDim2.new(1, -40, 1, -110),
			[Design.children] = rows,
		}),

		Design.create("TextLabel", {
			AnchorPoint = Vector2.new(0, 1),
			BackgroundTransparency = 1,
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 40),
			Text = DemoInterface.status,
			TextColor3 = Color3.new(1, 1, 1),
			TextSize = 18,
		}),

		Design.create("TextButton", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -10, 0, 10),
			Size = UDim2.fromOffset(32, 32),
			Text = "X",
			TextSize = 18,
			Activated = function()
				DemoInterface.closed:fire()
			end,
		}),
	},
})

export type DemoInterface = typeof(DemoInterface) & Interface.Interface
return Interface.new(DemoInterface, stream) :: DemoInterface
