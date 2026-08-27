--[=[
	Every project lifecycle descriptor, in one place:
	```lua
	local Extensions = require("@addons/shared/Extensions")
	Lifecycles.new({
		Extensions.PlayerAdded,
		Extensions.OnOpen(myScreenGui),
	})
	```
	OnOpen/OnClose are factories: call them with the ScreenGui before passing them to
	`Lifecycles.new`.
]=]

return table.freeze({
	PlayerAdded = require("@addons/shared/Extensions/PlayerAdded"),
	PlayerRemoving = require("@addons/shared/Extensions/PlayerRemoving"),
	CharacterAdded = require("@addons/shared/Extensions/CharacterAdded"),
	CharacterRemoving = require("@addons/shared/Extensions/CharacterRemoving"),
	PreRender = require("@addons/shared/Extensions/PreRender"),
	PreAnimation = require("@addons/shared/Extensions/PreAnimation"),
	PreSimulation = require("@addons/shared/Extensions/PreSimulation"),
	PostSimulation = require("@addons/shared/Extensions/PostSimulation"),
	Heartbeat = require("@addons/shared/Extensions/Heartbeat"),
	Closing = require("@addons/shared/Extensions/Closing"),
	OnOpen = require("@addons/shared/Extensions/OnOpen"),
	OnClose = require("@addons/shared/Extensions/OnClose"),
})
