--!strict

const Hooks = require("@addons/shared/hooks")

--[=[
	@class Service
	@server

	makes the server side of a feature. its `on_` methods are called at the right time,
	they are listed in [Hooks]

	```lua
	const ShopService = {}
	ShopService.__index = ShopService

	function ShopService.on_start(self: ShopService)
		print("the shop is ready")
	end

	export type ShopService = typeof(ShopService)
	return Service.new(ShopService, { "DataService" }) :: ShopService
	```
]=]
const Service = {}

--[=[
	@within Service
	@function new
	@param service T
	@param dependencies { string }? -- the names of the modules to init first
	@return T

	returns `service`, which the Loader of the server then starts. nothing starts when
	a dependency does not exist, and the output says which one
]=]
function Service.new<T>(service: T, dependencies: { string }?): T
	return Hooks.add(service, dependencies)
end

return table.freeze(Service)
