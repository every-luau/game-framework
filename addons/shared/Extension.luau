--!native
--!optimize 2

--[=[
	Extension

	Builds Lifecycle descriptors: `{ Method: string, Connect: (fire) -> any, Inline: boolean? }`.
	`Method` is the name modules should implement (e.g. "OnPlayerAdded"). `Connect` receives a
	`fire(...)` callback and hooks up whatever should call it - a Roblox event, a timer, anything.

	This module only builds descriptors - looping over a set of modules and calling `fire`'s
	matching method on each is `Bootstrapper.wire`'s job.

	Example:
	```lua
	const Extension = require("@framework/Extension")
	const Players = game:GetService("Players")

	local PlayerAdded = Extension.new("OnPlayerAdded", function(fire)
		for _, player in Players:GetPlayers() do
			task.spawn(fire, player)
		end

		return Players.PlayerAdded:Connect(fire)
	end)

	Bootstrapper.wire(modules, PlayerAdded)
	```

	Shorthands:
	```lua
	Extension.wrapSignal(Players.PlayerRemoving, "OnPlayerRemoving")
	Extension.every(30, "OnAutoSave")
	```
]=]

--[ Types ]--
export type Lifecycle = {
	Method: string,
	Connect: (fire: (...any) -> ()) -> any,
	Inline: boolean?,
}

export type SignalLike = { Connect: (self: any, callback: (...any) -> ()) -> any }

--[ Extension ]--
local Extension = {}

--[=[
	**Builds** a Lifecycle descriptor. `connect` receives `fire(...)` and hooks it up to
	whatever should trigger `methodName`. Pass `inline = true` for per-frame lifecycles,
	where the method should be called directly instead of spawned on the thread pool.

	```luau
	Extension.new("OnPlayerAdded", function(fire)
		return Players.PlayerAdded:Connect(fire)
	end)
	```
]=]
function Extension.new(methodName: string, connect: (fire: (...any) -> ()) -> any, inline: boolean?): Lifecycle
	return {
		Method = methodName,
		Connect = connect,
		Inline = inline,
	}
end

--[=[
	**Builds** a Lifecycle that just forwards a signal - RBXScriptSignal, `Signal`, anything with `:Connect`.

	```luau
	Extension.wrapSignal(Players.PlayerRemoving, "OnPlayerRemoving")
	```
]=]
function Extension.wrapSignal(signal: SignalLike, methodName: string, inline: boolean?): Lifecycle
	return Extension.new(
		methodName,
		function(fire)
			return signal:Connect(fire)
		end,
		inline
	)
end

--[=[
	**Builds** a Lifecycle that fires on a fixed interval.

	```luau
	Extension.every(30, "OnAutoSave")
	```
]=]
function Extension.every(seconds: number, methodName: string): Lifecycle
	return Extension.new(
		methodName,
		function(fire)
			task.spawn(function()
				while true do
					task.wait(seconds)
					fire()
				end
			end)
		end
	)
end

return table.freeze(Extension)
