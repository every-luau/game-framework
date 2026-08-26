--!strict

local Lest = require("@lest")
local describe, it, expect = Lest.describe, Lest.it, Lest.expect

local Signal = require("@framework/Signal")
-- TODO-1:
describe(
	"Signal",
	function()
		it(
			"calls a connected handler",
			function()
				local signal = Signal.new()
				local seen: number? = nil

				signal:Connect(function(value)
					seen = value
				end)
				signal:Fire(7)

				expect(seen).toBe(7)
			end
		)

		it(
			"stops calling a disconnected handler",
			function()
				local signal = Signal.new()
				local calls = 0

				local connection = signal:Connect(function()
					calls += 1
				end)
				signal:Fire(1)
				connection:Disconnect()
				signal:Fire(2)

				expect(calls).toBe(1)
			end
		)

		it(
			"fires a Once handler exactly once",
			function()
				local signal = Signal.new()
				local calls = 0

				signal:Once(function()
					calls += 1
				end)
				signal:Fire(1)
				signal:Fire(2)

				expect(calls).toBe(1)
			end
		)

		it(
			"counts its connections",
			function()
				local signal = Signal.new()
				expect(signal:HasConnections()).toBe(false)

				signal:Connect(function()
				end)
				signal:Connect(function()
				end)

				expect(signal:Count()).toBe(2)
				expect(signal:HasConnections()).toBe(true)
			end
		)

		it(
			"drops every connection on DisconnectAll",
			function()
				local signal = Signal.new()

				signal:Connect(function()
				end)
				signal:DisconnectAll()

				expect(signal:Count()).toBe(0)
			end
		)

		it(
			"recognises its own instances",
			function()
				expect(Signal.is(Signal.new())).toBe(true)
				expect(Signal.is({})).toBe(false)
			end
		)
	end
)

return nil
