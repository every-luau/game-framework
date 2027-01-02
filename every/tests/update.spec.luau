--!strict

local Lest = require("@lest")
local fs = require("@lune/fs")
local process = require("@lune/process")

local describe, it, expect = Lest.describe, Lest.it, Lest.expect

-- git makes its files read only, so each run has a folder of its own
local HERE = (string.gsub(string.gsub(process.cwd, "\\", "/"), "/+$", ""))
local WORK = `{HERE}/dist/tests/{os.time()}-{math.random(1, 1000000)}`
local SOURCE = `{WORK}/framework`
local LINES = "one\ntwo\nthree\nfour\nfive\nsix\nseven\n"

process.env.EVERY_FRAMEWORK = SOURCE

local framework = require("../src/core/framework")
local project = require("../src/core/project")
local shell = require("../src/core/shell")

local function git(root: string, ...: string): string
	return shell.run("git", { "-c", "user.name=t", "-c", "user.email=t", ... }, { cwd = root })
end

local function save(root: string, files: { [string]: string }, message: string)
	for path, text in files do
		local folder = string.match(`{root}/{path}`, "^(.+)/[^/]+$") :: string
		if not fs.isDir(folder) then
			fs.writeDir(folder)
		end

		fs.writeFile(`{root}/{path}`, text)
	end

	git(root, "add", "--all")
	git(root, "commit", "--quiet", "-m", message)
end

local function read(root: string, path: string): string
	return (string.gsub(fs.readFile(`{root}/{path}`), "\r\n", "\n"))
end

local function make_framework()
	fs.writeDir(SOURCE)
	git(SOURCE, "init", "--quiet", "--initial-branch=main")
	save(SOURCE, {
		["default.rogen.json"] = '{ "name": "game-framework" }',
		["ember.toml"] = "[tools]\n",
		["ember.lock"] = "1\n",
		["cloud.toml"] = "universe = 0\n",
		["src/bootstrap/a.luau"] = LINES,
		["src/addons/old.luau"] = "old\n",
		["src/addons/same.luau"] = "same\n",
		["src/features/Demo/a.luau"] = "demo\n",
		["every/main.luau"] = "cli\n",
		[".github/actions/setup/action.yml"] = "setup\n",
		[".github/workflows/ci.yml"] = "ci\n",
		[".github/workflows/release.yml"] = "release\n",
	}, "First")
	git(SOURCE, "tag", "v0.1.0")

	fs.removeFile(`{SOURCE}/src/addons/old.luau`)
	save(SOURCE, {
		["ember.lock"] = "2\n",
		["cloud.toml"] = "universe = 0\nnew = true\n",
		["src/bootstrap/a.luau"] = (string.gsub(LINES, "one", "ONE")),
		["src/addons/new.luau"] = "new\n",
		["src/addons/same.luau"] = "framework\n",
		["src/features/Demo/a.luau"] = "demo 2\n",
		["every/main.luau"] = "cli 2\n",
		["every/more.luau"] = "more\n",
	}, "Second")
	git(SOURCE, "tag", "v0.10.0")
end

local function make_game(name: string, files: { [string]: string }): string
	local root = `{WORK}/{name}`
	fs.writeDir(root)
	framework.start(root, function()
		return framework.target(root, "0.1.0")
	end)
	save(root, files, "start")

	return root
end

make_framework()

describe("update", function()
	it("keeps the changes of the game, and what belongs to it", function()
		local root = make_game("Kept", {
			["src/bootstrap/a.luau"] = (string.gsub(LINES, "seven", "SEVEN")),
			["src/features/Shop/a.luau"] = "shop\n",
			["cloud.toml"] = "universe = 7\n",
			["ember.lock"] = "mine\n",
		})
		fs.removeDir(`{root}/src/features/Demo`)
		fs.removeDir(`{root}/every`)
		save(root, {}, "no demo")

		framework.check_clean(root)
		framework.fetch(root)

		local base, target = framework.base(root), framework.target(root)
		expect(base.version).toBe("0.1.0")
		expect(target.version).toBe("0.10.0")
		expect(framework.has(root, base.commit, target.commit)).toBe(false)

		local plan = framework.plan(root, base.commit, target)
		expect(#plan.conflicts).toBe(0)
		expect(table.concat(plan.commits, ",")).toBe("Second")
		expect(git(root, "status", "--porcelain")).toBe("")

		framework.apply(root, plan)
		expect(read(root, "src/bootstrap/a.luau")).toBe("ONE\ntwo\nthree\nfour\nfive\nsix\nSEVEN\n")
		expect(read(root, "src/addons/new.luau")).toBe("new\n")
		expect(read(root, "src/features/Shop/a.luau")).toBe("shop\n")
		expect(read(root, "cloud.toml")).toBe("universe = 7\n")
		expect(read(root, "ember.lock")).toBe("2\n")
		expect(fs.isFile(`{root}/src/addons/old.luau`)).toBe(false)
		expect(fs.isDir(`{root}/src/features/Demo`)).toBe(false)
		expect(fs.isDir(`{root}/every`)).toBe(false)
		expect((project.read_lock(root) :: any).version).toBe("0.10.0")
		expect((pcall(framework.check_clean, root))).toBe(false)

		git(root, "restore", "--source=HEAD", "--staged", "--worktree", ".")
		expect(git(root, "status", "--porcelain")).toBe("")
		expect(read(root, "src/addons/old.luau")).toBe("old\n")
	end)

	it("leaves the choice to the user when both changed the same line", function()
		local root = make_game("Conflict", { ["src/addons/same.luau"] = "game\n" })
		framework.fetch(root)

		local plan = framework.plan(root, framework.base(root).commit, framework.target(root))
		expect(table.concat(plan.conflicts, ",")).toBe("src/addons/same.luau")

		framework.apply(root, plan)
		local text = read(root, "src/addons/same.luau")
		expect(string.find(text, "<<<<<<<") ~= nil and string.find(text, "game\n") ~= nil and string.find(text, "framework\n") ~= nil).toBe(true)
	end)

	it("touches nothing when a file git does not know is in the way", function()
		local root = make_game("InTheWay", {})
		framework.fetch(root)
		fs.writeFile(`{root}/src/addons/new.luau`, "mine\n")

		local plan = framework.plan(root, framework.base(root).commit, framework.target(root))
		expect((pcall(framework.apply, root, plan))).toBe(false)
		expect(read(root, "src/addons/new.luau")).toBe("mine\n")
		expect(read(root, "src/bootstrap/a.luau")).toBe(LINES)
	end)

	it("knows a game made before the lock, by its history", function()
		local root = `{WORK}/Old`
		shell.run("git", { "clone", "--quiet", SOURCE, root })
		git(root, "reset", "--quiet", "--hard", "v0.1.0")
		save(root, { ["src/features/Shop/a.luau"] = "shop\n" }, "shop")
		framework.fetch(root)

		expect(framework.base(root).version).toBe("0.1.0")
		expect(framework.has(root, framework.target(root, "0.10.0").commit, framework.target(root, "0.1.0").commit)).toBe(true)
		expect((pcall(framework.target, root, "9.9.9"))).toBe(false)
	end)

	it("puts back the files of the CI the game does not have, and only them", function()
		local root = make_game("CI", { [".github/workflows/release.yml"] = "mine\n" })
		expect(#framework.missing_ci(root)).toBe(0)

		fs.removeDir(`{root}/.github/actions`)
		fs.removeFile(`{root}/.github/workflows/ci.yml`)

		local added = framework.add_ci(root, framework.base(root))
		expect(table.concat(added, ",")).toBe(".github/actions/setup/action.yml,.github/workflows/ci.yml")
		expect(read(root, ".github/workflows/ci.yml")).toBe("ci\n")
		expect(read(root, ".github/workflows/release.yml")).toBe("mine\n")
		expect(#framework.missing_ci(root)).toBe(0)
	end)

	it("finds the folder of the game from inside", function()
		expect(project.find(`{SOURCE}/src/bootstrap`)).toBe(SOURCE)
		expect(project.find((string.match(HERE, "^%a:/") or "/") :: string)).toBe(nil)
	end)
end)
