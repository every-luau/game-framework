--!strict

const Players = game:GetService("Players")
const RunService = game:GetService("RunService")

const Signal = require("../packages/roblox/Signal")

const area = require("./area")
const playbacks = require("./playback")
const sounds = require("./sound")
const types = require("./types")

const CHECK_INTERVAL = 0.1

type ZoneBuilder = {
	_area: any,
	_sound: types.Audio?,
	_priority: number?,
	_fade: number,
	_built: boolean,
}

type ZoneSelf = {
	entered: Signal.Signal<()>,
	left: Signal.Signal<()>,
	_area: area.Area?,
	_sound: types.Audio,
	_priority: number?,
	_fade: number,
	_playback: types.AudioPlayback?,
	_inside: boolean,
	_alive: boolean,
}

const BuilderClass = {}
BuilderClass.__index = BuilderClass

const ZoneClass = {}
ZoneClass.__index = ZoneClass

const zones: { ZoneSelf } = {}

local heartbeat: RBXScriptConnection? = nil
local since_check = 0

const function is_number(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

const function check_open(self: ZoneBuilder, said: string)
	if self._built then
		error(`{said} comes before build, the zone is built already`, 3)
	end
end

const function where_player(): Vector3?
	const player = Players.LocalPlayer
	const character = if player then player.Character else nil

	if character then
		const root = character.PrimaryPart or character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			return root.Position
		end
	end

	const camera = workspace.CurrentCamera
	return if camera then camera.CFrame.Position else nil
end

const function stop_playing(self: ZoneSelf)
	const playback = self._playback
	self._playback = nil

	if playback then
		playback:stop(self._fade)
	end
end

const function step(delta: number)
	since_check += delta

	if since_check < CHECK_INTERVAL then
		return
	end

	since_check = 0

	const point = where_player()
	for _, zone in table.clone(zones) do
		if not zone._alive then
			continue
		end

		const zone_area = zone._area
		const inside = if zone_area == nil then true elseif point then zone_area.contains(point) else false

		if inside == zone._inside then
			continue
		end

		zone._inside = inside

		if inside then
			zone._playback = sounds.play_zone(zone._sound, zone._fade, zone._priority)
			zone.entered:fire()
		else
			stop_playing(zone)
			zone.left:fire()
		end
	end
end

const function check_now()
	since_check = CHECK_INTERVAL
	step(0)
end

--[=[
	@class AudioZone
	@client

	what [ZoneBuilder:build] gives: a place that plays its sound while the
	local player is in it, see [Audio.zone]
]=]

--[=[
	@within AudioZone
	@prop entered Signal<()>

	fires when the local player comes in
]=]

--[=[
	@within AudioZone
	@prop left Signal<()>

	fires when the local player goes out
]=]

--[=[
	@within AudioZone
	@method is_inside
	@return boolean

	returns whether the local player is in the zone. a zone with no area is
	always true
]=]
function ZoneClass.is_inside(self: ZoneSelf): boolean
	return self._inside
end

--[=[
	@within AudioZone
	@method is_playing
	@return boolean

	returns whether the sound of the zone is heard. false while another music
	of its group has the turn, and once a sound that is not looped ended
]=]
function ZoneClass.is_playing(self: ZoneSelf): boolean
	const playback = self._playback
	return playback ~= nil and playbacks.is_live(playback)
end

--[=[
	@within AudioZone
	@method destroy

	removes the zone: its sound fades out, the music it covered goes on,
	and its signals are disconnected
]=]
function ZoneClass.destroy(self: ZoneSelf)
	if not self._alive then
		return
	end

	self._alive = false

	const index = table.find(zones, self)
	if index then
		table.remove(zones, index)
	end

	const zone_area = self._area
	if zone_area then
		zone_area.destroy()
	end

	stop_playing(self)

	if self._inside then
		self._inside = false
		self.left:fire()
	end

	self.entered:destroy()
	self.left:destroy()

	if #zones == 0 and heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
end

const zone = {}

function zone.new(value: any): types.ZoneBuilder
	if value ~= nil and not area.is(value) then
		error(`Audio.zone takes a BasePart, a Model, a Folder, something with a contains_point method, or nothing, got a {typeof(value)}`, 3)
	end

	return setmetatable({
		_area = value,
		_sound = nil,
		_priority = nil,
		_fade = 1,
		_built = false,
	}, BuilderClass) :: any
end

function zone.is(value: any): boolean
	return type(value) == "table" and getmetatable(value) == ZoneClass
end

--[=[
	@within AudioZone
	@interface ZoneBuilder
	@client

	what [Audio.zone] returns. it needs a sound, then [ZoneBuilder:build]
	gives the [AudioZone]
]=]

--[=[
	@within AudioZone
	@category ZoneBuilder
	@method set_audio
	@param audio Audio
	@return ZoneBuilder
	@error "set_audio takes a sound" -- not a sound built with Audio.sfx or Audio.music

	the sound the zone plays, from the start each time the player comes in. an
	[Audio.music] takes turns with the other music of its group, from a zone or
	from [Audio:play]. an [Audio.sfx] plays over the rest, with
	[Builder:set_loop] to go on until the player leaves
]=]
function BuilderClass.set_audio(self: ZoneBuilder, audio: types.Audio): ZoneBuilder
	check_open(self, "set_audio")

	if not sounds.is(audio) then
		error(`set_audio takes a sound built with Audio.sfx or Audio.music, got a {typeof(audio)}`, 2)
	end

	self._sound = audio
	return self
end

--[=[
	@within AudioZone
	@category ZoneBuilder
	@method set_priority
	@param priority number
	@return ZoneBuilder

	the priority of the music while the zone plays it, the one of
	[Builder:set_priority] by default. a house in a town plays over it with a
	higher priority
]=]
function BuilderClass.set_priority(self: ZoneBuilder, priority: number): ZoneBuilder
	check_open(self, "set_priority")

	if not is_number(priority) then
		error(`set_priority takes a number, got {tostring(priority)}`, 2)
	end

	self._priority = priority
	return self
end

--[=[
	@within AudioZone
	@category ZoneBuilder
	@method set_fade
	@param seconds number
	@return ZoneBuilder

	how long the sound fades in when the zone starts playing, while the one
	before fades out, 1 by default
]=]
function BuilderClass.set_fade(self: ZoneBuilder, seconds: number): ZoneBuilder
	check_open(self, "set_fade")

	if not is_number(seconds) or seconds < 0 then
		error(`set_fade takes 0 seconds or more, got {tostring(seconds)}`, 2)
	end

	self._fade = seconds
	return self
end

--[=[
	@within AudioZone
	@category ZoneBuilder
	@method build
	@return AudioZone
	@client
	@error "build needs a sound" -- set_audio was not called
	@error "zones play on the client" -- called on the server

	gives the zone, which checks right away whether the player is in it
]=]
function BuilderClass.build(self: ZoneBuilder): types.AudioZone
	check_open(self, "build")

	if not RunService:IsClient() then
		error("zones play on the client, build them from a LocalScript", 2)
	end

	const built_sound = self._sound
	if built_sound == nil then
		error("build needs a sound, give it one with set_audio", 2)
	end

	self._built = true

	const made: ZoneSelf = {
		entered = Signal.new(),
		left = Signal.new(),
		_area = if self._area ~= nil then area.new(self._area) else nil,
		_sound = built_sound,
		_priority = self._priority,
		_fade = self._fade,
		_inside = false,
		_playback = nil,
		_alive = true,
	}

	setmetatable(made, ZoneClass)
	table.insert(zones, made)

	if heartbeat == nil then
		heartbeat = RunService.Heartbeat:Connect(step)
	end

	check_now()

	return made :: any
end

return zone
