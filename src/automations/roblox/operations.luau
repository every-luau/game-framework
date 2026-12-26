--!strict

local serde = require("@lune/serde")
local task = require("@lune/task")

local client = require("./client")

local PATIENCE = 600

local operations = {}

--[=[
	@within operations
	@function finish
	@param send Client
	@param name string -- what the errors call it
	@param operation any
	@return any

	Waits for the Assets API to be done with an upload, and returns its response.
]=]
function operations.finish(send: client.Client, name: string, operation: any): any
	local waited, delay = 0, 0.5
	while not operation.done do
		local where = operation.path or (operation.operationId and `operations/{operation.operationId}`)
		if not where then
			return operation
		elseif waited > PATIENCE then
			error(`{name}: Roblox still works on it after {PATIENCE} seconds, try again later`, 0)
		end

		task.wait(delay)
		waited += delay
		delay = math.min(delay * 2, 15)

		operation = send({ method = "GET", path = `/assets/v1/{where}` })
	end

	if operation.error then
		error(`{name}: Roblox refused it: {operation.error.message or serde.encode("json", operation.error)}`, 0)
	end

	local response = operation.response or {}
	local moderation = response.moderationResult and response.moderationResult.moderationState

	if moderation == "Rejected" then
		error(`{name}: moderation rejected it`, 0)
	end

	return response
end

return operations
