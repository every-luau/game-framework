local module = require("./.ember/every_path/src")
export type Signal<T...> = module.Signal<T...>
export type PathCurve = module.PathCurve
export type Status = module.Status
export type Reason = module.Reason
export type Target = module.Target
export type Link = module.Link
export type Path = module.Path
return module
