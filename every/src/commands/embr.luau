--!strict
--- What only embr can do, so that nobody has to type `embr`.

local project = require("../core/project")
local shell = require("../core/shell")

local function login(): boolean
	return shell.show("embr", { "auth", "login" })
end

local function install(): boolean
	return shell.show("embr", { "install" }, project.need())
end

return table.freeze({ login = login, install = install })
