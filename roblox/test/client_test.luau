-- Runs the real client script against Lune's Roblox objects (which check every class and property name),
-- with fake events, then plays a match with fake key presses.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

-- Signals
local function Signal()
	local s = { fns = {} }
	function s:Connect(fn) table.insert(self.fns, fn); return { Disconnect = function() end } end
	function s:Fire(...) for _, fn in self.fns do fn(...) end end
	return s
end

-- Instances wrapped so events and layout values work
local real = setmetatable({}, { __mode = "k" })
local wrapOf = setmetatable({}, { __mode = "k" })
local EVENTS = { InputBegan = true, InputEnded = true, InputChanged = true, Activated = true, MouseButton1Click = true }
local created = 0
local function wrap(inst)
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
			if key == "AbsoluteSize" then return roblox.Vector2.new(1100, 700) end
			if key == "AbsolutePosition" then return roblox.Vector2.new(0, 0) end
			if key == "GetPropertyChangedSignal" then return function() return Signal() end end
			local v = inst[key]
			if type(v) == "function" then
				return function(_, ...)
					local args = { ... }
					for i, a in args do if real[a] then args[i] = real[a] end end
					local r = { v(inst, table.unpack(args)) }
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
		__newindex = function(_, key, v)
			if real[v] then v = real[v] end
			inst[key] = v
		end,
	})
	return w
end
local Instance = { new = function(class) created += 1; return wrap(roblox.Instance.new(class)) end }

-- Services
local UIS = {
	InputBegan = Signal(), InputEnded = Signal(), InputChanged = Signal(), WindowFocusReleased = Signal(),
	TouchMoved = Signal(), TouchEnded = Signal(), TouchEnabled = false,
	GetFocusedTextBox = function() return nil end,
}
local RS = { RenderStepped = Signal() }
local playerGui = Instance.new("Folder")
local playerScripts = Instance.new("Folder")
local player = { WaitForChild = function(_, name) return if name == "PlayerGui" then playerGui else playerScripts end }
local Sim
local services = {
	Players = { LocalPlayer = player },
	RunService = RS,
	UserInputService = UIS,
	StarterGui = { SetCoreGuiEnabled = function() end },
	ReplicatedStorage = { WaitForChild = function() return "SoccerSim" end },
}
local fakeGame = { GetService = function(_, name) return services[name] end }

local env = setmetatable({
	game = fakeGame, Instance = Instance, Enum = roblox.Enum, Color3 = roblox.Color3, UDim = roblox.UDim, UDim2 = roblox.UDim2,
	Vector2 = roblox.Vector2, Vector3 = roblox.Vector3, Font = roblox.Font, ColorSequence = roblox.ColorSequence,
	ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
	task = { spawn = function(fn) pcall(fn) end },
	os = { clock = os.clock },
	require = function(x) if x == "SoccerSim" then return Sim end error("require " .. tostring(x)) end,
}, { __index = _G })

Sim = luau.load(luau.compile(fs.readFile("src/SoccerSim.luau")), { debugName = "SoccerSim", environment = env })()
luau.load(luau.compile(fs.readFile("src/SchoolSoccerClient.client.luau")), { debugName = "Client", environment = env })()
print("client started: instances created", created)

-- Find things in the GUI
local gui = playerGui:FindFirstChild("SchoolSoccer")
assert(gui, "no ScreenGui in PlayerGui")
local function find(pred)
	for _, d in real[gui]:GetDescendants() do if pred(d) then return wrap(d) end end
end
local function button(text)
	return find(function(d) return d:IsA("TextButton") and d.Text == text end)
end
local function visibleText(text)
	local o = find(function(d) return d:IsA("TextLabel") and d.Text == text end)
	if not o then return false end
	local p = real[o]
	while p and p ~= real[gui] do
		if p:IsA("GuiObject") and not p.Visible then return false end
		p = p.Parent
	end
	return true
end
local function frames(n) for _ = 1, n do RS.RenderStepped:Fire(1 / 60) end end
local K = roblox.Enum.KeyCode
local function key(name, down)
	local input = { UserInputType = roblox.Enum.UserInputType.Keyboard, KeyCode = K[name] }
	if down then UIS.InputBegan:Fire(input, false) else UIS.InputEnded:Fire(input, false) end
end

frames(120)
print("menu showing:", visibleText("School Soccer"), "| demo running")
button("Hard").Activated:Fire()
button("Kick off").Activated:Fire()
frames(60)
print("intro: title hidden at start", not visibleText("SCHOOL SOCCER"))
frames(60 * 4)
print("intro: line-up title card shows", visibleText("SCHOOL SOCCER"))
key("Space", true); key("Space", false)
frames(2)
print("after Space: skipped intro, kick off banner", visibleText("Kick off"))
frames(90)
-- Hold right + sprint, tap shoot, pass and switch
key("D", true); key("LeftShift", true)
frames(120)
key("Space", true); frames(30); key("Space", false)
key("E", true); key("E", false); key("Q", true); key("Q", false)
frames(60)
key("D", false); key("LeftShift", false)
-- Pause and resume
key("P", true); key("P", false); frames(5)
print("paused panel:", visibleText("Paused"))
button("Resume").Activated:Fire(); frames(5)
print("resumed:", not visibleText("Paused"))
-- Play the rest of the match quickly
local goals, replays = 0, 0
for _ = 1, 60 * 600 do
	frames(1)
	if visibleText("GOAL!") then goals += 1 end
	if visibleText("REPLAY") then replays += 1 end
	if visibleText("Play again") then break end
end
print("full time panel:", visibleText("Play again"), "| frames with GOAL! banner", goals, "| frames with REPLAY", replays)
local title = find(function(d) return d:IsA("TextLabel") and (d.Text == "You win!" or d.Text == "You lose" or d.Text == "Draw") end)
print("result:", title and title.Text)
button("Play again").Activated:Fire(); frames(30)
print("play again starts a new intro:", visibleText("Space or tap to skip"))
button("II").Activated:Fire(); frames(2)
button("Quit to menu").Activated:Fire(); frames(10)
print("back to menu:", visibleText("School Soccer"))
-- Touch controls on a phone
UIS.TouchEnabled = true
button("Kick off").Activated:Fire(); frames(10)
local shoot = find(function(d) return d:IsA("TextLabel") and d.Text == "Shoot" end)
print("touch buttons show on phones:", visibleText("Shoot"))
print("DONE")
