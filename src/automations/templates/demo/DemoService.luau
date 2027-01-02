--!strict

const Debug = require("@addons/server/debug")
const Profile = require("@addons/server/profile")
const Service = require("@addons/server/service")
const Configs = require("@addons/shared/configs")
const Constants = require("@features/__PLACE__/Demo/DemoConstants")
const DemoNetwork = require("@features/__PLACE__/Demo/DemoNetwork")
const Kernel = require("@pkg/kernel")
const Observe = require("@pkg/observe")
const Ratelimit = require("@pkg/ratelimit")

--[=[
	@class DemoService
	@server

	the rules of the demo, with every method a service can have. a service only writes the
	ones it needs

	to get coins, type `demo_coins` in the console of the admins, or press Ctrl+Shift+D then
	`coins`
]=]
const DemoService = {}
DemoService.__index = DemoService

DemoService.priority = 1
DemoService.sold = 0
DemoService.spinning = {} :: { [BasePart]: true }
DemoService.aims = {} :: { [Player]: Vector3 }

const can_wave = Ratelimit(1, Constants.WAVE_TIME)
const can_buy = Ratelimit(5, 1)

--[ STARTING ]--

function DemoService.on_init(self: DemoService)
	DemoNetwork.Wave:connect(function(player)
		if can_wave(player) then
			DemoNetwork.Waved:fire_clients(player.Name)
		end
	end)

	DemoNetwork.Aim:connect(function(player, position)
		self.aims[player] = position
	end)

	DemoNetwork.Buy:on_invoke(function(player, item)
		return can_buy(player) and self:buy(player, item)
	end)

	Kernel.command({
		name = "demo_coins",
		description = "Gives you coins, to try the demo",
		rank = "admin",
		run = function(context)
			const player = context.entity
			return if player
				then self:give(player)
				else "only a player has coins"
		end,
	})
end

function DemoService.on_start(self: DemoService)
	Observe.tag(Constants.TAG):subscribe(function(brio)
		const void, part = brio:to_void_and_value()
		if not part:IsA("BasePart") then
			return
		end

		self.spinning[part] = true
		void:add(function()
			self.spinning[part] = nil
		end)
	end)

	Configs.changed("Maintenance", function(is_closed)
		print(`[Demo] the maintenance is {if is_closed then "on" else "off"}`)
	end)

	Debug.watch("demo", {
		sold = function()
			return self.sold
		end,
	})

	Debug.buttons("demo.actions", {
		coins = function(player)
			return self:give(player)
		end,
	})
end

--[ PLAYERS ]--

function DemoService.on_player_added(self: DemoService, player: Player)
	print(`[Demo] {player.Name} joined`)
end

function DemoService.on_player_removing(self: DemoService, player: Player)
	self.aims[player] = nil
end

function DemoService.on_character_added(self: DemoService, player: Player, character: Model)
	print(`[Demo] {player.Name} spawned as {character.Name}`)
end

function DemoService.on_character_removing(self: DemoService, player: Player, _character: Model)
	print(`[Demo] the character of {player.Name} is gone`)
end

--[ EVERY FRAME ]--

function DemoService.on_post_simulation(self: DemoService, delta_time: number)
	const turn = CFrame.Angles(0, math.rad(Constants.SPIN_SPEED) * delta_time, 0)
	for part in self.spinning do
		part.CFrame *= turn
	end
end

--[ COINS ]--

function DemoService.give(self: DemoService, player: Player): string
	const page = Profile:open(player):await()
	page:increment("coins", Constants.GIFT):commit("demo gift")

	return `{Constants.GIFT} coins for {player.Name}`
end

function DemoService.buy(self: DemoService, player: Player, item: string): boolean
	const price = Constants.PRICES[item]
	if not price then
		return false
	end

	const page = Profile:open(player):await()
	const bought = page:decrement("coins", price):commit(`buy {item}`)
	if not bought then
		page:discard()
		return false
	end

	self.sold += 1

	const character = player.Character
	if character then
		DemoNetwork.Spark:fire_clients(character:GetPivot().Position)
	end

	return true
end

--[ CLOSING ]--

function DemoService.on_closing(self: DemoService)
	print(`[Demo] {self.sold} items sold before the server closed`)
end

export type DemoService = typeof(DemoService)
return Service.new(DemoService, {}) :: DemoService
