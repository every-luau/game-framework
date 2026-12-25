local module = require("./.ember/every_signal/src")
export type Connection = module.Connection
export type Signal<T...> = module.Signal<T...>
return module
