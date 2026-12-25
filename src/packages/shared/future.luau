local module = require("./.ember/every_future/src")
export type Status = module.Status
export type Future<T...> = module.Future<T...>
return module
