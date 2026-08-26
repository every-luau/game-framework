const Extension = require("@framework/Extension")

--- OnClose(self) - fires when `screenGui.Enabled` becomes false. Factory, like OnOpen.
--- `Bootstrapper.wire(modules, OnClose(myScreenGui))`
return function(screenGui: ScreenGui): Extension.Lifecycle
	return Extension.new(
		"OnClose",
		function(fire)
			return screenGui:GetPropertyChangedSignal("Enabled"):Connect(function()
				if not screenGui.Enabled then
					fire()
				end
			end)
		end
	)
end
