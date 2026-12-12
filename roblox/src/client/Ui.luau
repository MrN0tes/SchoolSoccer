-- Building blocks for the menus and screens, styled like the browser game's style.css.
-- Screens are built in the browser's pixel sizes inside a frame with a UIScale, so they keep the
-- same proportions on every screen size.

local Ui = {}

-- ---------- Colours (style.css :root) ----------
local hex = Color3.fromHex
Ui.C = {
	stand = hex("#0c1a13"),
	stand2 = hex("#13271c"),
	chalk = hex("#f4f7f2"),
	muted = hex("#9fb8a8"),
	home = hex("#2f7de1"),
	away = hex("#e5484d"),
	led = hex("#ffd84a"),
	white = Color3.new(1, 1, 1),
	black = Color3.new(0, 0, 0),
	hover = hex("#1c3828"),
	primaryHover = hex("#ffe37a"),
	primaryText = hex("#1a1600"),
	input = hex("#0a140f"),
	bad = hex("#ff8a7a"),
	kbd = hex("#1f3a2a"),
}
Ui.LINE_T = 0.86 -- --line: chalk at 14%
local C = Ui.C

-- ---------- Fonts ----------
-- Teko (scoreboard figures) -> Oswald, the closest condensed font Roblox has. Barlow (text) -> Roboto.
local function fontOf(name: string, weight: Enum.FontWeight, fallback: Enum.Font): Font
	local ok, f = pcall(function()
		return Font.new(Font.fromEnum((Enum.Font :: any)[name]).Family, weight)
	end)
	return if ok then f else Font.fromEnum(fallback)
end
Ui.TEKO = fontOf("Oswald", Enum.FontWeight.Bold, Enum.Font.GothamBold)
Ui.TEKO_SEMI = fontOf("Oswald", Enum.FontWeight.SemiBold, Enum.Font.GothamBold)
Ui.TEKO_MED = fontOf("Oswald", Enum.FontWeight.Medium, Enum.Font.GothamMedium)
Ui.BARLOW = fontOf("Roboto", Enum.FontWeight.Regular, Enum.Font.Gotham)
Ui.BARLOW_SEMI = fontOf("Roboto", Enum.FontWeight.Medium, Enum.Font.GothamMedium)
Ui.BARLOW_BOLD = fontOf("Roboto", Enum.FontWeight.Bold, Enum.Font.GothamBold)

-- ---------- Instances ----------
function Ui.new(class: string, props: { [string]: any }?, parent: Instance?): any
	local o = Instance.new(class)
	if props then
		for k, v in props do
			(o :: any)[k] = v
		end
	end
	if parent then o.Parent = parent end
	return o
end
local new = Ui.new

function Ui.corner(o: Instance, r: number?)
	return new("UICorner", { CornerRadius = if r then UDim.new(0, r) else UDim.new(0.5, 0) }, o)
end

-- 1px border in the faint line colour (or any colour)
function Ui.border(o: Instance, color: Color3?, transparency: number?, thickness: number?)
	return new("UIStroke", {
		Color = color or C.chalk, Transparency = if transparency then transparency else (if color then 0 else Ui.LINE_T),
		Thickness = thickness or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, o)
end

function Ui.pad(o: Instance, t: number, r: number?, b: number?, l: number?)
	return new("UIPadding", {
		PaddingTop = UDim.new(0, t), PaddingRight = UDim.new(0, r or t),
		PaddingBottom = UDim.new(0, b or t), PaddingLeft = UDim.new(0, l or r or t),
	}, o)
end

-- A frame at x, y (pixels), w x h
function Ui.frame(parent: Instance, x: number, y: number, w: number, h: number, color: Color3?, transparency: number?): Frame
	return new("Frame", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BorderSizePixel = 0,
		BackgroundColor3 = color or C.white, BackgroundTransparency = if color then (transparency or 0) else 1,
	}, parent)
end

function Ui.text(parent: Instance, text: string, font: Font, size: number, color: Color3, props: { [string]: any }?): TextLabel
	local l = new("TextLabel", {
		BackgroundTransparency = 1, BorderSizePixel = 0, Text = text, FontFace = font, TextSize = size, TextColor3 = color,
		Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Left,
	}, parent)
	if props then
		for k, v in props do
			(l :: any)[k] = v
		end
	end
	return l
end

-- ---------- Buttons ----------
-- kind: "default" (dark with a line), "primary" (yellow), "ghost" (no background: card tiles, slots)
local buttonState = setmetatable({}, { __mode = "k" })

local function paint(b: TextButton)
	local s = buttonState[b]
	if not s then return end
	local bg = s.bg
	if s.active then bg = C.home
	elseif s.hover and not s.disabled then bg = if s.kind == "primary" then C.primaryHover else (s.hoverBg or C.hover) end
	b.BackgroundColor3 = bg
	b.BackgroundTransparency = if s.kind == "ghost" then 1 elseif s.disabled then 0.4 else 0
	b.TextTransparency = if s.disabled then 0.4 else 0
	if s.stroke then
		s.stroke.Enabled = not s.active
		s.stroke.Transparency = if s.strokeColor then (if s.disabled then 0.6 else 0) else Ui.LINE_T
	end
end

function Ui.button(parent: Instance, text: string, kind: string?, props: { [string]: any }?): TextButton
	kind = kind or "default"
	local primary = kind == "primary"
	local b = new("TextButton", {
		AutoButtonColor = false, BorderSizePixel = 0, Text = text,
		FontFace = if primary then Ui.TEKO else Ui.BARLOW_SEMI, TextSize = if primary then 26 else 16,
		TextColor3 = if primary then C.primaryText else C.chalk,
		BackgroundColor3 = if primary then C.led else C.stand2, Size = UDim2.fromOffset(100, if primary then 52 else 44),
	}, parent)
	Ui.corner(b, 10)
	local s = { kind = kind, bg = b.BackgroundColor3, hover = false, disabled = false, active = false }
	if not primary and kind ~= "ghost" then s.stroke = Ui.border(b) end
	buttonState[b] = s
	if props then
		for k, v in props do
			(b :: any)[k] = v
		end
	end
	s.bg = b.BackgroundColor3
	b.MouseEnter:Connect(function() s.hover = true; paint(b) end)
	b.MouseLeave:Connect(function() s.hover = false; paint(b) end)
	paint(b)
	return b
end

function Ui.setDisabled(b: TextButton, disabled: boolean)
	local s = buttonState[b]
	if s then s.disabled = disabled end
	b.Active = not disabled
	b.AutoButtonColor = false
	paint(b)
end
function Ui.isDisabled(b: TextButton): boolean
	local s = buttonState[b]
	return s ~= nil and s.disabled
end

-- Blue "pressed" look: difficulty, formation and filter buttons
function Ui.setActive(b: TextButton, active: boolean)
	local s = buttonState[b]
	if s then s.active = active end
	paint(b)
end

-- A coloured outline and text: Equip best, Buy, Reset club
function Ui.outline(b: TextButton, color: Color3, textColor: Color3?)
	local s = buttonState[b]
	if s and s.stroke then
		s.stroke.Color = color
		s.strokeColor = color
	end
	b.TextColor3 = textColor or color
	paint(b)
end
function Ui.setBackground(b: TextButton, color: Color3)
	local s = buttonState[b]
	if s then s.bg = color end
	paint(b)
end

-- Clicks on a disabled button do nothing
function Ui.onClick(b: TextButton, fn: () -> ())
	b.Activated:Connect(function()
		if not Ui.isDisabled(b) then fn() end
	end)
end

-- A dashed border (style.css .hostbox): w x h box, dashes along each side
function Ui.dashed(parent: Instance, w: number, h: number, color: Color3, radius: number)
	local holder = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Name = "Dashes" }, parent)
	local dash, gap = 6, 4
	local function run(len: number, horizontal: boolean, fixed: number)
		local start = radius
		local span = len - 2 * radius
		local count = math.max(1, math.floor((span + gap) / (dash + gap)))
		local used = count * dash + (count - 1) * gap
		local x = start + (span - used) / 2
		for _ = 1, count do
			if horizontal then
				Ui.frame(holder, x, fixed, dash, 1, color)
			else
				Ui.frame(holder, fixed, x, 1, dash, color)
			end
			x += dash + gap
		end
	end
	run(w, true, 0)
	run(w, true, h - 1)
	run(h, false, 0)
	run(h, false, w - 1)
	-- Rounded corners: a few dots on each
	for _, c in { { radius, radius, -1, -1 }, { w - radius, radius, 1, -1 }, { radius, h - radius, -1, 1 }, { w - radius, h - radius, 1, 1 } } do
		local a = math.pi / 4
		local cx, cy = c[1] + c[3] * math.cos(a) * radius, c[2] + c[4] * math.sin(a) * radius
		Ui.frame(holder, cx - 1, cy - 1, 2, 2, color)
	end
	return holder
end

-- ---------- Little animations ----------
-- Runs fn(k) for k from 0 to 1 over secs, every frame
local RunService = game:GetService("RunService")
function Ui.tween(secs: number, fn: (number) -> (), done: (() -> ())?)
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local k = math.min(1, (os.clock() - t0) / secs)
		fn(k)
		if k >= 1 then
			conn:Disconnect()
			if done then done() end
		end
	end)
	fn(0)
	return conn
end
function Ui.easeOut(k: number): number
	return 1 - (1 - k) ^ 3
end

-- ---------- Toast (style.css #toast): a message at the bottom of the screen ----------
local toastBox, toastText, toastStroke, toastScale
local toastSerial = 0
function Ui.initToast(screenRoot: Instance)
	toastBox = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -24), Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY, BackgroundColor3 = hex("#1d2a22"), BorderSizePixel = 0, Visible = false, ZIndex = 60,
	}, screenRoot)
	Ui.corner(toastBox, 12)
	toastStroke = Ui.border(toastBox)
	Ui.pad(toastBox, 12, 18)
	toastScale = new("UIScale", {}, toastBox)
	toastText = Ui.text(toastBox, "", Ui.BARLOW_SEMI, 15, C.chalk, {
		Size = UDim2.fromOffset(0, 0), AutomaticSize = Enum.AutomaticSize.XY, TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 60,
	})
	new("UISizeConstraint", { MaxSize = Vector2.new(484, math.huge) }, toastText)
end

function Ui.toast(text: string, good: boolean?)
	if not toastBox then return end
	toastSerial += 1
	local mine = toastSerial
	toastText.Text = text
	toastStroke.Color = if good then C.led else C.chalk
	toastStroke.Transparency = if good then 0 else Ui.LINE_T
	toastBox.Visible = true
	Ui.tween(0.25, function(k) toastScale.Scale = 0.6 + 0.4 * Ui.easeOut(k) end)
	task.delay(3.6, function()
		if toastSerial == mine then toastBox.Visible = false end
	end)
end

return Ui
