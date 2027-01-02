--!strict

const Players = game:GetService("Players")
const ReplicatedFirst = game:GetService("ReplicatedFirst")

const Provider = require("@addons/shared/provider")
const Design = require("@pkg/design")
const Void = require("@pkg/void")

--[=[
	@class DemoProvider
	@client

	a loading screen, made before the rest of the game has arrived and gone once it is there
]=]
const DemoProvider = {}
DemoProvider.__index = DemoProvider

DemoProvider.screen = Void.new()

function DemoProvider.on_init(self: DemoProvider)
	Design.make(
		"ScreenGui",
		{
			Name = "DemoLoading",
			DisplayOrder = 100,
			IgnoreGuiInset = true,
			Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),

			[Design.children] = Design.create("TextLabel", {
				BackgroundColor3 = Color3.fromRGB(20, 20, 30),
				Size = UDim2.fromScale(1, 1),
				Text = "Loading...",
				TextColor3 = Color3.new(1, 1, 1),
				TextSize = 32,
			}),
		},
		self.screen
	)

	ReplicatedFirst:RemoveDefaultLoadingScreen()
end

function DemoProvider.on_loaded(self: DemoProvider)
	self.screen:clean()
end

export type DemoProvider = typeof(DemoProvider)
return Provider.new(DemoProvider, {}) :: DemoProvider
