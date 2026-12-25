local module = require("./.ember/every_atom/src")
export type Connection = module.Connection
export type Stream<T> = module.Stream<T>
export type Atom<T> = module.Atom<T>
return module
