--!strict

const Service = require("@addons/server/service")

const __NAME__Service = {}
__NAME__Service.__index = __NAME__Service

function __NAME__Service.on_init(self: __NAME__Service)
end

function __NAME__Service.on_start(self: __NAME__Service)
end

function __NAME__Service.on_player_added(self: __NAME__Service, _player: Player)
end

export type __NAME__Service = typeof(__NAME__Service)
return Service.new(__NAME__Service, {}) :: __NAME__Service
