--!strict

const Remotes = require("@features/__NAME__/__NAME__Remotes")

const __NAME__Controller = {}

function __NAME__Controller.init()
	Remotes.Changed:connect(function(_value)
	end)
end

function __NAME__Controller:start()
end

return __NAME__Controller
