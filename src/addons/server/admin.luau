--!strict

const RunService = game:GetService("RunService")

const Service = require("@addons/server/service")
const Products = require("@addons/shared/products")
const Kernel = require("@pkg/kernel")

--[ TYPES ]--

export type Role = { name: string, level: number, rules: Kernel.Rules }

--[ CONSTANTS ]--

const ROLES: { Role } = {}
const LOWEST_ROLE = "helper"

--[=[
	@class Admin
	@server

	who is an admin, and the console they type commands in. it opens with T, or
	with `/konsole` in the chat

	put your roles in `ROLES`, at the top of the file. a role takes user ids, the
	lowest rank in a group, or a game pass

	```lua
	const ROLES: { Role } = {
		{ name = "admin", level = 100, rules = { users = { 1, 2 } } },
		{ name = "moderator", level = 50, rules = { groups = { [1234] = 200 } } },
	}
	```

	| Level | Role | Can use |
	| --- | --- | --- |
	| 10 | helper | the debug, the game during a maintenance |
	| 50 | moderator | `tp`, `bring` |
	| 100 | admin | `kick`, `ban`, `unban`, `kill` |
	| 1000 | creator | everything |

	the owner of the game is a creator without a line here, and so is the owner of
	the group for the game of a group. in Studio everybody is

	a command of your own is one [Kernel.command](https://every-luau.github.io/libraries/kernel)
	in the `on_init` of a service

	:::info
	Roblox does not tell a script who can edit the game, or who sees the server
	tab of the F9 console. give the developers of a group a role with its rank
	:::
]=]
const Admin = {
	priority = math.huge,
}

--[=[
	@within Admin
	@function is_admin
	@param player Player
	@return boolean

	whether `player` is a helper or above, or plays in Studio. it can yield, to ask
	for the groups of the player
]=]
function Admin.is_admin(player: Player): boolean
	return RunService:IsStudio() or Kernel.allows(player, LOWEST_ROLE)
end

--[=[
	@within Admin
	@function can_debug
	@param player Player
	@return boolean

	whether `player` can open the debug: everybody in Studio and in the test game,
	which is `[env.test]` in `cloud.toml`, and only the helpers and above in the
	real one. it can yield, to ask for the groups of the player
]=]
function Admin.can_debug(player: Player): boolean
	return Products.environment == "test" or Admin.is_admin(player)
end

function Admin.on_init()
	if game.CreatorType == Enum.CreatorType.Group then
		Kernel.role("creator", 1000, { groups = { [game.CreatorId] = 255 }, aliases = { "owner" } })
	end

	for _, role in ROLES do
		Kernel.role(role.name, role.level, role.rules)
	end

	Kernel.start()
end

return Service.new(Admin)
