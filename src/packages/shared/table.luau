local module = require("./.ember/every_table/src")
export type Array<T> = module.Array<T>
export type Dictionary<K, V> = module.Dictionary<K, V>
export type Set<T> = module.Set<T>
export type Entry<K, V> = module.Entry<K, V>
export type ReprOptions = module.ReprOptions
export type WeakMode = module.WeakMode
export type Kind = module.Kind
return module
