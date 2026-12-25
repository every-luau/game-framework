--!strict

const Network = require("@pkg/network")

--[=[
	@class Remotes

	opens the network once every feature has run its `init`, and before any
	runs its `start`

	both Loaders add it to Bootstrapper, which keeps it last with its priority.
	Lync carries Network, Sync, Clock and Tome, and starts once for the whole
	game, so nothing else calls `Network.start` or `Lync.start`
]=]
const Remotes = {
	priority = -math.huge,
}

function Remotes.init()
	Network.start()
end

return Remotes
