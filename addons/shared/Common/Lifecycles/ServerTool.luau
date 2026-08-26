const Lifecycle = require("@framework/Lifecycle")

export type ServerTool<T> = Lifecycle.Lifecycle<{
	Equipped: (self: ServerTool<T>) -> (),
	Unequipped: (self: ServerTool<T>) -> (),
} & T>

return Lifecycle
