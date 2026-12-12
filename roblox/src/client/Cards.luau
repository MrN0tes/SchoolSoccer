-- Player cards (style.css .card): bronze, silver, gold or hero, with the rating, position, a little
-- top-down face, the name and four stats. Three sizes: mini (on the formation pitch), tile (lists)
-- and big (the pack reveal).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Core = require(ReplicatedStorage:WaitForChild("ClubCore"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local Cards = {}
local hex = Color3.fromHex
local new, frame, text = Ui.new, Ui.frame, Ui.text

-- linear-gradient(160deg, a, b at mid, c) and the text colour
local LOOK = {
	bronze = { hex("#e6ae7a"), hex("#a2622f"), hex("#6e3f1c"), 0.6, hex("#2a1606") },
	silver = { hex("#f6f8fa"), hex("#bcc4cc"), hex("#8b949c"), 0.6, hex("#1d2328") },
	gold = { hex("#fff2b0"), hex("#e8bd3a"), hex("#a97c10"), 0.55, hex("#2b1f00") },
	hero = { hex("#d9bcff"), hex("#7a3cf0"), hex("#2d0d73"), 0.55, hex("#ffffff") },
}

-- Sizes from style.css: padding, rating, position, face, name and stat text, corner radius
local SIZE = {
	mini = { pt = 4, px = 5, pb = 6, ovr = 22, ovrH = 20, pos = 11, face = 24, faceT = 0, faceB = 3, name = 12, nameH = 14, radius = 12 },
	tile = { pt = 8, px = 8, pb = 9, ovr = 30, ovrH = 27, pos = 14, face = 44, faceT = 2, faceB = 8, name = 14, nameH = 16, stat = 16, statL = 10, radius = 16 },
	big = { pt = 16, px = 16, pb = 18, ovr = 64, ovrH = 58, pos = 22, face = 96, faceT = 4, faceB = 18, name = 22, nameH = 25, stat = 26, statL = 12, radius = 26 },
}

-- How tall a card is (its width doesn't change it)
function Cards.height(size: string): number
	local s = SIZE[size]
	local h = s.pt + s.ovrH + 2 + s.faceT + s.face + s.faceB + 2 + s.nameH + s.pb
	if s.stat then h += 2 + 4 + s.stat + s.statL + 3 end
	return h
end

-- The face: hair on top, skin below (style.css .cface)
local function face(parent: Instance, c, x: number, y: number, d: number)
	-- the shoulders under the head
	local sh = frame(parent, x + 4, y + 18, d - 8, d - 8, Color3.new(0, 0, 0), 0.78)
	Ui.corner(sh)
	local f = frame(parent, x, y, d, d, Color3.new(1, 1, 1), 0)
	f.ZIndex = 2
	Ui.corner(f)
	local hair, skin = hex(c.hair or "#2b1d14"), hex(c.skin or "#e0ac7e")
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, hair), ColorSequenceKeypoint.new(0.36, hair),
			ColorSequenceKeypoint.new(0.361, skin), ColorSequenceKeypoint.new(1, skin),
		}),
	}, f)
	Ui.border(f, Color3.new(0, 0, 0), 0.82, 3)
	return f
end

-- A card, w wide. slotPos: the slot it's playing in, which can lower its rating (shown red, with a "!")
function Cards.card(parent: Instance, c, size: string, w: number, slotPos: string?): Frame
	local s = SIZE[size]
	local r = Core.rarityOf(c.ovr)
	local look = LOOK[r]
	local h = Cards.height(size)
	local holder = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(w, h), Name = "Card" }, parent)

	-- Shadow, and a purple glow for heroes
	local shadow = frame(holder, 0, 6, w, h, Color3.new(0, 0, 0), 0.72)
	Ui.corner(shadow, s.radius)
	if r == "hero" then
		local glow = frame(holder, -3, -3, w + 6, h + 6, hex("#a46bff"), 0.55)
		Ui.corner(glow, s.radius + 3)
		Ui.border(glow, hex("#a46bff"), 0.6, 4)
	end

	local card = frame(holder, 0, 0, w, h, Color3.new(1, 1, 1), 0)
	card.Name = "Face"
	card.ZIndex = 2
	Ui.corner(card, s.radius)
	new("UIGradient", {
		Rotation = 70,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, look[1]), ColorSequenceKeypoint.new(look[4], look[2]), ColorSequenceKeypoint.new(1, look[3]),
		}),
	}, card)
	Ui.border(card, Color3.new(1, 1, 1), if r == "hero" then 0.5 else 0.65, 2)

	local ink = look[5]
	local shown = if slotPos then Core.effOvr(c, slotPos) else c.ovr
	local oop = slotPos ~= nil and Core.penalty(c.pos, slotPos) > 0
	local inner = w - 2 * s.px
	local y = s.pt
	-- Rating and position
	text(card, tostring(shown), Ui.TEKO, s.ovr, if oop then (if r == "hero" then hex("#ffb3ad") else hex("#c0261c")) else ink, {
		Position = UDim2.fromOffset(s.px, y), Size = UDim2.fromOffset(inner, s.ovrH), TextYAlignment = Enum.TextYAlignment.Bottom,
	})
	text(card, c.pos, Ui.BARLOW_BOLD, s.pos, ink, {
		Position = UDim2.fromOffset(s.px, y), Size = UDim2.fromOffset(inner, s.ovrH - s.ovrH * 0.12),
		TextXAlignment = Enum.TextXAlignment.Right, TextYAlignment = Enum.TextYAlignment.Bottom, TextTransparency = 0.15,
	})
	y += s.ovrH + 2 + s.faceT
	face(card, c, (w - s.face) / 2, y, s.face)
	y += s.face + s.faceB + 2
	-- Name: just the surname on the mini cards
	local name = c.name
	if size == "mini" then
		local parts = string.split(c.name, " ")
		name = parts[#parts]
	end
	text(card, name, Ui.BARLOW_SEMI, s.name, ink, {
		Position = UDim2.fromOffset(s.px - 2, y), Size = UDim2.fromOffset(inner + 4, s.nameH),
		TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd,
	})
	y += s.nameH
	-- Four stats
	if s.stat then
		y += 2 + 4
		local names = if c.pos == "GK" then Core.STAT_NAMES.GK else Core.STAT_NAMES.field
		local cw = (inner - 6) / 4
		for i = 1, 4 do
			local x = s.px + (i - 1) * (cw + 2)
			text(card, tostring(c.st[i]), Ui.TEKO, s.stat, ink, {
				Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(cw, s.stat), TextXAlignment = Enum.TextXAlignment.Center,
				TextTransparency = 0.15,
			})
			text(card, names[i], Ui.BARLOW_SEMI, s.statL, ink, {
				Position = UDim2.fromOffset(x, y + s.stat), Size = UDim2.fromOffset(cw, s.statL + 3), TextXAlignment = Enum.TextXAlignment.Center,
				TextTransparency = 0.15,
			})
		end
	end
	-- Out of position: a red "!" in the corner
	if oop then
		local badge = frame(holder, w - 12, -6, 18, 18, hex("#e5484d"), 0)
		badge.ZIndex = 3
		Ui.corner(badge)
		text(badge, "!", Ui.BARLOW_BOLD, 13, Color3.new(1, 1, 1), { TextXAlignment = Enum.TextXAlignment.Center })
	end
	return holder
end

-- The yellow outline round a selected card
function Cards.select(cardHolder: Frame, on: boolean)
	local face = cardHolder:FindFirstChild("Face")
	if not face then return end
	local ring = cardHolder:FindFirstChild("Selected")
	if on and not ring then
		ring = new("Frame", {
			Name = "Selected", BackgroundTransparency = 1, Position = UDim2.fromOffset(-5, -5),
			Size = UDim2.new(1, 10, 1, 10), ZIndex = 3,
		}, cardHolder)
		Ui.corner(ring, 20)
		Ui.border(ring, Ui.C.led, 0, 3)
	elseif not on and ring then
		ring:Destroy()
	end
end

return Cards
