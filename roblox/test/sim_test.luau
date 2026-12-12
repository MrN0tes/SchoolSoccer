-- Runs the simulation with no screen: demo matches and full matches against the computer
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local env = { Color3 = roblox.Color3 }
setmetatable(env, { __index = _G })
local src = fs.readFile(arg and arg[1] or "src/SoccerSim.luau")
local Sim = luau.load(luau.compile(src), { debugName = "SoccerSim", environment = env })()

local function playMatch(diff, policy)
	local g = Sim.new()
	g:startMatch(diff)
	local steps, goals, maxState = 0, 0, {}
	local events = {}
	while g.state ~= "over" and steps < 60 * 60 * 6 do
		local input = Sim.newInput()
		if policy == "skip" and g.state == "intro" then g:requestSkip() end
		if policy == "skip" and g:replaying() then g:requestSkip() end
		-- A simple "you": run at the ball and shoot towards the goal
		local me = g:me().p
		if me and g.state == "play" then
			local dx, dy = g.ball.x - me.x, g.ball.y - me.y
			local d = math.sqrt(dx * dx + dy * dy)
			if d > 0 then input.x, input.y = dx / d, dy / d end
			if d < 30 then input.shoot = true; input.shootCharge = 0.8 end
		end
		g:step(input)
		g:film()
		maxState[g.state] = true
		for _, e in g.events do events[e] = (events[e] or 0) + 1 end
		g.events = {}
		steps += 1
	end
	return g, steps, events, maxState
end

for _, diff in { "easy", "normal", "hard" } do
	local g, steps, ev, st = playMatch(diff, "skip")
	print(diff, "formation", g.cpuFormation, "| score", g.score.home, g.score.away, "| steps", steps, "| state", g.state,
		"| goals", ev.goal or 0, "| states seen", (st.intro and "intro " or "") .. (st.kickoff and "kickoff " or "") .. (st.play and "play " or "") .. (st.goal and "goal " or ""))
end

-- Intro and replays not skipped: the intro takes 11.2 s, each goal 2.4 + 6.4 s
local g = Sim.new(); g:startMatch("normal")
local n = 0
while g.state == "intro" do g:step(Sim.newInput()); n += 1 end
print("intro steps", n, "(~672)", "state", g.state)
-- Force a goal and time the goal pause
for _ = 1, 90 do g:step(Sim.newInput()); g:film() end
g.ball.x, g.ball.y, g.ball.vx, g.ball.vy = Sim.F.r - 12, Sim.GT + 14, 14, 0
local k, sawReplay = 0, false
repeat g:step(Sim.newInput()); g:film(); k += 1; if g:replaying() then sawReplay = true; local f = g:replayFrame(); assert(#f.p == 10) end until g.state ~= "goal" and k > 5
print("goal pause steps", k, "(~528)", "replay seen", sawReplay, "score", g.score.home, g.score.away, "next", g.state)

-- Demo mode: AI vs AI never ends and never replays
local d = Sim.new()
local goals = 0
for _ = 1, 60 * 120 do
	d:step(nil); d:film()
	for _, e in d.events do if e == "goal" then goals += 1 end end
	d.events = {}
	assert(not d:replaying(), "demo replay")
end
print("demo 2 min: goals", goals, "score kept at", d.score.home, d.score.away, "state", d.state)

-- Every formation for the computer
local seen = {}
for _ = 1, 200 do local m = Sim.new(); m:startMatch("normal"); seen[m.cpuFormation] = true end
local c = 0; for _ in seen do c += 1 end
print("formations seen", c)
