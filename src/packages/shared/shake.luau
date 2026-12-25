local module = require("./.ember/every_shake/src")
export type Signal<T...> = module.Signal<T...>
export type Preset = module.Preset
export type Target = module.Target
export type ShakePlayback = module.ShakePlayback
export type Shake = module.Shake
export type Builder = module.Builder
return module
