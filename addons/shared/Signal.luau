--!native
--!optimize 2

--[=[
	Signal

	Fire dispatches immediately through the shared `Spawn` pool (thread-reused, so one
	listener erroring/yielding can't block the others or the firing thread).
	FireDeferred uses `task.defer`, batching until the current resumption cycle ends.
	Waiters resume on the next fire.

	Example:
	```lua
	local signal = Signal.new()

	signal:Connect(function(message)
		print(message)
	end)

	signal:Fire("Hello!")
	```

	Wrapping a native event:
	```lua
	local wrapped = Signal.wrap(workspace.ChildAdded)

	wrapped:Connect(function(child)
		print(child.Name, "added")
	end)
	```
]=]

const Connection = require("@addons/shared/Connection")
const Future = require("@addons/shared/Future")
const Spawn = require("@addons/shared/Spawn")
const TableUtil = require("@addons/shared/TableUtil")

export type Connection = Connection.Connection<() -> ()>
export type Signal<T...> = { [(T...) -> ()]: number } & setmetatable<
	{
		--- **Connects** a callback to run whenever the signal fires.
		--- `signal:Connect(print)`
		Connect: (self: Signal<T...>, callback: (T...) -> ()) -> Connection,

		--- **Connects** a callback that disconnects itself after the first fire.
		--- `signal:Once(print)`
		Once: (self: Signal<T...>, callback: (T...) -> ()) -> Connection,

		--- **Fires** the signal, running each listener on the shared Spawn pool immediately.
		--- `signal:Fire("Hello!")`
		Fire: (self: Signal<T...>, T...) -> (),

		--- **Fires** the signal, deferring each listener with `task.defer` until this
		--- resumption cycle ends.
		--- `signal:FireDeferred("Hello!")`
		FireDeferred: (self: Signal<T...>, T...) -> (),

		--- **Yields** the current thread until the next fire, optionally timing out.
		--- `local message = signal:Wait(5)`
		Wait: (self: Signal<T...>, timeout: number?) -> T...,

		--- **Returns** an array of every currently connected callback.
		--- `local callbacks = signal:GetConnections()`
		GetConnections: (self: Signal<T...>) -> { (T...) -> () },

		--- **Returns** the total number of active connections.
		--- `local count = signal:Count()`
		Count: (self: Signal<T...>) -> number,

		--- **Returns** whether the signal has any connections.
		--- `if signal:HasConnections() then ... end`
		HasConnections: (self: Signal<T...>) -> boolean,

		--- **Disconnects** one registration of the given callback (a callback
		--- connected N times needs N disconnects before it stops firing).
		--- `signal:DisconnectCallback(callback)`
		DisconnectCallback: (self: Signal<T...>, callback: (T...) -> ()) -> (),

		--- **Converts** the signal's next fire into a Future.
		--- `signal:ToFuture():After(print)`
		ToFuture: (self: Signal<T...>) -> Future.Future<T...>,

		--- **Wraps** the signal's Destroy in a plain callable, useful for Void.
		--- `void:Add(signal:ToFunction())`
		ToFunction: (self: Signal<T...>) -> () -> (),

		--- **Disconnects** every listener without touching a wrapped native connection.
		--- `signal:DisconnectAll()`
		DisconnectAll: (self: Signal<T...>) -> (),

		--- **Destroys** the signal: disconnects every listener and any wrapped native
		--- connection. Unlike DisconnectAll, the signal can never fire again after this.
		--- `signal:Destroy()`
		Destroy: (self: Signal<T...>) -> (),
	},
	{
		__index: Signal<T...>,

		__len: (self: Signal<T...>) -> number, -- #Signal.new() returns the number of connections
		__tostring: (self: Signal<T...>) -> string, -- Usefull to see the interior of a Signal
	}
>

local Signal = {}
Signal.__index = Signal

-- Native connections backing `wrap`-ed signals, keyed weakly so they don't
-- keep a signal alive - can't store this on `self` since Fire/FireDeferred
-- iterate every value in it as if it were a listener callback.
local proxyConnections: { [any]: Connection } = setmetatable({}, { __mode = "k" })

--- **Returns** whether the given object is a Signal.
--- `if Signal.is(obj) then ... end`
function Signal.is(value: unknown): boolean
	return type(value) == "table" and getmetatable(value) == Signal
end

--- **Creates** a new empty Signal.
--- `local signal = Signal.new()`
function Signal.new<T...>(): Signal<T...>
	return setmetatable({}, Signal) :: Signal<T...>
end

--- **Wraps** a native RBXScriptSignal so it behaves like a Signal.
--- `local wrapped = Signal.wrap(workspace.ChildAdded)`
function Signal.wrap<T...>(source: RBXScriptSignal<T...>): Signal<T...>
	const signal = Signal.new() :: Signal<T...>

	proxyConnections[signal] = Connection.new(
		source:Connect(function(...)
			signal:Fire(...)
		end)
	)

	return signal
end

function Signal.__len<T...>(self: Signal<T...>): number
	return self:Count()
end

function Signal.__tostring<T...>(self: Signal<T...>): string
	return TableUtil.Repr(self)
end

function Signal.Fire<T...>(self: Signal<T...>, ...: T...)
	for callback, count in table.clone(self) do
		for _ = 1, count do
			Spawn(callback, ...)
		end
	end
end

function Signal.FireDeferred<T...>(self: Signal<T...>, ...: T...)
	for callback, count in table.clone(self) do
		for _ = 1, count do
			task.defer(callback, ...)
		end
	end
end

function Signal.Connect<T...>(self: Signal<T...>, callback: (T...) -> ()): Connection
	self[callback] = (self[callback] or 0) + 1

	return Connection.new(function()
		self:DisconnectCallback(callback)
	end)
end

function Signal.DisconnectCallback<T...>(self: Signal<T...>, callback: (T...) -> ())
	const newCount = math.max((self[callback] or 0) - 1, 0)
	self[callback] = if newCount > 0 then newCount else nil
end

function Signal.Once<T...>(self: Signal<T...>, callback: (T...) -> ()): Connection
	local connection: Connection
	local done = false

	connection = self:Connect(function(...)
		if done then
			return
		end

		done = true

		callback(...)
		connection:Disconnect()
	end)

	return connection
end

function Signal.GetConnections<T...>(self: Signal<T...>): { (T...) -> () }
	local connections = {}

	for callback in self do
		table.insert(connections, callback)
	end

	return connections
end

function Signal.Count<T...>(self: Signal<T...>): number
	local total = 0

	for _, count in self do
		total += count
	end

	return total
end

function Signal.HasConnections<T...>(self: Signal<T...>): boolean
	return next(self) ~= nil
end

function Signal.Wait<T...>(self: Signal<T...>, timeout: number?): T...
	const thread = coroutine.running()
	local connection: Connection
	local delayThread: thread?

	connection = self:Connect(function(...)
		if delayThread then
			task.cancel(delayThread)
		end

		connection:Disconnect()
		task.spawn(thread, ...)
	end)

	if timeout then
		delayThread = task.delay(timeout, function()
			connection:Disconnect()
			task.spawn(thread)
		end)
	end

	return coroutine.yield()
end

function Signal.ToFuture<T...>(self: Signal<T...>): Future.Future<T...>
	return Future.new(function()
		return self:Wait()
	end)
end

function Signal.ToFunction<T...>(self: Signal<T...>): () -> ()
	const connection = Connection.new(self)

	return function()
		connection:Disconnect()
	end
end

function Signal.DisconnectAll<T...>(self: Signal<T...>)
	table.clear(self)
end

function Signal.Destroy<T...>(self: Signal<T...>)
	const proxyConnection = proxyConnections[self]
	if proxyConnection then
		proxyConnection:Disconnect()
		proxyConnections[self] = nil
	end

	self:DisconnectAll()
end

return table.freeze({
	new = Signal.new,
	wrap = Signal.wrap,
	is = Signal.is,
})
