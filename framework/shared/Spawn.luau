--!native
--!optimize 2

--[=[
	A high-performance thread spawning utility that reuses threads to reduce overhead.

	Example:
	```lua
	local Spawn = require(path.to.Spawn)

	Spawn(function()
		print("Runs in a reused thread!")
	end)

	Spawn(function(player, message)
		print(player.Name, "said:", message)
	end, somePlayer, "Hello!")
	```
]=]

export type Spawn = <T...>(callback: (T...) -> (), T...) -> thread
local freeThread: thread? = nil

const function passer(callback, ...)
	const acquired = freeThread
	freeThread = nil
	callback(...)

	if not freeThread then
		freeThread = acquired
	end
end

const function yielder()
	passer(coroutine.yield())

	while freeThread == coroutine.running() do
		passer(coroutine.yield())
	end
end

--- **Spawns** a callback on a pooled thread, returning the thread used.
--- `Spawn(callback, ...args)`
return function<T...>(callback: (T...) -> (), ...: T...): thread
	freeThread = freeThread or task.spawn(yielder)
	return task.spawn(freeThread :: thread, callback, ...)
end
