local module = require("./.ember/every_feed/src")
export type Person = module.Person
export type Signal<T...> = module.Signal<T...>
export type FunMeter = module.FunMeter
export type ItemFeed = module.ItemFeed
export type Mood = module.Mood
export type FunSignals = module.FunSignals
export type Reasons = module.Reasons
export type MeterBuilder = module.MeterBuilder
export type FeedBuilder = module.FeedBuilder
return module
