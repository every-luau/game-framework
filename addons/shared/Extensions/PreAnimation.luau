const Extension = require("@addons/shared/Extension")

const RunService = game:GetService("RunService")

--- PreAnimation(self, deltaTime) - Each frame before animations advance. Register on the client only.
return Extension.wrapSignal(RunService.PreAnimation, "PreAnimation", "Inline")
