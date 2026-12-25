# Thumb

Thumb puts touch buttons around the jump button, with cooldowns, that press the same actions as the keys

give it an action of [Input](https://every-luau.github.io/input) and the button presses it, so a dash is written once for the keyboard, the gamepad and the finger. it shows only to players on a touch screen, at the right size on phones and tablets

**[Documentation](https://every-luau.github.io/thumb)**

## Installation

```toml
[dependencies]
Thumb = { name = "every/thumb", version = "^0.0.1" }
```

```sh
embr install
```

installs [Signal](https://every-luau.github.io/signal) and [Void](https://every-luau.github.io/void) with it

## Usage

```lua
local Input = require(ReplicatedStorage.Packages.Input)
local Thumb = require(ReplicatedStorage.Packages.Thumb)

local dash = Input.new("Q", Enum.KeyCode.ButtonX)

local button = Thumb.new(dash)
	:set_icon("rbxassetid://123456")
	:set_slot(Thumb.Slot.Left)

-- the key, the gamepad and the finger all come here
dash.pressed:connect(function()
	if button:get_cooldown() == 0 then
		button:start_cooldown(3)
		do_dash()
	end
end)
```

```lua
-- false keeps the colors of the icon when the button is pressed
Thumb.new(potion):set_icon("rbxassetid://654321", false)

-- your own images for the button
Thumb.new(dash)
	:set_background("rbxassetid://111111")
	:set_pressed_background("rbxassetid://222222") -- or it gets darker

-- a tap turns it on, the next one off. placed and sized next to the jump button
Thumb.new(sprint)
	:set_toggle(true)
	:set_offset(Vector2.new(0.25, -0.8))
	:set_scale(0.5)

-- two dashes before the cooldown blocks it. the code of the action does not change
Thumb.new(dash):set_charges(2)

-- a number in the corner, a color, and a little vibration
Thumb.new(drink):set_count(3):set_color(Color3.fromRGB(255, 200, 60)):set_vibration(true)

-- without an action
local throw = Thumb.new():set_text("THROW"):set_slot(Thumb.Slot.Top)
throw.pressed:connect(start_charging)
throw.released:connect(function()
	launch(throw:get_drag(), throw:get_held_time()) -- where the finger slid, and for how long
end)

-- for a cutscene
Thumb.set_all_visible(false)

-- a button you made, which keeps its look and its place
Thumb.from(hud.Reload, reload)

button:set_enabled(false)
button:set_visible(false)
button:destroy()
```

## Good to know

- there are six slots around the jump button: `Left`, `TopLeft`, `Top`, and `FarLeft`, `FarTopLeft`, `FarTop` behind them. a button without a slot takes the first free one, and two buttons in the same slot is an error
- during a cooldown, a shade in the shape of the button comes down from top to bottom, with the seconds left on it
- a press lasts until the finger leaves the screen, even if it slides off the button, and ends on its own when the Roblox menu opens
- a cooldown stops the finger, not the keys, so check `get_cooldown` in the action, and check it again on the server
- the device emulator of Studio can say that the player uses a keyboard, which hides the buttons: call `set_touch_only(false)` while you test

## License

MIT
