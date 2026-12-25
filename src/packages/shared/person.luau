local module = require("./.ember/every_person/src")
export type Future<T...> = module.Future<T...>
export type Person = module.Person
return module
