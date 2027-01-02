--!strict
--- The versions of game-framework, and how one goes into a game.
---
--- A game is a copy of the framework with its own changes, so an update is a merge of three
--- trees: the version the game comes from, the new one, and the game. Git does it without
--- touching the files, then `apply` puts the result in the folder, without a commit.

local fs = require("@lune/fs")
local process = require("@lune/process")

local project = require("./project")
local shell = require("./shell")
local version = require("./version")

export type Target = { version: string?, commit: string }
export type Plan = {
	base: string,
	target: Target,
	tree: string,
	changes: { { kind: string, path: string } },
	commits: { string },
	conflicts: { string },
}

local URL = process.env.EVERY_FRAMEWORK or "https://github.com/every-luau/game-framework.git"
local MAIN = "refs/every/main"
local TAGS = "refs/every/tags"

--- Windows refuses a command that is too long.
local CHUNK = 50

--- The code of this command, in game-framework only.
local CLI = "every"

--- What belongs to the game: an update never changes it.
local OWNED = {
	CLI,
	"src/features",
	"src/addons/shared/assets.luau",
	"src/addons/shared/configs.luau",
	"src/addons/shared/products.luau",
	"cloud.toml",
	"cloud.lock.json",
	"game.lock.json",
	"graphify-out",
	"README.md",
	project.LOCK,
}

--- What `embr install` writes again: no need to ask the user about a conflict there.
local GENERATED = { "src/packages/", "ember.lock", ".packages.sync" }

--- What GitHub needs to check a game and to publish its releases.
local CI = {
	".github/actions/setup/action.yml",
	".github/workflows/ci.yml",
	".github/workflows/release.yml",
}

local framework = { CLI = CLI, OWNED = OWNED }

local function git(root: string, arguments: { string }, options: shell.Options?): string
	local all = { "-c", "core.quotepath=off", table.unpack(arguments) }
	return shell.run("git", all, { cwd = root, env = options and options.env })
end

local function line(text: string): string
	return (string.gsub(text, "%s+$", ""))
end

local function is_generated(path: string): boolean
	for _, start in GENERATED do
		if string.sub(path, 1, #start) == start then
			return true
		end
	end

	return false
end

--- Gets the versions in `refs/every`, away from the tags and the branches of the game.
function framework.fetch(root: string)
	git(root, {
		"fetch",
		"--quiet",
		"--no-tags",
		"--no-write-fetch-head",
		URL,
		`+refs/heads/main:{MAIN}`,
		`+refs/tags/v*:{TAGS}/v*`,
	})
end

function framework.versions(root: string): { string }
	local found = {}
	for _, name in shell.lines(git(root, { "for-each-ref", "--format=%(refname)", TAGS })) do
		local tag = string.sub(name, #TAGS + 2)
		if version.is(tag) then
			table.insert(found, (string.gsub(tag, "^v", "")))
		end
	end

	return found
end

local function commit_of(root: string, ref: string): string?
	local found = shell.try("git", { "rev-parse", "--verify", "--quiet", `{ref}^\{commit}` }, { cwd = root })
	return if found.ok then line(found.out) else nil
end

--- The version called `wanted`, the newest one by default, or the last commit of `main`.
function framework.target(root: string, wanted: string?, main: boolean?): Target
	if main then
		return { commit = commit_of(root, MAIN) or error("game-framework has no main branch", 0) }
	end

	local versions = framework.versions(root)
	local name = if wanted then (string.gsub(wanted, "^v", "")) else version.newest(versions)
	if not name then
		error("game-framework has no published version yet. --main takes its last commit", 0)
	elseif not table.find(versions, name) then
		table.sort(versions, version.is_before)
		error(`there is no version {name}, only {table.concat(versions, ", ")}`, 0)
	end

	return { version = name, commit = commit_of(root, `{TAGS}/v{name}`) :: string }
end

--- The version the game comes from. Without a lock, the last commit both have.
function framework.base(root: string): Target
	local lock = project.read_lock(root)
	if lock then
		if not commit_of(root, lock.commit) then
			error(`{project.LOCK} names a commit that game-framework does not have: {lock.commit}`, 0)
		end

		return lock
	end

	local found = shell.try("git", { "merge-base", "HEAD", MAIN }, { cwd = root })
	if not found.ok then
		error(`this game shares no commit with game-framework and has no {project.LOCK}, so nobody knows its version`, 0)
	end

	local commit = line(found.out)
	for _, name in framework.versions(root) do
		if commit_of(root, `{TAGS}/v{name}`) == commit then
			return { version = name, commit = commit }
		end
	end

	return { commit = commit }
end

function framework.name(target: Target): string
	return target.version or string.sub(target.commit, 1, 7)
end

function framework.has(root: string, base: string, target: string): boolean
	return shell.try("git", { "merge-base", "--is-ancestor", target, base }, { cwd = root }).ok
end

function framework.check_clean(root: string)
	local top = string.gsub(line(git(root, { "rev-parse", "--show-toplevel" })), "\\", "/")
	if string.lower(top) ~= string.lower(root) then
		error(`the game must be at the root of its git repository, which is {top}`, 0)
	elseif git(root, { "status", "--porcelain" }) ~= "" then
		error("commit your changes first, so you can go back if you do not like the update", 0)
	end
end

local function with_index(root: string): (arguments: { string }) -> string
	local path = line(git(root, { "rev-parse", "--path-format=absolute", "--git-path", "every-index" }))

	return function(arguments)
		return git(root, arguments, { env = { GIT_INDEX_FILE = path } })
	end
end

--- Puts in the index what `tree` has at `paths`, and nothing when it has nothing there.
local function put(root: string, index: (arguments: { string }) -> string, tree: string, paths: { string })
	index({ "rm", "--cached", "-f", "-r", "-q", "--ignore-unmatch", "--", table.unpack(paths) })

	local entries = shell.lines(git(root, { "ls-tree", "-r", tree, "--", table.unpack(paths) }))
	for first = 1, #entries, CHUNK do
		local arguments = { "update-index", "--add" }
		for position = first, math.min(first + CHUNK - 1, #entries) do
			local mode, id, path = string.match(entries[position], "^(%d+) %a+ (%x+)\t(.+)$")
			if not mode or not id or not path then
				error(`git said something unexpected: {entries[position]}`, 0)
			end

			table.insert(arguments, "--cacheinfo")
			table.insert(arguments, `{mode},{id},{path}`)
		end

		index(arguments)
	end
end

--- `target`, with what belongs to the game as it was in `base`, so that the merge leaves it alone.
local function without_owned(root: string, base: string, target: string): string
	local index = with_index(root)

	index({ "read-tree", target })
	put(root, index, base, OWNED)

	local who = { GIT_AUTHOR_NAME = "every", GIT_AUTHOR_EMAIL = "every", GIT_COMMITTER_NAME = "every", GIT_COMMITTER_EMAIL = "every" }
	return line(git(root, { "commit-tree", line(index({ "write-tree" })), "-p", base, "-m", "update" }, { env = who }))
end

local function take_generated(root: string, tree: string, target: string, paths: { string }): string
	local index = with_index(root)
	index({ "read-tree", tree })

	for first = 1, #paths, CHUNK do
		put(root, index, target, table.move(paths, first, math.min(first + CHUNK - 1, #paths), 1, {}))
	end

	return line(index({ "write-tree" }))
end

--- What an update would change. Nothing in the folder moves.
function framework.plan(root: string, base: string, target: Target): Plan
	local new = without_owned(root, base, target.commit)
	local merged = shell.try(
		"git",
		{ "-c", "core.quotepath=off", "merge-tree", "--write-tree", "--name-only", "--no-messages", `--merge-base={base}`, "HEAD", new },
		{ cwd = root }
	)

	local said = shell.lines(merged.out)
	local tree = table.remove(said, 1)
	if not tree or not string.match(tree, "^%x+$") then
		error(`git could not merge: {merged.err}`, 0)
	end

	local conflicts, generated = {}, {}
	for _, path in said do
		table.insert(if is_generated(path) then generated else conflicts, path)
	end

	if #generated > 0 then
		tree = take_generated(root, tree, target.commit, generated)
	end

	local changes = {}
	for _, change in shell.lines(git(root, { "diff-tree", "-r", "--no-renames", "--name-status", "HEAD", tree })) do
		local kind, path = string.match(change, "^(%a)%s+(.+)$")
		if kind and path then
			table.insert(changes, { kind = kind, path = path })
		end
	end

	return {
		base = base,
		target = target,
		tree = tree,
		changes = changes,
		commits = shell.lines(git(root, { "log", "--no-merges", "--format=%s", `{base}..{target.commit}` })),
		conflicts = conflicts,
	}
end

--- Puts the plan in the folder, staged. Git refuses before it changes anything when a file
--- that it does not know is in the way.
function framework.apply(root: string, plan: Plan)
	git(root, { "read-tree", "-m", "-u", "HEAD", plan.tree })
	project.write_lock(root, plan.target)
	git(root, { "add", "--", project.LOCK })
end

function framework.missing_ci(root: string): { string }
	local missing = {}
	for _, path in CI do
		if not fs.isFile(`{root}/{path}`) then
			table.insert(missing, path)
		end
	end

	return missing
end

--- Puts back the files of the CI the game does not have, as they are in `from`, and says which.
function framework.add_ci(root: string, from: Target): { string }
	local missing = framework.missing_ci(root)
	for _, path in missing do
		local text = git(root, { "show", `{from.commit}:{path}` })
		fs.writeDir(string.match(`{root}/{path}`, "^(.+)/[^/]+$") :: string)
		fs.writeFile(`{root}/{path}`, text)
	end

	return missing
end

--- A new repository in `root`, with the files of `target` and one commit to come.
function framework.start(root: string, choose: () -> Target): Target
	git(root, { "init", "--quiet", "--initial-branch=main" })
	framework.fetch(root)

	local target = choose()
	git(root, { "read-tree", "-u", "--reset", target.commit })
	project.write_lock(root, target)

	return target
end

--- The files of the framework that the game changed since `base`.
function framework.changed(root: string, base: string, full: boolean?): boolean
	local arguments = { "diff", if full then "--patch" else "--stat", base, "--", "." }
	for _, list in { OWNED, GENERATED } do
		for _, path in list do
			table.insert(arguments, `:(exclude){path}`)
		end
	end

	return shell.show("git", arguments, root)
end

return framework
