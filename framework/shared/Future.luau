--!native
--!optimize 2

--[=[
	Future

	A composable asynchronous value with chaining, combinators, and cancellation.
	Unlike a callback-based Promise, a Future runs its work on a spawned thread and
	is observed by yielding the calling thread until it settles.

	Example:
	```lua
	local Future = require(path.to.Future)

	Future.new(function()
		task.wait(1)
		return "hi"
	end):After(print)

	Future.try(function() return dangerous() end):Catch(warn)
	```
]=]

const Spawn = require("@framework/Spawn")

export type Future<T...> = {
	_values: { any }?,
	_errored: boolean,
	_error: any,
	_afters: { (...any) -> () },
	_yields: { thread },
	_cancelled: boolean,
	IsComplete: (self: Future<T...>) -> boolean,
	IsPending: (self: Future<T...>) -> boolean,
	Expect: (self: Future<T...>, message: string) -> T...,
	Unwrap: (self: Future<T...>) -> T...,
	UnwrapOr: (self: Future<T...>, ...any) -> T...,
	UnwrapOrElse: (self: Future<T...>, callback: () -> T...) -> T...,
	After: (self: Future<T...>, callback: (T...) -> ()) -> Future<T...>,
	Then: (self: Future<T...>, callback: (T...) -> T...) -> Future<T...>,
	Catch: (self: Future<T...>, callback: (err: any) -> ...any) -> Future<T...>,
	Finally: (self: Future<T...>, callback: () -> ()) -> Future<T...>,
	Timeout: (self: Future<T...>, seconds: number, message: string?) -> Future<T...>,
	Await: (self: Future<T...>) -> T...,
	Cancel: (self: Future<T...>) -> (),
}

const function isCallable(value: any): boolean
	if type(value) == "function" then
		return true
	end

	if type(value) == "table" then
		local mt = getmetatable(value)
		if mt and type(rawget(mt, "__call")) == "function" then
			return true
		end
	end

	return false
end

local Future = {}
Future.__index = Future

--- **Returns** whether the object looks like a Future.
--- `if Future.is(obj) then ... end`
function Future.is(object: any): boolean
	if type(object) ~= "table" then
		return false
	end

	local mt = getmetatable(object)

	if mt == Future then
		return true
	elseif mt == nil then
		return isCallable(object.Await)
	end

	return type(mt) == "table"
		and type(rawget(mt, "__index")) == "table"
		and isCallable(rawget(rawget(mt, "__index"), "Await"))
end

--- **Creates** a Future that runs the callback asynchronously.
--- `local f = Future.new(function() return work() end)`
function Future.new<T..., A...>(callback: (A...) -> T..., ...: A...): Future<T...>
	local self = setmetatable(
		{
			_values = nil,
			_errored = false,
			_error = nil,
			_afters = {},
			_yields = {},
			_cancelled = false,
		},
		Future
	) :: any

	Spawn(
		function(future, fn, ...)
			if future._cancelled then
				return
			end

			local packed = { pcall(fn, ...) }
			local ok = table.remove(packed, 1)

			if ok then
				future._values = packed
			else
				future._errored = true
				future._error = packed[1]
			end

			for _, thread in future._yields do
				task.spawn(thread)
			end
			table.clear(future._yields)

			if ok then
				for _, afterCallback in future._afters do
					Spawn(afterCallback, table.unpack(packed))
				end
			end
			table.clear(future._afters)
		end,
		self,
		callback,
		...
	)

	return self
end

--- **Creates** a Future that pcalls the callback.
--- `Future.try(dangerous):Catch(warn)`
function Future.try<T..., A...>(callback: (A...) -> T..., ...: A...): Future<(boolean, T...)>
	return Future.new(pcall, callback, ...)
end

--- **Creates** an already-completed Future with the given values.
--- `local f = Future.resolve(42)`
function Future.resolve<T...>(...: T...): Future<T...>
	return setmetatable(
		{
			_values = { ... },
			_errored = false,
			_error = nil,
			_afters = {},
			_yields = {},
			_cancelled = false,
		},
		Future
	) :: any
end

--- **Returns** a Future that completes when every Future resolves.
--- `Future.all({ a, b, c }):After(print)`
function Future.all<T>(futures: { Future<T> }): Future<{ T }>
	return Future.new(function()
		local results = {}
		for i, future in futures do
			results[i] = future:Await()
		end

		return results
	end)
end

--- **Resolves** with the first Future to complete.
--- `Future.race({ a, b }):After(print)`
function Future.race<T>(futures: { Future<T> }): Future<T>
	return Future.new(function()
		local thread = coroutine.running()
		local settled = false
		local yielded = false
		local ok: boolean, result: { any }

		local function settle(success: boolean, values: { any })
			if settled then
				return
			end
			settled = true
			ok = success
			result = values
			if yielded then
				task.spawn(thread)
			end
		end

		for _, future in futures do
			Spawn(function()
				local packed = {
					pcall(function()
						return future:Await()
					end),
				}
				settle(table.remove(packed, 1) :: boolean, packed)
			end)
		end

		if not settled then
			yielded = true
			coroutine.yield()
		end

		if ok then
			return table.unpack(result)
		end

		error(result[1], 0)
	end)
end

--- **Returns** true if the Future has completed.
--- `if future:IsComplete() then ... end`
function Future.IsComplete<T...>(self: Future<T...>): boolean
	return self._values ~= nil or self._errored
end

--- **Returns** true if the Future is still pending.
--- `if future:IsPending() then ... end`
function Future.IsPending<T...>(self: Future<T...>): boolean
	return self._values == nil and not self._errored
end

--- **Unwraps** the value or errors with the given message if pending.
--- `local v = future:Expect("not ready!")`
function Future.Expect<T...>(self: Future<T...>, message: string): T...
	if self._errored then
		error(self._error, 0)
	end
	assert(self._values, message)
	return table.unpack(self._values)
end

--- **Unwraps** the value or errors if the Future is still pending.
--- `local v = future:Unwrap()`
function Future.Unwrap<T...>(self: Future<T...>): T...
	return self:Expect("Attempt to unwrap pending Future!")
end

--- **Unwraps** the value or returns the provided defaults if pending.
--- `local v = future:UnwrapOr(0)`
function Future.UnwrapOr<T...>(self: Future<T...>, ...): T...
	if self._values then
		return table.unpack(self._values)
	else
		return ...
	end
end

--- **Unwraps** the value or computes a fallback via callback.
--- `local v = future:UnwrapOrElse(function() return 0 end)`
function Future.UnwrapOrElse<T...>(self: Future<T...>, callback: () -> T...): T...
	if self._values then
		return table.unpack(self._values)
	else
		return callback()
	end
end

--- **Registers** a callback to run after the Future completes.
--- `future:After(print)`
function Future.After<T...>(self: Future<T...>, callback: (T...) -> ()): Future<T...>
	if self._values then
		Spawn(callback, table.unpack(self._values))
	else
		table.insert(self._afters, callback)
	end

	return self
end

--- **Chains** a transformation into a new Future.
--- `future:Then(function(v) return v * 2 end)`
function Future.Then<T...>(self: Future<T...>, callback: (T...) -> T...): Future<T...>
	return Future.new(function()
		local results = { self:Await() }
		return callback(table.unpack(results))
	end)
end

--- **Catches** errors from the Future and returns a recovery Future.
--- `future:Catch(function(err) return fallback end)`
function Future.Catch<T...>(self: Future<T...>, callback: (err: any) -> ...any): Future<T...>
	return Future.new(function()
		local success, result = pcall(function()
			return self:Await()
		end)

		if not success then
			return callback(result)
		end

		return result
	end)
end

--- **Runs** a callback once the Future settles.
--- `future:Finally(cleanup)`
function Future.Finally<T...>(self: Future<T...>, callback: () -> ()): Future<T...>
	return Future.new(function()
		local results = {
			pcall(function()
				return self:Await()
			end),
		}

		callback()

		if results[1] then
			return table.unpack(results, 2)
		else
			error(results[2])
		end
	end)
end

--- **Errors** if the Future doesn't complete within the given seconds.
--- `future:Timeout(5)`
function Future.Timeout<T...>(self: Future<T...>, seconds: number, message: string?): Future<T...>
	local timeoutMessage = message or `Future timed out after {seconds} seconds`

	return Future.new(function()
		local thread = coroutine.running()
		local settled = false
		local yielded = false
		local ok: boolean, result: { any }

		local function settle(success: boolean, values: { any })
			if settled then
				return
			end
			settled = true
			ok = success
			result = values
			if yielded then
				task.spawn(thread)
			end
		end

		local delayThread = task.delay(
			seconds,
			function()
				settle(false, { timeoutMessage })
			end
		)

		Spawn(function()
			local packed = {
				pcall(function()
					return self:Await()
				end),
			}
			task.cancel(delayThread)
			settle(table.remove(packed, 1) :: boolean, packed)
		end)

		if not settled then
			yielded = true
			coroutine.yield()
		end

		if ok then
			return table.unpack(result)
		end

		error(result[1], 0)
	end)
end

--- **Blocks** the current thread until the Future completes.
--- `local v = future:Await()`
function Future.Await<T...>(self: Future<T...>): T...
	if not self._values and not self._errored then
		table.insert(self._yields, coroutine.running())
		coroutine.yield()
	end

	if self._errored then
		error(self._error, 0)
	end

	return table.unpack(self._values :: { any })
end

--- **Cancels** the Future and clears pending callbacks.
--- `future:Cancel()`
function Future.Cancel<T...>(self: Future<T...>)
	self._cancelled = true
	self._values = {}

	for _, thread in self._yields do
		task.cancel(thread)
	end

	table.clear(self._yields)
	table.clear(self._afters)
end

return table.freeze({
	new = Future.new,
	try = Future.try,
	resolve = Future.resolve,
	all = Future.all,
	race = Future.race,
	is = Future.is,
})
