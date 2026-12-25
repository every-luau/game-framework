local module = require("./.ember/every_network/src")
export type Person = module.Person
export type Connection = module.Connection
export type Future<T...> = module.Future<T...>
export type Group = module.Group
export type EventDraft<T> = module.EventDraft<T>
export type ClientEvent<T> = module.ClientEvent<T>
export type ServerEvent<T> = module.ServerEvent<T>
export type QueryDraft<Q, R> = module.QueryDraft<Q, R>
export type ClientQuery<Q, R> = module.ClientQuery<Q, R>
export type ServerQuery<Q, R> = module.ServerQuery<Q, R>
return module
