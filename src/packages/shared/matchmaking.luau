local module = require("./.ember/every_matchmaking/src")
export type Future<T...> = module.Future<T...>
export type Person = module.Person
export type Signal<T...> = module.Signal<T...>
export type MatchQueue = module.MatchQueue
export type QueueTicket = module.QueueTicket
export type Status = module.Status
export type Match = module.Match
export type QueueInfo = module.QueueInfo
export type Builder = module.Builder
return module
