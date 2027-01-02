--!strict

const LogService = game:GetService("LogService")
const Players = game:GetService("Players")

const Controller = require("@addons/client/controller")
const DebugNetwork = require("@addons/shared/debug_network")
const Input = require("@pkg/input")
const Lori = require("@pkg/lori")

--[ CONSTANTS ]--

const KEYS = "Ctrl+Shift+D"
const RECENT_ERRORS = 5
const PROBLEM_TIME = 15
const LOG_TIME = 5
const FIRST_ORDER = 10
const FIRST_SERVER_ORDER = 1000

const LOG_TONES: { [Enum.MessageType]: DebugNetwork.Tone } = {
	[Enum.MessageType.MessageError] = "error",
	[Enum.MessageType.MessageWarning] = "warn",
}

--[ TYPES ]--

export type Fields = { [string]: any }
export type Callbacks = { [string]: () -> () }
export type Watch = { disconnect: (self: Watch) -> () }

export type Graph = {
	push: (self: Graph, value: number) -> (),
	remove: (self: Graph) -> (),
}

type Row = { fields: Fields, options: Lori.WatchOptions }

--[=[
	@class Debug
	@client

	a debug screen for the admins, made with [Lori](https://github.com/KYRORBLX/Lori)
	by KYRORBLX. Ctrl+Shift+D opens it, and so does `debug` in the console, for a
	phone. it shows the fps, the ping, the memory, the character, the server and
	the errors of both sides

	add what your feature needs. it can be done at any time, and costs nothing
	while the screen is closed

	```lua
	const Debug = require("@addons/client/debug")

	Debug.watch("weapon", {
		ammo = function()
			return weapon.ammo
		end,
	})

	Debug.buttons("weapon.actions", { reload = reload })
	Debug.trace("weapon", "fired", { target = target.Name })
	```

	[ServerDebug] has the same functions for the server. a player who is not an
	admin never gets the screen, see [Admin.can_debug]
]=]
const Debug = {}

--[=[
	@within Debug
	@prop lori Lori.Client
	@readonly

	the Lori client under it, for the rest of what Lori does, such as
	`Debug.lori:time("path", "compute")` and `Debug.lori:raycast(...)`. it shows
	nothing while the screen is closed
]=]
const lori = Lori.create({ studioOnly = false, enabled = false, template = Lori.Templates.Performance })
Debug.lori = lori

--[ INTERNAL ]--

const rows: { [string]: Row } = {}
const graphs: { [string]: Lori.GraphOptions } = {}
const server_rows: { [string]: boolean } = {}
const server_graphs: { [string]: Lori.GraphHandle } = {}

local is_allowed = false
local is_open = false
local added = 0

const function first_line(message: string): string
	return string.match(message, "^[^\r\n]*") or ""
end

const function show_log(tone: DebugNetwork.Tone, scope: string, action: string, fields: Fields?)
	const is_problem = tone == "warn" or tone == "error"
	lori:push({
		tone = tone,
		scope = scope,
		action = action,
		fields = fields,
		duration = if is_problem then PROBLEM_TIME else LOG_TIME,
	})
end

const function show_recent_errors()
	const errors = {}
	for _, message in LogService:GetLogHistory() do
		if message.messageType == Enum.MessageType.MessageError then
			table.insert(errors, first_line(message.message))
		end
	end

	for index = math.max(1, #errors - RECENT_ERRORS + 1), #errors do
		show_log("error", "client", errors[index])
	end
end

const function show_server_row(row: DebugNetwork.Row, index: number)
	const buttons: { { text: string, callback: () -> () } } = {}
	for _, button in row.buttons do
		table.insert(buttons, {
			text = button,
			callback = function()
				DebugNetwork.Press:fire({ key = row.key, button = button })
			end,
		})
	end

	lori:push({
		key = `server/{row.key}`,
		scope = if row.key == "server" then "server" else `server.{row.key}`,
		action = if #buttons > 0 and next(row.fields) == nil
			then "buttons"
			else "watch",
		tone = row.tone,
		sticky = true,
		pinned = true,
		order = FIRST_SERVER_ORDER + index,
		fields = row.fields,
		buttons = buttons,
	})
end

const function show_server(rows_now: { DebugNetwork.Row }, graphs_now: { DebugNetwork.Graph })
	const seen: { [string]: boolean } = {}
	for index, row in rows_now do
		seen[row.key] = true
		server_rows[row.key] = true
		show_server_row(row, index)
	end

	for key in server_rows do
		if not seen[key] then
			server_rows[key] = nil
			lori:dismiss(`server/{key}`)
		end
	end

	const drawn: { [string]: boolean } = {}
	for _, graph in graphs_now do
		drawn[graph.name] = true

		const handle = server_graphs[graph.name] or lori:graph(graph.name, graph :: any)
		server_graphs[graph.name] = handle
		handle:push(graph.value)
	end

	for name, handle in server_graphs do
		if not drawn[name] then
			server_graphs[name] = nil
			handle:remove()
		end
	end
end

const function describe_character(read: (root: BasePart, humanoid: Humanoid) -> any): () -> any
	return function()
		const player = Players.LocalPlayer
		const character = if player then player.Character else nil
		const humanoid = if character
			then character:FindFirstChildOfClass("Humanoid")
			else nil
		const root = if humanoid then humanoid.RootPart else nil
		return if root and humanoid then read(root, humanoid) else nil
	end
end

const function add_defaults()
	Debug.watch("player", {
		pos = describe_character(function(root)
			const position = root.Position
			return `{math.round(position.X)}, {math.round(position.Y)}, {math.round(position.Z)}`
		end),
		speed = describe_character(function(root)
			return math.round(root.AssemblyLinearVelocity.Magnitude)
		end),
		state = describe_character(function(_root, humanoid)
			return humanoid:GetState().Name
		end),
		floor = describe_character(function(_root, humanoid)
			return humanoid.FloorMaterial.Name
		end),
	})
end

--[ OPENING ]--

--[=[
	@within Debug
	@function open

	opens the screen. it does nothing for a player who is not an admin
]=]
function Debug.open()
	if is_open or not is_allowed then
		return
	end

	is_open = true;
	(lori :: any).config.enabled = true
	lori:mount()

	for key, row in rows do
		lori:watch(key, row.fields, row.options)
	end

	for name, options in graphs do
		lori:graph(name, options)
	end

	show_recent_errors()
	DebugNetwork.Watch:fire(true)
end

--[=[
	@within Debug
	@function close

	closes the screen, and stops everything it does
]=]
function Debug.close()
	if not is_open then
		return
	end

	is_open = false
	lori:unmount();
	(lori :: any).config.enabled = false

	table.clear(server_rows)
	table.clear(server_graphs)
	DebugNetwork.Watch:fire(false)
end

--[=[
	@within Debug
	@function toggle

	opens the screen, or closes it
]=]
function Debug.toggle()
	if is_open then
		Debug.close()
	else
		Debug.open()
	end
end

--[ ROWS ]--

--[=[
	@within Debug
	@function watch
	@param key string
	@param fields { [string]: any }
	@param options WatchOptions?
	@return Watch

	a row that stays on the screen. a field that is a function is read again twice
	a second, and shows `err` when it fails. the options are the ones of Lori, such
	as `tone`, `interval` and `buttons`. the same `key` replaces the row, and
	`watch:disconnect()` takes it away
]=]
function Debug.watch(key: string, fields: Fields, options: Lori.WatchOptions?): Watch
	added += 1

	const given: Lori.WatchOptions = table.clone(options or {} :: Lori.WatchOptions)
	given.order = given.order or FIRST_ORDER + added

	if given.pinned == nil then
		given.pinned = true
	end

	const row: Row = { fields = fields, options = given }
	rows[key] = row

	if is_open then
		lori:watch(key, fields, given)
	end

	return {
		disconnect = function(_self: Watch)
			if rows[key] == row then
				rows[key] = nil
				lori:dismiss(key)
			end
		end,
	}
end

--[=[
	@within Debug
	@function buttons
	@param key string
	@param callbacks { [string]: () -> () }
	@return Watch

	a row of buttons, sorted by name. an error in a callback is shown
]=]
function Debug.buttons(key: string, callbacks: Callbacks): Watch
	return Debug.watch(key, {}, { action = "buttons", buttons = callbacks })
end

--[=[
	@within Debug
	@function graph
	@param name string
	@param options GraphOptions?
	@return Graph

	a graph of a number, filled with `graph:push(value)` and taken away with
	`graph:remove()`. the options are the ones of Lori, such as `unit`, `warnAt`
	and `failAt`
]=]
function Debug.graph(name: string, options: Lori.GraphOptions?): Graph
	const given: Lori.GraphOptions = options or {}
	graphs[name] = given

	if is_open then
		lori:graph(name, given)
	end

	return {
		push = function(_self: Graph, value: number)
			if is_open and graphs[name] == given then
				lori:graph(name, given):push(value)
			end
		end,
		remove = function(_self: Graph)
			if graphs[name] ~= given then
				return
			end

			graphs[name] = nil

			if is_open then
				lori:graph(name, given):remove()
			end
		end,
	}
end

--[ MESSAGES ]--

--[=[
	@within Debug
	@function trace
	@param scope string
	@param action string
	@param fields { [string]: any }?

	a line that shows for a few seconds, when the screen is open
]=]
function Debug.trace(scope: string, action: string, fields: Fields?)
	show_log("trace", scope, action, fields)
end

--[=[
	@within Debug
	@function success
	@param scope string
	@param action string
	@param fields { [string]: any }?

	the same as [Debug.trace], in green
]=]
function Debug.success(scope: string, action: string, fields: Fields?)
	show_log("success", scope, action, fields)
end

--[=[
	@within Debug
	@function warn
	@param scope string
	@param action string
	@param fields { [string]: any }?

	the same as [Debug.trace], in yellow. what `warn` prints is shown already
]=]
function Debug.warn(scope: string, action: string, fields: Fields?)
	show_log("warn", scope, action, fields)
end

--[=[
	@within Debug
	@function error
	@param scope string
	@param action string
	@param fields { [string]: any }?

	the same as [Debug.trace], in red. the errors of scripts are shown already
]=]
function Debug.error(scope: string, action: string, fields: Fields?)
	show_log("error", scope, action, fields)
end

--[ LIFECYCLE ]--

const function add_console()
	const Kernel = require("@pkg/kernel")

	Kernel.Konsole.setEnabled(true)
	Kernel.command({
		name = "debug",
		description = "Opens or closes the debug screen",
		run = function()
			Debug.toggle()
			return if is_open then "opened the debug" else "closed the debug"
		end,
	})
end

function Debug.on_init()
	add_defaults()

	DebugNetwork.Snapshot:connect(function(snapshot)
		if is_open then
			show_server(snapshot.rows, snapshot.graphs)
		end
	end)

	DebugNetwork.Log:connect(function(entry)
		show_log(entry.tone, entry.scope, entry.action, entry.fields)
	end)

	LogService.MessageOut:Connect(function(message, kind)
		const tone = LOG_TONES[kind]
		if tone then
			show_log(tone, "client", first_line(message))
		end
	end)
end

function Debug.on_start()
	const ok, allowed = pcall(function(): boolean
		return DebugNetwork.Access:call():await()
	end)

	if not ok or not allowed then
		return
	end

	is_allowed = true
	Input.new(KEYS):set_processed("any").pressed:connect(Debug.toggle)
	add_console()
end

return Controller.new(Debug)
