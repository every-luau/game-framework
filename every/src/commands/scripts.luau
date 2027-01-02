--!strict
--- The commands of a game that `embr` runs already. They get everything after their name
--- as it is, so `every new Shop --ui ShopUI` is `embr run new Shop --ui ShopUI`.

local project = require("../core/project")
local shell = require("../core/shell")

export type Script = { name: string, group: string, about: string }

local WORK, CHECK, ROBLOX, REPAIR = "Every day", "Before a push", "Roblox", "Repair"

local scripts: { Script } = {
	{ name = "start", group = WORK, about = "a menu of what you can do" },
	{ name = "dev", group = WORK, about = "builds at each save and syncs with Studio" },
	{ name = "new", group = WORK, about = "makes a feature, like every new Shop" },
	{ name = "demo", group = WORK, about = "makes a feature with an example of everything" },
	{ name = "place", group = WORK, about = "adds a place to the game" },
	{ name = "build", group = WORK, about = "makes the place file" },
	{ name = "add", group = WORK, about = "adds a package, like every add scope/name" },
	{ name = "remove", group = WORK, about = "removes a package, by its alias" },
	{ name = "packages", group = WORK, about = "installs what packages.toml says" },
	{ name = "studio", group = WORK, about = "opens the game in Studio" },
	{ name = "game", group = WORK, about = "plays the game" },
	{ name = "dashboard", group = WORK, about = "opens the game on the Creator Hub" },

	{ name = "verify", group = CHECK, about = "format, check, lint, typecheck and specs" },
	{ name = "fmt", group = CHECK, about = "formats the code" },
	{ name = "check", group = CHECK, about = "routes, requires and manifests" },
	{ name = "lint", group = CHECK, about = "the rules that protect a game" },
	{ name = "typecheck", group = CHECK, about = "the errors of the editor" },
	{ name = "specs", group = CHECK, about = "the tests of the tools" },
	{ name = "test", group = CHECK, about = "the tests in Studio" },

	{ name = "cloud", group = ROBLOX, about = "every command of cloud.toml, like every cloud doctor" },
	{ name = "plan", group = ROBLOX, about = "what a sync would change" },
	{ name = "sync", group = ROBLOX, about = "sends cloud.toml to the real game" },
	{ name = "wait", group = ROBLOX, about = "syncs, and again once the place is published" },
	{ name = "import", group = ROBLOX, about = "writes cloud.toml from the game" },
	{ name = "publish", group = ROBLOX, about = "puts the game online" },
	{ name = "release", group = ROBLOX, about = "the releases of GitHub, like every release watch" },
	{ name = "rollback", group = ROBLOX, about = "puts an older version back online" },

	{ name = "setup", group = REPAIR, about = "the first time on a computer" },
	{ name = "plugin", group = REPAIR, about = "puts every-plugin in Studio" },
	{ name = "clean", group = REPAIR, about = "deletes what the build writes" },
	{ name = "sourcemap", group = REPAIR, about = "writes the types of the instances again" },
	{ name = "lsp", group = REPAIR, about = "updates larvae and Rojo in the editor" },
}

local function find(name: string?): Script?
	for _, script in scripts do
		if script.name == name then
			return script
		end
	end

	return nil
end

local function run(name: string, arguments: { string }): boolean
	return shell.show("embr", { "run", name, table.unpack(arguments) }, project.need())
end

return table.freeze({ all = scripts, find = find, run = run })
