--!strict

const RunService = game:GetService("RunService")

const Observe = require("@pkg/observe")
const Thread = require("@pkg/thread")

--[=[
	@class Lifecycles

	calls the methods of a feature when something happens in the game

	`init` and `start` belong to Bootstrapper. the others are connected here,
	once every feature has started, and only for the features that have them

	| Method | Called |
	| --- | --- |
	| `player_added(self, player)` | for each player now and later |
	| `player_removing(self, player)` | when a player leaves |
	| `character_added(self, player, character)` | for each character now and on every spawn |
	| `character_removing(self, player, character)` | when a character is removed |
	| `pre_simulation(self, delta_time)` | every frame, before physics |
	| `post_simulation(self, delta_time)` | every frame, after physics |
	| `heartbeat(self, delta_time)` | every frame, the older name of `post_simulation` |
	| `pre_render(self, delta_time)` | every frame, before rendering, client only |
	| `pre_animation(self, delta_time)` | every frame, before animations, client only |
	| `closing(self)` | when the server closes, which waits for it, server only |

	```lua
	const ShopService = {}

	function ShopService:player_added(player)
		print(`{player.Name} can shop`)
	end

	return ShopService
	```
]=]
const Lifecycles = {}

--[ TYPES ]--

type Method = (self: any, ...any) -> ()
type Hook = (module: any, method: Method) -> ()

--[ INTERNAL ]--

const function observe_players(on_player: (player: Player, alive: boolean) -> ())
	Observe.players():listen(on_player)
end

const function observe_characters(on_character: (player: Player, character: Model, alive: boolean) -> ())
	Observe.players():subscribe(function(brio)
		const void, player = brio:to_void_and_value()

		void:add(
			Observe.character(player):listen(function(character, alive)
				on_character(player, character, alive)
			end)
		)
	end)
end

const function every_frame(signal: RBXScriptSignal): Hook
	return function(module, method)
		signal:Connect(function(delta_time: number)
			method(module, delta_time)
		end)
	end
end

const hooks: { [string]: Hook } = {
	player_added = function(module, method)
		observe_players(function(player, alive)
			if alive then
				Thread(method, module, player)
			end
		end)
	end,

	player_removing = function(module, method)
		observe_players(function(player, alive)
			if not alive then
				Thread(method, module, player)
			end
		end)
	end,

	character_added = function(module, method)
		observe_characters(function(player, character, alive)
			if alive then
				Thread(method, module, player, character)
			end
		end)
	end,

	character_removing = function(module, method)
		observe_characters(function(player, character, alive)
			if not alive then
				Thread(method, module, player, character)
			end
		end)
	end,

	pre_simulation = every_frame(RunService.PreSimulation),
	post_simulation = every_frame(RunService.PostSimulation),
	heartbeat = every_frame(RunService.Heartbeat),
}

if RunService:IsClient() then
	hooks.pre_render = every_frame(RunService.PreRender)
	hooks.pre_animation = every_frame(RunService.PreAnimation)
end

if RunService:IsServer() then
	hooks.closing = function(module, method)
		game:BindToClose(function()
			method(module)
		end)
	end
end

const function connect_module(module: any)
	for name, hook in hooks do
		const method = module[name]
		if type(method) == "function" then
			hook(module, method)
		end
	end
end

--[ CONNECTING ]--

--[=[
	@within Lifecycles
	@function connect
	@param where Instance

	connects the methods of every feature in `where`, a ModuleScript or a
	folder of them. a ModuleScript inside another one is left out, as
	Bootstrapper does, and so is one that cannot be required

	:::caution
	call it once Bootstrapper has started the features, which warns about the
	ones that fail. a feature whose `init` failed is still connected
	:::
]=]
function Lifecycles.connect(where: Instance)
	if where:IsA("ModuleScript") then
		const ok, module = pcall(require :: any, where)
		if ok and type(module) == "table" then
			connect_module(module)
		end

		return
	end

	for _, child in where:GetChildren() do
		Lifecycles.connect(child)
	end
end

return table.freeze(Lifecycles)
