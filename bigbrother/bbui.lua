-- Every window of Big Brother's, drawn by Big Brother itself in its own look (24 Dec: "convert the rest of big
-- brother to this layout/style", the look of Lil Brother: RynthAI's black box and thin lines, in blue).
--
-- The windows are declared as they always were (ui.window, ui.row, ui.button...: C.ui_window hands them here), and
-- laid out by Pyreal's own layout rules (docs/plugins/ui.md, Layout: a cell of 7, a line of 16, a control of 22),
-- so each keeps its size and arrangement; only the drawing is Big Brother's. Their handles work as Pyreal's do
-- (win:get(id).text = ..., win:show(), win:close()), and a click, a change or a choice reaches Big Brother's
-- handlers as the same ui.clicked, ui.changed and ui.selected events. Hotkeys stay Pyreal's own (they're
-- declared to it as before), and the plugin bar's button opens the main window here.

local C = require("core")
local DR = require("draw")
local IM = require("imm")
local BU = {}

local COL = DR.COL
local CELL, LINE, CTRL, GAP, PAD, ROWH, RIM, SB = 7, 16, 22, 3, 6, 18, 2, 8
local TITLE_H = 28
local BODY_PAD = 8
local FONT = "body"
BU.M = { CELL = CELL, LINE = LINE, CTRL = CTRL }

BU.wins = {}       -- by window id: the window
local by_num = {}  -- by Pyreal's window number
local next_num = 2 -- (1 is Lil Brother's)
local POPUP, TIP = 60, 61
BU.focus = nil     -- { w, node } typed into
local popup = nil  -- { w, node, rect, options, scroll, hover }
local due = {}     -- windows to draw again, by id
local tip = nil    -- { text, x, y }

-- Whether Big Brother draws its own windows (Settings, Extra Settings: Big Brother's own look; and Pyreal able to).
function BU.active()
	return IM.available() and C.S.lil_drawn ~= false and DR.failed == nil
end
function BU.can_type()
	local ok, has = pcall(function() return host.has("ui.immediate.textinput") end)
	return ok and has == true
end

-- ---------------------------------------------------------------- events, to Big Brother's handlers
local function fire(name, e)
	for _, f in ipairs(C.UIH[name] or {}) do
		local ok, err = pcall(f, e)
		if not ok then
			C.info("%s: %s", name, tostring(err))
		end
	end
end
BU.fire = fire

-- ---------------------------------------------------------------- sizes (ui.md's Layout)
local function text_w(s)
	return DR.measure(s, FONT)
end
local function cells(n)
	return n and n * CELL or nil
end
local function has_text(t)
	return t ~= nil and t ~= ""
end
local function label_w(n)
	return has_text(n.text) and (text_w(n.text) + CELL) or 0
end
local CONTAINER = { row = true, column = true, group = true, tabs = true, window = true, page = true }
local FILLS_ROW = { list = true, textbox = true, separator = true, row = true, column = true, group = true, tabs = true }

-- The natural width and height of a node, and its least width.
local size
local W             -- the window being drawn
local function clamp_w(n, w, least)
	if n.width ~= nil and not CONTAINER[n.kind] then
		w = cells(n.width)
		least = math.min(least, w)
	end
	if n.min_width then
		w, least = math.max(w, cells(n.min_width)), math.max(least, cells(n.min_width))
	end
	if n.max_width then
		w, least = math.min(w, cells(n.max_width)), math.min(least, cells(n.max_width))
	end
	return w, least
end
local function list_rows_shown(n)
	local rows = n.rows or {}
	return n.height or math.max(1, math.min(8, #rows))
end
local function headings(n)
	for _, c in ipairs(n.columns or {}) do
		local t = type(c) == "table" and c.title or c
		if has_text(t) then
			return true
		end
	end
	return false
end
local function cell_text(c)
	if type(c) == "table" then
		return tostring(c.text or "")
	end
	return tostring(c == nil and "" or c)
end
-- (Each column's natural width, kept while the list's rows and columns are the same tables.)
local function natural_cols(n)
	local rows = n.rows or {}
	local k = n._natural
	if k ~= nil and k.rows == rows and k.columns == n.columns and k.n == #rows then
		return k.w
	end
	local out = {}
	for i, c in ipairs(n.columns or {}) do
		local t = type(c) == "table" and c or { title = c }
		local w
		if t.width then
			w = cells(t.width)
		else
			w = text_w(t.title or "")
			for r = 1, math.min(#rows, 200) do
				local row = rows[r]
				local s = row and cell_text(row[i]) or ""
				if #s > 0 then
					w = math.max(w, text_w(s))
				end
				C.breathe(0.4)
			end
			w = math.min(w + CELL, cells(40))
			w = math.max(w, cells(t.min_width or 3))
		end
		out[i] = w
	end
	n._natural = { rows = rows, columns = n.columns, n = #rows, w = out }
	return out
end
local function list_cols(n, inner)
	local cols = {}
	local any_grow = false
	local nat = natural_cols(n)
	for i, c in ipairs(n.columns or {}) do
		local t = type(c) == "table" and c or { title = c }
		local w = nat[i]
		cols[i] = { title = t.title or "", w = w, grow = t.grow, fixed = t.width ~= nil }
		any_grow = any_grow or (t.grow or 0) > 0
	end
	if not any_grow then
		for i = #cols, 1, -1 do
			if not cols[i].fixed then
				cols[i].grow = 1
				break
			end
		end
	end
	if inner ~= nil then
		local used = (#cols - 1) * CELL
		local g = 0
		for _, c in ipairs(cols) do
			used = used + c.w
			g = g + (c.grow or 0)
		end
		local extra = inner - used
		if extra > 0 and g > 0 then
			for _, c in ipairs(cols) do
				c.w = c.w + extra * (c.grow or 0) / g
			end
		elseif extra < 0 then
			local over = 0
			for _, c in ipairs(cols) do
				over = over + math.max(0, c.w - cells(3))
			end
			for _, c in ipairs(cols) do
				if over > 0 then
					c.w = c.w + extra * math.max(0, c.w - cells(3)) / over
				end
			end
		end
	end
	return cols
end
-- (Each node's size is worked out once a drawing: kept for the drawing's pass. A window of a thousand nodes asked
-- each child's size at each level, and the main window's first drawing took 76 ms.)
local pass = 0
-- A switch's words when they run long with an aside in brackets ("Attack vulned monsters first (RynthAI's Vulned
-- monsters first: of those in range...)"): drawn without the aside, all of it in the tooltip. (25 Dec: "clean up all
-- of these big descriptions/walls of text and maybe move them into tool tips".)
BU.SHORT_OVER = 60
function BU.short(text)
	text = tostring(text or "")
	if #text <= BU.SHORT_OVER then
		return text
	end
	local i = string.find(text, " (", 1, true)
	if i == nil or i < 8 then
		return text
	end
	return string.sub(text, 1, i - 1)
end
-- Pages Big Brother paints itself (deck.lua): BU.PAINT[a chart's id](pen, node, x, y, w, h), in all the width there is, and
-- BU.PAINT_H[its id](width) the least height it does with.
BU.PAINT, BU.PAINT_H = {}, {}
-- (Lists that aren't there while they have nothing to show, by id, on a page with a painted part.)
BU.HIDE_EMPTY = {}
local function gone(n)
	return BU.HIDE_EMPTY[n.id or ""] == true and (n.kind == "list" and #(n.rows or {}) == 0 or n.kind == "label" and not has_text(n.text))
end
-- The width a page of the window being drawn has.
local function page_w()
	local s = W ~= nil and W.spec or nil
	local saved = W ~= nil and C.S.win_pos and C.S.win_pos[W.id] or nil
	local ww = s ~= nil and s.resizable and saved and tonumber(saved.w) or s ~= nil and s.width and cells(s.width) or 742
	return math.min(ww, IM.screen.width - 20) - 2 * BODY_PAD - SB - GAP
end
local raw_size
function size(n)
	if n._szp == pass then
		return n._sw, n._sh, n._sl
	end
	C.breathe(0.3)
	local w, h, least = raw_size(n)
	n._szp, n._sw, n._sh, n._sl = pass, w, h, least
	return w, h, least
end
function raw_size(n)
	local k = n.kind
	local w, h, least
	if gone(n) then
		return 0, 0, 0
	elseif k == "chart" and BU.PAINT[n.id or ""] ~= nil then
		return 160, BU.PAINT_H[n.id](page_w()), 160
	end
	if k == "label" then
		local lines = 1
		w = 0
		for part in string.gmatch(tostring(n.text or "") .. "\n", "(.-)\n") do
			w = math.max(w, text_w(part))
			lines = lines + 1
		end
		lines = lines - 1
		w, h = w + CELL / 2, LINE * math.max(1, lines)
		least = w
	elseif k == "button" then
		w = math.max(text_w(n.text or "") + CTRL + 2 * GAP, cells(3))
		h, least = CTRL, w
	elseif k == "toggle" then
		w = 12 + 2 * GAP + text_w(BU.short(n.text)) + CELL / 2
		h, least = CTRL, w
	elseif k == "meter" then
		w, h = cells(20), 14
		least = cells(6)
	elseif k == "number" then
		w, h = label_w(n) + cells(14), CTRL
		least = w
	elseif k == "choice" then
		local most = text_w(n.value or "")
		for i, o in ipairs(n.options or {}) do
			if i > 300 then
				break
			end
			most = math.max(most, text_w(o))
		end
		w = label_w(n) + math.max(cells(8), math.min(most, cells(40)) + cells(2) + CTRL)
		h, least = CTRL, label_w(n) + cells(8)
	elseif k == "input" then
		w, h = label_w(n) + cells(20), CTRL
		least = label_w(n) + cells(6)
		if n.width then
			w = label_w(n) + cells(n.width)
			least = w
		end
		return w, h, least
	elseif k == "slider" then
		w, h = label_w(n) + cells(27), CTRL
		least = label_w(n) + cells(12)
	elseif k == "textbox" then
		w = cells(30)
		h = (n.height or 4) * LINE + 8
		least = cells(10)
	elseif k == "list" then
		local cols = list_cols(n)
		w = 2 * RIM + 2 * GAP + math.max(0, #cols - 1) * CELL
		for _, c in ipairs(cols) do
			w = w + c.w
		end
		if #(n.rows or {}) > list_rows_shown(n) then
			w = w + SB + GAP
		end
		w = math.max(w, cells(8))
		h = (headings(n) and (LINE + 2) or 0) + list_rows_shown(n) * ROWH + 2 * RIM
		least = cells(8)
	elseif k == "image" then
		w, h = cells(n.width or 24), (n.height or 12) * LINE
		least = w
	elseif k == "chart" or k == "canvas" then
		w, h = n.width or 160, n.height or 80
		least = w
	elseif k == "separator" then
		w, h, least = 2 * GAP + 1, 2 * GAP + 1, 1
	elseif k == "hotkey" then
		w = text_w(n.text or "") + text_w(n.key or "") + 4 * CELL
		h, least = CTRL, w
	elseif k == "row" then
		local gap = n.gap or 2 * GAP
		w, h, least = 0, 0, 0
		for i, c in ipairs(n.children or {}) do
			local cw, ch, cl = size(c)
			w = w + cw + (i > 1 and gap or 0)
			least = least + cl + (i > 1 and gap or 0)
			h = math.max(h, ch)
		end
	elseif k == "tabs" then
		-- (Asks for its row of tabs and at most three lines of its page: its page scrolls under the tabs, and the
		-- tabs take the room their column has; ui.md.)
		local tw = 0
		for _, g in ipairs(n.children or {}) do
			tw = tw + math.max(44, DR.measure(string.upper(g.title or ""), "title", 0.8) + 18)
		end
		w, h, least = tw, CTRL + GAP + 2, 0
		local sel = n.children and n.children[n.selected or 1]
		if sel ~= nil then
			local pw, ph, pl = size({ kind = "page", children = sel.children, gap = sel.gap })
			w, h, least = math.max(w, pw), h + math.min(ph, 3 * LINE), pl
		end
	else -- column, group, window, page
		local gap = n.gap or GAP
		w, h, least = 0, 0, 0
		for i, c in ipairs(n.children or {}) do
			local cw, ch, cl = size(c)
			w = math.max(w, cw)
			least = math.max(least, cl)
			h = h + ch + (i > 1 and gap or 0)
		end
		if k == "group" then
			local tw = has_text(n.title) and (DR.measure(string.upper(n.title), "title", 1.2) + CELL) or 0
			w = math.max(w, tw) + 2 * PAD + 2
			least = math.max(least, tw) + 2 * PAD + 2
			h = h + 2 * PAD + 2 + (has_text(n.title) and (LINE + 2) or 0)
		end
	end
	w, least = clamp_w(n, w, least or w)
	if n.min_height then
		h = math.max(h, n.min_height * LINE)
	end
	if n.max_height then
		h = math.min(h, n.max_height * LINE)
	end
	return w, h, math.min(least or w, w)
end
BU.size = size

-- Whether a node takes room down its column (a list or text box that grows, or a container holding one).
local function grows_down(n)
	if gone(n) then
		return nil
	elseif n.kind == "chart" and BU.PAINT[n.id or ""] ~= nil then
		return 1
	end
	if (n.kind == "list" or n.kind == "textbox") and (n.grow or 0) > 0 then
		return n.grow
	end
	if n._autogrow then
		return 1
	end
	if CONTAINER[n.kind] and n.kind ~= "tabs" then
		local best = 0
		for _, c in ipairs(n.children or {}) do
			best = math.max(best, grows_down(c) or 0)
		end
		return best > 0 and best or nil
	end
	if n.kind == "tabs" then
		return n.grow or 1
	end
	return nil
end
-- Where no node says grow, the last list or text box grows (ui.md).
local function mark_autogrow(children)
	local any, last = false, nil
	local function walk(list)
		for _, c in ipairs(list or {}) do
			if (c.grow or 0) > 0 and (c.kind == "list" or c.kind == "textbox" or c.kind == "tabs") then
				any = true
			end
			if c.kind == "list" or c.kind == "textbox" then
				last = c
			end
			if CONTAINER[c.kind] and c.kind ~= "tabs" then
				walk(c.children)
			end
		end
	end
	walk(children)
	if not any and last ~= nil then
		last._autogrow = true
	end
end

-- ---------------------------------------------------------------- drawing a window
local cv            -- the canvas being drawn into
local clips = {}
local function push_clip(l, t, r, b)
	local cur = clips[#clips]
	if cur ~= nil then
		l, t, r, b = math.max(l, cur[1]), math.max(t, cur[2]), math.min(r, cur[3]), math.min(b, cur[4])
	end
	clips[#clips + 1] = { l, t, math.max(l, r), math.max(t, b) }
	cv:clip(l, t, math.max(l, r), math.max(t, b))
end
local function pop_clip()
	clips[#clips] = nil
	local cur = clips[#clips]
	if cur ~= nil then
		cv:clip(cur[1], cur[2], cur[3], cur[4])
	end
end
-- A place for the pointer, where it can be seen.
local function hit(x, y, w, h, node, what, extra)
	local cl = clips[#clips]
	if cl ~= nil then
		local l, t = math.max(x, cl[1]), math.max(y, cl[2])
		local r, b = math.min(x + w, cl[3]), math.min(y + h, cl[4])
		if r <= l or b <= t then
			return
		end
		x, y, w, h = l, t, r - l, b - t
	end
	W.building[#W.building + 1] = { x = x, y = y, w = w, h = h, node = node, what = what, extra = extra }
end
local function is_hover(node, what, extra)
	local h = W.hover
	return h ~= nil and h.node == node and h.what == what and (extra == nil or h.extra == extra)
end
local function is_pressed(node, what, extra)
	local p = W.pressed
	return p ~= nil and p.node == node and p.what == what and (extra == nil or p.extra == extra)
end
local function enabled(n)
	return n.enabled ~= false
end
local function mid_y(y, h, font)
	return y + math.floor((h - DR.line_h(font or FONT)) / 2)
end
local function ctrl_label(n, x, y, w, h, lw)
	if has_text(n.text) then
		cv:text(x, mid_y(y, h), DR.fit(n.text, FONT, lw - CELL), FONT, enabled(n) and COL.text or COL.faint)
		return lw
	end
	return 0
end
local function box(x, y, w, h, n, what, focused)
	local hov = is_hover(n, what) and enabled(n)
	cv:rect(x, y, w, h, COL.field)
	cv:outline(x, y, w, h, focused and COL.blue or (hov and COL.line_hi or COL.line))
end

local place

local function draw_button(n, x, y, w, h)
	local on = enabled(n)
	local bgc = (is_pressed(n, "button") and on) and COL.press or ((is_hover(n, "button") and on) and COL.hover or COL.btn)
	cv:rect(x, y, w, h, bgc)
	local ring = n.color and DR.color(n.color) or nil
	cv:outline(x, y, w, h, ring or ((is_hover(n, "button") and on) and COL.line_hi or COL.line))
	local t = DR.fit(n.text or "", FONT, w - 2 * GAP)
	cv:text_center(x + w / 2, mid_y(y, h), t, FONT, on and COL.text or COL.faint)
	if on then
		hit(x, y, w, h, n, "button")
	end
end
local function draw_toggle(n, x, y, w, h)
	local on = n.value == true
	local by = y + math.floor((h - 12) / 2)
	local hov = is_hover(n, "toggle") and enabled(n)
	cv:rect(x, by, 12, 12, COL.field)
	cv:outline(x, by, 12, 12, on and COL.blue or (hov and COL.line_hi or COL.line))
	if on then
		cv:rect(x + 3, by + 3, 6, 6, COL.blue)
	end
	local accent = n.color and DR.color(n.color) or nil
	local tc = not enabled(n) and COL.faint or (on and accent) or (hov and COL.text or COL.text)
	local words = BU.short(n.text)
	local shown = DR.fit(words, FONT, w - 12 - 2 * GAP)
	-- (Shortened or cut: the whole of it in its tooltip.)
	n._cut = (shown ~= tostring(n.text or "")) and tostring(n.text) or nil
	cv:text(x + 12 + 2 * GAP, mid_y(y, h), shown, FONT, tc)
	hit(x, y, w, h, n, "toggle")
end
local function draw_meter(n, x, y, w, h)
	local style = { health = COL.health, stamina = COL.stamina, mana = COL.mana }
	local c = style[n.style or ""] or COL.blue
	cv:rect(x, y, w, h, COL.bar_bg)
	local mx = tonumber(n.max) or 0
	local f = mx > 0 and math.max(0, math.min(1, (tonumber(n.value) or 0) / mx)) or 0
	if f > 0 then
		cv:rect(x, y, math.floor(w * f + 0.5), h, c)
	end
	cv:outline(x, y, w, h, COL.line)
	if has_text(n.text) then
		cv:text_center(x + w / 2, mid_y(y, h, "mono"), DR.fit(n.text, "mono", w - 4, 0.3), "mono", COL.text, 0.3)
	end
end
local function draw_choice(n, x, y, w, h)
	local lw = BU.label_room(n, w, cells(10))
	ctrl_label(n, x, y, w, h, lw)
	local bx, bw = x + lw, w - lw
	local open = popup ~= nil and popup.node == n
	box(bx, y, bw, h, n, "choice", open)
	cv:text(bx + 6, mid_y(y, h), DR.fit(tostring(n.value or ""), FONT, bw - 26), FONT, enabled(n) and COL.text or COL.faint)
	cv:text_right(bx + bw - 6, mid_y(y, h, "icon") - 1, "▾", "icon", open and COL.blue or COL.dim)
	if enabled(n) then
		hit(bx, y, bw, h, n, "choice")
	end
	n._box = { bx, y, bw, h }
end
local function draw_input(n, x, y, w, h)
	local lw = BU.label_room(n, w, cells(6))
	ctrl_label(n, x, y, w, h, lw)
	local bx, bw = x + lw, w - lw
	local focused = BU.focus ~= nil and BU.focus.node == n
	box(bx, y, bw, h, n, "input", focused)
	local v = tostring(n.value or "")
	push_clip(bx + 2, y, bx + bw - 2, y + h)
	if v == "" and not focused and has_text(n.placeholder) then
		cv:text(bx + 6, mid_y(y, h), n.placeholder, FONT, COL.faint)
	else
		-- (Scrolled so the caret is in sight.)
		local caret = focused and (BU.focus.caret or #v) or #v
		local before = DR.measure(string.sub(v, 1, caret), FONT)
		local shift = math.max(0, before - (bw - 14))
		cv:text(bx + 6 - shift, mid_y(y, h), v, FONT, enabled(n) and COL.text or COL.faint)
		if focused and (math.floor(os.clock() * 2) % 2 == 0 or BU.focus.typed_at and os.clock() - BU.focus.typed_at < 0.6) then
			cv:rect(bx + 6 - shift + before, y + 4, 1, h - 8, COL.blue)
		end
	end
	pop_clip()
	if enabled(n) then
		hit(bx, y, bw, h, n, "input")
	end
end
local function draw_number(n, x, y, w, h)
	local lw = BU.label_room(n, w, cells(12))
	ctrl_label(n, x, y, w, h, lw)
	local bx, bw = x + lw, w - lw
	local bw2 = CTRL
	local dn = { kind = "button", text = "-", enabled = n.enabled }
	box(bx, y, bw, h, n, "number")
	cv:text_center(bx + bw / 2, mid_y(y, h), tostring(n.value or ""), FONT, COL.text)
	cv:text_center(bx + bw2 / 2, mid_y(y, h), "-", FONT, is_hover(n, "num_dn") and COL.blue or COL.dim)
	cv:text_center(bx + bw - bw2 / 2, mid_y(y, h), "+", FONT, is_hover(n, "num_up") and COL.blue or COL.dim)
	cv:rect(bx + bw2, y + 4, 1, h - 8, COL.line)
	cv:rect(bx + bw - bw2, y + 4, 1, h - 8, COL.line)
	if enabled(n) then
		hit(bx, y, bw2, h, n, "num_dn")
		hit(bx + bw - bw2, y, bw2, h, n, "num_up")
	end
	local _ = dn
end
local function slider_frac(n)
	local lo, hi = tonumber(n.min) or 0, tonumber(n.max) or 1
	if hi <= lo then
		return 0
	end
	return math.max(0, math.min(1, ((tonumber(n.value) or lo) - lo) / (hi - lo)))
end
local function draw_slider(n, x, y, w, h)
	local lw = BU.label_room(n, w, cells(22))
	ctrl_label(n, x, y, w, h, lw)
	local vw = cells(7)
	-- (25 Dec: − and + either side, a step each, as the number boxes have.)
	local aw = 18
	local ax, bx2 = x + lw, x + w - vw - aw
	for _, a in ipairs({ { ax, "-", "sl_dn" }, { bx2, "+", "sl_up" } }) do
		local hv = is_hover(n, a[3])
		cv:rect(a[1], y + 3, aw - 2, h - 6, hv and COL.hover or COL.btn)
		cv:outline(a[1], y + 3, aw - 2, h - 6, hv and COL.blue or COL.line)
		cv:text_center(a[1] + (aw - 2) / 2, mid_y(y, h), a[2], FONT, enabled(n) and (hv and COL.blue or COL.text) or COL.faint)
		if enabled(n) then
			hit(a[1], y, aw - 2, h, n, a[3])
		end
	end
	local tx, tw = x + lw + aw + 4, w - lw - vw - 2 * aw - 8
	local cy = y + math.floor(h / 2)
	cv:rect(tx, cy - 1, tw, 3, COL.bar_bg)
	local f = slider_frac(n)
	cv:rect(tx, cy - 1, math.floor(tw * f), 3, enabled(n) and COL.blue or COL.faint)
	local kx = tx + math.floor((tw - 10) * f)
	local hov = is_hover(n, "slider") or (W.drag and W.drag.node == n)
	cv:rect(kx, cy - 6, 10, 12, hov and COL.blue or COL.btn)
	cv:outline(kx, cy - 6, 10, 12, hov and COL.blue or COL.line_hi)
	local v = tonumber(n.value)
	local vs = v == nil and tostring(n.value or "") or (v == math.floor(v) and string.format("%d", v) or string.format("%.2f", v))
	cv:text_right(x + w - 2, mid_y(y, h, "mono"), vs, "mono", COL.text, 0.3)
	n._track = { tx, tw }
	if enabled(n) then
		hit(tx - 4, y, tw + 8, h, n, "slider")
	end
end
local function draw_list(n, x, y, w, h)
	local rows = n.rows or {}
	cv:rect(x, y, w, h, COL.field)
	cv:outline(x, y, w, h, COL.line)
	local head = headings(n) and (LINE + 2) or 0
	local shown = math.max(1, math.floor((h - head - 2 * RIM) / ROWH))
	local scroll_room = #rows > shown and (SB + GAP) or 0
	local inner = w - 2 * RIM - 2 * GAP - scroll_room
	local cols = list_cols(n, inner)
	local cx0 = x + RIM + GAP
	if head > 0 then
		local cx = cx0
		for _, c in ipairs(cols) do
			cv:text(cx, y + RIM + 1, DR.fit(string.upper(c.title), "title", c.w, 0.8), "title", COL.dim, 0.8)
			cx = cx + c.w + CELL
		end
		cv:rect(x + 1, y + RIM + head - 1, w - 2, 1, COL.line)
	end
	local top = math.max(0, math.min(n._scroll or 0, #rows - shown))
	n._scroll = top
	local ry0 = y + RIM + head
	push_clip(x + 1, ry0, x + w - 1, y + h - 1)
	for i = top + 1, math.min(#rows, top + shown + 1) do
		local r = rows[i]
		local ry = ry0 + (i - top - 1) * ROWH
		local sel = n.selected == i
		if sel then
			cv:rect(x + 1, ry, w - 2 - scroll_room, ROWH, COL.select)
			cv:rect(x + 1, ry, 2, ROWH, COL.blue)
		elseif is_hover(n, "row", i) then
			cv:rect(x + 1, ry, w - 2 - scroll_room, ROWH, COL.hover)
		elseif i % 2 == 0 then
			cv:rect(x + 1, ry, w - 2 - scroll_room, ROWH, COL.stripe)
		end
		local rc = nil
		for _, c in ipairs(type(r) == "table" and r or {}) do
			if type(c) == "table" and c.color then
				rc = DR.color(c.color)
				break
			end
		end
		local cx = cx0
		for j, c in ipairs(cols) do
			local s = cell_text(type(r) == "table" and r[j] or (j == 1 and r or nil))
			if s ~= "" then
				cv:text(cx, ry + math.floor((ROWH - DR.line_h(FONT)) / 2), DR.fit(s, FONT, c.w), FONT, rc or COL.text)
			end
			cx = cx + c.w + CELL
			C.breathe(0.2)
		end
		hit(x + 1, ry, w - 2 - scroll_room, ROWH, n, "row", i)
	end
	pop_clip()
	if #rows > shown then
		BU.scrollbar(n, x + w - RIM - SB, ry0, SB, h - head - 2 * RIM, top, shown, #rows, "list")
	end
	n._shown = shown
end
local function draw_textbox(n, x, y, w, h)
	local focused = BU.focus ~= nil and BU.focus.node == n
	box(x, y, w, h, n, "textbox", focused)
	local lines = {}
	for part in string.gmatch(tostring(n.value or "") .. "\n", "(.-)\n") do
		lines[#lines + 1] = part
	end
	local shown = math.max(1, math.floor((h - 8) / LINE))
	local room = #lines > shown and (SB + GAP) or 0
	local top = n._scroll
	if top == nil or (focused and BU.focus.follow) then
		top = n.editable and math.max(0, #lines - shown) or 0
	end
	top = math.max(0, math.min(top, #lines - shown))
	n._scroll = top
	push_clip(x + 2, y + 2, x + w - 2 - room, y + h - 2)
	for i = top + 1, math.min(#lines, top + shown) do
		cv:text(x + 6, y + 4 + (i - top - 1) * LINE, lines[i], FONT, COL.text)
	end
	if focused then
		local last = lines[#lines] or ""
		local ly = y + 4 + (#lines - top - 1) * LINE
		cv:rect(x + 6 + DR.measure(last, FONT), ly + 1, 1, LINE - 2, COL.blue)
	end
	pop_clip()
	if #lines > shown then
		BU.scrollbar(n, x + w - 2 - SB, y + 2, SB, h - 4, top, shown, #lines, "text")
	end
	n._shown = shown
	hit(x, y, w - room, h, n, "textbox")
end
-- A figure over time, with its scale and the clock: what BU.CHARTS[its id]() answers, { t0, t1, points = { { t, v } },
-- average, words(v), clock(t) }. The point under the pointer is read out. (2 Jan 00:24: "some sort of measurement on it like
-- time stamps... and is there any way we can make graph look a bit better and easier to read?")
BU.CHARTS = {}
-- The step between the lines across: a round figure, `most` of them at most.
function BU.round_step(top, most)
	local raw = math.max(1, top) / most
	local p = 10 ^ math.floor(math.log10(raw))
	for _, m in ipairs({ 1, 2, 2.5, 5, 10 }) do
		if m * p >= raw then
			return m * p
		end
	end
	return 10 * p
end
local function with_alpha(c, a)
	return { c[1], c[2], c[3], a }
end
local function draw_timeline(n, v, x, y, w, h)
	local c = DR.color(n.series and n.series[1] and n.series[1].color, COL.green)
	local left, right, top, foot = x + 58, x + w - 14, y + 12, y + h - LINE - 6
	local gw, gh = right - left, foot - top
	local best = 0
	for _, p in ipairs(v.points) do
		best = math.max(best, p.v)
	end
	local step = BU.round_step(best, 4)
	local high = math.max(step, math.ceil(best / step - 1e-9) * step)
	local function px(t) return left + gw * math.max(0, math.min(1, (t - v.t0) / math.max(1, v.t1 - v.t0))) end
	local function py(a) return foot - gh * a / high end
	-- The figures up the side, a faint line across at each.
	for a = 0, high + step / 2, step do
		local ly = math.floor(py(a))
		cv:rect(left, ly, gw, 1, a == 0 and COL.line_hi or with_alpha(COL.line, 130))
		cv:text_right(left - 8, ly - LINE / 2, v.words(a), FONT, COL.dim)
	end
	-- The clock along the foot, at round times.
	local room = 92
	for _, t in ipairs(v.ticks(math.max(2, math.floor(gw / room)))) do
		local tx = math.floor(px(t))
		cv:rect(tx, top, 1, gh, with_alpha(COL.line, 90))
		cv:rect(tx, foot, 1, 4, COL.line_hi)
		local words = v.clock(t)
		local tw = DR.measure(words, FONT)
		cv:text(math.max(x + 2, math.min(x + w - tw - 4, tx - tw / 2)), foot + 5, words, FONT, COL.dim)
	end
	-- What happened, and when (v.marks: { t, words, color }): the words where there's room for them.
	local clear = left
	for _, m in ipairs(v.marks or {}) do
		if m.t >= v.t0 and m.t <= v.t1 then
			local mx = math.floor(px(m.t))
			for dy = 0, gh - 1, 8 do
				cv:rect(mx, top + dy, 1, math.min(3, gh - dy), m.color)
			end
			cv:rect(mx - 3, top - 3, 7, 7, m.color)
			local mw = DR.measure(m.words, FONT)
			if mx + 8 >= clear and mx + 8 + mw < right then
				cv:text(mx + 8, top - 6, m.words, FONT, COL.text)
				clear = mx + 16 + mw
			end
		end
	end
	-- The line, and the ground under it; broken where nothing was measured.
	local fill = with_alpha(c, 46)
	for i = 2, #v.points do
		local a, b = v.points[i - 1], v.points[i]
		if not b.gap then
			local x0, x1, y0, y1 = px(a.t), px(b.t), py(a.v), py(b.v)
			if x1 > x0 then
				cv:slope(x0, x1, y0, y1, foot, foot, fill)
				-- (As thick on a steep stretch as on a flat one.)
				local th = math.min(14, 1.2 * math.sqrt(1 + ((y1 - y0) / (x1 - x0)) ^ 2))
				cv:slope(x0, x1, y0 - th, y1 - th, y0 + th, y1 + th, c)
			end
		end
	end
	-- The average, in dashes.
	if (v.average or 0) > 0 and v.average <= high then
		local ay = math.floor(py(v.average))
		for dx = 0, gw - 1, 12 do
			cv:rect(left + dx, ay, math.min(6, gw - dx), 1, COL.amber)
		end
		local words = "average " .. v.words(v.average)
		local ty = ay > top + LINE + 4 and ay - LINE - 3 or ay + 3
		cv:rect(left + 3, ty, DR.measure(words, FONT) + 8, LINE, { 7, 10, 13, 215 })
		cv:text(left + 7, ty, words, FONT, COL.amber)
	end
	local last = v.points[#v.points]
	if last ~= nil then
		cv:rect(px(last.t) - 3, py(last.v) - 3, 6, 6, c)
	end
	-- The one pointed at: when, and how much.
	for i, p in ipairs(v.points) do
		local a = v.points[i - 1] and (px(v.points[i - 1].t) + px(p.t)) / 2 or px(p.t) - 6
		local b = v.points[i + 1] and (px(v.points[i + 1].t) + px(p.t)) / 2 or px(p.t) + 6
		hit(a, top, math.max(1, b - a), gh, n, "point", i)
		if is_hover(n, "point", i) then
			local hx, hy = math.floor(px(p.t)), py(p.v)
			cv:rect(hx, top, 1, gh, COL.text)
			cv:rect(hx - 3, hy - 3, 7, 7, COL.text)
			local words = v.clock(p.t) .. "   " .. v.words(p.v) .. " an hour"
			local tw = DR.measure(words, FONT) + 14
			local bx = hx + 8 + tw > right and hx - 8 - tw or hx + 8
			cv:rect(bx, top + 2, tw, LINE + 6, { 9, 12, 16, 245 })
			cv:outline(bx, top + 2, tw, LINE + 6, COL.line_hi)
			cv:text(bx + 7, top + 5, words, FONT, COL.text)
		end
	end
end
local function draw_chart(n, x, y, w, h)
	local own = n.id ~= nil and BU.CHARTS[n.id] or nil
	local v = own ~= nil and own() or nil
	if v ~= nil and w > 200 and h > 70 then
		cv:rect(x, y, w, h, COL.field)
		cv:outline(x, y, w, h, COL.line)
		if #v.points < 2 then
			cv:text_center(x + w / 2, mid_y(y, h), v.none or "Nothing measured yet", FONT, COL.dim)
		else
			draw_timeline(n, v, x, y, w, h)
		end
		return
	end
	cv:rect(x, y, w, h, COL.field)
	cv:outline(x, y, w, h, COL.line)
	local lo, hi = tonumber(n.min), tonumber(n.max)
	for _, s in ipairs(n.series or {}) do
		for _, v in ipairs(s.values or {}) do
			v = tonumber(v) or 0
			lo, hi = lo and math.min(lo, v) or v, hi and math.max(hi, v) or v
		end
	end
	if lo == nil or hi == nil or hi <= lo then
		hi = (lo or 0) + 1
		lo = lo or 0
	end
	for _, s in ipairs(n.series or {}) do
		local c = DR.color(s.color, COL.blue)
		local vals = s.values or {}
		local nv = #vals
		for i, v in ipairs(vals) do
			local f = ((tonumber(v) or 0) - lo) / (hi - lo)
			local bx = x + 2 + (i - 1) * (w - 4) / math.max(1, nv)
			local bw = math.max(1, (w - 4) / math.max(1, nv) - (n.style == "bar" and 1 or 0))
			if n.style == "bar" then
				local bh = math.floor((h - 4) * f)
				cv:rect(bx, y + h - 2 - bh, bw, bh, c)
			else
				local py = y + h - 3 - math.floor((h - 6) * f)
				cv:rect(bx, py, math.max(1, bw), 2, c)
			end
		end
	end
end
local function draw_hotkey(n, x, y, w, h)
	cv:text(x, mid_y(y, h), n.text or "", FONT, COL.text)
	local k = tostring(n.key or "")
	local kw = DR.measure(k, "mono", 0.3) + 12
	cv:rect(x + w - kw, y + 3, kw, h - 6, COL.field)
	cv:outline(x + w - kw, y + 3, kw, h - 6, COL.line)
	cv:text_center(x + w - kw / 2, mid_y(y, h, "mono"), k, "mono", COL.blue, 0.3)
end

-- A scrollbar: its track, its thumb (dragged, or the track pressed to jump), and the wheel over what it scrolls.
function BU.scrollbar(n, x, y, w, h, top, shown, total, what)
	cv:rect(x, y, w, h, COL.bar_bg)
	local th = math.max(16, h * shown / math.max(1, total))
	local ty = y + (h - th) * top / math.max(1, total - shown)
	local hov = is_hover(n, "thumb_" .. what) or (W.drag and W.drag.node == n and W.drag.what == "thumb")
	cv:rect(x + 1, ty, w - 2, th, hov and COL.blue or COL.line_hi)
	hit(x - 2, y, w + 4, h, n, "thumb_" .. what, { y = y, h = h, th = th, total = total, shown = shown })
end

-- How wide the labels of a column's numbers, choices, inputs and sliders are: the widest of them (ui.md: their
-- boxes start in one place).
function BU.label_room(n, w, box)
	local lw = n._lw or label_w(n)
	-- (Short of room, the label gives way: the box keeps what it needs, the label is cut.)
	if w ~= nil and box ~= nil then
		lw = math.max(0, math.min(lw, w - box))
	end
	return lw
end
local LABELED = { number = true, choice = true, input = true, slider = true }
local function line_up(children)
	local widest = 0
	for _, c in ipairs(children) do
		if LABELED[c.kind] and has_text(c.text) then
			widest = math.max(widest, label_w(c))
		end
	end
	for _, c in ipairs(children) do
		if LABELED[c.kind] then
			c._lw = has_text(c.text) and widest or 0
		end
	end
end

-- The room along a row or column shared (ui.md, Sharing the room).
local function share(sizes, room, grows, leasts, justify)
	local total = 0
	for _, s in ipairs(sizes) do
		total = total + s
	end
	local extra = room - total
	local out = {}
	for i, s in ipairs(sizes) do
		out[i] = s
	end
	local lead = 0
	if extra > 0 then
		local g = 0
		for i = 1, #sizes do
			g = g + (grows[i] or 0)
		end
		if g > 0 then
			for i = 1, #sizes do
				out[i] = out[i] + extra * (grows[i] or 0) / g
			end
		elseif justify == "end" then
			lead = extra
		elseif justify == "center" then
			lead = extra / 2
		elseif justify == "between" and #sizes > 1 then
			return out, 0, extra / (#sizes - 1)
		end
	elseif extra < 0 and leasts ~= nil then
		local over = 0
		for i = 1, #sizes do
			over = over + math.max(0, sizes[i] - (leasts[i] or sizes[i]))
		end
		if over > 0 then
			for i = 1, #sizes do
				local can = math.max(0, sizes[i] - (leasts[i] or sizes[i]))
				out[i] = sizes[i] + math.max(extra, -over) * can / over
			end
		end
	end
	return out, lead, 0
end

local function draw_children_column(n, x, y, w, h)
	local gap = n.gap or GAP
	local kids = n.children or {}
	line_up(kids)
	local hs, grows, leasts = {}, {}, {}
	for i, c in ipairs(kids) do
		local _, ch = size(c)
		hs[i] = ch
		grows[i] = grows_down(c)
		leasts[i] = ch
	end
	local room = h - math.max(0, #kids - 1) * gap
	local out, lead = share(hs, room, grows, nil, n.justify)
	local cy = y + lead
	for i, c in ipairs(kids) do
		local cw = w
		local cx = x
		if BU.PAINT[c.id or ""] ~= nil and c.kind == "chart" then
			cw = w
		elseif c.kind == "image" or c.kind == "chart" or c.kind == "canvas" then
			cw = math.min(w, (size(c)))
		elseif n.align == "start" or n.align == "center" or n.align == "end" then
			local nw = size(c)
			cw = math.min(w, nw)
			if n.align == "center" then
				cx = x + (w - cw) / 2
			elseif n.align == "end" then
				cx = x + w - cw
			end
		end
		local ch = math.floor(out[i] + 0.5)
		local cl = clips[#clips]
		-- (Only what can be seen is drawn.)
		if cl == nil or (cy < cl[4] and cy + ch > cl[2]) then
			place(c, math.floor(cx), math.floor(cy), math.floor(cw), ch)
		end
		cy = cy + out[i] + gap
	end
end

-- A column whose nodes are taller than its room: scrolled (the wheel, its scrollbar), the scrollbar at its right.
local function scrolled_column(n, holder, x, y, w, h)
	local _, nh = size({ kind = "column", children = n.children, gap = n.gap })
	if nh <= h then
		holder._scroll = 0
		draw_children_column(n, x, y, w, h)
		return false
	end
	local inner_w = w - SB - GAP
	local top = math.max(0, math.min(holder._scroll or 0, nh - h))
	holder._scroll = top
	-- (The page's own place for the wheel first: what's on it is found before it.)
	hit(x, y, inner_w, h, holder, "page_area")
	push_clip(x, y, x + inner_w + 2, y + h)
	draw_children_column(n, x, y - top, inner_w, nh)
	pop_clip()
	BU.scrollbar(holder, x + w - SB, y, SB, h, top, h, nh, "page")
	holder._page = { h = h, total = nh }
	return true
end

local function draw_tabs(n, x, y, w, h)
	local pages = n.children or {}
	local sel = math.max(1, math.min(#pages, n.selected or 1))
	local tx = x
	local widths, total = {}, 0
	for i, g in ipairs(pages) do
		widths[i] = math.max(44, DR.measure(string.upper(g.title or ""), "title", 0.8) + 18)
		total = total + widths[i]
	end
	local scale = total > w and w / total or 1
	for i, g in ipairs(pages) do
		local tw = math.floor(widths[i] * scale)
		local on = i == sel
		local hov = is_hover(n, "tab", i)
		if on then
			cv:rect(tx, y, tw, CTRL, COL.panel)
			cv:rect(tx, y + CTRL - 2, tw, 2, COL.blue)
		elseif hov then
			cv:rect(tx, y, tw, CTRL, COL.hover)
		end
		local t = DR.fit(string.upper(g.title or ""), "title", tw - 6, 0.8)
		cv:text_center(tx + tw / 2, mid_y(y, CTRL, "title"), t, "title", on and COL.text or (hov and COL.text or COL.dim), 0.8)
		hit(tx, y, tw, CTRL, n, "tab", i)
		tx = tx + tw
	end
	cv:rect(x, y + CTRL, w, 1, COL.line)
	local page = pages[sel]
	if page ~= nil then
		mark_autogrow(page.children)
		local py = y + CTRL + GAP + 2
		local ph = h - (CTRL + GAP + 2)
		page._tabs = n
		scrolled_column(page, page, x, py, w, ph)
	end
end

-- A section's help (n.help): a small "?" right after its title; resting the pointer on it shows the help.
-- (25 Dec: "Let's go with the '?'... it will make it look much cleaner and less cluttered.")
BU.HELP_W = 16
local function draw_group(n, x, y, w, h)
	cv:outline(x, y, w, h, COL.line)
	local iy = y + PAD + 1
	local help = has_text(n.help) and n.help or nil
	if has_text(n.title) or help then
		local room = w - 2 * PAD - (help and BU.HELP_W + GAP or 0)
		local tw = 0
		if has_text(n.title) then
			local shown = DR.fit(string.upper(n.title), "title", room, 1.2)
			cv:text(x + PAD + 1, iy, shown, "title", COL.blue, 1.2)
			tw = DR.measure(shown, "title", 1.2) + GAP + 2
		end
		if help then
			local hn = n._helpnode
			if hn == nil or hn.tooltip ~= help then
				hn = { kind = "help", tooltip = help }
				n._helpnode = hn
			end
			-- (Right after the title, so it's plainly that section's help: 25 Dec, "move them over to the left right
			-- next to the title of the section".)
			local qx, qy = x + PAD + 1 + tw, iy - 1
			local hov = is_hover(hn, "label")
			cv:outline(qx, qy, BU.HELP_W, BU.HELP_W, hov and COL.line_hi or COL.line)
			cv:text_center(qx + BU.HELP_W / 2, qy + math.floor((BU.HELP_W - LINE) / 2), "?", FONT, hov and COL.text or COL.blue)
			hit(qx, qy, BU.HELP_W, BU.HELP_W, hn, "label")
		end
		iy = iy + LINE + 2
	end
	draw_children_column(n, x + PAD + 1, iy, w - 2 * PAD - 2, y + h - PAD - 1 - iy)
end

local function draw_row(n, x, y, w, h)
	local gap = n.gap or 2 * GAP
	local kids = n.children or {}
	local ws, grows, leasts = {}, {}, {}
	for i, c in ipairs(kids) do
		local cw, _, cl = size(c)
		ws[i], leasts[i] = cw, cl
		grows[i] = c.grow
	end
	local room = w - math.max(0, #kids - 1) * gap
	local out, lead, between = share(ws, room, grows, leasts, n.justify)
	local cx = x + lead
	for i, c in ipairs(kids) do
		local cw = math.floor(out[i] + 0.5)
		local ch, cy = h, y
		if not FILLS_ROW[c.kind] then
			local _, nh = size(c)
			ch = nh
			if n.align == "start" then
				cy = y
			elseif n.align == "end" then
				cy = y + h - nh
			else
				cy = y + math.floor((h - nh) / 2)
			end
		end
		place(c, math.floor(cx), cy, cw, ch)
		cx = cx + out[i] + gap + between
	end
end

-- What a painted page draws with: the canvas, the places for the pointer, and buttons that press as any other's.
local pen = { hit = hit, hover = is_hover, timeline = draw_timeline, mid_y = mid_y, alpha = with_alpha }
function pen.node(owner, id, kind)
	owner._own = owner._own or {}
	local b = owner._own[id]
	if b == nil then
		b = { kind = kind or "button", id = id }
		owner._own[id] = b
	end
	return b
end
function pen.button(owner, id, text, x, y, w, h, opts)
	local b = pen.node(owner, id)
	b.tooltip = opts and opts.tip or nil
	local hov = is_hover(b, "button")
	local main = opts ~= nil and opts.main
	local on = opts ~= nil and opts.on
	local bg = is_pressed(b, "button") and COL.press or main and (hov and COL.blue or with_alpha(COL.blue, 200)) or on and COL.select or hov and COL.hover or COL.btn
	cv:rect(x, y, w, h, bg)
	cv:outline(x, y, w, h, (main or on) and COL.blue or hov and COL.line_hi or COL.line)
	cv:text_center(x + w / 2, mid_y(y, h, opts and opts.font or FONT), DR.fit(text, opts and opts.font or FONT, w - 6), opts and opts.font or FONT, main and { 255, 255, 255, 255 } or COL.text)
	hit(x, y, w, h, b, "button")
end
function place(n, x, y, w, h)
	local k = n.kind
	if gone(n) then
		return
	elseif k == "chart" and BU.PAINT[n.id or ""] ~= nil then
		n._rect = { x, y, w, h }
		W.seen[n] = true
		pen.cv = cv
		BU.PAINT[n.id](pen, n, x, y, w, h)
		return
	end
	n._rect = { x, y, w, h }
	W.seen[n] = true
	if k == "label" then
		local col = n.color and DR.color(n.color) or COL.text
		local ly = y + math.floor((h - LINE * select(2, string.gsub(tostring(n.text or ""), "\n", "")) - LINE) / 2)
		local cut = nil
		for part in string.gmatch(tostring(n.text or "") .. "\n", "(.-)\n") do
			local shown = DR.fit(part, FONT, w + 2)
			if shown ~= part then
				cut = true
			end
			cv:text(x, ly, shown, FONT, col)
			ly = ly + LINE
		end
		-- (A line cut short: the whole of it in its tooltip.)
		n._cut = cut and tostring(n.text) or nil
		if n.tooltip or cut then
			hit(x, y, w, h, n, "label")
		end
	elseif k == "button" then
		draw_button(n, x, y, w, h)
	elseif k == "toggle" then
		draw_toggle(n, x, y, w, h)
	elseif k == "meter" then
		draw_meter(n, x, y, w, h)
	elseif k == "choice" then
		draw_choice(n, x, y, w, h)
	elseif k == "input" then
		draw_input(n, x, y, w, h)
	elseif k == "number" then
		draw_number(n, x, y, w, h)
	elseif k == "slider" then
		draw_slider(n, x, y, w, h)
	elseif k == "list" then
		draw_list(n, x, y, w, h)
	elseif k == "textbox" then
		draw_textbox(n, x, y, w, h)
	elseif k == "chart" or k == "canvas" then
		draw_chart(n, x, y, w, h)
	elseif k == "image" then
		cv:rect(x, y, w, h, COL.field)
		cv:outline(x, y, w, h, COL.line)
		cv:text_center(x + w / 2, mid_y(y, h), DR.fit(n.text or "", FONT, w - 8), FONT, COL.dim)
	elseif k == "separator" then
		cv:rect(x, y + math.floor(h / 2), w, 1, COL.line)
	elseif k == "hotkey" then
		draw_hotkey(n, x, y, w, h)
	elseif k == "row" then
		draw_row(n, x, y, w, h)
	elseif k == "tabs" then
		draw_tabs(n, x, y, w, h)
	elseif k == "group" then
		draw_group(n, x, y, w, h)
	else
		draw_children_column(n, x, y, w, h)
	end
	if n.tooltip and k ~= "label" then
		n._tip = true
	end
end
BU.place = place

-- ---------------------------------------------------------------- the window
local function screen()
	return IM.screen
end
-- Its size: its own width and height (cells and lines), its nodes' natural size, or as the player sized it.
local function window_size(w)
	local spec = w.spec
	local nw, nh = size({ kind = "column", children = spec.children, gap = spec.gap })
	-- (Its own width where it gives one: a longer line is cut to it, and a window that can be sized is widened by
	-- the player.)
	local ww = spec.width and cells(spec.width) or (nw + 2 * BODY_PAD)
	local hh = spec.height and (spec.height * LINE + TITLE_H + 2 * BODY_PAD) or (nh + TITLE_H + 2 * BODY_PAD)
	local saved = C.S.win_pos and C.S.win_pos[w.id]
	if spec.resizable and saved and tonumber(saved.w) and tonumber(saved.h) then
		ww, hh = tonumber(saved.w), tonumber(saved.h)
	end
	if spec.min_width then
		ww = math.max(ww, cells(spec.min_width))
	end
	if spec.max_width then
		ww = math.min(ww, cells(spec.max_width))
	end
	local s = screen()
	ww = math.max(160, math.min(ww, s.width - 20))
	hh = math.max(TITLE_H + 40, math.min(hh, s.height - 20))
	if w.minimized then
		hh = TITLE_H
	end
	return math.floor(ww), math.floor(hh)
end
local function window_place(w, ww, hh)
	local s = screen()
	local saved = C.S.win_pos and C.S.win_pos[w.id]
	local x, y
	if w.pos ~= nil then
		x, y = w.pos.x, w.pos.y
	elseif saved and tonumber(saved.x) and tonumber(saved.y) then
		x, y = tonumber(saved.x), tonumber(saved.y)
	else
		-- (A new one: in the middle, a little apart from the last.)
		local nopen = 0
		for _, o in pairs(BU.wins) do
			if o.open and o ~= w then
				nopen = nopen + 1
			end
		end
		x, y = (s.width - ww) / 2 + nopen * 24, (s.height - hh) / 3 + nopen * 24
	end
	x = math.max(0, math.min(s.width - ww, x))
	y = math.max(0, math.min(s.height - TITLE_H, y))
	return math.floor(x), math.floor(y)
end

local function chrome(w, ww, hh)
	cv:rect(0, 0, ww, hh, COL.bg)
	cv:rect(0, 0, ww, TITLE_H, COL.panel)
	cv:rect(0, TITLE_H, ww, 1, COL.line)
	local title = string.upper(tostring(w.spec.title or w.id))
	local bx = ww - 8 - 18
	cv:text(10, math.floor((TITLE_H - DR.line_h("title")) / 2), DR.fit(title, "title", bx - 60, 1.6), "title", COL.text, 1.6)
	local function tbtn(what, icon, at)
		local hov = is_hover(w, what)
		cv:rect(at, 5, 18, 18, is_pressed(w, what) and COL.press or (hov and COL.hover or COL.btn))
		cv:outline(at, 5, 18, 18, hov and COL.line_hi or COL.line)
		cv:text_center(at + 9, 5 + math.floor((18 - DR.line_h("icon")) / 2), icon, "icon", COL.text)
		hit(at, 5, 18, 18, w, what)
	end
	tbtn("close", "✕", bx)
	local dx = bx - 22
	if w.spec.minimize then
		tbtn("min", w.minimized and "+" or "-", dx)
		dx = dx - 22
	end
	hit(0, 0, dx, TITLE_H, w, "title")
	cv:outline(0, 0, ww, hh, COL.line_hi)
	if w.spec.resizable and not w.minimized then
		for i = 0, 2 do
			cv:rect(ww - 4 - i * 4, hh - 4, 2, 2, COL.line_hi)
			cv:rect(ww - 4, hh - 4 - i * 4, 2, 2, COL.line_hi)
		end
		hit(ww - 14, hh - 14, 14, 14, w, "resize")
	end
end

-- Laid out and drawn (at its origin, then placed), packed and handed to imm.lua.
function BU.draw(w)
	if not w.open then
		return
	end
	if not DR.upload(function(ok)
		if ok then
			BU.draw(w)
			IM.flush()
		end
	end) then
		return
	end
	-- (One window drawn at a time, whichever: a drawing pauses now and then, and they share the canvas. One wanted
	-- meanwhile is drawn after.)
	if BU.drawing_now ~= nil then
		w.dirty = true
		BU.soon(w)
		return
	end
	BU.drawing_now = w
	w.drawing = true
	local tries = 0
	repeat
		tries = tries + 1
		w.dirty = false
		pass = pass + 1
		local okd, err = pcall(function()
			-- (The pointer's places built apart, and taken on once whole: a press meanwhile finds the last ones.)
			cv, W, clips = DR.canvas(), w, {}
			w.building, w.seen = {}, {}
			local ww, hh = window_size(w)
			chrome(w, ww, hh)
			if not w.minimized then
				mark_autogrow(w.spec.children)
				local bx, by, bw, bh = BODY_PAD, TITLE_H + BODY_PAD, ww - 2 * BODY_PAD, hh - TITLE_H - 2 * BODY_PAD
				push_clip(1, TITLE_H + 1, ww - 1, hh - 1)
				line_up(w.spec.children or {})
				scrolled_column(w.spec, w, bx, by, bw, bh)
				pop_clip()
			end
			local x, y = window_place(w, ww, hh)
			cv:shift(x, y)
			for _, h in ipairs(w.building) do
				h.x, h.y = h.x + x, h.y + y
			end
			w.hits, w.building = w.building, nil
			-- (What was drawn: a change to anything else, on a page not shown, needs no drawing now.)
			w.visible = w.seen
			w.rect = { x, y, ww, hh }
			local data, vb, ib, cmds = cv:pack()
			-- (Closed while it was being drawn: not shown again.)
			if not w.open then
				return
			end
			local typing = BU.focus ~= nil and BU.focus.w == w
			IM.set(w.num, { rect = w.rect, data = data, vb = vb, ib = ib, cmds = cmds, owner = w,
				captures = { pointer = true, keyboard = typing, text = typing and BU.can_type() },
				cursor = w.drag and "move" or "arrow" })
		end)
		if not okd then
			C.info("Big Brother's window %s: %s", tostring(w.id), tostring(err))
			break
		end
	until not w.dirty or tries >= 3 or not w.open
	w.drawing = false
	BU.drawing_now = nil
	cv, W = nil, nil
	if not w.open then
		IM.remove(w.num)
	end
	-- Those wanted meanwhile.
	for id, o in pairs(due) do
		if o ~= w and o.open and o.dirty then
			due[id] = nil
			BU.draw(o)
		end
	end
end

-- ---------------------------------------------------------------- the choice's list, and tooltips
local function draw_popup()
	if popup == nil then
		IM.remove(POPUP)
		return
	end
	local p = popup
	local opts = p.node.options or {}
	local bx, by, bw = p.rect[1], p.rect[2] + p.rect[4], p.rect[3]
	local shown = math.min(#opts, 14)
	local hh = shown * ROWH + 4
	local s = screen()
	if by + hh > s.height then
		by = p.rect[2] - hh
	end
	for _, o in ipairs(opts) do
		bw = math.max(bw, DR.measure(o, FONT) + 24)
	end
	bw = math.min(bw, s.width - bx)
	p.box = { bx, by, bw, hh, shown }
	local c = DR.canvas()
	c:rect(0, 0, bw, hh, { 9, 12, 16, 250 })
	c:outline(0, 0, bw, hh, COL.blue)
	local top = math.max(0, math.min(p.scroll or 0, #opts - shown))
	p.scroll = top
	c:clip(1, 1, bw - 1, hh - 1)
	for i = top + 1, math.min(#opts, top + shown) do
		local ry = 2 + (i - top - 1) * ROWH
		local cur = tostring(opts[i]) == tostring(p.node.value)
		if p.hover == i then
			c:rect(1, ry, bw - 2, ROWH, COL.select)
		end
		c:text(10, ry + math.floor((ROWH - DR.line_h(FONT)) / 2), DR.fit(tostring(opts[i]), FONT, bw - 24), FONT, cur and COL.blue or COL.text)
	end
	if #opts > shown then
		local th = math.max(16, (hh - 4) * shown / #opts)
		c:rect(bw - 6, 2 + (hh - 4 - th) * top / (#opts - shown), 4, th, COL.line_hi)
	end
	c:shift(bx, by)
	local data, vb, ib, cmds = c:pack()
	IM.set(POPUP, { rect = { bx, by, bw, hh }, data = data, vb = vb, ib = ib, cmds = cmds, owner = BU.popup_owner,
		captures = { pointer = true, keyboard = true, text = false }, z = 1e9 })
	IM.front(POPUP)
end
local function draw_tip()
	if tip == nil then
		IM.remove(TIP)
		return
	end
	local lines = DR.wrap_words(tip.text, FONT, 440)
	local tw = 0
	for _, l in ipairs(lines) do
		tw = math.max(tw, DR.measure(l, FONT))
	end
	local bw, bh = tw + 16, #lines * LINE + 10
	local s = screen()
	local x, y = math.min(tip.x + 14, s.width - bw), tip.y + 20
	if y + bh > s.height then
		y = tip.y - bh - 6
	end
	local c = DR.canvas()
	c:rect(0, 0, bw, bh, { 9, 12, 16, 250 })
	c:outline(0, 0, bw, bh, COL.line_hi)
	for i, l in ipairs(lines) do
		c:text(8, 5 + (i - 1) * LINE, l, FONT, COL.text)
	end
	c:shift(x, y)
	local data, vb, ib, cmds = c:pack()
	IM.set(TIP, { rect = { x, y, bw, bh }, data = data, vb = vb, ib = ib, cmds = cmds, owner = nil,
		captures = { pointer = false, keyboard = false, text = false }, z = 1e9 + 1 })
	IM.front(TIP)
end
local function close_popup()
	if popup ~= nil then
		local w = popup.w
		popup = nil
		draw_popup()
		w.dirty = true
	end
end
BU.popup_owner = {
	input = function(e)
		local p = popup
		if p == nil or p.box == nil then
			return
		end
		local b = p.box
		local function at(y)
			local i = math.floor((y - b[2] - 2) / ROWH) + 1 + (p.scroll or 0)
			local opts = p.node.options or {}
			return (i >= 1 and i <= #opts) and i or nil
		end
		if e.kind == "move" then
			local i = at(e.y)
			if i ~= p.hover then
				p.hover = i
				draw_popup()
			end
		elseif e.kind == "wheel" then
			p.scroll = (p.scroll or 0) - (tonumber(e.wheel) or 0) * 3
			draw_popup()
		elseif e.kind == "up" and e.button == "left" then
			local i = at(e.y)
			local n, w = p.node, p.w
			close_popup()
			if i ~= nil then
				local v = (n.options or {})[i]
				if v ~= n.value then
					n.value = v
					w.dirty = true
					BU.draw(w)
					fire("ui.changed", { window = w.id, id = n.id, value = v })
				end
			end
			BU.redraw(w)
		elseif e.kind == "key" and e.down and e.key == "escape" or e.kind == "blur" then
			local w = p.w
			close_popup()
			BU.redraw(w)
		end
	end,
}

-- ---------------------------------------------------------------- the pointer and the keys
local function find_hit(w, x, y)
	local hs = w.hits or {}
	for i = #hs, 1, -1 do
		local h = hs[i]
		if x >= h.x and x < h.x + h.w and y >= h.y and y < h.y + h.h then
			return h
		end
	end
	return nil
end
BU.find_hit = find_hit
local function same(a, b)
	return a ~= nil and b ~= nil and a.node == b.node and a.what == b.what and a.extra == b.extra
end
function BU.redraw(w)
	if w ~= nil and (w.dirty or true) then
		BU.draw(w)
	end
	IM.flush()
end
local function scroll_by(w, x, y, notches)
	-- The innermost scrolled thing under the pointer: a list or text box with more than it shows, else the page.
	local best = nil
	for _, h in ipairs(w.hits or {}) do
		if x >= h.x and x < h.x + h.w and y >= h.y and y < h.y + h.h then
			if h.what == "row" or h.what == "textbox" or h.what == "thumb_list" or h.what == "thumb_text" then
				local n = h.node
				if #(n.kind == "list" and n.rows or {}) > (n._shown or 0) or n.kind == "textbox" then
					best = n
				end
			end
		end
	end
	if best ~= nil then
		best._scroll = math.max(0, (best._scroll or 0) - notches * 3)
		return true
	end
	-- The page (a tab's, or the window's body).
	for _, h in ipairs(w.hits or {}) do
		if h.what == "page_area" or h.what == "thumb_page" then
			if x >= h.x and x < h.x + h.w and y >= h.y and y < h.y + h.h then
				local holder = h.node
				holder._scroll = math.max(0, (holder._scroll or 0) - notches * 48)
				return true
			end
		end
	end
	return false
end
-- (`x` the pointer's, as Pyreal gives it, on the screen; the track is kept where it's drawn in the window. 25 Dec:
-- the two were compared as they were, so a press anywhere on a slider was past its end: 100%, and no drag.)
local function set_slider(n, x, w)
	local t = n._track
	if t == nil then
		return
	end
	x = x - (w and w.rect and w.rect[1] or 0)
	local f = math.max(0, math.min(1, (x - t[1] - 5) / math.max(1, t[2] - 10)))
	local lo, hi, step = tonumber(n.min) or 0, tonumber(n.max) or 1, tonumber(n.step) or 1
	local v = lo + f * (hi - lo)
	v = math.floor((v - lo) / step + 0.5) * step + lo
	v = math.max(lo, math.min(hi, v))
	if step == math.floor(step) then
		v = math.floor(v + 0.5)
	end
	if v ~= n.value then
		n.value = v
		return true
	end
	return false
end
local function blur()
	if BU.focus ~= nil then
		local w = BU.focus.w
		BU.focus = nil
		w.dirty = true
		return w
	end
end
local function changed(w, n, v)
	fire("ui.changed", { window = w.id, id = n.id, value = v })
end
local function click(w, h)
	local n, what = h.node, h.what
	if what == "close" then
		BU.close(w)
		return
	elseif what == "min" then
		w.minimized = not w.minimized
		return
	elseif what == "button" then
		fire("ui.clicked", { window = w.id, id = n.id })
	elseif what == "toggle" then
		-- (A switch that's off limits is hit only for its tooltip.)
		if not enabled(n) then
			return
		end
		n.value = not (n.value == true)
		changed(w, n, n.value)
	elseif what == "tab" then
		if n.selected ~= h.extra then
			n.selected = h.extra
			fire("ui.selected", { window = w.id, id = n.id, rows = { h.extra } })
		end
	elseif what == "num_dn" or what == "num_up" or what == "sl_dn" or what == "sl_up" then
		local step = tonumber(n.step) or 1
		local v = (tonumber(n.value) or tonumber(n.min) or 0) + ((what == "num_up" or what == "sl_up") and step or -step)
		if step == math.floor(step) then
			v = math.floor(v + 0.5)
		end
		if n.min then
			v = math.max(tonumber(n.min), v)
		end
		if n.max then
			v = math.min(tonumber(n.max), v)
		end
		n.value = v
		changed(w, n, v)
	elseif what == "choice" then
		if popup ~= nil and popup.node == n then
			close_popup()
		else
			local b = n._box
			popup = { w = w, node = n, rect = { w.rect[1] + 0, 0, 0, 0 }, scroll = 0 }
			if b ~= nil then
				-- (Its box, where it was drawn: the window's own place added when the hits were.)
				for _, hh in ipairs(w.hits) do
					if hh.node == n and hh.what == "choice" then
						popup.rect = { hh.x, hh.y, hh.w, hh.h }
					end
				end
			end
			local opts = n.options or {}
			for i, o in ipairs(opts) do
				if tostring(o) == tostring(n.value) then
					popup.scroll = math.max(0, i - 7)
				end
			end
			draw_popup()
		end
	end
end
-- A press let go where it began is a click.
local function on_input(w, e)
	local k = e.kind
	if k == "move" then
		if w.drag ~= nil then
			local d = w.drag
			if d.what == "title" then
				w.pos = { x = d.x0 + e.x - d.mx, y = d.y0 + e.y - d.my }
			elseif d.what == "resize" then
				C.S.win_pos = C.S.win_pos or {}
				local s = C.S.win_pos[w.id] or {}
				s.w, s.h = math.max(220, d.w0 + e.x - d.mx), math.max(120, d.h0 + e.y - d.my)
				C.S.win_pos[w.id] = s
			elseif d.what == "thumb" then
				local t = d.extra
				local f = (e.y - (w.rect and w.rect[2] or 0) - d.grab - t.y) / math.max(1, t.h - t.th)
				d.node._scroll = math.floor(math.max(0, math.min(1, f)) * math.max(0, t.total - t.shown) + 0.5)
			elseif d.what == "own" then
				-- (A painted page's own thing, held: My Dashboard.)
				d.node.on_drag("move", d.extra, e.x - d.mx, e.y - d.my, d.size)
			elseif d.what == "slider" then
				if set_slider(d.node, e.x, w) then
					changed(w, d.node, d.node.value)
				end
			end
			w.dirty = true
			return
		end
		local h = find_hit(w, e.x, e.y)
		if not same(h, w.hover) then
			w.hover = h
			w.dirty = true
			local was = tip
			tip = nil
			if was ~= nil then
				draw_tip()
			end
			w.hover_at, w.hover_xy = os.clock(), { e.x, e.y }
		end
	elseif k == "left" then
		if w.hover ~= nil and w.drag == nil then
			w.hover = nil
			w.dirty = true
		end
		if tip ~= nil then
			tip = nil
			draw_tip()
		end
	elseif k == "down" and e.button == "left" then
		IM.front(w.num)
		if popup ~= nil and popup.w == w then
			close_popup()
		end
		tip = nil
		draw_tip()
		local h = find_hit(w, e.x, e.y)
		w.pressed = h
		w.dirty = true
		if h == nil then
			blur()
			return
		end
		if h.what == "title" then
			w.drag = { what = "title", mx = e.x, my = e.y, x0 = w.rect[1], y0 = w.rect[2] }
		elseif (h.what == "drag" or h.what == "drag_size") and h.node.on_drag ~= nil then
			w.drag = { what = "own", node = h.node, extra = h.extra, size = h.what == "drag_size", mx = e.x, my = e.y }
			h.node.on_drag("start", h.extra, 0, 0, w.drag.size)
		elseif h.what == "resize" then
			w.drag = { what = "resize", mx = e.x, my = e.y, w0 = w.rect[3], h0 = w.rect[4] }
		elseif string.sub(h.what, 1, 6) == "thumb_" then
			local t = h.extra
			local top = h.node._scroll or 0
			local ly = e.y - (w.rect and w.rect[2] or 0)
			local ty = t.y + (t.h - t.th) * top / math.max(1, t.total - t.shown)
			local grab = (ly >= ty and ly <= ty + t.th) and (ly - ty) or t.th / 2
			w.drag = { what = "thumb", node = h.node, extra = t, grab = grab }
			on_input(w, { kind = "move", x = e.x, y = e.y })
		elseif h.what == "slider" then
			w.drag = { what = "slider", node = h.node }
			if set_slider(h.node, e.x, w) then
				changed(w, h.node, h.node.value)
			end
		elseif h.what == "row" then
			local n = h.node
			-- (The row already marked too: the list may have changed under the mark. 2 Jan 00:01: "Hamud's Demise" typed, its
			-- row marked from the quest before, and no click on it was ever heard.)
			do
				n.selected = h.extra
				fire("ui.selected", { window = w.id, id = n.id, rows = { h.extra } })
			end
		end
		if h.what == "input" or (h.what == "textbox" and h.node.editable) then
			local v = tostring(h.node.value or "")
			BU.focus = { w = w, node = h.node, caret = #v, follow = true }
		elseif h.what ~= "thumb_list" and h.what ~= "thumb_text" and h.what ~= "thumb_page" then
			blur()
		end
	elseif k == "up" and e.button == "left" then
		local d = w.drag
		w.drag = nil
		if d ~= nil then
			if d.what == "own" then
				w.pressed = nil
				d.node.on_drag("drop", d.extra, e.x - d.mx, e.y - d.my, d.size)
			end
			if d.what == "title" or d.what == "resize" then
				C.S.win_pos = C.S.win_pos or {}
				local s = C.S.win_pos[w.id] or {}
				if d.what == "title" and w.pos then
					local ww, hh = window_size(w)
					s.x, s.y = window_place(w, ww, hh)
				end
				C.S.win_pos[w.id] = s
				C.save()
			end
			w.dirty = true
			return
		end
		local h = find_hit(w, e.x, e.y)
		local p = w.pressed
		w.pressed = nil
		w.dirty = true
		if same(h, p) and h ~= nil then
			click(w, h)
		end
	elseif k == "wheel" then
		-- The wheel over a slider: a step a notch (up, higher).
		local sh = find_hit(w, e.x, e.y)
		if sh ~= nil and (sh.what == "slider" or sh.what == "sl_dn" or sh.what == "sl_up") then
			local n, notches = sh.node, tonumber(e.wheel) or 0
			if notches ~= 0 then
				click(w, { node = n, what = notches > 0 and "sl_up" or "sl_dn" })
				w.dirty = true
			end
			return
		end
		if scroll_by(w, e.x, e.y, tonumber(e.wheel) or 0) then
			w.dirty = true
		end
	elseif k == "blur" then
		if BU.focus ~= nil and BU.focus.w == w then
			blur()
		end
	elseif k == "key" and e.down then
		local f = BU.focus
		if f == nil or f.w ~= w then
			if e.key == "escape" and popup ~= nil then
				close_popup()
			end
			return
		end
		local n = f.node
		local v = tostring(n.value or "")
		local caret = math.max(0, math.min(#v, f.caret or #v))
		local key = e.key
		local new = nil
		if key == "backspace" then
			if caret > 0 then
				-- (A whole letter, where it is more than a byte.)
				local cut = caret - 1
				while cut > 0 and string.byte(v, cut + 1) and string.byte(v, cut + 1) >= 0x80 and string.byte(v, cut + 1) < 0xC0 do
					cut = cut - 1
				end
				new, f.caret = string.sub(v, 1, cut) .. string.sub(v, caret + 1), cut
			end
		elseif key == "delete" then
			if caret < #v then
				local stop = caret + 2
				while stop <= #v and string.byte(v, stop) >= 0x80 and string.byte(v, stop) < 0xC0 do
					stop = stop + 1
				end
				new = string.sub(v, 1, caret) .. string.sub(v, stop)
			end
		elseif key == "left" then
			f.caret = math.max(0, caret - 1)
		elseif key == "right" then
			f.caret = math.min(#v, caret + 1)
		elseif key == "home" then
			f.caret = 0
		elseif key == "end" then
			f.caret = #v
		elseif key == "enter" then
			if n.kind == "textbox" then
				new, f.caret = string.sub(v, 1, caret) .. "\n" .. string.sub(v, caret + 1), caret + 1
			else
				blur()
			end
		elseif key == "escape" or key == "tab" then
			blur()
		end
		f.typed_at = os.clock()
		if new ~= nil then
			n.value = new
			changed(w, n, new)
		end
		w.dirty = true
	elseif k == "text" or k == "paste" then
		local f = BU.focus
		if f == nil or f.w ~= w then
			return
		end
		local n = f.node
		local add = tostring(e.text or "")
		if n.kind ~= "textbox" then
			add = string.gsub(add, "[\r\n]+", " ")
		end
		if add == "" then
			return
		end
		local v = tostring(n.value or "")
		local caret = math.max(0, math.min(#v, f.caret or #v))
		n.value = string.sub(v, 1, caret) .. add .. string.sub(v, caret + 1)
		f.caret, f.typed_at = caret + #add, os.clock()
		changed(w, n, n.value)
		w.dirty = true
	end
end

-- ---------------------------------------------------------------- handles, as Pyreal's
-- (A node as Pyreal's ui.* makes it: { kind, children = { ... }, properties }. The tests' stand-ins keep the kind as
-- _k and the children in the list part: read either way.)
local function norm(n)
	if n.kind == nil then
		n.kind = n._k
	end
	if n.children == nil then
		local kids = {}
		for i, c in ipairs(n) do
			kids[i] = c
		end
		n.children = kids
	end
	return n
end
local function index(w)
	w.nodes = {}
	w.hotkeys = {}
	norm(w.spec)
	w.spec.kind = "window"
	local function walk(list)
		for _, n in ipairs(list or {}) do
			norm(n)
			if n.id ~= nil then
				w.nodes[n.id] = n
			end
			if n.kind == "hotkey" then
				w.hotkeys[#w.hotkeys + 1] = n
			end
			walk(n.children)
		end
	end
	walk(w.spec.children)
end
local proxy_meta = {
	__index = function(p, k)
		return rawget(p, "_n")[k]
	end,
	__newindex = function(p, k, v)
		local n, w = rawget(p, "_n"), rawget(p, "_w")
		if n[k] ~= v then
			n[k] = v
			if k == "rows" and n.kind == "list" and n.selected ~= nil and type(v) == "table" and n.selected > #v then
				n.selected = nil
			end
			if w.open and (w.visible == nil or w.visible[n] or CONTAINER[n.kind]) then
				w.dirty = true
				BU.soon(w)
			end
		end
	end,
}
BU.NOTHING = setmetatable({}, { __index = function() return nil end, __newindex = function() end })
local handle_meta = {}
handle_meta.__index = {
	get = function(h, id)
		local w = BU.wins[h.id]
		local n = w and w.nodes[id]
		if n == nil then
			-- (As Pyreal's: a handle whatever the node; one the window doesn't hold reads as nothing and takes nothing.)
			return BU.NOTHING
		end
		w.proxies = w.proxies or {}
		local p = w.proxies[id]
		if p == nil or rawget(p, "_n") ~= n then
			p = setmetatable({ _n = n, _w = w }, proxy_meta)
			w.proxies[id] = p
		end
		return p
	end,
	show = function(h)
		local w = BU.wins[h.id]
		if w ~= nil then
			BU.show(w)
		end
	end,
	close = function(h)
		local w = BU.wins[h.id]
		if w ~= nil then
			BU.close(w)
		end
	end,
}

-- A change made while no frame is due: drawn at the next of Big Brother's ticks (or at once from a click).
function BU.soon(w)
	due[w.id] = w
end
-- Every open window drawn again (a new colour scheme).
function BU.repaint_all()
	for id, w in pairs(BU.wins) do
		if w.open then
			w.dirty = true
			due[id] = w
		end
	end
end
function BU.tick()
	local any = false
	for id, w in pairs(due) do
		due[id] = nil
		if w.open and w.dirty then
			BU.draw(w)
			any = true
		end
	end
	-- A tooltip, once the pointer has rested on what has one.
	for _, w in pairs(BU.wins) do
		local h = w.hover
		local words = h ~= nil and h.node ~= nil and (h.node.tooltip or h.node._cut) or nil
		if w.open and words ~= nil and tip == nil and w.hover_at and os.clock() - w.hover_at > 0.6 then
			tip = { text = tostring(words), x = w.hover_xy[1], y = w.hover_xy[2] }
			draw_tip()
			any = true
		end
		-- (A caret blinks.)
		if w.open and BU.focus ~= nil and BU.focus.w == w then
			BU.draw(w)
			any = true
		end
	end
	if any then
		IM.flush()
	end
end

-- The plugin bar opens the window called "main": a stand-in is declared to Pyreal under that name, closed as it
-- opens, and Big Brother's own main window opened (or closed) instead.
local stub = nil
local function declare_stub()
	if stub ~= nil then
		return
	end
	local ok, h = pcall(function()
		return ui.window{ id = "main", title = "Big Brother", width = 30, ui.label{ text = "Big Brother draws its own window." } }
	end)
	if ok then
		stub = h
	end
end
-- Pyreal's own ui.opened/ui.closed of the stand-in: not Big Brother's handlers' (core.lua asks).
function BU.filter(name, e)
	if not BU.active() or type(e) ~= "table" or e.window ~= "main" or BU.wins.main == nil then
		return false
	end
	if name == "ui.opened" then
		pcall(function() stub:close() end)
		local w = BU.wins.main
		if w.open then
			BU.close(w)
		else
			BU.show(w)
		end
		IM.flush()
		return true
	elseif name == "ui.closed" then
		return true
	end
	return false
end

-- Hotkeys stay Pyreal's: declared in a window of their own (never shown; a hotkey works with its window closed).
local function declare_keys(w)
	if #w.hotkeys == 0 then
		return
	end
	pcall(function()
		local t = { id = w.id .. "_keys", title = "Big Brother hotkeys" }
		for _, k in ipairs(w.hotkeys) do
			t[#t + 1] = ui.hotkey{ id = k.id, command = k.command, text = k.text, key = k.key }
		end
		ui.window(t)
	end)
end

-- ui.window, as Big Brother draws it: answers a handle as Pyreal's does.
function BU.window(spec)
	local id = spec.id
	local w = BU.wins[id]
	if w == nil then
		w = { id = id, num = next_num, open = false }
		next_num = next_num + 1
		if next_num == POPUP then
			next_num = TIP + 1
		end
		BU.wins[id] = w
		by_num[w.num] = w
		w.input = function(e)
			on_input(w, e)
			if w.dirty then
				BU.draw(w)
			end
		end
	end
	-- Declared again (a rebuild): the new nodes, the place, the open state and the scrolling kept.
	w.spec = spec
	w.proxies = nil
	w.hover, w.pressed, w.drag = nil, nil, nil
	index(w)
	declare_keys(w)
	if id == "main" then
		declare_stub()
	end
	if BU.focus ~= nil and BU.focus.w == w then
		BU.focus = nil
	end
	if w.open then
		w.dirty = true
		BU.soon(w)
	end
	return setmetatable({ id = id }, handle_meta)
end
function BU.show(w)
	local was = w.open
	w.open = true
	w.dirty = true
	BU.draw(w)
	IM.front(w.num)
	IM.flush()
	if not was then
		fire("ui.opened", { window = w.id })
	end
end
function BU.close(w)
	if popup ~= nil and popup.w == w then
		close_popup()
	end
	if BU.focus ~= nil and BU.focus.w == w then
		BU.focus = nil
	end
	local was = w.open
	w.open = false
	IM.remove(w.num)
	IM.flush()
	if was then
		fire("ui.closed", { window = w.id })
	end
end
-- Every window shut (a logout, or Pyreal's look chosen again).
function BU.close_all(quiet)
	for _, w in pairs(BU.wins) do
		if w.open then
			if quiet then
				w.open = false
				IM.remove(w.num)
			else
				BU.close(w)
			end
		end
	end
	popup, tip = nil, nil
	IM.remove(POPUP)
	IM.remove(TIP)
	IM.flush()
end
-- Forgotten (Pyreal's look chosen): the windows are declared to Pyreal again as Big Brother builds them.
function BU.forget()
	BU.close_all(true)
	BU.wins, by_num = {}, {}
	stub = nil
end
IM.on_screen[#IM.on_screen + 1] = function()
	for _, w in pairs(BU.wins) do
		if w.open then
			w.dirty = true
			BU.soon(w)
		end
	end
end

C.drawn_ui = BU
return BU
