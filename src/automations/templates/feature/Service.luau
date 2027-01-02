--!strict

const Service = require("@addons/server/service")
const Constants = require("@features/__PLACE__/__NAME__/__NAME__Constants")
const __NAME__Network = require("@features/__PLACE__/__NAME__/__NAME__Network")
const Ratelimit = require("@pkg/ratelimit")

const can_request = Ratelimit(1, Constants.COOLDOWN)

const __NAME__Service = {}
__NAME__Service.__index = __NAME__Service

function __NAME__Service.on_init(self: __NAME__Service)
	__NAME__Network.Request:connect(function(player, request)
		if can_request(player) then
			__NAME__Network.Changed:fire_client(player, request)
		end
	end)
end

function __NAME__Service.on_start(self: __NAME__Service)
end

function __NAME__Service.on_player_added(self: __NAME__Service, _player: Player)
end

export type __NAME__Service = typeof(__NAME__Service)
return Service.new(__NAME__Service, {}) :: __NAME__Service
