--!strict

const offset = {}

function offset.length(of: Vector3): number
	return vector.magnitude(of :: any)
end

function offset.unit(of: Vector3): Vector3
	return vector.normalize(of :: any) :: any
end

function offset.dot(a: Vector3, b: Vector3): number
	return vector.dot(a :: any, b :: any)
end

function offset.flat(of: Vector3): Vector3
	return Vector3.new(of.X, 0, of.Z)
end

return table.freeze(offset)
