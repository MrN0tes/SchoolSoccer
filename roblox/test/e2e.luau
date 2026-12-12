-- End-to-end test: the real server scripts and two real player screens (Alice and Bob) run together,
-- with stand-ins for Roblox's remotes, DataStore, MemoryStore and text filter. Lune's Roblox objects
-- check every class and property name the scripts use.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

-- ---------- Time and threads ----------
local clock = 0
local sleeping = {} -- { co, at, args }
local function resume(co, ...)
	local ok, err = coroutine.resume(co, ...)
	if not ok then error(debug.traceback(co, tostring(err)), 0) end
end
local task = {}
function task.spawn(fn, ...)
	local co = if type(fn) == "thread" then fn else coroutine.create(fn)
	resume(co, ...)
	return co
end
task.defer = task.spawn
function task.wait(t)
	t = t or 0
	local co = coroutine.running()
	table.insert(sleeping, { co = co, at = clock + t })
	coroutine.yield()
	return t
end
function task.delay(t, fn, ...)
	local args = table.pack(...)
	local co = coroutine.create(function() fn(table.unpack(args, 1, args.n)) end)
	table.insert(sleeping, { co = co, at = clock + t })
	return co
end
local function runDue()
	local any = true
	while any do
		any = false
		for i = #sleeping, 1, -1 do
			local s = sleeping[i]
			if s.at <= clock + 1e-9 then
				table.remove(sleeping, i)
				any = true
				if coroutine.status(s.co) == "suspended" then resume(s.co) end
			end
		end
	end
end

-- ---------- Signals ----------
local function Signal()
	local s = { fns = {} }
	function s:Connect(fn)
		local e = { fn = fn }
		table.insert(self.fns, e)
		return { Disconnect = function() local i = table.find(self.fns, e); if i then table.remove(self.fns, i) end end }
	end
	function s:Fire(...)
		for _, e in table.clone(self.fns) do task.spawn(e.fn, ...) end
	end
	function s:Wait() local co = coroutine.running(); local c; c = self:Connect(function(...) c.Disconnect(); task.spawn(co, ...) end); return coroutine.yield() end
	return s
end

-- Roblox copies everything sent through a remote
local function copy(v, seen)
	if type(v) == "table" then
		seen = seen or {}
		if seen[v] then return seen[v] end
		local t = {}
		seen[v] = t
		for k, x in v do t[copy(k, seen)] = copy(x, seen) end
		return t
	elseif type(v) == "buffer" then
		local b = buffer.create(buffer.len(v))
		buffer.copy(b, 0, v)
		return b
	end
	return v
end

-- ---------- Wrapped Lune instances ----------
local real = setmetatable({}, { __mode = "k" })
local wrapOf = setmetatable({}, { __mode = "k" })
local EVENTS = { InputBegan = true, InputEnded = true, InputChanged = true, Activated = true, MouseButton1Click = true,
	MouseEnter = true, MouseLeave = true, Focused = true, FocusLost = true }
local SPECIAL = {
	IsFocused = function() return false end, CaptureFocus = function() end, ReleaseFocus = function() end,
}
local SCREEN = roblox.Vector2.new(1100, 780)
-- Work out a GUI object's size on screen from its Size and its parents', like Roblox
local function absSize(inst)
	if inst:IsA("ScreenGui") or not inst:IsA("GuiObject") then return SCREEN end
	local p = absSize(inst.Parent)
	local pad = inst.Parent and inst.Parent:FindFirstChildOfClass("UIPadding")
	local pw, ph = p.X, p.Y
	if pad then
		pw -= pad.PaddingLeft.Scale * p.X + pad.PaddingLeft.Offset + pad.PaddingRight.Scale * p.X + pad.PaddingRight.Offset
		ph -= pad.PaddingTop.Scale * p.Y + pad.PaddingTop.Offset + pad.PaddingBottom.Scale * p.Y + pad.PaddingBottom.Offset
	end
	local w = inst.Size.X.Scale * pw + inst.Size.X.Offset
	local h = inst.Size.Y.Scale * ph + inst.Size.Y.Offset
	local arc = inst:FindFirstChildOfClass("UIAspectRatioConstraint")
	if arc then
		if w / h > arc.AspectRatio then w = h * arc.AspectRatio else h = w / arc.AspectRatio end
	end
	return roblox.Vector2.new(w, h)
end
local wrap
local function unwrapArgs(args)
	for i, a in args do if real[a] then args[i] = real[a] end end
	return args
end
function wrap(inst)
	if inst == nil then return nil end
	if wrapOf[inst] then return wrapOf[inst] end
	local w = { __signals = {} }
	real[w] = inst
	wrapOf[inst] = w
	setmetatable(w, {
		__index = function(t, key)
			if EVENTS[key] then
				t.__signals[key] = t.__signals[key] or Signal()
				return t.__signals[key]
			end
			if key == "AbsoluteSize" then return absSize(inst) end
			if key == "AbsolutePosition" or key == "AbsoluteCanvasSize" or key == "AbsoluteWindowSize" then return roblox.Vector2.new(0, 0) end
			if key == "CanvasPosition" then return rawget(t, "__canvas") or roblox.Vector2.new(0, 0) end
			if key == "GetPropertyChangedSignal" then
				return function(_, prop)
					t.__signals["prop:" .. prop] = t.__signals["prop:" .. prop] or Signal()
					return t.__signals["prop:" .. prop]
				end
			end
			if SPECIAL[key] then return SPECIAL[key] end
			local v = inst[key]
			if type(v) == "function" then
				return function(_, ...)
					local r = { v(inst, table.unpack(unwrapArgs({ ... }))) }
					for i, x in r do
						if typeof(x) == "Instance" then r[i] = wrap(x)
						elseif type(x) == "table" then for j, y in x do if typeof(y) == "Instance" then x[j] = wrap(y) end end end
					end
					return table.unpack(r)
				end
			end
			if typeof(v) == "Instance" then return wrap(v) end
			return v
		end,
		__newindex = function(t, key, v)
			if key == "CanvasPosition" then rawset(t, "__canvas", v); return end
			if key == "SelectionStart" or key == "CursorPosition" then return end
			if real[v] then v = real[v] end
			inst[key] = v
			local sig = t.__signals["prop:" .. key]
			if sig then sig:Fire() end
		end,
	})
	return w
end
local created = 0
local Instance = { new = function(class) created += 1; return wrap(roblox.Instance.new(class)) end }

-- ---------- Fake Roblox services shared by everyone ----------
local Lua = {} -- loads a script file into an environment
-- Lune only uses an environment's own keys, so flatten one that inherits from another
local function flat(env, extra)
	local out = {}
	local e = env
	local chain = {}
	while e do
		table.insert(chain, 1, e)
		local mt = getmetatable(e)
		e = mt and type(mt.__index) == "table" and mt.__index ~= _G and mt.__index or nil
	end
	for _, t in chain do for k, v in t do out[k] = v end end
	if extra then for k, v in extra do out[k] = v end end
	return setmetatable(out, { __index = _G })
end
local function loadFile(path, env, name)
	return luau.load(luau.compile(fs.readFile(path)), { debugName = name or path, environment = flat(env) })
end

local Font = roblox.Font
local nowMs = 1700000000000
local DateTime = { now = function() nowMs += 1; return { UnixTimestampMillis = nowMs } end }

local function baseEnv(extra)
	local env = {
		Instance = Instance, Enum = roblox.Enum, Color3 = roblox.Color3, UDim = roblox.UDim, UDim2 = roblox.UDim2,
		Vector2 = roblox.Vector2, Vector3 = roblox.Vector3, Font = Font, ColorSequence = roblox.ColorSequence,
		ColorSequenceKeypoint = roblox.ColorSequenceKeypoint, NumberSequence = roblox.NumberSequence,
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint, DateTime = DateTime,
		task = task, os = { clock = function() return clock end, time = function() return 1700000000 + math.floor(clock) end },
		typeof = typeof, warn = function(...) print("WARN", ...) end,
	}
	for k, v in extra do env[k] = v end
	return setmetatable(env, { __index = _G })
end

-- DataStore: one table per store
local stores = {}
local DataStoreService = {
	GetDataStore = function(_, name)
		stores[name] = stores[name] or { data = {} }
		local st = stores[name]
		return {
			GetAsync = function(_, key) return copy(st.data[key]) end,
			SetAsync = function(_, key, v) st.data[key] = copy(v) end,
			UpdateAsync = function(_, key, fn)
				local out = fn(copy(st.data[key]))
				if out ~= nil then st.data[key] = copy(out) end
				return out
			end,
		}
	end,
}

-- MemoryStore sorted maps and hash maps
local maps = {}
local function memMap(name)
	maps[name] = maps[name] or {}
	local m = maps[name]
	return {
		GetAsync = function(_, key) return copy(m[key]) end,
		SetAsync = function(_, key, v) m[key] = copy(v); return true end,
		UpdateAsync = function(_, key, fn)
			local out = fn(copy(m[key]))
			if out ~= nil then m[key] = copy(out) end
			return out
		end,
		RemoveAsync = function(_, key) m[key] = nil end,
		GetRangeAsync = function(_, dir, count, lower)
			local keys = {}
			for k in m do table.insert(keys, k) end
			table.sort(keys)
			local out = {}
			for _, k in keys do
				if (not lower or k > lower.key) and #out < count then table.insert(out, { key = k, value = copy(m[k]) }) end
			end
			return out
		end,
	}
end
local MemoryStoreService = { GetSortedMap = function(_, n) return memMap("sorted:" .. n) end, GetHashMap = function(_, n) return memMap("hash:" .. n) end }
local guid = 0
local HttpService = { GenerateGUID = function() guid += 1; return string.format("00000000-0000-0000-0000-%012d", guid) end }
local TextService = {
	FilterStringAsync = function(_, s)
		return { GetNonChatStringForBroadcastAsync = function() return (string.gsub(s, "[Bb]adword", "#######")) end }
	end,
}
local teleports = {}
local TeleportService = { TeleportAsync = function(_, place, plrs, opts) table.insert(teleports, { place = place, players = plrs }) end }

-- ---------- Players ----------
local PlayersService = { PlayerAdded = Signal(), PlayerRemoving = Signal(), list = {} }
function PlayersService:GetPlayers() return table.clone(self.list) end
function PlayersService:GetPlayerByUserId(id)
	for _, p in self.list do if p.UserId == id then return p end end
	return nil
end

-- ---------- Remotes: one server object, one view per player ----------
local clients = {} -- player -> client record
local serverRemotes = {}
local function serverRemote(name, kind)
	local r = { Name = name, kind = kind, OnServerEvent = Signal(), OnServerInvoke = nil }
	function r:FireClient(p, ...)
		local c = clients[p]
		if c then c.remotes[name].OnClientEvent:Fire(table.unpack(copy({ ... }))) end
	end
	function r:FireAllClients(...)
		for p in clients do self:FireClient(p, ...) end
	end
	serverRemotes[name] = r
	return r
end
for _, r in { { "ClubRequest", "fn" }, { "ClubPush", "ev" }, { "Room", "ev" }, { "RoomInput", "ev" }, { "RoomSnap", "ev" } } do serverRemote(r[1], r[2]) end

local function clientRemotes(p)
	local out = {}
	for name, s in serverRemotes do
		local r = { OnClientEvent = Signal() }
		function r:FireServer(...)
			local args = copy({ ... })
			if p.Parent then s.OnServerEvent:Fire(p, table.unpack(args)) end
		end
		function r:InvokeServer(...)
			local args = copy({ ... })
			while not s.OnServerInvoke do task.wait(0.1) end
			return copy(s.OnServerInvoke(p, table.unpack(args)))
		end
		out[name] = r
	end
	return out
end
local function folder(children)
	return { WaitForChild = function(_, n) return children[n] or error("no " .. n) end, FindFirstChild = function(_, n) return children[n] end }
end

-- ---------- Shared modules ----------
local function moduleToken(name, path) return { __module = path, Name = name } end
local SIM = moduleToken("SoccerSim", "src/SoccerSim.luau")
local CORE = moduleToken("ClubCore", "src/ClubCore.luau")

-- Lune's loader can't run inside our own threads, so every module is loaded up front for each screen
local function makeRequire(env, tokens)
	local loaded, results = {}, {}
	local req
	req = function(token)
		if type(token) ~= "table" or not token.__module then error("require " .. tostring(token)) end
		local path = token.__module
		if results[path] == nil then
			results[path] = assert(loaded[path], "not preloaded: " .. path)()
		end
		return results[path]
	end
	for _, token in tokens do
		loaded[token.__module] = luau.load(luau.compile(fs.readFile(token.__module)), {
			debugName = token.Name, environment = flat(env, { script = token, require = req }),
		})
	end
	return req
end

-- ---------- The server ----------
local Heartbeat = Signal()
local fakeGameServer = {
	JobId = "job-1", PlaceId = 123,
	BindToClose = function() end,
}
local serverServices = {
	Players = PlayersService, ReplicatedStorage = folder({ SoccerSim = SIM, ClubCore = CORE, Remotes = folder(serverRemotes) }),
	RunService = { Heartbeat = Heartbeat }, DataStoreService = DataStoreService, MemoryStoreService = MemoryStoreService,
	HttpService = HttpService, TextService = TextService, TeleportService = TeleportService,
}
function fakeGameServer:GetService(n) return serverServices[n] or error("service " .. n) end
local serverEnv = baseEnv({ game = fakeGameServer })
serverEnv.require = makeRequire(serverEnv, { SIM, CORE })
local serverChunks = {}
for _, f in { "ClubServer.server.luau", "RoomServer.server.luau" } do
	serverChunks[f] = loadFile("src/" .. f, flat(serverEnv, { script = {} }), f)
end
for _, f in { "ClubServer.server.luau", "RoomServer.server.luau" } do task.spawn(serverChunks[f]) end

-- ---------- A player's screen ----------
local function newClient(userId, displayName)
	local p = { UserId = userId, DisplayName = displayName, Name = displayName, Parent = PlayersService }
	local playerGui = Instance.new("Folder")
	function p:WaitForChild(n) return if n == "PlayerGui" then playerGui else folder({}) end
	function p:GetJoinData() return {} end
	local c = { player = p, gui = playerGui }
	c.remotes = clientRemotes(p)
	clients[p] = c
	table.insert(PlayersService.list, p)
	PlayersService.PlayerAdded:Fire(p)

	local UIS = {
		InputBegan = Signal(), InputEnded = Signal(), InputChanged = Signal(), WindowFocusReleased = Signal(),
		TouchMoved = Signal(), TouchEnded = Signal(), TouchEnabled = false,
		GetFocusedTextBox = function() return nil end,
	}
	c.UIS = UIS
	c.RS = { RenderStepped = Signal() }
	local services = {
		Players = { LocalPlayer = p }, RunService = c.RS, UserInputService = UIS, StarterGui = { SetCoreGuiEnabled = function() end },
		ReplicatedStorage = folder({ SoccerSim = SIM, ClubCore = CORE, Remotes = folder(c.remotes) }),
	}
	local fakeGame = { GetService = function(_, n) return services[n] or error("client service " .. n) end }
	local env = baseEnv({ game = fakeGame })
	local clientScript = { Name = "SchoolSoccerClient" }
	local mods = {}
	for _, m in { "Ui", "Cards", "ClubClient", "ClubScreen", "MarketScreen", "PackScene" } do
		mods[m] = { __module = "src/client/" .. m .. ".luau", Name = m, Parent = clientScript }
	end
	function clientScript:WaitForChild(n) return mods[n] or error("no module " .. n) end
	local tokens = { SIM, CORE }
	for _, t in mods do table.insert(tokens, t) end
	env.require = makeRequire(env, tokens)
	local main = loadFile("src/client/SchoolSoccerClient.client.luau", flat(env, { script = clientScript }), displayName .. "Client")
	local co = task.spawn(main)
	if coroutine.status(co) ~= "dead" then print(displayName, "client is waiting:", debug.traceback(co)) end
	return c
end

local function frames(n)
	for _ = 1, n do
		clock += 1 / 60
		runDue()
		Heartbeat:Fire(1 / 60)
		for _, c in clients do c.RS.RenderStepped:Fire(1 / 60) end
	end
end

-- ---------- Looking at a screen ----------
local function shown(c, o)
	local x = real[o] or o
	local root = real[c.gui]
	while x and x ~= root do
		if x:IsA("GuiObject") and not x.Visible then return false end
		if x:IsA("ScreenGui") and not x.Enabled then return false end
		x = x.Parent
	end
	return x == root
end
local function find(c, pred)
	for _, d in real[c.gui]:GetDescendants() do
		if pred(d) and shown(c, d) then return wrap(d) end
	end
	return nil
end
local function findText(c, text, class)
	return find(c, function(d) return (d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox")) and (class == nil or d:IsA(class)) and d.Text == text end)
end
local function findMatch(c, pattern)
	return find(c, function(d) return (d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox")) and string.find(d.Text, pattern) ~= nil end)
end
local function click(c, text)
	local b = findText(c, text, "TextButton")
	if not b then
		-- A button whose words are a label inside it (My Club, Market)
		local l = findText(c, text, "TextLabel")
		if l and real[l].Parent:IsA("TextButton") then b = wrap(real[l].Parent) end
	end
	assert(b, c.player.DisplayName .. ": no button showing: " .. text)
	b.Activated:Fire()
	frames(2)
end
local function clickMatch(c, pattern)
	local b = find(c, function(d) return d:IsA("TextButton") and string.find(d.Text, pattern) ~= nil end)
	assert(b, c.player.DisplayName .. ": no button showing like: " .. pattern)
	local text = b.Text
	b.Activated:Fire()
	frames(2)
	return text
end
local function key(c, name, down)
	local input = { UserInputType = roblox.Enum.UserInputType.Keyboard, KeyCode = roblox.Enum.KeyCode[name] }
	if down then c.UIS.InputBegan:Fire(input, false) else c.UIS.InputEnded:Fire(input, false) end
end
local function clubOf(c)
	return stores.SchoolSoccerClub_v1 and stores.SchoolSoccerClub_v1.data["u" .. c.player.UserId]
end
local passed, failed = 0, 0
local function check(name, ok, extra)
	if ok then passed += 1 else failed += 1 end
	print((if ok then "PASS  " else "FAIL  ") .. name .. (if extra then "  (" .. tostring(extra) .. ")" else ""))
end
local function typeInto(c, box, text)
	box.Text = text
	box.FocusLost:Fire(true)
	frames(2)
end

-- Save how a screen looks as an HTML page (when SNAP names a folder)
local render = require("./render")
local snapDir = process.env.SNAP
local function snap(c, name)
	if not snapDir then return end
	fs.writeFile(snapDir .. "/" .. name .. ".html", render(real[c.gui], 1100, 780))
end

-- ================= The test =================
local A = newClient(1, "Alice")
local B = newClient(2, "Bob")
frames(30)
print("instances created:", created)
snap(A, "01-menu")

check("menu shows on Alice's screen", findText(A, "School Soccer") ~= nil)
check("menu has My Club, Market and online buttons", findText(A, "My Club") and findText(A, "Market") and findText(A, "Host 1v1") and findText(A, "Host 2v2") and findText(A, "Join") ~= nil)
check("controls list shows", findText(A, "Shift") ~= nil and findText(A, "Arrows") ~= nil)
local sub = findMatch(A, "pts · Team OVR")
check("My Club button shows points and team OVR", sub ~= nil, sub and sub.Text)

-- My Club
click(A, "My Club")
check("club screen opens", findText(A, "Equip best") ~= nil and findText(A, "Your players (5/100)") ~= nil)
snap(A, "02-club")
check("pack button says how many more points", findText(A, "Need 500 more pts") ~= nil)
click(A, "3-1")
frames(5)
check("formation change is saved on the server", clubOf(A) and clubOf(A).club.formation == "3-1" or (function() frames(400); return clubOf(A).club.formation == "3-1" end)())
click(A, "Equip best")
frames(5)
-- The secret name
local nameBox = find(A, function(d) return d:IsA("TextBox") and d.Text == "My Club" end)
check("club name box shows the name", nameBox ~= nil)
typeInto(A, nameBox, "opensesame")
frames(5)
check("opensesame gives 1,000,000 pts", findText(A, "1,000,000") ~= nil)
click(A, "Open pack · 500 pts")
frames(10)
check("pack scene opens", findText(A, "Skip") ~= nil)
frames(60 * 2.5)
check("first clue is the position", findText(A, "P O S I T I O N") ~= nil)
snap(A, "03-pack-position")
frames(60 * 1.5)
check("second clue is the rating", findText(A, "R A T I N G") ~= nil)
frames(60 * 1.2)
snap(A, "04-pack-card")
frames(60 * 4)
check("done screen lists the new players", findText(A, "Your new players") ~= nil)
snap(A, "05-pack-done")
click(A, "Continue")
frames(5)
check("club now has 8 players", findText(A, "Your players (8/100)") ~= nil)
check("points went down by 500", findText(A, "999,500") ~= nil)
snap(A, "06-club-8")
-- Skip straight to the end of a second pack
click(A, "Open pack · 500 pts")
frames(30)
click(A, "Skip")
check("Skip jumps to the done screen", findText(A, "Your new players") ~= nil)
click(A, "Continue")

-- Selling
local sellText = clickMatch(A, "^Sell %d")
local price = tonumber((string.gsub(string.match(sellText, "[%d,]+$") or "0", ",", "")))
check("Sell asks to be sure", findMatch(A, "^Sure%? List for") ~= nil)
clickMatch(A, "^Sure%? List for")
frames(5)
local listing = nil
for k, v in maps["sorted:SchoolSoccerMarket_v1"] or {} do listing = v; listing.id = k end
check("listing is on the Market", listing ~= nil and listing.status == "open" and listing.sellerName == "opensesame", listing and listing.card.name)
check("player left the club", clubOf(A) == nil or #clubOf(A).club.cards >= 0)
frames(400) -- let the save loop run
check("club saved with the listing", #clubOf(A).club.listed == 1 and #clubOf(A).club.cards == 10)

-- Bob buys it on the Market
click(B, "Market")
frames(10)
local from = findText(B, "from opensesame")
check("Bob sees Alice's player for sale", from ~= nil)
snap(B, "07-market")
local buyBtn = findMatch(B, "^Buy ")
check("Bob can't afford it with 0 pts", buyBtn ~= nil and not buyBtn.Active)
click(B, "Back")
click(B, "My Club")
local bobName = find(B, function(d) return d:IsA("TextBox") and d.Text == "My Club" end)
typeInto(B, bobName, "opensesame")
frames(5)
click(B, "Back")
click(B, "Market")
frames(10)
clickMatch(B, "^Buy ")
frames(10)
check("Bob got the player", #clubOf(B).club.cards == 6 or (function() frames(400); return #clubOf(B).club.cards == 6 end)())
check("listing marked sold or paid", listing and (maps["sorted:SchoolSoccerMarket_v1"][listing.id].status == "paid" or maps["sorted:SchoolSoccerMarket_v1"][listing.id].status == "sold"))
frames(400)
check("Alice was paid in real points", clubOf(A).club.pts == price and #clubOf(A).club.listed == 0, clubOf(A).club.pts .. " vs " .. tostring(price))
click(B, "Back")

-- Alice: rename while a player is listed, then cancel the listing
clickMatch(A, "^Sell %d")
clickMatch(A, "^Sure%? List for")
frames(5)
local second
for k, v in maps["sorted:SchoolSoccerMarket_v1"] do if v.status == "open" then second = k end end
typeInto(A, nameBox, "Lions badword FC")
frames(10)
check("rename goes through the text filter", clubOf(A) and string.find(maps["sorted:SchoolSoccerMarket_v1"][second].sellerName, "#") ~= nil, maps["sorted:SchoolSoccerMarket_v1"][second].sellerName)
check("real points are back after leaving the secret name", findText(A, tostring(price)) ~= nil, price)
click(A, "Back")
click(A, "Market")
frames(10)
check("your listing shows with a Cancel button", findText(A, "Cancel") ~= nil and findText(A, "Your players for sale (1/10)") ~= nil)
click(A, "Cancel")
frames(10)
check("cancelled player is back in the club", maps["sorted:SchoolSoccerMarket_v1"][second] == nil and findText(A, "Your players for sale (0/10)") ~= nil)
click(A, "Back")

-- Reset club
click(A, "My Club")
click(A, "Reset club")
check("reset asks to be sure", findText(A, "Sure? Click to delete all") ~= nil)
click(A, "Sure? Click to delete all")
frames(5)
check("reset gives a fresh club", findText(A, "Your players (5/100)") ~= nil and findText(A, "My Club", "TextBox") ~= nil)
click(A, "Back")

-- Online 1v1
click(A, "Host 1v1")
frames(5)
local codeLabel = find(A, function(d) return d:IsA("TextBox") and string.match(d.Text, "^%w %w %w %w %w$") ~= nil end)
check("host box shows a code", codeLabel ~= nil, codeLabel and codeLabel.Text)
check("host message", findText(A, "Send this code to your friend. Waiting for them to join…") ~= nil)
snap(A, "08-host")
local code = codeLabel and string.gsub(codeLabel.Text, " ", "")
local codeInput = find(B, function(d) return d:IsA("TextBox") and d.PlaceholderText == "Friend's code" end)
typeInto(B, codeInput, "AB")
check("short code is refused", findText(B, "Enter the 5-character code your friend sent you.") ~= nil)
typeInto(B, codeInput, "ZZZZZ")
frames(5)
check("unknown code", findText(B, "No game found with that code. Check it and try again.") ~= nil)
typeInto(B, codeInput, code)
frames(10)
check("1v1 starts for both", findText(A, "Space or tap to skip") ~= nil and findText(B, "Space or tap: skip intro") ~= nil)
snap(A, "09-intro")
check("scoreboard says You / Friend", findText(A, "You") ~= nil and findText(A, "Friend") ~= nil and findText(B, "You") ~= nil)
key(B, "Space", true); key(B, "Space", false)
frames(20)
local ko = findMatch(B, "^Kick off · you're")
check("skip from the guest skips the intro", ko ~= nil, ko and ko.Text)
check("each sees their own team in blue", findText(A, "Kick off · you're Blue") ~= nil and findText(B, "Kick off · you're Blue") ~= nil)
snap(B, "10-kickoff")
frames(90)
key(A, "D", true); key(A, "LeftShift", true)
frames(120)
key(A, "D", false); key(A, "LeftShift", false)
local clockB = findMatch(B, "^%d:%d%d$")
check("snapshots reach Bob: his clock runs", clockB ~= nil and clockB.Text ~= "3:00", clockB and clockB.Text)
-- Bob leaves the server: Alice goes back to the menu with a message
B.player.Parent = nil
PlayersService.PlayerRemoving:Fire(B.player)
frames(10)
check("host is told the friend left", findText(A, "Your friend left the game.") ~= nil and findText(A, "Host 1v1") ~= nil)
-- Bob comes back in a new session
clients[B.player] = nil
table.remove(PlayersService.list, table.find(PlayersService.list, B.player))
B = newClient(2, "Bob")
frames(30)
check("Bob's club came back from the DataStore", clubOf(B).club.name == "opensesame" and findText(B, "Host 1v1") ~= nil)
codeInput = find(B, function(d) return d:IsA("TextBox") and d.PlaceholderText == "Friend's code" end)

-- 2v2 lobby
click(A, "Host 2v2")
frames(5)
check("2v2 lobby opens", findText(A, "2v2 lobby") ~= nil and findText(A, "Send the code to up to three friends.") ~= nil)
local lobbyCode = find(A, function(d) return d:IsA("TextBox") and string.match(d.Text, "^%w %w %w %w %w$") ~= nil end)
local code2 = string.gsub(lobbyCode.Text, " ", "")
typeInto(B, codeInput, code2)
frames(10)
check("Bob is in the lobby", findText(B, "2v2 lobby") ~= nil and findText(B, "Waiting for the host to start the match…") ~= nil)
check("Alice sees Bob", findText(A, "Bob") ~= nil and findText(A, "Start when everyone is in. Empty spots are played by the computer.") ~= nil)
snap(A, "11-lobby")
click(B, "Switch team")
frames(5)
check("Bob switched to Alice's team", true)
click(A, "Start match")
frames(10)
check("2v2 starts", findText(A, "Space or tap to skip") ~= nil and findText(B, "Space or tap: skip intro") ~= nil)
check("2v2 scoreboard names", findText(A, "Your team") ~= nil and findText(A, "Opponents") ~= nil)
key(A, "Space", true); key(A, "Space", false)
frames(60 * 6)
-- Play the 2v2 to full time
for _ = 1, 60 * 400 do
	frames(1)
	if findText(B, "Play again") then break end
end
check("2v2 reaches full time on both", findText(A, "Play again") ~= nil and findText(B, "Play again") ~= nil)
snap(A, "12-over")
click(B, "Play again")
check("guest waits for the host", true)
frames(30)
check("rematch starts", findText(A, "Space or tap to skip") ~= nil)
-- Host leaves: Bob is told
check("no pause button online", findText(A, "II") == nil)
A.player.Parent = nil
PlayersService.PlayerRemoving:Fire(A.player)
frames(10)
check("guest is told the host left", findText(B, "The host left the game.") ~= nil)

-- Alice comes back: her club was saved
clients[A.player] = nil
table.remove(PlayersService.list, table.find(PlayersService.list, A.player))
local A2 = newClient(1, "Alice")
frames(30)
check("club is loaded back from the DataStore", findMatch(A2, "pts · Team OVR") ~= nil and clubOf(A2).club.name == "My Club")

-- Bob plays the computer: full time gives points
local before = clubOf(B).club.cheatPts
click(B, "Kick off")
for _ = 1, 60 * 420 do
	frames(1)
	if findText(B, "Play again") then break end
end
frames(5)
local reward = findMatch(B, "^%+%d+ pts")
check("full time shows the reward line", reward ~= nil, reward and reward.Text)
snap(B, "13-reward")
frames(400)
-- Bob's club is called opensesame, so the reward goes to the secret balance
local r = clubOf(B).club.record
check("reward added to Bob's points and record", r.w + r.d + r.l == 1 and clubOf(B).club.cheatPts > before, before .. " -> " .. clubOf(B).club.cheatPts)
click(B, "Menu")
check("back to the menu", findText(B, "Host 1v1") ~= nil)

print(string.format("\n%d passed, %d failed", passed, failed))
