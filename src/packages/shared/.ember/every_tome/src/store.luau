--!strict
-- the DataStore and MessagingService calls of a tome: each request retried a
-- few times, never sent past the request budget, and answered with a reason
-- instead of an error. the shape of this layer, one pcall per request, reads
-- that skip the cache and user ids on writes, comes from Ledger by XoifaiI
-- (MIT, https://github.com/XoifaiI/Ledger)

const mock = require("./mock")
const types = require("./types")

const RETRY_WAITS = { 1, 2, 4 }

const BUDGET_WAIT = 10

const KINDS = {
	GetAsync = { "StandardRead" },
	UpdateAsync = { "StandardRead", "StandardWrite" },
	RemoveAsync = { "StandardRemove" },
}

export type Store = {
	name: string,
	scope: string,
	is_mock: boolean,
	_store: any,
	_service: any,
	_messaging: any,
	_topic: string,
	get: (self: Store, key: string) -> (boolean, any, string?, string?),
	update: (self: Store, key: string, transform: (any) -> any, user_ids: { number }?) -> (boolean, any, string?, string?),
	remove: (self: Store, key: string) -> (boolean, string?, string?),
	publish: (self: Store, message: { [string]: any }) -> (),
	subscribe: (self: Store, callback: (message: { [string]: any }) -> ()) -> (),
}

const Store = {}
Store.__index = Store

local uncached: any = nil

const function uncached_options(): any
	if uncached == nil then
		uncached = Instance.new("DataStoreGetOptions")
		uncached.UseCache = false
	end

	return uncached
end

const function has_budget(self: Store, kind: string): boolean
	for _, name in (KINDS :: any)[kind] do
		const request_type = (Enum.DataStoreRequestType :: any)[name]
		if self._service:GetRequestBudgetForRequestType(request_type) < 1 then
			return false
		end
	end

	return true
end

const function wait_budget(self: Store, kind: string): boolean
	if self.is_mock then
		return true
	end

	const started = os.clock()
	while true do
		const ok, is_ready = pcall(has_budget, self, kind)
		if not ok or is_ready then
			return true
		end

		if os.clock() - started > BUDGET_WAIT then
			return false
		end

		task.wait(1)
	end
end

const function request(self: Store, kind: string, call: () -> any): (boolean, any, string?, string?)
	local message = ""
	for attempt = 1, #RETRY_WAITS + 1 do
		if not wait_budget(self, kind) then
			return false, nil, types.Reason.Budget, `the {kind} budget of the DataStore ran out`
		end

		const ok, result = pcall(call)
		if ok then
			return true, result, nil, nil
		end

		message = tostring(result)
		const wait = RETRY_WAITS[attempt]

		if wait then
			task.wait(wait)
		end
	end

	return false, nil, types.Reason.Datastore, message
end

const store = {}

function store.new(name: string, scope: string?, is_mock: boolean): Store
	const service: any = if is_mock then mock.DataStoreService else game:GetService("DataStoreService")
	return setmetatable({
		name = name,
		scope = scope or "global",
		is_mock = is_mock,
		_store = service:GetDataStore(name, scope or "global"),
		_service = service,
		_messaging = if is_mock then mock.MessagingService else game:GetService("MessagingService"),
		_topic = string.sub(`Tome_{name}_{scope or "global"}`, 1, 80),
	}, Store) :: any
end

function Store.get(self: Store, key: string): (boolean, any, string?, string?)
	return request(self, "GetAsync", function()
		if self.is_mock then
			return self._store:GetAsync(key)
		end

		return (self._store:GetAsync(key, uncached_options()))
	end)
end

function Store.update(self: Store, key: string, transform: (any) -> any, user_ids: { number }?): (boolean, any, string?, string?)
	return request(self, "UpdateAsync", function()
		return (self._store:UpdateAsync(key, function(value)
			const new = transform(value)
			if new == nil then
				return nil
			end

			return new, user_ids
		end))
	end)
end

function Store.remove(self: Store, key: string): (boolean, string?, string?)
	const ok, _, reason, message = request(self, "RemoveAsync", function()
		return self._store:RemoveAsync(key)
	end)

	return ok, reason, message
end

function Store.publish(self: Store, message: { [string]: any })
	task.spawn(function()
		pcall(self._messaging.PublishAsync, self._messaging, self._topic, message)
	end)
end

function Store.subscribe(self: Store, callback: (message: { [string]: any }) -> ())
	task.spawn(function()
		pcall(self._messaging.SubscribeAsync, self._messaging, self._topic, function(packet: any)
			if type(packet) == "table" and type(packet.Data) == "table" then
				callback(packet.Data)
			end
		end)
	end)
end

return store
