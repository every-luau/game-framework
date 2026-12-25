--!strict

const PathfindingService = game:GetService("PathfindingService")

const offset = require("./offset")
const reasons = require("./reasons")

export type Step = {
	position: Vector3,
	jump: boolean,
	link: boolean,
	label: string,
}

export type Agent = {
	radius: number?,
	height: number?,
	jump: boolean,
	climb: boolean,
	costs: { [string]: number },
}

export type Size = {
	radius: number,
	height: number,
}

const LONGEST = 3000
const PLANE_MARGIN = 1
const SECONDS_AHEAD = 1 / 16
const CLIMB = "Climb"
const LOOSE = 0.25

const Reason = reasons.Reason
const route = {}

function route.size_of(rig: Model, root: BasePart): Size
	local radius, lowest, highest = 0, 0, 0
	for _, part in rig:GetDescendants() do
		const is_worn = part:FindFirstAncestorWhichIsA("Accoutrement") or part:FindFirstAncestorWhichIsA("BackpackItem")
		if part:IsA("BasePart") and not is_worn then
			const place = root.CFrame:PointToObjectSpace(part.Position)
			const half = part.Size / 2

			radius = math.max(radius, math.abs(place.X) + half.X, math.abs(place.Z) + half.Z)
			lowest = math.min(lowest, place.Y - half.Y)
			highest = math.max(highest, place.Y + half.Y)
		end
	end

	return {
		radius = math.max(math.ceil(radius - LOOSE), 1),
		height = math.max(math.round(highest - lowest), 2),
	}
end

function route.create(agent: Agent, size: Size): any
	return PathfindingService:CreatePath({
		AgentRadius = agent.radius or size.radius,
		AgentHeight = agent.height or size.height,
		AgentCanJump = agent.jump,
		AgentCanClimb = agent.climb,
		Costs = table.clone(agent.costs),
	})
end

function route.compute(path: any, from: Vector3, to: Vector3): ({ Step }?, reasons.Reason?, string?)
	if offset.length(to - from) > LONGEST then
		return nil, Reason.TooFar, nil
	end

	const ok, err = pcall(path.ComputeAsync, path, from, to)
	if not ok then
		return nil, Reason.Errored, tostring(err)
	end

	const steps: { Step } = {}

	if path.Status == Enum.PathStatus.Success then
		for _, waypoint in path:GetWaypoints() do
			table.insert(steps, {
				position = waypoint.Position,
				jump = waypoint.Action == Enum.PathWaypointAction.Jump,
				link = waypoint.Action == Enum.PathWaypointAction.Custom,
				label = waypoint.Label,
			})
		end
	end

	if #steps == 0 then
		return nil, Reason.NoPath, nil
	end

	return steps, nil, nil
end

function route.is_climb(step: Step): boolean
	return step.link and step.label == CLIMB
end

function route.has_passed(before: Vector3, step: Step, position: Vector3, speed: number): boolean
	const along = step.position - before
	const line = if route.is_climb(step) then along else offset.flat(along)

	if offset.length(line) < 0.001 then
		return true
	end

	const left = offset.dot(offset.unit(line), step.position - position)
	return left < math.max(PLANE_MARGIN, speed * SECONDS_AHEAD)
end

function route.first_of(steps: { Step }, position: Vector3): number
	local index = math.min(2, #steps)
	while index < #steps do
		const step = steps[index]
		const is_close = offset.length(offset.flat(step.position - position)) < 6

		if step.jump or step.link or not is_close or not route.has_passed(steps[index - 1].position, step, position, 0) then
			break
		end

		index += 1
	end

	return index
end

function route.is_within(steps: { Step }, index: number, feet: Vector3, reach: number): boolean
	local left = reach
	local from = feet

	for at = index, #steps do
		left -= offset.length(steps[at].position - from)
		from = steps[at].position

		if left < 0 then
			return false
		end
	end

	return true
end

return route
