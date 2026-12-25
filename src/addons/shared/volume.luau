--!strict

--[=[
	@class Volume

	A pure CFrame + Size box. No signals, no scanning, no state — just geometry.
	`Region<T>` composes a Volume for its shape; use Volume directly when you
	only need containment checks with no reactivity.
]=]

--[ TYPES ]--
export type Volume = setmetatable<{ _cframe: CFrame, _size: Vector3 }, { __index: Volume }>

--[ VOLUME ]--
local Volume = {}
Volume.__index = Volume

--[=[
	@within Volume
	@param value unknown
	@return boolean

	Returns whether the given value is a Volume.
]=]
function Volume.is(value: unknown): boolean
	return type(value) == "table" and getmetatable(value) == Volume
end

--[=[
	@within Volume
	@param cframe CFrame
	@param size Vector3
	@return Volume

	Creates a new Volume from a CFrame and a full size.
]=]
function Volume.new(cframe: CFrame, size: Vector3): Volume
	local self = setmetatable({}, Volume) :: any

	self._cframe = cframe
	self._size = size

	return self
end

--[=[
	@within Volume
	@method GetCFrame
	@return CFrame

	Returns the Volume's CFrame.
]=]
function Volume.getcframe(self: Volume): CFrame
	return self._cframe
end

--[=[
	@within Volume
	@method GetSize
	@return Vector3

	Returns the Volume's full size.
]=]
function Volume.getsize(self: Volume): Vector3
	return self._size
end

--[=[
	@within Volume
	@method ContainsPoint
	@param point Vector3
	@return boolean

	Returns whether the given world point lies inside the Volume. Same trick
	QuickZone's `Geometry.isPointInShape` uses for its Block shape: `vector.abs`
	+ `vector.min` instead of three separate `math.abs`/comparisons.
]=]
function Volume.containspoint(self: Volume, point: Vector3): boolean
	const localPoint = (vector.abs(self._cframe:PointToObjectSpace(point) :: any) :: any) :: Vector3
	const halfSize = self._size / 2

	return ((vector.min(localPoint :: any, halfSize :: any) :: any) :: Vector3) == localPoint
end

return table.freeze({
	new = Volume.new,
	is = Volume.is,
})
