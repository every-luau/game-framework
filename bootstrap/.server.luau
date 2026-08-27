--!strict

const Chief = require("@core")
const Dependencies = require("@dependencies")
const Lifecycles = require("@lifecycles")

const LifecycleAliases = require("@framework/ChiefLifecycleAliases")
const Extensions = require("@common/Extensions")

local function getModules(container: Instance): { ModuleScript }
	local modules = {}

	for _, descendant in container:GetDescendants() do
		if descendant:IsA("ModuleScript") then
			table.insert(modules, descendant)
		end
	end

	return modules
end

local server = script.Parent:WaitForChild("Server")

Chief.new()
	:AddModules(getModules(server))
	:AddExtensions({
		LifecycleAliases,
		Dependencies.new(),
		Lifecycles.new({
			Extensions.PlayerAdded,
			Extensions.PlayerRemoving,
			Extensions.CharacterAdded,
			Extensions.CharacterRemoving,
			Extensions.PreSimulation,
			Extensions.PostSimulation,
			Extensions.Heartbeat,
			Extensions.Closing,
		}),
	})
	:Start()
