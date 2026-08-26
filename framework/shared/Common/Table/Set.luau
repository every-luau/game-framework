--[=[
	Set

	A thin OOP wrapper around a plain Lua set (`{ [T]: true }`), adding
	set-theoretic operations (Union, Intersect, Difference, IsSubsetOf) on
	top of membership checks.

	Example:
	```lua
	local set = Set.new({ 1, 2, 2, 3 })

	set:Add(4)

	print(set:Has(2), set:Count())
	```
]=]

local TableUtil = require("@common/TableUtil")

export type Set<T> = { [T]: true } & setmetatable<
	{
		--- **Adds** a value to the set.
		--- `set:Add("foo")`
		Add: (self: Set<T>, value: T) -> Set<T>,

		--- **Removes** a value from the set, returning whether it was present.
		--- `set:Remove("foo")`
		Remove: (self: Set<T>, value: T) -> boolean,

		--- **Returns** whether the set contains the given value.
		--- `if set:Has("foo") then ... end`
		Has: (self: Set<T>, value: T) -> boolean,

		--- **Removes** every value from the set.
		--- `set:Clear()`
		Clear: (self: Set<T>) -> (),

		--- **Runs** `callback` for every value in the set.
		--- `set:ForEach(print)`
		ForEach: (self: Set<T>, callback: (value: T) -> ()) -> (),

		--- **Returns** whether every value satisfies `predicate`.
		--- `if set:Every(function(value) return value > 0 end) then ... end`
		Every: (self: Set<T>, predicate: (value: T) -> boolean) -> boolean,

		--- **Returns** whether at least one value satisfies `predicate`.
		--- `if set:Some(function(value) return value > 0 end) then ... end`
		Some: (self: Set<T>, predicate: (value: T) -> boolean) -> boolean,

		--- **Returns** a new Set containing every value from both sets.
		--- `local merged = set:Union(other)`
		Union: (self: Set<T>, other: { [T]: true }) -> Set<T>,

		--- **Returns** a new Set containing only values present in both sets.
		--- `local shared = set:Intersect(other)`
		Intersect: (self: Set<T>, other: { [T]: true }) -> Set<T>,

		--- **Returns** a new Set containing values in `self` that aren't in `other`.
		--- `local remaining = set:Difference(other)`
		Difference: (self: Set<T>, other: { [T]: true }) -> Set<T>,

		--- **Returns** whether every value in `self` is also in `other`.
		--- `if set:IsSubsetOf(other) then ... end`
		IsSubsetOf: (self: Set<T>, other: { [T]: true }) -> boolean,

		--- **Returns** whether this set has the exact same values as `other`.
		--- `if set:Equals(other) then ... end`
		Equals: (self: Set<T>, other: { [T]: true }) -> boolean,

		--- **Returns** a copy of the set as a new Set.
		--- `local copy = set:Copy()`
		Copy: (self: Set<T>) -> Set<T>,

		--- **Returns** whether the set has no values.
		--- `if set:IsEmpty() then ... end`
		IsEmpty: (self: Set<T>) -> boolean,

		--- **Returns** the number of values in the set.
		--- `local count = set:Count()`
		Count: (self: Set<T>) -> number,

		--- **Applies** a weak-key, weak-value, or weak-key-and-value metatable to
		--- this set's underlying storage, letting the GC collect entries whose
		--- values are no longer referenced elsewhere.
		--- `set:Weaken("Key")`
		Weaken: (self: Set<T>) -> Set<T>,

		--- **Unwraps** the Set back into a plain Lua set (`{ [T]: true }`).
		--- `local raw = set:ToTable()`
		ToTable: (self: Set<T>) -> { [T]: true },

		--- **Returns** every value as a plain array. Use `Array.new(set:ToArray())`
		--- if you need it wrapped.
		--- `local values = set:ToArray()`
		ToArray: (self: Set<T>) -> { T },

		--- **Returns** the class name, comparable against `Table.ClassName.Set`.
		--- `if value:Type() == Table.ClassName.Set then ... end`
		Type: (self: Set<T>) -> string,
	},
	{
		__index: Set<T>,
		__tostring: (self: Set<T>) -> string,
	}
>

local Set = {}
Set.__index = Set
Set._className = "Set"

local function wrap<T>(raw: { [T]: true }): Set<T>
	return setmetatable(raw, Set) :: any
end

function Set.is(value: unknown): boolean
	return type(value) == "table" and getmetatable(value :: any) == Set
end

function Set.new<T>(source: { T }?): Set<T>
	return wrap(TableUtil.Set(source or {}))
end

function Set.Type<T>(_self: Set<T>): string
	return Set._className
end

function Set.Add<T>(self: Set<T>, value: T): Set<T>
	local tbl = self :: any
	tbl[value] = true
	return self
end

function Set.Remove<T>(self: Set<T>, value: T): boolean
	local tbl = self :: any
	local existed = tbl[value] ~= nil
	tbl[value] = nil

	return existed
end

function Set.Has<T>(self: Set<T>, value: T): boolean
	return (self :: any)[value] == true
end

function Set.Clear<T>(self: Set<T>)
	table.clear(self :: any)
end

function Set.ForEach<T>(self: Set<T>, callback: (value: T) -> ())
	for value in self :: any do
		callback(value)
	end
end

function Set.Every<T>(self: Set<T>, predicate: (value: T) -> boolean): boolean
	for value in self :: any do
		if not predicate(value) then
			return false
		end
	end

	return true
end

function Set.Some<T>(self: Set<T>, predicate: (value: T) -> boolean): boolean
	for value in self :: any do
		if predicate(value) then
			return true
		end
	end

	return false
end

function Set.Union<T>(self: Set<T>, other: { [T]: true }): Set<T>
	local union = table.clone(self :: any)

	for value in other :: any do
		union[value] = true
	end

	return wrap(union)
end

function Set.Intersect<T>(self: Set<T>, other: { [T]: true }): Set<T>
	local intersection = {}

	for value in self :: any do
		if (other :: any)[value] then
			intersection[value] = true
		end
	end

	return wrap(intersection)
end

function Set.Difference<T>(self: Set<T>, other: { [T]: true }): Set<T>
	local difference = {}

	for value in self :: any do
		if not (other :: any)[value] then
			difference[value] = true
		end
	end

	return wrap(difference)
end

function Set.IsSubsetOf<T>(self: Set<T>, other: { [T]: true }): boolean
	for value in self :: any do
		if not (other :: any)[value] then
			return false
		end
	end

	return true
end

function Set.Equals<T>(self: Set<T>, other: { [T]: true }): boolean
	for value in self :: any do
		if not (other :: any)[value] then
			return false
		end
	end

	for value in other :: any do
		if not (self :: any)[value] then
			return false
		end
	end

	return true
end

function Set.Copy<T>(self: Set<T>): Set<T>
	return wrap(table.clone(self :: any))
end

function Set.IsEmpty<T>(self: Set<T>): boolean
	return next(self :: any) == nil
end

function Set.Count<T>(self: Set<T>): number
	local count = 0

	for _ in self :: any do
		count += 1
	end

	return count
end

function Set.Weaken<T>(self: Set<T>): Set<T>
	setmetatable(
		self :: any,
		{
			__index = Set,
			__tostring = Set.__tostring,
			__mode = "k",
		}
	)

	return self
end

function Set.ToTable<T>(self: Set<T>): { [T]: true }
	return table.clone(self :: any)
end

function Set.ToArray<T>(self: Set<T>): { T }
	local values = {}

	for value in self :: any do
		table.insert(values, value)
	end

	return values
end

function Set.__tostring<T>(self: Set<T>): string
	return TableUtil.Repr(self :: any)
end

return table.freeze({
	new = Set.new,
	is = Set.is,
	ClassName = Set._className,
})
