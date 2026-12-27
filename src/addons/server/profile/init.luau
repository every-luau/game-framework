--!strict

const Schema = require("@pkg/schema")
const Tome = require("@pkg/tome")

--[=[
	@class Profile

	the saved data of each player, a [Tome](https://every-luau.github.io/libraries/tome)
	whose page opens when a player joins and closes when they leave

	add a field to the schema to save it: a page saved before gets its default

	```lua
	const Profile = require("@addons/server/profile")

	Profile:observe(function(page)
		page:increment("coins", 10):commit("welcome")

		return nil
	end)
	```

	a client reads its own page with `Tome.client("PlayerData")`
]=]
return Tome.new("PlayerData"):set_schema(
	Schema.struct({
		coins = Schema.int(0):default(0),
	})
):set_players(true):build()
