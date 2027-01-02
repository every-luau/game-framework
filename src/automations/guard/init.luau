--!strict

--[=[
	@class Guard

	the rules a Roblox script has to follow, run by `larvae lint`

	each rule names something that breaks a game: a server that believes the client, a save that
	gets lost, a connection that never ends. none of them says how a game should look or play
]=]

--[ TYPES ]--

type Token = { kind: string, text: string, from: number, to: number }

type Func = {
	at: number,
	open: number,
	last: number,
	parent: number,
	call: number?,
	name: string?,
	params: { string },
}

type File = {
	source: string,
	tokens: { Token },
	texts: { string },
	places: { [string]: { number } },
	strings: { number },
	comments: { { number } },
	pairs: { [number]: number },
	owner: { number },
	loops: { { number } },
	funcs: { Func },
	named: { [string]: number },
	services: { [string]: string },
	declared: { [string]: boolean },
	outside: { [string]: boolean },
	findings: { any },
}

type Range = { from: number, to: number }

--[ CONSTANTS ]--

local function set(words: string): { [string]: boolean }
	local found = {}
	for word in string.gmatch(words, "%S+") do
		found[word] = true
	end

	return found
end

local CLOSERS = { ["("] = ")", ["["] = "]", ["{"] = "}" }
local LONG_OPS = set("... ..= //= :: -> == ~= <= >= .. // += -= *= /= %= ^=")
local VALUE_BEFORE = set("( [ { , = == ~= < <= >= + - * / // % ^ .. += -= *= /= //= %= ^= ..= and or not return if elseif while until in")
local KEYWORDS = set("and break do else elseif end false for function if in local nil not or repeat return then true until while")

local SERVICES = set("Players Workspace Lighting ReplicatedStorage ReplicatedFirst ServerStorage ServerScriptService StarterGui StarterPack StarterPlayer SoundService Teams RunService UserInputService TweenService MarketplaceService HttpService CollectionService Debris TextChatService MaterialService")
local FRAME_EVENTS = set("Heartbeat Stepped RenderStepped PreSimulation PostSimulation PreRender PreAnimation")
local FRAME_METHODS = set("on_heartbeat on_pre_simulation on_post_simulation on_pre_render on_pre_animation heartbeat pre_simulation post_simulation pre_render pre_animation")
local PERSON = set("player plr character char")
local WEB_CALLS = set("GetAsync SetAsync UpdateAsync IncrementAsync RemoveAsync GetSortedAsync UserOwnsGamePassAsync GetProductInfoAsync GetProductInfo RequestAsync PostAsync TeleportAsync ReserveServerAsync PublishAsync SubscribeAsync GetFriendsAsync GetUserThumbnailAsync GetNameFromUserIdAsync GetUserIdFromNameAsync FilterStringAsync BadgeAwardAsync AwardBadge UserHasBadgeAsync")
local STORE_CALLS = set("GetAsync SetAsync UpdateAsync IncrementAsync RemoveAsync")
local CLEANING = {
	"PlayerRemoving",
	"player_removing",
	"CharacterRemoving",
	"character_removing",
	"Destroying",
	"__mode",
	"observe",
}

local GUARDS = set("pcall xpcall try retry attempt")
local RUNNERS = set("Connect connect Once once observe spawn defer delay wrap create BindToClose BindToRenderStep")
local SERVER_DECIDES = set("price cost damage dmg reward coins cash gems money currency multiplier payout balance robux xp wins")
local OLD_SCHEDULER = { wait = "task.wait", spawn = "task.spawn", delay = "task.delay" }
local OLD_METHODS = {
	SetPrimaryPartCFrame = "PivotTo",
	GetPrimaryPartCFrame = "GetPivot",
	FindPartOnRay = "workspace:Raycast",
	FindPartOnRayWithIgnoreList = "workspace:Raycast",
	FindPartOnRayWithWhitelist = "workspace:Raycast",
	FilterStringForBroadcast = "TextService:FilterStringAsync",
	TeleportPartyAsync = "TeleportAsync",
}

local OLD_CLASSES = {
	BodyVelocity = "LinearVelocity",
	BodyPosition = "AlignPosition",
	BodyGyro = "AlignOrientation",
	BodyAngularVelocity = "AngularVelocity",
	BodyForce = "VectorForce",
	BodyThrust = "VectorForce",
}

local SECRET_LINKS = { "discord.com/api/webhooks/", "discordapp.com/api/webhooks/", "hooks.slack.com/services/" }
local SECRET_KEYS = { "^sk%-[%w%-_]+$", "^gh[pousr]_%w+$", "^github_pat_", "^AIza[%w%-_]+$" }

local REMOTE_WORDS = set("OnServerEvent OnServerInvoke connect on_invoke InvokeClient unknown")
local SAVE_WORDS = set("GetDataStore ProcessReceipt PromptProductPurchaseFinished")
local SEARCHES = set("GetDescendants GetTagged WaitForChild")
local CALL_WORDS = set("loadstring getfenv setfenv require shared game new")

for word in WEB_CALLS do
	SAVE_WORDS[word] = true
end

for _, old in { OLD_SCHEDULER, OLD_METHODS } do
	for word in old do
		CALL_WORDS[word] = true
	end
end

local LONGEST_SCRIPT = 600
local LONGEST_FUNCTION = 100
local MOST_TOKENS = 30000

local NONE: { number } = {}

local exceptions = false

--[ READING ]--

local function long_bracket(source: string, at: number): number?
	local _, stop, level = string.find(source, "^%[(=*)%[", at)
	if not stop then
		return nil
	end

	local _, close = string.find(source, `]{level}]`, stop + 1, true)
	return close or #source
end

local function quoted(source: string, at: number, quote: string): number
	local index = at + 1
	while true do
		local stop = string.find(source, "[\\\n" .. quote .. "]", index)
		if not stop then
			return #source
		end

		if string.sub(source, stop, stop) ~= "\\" then
			return stop
		end

		index = stop + 2
	end
end

local function read(source: string): ({ Token }, { { number } })
	local tokens: { Token } = {}
	local comments: { { number } } = {}
	local braces: { number } = {}
	local at = 1

	local function push(kind: string, from: number, to: number, text: string?)
		table.insert(tokens, { kind = kind, text = text or string.sub(source, from, to), from = from, to = to })
	end

	local function template(from: number)
		local index = from
		while index <= #source do
			local char = string.sub(source, index, index)
			if char == "\\" then
				index += 2
			elseif char == "`" then
				push("string", from, index - 1)
				push("op", index, index, ")")
				at = index + 1

				return
			elseif char == "{" then
				push("string", from, index - 1)
				push("op", index, index, ",")
				table.insert(braces, 0)
				at = index + 1

				return
			else
				index += 1
			end
		end

		at = #source + 1
	end

	while true do
		local start = string.find(source, "%S", at)
		if not start or #tokens > MOST_TOKENS then
			break
		end

		at = start
		local char = string.sub(source, at, at)
		local two = string.sub(source, at, at + 1)

		if two == "--" then
			local stop = long_bracket(source, at + 2) or (string.find(source, "\n", at, true) or #source + 1) - 1
			table.insert(comments, { at - 1, stop })
			at = stop + 1
			continue
		end

		local _, word = string.find(source, "^[%a_][%w_]*", at)
		if word then
			local text = string.sub(source, at, word)
			table.insert(tokens, { kind = if KEYWORDS[text] then "key" else "name", text = text, from = at, to = word })
			at = word + 1
			continue
		end

		local byte = string.byte(char)
		local digit = if char == "." then string.byte(two, 2) else byte

		if digit and digit >= 48 and digit <= 57 then
			local _, stop = string.find(source, "^0[xXbB][%x_]+", at)
			if not stop then
				_, stop = string.find(source, "^[%d_%.]+", at)
				local _, power = string.find(source, "^[eE][+-]?[%d_]+", (stop :: number) + 1)
				stop = power or stop
			end

			push("number", at, stop :: number)
			at = (stop :: number) + 1
		elseif char == '"' or char == "'" then
			local stop = quoted(source, at, char)
			push("string", at, stop)
			at = stop + 1
		elseif char == "`" then
			push("op", at, at, "(")
			template(at + 1)
		elseif two == "[[" or two == "[=" and long_bracket(source, at) then
			local stop = long_bracket(source, at) :: number
			push("string", at, stop)
			at = stop + 1
		elseif char == "}" and braces[#braces] == 0 then
			table.remove(braces)
			push("op", at, at, ",")
			template(at + 1)
		else
			local three = string.sub(source, at, at + 2)
			local text = if LONG_OPS[three]
				then three
				elseif LONG_OPS[two]
				then two
				else char

			if #braces > 0 and (text == "{" or text == "}") then
				braces[#braces] += if text == "{" then 1 else -1
			end

			table.insert(tokens, { kind = "op", text = text, from = at, to = at + #text - 1 })
			at += #text
		end
	end

	return tokens, comments
end

--[ STRUCTURE ]--

local function wants_value(tokens: { Token }, at: number): boolean
	local before = tokens[at - 1]
	return before ~= nil and before.kind ~= "string" and VALUE_BEFORE[before.text] == true
end

local function function_name(tokens: { Token }, at: number): string?
	local after = tokens[at + 1]
	if after and after.kind == "name" then
		local last = at + 1
		while tokens[last + 1] and (tokens[last + 1].text == "." or tokens[last + 1].text == ":") do
			last += 2
		end

		return tokens[last] and tokens[last].text
	end

	local equals, name = tokens[at - 1], tokens[at - 2]
	if equals and name and equals.text == "=" and name.kind == "name" then
		return name.text
	end

	return nil
end

local function parameters(tokens: { Token }, open: number, close: number): { string }
	local names: { string } = {}
	local depth = 0

	for index = open + 1, close - 1 do
		local text = tokens[index].text
		if text == "(" or text == "{" or text == "<" or text == "[" then
			depth += 1
		elseif text == ")" or text == "}" or text == ">" or text == "]" then
			depth -= 1
		elseif depth == 0 and (index == open + 1 or tokens[index - 1].text == ",") then
			table.insert(names, text)
		end
	end

	return names
end

local function understand(source: string, tokens: { Token }, comments: { { number } }): File?
	local file: File = {
		source = source,
		tokens = tokens,
		texts = {},
		places = {},
		strings = {},
		comments = comments,
		pairs = {},
		owner = {},
		loops = {},
		funcs = {},
		named = {},
		services = {},
		declared = {},
		outside = {},
		findings = {},
	}

	local stack: { { kind: string, at: number, func: number } } = {}
	local func = 0
	local branch_value = false

	for index, token in tokens do
		local text = if token.kind == "string" then "" else token.text
		local top = stack[#stack]
		local value = branch_value

		branch_value = false
		file.owner[index] = func
		file.texts[index] = text

		if token.kind == "name" then
			local places = file.places[text]
			if places then
				table.insert(places, index)
			else
				file.places[text] = { index }
			end

			continue
		elseif token.kind ~= "op" and token.kind ~= "key" then
			if token.kind == "string" then
				table.insert(file.strings, index)
			end

			continue
		end

		if CLOSERS[text] then
			table.insert(stack, { kind = text, at = index, func = func })
		elseif text == ")" or text == "]" or text == "}" then
			if not top or CLOSERS[top.kind] ~= text then
				return nil
			end

			table.remove(stack)
			file.pairs[top.at] = index
			file.pairs[index] = top.at
		elseif text == "function" then
			local opened: Func = {
				at = index,
				open = 0,
				last = #tokens,
				parent = func,
				call = if top and top.kind == "(" then top.at else nil,
				name = function_name(tokens, index),
				params = {},
			}

			table.insert(file.funcs, opened)

			table.insert(stack, { kind = "function", at = index, func = func })
			func = #file.funcs
			file.owner[index] = func
		elseif text == "if" then
			table.insert(stack, {
				kind = if value or wants_value(tokens, index)
					then "choice"
					else "block",
				at = index,
				func = func,
			})
		elseif text == "then" or text == "else" or text == "elseif" then
			if not top then
				return nil
			end

			if top.kind == "choice" then
				branch_value = text ~= "elseif"

				if text == "else" then
					table.remove(stack)
				end
			end
		elseif text == "while" or text == "for" then
			table.insert(stack, { kind = "loop", at = index, func = func })
		elseif text == "do" then
			if not top or top.kind ~= "loop" then
				table.insert(stack, { kind = "block", at = index, func = func })
			else
				top.kind = "body"
			end
		elseif text == "repeat" then
			table.insert(stack, { kind = "repeat", at = index, func = func })
		elseif text == "end" or text == "until" then
			if not top or CLOSERS[top.kind] or (text == "until") ~= (top.kind == "repeat") then
				return nil
			end

			table.remove(stack)
			file.pairs[top.at] = index

			if top.kind == "function" then
				file.funcs[func].last = index
				func = top.func
			elseif top.kind == "body" or top.kind == "repeat" then
				table.insert(file.loops, { top.at, index })
			end
		end
	end

	if #stack > 0 then
		return nil
	end

	for index, found in file.funcs do
		local open = found.at + 1
		while tokens[open] and tokens[open].text ~= "(" do
			open += 1
		end

		local close = file.pairs[open]
		if not close then
			return nil
		end

		found.open = open
		found.params = parameters(tokens, open, close)

		if found.name then
			file.named[found.name] = index
			file.declared[found.name] = true
		end

		for _, name in found.params do
			file.declared[name] = true
		end
	end

	for index, token in tokens do
		local before = tokens[index - 1]
		if token.kind == "name" and before and (before.text == "local" or before.text == "const") then
			file.declared[token.text] = true

			if file.owner[index] == 0 then
				file.outside[token.text] = true
			end

			local call = index + 2
			if tokens[index + 1] and tokens[index + 1].text == "=" and tokens[call] and tokens[call].text == "game" then
				local method, name = tokens[call + 2], tokens[call + 4]
				if method and method.text == "GetService" and name and name.kind == "string" then
					file.services[token.text] = string.sub(name.text, 2, -2)
				end
			end
		end
	end

	return file
end

--[ QUESTIONS ]--

local function text_at(file: File, index: number): string
	return file.texts[index] or ""
end

local function spots(file: File, words: { [string]: any }): { number }
	local found = {}
	for word in words do
		for _, index in file.places[word] or NONE do
			table.insert(found, index)
		end
	end

	return found
end

local function mentions(file: File, from: number, to: number, name: string): boolean
	for _, index in file.places[name] or NONE do
		if index >= from and index <= to then
			return true
		end
	end

	return false
end

local function is_field(file: File, index: number): boolean
	local before = text_at(file, index - 1)
	return before == "." or before == ":"
end

local function is_method(file: File, index: number): boolean
	return text_at(file, index - 1) == ":" and text_at(file, index + 1) == "("
end

local function is_global(file: File, index: number): boolean
	return not is_field(file, index) and not file.declared[text_at(file, index)]
end

local function arguments(file: File, open: number): { Range }
	local close = file.pairs[open]
	local found: { Range } = {}

	if not close or close == open + 1 then
		return found
	end

	local from, index = open + 1, open + 1
	while index < close do
		local last = file.pairs[index]

		if text_at(file, index) == "," then
			table.insert(found, { from = from, to = index - 1 })
			from = index + 1
		elseif last and last > index then
			index = last
		end

		index += 1
	end

	table.insert(found, { from = from, to = close - 1 })

	return found
end

local function chain_start(file: File, last: number): number
	local index = last
	while index > 1 do
		local text = text_at(file, index)
		local open = file.pairs[index]

		if (text == ")" or text == "]") and open and open < index then
			local before = file.tokens[open - 1]
			if not before or (before.kind ~= "name" and before.text ~= ")" and before.text ~= "]") then
				return open
			end

			index = open - 1
		elseif is_field(file, index) then
			index -= 2
		else
			return index
		end
	end

	return math.max(index, 1)
end

local function service_of(file: File, first: number): string?
	local text = text_at(file, first)
	if text == "workspace" or text == "Workspace" then
		return "Workspace"
	end

	if text == "game" and text_at(file, first + 2) == "GetService" then
		local name = file.tokens[first + 4]
		return if name then string.sub(name.text, 2, -2) else nil
	end

	return file.services[text]
end

local function called_with(file: File, func: number): number?
	return file.funcs[func].call
end

local function handler(file: File, range: Range): number?
	if text_at(file, range.from) == "function" then
		for index, func in file.funcs do
			if func.at == range.from then
				return index
			end
		end
	end

	return if range.from == range.to
		then file.named[text_at(file, range.from)]
		else nil
end

local function each_owner(file: File, index: number, visit: (func: number) -> boolean?): boolean
	local func = file.owner[index]
	while func and func > 0 do
		if visit(func) then
			return true
		end

		func = file.funcs[func].parent
	end

	return false
end

local function in_loop(file: File, index: number): boolean
	for _, loop in file.loops do
		if loop[1] < index and index < loop[2] and file.owner[loop[1]] == file.owner[index] then
			return true
		end
	end

	return false
end

local function report(file: File, lint: string, from: number, to: number, message: string, help: string)
	table.insert(file.findings, {
		span = { file.tokens[from].from - 1, file.tokens[to].to },
		lint = lint,
		message = message,
		help = help,
	})
end

local function report_file(file: File, lint: string, message: string, help: string)
	table.insert(file.findings, { span = { 0, 0 }, lint = lint, message = message, help = help })
end

--[ REMOTES ]--

type Proof = {
	checked: boolean,
	number: boolean,
	finite: boolean,
	used: boolean,
}

local function prove(file: File, func: number, name: string): Proof
	local proof = { checked = false, number = false, finite = false, used = false }
	local found = file.funcs[func]

	local first = file.pairs[found.open] + 1

	if name == "..." then
		for index = first, found.last do
			proof.used = proof.used or file.texts[index] == "..."
		end
	end

	for _, index in file.places[name] or NONE do
		if index < first or index > found.last or is_field(file, index) then
			continue
		end

		proof.used = true
		local before, after = text_at(file, index - 1), text_at(file, index + 1)
		local caller = string.lower(text_at(file, index - 2))
		local compared = file.tokens[index + 2]

		if after == "==" or after == "~=" then
			if compared
				and (compared.kind == "string"
					or compared.kind == "number"
					or compared.text == "true"
					or compared.text == "false") then
				proof.checked = true
				proof.finite = true
			elseif compared and compared.text == name then
				proof.finite = true
			end
		elseif after == "%" then
			proof.finite = true
		end

		if before == "[" and after == "]" then
			proof.checked = true
			proof.finite = true
		elseif before == "(" and (caller == "type" or caller == "typeof") then
			proof.checked = true
			local kind = file.tokens[index + 3]

			if kind and kind.kind == "string" and string.sub(kind.text, 2, -2) == "number" then
				proof.number = true
			end
		elseif before == "(" and caller == "tonumber" then
			proof.checked = true
			proof.number = true
		elseif before == "(" and caller == "tostring" then
			proof.checked = true
		elseif before == "(" or before == "," then
			local open = index - 1
			while open > 0 and text_at(file, open) ~= "(" do
				local start = file.pairs[open]
				open = if start and start < open then start - 1 else open - 1
			end

			local callee = string.lower(text_at(file, open - 1))
			if string.find(callee, "^is")
				or string.find(callee, "check")
				or string.find(callee, "valid")
				or string.find(callee, "sanit")
				or string.find(callee, "parse") then
				proof.checked = true
				proof.finite = true
			end
		end
	end

	return proof
end

local function is_limited(file: File, func: number): boolean
	local found = file.funcs[func]
	for word in file.places do
		local plain = string.lower(word)
		local limits = plain == "clock"
			or plain == "getservertimenow"
			or string.find(plain, "cooldown")
			or string.find(plain, "limit")
			or string.find(plain, "throttle")
			or string.find(plain, "debounce")

		if limits and mentions(file, found.open, found.last, word) then
			return true
		end
	end

	return false
end

local function trusts_amount(file: File, func: number)
	local found = file.funcs[func]
	for index, name in found.params do
		if index > 1 and SERVER_DECIDES[string.lower(name)] then
			report(
				file,
				"client_decides",
				found.at,
				file.pairs[found.open],
				`the client sends \`{name}\`, and a cheater sends any value`,
				"let the client say what it wants, like an item's id, and look the amount up on the server"
			)
		end
	end
end

local function remote_handler(file: File, func: number, limited: boolean)
	local found = file.funcs[func]
	local close = file.pairs[found.open]
	trusts_amount(file, func)

	for index, name in found.params do
		if index == 1 and name ~= "..." then
			continue
		end

		local proof = prove(file, func, name)
		if not proof.used then
			continue
		end

		if not proof.checked then
			report(
				file,
				"unchecked_remote",
				found.at,
				close,
				`\`{name}\` comes from the client and is used without a check`,
				`refuse anything else first: if typeof({name}) ~= "string" then return end`
			)
		elseif proof.number and not proof.finite then
			report(
				file,
				"remote_nan",
				found.at,
				close,
				`\`{name}\` can be nan, which passes every < and > check`,
				`refuse it: if {name} ~= {name} then return end`
			)
		end
	end

	if limited and not is_limited(file, func) then
		report(
			file,
			"unlimited_remote",
			found.at,
			close,
			"a cheater can fire this remote thousands of times a second",
			"keep the os.clock() of each player's last call and refuse one that comes too soon, or use every/ratelimit"
		)
	end
end

local function is_secret(text: string): boolean
	for _, link in SECRET_LINKS do
		if string.find(text, link, 1, true) then
			return true
		end
	end

	for _, key in SECRET_KEYS do
		if string.find(text, key) then
			return true
		end
	end

	return false
end

local function check_remotes(file: File)
	for _, index in spots(file, REMOTE_WORDS) do
		local text = file.texts[index]
		if text == "OnServerEvent" and text_at(file, index + 1) == ":" then
			local method, open = text_at(file, index + 2), index + 3
			local first = arguments(file, open)[1]
			local func = if first and (method == "Connect" or method == "Once")
				then handler(file, first)
				else nil
			if func then
				remote_handler(file, func, true)
			end
		elseif text == "OnServerInvoke" and text_at(file, index + 1) == "=" then
			local func = handler(file, { from = index + 2, to = index + 2 })
			if func then
				remote_handler(file, func, true)
			end
		elseif (text == "connect" or text == "on_invoke") and is_method(file, index) then
			local root = text_at(file, chain_start(file, index))
			local first = arguments(file, index + 1)[1]
			local func = if first and string.find(root, "[Rr]emote")
				then handler(file, first)
				else nil
			local person = func and file.funcs[func].params[1]
			if func and person and string.find(string.lower(person), "^_?pl") then
				trusts_amount(file, func)
			end
		elseif text == "InvokeClient" and is_method(file, index) then
			report(
				file,
				"invoke_client",
				index,
				index,
				"a client that never answers blocks the server forever",
				"fire a RemoteEvent, and let the client answer with another one"
			)
		elseif text == "unknown"
			and file.places.Network
			and text_at(file, index + 1) == "("
			and text_at(file, index - 2) == "Schema" then
			report(
				file,
				"unchecked_remote",
				index - 2,
				index,
				"Schema.unknown lets the client send anything",
				"describe the value: Schema.string(1, 30), Schema.int(1, 100), Schema.struct({ ... })"
			)
		end
	end

	for _, index in file.strings do
		local token = file.tokens[index]
		local inside = if string.find(token.text, "^[\"']")
			then string.sub(token.text, 2, -2)
			else token.text
		if #inside < 10 then
			continue
		end

		if is_secret(inside) then
			report(
				file,
				"secret_in_code",
				index,
				index,
				"a secret is written in the code, where anyone with the place can read it",
				"store it in the experience's secrets and read it with HttpService:GetSecret"
			)
		end
	end
end

--[ SAVING ]--

local function is_guarded(file: File, index: number): boolean
	return each_owner(file, index, function(func)
		local open = called_with(file, func)
		if open and not RUNNERS[text_at(file, open - 1)] then
			return true
		end

		local name = file.funcs[func].name
		if not name then
			return false
		end

		for _, at in spots(file, GUARDS) do
			if text_at(file, at + 1) == "(" and mentions(file, at + 2, file.pairs[at + 1], name) then
				return true
			end
		end

		return false
	end)
end

local function check_saving(file: File)
	for _, index in spots(file, SAVE_WORDS) do
		local text = file.texts[index]
		if text == "GetDataStore" and is_method(file, index) then
			report(
				file,
				"own_data_store",
				index,
				index,
				"player data saved by hand gets lost or doubled when a player changes server",
				"use the place's data module, or every/tome or ProfileStore, which lock the data to one server"
			)
		end

		if WEB_CALLS[text] and is_method(file, index) and not is_guarded(file, index) then
			report(
				file,
				"unguarded_call",
				index,
				index,
				`{text} fails when Roblox has a problem, and stops the script`,
				"call it inside a pcall, and handle the case where it failed"
			)
		end

		if STORE_CALLS[text] and is_method(file, index) then
			local key = arguments(file, index + 1)[1]
			if key and (mentions(file, key.from, key.to, "Name") or mentions(file, key.from, key.to, "DisplayName")) then
				report(
					file,
					"save_by_name",
					key.from,
					key.to,
					"a player who changes their name loses this save",
					"use player.UserId in the key"
				)
			end
		end

		if text == "ProcessReceipt" and text_at(file, index + 1) == "=" then
			local func = handler(file, { from = index + 2, to = index + 2 })
			if func then
				local found = file.funcs[func]
				if not mentions(file, found.open, found.last, "NotProcessedYet") then
					report(
						file,
						"receipt_always_granted",
						index,
						index,
						"a player who paid gets nothing when the reward fails",
						"return NotProcessedYet unless the reward is saved: Roblox asks again later"
					)
				end

				if not file.places.PurchaseId then
					report(
						file,
						"receipt_not_remembered",
						index,
						index,
						"the same receipt can come twice and give the reward twice",
						"save its PurchaseId with the reward, and give nothing the second time"
					)
				end
			end
		elseif text == "PromptProductPurchaseFinished" then
			report(
				file,
				"unproven_purchase",
				index,
				index,
				"this event doesn't prove that the player paid",
				"give products in ProcessReceipt only"
			)
		end
	end
end

--[ LIFETIME ]--

local function is_callback(file: File, func: number): boolean
	local open = called_with(file, func)
	return open ~= nil and text_at(file, open - 1) == "Connect"
end

local function check_connections(file: File)
	for _, index in file.places.Connect or NONE do
		if not is_method(file, index) then
			continue
		end

		local first = chain_start(file, index)
		local close = file.pairs[index + 1]
		local after = text_at(file, close + 1)
		local before = file.tokens[first - 1]
		local dropped = after ~= "." and after ~= ":" and not wants_value(file.tokens, first)
		local event = text_at(file, index - 2)

		if dropped and before and before.text == "," then
			dropped = false
		end

		if dropped and service_of(file, first) then
			local repeats = in_loop(file, index)
				or each_owner(file, index, function(func)
					for _, name in file.funcs[func].params do
						if PERSON[string.lower(name)] then
							return true
						end
					end

					return is_callback(file, func)
				end)

			if repeats then
				report(
					file,
					"endless_connection",
					first,
					index,
					`a new connection to {event} is made each time, and none ever ends`,
					"keep it and disconnect it when it is over, connect once outside, or give it to a Void or a Trove"
				)
			end
		end

		if event == "PlayerAdded" and not file.places.GetPlayers then
			report(
				file,
				"missed_players",
				first,
				index,
				"a player who joined before this line runs is never set up",
				"also go through Players:GetPlayers() with the same function"
			)
		end
	end
end

local function check_player_tables(file: File)
	for _, word in CLEANING do
		if file.places[word] then
			return
		end
	end

	local told: { [string]: boolean } = {}

	-- Observe.players() says when they leave too, so there an entry set to nil is enough.
	if file.places.Observe and file.places.players then
		for _, key in spots(file, PERSON) do
			if text_at(file, key + 1) == "]" and text_at(file, key + 2) == "=" and text_at(file, key + 3) == "nil" then
				told[text_at(file, key - 2)] = true
			end
		end
	end

	for _, key in spots(file, PERSON) do
		local name = text_at(file, key - 2)
		local kept = text_at(file, key - 1) == "["
			and text_at(file, key + 1) == "]"
			and text_at(file, key + 2) == "="
			and text_at(file, key + 3) ~= "nil"
			and file.outside[name]
			and not is_field(file, key - 2)

		if kept and not told[name] then
			told[name] = true
			report(
				file,
				"kept_players",
				key - 2,
				key + 1,
				`\`{name}\` keeps every player who ever came, and memory grows until the server dies`,
				`empty it when they leave: Players.PlayerRemoving:Connect(function(player) {name}[player] = nil end)`
			)
		end
	end
end

--[ SPEED ]--

local function is_frame(file: File, func: number): boolean
	local name = file.funcs[func].name
	if name and FRAME_METHODS[name] then
		return true
	end

	local open = called_with(file, func)
	if not open then
		return false
	end

	local caller = text_at(file, open - 1)
	return caller == "BindToRenderStep"
		or (caller == "Connect"
			and FRAME_EVENTS[text_at(file, open - 3)] == true
			and service_of(file, chain_start(file, open - 1)) == "RunService")
end

local function rests(file: File, from: number, to: number): boolean
	for index = from, to do
		local text = text_at(file, index)
		if text == "break" or text == "return" or text == "error" then
			return true
		end

		if file.tokens[index].kind == "name"
			and (string.find(string.lower(text), "wait")
				or string.find(text, "Async")
				or string.find(string.lower(text), "yield")) then
			return true
		end
	end

	return false
end

local function check_speed(file: File)
	for _, loop in file.loops do
		local from, to = loop[1], loop[2]
		local endless = (text_at(file, from) == "while"
			and text_at(file, from + 1) == "true"
			and text_at(file, from + 2) == "do")
			or (text_at(file, from) == "repeat" and text_at(file, to + 1) == "false")

		if endless and not rests(file, from, to) then
			report(
				file,
				"loop_without_rest",
				from,
				from,
				"this loop never rests, and freezes the game",
				"put a task.wait() in it"
			)
		end
	end

	for _, index in spots(file, SEARCHES) do
		local text = file.texts[index]

		if is_method(file, index) then
			local frame = each_owner(file, index, function(func)
				return is_frame(file, func)
			end)

			if frame then
				report(
					file,
					"search_each_frame",
					index,
					index,
					`{text} runs at every frame`,
					"look once outside, keep the result, and follow what is added or removed"
				)
			end
		end
	end
end

--[ OLD AND UNSAFE ]--

local function check_calls(file: File)
	for _, index in spots(file, CALL_WORDS) do
		local text = file.texts[index]
		local after = text_at(file, index + 1)

		if after == "(" and OLD_SCHEDULER[text] and is_global(file, index) then
			report(file, "old_scheduler", index, index, `{text} is old and can run late`, `use {OLD_SCHEDULER[text]}`)
		elseif OLD_METHODS[text] and is_method(file, index) then
			report(file, "old_api", index, index, `{text} is no longer maintained by Roblox`, `use {OLD_METHODS[text]}`)
		elseif text == "loadstring" and after == "(" and is_global(file, index) then
			report(
				file,
				"runs_text",
				index,
				index,
				"loadstring runs any text as code, which is how games get taken over",
				"write the code in a ModuleScript"
			)
		elseif (text == "getfenv" or text == "setfenv") and is_global(file, index) then
			report(
				file,
				"runs_text",
				index,
				index,
				`{text} hides what the code does and slows it down`,
				"pass values as arguments"
			)
		elseif text == "require" and after == "(" and file.tokens[index + 2].kind == "number" and is_global(file, index) then
			report(
				file,
				"remote_module",
				index,
				index + 2,
				"the owner of this asset can change what it does in your game at any time",
				"put a copy of the module in the place"
			)
		elseif text == "shared" and is_global(file, index) and (after == "." or after == "[") then
			report(file, "shared_table", index, index, "any script can change `shared`", "put it in a ModuleScript")
		elseif text == "game" and after == "." and SERVICES[text_at(file, index + 2)] and is_global(file, index) then
			local name = text_at(file, index + 2)
			report(
				file,
				"service_by_name",
				index,
				index + 2,
				`game.{name} breaks when the service is renamed or not loaded yet`,
				`use game:GetService("{name}")`
			)
		elseif text == "new" and text_at(file, index - 2) == "Instance" and after == "(" then
			local given = arguments(file, index + 1)
			local class = if given[1] then file.tokens[given[1].from] else nil
			local better = if class and class.kind == "string"
				then OLD_CLASSES[string.sub(class.text, 2, -2)]
				else nil

			if better then
				report(
					file,
					"old_api",
					index + 2,
					index + 2,
					"this body mover is no longer maintained by Roblox",
					`use {better}`
				)
			end

			if #given > 1 then
				report(
					file,
					"parent_first",
					index - 2,
					index,
					"the instance is sent to every player before its properties are set, then again for each one",
					"set its properties, then its Parent last"
				)
			end
		end
	end
end

--[ THE FILE ]--

local function line_starts(source: string): { number }
	local starts = { 1 }
	local at = string.find(source, "\n", 1, true)

	while at do
		table.insert(starts, at + 1)
		at = string.find(source, "\n", at + 1, true)
	end

	return starts
end

local function line_of(starts: { number }, position: number): number
	local low, high = 1, #starts
	while low < high do
		local middle = (low + high + 1) // 2
		if starts[middle] <= position then
			low = middle
		else
			high = middle - 1
		end
	end

	return low
end

local function check_file(file: File)
	local strict = false
	for _, comment in file.comments do
		local text = string.sub(file.source, comment[1] + 1, comment[2])
		if string.find(text, "^%-%-!strict%s*$") then
			strict = true
		end

		local inside = string.match(text, "^%-+%[?=*%[?%s*(.*)") or ""
		if not exceptions and (string.find(inside, "^larvae:") or string.find(inside, "^selene:")) then
			table.insert(file.findings, {
				span = comment,
				lint = "silenced_rule",
				message = "a comment can't turn a rule off",
				help = "change the code until the rule passes",
			})
		end
	end

	local only_types = string.find(file.source, "type function ", 1, true) ~= nil
	if not strict and not only_types and #file.tokens > 0 then
		report_file(file, "not_strict", "Luau doesn't check the types of this script", "start it with --!strict")
	end

	local starts = line_starts(file.source)
	local lines = #starts

	if lines > LONGEST_SCRIPT then
		report_file(
			file,
			"long_script",
			`this script has {lines} lines`,
			"split it into modules that each do one thing"
		)
	end

	for _, func in file.funcs do
		local length = line_of(starts, file.tokens[func.last].from) - line_of(starts, file.tokens[func.at].from)
		if length > LONGEST_FUNCTION and func.parent == 0 then
			report(
				file,
				"long_function",
				func.at,
				func.at,
				`this function has {length} lines`,
				"split it into smaller functions"
			)
		end
	end
end

--[ LIFECYCLE ]--

local function lint(source: string)
	local tokens, comments = read(source)
	local file = if #tokens > MOST_TOKENS
		then nil
		else understand(source, tokens, comments)

	if not file then
		return {
			findings = {
				{
					span = { 0, 0 },
					lint = "unread_script",
					message = if #tokens > MOST_TOKENS
						then "this script is too big to be checked"
						else "this script can't be read",
					help = if #tokens > MOST_TOKENS
						then "split it into modules"
						else "look for a missing end or bracket",
				},
			},
			comments = {},
		}
	end

	check_file(file)
	check_remotes(file)
	check_saving(file)
	check_connections(file)
	check_player_tables(file)
	check_speed(file)
	check_calls(file)

	return { findings = file.findings, comments = if exceptions then file.comments else {} }
end

return {
	init = function(config: { [string]: any })
		exceptions = config.exceptions == true
	end,

	frontend = {
		compile = function(source: string): string
			return source
		end,
		lint = lint,
	},
}
