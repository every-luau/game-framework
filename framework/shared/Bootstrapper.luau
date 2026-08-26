--[=[
	Bootstrapper

	Loads and initializes ModuleScripts in bulk with filtering and priority ordering.

	Example:
	```lua
	Bootstrapper.new(script.Parent.Server, function(module)
		return module.Name:match("Service$")
	end):After(function(modules)
		Bootstrapper.call(modules, "OnInit"):Await()
		Bootstrapper.call(modules, "OnStart"):Await()
		Bootstrapper.wire(modules, Extensions.PlayerAdded)
	end)
	```
]=]

--[ Dependencies ]--
const Future = require("@framework/Future")
const Spawn = require("@framework/Spawn")

--[ Types ]--
export type Modules = { any }

export type Wire = ((modules: Modules) -> ...any) | {
	Method: string,
	Connect: (fire: (...any) -> ()) -> any,
	Inline: boolean?,
}

--[ Bootstrapper ]--
local Bootstrapper = {}

--[=[
	**Loads** every ModuleScript under the container(s), optionally filtered by a predicate.
	```luau
	Bootstrapper.new(folder, predicate):After(function(modules)
		-- Call and wire your methods here!
	end)
	```
]=]
function Bootstrapper.new(containers: Instance | { Instance }, predicate: ((module: Instance) -> boolean)?): Future.Future<Modules>
	local instances = if type(containers) == "table" then containers else { containers }

	return Future.new(function()
		local modules = {}
		for _, container in instances do
			for _, descendant in container:GetDescendants() do
				if not descendant:IsA("ModuleScript") then
					continue
				end

				if predicate and not predicate(descendant) then
					continue
				end

				table.insert(modules, descendant)
			end
		end

		local requireFutures = {}
		for _, moduleScript in modules do
			table.insert(
				requireFutures,
				Future.new(function()
					local result = require(moduleScript :: ModuleScript)
					if type(result) ~= "table" then
						return nil
					end

					result._instance = moduleScript
					return result
				end)
			)
		end

		local results = Future.all(requireFutures):Await()
		local requiredModules = {}

		for _, module in results do
			if module ~= nil then
				table.insert(requiredModules, module)
			end
		end

		table.sort(
			requiredModules,
			function(a, b)
				return (a._priority or 0) > (b._priority or 0)
			end
		)

		return requiredModules
	end)
end

--[=[
	**Calls** a named method on every module concurrently, returning a Future of the modules.
	```luau
	Bootstrapper.call(modules, "OnInit"):Await()
	```
]=]
function Bootstrapper.call(modules: Modules, methodName: string, ...: any): Future.Future<Modules>
	local args = { ... }

	return Future.new(function()
		local methodFutures = {}

		for _, module in modules do
			local method = module[methodName]

			if type(method) == "function" then
				table.insert(methodFutures, Future.new(method, module, table.unpack(args)))
			end
		end

		if #methodFutures > 0 then
			Future.all(methodFutures):Await()
		end

		return modules
	end)
end

--[=[
	**Runs** a raw wiring function, or an `Extension`-built Lifecycle descriptor, against the
	modules. For a Lifecycle, this is where the detection happens: it loops over `modules`,
	finds the ones defining `Method`, and calls them (spawned, unless `Inline` is set) whenever
	`Connect`'s `fire` runs.
	```luau
	Bootstrapper.wire(modules, Extensions.PlayerAdded):Await()
	```
]=]
function Bootstrapper.wire(modules: Modules, wire: Wire): Future.Future<Modules>
	return Future.new(function()
		if type(wire) == "function" then
			wire(modules)
		else
			local function fire(...: any)
				for _, module in modules do
					local method = module[wire.Method]
					if type(method) ~= "function" then
						continue
					end

					if wire.Inline then
						method(module, ...)
					else
						Spawn(method, module, ...)
					end
				end
			end

			wire.Connect(fire)
		end

		return modules
	end)
end

return table.freeze(Bootstrapper)
