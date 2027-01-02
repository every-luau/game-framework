--!strict

const LogService = game:GetService("LogService")
const Players = game:GetService("Players")
const RunService = game:GetService("RunService")
const Stats = game:GetService("Stats")

const Admin = require("@addons/server/admin")
const Service = require("@addons/server/service")
const DebugNetwork = require("@addons/shared/debug_network")
const Network = require("@pkg/network")
const Ratelimit = require("@pkg/ratelimit")

--[ CONSTANTS ]--

const INTERVAL = 0.5
const LOGS_PER_SECOND = 20
const RECENT_ERRORS = 5
const NAME_LENGTH = 60
const TEXT_LENGTH = 200

const LOG_TONES: { [Enum.MessageType]: DebugNetwork.Tone } = {
	[Enum.MessageType.MessageError] = "error",
	[Enum.MessageType.MessageWarning] = "warn",
}

--[ TYPES ]--

export type Fields = { [string]: any }
export type Callbacks = { [string]: (player: Player) -> string? }

export type WatchOptions = { tone: DebugNetwork.Tone?, buttons: Callbacks? }

export type GraphOptions = {
	tone: DebugNetwork.Tone?,
	unit: string?,
	range: { number }?,
	warnAt: number?,
	failAt: number?,
	warnBelow: number?,
	failBelow: number?,
}

export type Watch = { disconnect: (self: Watch) -> () }

export type Graph = {
	push: (self: Graph, value: number) -> (),
	remove: (self: Graph) -> (),
}

type Row = {
	key: string,
	tone: DebugNetwork.Tone,
	fields: Fields,
	callbacks: Callbacks,
	names: { string },
}

--[=[
	@class ServerDebug
	@server

	puts what happens on the server on the debug screen of the admins. the client
	half has the same functions, see [Debug]

	```lua
	const Debug = require("@addons/server/debug")

	Debug.watch("shop", {
		stock = function()
			return #items
		end,
	})

	Debug.buttons("shop.actions", {
		restock = function(player)
			ShopService.restock()
			return `restocked by {player.Name}`
		end,
	})

	Debug.trace("shop", "sold", { item = "sword" })
	```

	the server only works out a row while an admin looks at it, and checks who
	presses a button. [Admin.can_debug] says who that is
]=]
const Debug = {}

--[ INTERNAL ]--

const rows: { [string]: Row } = {}
const order: { string } = {}
const graphs: { [string]: DebugNetwork.Graph } = {}
const graph_order: { string } = {}

const can_ask = Ratelimit(5, 10)
const can_watch = Ratelimit(10, 10)
const can_press = Ratelimit(10, 5)
const can_log = Ratelimit(LOGS_PER_SECOND, 1)

local viewers: Network.Group
local is_sending = false
local frames = 0

const function cut(value: any, length: number): string
	local text = string.sub(tostring(value), 1, length)
	for _ = 1, 3 do
		if utf8.len(text) then
			break
		end

		text = string.sub(text, 1, -2)
	end

	return text
end

const function read(fields: Fields?): { [string]: string }
	const texts: { [string]: string } = {}
	for name, value in fields or {} do
		if type(value) == "function" then
			const ok, result = pcall(value)
			value = if ok then result else "err"
		end

		if value ~= nil then
			texts[cut(name, NAME_LENGTH)] = cut(value, TEXT_LENGTH)
		end
	end

	return texts
end

const function entry_of(tone: DebugNetwork.Tone, scope: string, action: string, fields: Fields?): DebugNetwork.Entry
	return {
		tone = tone,
		scope = cut(scope, NAME_LENGTH),
		action = cut(if action == "" then "-" else action, TEXT_LENGTH),
		fields = read(fields),
	}
end

const function log(tone: DebugNetwork.Tone, scope: string, action: string, fields: Fields?)
	if viewers and viewers:size() > 0 and can_log("log") then
		DebugNetwork.Log:fire_client(viewers, entry_of(tone, scope, action, fields))
	end
end

const function first_line(message: string): string
	return string.match(message, "^[^\r\n]*") or ""
end

const function send_recent_errors(player: Player)
	const errors = {}
	for _, message in LogService:GetLogHistory() do
		if message.messageType == Enum.MessageType.MessageError then
			table.insert(errors, first_line(message.message))
		end
	end

	for index = math.max(1, #errors - RECENT_ERRORS + 1), #errors do
		DebugNetwork.Log:fire_client(player, entry_of("error", "server", errors[index]))
	end
end

const function snapshot(): {
	rows: { DebugNetwork.Row },
	graphs: { DebugNetwork.Graph },
}
	const sent_rows: { DebugNetwork.Row } = {}
	for _, key in order do
		const row = rows[key]
		table.insert(sent_rows, { key = key, tone = row.tone, fields = read(row.fields), buttons = row.names })
	end

	const sent_graphs: { DebugNetwork.Graph } = {}
	for _, name in graph_order do
		table.insert(sent_graphs, graphs[name])
	end

	return { rows = sent_rows, graphs = sent_graphs }
end

const function send_while_watched()
	if is_sending then
		return
	end

	is_sending = true

	const fps = Debug.graph("server fps", { unit = "fps", warnBelow = 50, failBelow = 30 })
	const memory = Debug.graph("server mem", { unit = "mb", warnAt = 4000, failAt = 6000 })
	const counting = RunService.Heartbeat:Connect(function()
		frames += 1
	end)

	while viewers:size() > 0 do
		frames = 0
		const elapsed = task.wait(INTERVAL)

		fps:push(frames / elapsed)
		memory:push(Stats:GetTotalMemoryUsageMb())

		DebugNetwork.Snapshot:fire_client(viewers, snapshot())
	end

	counting:Disconnect()
	is_sending = false
end

const function press(player: Player, key: string, button: string)
	const row = rows[key]
	const callback = if row then row.callbacks[button] else nil

	if not callback then
		return
	end

	const ok, result = pcall(callback, player)
	const tone: DebugNetwork.Tone = if ok then "success" else "error"
	const fields = if result ~= nil then { result = result } else nil

	DebugNetwork.Log:fire_client(player, entry_of(tone, key, button, fields))
end

--[ ROWS ]--

--[=[
	@within ServerDebug
	@function watch
	@param key string
	@param fields { [string]: any }
	@param options { tone: Tone?, buttons: { [string]: (player: Player) -> string? }? }?
	@return Watch

	a row that stays on the screen. a field that is a function is read again twice
	a second, and shows `err` when it fails. the same `key` replaces the row, and
	`watch:disconnect()` takes it away
]=]
function Debug.watch(key: string, fields: Fields, options: WatchOptions?): Watch
	assert(#key > 0 and #key <= NAME_LENGTH, `a debug row needs a key of 1 to {NAME_LENGTH} characters, got "{key}"`)

	const given: WatchOptions = options or {}
	const callbacks = given.buttons or {}
	const names: { string } = {}

	for name in callbacks do
		table.insert(names, name)
	end

	table.sort(names)

	const row: Row = { key = key, tone = given.tone or "phase", fields = fields, callbacks = callbacks, names = names }

	if not rows[key] then
		table.insert(order, key)
	end

	rows[key] = row

	return {
		disconnect = function(_self: Watch)
			if rows[key] ~= row then
				return
			end

			rows[key] = nil
			table.remove(order, table.find(order, key))
		end,
	}
end

--[=[
	@within ServerDebug
	@function buttons
	@param key string
	@param callbacks { [string]: (player: Player) -> string? }
	@return Watch

	a row of buttons that run on the server. a callback gets the player who
	pressed, and what it returns is shown to them, as is its error
]=]
function Debug.buttons(key: string, callbacks: Callbacks): Watch
	return Debug.watch(key, {}, { buttons = callbacks })
end

--[=[
	@within ServerDebug
	@function graph
	@param name string
	@param options { unit: string?, tone: Tone?, range: { number }?, warnAt: number?, failAt: number?, warnBelow: number?, failBelow: number? }?
	@return Graph

	a graph of a number, filled with `graph:push(value)` and taken away with
	`graph:remove()`. the last value pushed is drawn twice a second
]=]
function Debug.graph(name: string, options: GraphOptions?): Graph
	assert(
		#name > 0 and #name <= NAME_LENGTH,
		`a debug graph needs a name of 1 to {NAME_LENGTH} characters, got "{name}"`
	)

	const graph = table.clone(options or {}) :: any
	graph.name = name
	graph.value = 0

	if not graphs[name] then
		table.insert(graph_order, name)
	end

	graphs[name] = graph

	return {
		push = function(_self: Graph, value: number)
			graph.value = value
		end,
		remove = function(_self: Graph)
			if graphs[name] ~= graph then
				return
			end

			graphs[name] = nil
			table.remove(graph_order, table.find(graph_order, name))
		end,
	}
end

--[ MESSAGES ]--

--[=[
	@within ServerDebug
	@function trace
	@param scope string
	@param action string
	@param fields { [string]: any }?

	a line that shows for a few seconds, to the admins who have the debug open.
	past 20 in a second, the others are left out
]=]
function Debug.trace(scope: string, action: string, fields: Fields?)
	log("trace", scope, action, fields)
end

--[=[
	@within ServerDebug
	@function success
	@param scope string
	@param action string
	@param fields { [string]: any }?

	the same as [ServerDebug.trace], in green
]=]
function Debug.success(scope: string, action: string, fields: Fields?)
	log("success", scope, action, fields)
end

--[=[
	@within ServerDebug
	@function warn
	@param scope string
	@param action string
	@param fields { [string]: any }?

	the same as [ServerDebug.trace], in yellow. what `warn` prints is shown already
]=]
function Debug.warn(scope: string, action: string, fields: Fields?)
	log("warn", scope, action, fields)
end

--[=[
	@within ServerDebug
	@function error
	@param scope string
	@param action string
	@param fields { [string]: any }?

	the same as [ServerDebug.trace], in red. the errors of scripts are shown already
]=]
function Debug.error(scope: string, action: string, fields: Fields?)
	log("error", scope, action, fields)
end

--[ LIFECYCLE ]--

function Debug.on_init()
	viewers = Network.group()

	DebugNetwork.Access:on_invoke(function(player)
		return can_ask(player) and Admin.can_debug(player)
	end)

	DebugNetwork.Watch:connect(function(player, watching)
		if not can_watch(player) then
			return
		end

		if not watching then
			viewers:remove(player)
			return
		end

		if not Admin.can_debug(player) or not player.Parent then
			return
		end

		viewers:add(player)
		send_recent_errors(player)
		send_while_watched()
	end)

	DebugNetwork.Press:connect(function(player, pressed)
		if can_press(player) and Admin.can_debug(player) then
			press(player, pressed.key, pressed.button)
		end
	end)

	LogService.MessageOut:Connect(function(message, kind)
		const tone = LOG_TONES[kind]
		if tone then
			log(tone, "server", first_line(message))
		end
	end)

	Debug.watch("server", {
		players = function()
			return #Players:GetPlayers()
		end,
		up = function()
			return `{math.floor(workspace.DistributedGameTime / 60)}min`
		end,
		version = game.PlaceVersion,
	})
end

return Service.new(Debug)
