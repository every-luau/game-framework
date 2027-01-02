--!strict

const Service = require("@addons/server/service")
const ShopVisit = require("@addons/shared/shop_visit")
const Analystic = require("@pkg/analystic")
const Observe = require("@pkg/observe")
const Ratelimit = require("@pkg/ratelimit")
const Transaction = require("@pkg/transaction")

--[ CONSTANTS ]--

const TUTORIAL = { "Joined", "Stayed 1 minute", "Stayed 5 minutes", "Stayed 15 minutes" }
const SHOP = { "Opened", "Viewed an item", "Bought" }

const STAYED: { [string]: number } = {
	["Stayed 1 minute"] = 60,
	["Stayed 5 minutes"] = 5 * 60,
	["Stayed 15 minutes"] = 15 * 60,
}

--[=[
	@class Funnels
	@server

	counts where players stop, in the tutorial and in the shop. the result is on
	the Creator Hub, under Funnels, and on the Stats page of Beyond

	it works as it is: joining, how long players stay and what they buy with
	Robux are counted without any code. to follow a real tutorial, put its steps
	in `TUTORIAL`, in order, and log each one when the player does it

	```lua
	const Funnels = require("@addons/server/funnels")

	Funnels.tutorial:step(player, "First win")
	```

	for the shop, the client says when it opens with [ShopVisit]. for a purchase
	that is not in Robux, call [Funnels.bought]

	:::info
	Roblox records nothing in Studio, only in a published game
	:::
]=]
const Funnels = {
	priority = math.huge,
	tutorial = Analystic.onboarding(TUTORIAL),
	shop = Analystic.funnel("Shop", SHOP),
}

--[ INTERNAL ]--

const visits: { [Player]: Analystic.FunnelRun } = {}
const can_step = Ratelimit(20, 10)

const function follow(player: Player)
	if table.find(TUTORIAL, "Joined") then
		Funnels.tutorial:step(player, "Joined")
	end

	for step, seconds in STAYED do
		if not table.find(TUTORIAL, step) then
			continue
		end

		task.delay(seconds, function()
			if player.Parent then
				Funnels.tutorial:step(player, step)
			end
		end)
	end
end

--[ COUNTING ]--

--[=[
	@within Funnels
	@function visit
	@param player Player
	@param step "opened" | "viewed" | "closed"

	what a player does in the shop. [ShopVisit] calls it from the client, so only
	call it for a shop the server opens itself
]=]
function Funnels.visit(player: Player, step: "opened" | "viewed" | "closed")
	if step == "opened" then
		visits[player] = Funnels.shop:start(player)
		return
	end

	const visit = visits[player]
	if not visit then
		return
	end

	if step == "viewed" then
		visit:step("Viewed an item")
	else
		visits[player] = nil
	end
end

--[=[
	@within Funnels
	@function bought
	@param player Player

	the player bought something in the shop with the money of the game. outside a
	visit it counts nothing
]=]
function Funnels.bought(player: Player)
	const visit = visits[player]
	if visit then
		visit:step("Bought")
	end
end

--[ LIFECYCLE ]--

function Funnels.on_init()
	ShopVisit.remotes.Step:connect(function(player, step)
		if can_step(player) then
			Funnels.visit(player, step)
		end
	end)

	Transaction.purchased:connect(function(purchase)
		if purchase.player then
			Funnels.bought(purchase.player)
		end
	end)

	Observe.players():listen(function(player, alive)
		if alive then
			follow(player)
		else
			visits[player] = nil
		end
	end)
end

return Service.new(Funnels)
