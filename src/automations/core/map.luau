--!strict
--- Finds the file a script comes from, in a Rojo sourcemap.

export type Node = { name: string, filePaths: { string }?, children: { Node }? }

local map = {}

local function get_source(node: Node): string?
	for _, file in node.filePaths or {} do
		if string.match(file, "%.luau?$") then
			return file
		end
	end

	return nil
end

--- `path` is a full name, `ServerScriptService.Features.Shop`. A name may have
--- dots of its own, so every way to cut it is tried.
function map.find(node: Node, path: string): string?
	for _, child in node.children or {} do
		if child.name == path then
			local file = get_source(child)
			if file then
				return file
			end
		elseif string.sub(path, 1, #child.name + 1) == `{child.name}.` then
			local file = map.find(child, string.sub(path, #child.name + 2))
			if file then
				return file
			end
		end
	end

	return nil
end

return map
