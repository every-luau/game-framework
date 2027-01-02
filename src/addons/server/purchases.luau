--!strict

const Profile = require("@addons/server/profile")
const Service = require("@addons/server/service")
const Products = require("@addons/shared/products")
const Transaction = require("@pkg/transaction")

type Product = {
	id: number,
	name: string,
	price: number,
	gives: { [string]: number },
}

--[=[
	@class Purchases

	gives what cloud.toml says a developer product gives

	`gives = { coins = 1000 }` adds 1000 to `coins` in the [Profile] of whoever
	buys it. the id of the purchase is saved with it, so a receipt that Roblox
	sends twice gives once

	a product without `gives` is set up by its own feature, in its `on_init`

	```lua
	Transaction.product(Products.products.revive.id):set_handler(function(purchase)
		return revive(purchase.player)
	end)
	```

	:::info
	a product that was never synced has no id yet, so it is left out
	:::
]=]
const Purchases = {
	priority = math.huge,
}

const function check(key: string, gives: { [string]: number })
	const defaults = Profile:get_schema():reconcile({})
	for path in gives do
		local value: any = defaults
		for _, name in string.split(path, "/") do
			value = if type(value) == "table" then value[name] else nil
		end

		if type(value) ~= "number" then
			error(`products.{key} gives "{path}", which is not a number of the profile schema`, 0)
		end
	end
end

function Purchases.on_init()
	for key, product: Product in Products.products :: any do
		if next(product.gives) == nil then
			continue
		end

		check(key, product.gives)

		if product.id == 0 then
			continue
		end

		Transaction.product(product.id):set_tome(Profile, function(page)
			for path, amount in product.gives do
				page:increment(path, amount)
			end
		end)
	end
end

return Service.new(Purchases)
