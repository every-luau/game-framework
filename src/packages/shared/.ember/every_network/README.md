# Network

Network sends events and questions between the server and clients, checked and packed by a Schema

a value is checked when it is sent and again when it arrives, so a listener never gets one of the wrong shape. [Lync](https://github.com/Axp3cter/Lync) packs what is fired in a frame together

**[Documentation](https://every-luau.github.io/network)**

## Installation

```toml
[dependencies]
Network = { name = "every/network", version = "^0.0.1" }
Schema = { name = "every/schema", version = "^0.0.1" }
```

```sh
embr install
```

installs [Connection](https://every-luau.github.io/connection), [Future](https://every-luau.github.io/future), [Lync](https://github.com/Axp3cter/Lync), [Person](https://every-luau.github.io/person) and [Signal](https://every-luau.github.io/signal) with it

## How to read a definition

each line of a definition says four things, always in this order:

```lua
Aim = Network.unreliable(Schema.vector3()):timestamped():client(),
--    1. kind            2. value          3. option     4. who sends
```

| | Choices |
| --- | --- |
| 1. kind | [`Network.reliable`](https://every-luau.github.io/network#reliable), [`Network.unreliable`](https://every-luau.github.io/network#unreliable), [`Network.newest`](https://every-luau.github.io/network#newest) or [`Network.query`](https://every-luau.github.io/network#query) |
| 2. value | a [Schema](https://every-luau.github.io/schema), or nothing when there is no value to send |
| 3. option | [`:timestamped`](https://every-luau.github.io/network#timestamped) for an event, [`:set_timeout`](https://every-luau.github.io/network#set_timeout) for a query, or none |
| 4. who sends | `:client()` or `:server()`, always last |

## Quick start

define everything once, in a module that the server and the clients both require:

```lua
-- ReplicatedStorage/Remotes
local Network = require(ReplicatedStorage.Packages.Network)
local Schema = require(ReplicatedStorage.Packages.Schema)

return Network.define("Game", {
	SetVolume = Network.reliable(Schema.number(0, 1)):client(),
	Explosion = Network.unreliable(Schema.vector3()):server(),
	Buy = Network.query(Schema.string(1, 30), Schema.boolean()):client(),
})
```

then listen, and call [`Network.start`](https://every-luau.github.io/network#start) once on each side:

```lua
-- on the server
Remotes.SetVolume:connect(function(player, volume)
	print(player, volume)
end)

Remotes.Buy:on_invoke(function(player, item)
	return Shop.buy(player, item)
end)

Network.start()

Remotes.Explosion:fire_clients(Vector3.zero)
```

```lua
-- on a client
Remotes.Explosion:connect(function(position)
	print(position)
end)

Network.start()

Remotes.SetVolume:fire(0.5)
local bought = Remotes.Buy:call("Golden"):await()
```

## Pick a kind

| Kind | Use it for | What it does |
| --- | --- | --- |
| [`Network.reliable`](https://every-luau.github.io/network#reliable) | anything that matters: a click, a setting, a reward | always arrives, in order |
| [`Network.unreliable`](https://every-luau.github.io/network#unreliable) | effects: sparks, hits, sounds | can get lost or arrive out of order |
| [`Network.newest`](https://every-luau.github.io/network#newest) | a value that keeps changing: where a player aims | only sends the last value, and can get lost |
| [`Network.query`](https://every-luau.github.io/network#query) | a question that needs an answer: buy, claim | gives the answer as a [Future](https://every-luau.github.io/future) |

when in doubt, take `reliable`

## Pick who sends

`:client()` and `:server()` name the side that **sends**. the other side listens or answers

| | `:client()` | `:server()` |
| --- | --- | --- |
| an event is sent with | [`:fire`](https://every-luau.github.io/network/events#ClientEvent-fire) on a client | [`:fire_client`](https://every-luau.github.io/network/events#ServerEvent-fire_client), [`:fire_clients`](https://every-luau.github.io/network/events#ServerEvent-fire_clients) and others on the server |
| and received with | [`:connect`](https://every-luau.github.io/network/events#ClientEvent-connect) on the server | [`:connect`](https://every-luau.github.io/network/events#ServerEvent-connect) on a client |
| a query is asked with | [`:call`](https://every-luau.github.io/network/queries#ClientQuery-call) on a client | [`:call_client`](https://every-luau.github.io/network/queries#ServerQuery-call_client) on the server |
| and answered with | [`:on_invoke`](https://every-luau.github.io/network/queries#ClientQuery-on_invoke) on the server | [`:on_invoke`](https://every-luau.github.io/network/queries#ServerQuery-on_invoke) on a client |

## Options

an option goes before `:client()` or `:server()`

[`:timestamped`](https://every-luau.github.io/network#timestamped) gives the listener the time of the fire, as its last argument:

```lua
Shoot = Network.reliable(Schema.vector3()):timestamped():client(),

Remotes.Shoot:connect(function(player, target, sent)
	print(workspace:GetServerTimeNow() - sent) -- seconds since the client fired
end)
```

[`:set_timeout`](https://every-luau.github.io/network#set_timeout) changes how long a query waits for its answer, 10 seconds when not
set:

```lua
Buy = Network.query(Schema.string(1, 30), Schema.boolean()):set_timeout(3):client(),
```

## Start

`Network.start` runs once on each side, after everything is defined. it starts Lync for the whole game, so it replaces `Lync.start`, and libraries that use Lync, like Sync and Clock, have to be required before

## License

MIT
