--!strict

local ServerScriptService = game:GetService("ServerScriptService")

local Bootstrapper = require("@framework/Bootstrapper")
local Extensions = require("@common/Extensions")
local Realm = require("@server/Realm")

if Realm.isStudio() then
	print("framework: starting in Studio")
end

Bootstrapper.new(
	ServerScriptService,
	function(module)
		return string.match(module.Name, "Service$") ~= nil
	end
):After(function(modules)
	Bootstrapper.call(modules, "OnInit"):Await()
	Bootstrapper.call(modules, "OnStart"):Await()

	Bootstrapper.wire(modules, Extensions.PlayerAdded)
	Bootstrapper.wire(modules, Extensions.PlayerRemoving)
	Bootstrapper.wire(modules, Extensions.Closing)
end)
