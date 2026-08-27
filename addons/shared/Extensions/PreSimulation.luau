const Extension = require("@addons/shared/Extension")

const RunService = game:GetService("RunService")

--- PreSimulation(self, deltaTime) - Each frame before physics simulation. Inline.
return Extension.wrapSignal(RunService.PreSimulation, "PreSimulation", "Inline")
