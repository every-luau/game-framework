--!native
--!optimize 2

--[ Types ]--
type LifecycleHook<T, U...> = (self: Lifecycle<T, U...>, callback: (self: Lifecycle<T, U...>, U...) -> ()) -> Lifecycle<T, U...>

export type Lifecycle<T, U...> = typeof(setmetatable(
	{} :: T & {
		_priority: number?,

		OnInit: (self: any, callback: (self: any, U...) -> ()) -> any,
		--[=[
			**Registers** a callback for the Init lifecycle hook.
			```luau
			lifecycle:OnInit(function(self)
				print("Hello OnInit!")
			end)
			```
		]=]

		OnStart: (self: any, callback: (self: any, U...) -> ()) -> any,
		--[=[
			**Registers** a callback for the Start lifecycle hook.
			```luau
			lifecycle:OnStart(function(self)
				print("Hello OnStart!")
			end)
			```
		]=]

		[string]: any,
	},
	{} :: {
		__index: Lifecycle<T, U...>,
	}
))

--[ Constants ]--
const PRIORITY = 0

--[ Lifecycle ]--
local Lifecycle = {}

--[=[
	**Creates** a new Lifecycle that accepts dynamic *OnX(callback)* hooks.
	```luau
	local lifecycle = Lifecycle.new(10)
	
	lifecycle:OnInit(function(self)
		print("Hello OnInit!")
	end)

	return lifecycle
	```
]=]
function Lifecycle.new<T, U...>(priority: number?): Lifecycle<T, U...>
	local state: { [string]: any } = { _priority = priority or PRIORITY }

	return (setmetatable(
		state,
		{
			__index = function(_, key: string)
				return function<V...>(lifecycle: Lifecycle<T, U...>, callback: (self: Lifecycle<T, U...>, U...) -> V...): Lifecycle<T, U...>
					rawset(state, key, callback)
					return lifecycle
				end
			end,
		}
	) :: any) :: Lifecycle<T, U...>
end

--[=[
	**Extends** an existing Lifecycle, chaining new callbacks after base callbacks.
	```luau
	local parent = Lifecycle.wrap({
		OnInit = function(self)
			print("Hello Parent OnInit!")
		end
	})

	local child = Lifecycle.extend(parent)
	
	lifecycle:OnInit(function(self)
		print("Hello OnInit!")
	end)

	child:OnInit() -- this will print "Hello Parent OnInit" and then "Hello OnInit!", respectively
	```
]=]
function Lifecycle.extend<T, U...>(base: Lifecycle<T, U...>, priority: number?): Lifecycle<T, U...>
	local state: { [string]: any } = { _priority = priority or base._priority or PRIORITY }
	local baseCallbacks: { [string]: (...any) -> ...any } = {}

	for key, value in base do
		if type(value) == "function" then
			baseCallbacks[key] = value
		end
	end

	return (setmetatable(
		state,
		{
			__index = function(_, key: string)
				return function<V...>(lifecycle: Lifecycle<T, U...>, callback: (self: Lifecycle<T, U...>, U...) -> V...): Lifecycle<T, U...>
					local baseCallback = baseCallbacks[key]
					if baseCallback then
						rawset(
							state,
							key,
							function(instance: Lifecycle<T, U...>, ...)
								baseCallback(instance, ...)
								callback(instance, ...)
							end
						)
					else
						rawset(state, key, callback)
					end

					return lifecycle
				end
			end,
		}
	) :: any) :: Lifecycle<T, U...>
end

--[=[
	**Clones** a Lifecycle, copying all its callbacks to a new instance.
	```luau
	local copy = Lifecycle.clone(template)
	copy:OnInit(...)
	copy:OnStart(...)
	```
]=]
function Lifecycle.clone<T, U...>(template: Lifecycle<T, U...>, priority: number?): Lifecycle<T, U...>
	local newLifecycle = Lifecycle.new(priority or template._priority)

	for key, value in template do
		if key ~= "_priority" and type(value) == "function" then
			newLifecycle[key] = value
		end
	end

	return newLifecycle
end

--[=[
	**Wraps** a table of callbacks into a new Lifecycle, where each key is registered like `:OnX(callback)
	```luau
	local lifecycle = Lifecycle.wrap({
		OnInit = function(self)
			print("Hello OnInit!")
		end,

		OnStart = function(self)
			print("Hello OnStart!")
		end
	})
	```
]=]
function Lifecycle.wrap<T, U...>(hooks: { [string]: (self: Lifecycle<T, U...>, U...) -> () }, priority: number?): Lifecycle<T, U...>
	local lifecycle = Lifecycle.new(priority) :: any

	for key, callback in hooks do
		lifecycle[key](lifecycle, callback)
	end

	return lifecycle
end

--[=[
	**Checks** whether a value is a Lifecycle instance.
	```luau
	local value = Lifecycle.new()

	if Lifecycle.is(value) then
		value:OnInit(function(self)
	
		end)
	end
	```
]=]
function Lifecycle.is(value: unknown): boolean
	if type(value) ~= "table" then
		return false
	end

	return rawget(value :: any, "_priority") ~= nil
end

return Lifecycle
