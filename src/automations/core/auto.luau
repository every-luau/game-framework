--!strict
--- What a save of cloud.toml sends by itself: what was just edited, and nothing that
--- takes something away or costs Robux. Nothing in here talks to Roblox.

local configs = require("../roblox/configs")
local files = require("./files")
local manifest = require("./manifest")
local plan = require("./plan")
local project = require("./project")

export type Edited = { [string]: { [string]: boolean } }

local SECTIONS = { "passes", "products", "badges", "configs" }

local auto = {}

--[=[
	@within auto
	@function edited
	@param before Manifest
	@param after Manifest
	@return Edited -- the keys of each section that are not the same
]=]
function auto.edited(before: manifest.Manifest, after: manifest.Manifest): Edited
	local edited: Edited = {}

	for _, section in SECTIONS do
		local old, new = (before :: any)[section], (after :: any)[section]
		local keys = {}

		for _, items in { old, new } do
			for key in items do
				if not files.equals(old[key], new[key]) then
					keys[key] = true
				end
			end
		end

		edited[section] = keys
	end

	return edited
end

local function keep_steps(section: string, steps: { plan.Step }, edited: { [string]: boolean }?, left: { string }): { plan.Step }
	local kept = {}

	for _, step in steps do
		if step.action == "keep" or step.action == "wait" or (edited and not edited[step.key]) then
			continue
		elseif step.action == "remove" then
			if edited then
				table.insert(left, `{section}.{step.key} is gone from {manifest.FILE}`)
			end
		elseif (step.cost or 0) > 0 then
			table.insert(left, `{section}.{step.key} costs {step.cost} Robux`)
		else
			table.insert(kept, step)
		end
	end

	return kept
end

--[=[
	@within auto
	@function narrow
	@param planned Plan
	@param edited Edited
	@param published { [string]: any } -- the configs on Roblox
	@return (Plan, { string })

	The part of the plan that goes out by itself, and why the rest of what was edited does
	not. A price or a config changed on the Creator Hub stays as it is, unless the same one
	was edited here.
]=]
function auto.narrow(planned: project.Plan, edited: Edited, published: configs.Values): (project.Plan, { string })
	local left: { string } = {}
	local changes: { configs.Change } = {}
	local values = table.clone(published)

	local narrowed: project.Plan = {
		passes = keep_steps("passes", planned.passes, edited.passes, left),
		products = keep_steps("products", planned.products, edited.products, left),
		badges = keep_steps("badges", planned.badges, edited.badges, left),
		assets = keep_steps("assets", planned.assets, nil, left),
		configs = changes,
		values = values,
	}

	for _, change in planned.configs or {} do
		if not edited.configs[change.key] then
			continue
		elseif change.after == nil then
			table.insert(left, `configs.{change.key} is gone from {manifest.FILE}`)
		elseif planned.draft then
			table.insert(left, `configs.{change.key} waits: the Creator Hub has config changes that nobody published`)
		else
			table.insert(changes, change)
			values[change.key] = change.after
		end
	end

	return narrowed, left
end

return auto
