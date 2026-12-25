local module = require("../../../every_sync/src")
export type Path = module.Path
export type ReplicationFilter = module.ReplicationFilter
export type ServerBuilder<Data = any, Tags = any, Actions = any> = module.ServerBuilder<Data, Tags, Actions>
export type Server<Data = any, Tags = any, Actions = any> = module.Server<Data, Tags, Actions>
export type Client<Data = any, Tags = any, Actions = any> = module.Client<Data, Tags, Actions>
export type Connection = module.Connection
export type Future<T...> = module.Future<T...>
return module
