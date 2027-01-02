--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const features = script.Parent:WaitForChild("Features")

const function is_here(folder: Instance): boolean
	const size = folder:GetAttribute("Size") :: number?
	return size ~= nil and #folder:GetDescendants() >= size
end

const function are_here(): boolean
	for _, name in { "Addons", "Features", "LuauPackages", "Packages" } do
		const folder = ReplicatedStorage:FindFirstChild(name)
		if not folder or not is_here(folder) then
			return false
		end
	end

	return is_here(features)
end

while not are_here() and not game:IsLoaded() do
	task.wait()
end

const Bootstrapper = require("@pkg/bootstrapper")

Bootstrapper.new():add(features):start():catch(warn):await()
