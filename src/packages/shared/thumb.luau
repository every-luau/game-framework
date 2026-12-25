local module = require("./.ember/every_thumb/src")
export type Signal<T...> = module.Signal<T...>
export type Slot = module.Slot
export type Action = module.Action
export type Thumb = module.Thumb
return module
