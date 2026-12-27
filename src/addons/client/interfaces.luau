--!strict

const Players = game:GetService("Players")

const BetterScale = require("@pkg/better_scale")
const Design = require("@pkg/design")
const Thread = require("@pkg/thread")
const Void = require("@pkg/void")

--[=[
	@class Interfaces
	@client

	shows the interfaces of the features. an interface is a module named
	`*Interface`, a plain table like a service or a controller, with a `render`
	that returns what is on the screen. each one gets its own ScreenGui, made once
	every feature has started

	| Field | What it does |
	| --- | --- |
	| `render(self, void)` | returns what to show: a [Design](https://every-luau.github.io/libraries/design) stream, an instance, or a list of them |
	| `open` | an atom: set it to true to show the interface, to false to hide it. without it, the interface is always there |
	| `window` | true when only one can be open at a time: it closes the other windows as it opens |
	| `close_time` | the seconds it stays on the screen once closed, for an animation |
	| `gui` | the properties of its ScreenGui |

	```lua
	const ShopInterface = {
		open = Design.atom(false),
		window = true,
		coins = Design.atom(0),
		buy = Signal.new(),
	}

	function ShopInterface:render(_void: Design.Void)
		return Design.create "TextButton" {
			Text = self.coins,
			Activated = function()
				self.buy:fire("sword")
			end,
		}
	end

	return ShopInterface
	```

	its controller fills the atoms, listens to the signals and opens it

	```lua
	ShopInterface.open:set(true)
	```
]=]
const Interfaces = {}

--[ TYPES ]--

export type Interface = {
	render: (self: any, void: Design.Void) -> any,
	open: Design.Atom<boolean>?,
	window: boolean?,
	close_time: number?,
	gui: { [string]: any }?,
	[any]: any,
}

--[ INTERNAL ]--

const windows: { [Design.Atom<boolean>]: true } = {}

const function close_others(open: Design.Atom<boolean>)
	for other in table.clone(windows) do
		if other ~= open and other:get() then
			other:set(false)
		end
	end
end

const function follow(
	interface: Interface,
	open: Design.Atom<boolean>,
	enabled: Design.Atom<boolean>,
	void: Design.Void
)
	const close_time = interface.close_time or 0
	local change = 0

	if interface.window then
		windows[open] = true
		void:add(function()
			windows[open] = nil
		end)
	end

	void:add(
		open:observe(function(is_open)
			change += 1
			const mine = change

			if is_open then
				enabled:set(true)

				if interface.window then
					close_others(open)
				end

				return
			end

			if close_time > 0 and enabled:get() then
				task.wait(close_time)
			end

			if change == mine then
				enabled:set(false)
			end
		end)
	)
end

--[ SHOWING ]--

--[=[
	@within Interfaces
	@function mount
	@param interface Interface
	@param name string
	@param parent Instance
	@return Void

	shows one interface in `parent`, until the returned Void is cleaned.
	[Interfaces.connect] does it for the features
]=]
function Interfaces.mount(interface: Interface, name: string, parent: Instance): Design.Void
	const void = Void.new()
	const enabled = Design.atom(interface.open == nil)
	const props: { [any]: any } = table.clone(interface.gui or {})

	props.Name = name
	props.Enabled = enabled
	props.Parent = parent
	props[Design.children] = interface:render(void)

	Design.make("ScreenGui", props, void)

	if interface.open then
		follow(interface, interface.open, enabled, void)
	end

	return void
end

--[=[
	@within Interfaces
	@function fit
	@param resolution Vector2? -- 1280x720 by default
	@return Stream<Instance>

	a child that scales what it is in with the screen, so a size in pixels made for
	`resolution` fits every device

	```lua
	Design.create "Frame" {
		Size = UDim2.fromOffset(400, 300),
		[Design.children] = { Interfaces.fit() },
	}
	```
]=]
function Interfaces.fit(resolution: Vector2?): Design.Stream<Instance>
	return Design.create("UIScale", {
		[Design.attribute("Resolution")] = resolution or Vector2.new(1280, 720),
		[Design.children] = Design.action(function(ui_scale: Instance, void: Design.Void)
			void:add(BetterScale.build(ui_scale :: UIScale))

			return nil
		end),
	})
end

--[ CONNECTING ]--

--[=[
	@within Interfaces
	@function connect
	@param where Instance

	shows every module of `where` that has a `render`. the Loader of the client
	calls it once the features have started
]=]
function Interfaces.connect(where: Instance)
	if where:IsA("ModuleScript") then
		const ok, module = pcall(require :: any, where)
		if ok and type(module) == "table" and type(module.render) == "function" then
			Thread(Interfaces.mount, module, where.Name, Players.LocalPlayer:WaitForChild("PlayerGui"))
		end

		return
	end

	for _, child in where:GetChildren() do
		Interfaces.connect(child)
	end
end

return table.freeze(Interfaces)
