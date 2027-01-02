--!strict

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local framework = require("../core/framework")
local kona = require("../kona")
local project = require("../core/project")
local shell = require("../core/shell")

type State = "good" | "warn" | "bad"
type Result = { state: State, text: string, fix: string? }

local style = kona.style
local MARKS = { good = style:green("ok  "), warn = style:yellow("warn"), bad = style:red("bad ") }

local function good(text: string): Result
	return { state = "good", text = text }
end

local function warn_of(text: string, fix: string): Result
	return { state = "warn", text = text, fix = fix }
end

local function bad(text: string, fix: string): Result
	return { state = "bad", text = text, fix = fix }
end

local function check_git(): Result
	local found = shell.try("git", { "--version" })
	local major, minor = string.match(found.out, "(%d+)%.(%d+)")
	if not found.ok or not major or not minor then
		return bad("git is missing", "install it from https://git-scm.com")
	end

	local number = (tonumber(major) :: number) * 1000 + (tonumber(minor) :: number)
	return if number >= 2040 then good(`git {major}.{minor}`) else bad(`git {major}.{minor} is too old`, "install 2.40 or newer")
end

local function check_embr(): Result
	local found = shell.try("embr", { "--version" })
	return if found.ok
		then good((string.gsub(found.out, "%s+$", "")))
		else bad("embr is missing", "install it from https://github.com/ember-luau/ember/releases/latest")
end

local function plugins_folder(): string?
	local env = process.env
	local folder = if process.os == "windows"
		then `{env.LOCALAPPDATA}/Roblox/Plugins`
		else `{env.HOME}/Documents/Roblox/Plugins`

	return if fs.isDir(folder) then folder else nil
end

local function check_plugin(pattern: string, name: string, fix: string): Result
	local folder = plugins_folder()
	local files: { string } = if folder then fs.readDir(folder) else {}
	for _, file in files do
		if string.find(string.lower(file), pattern) then
			return good(`the {name} plugin is in Studio`)
		end
	end

	return warn_of(`the {name} plugin is not in Studio`, fix)
end

local function check_manifest(root: string): Result
	local found = shell.try("embr", { "check" }, { cwd = root })
	return if found.ok
		then good("ember.toml and ember.lock agree")
		else bad("ember.toml and ember.lock do not agree", "every packages")
end

local function check_packages(root: string): Result
	local folder = `{root}/src/packages/shared`
	return if fs.isDir(folder) and #fs.readDir(folder) > 1
		then good("the packages are installed")
		else bad("the packages are not installed", "every packages")
end

local function check_key(root: string): Result
	local path = `{root}/.env`
	if not fs.isFile(path) or not string.find(`\n{fs.readFile(path)}`, "\n%s*ROBLOX_API_KEY%s*=%s*[\"']?[^%s\"']") then
		return warn_of("there is no Roblox key in .env", "every setup")
	elseif not shell.try("git", { "check-ignore", "--quiet", ".env" }, { cwd = root }).ok then
		return bad(".env could end up on GitHub, with your key", "add .env to .gitignore")
	end

	return good("the Roblox key is in .env, and git ignores it")
end

local function check_cloud(root: string): Result
	local path = `{root}/cloud.toml`
	if not fs.isFile(path) then
		return bad("cloud.toml is missing", "take it back from git")
	end

	local ok, manifest = pcall(function(): any
		return serde.decode("toml", fs.readFile(path))
	end)
	if not ok then
		return bad("cloud.toml cannot be read", "every check says where")
	end

	local experience = manifest.experience
	return if experience and (tonumber(experience.universe) or 0) > 0
		then good(`the game is {experience.universe}`)
		else warn_of("cloud.toml does not say which game this is", "every setup")
end

local function check_conflicts(root: string): Result
	local found = shell.try("git", { "grep", "-l", "-E", "^(<{7}|>{7}) ", "--", ".", ":(exclude)src/packages" }, { cwd = root })
	local files = shell.lines(found.out)

	return if #files == 0
		then good("no conflict is left")
		else bad(`a conflict is left in {table.concat(files, ", ")}`, "open them, search <<<<<<<")
end

local function check_ci(root: string): Result
	local missing = framework.missing_ci(root)
	return if #missing == 0
		then good("the files of the CI are there")
		else warn_of(`the CI misses {table.concat(missing, ", ")}`, "every ci")
end

local function check_framework(root: string): Result
	local reached = pcall(framework.fetch, root)
	if not reached then
		return warn_of("game-framework could not be reached", "check your connection")
	end

	local known, base = pcall(framework.base, root)
	if not known then
		return warn_of(tostring(base), "every create makes games that know their version")
	end

	local published, newest = pcall(framework.target, root)
	if not published or framework.has(root, base.commit, newest.commit) then
		return good(`game-framework {framework.name(base)} is up to date`)
	end

	return warn_of(`game-framework {framework.name(base)}, {framework.name(newest)} is out`, "every update")
end

--- The framework knows what the key has to read, and only looks.
local function show_cloud(root: string): boolean
	print("")
	return shell.show("embr", { "run", "cloud", "doctor" }, root)
end

local function doctor(): boolean
	local results = {
		check_git(),
		check_embr(),
		check_plugin("rojo", "Rojo", "rojo plugin install"),
		check_plugin("every%-plugin", "every-plugin", "every plugin"),
	}

	local root = project.find()
	if root then
		for _, check in
			{ check_framework, check_manifest, check_packages, check_cloud, check_key, check_ci, check_conflicts }
		do
			table.insert(results, check(root))
		end
	end

	local is_healthy = true
	for _, result in results do
		print(`{MARKS[result.state]}  {result.text}`)
		if result.fix then
			print(`      {style:dim("->")} {result.fix}`)
		end

		is_healthy = is_healthy and result.state ~= "bad"
	end

	if root and check_key(root).state == "good" and check_cloud(root).state == "good" then
		is_healthy = show_cloud(root) and is_healthy
	elseif not root then
		print("\nThis is not the folder of a game, so only the computer was checked.")
	end

	return is_healthy
end

return doctor
