--!strict

const Players = game:GetService("Players")

const Hooks = require("@addons/shared/hooks")
const BetterScale = require("@pkg/better_scale")
const Design = require("@pkg/design")
const Stream = require("@pkg/stream")
const Thread = require("@pkg/thread")
const Void = require("@pkg/void")

--[=[
	@class Interface
	@client

	the parent of every interface. an interface is an object that shows a
	[Design](https://every-luau.github.io/libraries/design) stream in a ScreenGui of
	its own, closed until something opens it

	it has the `on_` methods of [Hooks], with `new` in place of `on_init`, and three
	more. these five also get what it shows, `ui`: the ScreenGui of `stream.ui`, or the
	instance a Design stream made

	| Method | Called |
	| --- | --- |
	| `new(ui)` | once, when the game starts, before the network opens. it returns the object |
	| `on_start(self, ui)` | once every module is ready |
	| `on_open(self, ui)` | each time it opens |
	| `on_close(self, ui)` | each time it closes |
	| `destroy(self, ui)` | once, when something calls `:destroy()`, with `ui` still there |

	these fields are optional, and go on the table given to [Interface.new]

	| Field | What it does |
	| --- | --- |
	| `window` | true when only one can be open at a time: it closes the other windows as it opens |
	| `close_time` | the seconds it stays on the screen once closed, for an animation |
	| `properties` | the properties of its ScreenGui. `Parent` is PlayerGui by default |

	```lua
	const ShopInterface = {}
	ShopInterface.__index = ShopInterface

	ShopInterface.window = true
	ShopInterface.coins = Design.atom(0)

	function ShopInterface.on_open(self: ShopInterface)
		print("welcome")
	end

	const stream = Design.create("TextLabel", {
		Text = ShopInterface.coins,
	})

	export type ShopInterface = typeof(ShopInterface) & Interface.Interface
	return Interface.new(ShopInterface, stream) :: ShopInterface
	```

	`stream.ui` finds a ScreenGui that is already in StarterGui, and its type comes from
	Studio, through every-plugin

	```lua
	const stream = require("@addons/client/stream")

	const UI = stream.ui("ShopUI")
	export type UI = stream.InstanceOf<typeof(UI)>

	function ShopInterface.new(ui: UI)
		const self = setmetatable({
			coins = Atom.new(0),
		}, ShopInterface)

		return self
	end

	function ShopInterface.on_start(self: ShopInterface, ui: UI)
		self.void:add(self.coins:observe(function(coins)
			ui.Main.Coins.Text = tostring(coins)
		end))
	end

	export type ShopInterface = typeof(ShopInterface.new(...)) & Interface.Interface<typeof(UI)>
	return Interface.new(ShopInterface, UI) :: ShopInterface
	```

	what `new` puts in `self` is there once the interface is ready, so a controller that uses
	it has the interface in its dependencies. it opens it too

	```lua
	ShopInterface:open()
	```
]=]
const Interface = {}
Interface.__index = Interface

--[ TYPES ]--

type Plain = { read _item: ScreenGui }

--[=[
	@type Interface<Shown>
	@within Interface

	what an interface gets from its parent. with the type of its stream,
	`Interface.Interface<typeof(UI)>`, `self.gui` also knows what is in the ScreenGui. a
	stream of something else is shown in a plain ScreenGui

	`:destroy()` is not in it, because Luau cannot choose between two `destroy`: it has a type
	once the interface writes its own
]=]
export type Interface<Shown = Plain> = {
	opened: Design.Atom<boolean>,
	gui: ScreenGui & index<Shown, "_item">,
	void: Design.Void,

	open: (self: any) -> (),
	close: (self: any) -> (),
	toggle: (self: any) -> (),
}

--[ INTERNAL ]--

const CONTENT_TIME = 10
const SCALE_TAG = "BetterScale"

const windows: { [any]: true } = {}

const function call(interface: any, name: string)
	const method = interface[name]
	if method then
		Thread(method, interface, interface._shown)
	end
end

const function close_others(interface: any)
	for other in table.clone(windows) do
		if other ~= interface then
			other:close()
		end
	end
end

const function wait_for_all(gui: ScreenGui)
	const size = gui:GetAttribute("Size")
	const give_up = os.clock() + CONTENT_TIME

	while type(size) == "number" and #gui:GetDescendants() < size and os.clock() < give_up do
		task.wait()
	end
end

const function scale(interface: any, gui: ScreenGui)
	for _, instance in gui:GetDescendants() do
		if instance:IsA("UIScale") and instance:HasTag(SCALE_TAG) then
			interface.void:add(BetterScale.build(instance))
		end
	end
end

const function adopt(interface: any, gui: ScreenGui)
	wait_for_all(gui)
	scale(interface, gui)

	const properties: { [any]: any } = table.clone(interface.properties or {})
	properties.Parent = nil
	properties.Enabled = false

	interface.gui = gui
	interface.void:add(gui)
	interface.void:add(Design(gui, properties))
end

const function make(interface: any, name: string, content: any)
	const properties: { [any]: any } = table.clone(interface.properties or {})

	properties.Name = name
	properties.Enabled = false
	properties.Parent = properties.Parent or Players.LocalPlayer:WaitForChild("PlayerGui")
	properties[Design.children] = content

	interface.gui = Design.make("ScreenGui", properties, interface.void)
end

const function build(interface: any, name: string, stream: any)
	if not Stream.is(stream) then
		make(interface, name, stream)
		interface._shown = interface.gui
		return
	end

	const content = Design.atom(nil :: any)
	local has_content = false

	interface.void:add(
		stream:listen(function(value: any)
			has_content = true
			content:set(value)

			if value ~= nil then
				interface._shown = value
			end
		end)
	)

	const give_up = os.clock() + CONTENT_TIME
	while not has_content and os.clock() < give_up do
		task.wait()
	end

	if not has_content then
		error(
			`[Interface] the stream of {name} gave nothing after {CONTENT_TIME} seconds, is its ScreenGui in StarterGui?`,
			0
		)
	end

	const first = content:get()
	if typeof(first) == "Instance" and (first :: Instance):IsA("ScreenGui") then
		adopt(interface, first)
	else
		make(interface, name, content)
		interface._shown = interface._shown or interface.gui
	end
end

const function follow(interface: any)
	const close_time = interface.close_time or 0
	local was_open = false
	local change = 0

	if interface.window then
		windows[interface] = true
		interface.void:add(function()
			windows[interface] = nil
		end)
	end

	interface.void:add(
		interface.opened:observe(function(is_open: boolean)
			if is_open == was_open then
				return
			end

			was_open = is_open
			change += 1
			const mine = change

			if is_open then
				interface.gui.Enabled = true

				if interface.window then
					close_others(interface)
				end

				call(interface, "on_open")
				return
			end

			call(interface, "on_close")

			if close_time > 0 then
				task.wait(close_time)
			end

			if change == mine then
				interface.gui.Enabled = false
			end
		end)
	)
end

const function make_handle(class: any): (any, (object: any) -> ())
	local target = class

	const handle = setmetatable({}, {
		__index = function(_, key: any): any
			return target[key]
		end,

		__newindex = function(_, key: any, value: any)
			target[key] = value
		end,
	})

	return
		handle,
		function(object: any)
			target = object
		end
end

--[ CONSTRUCTORS ]--

--[=[
	@within Interface
	@function new
	@param interface T
	@param stream any -- what to show: a Design stream, a list of them, or `stream.ui`
	@param dependencies { string }? -- the names of the modules to init first
	@return T & Interface<any>

	makes `interface` a child of Interface. its ScreenGui, `self.gui`, has the name
	of the script, and is there from the `new` of `interface`

	a stream that gives a ScreenGui, such as `stream.ui`, is used as it is. the Loader of
	the server turns `ResetOnSpawn` off on all of StarterGui, so Roblox does not replace it
	when the player respawns. a UIScale of it with the tag `BetterScale` follows the size of
	the screen. the interface fails to start when the stream gives nothing for 10 seconds
]=]
function Interface.new<T>(interface: T, stream: any, dependencies: { string }?): T & Interface<any>
	const class = interface :: any
	const name = string.match(debug.info(2, "s"), "[^%.]+$") or "Interface"
	if class.on_init then
		error(`[Interface] {name} has an on_init, call it new`, 2)
	end

	const on_start: ((self: any, ui: any) -> ())? = class.on_start
	if on_start then
		class.on_start = function(self: any)
			on_start(self, self._shown)
		end
	end

	const construct: ((ui: any) -> any)? = class.new
	class._on_destroy = class.destroy
	class.new = nil
	class.destroy = nil
	setmetatable(class, Interface)

	const self, set_object = make_handle(class)
	self.void = Void.new()
	self.opened = Design.atom(false)
	Hooks.add(self, dependencies)

	self.init = function()
		build(self, name, stream)

		if construct then
			const object = construct(self._shown)
			if type(object) ~= "table" then
				error(`[Interface] the new of {name} must return self`, 0)
			end

			set_object(object)
		end

		follow(self)
	end

	return self
end

--[ OPENING ]--

--[=[
	@within Interface
	@method open

	shows the interface. one that is open stays as it is
]=]
function Interface.open(self: any)
	self.opened:set(true)
end

--[=[
	@within Interface
	@method close

	hides the interface, after its `close_time`
]=]
function Interface.close(self: any)
	self.opened:set(false)
end

--[=[
	@within Interface
	@method toggle

	opens the interface when it is closed, and closes it when it is open
]=]
function Interface.toggle(self: any)
	if self.opened:get() then
		self:close()
	else
		self:open()
	end
end

--[ SCALING ]--

--[=[
	@within Interface
	@function fit
	@param resolution Vector2? -- 1280x720 by default
	@return Stream<Instance>

	a child that scales what it is in with the screen, so a size in pixels made for
	`resolution` fits every device

	```lua
	Design.create "Frame" {
		Size = UDim2.fromOffset(400, 300),
		[Design.children] = { Interface.fit() },
	}
	```
]=]
function Interface.fit(resolution: Vector2?): Design.Stream<Instance>
	return Design.create("UIScale", {
		[Design.attribute("Resolution")] = resolution or Vector2.new(1280, 720),
		[Design.children] = Design.action(function(ui_scale: Instance, void: Design.Void)
			void:add(BetterScale.build(ui_scale :: UIScale))

			return nil
		end),
	})
end

--[ LIFECYCLE ]--

--[=[
	@within Interface
	@method destroy

	calls the `destroy` of the interface, then removes it for good, with what was added to
	`self.void`. a second call does nothing
]=]
function Interface.destroy(self: any)
	if self._is_destroyed then
		return
	end

	self._is_destroyed = true
	call(self, "_on_destroy")
	self.void:clean()
end

return table.freeze(Interface)
