--!strict

local merge = {}

local function is_owned(node: any): boolean
	return node["$path"] ~= nil or node["$className"] ~= nil
end

local function replace(from: any, to: any, name: string)
	local old, new = to:FindFirstChild(name), from:FindFirstChild(name)
	if old then
		old:Destroy()
	end

	if new then
		new:Clone().Parent = to
	end
end

local function walk(tree: any, from: any, to: any)
	for name, node in tree do
		if string.sub(name, 1, 1) == "$" then
			continue
		elseif is_owned(node) or not to:FindFirstChild(name) then
			replace(from, to, name)
		elseif from:FindFirstChild(name) then
			walk(node, from:FindFirstChild(name), to:FindFirstChild(name))
		end
	end
end

--[=[
	@within merge
	@function code
	@param tree any -- the `tree` of default.project.json
	@param build any -- the DataModel made by `every build`
	@param place any -- the DataModel of the game, which is changed

	Puts the code of `build` in `place`. Only what the project file owns is replaced:
	the map and everything else made in Studio stays.
]=]
function merge.code(tree: any, build: any, place: any)
	for service, node in tree do
		if string.sub(service, 1, 1) == "$" then
			continue
		elseif node["$path"] then
			error(`{service} is one folder of the project, so a release would empty what Studio put in it`, 0)
		end

		walk(node, build:GetService(service), place:GetService(service))
	end
end

return merge
