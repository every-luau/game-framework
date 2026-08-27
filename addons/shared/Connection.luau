const Spawn = require("@addons/shared/Spawn")
const Void = require("@addons/shared/Void")

const FINALIZERS = {
	["function"] = Spawn,
	["table"] = function(void: Void.Void)
		void:Destroy()
	end,
}

export type ConnectionSignal = { Destroy: (self: any, ...any) -> ...any } | (...any) -> ...any
export type Connection<T> = setmetatable<{
	_signal: T & ConnectionSignal,
	Connected: boolean,
	Disconnect: (self: Connection<T>) -> (),
	Destroy: (self: Connection<T>) -> (),
}, { __index: Connection<T> }>

local Connection = {}
Connection.__index = Connection

function Connection.is(value: unknown): boolean
	return type(value) == "table" and getmetatable(value) == Connection
end

function Connection.new<T>(connectionSignal: T & ConnectionSignal): Connection<T>
	local self = setmetatable({}, Connection) :: Connection<T>

	self._signal = connectionSignal
	self.Connected = true

	return self
end

function Connection.Destroy<T>(self: Connection<T>)
	if not self.Connected then
		return
	end

	self.Connected = false
	FINALIZERS[type(self._signal)](self._signal)
end

Connection.Disconnect = Connection.Destroy

return table.freeze({
	new = Connection.new,
	is = Connection.is,
})
