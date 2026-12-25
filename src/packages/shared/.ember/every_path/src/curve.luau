--!strict

const offset = require("./offset")

--[=[
	@within Path
	@interface PathCurve
	.get_length (self: PathCurve) -> number -- in studs
	.get_position (self: PathCurve, alpha: number) -> Vector3
	.get_direction (self: PathCurve, alpha: number) -> Vector3 -- where it goes at that point, 1 stud long
	.get_cframe (self: PathCurve, alpha: number) -> CFrame -- the position, looking along the curve
	.get_closest (self: PathCurve, position: Vector3) -> (number, Vector3) -- the alpha and the position of the closest point

	a line through points with round corners, from [Path.curve]. `alpha` goes
	from 0, its start, to 1, its end, at the same speed all along
]=]
export type PathCurve = {
	get_length: (self: PathCurve) -> number,
	get_position: (self: PathCurve, alpha: number) -> Vector3,
	get_direction: (self: PathCurve, alpha: number) -> Vector3,
	get_cframe: (self: PathCurve, alpha: number) -> CFrame,
	get_closest: (self: PathCurve, position: Vector3) -> (number, Vector3),
}

type Piece = {
	from: Vector3,
	corner: Vector3?,
	to: Vector3,
	start: number,
	length: number,
	lengths: { number },
}

type Self = {
	_pieces: { Piece },
	_length: number,
}

const SAMPLES = 24
const REFINE = 20
const SMALLEST = 0.001

const Curve = {}
Curve.__index = Curve

const function bend(piece: Piece, time: number): Vector3
	const corner = piece.corner
	if not corner then
		return piece.from + (piece.to - piece.from) * time
	end

	const back = 1 - time
	return piece.from * (back * back) + corner * (2 * back * time) + piece.to * (time * time)
end

const function slope(piece: Piece, time: number): Vector3
	const corner = piece.corner
	if not corner then
		return offset.unit(piece.to - piece.from)
	end

	const along = (corner - piece.from) * (1 - time) + (piece.to - corner) * time
	if offset.length(along) > SMALLEST then
		return offset.unit(along)
	end

	const across = piece.to - piece.from
	return if offset.length(across) > SMALLEST then offset.unit(across) else offset.unit(corner - piece.from)
end

const function time_at(piece: Piece, distance: number): number
	if not piece.corner then
		return distance / piece.length
	end

	const lengths = piece.lengths
	for index = 2, #lengths do
		if distance <= lengths[index] then
			const before = lengths[index - 1]
			const part = (distance - before) / math.max(lengths[index] - before, SMALLEST / SAMPLES)

			return (index - 2 + math.min(part, 1)) / SAMPLES
		end
	end

	return 1
end

const function distance_at(piece: Piece, time: number): number
	if not piece.corner then
		return time * piece.length
	end

	const at = math.min(math.floor(time * SAMPLES), SAMPLES - 1)
	const before, after = piece.lengths[at + 1], piece.lengths[at + 2]

	return before + (after - before) * (time * SAMPLES - at)
end

const function find(self: Self, alpha: number): (Piece, number)
	const distance = math.clamp(alpha, 0, 1) * self._length
	for _, piece in self._pieces do
		if distance <= piece.start + piece.length then
			return piece, time_at(piece, math.max(distance - piece.start, 0))
		end
	end

	return self._pieces[#self._pieces], 1
end

const function closest_on(piece: Piece, position: Vector3): number
	if not piece.corner then
		const along = piece.to - piece.from
		return math.clamp(offset.dot(position - piece.from, along) / offset.dot(along, along), 0, 1)
	end

	const function gap(time: number): number
		return offset.length(bend(piece, time) - position)
	end

	local best = 0
	for index = 1, SAMPLES do
		if gap(index / SAMPLES) < gap(best) then
			best = index / SAMPLES
		end
	end

	local low, high = math.max(best - 1 / SAMPLES, 0), math.min(best + 1 / SAMPLES, 1)
	for _ = 1, REFINE do
		const third = (high - low) / 3
		if gap(low + third) < gap(high - third) then
			high -= third
		else
			low += third
		end
	end

	return (low + high) / 2
end

function Curve.get_length(self: Self): number
	return self._length
end

function Curve.get_position(self: Self, alpha: number): Vector3
	return bend(find(self, alpha))
end

function Curve.get_direction(self: Self, alpha: number): Vector3
	return slope(find(self, alpha))
end

function Curve.get_cframe(self: Self, alpha: number): CFrame
	const piece, time = find(self, alpha)
	return CFrame.lookAlong(bend(piece, time), slope(piece, time))
end

function Curve.get_closest(self: Self, position: Vector3): (number, Vector3)
	local alpha, closest, distance = 0, self._pieces[1].from, math.huge
	for _, piece in self._pieces do
		const time = closest_on(piece, position)
		const point = bend(piece, time)
		const gap = offset.length(point - position)

		if gap < distance then
			alpha = (piece.start + distance_at(piece, time)) / self._length
			closest = point
			distance = gap
		end
	end

	return alpha, closest
end

table.freeze(Curve)

const function without_doubles(points: { Vector3 }): { Vector3 }
	const kept = {}
	for _, point in points do
		if #kept == 0 or offset.length(point - kept[#kept]) > SMALLEST then
			table.insert(kept, point)
		end
	end

	return kept
end

const curve = {}

function curve.new(points: { Vector3 }, roundness: number): PathCurve?
	const corners = without_doubles(points)
	if #corners < 2 then
		return nil
	end

	const pieces: { Piece } = {}
	local length = 0

	const function add(from: Vector3, corner: Vector3?, to: Vector3)
		const piece: Piece = { from = from, corner = corner, to = to, start = length, length = 0, lengths = { 0 } }

		if corner then
			local last = from
			for index = 1, SAMPLES do
				const point = bend(piece, index / SAMPLES)
				piece.length += offset.length(point - last)
				table.insert(piece.lengths, piece.length)
				last = point
			end
		else
			piece.length = offset.length(to - from)
		end

		if piece.length > SMALLEST then
			length += piece.length
			table.insert(pieces, piece)
		end
	end

	local from = corners[1]
	for index = 2, #corners - 1 do
		const corner = corners[index]
		const back, forward = corners[index - 1] - corner, corners[index + 1] - corner
		const cut = math.min(roundness, offset.length(back) / 2, offset.length(forward) / 2)

		if cut > SMALLEST then
			const enter, leave = corner + offset.unit(back) * cut, corner + offset.unit(forward) * cut
			add(from, nil, enter)
			add(enter, corner, leave)
			from = leave
		else
			add(from, nil, corner)
			from = corner
		end
	end

	add(from, nil, corners[#corners])

	return setmetatable({ _pieces = pieces, _length = length }, Curve) :: any
end

return curve
