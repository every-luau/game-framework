local module = require("./.ember/every_ratelimit/src")
export type Limiter<K> = module.Limiter<K>
return module
