--!nonstrict

--[=[
    @class Region

    Region was generated using modulify.
]=]

--[ Dependencies ]--
const Destroyable = require("@addons/shared/Destroyable")
const Signal = require("@addons/shared/Signal")
const Void = require("@addons/shared/Void")
const Volume = require("@addons/shared/Volume")

const CollectionService = game:GetService("CollectionService")
const Players = game:GetService("Players")

--[ Types ]--
type ContainmentMode = "Any" | "All"
export type Container = BasePart | Model | Folder

export type Region<T> = Destroyable.Destroyable & setmetatable<{
	Entered: Signal.Signal<T, BasePart>,
	Left: Signal.Signal<T, BasePart>,
	Stepped: Signal.Signal<>,
	GetResults: (self: Region<T>) -> { T },
	HasResult: (self: Region<T>, value: T) -> boolean,
	GetParts: (self: Region<T>) -> { BasePart },
	HasPart: (self: Region<T>, part: BasePart) -> boolean,
	ContainsPoint: (self: Region<T>, point: Vector3) -> boolean,
	ContainsRegion: (self: Region<T>, other: Volume.Volume | Region<any>) -> boolean,
	ContainsPart: (self: Region<T>, part: BasePart) -> boolean,
	ContainsParts: (self: Region<T>, parts: { BasePart }, mode: ContainmentMode) -> boolean,
	ContainsModel: (self: Region<T>, model: Model, mode: ContainmentMode) -> boolean,
	ContainsFolder: (self: Region<T>, folder: Folder, mode: ContainmentMode) -> boolean,
	SetPredicate: (self: Region<T>, fn: ((part: BasePart) -> boolean)?) -> Region<T>,
	SetRule: (self: Region<T>, fn: ((part: BasePart) -> T?)?) -> Region<T>,
	Where: (self: Region<T>, fn: ((value: T) -> boolean)?) -> Region<T>,
	SetOverlapParams: (self: Region<T>, params: OverlapParams) -> Region<T>,
	GetOverlapParams: (self: Region<T>) -> OverlapParams,
	SetCFrame: (self: Region<T>, cf: CFrame) -> Region<T>,
	SetSize: (self: Region<T>, size: Vector3) -> Region<T>,
	Observe: (self: Region<T>, fn: (value: T, void: Void.Void) -> ()) -> Signal.Connection,
	Toggle: (self: Region<T>, state: boolean?) -> Region<T>,
	Enable: (self: Region<T>) -> Region<T>,
	Disable: (self: Region<T>) -> Region<T>,
	Destroy: (self: Region<T>) -> (),
}, { __index: Region<T> }>

export type RegionBuilder<T> = setmetatable<{
	AttachTo: (self: RegionBuilder<T>, instance: Container) -> Region<T>,
	SetSize: (self: RegionBuilder<T>, size: Vector3) -> RegionBuilder<T>,
	SetCFrame: (self: RegionBuilder<T>, cframe: CFrame) -> RegionBuilder<T>,
	SetPosition: (self: RegionBuilder<T>, position: Vector3) -> RegionBuilder<T>,
	SetOrientation: (self: RegionBuilder<T>, orientation: CFrame) -> RegionBuilder<T>,
	SetPredicate: (self: RegionBuilder<T>, fn: (part: BasePart) -> boolean) -> RegionBuilder<T>,
	SetRule: (self: RegionBuilder<T>, fn: (part: BasePart) -> T?) -> RegionBuilder<T>,
	SetOverlapParams: (self: RegionBuilder<T>, params: OverlapParams) -> RegionBuilder<T>,
	Build: ((self: RegionBuilder<T>, preset: "Player") -> Region<Player>) & ((self: RegionBuilder<T>, preset: "LocalPlayer") -> Region<Player>) & ((self: RegionBuilder<T>, preset: "Tag", tag: string) -> Region<BasePart>),
}, { __index: RegionBuilder<T> }>

--[ Constants ]--
const Mode = table.freeze({
	Any = "Any" :: "Any",
	All = "All" :: "All",
})

const DEFAULT_RULE = function(basePart: BasePart)
	return basePart
end

const DEFAULT_PREDICATE = function(_: BasePart)
	return true
end

const _CHARACTER_PREDICATE = function(basePart: BasePart)
	return basePart.Parent ~= nil and basePart.Parent:FindFirstChildOfClass("Humanoid") ~= nil
end

const _PLAYER_RULE = function(basePart: BasePart): Player
	const character = basePart.Parent
	return Players:GetPlayerFromCharacter(character)
end

const _LOCAL_PLAYER_RULE = function(basePart: BasePart): Player
	const character = basePart.Parent
	return Players:GetPlayerFromCharacter(character)
end

--[ Region ]--
local Region = setmetatable({}, Destroyable)
Region.__index = Region
Region.Mode = Mode

function Region.is(value: unknown): boolean
	return type(value) == "table" and getmetatable(value) == Region
end

--[ RegionBuilder ]--
local RegionBuilder = {}
RegionBuilder.__index = RegionBuilder

function RegionBuilder.is(value: unknown): boolean
	return type(value) == "table" and getmetatable(value) == RegionBuilder
end

function RegionBuilder.new<T>(): RegionBuilder<T>
	local self = setmetatable({}, RegionBuilder) :: RegionBuilder<T>

	self._cframe = CFrame.identity
	self._size = Vector3.one
	self._predicate = DEFAULT_PREDICATE
	self._rule = DEFAULT_RULE
	self._overlapParams = OverlapParams.new()

	return self
end

function RegionBuilder.fromPart<T>(): RegionBuilder<T>
end

function RegionBuilder.fromModel<T>(): RegionBuilder<T>
end

function RegionBuilder.fromFolder<T>(): RegionBuilder<T>
end

function RegionBuilder.SetSize(self: RegionBuilder<any>, size: Vector3): RegionBuilder<any>
	self._size = size
	return self
end

function RegionBuilder.SetCFrame(self: RegionBuilder<any>, cframe: CFrame): RegionBuilder<any>
	self._cframe = cframe
	return self
end

function RegionBuilder.SetPosition(self: RegionBuilder<any>, position: Vector3): RegionBuilder<any>
	self._cframe = self._cframe - self._cframe.Position + position
	return self
end

function RegionBuilder.SetOrientation(self: RegionBuilder<any>, orientation: CFrame): RegionBuilder<any>
	self._cframe = CFrame.new(self._cframe.Position) * orientation.Rotation
	return self
end

function RegionBuilder.SetOverlapParams(self: RegionBuilder<any>, params: OverlapParams): RegionBuilder<any>
	self._overlapParams = params
	return self
end

function RegionBuilder.SetPreset(self: RegionBuilder<any>, preset: string, tag: string?): RegionBuilder<any>
	if preset == "Player" or preset == "LocalPlayer" then
		self._predicate = function(basePart: BasePart)
			return basePart.Parent ~= nil and basePart.Parent:FindFirstChildOfClass("Humanoid") ~= nil
		end

		self._rule = function(basePart: BasePart)
			const character = basePart.Parent :: Instance
			const player = Players:GetPlayerFromCharacter(character)

			if preset == "LocalPlayer" and player ~= Players.LocalPlayer then
				return nil
			end

			return player
		end
	elseif preset == "Tag" then
		assert(tag, 'SetPreset("Tag", ...) requires a tag name')

		self._predicate = function(basePart: BasePart)
			return CollectionService:HasTag(basePart, tag)
		end

		self._rule = DEFAULT_RULE
	end

	return self
end

function RegionBuilder.Build(self: RegionBuilder<any>): Region<any>
	const region = Region.new()

	-- TODO: Inserts metadatas

	return region
end

--[ Region constructors ]--
-- Declared after RegionBuilder because every one of them hands out a builder.
function Region.new<T>(): RegionBuilder<T>
	return RegionBuilder.new()
end

function Region.fromPart(part: BasePart): RegionBuilder<BasePart>
	return (RegionBuilder.new() :: RegionBuilder<any>):SetCFrame(part.CFrame):SetSize(part.Size)
end

function Region.fromModel(model: Model): RegionBuilder<BasePart>
	const cframe, size = model:GetBoundingBox()
	return (RegionBuilder.new() :: RegionBuilder<any>):SetCFrame(cframe):SetSize(size)
end

function Region.fromFolder(_folder: Folder): RegionBuilder<BasePart>
	return RegionBuilder.new()
end

return table.freeze({
	new = Region.new,
	fromPart = Region.fromPart,
	fromModel = Region.fromModel,
	fromFolder = Region.fromFolder,
	is = Region.is,
	Mode = Mode,
})
