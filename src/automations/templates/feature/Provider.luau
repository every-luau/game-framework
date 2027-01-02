--!strict

const Provider = require("@addons/shared/provider")

const __NAME__Provider = {}
__NAME__Provider.__index = __NAME__Provider

function __NAME__Provider.on_init(self: __NAME__Provider)
end

function __NAME__Provider.on_loaded(self: __NAME__Provider)
end

export type __NAME__Provider = typeof(__NAME__Provider)
return Provider.new(__NAME__Provider, {}) :: __NAME__Provider
