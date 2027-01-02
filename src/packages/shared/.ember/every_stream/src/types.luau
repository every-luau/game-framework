const Connection = require("../packages/roblox/Connection")
const Void = require("../packages/roblox/Void")

const classes = require("./classes")

export type Connection = Connection.Connection
export type Void = Void.Void

--[=[
	@within Stream
	@type SignalLike RBXScriptSignal | { Connect: (self, (...any) -> ()) -> any } | { connect: (self, (...any) -> ()) -> any }

	what [Stream.signal] can follow: an RBXScriptSignal, a [Signal], or a table
	whose `Connect` or `connect` method returns something with a `Disconnect`,
	`disconnect`, `Destroy` or `destroy` method
]=]
export type SignalLike = RBXScriptSignal | { Connect: (any, (...any) -> ()) -> any } | { connect: (any, (...any) -> ()) -> any }

type Classes = classes.Classes

type Of<S> = index<S, "_value">
type Item<S> = index<S, "_item">
type Absent<S> = index<S, "_absent">

--[ SIGNATURES ]--

const function map<S, U>(_self: S, _transform: (value: Of<S>) -> U): Stream<U>
	return nil :: any
end

const function default<S, U>(_self: S, _fallback: U): Stream<Item<S> | U, Item<S> | U, never>
	return nil :: any
end

const function skip_nil<S>(_self: S): Stream<Item<S>, Item<S>, never>
	return nil :: any
end

const function switch<S, U>(_self: S, _project: (value: Of<S>) -> Stream<U>?): Stream<U>
	return nil :: any
end

const function scan<S, U>(_self: S, _reducer: (accumulator: U, value: Of<S>) -> U, _seed: U): Stream<U>
	return nil :: any
end

const function with<S, O, U>(_self: S, _other: O, _combine: (value: Of<S>, other: Of<O>) -> U): Stream<U>
	return nil :: any
end

const function edge<S, U>(_self: S, _value: U): Stream<Of<S> | U>
	return nil :: any
end

const function buffer<S>(_self: S, _amount: number): Stream<{ Of<S> }>
	return nil :: any
end

const function property<S, K>(_self: S, _name: K | ""): Stream<index<Item<S>, K> | Absent<S>, index<Item<S>, K>, Absent<S>>
	return nil :: any
end

const function attribute<S>(_self: S, _name: string): Stream<any>
	return nil :: any
end

const function named<S, K>(_self: S, _name: K | ""): Stream<index<Item<S>, K>?, index<Item<S>, K> & Instance, nil>
	return nil :: any
end

const function humanoid<S>(_self: S, _name: "Humanoid"): Stream<Humanoid?, Humanoid, nil>
	return nil :: any
end

const function root_part<S>(_self: S, _name: "HumanoidRootPart"): Stream<BasePart?, BasePart, nil>
	return nil :: any
end

const function classed<S, C>(_self: S, _name: string, _class_name: C | ""): Stream<index<Classes, C>?, index<Classes, C>, nil>
	return nil :: any
end

const function below<S, K>(_self: S, _name: K | ""): Stream<index<index<Item<S>, "*">, K>?, index<index<Item<S>, "*">, K> & Instance, nil>
	return nil :: any
end

--[ STREAM ]--

--[=[
	`T` is what the stream emits. the two others are for the methods that go from an
	instance to another: `Item` is the value when there is one, and `Absent` is nil when the
	stream can emit nil
]=]
export type Stream<T, Item = T, Absent = nil> = {
	read _value: T,
	read _item: Item,
	read _absent: Absent,

	read listen: (self: any, listener: (value: T) -> ()) -> Connection,
	read each: (self: any, callback: (value: T, void: Void) -> (), predicate: ((value: T) -> boolean)?) -> Connection,
	read wait: (self: any) -> T,
	read use: (self: any, operator: (stream: Stream<T, Item, Absent>) -> any) -> any,
	read destroy: (self: any) -> (),

	read map: typeof(map),
	read filter: (self: any, predicate: (value: T) -> boolean) -> Stream<T, Item, Absent>,
	read tap: (self: any, callback: (value: T) -> ()) -> Stream<T, Item, Absent>,
	read changed: (self: any, equals: ((last: T, new: T) -> boolean)?) -> Stream<T, Item, Absent>,
	read switch: typeof(switch),
	read default: typeof(default),
	read skip_nil: typeof(skip_nil),
	read take: (self: any, count: number) -> Stream<T, Item, Absent>,
	read skip: (self: any, count: number) -> Stream<T, Item, Absent>,
	read take_while: (self: any, predicate: (value: T) -> boolean) -> Stream<T, Item, Absent>,
	read skip_while: (self: any, predicate: (value: T) -> boolean) -> Stream<T, Item, Absent>,
	read scan: typeof(scan),
	read start_with: typeof(edge),
	read end_with: typeof(edge),
	read with: typeof(with),
	read after: (self: any, seconds: number) -> Stream<T, Item, Absent>,
	read debounce: (self: any, seconds: number) -> Stream<T, Item, Absent>,
	read throttle: (self: any, seconds: number) -> Stream<T, Item, Absent>,
	read buffer: typeof(buffer),
	read buffer_time: typeof(buffer),
	read catch: (self: any, label: string) -> Stream<T, Item, Absent>,

	read property: typeof(property),
	read attribute: typeof(attribute),
	read child: typeof(classed) & typeof(humanoid) & typeof(root_part) & typeof(named),
	read descendant: typeof(classed) & typeof(humanoid) & typeof(root_part) & typeof(below),
}

--[ FUNCTIONS ]--

const function property_of<T, K>(_instance: T, _name: K | ""): Stream<index<T, K>, index<T, K>, never>
	return nil :: any
end

const function child_of<T, K>(_parent: T, _name: K | ""): Stream<index<T, K>?, index<T, K> & Instance, nil>
	return nil :: any
end

const function below_of<T, K>(_root: T, _name: K | ""): Stream<index<index<T, "*">, K>?, index<index<T, "*">, K> & Instance, nil>
	return nil :: any
end

--[=[
	@within Stream
	@type InstanceOf<S> Instance

	the type of what a stream emits, without nil

	```lua
	local door = Stream.child(workspace, "Door")
	type Door = Stream.InstanceOf<typeof(door)>
	```
]=]
export type InstanceOf<S> = Item<S>

export type Character = Stream<Model?, Model, nil>
export type PropertyOf = typeof(property_of)
export type ChildOf = typeof(classed) & typeof(humanoid) & typeof(root_part) & typeof(child_of)
export type DescendantOf = typeof(classed) & typeof(humanoid) & typeof(root_part) & typeof(below_of)

return nil
