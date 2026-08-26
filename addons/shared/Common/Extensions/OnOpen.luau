const Extension = require("@framework/Extension")

--- OnOpen(self) - fires when `screenGui.Enabled` becomes true (also once immediately if
--- already true when wired). Needs the ScreenGui explicitly, so this is a factory: call it
--- with the ScreenGui to get the Lifecycle.
--- `Bootstrapper.wire(modules, OnOpen(myScreenGui))`
return function(screenGui: ScreenGui): Extension.Lifecycle
	return Extension.new(
		"OnOpen",
		function(fire)
			if screenGui.Enabled then
				fire()
			end

			return screenGui:GetPropertyChangedSignal("Enabled"):Connect(function()
				if screenGui.Enabled then
					fire()
				end
			end)
		end
	)
end
