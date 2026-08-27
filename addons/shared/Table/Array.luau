--[=[
	Array

	A thin OOP wrapper around a plain Lua array (`{ T }`), adding chainable
	mutation methods and JS/Python-style iteration helpers.

	Example:
	```lua
	local array = Array.new({ 1, 2, 3 })

	array:Push(4):Push(5)

	print(array:Map(function(value) return value * 2 end):ToTable())
	```
]=]

export type Array<T> =
	{ T }
	& setmetatable<
		{
			--- **Appends** a value to the end of the array.
			--- `array:Push(4)`
			Push: (self: Array<T>, value: T) -> Array<T>,

			--- **Removes** and returns the last value in the array.
			--- `local last = array:Pop()`
			Pop: (self: Array<T>) -> T?,

			--- **Inserts** a value at the given index, shifting later values up.
			--- `array:Insert(1, "first")`
			Insert: (self: Array<T>, index: number, value: T) -> Array<T>,

			--- **Removes** the value at the given index, shifting later values down.
			--- `local removed = array:Remove(2)`
			Remove: (self: Array<T>, index: number) -> T?,

			--- **Removes** the value at the given index in O(1) by swapping it with the
			--- last element first. Does not preserve order.
			--- `local removed = array:SwapRemove(2)`
			SwapRemove: (self: Array<T>, index: number) -> T?,

			--- **Removes** the first occurrence of the given value, if present.
			--- `array:RemoveValue("foo")`
			RemoveValue: (self: Array<T>, value: T) -> boolean,

			--- **Removes** duplicate values in place, keeping the first occurrence of
			--- each (order of the remaining elements is not preserved).
			--- `array:RemoveDuplicates()`
			RemoveDuplicates: (self: Array<T>) -> Array<T>,

			--- **Returns** the index of the first occurrence of the given value, if present.
			--- `local index = array:IndexOf("foo")`
			IndexOf: (self: Array<T>, value: T) -> number?,

			--- **Returns** whether the array contains the given value.
			--- `if array:Contains("foo") then ... end`
			Contains: (self: Array<T>, value: T) -> boolean,

			--- **Returns** the first value for which `predicate` returns true.
			--- `local found = array:Find(function(value) return value > 5 end)`
			Find: (self: Array<T>, predicate: (value: T, index: number) -> boolean) -> T?,

			--- **Runs** `callback` for every value in the array.
			--- `array:ForEach(print)`
			ForEach: (self: Array<T>, callback: (value: T, index: number) -> ()) -> (),

			--- **Returns** a new Array built by mapping every value through `callback`.
			--- `local doubled = array:Map(function(value) return value * 2 end)`
			Map: <U>(self: Array<T>, callback: (value: T, index: number) -> U) -> Array<U>,

			--- **Returns** a new Array containing only values for which `predicate` returns true.
			--- `local evens = array:Filter(function(value) return value % 2 == 0 end)`
			Filter: (self: Array<T>, predicate: (value: T, index: number) -> boolean) -> Array<T>,

			--- **Reduces** the array to a single value by folding `callback` over every element.
			--- `local sum = array:Reduce(function(total, value) return total + value end, 0)`
			Reduce: <U>(self: Array<T>, callback: (accumulator: U, value: T, index: number) -> U, initial: U) -> U,

			--- **Sorts** the array in place, optionally with a custom comparator.
			--- `array:Sort()`
			Sort: (self: Array<T>, comparator: ((a: T, b: T) -> boolean)?) -> Array<T>,

			--- **Reverses** the array in place.
			--- `array:Reverse()`
			Reverse: (self: Array<T>) -> Array<T>,

			--- **Removes** every value from the array.
			--- `array:Clear()`
			Clear: (self: Array<T>) -> (),

			--- **Returns** a copy of the array as a new Array, shallow by default or
			--- recursively when `deep` is true.
			--- `local copy = array:Copy(true)`
			Copy: (self: Array<T>, deep: boolean?) -> Array<T>,

			--- **Returns** a new Array containing the values from `from` to `to` (inclusive).
			--- `local middle = array:Slice(2, 4)`
			Slice: (self: Array<T>, from: number, to: number?) -> Array<T>,

			--- **Returns** the first value in the array.
			--- `local first = array:First()`
			First: (self: Array<T>) -> T?,

			--- **Returns** the last value in the array.
			--- `local last = array:Last()`
			Last: (self: Array<T>) -> T?,

			--- **Returns** whether the array has no values.
			--- `if array:IsEmpty() then ... end`
			IsEmpty: (self: Array<T>) -> boolean,

			--- **Unwraps** the Array back into a plain Lua array.
			--- `local raw = array:ToTable()`
			ToTable: (self: Array<T>) -> { T },

			--- **Returns** every unique value as a new Set.
			--- `local set = array:ToSet()`
			ToSet: (self: Array<T>) -> Set<T>,

			--- **Applies** a weak-key, weak-value, or weak-key-and-value metatable to
			--- this array's underlying storage, letting the GC collect entries whose
			--- values are no longer referenced elsewhere.
			--- `array:Weaken("Value")`
			Weaken: (self: Array<T>) -> Array<T>,

			--- **Returns** the class name, comparable against `Table.ClassName.Array`.
			--- `if value:Type() == Table.ClassName.Array then ... end`
			Type: (self: Array<T>) -> string,
		},
		{
			__index: Array<T>,

			__len: (self: Array<T>) -> number, -- #Array.new({...}) returns the element count
			__tostring: (self: Array<T>) -> string,
		}
	>

const SetModule = require("@addons/shared/Table/Set")
const TableUtil = require("@addons/shared/TableUtil")

type Set<T> = SetModule.Set<T>

local Array = {}
Array.__index = Array
Array._className = "Array"

function Array.is(value: unknown): boolean
	return type(value) == "table" and getmetatable(value :: any) == Array
end

function Array.new<T>(source: { T }?): Array<T>
	return setmetatable(source or {}, Array) :: any
end

function Array.Type<T>(_: Array<T>): string
	return Array._className
end

function Array.Push<T>(self: Array<T>, value: T): Array<T>
	table.insert(self :: any, value)
	return self
end

function Array.Pop<T>(self: Array<T>): T?
	const length = #(self :: any)
	if length == 0 then
		return nil
	end

	return table.remove(self :: any, length)
end

function Array.Insert<T>(self: Array<T>, index: number, value: T): Array<T>
	table.insert(self :: any, index, value)
	return self
end

function Array.Remove<T>(self: Array<T>, index: number): T?
	return table.remove(self :: any, index)
end

function Array.SwapRemove<T>(self: Array<T>, index: number): T?
	const length = #(self :: any)
	if index < 1 or index > length then
		return nil
	end

	local tbl = self :: any
	const value = tbl[index]
	tbl[index] = tbl[length]
	tbl[length] = nil

	return value
end

function Array.RemoveValue<T>(self: Array<T>, value: T): boolean
	const index = self:IndexOf(value)
	if not index then
		return false
	end

	-- Array.Remove, not the deprecated Instance:Remove that the roblox standard
	-- library flags on the method name alone.
	self:Remove(index) -- larvae: allow(deprecated)
	return true
end

function Array.RemoveDuplicates<T>(self: Array<T>): Array<T>
	local seen = {}
	local index = 1

	while index <= #(self :: any) do
		const item = (self :: any)[index]

		if seen[item] then
			self:SwapRemove(index)
		else
			seen[item] = true
			index += 1
		end
	end

	return self
end

function Array.IndexOf<T>(self: Array<T>, value: T): number?
	for index, item in self :: any do
		if item == value then
			return index
		end
	end

	return nil
end

function Array.Contains<T>(self: Array<T>, value: T): boolean
	return self:IndexOf(value) ~= nil
end

function Array.Find<T>(self: Array<T>, predicate: (value: T, index: number) -> boolean): T?
	for index, item in self :: any do
		if predicate(item, index) then
			return item
		end
	end

	return nil
end

function Array.ForEach<T>(self: Array<T>, callback: (value: T, index: number) -> ())
	for index, item in self :: any do
		callback(item, index)
	end
end

function Array.Map<T, U>(self: Array<T>, callback: (value: T, index: number) -> U): Array<U>
	local mapped = table.create(#(self :: any))

	for index, item in self :: any do
		mapped[index] = callback(item, index)
	end

	return Array.new(mapped)
end

function Array.Filter<T>(self: Array<T>, predicate: (value: T, index: number) -> boolean): Array<T>
	local filtered = {}

	for index, item in self :: any do
		if predicate(item, index) then
			table.insert(filtered, item)
		end
	end

	return Array.new(filtered)
end

function Array.Reduce<T, U>(self: Array<T>, callback: (accumulator: U, value: T, index: number) -> U, initial: U): U
	local accumulator = initial

	for index, item in self :: any do
		accumulator = callback(accumulator, item, index)
	end

	return accumulator
end

function Array.Sort<T>(self: Array<T>, comparator: ((a: T, b: T) -> boolean)?): Array<T>
	table.sort(self :: any, comparator)
	return self
end

function Array.Reverse<T>(self: Array<T>): Array<T>
	local tbl = self :: any
	const length = #tbl

	for i = 1, length // 2 do
		const j = length - i + 1
		tbl[i], tbl[j] = tbl[j], tbl[i]
	end

	return self
end

function Array.Clear<T>(self: Array<T>)
	table.clear(self :: any)
end

function Array.Copy<T>(self: Array<T>, deep: boolean?): Array<T>
	return Array.new(TableUtil.Copy(self :: any, deep))
end

function Array.Slice<T>(self: Array<T>, from: number, to: number?): Array<T>
	const tbl = self :: any
	const stop = to or #tbl

	local sliced = {}
	for i = from, stop do
		table.insert(sliced, tbl[i])
	end

	return Array.new(sliced)
end

function Array.First<T>(self: Array<T>): T?
	return (self :: any)[1]
end

function Array.Last<T>(self: Array<T>): T?
	return (self :: any)[#(self :: any)]
end

function Array.IsEmpty<T>(self: Array<T>): boolean
	return #(self :: any) == 0
end

function Array.ToTable<T>(self: Array<T>): { T }
	return table.clone(self :: any)
end

function Array.ToSet<T>(self: Array<T>): Set<T>
	return SetModule.new(self :: any)
end

function Array.Weaken<T>(self: Array<T>): Array<T>
	setmetatable(self :: any, {
		__index = Array,
		__len = Array.__len,
		__tostring = Array.__tostring,
		__mode = "v",
	})

	return self
end

function Array.__len<T>(self: Array<T>): number
	return #self
end

function Array.__tostring<T>(self: Array<T>): string
	return TableUtil.Repr(self)
end

return table.freeze({
	new = Array.new,
	is = Array.is,
	ClassName = Array._className,
})
