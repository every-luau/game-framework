--!strict
-- Written by `every cloud` from cloud.toml and cloud.lock.json. Do not edit it.

-- The ids of each experience, by its universe id. 0 is one that never synced.
const IDS: { [number]: { [string]: number } } = {
	[0] = { -- main
		["passes.vip"] = 0,
		["products.coins_1000"] = 0,
	},
}

-- The [env] of cloud.toml each experience is. The main one is not here.
const ENVIRONMENTS: { [number]: string } = {}

const ids = IDS[game.GameId] or IDS[0]

return table.freeze({
	environment = ENVIRONMENTS[game.GameId] or "main",
	places = {},
	passes = {
		vip = {
			id = ids["passes.vip"],
			name = "VIP",
			price = 99,
		},
	},
	products = {
		coins_1000 = {
			id = ids["products.coins_1000"],
			name = "1,000 Coins",
			price = 99,
			gives = {
				coins = 1000,
			} :: { [string]: number },
		},
	},
	badges = {},
})
