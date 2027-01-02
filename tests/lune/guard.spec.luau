--!strict

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local Lest = require("@lest")

local Guard = require("../../src/automations/guard")

local describe, it, expect = Lest.describe, Lest.it, Lest.expect

type Case = { bad: { string }, good: { string } }

local PLAYERS = `local Players = game:GetService("Players")\n`
local RUN = `local RunService = game:GetService("RunService")\n`

local CASES: { [string]: Case } = {
	unchecked_remote = {
		bad = {
			"R.OnServerEvent:Connect(function(player, id) if limit(player) then give(player, id) end end)",
			"local function buy(player, id) if limit(player) then give(player, id) end end\nR.OnServerEvent:Connect(buy)",
			"R.OnServerInvoke = function(player, id) if limit(player) then return give(player, id) end end",
			'Network.define("A", { Buy = Network.reliable(Schema.unknown()):client() })',
		},
		good = {
			'R.OnServerEvent:Connect(function(player, id) if limit(player) or typeof(id) ~= "string" then return end give(player, id) end)',
			"R.OnServerEvent:Connect(function(player, id: unknown) if limit(player) then return end local item = Items[id] end)",
			"R.OnServerEvent:Connect(function(player, id) if limit(player) or not is_item(id) then return end give(id) end)",
			"R.OnServerEvent:Connect(function(player, _id) if limit(player) then return end open(player) end)",
			'Network.define("A", { Buy = Network.reliable(Schema.string(1, 30)):client() })',
		},
	},
	remote_nan = {
		bad = {
			'R.OnServerEvent:Connect(function(player, n) if limit(player) or type(n) ~= "number" then return end move(n) end)',
		},
		good = {
			'R.OnServerEvent:Connect(function(player, n) if limit(player) or type(n) ~= "number" or n ~= n then return end move(n) end)',
			'R.OnServerEvent:Connect(function(player, n) if limit(player) or type(n) ~= "number" or n % 1 ~= 0 then return end move(n) end)',
		},
	},
	unlimited_remote = {
		bad = { "R.OnServerEvent:Connect(function(player) open(player) end)" },
		good = {
			"R.OnServerEvent:Connect(function(player) if os.clock() - (last[player] or 0) < 1 then return end open(player) end)",
			"R.OnClientEvent:Connect(function(thing) open(thing) end)",
		},
	},
	client_decides = {
		bad = {
			"Remotes.Buy:connect(function(player, item, price) buy(player, item, price) end)",
			'R.OnServerEvent:Connect(function(player, damage) if limit(player) or type(damage) ~= "number" or damage ~= damage then return end end)',
		},
		good = {
			"Remotes.Buy:connect(function(player, item) buy(player, item) end)",
			"Remotes.Sold:connect(function(item, price) show(item, price) end)",
			"purchased:connect(function(player, price) log(player, price) end)",
		},
	},
	invoke_client = { bad = { "Ask:InvokeClient(player)" }, good = { "Ask:FireClient(player)" } },
	secret_in_code = {
		bad = {
			'local url = "https://discord.com/api/webhooks/123/abc"',
			"local url = `https://discord.com/api/webhooks/{x}`",
		},
		good = { 'local url = "https://discord.com/invite/abc"', 'local id = "sk-"' },
	},
	own_data_store = {
		bad = { 'local store = DataStoreService:GetDataStore("Coins")' },
		good = { 'local store = DataStoreService:GetOrderedDataStore("Wins")' },
	},
	save_by_name = {
		bad = {
			"pcall(function() store:SetAsync(player.Name, 1) end)",
			"pcall(function() store:GetAsync(`p_{player.Name}`) end)",
		},
		good = { "pcall(function() store:GetAsync(`p_{player.UserId}`) end)" },
	},
	unguarded_call = {
		bad = {
			"local info = MarketplaceService:GetProductInfoAsync(1)",
			"task.spawn(function() store:GetAsync(1) end)", "event:Connect(function() store:GetAsync(1) end)",
		},
		good = {
			"local ok = pcall(function() return store:GetAsync(1) end)",
			"local ok = pcall(store.GetAsync, store, 1)",
			"local function load() return store:GetAsync(1) end\nlocal ok = pcall(load)",
			"Future.new(function() return store:GetAsync(1) end)",
			"request(self, function() return store:GetAsync(1) end)",
		},
	},
	receipt_always_granted = {
		bad = {
			"M.ProcessReceipt = function(r) save(r.PurchaseId) return Enum.ProductPurchaseDecision.PurchaseGranted end",
		},
		good = {
			"M.ProcessReceipt = function(r) if save(r.PurchaseId) then return D.PurchaseGranted end return D.NotProcessedYet end",
		},
	},
	receipt_not_remembered = {
		bad = {
			"M.ProcessReceipt = function(r) if give(r.PlayerId) then return D.PurchaseGranted end return D.NotProcessedYet end",
		},
		good = {
			"M.ProcessReceipt = function(r) if save(r.PurchaseId) then return D.PurchaseGranted end return D.NotProcessedYet end",
		},
	},
	unproven_purchase = {
		bad = { "M.PromptProductPurchaseFinished:Connect(give)" },
		good = { "M.PromptGamePassPurchaseFinished:Connect(give)" },
	},
	endless_connection = {
		bad = {
			`{RUN}event:Connect(function() RunService.Heartbeat:Connect(step) end)`,
			`{RUN}local function setup(character) RunService.Heartbeat:Connect(step) end`,
			"for i = 1, 3 do workspace.ChildAdded:Connect(step) end",
			"local function setup(player) other() workspace.Part.Touched:Connect(step) end",
		},
		good = {
			`{RUN}RunService.Heartbeat:Connect(step)`,
			`{RUN}local function start() RunService.Heartbeat:Connect(step) end`,
			`{RUN}local function setup(character) local c = RunService.Heartbeat:Connect(step) return c end`,
			`{RUN}local function setup(player) void:add(RunService.Heartbeat:Connect(step)) end`,
			`{RUN}local function setup(player) return RunService.Heartbeat:Connect(step) end`,
			`{RUN}local function setup(player) connections[player] = RunService.Heartbeat:Connect(step) end`,
			"for _, button in buttons do button.Activated:Connect(press) end",
			"local function setup(player) player.CharacterAdded:Connect(spawned) end",
		},
	},
	missed_players = {
		bad = { `{PLAYERS}Players.PlayerAdded:Connect(join)` },
		good = {
			`{PLAYERS}Players.PlayerAdded:Connect(join)\nfor _, player in Players:GetPlayers() do join(player) end`,
		},
	},
	kept_players = {
		bad = {
			"local coins = {}\nlocal function join(player) coins[player] = 1 end",
			"local coins = {}\nObserve.players():listen(function(player) coins[player] = 1 end)",
		},
		good = {
			"local coins = {}\nlocal function join(player) coins[player] = 1 end\nPlayers.PlayerRemoving:Connect(function(player) coins[player] = nil end)",
			"local coins = {}\nObserve.players():listen(function(player, alive) if alive then coins[player] = 1 else coins[player] = nil end end)",
			"local function count() local seen = {} for _, player in list do seen[player] = true end return seen end",
			'local coins = setmetatable({}, { __mode = "k" })\nlocal function join(player) coins[player] = 1 end',
		},
	},
	loop_without_rest = {
		bad = { "while true do step() end", "repeat step() until false" },
		good = {
			"while true do step() task.wait() end",
			"while true do if step() then break end end",
			"while running do step() end",
			"repeat step() until done",
		},
	},
	search_each_frame = {
		bad = {
			`{RUN}RunService.Heartbeat:Connect(function() for _, p in workspace:GetDescendants() do move(p) end end)`,
			"function Coins:heartbeat() Tags:GetTagged('Coin') end",
			"function Coins.on_heartbeat(self: Coins) Tags:GetTagged('Coin') end",
		},
		good = {
			`{RUN}local parts = workspace:GetDescendants()\nRunService.Heartbeat:Connect(function() move(parts) end)`,
			"button.Activated:Connect(function() workspace:GetDescendants() end)",
		},
	},
	old_scheduler = {
		bad = { "wait(1)", "spawn(function() end)" },
		good = {
			"task.wait(1)",
			"local function wait(n) end\nwait(1)",
			"signal:wait()",
			"local delay = 1\nlocal x = (delay)",
		},
	},
	old_api = {
		bad = { "model:SetPrimaryPartCFrame(cf)", 'local v = Instance.new("BodyVelocity")' },
		good = { "model:PivotTo(cf)", 'local v = Instance.new("LinearVelocity")' },
	},
	parent_first = {
		bad = { 'local p = Instance.new("Part", workspace)' },
		good = { 'local p = Instance.new("Part")', "local v = Vector3.new(1, 2)" },
	},
	service_by_name = {
		bad = { "local p = game.Players", "game.Workspace.Part:Destroy()" },
		good = { 'local p = game:GetService("Players")', "local id = game.PlaceId", "local p = config.game.Players" },
	},
	shared_table = {
		bad = { "shared.coins = 1" },
		good = { "local shared = {}\nshared.coins = 1", 'local a = require("@addons/shared/rig")' },
	},
	runs_text = { bad = { 'loadstring("x")()', "getfenv().x = 1" }, good = { "local x = module.loadstring" } },
	remote_module = { bad = { "local m = require(123456)" }, good = { 'local m = require("@pkg/signal")' } },
	silenced_rule = {
		bad = { "-- larvae: allow(guard.old_api)\nlocal x = 1", "--[[ selene: allow(x) ]] local x = 1" },
		good = { "-- larvae finds the mistakes\nlocal x = 1" },
	},
	unread_script = {
		bad = { "if x then", "local a = (1", string.rep("x = 1\n", 11000) },
		good = { string.rep("x = 1\n", 500) },
	},
	long_script = { bad = { string.rep("local x = 1\n", 700) }, good = { string.rep("local x = 1\n", 100) } },
	long_function = {
		bad = { `local function f()\n{string.rep("x()\n", 120)}end` },
		good = { `local function f()\n{string.rep("x()\n", 50)}end` },
	},
}

local function broken(source: string): { [string]: number }
	local found = {}
	for _, finding in Guard.frontend.lint(source).findings do
		found[finding.lint] = (found[finding.lint] or 0) + 1
	end

	return found
end

describe("guard", function()
	for lint, case in CASES do
		it(`{lint} refuses what is broken`, function()
			for _, source in case.bad do
				expect(
					if broken(`--!strict\n{source}`)[lint]
						then "refused"
						else source
				).toBe("refused")
			end
		end)

		it(`{lint} accepts what works`, function()
			for _, source in case.good do
				expect(`{source} -> {serde.encode("json", broken(`--!strict\n{source}`))}`).toBe(
					`{source} -> {serde.encode("json", {})}`
				)
			end
		end)
	end

	it("not_strict wants --!strict", function()
		expect(broken("local x = 1").not_strict).toBe(1)
		expect(broken("--!strict\nlocal x = 1").not_strict).toBe(nil)
		expect(broken("").not_strict).toBe(nil)
		expect(broken("type function f(a) return a end").not_strict).toBe(nil)
	end)

	it("reads every form of the language", function()
		local source = [==[
--!strict
local a = if x then 1 elseif y then 2 else if z then 3 else 4
local b = `a {if x then `in {y}` else { 1 }} b` .. [[ wait(1) ]] .. "wait(1)" --[=[ wait(1) ]=]
type T<K, V> = { [K]: V, f: (K) -> V? }
export type U = Array<Array<number>>
if a then b() elseif c then d() else e() end
for i = 1, 10 do repeat local n = 1e-5 + 0xFF until n end
while x do (function() return if a then b else c end)() end
wait(1)
]==]
		local reply = Guard.frontend.lint(source)
		expect(#reply.findings).toBe(1)
		expect(string.sub(source, reply.findings[1].span[1] + 1, reply.findings[1].span[2])).toBe("wait")
	end)

	it("has a test for every rule it declares, and declares every rule it reports", function()
		local declared = serde.decode("toml", fs.readFile("src/automations/guard/worm.toml")).lints
		for lint in declared do
			expect(
				if CASES[lint] or lint == "not_strict"
					then "tested"
					else lint
			).toBe("tested")
		end

		for lint in CASES do
			expect(if declared[lint] then "declared" else lint).toBe("declared")
		end
	end)
end)
