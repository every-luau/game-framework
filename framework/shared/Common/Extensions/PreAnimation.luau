const Extension = require("@framework/Extension")

const RunService = game:GetService("RunService")

--- PreAnimation(self, deltaTime) - Each frame before animations advance. Inline. Client only.
if RunService:IsServer() then
	return nil
end

return Extension.wrapSignal(RunService.PreAnimation, "PreAnimation", true)
