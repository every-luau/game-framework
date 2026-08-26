--!strict
--- Server-only helpers. Never replicated: this folder mounts under
--- ServerScriptService, so requiring it from client code fails at build time.

return {
	isStudio = function(): boolean
		return game:GetService("RunService"):IsStudio()
	end,
}
