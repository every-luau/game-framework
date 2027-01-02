--!strict

const Hooks = require("@addons/shared/hooks")

--[=[
	@class Controller
	@client

	makes the client side of a feature. its `on_` methods are called at the right time,
	they are listed in [Hooks]

	```lua
	const ShopController = {}
	ShopController.__index = ShopController

	function ShopController.on_start(self: ShopController)
		print("the shop is ready")
	end

	export type ShopController = typeof(ShopController)
	return Controller.new(ShopController, { "DataController" }) :: ShopController
	```
]=]
const Controller = {}

--[=[
	@within Controller
	@function new
	@param controller T
	@param dependencies { string }? -- the names of the modules to init first
	@return T

	returns `controller`, which the Loader of the client then starts. nothing starts when
	a dependency does not exist, and the output says which one
]=]
function Controller.new<T>(controller: T, dependencies: { string }?): T
	return Hooks.add(controller, dependencies)
end

return table.freeze(Controller)
