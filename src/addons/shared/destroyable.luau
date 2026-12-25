--!strict

const Void = require("@pkg/void")

--[ TYPES ]--

export type Destroyable = setmetatable<{
	_void: Void.Void,

	getvoid: (self: Destroyable) -> Void.Void,
	destroy: (self: Destroyable) -> (),
}, { __index: Destroyable }>

--[ CLASS ]--

local Destroyable = {}
Destroyable.__index = Destroyable

--[ CONSTRUCTOR ]--

--[=[
	Creates a new Destroyable with an internal Void for cleanup tracking.

	```lua
	local d = Destroyable.new()
	```

	@within Destroyable
	@function new
	@return Destroyable
]=]
function Destroyable.new(): Destroyable
	return setmetatable(
		{
			_void = Void.new(),
		},
		Destroyable
	) :: any
end

--[ GETTERS ]--

--[=[
	Returns the internal Void used for cleanup.

	```lua
	local scope = self:getvoid()
	```

	@within Destroyable
	@method getvoid
	@return Void.Void
]=]
function Destroyable.getvoid(self: Destroyable): Void.Void
	return self._void
end

--[ LIFECYCLE ]--

--[=[
	Destroys the object by cleaning its internal Void.

	```lua
	self:destroy()
	```

	@within Destroyable
	@method destroy
]=]
function Destroyable.destroy(self: Destroyable)
	self._void:destroy()
end

return Destroyable
