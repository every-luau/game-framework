const Lifecycle = require("@framework/Lifecycle")

export type Service<T> = Lifecycle.Lifecycle<{ Closing: (self: Service<T>) -> () } & T>

return Lifecycle
