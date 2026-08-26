--[=[
	Every built-in Extension lifecycle, in one place:
	```lua
	local Extensions = require("@common/Extensions")
	Bootstrapper.wire(modules, Extensions.PlayerAdded)
	Bootstrapper.wire(modules, Extensions.OnOpen(myScreenGui))
	```
	Most are ready-to-wire Lifecycles. OnOpen/OnClose are factories - call them with the
	ScreenGui to wire against first.
]=]

return table.freeze({
	PlayerAdded = require("@common/Extensions/PlayerAdded"),
	PlayerRemoving = require("@common/Extensions/PlayerRemoving"),
	CharacterAdded = require("@common/Extensions/CharacterAdded"),
	CharacterRemoving = require("@common/Extensions/CharacterRemoving"),
	PreRender = require("@common/Extensions/PreRender"),
	PreAnimation = require("@common/Extensions/PreAnimation"),
	PreSimulation = require("@common/Extensions/PreSimulation"),
	PostSimulation = require("@common/Extensions/PostSimulation"),
	Heartbeat = require("@common/Extensions/Heartbeat"),
	Closing = require("@common/Extensions/Closing"),
	OnOpen = require("@common/Extensions/OnOpen"),
	OnClose = require("@common/Extensions/OnClose"),
})
