const Lifecycle = require("@framework/Lifecycle")
const Void = require("@framework/Void")

export type Interface<T, U> = Lifecycle.Lifecycle<{
	OnInit: (self: Interface<T, U>, gui: U, void: Void.Void) -> (),
	OnStart: (self: Interface<T, U>, gui: U, void: Void.Void) -> (),
	OnOpen: (self: Interface<T, U>, gui: U, void: Void.Void) -> (),
	OnClose: (self: Interface<T, U>, gui: U, void: Void.Void) -> (),
} & T>

return Lifecycle
