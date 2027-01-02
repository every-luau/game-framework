--!strict

const Controller = require("@addons/client/controller")
const __NAME__Interface = require("@features/__PLACE__/__NAME__/__NAME__Interface")
const __NAME__Network = require("@features/__PLACE__/__NAME__/__NAME__Network")

const __NAME__Controller = {}
__NAME__Controller.__index = __NAME__Controller

function __NAME__Controller.on_init(self: __NAME__Controller)
	__NAME__Network.Changed:connect(function(value)
		__NAME__Interface.text:set(value)
	end)

	__NAME__Interface.clicked:connect(function()
		__NAME__Network.Request:fire("Hello!")
	end)
end

function __NAME__Controller.on_start(self: __NAME__Controller)
	__NAME__Interface:open()
end

export type __NAME__Controller = typeof(__NAME__Controller)
return Controller.new(__NAME__Controller, { "__NAME__Interface" }) :: __NAME__Controller
