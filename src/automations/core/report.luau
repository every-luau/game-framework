--!strict
--- What the terminal shows.

local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local plan = require("./plan")
local project = require("./project")

local MARKS: { [string]: { any } } = {
	create = { "green", "+" },
	hold = { "yellow", "…" },
	wait = { "yellow", "…" },
	link = { "green", "=" },
	share = { "green", "=" },
	move = { "blue", ">" },
	update = { "yellow", "~" },
	limit = { "yellow", "…" },
	replace = { "yellow", "~" },
	remove = { "red", "-" },
}

local report = {}

function report.paint(color: any, text: string): string
	return `{stdio.color(color)}{text}{stdio.color("reset")}`
end

local function explain(section: string, step: plan.Step): string
	local places = table.concat(step.places or {}, ", ")

	if step.action == "limit" then
		return "the free badges of today are used: sync another day, or set use_robux = true"
	elseif step.cost and step.cost > 0 then
		return `create for {step.cost} Robux`
	elseif section == "badges" and step.action == "remove" then
		return `disable {step.id}`
	elseif step.action == "hold" or step.action == "wait" then
		return `update {step.id} once published: {places}`
	elseif step.places and step.action == "create" then
		return `create off sale, on sale once published: {places}`
	elseif step.places and step.action == "link" then
		return `already on Roblox as {step.id}, take it over, update it once published: {places}`
	elseif step.action == "create" then
		return if section == "assets" then "upload" else "create"
	elseif step.action == "link" then
		return `already on Roblox as {step.id}, take it over`
	elseif step.action == "share" then
		return `same content as {step.from}`
	elseif step.action == "move" then
		return `moved from {step.from}, keeps its id`
	elseif step.action == "replace" then
		return "new content, gets a new id"
	elseif step.action == "remove" then
		return if section == "assets" then "no longer in the project" else `take {step.id} off sale`
	end

	return `update {step.id}`
end

local function show(value: any): string
	return if value == nil then "nothing" else serde.encode("json", value)
end

function report.plan(planned: project.Plan)
	local kept, waiting = 0, 0

	for _, section in { "passes", "products", "badges", "assets" } do
		local steps: { plan.Step } = (planned :: any)[section]

		for _, step in steps do
			if step.note then
				print(`{report.paint("yellow", "!")} {section}.{step.key}  {step.note}`)
			end

			if step.action == "keep" then
				kept += 1
				continue
			elseif step.action == "wait" then
				waiting += 1
			end

			local mark = MARKS[step.action]
			print(`{report.paint(mark[1], mark[2])} {section}.{step.key}  {explain(section, step)}`)
		end
	end

	for _, change in planned.configs or {} do
		local mark = MARKS[if change.before == nil then "create" elseif change.after == nil then "remove" else "update"]
		local values = `{show(change.before)} -> {show(change.after)}`
		print(`{report.paint(mark[1], mark[2])} configs.{change.key}  {values}`)
	end

	if planned.draft then
		print(report.paint("yellow", "\nThe Creator Hub has config changes that nobody published:"))
		for _, change in planned.draft do
			print(`  {change.key}  {show(change.before)} -> {show(change.after)}`)
		end
	end

	local changes = project.changes(planned)
	local rest = if waiting > 0 then `{kept} up to date, {waiting} waiting for a publish` else `{kept} up to date`
	print(if changes == 0 then `Nothing to change, {rest}` else `\n{changes} to change, {rest}`)
end

return report
