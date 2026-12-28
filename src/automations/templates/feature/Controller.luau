--!strict

const __NAME__Interface = require("@features/__PLACE__/__NAME__/__NAME__Interface")
const __NAME__Network = require("@features/__PLACE__/__NAME__/__NAME__Network")

const __NAME__Controller = {}

function __NAME__Controller.init()
	__NAME__Network.Changed:connect(function(value)
		__NAME__Interface.text:set(value)
	end)

	__NAME__Interface.clicked:connect(function()
		__NAME__Network.Request:fire("Hello!")
	end)
end

function __NAME__Controller:start()
	__NAME__Interface.open:set(true)
end

return __NAME__Controller
