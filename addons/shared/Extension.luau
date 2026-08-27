--!strict
--!native
--!optimize 2

--[=[
	Builds lifecycle descriptors accepted by chief/lifecycles.

	Use these helpers for custom event sources, then pass the returned descriptor to
	`Lifecycles.new` alongside Chief's built-in lifecycles.
]=]

const Lifecycles = require("@pkg/lifecycles")

export type Dispatch = Lifecycles.Dispatch
export type Lifecycle = Lifecycles.Lifecycle
export type SignalLike = {
	Connect: (self: SignalLike, callback: (...any) -> ()) -> RBXScriptConnection,
}

const Extension = {}

--- Builds a Chief lifecycle descriptor for a custom event source.
function Extension.new(methodName: string, connect: (fire: (...any) -> ()) -> RBXScriptConnection?, dispatch: Dispatch?): Lifecycle
	return {
		Method = methodName,
		Connect = connect,
		Dispatch = dispatch,
	}
end

--- Wraps any Roblox-style signal as a Chief lifecycle descriptor.
function Extension.wrapSignal(signal: SignalLike, methodName: string, dispatch: Dispatch?): Lifecycle
	return Extension.new(
		methodName,
		function(fire)
			return signal:Connect(fire)
		end,
		dispatch
	)
end

--- Fires `methodName(deltaTime)` roughly every `seconds`.
function Extension.every(seconds: number, methodName: string): Lifecycle
	return Lifecycles.every(seconds, methodName)
end

return table.freeze(Extension)
