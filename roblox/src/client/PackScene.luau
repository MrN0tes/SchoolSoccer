-- Opening a player pack (index.html #packScene): the pack shakes, bursts in a flash of light coloured
-- by the best card's rarity, gives two clues (position, then rating), flips the card in, and then shows
-- everything in the pack. Skip jumps to the end.

local RunService = game:GetService("RunService")
local Ui = require(script.Parent:WaitForChild("Ui"))
local Cards = require(script.Parent:WaitForChild("Cards"))
local Club = require(script.Parent:WaitForChild("ClubClient"))
local Core = Club.Core

local C = Ui.C
local new, frame, text = Ui.new, Ui.frame, Ui.text
local hex = Color3.fromHex

local Pack = {}

local W, H = 1100, 700
local GLOW = { bronze = hex("#d08a50"), silver = hex("#e3eaf2"), gold = hex("#ffd84a"), hero = hex("#b07cff") }
local CONFETTI = { hex("#ffd84a"), hex("#ffffff"), hex("#2f7de1"), hex("#e5484d"), hex("#7ee081"), hex("#c9a2ff") }
local BEAMS, BEAM_L, BEAM_SEGS = 20, 790, 12

local scene, beamLayer, flashLayer, skipBtn, packHolder, packGroup, packScale, clueBox, clueLabel, clueValue, clueScale
local revealLayer, doneBox, doneRow, continueBtn
local beams, flashRings, halos = {}, {}, {}
local glow = GLOW.gold
local serial = 0
local t0 = 0
local stage = "idle" -- shake | gone | revealed | done
local litAt, revealAt, goneAt, clueAt = nil, nil, nil, nil
local beamOpacity, beamTarget, beamAngle, beamSpeed = 0, 0, 0, 360 / 14
local confetti = {}
local count = nil -- { value, from }
local cards, onClose = {}, nil

local function lerpColor(a: Color3, b: Color3, k: number): Color3
	return a:Lerp(b, k)
end

function Pack.init(stageRoot: Instance)
	scene = new("Frame", { Name = "PackScene", Size = UDim2.fromOffset(W, H), BackgroundColor3 = hex("#020504"), BorderSizePixel = 0, Visible = false, ZIndex = 30, ClipsDescendants = true }, stageRoot)
	-- radial-gradient(ellipse at 50% 60%, #14261c, #020504 75%)
	local steps = 16
	for i = steps, 1, -1 do
		local k = i / steps
		local e = frame(scene, 0, 0, 0, 0, lerpColor(hex("#14261c"), hex("#020504"), k), 0)
		e.AnchorPoint = Vector2.new(0.5, 0.5)
		e.Position = UDim2.fromOffset(W * 0.5, H * 0.6)
		e.Size = UDim2.fromOffset(2 * 778 * 0.75 * k, 2 * 594 * 0.75 * k)
		Ui.corner(e)
	end

	-- Beams of light, turning slowly
	beamLayer = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, scene)
	-- Each beam is a thin wedge (5 degrees, like the browser's conic gradient), built from pieces that
	-- get wider further out and fade towards the edge
	for i = 1, BEAMS do
		for j = 1, BEAM_SEGS do
			local r0, r1 = (j - 1) / BEAM_SEGS * BEAM_L, j / BEAM_SEGS * BEAM_L
			local wide = 2 * (r0 + r1) / 2 * math.tan(math.rad(2.5))
			local b = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(r1 - r0, math.max(2, wide)), BorderSizePixel = 0, BackgroundColor3 = C.white }, beamLayer)
			new("UIGradient", { Transparency = NumberSequence.new(r0 / BEAM_L, r1 / BEAM_L) }, b)
			table.insert(beams, { f = b, i = i, r = (r0 + r1) / 2 })
		end
	end

	-- The flash when the pack bursts
	flashLayer = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }, scene)
	for i = 1, 9 do
		local r = 456 * (1 - (i - 1) / 9)
		local f = frame(flashLayer, 0, 0, 0, 0, C.white, 1)
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromOffset(W / 2, H / 2)
		f.Size = UDim2.fromOffset(2 * r, 2 * r)
		Ui.corner(f)
		flashRings[i] = { f = f, r = r }
	end

	skipBtn = Ui.button(scene, "Skip", "default", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(W - 12, 12), Size = UDim2.fromOffset(80, 38), ZIndex = 33 })
	Ui.onClick(skipBtn, function() Pack.showDone() end)

	-- The pack
	packHolder = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(W / 2, H / 2), Size = UDim2.fromOffset(170, 250), BackgroundTransparency = 1, ZIndex = 31 }, scene)
	packScale = new("UIScale", {}, packHolder)
	-- box-shadow: 0 0 40px rgba(255, 216, 74, 0.45)
	halos = { frame(packHolder, -18, -18, 206, 286, C.led, 0.8), frame(packHolder, -8, -8, 186, 266, C.led, 0.7) }
	Ui.corner(halos[1], 34)
	Ui.corner(halos[2], 24)
	packGroup = new("CanvasGroup", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.white, BorderSizePixel = 0 }, packHolder)
	Ui.corner(packGroup, 16)
	new("UIGradient", {
		Rotation = 60,
		Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, C.led), ColorSequenceKeypoint.new(0.55, C.home), ColorSequenceKeypoint.new(1, C.stand) }),
	}, packGroup)
	local inset = frame(packGroup, 0, 0, 170, 250)
	Ui.corner(inset, 16)
	Ui.border(inset, C.white, 0.6, 3)
	text(packGroup, "School Soccer", Ui.BARLOW_SEMI, 16, C.white, {
		Position = UDim2.fromOffset(0, 72), Size = UDim2.fromOffset(170, 20), TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 0.15,
	})
	local big = text(packGroup, "PLAYER\nPACK", Ui.TEKO, 40, C.white, {
		Position = UDim2.fromOffset(0, 98), Size = UDim2.fromOffset(170, 80), TextXAlignment = Enum.TextXAlignment.Center, LineHeight = 0.9,
	})
	new("UIStroke", { Color = C.black, Transparency = 0.6, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }, big)

	-- The clues
	clueBox = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(W / 2, H / 2), Size = UDim2.fromOffset(600, 170), BackgroundTransparency = 1, Visible = false, ZIndex = 32 }, scene)
	clueScale = new("UIScale", {}, clueBox)
	clueLabel = text(clueBox, "", Ui.BARLOW_SEMI, 18, C.white, { Size = UDim2.fromOffset(600, 22), TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 0.2, ZIndex = 32 })
	clueValue = text(clueBox, "", Ui.TEKO, 150, C.led, { Position = UDim2.fromOffset(0, 24), Size = UDim2.fromOffset(600, 146), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 32 })
	new("UIStroke", { Name = "Glow", Color = C.led, Transparency = 0.75, Thickness = 6, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }, clueValue)

	revealLayer = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 32 }, scene)

	-- Everything in the pack
	local cardH = Cards.height("tile")
	doneBox = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(W / 2, H / 2), Size = UDim2.fromOffset(520, 44 + 12 + cardH + 12 + 52), BackgroundTransparency = 1, Visible = false, ZIndex = 32 }, scene)
	text(doneBox, "Your new players", Ui.TEKO, 44, C.chalk, { Size = UDim2.fromOffset(520, 44), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 32 })
	doneRow = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 56), Size = UDim2.fromOffset(520, cardH), ZIndex = 32 }, doneBox)
	continueBtn = Ui.button(doneBox, "Continue", "primary", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 56 + cardH + 12), Size = UDim2.fromOffset(280, 52), ZIndex = 32 })
	Ui.onClick(continueBtn, function() Pack.close() end)

	RunService.RenderStepped:Connect(function() if scene.Visible then Pack.update() end end)
end

local function clear(o: Instance)
	for _, ch in o:GetChildren() do ch:Destroy() end
end

local function later(secs: number, fn: () -> ())
	local mine = serial
	task.delay(secs, function()
		if serial == mine and scene.Visible then fn() end
	end)
end

local function spaced(s: string): string
	local out = {}
	for ch in string.gmatch(string.upper(s), ".") do table.insert(out, ch) end
	return table.concat(out, " ")
end

local function clue(label: string, value: string | number, counting: boolean?)
	clueBox.Visible = true
	clueLabel.Text = spaced(label)
	clueValue.TextColor3 = glow
	clueValue.Glow.Color = glow
	clueValue.Text = if counting then "0" else tostring(value)
	clueAt = os.clock()
	count = if counting then { value = value :: number, from = os.clock() } else nil
end

local function burstConfetti()
	for _ = 1, 60 do
		local f = frame(revealLayer, math.random() * W, -14, 8, 13, CONFETTI[math.random(1, #CONFETTI)], 0)
		f.ZIndex = 34
		Ui.corner(f, 2)
		table.insert(confetti, { f = f, x = f.Position.X.Offset, delay = math.random() * 0.6, drift = math.random(-80, 80), t0 = os.clock() })
	end
end

function Pack.play(newCards, closeFn: (() -> ())?)
	cards, onClose = newCards, closeFn
	serial += 1
	local best = cards[1]
	local r = Core.rarityOf(best.ovr)
	local bigOne = r == "gold" or r == "hero"
	glow = GLOW[r]
	for _, b in beams do b.f.BackgroundColor3 = glow end
	for i, f in flashRings do
		f.f.BackgroundColor3 = if i >= 7 then C.white else glow
	end
	clear(revealLayer)
	confetti = {}
	clueBox.Visible = false
	doneBox.Visible = false
	skipBtn.Visible = true
	packHolder.Visible = true
	packGroup.GroupTransparency = 0
	packScale.Scale = 1
	halos[1].BackgroundTransparency = 0.8
	halos[2].BackgroundTransparency = 0.7
	stage = "idle"
	t0 = os.clock()
	litAt, revealAt, goneAt, count = nil, nil, nil, nil
	beamOpacity, beamTarget, beamSpeed = 0, 0, 360 / 14
	flashLayer.Visible = false
	scene.Visible = true

	-- 1. The pack shakes
	later(0.25, function() stage = "shake" end)
	-- 2. It bursts: light floods in, coloured by the best card's rarity
	later(1.3, function()
		stage = "gone"; goneAt = os.clock(); litAt = os.clock()
		beamTarget = 0.5
		flashLayer.Visible = true
	end)
	-- 3. Clues, one at a time: position, then rating
	later(2.3, function() clue("Position", best.pos) end)
	later(3.5, function() clue("Rating", best.ovr, true) end)
	-- 4. The card itself
	later(4.9, function()
		clueBox.Visible = false
		local holder = new("CanvasGroup", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(W / 2, H / 2), Size = UDim2.fromOffset(250, Cards.height("big") + 20), BackgroundTransparency = 1, ZIndex = 33, Name = "BigCard" }, revealLayer)
		local sc = new("UIScale", { Scale = 0.5 }, holder)
		Cards.card(holder, best, "big", 230).Position = UDim2.fromOffset(10, 4)
		holder.GroupTransparency = 1
		-- flipin: cubic-bezier(0.2, 1.4, 0.4, 1), a little overshoot
		Ui.tween(0.8, function(k)
			local e = 1 - (1 - k) ^ 3
			local over = e + math.sin(k * math.pi) * 0.12
			sc.Scale = 0.5 + 0.5 * over
			holder.GroupTransparency = 1 - math.min(1, k * 3)
		end)
		stage = "revealed"
		revealAt = os.clock()
		beamTarget, beamSpeed = 0.8, 360 / 6
		if bigOne then burstConfetti() end
	end)
	-- 5. Everything in the pack
	later(7.6, function() Pack.showDone() end)
end

function Pack.showDone()
	serial += 1
	stage = "done"
	beamTarget = if revealAt then 0.8 else 0.5
	litAt = nil
	flashLayer.Visible = false
	packHolder.Visible = false
	clueBox.Visible = false
	clear(revealLayer)
	confetti = {}
	skipBtn.Visible = false
	clear(doneRow)
	local n = #cards
	local x0 = (520 - (n * 150 + (n - 1) * 14)) / 2
	for i, c in cards do
		local holder = new("CanvasGroup", { BackgroundTransparency = 1, Position = UDim2.fromOffset(x0 + (i - 1) * 164 - 6, -6), Size = UDim2.fromOffset(162, Cards.height("tile") + 16), ZIndex = 32, GroupTransparency = 1 }, doneRow)
		local sc = new("UIScale", { Scale = 0.6 }, holder)
		Cards.card(holder, c, "tile", 150).Position = UDim2.fromOffset(6, 6)
		task.delay((i - 1) * 0.12, function()
			Ui.tween(0.4, function(k)
				local e = Ui.easeOut(k)
				sc.Scale = 0.6 + 0.4 * e
				holder.GroupTransparency = 1 - e
			end)
		end)
	end
	doneBox.Visible = true
	scene.Visible = true
end

function Pack.close()
	serial += 1
	scene.Visible = false
	if onClose then onClose() end
end

function Pack.isOpen(): boolean
	return scene ~= nil and scene.Visible
end

-- Every frame while it's showing
function Pack.update()
	local now = os.clock()
	local t = now - t0
	-- The pack: floating, then shaking, then gone
	if packHolder.Visible then
		if stage == "shake" then
			local k = (t % 0.12) / 0.12
			local function at(a: number, b: number, kk: number) return a + (b - a) * kk end
			local dx, dy, rot
			if k < 0.25 then dx, dy, rot = at(0, -4, k / 0.25), at(0, 2, k / 0.25), at(0, -3, k / 0.25)
			elseif k < 0.75 then local q = (k - 0.25) / 0.5; dx, dy, rot = at(-4, 4, q), at(2, -2, q), at(-3, 3, q)
			else local q = (k - 0.75) / 0.25; dx, dy, rot = at(4, 0, q), at(-2, 0, q), at(3, 0, q) end
			packHolder.Position = UDim2.fromOffset(W / 2 + dx, H / 2 + dy)
			packHolder.Rotation = rot
		elseif stage == "gone" or stage == "revealed" then
			local k = math.min(1, (now - (goneAt or now)) / 0.35)
			packScale.Scale = 1 + 0.7 * k
			packGroup.GroupTransparency = k
			halos[1].BackgroundTransparency = 0.8 + 0.2 * k
			halos[2].BackgroundTransparency = 0.7 + 0.3 * k
			if k >= 1 then packHolder.Visible = false end
		else
			local y = -8 * (1 - math.cos(t / 2.4 * math.pi * 2)) / 2
			packHolder.Position = UDim2.fromOffset(W / 2, H / 2 + y)
			packHolder.Rotation = 0
		end
	end
	-- Beams
	beamOpacity += (beamTarget - beamOpacity) * math.min(1, 1 / 60 / 0.2)
	beamAngle = (beamAngle + beamSpeed / 60) % 360
	for _, b in beams do
		local a = math.rad(beamAngle + (b.i - 1) * 18 + 2.5)
		b.f.Position = UDim2.fromOffset(W / 2 + math.cos(a) * b.r, H / 2 + math.sin(a) * b.r)
		b.f.Rotation = math.deg(a)
		b.f.BackgroundTransparency = 1 - beamOpacity * 0.55
		b.f.Visible = beamOpacity > 0.01
	end
	-- The flash
	if litAt then
		local k = math.min(1, (now - litAt) / 0.9)
		for i, f in flashRings do
			local base = if i >= 7 then 0.1 elseif i >= 4 then 0.45 else 0.8
			f.f.BackgroundTransparency = 1 - (1 - base) * (1 - k) * 0.6
		end
		if k >= 1 then flashLayer.Visible = false end
	end
	-- A clue pops in; the rating counts up
	if clueBox.Visible and clueAt then
		local k = math.min(1, (now - clueAt) / 0.45)
		clueScale.Scale = 0.6 + 0.4 * Ui.easeOut(k)
		clueLabel.TextTransparency = 1 - 0.8 * k
		clueValue.TextTransparency = 1 - k
		if count then
			local kk = math.min(1, (now - count.from) / 0.9)
			clueValue.Text = tostring(math.floor(count.value * (1 - (1 - kk) ^ 3) + 0.5))
		end
	end
	-- Confetti falling
	for _, c in confetti do
		local k = (now - c.t0 - c.delay) / 2.6
		if k < 0 then
			c.f.Visible = false
		elseif k <= 1 then
			c.f.Visible = true
			c.f.Position = UDim2.fromOffset(c.x + c.drift * k, -14 + 720 * k)
			c.f.Rotation = 540 * k
		else
			c.f.Visible = false
		end
	end
end

return Pack
