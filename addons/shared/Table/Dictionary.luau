--[=[
	Dictionary

	A thin OOP wrapper around a plain Lua map (`{ [K]: V }`), adding chainable
	mutation methods, JS/Python-style iteration helpers, and the Sync/Reconcile/
	Difference/Copy/Equals utilities from `TableUtil`.

	Example:
	```lua
	local dict = Dictionary.new({ a = 1, b = 2 })

	dict:Set("c", 3)

	print(dict:Map(function(value) return value * 2 end):ToTable())
	```
]=]

const ArrayModule = require("@addons/shared/Table/Array")
const SetModule = require("@addons/shared/Table/Set")
const TableUtil = require("@addons/shared/TableUtil")

type Array<T> = ArrayModule.Array<T>
type Set<T> = SetModule.Set<T>

export type Dictionary<K, V> = { [K]: V } & setmetatable<
	{
		--- **Sets** the value for the given key.
		--- `dict:Set("foo", 1)`
		Set: (self: Dictionary<K, V>, key: K, value: V) -> Dictionary<K, V>,

		--- **Returns** the value for the given key, or `default` if absent.
		--- `local value = dict:Get("foo", 0)`
		Get: (self: Dictionary<K, V>, key: K, default: V?) -> V?,

		--- **Removes** and returns the value for the given key, if present.
		--- `local removed = dict:Remove("foo")`
		Remove: (self: Dictionary<K, V>, key: K) -> V?,

		--- **Returns** whether the given key exists.
		--- `if dict:Has("foo") then ... end`
		Has: (self: Dictionary<K, V>, key: K) -> boolean,

		--- **Returns** whether the given value exists (O(n)).
		--- `if dict:ContainsValue(1) then ... end`
		ContainsValue: (self: Dictionary<K, V>, value: V) -> boolean,

		--- **Removes** every key from the dictionary.
		--- `dict:Clear()`
		Clear: (self: Dictionary<K, V>) -> (),

		--- **Returns** every key as a new Array.
		--- `local keys = dict:Keys()`
		Keys: (self: Dictionary<K, V>) -> Array<K>,

		--- **Returns** every value as a new Array.
		--- `local values = dict:Values()`
		Values: (self: Dictionary<K, V>) -> Array<V>,

		--- **Runs** `callback` for every key/value pair.
		--- `dict:ForEach(print)`
		ForEach: (self: Dictionary<K, V>, callback: (value: V, key: K) -> ()) -> (),

		--- **Returns** the first value/key pair for which `predicate` returns true.
		--- `local value, key = dict:Find(function(value) return value > 5 end)`
		Find: (self: Dictionary<K, V>, predicate: (value: V, key: K) -> boolean) -> (V?, K?),

		--- **Returns** whether `predicate` returns true for every entry.
		--- `if dict:Every(function(value) return value > 0 end) then ... end`
		Every: (self: Dictionary<K, V>, predicate: (value: V, key: K) -> boolean) -> boolean,

		--- **Returns** whether `predicate` returns true for at least one entry.
		--- `if dict:Some(function(value) return value > 0 end) then ... end`
		Some: (self: Dictionary<K, V>, predicate: (value: V, key: K) -> boolean) -> boolean,

		--- **Returns** a new Dictionary built by mapping every value through `callback`.
		--- `local doubled = dict:Map(function(value) return value * 2 end)`
		Map: <U>(self: Dictionary<K, V>, callback: (value: V, key: K) -> U) -> Dictionary<K, U>,

		--- **Returns** a new Dictionary containing only entries for which `predicate` returns true.
		--- `local positive = dict:Filter(function(value) return value > 0 end)`
		Filter: (self: Dictionary<K, V>, predicate: (value: V, key: K) -> boolean) -> Dictionary<K, V>,

		--- **Reduces** the dictionary to a single value by folding `callback` over every entry.
		--- `local sum = dict:Reduce(function(total, value) return total + value end, 0)`
		Reduce: <U>(self: Dictionary<K, V>, callback: (accumulator: U, value: V, key: K) -> U, initial: U) -> U,

		--- **Returns** a new Dictionary with every source's entries merged in on top
		--- (later sources win on key conflicts).
		--- `local merged = dict:Assign(other)`
		Assign: (self: Dictionary<K, V>, ...{ [K]: V }) -> Dictionary<K, V>,

		--- **Reconciles** this dictionary against a `template`, two-way: adds missing
		--- keys, drops keys not in the template, fixes type-mismatched values, and
		--- recurses into nested tables.
		--- `local synced = dict:Sync(template)`
		Sync: (self: Dictionary<K, V>, template: { [K]: V }) -> Dictionary<K, V>,

		--- **Reconciles** this dictionary against a `template`, one-way: only adds
		--- missing keys and keeps any extra keys not found in the template. Prefer
		--- this over `Sync` for player data, where unknown dynamic keys shouldn't
		--- be wiped.
		--- `local reconciled = dict:Reconcile(template)`
		Reconcile: (self: Dictionary<K, V>, template: { [K]: V }) -> Dictionary<K, V>,

		--- **Returns** a new Dictionary of entries in `self` that are missing from or
		--- differ from `other`.
		--- `local diff = dict:Difference(other)`
		Difference: (self: Dictionary<K, V>, other: { [K]: V }) -> Dictionary<K, V>,

		--- **Returns** whether this dictionary equals `other`, optionally deep.
		--- `if dict:Equals(other) then ... end`
		Equals: (self: Dictionary<K, V>, other: { [K]: V }, deep: boolean?) -> boolean,

		--- **Returns** a copy of the dictionary as a new Dictionary, shallow by default
		--- or recursively when `deep` is true.
		--- `local copy = dict:Copy(true)`
		Copy: (self: Dictionary<K, V>, deep: boolean?) -> Dictionary<K, V>,

		--- **Returns** whether the dictionary has no entries.
		--- `if dict:IsEmpty() then ... end`
		IsEmpty: (self: Dictionary<K, V>) -> boolean,

		--- **Returns** the number of entries in the dictionary.
		--- `local count = dict:Count()`
		Count: (self: Dictionary<K, V>) -> number,

		--- **Unwraps** the Dictionary back into a plain Lua table.
		--- `local raw = dict:ToTable()`
		ToTable: (self: Dictionary<K, V>) -> { [K]: V },

		--- **Returns** every value as a new Array, discarding the keys.
		--- `local array = dict:ToArray()`
		ToArray: (self: Dictionary<K, V>) -> Array<V>,

		--- **Returns** every unique value as a new Set, discarding the keys.
		--- `local set = dict:ToSet()`
		ToSet: (self: Dictionary<K, V>) -> Set<V>,

		--- **Applies** a weak-key, weak-value, or weak-key-and-value metatable to
		--- this dictionary's underlying storage, letting the GC collect entries
		--- whose keys and/or values are no longer referenced elsewhere.
		--- `dict:Weaken("Value")`
		Weaken: (self: Dictionary<K, V>, mode: "Key" | "Value" | "KeyValue") -> Dictionary<K, V>,

		--- **Returns** the class name, comparable against `Table.ClassName.Dictionary`.
		--- `if value:Type() == Table.ClassName.Dictionary then ... end`
		Type: (self: Dictionary<K, V>) -> string,
	},
	{
		__index: Dictionary<K, V>,
		__tostring: (self: Dictionary<K, V>) -> string,
	}
>

local Dictionary = {}
Dictionary.__index = Dictionary
Dictionary._className = "Dictionary"

function Dictionary.is(value: unknown): boolean
	return type(value) == "table" and getmetatable(value :: any) == Dictionary
end

function Dictionary.new<K, V>(source: { [K]: V }?): Dictionary<K, V>
	return setmetatable(source or {}, Dictionary) :: any
end

function Dictionary.Type<K, V>(_self: Dictionary<K, V>): string
	return Dictionary._className
end

function Dictionary.Set<K, V>(self: Dictionary<K, V>, key: K, value: V): Dictionary<K, V>
	(self :: any)[key] = value
	return self
end

function Dictionary.Get<K, V>(self: Dictionary<K, V>, key: K, default: V?): V?
	const value = (self :: any)[key]
	if value == nil then
		return default
	end

	return value
end

function Dictionary.Remove<K, V>(self: Dictionary<K, V>, key: K): V?
	local tbl = self :: any
	const value = tbl[key]
	tbl[key] = nil

	return value
end

function Dictionary.Has<K, V>(self: Dictionary<K, V>, key: K): boolean
	return (self :: any)[key] ~= nil
end

function Dictionary.ContainsValue<K, V>(self: Dictionary<K, V>, value: V): boolean
	for _, item in self :: any do
		if item == value then
			return true
		end
	end

	return false
end

function Dictionary.Clear<K, V>(self: Dictionary<K, V>)
	table.clear(self :: any)
end

function Dictionary.Keys<K, V>(self: Dictionary<K, V>): Array<K>
	local keys = {}

	for key in self :: any do
		table.insert(keys, key)
	end

	return ArrayModule.new(keys)
end

function Dictionary.Values<K, V>(self: Dictionary<K, V>): Array<V>
	local values = {}

	for _, value in self :: any do
		table.insert(values, value)
	end

	return ArrayModule.new(values)
end

function Dictionary.ForEach<K, V>(self: Dictionary<K, V>, callback: (value: V, key: K) -> ())
	for key, value in self :: any do
		callback(value, key)
	end
end

function Dictionary.Find<K, V>(self: Dictionary<K, V>, predicate: (value: V, key: K) -> boolean): (V?, K?)
	for key, value in self :: any do
		if predicate(value, key) then
			return value, key
		end
	end

	return nil, nil
end

function Dictionary.Every<K, V>(self: Dictionary<K, V>, predicate: (value: V, key: K) -> boolean): boolean
	for key, value in self :: any do
		if not predicate(value, key) then
			return false
		end
	end

	return true
end

function Dictionary.Some<K, V>(self: Dictionary<K, V>, predicate: (value: V, key: K) -> boolean): boolean
	for key, value in self :: any do
		if predicate(value, key) then
			return true
		end
	end

	return false
end

function Dictionary.Map<K, V, U>(self: Dictionary<K, V>, callback: (value: V, key: K) -> U): Dictionary<K, U>
	local mapped = {}

	for key, value in self :: any do
		mapped[key] = callback(value, key)
	end

	return Dictionary.new(mapped)
end

function Dictionary.Filter<K, V>(self: Dictionary<K, V>, predicate: (value: V, key: K) -> boolean): Dictionary<K, V>
	local filtered = {}

	for key, value in self :: any do
		if predicate(value, key) then
			filtered[key] = value
		end
	end

	return Dictionary.new(filtered)
end

function Dictionary.Reduce<K, V, U>(
	self: Dictionary<K, V>,
	callback: (accumulator: U, value: V, key: K) -> U,
	initial: U
): U
	local accumulator = initial

	for key, value in self :: any do
		accumulator = callback(accumulator, value, key)
	end

	return accumulator
end

function Dictionary.Assign<K, V>(self: Dictionary<K, V>, ...: { [K]: V }): Dictionary<K, V>
	return Dictionary.new(TableUtil.Assign(self :: any, ...))
end

function Dictionary.Sync<K, V>(self: Dictionary<K, V>, template: { [K]: V }): Dictionary<K, V>
	return Dictionary.new(TableUtil.Sync(self :: any, template))
end

function Dictionary.Reconcile<K, V>(self: Dictionary<K, V>, template: { [K]: V }): Dictionary<K, V>
	return Dictionary.new(TableUtil.Reconcile(self :: any, template))
end

function Dictionary.Difference<K, V>(self: Dictionary<K, V>, other: { [K]: V }): Dictionary<K, V>
	return Dictionary.new(TableUtil.Difference(self :: any, other))
end

function Dictionary.Equals<K, V>(self: Dictionary<K, V>, other: { [K]: V }, deep: boolean?): boolean
	return TableUtil.Equals(self :: any, other, deep)
end

function Dictionary.Copy<K, V>(self: Dictionary<K, V>, deep: boolean?): Dictionary<K, V>
	return Dictionary.new(TableUtil.Copy(self :: any, deep))
end

function Dictionary.IsEmpty<K, V>(self: Dictionary<K, V>): boolean
	return next(self :: any) == nil
end

function Dictionary.Count<K, V>(self: Dictionary<K, V>): number
	local count = 0

	for _ in self :: any do
		count += 1
	end

	return count
end

function Dictionary.ToTable<K, V>(self: Dictionary<K, V>): { [K]: V }
	return table.clone(self :: any)
end

function Dictionary.ToArray<K, V>(self: Dictionary<K, V>): Array<V>
	return self:Values()
end

function Dictionary.ToSet<K, V>(self: Dictionary<K, V>): Set<V>
	return SetModule.new(self:Values():ToTable())
end

function Dictionary.Weaken<K, V>(self: Dictionary<K, V>, mode: "Key" | "Value" | "KeyValue"): Dictionary<K, V>
	const weakMode = mode:gsub("([A-Z])", function(c)
		return c:lower()
	end)

	setmetatable(self :: any, {
		__index = Dictionary,
		__tostring = Dictionary.__tostring,
		__mode = weakMode,
	})

	return self
end

function Dictionary.__tostring<K, V>(self: Dictionary<K, V>): string
	return TableUtil.Repr(self :: any)
end

return table.freeze({
	new = Dictionary.new,
	is = Dictionary.is,
	ClassName = Dictionary._className,
})
