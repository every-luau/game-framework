--!strict

const Signal = require("../packages/roblox/Signal")

const effects = require("./effects")
const mixer = require("./mixer")
const types = require("./types")

const LOAD_TIMEOUT = 10

export type Settings = {
	_assets: { string },
	_group: string,
	_volume_min: number,
	_volume_max: number,
	_speed_min: number,
	_speed_max: number,
	_pitch_min: number,
	_pitch_max: number,
	_loop: boolean,
	_region: NumberRange?,
	_loop_region: NumberRange?,
	_delay: number,
	_fade_in: number,
	_fade_out: number,
	_max_playing: number?,
	_overlap: boolean,
	_priority: number,
	_rolloff: { [number]: number }?,
	_effects: { [string]: { [string]: any } },
}

export type Sound = Settings & {
	_playing: { PlaybackSelf },
	_chain: { effects.Effect },
}

type PlaybackSelf = {
	ended: Signal.Signal<()>,
	_sound: Sound,
	_player: AudioPlayer,
	_effects: { [string]: Instance },
	_owned: { Instance },
	_voice: mixer.Voice,
	_connections: { RBXScriptConnection },
	_loading: RBXScriptConnection?,
	_asset: number,
	_alive: boolean,
	_started: boolean,
	_stopping: boolean,
	_priority: number,
	_covered: boolean,
}

const PlaybackClass = {}
PlaybackClass.__index = PlaybackClass

const playback = {}

const turns: { [string]: { PlaybackSelf } } = {}

const function is_number(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function playback.check_fade(fade: any, said: string, level: number)
	if fade ~= nil and (not is_number(fade) or fade < 0) then
		error(`{said} takes a fade of 0 seconds or more, got {tostring(fade)}`, level + 1)
	end
end

const function random_between(min: number, max: number): number
	return min + math.random() * (max - min)
end

const function pick(sound: Sound, last: number): number
	const count = #sound._assets
	if count == 1 then
		return 1
	end

	local index = math.random(1, count - 1)
	if index >= last and last > 0 then
		index += 1
	end

	return index
end

const function cover(self: PlaybackSelf, fade: number)
	self._covered = true

	mixer.fade(self._voice, 0, fade, function()
		self._player:Stop()
	end)
end

const function uncover(self: PlaybackSelf, fade: number)
	self._covered = false
	const player = self._player

	if player.IsReady and not player.IsPlaying then
		player:Play()
	end

	mixer.fade(self._voice, 1, fade)
end

const function first_of(waiting: { PlaybackSelf }): PlaybackSelf?
	local first: PlaybackSelf? = nil
	for _, self in waiting do
		if first == nil or self._priority >= first._priority then
			first = self
		end
	end

	return first
end

const function take_turns(group: string, fade: number)
	const waiting = turns[group]
	if waiting == nil then
		return
	end

	const first = first_of(waiting)
	for _, self in table.clone(waiting) do
		if self == first and self._covered then
			uncover(self, fade)
		elseif self ~= first and not self._covered then
			cover(self, fade)
		end
	end
end

const function leave_turns(self: PlaybackSelf, fade: number)
	const group = self._sound._group
	const waiting = turns[group]
	const index = if waiting then table.find(waiting, self) else nil

	if index == nil then
		return
	end

	table.remove(waiting, index)

	if #waiting == 0 then
		turns[group] = nil
	end

	take_turns(group, fade)
end

const function end_playback(self: PlaybackSelf)
	if not self._alive then
		return
	end

	self._alive = false
	mixer.remove(self._voice)

	const playing = self._sound._playing
	const index = table.find(playing, self)

	if index then
		table.remove(playing, index)
	end

	const loading = self._loading
	if loading then
		loading:Disconnect()
		self._loading = nil
	end

	for _, connection in self._connections do
		connection:Disconnect()
	end

	for at = #self._owned, 1, -1 do
		self._owned[at]:Destroy()
	end

	leave_turns(self, self._sound._fade_out)

	self.ended:fire()
end

const function stop(self: PlaybackSelf, fade: number)
	if not self._alive or self._stopping then
		return
	end

	self._stopping = true
	const playing = self._sound._playing
	const index = table.find(playing, self)

	if index then
		table.remove(playing, index)
	end

	if not self._started then
		end_playback(self)

		return
	end

	leave_turns(self, fade)

	mixer.fade(self._voice, 0, fade, function()
		end_playback(self)
	end)
end

const function play_when_ready(self: PlaybackSelf)
	const player = self._player
	if player.IsReady then
		if not self._covered then
			player:Play()
		end

		return
	end

	const loading = player:GetPropertyChangedSignal("IsReady"):Connect(function()
		if player.IsReady and self._alive then
			const current = self._loading
			if current then
				current:Disconnect()
				self._loading = nil
			end

			if not self._covered then
				player:Play()
			end
		end
	end)

	self._loading = loading

	task.delay(LOAD_TIMEOUT, function()
		if self._loading == loading and self._alive then
			warn(`Audio could not load {player.Asset} in {LOAD_TIMEOUT} seconds, check the asset id and that the game may use it`)
			end_playback(self)
		end
	end)
end

const function start_asset(self: PlaybackSelf)
	const sound = self._sound
	const player = self._player
	self._asset = pick(sound, self._asset)

	player.Asset = sound._assets[self._asset]
	player.Looping = sound._loop and #sound._assets == 1
	player.PlaybackSpeed = random_between(sound._speed_min, sound._speed_max)

	if sound._region then
		player.PlaybackRegion = sound._region
	end

	if sound._loop_region then
		player.LoopRegion = sound._loop_region
	end

	const shifter = self._effects.AudioPitchShifter
	if shifter then
		(shifter :: AudioPitchShifter).Pitch = random_between(sound._pitch_min, sound._pitch_max)
	end

	play_when_ready(self)
end

const function begin(self: PlaybackSelf, fade: number)
	self._started = true
	mixer.add(self._voice)

	if self._sound._overlap then
		if fade > 0 then
			mixer.fade(self._voice, 1, fade)
		end

		start_asset(self)

		return
	end

	self._covered = true
	start_asset(self)

	const group = self._sound._group
	const waiting = turns[group] or {}

	turns[group] = waiting
	table.insert(waiting, self)

	take_turns(group, fade)
end

function playback.new(
	sound: Sound,
	player: AudioPlayer,
	made: { [string]: Instance },
	owned: { Instance },
	fade: number,
	zone_priority: number?
): types.AudioPlayback
	const voice: mixer.Voice = {
		volume = random_between(sound._volume_min, sound._volume_max),
		group = sound._group,
		fade = if fade > 0 or not sound._overlap then 0 else 1,
		target = 1,
		remaining = 0,
		apply = function(volume: number)
			player.Volume = volume
		end,
		faded = nil,
	}

	const self: PlaybackSelf = {
		ended = Signal.new(),
		_sound = sound,
		_player = player,
		_effects = made,
		_owned = owned,
		_voice = voice,
		_connections = {},
		_loading = nil,
		_asset = 0,
		_alive = true,
		_started = false,
		_stopping = false,
		_priority = zone_priority or sound._priority,
		_covered = false,
	}

	setmetatable(self :: any, PlaybackClass)

	table.insert(
		self._connections,
		player.Ended:Connect(function()
			if not self._alive then
				return
			end

			if sound._loop and not self._stopping then
				start_asset(self)
			else
				end_playback(self)
			end
		end)
	)

	table.insert(
		self._connections,
		owned[#owned].Destroying:Connect(function()
			end_playback(self)
		end)
	)

	const max = sound._max_playing

	if zone_priority == nil then
		table.insert(sound._playing, self)
	end

	if max and zone_priority == nil then
		while #sound._playing > max do
			stop(sound._playing[1], sound._fade_out)
		end
	end

	if sound._delay > 0 then
		task.delay(sound._delay, function()
			if self._alive then
				begin(self, fade)
			end
		end)
	else
		begin(self, fade)
	end

	return self :: any
end

function playback.is_live(value: any): boolean
	return value._alive and not value._stopping and not value._covered
end

--[=[
	@class AudioPlayback
	@client

	one play of an [Audio], from [Audio:play] or [Audio:play_at]. it ends on its
	own once the asset is over, unless the sound loops

	```lua
	local playback = Theme:play()
	playback:stop(2) -- fades out over 2 seconds
	```
]=]

--[=[
	@within AudioPlayback
	@prop ended Signal<()>

	fires once the playback is over: the asset ended, [AudioPlayback:stop] was
	called, or the part it played from was destroyed
]=]

--[=[
	@within AudioPlayback
	@method get_audio
	@return Audio

	returns the sound this is a play of
]=]
function PlaybackClass.get_audio(self: PlaybackSelf): types.Audio
	return self._sound :: any
end

--[=[
	@within AudioPlayback
	@method is_playing
	@return boolean

	returns whether it is not over yet, even while it waits for its delay or
	for its turn, see [AudioPlayback:is_covered]. false once
	[AudioPlayback.ended] fired
]=]
function PlaybackClass.is_playing(self: PlaybackSelf): boolean
	return self._alive
end

--[=[
	@within AudioPlayback
	@method is_covered
	@return boolean

	returns whether it is paused because another sound of its group has the
	turn, like the theme of a map during a boss fight. it goes on from where it
	was once that sound is over, see [Builder:set_overlap]
]=]
function PlaybackClass.is_covered(self: PlaybackSelf): boolean
	return self._alive and self._covered
end

--[=[
	@within AudioPlayback
	@method stop
	@param fade number? -- seconds to fade out, [Builder:set_fade_out] by default
	@error "stop takes a fade" -- the fade is not 0 seconds or more

	stops it, after fading out. does nothing once it ended
]=]
function PlaybackClass.stop(self: PlaybackSelf, fade: number?)
	playback.check_fade(fade, "stop", 2)
	stop(self, fade or self._sound._fade_out)
end

return playback
