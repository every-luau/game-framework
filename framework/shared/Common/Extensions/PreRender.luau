const Extension = require("@framework/Extension")

const RunService = game:GetService("RunService")

--- PreRender(self, deltaTime) - Each frame before rendering. Inline. Client only.
if RunService:IsServer() then
	return nil
end

return Extension.wrapSignal(RunService.PreRender, "PreRender", true)
