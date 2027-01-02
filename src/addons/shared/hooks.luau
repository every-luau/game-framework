--!strict

const RunService = game:GetService("RunService")

const Observe = require("@pkg/observe")
const Thread = require("@pkg/thread")

--[=[
	@class Hooks

	runs the `on_` methods of the services, the controllers, the interfaces and the
	providers. `Service.new`, `Controller.new`, `Interface.new` and `Provider.new` give
	their module to it, then Bootstrapper starts them

	| Method | Called |
	| --- | --- |
	| `on_init(self)` | one module at a time, after its dependencies, before the network opens |
	| `on_start(self)` | all at once, when every `on_init` is done |
	| `on_player_added(self, player)` | for each player now and later |
	| `on_player_removing(self, player)` | when a player leaves |
	| `on_character_added(self, player, character)` | for each character now and on every spawn |
	| `on_character_removing(self, player, character)` | when a character is removed |
	| `on_pre_simulation(self, delta_time)` | every frame, before physics |
	| `on_post_simulation(self, delta_time)` | every frame, after physics |
	| `on_heartbeat(self, delta_time)` | every frame, the older name of `on_post_simulation` |
	| `on_pre_render(self, delta_time)` | every frame, before rendering, client only |
	| `on_pre_animation(self, delta_time)` | every frame, before animations, client only |
	| `on_loaded(self)` | once everything that was in the place has arrived, client only |
	| `on_closing(self)` | when the server closes, which waits for it, server only |
]=]
const Hooks = {}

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
	on_player_added = function(module, method)
		observe_players(function(player, alive)
			if alive then
				Thread(method, module, player)
			end
		end)
	end,

	on_player_removing = function(module, method)
		observe_players(function(player, alive)
			if not alive then
				Thread(method, module, player)
			end
		end)
	end,

	on_character_added = function(module, method)
		observe_characters(function(player, character, alive)
			if alive then
				Thread(method, module, player, character)
			end
		end)
	end,

	on_character_removing = function(module, method)
		observe_characters(function(player, character, alive)
			if not alive then
				Thread(method, module, player, character)
			end
		end)
	end,

	on_pre_simulation = every_frame(RunService.PreSimulation),
	on_post_simulation = every_frame(RunService.PostSimulation),
	on_heartbeat = every_frame(RunService.Heartbeat),
}

if RunService:IsClient() then
	hooks.on_pre_render = every_frame(RunService.PreRender)
	hooks.on_pre_animation = every_frame(RunService.PreAnimation)

	hooks.on_loaded = function(module, method)
		task.spawn(function()
			if not game:IsLoaded() then
				game.Loaded:Wait()
			end

			method(module)
		end)
	end
end

if RunService:IsServer() then
	hooks.on_closing = function(module, method)
		game:BindToClose(function()
			method(module)
		end)
	end
end

const function connect(module: any)
	for name, hook in hooks do
		const method = module[name]
		if type(method) == "function" then
			hook(module, method)
		end
	end
end

--[ ADDING ]--

--[=[
	@within Hooks
	@function add
	@param module T
	@param dependencies { string }? -- the names of the modules to init first
	@return T

	gives `module` the `init` and the `start` that Bootstrapper calls. the methods other
	than `on_init` and `on_start` are connected once every module has started

	:::caution
	a module whose `on_init` failed is never started, so none of its methods is called
	:::
]=]
function Hooks.add<T>(module: T, dependencies: { string }?): T
	const target = module :: any
	const on_start: Method? = target.on_start

	target.dependencies = dependencies
	target.init = target.on_init

	target.start = function()
		task.defer(connect, target)

		if on_start then
			on_start(target)
		end
	end

	return module
end

return table.freeze(Hooks)
