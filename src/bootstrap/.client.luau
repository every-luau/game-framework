--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const Bootstrapper = require("@pkg/bootstrapper")

const addons = ReplicatedStorage:WaitForChild("Addons")
const client_addons = script.Parent:WaitForChild("Addons")
const features = script.Parent:WaitForChild("Features")

for _, name in { "controller", "interface", "stream" } do
	client_addons:WaitForChild(name)
end

const loader = Bootstrapper.new():add(addons:WaitForChild("remotes")):add(client_addons:WaitForChild("debug"))
loader:add(features):start():catch(warn):await()
