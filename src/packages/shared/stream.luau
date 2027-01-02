local module = require("./.ember/every_stream/src")
export type Connection = module.Connection
export type Void = module.Void
export type SignalLike = module.SignalLike
export type Stream<T, Item = T, Absent = nil> = module.Stream<T, Item, Absent>
export type InstanceOf<S> = module.InstanceOf<S>
return module
