# Audio

Audio plays sounds in 2D or 3D with the audio objects of Roblox, with volume groups, fades and zones

build a sound once, then play it as many times as needed, in 2D or from a part. each sound is in a group, like `"music"` or `"sfx"`, with its own volume for the settings of a game. a zone plays a sound while the local player is in a place, and fades from one place to the next

**[Documentation](https://every-luau.github.io/libraries/audio)**

## Installation

```toml
[dependencies]
Audio = { name = "every/audio", version = "^0.0.1" }
```

```sh
embr install
```

installs [Signal](https://every-luau.github.io/libraries/signal) with it

## Sounds

there are two kinds, both on the client. a setter chain says how it sounds, and `:build()` gives the sound to keep and play

| | `Audio.sfx(id)` | `Audio.music(id)` |
| --- | --- | --- |
| for | a sound effect | a music or an ambience |
| with the others | plays over them | one at a time in its group, by priority |
| loops | no | yes |
| fades | no | 1 second |
| group | `"sfx"` | `"music"` |

```lua
local Audio = require(ReplicatedStorage.Packages.Audio)

local Click = Audio.sfx(123):set_volume(0.5):build()

-- a list of assets: each play takes one at random, at a pitch from 0.9 to 1.1
local Step = Audio.sfx({ 456, 457, 458 })
	:set_pitch(0.9, 1.1)
	:set_rolloff(5, 60) -- full volume up to 5 studs, silent at 60
	:build()

Click:play() -- 2D
Step:play_at(character.LeftFoot) -- 3D, follows the foot
Step:play_at(Vector3.new(0, 10, 0))
```

## Music

one music plays at a time: the highest priority, then the last one played. the others pause, then go on from where they were

```lua
local Theme = Audio.music(789):build()
local Boss = Audio.music(790):set_priority(10):build()

Theme:play()
local fight = Boss:play() -- the theme pauses
fight.ended:connect(function()
	print("the fight is over")
end)
fight:stop(2) -- fades out over 2 seconds, and the theme goes on
```

## Setters

every setter is optional

| setter | what it does |
| --- | --- |
| `set_volume(min, max?)` | the volume, 0 to 10, at random in the range when given a max |
| `set_pitch(min, max?)` | the pitch alone, 0.5 to 2: 2 is an octave up. at random in the range when given a max |
| `set_speed(min, max?)` | faster or slower, which moves the pitch with it |
| `set_loop(true)` | plays until stopped. a list of assets plays like a playlist |
| `set_region(start, finish?)` | plays only that part of the asset, in seconds |
| `set_loop_region(start, finish)` | loops that part, so an intro plays once and the chorus loops |
| `set_delay(seconds)` | waits before playing |
| `set_fade_in(seconds)` / `set_fade_out(seconds)` | fades when `play` and `stop` are not given one |
| `set_overlap(boolean)` | plays over the other sounds of its group, or takes turns with them |
| `set_priority(priority)` | which one plays when they take turns, 0 by default |
| `set_max_playing(count)` | the most plays of a built sound at once, the oldest stops |
| `set_group(name)` | the group, for the volume and the turns |
| `set_rolloff(min, max)` | in 3D, full volume up to `min` studs, silent at `max` |
| `set_echo(delay, feedback)` | repeats the sound |
| `set_reverb(decay)` | rings like a room or a cave |
| `set_distortion(level)` | a radio or a broken speaker |
| `set_equalizer(low, mid, high)` | raises or lowers the low, mid and high frequencies, in decibels |
| `set_tremolo(frequency, depth?)` | the volume rises and falls |
| `set_chorus(depth, rate)` / `set_flanger(depth, rate)` | doubled voices, a jet sweep |

## Volume

`Audio.set_group_volume` sets the volume of a group, playing or not. `"master"` multiplies every group

```lua
Audio.set_group_volume("music", 0.5)
Audio.set_group_volume("master", 0) -- mutes everything
```

## Zones

a zone plays its sound while the local player is in its area: a part, with its shape, the parts of a model or a folder, or anything with a `contains_point` method, like a `Region`. its music takes turns with the other music of its group, whether a zone or `play` started it. zones of different groups play together, like music and wind

```lua
local TownMusic = Audio.music(1001):set_group("music"):build()
local TavernMusic = Audio.music(1002):set_group("music"):build()
local Wind = Audio.music({ 2001, 2002 }):set_group("ambience"):build()

Audio.zone(workspace.Zones.Town):set_audio(TownMusic):set_fade(2):build()

-- inside the town, the tavern plays over it
local tavern = Audio.zone(workspace.Zones.Tavern)
	:set_audio(TavernMusic)
	:set_priority(1)
	:build()

-- a zone with no area is everywhere
Audio.zone():set_audio(Wind):build()

tavern.entered:connect(function()
	print("welcome to the tavern")
end)
```

## How it plays

Audio plays through `AudioPlayer`, `AudioEmitter`, `AudioListener` and `AudioDeviceOutput`, which Roblox recommends over `Sound` and `SoundGroup`. it makes one output and one listener on the camera, in an `AudioInteractionGroup` of its own, so 3D sounds play whatever `SoundService.DefaultListenerLocation` is, and no other listener hears them twice. a zone is checked against the character of the local player, or the camera without one

## License

MIT
