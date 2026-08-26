const Future = require("@framework/Future")

const RunService = game:GetService("RunService")

const IS_SERVER = RunService:IsServer()

--- Closing(self) - game:BindToClose; holds shutdown until every handler finishes (Await). Save player data here. Server only.
--- Doesn't fit the Method/Connect shape (needs to Await every handler before shutdown), so
--- this is a raw wiring function instead of an Extension.Lifecycle.
return function(modules: { any })
	if not IS_SERVER then
		return
	end

	game:BindToClose(function()
		local futures = {}

		for _, module in modules do
			local method = module.Closing
			if type(method) == "function" then
				table.insert(futures, Future.new(method, module))
			end
		end

		if #futures > 0 then
			Future.all(futures):Await()
		end
	end)
end
