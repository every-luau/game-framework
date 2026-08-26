--!strict

local Players = game:GetService("Players")

local Bootstrapper = require("@framework/Bootstrapper")
local Extensions = require("@common/Extensions")

local playerScripts = Players.LocalPlayer:WaitForChild("PlayerScripts")

Bootstrapper.new(
	playerScripts,
	function(module)
		return string.match(module.Name, "Controller$") ~= nil
	end
):After(
	function(modules)
		Bootstrapper.call(modules, "OnInit"):Await()
		Bootstrapper.call(modules, "OnStart"):Await()

		Bootstrapper.wire(modules, Extensions.CharacterAdded)
		Bootstrapper.wire(modules, Extensions.CharacterRemoving)

		-- Render extensions are nil on the server by design, so they are optional.
		local preRender = Extensions.PreRender

		if preRender then
			Bootstrapper.wire(modules, preRender)
		end
	end
)
