--!strict

const Service = require("@addons/server/service")
const Constants = require("@features/Demo/DemoConstants")
const DemoNetwork = require("@features/Demo/DemoNetwork")
const Ratelimit = require("@pkg/ratelimit")

const can_request = Ratelimit(1, Constants.COOLDOWN)

const DemoService = {}
DemoService.__index = DemoService

function DemoService.on_init(self: DemoService)
	DemoNetwork.Request:connect(function(player, request)
		if can_request(player) then
			DemoNetwork.Changed:fire_client(player, request)
		end
	end)
end

function DemoService.on_start(self: DemoService)
end

function DemoService.on_player_added(self: DemoService, _player: Player)
end

export type DemoService = typeof(DemoService)
return Service.new(DemoService, {}) :: DemoService
