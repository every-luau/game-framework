--!strict

--[=[
	@within Device
	@interface Platform
	.Computer "COMPUTER"
	.Phone "PHONE" -- a small touch screen, with or without a keyboard
	.Tablet "TABLET"
	.Console "CONSOLE"
	.VR "VR"

	what the player plays on, in `Device.Platform`
]=]
export type Platform = "COMPUTER" | "PHONE" | "TABLET" | "CONSOLE" | "VR"

const Platform = table.freeze({
	Computer = "COMPUTER" :: "COMPUTER",
	Phone = "PHONE" :: "PHONE",
	Tablet = "TABLET" :: "TABLET",
	Console = "CONSOLE" :: "CONSOLE",
	VR = "VR" :: "VR",
})

--[=[
	@within Device
	@interface Input
	.Keyboard "KEYBOARD" -- and the mouse
	.Gamepad "GAMEPAD"
	.Touch "TOUCH"

	what the player is using right now, in `Device.Input`: a player on a computer
	can pick up a gamepad, and a tablet can get a keyboard

	```lua
	if info.input == Device.Input.Gamepad then
		give_aim_assist(player)
	end
	```
]=]
export type Input = "KEYBOARD" | "GAMEPAD" | "TOUCH"

const Input = table.freeze({
	Keyboard = "KEYBOARD" :: "KEYBOARD",
	Gamepad = "GAMEPAD" :: "GAMEPAD",
	Touch = "TOUCH" :: "TOUCH",
})

--[=[
	@within Device
	@interface Gamepad
	.Xbox "XBOX" -- A, B, X and Y
	.PlayStation "PLAYSTATION" -- cross, circle, square and triangle
	.Generic "GENERIC" -- any other

	which buttons the gamepad has, in `Device.Gamepad`, to show the right prompts
]=]
export type Gamepad = "XBOX" | "PLAYSTATION" | "GENERIC"

const Gamepad = table.freeze({
	Xbox = "XBOX" :: "XBOX",
	PlayStation = "PLAYSTATION" :: "PLAYSTATION",
	Generic = "GENERIC" :: "GENERIC",
})

--[=[
	@within Device
	@interface Orientation
	.Landscape "LANDSCAPE"
	.Portrait "PORTRAIT" -- when the screen is taller than wide, on every platform

	how the screen is turned, in `Device.Orientation`
]=]
export type Orientation = "LANDSCAPE" | "PORTRAIT"

const Orientation = table.freeze({
	Landscape = "LANDSCAPE" :: "LANDSCAPE",
	Portrait = "PORTRAIT" :: "PORTRAIT",
})

--[=[
	@within Device
	@interface Size
	.Small "SMALL" -- like a phone
	.Medium "MEDIUM" -- like a tablet
	.Large "LARGE" -- like a computer or a TV

	how big the screen is in the hand, in `Device.Size`, as Roblox measures it with
	`GuiService.ViewportDisplaySize`
]=]
export type Size = "SMALL" | "MEDIUM" | "LARGE"

const Size = table.freeze({
	Small = "SMALL" :: "SMALL",
	Medium = "MEDIUM" :: "MEDIUM",
	Large = "LARGE" :: "LARGE",
})

--[=[
	@within Device
	@interface Info
	.platform Platform
	.input Input
	.gamepad Gamepad? -- nil while no gamepad is connected
	.orientation Orientation
	.size Size
	.has_touch boolean
	.has_keyboard boolean
	.has_mouse boolean

	everything Device knows about a player, frozen
]=]
export type Info = {
	read platform: Platform,
	read input: Input,
	read gamepad: Gamepad?,
	read orientation: Orientation,
	read size: Size,
	read has_touch: boolean,
	read has_keyboard: boolean,
	read has_mouse: boolean,
}

export type Facts = {
	vr: boolean,
	ten_foot: boolean,
	touch: boolean,
	keyboard: boolean,
	mouse: boolean,
	preferred: string?,
	last_input: string?,
	display: string?,
	width: number,
	height: number,
	gamepads: number,
	button_a: string?,
}

const PREFERRED: { [string]: Input } = {
	KeyboardAndMouse = Input.Keyboard,
	Gamepad = Input.Gamepad,
	MicroGamepad = Input.Gamepad,
	Touch = Input.Touch,
}

const DISPLAY: { [string]: Size } = {
	Small = Size.Small,
	Medium = Size.Medium,
	Large = Size.Large,
}

const function from_last_input(name: string?): Input?
	if name == nil then
		return nil
	elseif string.sub(name, 1, 7) == "Gamepad" then
		return Input.Gamepad
	elseif name == "Touch" then
		return Input.Touch
	elseif name == "Keyboard" or name == "TextInput" or string.sub(name, 1, 5) == "Mouse" then
		return Input.Keyboard
	end

	return nil
end

const function size_of(facts: Facts): Size
	const named = if facts.display then DISPLAY[facts.display] else nil
	if named then
		return named
	end

	const shortest = math.min(facts.width, facts.height)
	return if shortest < 500 then Size.Small elseif shortest < 900 then Size.Medium else Size.Large
end

const function input_of(facts: Facts, previous: Input?): Input
	const preferred = if facts.preferred then PREFERRED[facts.preferred] else nil
	if preferred then
		return preferred
	end

	const last = from_last_input(facts.last_input)
	if last then
		return last
	elseif previous then
		return previous
	elseif facts.ten_foot then
		return Input.Gamepad
	elseif facts.touch and not facts.keyboard and not facts.mouse then
		return Input.Touch
	end

	return Input.Keyboard
end

const function platform_of(facts: Facts, size: Size): Platform
	if facts.vr then
		return Platform.VR
	elseif facts.ten_foot then
		return Platform.Console
	elseif facts.touch and (not facts.mouse or size == Size.Small) then
		return if size == Size.Small then Platform.Phone else Platform.Tablet
	end

	return Platform.Computer
end

const function gamepad_of(facts: Facts, input: Input): Gamepad?
	if facts.gamepads == 0 and input ~= Input.Gamepad then
		return nil
	elseif facts.button_a == "ButtonCross" then
		return Gamepad.PlayStation
	elseif facts.button_a == "ButtonA" then
		return Gamepad.Xbox
	end

	return Gamepad.Generic
end

const function classify(facts: Facts, previous: Input?): Info
	const size = size_of(facts)
	const input = input_of(facts, previous)

	return table.freeze({
		platform = platform_of(facts, size),
		input = input,
		gamepad = gamepad_of(facts, input),
		orientation = if facts.height > facts.width then Orientation.Portrait else Orientation.Landscape,
		size = size,
		has_touch = facts.touch,
		has_keyboard = facts.keyboard,
		has_mouse = facts.mouse,
	}) :: Info
end

const function set_of(enum: { [string]: string }): { [string]: true }
	const set = {}
	for _, value in enum do
		set[value] = true
	end

	return set
end

const PLATFORMS = set_of(Platform :: any)
const INPUTS = set_of(Input :: any)
const GAMEPADS = set_of(Gamepad :: any)
const ORIENTATIONS = set_of(Orientation :: any)
const SIZES = set_of(Size :: any)

const function check(value: unknown): Info?
	if type(value) ~= "table" then
		return nil
	end

	const raw = value :: any
	if
		type(raw.platform) ~= "string"
		or not PLATFORMS[raw.platform]
		or type(raw.input) ~= "string"
		or not INPUTS[raw.input]
		or (raw.gamepad ~= nil and (type(raw.gamepad) ~= "string" or not GAMEPADS[raw.gamepad]))
		or type(raw.orientation) ~= "string"
		or not ORIENTATIONS[raw.orientation]
		or type(raw.size) ~= "string"
		or not SIZES[raw.size]
		or type(raw.has_touch) ~= "boolean"
		or type(raw.has_keyboard) ~= "boolean"
		or type(raw.has_mouse) ~= "boolean"
	then
		return nil
	end

	return table.freeze({
		platform = raw.platform,
		input = raw.input,
		gamepad = raw.gamepad,
		orientation = raw.orientation,
		size = raw.size,
		has_touch = raw.has_touch,
		has_keyboard = raw.has_keyboard,
		has_mouse = raw.has_mouse,
	}) :: Info
end

const function same(a: Info?, b: Info?): boolean
	if a == nil or b == nil then
		return a == b
	end

	return a.platform == b.platform
		and a.input == b.input
		and a.gamepad == b.gamepad
		and a.orientation == b.orientation
		and a.size == b.size
		and a.has_touch == b.has_touch
		and a.has_keyboard == b.has_keyboard
		and a.has_mouse == b.has_mouse
end

return table.freeze({
	classify = classify,
	check = check,
	same = same,
	Platform = Platform,
	Input = Input,
	Gamepad = Gamepad,
	Orientation = Orientation,
	Size = Size,
})
