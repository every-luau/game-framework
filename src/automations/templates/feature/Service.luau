--!strict

const Constants = require("@features/__PLACE__/__NAME__/__NAME__Constants")
const __NAME__Network = require("@features/__PLACE__/__NAME__/__NAME__Network")
const Ratelimit = require("@pkg/ratelimit")

const can_request = Ratelimit(1, Constants.COOLDOWN)

const __NAME__Service = {}

function __NAME__Service.init()
	__NAME__Network.Request:connect(function(player, request)
		if can_request(player) then
			__NAME__Network.Changed:fire_client(player, request)
		end
	end)
end

function __NAME__Service:player_added(_player: Player)
end

return __NAME__Service
