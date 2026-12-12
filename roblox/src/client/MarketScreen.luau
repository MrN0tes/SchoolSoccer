-- Market (index.html #marketPanel): players sold from My Club, for everyone to buy with their points.
-- Your own players for sale are at the top; everyone else's below, with position filters and sorting.

local Ui = require(script.Parent:WaitForChild("Ui"))
local Cards = require(script.Parent:WaitForChild("Cards"))
local Club = require(script.Parent:WaitForChild("ClubClient"))
local ClubScreen = require(script.Parent:WaitForChild("ClubScreen"))
local Core = Club.Core

local C = Ui.C
local new, text = Ui.new, Ui.text
local fmt = Core.fmt

local Screen = {}

local PW, PH = 1000, 668
local PADX, PADY = 18, 16
local IW = PW - 2 * PADX
local MINE_W = 112
local MINE_TILE_H = Cards.height("tile") + 4 + 16 + 4 + 30
local LIST_W = 126
local LIST_TILE_H = Cards.height("tile") + 4 + 16 + 4 + 32
local SORTS = { { "ovr", "Best rating" }, { "price", "Cheapest" }, { "new", "Newest" } }

local panel, ptsText, countText, msgBox, msgText, mineLabel, mine, mineEmpty, bar, list, listEmpty
local filterButtons = {}
local sortBtn, sortMenu
local items = {}
local loaded, failed, problem = false, false, nil
local busy = {}
local filter, sort = "ALL", "ovr"
local openSerial = 0

local function stat(parent: Instance, order: number, before: string, after: string): TextLabel
	local row = new("Frame", { BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 44), LayoutOrder = order }, parent)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, row)
	if before ~= "" then text(row, before, Ui.BARLOW, 14, C.muted, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 44), LayoutOrder = 1 }) end
	local b = text(row, "0", Ui.TEKO, 22, C.led, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 44), LayoutOrder = 2 })
	if after ~= "" then text(row, after, Ui.BARLOW, 14, C.muted, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 44), LayoutOrder = 3 }) end
	return b
end

local function tile(parent: Instance, card, w: number, order: number): Frame
	local wrap = new("Frame", { BackgroundTransparency = 1, LayoutOrder = order, Size = UDim2.fromOffset(w, 10) }, parent)
	Cards.card(wrap, card, "tile", w)
	return wrap
end

function Screen.init(stageRoot: Instance, onBack: () -> ())
	panel = ClubScreen.panel(stageRoot, "MarketPanel")
	text(panel, "Market", Ui.TEKO, 40, C.chalk, { Position = UDim2.fromOffset(PADX, PADY), Size = UDim2.fromOffset(400, 44) })
	local stats = ClubScreen.head(panel, onBack)
	ptsText = stat(stats, 1, "", "pts")
	countText = stat(stats, 2, "Players", "")

	msgBox = new("Frame", {
		Position = UDim2.fromOffset(PADX, PADY + 44 + 12), Size = UDim2.fromOffset(IW, 44), BackgroundColor3 = C.led,
		BackgroundTransparency = 0.88, BorderSizePixel = 0, Visible = false,
	}, panel)
	Ui.corner(msgBox, 10)
	Ui.border(msgBox, C.led, 0.6)
	msgText = text(msgBox, "", Ui.BARLOW_SEMI, 16, Color3.fromHex("#ffe58a"), { Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -24, 1, 0) })

	mineLabel = ClubScreen.label(panel, "Your players for sale (0/10)", PADX, 0, IW)
	mine = ClubScreen.scroller(panel, PADX, 0, IW, MINE_TILE_H + 24, true)
	Ui.pad(mine, 4, 2, 8, 2)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, mine)
	mineEmpty = text(panel, "Sell players in My Club to list them here.", Ui.BARLOW, 14, C.muted, { Size = UDim2.fromOffset(IW, 30), Visible = false })

	-- Position filter and sorting
	bar = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(IW, 36) }, panel)
	for i, pos in { "ALL", "GK", "DEF", "MID", "FWD" } do
		local label = if pos == "ALL" then "All" else pos
		local b = Ui.button(bar, label, "default", { Position = UDim2.fromOffset((i - 1) * 58, 0), Size = UDim2.fromOffset(52, 36), TextSize = 14 })
		filterButtons[pos] = b
		Ui.onClick(b, function()
			filter = pos
			Screen.render()
		end)
	end
	sortBtn = Ui.button(bar, "Best rating  ▾", "default", {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(140, 36), TextSize = 14,
		BackgroundColor3 = C.input, FontFace = Ui.BARLOW_SEMI,
	})
	sortMenu = new("Frame", {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 40), Size = UDim2.fromOffset(140, 3 * 34 + 8),
		BackgroundColor3 = C.input, BorderSizePixel = 0, Visible = false, ZIndex = 20,
	}, bar)
	Ui.corner(sortMenu, 10)
	Ui.border(sortMenu)
	for i, s in SORTS do
		local o = Ui.button(sortMenu, s[2], "ghost", {
			Position = UDim2.fromOffset(4, 4 + (i - 1) * 34), Size = UDim2.fromOffset(132, 34), TextSize = 14, ZIndex = 21,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		Ui.pad(o, 0, 8)
		Ui.onClick(o, function()
			sort = s[1]
			sortMenu.Visible = false
			Screen.render()
		end)
	end
	Ui.onClick(sortBtn, function() sortMenu.Visible = not sortMenu.Visible end)

	list = ClubScreen.scroller(panel, PADX, 0, IW, 100)
	Ui.pad(list, 4, 6, 4, 2)
	new("UIGridLayout", { CellSize = UDim2.fromOffset(LIST_W, LIST_TILE_H), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	listEmpty = text(panel, "", Ui.BARLOW, 14, C.muted, { Size = UDim2.fromOffset(IW, 30), Visible = false })

	Club.onChange(function()
		if Screen.isOpen() then Screen.render() end
	end)
end

-- ---------- Talking to the server ----------
local function refresh()
	local out = Club.request("market")
	if not out then
		failed = true
	elseif out.problem then
		problem = out.problem
	elseif out.failed then
		failed = true
	elseif type(out.items) == "table" then
		items = out.items
		loaded, failed, problem = true, false, nil
	end
	if Screen.isOpen() then Screen.render() end
end

local function buy(x)
	local d = Club.data()
	if busy[x.id] or d.pendingBuy then return end
	busy[x.id] = true
	Screen.render()
	Club.request("buy", x.id)
	busy[x.id] = nil
	refresh()
end

local function cancel(id: string)
	if busy[id] then return end
	busy[id] = true
	Screen.render()
	Club.request("cancel", id)
	busy[id] = nil
	refresh()
end

-- ---------- Drawing ----------
function Screen.render()
	if not panel or not Club.ready() then return end
	local d = Club.data()
	local uid = Club.view.uid
	ptsText.Text = fmt(Club.pts())
	local full = #d.cards >= Core.MAX_PLAYERS
	countText.Text = `{#d.cards}/{Core.MAX_PLAYERS}`
	countText.TextColor3 = if full then C.bad else C.led

	local y = PADY + 44 + 12
	local msg = problem or (if failed then "Can't reach the Market right now. Check your internet." elseif not loaded then "Loading players…" else nil)
	msgBox.Visible = msg ~= nil
	if msg then
		msgText.Text = msg
		y += 44 + 10
	end

	-- Your listings
	local listed = table.clone(d.listed)
	table.sort(listed, function(a, b) return (a.at or 0) > (b.at or 0) end)
	mineLabel.Text = `Your players for sale ({#listed}/{Core.MAX_LISTED})`
	mineLabel.TextColor3 = if #listed >= Core.MAX_LISTED then C.bad else C.muted
	mineLabel.Position = UDim2.fromOffset(PADX, y)
	y += 21 + 4
	ClubScreen.clear(mine)
	mine.Visible = #listed > 0
	mineEmpty.Visible = #listed == 0
	if #listed > 0 then
		mine.Position = UDim2.fromOffset(PADX, y)
		for i, e in listed do
			local wrap = tile(mine, e.card, MINE_W, i)
			wrap.Size = UDim2.fromOffset(MINE_W, MINE_TILE_H)
			local below = Cards.height("tile") + 4
			text(wrap, `{fmt(e.price)} pts`, Ui.BARLOW, 12, C.led, { Position = UDim2.fromOffset(0, below), Size = UDim2.fromOffset(MINE_W, 16), TextXAlignment = Enum.TextXAlignment.Center })
			local b = Ui.button(wrap, if busy[e.id] then "Wait…" else "Cancel", "default", {
				Position = UDim2.fromOffset(0, below + 20), Size = UDim2.fromOffset(MINE_W, 30), TextSize = 13, Name = "Cancel",
			})
			Ui.setDisabled(b, busy[e.id] == true or problem ~= nil)
			Ui.onClick(b, function() task.spawn(cancel, e.id) end)
		end
		y += MINE_TILE_H + 24 + 10
	else
		mineEmpty.Position = UDim2.fromOffset(PADX + 2, y + 4)
		y += 64 + 10
	end

	bar.Position = UDim2.fromOffset(PADX, y)
	for pos, b in filterButtons do Ui.setActive(b, pos == filter) end
	for _, s in SORTS do
		if s[1] == sort then sortBtn.Text = s[2] .. "  ▾" end
	end
	y += 36 + 8

	-- Everyone else's
	local shown = {}
	for _, x in items do
		if x.seller ~= uid and (filter == "ALL" or x.card.pos == filter) then table.insert(shown, x) end
	end
	table.sort(shown, function(a, b)
		if sort == "price" then
			if a.price ~= b.price then return a.price < b.price end
			return a.card.ovr > b.card.ovr
		elseif sort == "new" then
			return (a.created or 0) > (b.created or 0)
		end
		if a.card.ovr ~= b.card.ovr then return a.card.ovr > b.card.ovr end
		return a.price < b.price
	end)
	list.Position = UDim2.fromOffset(PADX, y)
	list.Size = UDim2.fromOffset(IW, PH - PADY - y)
	ClubScreen.clear(list)
	local have, waiting = Club.pts(), d.pendingBuy ~= nil
	for i, x in shown do
		local wrap = tile(list, x.card, LIST_W, i)
		local below = Cards.height("tile") + 4
		text(wrap, `from {x.sellerName}`, Ui.BARLOW, 12, C.muted, {
			Position = UDim2.fromOffset(0, below), Size = UDim2.fromOffset(LIST_W, 16), TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local afford = have >= x.price
		local b = Ui.button(wrap, if busy[x.id] then "Buying…" else `Buy {fmt(x.price)}`, "default", {
			Position = UDim2.fromOffset(0, below + 20), Size = UDim2.fromOffset(LIST_W, 32), TextSize = 14, Name = "Buy",
		})
		local can = afford and not full and not waiting
		Ui.outline(b, if can then C.led else C.chalk, if can then C.led else C.muted)
		Ui.setDisabled(b, not can)
		Ui.onClick(b, function() task.spawn(buy, x) end)
	end
	listEmpty.Visible = loaded and #shown == 0
	listEmpty.Position = UDim2.fromOffset(PADX + 2, y + 8)
	listEmpty.Text = if filter == "ALL" then "Nobody is selling right now. Check back later!" else `No {filter} players for sale right now.`
end

-- While the Market is open, it checks for new players every few seconds
function Screen.open()
	openSerial += 1
	local serial = openSerial
	loaded, failed = false, false
	sortMenu.Visible = false
	panel.Visible = true
	Screen.render()
	task.spawn(function()
		while Screen.isOpen() and openSerial == serial do
			refresh()
			task.wait(5)
		end
	end)
end

function Screen.close()
	openSerial += 1
	panel.Visible = false
end

function Screen.isOpen(): boolean
	return panel ~= nil and panel.Visible
end

return Screen
