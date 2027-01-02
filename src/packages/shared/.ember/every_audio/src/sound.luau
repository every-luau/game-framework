--!strict

const RunService = game:GetService("RunService")

const effects = require("./effects")
const graph = require("./graph")
const playback = require("./playback")
const types = require("./types")

const NO_END = 86400

type Settings = playback.Settings
type SoundSelf = playback.Sound
type Builder = Settings & { _built: boolean }

const BuilderClass = {}
BuilderClass.__index = BuilderClass

const SoundClass = {}
SoundClass.__index = SoundClass

const function is_number(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

const function check_open(self: Builder, said: string)
	if self._built then
		error(`{said} comes before build, the sound is built already`, 3)
	end
end

const function check_seconds(value: any, said: string)
	if not is_number(value) or value < 0 then
		error(`{said} takes 0 seconds or more, got {tostring(value)}`, 3)
	end
end

const function check_between(min: any, max: any, low: number, high: number, said: string): (number, number)
	const top = if max == nil then min else max
	if not is_number(min) or not is_number(top) or min < low or top > high or top < min then
		error(`{said} takes a value from {low} to {high}, and a max not under it, got {tostring(min)} and {tostring(max)}`, 3)
	end

	return min, top
end

const function check_client(said: string, level: number)
	if not RunService:IsClient() then
		error(`{said} plays on the client, call it from a LocalScript`, level + 1)
	end
end

const function asset_of(value: any): string?
	if type(value) == "number" and value > 0 and value % 1 == 0 then
		return `rbxassetid://{value}`
	elseif type(value) == "string" and #value > 0 then
		return value
	end

	return nil
end

const function play_flat(sound: SoundSelf, fade: number?, said: string, level: number): types.AudioPlayback
	check_client(said, level + 1)
	playback.check_fade(fade, said, level + 1)
	const player, made, owned = graph.flat(sound._chain)

	return playback.new(sound, player, made, owned, fade or sound._fade_in)
end

const function play_spatial(sound: SoundSelf, where: any, fade: number?, said: string, level: number): types.AudioPlayback
	check_client(said, level + 1)

	if
		typeof(where) ~= "Vector3"
		and not (typeof(where) == "Instance" and ((where :: Instance):IsA("BasePart") or (where :: Instance):IsA("Attachment")))
	then
		error(`{said} takes a BasePart, an Attachment or a Vector3, got a {typeof(where)}`, level + 1)
	end

	playback.check_fade(fade, said, level + 1)
	const player, made, owned = graph.spatial(where, sound._rolloff, sound._chain)

	return playback.new(sound, player, made, owned, fade or sound._fade_in)
end

--[=[
	@within Audio
	@method get_group
	@return string

	returns the group the sound plays in, see [Builder:set_group]
]=]
function SoundClass.get_group(self: SoundSelf): string
	return self._group
end

--[=[
	@within Audio
	@method play
	@param fade number? -- seconds to fade in, [Builder:set_fade_in] by default
	@return AudioPlayback
	@client
	@error "play plays on the client" -- called on the server
	@error "play takes a fade" -- the fade is not 0 seconds or more

	plays the sound in 2D, at the same volume wherever the camera is, for music
	and interfaces

	```lua
	Click:play()
	local theme = Theme:play(2) -- fades in over 2 seconds
	theme:stop(2)
	```
]=]
function SoundClass.play(self: SoundSelf, fade: number?): types.AudioPlayback
	return play_flat(self, fade, "play", 2)
end

--[=[
	@within Audio
	@method play_at
	@param where BasePart | Attachment | Vector3
	@param fade number? -- seconds to fade in, [Builder:set_fade_in] by default
	@return AudioPlayback
	@client
	@error "play_at plays on the client" -- called on the server
	@error "play_at takes a BasePart, an Attachment or a Vector3" -- `where` is none of them
	@error "play_at takes a fade" -- the fade is not 0 seconds or more

	plays the sound in 3D from `where`, louder the closer the camera is. on a
	part or an attachment it follows it, and ends when it is destroyed. a
	Vector3 is a fixed point in the world

	```lua
	Swing:play_at(character.RightHand)
	Bang:play_at(Vector3.new(0, 10, 0))
	```
]=]
function SoundClass.play_at(self: SoundSelf, where: types.Where, fade: number?): types.AudioPlayback
	return play_spatial(self, where, fade, "play_at", 2)
end

const sound = {}

function sound.new(assets: any, said: string, group: string, overlap: boolean): types.Builder
	const list: { string } = {}
	const given = if type(assets) == "table" then assets else { assets }

	for index, value in given do
		const asset = asset_of(value)
		if asset == nil or type(index) ~= "number" then
			error(`Audio.{said} takes an asset id or a list of them, like "rbxassetid://123" or 123, got {tostring(value)}`, 3)
		end

		table.insert(list, asset)
	end

	if #list == 0 then
		error(`Audio.{said} takes an asset id or a list of them, got an empty list`, 3)
	end

	const builder: Builder = {
		_assets = list,
		_group = group,
		_volume_min = 1,
		_volume_max = 1,
		_speed_min = 1,
		_speed_max = 1,
		_pitch_min = 1,
		_pitch_max = 1,
		_loop = not overlap,
		_region = nil,
		_loop_region = nil,
		_delay = 0,
		_fade_in = if overlap then 0 else 1,
		_fade_out = if overlap then 0 else 1,
		_max_playing = if overlap then nil else 1,
		_overlap = overlap,
		_priority = 0,
		_rolloff = nil,
		_effects = {},
		_built = false,
	}

	return setmetatable(builder, BuilderClass) :: any
end

function sound.play_zone(self: any, fade: number, priority: number?): types.AudioPlayback
	const player, made, owned = graph.flat(self._chain)
	return playback.new(self, player, made, owned, fade, priority or self._priority)
end

function sound.is(value: any): boolean
	return type(value) == "table" and getmetatable(value) == SoundClass
end

const function snapshot(self: Builder): SoundSelf
	const set = table.clone(self._effects)

	if self._pitch_min ~= 1 or self._pitch_max ~= 1 then
		set.AudioPitchShifter = {}
	end

	const made: SoundSelf = {
		_assets = table.freeze(table.clone(self._assets)),
		_group = self._group,
		_volume_min = self._volume_min,
		_volume_max = self._volume_max,
		_speed_min = self._speed_min,
		_speed_max = self._speed_max,
		_pitch_min = self._pitch_min,
		_pitch_max = self._pitch_max,
		_loop = self._loop,
		_region = self._region,
		_loop_region = self._loop_region,
		_delay = self._delay,
		_fade_in = self._fade_in,
		_fade_out = self._fade_out,
		_max_playing = self._max_playing,
		_overlap = self._overlap,
		_priority = self._priority,
		_rolloff = if self._rolloff then table.freeze(table.clone(self._rolloff)) else nil,
		_effects = table.freeze(set),
		_playing = {},
		_chain = effects.chain(set),
	}

	return setmetatable(made, SoundClass) :: any
end

const function set_effect(self: Builder, class: string, properties: { [string]: any }): Builder
	self._effects[class] = properties
	return self
end

--[=[
	@within Audio
	@interface Builder
	@client

	what [Audio.sfx] and [Audio.music] return. every setter is optional, and
	[Builder:build] gives the [Audio] to play

	- how it sounds: [Builder:set_volume], [Builder:set_pitch], [Builder:set_speed]
	- what plays: [Builder:set_loop], [Builder:set_region], [Builder:set_loop_region]
	- when it plays: [Builder:set_delay], [Builder:set_fade_in], [Builder:set_fade_out]
	- with other sounds: [Builder:set_group], [Builder:set_overlap],
	  [Builder:set_priority], [Builder:set_max_playing]
	- in 3D: [Builder:set_rolloff]
	- effects: [Builder:set_echo], [Builder:set_reverb], [Builder:set_distortion],
	  [Builder:set_equalizer], [Builder:set_tremolo], [Builder:set_chorus],
	  [Builder:set_flanger]

	```lua
	local Shot = Audio.sfx({ 101, 102 })
		:set_volume(0.8, 1)
		:set_pitch(0.9, 1.1)
		:set_rolloff(10, 200)
		:set_max_playing(4)
		:build()
	```
]=]

--[=[
	@within Audio
	@category Builder
	@method set_group
	@param group string
	@return Builder

	the group the sound plays in: `"sfx"` from [Audio.sfx], `"music"` from
	[Audio.music]. [Audio.set_group_volume]
	sets the volume of a group, like `"music"` or `"ui"`, for the settings of a game.
	the sounds of a group that do not overlap take turns, see
	[Builder:set_overlap]
]=]
function BuilderClass.set_group(self: Builder, group: string): Builder
	check_open(self, "set_group")

	if type(group) ~= "string" or #group == 0 or group == "master" then
		error(`set_group takes a name other than "master", got {tostring(group)}`, 2)
	end

	self._group = group
	return self
end

--[=[
	@within Audio
	@category Builder
	@method set_volume
	@param min number
	@param max number?
	@return Builder

	the volume, from 0 to 10, 1 by default, before the volume of its group.
	with a `max`, each play takes a volume at random from `min` to `max`
]=]
function BuilderClass.set_volume(self: Builder, min: number, max: number?): Builder
	check_open(self, "set_volume")
	self._volume_min, self._volume_max = check_between(min, max, 0, 10, "set_volume")

	return self
end

--[=[
	@within Audio
	@category Builder
	@method set_pitch
	@param min number
	@param max number?
	@return Builder

	the pitch, from 0.5 to 2, 1 by default, without changing the speed: 2 is an
	octave up, 0.5 an octave down. with a `max`, each play takes a pitch at
	random from `min` to `max`, so a sound played often does not repeat. it
	plays through an AudioPitchShifter

	```lua
	Audio.sfx(789):set_pitch(1.1, 1.3):build():play()
	```
]=]
function BuilderClass.set_pitch(self: Builder, min: number, max: number?): Builder
	check_open(self, "set_pitch")
	self._pitch_min, self._pitch_max = check_between(min, max, 0.5, 2, "set_pitch")

	return self
end

--[=[
	@within Audio
	@category Builder
	@method set_speed
	@param min number
	@param max number?
	@return Builder

	the playback speed, 1 by default, which moves the pitch with it like a
	record: 2 plays twice as fast and an octave up. with a `max`, each play
	takes a speed at random from `min` to `max`
]=]
function BuilderClass.set_speed(self: Builder, min: number, max: number?): Builder
	check_open(self, "set_speed")
	const top = if max == nil then min else max

	if not is_number(min) or not is_number(top) or min <= 0 or top < min then
		error(`set_speed takes a speed over 0, and a max not under it, got {tostring(min)} and {tostring(max)}`, 2)
	end

	self._speed_min, self._speed_max = min, top
	return self
end

--[=[
	@within Audio
	@category Builder
	@method set_loop
	@param loop boolean
	@return Builder

	plays the sound until it is stopped, which [Audio.music] does by default. a sound with a list of assets goes on
	with another one of them each time one ends, like a playlist
]=]
function BuilderClass.set_loop(self: Builder, loop: boolean): Builder
	check_open(self, "set_loop")

	if type(loop) ~= "boolean" then
		error(`set_loop takes a boolean, got a {typeof(loop)}`, 2)
	end

	self._loop = loop
	return self
end

--[=[
	@within Audio
	@category Builder
	@method set_region
	@param start number -- seconds into the asset
	@param finish number? -- seconds into the asset, its end by default
	@return Builder

	plays only the part of the asset from `start` to `finish`, like one sound
	cut out of a file holding several
]=]
function BuilderClass.set_region(self: Builder, start: number, finish: number?): Builder
	check_open(self, "set_region")
	check_seconds(start, "set_region")

	if finish ~= nil and (not is_number(finish) or finish <= start) then
		error(`set_region takes a finish after the start, got {tostring(start)} and {tostring(finish)}`, 2)
	end

	self._region = NumberRange.new(start, finish or NO_END)
	return self
end

--[=[
	@within Audio
	@category Builder
	@method set_loop_region
	@param start number -- seconds into the asset
	@param finish number -- seconds into the asset
	@return Builder

	with [Builder:set_loop], loops from `start` to `finish` once it gets
	there, so a song can play its intro once, then loop its chorus
]=]
function BuilderClass.set_loop_region(self: Builder, start: number, finish: number): Builder
	check_open(self, "set_loop_region")
	check_seconds(start, "set_loop_region")

	if not is_number(finish) or finish <= start then
		error(`set_loop_region takes a finish after the start, got {tostring(start)} and {tostring(finish)}`, 2)
	end

	self._loop_region = NumberRange.new(start, finish)
	return self
end

--[=[
	@within Audio
	@category Builder
	@method set_delay
	@param seconds number
	@return Builder

	waits `seconds` after each play before the sound starts, 0 by default,
	like thunder after the lightning
]=]
function BuilderClass.set_delay(self: Builder, seconds: number): Builder
	check_open(self, "set_delay")
	check_seconds(seconds, "set_delay")
	self._delay = seconds

	return self
end

--[=[
	@within Audio
	@category Builder
	@method set_fade_in
	@param seconds number
	@return Builder

	how long each play fades in when it is not given a fade. 0 by default, and 1
	for [Audio.music]
]=]
function BuilderClass.set_fade_in(self: Builder, seconds: number): Builder
	check_open(self, "set_fade_in")
	check_seconds(seconds, "set_fade_in")
	self._fade_in = seconds

	return self
end

--[=[
	@within Audio
	@category Builder
	@method set_fade_out
	@param seconds number
	@return Builder

	how long [AudioPlayback:stop] fades out when it is not given a fade, and a play
	pushed out by [Builder:set_max_playing]. 0 by default, and 1 for
	[Audio.music]
]=]
function BuilderClass.set_fade_out(self: Builder, seconds: number): Builder
	check_open(self, "set_fade_out")
	check_seconds(seconds, "set_fade_out")
	self._fade_out = seconds

	return self
end

--[=[
	@within Audio
	@category Builder
	@method set_max_playing
	@param count number
	@return Builder

	the most plays of a built sound heard at once: past it, the oldest one
	stops, like gunshots that would pile up. no limit by default, and 1 for
	[Audio.music], so playing it again starts it over
]=]
function BuilderClass.set_max_playing(self: Builder, count: number): Builder
	check_open(self, "set_max_playing")

	if not is_number(count) or count < 1 or count % 1 ~= 0 then
		error(`set_max_playing takes a whole number of 1 or more, got {tostring(count)}`, 2)
	end

	self._max_playing = count
	return self
end

--[=[
	@within Audio
	@category Builder
	@method set_overlap
	@param overlap boolean
	@return Builder

	whether it plays over the other sounds of its group. true for [Audio.sfx].
	false for [Audio.music]: the sounds of a group that do not overlap take
	turns. the one with the highest [Builder:set_priority] plays, and the others
	pause, then go on from where they were

	```lua
	-- the voice of a character, one line at a time
	local Hello = Audio.sfx(501):set_group("voice"):set_overlap(false):build()
	```
]=]
function BuilderClass.set_overlap(self: Builder, overlap: boolean): Builder
	check_open(self, "set_overlap")

	if type(overlap) ~= "boolean" then
		error(`set_overlap takes a boolean, got a {typeof(overlap)}`, 2)
	end

	self._overlap = overlap
	return self
end

--[=[
	@within Audio
	@category Builder
	@method set_priority
	@param priority number
	@return Builder

	which sound of a group plays when they take turns: the highest priority, 0
	by default, then the last one played. it changes nothing for a sound that
	overlaps, see [Builder:set_overlap]

	```lua
	local Theme = Audio.music(601):build()
	local Boss = Audio.music(602):set_priority(10):build()

	Theme:play()
	local fight = Boss:play() -- the theme pauses
	fight:stop() -- the theme goes on from where it was
	```
]=]
function BuilderClass.set_priority(self: Builder, priority: number): Builder
	check_open(self, "set_priority")

	if not is_number(priority) then
		error(`set_priority takes a number, got {tostring(priority)}`, 2)
	end

	self._priority = priority
	return self
end

--[=[
	@within Audio
	@category Builder
	@method set_rolloff
	@param min number -- studs heard at full volume
	@param max number -- studs where it is not heard anymore
	@return Builder

	how a sound played with [Audio:play_at] fades with distance: at full volume
	up to `min` studs, then down to nothing at `max`. without it, Roblox uses
	the default curve of an AudioEmitter
]=]
function BuilderClass.set_rolloff(self: Builder, min: number, max: number): Builder
	check_open(self, "set_rolloff")

	if not is_number(min) or not is_number(max) or min < 0 or max <= min then
		error(`set_rolloff takes a min of 0 or more and a max over it, got {tostring(min)} and {tostring(max)}`, 2)
	end

	const curve: { [number]: number } = { [min] = 1, [max] = 0 }

	if min > 0 then
		curve[0] = 1
	end

	self._rolloff = curve
	return self
end

--[=[
	@within Audio
	@category Builder
	@method set_echo
	@param delay number -- seconds between echoes, 0.001 to 5
	@param feedback number -- 0 for a single echo, up to 1 for echoes that never fade
	@return Builder

	repeats the sound, through an AudioEcho

	```lua
	Audio.sfx(301):set_echo(0.3, 0.4):build():play() -- a shout in a canyon
	```
]=]
function BuilderClass.set_echo(self: Builder, delay: number, feedback: number): Builder
	check_open(self, "set_echo")
	effects.check(delay, 0.001, 5, "set_echo", "delay")
	effects.check(feedback, 0, 1, "set_echo", "feedback")

	return set_effect(self, "AudioEcho", { DelayTime = delay, Feedback = feedback })
end

--[=[
	@within Audio
	@category Builder
	@method set_reverb
	@param decay number -- seconds the reverb takes to fade, 0.1 to 20
	@return Builder

	makes the sound ring like in a room, through an AudioReverb: a short decay
	for a room, a long one for a cave or a hall
]=]
function BuilderClass.set_reverb(self: Builder, decay: number): Builder
	check_open(self, "set_reverb")
	effects.check(decay, 0.1, 20, "set_reverb", "decay")

	return set_effect(self, "AudioReverb", { DecayTime = decay })
end

--[=[
	@within Audio
	@category Builder
	@method set_distortion
	@param level number -- 0 to 1
	@return Builder

	distorts the sound, through an AudioDistortion, like a radio or a broken
	speaker
]=]
function BuilderClass.set_distortion(self: Builder, level: number): Builder
	check_open(self, "set_distortion")
	effects.check(level, 0, 1, "set_distortion", "level")

	return set_effect(self, "AudioDistortion", { Level = level })
end

--[=[
	@within Audio
	@category Builder
	@method set_equalizer
	@param low number -- decibels, -80 to 10
	@param mid number -- decibels, -80 to 10
	@param high number -- decibels, -80 to 10
	@return Builder

	raises or lowers the low, middle and high frequencies, through an
	AudioEqualizer. 0 leaves a band as it is

	```lua
	Audio.sfx(401):set_equalizer(-80, 0, -80):build():play() -- a voice on a phone
	```
]=]
function BuilderClass.set_equalizer(self: Builder, low: number, mid: number, high: number): Builder
	check_open(self, "set_equalizer")
	effects.check(low, -80, 10, "set_equalizer", "low gain")
	effects.check(mid, -80, 10, "set_equalizer", "mid gain")
	effects.check(high, -80, 10, "set_equalizer", "high gain")

	return set_effect(self, "AudioEqualizer", { LowGain = low, MidGain = mid, HighGain = high })
end

--[=[
	@within Audio
	@category Builder
	@method set_tremolo
	@param frequency number -- times a second, 0.1 to 20
	@param depth number? -- 0 to 1, 1 by default
	@return Builder

	makes the volume rise and fall `frequency` times a second, through an
	AudioTremolo
]=]
function BuilderClass.set_tremolo(self: Builder, frequency: number, depth: number?): Builder
	check_open(self, "set_tremolo")
	effects.check(frequency, 0.1, 20, "set_tremolo", "frequency")
	effects.check(depth or 1, 0, 1, "set_tremolo", "depth")

	return set_effect(self, "AudioTremolo", { Frequency = frequency, Depth = depth or 1 })
end

--[=[
	@within Audio
	@category Builder
	@method set_chorus
	@param depth number -- 0 to 1, up to 100 ms between the copies
	@param rate number -- times a second the copies move, 0 to 20
	@return Builder

	plays slightly delayed copies of the sound with it, through an
	AudioChorus, so one voice sounds like several
]=]
function BuilderClass.set_chorus(self: Builder, depth: number, rate: number): Builder
	check_open(self, "set_chorus")
	effects.check(depth, 0, 1, "set_chorus", "depth")
	effects.check(rate, 0, 20, "set_chorus", "rate")

	return set_effect(self, "AudioChorus", { Depth = depth, Rate = rate })
end

--[=[
	@within Audio
	@category Builder
	@method set_flanger
	@param depth number -- 0.01 to 1, up to 10 ms of delay
	@param rate number -- times a second it sweeps, 0 to 20
	@return Builder

	sweeps the sound with a short delay of itself, through an AudioFlanger,
	for a jet or a sci-fi whoosh
]=]
function BuilderClass.set_flanger(self: Builder, depth: number, rate: number): Builder
	check_open(self, "set_flanger")
	effects.check(depth, 0.01, 1, "set_flanger", "depth")
	effects.check(rate, 0, 20, "set_flanger", "rate")

	return set_effect(self, "AudioFlanger", { Depth = depth, Rate = rate })
end

--[=[
	@within Audio
	@category Builder
	@method build
	@return Audio

	gives the sound, to play as many times as needed
]=]
function BuilderClass.build(self: Builder): types.Audio
	check_open(self, "build")
	self._built = true

	return snapshot(self) :: any
end

return sound
