--!strict
--[=[
	@class Path

	Path walks an NPC to a place or behind a target, around walls, over gaps and up ladders

	it finds the way with the pathfinding of Roblox, finds it again when the
	target moves or something blocks the way, and gets the NPC out when it is
	stuck

	```lua
	local Path = require(path.to.Path)

	local path = Path.new(zombie)

	-- behind a player, until something else is asked, even after they respawn
	path:follow(player)
	path.arrived:connect(function()
		bite(player)
	end)

	-- to a place, once
	local reached, reason = path:move_to(door.Position):await()
	if not reached and reason == Path.Reason.NoPath then
		print("the door is closed off")
	end
	```

	:::info
	the size of the NPC comes from its parts, so a boss does not try the doors
	made for players. [Path:set_size] changes it
	:::

	:::info
	on the server, the NPC is simulated by the server from its first walk, with
	`SetNetworkOwner(nil)`. Roblox would hand it to the closest player otherwise,
	which makes it stutter
	:::

	:::caution
	to walk the character of a player, run it on their client and turn their
	controls off first, or both will move it
	:::
]=]

const Players = game:GetService("Players")
const RunService = game:GetService("RunService")

const Future = require("./packages/roblox/Future")
const Signal = require("./packages/roblox/Signal")
const Void = require("./packages/roblox/Void")

const curve = require("@self/curve")
const dots = require("@self/dots")
const offset = require("@self/offset")
const reasons = require("@self/reasons")
const route = require("@self/route")

--[ TYPES ]--

export type Signal<T...> = Signal.Signal<T...>
export type PathCurve = curve.PathCurve

--[=[
	@within Path
	@interface Status
	.Ready "READY" -- nothing to do
	.Waiting "WAITING" -- looking for the way, or the player to follow has no character
	.Walking "WALKING"
	.Arrived "ARRIVED" -- close enough. behind a target, it walks again when the target leaves
	.Failed "FAILED" -- there is no way. behind a target, it tries again every second

	what the NPC is doing, in `Path.Status`, from [Path:get_status] and
	[Path.status_changed]
]=]
export type Status = reasons.Status

--[=[
	@within Path
	@interface Reason
	.NoPath "NO_PATH" -- no way there, for the size and the costs of the NPC
	.TooFar "TOO_FAR" -- further than 3000 studs, the limit of Roblox
	.Stuck "STUCK" -- it did not move, after 3 tries
	.Gone "GONE" -- the NPC died, or what it was walking to was destroyed
	.Stopped "STOPPED" -- by [Path:stop], or by another place to go
	.Errored "ERRORED" -- Roblox could not look for the way

	why the NPC did not get there, in `Path.Reason`
]=]
export type Reason = reasons.Reason

--[=[
	@within Path
	@type Target Vector3 | BasePart | Model | Attachment | Player

	where to go. a player is their character, the next one too after they respawn
]=]
export type Target = Vector3 | BasePart | Model | Attachment | Player

--[=[
	@within Path
	@type Link (rig: Model, from: Vector3, to: Vector3) -> ()

	takes the NPC across a `PathfindingLink`, see [Path:set_link]
]=]
export type Link = (rig: Model, from: Vector3, to: Vector3) -> ()

export type Path = {
	arrived: Signal<>,
	failed: Signal<Reason>,
	status_changed: Signal<Status>,
	set_size: (self: Path, radius: number, height: number) -> Path,
	set_jump: (self: Path, can_jump: boolean) -> Path,
	set_climb: (self: Path, can_climb: boolean) -> Path,
	set_cost: (self: Path, name: string | Enum.Material, cost: number) -> Path,
	set_link: (self: Path, label: string, callback: Link) -> Path,
	set_distance: (self: Path, distance: number) -> Path,
	set_direct: (self: Path, direct: boolean) -> Path,
	set_debug: (self: Path, debug: boolean) -> Path,
	follow: (self: Path, target: Target) -> Path,
	move_to: (self: Path, target: Target) -> Future.Future<(boolean, Reason?)>,
	stop: (self: Path) -> (),
	get_status: (self: Path) -> Status,
	get_target: (self: Path) -> Target?,
	get_rig: (self: Path) -> Model,
	destroy: (self: Path) -> (),
}

type Trip = {
	target: Target,
	once: boolean,
	pass: ((reached: boolean, reason: Reason?) -> ())?,
	future: any,
	steps: { route.Step }?,
	index: number,
	before: Vector3,
	goal: Vector3,
	compute_at: number,
	tries: number,
	best: number,
	best_at: number,
	stuck_at: Vector3,
	linking: boolean,
}

type Self = {
	arrived: Signal<>,
	failed: Signal<Reason>,
	status_changed: Signal<Status>,
	_rig: Model,
	_humanoid: Humanoid,
	_agent: route.Agent,
	_path: any,
	_blocked: RBXScriptConnection?,
	_links: { [string]: Link },
	_distance: number,
	_direct: boolean,
	_debug: boolean,
	_dots: Folder?,
	_status: Status,
	_trip: Trip?,
	_computing: boolean,
	_owned: boolean,
	_destroyed: boolean,
	_heartbeat: RBXScriptConnection?,
	_void: Void.Void,
}

--[ CONSTANTS ]--

const Status = reasons.Status
const Reason = reasons.Reason

const DISTANCE = 4
const LEAVES_AFTER = 2
const SLOWEST = 0.05
const MOVED = 3
const RETRY = 1
const SOONEST, LATEST = 0.2, 1
const STUCK_AFTER = 1
const MOST_TRIES = 3
const PROGRESS = 0.5
const LOST = 8
const UNSTUCK = 6
const HIGHER = 8
const BUSY = {
	[Enum.HumanoidStateType.Freefall] = true,
	[Enum.HumanoidStateType.Jumping] = true,
	[Enum.HumanoidStateType.FallingDown] = true,
	[Enum.HumanoidStateType.Ragdoll] = true,
	[Enum.HumanoidStateType.GettingUp] = true,
}

--[ CLASS ]--

const Path = {}
Path.__index = Path

--[=[
	@within Path
	@prop arrived Signal<>
	@readonly

	fires when the NPC is close enough to where it goes. behind a target, it
	fires once for each time the NPC catches up, not while it stays close
]=]

--[=[
	@within Path
	@prop failed Signal<Reason>
	@readonly

	fires with the [Reason] when the NPC cannot get there. it does not fire for
	`Stopped`
]=]

--[=[
	@within Path
	@prop status_changed Signal<Status>
	@readonly

	fires with the new [Status]
]=]

--[ INTERNAL ]--

const function locate(target: Target): (Vector3?, boolean)
	if typeof(target) == "Vector3" then
		return target, false
	end

	const instance = target :: Instance
	if not instance:IsDescendantOf(game) then
		return nil, true
	end

	if instance:IsA("Player") then
		const character = instance.Character
		const humanoid = character and character:FindFirstChildOfClass("Humanoid")
		const root = humanoid and humanoid.RootPart

		return if root and (humanoid :: Humanoid).Health > 0 then root.Position else nil, false
	elseif instance:IsA("Model") then
		return instance:GetPivot().Position, false
	elseif instance:IsA("Attachment") then
		return instance.WorldPosition, false
	end

	return (instance :: BasePart).Position, false
end

const function set_status(self: Self, status: Status)
	if self._status ~= status then
		self._status = status
		self.status_changed:fire(status)
	end
end

const function stand(self: Self)
	self._humanoid:Move(Vector3.zero)
end

const function clear_steps(self: Self, trip: Trip)
	trip.steps = nil

	if self._blocked then
		self._blocked:Disconnect()
		self._blocked = nil
	end

	if self._dots then
		self._dots:Destroy()
		self._dots = nil
	end
end

const function let_go(self: Self): Trip?
	const trip = self._trip
	if not trip then
		return nil
	end

	clear_steps(self, trip)
	self._trip = nil

	if self._heartbeat then
		self._heartbeat:Disconnect()
		self._heartbeat = nil
	end

	stand(self)
	return trip
end

const function finish(self: Self, status: Status, reached: boolean, reason: Reason?)
	const trip = let_go(self)
	if not trip then
		return
	end

	set_status(self, status)

	if reached then
		self.arrived:fire()
	elseif reason and reason ~= Reason.Stopped then
		self.failed:fire(reason)
	end

	if trip.pass then
		trip.pass(reached, reason)
	end
end

const function feet_of(self: Self, root: BasePart): Vector3
	const humanoid = self._humanoid
	const legs = if humanoid.RigType == Enum.HumanoidRigType.R6 then 2 else 0

	return root.Position - Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2 + legs, 0)
end

const function arrive(self: Self, trip: Trip, goal: Vector3)
	if trip.once then
		finish(self, Status.Arrived, true)
		return
	end

	clear_steps(self, trip)
	stand(self)
	trip.tries = 0
	trip.goal = goal

	if self._status ~= Status.Arrived then
		set_status(self, Status.Arrived)
		self.arrived:fire()
	end
end

const function give_up(self: Self, trip: Trip, reason: Reason)
	if trip.once then
		finish(self, Status.Failed, false, reason)
		return
	end

	clear_steps(self, trip)
	stand(self)
	trip.tries = 0
	trip.compute_at = os.clock() + RETRY

	if self._status ~= Status.Failed then
		set_status(self, Status.Failed)
		self.failed:fire(reason)
	end
end

const function jump(self: Self)
	if self._agent.jump then
		self._humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
	end
end

const function head_to(self: Self, trip: Trip, index: number)
	const steps = trip.steps :: { route.Step }
	const step = steps[index]

	trip.index = index
	trip.best = math.huge
	trip.best_at = os.clock()

	if step and step.jump then
		jump(self)
	end
end

--[ FINDING THE WAY ]--

const function path_of(self: Self, root: BasePart): any
	if not self._path then
		self._path = route.create(self._agent, route.size_of(self._rig, root))
	end

	return self._path
end

const function watch_blocked(self: Self, trip: Trip, path: any)
	if self._blocked then
		self._blocked:Disconnect()
	end

	self._blocked = path.Blocked:Connect(function(index: number)
		if self._trip == trip and trip.steps and index >= trip.index then
			clear_steps(self, trip)
			trip.compute_at = 0
		end
	end)
end

const function look_for_way(self: Self, trip: Trip, root: BasePart, goal: Vector3)
	self._computing = true

	task.spawn(function()
		const path = path_of(self, root)
		const from = root.Position
		const steps, reason, detail = route.compute(path, from, goal)

		self._computing = false

		if self._trip ~= trip or trip.linking or self._path ~= path then
			return
		end

		if not steps then
			if trip.steps and reason == Reason.NoPath then
				trip.compute_at = os.clock() + LATEST
			else
				give_up(self, trip, reason :: Reason)
			end

			if detail then
				warn(`[Path] Roblox could not look for the way of {self._rig}: {detail}`)
			end

			return
		end

		clear_steps(self, trip)
		trip.steps = steps
		trip.goal = goal
		trip.before = feet_of(self, root)
		trip.compute_at = os.clock() + math.clamp(offset.length(goal - from) / 200, SOONEST, LATEST)

		watch_blocked(self, trip, path)
		head_to(self, trip, route.first_of(steps, feet_of(self, root)))
		set_status(self, Status.Walking)

		if self._debug and self._trip == trip then
			self._dots = dots.draw(steps)
		end
	end)
end

--[ WALKING ]--

const function cross_link(self: Self, trip: Trip, link: Link, from: Vector3, to: Vector3)
	trip.linking = true
	stand(self)

	task.spawn(function()
		const ok, err = pcall(link, self._rig, from, to)
		trip.linking = false

		if self._trip == trip then
			clear_steps(self, trip)
			trip.compute_at = 0
		end

		if not ok then
			error(`[Path] a link errored: {err}`, 0)
		end
	end)
end

const function is_free(self: Self): boolean
	const humanoid = self._humanoid
	return humanoid.WalkSpeed > 0 and not humanoid.Sit and not humanoid.PlatformStand
end

const function check_stuck(self: Self, trip: Trip, position: Vector3, has_moved: boolean)
	const now = os.clock()

	if has_moved or not is_free(self) then
		trip.best_at = now
	elseif now - trip.best_at > STUCK_AFTER then
		trip.tries = if offset.length(position - trip.stuck_at) > UNSTUCK then 1 else trip.tries + 1
		trip.stuck_at = position
		trip.best = math.huge
		trip.best_at = now

		if trip.tries >= MOST_TRIES then
			give_up(self, trip, Reason.Stuck)
		else
			jump(self)
			clear_steps(self, trip)
			trip.compute_at = 0
		end
	end
end

const function walk(self: Self, trip: Trip, root: BasePart, goal: Vector3, is_busy: boolean)
	const steps = trip.steps :: { route.Step }
	const position = feet_of(self, root)

	while not is_busy and steps[trip.index] do
		const step = steps[trip.index]
		const before = if trip.index > 1 then steps[trip.index - 1].position else trip.before
		const link = if step.link then self._links[step.label] else nil

		if link then
			cross_link(self, trip, link, before, step.position)
			return
		end

		if not route.has_passed(before, step, position, self._humanoid.WalkSpeed) then
			break
		end

		head_to(self, trip, trip.index + 1)

		const after = steps[trip.index]
		if after and after.jump then
			break
		end
	end

	const step = steps[trip.index]
	if not step then
		if offset.length(goal - trip.goal) <= math.max(MOVED, self._distance) then
			arrive(self, trip, goal)
		else
			clear_steps(self, trip)
		end

		return
	end

	const gap = step.position - position
	const flat = offset.flat(gap)
	const before = if trip.index > 1 then steps[trip.index - 1].position else trip.before

	if offset.length(flat) > offset.length(step.position - before) + LOST then
		clear_steps(self, trip)
		trip.compute_at = 0

		return
	end

	const is_climb = route.is_climb(step)
	const heading = if is_climb and offset.length(flat) < 1 then self._humanoid.MoveDirection else flat
	const direction = if is_climb then heading + Vector3.new(0, gap.Y, 0) else heading

	if offset.length(direction) > 0 then
		self._humanoid:Move(offset.unit(direction))
	end

	const left = if is_climb then offset.length(gap) else offset.length(flat)
	const is_closer = left < trip.best - math.min(PROGRESS, self._humanoid.WalkSpeed / 8)

	if is_closer then
		trip.best = left
	end

	check_stuck(self, trip, position, is_closer or is_busy)
end

const function walk_straight(self: Self, trip: Trip, root: BasePart, goal: Vector3)
	const position = root.Position
	const gap = offset.flat(goal - position)

	if offset.length(gap) <= self._distance then
		arrive(self, trip, goal)
		return
	elseif os.clock() < trip.compute_at then
		return
	end

	self._humanoid:Move(offset.unit(gap))
	set_status(self, Status.Walking)

	const has_moved = offset.length(position - trip.before) > PROGRESS
	if has_moved then
		trip.before = position
	end

	if self._trip == trip then
		check_stuck(self, trip, position, has_moved)
	end
end

const function stay_close(self: Self, ahead: Vector3, gap: number)
	const pace = (gap - self._distance) / LEAVES_AFTER
	if pace > SLOWEST then
		self._humanoid:Move(offset.unit(ahead) * math.min(pace, 1))
	else
		stand(self)
	end
end

const function update(self: Self)
	const trip = self._trip
	if not trip then
		return
	end

	if trip.future and trip.future:get_status() == Future.Status.Cancelled then
		finish(self, Status.Ready, false, Reason.Stopped)
		return
	end

	const goal, is_gone = locate(trip.target)
	const root = self._humanoid.RootPart

	if is_gone or not root then
		finish(self, Status.Failed, false, Reason.Gone)
		return
	end

	if trip.linking then
		return
	end

	if not goal then
		clear_steps(self, trip)
		stand(self)
		set_status(self, Status.Waiting)

		return
	end

	const ahead = offset.flat(goal - root.Position)
	const gap = offset.length(ahead)

	if self._status == Status.Arrived then
		if gap <= self._distance + LEAVES_AFTER and math.abs(goal.Y - trip.goal.Y) < HIGHER then
			stay_close(self, ahead, gap)
			return
		end

		set_status(self, Status.Waiting)
	end

	if self._direct then
		walk_straight(self, trip, root, goal)
		return
	end

	const is_busy = BUSY[self._humanoid:GetState()] == true
	const steps = trip.steps
	const moved = offset.length(goal - trip.goal)

	if steps and route.is_within(steps, trip.index, feet_of(self, root), self._distance - moved) then
		arrive(self, trip, goal)
		return
	end

	const is_stale = not steps or moved > math.max(MOVED, gap / 10)
	if is_stale and not is_busy and not self._computing and os.clock() >= trip.compute_at then
		look_for_way(self, trip, root, goal)
	end

	if trip.steps and self._trip == trip then
		walk(self, trip, root, goal, is_busy)
	end
end

const function own(self: Self)
	const root = self._humanoid.RootPart
	if self._owned or not root or not RunService:IsServer() or Players:GetPlayerFromCharacter(self._rig) then
		return
	end

	self._owned = true

	if root:CanSetNetworkOwnership() then
		root:SetNetworkOwner(nil)
	end
end

const function is_target(value: any): boolean
	if typeof(value) == "Vector3" then
		return value == value
	end

	return typeof(value) == "Instance"
		and (value:IsA("BasePart") or value:IsA("Model") or value:IsA("Attachment") or value:IsA("Player"))
end

const function start(self: Self, target: Target, once: boolean): Trip
	if self._destroyed then
		error("[Path] this path was destroyed, or its NPC died", 3)
	elseif not is_target(target) then
		error(`[Path] a target is a Vector3, a part, a model, an attachment or a player, got {typeof(target)}`, 3)
	end

	const last = let_go(self)
	own(self)

	const trip: Trip = {
		target = target,
		once = once,
		pass = nil,
		future = nil,
		steps = nil,
		index = 1,
		before = Vector3.zero,
		goal = Vector3.zero,
		compute_at = 0,
		tries = 0,
		best = math.huge,
		best_at = 0,
		stuck_at = Vector3.zero,
		linking = false,
	}

	self._trip = trip
	self._heartbeat = RunService.Heartbeat:Connect(function()
		update(self)
	end)

	set_status(self, Status.Waiting)

	if last and last.pass then
		last.pass(false, Reason.Stopped)
	end

	return trip
end

const function change_agent(self: Self)
	self._path = nil

	if self._trip then
		self._trip.compute_at = 0
		clear_steps(self, self._trip)
	end
end

--[ GOING SOMEWHERE ]--

--[=[
	@within Path
	@method follow
	@param target Target
	@return Path
	@error "a target is a Vector3, a part, a model, an attachment or a player"

	walks behind `target` until [Path:stop] or another place to go. it stops at
	[Path:set_distance], walks again when the target leaves, and keeps trying
	every second while there is no way

	```lua
	path:follow(player)
	path.failed:connect(function(reason)
		if reason == Path.Reason.NoPath then
			roar(zombie)
		end
	end)
	```
]=]
function Path.follow(self: Self, target: Target): any
	start(self, target, false)
	return self
end

--[=[
	@within Path
	@method move_to
	@param target Target
	@return Future<boolean, Reason?>
	@error "a target is a Vector3, a part, a model, an attachment or a player"

	walks to `target` once. gives true when the NPC is there, or false and the
	[Reason]. cancelling the future stops the NPC

	```lua
	for _, point in patrol do
		if not path:move_to(point):await() then
			break
		end
	end
	```
]=]
function Path.move_to(self: Self, target: Target): any
	const trip = start(self, target, true)

	const future = Future.new(function(pass)
		trip.pass = pass

		if self._trip ~= trip then
			pass(false, Reason.Stopped)
		end
	end)

	trip.future = future
	return future
end

--[=[
	@within Path
	@method stop

	stops the NPC where it is
]=]
function Path.stop(self: Self)
	finish(self, Status.Ready, false, Reason.Stopped)
end

--[=[
	@within Path
	@method get_status
	@return Status

	returns what the NPC is doing
]=]
function Path.get_status(self: Self): Status
	return self._status
end

--[=[
	@within Path
	@method get_target
	@return Target?

	returns where the NPC is going, or nil when it is not going anywhere
]=]
function Path.get_target(self: Self): Target?
	return if self._trip then self._trip.target else nil
end

--[=[
	@within Path
	@method get_rig
	@return Model

	returns the NPC
]=]
function Path.get_rig(self: Self): Model
	return self._rig
end

--[ SETTINGS ]--

--[=[
	@within Path
	@method set_size
	@param radius number -- half of its width, in studs
	@param height number
	@return Path
	@error "set_size needs two numbers above 0"

	sets the room the NPC needs to go through. it is measured on its parts by
	default, without its accessories
]=]
function Path.set_size(self: Self, radius: number, height: number): any
	if type(radius) ~= "number" or type(height) ~= "number" or not (radius > 0 and height > 0) then
		error(`[Path] set_size needs two numbers above 0, got {tostring(radius)} and {tostring(height)}`, 2)
	end

	self._agent.radius = math.max(math.round(radius), 1)
	self._agent.height = math.max(math.round(height), 1)
	change_agent(self)

	return self
end

--[=[
	@within Path
	@method set_jump
	@param can_jump boolean
	@return Path

	lets the NPC jump to get somewhere, which is the default
]=]
function Path.set_jump(self: Self, can_jump: boolean): any
	self._agent.jump = can_jump == true
	change_agent(self)

	return self
end

--[=[
	@within Path
	@method set_climb
	@param can_climb boolean
	@return Path

	lets the NPC climb trusses. it does not by default
]=]
function Path.set_climb(self: Self, can_climb: boolean): any
	self._agent.climb = can_climb == true
	change_agent(self)

	return self
end

--[=[
	@within Path
	@method set_cost
	@param name string | Enum.Material -- a material, or the `Label` of a `PathfindingModifier` or a `PathfindingLink`
	@param cost number
	@return Path
	@error "set_cost needs a cost from 0"

	makes the NPC avoid something. everything costs 1, so with 20 it goes
	through water only when the way around is 20 times longer. `math.huge` closes
	it for good

	```lua
	Path.new(zombie):set_cost(Enum.Material.Water, 20):set_cost("SafeZone", math.huge)
	```
]=]
function Path.set_cost(self: Self, name: string | Enum.Material, cost: number): any
	if type(cost) ~= "number" or not (cost >= 0) then
		error(`[Path] set_cost needs a cost from 0, got {tostring(cost)}`, 2)
	end

	self._agent.costs[if typeof(name) == "EnumItem" then name.Name else name :: string] = cost
	change_agent(self)

	return self
end

--[=[
	@within Path
	@method set_link
	@param label string -- the `Label` of the `PathfindingLink`
	@param callback Link
	@return Path

	runs `callback` when the NPC reaches a `PathfindingLink`, to take it to the
	other side: a boat, a teleporter, a door to open. it can yield, and the NPC
	looks for its way again from where the callback leaves it. without a
	callback, the NPC walks straight to the other side
	```lua
	path:set_link("Teleporter", function(rig, from, to)
		task.wait(1)
		rig:PivotTo(CFrame.new(to + Vector3.yAxis * 3))
	end)
	```
]=]
function Path.set_link(self: Self, label: string, callback: Link): any
	self._links[label] = callback
	return self
end

--[=[
	@within Path
	@method set_distance
	@param distance number -- 4 by default
	@return Path
	@error "set_distance needs a number from 0"

	sets how close to its target the NPC stops, in studs along the way, so it
	does not stop behind a wall
]=]
function Path.set_distance(self: Self, distance: number): any
	if type(distance) ~= "number" or not (distance >= 0) then
		error(`[Path] set_distance needs a number from 0, got {tostring(distance)}`, 2)
	end

	self._distance = distance
	return self
end

--[=[
	@within Path
	@method set_direct
	@param direct boolean
	@return Path

	makes the NPC walk straight to its target, without looking for a way. it
	costs almost nothing, for a pet or a crowd of enemies in an open field, but
	it does not go around walls
]=]
function Path.set_direct(self: Self, direct: boolean): any
	self._direct = direct == true
	change_agent(self)

	return self
end

--[=[
	@within Path
	@method set_debug
	@param debug boolean
	@return Path

	shows the way in the world: green to walk, orange to jump, blue for a ladder
	or a link
]=]
function Path.set_debug(self: Self, debug: boolean): any
	self._debug = debug == true
	change_agent(self)

	return self
end

--[ LIFECYCLE ]--

--[=[
	@within Path
	@method destroy

	stops the NPC and lets go of it. it happens on its own when the NPC dies or
	is destroyed, with `Gone` as the reason
]=]
function Path.destroy(self: Self)
	if self._destroyed then
		return
	end

	finish(self, Status.Ready, false, Reason.Stopped)
	self._destroyed = true
	self._void:clean()

	self.arrived:destroy()
	self.failed:destroy()
	self.status_changed:destroy()
end

--[ CONSTRUCTORS ]--

--[=[
	@within Path
	@function new
	@param rig Model -- with a Humanoid
	@return Path
	@error "Path.new needs a Model with a Humanoid"

	makes the path of an NPC. keep one for each NPC, and tell it where to go as
	many times as needed

	```lua
	local path = Path.new(boss)
		:set_climb(true)
		:set_cost(Enum.Material.CrackedLava, math.huge)
		:set_distance(10)
	```
]=]
const function new(rig: Model): Path
	const humanoid = if typeof(rig) == "Instance" and rig:IsA("Model")
		then rig:FindFirstChildOfClass("Humanoid")
		else nil

	if not humanoid then
		error(`[Path] Path.new needs a Model with a Humanoid, got {typeof(rig)} {tostring(rig)}`, 2)
	end

	const void = Void.new()

	const self: Self = setmetatable({
		arrived = Signal.new(),
		failed = Signal.new(),
		status_changed = Signal.new(),
		_rig = rig,
		_humanoid = humanoid,
		_agent = { radius = nil, height = nil, jump = true, climb = false, costs = {} },
		_path = nil,
		_blocked = nil,
		_links = {},
		_distance = DISTANCE,
		_direct = false,
		_debug = false,
		_dots = nil,
		_status = Status.Ready,
		_trip = nil,
		_computing = false,
		_owned = false,
		_destroyed = false,
		_heartbeat = nil,
		_void = void,
	}, Path) :: any

	const function on_gone()
		finish(self, Status.Failed, false, Reason.Gone)
		Path.destroy(self)
	end

	void:add(humanoid.Died:Connect(on_gone))
	void:add(rig.Destroying:Connect(on_gone))

	return self :: any
end

--[=[
	@within Path
	@function find
	@param from Vector3
	@param to Vector3
	@return Future<{ Vector3 }?, Reason?>

	finds a way without walking it, for the size of a player, like a trail on the
	ground that shows where to go. gives the points of the way, or nil and the
	[Reason]

	```lua
	local points = Path.find(root.Position, quest.Position):await()
	if points then
		draw_trail(Path.curve(points))
	end
	```
]=]
const function find(from: Vector3, to: Vector3): Future.Future<({ Vector3 }?, Reason?)>
	return Future.new(function(pass)
		const agent = { radius = nil, height = nil, jump = true, climb = false, costs = {} }
		const steps, reason = route.compute(route.create(agent, { radius = 2, height = 5 }), from, to)

		if not steps then
			pass(nil, reason)
			return
		end

		const points: { Vector3 } = {}
		for _, step in steps do
			table.insert(points, step.position)
		end

		pass(points, nil)
	end) :: any
end

--[=[
	@within Path
	@function curve
	@param points { Vector3 }
	@param roundness number? -- where the corners start to turn, in studs, 3 by default
	@return PathCurve
	@error "Path.curve needs at least two different points"

	makes a line through `points` with round corners, for a camera, a train or a
	projectile

	```lua
	local rail = Path.curve({ start.Position, corner.Position, finish.Position }, 10)

	RunService.PreRender:Connect(function()
		local alpha = (os.clock() * SPEED / rail:get_length()) % 1
		train:PivotTo(rail:get_cframe(alpha))
	end)
	```
]=]
const function new_curve(points: { Vector3 }, roundness: number?): PathCurve
	const made = curve.new(points, math.max(roundness or 3, 0))
	if not made then
		error("[Path] Path.curve needs at least two different points", 2)
	end

	return made
end

--[=[
	@within Path
	@function is
	@param value any
	@return boolean

	returns whether `value` is a Path
]=]
const function is(value: any): boolean
	return type(value) == "table" and getmetatable(value) == Path
end

return table.freeze({
	new = new,
	find = find,
	curve = new_curve,
	is = is,
	Status = Status,
	Reason = Reason,
})
