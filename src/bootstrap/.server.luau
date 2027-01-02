--!strict

const ReplicatedFirst = game:GetService("ReplicatedFirst")
const ReplicatedStorage = game:GetService("ReplicatedStorage")

const Bootstrapper = require("@pkg/bootstrapper")

const addons = ReplicatedStorage:WaitForChild("Addons")
const server_addons = script.Parent:WaitForChild("Addons")
const features = script.Parent:WaitForChild("Features")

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
