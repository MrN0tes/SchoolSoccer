-- School Soccer: the match itself (rules, physics and computer players), with no Roblox drawing.
-- A straight port of the browser game's script.js, so the game plays the same.
-- Everything is in "pitch units": the pitch picture is 1100 x 700, like the browser canvas.

local Sim = {}

local TAU = math.pi * 2
local W, H = 1100, 700
local F = { x = 50, y = 40, w = 1000, h = 620, r = 0, b = 0, cx = 0, cy = 0 }
F.r = F.x + F.w; F.b = F.y + F.h; F.cx = F.x + F.w / 2; F.cy = F.y + F.h / 2
local GOAL_W, GOAL_D = 170, 34
local GT, GB = F.cy - GOAL_W / 2, F.cy + GOAL_W / 2
local BOX_D, BOX_W, SIX_D, SIX_W, SPOT = 150, 380, 55, 200, 110
local PR, BR, POST_R = 15, 8, 5
local REACH = PR + BR + 9
local MATCH_SECONDS = 180
local FRICTION = 0.98

Sim.W, Sim.H, Sim.F, Sim.TAU = W, H, F, TAU
Sim.GOAL_W, Sim.GOAL_D, Sim.GT, Sim.GB = GOAL_W, GOAL_D, GT, GB
Sim.BOX_D, Sim.BOX_W, Sim.SIX_D, Sim.SIX_W, Sim.SPOT = BOX_D, BOX_W, SIX_D, SIX_W, SPOT
Sim.PR, Sim.BR, Sim.POST_R = PR, BR, POST_R

local DIFF = {
	easy = { speed = 2.6, aim = 0.22, react = 0.12, gk = 2.3 },
	normal = { speed = 3.0, aim = 0.12, react = 0.3, gk = 2.8 },
	hard = { speed = 3.35, aim = 0.06, react = 0.6, gk = 3.2 },
}
local TEAMMATE = DIFF.normal
Sim.DIFF = DIFF

local TEAMS = {
	home = { color = Color3.fromHex("#2f7de1"), dark = Color3.fromHex("#163f7a"), gk = Color3.fromHex("#f2c230"), gkDark = Color3.fromHex("#7a5c00"), dir = 1, label = "Blue" },
	away = { color = Color3.fromHex("#e5484d"), dark = Color3.fromHex("#7d1d21"), gk = Color3.fromHex("#5fd39c"), gkDark = Color3.fromHex("#1d6b45"), dir = -1, label = "Red" },
}
Sim.TEAMS = TEAMS

-- ax: 0 = own goal line, 1 = opponent goal line. ay: 0 = top, 1 = bottom.
local FORMATION = {
	{ role = "gk", ax = 0.03, ay = 0.5 },
	{ role = "def", ax = 0.20, ay = 0.30 },
	{ role = "def", ax = 0.20, ay = 0.70 },
	{ role = "fwd", ax = 0.40, ay = 0.35 },
	{ role = "fwd", ax = 0.40, ay = 0.65 },
}
-- The 8 formations from My Club: the computer picks one at random every game
local FORMATIONS = {
	["2-2"] = { { "gk", 0.03, 0.5 }, { "def", 0.20, 0.30 }, { "def", 0.20, 0.70 }, { "fwd", 0.40, 0.35 }, { "fwd", 0.40, 0.65 } },
	["1-2-1"] = { { "gk", 0.03, 0.5 }, { "def", 0.17, 0.50 }, { "mid", 0.29, 0.24 }, { "mid", 0.29, 0.76 }, { "fwd", 0.42, 0.50 } },
	["2-1-1"] = { { "gk", 0.03, 0.5 }, { "def", 0.18, 0.30 }, { "def", 0.18, 0.70 }, { "mid", 0.30, 0.50 }, { "fwd", 0.42, 0.50 } },
	["1-1-2"] = { { "gk", 0.03, 0.5 }, { "def", 0.17, 0.50 }, { "mid", 0.29, 0.50 }, { "fwd", 0.40, 0.30 }, { "fwd", 0.40, 0.70 } },
	["3-1"] = { { "gk", 0.03, 0.5 }, { "def", 0.20, 0.17 }, { "def", 0.13, 0.50 }, { "def", 0.20, 0.83 }, { "fwd", 0.42, 0.50 } },
	["1-3"] = { { "gk", 0.03, 0.5 }, { "def", 0.17, 0.50 }, { "fwd", 0.38, 0.15 }, { "fwd", 0.43, 0.50 }, { "fwd", 0.38, 0.85 } },
	["1-1-1-1"] = { { "gk", 0.03, 0.5 }, { "def", 0.12, 0.50 }, { "mid", 0.21, 0.50 }, { "mid", 0.31, 0.50 }, { "fwd", 0.42, 0.50 } },
	["4"] = { { "gk", 0.03, 0.5 }, { "def", 0.18, 0.10 }, { "def", 0.18, 0.37 }, { "def", 0.18, 0.63 }, { "def", 0.18, 0.90 } },
}
local FORMATION_NAMES = { "2-2", "1-2-1", "2-1-1", "1-1-2", "3-1", "1-3", "1-1-1-1", "4" }
Sim.FORMATIONS, Sim.FORMATION_NAMES = FORMATIONS, FORMATION_NAMES

local HAIR = { "#2b1d14", "#4a2f1b", "#111111", "#c58c4f", "#e6c27a", "#6b3e26" }

-- Intro timings (seconds since the intro began)
local INTRO = { lineup = 3.6, toss = 6.6, flip = 7.4, result = 8.2, run = 8.6, ["end"] = 11.2 }
local LINE_Y = F.b - 80
local TUNNEL_Y = H + 24
Sim.INTRO, Sim.LINE_Y, Sim.TUNNEL_Y = INTRO, LINE_Y, TUNNEL_Y

-- Goal replays
local CELEBRATE = 2.4
local REPLAY_SPAN = 3.2
local REPLAY_SPEED = 0.5
local REPLAY_TIME = REPLAY_SPAN / REPLAY_SPEED
local AFTER_GOAL = 0.5
local TAPE_LEN = math.floor(REPLAY_SPAN * 60 + 0.5)
Sim.CELEBRATE, Sim.REPLAY_TIME, Sim.TAPE_LEN = CELEBRATE, REPLAY_TIME, TAPE_LEN

-- ---------- Helpers ----------
local function clamp(v: number, a: number, b: number): number
	return math.max(a, math.min(b, v))
end
local function rand(a: number, b: number): number
	return a + math.random() * (b - a)
end
local function hypot(x: number, y: number): number
	return math.sqrt(x * x + y * y)
end
local function dist(a, b): number
	return hypot(a.x - b.x, a.y - b.y)
end
local function angDiff(a: number, b: number): number
	local d = math.fmod(a - b, TAU)
	if d > math.pi then d -= TAU end
	if d < -math.pi then d += TAU end
	return d
end
local function unit(x: number, y: number)
	local d = hypot(x, y)
	if d == 0 then d = 1 end
	return x / d, y / d
end
local function ownGoalX(team: string): number
	return if TEAMS[team].dir == 1 then F.x else F.r
end
local function oppGoalX(team: string): number
	return if TEAMS[team].dir == 1 then F.r else F.x
end
local function toX(team: string, ax: number): number
	return if TEAMS[team].dir == 1 then F.x + ax * F.w else F.r - ax * F.w
end
local function progress(team: string, x: number): number
	return if TEAMS[team].dir == 1 then (x - F.x) / F.w else (F.r - x) / F.w
end
local function other(team: string): string
	return if team == "home" then "away" else "home"
end
Sim.clamp, Sim.other, Sim.hypot = clamp, other, hypot

local NEUTRAL = { pac = 1, sho = 1, pas = 1, def = 1, gk = 1 }
local function newInput()
	return { x = 0, y = 0, sprint = false, shoot = false, shootCharge = 0, pass = false, switch = false }
end
Sim.newInput = newInput

-- ---------- A match ----------
local Game = {}
Game.__index = Game

function Sim.new()
	local g = setmetatable({}, Game)
	g.players = {}
	g.ball = { x = F.cx, y = F.cy, vx = 0, vy = 0, spin = 0, ignore = nil, ignoreT = 0 }
	g.trail = {}
	g.score = { home = 0, away = 0 }
	g.timeLeft = MATCH_SECONDS
	g.state = "kickoff" -- intro | kickoff | play | goal | over
	g.stateTimer = 1
	g.mode = "demo" -- demo: AI vs AI behind the menu. single: you vs the computer.
	-- host: an online match the server runs. guest: an online match drawn from the server's snapshots.
	g.mySid = 0 -- which person in people is you
	g.paused = false
	g.difficulty = "normal"
	g.kickoffTeam = "home"
	g.goalTeam = nil
	g.cpuFormation = "2-2"
	g.chasers = { home = nil, away = nil }
	g.people = {} -- { team, p, inp }
	g.tape = {}
	g.replay = nil
	g.events = {} -- "goal", "over", "kickoff" for the screen to react to
	for _, team in { "home", "away" } do
		for i, f in FORMATION do
			table.insert(g.players, {
				team = team, role = f.role, ax = f.ax, ay = f.ay, id = team .. i, index = #g.players + 1,
				x = 0, y = 0, vx = 0, vy = 0, face = 0, cd = 0, stuck = 0, anim = math.random() * TAU,
				stamina = 1, hair = HAIR[((i - 1) * 3 + (if team == "away" then 2 else 0)) % #HAIR + 1], m = NEUTRAL,
			})
		end
	end
	for _, p in g.players do p.hair0 = p.hair end
	g:resetPositions("home")
	return g
end

function Game:isDemo(): boolean
	return self.mode == "demo"
end
function Game:me()
	for _, h in self.people do
		if h.sid == self.mySid then return h end
	end
	return nil
end
function Game:isOnline(): boolean
	return self.mode == "host" or self.mode == "guest"
end
function Game:controllerOf(p)
	if self:isDemo() then return nil end
	for _, h in self.people do
		if h.p == p then return h end
	end
	return nil
end
function Game:teamPlayers(team: string)
	local t = {}
	for _, p in self.players do
		if p.team == team then table.insert(t, p) end
	end
	return t
end

-- Everyone back to the standard 2-2 with normal stats.
-- club: your My Club lineup for the home team. cpu: the computer's formation for the away team.
function Game:setupTeams(club, cpu: string?)
	for _, team in { "home", "away" } do
		for i, p in self:teamPlayers(team) do
			local f = FORMATION[i]
			p.role, p.ax, p.ay, p.hair, p.m = f.role, f.ax, f.ay, p.hair0, NEUTRAL
		end
	end
	if cpu then
		for i, p in self:teamPlayers("away") do
			local s = FORMATIONS[cpu][i]
			p.role, p.ax, p.ay = s[1], s[2], s[3]
		end
	end
	if club then
		for i, p in self:teamPlayers("home") do
			local s = club.slots[i]
			p.role, p.ax, p.ay, p.hair, p.m = s.role, s.ax, s.ay, s.hair, s.m
		end
	end
end

-- ---------- Match flow ----------
local RANK = { fwd = 0, mid = 1, def = 2 }
function Game:takerOf(kickTeam: string)
	local best = nil
	for _, p in self.players do
		if p.team == kickTeam and p.role ~= "gk" then
			if not best or RANK[p.role] < RANK[best.role] or (RANK[p.role] == RANK[best.role] and p.ax > best.ax) then
				best = p
			end
		end
	end
	return best
end

function Game:kickoffSpot(p, kickTeam: string)
	if p == self:takerOf(kickTeam) then
		return F.cx - TEAMS[kickTeam].dir * (PR + BR + 2), F.cy
	end
	return toX(p.team, if p.role == "fwd" then 0.38 else p.ax), F.y + p.ay * F.h
end

function Game:resetPositions(kickTeam: string)
	local ball = self.ball
	ball.x, ball.y, ball.vx, ball.vy, ball.ignore = F.cx, F.cy, 0, 0, nil
	self.trail = {}
	self.tape = {}
	for _, p in self.players do
		p.x, p.y = self:kickoffSpot(p, kickTeam)
		p.vx, p.vy, p.cd, p.stuck = 0, 0, 0, 0
		p.face = if TEAMS[p.team].dir == 1 then 0 else math.pi
	end
	-- You take over the kick-off taker if it's your team's kick-off, else your most advanced player
	local taker = self:takerOf(kickTeam)
	for _, h in self.people do
		local best = nil
		for _, p in self.players do
			if p.team == h.team and p.role ~= "gk" then
				if p == taker then best = p; break end
				if not best or (p.role == "fwd" and best.role ~= "fwd") then best = p end
			end
		end
		h.p = best
		h.inp = newInput()
	end
end

-- Against the computer. club: your My Club lineup (nil plays the standard team)
function Game:startMatch(difficulty: string, club)
	self.mode = "single"
	self.paused = false
	self.difficulty = difficulty
	self.mySid = 0
	self.people = { { sid = 0, team = "home", p = nil, inp = newInput(), seq = 0 } }
	self.cpuFormation = FORMATION_NAMES[math.random(1, #FORMATION_NAMES)]
	self:setupTeams(club, self.cpuFormation)
	self:kickOffMatch()
end

-- Online, on the server: people = { { sid, team }, ... }. Everyone plays the standard team.
function Game:startOnline(people)
	self.mode = "host"
	self.paused = false
	self.people = {}
	for _, h in people do
		table.insert(self.people, { sid = h.sid, team = h.team, p = nil, inp = newInput(), seq = 0 })
	end
	self:setupTeams(nil, nil)
	self:kickOffMatch()
end

function Game:kickOffMatch()
	self.score = { home = 0, away = 0 }
	self.timeLeft = MATCH_SECONDS
	self.kickoffTeam = if math.random() < 0.5 then "home" else "away" -- the coin toss
	for _, p in self.players do p.stamina = 1 end
	self:resetPositions(self.kickoffTeam)
	self:startIntro()
end

function Game:enterDemo()
	self.mode = "demo"
	self.paused = false
	self.people = {}
	self.mySid = 0
	self:setupTeams(nil, nil)
	self.score = { home = 0, away = 0 }
	self:resetPositions("home")
	self.state = "kickoff"
	self.stateTimer = 1
end

-- ---------- Intro ----------
function Game:introT(): number
	return INTRO["end"] - self.stateTimer
end

-- Walk-out order inside each team: a forward leads as captain, the keeper is second
function Game:introSlot(p)
	local t = self:teamPlayers(p.team)
	local order = { t[4], t[1], t[2], t[3], t[5] }
	local i = table.find(order, p) or 1
	local side = if p.team == "home" then -1 else 1
	return { x = F.cx + side * 18, y = TUNNEL_Y + (i - 1) * 36 }, { x = F.cx + side * (46 + (i - 1) * 44), y = LINE_Y }
end

-- The referee walks out with the ball, goes to the centre spot for the toss, then jogs off
function Sim.refPos(t: number)
	local function ease(v: number): number
		v = clamp(v, 0, 1)
		return v * v * (3 - 2 * v)
	end
	local out, mid = ease(t / 3), ease((t - INTRO.toss) / (INTRO.flip - INTRO.toss))
	local off = ease((t - INTRO.run) / (INTRO["end"] - INTRO.run - 0.4))
	local y0, y1, y2 = TUNNEL_Y - 30, LINE_Y - 34, F.cy + 40
	return F.cx + 170 * off,
		y0 + (y1 - y0) * out + (y2 - y1) * mid + (F.b - 24 - y2) * off,
		(t > 0 and t < 3) or (t > INTRO.toss and t < INTRO.flip) or (t > INTRO.run and t < INTRO["end"] - 0.4)
end

function Game:startIntro()
	self.state = "intro"
	self.stateTimer = INTRO["end"]
	for _, p in self.players do
		local s = self:introSlot(p)
		p.x, p.y, p.vx, p.vy, p.face = s.x, s.y, 0, 0, -math.pi / 2
	end
	local rx, ry = Sim.refPos(0)
	self.ball.x, self.ball.y, self.ball.vx, self.ball.vy = rx + 10, ry, 0, 0
	self.trail = {}
end

function Game:introStep(dt: number)
	self.stateTimer -= dt
	local t = self:introT()
	if self.stateTimer <= 0 then return self:endIntro() end
	for _, p in self.players do
		if t < INTRO.run then
			local _, line = self:introSlot(p)
			self:moveToward(p, line.x, line.y, 1.9)
			if t > INTRO.lineup - 0.4 and hypot(p.vx, p.vy) < 0.4 then p.face = math.pi / 2 end
		else
			local sx, sy = self:kickoffSpot(p, self.kickoffTeam)
			self:moveToward(p, sx, sy, 3.2)
		end
		p.x += p.vx; p.y += p.vy
		p.anim += hypot(p.vx, p.vy) * 0.22
	end
	local rx, ry = Sim.refPos(t)
	local ball = self.ball
	if t < INTRO.flip then
		ball.x, ball.y = rx + 10, ry - 4
	else
		ball.x += (F.cx - ball.x) * 0.15; ball.y += (F.cy - ball.y) * 0.15
	end
end

function Game:endIntro()
	self:resetPositions(self.kickoffTeam)
	self.state = "kickoff"
	self.stateTimer = 1.2
	table.insert(self.events, "kickoff")
end

-- Skip the intro, or a goal replay once it's playing
function Game:requestSkip()
	if self:isDemo() then return end
	if self.state == "intro" then
		self:endIntro()
	elseif self.state == "goal" and self.stateTimer <= REPLAY_TIME then
		self.stateTimer = 0
	end
end

function Game:endMatch()
	self.state = "over"
	table.insert(self.events, "over")
end

-- ---------- Goal replays ----------
function Game:goalLength(): number
	return if self:isDemo() then CELEBRATE else CELEBRATE + REPLAY_TIME
end
function Game:replaying(): boolean
	return self.state == "goal" and not self:isDemo() and self.replay ~= nil and self.stateTimer <= REPLAY_TIME
end

-- Called after every step: keeps the last few seconds on a "tape"
function Game:film()
	if self.state ~= "goal" then self.replay = nil end
	if self:isDemo() or self.paused then return end
	if self.state == "goal" and not self.replay and self.stateTimer <= REPLAY_TIME then
		self.replay = if #self.tape > 20 then self.tape else nil
	end
	local filming = self.state == "play" or (self.state == "goal" and self:goalLength() - self.stateTimer < AFTER_GOAL)
	if not filming then return end
	local frame = { p = {}, b = { self.ball.x, self.ball.y, self.ball.spin } }
	for i, q in self.players do frame.p[i] = { q.x, q.y, q.face, q.anim } end
	table.insert(self.tape, frame)
	if #self.tape > TAPE_LEN then table.remove(self.tape, 1) end
end

-- The replay frame to draw now: { p = { {x, y, face, anim}, ... }, b = {x, y, spin}, trail = { {x, y} } }
function Game:replayFrame()
	local replay = self.replay
	local at = (1 - self.stateTimer / REPLAY_TIME) * TAPE_LEN - (TAPE_LEN - #replay)
	local i = clamp(math.floor(at), 0, #replay - 1)
	local j = math.min(i + 1, #replay - 1)
	local k = clamp(at - i, 0, 1)
	local A, B = replay[i + 1], replay[j + 1]
	local function mix(a: number, b: number): number
		return a + (b - a) * k
	end
	local out = { p = {}, b = { mix(A.b[1], B.b[1]), mix(A.b[2], B.b[2]), mix(A.b[3], B.b[3]) }, trail = {} }
	for n, a in A.p do
		local b = B.p[n]
		out.p[n] = { mix(a[1], b[1]), mix(a[2], b[2]), a[3], mix(a[4], b[4]) }
	end
	for n = math.max(1, i - 9), i do
		local f, e = replay[n + 1], replay[n]
		if hypot(f.b[1] - e.b[1], f.b[2] - e.b[2]) > 7 then table.insert(out.trail, { x = f.b[1], y = f.b[2] }) end
	end
	return out
end

function Game:onGoal(team: string)
	self.state = "goal"
	self.stateTimer = self:goalLength()
	self.goalTeam = team
	self.kickoffTeam = other(team)
	if not self:isDemo() then self.score[team] += 1 end
	table.insert(self.events, "goal")
end

-- ---------- Kicking ----------
function Game:inRange(p): boolean
	return dist(p, self.ball) <= REACH
end

function Game:kick(p, ang: number, power: number)
	local ball = self.ball
	local c, s = math.cos(ang), math.sin(ang)
	ball.x = p.x + c * (PR + BR + 1)
	ball.y = p.y + s * (PR + BR + 1)
	ball.vx = c * power + p.vx * 0.2
	ball.vy = s * power + p.vy * 0.2
	ball.ignore = p; ball.ignoreT = 8
	p.face = ang
	p.cd = 18
end

function Game:passTo(p, t)
	local tx, ty = t.x + t.vx * 18, t.y + t.vy * 18
	local d = hypot(tx - p.x, ty - p.y)
	local wobble = math.max(0, 1.05 - p.m.pas) * 0.3 * rand(-1, 1)
	self:kick(p, math.atan2(ty - p.y, tx - p.x) + wobble, math.min(16, 2.2 + d / 48))
end

-- Your pass: the teammate most in line with where you face (goalkeeper included)
function Game:aimedTeammate(p)
	local best, bs = nil, math.huge
	for _, t in self.players do
		if t.team == p.team and t ~= p then
			local diff = math.abs(angDiff(math.atan2(t.y - p.y, t.x - p.x), p.face))
			if diff <= 1.3 then
				local s = diff * 250 + dist(p, t) * 0.4
				if s < bs then bs = s; best = t end
			end
		end
	end
	if not best then
		for _, t in self.players do
			if t.team == p.team and t ~= p then
				local d = dist(p, t)
				if d < bs then bs = d; best = t end
			end
		end
	end
	return best
end

-- Computer pass: the most advanced open teammate
function Game:openTeammate(p)
	local best, bp = nil, -1
	for _, t in self.players do
		if t.team == p.team and t ~= p and t.role ~= "gk" then
			local d = dist(p, t)
			if d >= 90 and d <= 460 then
				local open = true
				for _, o in self.players do
					if o.team ~= t.team and dist(o, t) <= 70 then open = false; break end
				end
				if open then
					local pr = progress(t.team, t.x)
					if pr > bp then bp = pr; best = t end
				end
			end
		end
	end
	return best
end

-- Q: take over the teammate nearest the ball (goalkeeper included)
function Game:switchCtrl(h)
	local best, bd = nil, math.huge
	for _, p in self.players do
		if p.team == h.team and not self:controllerOf(p) then
			local d = dist(p, self.ball)
			if d < bd then bd = d; best = p end
		end
	end
	if best then h.p = best end
end

-- ---------- Movement ----------
function Game:movePlayer(p, tvx: number, tvy: number, accel: number?)
	local a = accel or 0.18
	p.vx += (tvx - p.vx) * a
	p.vy += (tvy - p.vy) * a
	if hypot(tvx, tvy) > 0.3 then p.face = math.atan2(tvy, tvx) end
end

function Game:moveToward(p, tx: number, ty: number, speed: number)
	local dx, dy = tx - p.x, ty - p.y
	local d = hypot(dx, dy)
	if d < 2 then return self:movePlayer(p, 0, 0) end
	local s = speed * math.min(1, d / 30)
	self:movePlayer(p, dx / d * s, dy / d * s)
end

-- Moves your player from your controls
function Game:controlPlayer(p, h)
	local inp = h.inp
	local mag = hypot(inp.x, inp.y)
	local sprinting = inp.sprint and mag > 0.1 and p.stamina > 0.02
	local speed = 3.4 * p.m.pac
	if sprinting then
		speed = 4.6 * p.m.pac
		p.stamina = math.max(0, p.stamina - 0.007 / p.m.def)
	else
		p.stamina = math.min(1, p.stamina + 0.0035)
	end
	self:movePlayer(p, inp.x * speed, inp.y * speed, 0.2)
	if inp.shoot then
		inp.shoot = false
		if self:inRange(p) and p.cd <= 0 then
			self:kick(p, p.face, (7 + clamp(inp.shootCharge, 0, 1) * 12) * p.m.sho)
		end
	end
	if inp.pass then
		inp.pass = false
		local t = if self:inRange(p) and p.cd <= 0 then self:aimedTeammate(p) else nil
		if t then
			self:passTo(p, t)
			if not self:controllerOf(t) then h.p = t end
		end
	end
	if inp.switch then
		inp.switch = false
		self:switchCtrl(h)
	end
end

-- ---------- Computer players ----------
function Game:computeChasers()
	local ball = self.ball
	local px, py = ball.x + ball.vx * 8, ball.y + ball.vy * 8
	for _, team in { "home", "away" } do
		local best, bd = nil, math.huge
		for _, p in self.players do
			if p.team == team and not (p.role == "gk" and not self:controllerOf(p)) then
				local d = hypot(p.x - px, p.y - py)
				if d < bd then bd = d; best = p end
			end
		end
		self.chasers[team] = best
	end
end

function Game:aiField(p, cfg)
	if self.chasers[p.team] == p then return self:aiChase(p, cfg) end
	-- Hold shape, sliding with the ball
	local ball = self.ball
	local bp = progress(p.team, ball.x)
	local ax = p.ax + (bp - 0.45) * 0.55
	if p.role == "def" then ax = clamp(ax, 0.08, 0.6)
	elseif p.role == "mid" then ax = clamp(ax, 0.18, 0.75)
	else ax = clamp(ax, 0.28, 0.88) end
	local ty = F.y + p.ay * F.h
	ty += (ball.y - ty) * 0.3
	self:moveToward(p, toX(p.team, ax), ty, cfg.speed * 0.85)
end

function Game:aiChase(p, cfg)
	local ball = self.ball
	local goalX = oppGoalX(p.team)
	local d = dist(p, ball)
	local ugx, ugy = unit(goalX - ball.x, F.cy - ball.y)
	local behind = (ball.x - p.x) * ugx + (ball.y - p.y) * ugy > 0

	if d <= REACH then
		p.stuck = if behind then 0 else p.stuck + 1
	else
		p.stuck = 0
	end

	if d <= REACH and p.cd <= 0 and math.random() < cfg.react then
		local toGoal = hypot(goalX - ball.x, F.cy - ball.y)
		if toGoal < 340 and (behind or p.stuck > 40) then
			local ty = F.cy + rand(-1, 1) * (GOAL_W / 2 - 22)
			self:kick(p, math.atan2(ty - p.y, goalX - p.x) + rand(-1, 1) * cfg.aim, rand(14, 17) * p.m.sho)
			return
		end
		local dir = TEAMS[p.team].dir
		local pressured = false
		for _, o in self.players do
			if o.team ~= p.team and dist(o, p) < 60 and (o.x - p.x) * dir > 0 then pressured = true; break end
		end
		if pressured or math.random() < 0.12 then
			local t = self:openTeammate(p)
			if t and progress(t.team, t.x) >= progress(p.team, p.x) - 0.1 then
				self:passTo(p, t)
				return
			end
		end
		if behind or p.stuck > 40 then
			-- Dribble tap toward goal, steering round a blocker
			local ang = math.atan2(F.cy - ball.y, goalX - ball.x)
			for _, o in self.players do
				if o.team ~= p.team then
					local ox, oy = o.x - ball.x, o.y - ball.y
					local fwd = ox * math.cos(ang) + oy * math.sin(ang)
					local lat = -ox * math.sin(ang) + oy * math.cos(ang)
					if fwd > 0 and fwd < 90 and math.abs(lat) < 32 then
						ang += if lat > 0 then -0.65 else 0.65
						break
					end
				end
			end
			self:kick(p, ang, cfg.speed + 1.3)
			p.cd = 14; p.stuck = 0
			return
		end
	end

	-- Get behind the ball, relative to the goal
	local bx, by = ball.x + ball.vx * 6, ball.y + ball.vy * 6
	local ux, uy = unit(goalX - bx, F.cy - by)
	local tx, ty = bx - ux * (PR + BR - 2), by - uy * (PR + BR - 2)
	local ahead = (p.x - bx) * ux + (p.y - by) * uy
	if ahead > -6 and hypot(p.x - bx, p.y - by) < 70 then
		local px, py = -uy, ux
		local side = if ((p.x - bx) * px + (p.y - by) * py) >= 0 then 1 else -1
		tx += px * side * 30 - ux * 12
		ty += py * side * 30 - uy * 12
	end
	local tdx, tdy = tx - p.x, ty - p.y
	local td = hypot(tdx, tdy)
	if td == 0 then td = 1 end
	self:movePlayer(p, tdx / td * cfg.speed, tdy / td * cfg.speed)
end

function Game:aiGK(p, cfg)
	local ball = self.ball
	local dir, gx = TEAMS[p.team].dir, ownGoalX(p.team)
	local lineX = gx + dir * 22
	local d = dist(p, ball)
	local inBox = math.abs(ball.x - gx) < BOX_D and math.abs(ball.y - F.cy) < BOX_W / 2
	local speed = hypot(ball.vx, ball.vy)

	if d <= REACH and p.cd <= 0 and math.random() < 0.5 then
		local ang = (if dir == 1 then 0 else math.pi) + (if ball.y < F.cy then -1 else 1) * dir * rand(0.2, 0.7)
		self:kick(p, ang, rand(13, 15.5) * p.m.sho)
		return
	end
	if inBox and (d < 130 or speed < 1.5) then
		self:moveToward(p, ball.x, ball.y, cfg.gk * 1.15)
	else
		local ty = ball.y
		if ball.vx * dir < -0.5 then
			local t = (lineX - ball.x) / ball.vx
			if t > 0 and t < 80 then ty = ball.y + ball.vy * t end
		end
		ty = clamp(ty, GT + 12, GB - 12)
		self:moveToward(p, lineX, F.cy + (ty - F.cy) * 0.9, cfg.gk * 1.2)
	end
end

-- ---------- Physics ----------
function Game:collidePlayers()
	local ps = self.players
	for i = 1, #ps do
		for j = i + 1, #ps do
			local a, b = ps[i], ps[j]
			local dx, dy = b.x - a.x, b.y - a.y
			local d, m = hypot(dx, dy), PR * 2
			if d < m and d ~= 0 then
				local o, nx, ny = m - d, dx / d, dy / d
				local wa = a.m.def / (a.m.def + b.m.def)
				a.x -= nx * o * (1 - wa); a.y -= ny * o * (1 - wa)
				b.x += nx * o * wa; b.y += ny * o * wa
			end
		end
	end
end

function Game:clampPlayer(p)
	p.x = clamp(p.x, F.x + PR * 0.5, F.r - PR * 0.5)
	p.y = clamp(p.y, F.y + PR * 0.5, F.b - PR * 0.5)
	if p.role == "gk" then
		p.x = if TEAMS[p.team].dir == 1 then clamp(p.x, F.x + 8, F.x + BOX_D) else clamp(p.x, F.r - BOX_D, F.r - 8)
		p.y = clamp(p.y, F.cy - BOX_W / 2, F.cy + BOX_W / 2)
	end
end

function Game:collideBall(p)
	local ball = self.ball
	if ball.ignore == p and ball.ignoreT > 0 then return end
	local dx, dy = ball.x - p.x, ball.y - p.y
	local d, m = hypot(dx, dy), PR + BR
	if d >= m or d == 0 then return end
	local nx, ny = dx / d, dy / d
	ball.x, ball.y = p.x + nx * m, p.y + ny * m
	local vrel = (ball.vx - p.vx) * nx + (ball.vy - p.vy) * ny
	if vrel < 0 then
		local e = if vrel < -6 then 0.35 else 0.05 -- fast balls bounce off, slow ones are dribbled
		ball.vx -= (1 + e) * vrel * nx
		ball.vy -= (1 + e) * vrel * ny
	end
end

-- The ball sticks lightly to the feet of your player
function Game:dribbleAssist(p)
	local ball = self.ball
	if not p or self.state ~= "play" or p.cd > 0 then return end
	if ball.ignore == p and ball.ignoreT > 0 then return end
	local dx, dy = ball.x - p.x, ball.y - p.y
	local d = hypot(dx, dy)
	if d > PR + BR + 12 then return end
	if hypot(ball.vx - p.vx, ball.vy - p.vy) > 11 then return end
	local cur = math.atan2(dy, dx)
	local a = cur + clamp(angDiff(p.face, cur), -0.22, 0.22)
	local r = d + (PR + BR + 2 - d) * 0.35
	ball.x = p.x + math.cos(a) * r
	ball.y = p.y + math.sin(a) * r
	ball.vx += (p.vx - ball.vx) * 0.6
	ball.vy += (p.vy - ball.vy) * 0.6
end

function Game:sideWall(lx: number, s: number)
	local ball = self.ball
	local past = (lx - ball.x) * s -- > 0: ball centre behind the goal line
	if past + BR <= 0 then return end
	local inMouth = ball.y > GT and ball.y < GB
	if inMouth then
		if past > 0 then -- inside the net
			local back = lx - s * GOAL_D
			if (back - ball.x) * s + BR > 0 then ball.x = back + s * BR; ball.vx = s * math.abs(ball.vx) * 0.25 end
			if ball.y - BR < GT then ball.y = GT + BR; ball.vy = math.abs(ball.vy) * 0.3 end
			if ball.y + BR > GB then ball.y = GB - BR; ball.vy = -math.abs(ball.vy) * 0.3 end
		end
	else
		ball.x = lx + s * BR
		ball.vx = s * math.abs(ball.vx) * 0.7
	end
end

function Game:walls()
	local ball = self.ball
	if ball.y - BR < F.y then ball.y = F.y + BR; ball.vy = math.abs(ball.vy) * 0.7 end
	if ball.y + BR > F.b then ball.y = F.b - BR; ball.vy = -math.abs(ball.vy) * 0.7 end
	self:sideWall(F.x, 1)
	self:sideWall(F.r, -1)
	for _, px in { F.x, F.r } do
		for _, py in { GT, GB } do
			local dx, dy = ball.x - px, ball.y - py
			local d, m = hypot(dx, dy), POST_R + BR
			if d < m and d ~= 0 then
				local nx, ny = dx / d, dy / d
				ball.x, ball.y = px + nx * m, py + ny * m
				local vn = ball.vx * nx + ball.vy * ny
				if vn < 0 then
					ball.vx -= 1.75 * vn * nx; ball.vy -= 1.75 * vn * ny
				end
			end
		end
	end
end

function Game:updateTrail()
	local ball = self.ball
	local sp = hypot(ball.vx, ball.vy)
	if sp > 7 then
		table.insert(self.trail, { x = ball.x, y = ball.y })
		if #self.trail > 10 then table.remove(self.trail, 1) end
	elseif #self.trail > 0 then
		table.remove(self.trail, 1)
	end
end

function Game:updateBall()
	local ball = self.ball
	ball.x += ball.vx; ball.y += ball.vy
	ball.vx *= FRICTION; ball.vy *= FRICTION
	local sp = hypot(ball.vx, ball.vy)
	if sp < 0.03 then ball.vx = 0; ball.vy = 0 end
	ball.spin += sp / BR
	if ball.ignoreT > 0 then ball.ignoreT -= 1 end
	self:walls()
	self:updateTrail()
end

-- ---------- Main step (fixed 60 Hz) ----------
-- input: your controls this step { x, y, sprint, shoot, shootCharge, pass, switch }
function Game:step(input)
	if self.paused or self.state == "over" then return end
	local dt = 1 / 60

	if self.state == "intro" then
		self:introStep(dt)
		return
	end
	if self.state == "kickoff" then
		self.stateTimer -= dt
		if self.stateTimer <= 0 then self.state = "play" end
		return
	end
	if self.state == "play" and not self:isDemo() then
		self.timeLeft -= dt
		if self.timeLeft <= 0 then
			self.timeLeft = 0
			return self:endMatch()
		end
	end
	if self.state == "goal" then
		self.stateTimer -= dt
		if self.stateTimer <= 0 then
			if not self:isDemo() and self.timeLeft <= 0 then return self:endMatch() end
			self:resetPositions(self.kickoffTeam)
			self.state = "kickoff"
			self.stateTimer = 1
			table.insert(self.events, "kickoff")
			return
		end
	end

	local mine = self:me()
	if not self:isDemo() and mine and input and self.state == "play" then
		local li = mine.inp
		li.x, li.y, li.sprint = input.x, input.y, input.sprint
		if input.shoot then li.shoot = true; li.shootCharge = input.shootCharge end
		if input.pass then li.pass = true end
		if input.switch then li.switch = true end
	end

	self:computeChasers()
	for _, p in self.players do
		if p.cd > 0 then p.cd -= 1 end
		local h = self:controllerOf(p)
		if not h then p.stamina = math.min(1, p.stamina + 0.0035) end
		if self.state == "goal" then
			self:movePlayer(p, 0, 0, 0.08)
		else
			local cfg = if p.team == "away" and self.mode == "single" then DIFF[self.difficulty] else TEAMMATE
			if h then
				self:controlPlayer(p, h)
			elseif p.role == "gk" then
				self:aiGK(p, cfg)
			else
				self:aiField(p, cfg)
			end
		end
	end

	for _, p in self.players do
		p.x += p.vx; p.y += p.vy
		p.anim += hypot(p.vx, p.vy) * 0.22
	end
	self:collidePlayers()
	for _, p in self.players do self:clampPlayer(p) end
	self:updateBall()
	for _, p in self.players do self:collideBall(p) end
	if not self:isDemo() then
		for _, h in self.people do self:dribbleAssist(h.p) end
	end
	self:walls()

	if self.state == "play" then
		local ball = self.ball
		local inMouth = ball.y > GT and ball.y < GB
		if inMouth and ball.x < F.x - BR then
			self:onGoal("away")
		elseif inMouth and ball.x > F.r + BR then
			self:onGoal("home")
		end
	end
end

-- ---------- Online ----------
-- The server sends snapshots of its match about 30 times a second, packed small enough for
-- an unreliable remote event (under 900 bytes). Each person: who they are, their team, the
-- player they control and the last of their inputs the server has used.
local STATES = { "intro", "kickoff", "play", "goal", "over" }
local TEAM_CODE = { home = 1, away = 2 }
local CODE_TEAM = { "home", "away" }

function Game:snapshot(): buffer
	local n = #self.players
	local b = buffer.create(1 + n * 24 + 20 + 1 + 12 + 1 + #self.people * 7)
	local o = 0
	local function f32(v: number) buffer.writef32(b, o, v); o += 4 end
	local function u8(v: number) buffer.writeu8(b, o, v); o += 1 end
	u8(n)
	for _, p in self.players do
		f32(p.x); f32(p.y); f32(p.vx); f32(p.vy); f32(p.face); f32(p.stamina)
	end
	local ball = self.ball
	f32(ball.x); f32(ball.y); f32(ball.vx); f32(ball.vy); f32(ball.spin % (TAU * 10 / 0.6))
	u8(table.find(STATES, self.state) or 3)
	f32(self.stateTimer); f32(self.timeLeft)
	u8(math.min(255, self.score.home)); u8(math.min(255, self.score.away))
	u8(if self.goalTeam then TEAM_CODE[self.goalTeam] else 0)
	u8(TEAM_CODE[self.kickoffTeam])
	u8(#self.people)
	for _, h in self.people do
		u8(h.sid); u8(TEAM_CODE[h.team])
		u8(if h.p then (table.find(self.players, h.p) or 0) else 0)
		buffer.writeu32(b, o, h.seq or 0); o += 4
	end
	return b
end

-- Guest: what your controls this step look like on the wire: { seq, x, y, sprint }
function Sim.packInput(seq: number, x: number, y: number, sprint: boolean): buffer
	local b = buffer.create(7)
	buffer.writeu32(b, 0, seq)
	buffer.writei8(b, 4, math.floor(clamp(x, -1, 1) * 100 + 0.5))
	buffer.writei8(b, 5, math.floor(clamp(y, -1, 1) * 100 + 0.5))
	buffer.writeu8(b, 6, if sprint then 1 else 0)
	return b
end
function Sim.unpackInput(b: any)
	if typeof(b) ~= "buffer" or buffer.len(b) ~= 7 then return nil end
	return buffer.readu32(b, 0), buffer.readi8(b, 4) / 100, buffer.readi8(b, 5) / 100, buffer.readu8(b, 6) == 1
end

-- Guest: move your own player straight away from your keys, instead of waiting for the server
function Game:predictMove(p, x: number, y: number, sprint: boolean)
	local mag = hypot(x, y)
	local speed = if sprint and mag > 0.1 and p.stamina > 0.02 then 4.6 else 3.4
	self:movePlayer(p, x * speed, y * speed, 0.2)
	p.x += p.vx; p.y += p.vy
	self:clampPlayer(p)
end

-- Guest: the server's latest snapshot. Returns the state it was in before, or nil if it was bad.
function Game:applySnapshot(b: any)
	if typeof(b) ~= "buffer" or buffer.len(b) < 1 then return nil end
	local n = buffer.readu8(b, 0)
	if n ~= #self.players or buffer.len(b) < 1 + n * 24 + 20 + 1 + 12 + 1 then return nil end
	local o = 1
	local function f32(): number local v = buffer.readf32(b, o); o += 4; return v end
	local function u8(): number local v = buffer.readu8(b, o); o += 1; return v end
	local oldP = {}
	for i, p in self.players do oldP[i] = { p.x, p.y } end
	local ball = self.ball
	local oldB = { ball.x, ball.y }
	for _, p in self.players do
		p.x, p.y, p.vx, p.vy, p.face, p.stamina = f32(), f32(), f32(), f32(), f32(), f32()
	end
	ball.x, ball.y, ball.vx, ball.vy, ball.spin = f32(), f32(), f32(), f32(), f32()
	local prev = self.state
	self.state = STATES[u8()] or self.state
	self.stateTimer, self.timeLeft = f32(), f32()
	self.score.home, self.score.away = u8(), u8()
	self.goalTeam = CODE_TEAM[u8()]
	self.kickoffTeam = CODE_TEAM[u8()] or self.kickoffTeam
	local count = u8()
	local ack = 0
	local people = {}
	for _ = 1, count do
		if o + 7 > buffer.len(b) then break end
		local sid, team, pi = u8(), u8(), u8()
		local seq = buffer.readu32(b, o); o += 4
		table.insert(people, { sid = sid, team = CODE_TEAM[team] or "home", p = self.players[pi], inp = newInput() })
		if sid == self.mySid then ack = seq end
	end
	self.people = people

	-- Replay the moves the server hasn't seen yet, so your player stays where your keys put it
	local hist = {}
	for _, h in self.history or {} do
		if h.q > ack then table.insert(hist, h) end
	end
	local me = self:me()
	local mp = me and me.p
	if mp and self.state == "play" then
		self.history = hist
		local sx, sy = mp.x, mp.y
		local atFeet = hypot(ball.x - sx, ball.y - sy) < PR + BR + 14
		for _, h in hist do self:predictMove(mp, h.x, h.y, h.s) end
		if atFeet then ball.x += mp.x - sx; ball.y += mp.y - sy end -- the ball you're dribbling comes too
	else
		self.history = {}
	end

	-- Hide small corrections by easing from where things were drawn; big ones (kickoff) just jump
	for i, p in self.players do
		local ox, oy = (p.ox or 0) + oldP[i][1] - p.x, (p.oy or 0) + oldP[i][2] - p.y
		if hypot(ox, oy) > 60 then ox, oy = 0, 0 end
		p.ox, p.oy = ox, oy
	end
	local bx, by = (ball.ox or 0) + oldB[1] - ball.x, (ball.oy or 0) + oldB[2] - ball.y
	if hypot(bx, by) > 60 then bx, by = 0, 0 end
	ball.ox, ball.oy = bx, by
	if self.state == "kickoff" and prev ~= "kickoff" then self.trail = {} end
	if self.state == "goal" and prev ~= "goal" then table.insert(self.events, "goal") end
	if self.state == "kickoff" and prev ~= "kickoff" then table.insert(self.events, "kickoff") end
	if self.state == "over" and prev ~= "over" then table.insert(self.events, "over") end
	return prev
end

-- Guest, every step between snapshots: your player follows your keys, everything else glides at
-- its last known speed. q, x, y, sprint: the input you're sending the server this step.
function Game:guestStep(q: number, x: number, y: number, sprint: boolean)
	self.history = self.history or {}
	local me = self:me()
	local mp = me and me.p
	local state = self.state
	if state == "play" and mp then
		table.insert(self.history, { q = q, x = x, y = y, s = sprint })
		if #self.history > 180 then table.remove(self.history, 1) end
	end
	local ball = self.ball
	if state == "intro" then
		for _, p in self.players do
			p.x += p.vx; p.y += p.vy
			p.anim += hypot(p.vx, p.vy) * 0.22
		end
	elseif state == "play" or state == "goal" then
		local px, py = if mp then mp.x else 0, if mp then mp.y else 0
		for _, p in self.players do
			if p == mp and state == "play" then
				self:predictMove(p, x, y, sprint)
			else
				p.x += p.vx; p.y += p.vy
			end
			p.anim += hypot(p.vx, p.vy) * 0.22
		end
		local atFeet = mp and state == "play" and hypot(ball.x - px, ball.y - py) < PR + BR + 14
		if atFeet then
			ball.x += mp.x - px; ball.y += mp.y - py
		else
			ball.x += ball.vx; ball.y += ball.vy
		end
		ball.vx *= FRICTION; ball.vy *= FRICTION
		ball.spin += hypot(ball.vx, ball.vy) / BR
		self:walls()
		self:updateTrail()
	end
	for _, p in self.players do
		p.ox = (p.ox or 0) * 0.8; p.oy = (p.oy or 0) * 0.8
	end
	ball.ox = (ball.ox or 0) * 0.8; ball.oy = (ball.oy or 0) * 0.8
	if state == "kickoff" or state == "goal" or state == "intro" then self.stateTimer -= 1 / 60 end
end

return Sim
