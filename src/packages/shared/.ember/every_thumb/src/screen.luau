--!strict

const Players = game:GetService("Players")

const Void = require("../packages/roblox/Void")
const places = require("./places")

export type Spot = {
	gui: GuiObject,
	slot: places.Slot?,
	chosen: boolean,
	position: UDim2?,
	offset: Vector2?,
	scale: number,
}

type Shown = {
	gui: ScreenGui,
	jump: GuiObject?,
	void: Void.Void,
}

const JUMP_BUTTON = "JumpButton"
const TOUCH_GUI = "TouchGui"

const spots: { Spot } = {}
local shown: Shown? = nil

const screen = {}

const function jump_on(current: Shown): places.Jump
	const gui, jump = current.gui, current.jump
	if jump and jump.AbsoluteSize.X > 0 then
		const corner = gui.AbsolutePosition + gui.AbsoluteSize
		return {
			center = jump.AbsolutePosition + jump.AbsoluteSize / 2 - corner,
			size = jump.AbsoluteSize.X,
		}
	end

	return places.default_jump(gui.AbsoluteSize)
end

const function layout()
	const current = shown
	if not current then
		return
	end

	const jump = jump_on(current)
	for _, spot in spots do
		const position = spot.position
			or (spot.offset and places.position_at(spot.offset, jump))
			or (spot.slot and places.position_of(spot.slot, jump))

		if position then
			spot.gui.Position = position
			spot.gui.Size = places.size_of(spot.scale, jump)
			spot.gui.Parent = current.gui
		end
	end
end

const function follow_jump(current: Shown, player_gui: Instance)
	const void = current.void

	const function on_descendant(found: Instance)
		if found.Name == JUMP_BUTTON and found:IsA("GuiObject") then
			current.jump = found

			void:add(found:GetPropertyChangedSignal("AbsolutePosition"):Connect(layout))
			void:add(found:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
			void:add(found.Destroying:Connect(function()
				if current.jump == found then
					current.jump = nil
				end
			end))

			layout()
		end
	end

	const function on_child(child: Instance)
		if child.Name == TOUCH_GUI then
			void:add(child.DescendantAdded:Connect(on_descendant))

			for _, found in child:GetDescendants() do
				on_descendant(found)
			end
		end
	end

	void:add(player_gui.ChildAdded:Connect(on_child))

	for _, child in player_gui:GetChildren() do
		on_child(child)
	end
end

const function show()
	if shown then
		return
	end

	const player_gui = (Players.LocalPlayer :: Player):WaitForChild("PlayerGui")

	if shown then
		return
	end

	const void = Void.new()

	const gui = void:add(Instance.new("ScreenGui"))
	gui.Name = "Thumb"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player_gui

	const current: Shown = { gui = gui, jump = nil, void = void }
	shown = current

	void:add(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	follow_jump(current, player_gui)
end

const function holder_of(slot: places.Slot): Spot?
	for _, spot in spots do
		if spot.slot == slot then
			return spot
		end
	end

	return nil
end

const function free_slot(): places.Slot?
	for _, slot in places.ORDER do
		if not holder_of(slot) then
			return slot
		end
	end

	return nil
end

function screen.add(gui: GuiObject): Spot
	show()

	const spot: Spot = {
		gui = gui,
		slot = free_slot(),
		chosen = false,
		position = nil,
		offset = nil,
		scale = places.SCALE,
	}

	table.insert(spots, spot)
	layout()

	return spot
end

function screen.remove(spot: Spot)
	const index = table.find(spots, spot)
	if index then
		table.remove(spots, index)
	end

	const current = shown
	if current and #spots == 0 then
		shown = nil
		current.void:clean()
	end
end

function screen.set_slot(spot: Spot, slot: places.Slot): boolean
	const holder = holder_of(slot)
	if holder and holder ~= spot then
		if holder.chosen then
			return false
		end

		spot.slot = nil
		const other = free_slot()

		if not other then
			return false
		end

		holder.slot = other
	end

	spot.slot = slot
	spot.chosen = true
	spot.position = nil
	spot.offset = nil
	layout()

	return true
end

function screen.set_position(spot: Spot, position: UDim2?, offset: Vector2?)
	spot.slot = nil
	spot.chosen = true
	spot.position = position
	spot.offset = offset
	layout()
end

function screen.set_scale(spot: Spot, scale: number)
	spot.scale = scale
	layout()
end

function screen.is_placed(spot: Spot): boolean
	return spot.slot ~= nil or spot.position ~= nil or spot.offset ~= nil
end

return screen
