--!strict

const Hooks = require("@addons/shared/hooks")

--[=[
	@class Provider
	@client

	makes what runs first on a client, from ReplicatedFirst: a loading screen, the images to
	load. its `on_` methods are called at the right time, they are listed in [Hooks]

	```lua
	const LoadingProvider = {}
	LoadingProvider.__index = LoadingProvider

	function LoadingProvider.on_init(self: LoadingProvider)
		ReplicatedFirst:RemoveDefaultLoadingScreen()
	end

	function LoadingProvider.on_loaded(self: LoadingProvider)
		print("the game is here")
	end

	export type LoadingProvider = typeof(LoadingProvider)
	return Provider.new(LoadingProvider, { "DeviceProvider" }) :: LoadingProvider
	```

	a controller can require a provider, such as to close the loading screen

	:::caution
	a provider cannot require a controller, an interface or an addon of the client: they come
	after it
	:::
]=]
const Provider = {}

--[=[
	@within Provider
	@function new
	@param provider T
	@param dependencies { string }? -- the names of the providers to init first
	@return T

	returns `provider`, which the Loader of ReplicatedFirst then starts. nothing starts
	when a dependency is not a provider, and the output says which one
]=]
function Provider.new<T>(provider: T, dependencies: { string }?): T
	return Hooks.add(provider, dependencies)
end

return table.freeze(Provider)
