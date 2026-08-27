--!strict

const Chief = require("@pkg/core")

local function onModule(_chief: Chief.Self, event: Chief.ModuleEvent, entry: Chief.Entry)
	if event ~= "Loaded" then
		return
	end

	local module = entry.Module
	const onInit = module.OnInit
	const onStart = module.OnStart

	if onInit ~= nil then
		assert(typeof(onInit) == "function", `{entry.Name}.OnInit must be a function`)
		assert(module.Init == nil or module.Init == onInit, `{entry.Name} defines both Init and OnInit`)
		module.Init = onInit
	end

	if onStart ~= nil then
		assert(typeof(onStart) == "function", `{entry.Name}.OnStart must be a function`)
		assert(module.Start == nil or module.Start == onStart, `{entry.Name} defines both Start and OnStart`)
		module.Start = onStart
	end
end

return table.freeze({
	Name = "LifecycleAliases",
	onModule = onModule,
}) :: Chief.Extension
