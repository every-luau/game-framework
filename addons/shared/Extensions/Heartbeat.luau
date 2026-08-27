const Extension = require("@addons/shared/Extension")

const RunService = game:GetService("RunService")

--- Heartbeat(self, deltaTime) - Legacy name for the same frame moment as PostSimulation; implement one or the other.
return Extension.wrapSignal(RunService.Heartbeat, "Heartbeat", "Inline")
