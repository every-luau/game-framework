--!native
--!optimize 2

const Destroyable = require("@addons/shared/Destroyable")
--[=[
	Weight

	A weighted random selector with optional luck scaling and table merging.
	Extends Destroyable so instances can be tracked by a Void.

	Example:
	```lua
	local loot = Weight.new({ Common = 80, Rare = 15, Epic = 5 })
	local item = loot:Generate()
	local luckyItem = loot:Generate(2) -- higher luck
	```
]=]

const TableUtil = require("@addons/shared/TableUtil")
const Cryptography = require("@luau/Cryptography")

const CSPRNG = Cryptography.Utilities.CSPRNG

--[ Constants ]--

const DEFAULT_LUCK = 1
const DEFAULT_INTENSITY = 10 -- Higher value = more gradual luck scaling.

-- Instance keys that belong to Weight's bookkeeping, not to the weight table itself.
const RESERVED_KEYS = TableUtil.Set({ "_intensity", "_void" })

--[ INTERNAL ]--

const function computeLuckAdjustedWeight(weight: number, luck: number, intensity: number): number
	const scaledLuck = 1 + (luck - 1) * 0.8 ^ (intensity - 1)
	return weight ^ (1 / scaledLuck)
end

--[ Types ]--

export type WeightTable = { [any]: number }
export type Weight<T> = Destroyable.Destroyable & T & setmetatable<{
	_intensity: number,
	SetIntensity: (self: Weight<T>, intensity: number?) -> Weight<T>,
	GetIntensity: (self: Weight<T>) -> number,
	GetTotalWeight: (self: Weight<T>, luck: number?) -> number,
	GetValues: (self: Weight<T>, luck: number?) -> T,
	Generate: (self: Weight<T>, luck: number?) -> keyof<T>,
}, {
	__index: Weight<T>,
	__add: (self: Weight<T>, weight: Weight<T>) -> Weight<T>,
	__tostring: (self: Weight<T>) -> string,
}>

--[ CLASS ]--

local Weight = setmetatable({}, Destroyable)
Weight.__index = Weight

Weight.__add = function<T>(self: Weight<T>, other: Weight<T>): Weight<T>
	const reconciled = TableUtil.Reconcile(self:GetValues(), other:GetValues())
	return Weight.new(reconciled :: any, (other :: any)._intensity or (self :: any)._intensity)
end

Weight.__tostring = function<T>(self: Weight<T>): string
	return TableUtil.Repr(self)
end

--- **Returns** whether the given object is a Weight.
--- `if Weight.is(obj) then ... end`
function Weight.is(value: unknown): boolean
	return type(value) == "table" and getmetatable(value) == Weight
end

--[ CONSTRUCTOR ]--

--- **Creates** a new Weight from a table of values to weights.
--- `local w = Weight.new({ A = 10, B = 1 })`
function Weight.new<T>(weightTable: T, intensity: number?): Weight<T>
	local self = Destroyable.new() :: any

	for item, weight in weightTable :: any do
		self[item] = weight
	end

	self._intensity = intensity or DEFAULT_INTENSITY

	return (setmetatable(self, Weight) :: any) :: Weight<T>
end

--[ INTENSITY ]--

--- **Sets** the intensity controlling how strongly luck skews results.
--- `weight:SetIntensity(10)`
function Weight.SetIntensity<T>(self: Weight<T>, intensity: number?): Weight<T>
	(self :: any)._intensity = intensity or DEFAULT_INTENSITY
	return self
end

--- **Returns** the current intensity value.
--- `local i = weight:GetIntensity()`
function Weight.GetIntensity<T>(self: Weight<T>): number
	return (self :: any)._intensity
end

--[ QUERIES ]--

--- **Returns** the sum of luck-adjusted weights across all entries.
--- `local total = weight:GetTotalWeight(2)`
function Weight.GetTotalWeight<T>(self: Weight<T>, luck: number?): number
	luck = luck or DEFAULT_LUCK
	local totalWeight = 0

	for item, weight in self :: any do
		if RESERVED_KEYS[item] or weight <= 0 then
			continue
		end
		totalWeight += computeLuckAdjustedWeight(weight, luck :: number, (self :: any)._intensity)
	end

	return totalWeight
end

--- **Returns** a copy of the weight table, optionally luck-adjusted.
--- `local values = weight:GetValues(2)`
function Weight.GetValues<T>(self: Weight<T>, luck: number?): WeightTable
	if not luck or luck == DEFAULT_LUCK then
		local cloned = table.clone(self :: any)
		for key in RESERVED_KEYS do
			cloned[key] = nil
		end
		return cloned
	end

	local adjustedValues = {}

	for item, weight in self :: any do
		if RESERVED_KEYS[item] or weight <= 0 then
			continue
		end
		adjustedValues[item] = computeLuckAdjustedWeight(weight, luck, (self :: any)._intensity)
	end

	return adjustedValues
end

--[ GENERATION ]--

--- **Generates** a single random key weighted by the table and luck.
--- `local key = weight:Generate(1)`
function Weight.Generate<T>(self: Weight<T>, luck: number?): keyof<T>
	luck = luck or DEFAULT_LUCK

	const totalWeight = self:GetTotalWeight(luck)
	assert(totalWeight > 0, `Weight table has no valid items (total weight is {totalWeight})`)

	const randomValue = CSPRNG.Random() * totalWeight
	local currentWeight = 0

	for item, weight in self :: any do
		if RESERVED_KEYS[item] or weight <= 0 then
			continue
		end

		currentWeight += computeLuckAdjustedWeight(weight, luck :: number, (self :: any)._intensity)

		if randomValue <= currentWeight then
			return item
		end
	end

	error("No item returned.")
end

return table.freeze({
	new = Weight.new,
	is = Weight.is,
})
