local module = require("./.ember/every_clock/src")
export type Atom<T> = module.Atom<T>
export type Connection = module.Connection
export type Future<T...> = module.Future<T...>
export type Signal<T...> = module.Signal<T...>
export type Clock = module.Clock
return module
