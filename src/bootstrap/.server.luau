--!strict

const Players = game:GetService("Players")
const ReplicatedFirst = game:GetService("ReplicatedFirst")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const StarterGui = game:GetService("StarterGui")

const Bootstrapper = require("@pkg/bootstrapper")

const addons = ReplicatedStorage:WaitForChild("Addons")
const server_addons = script.Parent:WaitForChild("Addons")
const features = script.Parent:WaitForChild("Features")

const function prepare_guis(parent: Instance)
	for _, gui in parent:GetChildren() do
		if gui:IsA("ScreenGui") then
			gui.ResetOnSpawn = false
			gui:SetAttribute("Size", #gui:GetDescendants())
		end
	end
end

prepare_guis(StarterGui)

for _, player in Players:GetPlayers() do
	const player_gui = player:FindFirstChildOfClass("PlayerGui")
	if player_gui then
		prepare_guis(player_gui)
	end
end

for _, folder in {
	addons,
	ReplicatedStorage:WaitForChild("Features"),
	ReplicatedStorage:WaitForChild("LuauPackages"),
	ReplicatedStorage:WaitForChild("Packages"),
	ReplicatedFirst:WaitForChild("Features"),
} do
	folder:SetAttribute("Size", #folder:GetDescendants())
end

const loader = Bootstrapper.new():add(addons:WaitForChild("remotes"))
loader:add(server_addons:WaitForChild("purchases")):add(server_addons:WaitForChild("funnels"))
loader:add(server_addons:WaitForChild("admin")):add(server_addons:WaitForChild("debug"))
loader:add(server_addons:WaitForChild("maintenance"))
loader:add(features):start():catch(warn):await()
