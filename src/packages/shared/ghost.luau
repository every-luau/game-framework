local module = require("./.ember/every_ghost/src")
export type Future<T...> = module.Future<T...>
export type Observable<T> = module.Observable<T>
export type Person = module.Person
return module
