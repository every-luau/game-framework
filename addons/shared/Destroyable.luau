const Void = require("@addons/shared/Void")

export type Destroyable = setmetatable<{
	_void: Void.Void,
	GetVoid: (self: Destroyable) -> Void.Void,
	Destroy: (self: Destroyable) -> (),
}, { __index: Destroyable }>

local Destroyable = {}
Destroyable.__index = Destroyable

function Destroyable.is(value: unknown): boolean
	return type(value) == "table" and getmetatable(value) == Destroyable
end

function Destroyable.new(): Destroyable
	local self = setmetatable({}, Destroyable) :: Destroyable

	self._void = Void.new()

	return self
end

function Destroyable.GetVoid(self: Destroyable): Void.Void
	return self._void
end

function Destroyable.Destroy(self: Destroyable)
	self._void:Destroy()
end

return table.freeze({
	new = Destroyable.new,
	is = Destroyable.is,
})
