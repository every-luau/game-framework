--!strict

--[=[
	@class Volume

	A pure CFrame + Size box. No signals, no scanning, no state — just geometry.
	`Region<T>` composes a Volume for its shape; use Volume directly when you
	only need containment checks with no reactivity.
]=]

--[ Types ]--
export type Volume = setmetatable<{ _cframe: CFrame, _size: Vector3 }, { __index: Volume }>

--[ Volume ]--
local Volume = {}
Volume.__index = Volume

function Volume.is(value: unknown): boolean
	return type(value) == "table" and getmetatable(value) == Volume
end

function Volume.new(cframe: CFrame, size: Vector3): Volume
	local self = setmetatable({}, Volume) :: any

	self._cframe = cframe
	self._size = size

	return self
end

function Volume.GetCFrame(self: Volume): CFrame
	return self._cframe
end

function Volume.GetSize(self: Volume): Vector3
	return self._size
end

function Volume.ContainsPoint(self: Volume, point: Vector3): boolean
	local relative = self._cframe:PointToObjectSpace(point)
	local half = self._size / 2

	return math.abs(relative.X) <= half.X and math.abs(relative.Y) <= half.Y and math.abs(relative.Z) <= half.Z
end

return table.freeze({
	new = Volume.new,
	is = Volume.is,
})
