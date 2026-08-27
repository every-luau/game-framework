--!strict

const Chief = require("@pkg/core")
const Dependencies = require("@pkg/dependencies")
const Lifecycles = require("@pkg/lifecycles")

const LifecycleAliases = require("@addons/shared/ChiefLifecycleAliases")
const Extensions = require("@addons/shared/Extensions")

local function getModules(container: Instance): { ModuleScript }
	local modules = {}

	for _, descendant in container:GetDescendants() do
		if descendant:IsA("ModuleScript") then
			table.insert(modules, descendant)
		end
	end

	return modules
end

local features = script.Parent:WaitForChild("Features")

Chief.new()
	:AddModules(getModules(features))
	:AddExtensions({
		LifecycleAliases,
		Dependencies.new(),
		Lifecycles.new({
			Extensions.PlayerAdded,
			Extensions.PlayerRemoving,
			Extensions.CharacterAdded,
			Extensions.CharacterRemoving,
			Extensions.PreRender,
			Extensions.PreAnimation,
			Extensions.PreSimulation,
			Extensions.PostSimulation,
			Extensions.Heartbeat,
		}),
	})
	:Start()
