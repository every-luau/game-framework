--!native
--!optimize 2

const Spawn = require("@addons/shared/Spawn")
const TableUtil = require("@addons/shared/TableUtil")

--[ Types ]--
export type Item = Instance | { Destroy: () -> () } | { destroy: () -> () } | { disconnect: () -> () } | RBXScriptConnection | ((...any) -> ...any) | { [any]: any } | thread

export type Void = { Item } & setmetatable<{
	Add: (self: Void, item: Item) -> Item,
	Clone: (self: Void, instance: Instance) -> Instance,
	Construct: (self: Void, class: any, ...any) -> any,
	Extend: (self: Void) -> Void,
	AttachToInstance: (self: Void, instance: Instance) -> (),
	IsEmpty: (self: Void) -> boolean,
	GetItems: (self: Void) -> { Item },
	Remove: (self: Void, item: Item) -> Item,
	RemoveAll: (self: Void) -> (),
	CleanItem: (self: Void, item: Item) -> (),
	Clean: (self: Void) -> (),
	Destroy: (self: Void) -> (),
}, { __index: Void }>

--[ FINALIZERS ]--

const FINALIZERS = {
	["thread"] = function(thread: thread)
		local cancelled: boolean? = nil
		if coroutine.running() ~= thread then
			cancelled = pcall(function()
				task.cancel(thread)
			end)
		end

		if not cancelled then
			task.defer(function()
				task.cancel(thread)
			end)
		end
	end,
	["function"] = Spawn,
	["Instance"] = game.Destroy,
	["RBXScriptConnection"] = function(connection: RBXScriptConnection)
		connection:Disconnect()
	end,
}

local function getFinalizer(item: any): (any, string)
	const typeName = typeof(item)
	local finalizer = FINALIZERS[typeName]

	if not finalizer and typeName == "table" then
		finalizer = item.Destroy or item.Disconnect or item.destroy or item.disconnect
	end

	return finalizer, typeName
end

--[ CLASS ]--

local Void = {}
Void.__index = Void

--[ CONSTRUCTOR ]--

--[=[
	**Creates** a new empty Void.
	`local void = Void.new()`
]=]
function Void.new(): Void
	return setmetatable({}, Void) :: any
end

--- **Returns** whether the given object is a Void.
--- `if Void.is(obj) then ... end`
function Void.is(obj: any): boolean
	return type(obj) == "table" and getmetatable(obj) == Void
end

--[ ADDITION ]--

--- **Adds** an item to be cleaned when the Void is destroyed.
--- `void:Add(connection)`
function Void.Add<T>(self: Void, item: T): T
	const finalizer, typeName = getFinalizer(item)
	assert(finalizer, `Cannot add item of type '{typeName}'.`);

	(self :: any)[item] = finalizer
	return item
end

--- **Clones** an Instance and tracks the clone for cleanup.
--- `local part = void:Clone(template)`
function Void.Clone<T>(self: Void, instance: T): T
	return self:Add((instance :: any):Clone())
end

--- **Constructs** an object via a class's `.new` or a function and tracks it.
--- `local obj = void:Construct(MyClass, ...)`
function Void.Construct(self: Void, class: any, ...: any): any
	local object: any
	const t = type(class)

	if t == "table" then
		object = class.new(...)
	elseif t == "function" then
		object = class(...)
	end

	return self:Add(object)
end

--- **Creates** a sub-Void whose lifetime is scoped to this Void.
--- `local sub = void:Extend()`
function Void.Extend(self: Void): Void
	return self:Construct(Void)
end

--- **Attaches** the Void to an Instance, destroying it when the Instance is removed.
--- `void:AttachToInstance(player)`
function Void.AttachToInstance(self: Void, instance: Instance)
	return self:Add(
		instance.AncestryChanged:Connect(function(_, parent)
			if parent then
				return
			end
			self:Destroy()
		end)
	)
end

--[ QUERIES ]--

--- **Returns** an array of every tracked item.
--- `local items = void:GetItems()`
function Void.GetItems(self: Void): { Item }
	return TableUtil.Keys(self)
end

--- **Returns** whether the Void has any tracked items.
--- `if void:IsEmpty() then ... end`
function Void.IsEmpty(self: Void): boolean
	return TableUtil.IsEmpty(self)
end

--[ REMOVAL ]--

--- **Removes** an item from tracking without cleaning it.
--- `void:Remove(item)`
function Void.Remove<T>(self: Void, item: T): T
	(self :: any)[item] = nil
	return item
end

--- **Removes** every item from tracking without cleaning them.
--- `void:RemoveAll()`
function Void.RemoveAll(self: Void)
	table.clear(self :: any)
end

--[ CLEANUP ]--

--- **Cleans** a single tracked item immediately.
--- `void:CleanItem(item)`
function Void.CleanItem(self: Void, item: Item)
	const finalizer = (self :: any)[item]
	if finalizer then
		finalizer(item);
		(self :: any)[item] = nil
	end
end

--- **Cleans** every tracked item and clears the Void.
--- `void:Clean()`
function Void.Clean(self: Void)
	for item, finalizer in self :: any do
		finalizer(item)
	end
	table.clear(self :: any)
end

Void.Destroy = Void.Clean

return table.freeze({
	new = Void.new,
	is = Void.is,
})
