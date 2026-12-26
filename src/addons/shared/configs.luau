--!strict
-- Written by `embr run cloud` from cloud.toml. Do not edit it.

const ConfigService = game:GetService("ConfigService")
const Players = game:GetService("Players")

-- Every value the game may read, with what it falls back to while Roblox has
-- not answered yet, is unreachable, or does not know the key.
const Defaults = {
	-- An example, you can delete it.
	Example = 100,
	-- Closes the game to everyone but the admins.
	Maintenance = false,
	-- What the players read during the maintenance.
	MaintenanceMessage = "The game is closed for maintenance. Come back soon!",
}

export type Key = keyof<typeof(Defaults)>

-- One overload per key, so `Configs.get("BossHealth")` has the type of its
-- default and a key that is not in cloud.toml is a type error.
type GetOverloads = ((key: "Example") -> typeof(Defaults["Example"])) & ((key: "Maintenance") -> typeof(Defaults["Maintenance"])) & ((key: "MaintenanceMessage") -> typeof(Defaults["MaintenanceMessage"]))
type ChangedOverloads = ((key: "Example", callback: (typeof(Defaults["Example"])) -> ()) -> () -> ()) & ((key: "Maintenance", callback: (typeof(Defaults["Maintenance"])) -> ()) -> () -> ()) & ((key: "MaintenanceMessage", callback: (typeof(Defaults["MaintenanceMessage"])) -> ()) -> () -> ())
type PlayerGetOverloads = ((self: PlayerAccessor, key: "Example") -> typeof(Defaults["Example"])) & ((self: PlayerAccessor, key: "Maintenance") -> typeof(Defaults["Maintenance"])) & ((self: PlayerAccessor, key: "MaintenanceMessage") -> typeof(Defaults["MaintenanceMessage"]))

type Listener = {
	Key: string,
	Callback: (unknown) -> (),
	Connection: RBXScriptConnection?,
}
type PlayerAccessor = { get: PlayerGetOverloads }

const RETRY_DELAY = 30

local sharedSnapshot: ConfigSnapshot? = nil
local sharedFailedAt: number? = nil
local listeners: { Listener } = {}
local playerSnapshots: { [Player]: ConfigSnapshot } = {}

local function fallback(key: string): unknown
	return (Defaults :: { [string]: unknown })[key]
end

local function readValue(snapshot: ConfigSnapshot?, key: string): unknown
	if snapshot then
		const value = snapshot:GetValue(key)

		if value ~= nil then
			return value
		end
	end

	return fallback(key)
end

local function watch(snapshot: ConfigSnapshot, listener: Listener)
	listener.Connection = snapshot:GetValueChangedSignal(listener.Key):Connect(function(value)
		listener.Callback(if value == nil then fallback(listener.Key) else value)
	end)
end

--- The one snapshot the whole server (or client) reads from. Fetched on first
--- use; a failed fetch backs off so a game with no Roblox connection does not
--- retry on every read.
local function getSharedSnapshot(): ConfigSnapshot?
	if sharedSnapshot then
		return sharedSnapshot
	end

	if sharedFailedAt and os.clock() - sharedFailedAt < RETRY_DELAY then
		return nil
	end

	const success, result = pcall(function()
		return ConfigService:GetConfigAsync()
	end)

	if not success then
		sharedFailedAt = os.clock()
		warn(`Configs: could not fetch the config snapshot, using defaults ({result})`)
		return nil
	end

	const snapshot = result :: ConfigSnapshot
	sharedSnapshot = snapshot

	snapshot.UpdateAvailable:Connect(function()
		snapshot:Refresh()
	end)

	for _, listener in listeners do
		watch(snapshot, listener)
	end

	return snapshot
end

local function getPlayerSnapshot(player: Player): ConfigSnapshot?
	const cached = playerSnapshots[player]

	if cached then
		return cached
	end

	const success, result = pcall(function()
		return ConfigService:GetConfigForPlayerAsync(player)
	end)

	if not success then
		warn(`Configs: could not fetch the config snapshot for {player.Name}, using defaults ({result})`)
		return nil
	end

	const snapshot = result :: ConfigSnapshot
	playerSnapshots[player] = snapshot

	snapshot.UpdateAvailable:Connect(function()
		snapshot:Refresh()
	end)

	return snapshot
end

Players.PlayerRemoving:Connect(function(player)
	playerSnapshots[player] = nil
end)

--- The current value of `key`, or its default when Roblox has nothing for it.
local function get(key: string): unknown
	return readValue(getSharedSnapshot(), key)
end

--- Calls `callback` with the current value right away, then again whenever it
--- changes. Returns a function that stops the calls.
local function changed(key: string, callback: (unknown) -> ()): () -> ()
	local listener: Listener = { Key = key, Callback = callback }
	const snapshot = getSharedSnapshot()

	table.insert(listeners, listener)

	if snapshot then
		watch(snapshot, listener)
	end

	callback(readValue(snapshot, key))

	return function()
		const index = table.find(listeners, listener)

		if index then
			table.remove(listeners, index)
		end

		if listener.Connection then
			listener.Connection:Disconnect()
			listener.Connection = nil
		end
	end
end

--- Values as `player` sees them, once conditions on the Creator Hub target
--- specific players. Server only.
local function forPlayer(player: Player): PlayerAccessor
	const accessor = {}

	function accessor.get(_self, key: string): unknown
		return readValue(getPlayerSnapshot(player), key)
	end

	return accessor :: any
end

return table.freeze({
	Defaults = table.freeze(Defaults),
	get = (get :: any) :: GetOverloads,
	changed = (changed :: any) :: ChangedOverloads,
	for_player = forPlayer,
})
