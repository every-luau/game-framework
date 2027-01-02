--!strict

const Controller = require("@addons/client/controller")
const __NAME__Interface = require("@features/__FOLDER__/__NAME__Interface")

const __NAME__Controller = {}
__NAME__Controller.__index = __NAME__Controller

function __NAME__Controller.on_init(self: __NAME__Controller)
end

function __NAME__Controller.on_start(self: __NAME__Controller)
	__NAME__Interface:open()
end

export type __NAME__Controller = typeof(__NAME__Controller)
return Controller.new(__NAME__Controller, { "__NAME__Interface" }) :: __NAME__Controller
