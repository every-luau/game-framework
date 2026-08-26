const Extension = require("@framework/Extension")

const Players = game:GetService("Players")

--- PlayerRemoving(self, player)
return Extension.wrapSignal(Players.PlayerRemoving, "PlayerRemoving")
