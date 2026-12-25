--!strict

const Network = require("@pkg/network")
const Schema = require("@pkg/schema")

const remotes = Network.define("ShopVisit", {
	Step = Network.reliable(Schema.enum<<"opened" | "viewed" | "closed">>({ "opened", "viewed", "closed" })):client(),
})

--[=[
	@class ShopVisit
	@client

	tells the server what a player does in the shop, so [Funnels] can count how
	many open it, look at an item and buy

	```lua
	const ShopVisit = require("@addons/shared/shop_visit")

	ShopVisit.open()
	ShopVisit.view()
	ShopVisit.close()
	```

	purchases need nothing: the server sees them
]=]
const ShopVisit = {
	remotes = remotes,
}

--[=[
	@within ShopVisit
	@function open

	the shop opens, which starts a visit
]=]
function ShopVisit.open()
	remotes.Step:fire("opened")
end

--[=[
	@within ShopVisit
	@function view

	the player looks at an item. calling it for each item is fine, a visit counts
	it once
]=]
function ShopVisit.view()
	remotes.Step:fire("viewed")
end

--[=[
	@within ShopVisit
	@function close

	the shop closes, which ends the visit
]=]
function ShopVisit.close()
	remotes.Step:fire("closed")
end

return table.freeze(ShopVisit)
