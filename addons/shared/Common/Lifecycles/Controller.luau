const Lifecycle = require("@framework/Lifecycle")

export type Controller<T> = Lifecycle.Lifecycle<{ Closing: (self: Controller<T>) -> () } & T>

return Lifecycle
