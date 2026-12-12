-- School Soccer: the screen. Draws the match from SoccerSim with Roblox 2D interface objects,
-- and turns your keys, touches or controller into moves. Same look and controls as the browser match.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Sim = require(ReplicatedStorage:WaitForChild("SoccerSim"))

local player = Players.LocalPlayer
local W, H, F, TAU = Sim.W, Sim.H, Sim.F, Sim.TAU
local PR, BR, POST_R = Sim.PR, Sim.BR, Sim.POST_R
local GT, GB, GOAL_W, GOAL_D = Sim.GT, Sim.GB, Sim.GOAL_W, Sim.GOAL_D
local INTRO = Sim.INTRO
local clamp = Sim.clamp

-- ---------- Colours and fonts ----------
local C = {
	stand = Color3.fromHex("#0c1a13"),
	stand2 = Color3.fromHex("#13271c"),
	chalk = Color3.fromHex("#f4f7f2"),
	muted = Color3.fromHex("#9fb8a8"),
	home = Color3.fromHex("#2f7de1"),
	away = Color3.fromHex("#e5484d"),
	led = Color3.fromHex("#ffd84a"),
	white = Color3.new(1, 1, 1),
	black = Color3.new(0, 0, 0),
}
local LINE_T = 0.86 -- the faint "line" colour: chalk at 14%

-- Teko (the scoreboard font) is closest to Oswald on Roblox; Barlow to Gotham
local function fontOf(name: string, weight: Enum.FontWeight): Font
	local ok, f = pcall(function()
		return Font.new(Font.fromEnum((Enum.Font :: any)[name]).Family, weight)
	end)
	return if ok then f else Font.fromEnum(Enum.Font.GothamBold)
end
local DISPLAY = fontOf("Oswald", Enum.FontWeight.Bold)
local DISPLAY_SEMI = fontOf("Oswald", Enum.FontWeight.SemiBold)
local BODY = fontOf("Gotham", Enum.FontWeight.Medium)
local BODY_BOLD = fontOf("Gotham", Enum.FontWeight.Bold)

-- ---------- Building blocks ----------
-- Everything is laid out in pitch units (1100 x 700) and scales with the screen.
-- Pixel sizes (text, outlines) are kept in lists and updated when the screen size changes.
local scaledText: { { any } } = {}
local scaledStroke: { { any } } = {}
local k = 1 -- pixels per pitch unit

local function new(class: string, props: { [string]: any }, parent: Instance?): any
	local o = Instance.new(class)
	for key, v in props do
		(o :: any)[key] = v
	end
	if parent then o.Parent = parent end
	return o
end

local function corner(o: Instance, radius: UDim?)
	new("UICorner", { CornerRadius = radius or UDim.new(0.5, 0) }, o)
end

local function stroke(o: Instance, color: Color3, thickness: number, transparency: number?, contextual: boolean?)
	local s = new("UIStroke", {
		Color = color, Thickness = thickness * k, Transparency = transparency or 0,
		ApplyStrokeMode = if contextual then Enum.ApplyStrokeMode.Contextual else Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
	}, o)
	table.insert(scaledStroke, { s, thickness })
	return s
end

-- A frame placed in pitch units inside a parent that is W x H units (or dw x dh for panels)
local function box(parent: Instance, x: number, y: number, w: number, h: number, color: Color3?, transparency: number?, dw: number?, dh: number?): Frame
	local pw, ph = dw or W, dh or H
	return new("Frame", {
		Position = UDim2.fromScale(x / pw, y / ph), Size = UDim2.fromScale(w / pw, h / ph),
		BackgroundColor3 = color or C.white, BackgroundTransparency = if color then (transparency or 0) else 1,
		BorderSizePixel = 0,
	}, parent)
end

-- A round thing centred on (x, y): circle, or an ellipse when rx ~= ry
local function blob(parent: Instance, x: number, y: number, rx: number, ry: number, color: Color3, transparency: number?, dw: number?, dh: number?): Frame
	local f = box(parent, x, y, rx * 2, ry * 2, color, transparency, dw, dh)
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	corner(f)
	return f
end

local function label(parent: Instance, text: string, size: number, font: Font, color: Color3, props: { [string]: any }?): TextLabel
	local l = new("TextLabel", {
		BackgroundTransparency = 1, Text = text, TextSize = size * k, FontFace = font, TextColor3 = color,
		Size = UDim2.fromScale(1, 1), TextWrapped = false,
	}, parent)
	if props then
		for key, v in props do
			(l :: any)[key] = v
		end
	end
	table.insert(scaledText, { l, size })
	return l
end

local function moveTo(o: GuiObject, x: number, y: number)
	o.Position = UDim2.fromScale(x / W, y / H)
end

-- ---------- Screen ----------
pcall(function() StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false) end)
task.spawn(function()
	-- No character to walk around: turn off Roblox's own movement controls (and phone thumbstick)
	pcall(function()
		local pm = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: any)
		pm:GetControls():Disable()
	end)
end)

local gui = new("ScreenGui", { Name = "SchoolSoccer", IgnoreGuiInset = true, ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, nil)
pcall(function() gui.ScreenInsets = Enum.ScreenInsets.None end)

local backdrop = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.stand, BorderSizePixel = 0 }, gui)
new("UIGradient", {
	Rotation = 90,
	Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromHex("#24563a")), ColorSequenceKeypoint.new(0.55, C.stand), ColorSequenceKeypoint.new(1, C.stand) }),
}, backdrop)

-- The match: the scoreboard on top, the pitch underneath (1100 x 780 units in all)
local root = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.97, 0.95),
	BackgroundTransparency = 1,
}, gui)
new("UIAspectRatioConstraint", { AspectRatio = 1100 / 780 }, root)

local hud = new("Frame", { Size = UDim2.fromScale(1, 70 / 780), BackgroundColor3 = Color3.fromHex("#0e1913"), BorderSizePixel = 0 }, root)
corner(hud, UDim.new(0, 12))
new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromHex("#0a120e"), Color3.fromHex("#121f18")) }, hud)
local hudStroke = new("UIStroke", { Color = C.chalk, Transparency = LINE_T, Thickness = 1 }, hud)

local stage = new("Frame", {
	Position = UDim2.fromScale(0, 80 / 780), Size = UDim2.fromScale(1, 700 / 780),
	BackgroundColor3 = Color3.fromHex("#2b6a35"), BorderSizePixel = 0, ClipsDescendants = true,
}, root)
corner(stage, UDim.new(0, 12))

-- Layers, bottom to top, like the order the browser draws in
local function layer(z: number): Frame
	return new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = z }, stage)
end
local Lpitch, Lintro, Lplayers, Lball, Lgoals, Lui, Ltop, Lpanels = layer(1), layer(2), layer(3), layer(4), layer(5), layer(6), layer(7), layer(8)

-- ---------- The pitch ----------
do
	box(Lpitch, 0, 0, W, H, Color3.fromHex("#2d6f38"))
	local sw = W / 14
	for i = 0, 13 do
		box(Lpitch, i * sw, F.y, sw + 1, F.h, if i % 2 == 1 then Color3.fromHex("#3d9549") else Color3.fromHex("#45a352"))
	end
	-- Apron shading round the pitch
	box(Lpitch, 0, 0, W, F.y, C.black, 0.82)
	box(Lpitch, 0, F.b, W, H - F.b, C.black, 0.82)
	box(Lpitch, 0, F.y, F.x, F.h, C.black, 0.82)
	box(Lpitch, F.r, F.y, W - F.r, F.h, C.black, 0.82)

	local LT = 0.1 -- lines: white at 90%
	local function rectLine(x: number, y: number, w: number, h: number)
		local t = 3
		box(Lpitch, x - t / 2, y - t / 2, w + t, t, C.white, LT)
		box(Lpitch, x - t / 2, y + h - t / 2, w + t, t, C.white, LT)
		box(Lpitch, x - t / 2, y - t / 2, t, h + t, C.white, LT)
		box(Lpitch, x + w - t / 2, y - t / 2, t, h + t, C.white, LT)
	end
	local function ring(parent: Instance, x: number, y: number, r: number, dw: number?, dh: number?)
		local f = blob(parent, x, y, r, r, C.white, 1, dw, dh)
		stroke(f, C.white, 3, LT)
		return f
	end
	rectLine(F.x, F.y, F.w, F.h)
	box(Lpitch, F.cx - 1.5, F.y, 3, F.h, C.white, LT)
	ring(Lpitch, F.cx, F.cy, 85)
	blob(Lpitch, F.cx, F.cy, 4, 4, C.white)
	for _, side in { { F.x, 1 }, { F.r, -1 } } do
		local lx, s = side[1], side[2]
		rectLine(if s == 1 then lx else lx - Sim.BOX_D, F.cy - Sim.BOX_W / 2, Sim.BOX_D, Sim.BOX_W)
		rectLine(if s == 1 then lx else lx - Sim.SIX_D, F.cy - Sim.SIX_W / 2, Sim.SIX_D, Sim.SIX_W)
		blob(Lpitch, lx + s * Sim.SPOT, F.cy, 3.5, 3.5, C.white)
		-- The arc on the edge of the box: a circle round the penalty spot, cut off at the box
		local cw = 60
		local cx0 = if s == 1 then lx + Sim.BOX_D + 1.5 else lx - Sim.BOX_D - 1.5 - cw
		local clip = box(Lpitch, cx0, F.cy - 90, cw, 180)
		clip.ClipsDescendants = true
		ring(clip, lx + s * Sim.SPOT - cx0, 90, 85, cw, 180)
	end
	-- Corner arcs
	local field = box(Lpitch, F.x, F.y, F.w, F.h)
	field.ClipsDescendants = true
	for _, c in { { 0, 0 }, { F.w, 0 }, { F.w, F.h }, { 0, F.h } } do
		ring(field, c[1], c[2], 12, F.w, F.h)
	end
end

-- ---------- Goals (drawn over the players, like nets) ----------
do
	for _, side in { { F.x, 1 }, { F.r, -1 } } do
		local lx, s = side[1], side[2]
		local back = lx - s * GOAL_D
		local x0 = math.min(lx, back)
		box(Lgoals, x0, GT, GOAL_D, GOAL_W, C.white, 0.9)
		local x = x0
		while x <= x0 + GOAL_D do
			box(Lgoals, x - 0.5, GT, 1, GOAL_W, C.white, 0.65)
			x += 8
		end
		local y = GT
		while y <= GB do
			box(Lgoals, x0, y - 0.5, GOAL_D, 1, C.white, 0.65)
			y += 8
		end
		box(Lgoals, x0 - 2, GT - 2, GOAL_D + 2, 4, C.white)
		box(Lgoals, x0 - 2, GB - 2, GOAL_D + 2, 4, C.white)
		box(Lgoals, back - 2, GT - 2, 4, GOAL_W + 4, C.white)
		blob(Lgoals, lx, GT, POST_R, POST_R, C.white)
		blob(Lgoals, lx, GB, POST_R, POST_R, C.white)
	end
end

-- ---------- Players ----------
-- Each player: shadow, a "who's who" ring, and a body turned the way they face (feet, shirt, hair)
local match = Sim.new()

local function makeBody(parent: Instance, shirt: Color3, edge: Color3, hair: Color3)
	local S = 40 -- the body box is 40 x 40 units, turned around its centre
	local shadow = blob(parent, 0, 0, PR, PR * 0.8, C.black, 0.72)
	local holder = box(parent, 0, 0, S, S)
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	local footA = blob(holder, S / 2, S / 2 - 6, 4.5, 3.2, Color3.fromHex("#1b1b1b"), 0, S, S)
	local footB = blob(holder, S / 2, S / 2 + 6, 4.5, 3.2, Color3.fromHex("#1b1b1b"), 0, S, S)
	local body = blob(holder, S / 2, S / 2, 9, PR, shirt, 0, S, S)
	local edgeStroke = stroke(body, edge, 2.5)
	local head = blob(holder, S / 2 + 1, S / 2, 6.5, 6.5, hair, 0, S, S)
	return { shadow = shadow, holder = holder, footA = footA, footB = footB, body = body, edge = edgeStroke, head = head }
end

local sprites = {}
for i, p in match.players do
	local ring = blob(Lplayers, 0, 0, PR + 7, PR + 7, C.white, 1)
	local ringStroke = stroke(ring, C.white, 3)
	local b = makeBody(Lplayers, C.white, C.white, Color3.fromHex(p.hair))
	sprites[i] = { ring = ring, ringStroke = ringStroke, b = b }
end
local ref = makeBody(Lintro, Color3.fromHex("#16181a"), C.black, Color3.fromHex("#3a2a1e"))
local coin = blob(Lintro, 0, 0, 9, 9, Color3.fromHex("#f2c230"))
stroke(coin, Color3.fromHex("#7a5c00"), 2)

local function placeBody(b, x: number, y: number, face: number, step: number)
	moveTo(b.shadow, x + 4, y + 5)
	moveTo(b.holder, x, y)
	b.holder.Rotation = math.deg(face)
	b.footA.Position = UDim2.fromScale((20 + step) / 40, 14 / 40)
	b.footB.Position = UDim2.fromScale((20 - step) / 40, 26 / 40)
	local show = y < H + PR + 10 -- still in the tunnel under the pitch: hidden
	b.shadow.Visible = show
	b.holder.Visible = show
end

-- Your player: a marker arrow, the shot power bar and the stamina bar
local marker = label(Lui, "▼", 18, BODY_BOLD, Color3.fromHex("#ffe066"), { Size = UDim2.fromScale(20 / W, 16 / H), AnchorPoint = Vector2.new(0.5, 0.5) })
local chargeBack = box(Lui, 0, 0, 42, 8, C.black, 0.45)
local chargeFill = box(chargeBack, 1, 1, 40, 6, Color3.fromHex("#7ee081"), 0, 42, 8)
local stamBack = box(Lui, 0, 0, 32, 5, C.black, 0.5)
local stamFill = box(stamBack, 1, 1, 30, 3, Color3.fromHex("#9be7ff"), 0, 32, 5)

-- ---------- Ball ----------
local trailDots = {}
for i = 1, 10 do
	trailDots[i] = blob(Lball, 0, 0, BR, BR, C.white, 1)
end
local ballShadow = blob(Lball, 0, 0, BR, BR * 0.8, C.black, 0.7)
local ballFace = blob(Lball, 0, 0, BR, BR, C.white)
stroke(ballFace, Color3.fromHex("#2a2a2a"), 1.2)
local ballSpin = box(ballFace, 0, 0, 2 * BR, 2 * BR, nil, nil, 2 * BR, 2 * BR)
for i = 0, 2 do
	local a = i * TAU / 3
	blob(ballSpin, BR + math.cos(a) * 4.2, BR + math.sin(a) * 4.2, 2.1, 2.1, Color3.fromHex("#222222"), 0, 2 * BR, 2 * BR)
end

-- ---------- Intro pieces ----------
local tunnel = box(Lintro, F.cx - 52, F.b + 10, 104, H - F.b - 10, Color3.fromHex("#0b0f0d"))
local tunnelL = box(Lintro, F.cx - 58, F.b + 6, 6, H - F.b - 6, Color3.fromHex("#26302b"))
local tunnelR = box(Lintro, F.cx + 52, F.b + 6, 6, H - F.b - 6, Color3.fromHex("#26302b"))
local flashes = {}
for i = 1, 40 do
	flashes[i] = { o = blob(Lintro, 0, 0, 7, 7, C.white, 1), life = 0 }
end

local barTop = box(Ltop, 0, 0, W, 30, C.black)
local barBottom = box(Ltop, 0, H - 30, W, 30, C.black)

-- Title card while the teams line up
local titleCard = box(Ltop, 0, F.y + 60, W, 170)
new("UIScale", { Name = "Scale" }, titleCard)
local titleText = label(titleCard, "SCHOOL SOCCER", 96, DISPLAY, C.led, { Size = UDim2.fromScale(1, 110 / 170) })
stroke(titleText, C.black, 7, 0.45, true)
local vsRow = box(titleCard, 0, 110, W, 60, nil, nil, W, 170)
local homeName = label(vsRow, "", 40, DISPLAY_SEMI, C.home, { Size = UDim2.fromScale(0.5 - 34 / W, 1), TextXAlignment = Enum.TextXAlignment.Right })
local vsText = label(vsRow, "VS", 40, DISPLAY_SEMI, C.white, { Size = UDim2.fromScale(68 / W, 1), Position = UDim2.fromScale(0.5 - 34 / W, 0) })
local awayName = label(vsRow, "", 40, DISPLAY_SEMI, C.away, { Size = UDim2.fromScale(0.5 - 34 / W, 1), Position = UDim2.fromScale(0.5 + 34 / W, 0), TextXAlignment = Enum.TextXAlignment.Left })
for _, l in { homeName, vsText, awayName } do stroke(l, C.black, 4, 0.45, true) end

-- Captions in the bottom-left corner
local caption = box(Ltop, F.x + 14, F.b - 62, 400, 40, Color3.fromHex("#08100c"), 0.15)
caption.AutomaticSize = Enum.AutomaticSize.X
box(caption, 0, 0, 5, 40, C.led, 0, 400, 40).Size = UDim2.new(0, 5 * 1, 1, 0)
local captionText = label(caption, "", 22, BODY_BOLD, C.white, {
	Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, TextXAlignment = Enum.TextXAlignment.Left,
})
local captionPad = new("UIPadding", {}, caption)

local skipHint = label(Ltop, "Space or tap to skip", 15, BODY_BOLD, C.white, {
	TextTransparency = 0.25, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0.5),
	Size = UDim2.fromScale(300 / W, 20 / H), Position = UDim2.fromScale((W - 16) / W, (H - 16) / H),
})

-- ---------- Banners (GOAL!, Kick off) ----------
local bannerBox = box(Ltop, 0, F.cy - 70, W, 200)
local bannerScale = new("UIScale", {}, bannerBox)
local bannerText = label(bannerBox, "", 120, DISPLAY, C.white, { Size = UDim2.fromScale(1, 140 / 200) })
stroke(bannerText, C.black, 7, 0.45, true)
local bannerSub = label(bannerBox, "", 34, DISPLAY_SEMI, C.white, { Size = UDim2.fromScale(1, 50 / 200), Position = UDim2.fromScale(0, 115 / 200) })
stroke(bannerSub, C.black, 4, 0.45, true)

-- ---------- Replay overlay ----------
local replayTop = box(Ltop, 0, 0, W, 34, C.black, 0.4)
local replayBottom = box(Ltop, 0, H - 34, W, 34, C.black, 0.4)
local replayDot = blob(replayTop, 24, 17, 7, 7, C.away, 0, W, 34)
local replayRow = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromScale(40 / W, 0), Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X }, replayTop)
new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 0) }, replayRow)
local replayWord = label(replayRow, "REPLAY", 30, DISPLAY, C.white, { Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 1 })
local replayScore = label(replayRow, "", 24, DISPLAY_SEMI, C.white, { Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 2, TextTransparency = 0.15 })
local replayGap = new("UIPadding", {}, replayScore)
local replaySkip = label(replayBottom, "Space or tap to skip", 15, BODY_BOLD, C.white, { TextTransparency = 0.25, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromScale((W - 16) / W, 1) })
local replayFlash = box(Ltop, 0, 0, W, H, C.white, 1)

-- ---------- Scoreboard ----------
local function hudLabel(text: string, size: number, font: Font, color: Color3, x: number, w: number, align: Enum.TextXAlignment, y: number?, h: number?)
	local l = label(hud, text, size, font, color, {
		Position = UDim2.fromScale(x / W, (y or 0) / 70), Size = UDim2.fromScale(w / W, (h or 70) / 70), TextXAlignment = align,
	})
	return l
end
local hudHome = hudLabel("My Club", 26, DISPLAY_SEMI, C.chalk, 48, 380, Enum.TextXAlignment.Left)
local hudAway = hudLabel("Computer", 26, DISPLAY_SEMI, C.chalk, W - 48 - 380, 380, Enum.TextXAlignment.Right)
local kitHome = blob(hud, 28, 35, 8, 8, C.home, 0, W, 70)
stroke(kitHome, C.white, 2, 0.15)
local kitAway = blob(hud, W - 28, 35, 8, 8, C.away, 0, W, 70)
stroke(kitAway, C.white, 2, 0.15)
local hudScore = hudLabel("0 : 0", 44, DISPLAY, C.led, W / 2 - 150, 300, Enum.TextXAlignment.Center, 2, 44)
local hudClock = hudLabel("3:00", 20, DISPLAY_SEMI, C.muted, W / 2 - 150, 300, Enum.TextXAlignment.Center, 44, 22)
local pauseBtn = new("TextButton", {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale((W / 2 + 190) / W, 0.5), Size = UDim2.fromScale(44 / W, 44 / 70),
	BackgroundColor3 = C.stand2, Text = "II", FontFace = BODY_BOLD, TextColor3 = C.chalk, TextSize = 16, AutoButtonColor = true,
}, hud)
corner(pauseBtn, UDim.new(0, 10))
new("UIStroke", { Color = C.chalk, Transparency = LINE_T, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, pauseBtn)
table.insert(scaledText, { pauseBtn, 16 })

-- ---------- Panels (menu, pause, full time) ----------
local overlay = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.black, BackgroundTransparency = 0.55, BorderSizePixel = 0 }, Lpanels)

local function panel(dh: number): Frame
	local p = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(440 / W, dh / H),
		BackgroundColor3 = Color3.fromHex("#0c1a13"), BackgroundTransparency = 0.08, BorderSizePixel = 0, Visible = false,
	}, overlay)
	corner(p, UDim.new(0, 14))
	new("UIStroke", { Color = C.chalk, Transparency = LINE_T }, p)
	return p
end

local function button(parent: Frame, text: string, x: number, y: number, w: number, h: number, dh: number, primary: boolean?): TextButton
	local b = new("TextButton", {
		Position = UDim2.fromScale(x / 440, y / dh), Size = UDim2.fromScale(w / 440, h / dh),
		BackgroundColor3 = if primary then C.led else C.stand2, Text = text,
		FontFace = if primary then DISPLAY else BODY_BOLD, TextColor3 = if primary then Color3.fromHex("#1a1600") else C.chalk,
		TextSize = (if primary then 26 else 16) * k, AutoButtonColor = true,
	}, parent)
	corner(b, UDim.new(0, 10))
	if not primary then new("UIStroke", { Color = C.chalk, Transparency = LINE_T, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b) end
	table.insert(scaledText, { b, if primary then 26 else 16 })
	return b
end

local function heading(parent: Frame, text: string, size: number, y: number, h: number, dh: number, color: Color3?): TextLabel
	return label(parent, text, size, DISPLAY, color or C.chalk, { Position = UDim2.fromScale(0, y / dh), Size = UDim2.fromScale(1, h / dh) })
end

-- Main menu
local MENU_H = 470
local menuPanel = panel(MENU_H)
heading(menuPanel, "School Soccer", 52, 22, 60, MENU_H)
local diffButtons = {}
for i, d in { "easy", "normal", "hard" } do
	local b = button(menuPanel, d:sub(1, 1):upper() .. d:sub(2), 28 + (i - 1) * 133, 98, 125, 44, MENU_H)
	b.Name = d
	diffButtons[d] = b
end
local startBtn = button(menuPanel, "Kick off", 28, 158, 384, 52, MENU_H, true)
local controls = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromScale(28 / 440, 236 / MENU_H), Size = UDim2.fromScale(384 / 440, 210 / MENU_H) }, menuPanel)
box(menuPanel, 28, 226, 384, 1, C.chalk, LINE_T, 440, MENU_H)
local CONTROLS = {
	{ "WASD / Arrows", "Move" }, { "Shift", "Sprint" }, { "Space", "Hold to charge, release to shoot" },
	{ "E", "Pass" }, { "Q", "Switch player" }, { "P", "Pause" },
}
for i, c in CONTROLS do
	local row = box(controls, 0, (i - 1) * 34, 384, 30, nil, nil, 384, 210)
	local chip = label(row, c[1], 13, BODY_BOLD, C.chalk, { Size = UDim2.fromScale(120 / 384, 1), BackgroundTransparency = 0, BackgroundColor3 = C.stand2 })
	corner(chip, UDim.new(0, 6))
	new("UIStroke", { Color = C.chalk, Transparency = LINE_T, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, chip)
	label(row, c[2], 14, BODY, C.muted, { Position = UDim2.fromScale(134 / 384, 0), Size = UDim2.fromScale(250 / 384, 1), TextXAlignment = Enum.TextXAlignment.Left })
end

-- Paused
local PAUSE_H = 230
local pausePanel = panel(PAUSE_H)
heading(pausePanel, "Paused", 46, 22, 56, PAUSE_H)
local resumeBtn = button(pausePanel, "Resume", 28, 92, 384, 52, PAUSE_H, true)
local quitBtn = button(pausePanel, "Quit to menu", 28, 156, 384, 44, PAUSE_H)

-- Full time
local OVER_H = 290
local overPanel = panel(OVER_H)
local resultTitle = heading(overPanel, "Full time", 46, 22, 56, OVER_H)
local resultScore = heading(overPanel, "0 : 0", 40, 80, 46, OVER_H, C.led)
local againBtn = button(overPanel, "Play again", 28, 150, 384, 52, OVER_H, true)
local menuBtn = button(overPanel, "Menu", 28, 214, 384, 44, OVER_H)

-- ---------- Touch controls ----------
local touchUI = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 9, Visible = false }, stage)
local stick = blob(touchUI, 120, H - 120, 80, 80, C.white, 0.88)
stroke(stick, C.white, 2, 0.6)
local knob = blob(stick, 80, 80, 30, 30, C.white, 0.55, 160, 160)
local function touchButton(text: string, x: number, y: number, r: number): Frame
	local b = blob(touchUI, x, y, r, r, Color3.fromHex("#0c1a13"), 0.35)
	stroke(b, C.white, 2, 0.5)
	label(b, text, 16, BODY_BOLD, C.chalk)
	return b
end
local tShoot = touchButton("Shoot", W - 90, H - 120, 52)
local tPass = touchButton("Pass", W - 200, H - 70, 40)
local tSwitch = touchButton("Switch", W - 200, H - 170, 36)
local tSprint = touchButton("Sprint", W - 90, H - 240, 36)

-- ---------- Screen size ----------
local function rescale()
	k = stage.AbsoluteSize.X / W
	if k <= 0 then return end
	for _, e in scaledText do
		(e[1] :: any).TextSize = math.max(1, e[2] * k)
	end
	for _, e in scaledStroke do
		(e[1] :: any).Thickness = math.max(0.5, e[2] * k)
	end
	captionPad.PaddingLeft = UDim.new(0, 20 * k)
	captionPad.PaddingRight = UDim.new(0, 20 * k)
	replayGap.PaddingLeft = UDim.new(0, 18 * k)
end
stage:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)

-- ---------- Input ----------
local keys: { [string]: boolean } = {}
local charging, charge = false, 0
local localEv = { shoot = false, shootCharge = 0, pass = false, switch = false }
local touchVec = Vector2.zero
local padVec = Vector2.zero
local difficulty = "normal"

local function isDemo(): boolean
	return match.mode == "demo"
end

local showPanel -- set below
local togglePause

local function requestSkip()
	match:requestSkip()
end

local function press(code: string)
	if keys[code] then return end
	keys[code] = true
	if not isDemo() and (code == "Space" or code == "Return") and (match.state == "intro" or match:replaying()) then
		requestSkip()
		return
	end
	if code == "Space" then
		charging = true; charge = 0
	elseif code == "E" or code == "X" then
		localEv.pass = true
	elseif code == "Q" or code == "C" then
		localEv.switch = true
	elseif code == "P" then
		togglePause()
	elseif code == "Return" and isDemo() and menuPanel.Visible then
		showPanel(nil)
		match:startMatch(difficulty)
	end
end

local function release(code: string)
	keys[code] = false
	if match.state == "intro" then charging = false; charge = 0 end
	if code == "Space" and charging then
		charging = false
		localEv.shoot = true
		localEv.shootCharge = charge
		charge = 0
	end
end

local function localAxes()
	local function on(...)
		for _, c in { ... } do
			if keys[c] then return 1 end
		end
		return 0
	end
	local x = on("Right", "D") - on("Left", "A") + touchVec.X + padVec.X
	local y = on("Down", "S") - on("Up", "W") + touchVec.Y + padVec.Y
	local m = math.sqrt(x * x + y * y)
	if m > 1 then x /= m; y /= m end
	return x, y, (keys.LeftShift or keys.RightShift or keys.Sprint) == true
end

-- Keyboard and controller buttons, mapped to the browser game's keys
local PAD = {
	ButtonA = "Space", ButtonR2 = "Space", ButtonX = "E", ButtonY = "Q", ButtonR1 = "Sprint", ButtonL1 = "Sprint",
	ButtonB = "E", ButtonStart = "P",
}
UserInputService.InputBegan:Connect(function(input, processed)
	if UserInputService:GetFocusedTextBox() then return end
	if input.UserInputType == Enum.UserInputType.Keyboard then
		if processed and input.KeyCode ~= Enum.KeyCode.Space then return end
		press(input.KeyCode.Name)
	elseif input.KeyCode and PAD[input.KeyCode.Name] then
		press(PAD[input.KeyCode.Name])
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Keyboard then
		release(input.KeyCode.Name)
	elseif input.KeyCode and PAD[input.KeyCode.Name] then
		release(PAD[input.KeyCode.Name])
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.Thumbstick1 then
		local v = Vector2.new(input.Position.X, -input.Position.Y)
		padVec = if v.Magnitude < 0.2 then Vector2.zero else v
	end
end)
UserInputService.WindowFocusReleased:Connect(function()
	for key in keys do keys[key] = false end
	charging = false
	if match.mode == "single" and not match.paused and match.state ~= "over" then togglePause() end
end)

-- Tap or click the pitch to skip the intro or a replay
stage.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		if not isDemo() and (match.state == "intro" or match:replaying()) then requestSkip() end
	end
end)

-- Phone joystick and buttons
local stickInput: InputObject? = nil
local function moveStick(pos: Vector3)
	local c = stick.AbsolutePosition + stick.AbsoluteSize / 2
	local d = Vector2.new(pos.X, pos.Y) - c
	local max = stick.AbsoluteSize.X / 2
	if d.Magnitude > max then d = d.Unit * max end
	knob.Position = UDim2.fromScale(0.5 + d.X / (2 * max), 0.5 + d.Y / (2 * max))
	touchVec = d / max
	if touchVec.Magnitude < 0.15 then touchVec = Vector2.zero end
end
stick.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch then
		stickInput = input
		moveStick(input.Position)
	end
end)
UserInputService.TouchMoved:Connect(function(input)
	if input == stickInput then moveStick(input.Position) end
end)
UserInputService.TouchEnded:Connect(function(input)
	if input == stickInput then
		stickInput = nil
		touchVec = Vector2.zero
		knob.Position = UDim2.fromScale(0.5, 0.5)
	end
end)
local function bindHold(b: Frame, code: string)
	b.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then press(code) end
	end)
	b.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then release(code) end
	end)
end
bindHold(tShoot, "Space")
bindHold(tPass, "E")
bindHold(tSwitch, "Q")
bindHold(tSprint, "Sprint")

-- ---------- Menus ----------
function showPanel(name: string?)
	menuPanel.Visible = name == "menu"
	pausePanel.Visible = name == "pause"
	overPanel.Visible = name == "over"
	overlay.Visible = name ~= nil
end

function togglePause()
	if match.mode ~= "single" or match.state == "over" then return end
	match.paused = not match.paused
	for key in keys do keys[key] = false end
	charging = false
	showPanel(if match.paused then "pause" else nil)
end

local function setDifficulty(d: string)
	difficulty = d
	for name, b in diffButtons do
		b.BackgroundColor3 = if name == d then C.home else C.stand2
	end
end
for name, b in diffButtons do
	b.Activated:Connect(function() setDifficulty(name) end)
end
setDifficulty("normal")

local function teamName(team: string): string
	if match.mode == "single" then return if team == "home" then "My Club" else "Computer" end
	return if team == "home" then "Home" else "Away"
end

local function startMatch()
	showPanel(nil)
	charging = false; charge = 0
	match:startMatch(difficulty)
	homeName.Text = teamName("home"):upper()
	awayName.Text = teamName("away"):upper()
end

local function enterMenu()
	match:enterDemo()
	charging = false
	showPanel("menu")
end

startBtn.Activated:Connect(startMatch)
againBtn.Activated:Connect(startMatch)
resumeBtn.Activated:Connect(togglePause)
quitBtn.Activated:Connect(enterMenu)
menuBtn.Activated:Connect(enterMenu)
pauseBtn.Activated:Connect(togglePause)

local function showResult()
	local mine, theirs = match.score.home, match.score.away
	resultTitle.Text = if mine > theirs then "You win!" elseif mine < theirs then "You lose" else "Draw"
	resultScore.Text = `{match.score.home} : {match.score.away}`
	showPanel("over")
end

-- ---------- Drawing each frame ----------
local function captionAt(text: string, t0: number, t1: number, t: number): boolean
	if t < t0 or t > t1 then return false end
	local a = clamp(math.min(t - t0, t1 - t) / 0.3, 0, 1)
	captionText.Text = text
	caption.BackgroundTransparency = 1 - 0.85 * a
	captionText.TextTransparency = 1 - a
	for _, ch in caption:GetChildren() do
		if ch:IsA("Frame") then ch.BackgroundTransparency = 1 - a end
	end
	return true
end

local function render(now: number)
	local demo = isDemo()
	local state = match.state
	local intro = state == "intro" and not demo
	local replaying = match:replaying()
	local frame = if replaying then match:replayFrame() else nil
	local mine = match:me()
	local me = if mine and not demo then mine.p else nil

	-- Players
	for i, p in match.players do
		local x, y, face, anim = p.x, p.y, p.face, p.anim
		if frame then
			local f = frame.p[i]
			x, y, face, anim = f[1], f[2], f[3], f[4]
		end
		local s = sprites[i]
		local T = Sim.TEAMS[p.team]
		local gk = p.role == "gk"
		s.b.body.BackgroundColor3 = if gk then T.gk else T.color
		s.b.edge.Color = if gk then T.gkDark else T.dark
		s.b.head.BackgroundColor3 = Color3.fromHex(p.hair)
		placeBody(s.b, x, y, face, math.sin(anim) * 7)
		-- Yellow ring: you
		local isMe = p == me
		s.ring.Visible = isMe and y < H
		if isMe then
			local pulse = 1 + math.sin(now * 1000 / 160) * 0.08
			local r = (PR + 7) * pulse
			s.ring.Size = UDim2.fromScale(2 * r / W, 2 * r / H)
			moveTo(s.ring, x, y)
			s.ringStroke.Color = Color3.fromHex("#ffe066")
		end
	end

	-- Ball and its streak
	local bx, by, spin = match.ball.x, match.ball.y, match.ball.spin
	local trail = match.trail
	if frame then
		bx, by, spin = frame.b[1], frame.b[2], frame.b[3]
		trail = frame.trail
	end
	for i = 1, 10 do
		local d = trailDots[i]
		local tp = trail[i]
		if tp then
			local f = i / #trail
			d.Visible = true
			moveTo(d, tp.x, tp.y)
			d.Size = UDim2.fromScale(2 * BR * f / W, 2 * BR * f / H)
			d.BackgroundTransparency = 1 - f * 0.25
		else
			d.Visible = false
		end
	end
	moveTo(ballShadow, bx + 3, by + 4)
	moveTo(ballFace, bx, by)
	ballSpin.Rotation = math.deg(spin * 0.6)

	-- Your player's marker and bars
	local showUI = me ~= nil and not intro and not replaying
	marker.Visible = showUI
	chargeBack.Visible = showUI and charging
	stamBack.Visible = showUI and me.stamina < 0.999
	if showUI then
		moveTo(marker, me.x, me.y - PR - 13)
		moveTo(chargeBack, me.x - 21, me.y - PR - 31)
		chargeFill.Size = UDim2.fromScale(40 * charge / 42, 6 / 8)
		chargeFill.BackgroundColor3 = if charge < 0.5 then Color3.fromHex("#7ee081") elseif charge < 0.85 then C.led else Color3.fromHex("#ff6b4a")
		moveTo(stamBack, me.x - 16, me.y + PR + 8)
		stamFill.Size = UDim2.fromScale(30 * me.stamina / 32, 3 / 5)
		stamFill.BackgroundColor3 = if me.stamina > 0.25 then Color3.fromHex("#9be7ff") else Color3.fromHex("#ff8a7a")
	end

	-- Intro: tunnel, camera flashes, referee and coin, cinema bars, title card and captions
	Lintro.Visible = intro
	barTop.Visible = intro
	barBottom.Visible = intro
	titleCard.Visible = false
	caption.Visible = false
	skipHint.Visible = intro
	if intro then
		local t = match:introT()
		local rx, ry, walking = Sim.refPos(t)
		local face = if t > INTRO.run then math.atan2(F.b - 24 - F.cy - 40, 170)
			elseif t > INTRO.lineup and t < INTRO.toss then math.pi / 2 else -math.pi / 2
		placeBody(ref, rx, ry, face, if walking then math.sin(t * 11) * 7 else 0)
		coin.Visible = t > INTRO.flip and t < INTRO.run + 1
		if coin.Visible then
			local kk = clamp((t - INTRO.flip) / (INTRO.result - INTRO.flip), 0, 1)
			local lift = math.sin(kk * math.pi) * 70
			local squash = if kk < 1 then math.abs(math.cos(kk * 28)) else 1
			moveTo(coin, rx + 22, ry - 18 - lift)
			coin.Size = UDim2.fromScale(18 / W, math.max(3, 18 * squash) / H)
			coin.BackgroundColor3 = if kk >= 1 then Sim.TEAMS[match.kickoffTeam].color else Color3.fromHex("#f2c230")
		end
		-- Camera flashes in the crowd, busiest while the teams line up
		local busy = if t > INTRO.lineup - 1 and t < INTRO.toss + 0.5 then 0.45 else 0.12
		if math.random() < busy then
			for _, f in flashes do
				if f.life <= 0 then
					local top = math.random() < 0.5
					f.life = 1
					f.x = 20 + math.random() * (W - 40)
					f.y = if top then 4 + math.random() * (F.y - 10) else F.b + 6 + math.random() * (H - F.b - 10)
					break
				end
			end
		end
		for _, f in flashes do
			if f.life > 0 then
				f.o.Visible = true
				moveTo(f.o, f.x, f.y)
				local r = 2 + f.life * 5
				f.o.Size = UDim2.fromScale(2 * r / W, 2 * r / H)
				f.o.BackgroundTransparency = 1 - f.life
				f.life -= 0.12
			else
				f.o.Visible = false
			end
		end
		local bar = 30 * clamp(math.min(t / 0.5, (INTRO["end"] - t) / 0.5), 0, 1)
		barTop.Size = UDim2.fromScale(1, bar / H)
		barBottom.Size = UDim2.fromScale(1, bar / H)
		barBottom.Position = UDim2.fromScale(0, (H - bar) / H)
		if t > INTRO.lineup and t < INTRO.toss + 0.4 then
			local kk = t - INTRO.lineup
			local a = clamp(math.min(kk / 0.4, (INTRO.toss + 0.4 - t) / 0.4), 0, 1)
			titleCard.Visible = true
			titleCard.Scale.Scale = 1 + math.max(0, 0.3 - kk) * 1.2
			for _, l in { titleText, homeName, vsText, awayName } do
				l.TextTransparency = 1 - a
				local st = l:FindFirstChildOfClass("UIStroke")
				if st then st.Transparency = 1 - 0.55 * a end
			end
		end
		local kickName = `{Sim.TEAMS[match.kickoffTeam].label} kicks off · take your positions`
		caption.Visible = captionAt("The teams walk out of the tunnel…", 0.4, INTRO.lineup - 0.2, t)
			or captionAt("The referee tosses the coin…", INTRO.toss, INTRO.result, t)
			or captionAt(kickName, INTRO.result, INTRO["end"] - 0.4, t)
	end

	-- Banners and the replay overlay
	replayTop.Visible = replaying
	replayBottom.Visible = replaying
	replayFlash.Visible = false
	bannerBox.Visible = false
	if replaying then
		local t = Sim.REPLAY_TIME - match.stateTimer
		replayDot.Visible = math.floor(now * 2) % 2 == 0
		replayScore.Text = string.upper(`{teamName("home")} {match.score.home}-{match.score.away} {teamName("away")}`)
		if t < 0.25 then
			replayFlash.Visible = true
			replayFlash.BackgroundTransparency = 1 - (1 - t / 0.25) * 0.7
		end
	elseif state == "goal" and not demo and match.goalTeam then
		local t = match:goalLength() - match.stateTimer
		bannerBox.Visible = true
		bannerScale.Scale = 1 + math.max(0, 0.3 - t) * 1.5
		bannerText.Text = "GOAL!"
		bannerText.TextColor3 = Sim.TEAMS[match.goalTeam].color
		bannerText.TextTransparency = 0
		bannerSub.Text = `{Sim.TEAMS[match.goalTeam].label} scores`
		bannerSub.TextTransparency = 0
	elseif state == "kickoff" and not demo then
		bannerBox.Visible = true
		bannerScale.Scale = 1
		bannerText.Text = ""
		bannerSub.Text = "Kick off"
		bannerSub.TextTransparency = 1 - clamp(match.stateTimer, 0, 1)
	end

	-- Scoreboard: only in a real match
	hud.Visible = not demo
	hudStroke.Enabled = not demo
	pauseBtn.Visible = match.mode == "single" and state ~= "over"
	hudHome.Text = teamName("home")
	hudAway.Text = teamName("away")
	hudScore.Text = `{match.score.home} : {match.score.away}`
	local secs = math.ceil(match.timeLeft)
	hudClock.Text = string.format("%d:%02d", secs // 60, secs % 60)
	hudClock.TextColor3 = if not demo and secs <= 10 then C.away else C.muted

	touchUI.Visible = UserInputService.TouchEnabled and not demo and state ~= "over" and not match.paused
end

-- ---------- Loop: fixed 60 steps a second, drawn every frame ----------
local acc = 0
RunService.RenderStepped:Connect(function(dt)
	acc += math.min(0.25, math.max(0, dt))
	local n = 0
	while acc >= 1 / 60 and n < 20 do
		n += 1
		if not match.paused and match.state ~= "over" and charging then charge = math.min(1, charge + 1 / 45) end
		local x, y, sprint = localAxes()
		local input = {
			x = x, y = y, sprint = sprint,
			shoot = localEv.shoot, shootCharge = localEv.shootCharge, pass = localEv.pass, switch = localEv.switch,
		}
		match:step(input)
		match:film()
		localEv.shoot, localEv.pass, localEv.switch = false, false, false
		for _, e in match.events do
			if e == "goal" or e == "kickoff" then
				charging = false; charge = 0
			elseif e == "over" then
				charging = false
				showResult()
			end
		end
		table.clear(match.events)
		acc -= 1 / 60
	end
	if acc > 1 / 60 then acc = 0 end
	render(os.clock())
end)

gui.Parent = player:WaitForChild("PlayerGui")
rescale()
enterMenu()
