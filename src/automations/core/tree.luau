--!strict
--- The instances of the game, sent by every-plugin, as types for the code.
---
--- `game.lock.json` keeps what each place has. It goes into `sourcemap.json`, where
--- luau-lsp finds the type of `workspace.Map.Door`, and Stream the one of each child.
--- It is committed, so the types are there without Studio.
---
--- Instances of the same name that are not made the same way are one type with all of
--- them: `Frame | TextLabel` when the class differs, and `TextLabel?` for a child that only
--- some have. A sourcemap cannot say that, so these are classes of `.luau-lsp/game.d.luau`,
--- which luau-lsp loads too.
---
--- Each instance also gets a child called `*`, which the game does not have: its class has
--- one field for each name found below, and that is how `descendant("Title")` is typed.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local codegen = require("./codegen")
local files = require("./files")
local manifest = require("./manifest")

--- Siblings can share a name when their class differs. `optional` is a child that only some of
--- the instances of its parent have.
export type Node = { name: string, class: string, optional: boolean?, children: { Node }? }
export type Lock = { [string]: { Node } }
export type Mapped = { name: string, className: string, filePaths: { string }?, children: { Mapped }? }

local LOCK = "game.lock.json"
local SOURCEMAP = "sourcemap.json"
local FOLDER = ".luau-lsp"
local DEFINITIONS = ".luau-lsp/game.d.luau"
local ROBLOX = ".luau-lsp/globalTypes.d.luau"
local MAX_NODES = 40000
local MAX_DEPTH = 60
local BELOW = "*"
local MAX_BELOW = 30000

local tree = { LOCK = LOCK, SOURCEMAP = SOURCEMAP }

local function check(raw: any, state: { count: number }, depth: number): Node
	state.count += 1

	if state.count > MAX_NODES or depth > MAX_DEPTH then
		error("the game has too much in it to make types from", 0)
	elseif type(raw) ~= "table" or type(raw.name) ~= "string" or type(raw.class) ~= "string" then
		error("an instance needs a name and a class", 0)
	elseif not string.match(raw.class, "^%u%w*$") then
		error(`{raw.class} is not a class`, 0)
	elseif raw.children ~= nil and (type(raw.children) ~= "table" or not files.is_array(raw.children)) then
		error(`the children of {raw.name} are not a list`, 0)
	end

	local children = {}
	for _, child in raw.children or {} do
		local node = check(child, state, depth + 1)
		if not string.find(node.name, "%c") and node.name ~= BELOW then
			table.insert(children, node)
		end
	end

	return {
		name = raw.name,
		class = raw.class,
		optional = if raw.optional == true then true else nil,
		children = if #children > 0 then children else nil,
	}
end

--- Makes one list of children from the ones of every instance with the same name: one node
--- for each name and class. `is_strict` says that a child missing from a list is optional.
local function combine(lists: { { Node } }, is_strict: boolean): { Node }
	local found: { [string]: { [string]: { Node } } } = {}
	local seen: { [string]: number } = {}
	local optional: { [string]: boolean } = {}

	for _, nodes in lists do
		local here: { [string]: boolean } = {}
		for _, node in nodes do
			local classes = found[node.name] or {}
			found[node.name] = classes
			classes[node.class] = classes[node.class] or {}
			table.insert(classes[node.class], node)

			optional[node.name] = optional[node.name] or node.optional == true
			if not here[node.name] then
				here[node.name] = true
				seen[node.name] = (seen[node.name] or 0) + 1
			end
		end
	end

	local combined = {}
	for _, name in files.sorted_keys(found) do
		local is_optional = optional[name] or (is_strict and seen[name] < #lists)

		for _, class in files.sorted_keys(found[name]) do
			local below: { { Node } } = {}
			for _, node in found[name][class] do
				local inside: { Node } = node.children or {}
				table.insert(below, inside)
			end

			local children = combine(below, is_strict)
			table.insert(combined, {
				name = name,
				class = class,
				optional = if is_optional then true else nil,
				children = if #children > 0 then children else nil,
			})
		end
	end

	return combined
end

--[=[
	@within tree
	@function parse
	@param raw any -- what every-plugin sent: the services, with what is in them
	@return { Node }
]=]
function tree.parse(raw: any): { Node }
	if type(raw) ~= "table" or not files.is_array(raw) then
		error("the services are not a list", 0)
	end

	local state = { count = 0 }
	local nodes = {}
	for _, item in raw do
		table.insert(nodes, check(item, state, 1))
	end

	return combine({ nodes }, true)
end

--- The places put together. What only one of them has is not optional: its own code knows
--- it is there.
local function join(places: { { Node } }): { Node }
	local found: { [string]: { Node } } = {}
	for _, nodes in places do
		for _, node in nodes do
			found[node.name] = found[node.name] or {}
			table.insert(found[node.name], node)
		end
	end

	local joined = {}
	for _, name in files.sorted_keys(found) do
		local lists: { { Node } } = {}
		for _, service in found[name] do
			local inside: { Node } = service.children or {}
			table.insert(lists, inside)
		end

		table.insert(joined, { name = name, class = found[name][1].class, children = combine(lists, false) })
	end

	return joined
end

type Writer = {
	lines: { string },
	depth: number,
	declare: (name: string, class: string, children: { Node }, below: string) -> string,
	declare_below: (name: string, children: { Node }) -> string,
}

local function group(nodes: { Node }): { [string]: { Node } }
	local groups: { [string]: { Node } } = {}
	for _, node in nodes do
		groups[node.name] = groups[node.name] or {}
		table.insert(groups[node.name], node)
	end

	return groups
end

local function get_classes(): { [string]: boolean }?
	if not fs.isFile(ROBLOX) then
		return nil
	end

	local classes = {}
	for name in string.gmatch(fs.readFile(ROBLOX), "declare extern type (%w+)") do
		classes[name] = true
	end

	return classes
end

local function collect(nodes: { Node }, into: { [string]: { Node } })
	for _, node in nodes do
		local same: { Node } = into[node.name] or {}
		into[node.name] = same
		table.insert(same, { name = node.name, class = node.class, children = node.children })

		collect(node.children or {}, into)
	end
end

--- How deep an instance can be and still have its own `*`. The ones below use the `*` of the
--- last one that has, which knows more names than they need, or a big map would take
--- seconds to load.
local function get_depth(nodes: { Node }): number
	local costs: { [number]: number } = {}

	local function visit(node: Node, depth: number): (number, number)
		local size, cost = 1, 0
		for _, child in node.children or {} do
			local child_size, child_cost = visit(child, depth + 1)
			size += child_size
			cost += child_cost + child_size
		end

		costs[depth] = (costs[depth] or 0) + cost

		return size, cost
	end

	for _, node in nodes do
		visit(node, 1)
	end

	local total = 0
	for depth = 1, #costs do
		total += costs[depth]
		if total > MAX_BELOW then
			return depth - 1
		end
	end

	return #costs
end

--- One class luau-lsp does not know would make it refuse the whole file, so it becomes an
--- Instance.
local function make_writer(known: { [string]: boolean }?, depth: number): Writer
	local lines: { string } = {}
	local taken: { [string]: boolean } = {}
	local written: { [string]: string } = {}
	local writer = { lines = lines, depth = depth } :: Writer

	local function get_class(class: string): string
		return if known and not known[class] then "Instance" else class
	end

	local function take(name: string, suffix: string): string
		local base = `{string.gsub(name, "[^%w]", "")}_{suffix}`
		if string.match(base, "^%d") then
			base = `_{base}`
		end

		local free = base
		local count = 1
		while taken[free] do
			count += 1
			free = `{base}_{count}`
		end

		taken[free] = true
		return free
	end

	local function write_field(name: string, same: { Node }, below: string): string
		local is_deep = false
		for _, node in same do
			is_deep = is_deep or node.children ~= nil
		end

		-- a union only has what each of its types has, so an empty one needs its `*` too
		local types = {}
		for _, node in same do
			table.insert(
				types,
				if is_deep then writer.declare(name, node.class, node.children or {}, below) else get_class(node.class)
			)
		end

		local union = table.concat(types, " | ")
		if same[1].optional then
			union = if #types > 1 then `({union})?` else `{union}?`
		end

		return `\t{codegen.field(name)}: {union}\n`
	end

	function writer.declare(name: string, class: string, children: { Node }, below: string): string
		local groups = group(children)
		local fields = {}
		for _, key in files.sorted_keys(groups) do
			table.insert(fields, write_field(key, groups[key], below))
		end

		table.insert(fields, `\t["{BELOW}"]: {below}\n`)

		local body = `extends {get_class(class)} with\n{table.concat(fields)}end\n`
		local key = `{name} {body}`
		if not written[key] then
			written[key] = take(name, get_class(class))
			table.insert(lines, `declare extern type {written[key]} {body}`)
		end

		return written[key]
	end

	function writer.declare_below(name: string, children: { Node }): string
		local below = take(name, "Descendants")
		local names: { [string]: { Node } } = {}
		collect(children, names)

		local fields = {}
		for _, key in files.sorted_keys(names) do
			table.insert(fields, write_field(key, combine({ names[key] }, true), below))
		end

		table.insert(lines, `declare extern type {below} with\n{table.concat(fields)}end\n`)

		return below
	end

	return writer
end

--- Puts what is in the game next to what the project puts there. The project wins.
local function add(into: Mapped, nodes: { Node }, writer: Writer, below: string, depth: number)
	if #nodes == 0 then
		return
	end

	local known: { [string]: Mapped } = {}
	local children: { Mapped } = into.children or {}
	for _, child in children do
		known[child.name] = child
	end

	local own = if depth <= writer.depth then writer.declare_below(into.name, nodes) else below
	local groups = group(nodes)
	local unusual = {}

	for _, name in files.sorted_keys(groups) do
		local same = groups[name]
		local mine = known[name]

		if mine then
			for _, node in same do
				add(mine, node.children or {}, writer, own, depth + 1)
			end
		elseif #same == 1 and not same[1].optional then
			local child: Mapped = { name = name, className = same[1].class }
			table.insert(children, child)
			add(child, same[1].children or {}, writer, own, depth + 1)
		else
			for _, node in same do
				table.insert(unusual, node)
			end
		end
	end

	-- luau-lsp finds a service by its class, which has to stay
	if #unusual > 0 and depth > 1 and not into.filePaths then
		into.className = writer.declare(into.name, into.className, unusual, own)
	end

	table.insert(children, { name = BELOW, className = own })
	into.children = children
end

--[=[
	@within tree
	@function merge
	@param sourcemap Mapped -- from rogen, changed in place
	@param lock Lock
	@param known { [string]: boolean }? -- the classes luau-lsp knows
	@return Mapped
	@return string -- the definitions of the classes it uses
]=]
function tree.merge(sourcemap: Mapped, lock: Lock, known: { [string]: boolean }?): (Mapped, string)
	local places = {}
	for _, place in files.sorted_keys(lock) do
		table.insert(places, lock[place])
	end

	local services = join(places)
	local writer = make_writer(known, get_depth(services))
	local children: { Mapped } = sourcemap.children or {}
	local all: { Node } = {}

	for _, node in services do
		for _, child in node.children or {} do
			table.insert(all, child)
		end
	end

	local below = writer.declare_below("Game", all)

	for _, node in services do
		local service: Mapped? = nil
		for _, child in children do
			if child.name == node.name then
				service = child
			end
		end

		local into: Mapped = service or { name = node.name, className = node.class }
		if not service then
			table.insert(children, into)
		end

		add(into, node.children or {}, writer, below, 1)
	end

	table.insert(children, { name = BELOW, className = below })

	sourcemap.children = children

	return sourcemap, table.concat(writer.lines, "\n")
end

--[=[
	@within tree
	@function guis
	@param lock Lock
	@return { string } -- the names of the ScreenGuis of StarterGui, sorted
]=]
function tree.guis(lock: Lock): { string }
	local names = {}
	for _, nodes in lock do
		for _, service in nodes do
			for _, node in if service.name == "StarterGui" then service.children or {} else {} do
				if node.class == "ScreenGui" then
					names[node.name] = true
				end
			end
		end
	end

	return files.sorted_keys(names)
end

--[=[
	@within tree
	@function has_gui
	@param lock Lock
	@param name string
	@param children { [string]: string } -- the class of each child it must have
	@return boolean
]=]
function tree.has_gui(lock: Lock, name: string, children: { [string]: string }): boolean
	local is_found = false
	for _, nodes in lock do
		for _, service in nodes do
			for _, gui in if service.name == "StarterGui" then service.children or {} else {} do
				if gui.name ~= name then
					continue
				end

				local missing = table.clone(children)
				for _, child in gui.children or {} do
					if missing[child.name] == child.class then
						missing[child.name] = nil
					end
				end

				is_found = is_found or next(missing) == nil
			end
		end
	end

	return is_found
end

local function to_json(nodes: { Node }, indent: string): string
	if #nodes == 0 then
		return "[]"
	end

	local inner = `{indent} `
	local lines = {}

	for _, node in nodes do
		local optional = if node.optional then `, "optional": true` else ""
		local own = `"name": {serde.encode("json", node.name)}, "class": "{node.class}"{optional}`
		local children = if node.children then `, "children": {to_json(node.children, inner)}` else ""
		table.insert(lines, `{inner}\{ {own}{children} }`)
	end

	return `[\n{table.concat(lines, ",\n")}\n{indent}]`
end

--- The text of `game.lock.json`, in an order that never changes, so git shows only what did.
function tree.encode(lock: Lock): string
	local places = {}
	for _, place in files.sorted_keys(lock) do
		table.insert(places, ` {serde.encode("json", place)}: {to_json(lock[place], " ")}`)
	end

	return if #places == 0 then "\{}\n" else `\{\n{table.concat(places, ",\n")}\n}\n`
end

function tree.load(): Lock
	if not fs.isFile(LOCK) then
		return {}
	end

	local ok, lock = pcall(serde.decode, "json" :: any, fs.readFile(LOCK))
	return if ok and type(lock) == "table"
		then lock
		else error(`{LOCK} is not valid JSON, take it back from git`, 0)
end

--[=[
	@within tree
	@function place
	@param wanted Manifest
	@param id number -- the PlaceId of Studio, 0 for a file
	@return string

	The name of the place in `cloud.toml`. Fails when the game has several and this is
	none of them: what it has would replace what another place has.
]=]
function tree.place(wanted: manifest.Manifest, id: number): string
	local names = files.sorted_keys(wanted.places)
	if #names == 0 then
		return manifest.ROOT
	end

	for _, places in wanted.env_places do
		for name, known in places do
			if known == id then
				return name
			end
		end
	end

	error(`open {table.concat(names, " or ")} from Roblox: this place is none of them`, 0)
end

--- Writes `sourcemap.json`: the files of the project, from rogen, and the game.
--- The editor reads it at any time, so it is only written once it is whole.
function tree.write_sourcemap()
	if not fs.isDir(FOLDER) then
		fs.writeDir(FOLDER)
	end

	local draft = `{FOLDER}/project.json`
	local result = process.exec("rogen", { "sourcemap", "-o", draft })
	if not result.ok then
		error(`rogen could not write the sourcemap: {result.stderr}`, 0)
	end

	local sourcemap, definitions = tree.merge(serde.decode("json", fs.readFile(draft)), tree.load(), get_classes())
	local text = `-- Written by \`every sourcemap\`. Do not edit it.\n\n{definitions}`

	-- the editor asks to be reloaded each time this one is written
	if not fs.isFile(DEFINITIONS) or fs.readFile(DEFINITIONS) ~= text then
		fs.writeFile(DEFINITIONS, text)
	end

	fs.writeFile(SOURCEMAP, serde.encode("json", sourcemap))
end

--[=[
	@within tree
	@function save
	@param place string
	@param nodes { Node }
	@return boolean -- false when nothing changed
]=]
function tree.save(place: string, nodes: { Node }): boolean
	local lock = tree.load()
	lock[place] = nodes

	local text = tree.encode(lock)
	if fs.isFile(LOCK) and fs.readFile(LOCK) == text then
		return false
	end

	fs.writeFile(LOCK, text)
	tree.write_sourcemap()

	return true
end

return tree
