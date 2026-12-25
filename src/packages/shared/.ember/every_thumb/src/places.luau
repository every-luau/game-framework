--!strict

export type Slot = "LEFT" | "TOP_LEFT" | "TOP" | "FAR_LEFT" | "FAR_TOP_LEFT" | "FAR_TOP"

const Slot = table.freeze({
	Left = "LEFT" :: "LEFT",
	TopLeft = "TOP_LEFT" :: "TOP_LEFT",
	Top = "TOP" :: "TOP",
	FarLeft = "FAR_LEFT" :: "FAR_LEFT",
	FarTopLeft = "FAR_TOP_LEFT" :: "FAR_TOP_LEFT",
	FarTop = "FAR_TOP" :: "FAR_TOP",
})

export type Jump = {
	center: Vector2,
	size: number,
}

const ORDER: { Slot } = {
	Slot.Left,
	Slot.TopLeft,
	Slot.Top,
	Slot.FarLeft,
	Slot.FarTopLeft,
	Slot.FarTop,
}

const NEAR = 1.2
const FAR = 2.1

const SPOTS: { [Slot]: { angle: number, distance: number } } = {
	[Slot.Left] = { angle = 180, distance = NEAR },
	[Slot.TopLeft] = { angle = 135, distance = NEAR },
	[Slot.Top] = { angle = 90, distance = NEAR },
	[Slot.FarLeft] = { angle = 180, distance = FAR },
	[Slot.FarTopLeft] = { angle = 135, distance = FAR },
	[Slot.FarTop] = { angle = 90, distance = FAR },
}

const SMALL_SCREEN = 500

const places = {}

function places.default_jump(screen: Vector2): Jump
	if math.min(screen.X, screen.Y) <= SMALL_SCREEN then
		return { center = Vector2.new(-60, -55), size = 70 }
	end

	return { center = Vector2.new(-110, -150), size = 120 }
end

function places.size_of(scale: number, jump: Jump): UDim2
	const side = math.round(jump.size * scale)
	return UDim2.fromOffset(side, side)
end

function places.position_at(offset: Vector2, jump: Jump): UDim2
	return UDim2.new(
		1,
		math.round(jump.center.X + offset.X * jump.size),
		1,
		math.round(jump.center.Y + offset.Y * jump.size)
	)
end

function places.position_of(slot: Slot, jump: Jump): UDim2
	const spot = SPOTS[slot]
	const angle = math.rad(spot.angle)

	return places.position_at(Vector2.new(math.cos(angle), -math.sin(angle)) * spot.distance, jump)
end

function places.is_slot(value: any): boolean
	return SPOTS[value] ~= nil
end

places.SCALE = 0.8
places.Slot = Slot
places.ORDER = ORDER

return places
