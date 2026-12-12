-- My Club rules, shared by the server (which keeps your club) and the screen (which shows it).
-- The same numbers as the browser game's club.js and market.js.

local Core = {}

Core.PACK_PRICE = 500
Core.PACK_SIZE = 3
Core.MAX_PLAYERS = 100 -- club size limit: a pack needs room for all its players
Core.MAX_LISTED = 10 -- most players one club can have for sale on the Market at once
Core.REWARD = { win = 250, draw = 150, loss = 100 }
Core.CHEAT_NAME = "opensesame"
Core.CHEAT_PTS = 1000000

-- ---------- Formations ----------
-- Slot 1 is always the keeper. ax: 0 = own goal line, 0.5 = halfway. ay: 0 = top, 1 = bottom.
Core.FORMATIONS = {
	["2-2"] = { { "GK", 0.03, 0.5 }, { "DEF", 0.20, 0.30 }, { "DEF", 0.20, 0.70 }, { "FWD", 0.40, 0.35 }, { "FWD", 0.40, 0.65 } },
	["1-2-1"] = { { "GK", 0.03, 0.5 }, { "DEF", 0.17, 0.50 }, { "MID", 0.29, 0.24 }, { "MID", 0.29, 0.76 }, { "FWD", 0.42, 0.50 } },
	["2-1-1"] = { { "GK", 0.03, 0.5 }, { "DEF", 0.18, 0.30 }, { "DEF", 0.18, 0.70 }, { "MID", 0.30, 0.50 }, { "FWD", 0.42, 0.50 } },
	["1-1-2"] = { { "GK", 0.03, 0.5 }, { "DEF", 0.17, 0.50 }, { "MID", 0.29, 0.50 }, { "FWD", 0.40, 0.30 }, { "FWD", 0.40, 0.70 } },
	["3-1"] = { { "GK", 0.03, 0.5 }, { "DEF", 0.20, 0.17 }, { "DEF", 0.13, 0.50 }, { "DEF", 0.20, 0.83 }, { "FWD", 0.42, 0.50 } },
	["1-3"] = { { "GK", 0.03, 0.5 }, { "DEF", 0.17, 0.50 }, { "FWD", 0.38, 0.15 }, { "FWD", 0.43, 0.50 }, { "FWD", 0.38, 0.85 } },
	["1-1-1-1"] = { { "GK", 0.03, 0.5 }, { "DEF", 0.12, 0.50 }, { "MID", 0.21, 0.50 }, { "MID", 0.31, 0.50 }, { "FWD", 0.42, 0.50 } },
	["4"] = { { "GK", 0.03, 0.5 }, { "DEF", 0.18, 0.10 }, { "DEF", 0.18, 0.37 }, { "DEF", 0.18, 0.63 }, { "DEF", 0.18, 0.90 } },
}
Core.FORMATION_NAMES = { "2-2", "1-2-1", "2-1-1", "1-1-2", "3-1", "1-3", "1-1-1-1", "4" }

function Core.slotsOf(f: string)
	local out = {}
	for i, s in Core.FORMATIONS[f] do
		out[i] = { pos = s[1], ax = s[2], ay = s[3] }
	end
	return out
end

-- ---------- Cards ----------
Core.RARITY = {
	bronze = { min = 48, max = 64, label = "Bronze" },
	silver = { min = 65, max = 74, label = "Silver" },
	gold = { min = 75, max = 84, label = "Gold" },
	hero = { min = 85, max = 94, label = "Hero" },
}
function Core.rarityOf(ovr: number): string
	return if ovr >= 85 then "hero" elseif ovr >= 75 then "gold" elseif ovr >= 65 then "silver" else "bronze"
end
Core.STAT_NAMES = { field = { "PAC", "SHO", "PAS", "DEF" }, GK = { "DIV", "REF", "POS", "KIC" } }
local STAT_BIAS = { FWD = { 3, 7, -2, -16 }, MID = { 0, -1, 7, -4 }, DEF = { -2, -15, -2, 8 }, GK = { 2, 3, 0, -9 } }
Core.POSITIONS = { "GK", "DEF", "MID", "FWD" }
local POS_WEIGHT = { { "GK", 0.15 }, { "DEF", 0.3 }, { "MID", 0.25 }, { "FWD", 0.3 } }
local FIRST = { "Alex", "Sam", "Jordan", "Riley", "Casey", "Max", "Leo", "Noah", "Eli", "Theo", "Kai", "Milo", "Ezra", "Jude",
	"Ava", "Mia", "Zoe", "Ivy", "Nia", "Ella", "Ruby", "Lena", "Maya", "Sofia", "Omar", "Ravi", "Tariq", "Kenji", "Mateo",
	"Luca", "Finn", "Owen", "Remy", "Ari", "Dani", "Jamie", "Rowan", "Sasha", "Tomas", "Yusuf" }
local LAST = { "Hart", "Brooks", "Reed", "Lane", "Stone", "Fox", "Wells", "Price", "Hayes", "Cole", "Ford", "West", "Banks",
	"Shaw", "Grant", "Mills", "Ward", "Hale", "Quinn", "Rhodes", "Okafor", "Silva", "Nakamura", "Patel", "Novak", "Moreno",
	"Kowal", "Larsen", "Duarte", "Mensah", "Rossi", "Byrne", "Kim", "Haddad", "Ortiz", "Achebe", "Lindqvist", "Costa",
	"Petrov", "Adeyemi" }
local HAIR = { "#2b1d14", "#4a2f1b", "#111111", "#c58c4f", "#e6c27a", "#6b3e26", "#8a4b2a", "#d9d2c5" }
local SKIN = { "#f2d0b1", "#e0ac7e", "#c68a5a", "#9c6a45", "#6f4a30", "#4b3020" }

local function pick(a)
	return a[math.random(1, #a)]
end

local function randomPos(): string
	local r = math.random()
	for _, e in POS_WEIGHT do
		r -= e[2]
		if r < 0 then return e[1] end
	end
	return "FWD"
end

-- A new card. d: the club it's for (it takes the club's next id)
function Core.makeCard(d, ovr: number, pos: string?)
	local p = pos or randomPos()
	local st = {}
	for i, b in STAT_BIAS[p] do
		st[i] = math.clamp(ovr + b + math.random(-5, 5), 25, 99)
	end
	local c = { id = d.nextId, name = `{pick(FIRST)} {pick(LAST)}`, pos = p, ovr = ovr, st = st, hair = pick(HAIR), skin = pick(SKIN) }
	d.nextId += 1
	return c
end

-- Each card in a pack: mostly bronze and silver, sometimes gold, rarely a hero
function Core.rollOvr(): number
	local r = math.random()
	local tier = if r < 0.03 then "hero" elseif r < 0.18 then "gold" elseif r < 0.55 then "silver" else "bronze"
	local t = Core.RARITY[tier]
	-- Lower ratings in a tier are more common than higher ones
	return t.min + math.floor(math.random() ^ 1.6 * (t.max - t.min + 1))
end

-- ---------- Save data ----------
-- listed: your players waiting on the Market. pendingBuy: a Market purchase that hasn't finished yet
function Core.fresh()
	local d = {
		v = 1, name = "My Club", pts = 0, record = { w = 0, d = 0, l = 0 }, packsOpened = 0, nextId = 1,
		cards = {}, formation = "2-2", squad = {}, listed = {}, pendingBuy = nil,
	}
	local starters = { Core.makeCard(d, 58, "GK"), Core.makeCard(d, 55, "DEF"), Core.makeCard(d, 56, "DEF"), Core.makeCard(d, 60, "FWD"), Core.makeCard(d, 57, "FWD") }
	d.cards = starters
	for i, c in starters do d.squad[i] = c.id end
	return d
end

function Core.validCard(c): boolean
	return type(c) == "table" and type(c.id) == "number" and type(c.ovr) == "number" and STAT_BIAS[c.pos] ~= nil
		and type(c.st) == "table" and #c.st == 4 and type(c.name) == "string"
end

function Core.cardById(d, id: number)
	for _, c in d.cards do
		if c.id == id then return c end
	end
	return nil
end

function Core.valid(d): boolean
	if type(d) ~= "table" or type(d.cards) ~= "table" or type(d.squad) ~= "table" or #d.squad ~= 5 then return false end
	for _, c in d.cards do
		if not Core.validCard(c) then return false end
	end
	local seen = {}
	for _, id in d.squad do
		if seen[id] or not Core.cardById(d, id) then return false end
		seen[id] = true
	end
	return true
end

-- Fill in anything an older save is missing
function Core.tidy(d)
	if not Core.FORMATIONS[d.formation] then d.formation = "2-2" end
	d.pts = math.max(0, math.floor(tonumber(d.pts) or 0))
	if type(d.name) ~= "string" then d.name = "My Club" end
	if Core.cheatOn(d) and type(d.cheatPts) ~= "number" then d.cheatPts = Core.CHEAT_PTS end
	d.record = d.record or { w = 0, d = 0, l = 0 }
	if type(d.listed) ~= "table" then d.listed = {} end
	if type(d.pendingBuy) ~= "table" then d.pendingBuy = nil end
	local next = tonumber(d.nextId) or 0
	for _, c in d.cards do next = math.max(next, c.id + 1) end
	d.nextId = next
	d.packsOpened = tonumber(d.packsOpened) or 0
	return d
end

-- Secret: name your club "opensesame" for 1,000,000 pts to spend. It's a separate balance: rename the
-- club and your real points come back untouched; use the name again and it's a fresh 1,000,000.
function Core.cheatOn(d): boolean
	return string.lower((string.gsub(d.name, "^%s*(.-)%s*$", "%1"))) == Core.CHEAT_NAME
end
function Core.pts(d): number
	return if Core.cheatOn(d) then d.cheatPts or 0 else d.pts
end
function Core.addPts(d, n: number)
	if Core.cheatOn(d) then d.cheatPts = math.max(0, (d.cheatPts or 0) + n) else d.pts = math.max(0, d.pts + n) end
end
function Core.setName(d, name: string)
	local was = Core.cheatOn(d)
	d.name = name
	if Core.cheatOn(d) and not was then d.cheatPts = Core.CHEAT_PTS end
	if not Core.cheatOn(d) then d.cheatPts = nil end
end

-- 1234567 -> "1,234,567"
function Core.fmt(n: number): string
	local s = tostring(math.floor(n))
	local neg = string.sub(s, 1, 1) == "-"
	if neg then s = string.sub(s, 2) end
	local out = string.reverse((string.gsub(string.reverse(s), "(%d%d%d)", "%1,")))
	if string.sub(out, 1, 1) == "," then out = string.sub(out, 2) end
	return (if neg then "-" else "") .. out
end

-- ---------- Ratings ----------
-- How much a player loses out of position
function Core.penalty(cardPos: string, slotPos: string): number
	if cardPos == slotPos then return 0 end
	if cardPos == "GK" or slotPos == "GK" then return 25 end
	if (cardPos == "DEF" and slotPos == "FWD") or (cardPos == "FWD" and slotPos == "DEF") then return 10 end
	return 5
end
function Core.effOvr(c, slotPos: string): number
	return math.max(1, c.ovr - Core.penalty(c.pos, slotPos))
end

local function round(v: number): number
	return math.floor(v + 0.5)
end
Core.round = round

function Core.teamOvr(d): number
	local slots = Core.slotsOf(d.formation)
	local sum = 0
	for i, id in d.squad do
		local c = Core.cardById(d, id)
		if c then sum += Core.effOvr(c, slots[i].pos) end
	end
	return round(sum / 5)
end

-- A rating of 75 plays like the normal game; each point above or below changes things by half a percent
local function factor(v: number): number
	return 1 + (v - 75) * 0.005
end

-- What the match needs for your team: each slot's role, spot and stat multipliers
function Core.lineup(d)
	local slots = Core.slotsOf(d.formation)
	local out = { name = d.name, slots = {} }
	for i, s in slots do
		local c = Core.cardById(d, d.squad[i])
		local pen, e = Core.penalty(c.pos, s.pos), Core.effOvr(c, s.pos)
		local m
		if pen >= 25 then
			local f = factor(e)
			m = { pac = f, sho = f, pas = f, def = f, gk = f }
		elseif c.pos == "GK" then
			local div, ref, pos, kic = c.st[1], c.st[2], c.st[3], c.st[4]
			m = { gk = factor((div + ref + pos) / 3), pac = factor((div + pos) / 2), sho = factor(kic), pas = factor(kic), def = 1 }
		else
			local kk = 1 - pen * 0.006
			m = { pac = factor(c.st[1]) * kk, sho = factor(c.st[2]) * kk, pas = factor(c.st[3]) * kk, def = factor(c.st[4]) * kk, gk = factor(e) }
		end
		out.slots[i] = { role = string.lower(s.pos), ax = s.ax, ay = s.ay, hair = c.hair, name = c.name, m = m }
	end
	return out
end

-- Equip best: the five cards that give the highest team OVR in the current formation.
-- Only the top five cards of each position can be in the best team, so try every way of placing those.
function Core.equipBest(d)
	local slots = Core.slotsOf(d.formation)
	local inSquad = {}
	for _, id in d.squad do inSquad[id] = true end
	local cand = {}
	for _, pos in Core.POSITIONS do
		local list = {}
		for _, c in d.cards do
			if c.pos == pos then table.insert(list, c) end
		end
		table.sort(list, function(a, b)
			if a.ovr ~= b.ovr then return a.ovr > b.ovr end
			return a.id < b.id
		end)
		for i = 1, math.min(5, #list) do table.insert(cand, list[i]) end
	end
	-- Current players first, so a tie keeps the team you already have
	local ordered = {}
	for _, c in cand do if inSquad[c.id] then table.insert(ordered, c) end end
	for _, c in cand do if not inSquad[c.id] then table.insert(ordered, c) end end
	local top = 0
	for _, c in ordered do top = math.max(top, c.ovr) end
	local best, bestPick = -1, nil
	local chosen, used = {}, {}
	local function place(i: number, sum: number)
		if sum + (5 - i) * top <= best then return end -- can't beat the best found so far
		if i == 5 then
			best = sum
			bestPick = table.clone(chosen)
			return
		end
		for _, c in ordered do
			if not used[c] then
				used[c] = true
				chosen[i + 1] = c
				place(i + 1, sum + Core.effOvr(c, slots[i + 1].pos))
				chosen[i + 1] = nil
				used[c] = nil
			end
		end
	end
	place(0, 0)
	if bestPick then
		for i, c in bestPick do d.squad[i] = c.id end
	end
end

-- ---------- Market ----------
-- Fixed price from the rating: every point of OVR costs about 7.5% more.
-- 48 -> 25 pts, 65 -> 85, 74 -> 164, 75 -> 176, 85 -> 363, 94 -> 696
function Core.price(ovr: number): number
	return round(25 * 1.075 ^ (ovr - 48))
end

-- A random formation for the computer, different every game
function Core.randomFormation(): string
	return Core.FORMATION_NAMES[math.random(1, #Core.FORMATION_NAMES)]
end

return Core
