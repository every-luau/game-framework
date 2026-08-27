const Extension = require("@addons/shared/Extension")

const RunService = game:GetService("RunService")

--- PostSimulation(self, deltaTime) - Each frame after physics simulation. Inline.
return Extension.wrapSignal(RunService.PostSimulation, "PostSimulation", "Inline")
