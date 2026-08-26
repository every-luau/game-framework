const Lifecycle = require("@framework/Lifecycle")

export type ClientTool<T> = Lifecycle.Lifecycle<{
	Equipped: (self: ClientTool<T>) -> (),
	Unequipped: (self: ClientTool<T>) -> (),
} & T>

return Lifecycle
