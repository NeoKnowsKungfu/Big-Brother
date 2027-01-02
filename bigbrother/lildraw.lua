-- Lil Brother, drawn by Big Brother itself (24 Dec: "the black box, clean lines and modern design" of RynthAI's
-- windows, in blue). Pyreal draws a plugin's declared windows in its own look, with no say over the background,
-- the lines or the letters; a window of the plugin's own drawing (Pyreal's ui.immediate) is every pixel the
-- plugin's. Its letters are pictures (lilfont.rgba, from tools/make_lilfont.py); it shows what the declared Lil
-- Brother shows (main.lua sets the same lines here), and its buttons do what the declared one's do.

local C = require("core")
local LD = {}

local DR = require("draw")
local IM = require("imm")
local FONT = DR.FONT
local WIN = 1

-- The look: draw.lua's.
local COL = DR.COL
LD.COL = COL
-- Its width: as wide as the old Lil Brother (96 cells full, 60 compact), and as you size it (its right edge or bottom
-- right corner dragged), kept for each size (C.S.lil_w, C.S.lil_wc).
LD.FULL_W, LD.COMPACT_W = 672, 420
LD.MIN_FULL, LD.MIN_COMPACT = 300, 210

LD.v = {}
LD.pos = nil
LD.open = false
LD.ready = false
local hover, pressed, dragging, sizing = nil, nil, nil, nil
local dirty, drawn_at = true, -100
local hits = {}
local last_rect = nil

-- Whether Pyreal can show a window of Big Brother's own drawing (and it's wanted).
function LD.available()
	return IM.available() and C.S.lil_drawn ~= false
end

-- A line of the declared Lil Brother, set here too (main.lua's put for "p." nodes).
function LD.put(id, key, value)
	local slot = LD.v[id]
	if slot == nil then
		slot = {}
		LD.v[id] = slot
	end
	if slot[key] ~= value then
		slot[key] = value
		dirty = true
	end
end
local function val(id, key, default)
	local s = LD.v[id]
	local v = s and s[key]
	if v == nil then
		return default
	end
	return v
end

-- ---------------------------------------------------------------- drawing (into a canvas of draw.lua's)
local cv = DR.canvas()
local function rect(x, y, w, h, c)
	cv:rect(x, y, w, h, c)
end
local function outline(x, y, w, h, c, t)
	cv:outline(x, y, w, h, c, t)
end
local function text(x, y, s, font, c, spacing)
	return cv:text(x, y, s, font, c, spacing)
end
local function text_right(xr, y, s, font, c, spacing)
	return cv:text_right(xr, y, s, font, c, spacing)
end
local function text_center(xc, y, s, font, c, spacing)
	return cv:text_center(xc, y, s, font, c, spacing)
end
local line_h = DR.line_h
LD.measure, LD.fit = DR.measure, DR.fit
function LD.wrap(s, font, most, rows)
	return DR.wrap_parts(s, font, most, rows)
end

-- A button: its box, what's in it, and its place for the pointer.
local function button(id, x, y, w, h, label, opts)
	opts = opts or {}
	local on = opts.on
	local bgc = pressed == id and COL.press or (hover == id and COL.hover or COL.btn)
	rect(x, y, w, h, bgc)
	outline(x, y, w, h, on and COL.blue or (hover == id and COL.line_hi or COL.line))
	local fc = opts.color or (on and COL.blue or COL.text)
	if opts.icon ~= nil then
		local ih = line_h("icon")
		if label ~= nil and label ~= "" then
			local lw = LD.measure(label, "title", 0.5)
			local iw = LD.measure(opts.icon, "icon")
			local total = iw + 6 + lw
			local x0 = x + (w - total) / 2
			text(x0, y + (h - ih) / 2, opts.icon, "icon", fc)
			text(x0 + iw + 6, y + (h - line_h("title")) / 2, label, "title", fc, 0.5)
		else
			text_center(x + w / 2, y + (h - ih) / 2, opts.icon, "icon", fc)
		end
	else
		text_center(x + w / 2, y + (h - line_h("title")) / 2, label, "title", fc, 0.5)
	end
	hits[#hits + 1] = { id = id, x = x, y = y, w = w, h = h, tip = opts.tip }
end

-- A bar of a vital.
local function bar(x, y, w, h, frac, c, label)
	rect(x, y, w, h, COL.bar_bg)
	local f = math.max(0, math.min(1, frac or 0))
	if f > 0 then
		rect(x, y, math.floor(w * f + 0.5), h, c)
	end
	outline(x, y, w, h, COL.line)
	text_center(x + w / 2, y + (h - line_h("mono")) / 2, label, "mono", COL.text, 0.3)
end

-- Big Brother's state, in a word, and its color.
function LD.state()
	local t = C.tank or {}
	if C.job ~= nil then
		return "BUSY", COL.amber
	elseif t.mode == "hunting" and t.paused then
		return "PAUSED", COL.amber
	elseif t.mode == "hunting" then
		return "HUNTING", COL.blue
	elseif t.mode == "monitoring" then
		return "MONITORING", COL.blue
	end
	return "IDLE", COL.dim
end

function LD.width(compact)
	local want = tonumber(compact and C.S.lil_wc or C.S.lil_w) or (compact and LD.COMPACT_W or LD.FULL_W)
	return math.floor(math.max(compact and LD.MIN_COMPACT or LD.MIN_FULL, math.min(want, (IM.screen.width or 1920) - 20)))
end
-- At a Glance: how the run goes in one look, in place of Lil Brother's lines. (2 Jan 00:53: "I think B's at a glance would be
-- great for Lil Brother".) Answers how far down it went.
LD.BARS_H = 74
local function glance(x, y, w)
	local P, RL, SE = require("progress"), require("runlog"), require("session")
	local xp = P.xp or {}
	local rate = P.round(xp.rate or 0)
	y = y + 4
	text(x, y, "XP AN HOUR", "title", COL.dim, 0.8)
	text(x, y + 12, rate, "huge", COL.text)
	-- The rest of the figures: beside it, or under it where it's narrow.
	local list = { { "Next level", xp.seconds and P.time(xp.seconds) or "--" }, { "Kills", P.round(SE.all.kills) }, { "Kept", tostring(SE.kept or 0) }, { "Deaths", tostring(SE.deaths) } }
	local cy = y + 12 + line_h("huge") + 2
	local cw = 78
	local beside = w >= LD.measure(rate, "huge") + 24 + #list * cw
	local sy = beside and y + 14 or cy
	if not beside then
		cw = w / #list
		cy = cy + 40
	end
	for i, s in ipairs(list) do
		local sx = beside and x + w - (#list - i) * cw or x + (i - 1) * cw
		if beside then
			text_right(sx, sy, s[1], "body", COL.dim)
			text_right(sx, sy + 16, s[2], "head", COL.text)
		else
			text(sx, sy, s[1], "body", COL.dim)
			text(sx, sy + 16, s[2], "head", COL.text)
		end
	end
	-- The last hour, in bars.
	local now = os.time()
	local n = math.max(12, math.min(30, math.floor(w / 18)))
	local bars, most = RL.bars(P.track, now - 3600, now, n, "v"), 0
	for _, b in ipairs(bars) do
		most = math.max(most, b.v)
	end
	local bw = w / n
	for i, b in ipairs(bars) do
		local h = most > 0 and math.floor((LD.BARS_H - 2) * b.v / most) or 0
		rect(x + (i - 1) * bw + 1, cy + LD.BARS_H - h, bw - 2, h, i == n and COL.text or COL.green)
	end
	rect(x, cy + LD.BARS_H, w, 1, COL.line_hi)
	cy = cy + LD.BARS_H + 4
	text(x, cy, P.clock(now - 3600), "body", COL.dim)
	text_right(x + w, cy, "now", "body", COL.dim)
	cy = cy + line_h("body") + 8
	text(x, cy, "NEEDS YOU", "title", COL.blue, 1.2)
	cy = cy + line_h("title") + 5
	local needs = RL.needs()
	if #needs == 0 then
		needs = { { "Nothing: all is fine", false, true } }
	end
	for i = 1, math.min(4, #needs) do
		local a = needs[i]
		rect(x, cy + 4, 7, 7, a[3] and COL.green or a[2] and COL.red or COL.amber)
		text(x + 14, cy, LD.fit(i == 4 and #needs > 4 and string.format("and %d more", #needs - 3) or a[1], "body", w - 14), "body", COL.text)
		cy = cy + line_h("body") + 4
	end
	return cy + 4
end
-- The window's whole drawing, from its top left.
local function layout(x, y)
	cv, hits = DR.canvas(), {}
	local compact = C.S.lil_compact == true
	local W = LD.width(compact)
	local pad = 8
	local cy = y
	-- Title bar.
	local th = 26
	rect(x, y, W, th, COL.panel)
	local word, wc = LD.state()
	local tx = x + pad + text(x + pad, cy + (th - line_h("title")) / 2, "BIG BROTHER", "title", COL.text, 1.6)
	tx = tx + 6
	tx = tx + text(tx, cy + (th - line_h("icon")) / 2 - 1, "●", "icon", wc) + 5
	text(tx, cy + (th - line_h("title")) / 2, word, "title", wc, 1.6)
	button("lil_close", x + W - pad - 18, cy + 4, 18, 18, nil, { icon = "✕", tip = "Close Lil Brother" })
	button("p_compact", x + W - pad - 18 - 4 - 18, cy + 4, 18, 18, nil, { icon = compact and "+" or "−", tip = compact and "More" or "Less" })
	button("lil_glance", x + W - pad - 18 - 4 - 18 - 4 - 18, cy + 4, 18, 18, nil, { icon = "☰", on = C.S.lil_glance == true, tip = C.S.lil_glance and "Lil Brother's lines" or "At a Glance" })
	hits[#hits + 1] = { id = "@drag", x = x, y = y, w = W - pad - 66, h = th }
	rect(x, y + th, W, 1, COL.line)
	cy = cy + th + pad
	-- What it's doing, in a box.
	local sh = 22
	outline(x + pad, cy, W - 2 * pad, sh, COL.line)
	local badges = compact and "" or tostring(val("p_badges", "text", "") or "")
	local bw = badges ~= "" and LD.measure(string.upper(badges), "mono", 0.6) or 0
	local head = string.upper(tostring(val("p_head", "text", "") or ""))
	text(x + pad + 7, cy + (sh - line_h("mono")) / 2, LD.fit(head, "mono", W - 2 * pad - 14 - (bw > 0 and bw + 10 or 0), 0.6), "mono", COL.text, 0.6)
	if bw > 0 then
		text_right(x + W - pad - 7, cy + (sh - line_h("mono")) / 2, string.upper(badges), "mono", COL.blue, 0.6)
	end
	cy = cy + sh + 6
	-- The vitals.
	local gap = 4
	local bw3 = (W - 2 * pad - 2 * gap) / 3
	local names = { { "p_health", COL.health, "HP" }, { "p_stamina", COL.stamina, "ST" }, { "p_mana", COL.mana, "MA" } }
	for i, n in ipairs(names) do
		local mx = tonumber(val(n[1], "max", 0)) or 0
		local v = tonumber(val(n[1], "value", 0)) or 0
		local pct = mx > 0 and math.floor(v * 100 / mx + 0.5) or 0
		bar(x + pad + (i - 1) * (bw3 + gap), cy, bw3, 14, mx > 0 and v / mx or 0, n[2], string.format("%s %d%%", n[3], pct))
	end
	cy = cy + 14 + 8
	-- The buttons.
	local hunting = (C.tank or {}).mode == "hunting"
	local monitoring = (C.tank or {}).mode == "monitoring"
	local bh = 30
	if compact then
		local bwid = (W - 2 * pad - 3 * gap) / 4
		button("p_hunt", x + pad, cy, bwid, bh, nil, { icon = hunting and "■" or "▶", on = hunting, tip = val("p_hunt", "text", "Start Hunt") })
		button("p_monitor", x + pad + (bwid + gap), cy, bwid, bh, nil, { icon = "◉", on = monitoring, tip = val("p_monitor", "text", "Start Mon") })
		button("p_cancel", x + pad + 2 * (bwid + gap), cy, bwid, bh, nil, { icon = "⊘", tip = "Cancel All: everything stops" })
		button("p_dashboard", x + pad + 3 * (bwid + gap), cy, bwid, bh, nil, { icon = "⌂", tip = "Big Brother" })
		cy = cy + bh + pad
		if C.S.lil_glance == true then
			cy = glance(x + pad, cy, W - 2 * pad)
		end
	else
		local big = math.max(92, math.floor(W * 0.16))
		button("p_hunt", x + pad, cy, big, bh, hunting and "STOP" or "HUNT", { icon = hunting and "■" or "▶", on = hunting, tip = val("p_hunt", "text", "Start Hunt") })
		local icons = { { "p_monitor", "◉", "Monitor", monitoring, "MONITOR" }, { "p_buff", "✦", "Buff", nil, "BUFF" }, { "p_restock", "⇄", "Resupply", nil, "RESUPPLY" },
			{ "p_rejoin", "☗", "Looking for a fellowship", nil, "LFG" }, { "p_next", "⇢", "Next quest step", nil, "NEXT" }, { "p_cancel", "⊘", "Cancel All: everything stops", nil, "CANCEL" } }
		local rest = W - 2 * pad - big - 8
		local iw = (rest - (#icons - 1) * gap) / #icons
		for i, b in ipairs(icons) do
			-- (Wide enough: the button's word beside its icon, as the old Lil Brother's buttons had.)
			local word = LD.measure(b[5], "title", 0.5) + LD.measure(b[2], "icon") + 22 <= iw and b[5] or nil
			button(b[1], x + pad + big + 8 + (i - 1) * (iw + gap), cy, iw, bh, word, { icon = b[2], on = b[4], tip = b[3] })
		end
		cy = cy + bh + 6
		-- The lines.
		local lines = {
			{ val("p_line", "text", ""), COL.dim },
			{ val("p_line2", "text", ""), (val("p_line2", "color", nil) ~= nil and val("p_line2", "color", nil) ~= "#A8A29A") and COL.red or COL.dim },
			{ val("p_doing", "text", ""), COL.blue },
			{ val("p_arrow", "text", ""), COL.dim },
		}
		if C.S.lil_glance == true then
			cy = glance(x + pad, cy, W - 2 * pad)
			lines = {}
		end
		for _, l in ipairs(lines) do
			for _, row in ipairs(LD.wrap(tostring(l[1] or ""), "body", W - 2 * pad, 3)) do
				text(x + pad, cy, row, "body", l[2])
				cy = cy + line_h("body") + 3
			end
		end
		cy = cy + 3
		-- The wide one.
		local half = (W - 2 * pad - gap) / 2
		local is = C.S.lil_glance == true
		button("lil_glance", x + pad, cy, half, 24, is and "SHOW LINES" or "AT A GLANCE", { icon = "☰", on = is, tip = is and "Lil Brother's lines again" or "XP, kills, a graph and what needs you" })
		button("p_dashboard", x + pad + half + gap, cy, half, 24, W >= 420 and "OPEN BIG BROTHER" or "OPEN", { icon = "⌂", tip = "Opens Big Brother" })
		cy = cy + 24 + 6
	end
	-- What a button does, while the pointer's over it; else the footer.
	rect(x, cy, W, 1, COL.line)
	cy = cy + 5
	local tip = nil
	for _, h in ipairs(hits) do
		if h.id == hover and h.tip ~= nil then
			tip = h.tip
		end
	end
	if tip ~= nil then
		text(x + pad, cy, string.upper(tostring(tip)), "mono", COL.blue, 0.6)
	else
		local engine = "?"
		pcall(function() engine = string.upper(require("rynth").name()) end)
		text(x + pad, cy, "V" .. tostring(C.VERSION), "mono", COL.faint, 0.6)
		text_center(x + W / 2, cy, LD.fit(engine, "mono", W / 2, 0.6), "mono", COL.faint, 0.6)
		text_right(x + W - pad - 10, cy, os.date("%H:%M"), "mono", COL.faint, 0.6)
	end
	cy = cy + line_h("mono") + 6
	local H = cy - y
	-- The panel under it all (first), with its rim.
	local WU, WV = (FONT.white[1] + 0.5) / FONT.width, (FONT.white[2] + 0.5) / FONT.height
	table.insert(cv.q, 1, { x, y, x + W, y + H, WU, WV, WU, WV, COL.bg })
	outline(x, y, W, H, COL.line_hi)
	-- Its grip (bottom right), and its right edge: dragged, it's sized.
	for i = 0, 2 do
		rect(x + W - 5 - i * 4, y + H - 5, 2, 2, COL.line_hi)
		rect(x + W - 5, y + H - 5 - i * 4, 2, 2, COL.line_hi)
	end
	hits[#hits + 1] = { id = "@size", x = x + W - 6, y = y + th, w = 6, h = H - th }
	hits[#hits + 1] = { id = "@size", x = x + W - 16, y = y + H - 16, w = 16, h = 16 }
	return W, H
end
LD.layout = layout

-- ---------------------------------------------------------------- the frame
-- The font sheet (draw.lua's): the tests read it here too.
LD.decode, LD.decode_into = DR.decode, DR.decode_into
function LD.upload()
	return DR.upload(function(ok)
		if ok then
			dirty = true
			LD.draw()
			IM.flush()
		elseif LD.on_failed ~= nil then
			LD.failed = DR.failed
			pcall(LD.on_failed)
		end
	end)
end

local function place(W, H)
	local s = IM.screen
	local p = LD.pos or C.S.lil_pos
	local x, y
	if type(p) == "table" and tonumber(p.x) and tonumber(p.y) then
		x, y = tonumber(p.x), tonumber(p.y)
	else
		x, y = s.width - W - 24, 80
	end
	x = math.max(0, math.min(s.width - W, x))
	y = math.max(0, math.min(s.height - H, y))
	return x, y
end

function LD.draw()
	if not LD.open then
		last_rect = nil
		IM.remove(WIN)
		IM.flush()
		return
	end
	if not LD.upload() then
		return
	end
	-- (One drawing at a time: what changed meanwhile is drawn as it ends.)
	if LD.drawing then
		dirty = true
		return
	end
	LD.drawing = true
	local tries = 0
	repeat
		tries = tries + 1
		-- Laid out at the origin, then placed.
		local W, H = layout(0, 0)
		local x, y = place(W, H)
		local here = cv
		here:shift(x, y)
		for _, h in ipairs(hits) do
			h.x, h.y = h.x + x, h.y + y
		end
		dirty = false
		local okp, data, vb, ib = pcall(here.pack, here)
		if not okp then
			C.info("Lil Brother: %s", tostring(data))
			break
		end
		if LD.open then
			last_rect = { x, y, W, H }
			IM.set(WIN, { rect = { x, y, W, H }, data = data, vb = vb, ib = ib,
				cmds = { { clip = { x, y, x + W, y + H }, texture = DR.TEX, first = 0, count = (ib / 4) } },
				captures = { pointer = true, keyboard = false, text = false },
				cursor = dragging and "move" or ((sizing or hover == "@size") and "resize-nwse") or (hover ~= nil and hover ~= "@drag" and "hand" or "arrow"), owner = LD })
			drawn_at = os.clock()
		end
	until not dirty or tries >= 4
	LD.drawing = false
	if not LD.open then
		IM.remove(WIN)
	end
	IM.flush()
end

-- Each of Big Brother's frames: drawn again when something changed (and its clock each half minute).
function LD.tick()
	if not LD.open then
		return
	end
	if dirty or os.clock() - drawn_at >= (C.S.lil_glance == true and 5 or 30) then
		LD.draw()
	end
end

function LD.show()
	LD.open = true
	dirty = true
	LD.draw()
end
function LD.close()
	LD.open = false
	LD.draw()
end
function LD.toggle()
	if LD.open then
		LD.close()
	else
		LD.show()
	end
	return LD.open
end
function LD.changed()
	dirty = true
end

-- ---------------------------------------------------------------- the pointer
local function hit(x, y)
	for i = #hits, 1, -1 do
		local h = hits[i]
		if x >= h.x and x < h.x + h.w and y >= h.y and y < h.y + h.h then
			return h.id
		end
	end
	return nil
end
LD.hit = hit
function LD.hits_now()
	return hits
end

-- A press let go on the button it began on: that button (main.lua's click handler, as the declared one's).
LD.on_click = nil
function LD.input(e)
	if type(e) ~= "table" or (e.window ~= nil and e.window ~= WIN) then
		return
	end
	local k = e.kind
	if k == "move" then
		if sizing ~= nil then
			local compact = C.S.lil_compact == true
			local w = math.max(compact and LD.MIN_COMPACT or LD.MIN_FULL, math.min(sizing.w0 + (e.x - sizing.mx), (IM.screen.width or 1920) - 20))
			if compact then
				C.S.lil_wc = math.floor(w)
			else
				C.S.lil_w = math.floor(w)
			end
			dirty = true
			return
		end
		if dragging ~= nil and last_rect ~= nil then
			-- (Kept on the screen as it goes.)
			local sw, sh = IM.screen.width, IM.screen.height
			LD.pos = { x = math.max(0, math.min(sw - last_rect[3], dragging.x0 + (e.x - dragging.mx))),
				y = math.max(0, math.min(sh - last_rect[4], dragging.y0 + (e.y - dragging.my))) }
			dirty = true
			return
		end
		local h = hit(e.x, e.y)
		if h ~= hover then
			hover = h
			dirty = true
		end
	elseif k == "left" then
		if hover ~= nil and dragging == nil then
			hover = nil
			dirty = true
		end
	elseif k == "down" and e.button == "left" then
		local h = hit(e.x, e.y)
		if h == "@drag" and last_rect ~= nil then
			dragging = { mx = e.x, my = e.y, x0 = last_rect[1], y0 = last_rect[2] }
		elseif h == "@size" and last_rect ~= nil then
			sizing = { mx = e.x, w0 = last_rect[3] }
		else
			pressed = h
		end
		dirty = true
	elseif k == "up" and e.button == "left" then
		if sizing ~= nil then
			sizing = nil
			C.save()
		elseif dragging ~= nil then
			dragging = nil
			if LD.pos ~= nil then
				C.S.lil_pos = { x = math.floor(LD.pos.x), y = math.floor(LD.pos.y) }
				C.save()
			end
		else
			local h = hit(e.x, e.y)
			local was = pressed
			pressed = nil
			if was ~= nil and h == was then
				if was == "lil_close" then
					LD.close()
					if LD.on_closed ~= nil then
						LD.on_closed()
					end
				elseif was == "lil_glance" then
					C.S.lil_glance = not (C.S.lil_glance == true)
					C.save()
				elseif LD.on_click ~= nil then
					LD.on_click(was)
				end
			end
		end
		dirty = true
	end
end
-- (imm.lua hands it the pointer on its window; what the pointer changed is drawn at once: a hover, a press, a drag.)
local handle = LD.input
LD.input = function(e)
	handle(e)
	if dirty and LD.open then
		LD.draw()
	end
end
IM.on_screen[#IM.on_screen + 1] = function()
	dirty = true
end

return LD
