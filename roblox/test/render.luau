-- Turns a Roblox screen (a tree of Lune GUI objects) into an HTML page, so a browser can show roughly how
-- it looks in Roblox: frames, text, corners, outlines, gradients, list and grid layouts, scaling.
-- Only for checking the layout against the browser game; Roblox itself draws a little differently.

local roblox = require("@lune/roblox")

local function rgba(c, t)
	return string.format("rgba(%d,%d,%d,%.3f)", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5), 1 - (t or 0))
end
local function esc(s)
	return (string.gsub(string.gsub(string.gsub(s, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
end
local function child(o, class)
	for _, c in o:GetChildren() do
		if c.ClassName == class then return c end
	end
	return nil
end

local FAMILY = { Oswald = "'Oswald'", Roboto = "'Roboto'", Gotham = "'Montserrat'", GothamSSm = "'Montserrat'" }
local function fontCss(f, size)
	local fam = string.match(f.Family, "families/([%w]+)%.json") or "Roboto"
	local weight = f.Weight.Value
	local style = if f.Style == roblox.Enum.FontStyle.Italic then "italic" else "normal"
	return string.format("font: %s %d %spx/1 %s, sans-serif;", style, weight, tostring(size), FAMILY[fam] or "sans-serif")
end

local function gradientCss(g, bg, bgT)
	local stops = {}
	local cs = g.Color.Keypoints
	local ts = g.Transparency.Keypoints
	-- Sample both sequences at every keypoint
	local times = {}
	for _, k in cs do times[k.Time] = true end
	for _, k in ts do times[k.Time] = true end
	local list = {}
	for t in times do table.insert(list, t) end
	table.sort(list)
	local function sampleColor(t)
		for i = 1, #cs - 1 do
			local a, b = cs[i], cs[i + 1]
			if t >= a.Time and t <= b.Time then
				local k = if b.Time > a.Time then (t - a.Time) / (b.Time - a.Time) else 0
				return a.Value:Lerp(b.Value, k)
			end
		end
		return cs[#cs].Value
	end
	local function sampleT(t)
		for i = 1, #ts - 1 do
			local a, b = ts[i], ts[i + 1]
			if t >= a.Time and t <= b.Time then
				local k = if b.Time > a.Time then (t - a.Time) / (b.Time - a.Time) else 0
				return a.Value + (b.Value - a.Value) * k
			end
		end
		return ts[#ts].Value
	end
	for _, t in list do
		local c = sampleColor(t)
		-- Roblox multiplies the gradient by the background colour
		local m = roblox.Color3.new(c.R * bg.R, c.G * bg.G, c.B * bg.B)
		local tr = 1 - (1 - sampleT(t)) * (1 - bgT)
		table.insert(stops, string.format("%s %.1f%%", rgba(m, tr), t * 100))
	end
	return string.format("background: linear-gradient(%.1fdeg, %s);", 90 + g.Rotation, table.concat(stops, ", "))
end

local function udim(u, size)
	return u.Scale * size + u.Offset
end

local render

-- One GUI object as an absolutely placed div inside a parent w x h (or a flex item when laid out)
local function objectHtml(o, pw, ph, inLayout, out)
	if not o:IsA("GuiObject") or not o.Visible then return end
	local w, h = udim(o.Size.X, pw), udim(o.Size.Y, ph)
	local arc = child(o, "UIAspectRatioConstraint")
	if arc then
		local r = arc.AspectRatio
		if w / h > r then w = h * r else h = w / r end
	end
	local auto = o.AutomaticSize
	local autoX = auto == roblox.Enum.AutomaticSize.X or auto == roblox.Enum.AutomaticSize.XY
	local autoY = auto == roblox.Enum.AutomaticSize.Y or auto == roblox.Enum.AutomaticSize.XY
	local css = {}
	local ax, ay = o.AnchorPoint.X, o.AnchorPoint.Y
	if inLayout then
		table.insert(css, if child(o, "UIFlexItem") then "position: relative; flex: 1 1 0;" else "position: relative; flex: none;")
	else
		local x, y = udim(o.Position.X, pw), udim(o.Position.Y, ph)
		table.insert(css, string.format("position: absolute; left: %.2fpx; top: %.2fpx;", x, y))
		if ax ~= 0 or ay ~= 0 then table.insert(css, string.format("translate: %.1f%% %.1f%%;", -ax * 100, -ay * 100)) end
	end
	local sc = child(o, "UISizeConstraint")
	table.insert(css, if autoX then string.format("width: max-content; min-width: %.2fpx;", math.max(w, sc and sc.MinSize.X or 0)) else string.format("width: %.2fpx;", w))
	if autoX and sc and sc.MaxSize.X < 1e6 then table.insert(css, string.format("max-width: %.2fpx;", sc.MaxSize.X)) end
	table.insert(css, if autoY then string.format("height: max-content; min-height: %.2fpx;", h) else string.format("height: %.2fpx;", h))
	table.insert(css, "box-sizing: border-box;")
	-- Background
	local bgT = o.BackgroundTransparency
	local grad = child(o, "UIGradient")
	if o:IsA("CanvasGroup") then table.insert(css, string.format("opacity: %.3f;", 1 - o.GroupTransparency)) end
	if bgT < 1 then
		if grad and grad.Enabled then
			table.insert(css, gradientCss(grad, o.BackgroundColor3, bgT))
		else
			table.insert(css, "background: " .. rgba(o.BackgroundColor3, bgT) .. ";")
		end
	end
	local cr = child(o, "UICorner")
	if cr then
		local r = cr.CornerRadius.Scale * math.min(w, h) + cr.CornerRadius.Offset
		table.insert(css, string.format("border-radius: %.1fpx;", r))
	end
	if o.ClipsDescendants or o:IsA("ScrollingFrame") or o:IsA("CanvasGroup") then table.insert(css, "overflow: hidden;") end
	if o.Rotation ~= 0 then table.insert(css, string.format("rotate: %.2fdeg;", o.Rotation)) end
	local scale = child(o, "UIScale")
	if scale and scale.Scale ~= 1 then
		table.insert(css, string.format("scale: %.4f; transform-origin: %.0f%% %.0f%%;", scale.Scale, ax * 100, ay * 100))
	end
	local isText = o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox")
	local strokeHtml = ""
	for _, s in o:GetChildren() do
		if s.ClassName == "UIStroke" and s.Enabled then
			if isText and s.ApplyStrokeMode == roblox.Enum.ApplyStrokeMode.Contextual then
				table.insert(css, string.format("-webkit-text-stroke: %.1fpx %s; paint-order: stroke fill;", s.Thickness * 2, rgba(s.Color, s.Transparency)))
			else
				table.insert(css, string.format("box-shadow: 0 0 0 %.1fpx %s;", s.Thickness, rgba(s.Color, s.Transparency)))
			end
		end
	end
	table.insert(css, string.format("z-index: %d;", o.ZIndex))
	-- Padding and children
	local pad = child(o, "UIPadding")
	local pt, pr, pb, pl = 0, 0, 0, 0
	if pad then
		pt, pr, pb, pl = udim(pad.PaddingTop, h), udim(pad.PaddingRight, w), udim(pad.PaddingBottom, h), udim(pad.PaddingLeft, w)
	end
	table.insert(css, string.format("padding: %.1fpx %.1fpx %.1fpx %.1fpx;", pt, pr, pb, pl))
	table.insert(out, string.format('<div data-name="%s" data-class="%s" style="%s">', esc(o.Name), o.ClassName, table.concat(css, " ")))
	local cw, ch = w - pl - pr, h - pt - pb

	if isText then
		local text = o.Text
		local color, tt = o.TextColor3, o.TextTransparency
		if o:IsA("TextBox") and text == "" then text, color = o.PlaceholderText, o.PlaceholderColor3 end
		local xa = ({ Left = "flex-start", Center = "center", Right = "flex-end" })[o.TextXAlignment.Name]
		local ya = ({ Top = "flex-start", Center = "center", Bottom = "flex-end" })[o.TextYAlignment.Name]
		local ta = ({ Left = "left", Center = "center", Right = "right" })[o.TextXAlignment.Name]
		local wrap = if o.TextWrapped then "normal" else "pre"
		local trunc = if o.TextTruncate ~= roblox.Enum.TextTruncate.None then "overflow: hidden; text-overflow: ellipsis;" else ""
		table.insert(out, string.format(
			'<div style="position: %s; inset: 0; display: flex; justify-content: %s; align-items: %s; text-align: %s; %s color: %s; white-space: %s; line-height: %.2f; %s padding: %.1fpx %.1fpx %.1fpx %.1fpx;"><span style="%s max-width: 100%%;">%s</span></div>',
			if autoX or autoY then (if autoY then "relative" else "relative; height: 100%") else "absolute", xa, ya, ta, fontCss(o.FontFace, o.TextSize), rgba(color, tt), wrap,
			o.LineHeight * 1.2, trunc, if autoX or autoY then 0 else pt, if autoX or autoY then 0 else pr, if autoX or autoY then 0 else pb, if autoX or autoY then 0 else pl,
			trunc, string.gsub(esc(text), "\n", "<br>")))
	end

	-- Layouts
	local list = child(o, "UIListLayout")
	local grid = child(o, "UIGridLayout")
	local kids = {}
	for _, c in o:GetChildren() do
		if c:IsA("GuiObject") then table.insert(kids, c) end
	end
	if list or grid then
		local layout = list or grid
		table.sort(kids, function(a, b)
			if layout.SortOrder == roblox.Enum.SortOrder.LayoutOrder and a.LayoutOrder ~= b.LayoutOrder then return a.LayoutOrder < b.LayoutOrder end
			return a.Name < b.Name
		end)
	end
	if list then
		local horiz = list.FillDirection == roblox.Enum.FillDirection.Horizontal
		local gap = udim(list.Padding, if horiz then cw else ch)
		local main = if horiz then ({ Left = "flex-start", Center = "center", Right = "flex-end" })[list.HorizontalAlignment.Name]
			else ({ Top = "flex-start", Center = "center", Bottom = "flex-end" })[list.VerticalAlignment.Name]
		local cross = if horiz then ({ Top = "flex-start", Center = "center", Bottom = "flex-end" })[list.VerticalAlignment.Name]
			else ({ Left = "flex-start", Center = "center", Right = "flex-end" })[list.HorizontalAlignment.Name]
		table.insert(out, string.format('<div style="position: %s; display: flex; flex-direction: %s; flex-wrap: %s; gap: %.1fpx; justify-content: %s; align-items: %s; %s">',
			if autoX or autoY then "relative" else "absolute", if horiz then "row" else "column", if list.Wraps then "wrap" else "nowrap", gap, main, cross,
			if autoX or autoY then "" else string.format("left: %.1fpx; top: %.1fpx; width: %.1fpx; height: %.1fpx;", pl, pt, cw, ch)))
		for _, c in kids do objectHtml(c, cw, ch, true, out) end
		table.insert(out, "</div>")
	elseif grid then
		local cellW, cellH = udim(grid.CellSize.X, cw), udim(grid.CellSize.Y, ch)
		local gx, gy = udim(grid.CellPadding.X, cw), udim(grid.CellPadding.Y, ch)
		table.insert(out, string.format('<div style="position: absolute; left: %.1fpx; top: %.1fpx; width: %.1fpx; display: grid; grid-template-columns: repeat(auto-fill, %.1fpx); grid-auto-rows: %.1fpx; gap: %.1fpx %.1fpx;">',
			pl, pt, cw, cellW, cellH, gy, gx))
		for _, c in kids do
			table.insert(out, string.format('<div style="position: relative; width: %.1fpx; height: %.1fpx;">', cellW, cellH))
			local saved = c.Size
			objectHtml(c, cellW, cellH, false, out)
			table.insert(out, "</div>")
		end
		table.insert(out, "</div>")
	else
		if autoX or autoY then
			-- Automatic size: children take part in the size, like Roblox
			for _, c in kids do objectHtml(c, cw, ch, true, out) end
		else
			table.insert(out, string.format('<div style="position: absolute; left: %.1fpx; top: %.1fpx; width: %.1fpx; height: %.1fpx;">', pl, pt, cw, ch))
			for _, c in kids do objectHtml(c, cw, ch, false, out) end
			table.insert(out, "</div>")
		end
	end
	table.insert(out, "</div>")
end

-- The whole ScreenGui at a screen size of sw x sh
function render(gui, sw, sh)
	local out = {
		"<!DOCTYPE html><html><head><meta charset='utf-8'>",
		"<link href='https://fonts.googleapis.com/css2?family=Oswald:wght@400;500;600;700&family=Roboto:ital,wght@0,400;0,500;0,700;1,400&display=block' rel='stylesheet'>",
		string.format("<style>body{margin:0;width:%dpx;height:%dpx;overflow:hidden;background:#000;position:relative} div{box-sizing:border-box}</style></head><body>", sw, sh),
	}
	local function add(o)
		if o:IsA("ScreenGui") then
			if o.Enabled then
				table.insert(out, string.format('<div data-gui="%s" style="position:absolute;inset:0;z-index:%d">', esc(o.Name), o.DisplayOrder))
				for _, c in o:GetChildren() do objectHtml(c, sw, sh, false, out) end
				table.insert(out, "</div>")
			end
		elseif o:IsA("GuiObject") then
			objectHtml(o, sw, sh, false, out)
		else
			for _, c in o:GetChildren() do add(c) end
		end
	end
	add(gui)
	table.insert(out, "</body></html>")
	return table.concat(out, "\n")
end

return render
