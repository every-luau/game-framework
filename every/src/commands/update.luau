--!strict

local framework = require("../core/framework")
local kona = require("../kona")
local project = require("../core/project")
local shell = require("../core/shell")

export type Options = { to: string?, main: boolean, check: boolean, yes: boolean, verify: boolean }

local SHOWN = 15
local GENERATED = "^src/packages/"
local style = kona.style

local function show_list(title: string, lines: { string })
	if #lines == 0 then
		return
	end

	print(`\n{style:bold(title)}`)
	for index, text in lines do
		if index > SHOWN then
			print(`  and {#lines - SHOWN} more`)
			break
		end

		print(`  {text}`)
	end
end

local function show(plan: framework.Plan, from: framework.Target)
	print(`game-framework {framework.name(from)} -> {style:bold(framework.name(plan.target))}`)

	local files, packages = {}, 0
	for _, change in plan.changes do
		if string.match(change.path, GENERATED) then
			packages += 1
		else
			table.insert(files, `{change.kind}  {change.path}`)
		end
	end

	if packages > 0 then
		table.insert(files, 1, `{packages} files of packages`)
	end

	show_list("What is new", plan.commits)
	show_list("Files that change (A added, M changed, D deleted)", files)
	show_list(style:yellow("You and the framework both changed these, you will have to choose"), plan.conflicts)
	print("")
end

local function finish(root: string, plan: framework.Plan, verify: boolean)
	local undo = "To undo everything: git restore --source=HEAD --staged --worktree ."

	if #plan.conflicts > 0 then
		print(`\n{style:yellow("Almost done.")} Search <<<<<<< in these files, and keep what you want:`)
		for _, path in plan.conflicts do
			print(`  {path}`)
		end

		print(`Then: every install, every verify, and commit.\n{undo}`)
		return
	end

	if not shell.show("embr", { "install" }, root) then
		error(`the files are updated, but the packages could not be installed. Fix it, then run every install and every verify.\n{undo}`, 0)
	elseif verify and not shell.show("embr", { "run", "verify" }, root) then
		error(`the files are updated, but the game has errors now. Fix them, then commit.\n{undo}`, 0)
	end

	print(`\n{style:green("Updated.")} Test your game, then commit.\n{undo}`)
end

local function update(options: Options)
	local root = project.need()
	if not options.check then
		framework.check_clean(root)
	end

	framework.fetch(root)

	local base = framework.base(root)
	local target = framework.target(root, options.to, options.main)
	if framework.has(root, base.commit, target.commit) then
		print(`game-framework {framework.name(base)} is up to date`)
		return
	end

	local plan = framework.plan(root, base.commit, target)
	show(plan, base)

	if options.check then
		print("Nothing was changed.")
		return
	elseif not options.yes and not shell.confirm("Update the game?") then
		print("Nothing was changed.")
		return
	end

	framework.apply(root, plan)
	finish(root, plan, options.verify)
end

return update
