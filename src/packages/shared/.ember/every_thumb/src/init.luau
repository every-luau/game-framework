--!strict
--[=[
	@class Thumb
	@client

	Thumb puts touch buttons around the jump button, with cooldowns, that press the same actions as the keys

	give it an action of [Input](/input) and the button presses it, so the code of the
	action is written once for the keyboard, the gamepad and the finger. it
	shows only to players on a touch screen

	```lua
	local Input = require(path.to.Input)
	local Thumb = require(path.to.Thumb)

	local dash = Input.new("Q", Enum.KeyCode.ButtonX)

	local button = Thumb.new(dash)
		:set_icon("rbxassetid://123456")
		:set_slot(Thumb.Slot.Left)

	dash.pressed:connect(function()
		if button:get_cooldown() == 0 then
			button:start_cooldown(3)
			do_dash()
		end
	end)
	```

	:::info
	a cooldown stops the finger, not the keys: check [Thumb:get_cooldown] in
	the action, as above, and check it again on the server
	:::

	:::info
	the device emulator of Studio can say that the player uses a keyboard, which
	hides the buttons. show them with [Thumb:set_touch_only] while you test
	:::
]=]

const GuiService = game:GetService("GuiService")
const RunService = game:GetService("RunService")
const UserInputService = game:GetService("UserInputService")

const Signal = require("./packages/roblox/Signal")
const Void = require("./packages/roblox/Void")

const face = require("@self/face")
const places = require("@self/places")
const screen = require("@self/screen")

--[ TYPES ]--

export type Signal<T...> = Signal.Signal<T...>

--[=[
	@within Thumb
	@interface Slot
	.Left "LEFT" -- beside the jump button
	.TopLeft "TOP_LEFT"
	.Top "TOP" -- above the jump button
	.FarLeft "FAR_LEFT" -- behind `Left`, further from the jump button
	.FarTopLeft "FAR_TOP_LEFT" -- behind `TopLeft`
	.FarTop "FAR_TOP" -- behind `Top`

	a place around the jump button, in `Thumb.Slot`
]=]
export type Slot = places.Slot

--[=[
	@within Thumb
	@interface Action
	.press (self: Action) -> ()
	.release (self: Action) -> ()

	what a button holds down while a finger is on it, like a `KeyAction` of
	[Input](/input), or any object with these two methods
]=]
export type Action = {
	read press: (self: any) -> (),
	read release: (self: any) -> (),
}

export type Thumb = {
	pressed: Signal<>,
	released: Signal<>,
	dragged: Signal<Vector2>,
	cooldown_ended: Signal<>,
	set_background: (self: Thumb, image: string | number, changes_color: boolean?) -> Thumb,
	set_pressed_background: (self: Thumb, image: string | number) -> Thumb,
	set_icon: (self: Thumb, image: string | number, changes_color: boolean?) -> Thumb,
	set_text: (self: Thumb, text: string) -> Thumb,
	set_count: (self: Thumb, count: number?) -> Thumb,
	set_color: (self: Thumb, color: Color3?) -> Thumb,
	set_vibration: (self: Thumb, vibrates: boolean) -> Thumb,
	set_slot: (self: Thumb, slot: Slot) -> Thumb,
	set_offset: (self: Thumb, offset: Vector2) -> Thumb,
	set_position: (self: Thumb, position: UDim2) -> Thumb,
	set_scale: (self: Thumb, scale: number) -> Thumb,
	set_toggle: (self: Thumb, toggle: boolean) -> Thumb,
	set_enabled: (self: Thumb, enabled: boolean) -> Thumb,
	set_visible: (self: Thumb, visible: boolean) -> Thumb,
	set_touch_only: (self: Thumb, touch_only: boolean) -> Thumb,
	set_charges: (self: Thumb, charges: number) -> Thumb,
	get_charges: (self: Thumb) -> number,
	start_cooldown: (self: Thumb, seconds: number) -> Thumb,
	stop_cooldown: (self: Thumb) -> Thumb,
	get_cooldown: (self: Thumb) -> number,
	get_gui: (self: Thumb) -> GuiButton,
	is_pressed: (self: Thumb) -> boolean,
	get_held_time: (self: Thumb) -> number,
	get_drag: (self: Thumb) -> Vector2,
	is_enabled: (self: Thumb) -> boolean,
	destroy: (self: Thumb) -> (),
}

type Self = {
	pressed: Signal<>,
	released: Signal<>,
	dragged: Signal<Vector2>,
	cooldown_ended: Signal<>,
	_gui: GuiButton,
	_action: Action?,
	_face: face.Face,
	_spot: screen.Spot?,
	_input: InputObject?,
	_held: boolean,
	_toggle: boolean,
	_held_at: number,
	_held_for: number,
	_from: Vector2,
	_drag: Vector2,
	_haptic: HapticEffect?,
	_charges: number,
	_most_charges: number,
	_refill: number,
	_hovered: boolean,
	_enabled: boolean,
	_visible: boolean,
	_touch_only: boolean,
	_was_visible: boolean,
	_ends_at: number,
	_cooldown: number,
	_ticking: RBXScriptConnection?,
	_destroyed: boolean,
	_void: Void.Void,
}

--[ STATE OF EVERY BUTTON ]--

const buttons: { [Self]: boolean } = {}
local all_visible = true

--[ CLASS ]--

const Thumb = {}
Thumb.__index = Thumb

--[=[
	@within Thumb
	@prop pressed Signal<>
	@readonly

	fires when a finger lands on the button
]=]

--[=[
	@within Thumb
	@prop released Signal<>
	@readonly

	fires when the finger leaves the screen, even if it slid off the button
	before. it also fires when the button is turned off or hidden under the
	finger, or when the Roblox menu opens, so a press always ends
]=]

--[=[
	@within Thumb
	@prop dragged Signal<Vector2>
	@readonly

	fires when the finger moves while it holds the button, with the same value as
	[Thumb:get_drag], to aim an ability
]=]

--[=[
	@within Thumb
	@prop cooldown_ended Signal<>
	@readonly

	fires when a cooldown is over, or stopped with [Thumb:stop_cooldown]. with
	[Thumb:set_charges], it fires for each charge that comes back
]=]

--[ INTERNAL ]--

const function repaint(self: Self)
	face.paint(
		self._face,
		if self._charges == 0 then "cooldown" elseif not self._enabled then "off" elseif self._held then "pressed" elseif self._hovered then "hover" else "idle"
	)
end

const function let_go(self: Self)
	if not self._held then
		return
	end

	self._held = false
	self._held_for = os.clock() - self._held_at
	self._input = nil
	repaint(self)

	if self._action then
		self._action:release()
	end

	self.released:fire()
end

const function lift(self: Self)
	if self._toggle then
		self._input = nil
	else
		let_go(self)
	end
end

const function drag(self: Self, input: InputObject)
	const held = self._input
	const is_mouse = held ~= nil
		and held.UserInputType == Enum.UserInputType.MouseButton1
		and input.UserInputType == Enum.UserInputType.MouseMovement

	if not held or (input ~= held and not is_mouse) then
		return
	end

	const moved = (Vector2.new(input.Position.X, input.Position.Y) - self._from) / math.max(self._gui.AbsoluteSize.X, 1)
	self._drag = if moved.Magnitude > 1 then moved / moved.Magnitude else moved
	self.dragged:fire(self._drag)
end

const function press(self: Self, input: InputObject)
	const kind = input.UserInputType
	const is_press = kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1

	if not is_press or input.UserInputState ~= Enum.UserInputState.Begin then
		return
	end

	if self._held then
		if self._toggle then
			let_go(self)
		end

		return
	elseif not self._enabled or self._charges == 0 then
		return
	end

	self._held = true
	self._held_at = os.clock()
	self._input = input
	self._from = Vector2.new(input.Position.X, input.Position.Y)
	self._drag = Vector2.zero

	if self._haptic then
		self._haptic:Play()
	end

	repaint(self)
	self.pressed:fire()

	if self._action and self._held and self._input == input then
		self._action:press()
	end
end

const function is_on_touch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

const function show(self: Self)
	const visible = all_visible and self._visible and (not self._touch_only or is_on_touch())
	self._gui.Visible = visible

	if not visible then
		self._hovered = false
		let_go(self)
	end
end

const function hover(self: Self, hovered: boolean)
	self._hovered = hovered and not is_on_touch()
	repaint(self)
end

const function show_charges(self: Self)
	if self._most_charges > 1 then
		face.set_count(self._face, tostring(self._charges))
	end
end

const function draw_cooldown(self: Self)
	if self._charges == 0 then
		face.draw_cooldown(self._face, math.max(self._ends_at - os.clock(), 0), self._cooldown)
	else
		face.hide_cooldown(self._face)
	end
end

const function end_cooldown(self: Self)
	if self._ticking then
		self._ticking:Disconnect()
		self._ticking = nil
	end

	self._cooldown = 0
	self._charges = self._most_charges
	face.hide_cooldown(self._face)
	show_charges(self)
	repaint(self)
end

const function tick_cooldown(self: Self)
	if os.clock() < self._ends_at then
		draw_cooldown(self)
		return
	end

	if self._charges + 1 < self._most_charges then
		self._charges += 1
		self._cooldown = self._refill
		self._ends_at += self._refill

		show_charges(self)
		draw_cooldown(self)
		repaint(self)
	else
		end_cooldown(self)
	end

	self.cooldown_ended:fire()
end

--[ LOOK ]--

const function to_image(image: any, said: string): string
	if type(image) ~= "string" and type(image) ~= "number" then
		error(`[Thumb] {said} needs an image, like "rbxassetid://123" or 123, got {typeof(image)}`, 3)
	end

	return if type(image) == "number" then `rbxassetid://{image}` else image
end

const function spot_of(self: Self, said: string): screen.Spot
	const spot = self._spot
	if not spot then
		error(`[Thumb] {said} is for the buttons of Thumb.new, yours keeps its look and its place`, 3)
	end

	return spot
end

--[=[
	@within Thumb
	@method set_background
	@param image string | number -- an asset, or its id
	@param changes_color boolean? -- true by default
	@return Thumb
	@error "set_background needs an image" -- `image` is not a string or a number
	@error "set_background is for the buttons of Thumb.new" -- called on a button from [Thumb.from]

	uses your image as the button, instead of the round one. the cooldown takes
	its shape, whatever it is. it gets darker while the button is pressed, give
	false to keep its colors, or another image to [Thumb:set_pressed_background]

	```lua
	Thumb.new(dash):set_background("rbxassetid://111111"):set_icon("rbxassetid://123456")
	```
]=]
function Thumb.set_background(self: Self, image: string | number, changes_color: boolean?): any
	spot_of(self, "set_background")
	face.set_background(self._face, to_image(image, "set_background"), changes_color ~= false)

	if self._cooldown > 0 then
		draw_cooldown(self)
	end

	return self
end

--[=[
	@within Thumb
	@method set_pressed_background
	@param image string | number -- an asset, or its id
	@return Thumb
	@error "set_pressed_background needs an image" -- `image` is not a string or a number
	@error "set_pressed_background is for the buttons of Thumb.new" -- called on a button from [Thumb.from]

	shows another image while the button is pressed, instead of a darker one.
	call it after [Thumb:set_background]

	```lua
	Thumb.new(dash)
		:set_background("rbxassetid://111111")
		:set_pressed_background("rbxassetid://222222")
	```
]=]
function Thumb.set_pressed_background(self: Self, image: string | number): any
	spot_of(self, "set_pressed_background")
	face.set_pressed_background(self._face, to_image(image, "set_pressed_background"))

	return self
end

--[=[
	@within Thumb
	@method set_icon
	@param image string | number -- an asset, or its id
	@param changes_color boolean? -- true by default
	@return Thumb
	@error "set_icon needs an image" -- `image` is not a string or a number

	sets the icon. it is white, and turns dark while the button is pressed. give
	false to keep the colors of the image as they are, for an icon that is not
	plain white: only the button behind it changes

	```lua
	Thumb.new(dash):set_icon("rbxassetid://123456") -- white, dark when pressed
	Thumb.new(potion):set_icon("rbxassetid://654321", false) -- always its own colors
	```

	with or without its colors, the icon still fades while the button is off
]=]
function Thumb.set_icon(self: Self, image: string | number, changes_color: boolean?): any
	face.set_icon(self._face, to_image(image, "set_icon"), changes_color ~= false)
	return self
end

--[=[
	@within Thumb
	@method set_text
	@param text string
	@return Thumb
	@error "set_text needs a string"

	sets the text, under the icon when there is one
]=]
function Thumb.set_text(self: Self, text: string): any
	if type(text) ~= "string" then
		error(`[Thumb] set_text needs a string, got {typeof(text)}`, 2)
	end

	face.set_text(self._face, text)
	return self
end

--[=[
	@within Thumb
	@method set_count
	@param count number? -- nil hides it
	@return Thumb
	@error "set_count needs a number from 0"
	@error "the count of this button shows its charges" -- after [Thumb:set_charges]

	shows a number in the corner, like the potions or the bullets left

	```lua
	Thumb.new(drink):set_icon("rbxassetid://654321"):set_count(3)
	```
]=]
function Thumb.set_count(self: Self, count: number?): any
	if count ~= nil and not (type(count) == "number" and count >= 0) then
		error(`[Thumb] set_count needs a number from 0, or nil, got {tostring(count)}`, 2)
	elseif self._most_charges > 1 then
		error("[Thumb] the count of this button shows its charges", 2)
	end

	face.set_count(self._face, if count then tostring(count) else nil)
	return self
end

--[=[
	@within Thumb
	@method set_color
	@param color Color3? -- nil is white, the default
	@return Thumb
	@error "set_color needs a Color3"

	colors the ring, the text and the icon, like a gold ultimate that is ready.
	an icon set with false keeps its own colors, and so does a button from
	[Thumb.from]

	```lua
	ultimate:set_color(Color3.fromRGB(255, 200, 60))
	```
]=]
function Thumb.set_color(self: Self, color: Color3?): any
	if color ~= nil and typeof(color) ~= "Color3" then
		error(`[Thumb] set_color needs a Color3, or nil, got {typeof(color)}`, 2)
	end

	face.set_color(self._face, color)
	return self
end

--[=[
	@within Thumb
	@method set_vibration
	@param vibrates boolean
	@return Thumb

	makes the phone vibrate a little at each press. it does not by default, and
	does nothing on a device that cannot
]=]
function Thumb.set_vibration(self: Self, vibrates: boolean): any
	if vibrates and not self._haptic then
		const haptic = self._void:add(Instance.new("HapticEffect"))
		haptic.Name = "ThumbVibration"
		haptic.Type = Enum.HapticEffectType.UIClick
		haptic.Parent = workspace

		self._haptic = haptic
	elseif not vibrates and self._haptic then
		self._void:clean_item(self._haptic)
		self._haptic = nil
	end

	return self
end

--[=[
	@within Thumb
	@method get_gui
	@return GuiButton

	returns the button, the one given to [Thumb.from] or the one it made, to
	change its look
]=]
function Thumb.get_gui(self: Self): GuiButton
	return self._gui
end

--[ PLACE ]--

--[=[
	@within Thumb
	@method set_slot
	@param slot Slot
	@return Thumb
	@error "set_slot needs a Thumb.Slot" -- `slot` is not one
	@error "the slot is taken" -- by another button
	@error "set_slot is for the buttons of Thumb.new" -- called on a button from [Thumb.from]

	puts the button in a place around the jump button. without it, the button
	takes the first free one, in the order of [Slot]
]=]
function Thumb.set_slot(self: Self, slot: Slot): any
	const spot = spot_of(self, "set_slot")

	if not places.is_slot(slot) then
		error(`[Thumb] set_slot needs a Thumb.Slot, got {tostring(slot)}`, 2)
	end

	if not screen.set_slot(spot, slot) then
		error(`[Thumb] the slot {slot} is taken by another button, destroy it first or pick another slot`, 2)
	end

	return self
end

--[=[
	@within Thumb
	@method set_position
	@param position UDim2
	@return Thumb
	@error "set_position needs a UDim2"
	@error "set_position is for the buttons of Thumb.new" -- called on a button from [Thumb.from]

	puts the center of the button anywhere on the screen, instead of in a slot.
	to stay near the jump button on every screen, use [Thumb:set_offset]
]=]
function Thumb.set_position(self: Self, position: UDim2): any
	const spot = spot_of(self, "set_position")

	if typeof(position) ~= "UDim2" then
		error(`[Thumb] set_position needs a UDim2, got {typeof(position)}`, 2)
	end

	screen.set_position(spot, position, nil)
	return self
end

--[=[
	@within Thumb
	@method set_offset
	@param offset Vector2 -- in sizes of the jump button
	@return Thumb
	@error "set_offset needs a Vector2"
	@error "set_offset is for the buttons of Thumb.new" -- called on a button from [Thumb.from]

	puts the center of the button at a distance from the center of the jump
	button, instead of in a slot. it counts in sizes of the jump button, so it
	looks the same on a phone and on a tablet

	```lua
	-- above the jump button, a little to the right
	Thumb.new(sprint):set_offset(Vector2.new(0.25, -0.8)):set_scale(0.5)
	```
]=]
function Thumb.set_offset(self: Self, offset: Vector2): any
	const spot = spot_of(self, "set_offset")

	if typeof(offset) ~= "Vector2" then
		error(`[Thumb] set_offset needs a Vector2, got {typeof(offset)}`, 2)
	end

	screen.set_position(spot, nil, offset)
	return self
end

--[=[
	@within Thumb
	@method set_scale
	@param scale number -- 1 is the size of the jump button, 0.8 by default
	@return Thumb
	@error "set_scale needs a number above 0"
	@error "set_scale is for the buttons of Thumb.new" -- called on a button from [Thumb.from]

	sets the size of the button, next to the one of the jump button
]=]
function Thumb.set_scale(self: Self, scale: number): any
	const spot = spot_of(self, "set_scale")

	if type(scale) ~= "number" or not (scale > 0 and scale < math.huge) then
		error(`[Thumb] set_scale needs a number above 0, got {tostring(scale)}`, 2)
	end

	screen.set_scale(spot, scale)
	return self
end

--[ STATE ]--

--[=[
	@within Thumb
	@method set_toggle
	@param toggle boolean
	@return Thumb

	makes the first tap press the button and the next one release it, like a
	sprint that stays on without a finger. turning the button off or hiding it
	releases it, and the Roblox menu does not

	```lua
	Thumb.new(sprint):set_toggle(true)
	```
]=]
function Thumb.set_toggle(self: Self, toggle: boolean): any
	self._toggle = toggle == true

	if not self._toggle then
		let_go(self)
	end

	return self
end

--[=[
	@within Thumb
	@method set_enabled
	@param enabled boolean
	@return Thumb

	lets the player press the button or not. turning it off fades it and lets go
	of it
]=]
function Thumb.set_enabled(self: Self, enabled: boolean): any
	self._enabled = enabled == true

	if not self._enabled then
		let_go(self)
	end

	repaint(self)
	return self
end

--[=[
	@within Thumb
	@method is_enabled
	@return boolean

	returns whether the button is on. it says true during a cooldown
]=]
function Thumb.is_enabled(self: Self): boolean
	return self._enabled
end

--[=[
	@within Thumb
	@method set_visible
	@param visible boolean
	@return Thumb

	shows or hides the button, like a reload button that needs a gun. it keeps
	its slot while it is hidden
]=]
function Thumb.set_visible(self: Self, visible: boolean): any
	self._visible = visible == true
	show(self)

	return self
end

--[=[
	@within Thumb
	@method set_touch_only
	@param touch_only boolean
	@return Thumb

	shows the button only while the player uses a touch screen, which is the
	default. with false it always shows, and a mouse can press it
]=]
function Thumb.set_touch_only(self: Self, touch_only: boolean): any
	self._touch_only = touch_only == true
	show(self)

	return self
end

--[=[
	@within Thumb
	@method is_pressed
	@return boolean

	returns whether a finger holds the button, or whether it is on with
	[Thumb:set_toggle]
]=]
function Thumb.is_pressed(self: Self): boolean
	return self._held
end

--[=[
	@within Thumb
	@method get_held_time
	@return number

	returns for how many seconds the button is held, or was the last time once it
	is released, to throw further after a long press

	```lua
	throw.released:connect(function()
		launch(math.min(throw:get_held_time() / 2, 1))
	end)
	```
]=]
function Thumb.get_held_time(self: Self): number
	return if self._held then os.clock() - self._held_at else self._held_for
end

--[=[
	@within Thumb
	@method get_drag
	@return Vector2

	returns how far the finger is from where it landed, to aim: `X` to the
	right, `Y` down, and a length from 0 to 1, for the width of the button or
	more. it keeps its last value once the button is released

	```lua
	fireball.released:connect(function()
		local drag = fireball:get_drag()
		if drag.Magnitude > 0.2 then
			local _, turn = workspace.CurrentCamera.CFrame:ToOrientation()
			shoot(CFrame.Angles(0, turn, 0) * Vector3.new(drag.X, 0, drag.Y))
		end
	end)
	```
]=]
function Thumb.get_drag(self: Self): Vector2
	return self._drag
end

--[ COOLDOWN ]--

--[=[
	@within Thumb
	@method set_charges
	@param charges number -- 1 by default
	@return Thumb
	@error "set_charges needs a whole number from 1"

	lets the button work several times before it is blocked. each
	[Thumb:start_cooldown] uses a charge, they come back one after the other, and
	the corner of the button shows how many are left. the code of the action stays
	the same, as [Thumb:get_cooldown] is 0 while there is one

	```lua
	local button = Thumb.new(dash):set_charges(2)

	dash.pressed:connect(function()
		if button:get_cooldown() == 0 then
			button:start_cooldown(3)
			do_dash()
		end
	end)
	```
]=]
function Thumb.set_charges(self: Self, charges: number): any
	if type(charges) ~= "number" or not (charges >= 1 and charges < math.huge) or charges % 1 ~= 0 then
		error(`[Thumb] set_charges needs a whole number from 1, got {tostring(charges)}`, 2)
	end

	const had_many = self._most_charges > 1
	self._most_charges = charges

	if self._cooldown > 0 then
		end_cooldown(self)
	end

	self._charges = charges

	if charges > 1 then
		show_charges(self)
	elseif had_many then
		face.set_count(self._face, nil)
	end

	return self
end

--[=[
	@within Thumb
	@method get_charges
	@return number

	returns how many times the button works before it is blocked
]=]
function Thumb.get_charges(self: Self): number
	return self._charges
end

--[=[
	@within Thumb
	@method start_cooldown
	@param seconds number
	@return Thumb
	@error "start_cooldown needs a number above 0"

	blocks the button for `seconds`. a shade covers the whole button, then goes
	down from top to bottom while it counts the seconds. a finger already on it
	holds it until it leaves, and a cooldown already going starts again with the
	new time

	with [Thumb:set_charges], it uses a charge, and blocks the button when none is
	left
]=]
function Thumb.start_cooldown(self: Self, seconds: number): any
	if type(seconds) ~= "number" or not (seconds > 0 and seconds < math.huge) then
		error(`[Thumb] start_cooldown needs a number above 0, got {tostring(seconds)}`, 2)
	end

	self._refill = seconds

	if self._most_charges == 1 or self._cooldown == 0 then
		self._cooldown = seconds
		self._ends_at = os.clock() + seconds
	end

	self._charges = math.max(self._charges - 1, 0)
	show_charges(self)
	draw_cooldown(self)
	repaint(self)

	if not self._ticking then
		self._ticking = RunService.PreRender:Connect(function()
			tick_cooldown(self)
		end)
	end

	return self
end

--[=[
	@within Thumb
	@method stop_cooldown
	@return Thumb

	ends the cooldown now, and gives every charge back. does nothing without one
]=]
function Thumb.stop_cooldown(self: Self): any
	if self._cooldown > 0 then
		end_cooldown(self)

		self.cooldown_ended:fire()
	end

	return self
end

--[=[
	@within Thumb
	@method get_cooldown
	@return number

	returns the seconds left before the button works again, 0 when it already does
]=]
function Thumb.get_cooldown(self: Self): number
	return if self._charges == 0 then math.max(self._ends_at - os.clock(), 0) else 0
end

--[ LIFECYCLE ]--

--[=[
	@within Thumb
	@method destroy

	lets go of the button and removes it, which frees its slot. a button given
	to [Thumb.from] stays, without what Thumb added to it. it happens on its own
	when the button is destroyed
]=]
function Thumb.destroy(self: Self)
	if self._destroyed then
		return
	end

	self._destroyed = true
	buttons[self] = nil
	let_go(self)

	if self._ticking then
		self._ticking:Disconnect()
		self._ticking = nil
	end

	self._cooldown = 0
	self._void:clean()
	self._face.void:clean()

	if self._spot then
		screen.remove(self._spot)
		self._gui:Destroy()
	else
		self._gui.Visible = self._was_visible
	end

	self.pressed:destroy()
	self.released:destroy()
	self.dragged:destroy()
	self.cooldown_ended:destroy()
end

--[ CONSTRUCTORS ]--

const function snapshot(): { Self }
	const list = {}
	for button in buttons do
		table.insert(list, button)
	end

	return list
end

const function check(said: string, action: any)
	if not RunService:IsClient() then
		error(`[Thumb] {said} is for clients`, 3)
	end

	if action ~= nil and not (type(action) == "table" and type(action.press) == "function" and type(action.release) == "function") then
		error(`[Thumb] {said} needs an action with press and release, like one of Input.new, got {typeof(action)}`, 3)
	end
end

const function make(gui: GuiButton, action: Action?, is_plain: boolean): Self
	const void = Void.new()

	const self: Self = setmetatable({
		pressed = Signal.new(),
		released = Signal.new(),
		dragged = Signal.new(),
		cooldown_ended = Signal.new(),
		_gui = gui,
		_action = action,
		_face = face.new(gui, is_plain),
		_spot = nil,
		_input = nil,
		_held = false,
		_toggle = false,
		_held_at = 0,
		_held_for = 0,
		_from = Vector2.zero,
		_drag = Vector2.zero,
		_haptic = nil,
		_charges = 1,
		_most_charges = 1,
		_refill = 0,
		_hovered = false,
		_enabled = true,
		_visible = true,
		_touch_only = true,
		_was_visible = gui.Visible,
		_ends_at = 0,
		_cooldown = 0,
		_ticking = nil,
		_destroyed = false,
		_void = void,
	}, Thumb) :: any

	void:add(gui.InputBegan:Connect(function(input)
		press(self, input)
	end))

	void:add(gui.MouseEnter:Connect(function()
		hover(self, true)
	end))

	void:add(gui.MouseLeave:Connect(function()
		hover(self, false)
	end))

	void:add(gui.Destroying:Connect(function()
		Thumb.destroy(self)
	end))

	void:add(UserInputService.InputEnded:Connect(function(input)
		if input == self._input then
			lift(self)
		end
	end))

	void:add(UserInputService.InputChanged:Connect(function(input)
		drag(self, input)
	end))

	void:add(UserInputService.WindowFocusReleased:Connect(function()
		lift(self)
	end))

	void:add(GuiService.MenuOpened:Connect(function()
		lift(self)
	end))

	void:add(UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		show(self)
	end))

	buttons[self] = true
	show(self)

	return self
end

--[=[
	@within Thumb
	@function new
	@param action Action? -- held down while a finger is on the button
	@return Thumb
	@error "Thumb.new is for clients" -- called on the server
	@error "Thumb.new needs an action with press and release" -- `action` is something else
	@error "every slot is taken" -- a 7th button without a [Thumb:set_position]

	makes a round button next to the jump button. without an action, listen to
	[Thumb.pressed] and [Thumb.released]

	```lua
	local throw = Thumb.new():set_text("THROW"):set_slot(Thumb.Slot.Top)
	throw.pressed:connect(start_charging)
	throw.released:connect(launch)
	```
]=]
const function new(action: Action?): Thumb
	check("Thumb.new", action)

	const self = make(face.plain(), action, true)
	const spot = screen.add(self._gui)
	self._spot = spot

	if not screen.is_placed(spot) then
		task.defer(function()
			if not self._destroyed and not screen.is_placed(spot) then
				error("[Thumb] every slot is taken, destroy a button or place this one with set_position", 0)
			end
		end)
	end

	return self :: any
end

--[=[
	@within Thumb
	@function from
	@param gui GuiButton -- a TextButton or an ImageButton
	@param action Action? -- held down while a finger is on the button
	@return Thumb
	@error "Thumb.from is for clients" -- called on the server
	@error "Thumb.from needs a GuiButton" -- `gui` is something else
	@error "Thumb.from needs an action with press and release" -- `action` is something else

	does the same with a button you made. it keeps its look, its size and its
	place, and gets the cooldowns

	```lua
	Thumb.from(hud.Dash, dash):start_cooldown(3)
	```
]=]
const function from(gui: GuiButton, action: Action?): Thumb
	if typeof(gui) ~= "Instance" or not gui:IsA("GuiButton") then
		error(`[Thumb] Thumb.from needs a GuiButton, like an ImageButton, got {typeof(gui)}`, 2)
	end

	check("Thumb.from", action)
	return make(gui, action, false) :: any
end

--[=[
	@within Thumb
	@function set_all_visible
	@param visible boolean

	hides every button, or shows them again, for a cutscene or a menu. a button
	made in between waits too, and one hidden with [Thumb:set_visible] stays
	hidden

	```lua
	Thumb.set_all_visible(false)
	play_cutscene()
	Thumb.set_all_visible(true)
	```
]=]
const function set_all_visible(visible: boolean)
	all_visible = visible == true

	for _, button in snapshot() do
		show(button)
	end
end

--[=[
	@within Thumb
	@function is
	@param value any
	@return boolean

	returns whether `value` is a Thumb
]=]
const function is(value: any): boolean
	return type(value) == "table" and getmetatable(value) == Thumb
end

return table.freeze({
	new = new,
	from = from,
	is = is,
	set_all_visible = set_all_visible,
	Slot = places.Slot,
})
