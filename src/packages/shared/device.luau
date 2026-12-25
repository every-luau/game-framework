local module = require("./.ember/every_device/src")
export type Atom<T> = module.Atom<T>
export type Connection = module.Connection
export type Future<T...> = module.Future<T...>
export type Person = module.Person
export type Platform = module.Platform
export type Input = module.Input
export type Gamepad = module.Gamepad
export type Orientation = module.Orientation
export type Size = module.Size
export type Info = module.Info
return module
