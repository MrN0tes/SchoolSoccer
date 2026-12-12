-- My Club (index.html #clubPanel): your club name, points and team rating, the formation and the
-- five players on a little pitch, the player pack, and every player you own.

local Ui = require(script.Parent:WaitForChild("Ui"))
local Cards = require(script.Parent:WaitForChild("Cards"))
local Club = require(script.Parent:WaitForChild("ClubClient"))
local Core = Club.Core

local C = Ui.C
local new, frame, text = Ui.new, Ui.frame, Ui.text
local fmt = Core.fmt

local Screen = {}

-- Sizes (pixels inside the 1100 x 700 stage)
local PW, PH = 1000, 668
local PADX, PADY = 18, 16
local IW = PW - 2 * PADX
local COL1 = 485
local COL2 = IW - COL1 - 18
local X2 = PADX + COL1 + 18
local BODY_Y = PADY + 44 + 12
local TILE_W = 140
local TILE_H = Cards.height("tile") + 4 + 30

local panel, nameBox, ptsText, ovrText, backBtn
local formRow, pitch, slotLayer, equipBtn, resetBtn, buyBtn, countLabel, list
local packScene
local sel = nil -- { slot = i } or { card = id }
local confirmSell = nil -- the card whose Sell button was pressed once
local resetArmed, resetSerial = false, 0

local function stat(parent: Instance, order: number, before: string, after: string)
	local row = new("Frame", { BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 44), LayoutOrder = order }, parent)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, row)
	local b
	if before ~= "" then
		text(row, before, Ui.BARLOW, 14, C.muted, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 44), LayoutOrder = 1 })
	end
	b = text(row, "0", Ui.TEKO, 22, C.led, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 44), LayoutOrder = 2 })
	if after ~= "" then
		text(row, after, Ui.BARLOW, 14, C.muted, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 44), LayoutOrder = 3 })
	end
	return b
end

-- The header row shared with the Market: a title (or name box), points and more, and Back
function Screen.head(p: Frame, onBack: () -> ())
	local stats = new("Frame", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(PADX + IW - 80 - 12, PADY),
		Size = UDim2.fromOffset(0, 44), AutomaticSize = Enum.AutomaticSize.X,
	}, p)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 14), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center }, stats)
	local back = Ui.button(p, "Back", "default", { Position = UDim2.fromOffset(PADX + IW - 80, PADY), Size = UDim2.fromOffset(80, 44) })
	Ui.onClick(back, onBack)
	return stats, back
end

function Screen.panel(parent: Instance, name: string): Frame
	local p = new("Frame", {
		Name = name, Position = UDim2.fromOffset(50, 16), Size = UDim2.fromOffset(PW, PH),
		BackgroundColor3 = C.stand, BackgroundTransparency = 0.08, BorderSizePixel = 0, Visible = false,
	}, parent)
	Ui.corner(p, 14)
	Ui.border(p)
	return p
end

-- A small grey heading (style.css .label)
function Screen.label(parent: Instance, s: string, x: number, y: number, w: number): TextLabel
	return text(parent, s, Ui.BARLOW_SEMI, 14, C.muted, { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, 21), RichText = true })
end

-- A scrolling list with a grab-able scrollbar, like the browser's
function Screen.scroller(parent: Instance, x: number, y: number, w: number, h: number, horizontal: boolean?): ScrollingFrame
	local s = new("ScrollingFrame", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 12, ScrollBarImageColor3 = C.muted, ScrollBarImageTransparency = 0,
		ScrollingDirection = if horizontal then Enum.ScrollingDirection.X else Enum.ScrollingDirection.Y,
		AutomaticCanvasSize = if horizontal then Enum.AutomaticSize.X else Enum.AutomaticSize.Y,
		CanvasSize = UDim2.fromOffset(0, 0), ElasticBehavior = Enum.ElasticBehavior.Never,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar, HorizontalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
	}, parent)
	-- The scrollbar's track: only while the list overflows, and it follows the list when that moves
	local track = new("Frame", { BackgroundColor3 = C.white, BackgroundTransparency = 0.92, BorderSizePixel = 0, ZIndex = 0, Visible = false }, parent)
	Ui.corner(track, 6)
	local function place()
		local p, z = s.Position, s.Size
		track.Position = if horizontal then UDim2.new(p.X.Scale, p.X.Offset, p.Y.Scale, p.Y.Offset + z.Y.Offset - 12) else UDim2.new(p.X.Scale, p.X.Offset + z.X.Offset - 12, p.Y.Scale, p.Y.Offset)
		track.Size = if horizontal then UDim2.fromOffset(z.X.Offset, 12) else UDim2.fromOffset(12, z.Y.Offset)
		track.Visible = s.Visible and (if horizontal then s.AbsoluteCanvasSize.X > s.AbsoluteWindowSize.X + 1 else s.AbsoluteCanvasSize.Y > s.AbsoluteWindowSize.Y + 1)
	end
	place()
	for _, prop in { "Position", "Size", "Visible", "AbsoluteCanvasSize", "AbsoluteWindowSize" } do
		s:GetPropertyChangedSignal(prop):Connect(place)
	end
	-- A mouse wheel scrolls a sideways row sideways
	if horizontal then
		s.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseWheel then
				local max = math.max(0, s.AbsoluteCanvasSize.X - s.AbsoluteWindowSize.X)
				s.CanvasPosition = Vector2.new(math.clamp(s.CanvasPosition.X - input.Position.Z * 60, 0, max), 0)
			end
		end)
	end
	return s
end

function Screen.clear(o: Instance)
	for _, ch in o:GetChildren() do
		if not ch:IsA("UIGridLayout") and not ch:IsA("UIListLayout") and not ch:IsA("UIPadding") then ch:Destroy() end
	end
end

-- ---------- Building the screen ----------
function Screen.init(stageRoot: Instance, onBack: () -> (), pack)
	packScene = pack
	panel = Screen.panel(stageRoot, "ClubPanel")

	-- The name box stretches up to the points, like the browser's
	local headRow = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(PADX, PADY), Size = UDim2.fromOffset(IW - 80 - 12, 44) }, panel)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 14), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center }, headRow)
	nameBox = new("TextBox", {
		Size = UDim2.fromOffset(100, 44), LayoutOrder = 1, BackgroundColor3 = C.input, BorderSizePixel = 0,
		FontFace = Ui.TEKO, TextSize = 30, TextColor3 = C.chalk, Text = "My Club", ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left, PlaceholderText = "", ClipsDescendants = true,
	}, headRow)
	new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill }, nameBox)
	Ui.corner(nameBox, 10)
	local nameStroke = Ui.border(nameBox)
	Ui.pad(nameBox, 0, 12)
	nameBox.Focused:Connect(function() nameStroke.Color = C.led; nameStroke.Transparency = 0; nameStroke.Thickness = 3 end)
	nameBox:GetPropertyChangedSignal("Text"):Connect(function()
		if #nameBox.Text > 18 then nameBox.Text = string.sub(nameBox.Text, 1, 18) end
	end)
	nameBox.FocusLost:Connect(function()
		nameStroke.Color = C.chalk; nameStroke.Transparency = Ui.LINE_T; nameStroke.Thickness = 1
		local typed = nameBox.Text
		nameBox.Text = Club.name()
		task.spawn(function()
			local was = Core.cheatOn(Club.data())
			Club.request("rename", typed)
			if was ~= Core.cheatOn(Club.data()) then Screen.render() end -- the points shown change
		end)
	end)

	local stats
	stats, backBtn = Screen.head(panel, onBack)
	stats.AnchorPoint = Vector2.zero
	stats.LayoutOrder = 2
	stats.Parent = headRow
	ptsText = stat(stats, 1, "", "pts")
	ovrText = stat(stats, 2, "Team OVR", "")

	-- Left: formation, mini pitch, Equip best / Reset club
	Screen.label(panel, "Formation", PADX, BODY_Y, COL1)
	formRow = Screen.scroller(panel, PADX, BODY_Y + 21 + 4, COL1, 56, true)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, formRow)
	for i, f in Core.FORMATION_NAMES do
		local b = Ui.button(formRow, f, "default", { Size = UDim2.fromOffset(74, 38), TextSize = 15, LayoutOrder = i, Name = f })
		Ui.onClick(b, function()
			sel = nil
			Club.edit(function(d) d.formation = f end)
			task.spawn(Club.request, "formation", f)
		end)
	end

	local pitchY = BODY_Y + 21 + 4 + 56 + 10
	local pitchH = PH - PADY - (10 + 44 + 6) - pitchY
	pitch = new("CanvasGroup", {
		Position = UDim2.fromOffset(PADX, pitchY), Size = UDim2.fromOffset(COL1, pitchH), BackgroundColor3 = Color3.fromHex("#45a352"),
		BorderSizePixel = 0,
	}, panel)
	Ui.corner(pitch, 10)
	for i = 0, 9 do
		local stripe = frame(pitch, 0, 0, 0, 0, if i % 2 == 0 then Color3.fromHex("#3d9549") else Color3.fromHex("#45a352"))
		stripe.Position = UDim2.fromScale(i * 0.1, 0)
		stripe.Size = UDim2.fromScale(0.1, 1)
	end
	-- Own penalty box on the left, halfway line on the right
	local boxLine = new("Frame", {
		BackgroundTransparency = 1, Position = UDim2.new(0, -2, 0.22, 0), Size = UDim2.fromScale(0.18, 0.56), BorderSizePixel = 0,
	}, pitch)
	Ui.border(boxLine, C.white, 0.3, 2)
	new("Frame", { BackgroundColor3 = C.white, BackgroundTransparency = 0.3, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 3, 1, 0) }, pitch)
	local pitchEdge = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(PADX, pitchY), Size = UDim2.fromOffset(COL1, pitchH) }, panel)
	Ui.corner(pitchEdge, 10)
	Ui.border(pitchEdge, C.white, 0.2, 2)
	slotLayer = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(PADX, pitchY), Size = UDim2.fromOffset(COL1, pitchH), ZIndex = 2 }, panel)

	local actY = pitchY + pitchH + 10
	equipBtn = Ui.button(panel, "Equip best", "default", { Position = UDim2.fromOffset(PADX, actY), Size = UDim2.fromOffset((COL1 - 8) / 2, 44) })
	Ui.outline(equipBtn, C.led)
	Ui.onClick(equipBtn, function()
		sel = nil; confirmSell = nil
		task.spawn(Club.request, "equipBest")
	end)
	resetBtn = Ui.button(panel, "Reset club", "default", { Position = UDim2.fromOffset(PADX + (COL1 - 8) / 2 + 8, actY), Size = UDim2.fromOffset((COL1 - 8) / 2, 44), TextColor3 = C.bad })
	Ui.onClick(resetBtn, function()
		-- Asks once, then starts over with a new squad, 0 pts and no record
		resetSerial += 1
		local mine = resetSerial
		if not resetArmed then
			resetArmed = true
			Screen.renderReset()
			task.delay(4, function()
				if resetSerial == mine then resetArmed = false; Screen.renderReset() end
			end)
			return
		end
		resetArmed = false
		Screen.renderReset()
		sel = nil; confirmSell = nil
		task.spawn(Club.request, "reset")
	end)

	-- Right: the pack, then your players
	local store = new("Frame", { Position = UDim2.fromOffset(X2, BODY_Y), Size = UDim2.fromOffset(COL2, 83), BackgroundColor3 = C.white, BorderSizePixel = 0 }, panel)
	Ui.corner(store, 10)
	Ui.border(store)
	new("UIGradient", {
		Rotation = 30,
		Color = ColorSequence.new(C.led, C.home),
		Transparency = NumberSequence.new(0.84),
	}, store)
	text(store, "Player pack", Ui.TEKO, 24, C.chalk, { Position = UDim2.fromOffset(12, 10), Size = UDim2.fromOffset(COL2 - 24 - 222, 26) })
	text(store, "3 random players: bronze, silver, gold or a rare hero", Ui.BARLOW, 13, C.muted, {
		Position = UDim2.fromOffset(12, 38), Size = UDim2.fromOffset(COL2 - 24 - 222, 36), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top,
	})
	buyBtn = Ui.button(store, "Open pack · 500 pts", "primary", {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(212, 52), TextSize = 22,
	})
	Ui.onClick(buyBtn, function()
		Ui.setDisabled(buyBtn, true)
		local out = Club.request("buyPack")
		Screen.render()
		if out and out.cards then packScene.play(out.cards, function() Screen.render() end) end
	end)

	countLabel = Screen.label(panel, "Your players (0/100)", X2, BODY_Y + 83 + 10, COL2)
	local listY = BODY_Y + 83 + 10 + 21
	list = Screen.scroller(panel, X2, listY, COL2, PH - PADY - listY)
	Ui.pad(list, 4, 6, 4, 2)
	new("UIGridLayout", {
		CellSize = UDim2.fromOffset(TILE_W, TILE_H), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder,
	}, list)

	Club.onChange(function()
		if Screen.isOpen() then Screen.render() end
	end)
end

function Screen.renderReset()
	if resetArmed then
		resetBtn.Text = "Sure? Click to delete all"
		Ui.setBackground(resetBtn, Color3.fromHex("#7d1d21"))
		Ui.outline(resetBtn, C.away, C.white)
	else
		resetBtn.Text = "Reset club"
		Ui.setBackground(resetBtn, C.stand2)
		Ui.outline(resetBtn, C.chalk, C.bad)
		local s = resetBtn:FindFirstChildOfClass("UIStroke")
		if s then s.Transparency = Ui.LINE_T end
	end
end

-- ---------- Picking players ----------
local function swapSquad(i: number, j: number)
	Club.edit(function(d)
		d.squad[i], d.squad[j] = d.squad[j], d.squad[i]
	end)
	task.spawn(Club.request, "squad", table.clone(Club.data().squad))
end
local function putIn(id: number, slot: number)
	Club.edit(function(d) d.squad[slot] = id end)
	task.spawn(Club.request, "squad", table.clone(Club.data().squad))
end

local function clickSlot(i: number)
	confirmSell = nil
	if sel and sel.slot then
		if sel.slot ~= i then
			local from = sel.slot
			sel = nil
			swapSquad(i, from)
			return
		end
		sel = nil
	elseif sel and sel.card then
		local id = sel.card
		sel = nil
		putIn(id, i)
		return
	else
		sel = { slot = i }
	end
	Screen.render()
end

local function clickCard(id: number)
	confirmSell = nil
	local at = table.find(Club.data().squad, id)
	if sel and sel.slot then
		local slot = sel.slot
		sel = nil
		if at then swapSquad(at, slot) else putIn(id, slot) end
		return
	elseif at then
		sel = { slot = at }
	else
		sel = if sel and sel.card == id then nil else { card = id }
	end
	Screen.render()
end

-- ---------- Drawing ----------
local function hasRoom(d): boolean
	return #d.cards + Core.PACK_SIZE <= Core.MAX_PLAYERS
end

function Screen.render()
	if not panel or not Club.ready() then return end
	local d = Club.data()
	local pts = Club.pts()
	if not nameBox:IsFocused() then nameBox.Text = d.name end
	ptsText.Text = fmt(pts)
	ovrText.Text = tostring(Core.teamOvr(d))
	countLabel.Text = `Your players ({#d.cards}/{Core.MAX_PLAYERS})`
	countLabel.TextColor3 = if hasRoom(d) then C.muted else C.bad
	buyBtn.Text = if not hasRoom(d) then "Club full: sell players"
		elseif pts < Core.PACK_PRICE then `Need {Core.PACK_PRICE - pts} more pts`
		else `Open pack · {Core.PACK_PRICE} pts`
	Ui.setDisabled(buyBtn, pts < Core.PACK_PRICE or not hasRoom(d))

	for _, b in formRow:GetChildren() do
		if b:IsA("TextButton") then Ui.setActive(b, b.Name == d.formation) end
	end

	-- Players on the mini pitch
	Screen.clear(slotLayer)
	local slots = Core.slotsOf(d.formation)
	local pw, ph = slotLayer.Size.X.Offset, slotLayer.Size.Y.Offset
	for i, s in slots do
		local c = Core.cardById(d, d.squad[i])
		if c then
			local cx, cy = (12 + (s.ax / 0.45) * 74) / 100 * pw, (8 + s.ay * 84) / 100 * ph
			local ch = Cards.height("mini")
			local slot = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(cx - 33, cy - ch / 2), Size = UDim2.fromOffset(66, ch), Name = "Slot" .. i }, slotLayer)
			local card = Cards.card(slot, c, "mini", 66, s.pos)
			Cards.select(card, sel ~= nil and sel.slot == i)
			local tag = text(slot, s.pos, Ui.BARLOW_SEMI, 12, C.white, {
				AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -9), Size = UDim2.fromOffset(0, 16),
				AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 0.4, BackgroundColor3 = C.black, ZIndex = 4,
				TextXAlignment = Enum.TextXAlignment.Center,
			})
			Ui.corner(tag, 6)
			Ui.pad(tag, 2, 6)
			local hit = new("TextButton", { BackgroundTransparency = 1, Text = "", Size = UDim2.fromScale(1, 1), ZIndex = 5, Name = "Pick" }, slot)
			hit.Activated:Connect(function() clickSlot(i) end)
		end
	end

	-- Your club: squad players first, then the best cards
	Screen.clear(list)
	local inSquad = {}
	for _, id in d.squad do inSquad[id] = true end
	local cards = table.clone(d.cards)
	table.sort(cards, function(a, b)
		local sa, sb = inSquad[a.id] and 1 or 0, inSquad[b.id] and 1 or 0
		if sa ~= sb then return sa > sb end
		if a.ovr ~= b.ovr then return a.ovr > b.ovr end
		return a.id < b.id
	end)
	for order, c in cards do
		local wrap = new("Frame", { BackgroundTransparency = 1, LayoutOrder = order, Name = "Tile" .. c.id }, list)
		local card = Cards.card(wrap, c, "tile", TILE_W)
		Cards.select(card, sel ~= nil and sel.card == c.id)
		local hit = new("TextButton", { BackgroundTransparency = 1, Text = "", Size = UDim2.fromOffset(TILE_W, Cards.height("tile")), ZIndex = 5, Name = "Pick" }, wrap)
		hit.Activated:Connect(function() clickCard(c.id) end)
		local below = Cards.height("tile") + 4
		if inSquad[c.id] then
			text(wrap, "In team", Ui.BARLOW, 12, C.led, { Position = UDim2.fromOffset(0, below), Size = UDim2.fromOffset(TILE_W, 16), TextXAlignment = Enum.TextXAlignment.Center })
		else
			-- Selling puts the player on the Market: you get the points when someone buys them
			local price = Core.price(c.ovr)
			local sell = Ui.button(wrap, if confirmSell == c.id then `Sure? List for {fmt(price)}` else `Sell {fmt(price)}`, "default", {
				Position = UDim2.fromOffset(0, below), Size = UDim2.fromOffset(TILE_W, 30), TextSize = 13, Name = "Sell",
			})
			Ui.onClick(sell, function()
				if #d.listed >= Core.MAX_LISTED then -- explains the limit
					task.spawn(Club.request, "sell", c.id)
					return
				end
				if confirmSell ~= c.id then
					confirmSell = c.id
					Screen.render()
					return
				end
				confirmSell = nil
				task.spawn(Club.request, "sell", c.id)
			end)
		end
	end
end

function Screen.open()
	sel = nil; confirmSell = nil
	resetArmed = false
	Screen.renderReset()
	panel.Visible = true
	Screen.render()
	-- Scroll the formation row so the one you're using is in view
	local i = table.find(Core.FORMATION_NAMES, if Club.ready() then Club.data().formation else "2-2") or 1
	local x = (i - 1) * 80 - (COL1 - 74) / 2
	formRow.CanvasPosition = Vector2.new(math.clamp(x, 0, 8 * 80 - 6 - COL1), 0)
end

function Screen.close()
	panel.Visible = false
end

function Screen.isOpen(): boolean
	return panel ~= nil and panel.Visible
end

return Screen
