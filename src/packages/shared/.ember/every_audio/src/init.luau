--!strict
--[=[
	@class Audio
	@client

	Audio plays sounds in 2D or 3D with the audio objects of Roblox, with volume groups, fades and zones

	there are two kinds of sounds:

	- [Audio.sfx] is a sound effect. it plays over the others, as many times as
	  needed
	- [Audio.music] is a music. it loops, and one plays at a time: the one with the
	  highest priority. the others pause, then go on from where they were

	both give a [Builder], whose setters say how it sounds. [Builder:build] gives
	the `Audio`, the finished sound to keep and play

	```lua
	local Audio = require(path.to.Audio)

	local Click = Audio.sfx(123):set_volume(0.5):build()
	local Step = Audio.sfx({ 456, 789 }):set_pitch(0.9, 1.1):build()

	Click:play() -- in 2D
	Step:play_at(character.LeftFoot) -- in 3D, from a part or a position
	```

	each play gives an [AudioPlayback], to stop that play or know when it ends

	```lua
	local Theme = Audio.music(111):build()
	local Boss = Audio.music(222):set_priority(10):build()

	Theme:play()
	local fight = Boss:play() -- the theme pauses
	fight:stop() -- the theme goes on from where it was
	```

	each sound is in a group, `"sfx"` or `"music"` unless [Builder:set_group]
	gives another one, and [Audio.set_group_volume] sets the volume of a whole
	group, for the settings of a game. [Audio.zone] plays a sound while the local
	player is in a place

	```lua
	Audio.set_group_volume("music", 0.5)
	Audio.zone(workspace.Zones.Town):set_audio(Theme):build()
	```

	:::info
	Audio plays through AudioPlayer, AudioEmitter, AudioListener and
	AudioDeviceOutput, which Roblox recommends over Sound and SoundGroup. it
	makes its own listener on the camera, in an AudioInteractionGroup of its
	own, so 3D sounds play whatever `SoundService.DefaultListenerLocation` is
	:::
]=]

const mixer = require("@self/mixer")
const sound = require("@self/sound")
const types = require("@self/types")
const zone = require("@self/zone")

export type Where = types.Where
export type Area = types.Area
export type AudioPlayback = types.AudioPlayback
export type Audio = types.Audio
export type Builder = types.Builder
export type AudioZone = types.AudioZone
export type ZoneBuilder = types.ZoneBuilder

--[=[
	@within Audio
	@type Where BasePart | Attachment | Vector3

	where [Audio:play_at] plays a sound from
]=]

--[=[
	@within Audio
	@type Area BasePart | Model | Folder | { contains_point: (self, point: Vector3) -> boolean }

	the place of a zone: a part, with its shape (block, ball or cylinder), the
	parts of a model or a folder, kept up to date as parts come and go, or
	anything with a `contains_point` method, like a `Region`
]=]

--[=[
	@within Audio
	@function sfx
	@param assets string | number | { string | number } -- `"rbxassetid://123"`, `123`, or a list of them
	@return Builder
	@error "Audio.sfx takes an asset id or a list of them" -- an asset is not one

	returns a builder for a sound effect, in the group `"sfx"`. it plays over
	the other sounds, and over itself. with a list of assets, each play takes
	one at random, never the one played last

	```lua
	local Hit = Audio.sfx({ 101, 102, 103 }):set_speed(0.95, 1.05):build()
	Hit:play_at(workspace.Dummy.Head)
	```
]=]
const function sfx(assets: string | number | { string | number }): Builder
	return sound.new(assets, "sfx", "sfx", true)
end

--[=[
	@within Audio
	@function music
	@param assets string | number | { string | number } -- `"rbxassetid://123"`, `123`, or a list of them
	@return Builder
	@error "Audio.music takes an asset id or a list of them" -- an asset is not one

	returns a builder for a music, in the group `"music"`. it loops, fades in and
	out over 1 second, and takes turns with the other music of its group: the
	highest [Builder:set_priority] plays, and at the same priority the last one
	played. the others pause, then go on from where they were. with a list of
	assets, it plays one after the other like a playlist

	```lua
	local Lobby = Audio.music({ 201, 202, 203 }):set_volume(0.4):build()
	local Boss = Audio.music(204):set_priority(10):build()
	```
]=]
const function music(assets: string | number | { string | number }): Builder
	return sound.new(assets, "music", "music", false)
end

--[=[
	@within Audio
	@function zone
	@param area Area? -- nothing for a zone everywhere
	@return ZoneBuilder
	@error "Audio.zone takes" -- the area is not one

	returns a builder for a zone that plays its sound while the local player
	is in `area`. its music takes turns with the other music of its group, so
	with a higher priority a place inside another one plays over it. a zone with
	no area is everywhere, for what plays outside the others

	```lua
	local Wind = Audio.music(201):set_group("ambience"):build()
	local Cave = Audio.music(202):set_group("ambience"):build()

	Audio.zone():set_audio(Wind):build() -- everywhere
	Audio.zone(workspace.Zones.Cave):set_audio(Cave):set_priority(1):set_fade(3):build()
	```
]=]
const function new_zone(area: Area?): ZoneBuilder
	return zone.new(area)
end

--[=[
	@within Audio
	@function set_group_volume
	@param group string -- a group, or `"master"` for every sound
	@param volume number
	@error "set_group_volume takes" -- the group is not a name, or the volume is under 0

	sets the volume of every sound of `group`, playing or not, 1 by default.
	`"master"` multiplies every group

	```lua
	Audio.set_group_volume("music", settings.music_volume)
	Audio.set_group_volume("master", 0) -- mutes everything
	```
]=]
const function set_group_volume(group: string, volume: number)
	if type(group) ~= "string" or #group == 0 then
		error(`Audio.set_group_volume takes the name of a group, got {tostring(group)}`, 2)
	end

	if type(volume) ~= "number" or volume ~= volume or volume < 0 or volume == math.huge then
		error(`Audio.set_group_volume takes a volume of 0 or more, got {tostring(volume)}`, 2)
	end

	mixer.set_volume(group, volume)
end

--[=[
	@within Audio
	@function get_group_volume
	@param group string -- a group, or `"master"`
	@return number

	returns the volume of `group`, 1 unless [Audio.set_group_volume] changed it
]=]
const function get_group_volume(group: string): number
	return mixer.get_volume(group)
end

--[=[
	@within Audio
	@function is
	@param value any
	@return boolean

	returns whether `value` is a sound built with [Audio.sfx] or [Audio.music]
]=]
const function is(value: any): boolean
	return sound.is(value)
end

return table.freeze({
	sfx = sfx,
	music = music,
	zone = new_zone,
	set_group_volume = set_group_volume,
	get_group_volume = get_group_volume,
	is = is,
})
