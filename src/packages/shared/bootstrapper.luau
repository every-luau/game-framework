local module = require("./.ember/every_bootstrapper/src")
export type Future<T...> = module.Future<T...>
export type Module = module.Module
export type Bootstrapper = module.Bootstrapper
return module
