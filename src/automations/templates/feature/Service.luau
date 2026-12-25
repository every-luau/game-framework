--!strict

const Remotes = require("@features/__NAME__/__NAME__Remotes")

const __NAME__Service = {}

function __NAME__Service.init()
	Remotes.Request:connect(function(player, request)
		Remotes.Changed:fire_client(player, request)
	end)
end

function __NAME__Service:player_added(_player: Player)
end

return __NAME__Service
