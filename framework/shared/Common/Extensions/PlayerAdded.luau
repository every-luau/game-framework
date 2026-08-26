const Extension = require("@framework/Extension")

const Players = game:GetService("Players")

--- PlayerAdded(self, player) - Also fires once for each player already present when wired up.
return Extension.new(
	"PlayerAdded",
	function(fire)
		for _, player in Players:GetPlayers() do
			task.spawn(fire, player)
		end

		return Players.PlayerAdded:Connect(fire)
	end
)
