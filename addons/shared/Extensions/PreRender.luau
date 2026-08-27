const Extension = require("@addons/shared/Extension")

const RunService = game:GetService("RunService")

--- PreRender(self, deltaTime) - Each frame before rendering. Register on the client only.
return Extension.wrapSignal(RunService.PreRender, "PreRender", "Inline")
