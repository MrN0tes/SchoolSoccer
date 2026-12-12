-- School Soccer: the screen. Draws the match from SoccerSim with Roblox 2D interface objects, turns your
-- keys, touches or controller into moves, and runs the menus: My Club, the Market and online play.
-- Same look and controls as the browser game.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Sim = require(ReplicatedStorage:WaitForChild("SoccerSim"))
local Ui = require(script:WaitForChild("Ui"))
local Club = require(script:WaitForChild("ClubClient"))
local ClubScreen = require(script:WaitForChild("ClubScreen"))
local MarketScreen = require(script:WaitForChild("MarketScreen"))
local PackScene = require(script:WaitForChild("PackScene"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Room = Remotes:WaitForChild("Room")
local RoomInput = Remotes:WaitForChild("RoomInput")
local RoomSnap = Remotes:WaitForChild("RoomSnap")
local Core = Club.Core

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
local DISPLAY = Ui.TEKO
local DISPLAY_SEMI = Ui.TEKO_SEMI
local DISPLAY_MED = Ui.TEKO_MED
local BODY = Ui.BARLOW
local BODY_BOLD = Ui.BARLOW_SEMI

-- ---------- Building blocks ----------
-- The match is drawn in pitch units (1100 x 700) and scales with the screen.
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

-- A frame placed in pitch units inside a parent that is W x H units (or dw x dh)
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

-- body background: radial-gradient(ellipse at 50% -10%, #24563a, transparent 60%) over the stand green
local backdrop = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.stand, BorderSizePixel = 0 }, gui)
do
	local steps = 10
	for i = steps, 1, -1 do
		local kk = i / steps
		local e = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, -0.1), Size = UDim2.fromScale(1.3 * kk, 1.25 * kk),
			BackgroundColor3 = Color3.fromHex("#24563a"):Lerp(C.stand, kk), BorderSizePixel = 0,
		}, backdrop)
		corner(e)
	end
end

-- The match: the scoreboard on top, the pitch underneath (1100 x 780 units in all)
local root = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.97, 0.95),
	BackgroundTransparency = 1,
}, gui)
new("UIAspectRatioConstraint", { AspectRatio = 1100 / 780 }, root)

local hud = new("Frame", { Size = UDim2.fromScale(1, 70 / 780), BackgroundColor3 = C.white, BorderSizePixel = 0 }, root) -- the gradient gives the colour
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
local Lpitch, Lintro, Lplayers, Lball, Lgoals, Lui, Ltop = layer(1), layer(2), layer(3), layer(4), layer(5), layer(6), layer(7)

-- Menus and screens are built in the browser's pixel sizes: stageRoot is the pitch (1100 x 700),
-- screenRoot the whole screen. Their UIScale keeps everything in proportion with the pitch.
local stageRoot = new("Frame", { Name = "Screens", Size = UDim2.fromOffset(W, H), BackgroundTransparency = 1, ZIndex = 8 }, stage)
local stageScale = new("UIScale", {}, stageRoot)
local screenRoot = new("Frame", { Name = "Menus", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, ZIndex = 10 }, gui)
local screenScale = new("UIScale", {}, screenRoot)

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

-- ---------- Pitch toast (online messages, like "Player left") ----------
local pitchToast = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(F.cx, F.y + 14), Size = UDim2.fromOffset(0, 40),
	AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Color3.fromHex("#08100c"), BackgroundTransparency = 0.18,
	BorderSizePixel = 0, Visible = false, ZIndex = 2,
}, stageRoot)
Ui.corner(pitchToast, 10)
Ui.pad(pitchToast, 0, 18)
local pitchToastText = Ui.text(pitchToast, "", Ui.BARLOW_SEMI, 22, C.white, { Size = UDim2.fromOffset(0, 40), AutomaticSize = Enum.AutomaticSize.X })
local pitchToastUntil = 0
local function showToast(text: string)
	pitchToastText.Text = text
	pitchToastUntil = os.clock() + 3.5
end

-- ---------- Panels ----------
local PANEL_W = 440
local IN_W = PANEL_W - 56

-- The dim layer behind panels on the pitch, and over the whole screen for the main menu
local stageOverlay = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromHex("#060e0a"), BackgroundTransparency = 0.45, BorderSizePixel = 0, Visible = false, ZIndex = 3 }, stageRoot)
local menuOverlay = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromHex("#060e0a"), BackgroundTransparency = 0.45, BorderSizePixel = 0, Visible = false }, screenRoot)
-- Clicks on the dim layer don't reach the pitch
new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, stageOverlay)
new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, menuOverlay)

local function vpanel(parent: Instance, name: string): Frame
	local p = new("Frame", {
		Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(PANEL_W, 100),
		BackgroundColor3 = C.stand, BackgroundTransparency = 0.08, BorderSizePixel = 0, Visible = false,
	}, parent)
	Ui.corner(p, 14)
	Ui.border(p)
	return p
end

local function heading(p: Frame, text: string, size: number): TextLabel
	return Ui.text(p, text, Ui.TEKO, size, C.chalk, { Size = UDim2.fromOffset(IN_W, size + 2), TextXAlignment = Enum.TextXAlignment.Center })
end

local function place(o: GuiObject, y: number, h: number?)
	o.Position = UDim2.fromOffset(28, y)
	if h then o.Size = UDim2.fromOffset(IN_W, h) end
end

local function line(p: Frame): Frame
	return Ui.frame(p, 28, 0, IN_W, 1, C.chalk, LINE_T)
end

-- A dashed yellow box with a game code (style.css .hostbox)
local function codeBox(p: Frame, title: string, withCancel: boolean)
	local hb = new("Frame", { Size = UDim2.fromOffset(IN_W, 56), BackgroundColor3 = Ui.C.input, BorderSizePixel = 0 }, p)
	Ui.corner(hb, 10)
	Ui.dashed(hb, IN_W, 56, C.led, 10)
	local bw = 64
	local right = 10
	local cancel = nil
	if withCancel then
		cancel = Ui.button(hb, "Cancel", "default", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -right, 0.5, 0), Size = UDim2.fromOffset(74, 40), TextSize = 14 })
		right += 74 + 8
	end
	local copy = Ui.button(hb, "Copy", "default", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -right, 0.5, 0), Size = UDim2.fromOffset(bw, 40), TextSize = 14 })
	right += bw + 8
	Ui.text(hb, title, Ui.BARLOW, 14, C.muted, { Position = UDim2.fromOffset(10, 0), Size = UDim2.fromOffset(80, 56) })
	-- The code can be selected and copied (Roblox can't put text on your clipboard itself)
	local code = new("TextBox", {
		Position = UDim2.fromOffset(90, 0), Size = UDim2.new(1, -90 - right, 1, 0), BackgroundTransparency = 1, Text = "-----",
		FontFace = Ui.TEKO, TextSize = 34, TextColor3 = C.led, TextEditable = false, ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, hb)
	Ui.onClick(copy, function()
		code:CaptureFocus()
		pcall(function()
			code.SelectionStart = 1
			code.CursorPosition = #code.Text + 1
		end)
		copy.Text = "Ctrl+C"
		task.delay(1.6, function() copy.Text = "Copy" end)
	end)
	return hb, code, cancel
end

local function spaced(s: string): string
	local out = {}
	for ch in string.gmatch(s, ".") do table.insert(out, ch) end
	return table.concat(out, " ")
end

-- ---------- Main menu ----------
local menuPanel = vpanel(screenRoot, "MenuPanel")
local menuTitle = heading(menuPanel, "School Soccer", 52)
local diffRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(IN_W, 44) }, menuPanel)
local diffButtons = {}
for i, d in { "easy", "normal", "hard" } do
	local b = Ui.button(diffRow, string.upper(string.sub(d, 1, 1)) .. string.sub(d, 2), "default", {
		Position = UDim2.fromOffset((i - 1) * ((IN_W - 16) / 3 + 8), 0), Size = UDim2.fromOffset((IN_W - 16) / 3, 44), Name = d,
	})
	diffButtons[d] = b
end
local startBtn = Ui.button(menuPanel, "Kick off", "primary", { Size = UDim2.fromOffset(IN_W, 52) })

-- My Club and Market buttons: a big title, and for My Club your points and team rating
local function clubButton(title: string, sub: boolean): (TextButton, TextLabel?)
	local b = Ui.button(menuPanel, "", "default", { Size = UDim2.fromOffset(IN_W, if sub then 60 else 44) })
	Ui.text(b, title, Ui.TEKO, 22, C.chalk, {
		Position = UDim2.fromOffset(0, if sub then 8 else 0), Size = UDim2.fromOffset(IN_W, if sub then 24 else 44),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local small = nil
	if sub then
		small = Ui.text(b, "", Ui.BARLOW, 13, C.muted, { Position = UDim2.fromOffset(0, 34), Size = UDim2.fromOffset(IN_W, 18), TextXAlignment = Enum.TextXAlignment.Center })
	end
	return b, small
end
local clubBtn, clubBtnSub = clubButton("My Club", true)
local marketBtn = clubButton("Market", false)

-- Online play
local onlineLine = line(menuPanel)
local onlineLabel = Ui.text(menuPanel, "Play online with friends", Ui.BARLOW_SEMI, 14, C.muted, { Size = UDim2.fromOffset(IN_W, 21) })
local hostRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(IN_W, 44) }, menuPanel)
local hostBtn = Ui.button(hostRow, "Host 1v1", "default", { Size = UDim2.fromOffset((IN_W - 8) / 2, 44) })
local host2Btn = Ui.button(hostRow, "Host 2v2", "default", { Position = UDim2.fromOffset((IN_W - 8) / 2 + 8, 0), Size = UDim2.fromOffset((IN_W - 8) / 2, 44) })
local hostBox, hostCode, cancelHostBtn = codeBox(menuPanel, "Your code", true)
local joinRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(IN_W, 44) }, menuPanel)
local codeInput = new("TextBox", {
	Size = UDim2.new(1, -78, 1, 0), BackgroundColor3 = Ui.C.input, BorderSizePixel = 0, Text = "", PlaceholderText = "Friend's code",
	PlaceholderColor3 = C.muted, FontFace = Ui.BARLOW, TextSize = 16, TextColor3 = C.chalk, ClearTextOnFocus = false,
	TextXAlignment = Enum.TextXAlignment.Left,
}, joinRow)
Ui.corner(codeInput, 10)
local codeStroke = Ui.border(codeInput)
Ui.pad(codeInput, 0, 12)
local joinBtn = Ui.button(joinRow, "Join", "default", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(70, 44) })
local netStatus = Ui.text(menuPanel, "", Ui.BARLOW, 14, C.muted, { Size = UDim2.fromOffset(IN_W, 21), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })

-- Controls, in two columns
local controlsLine = line(menuPanel)
local controls = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(IN_W, 100) }, menuPanel)
local CONTROLS = {
	{ { "WASD", "/", "Arrows" }, "Move" }, { { "Shift" }, "Sprint" },
	{ { "Space" }, "Hold to charge, release to shoot" }, { { "E" }, "Pass" },
	{ { "Q" }, "Switch player" }, { { "P" }, "Pause" },
}
do
	local colW = (IN_W - 12) / 2
	local rowY = 0
	for i, item in CONTROLS do
		local col = (i - 1) % 2
		local cell = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(col * (colW + 12), rowY), Size = UDim2.fromOffset(colW, 24), AutomaticSize = Enum.AutomaticSize.Y }, controls)
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Wraps = true, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center }, cell)
		local order = 0
		for _, key in item[1] do
			order += 1
			if key == "/" then
				Ui.text(cell, "/", Ui.BARLOW, 14, C.muted, { Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = order })
			else
				local chip = Ui.text(cell, key, Ui.BARLOW_SEMI, 13, C.chalk, {
					Size = UDim2.fromOffset(0, 22), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = order,
					BackgroundTransparency = 0, BackgroundColor3 = Ui.C.kbd, TextXAlignment = Enum.TextXAlignment.Center,
				})
				Ui.corner(chip, 5)
				Ui.border(chip)
				Ui.pad(chip, 0, 6)
				new("UISizeConstraint", { MinSize = Vector2.new(24, 22) }, chip)
			end
		end
		-- The words flow on like text, wrapping under the keys if they need to
		for _, word in string.split(item[2], " ") do
			order += 1
			Ui.text(cell, word, Ui.BARLOW, 14, C.muted, { Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = order })
		end
		if col == 1 then rowY += (if i == 4 then 48 else 24) + 6 end
	end
	controls.Size = UDim2.fromOffset(IN_W, rowY - 6)
end

local hosting1v1 = false
local function layoutMenu()
	local y = 26
	place(menuTitle, y); y += 55 + 16
	place(diffRow, y); y += 44 + 6 + 10
	place(startBtn, y); y += 52 + 10
	place(clubBtn, y); y += 60 + 4
	place(marketBtn, y); y += 44 + 4 + 14
	onlineLine.Position = UDim2.fromOffset(28, y); y += 14
	place(onlineLabel, y); y += 21 + 8
	place(hostRow, y); y += 44 + 8
	hostBox.Visible = hosting1v1
	joinRow.Visible = not hosting1v1
	if hosting1v1 then
		place(hostBox, y); y += 56 + 8
	else
		place(joinRow, y); y += 44 + 8
	end
	place(netStatus, y)
	local statusH = if #netStatus.Text > 52 then 40 else 21
	netStatus.Size = UDim2.fromOffset(IN_W, statusH)
	y += statusH + 16
	controlsLine.Position = UDim2.fromOffset(28, y); y += 14
	place(controls, y); y += controls.Size.Y.Offset
	menuPanel.Size = UDim2.fromOffset(PANEL_W, y + 26)
end

local function netMsg(text: string, bad: boolean?)
	netStatus.Text = text
	netStatus.TextColor3 = if bad then Ui.C.bad else C.muted
	layoutMenu()
end

-- ---------- 2v2 lobby ----------
local lobbyPanel = vpanel(stageRoot, "LobbyPanel")
lobbyPanel.ZIndex = 4
local lobbyTitle = heading(lobbyPanel, "2v2 lobby", 46)
place(lobbyTitle, 26)
local lobbyBox, lobbyCode = codeBox(lobbyPanel, "Game code", false)
place(lobbyBox, 26 + 48 + 6 + 8)
local teamCols = {}
for i, title in { "Your team", "Opponents" } do
	local colW = (IN_W - 10) / 2
	local col = new("Frame", { Position = UDim2.fromOffset(28 + (i - 1) * (colW + 10), 158), Size = UDim2.fromOffset(colW, 94), BackgroundColor3 = Ui.C.input, BorderSizePixel = 0, ClipsDescendants = false }, lobbyPanel)
	Ui.corner(col, 10)
	Ui.border(col)
	local top = new("Frame", { Size = UDim2.fromOffset(colW, 10), BackgroundColor3 = C.home, BorderSizePixel = 0 }, col)
	Ui.corner(top, 10)
	local topFill = new("Frame", { Position = UDim2.fromOffset(0, 4), Size = UDim2.fromOffset(colW, 6), BackgroundColor3 = Ui.C.input, BorderSizePixel = 0 }, col)
	Ui.text(col, title, Ui.TEKO_SEMI, 24, C.chalk, { Position = UDim2.fromOffset(12, 12), Size = UDim2.fromOffset(colW - 24, 26) })
	local rows = {}
	for r = 1, 2 do
		rows[r] = Ui.text(col, "Computer", Ui.BARLOW_SEMI, 15, C.chalk, { Position = UDim2.fromOffset(12, 44 + (r - 1) * 22), Size = UDim2.fromOffset(colW - 24, 20), TextTruncate = Enum.TextTruncate.AtEnd })
	end
	teamCols[i] = { top = top, fill = topFill, rows = rows }
end
local lobbyNote = Ui.text(lobbyPanel, "", Ui.BARLOW, 14, C.muted, { Size = UDim2.fromOffset(IN_W, 21), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true })
place(lobbyNote, 264)
local lobbyStart = Ui.button(lobbyPanel, "Start match", "primary", { Size = UDim2.fromOffset(IN_W, 52) })
local lobbyRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(IN_W, 44) }, lobbyPanel)
local lobbySwitch = Ui.button(lobbyRow, "Switch team", "default", { Size = UDim2.fromOffset((IN_W - 8) / 2, 44) })
local lobbyLeave = Ui.button(lobbyRow, "Leave", "default", { Position = UDim2.fromOffset((IN_W - 8) / 2 + 8, 0), Size = UDim2.fromOffset((IN_W - 8) / 2, 44) })

-- ---------- Paused ----------
local pausePanel = vpanel(stageRoot, "PausePanel")
pausePanel.ZIndex = 4
place(heading(pausePanel, "Paused", 46), 26)
local resumeBtn = Ui.button(pausePanel, "Resume", "primary", { Size = UDim2.fromOffset(IN_W, 52) })
place(resumeBtn, 26 + 54 + 10)
local quitBtn = Ui.button(pausePanel, "Quit to menu", "default", { Size = UDim2.fromOffset(IN_W, 44) })
place(quitBtn, 26 + 54 + 10 + 52 + 10)
pausePanel.Size = UDim2.fromOffset(PANEL_W, 26 + 54 + 10 + 52 + 10 + 44 + 26)

-- ---------- Full time ----------
local overPanel = vpanel(stageRoot, "OverPanel")
overPanel.ZIndex = 4
local resultTitle = heading(overPanel, "Full time", 46)
place(resultTitle, 26)
local resultScore = Ui.text(overPanel, "0 : 0", Ui.TEKO, 40, C.led, { Size = UDim2.fromOffset(IN_W, 40), TextXAlignment = Enum.TextXAlignment.Center })
place(resultScore, 26 + 54)
local rewardLine = Ui.text(overPanel, "", Ui.BARLOW_SEMI, 16, C.led, { Size = UDim2.fromOffset(IN_W, 44), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, Visible = false })
local againBtn = Ui.button(overPanel, "Play again", "primary", { Size = UDim2.fromOffset(IN_W, 52) })
local menuBtn = Ui.button(overPanel, "Menu", "default", { Size = UDim2.fromOffset(IN_W, 44) })

local function layoutOver()
	local y = 26 + 54 + 40 + 18
	if rewardLine.Visible then
		local h = if #rewardLine.Text > 46 then 44 else 22
		rewardLine.Size = UDim2.fromOffset(IN_W, h)
		place(rewardLine, y - 8)
		y += -8 + h + 14
	end
	place(againBtn, y + 10); y += 10 + 52 + 10
	place(menuBtn, y); y += 44
	overPanel.Size = UDim2.fromOffset(PANEL_W, y + 26)
end
layoutOver()
layoutMenu()

-- ---------- My Club, Market and packs ----------
local showPanel -- set below
local function closeClub() showPanel("menu") end
PackScene.init(stageRoot)
ClubScreen.init(stageRoot, closeClub, PackScene)
MarketScreen.init(stageRoot, closeClub)
for _, name in { "ClubPanel", "MarketPanel" } do
	local p = stageRoot:FindFirstChild(name)
	if p then p.ZIndex = 4 end
end
Ui.initToast(screenRoot)

local function refreshMenu()
	if Club.ready() then
		clubBtnSub.Text = `{Core.fmt(Club.pts())} pts · Team OVR {Club.teamOvr()}`
	end
end
Club.onChange(refreshMenu)

-- ---------- Touch controls ----------
local touchUI = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 9, Visible = false }, stage)
local stick = blob(touchUI, 120, H - 120, 60, 60, C.white, 0.93)
stroke(stick, C.chalk, 2, LINE_T)
local knob = blob(stick, 60, 60, 26, 26, C.white, 0.65, 120, 120)
local function touchButton(text: string, x: number, y: number, big: boolean?): Frame
	local b = box(touchUI, x, y, 76, 52, if big then C.led else C.stand2, 0)
	corner(b, UDim.new(0, 10))
	if not big then stroke(b, C.chalk, 1, LINE_T) end
	label(b, text, 15, BODY_BOLD, if big then Color3.fromHex("#1a1600") else C.chalk)
	return b
end
-- Two columns of buttons, like the browser's touch pad: Switch, Sprint / Pass, Shoot
local tSwitch = touchButton("Switch", W - 20 - 76 - 8 - 76, H - 20 - 52 - 8 - 52)
local tSprint = touchButton("Sprint", W - 20 - 76, H - 20 - 52 - 8 - 52)
local tPass = touchButton("Pass", W - 20 - 76 - 8 - 76, H - 20 - 52)
local tShoot = touchButton("Shoot", W - 20 - 76, H - 20 - 52, true)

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
	stageScale.Scale = k
	-- The main menu can use the screen's whole height, so it's never cut off on a short screen
	local screen = gui.AbsoluteSize
	local menuK = math.min(k, screen.Y * 0.96 / math.max(1, menuPanel.Size.Y.Offset))
	if screen.X > 0 and screen.Y > 0 then
		screenScale.Scale = menuK
		screenRoot.Size = UDim2.fromOffset(screen.X / menuK, screen.Y / menuK)
	end
end
stage:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)

-- ---------- State ----------
local keys: { [string]: boolean } = {}
local charging, charge = false, 0
local localEv = { shoot = false, shootCharge = 0, pass = false, switch = false }
local touchVec = Vector2.zero
local padVec = Vector2.zero
local difficulty = "normal"
local localTeam = "home"
local room = nil -- online: { role = "host" | "guest", size = 2 | 4, code, people = {} }
local inSeq = 0
local lastReward = nil

local function isDemo(): boolean
	return match.mode == "demo"
end
local function isOnline(): boolean
	return match.mode == "guest"
end
-- Kit colours as drawn on this screen: your own team is always blue on your screen
local function kit(team: string)
	return Sim.TEAMS[if localTeam == "away" then Sim.other(team) else team]
end

local function teamName(team: string): string
	if match.mode == "single" then return if team == "home" then Club.name() else "Computer" end
	if not isOnline() then return if team == "home" then "Home" else "Away" end
	if room and room.size == 4 then return if team == localTeam then "Your team" else "Opponents" end
	return if team == localTeam then "You" else "Friend"
end

local function kickoffName(): string
	local ours = match.kickoffTeam == localTeam
	if not isOnline() then return `{kit(match.kickoffTeam).label} kicks off` end
	if room and room.size == 4 then return if ours then "Your team kicks off" else "Opponents kick off" end
	return if ours then "You kick off" else "Your friend kicks off"
end

local togglePause

local function requestSkip()
	if isOnline() then
		Room:FireServer({ t = "skip" })
	else
		match:requestSkip()
	end
end

-- ---------- Input ----------
local function anyPanelOpen(): boolean
	return menuPanel.Visible or ClubScreen.isOpen() or MarketScreen.isOpen() or PackScene.isOpen() or lobbyPanel.Visible
end

local function press(code: string)
	if keys[code] then return end
	keys[code] = true
	if anyPanelOpen() then return end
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
		if not isDemo() and not anyPanelOpen() and (match.state == "intro" or match:replaying()) then requestSkip() end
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

-- ---------- Panels ----------
function showPanel(name: string?)
	menuPanel.Visible = name == "menu"
	menuOverlay.Visible = name == "menu"
	pausePanel.Visible = name == "pause"
	overPanel.Visible = name == "over"
	lobbyPanel.Visible = name == "lobby"
	if name == "club" then ClubScreen.open() else ClubScreen.close() end
	if name == "market" then MarketScreen.open() else MarketScreen.close() end
	stageOverlay.Visible = name ~= nil and name ~= "menu"
	if name == "menu" then refreshMenu() end
	for key in keys do keys[key] = false end
	charging = false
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
	for name, b in diffButtons do Ui.setActive(b, name == d) end
end
for name, b in diffButtons do
	Ui.onClick(b, function() setDifficulty(name) end)
end
setDifficulty("normal")

local function setTeamNames()
	homeName.Text = string.upper(teamName("home"))
	awayName.Text = string.upper(teamName("away"))
end

-- ---------- Online ----------
local hostButtons = { [2] = hostBtn, [4] = host2Btn }
local function setHostBusy(size: number?)
	for s, b in hostButtons do
		b.Text = if s == size then "Creating…" else (if s == 2 then "Host 1v1" else "Host 2v2")
		Ui.setDisabled(b, size ~= nil)
	end
end

local function leaveOnline(tell: boolean?)
	if room and tell ~= false then Room:FireServer({ t = "leave" }) end
	room = nil
	hosting1v1 = false
	setHostBusy(nil)
	layoutMenu()
end

local function nameOf(h): string
	return if h.sid == match.mySid then "You" else (h.name or `Player {h.sid + 1}`)
end

local function teamCount(team: string): number
	local n = 0
	for _, h in (room and room.people or {}) do
		if h.team == team then n += 1 end
	end
	return n
end

local function renderLobby()
	if not room then return end
	local me = nil
	for _, h in room.people or {} do
		if h.sid == match.mySid then me = h end
	end
	localTeam = if me then me.team else "home"
	lobbyCode.Text = spaced(room.code or "-----")
	for i, team in { localTeam, Sim.other(localTeam) } do
		local list = {}
		for _, h in room.people or {} do
			if h.team == team then table.insert(list, h) end
		end
		table.sort(list, function(a, b) return a.sid < b.sid end)
		local col = teamCols[i]
		col.top.BackgroundColor3 = kit(team).color
		for r = 1, 2 do
			local h = list[r]
			local row = col.rows[r]
			row.Text = if h then nameOf(h) else "Computer"
			row.TextColor3 = if h then (if h.sid == match.mySid then C.led else C.chalk) else C.muted
			row.FontFace = if h then Ui.BARLOW_SEMI else Font.new(Ui.BARLOW.Family, Enum.FontWeight.Regular, Enum.FontStyle.Italic)
		end
	end
	local isHost = room.role == "host"
	local guests = #(room.people or {}) - 1
	lobbyStart.Visible = isHost
	Ui.setDisabled(lobbyStart, guests <= 0)
	Ui.setDisabled(lobbySwitch, teamCount(Sim.other(localTeam)) >= 2)
	lobbyNote.Text = if isHost then (if guests > 0 then "Start when everyone is in. Empty spots are played by the computer." else "Send the code to up to three friends.")
		else "Waiting for the host to start the match…"
	-- A long note takes two lines, as it wraps in the browser
	local noteH = if #lobbyNote.Text > 50 then 42 else 21
	lobbyNote.Size = UDim2.fromOffset(IN_W, noteH)
	local y = 264 + noteH + 2
	if isHost then
		place(lobbyStart, y + 10); y += 10 + 52 + 10
	end
	place(lobbyRow, y + 8); y += 8 + 44
	lobbyPanel.Size = UDim2.fromOffset(PANEL_W, y + 26)
end

local function startGuest(m)
	match.mode = "guest"
	match.paused = false
	match.mySid = m.sid
	match.people = {}
	match.history = {}
	inSeq = 0
	charging = false; charge = 0
	localEv.shoot, localEv.pass, localEv.switch = false, false, false
	localTeam = if m.team == "away" then "away" else "home"
	room = room or { role = if m.sid == 0 then "host" else "guest", size = m.size, code = "" }
	room.size = m.size
	room.playing = true
	hosting1v1 = false
	match:setupTeams(nil, nil)
	match.score = { home = 0, away = 0 }
	match.timeLeft = 180
	match:startIntro()
	showPanel(nil)
	setTeamNames()
end

local function enterMenu()
	match:enterDemo()
	localTeam = "home"
	charging = false
	lastReward = nil
	showPanel("menu")
	setTeamNames()
end

Room.OnClientEvent:Connect(function(m)
	if type(m) ~= "table" then return end
	local t = m.t
	if t == "hosted" then
		setHostBusy(nil)
		room = { role = "host", size = m.size, code = m.code, people = { { sid = 0, team = "home", name = player.DisplayName } } }
		match.mySid = 0
		if m.size == 2 then
			hosting1v1 = true
			hostCode.Text = spaced(m.code)
			netMsg("Send this code to your friend. Waiting for them to join…")
		else
			netMsg("")
			renderLobby()
			showPanel("lobby")
		end
	elseif t == "welcome" then
		netMsg("")
		room = { role = "guest", size = m.size, code = m.code, people = {} }
		match.mySid = m.sid
	elseif t == "lobby" then
		if not room then return end
		room.people = m.people
		room.code = m.code
		if not room.playing then
			renderLobby()
			showPanel("lobby")
		end
	elseif t == "start" then
		startGuest(m)
	elseif t == "note" then
		showToast(tostring(m.text or ""))
	elseif t == "closed" then
		leaveOnline(false)
		enterMenu()
		netMsg(tostring(m.text or ""), true)
	elseif t == "error" then
		if room and not room.playing and room.role == "guest" then room = nil end
		setHostBusy(nil)
		netMsg(tostring(m.text or ""), true)
	elseif t == "status" then
		netMsg(tostring(m.text or ""))
	end
end)

local function showResult()
	local mine, theirs = match.score[localTeam], match.score[Sim.other(localTeam)]
	resultTitle.Text = if mine > theirs then "You win!" elseif mine < theirs then "You lose" else "Draw"
	resultScore.Text = `{match.score.home} : {match.score.away}`
	againBtn.Text = "Play again"
	Ui.setDisabled(againBtn, false)
	rewardLine.Visible = match.mode == "single" and lastReward ~= nil
	if rewardLine.Visible then
		rewardLine.Text = `+{lastReward.gain} pts · {lastReward.total} pts in total`
			.. (if lastReward.canBuy then " · You can open a pack in My Club!" else "")
			.. (if lastReward.saved then "" else " (this place isn't saving them)")
	end
	layoutOver()
	showPanel("over")
end

RoomSnap.OnClientEvent:Connect(function(b)
	if not isOnline() then return end
	local prev = match:applySnapshot(b)
	if prev == nil then return end
	local me = match:me()
	if me and me.team ~= localTeam then
		localTeam = me.team
		setTeamNames()
	end
	if match.state ~= "over" and prev == "over" then showPanel(nil) end
end)

-- ---------- Starting and ending matches ----------
local function startMatch()
	leaveOnline()
	netMsg("")
	showPanel(nil)
	charging = false; charge = 0
	lastReward = nil
	localTeam = "home"
	-- Against the computer: your club, and a random formation for the computer every game
	match:startMatch(difficulty, Club.lineup())
	task.spawn(Club.request, "start")
	setTeamNames()
end

local function finished()
	charging = false
	if match.mode == "single" then
		lastReward = nil
		showResult()
		local home, away = match.score.home, match.score.away
		task.spawn(function()
			local out = Club.request("result", home, away)
			if out and out.reward and overPanel.Visible then
				lastReward = out.reward
				showResult()
			end
		end)
	else
		showResult()
	end
end

Ui.onClick(startBtn, startMatch)
Ui.onClick(againBtn, function()
	if isOnline() then
		Room:FireServer({ t = "again" })
		if room and room.role ~= "host" then
			againBtn.Text = "Waiting for host…"
			Ui.setDisabled(againBtn, true)
		end
	else
		startMatch()
	end
end)
Ui.onClick(resumeBtn, togglePause)
Ui.onClick(quitBtn, enterMenu)
Ui.onClick(menuBtn, function()
	leaveOnline()
	enterMenu()
	netMsg("")
end)
pauseBtn.Activated:Connect(togglePause)
Ui.onClick(clubBtn, function() showPanel("club") end)
Ui.onClick(marketBtn, function() showPanel("market") end)

Ui.onClick(hostBtn, function()
	leaveOnline()
	setHostBusy(2)
	netMsg("Creating a game…")
	Room:FireServer({ t = "host", size = 2 })
end)
Ui.onClick(host2Btn, function()
	leaveOnline()
	setHostBusy(4)
	netMsg("Creating a game…")
	Room:FireServer({ t = "host", size = 4 })
end)
Ui.onClick(cancelHostBtn, function()
	leaveOnline()
	enterMenu()
	netMsg("")
end)
local function joinGame()
	local code = string.sub(string.upper(string.gsub(codeInput.Text, "[^%w]", "")), 1, 5)
	if #code < 5 then
		netMsg("Enter the 5-character code your friend sent you.", true)
		return
	end
	leaveOnline()
	netMsg("Connecting…")
	Room:FireServer({ t = "join", code = code })
end
Ui.onClick(joinBtn, joinGame)
codeInput.FocusLost:Connect(function(enter)
	codeStroke.Color = C.chalk; codeStroke.Transparency = LINE_T; codeStroke.Thickness = 1
	if enter then joinGame() end
end)
codeInput.Focused:Connect(function() codeStroke.Color = C.led; codeStroke.Transparency = 0; codeStroke.Thickness = 3 end)
-- The code: capitals, 5 characters, in the big scoreboard font once you start typing
codeInput:GetPropertyChangedSignal("Text"):Connect(function()
	local v = string.sub(string.upper(string.gsub(codeInput.Text, "[^%w]", "")), 1, 5)
	if v ~= codeInput.Text then codeInput.Text = v end
	codeInput.FontFace = if v == "" then Ui.BARLOW else Ui.TEKO
	codeInput.TextSize = if v == "" then 16 else 22
end)

Ui.onClick(lobbySwitch, function() Room:FireServer({ t = "team" }) end)
Ui.onClick(lobbyStart, function() Room:FireServer({ t = "start" }) end)
Ui.onClick(lobbyLeave, function()
	leaveOnline()
	enterMenu()
	netMsg("")
end)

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
	local eased = isOnline() and not replaying

	-- Players
	for i, p in match.players do
		local x, y, face, anim = p.x, p.y, p.face, p.anim
		if frame then
			local f = frame.p[i]
			x, y, face, anim = f[1], f[2], f[3], f[4]
		elseif eased then
			x += p.ox or 0
			y += p.oy or 0
		end
		local s = sprites[i]
		local T = kit(p.team)
		local gk = p.role == "gk"
		s.b.body.BackgroundColor3 = if gk then T.gk else T.color
		s.b.edge.Color = if gk then T.gkDark else T.dark
		s.b.head.BackgroundColor3 = Color3.fromHex(p.hair)
		placeBody(s.b, x, y, face, math.sin(anim) * 7)
		-- Yellow ring: you. Light blue: a teammate. White: an opponent.
		local h = match:controllerOf(p)
		s.ring.Visible = h ~= nil and y < H and not frame
		if h then
			local isMe = h.sid == match.mySid
			local mate = not isMe and h.team == localTeam
			local pulse = if isMe then 1 + math.sin(now * 1000 / 160) * 0.08 else 1
			local r = (PR + 7) * pulse
			s.ring.Size = UDim2.fromScale(2 * r / W, 2 * r / H)
			moveTo(s.ring, x, y)
			s.ringStroke.Color = if isMe then Color3.fromHex("#ffe066") elseif mate then Color3.fromHex("#8fd3ff") else C.white
			s.ringStroke.Transparency = if isMe or mate then 0 else 0.15
			s.ringStroke.Thickness = (if isMe then 3 else 2) * k
		end
	end

	-- Ball and its streak
	local bx, by, spin = match.ball.x, match.ball.y, match.ball.spin
	local trail = match.trail
	if frame then
		bx, by, spin = frame.b[1], frame.b[2], frame.b[3]
		trail = frame.trail
	elseif eased then
		bx += match.ball.ox or 0
		by += match.ball.oy or 0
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
		local mx, my = me.x + (if eased then me.ox or 0 else 0), me.y + (if eased then me.oy or 0 else 0)
		moveTo(marker, mx, my - PR - 13)
		moveTo(chargeBack, mx - 21, my - PR - 31)
		chargeFill.Size = UDim2.fromScale(40 * charge / 42, 6 / 8)
		chargeFill.BackgroundColor3 = if charge < 0.5 then Color3.fromHex("#7ee081") elseif charge < 0.85 then C.led else Color3.fromHex("#ff6b4a")
		moveTo(stamBack, mx - 16, my + PR + 8)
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
		skipHint.Text = if room and room.role == "guest" then "Space or tap: skip intro" else "Space or tap to skip"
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
			coin.BackgroundColor3 = if kk >= 1 then kit(match.kickoffTeam).color else Color3.fromHex("#f2c230")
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
			homeName.TextColor3 = kit("home").color
			awayName.TextColor3 = kit("away").color
			for _, l in { titleText, homeName, vsText, awayName } do
				l.TextTransparency = 1 - a
				local st = l:FindFirstChildOfClass("UIStroke")
				if st then st.Transparency = 1 - 0.55 * a end
			end
		end
		caption.Visible = captionAt("The teams walk out of the tunnel…", 0.4, INTRO.lineup - 0.2, t)
			or captionAt("The referee tosses the coin…", INTRO.toss, INTRO.result, t)
			or captionAt(`{kickoffName()} · take your positions`, INTRO.result, INTRO["end"] - 0.4, t)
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
		local big, ours = room ~= nil and room.size == 4, match.goalTeam == localTeam
		bannerBox.Visible = true
		bannerScale.Scale = 1 + math.max(0, 0.3 - t) * 1.5
		bannerText.Text = "GOAL!"
		bannerText.TextColor3 = kit(match.goalTeam).color
		bannerText.TextTransparency = 0
		bannerSub.Text = if not isOnline() then `{kit(match.goalTeam).label} scores`
			elseif big then (if ours then "Your team scores" else "Opponents score")
			else (if ours then "You score" else "Your friend scores")
		bannerSub.TextTransparency = 0
	elseif state == "kickoff" and not demo then
		bannerBox.Visible = true
		bannerScale.Scale = 1
		bannerText.Text = ""
		bannerSub.Text = if isOnline() then `Kick off · you're {kit(localTeam).label}` else "Kick off"
		bannerSub.TextTransparency = 1 - clamp(match.stateTimer, 0, 1)
	end
	pitchToast.Visible = os.clock() < pitchToastUntil

	-- Scoreboard: only in a real match. Without it, the pitch sits in the middle of the screen.
	hud.Visible = not demo
	hudStroke.Enabled = not demo
	stage.Position = UDim2.fromScale(0, (if demo then 40 else 80) / 780)
	pauseBtn.Visible = match.mode == "single" and state ~= "over"
	hudHome.Text = teamName("home")
	hudAway.Text = teamName("away")
	kitHome.BackgroundColor3 = kit("home").color
	kitAway.BackgroundColor3 = kit("away").color
	hudScore.Text = `{match.score.home} : {match.score.away}`
	local secs = math.ceil(match.timeLeft)
	hudClock.Text = if demo then "Demo" else string.format("%d:%02d", secs // 60, secs % 60)
	hudClock.TextColor3 = if not demo and secs <= 10 then C.away else C.muted

	touchUI.Visible = UserInputService.TouchEnabled and not demo and state ~= "over" and not match.paused and not anyPanelOpen()
end

-- ---------- Loop: fixed 60 steps a second, drawn every frame ----------
local function r2(v: number): number
	return math.floor(v * 100 + 0.5) / 100
end

local acc = 0
RunService.RenderStepped:Connect(function(dt)
	acc += math.min(0.25, math.max(0, dt))
	local n = 0
	while acc >= 1 / 60 and n < 20 do
		n += 1
		local x, y, sprint = localAxes()
		if isOnline() then
			-- Send your controls every step, numbered, so the server can say which ones it has used
			if charging then charge = math.min(1, charge + 1 / 45) end
			inSeq += 1
			x, y = r2(x), r2(y)
			RoomInput:FireServer(Sim.packInput(inSeq, x, y, sprint))
			if localEv.shoot or localEv.pass or localEv.switch then
				Room:FireServer({
					t = "ev", sh = if localEv.shoot then r2(localEv.shootCharge) else nil,
					pa = if localEv.pass then 1 else nil, sw = if localEv.switch then 1 else nil,
				})
			end
			match:guestStep(inSeq, x, y, sprint)
		else
			if not match.paused and match.state ~= "over" and charging then charge = math.min(1, charge + 1 / 45) end
			match:step({
				x = x, y = y, sprint = sprint,
				shoot = localEv.shoot, shootCharge = localEv.shootCharge, pass = localEv.pass, switch = localEv.switch,
			})
		end
		match:film()
		localEv.shoot, localEv.pass, localEv.switch = false, false, false
		acc -= 1 / 60
	end
	if acc > 1 / 60 then acc = 0 end
	for _, e in match.events do
		if e == "goal" or e == "kickoff" then
			charging = false; charge = 0
		elseif e == "over" then
			finished()
		end
	end
	table.clear(match.events)
	render(os.clock())
end)

gui.Parent = player:WaitForChild("PlayerGui")
rescale()
enterMenu()
Room:FireServer({ t = "ready" })
