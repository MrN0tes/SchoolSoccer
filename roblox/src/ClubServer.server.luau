-- School Soccer: keeps everyone's My Club (saved in a DataStore) and runs the Market.
-- The browser game kept the club in the browser and the Market in Firebase; here the server does both,
-- so nobody can give themselves points or players by changing their own copy.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local HttpService = game:GetService("HttpService")
local TextService = game:GetService("TextService")

local Core = require(ReplicatedStorage:WaitForChild("ClubCore"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ClubRequest = Remotes:WaitForChild("ClubRequest")
local ClubPush = Remotes:WaitForChild("ClubPush")

local LISTING_LIFE = 3888000 -- 45 days: the longest the Market can keep a listing
local PAID_LIFE = 2 * 86400 -- a sold listing stays two days after the seller is paid
local LIMIT = 500 -- most listings shown at once
local MATCH_MIN = 170 -- seconds a match against the computer takes at least (3 minutes of play)

-- ---------- Storage ----------
local store = nil
do
	local ok, s = pcall(function() return DataStoreService:GetDataStore("SchoolSoccerClub_v1") end)
	if ok then store = s end
end
local market = nil
do
	local ok, m = pcall(function() return MemoryStoreService:GetSortedMap("SchoolSoccerMarket_v1") end)
	if ok then market = m end
end

local function now(): number
	return DateTime.now().UnixTimestampMillis
end

-- Each player in this server: { d = club data, saved = bool, dirty = bool, busy = {}, match = start time }
local profiles: { [Player]: any } = {}

local function keyOf(player: Player): string
	return "u" .. player.UserId
end

-- Load a club. A club saved by another server in the last 30 seconds (you just moved servers) waits a moment
-- so that server can finish saving first.
local function load(player: Player)
	if not store then return Core.fresh(), false end
	local found, ok = nil, false
	for attempt = 1, 8 do
		local locked = false
		ok = pcall(function()
			store:UpdateAsync(keyOf(player), function(old)
				if type(old) == "table" and old.lock and old.lock.job ~= game.JobId and os.time() - (old.lock.t or 0) < 30 and attempt < 8 then
					locked = true
					return nil
				end
				local d = if type(old) == "table" and Core.valid(old.club) then Core.tidy(old.club) else Core.fresh()
				found = d
				return { club = d, lock = { job = game.JobId, t = os.time() } }
			end)
		end)
		if ok and not locked then break end
		task.wait(if locked then 4 else 2)
	end
	if not found then return Core.fresh(), false end
	return found, ok
end

local function save(player: Player, release: boolean?)
	local prof = profiles[player]
	if not prof or not store or not prof.saved then return end
	prof.dirty = false
	local ok = pcall(function()
		store:UpdateAsync(keyOf(player), function()
			return { club = prof.d, lock = if release then nil else { job = game.JobId, t = os.time() } }
		end)
	end)
	if not ok then prof.dirty = true end
end

-- ---------- Talking to the screen ----------
-- What the screen gets: the whole club, the points it should show and whether it's being saved
local function view(prof)
	return { club = prof.d, pts = Core.pts(prof.d), saved = prof.saved, uid = prof.uid }
end

local function push(player: Player, toast: string?, good: boolean?)
	local prof = profiles[player]
	if prof then ClubPush:FireClient(player, { data = view(prof), toast = toast, good = good }) end
end

local function changed(player: Player)
	local prof = profiles[player]
	if prof then prof.dirty = true end
end

local function give(d, card)
	local c = table.clone(card)
	c.id = d.nextId
	d.nextId += 1
	table.insert(d.cards, c)
	return c
end

local function removeListed(d, id: string)
	for i, e in d.listed do
		if e.id == id then
			table.remove(d.listed, i)
			return e
		end
	end
	return nil
end

local function findListed(d, id: string)
	for _, e in d.listed do
		if e.id == id then return e end
	end
	return nil
end

-- ---------- Market ----------
local marketProblem = if market then nil else "Can't reach the Market right now. Try again later."

local function getListing(id: string)
	return market:GetAsync(id)
end

-- Someone bought one of yours: the points are yours now
local function collect(player: Player, id: string)
	local prof = profiles[player]
	if not prof then return end
	local entry = removeListed(prof.d, id)
	if entry then
		prof.d.pts += entry.price -- Market sales always pay real points
		changed(player)
		push(player, `Sold! {entry.card.name} went for {Core.fmt(entry.price)} pts`, true)
	end
	pcall(function()
		market:UpdateAsync(id, function(old)
			if type(old) == "table" and old.status == "sold" then
				old.status = "paid"
				return old
			end
			return nil
		end, PAID_LIFE)
	end)
end

local function rename(player: Player, id: string)
	local prof = profiles[player]
	if not prof or not market then return end
	pcall(function()
		market:UpdateAsync(id, function(old)
			if type(old) == "table" and old.status == "open" and old.seller == player.UserId then
				old.sellerName = prof.d.name
				return old
			end
			return nil
		end, LISTING_LIFE)
	end)
end

-- A purchase that was going when the server stopped
local function finishBuy(player: Player, got: boolean)
	local prof = profiles[player]
	local p = prof and prof.d.pendingBuy
	if not p then return end
	if got then
		give(prof.d, p.card)
	elseif p.cheat then
		if type(prof.d.cheatPts) == "number" then prof.d.cheatPts += p.price end
	else
		prof.d.pts += p.price
	end
	prof.d.pendingBuy = nil
	changed(player)
end

-- Catching up: purchases that didn't finish, sales made while you were away, listings that ran out
local function reconcile(player: Player)
	local prof = profiles[player]
	if not prof or not market then return end
	local d = prof.d
	if d.pendingBuy then
		local ok, x = pcall(getListing, d.pendingBuy.id)
		if ok then
			finishBuy(player, type(x) == "table" and x.buyer == player.UserId and (x.status == "sold" or x.status == "paid"))
			push(player)
		end
	end
	for _, entry in table.clone(d.listed) do
		if not prof.busy[entry.id] then
			local ok, x = pcall(getListing, entry.id)
			if ok and not prof.busy[entry.id] and profiles[player] == prof then
				if x == nil then
					-- Never reached the Market, or was there so long it ran out: back to your club
					if removeListed(d, entry.id) then
						give(d, entry.card)
						changed(player)
						push(player)
					end
				elseif x.status == "sold" or x.status == "paid" then
					collect(player, entry.id)
				elseif x.sellerName ~= d.name then
					rename(player, entry.id) -- renamed while away
				end
			end
		end
	end
end

local function sell(player: Player, cardId: number)
	local prof = profiles[player]
	local d = prof.d
	if not market then return { toast = marketProblem } end
	local card = Core.cardById(d, cardId)
	if not card or table.find(d.squad, cardId) then return {} end
	if #d.listed >= Core.MAX_LISTED then
		return { toast = `You already have {Core.MAX_LISTED} players for sale. Wait for one to sell, or cancel one.` }
	end
	local plain = table.clone(card)
	plain.id = nil
	local entry = { id = HttpService:GenerateGUID(false), card = plain, price = Core.price(card.ovr), at = now() }
	-- Off your club right away, so the same player can't be listed twice or played meanwhile
	for i, c in d.cards do
		if c.id == cardId then table.remove(d.cards, i); break end
	end
	table.insert(d.listed, entry)
	prof.busy[entry.id] = true
	changed(player)
	push(player)
	local ok = pcall(function()
		market:SetAsync(entry.id, {
			card = plain, price = entry.price, seller = player.UserId, sellerName = d.name, status = "open", created = entry.at,
		}, LISTING_LIFE)
	end)
	prof.busy[entry.id] = nil
	if ok then
		return { toast = `{plain.name} is on the Market for {Core.fmt(entry.price)} pts`, good = true }
	end
	if removeListed(d, entry.id) then
		plain.id = card.id
		table.insert(d.cards, plain)
		changed(player)
	end
	return { toast = "Couldn't reach the Market. Your player is back in your club." }
end

-- Take your own listing back
local function cancel(player: Player, id: string)
	local prof = profiles[player]
	if not market or prof.busy[id] or not findListed(prof.d, id) then return {} end
	prof.busy[id] = true
	local outcome = "error"
	pcall(function()
		market:UpdateAsync(id, function(old)
			if old == nil then outcome = "missing"; return nil end
			if old.status ~= "open" then outcome = "sold"; return nil end
			outcome = "cancelled"
			old.status = "cancelled"
			return old
		end, 60)
	end)
	if outcome == "cancelled" then pcall(function() market:RemoveAsync(id) end) end
	prof.busy[id] = nil
	if outcome == "cancelled" or outcome == "missing" then
		local entry = removeListed(prof.d, id)
		if entry then
			give(prof.d, entry.card)
			changed(player)
			return { toast = `{entry.card.name} is back in your club`, good = true }
		end
		return {}
	elseif outcome == "sold" then
		task.spawn(collect, player, id)
		return { toast = "Too late: someone just bought that player!" }
	end
	return { toast = "Couldn't reach the Market. Try again." }
end

-- After a club reset: take its old listings off the Market (best effort)
local function withdraw(entries)
	if not market then return end
	for _, e in entries do
		task.spawn(function()
			local gone = false
			pcall(function()
				market:UpdateAsync(e.id, function(old)
					if type(old) == "table" and old.status == "open" then
						gone = true
						old.status = "cancelled"
						return old
					end
					return nil
				end, 60)
			end)
			if gone then pcall(function() market:RemoveAsync(e.id) end) end
		end)
	end
end

local function buy(player: Player, id: string)
	local prof = profiles[player]
	local d = prof.d
	if not market then return { toast = marketProblem } end
	if d.pendingBuy or prof.busy[id] then return {} end
	local ok, x = pcall(getListing, id)
	if not ok then return { toast = "Couldn't reach the Market. Try again." } end
	if type(x) ~= "table" or x.status ~= "open" then return { toast = "Someone else bought that player first." } end
	if x.seller == player.UserId then return {} end
	if Core.pts(d) < x.price then return { toast = `You need {Core.fmt(x.price - Core.pts(d))} more pts` } end
	if #d.cards >= Core.MAX_PLAYERS then
		return { toast = `Your club is full ({Core.MAX_PLAYERS} players). Sell some first.` }
	end
	-- Pay first and remember the purchase, so a server stopping mid-way can't lose the points or the player
	local cheat = Core.cheatOn(d)
	Core.addPts(d, -x.price)
	d.pendingBuy = { id = id, price = x.price, card = x.card, cheat = cheat }
	prof.busy[id] = true
	save(player)
	push(player)
	local outcome = "error"
	pcall(function()
		market:UpdateAsync(id, function(old)
			if type(old) ~= "table" or old.status ~= "open" then outcome = "gone"; return nil end
			outcome = "bought"
			old.status = "sold"
			old.buyer = player.UserId
			old.buyerName = d.name
			old.sold = now()
			return old
		end, LISTING_LIFE)
	end)
	prof.busy[id] = nil
	finishBuy(player, outcome == "bought")
	if outcome == "bought" then
		-- The seller gets paid now if they're in this server; otherwise their server notices soon
		local seller = Players:GetPlayerByUserId(x.seller)
		if seller and profiles[seller] then task.spawn(collect, seller, id) end
		return { toast = `{x.card.name} joined your club!`, good = true }
	elseif outcome == "gone" then
		return { toast = "Someone else bought that player first. Your points are back." }
	end
	return { toast = "Couldn't reach the Market. Your points are back." }
end

-- Open listings, shared by everyone in this server for a few seconds
local cache, cacheAt = nil, -math.huge
local function listings()
	if not market then return nil end
	if cache and os.clock() - cacheAt < 3 then return cache end
	local items = {}
	local ok = pcall(function()
		local lower = nil
		for _ = 1, 10 do
			local page = market:GetRangeAsync(Enum.SortDirection.Ascending, 200, lower)
			for _, e in page do
				local x = e.value
				if type(x) == "table" and x.status == "open" and type(x.card) == "table" and type(x.card.ovr) == "number" and type(x.price) == "number" then
					table.insert(items, {
						id = e.key, card = x.card, price = x.price, seller = x.seller,
						sellerName = string.sub(tostring(x.sellerName or "a club"), 1, 18), created = x.created or 0,
					})
				end
			end
			if #page < 200 or #items >= LIMIT then break end
			lower = { key = page[#page].key }
		end
	end)
	if not ok then return cache end
	cache, cacheAt = items, os.clock()
	return items
end

-- ---------- Club actions ----------
local function cleanName(s: any): string?
	if type(s) ~= "string" then return nil end
	s = string.gsub(s, "%s+", " ")
	s = string.sub(s, 1, 18)
	if string.match(s, "^%s*$") then s = "My Club" end
	return s
end

-- Club names are shown to everyone on the Market, so they go through Roblox's text filter first
local function filtered(player: Player, s: string): string?
	local ok, out = pcall(function()
		local r = TextService:FilterStringAsync(s, player.UserId)
		return r:GetNonChatStringForBroadcastAsync()
	end)
	return if ok then out else nil
end

local handlers = {}

function handlers.get(player)
	return {}
end

function handlers.rename(player, name)
	local prof = profiles[player]
	local clean = cleanName(name)
	if not clean then return {} end
	if clean == prof.d.name then return {} end
	local safe = filtered(player, clean)
	if not safe then return { toast = "Couldn't check that name. Try again." } end
	Core.setName(prof.d, safe)
	changed(player)
	for _, e in prof.d.listed do
		if not prof.busy[e.id] then task.spawn(rename, player, e.id) end
	end
	return {}
end

function handlers.formation(player, f)
	local prof = profiles[player]
	if type(f) == "string" and Core.FORMATIONS[f] then
		prof.d.formation = f
		changed(player)
	end
	return {}
end

function handlers.squad(player, ids)
	local prof = profiles[player]
	if type(ids) ~= "table" or #ids ~= 5 then return {} end
	local seen = {}
	for i = 1, 5 do
		local id = ids[i]
		if type(id) ~= "number" or seen[id] or not Core.cardById(prof.d, id) then return {} end
		seen[id] = true
	end
	prof.d.squad = { ids[1], ids[2], ids[3], ids[4], ids[5] }
	changed(player)
	return {}
end

function handlers.equipBest(player)
	local prof = profiles[player]
	Core.equipBest(prof.d)
	changed(player)
	return {}
end

-- Reset club: starts over with a new squad, 0 pts and no record. Your old Market listings come down too.
function handlers.reset(player)
	local prof = profiles[player]
	local wasListed = prof.d.listed
	prof.d = Core.fresh()
	changed(player)
	withdraw(wasListed)
	return {}
end

function handlers.buyPack(player)
	local prof = profiles[player]
	local d = prof.d
	if Core.pts(d) < Core.PACK_PRICE or #d.cards + Core.PACK_SIZE > Core.MAX_PLAYERS then return {} end
	Core.addPts(d, -Core.PACK_PRICE)
	local cards = {}
	for i = 1, Core.PACK_SIZE do cards[i] = Core.makeCard(d, Core.rollOvr()) end
	table.sort(cards, function(a, b) return a.ovr > b.ovr end)
	-- The cards are yours as soon as you pay, even if you leave during the cut-scene
	for _, c in cards do table.insert(d.cards, c) end
	d.packsOpened += 1
	changed(player)
	return { cards = cards }
end

function handlers.sell(player, cardId)
	if type(cardId) ~= "number" then return {} end
	return sell(player, cardId)
end

function handlers.cancel(player, id)
	if type(id) ~= "string" then return {} end
	return cancel(player, id)
end

function handlers.buy(player, id)
	if type(id) ~= "string" then return {} end
	return buy(player, id)
end

function handlers.market(player)
	if not market then return { problem = "Can't reach the Market right now. Try again later." } end
	local items = listings()
	if not items then return { failed = true } end
	return { items = items }
end

-- A match against the computer: started, then finished
function handlers.start(player)
	profiles[player].match = os.clock()
	return {}
end

function handlers.result(player, mine, theirs)
	local prof = profiles[player]
	if type(mine) ~= "number" or type(theirs) ~= "number" or not prof.match then return {} end
	if os.clock() - prof.match < MATCH_MIN then prof.match = nil; return {} end
	prof.match = nil
	local result = if mine > theirs then "win" elseif mine < theirs then "loss" else "draw"
	local gain = Core.REWARD[result]
	Core.addPts(prof.d, gain)
	local r = prof.d.record
	r[string.sub(result, 1, 1)] += 1
	changed(player)
	return { reward = { gain = gain, total = Core.fmt(Core.pts(prof.d)), canBuy = Core.pts(prof.d) >= Core.PACK_PRICE, saved = prof.saved } }
end

ClubRequest.OnServerInvoke = function(player: Player, action: any, a: any, b: any)
	local prof = profiles[player]
	while not prof and player.Parent do
		task.wait(0.2)
		prof = profiles[player]
	end
	if not prof or type(action) ~= "string" or not handlers[action] then return nil end
	local ok, out = pcall(handlers[action], player, a, b)
	if not ok then
		warn("School Soccer:", action, out)
		out = { toast = "Something went wrong. Try again." }
	end
	out = out or {}
	out.data = view(profiles[player])
	return out
end

-- ---------- Players coming and going ----------
local function added(player: Player)
	local d, saved = load(player)
	if not player.Parent then return end
	profiles[player] = { d = d, saved = saved, dirty = false, busy = {}, uid = player.UserId }
	push(player)
	task.spawn(reconcile, player)
end

Players.PlayerAdded:Connect(added)
for _, p in Players:GetPlayers() do task.spawn(added, p) end

Players.PlayerRemoving:Connect(function(player)
	save(player, true)
	profiles[player] = nil
end)

game:BindToClose(function()
	for player in profiles do task.spawn(save, player, true) end
	task.wait(3)
end)

-- Save changed clubs every few seconds
task.spawn(function()
	while true do
		task.wait(6)
		for player, prof in profiles do
			if prof.dirty then task.spawn(save, player) end
		end
	end
end)

-- Your sold listings: you get paid even while you're playing
task.spawn(function()
	while true do
		task.wait(15)
		for player, prof in profiles do
			if #prof.d.listed > 0 or prof.d.pendingBuy then task.spawn(reconcile, player) end
		end
	end
end)
