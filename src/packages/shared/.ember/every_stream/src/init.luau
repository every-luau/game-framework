--[=[
	@class Stream

	Stream follows values over time and builds reactive code out of them

	a stream emits values to whatever listens to it. chain methods like
	[Stream:map], [Stream:filter] or [Stream:switch] to make new streams, then
	[Stream:listen] or [Stream:each] to use the values. nothing runs until
	something listens, and each listener runs the stream again from the start

	```lua
	local Stream = require(path.to.Stream)

	local health = Stream.character(player):child("Humanoid"):property("Health")
	local connection = health:listen(print)
	connection:disconnect()
	```

	to hold a value you set, use [Atom], which is a stream too. to follow a
	set of things that come and go, like the players in the game or the parts
	with a tag, use [Observable]. to build instances whose properties are
	streams, use [Design]

	:::info
	streams are typed from the instances luau-lsp knows, which come from the
	sourcemap: with strict DataModel types,
	`Stream.child(StarterGui, "Shop"):child("Buy"):property("Text")` is a
	`Stream<string?>`, and a name that isn't there is an error. give the class
	of what only exists in the game: `:child("Sword", "Tool")`. a name alone is
	enough for [Stream.descendant] when the sourcemap gives each instance a `*`
	child, whose class has a field for each name below, as game-framework does.
	annotate the
	parameter of a [Stream:map] to complete it, and the result of
	[Stream.combine], which Luau can't type
	:::

	Credits: [Serokai](https://github.com/serokai)
]=]

const core = require("@self/core")
require("@self/operators")

const sources = require("@self/sources")
const instances = require("@self/instances")
const stream_types = require("@self/types")

export type Connection = stream_types.Connection
export type Void = stream_types.Void
export type SignalLike = stream_types.SignalLike
export type Stream<T, Item = T, Absent = nil> = stream_types.Stream<T, Item, Absent>
export type InstanceOf<S> = stream_types.InstanceOf<S>

table.freeze(core.methods)

return table.freeze({
	new = core.new,
	is = core.is,
	of = sources.of,
	never = sources.never,
	from = sources.from,
	signal = sources.signal,
	property = (sources.property :: any) :: stream_types.PropertyOf,
	attribute = sources.attribute,
	merge = sources.merge,
	race = sources.race,
	combine = sources.combine,
	combine_table = sources.combine_table,
	character = (instances.character :: any) :: (player: Player) -> stream_types.Character,
	child = (instances.child :: any) :: stream_types.ChildOf,
	descendant = (instances.descendant :: any) :: stream_types.DescendantOf,
})
