--!strict

const Players = game:GetService("Players")

const Admin = require("@addons/server/admin")
const Service = require("@addons/server/service")
const Configs = require("@addons/shared/configs")
const Observe = require("@pkg/observe")

--[=[
	@class Maintenance
	@server

	closes the game to the players, and leaves the admins in, without an update

	set the config `Maintenance` to true on the Creator Hub, and publish it. every
	server sends its players away with the text of `MaintenanceMessage`, and so
	does a new one. set it back to false to open the game again. [Admin.is_admin]
	says who stays

	:::info
	the players leave at once, with their data saved. a server that cannot reach
	the configs of Roblox stays open
	:::
]=]
const Maintenance = {}

--[ INTERNAL ]--

const function check(player: Player)
	if not Configs.get("Maintenance") or Admin.is_admin(player) then
		return
	end

	if player.Parent and Configs.get("Maintenance") then
		player:Kick(Configs.get("MaintenanceMessage"))
	end
end

--[ LIFECYCLE ]--

function Maintenance.on_start()
	Observe.players():listen(function(player, alive)
		if alive then
			check(player)
		end
	end)

	Configs.changed("Maintenance", function(is_closed)
		if not is_closed then
			return
		end

		for _, player in Players:GetPlayers() do
			task.spawn(check, player)
		end
	end)
end

return Service.new(Maintenance)
