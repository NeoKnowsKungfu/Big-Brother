-- Lil Brother, drawn by Big Brother itself (24 Dec: "the black box, clean lines and modern design" of RynthAI's
-- windows, in blue). Pyreal draws a plugin's declared windows in its own look, with no say over the background,
-- the lines or the letters; a window of the plugin's own drawing (Pyreal's ui.immediate) is every pixel the
-- plugin's. Its letters are pictures (lilfont.rgba, from tools/make_lilfont.py); it shows what the declared Lil
-- Brother shows (main.lua sets the same lines here), and its buttons do what the declared one's do.

local C = require("core")
local LD = {}

local FONT = require("lilfont")
local TEX = 1
local WIN = 1

-- The look: near-black panels, thin lines, blue for what's live.
local COL = {
	bg = { 9, 12, 16, 242 }, panel = { 13, 18, 24, 255 }, line = { 40, 56, 72, 255 }, line_hi = { 58, 82, 104, 255 },
	text = { 228, 236, 244, 255 }, dim = { 132, 146, 160, 255 }, faint = { 86, 100, 114, 255 },
	blue = { 64, 166, 255, 255 }, blue_dim = { 28, 78, 124, 255 }, red = { 236, 92, 92, 255 }, amber = { 232, 176, 74, 255 },
	btn = { 15, 21, 28, 255 }, hover = { 24, 34, 46, 255 }, press = { 18, 56, 90, 255 },
	health = { 190, 58, 58, 255 }, stamina = { 196, 150, 46, 255 }, mana = { 44, 120, 220, 255 }, bar_bg = { 22, 28, 36, 255 },
}
LD.COL = COL
LD.FULL_W, LD.COMPACT_W = 340, 236

LD.v = {}
LD.pos = nil
LD.open = false
LD.ready = false
LD.screen = { width = 1920, height = 1080, scale = 1 }
local hover, pressed, dragging = nil, nil, nil
local dirty, drawn_at = true, -100
local hits = {}
local last_rect = nil

-- Whether Pyreal can show a window of Big Brother's own drawing (and it's wanted).
function LD.available()
	local ok, has = pcall(function() return host.has("ui.immediate") end)
	return ok and has == true and type(ui.immediate) == "table" and C.S.lil_drawn ~= false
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

-- ---------------------------------------------------------------- drawing
local quads = {}
local function quad(x0, y0, x1, y1, u0, v0, u1, v1, c)
	local n = #quads + 1
	quads[n] = { x0, y0, x1, y1, u0, v0, u1, v1, c }
	if n % 24 == 0 then
		C.breathe(0.5)
	end
end
local WU, WV = (FONT.white[1] + 0.5) / FONT.width, (FONT.white[2] + 0.5) / FONT.height
local function rect(x, y, w, h, c)
	quad(x, y, x + w, y + h, WU, WV, WU, WV, c)
end
local function outline(x, y, w, h, c, t)
	t = t or 1
	rect(x, y, w, t, c)
	rect(x, y + h - t, w, t, c)
	rect(x, y + t, t, h - 2 * t, c)
	rect(x + w - t, y + t, t, h - 2 * t, c)
end

local function codes(s)
	local out = {}
	local ok = pcall(function()
		for _, cp in utf8.codes(s) do
			out[#out + 1] = cp
		end
	end)
	if not ok then
		out = {}
		for i = 1, #s do
			out[i] = string.byte(s, i)
		end
	end
	return out
end
-- A line's width in a font, with `spacing` between its letters.
function LD.measure(s, font, spacing)
	local f = FONT.fonts[font]
	local w = 0
	for _, cp in ipairs(codes(tostring(s or ""))) do
		local g = f.glyphs[cp] or f.glyphs[63]
		w = w + (g and g[7] or 0) + (spacing or 0)
	end
	return w
end
-- A line cut to fit `most` wide, with an ellipsis.
function LD.fit(s, font, most, spacing)
	s = tostring(s or "")
	if LD.measure(s, font, spacing) <= most then
		return s
	end
	local cps = codes(s)
	local f = FONT.fonts[font]
	local dots = (f.glyphs[8230] and f.glyphs[8230][7]) or LD.measure("...", font)
	local w, n = 0, 0
	for i, cp in ipairs(cps) do
		local g = f.glyphs[cp] or f.glyphs[63]
		local adv = (g and g[7] or 0) + (spacing or 0)
		if w + adv + dots > most then
			break
		end
		w, n = w + adv, i
	end
	local parts = {}
	for i = 1, n do
		parts[i] = utf8.char(cps[i])
	end
	return table.concat(parts) .. (f.glyphs[8230] and "…" or "...")
end
-- A line's parts (between its "|"s) laid out in rows `most` wide, each part whole where it fits; at most `rows` rows.
function LD.wrap(s, font, most, rows)
	local out = {}
	if s == nil or s == "" then
		return out
	end
	local SEP = "  ·  "
	local cur = nil
	local parts = {}
	for part in string.gmatch(s .. "|", "%s*(.-)%s*|") do
		if part ~= "" then
			parts[#parts + 1] = part
		end
	end
	for _, part in ipairs(parts) do
		local try = cur == nil and part or (cur .. SEP .. part)
		if LD.measure(try, font) <= most then
			cur = try
		else
			if cur ~= nil then
				out[#out + 1] = cur
			end
			cur = part
		end
	end
	if cur ~= nil then
		out[#out + 1] = cur
	end
	if #out > rows then
		local cut = {}
		for i = 1, rows - 1 do
			cut[i] = out[i]
		end
		cut[rows] = table.concat(out, SEP, rows)
		out = cut
	end
	for i, r in ipairs(out) do
		out[i] = LD.fit(r, font, most)
	end
	return out
end

-- Text from its top left; answers its width.
local function text(x, y, s, font, c, spacing)
	local f = FONT.fonts[font]
	local sc = FONT.scale
	local base = y + f.ascent
	local pen = x
	for _, cp in ipairs(codes(tostring(s or ""))) do
		local g = f.glyphs[cp] or f.glyphs[63]
		if g ~= nil then
			if g[3] > 0 then
				local gx, gy = pen + g[5], base + g[6]
				quad(gx, gy, gx + g[3] / sc, gy + g[4] / sc, g[1] / FONT.width, g[2] / FONT.height,
					(g[1] + g[3]) / FONT.width, (g[2] + g[4]) / FONT.height, c)
			end
			pen = pen + g[7] + (spacing or 0)
		end
	end
	return pen - x
end
local function text_right(xr, y, s, font, c, spacing)
	return text(xr - LD.measure(s, font, spacing), y, s, font, c, spacing)
end
local function text_center(xc, y, s, font, c, spacing)
	return text(xc - LD.measure(s, font, spacing) / 2, y, s, font, c, spacing)
end
local function line_h(font)
	local f = FONT.fonts[font]
	return f.ascent + f.descent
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

-- The window's whole drawing, from its top left.
local function layout(x, y)
	quads, hits = {}, {}
	local compact = C.S.lil_compact == true
	local W = compact and LD.COMPACT_W or LD.FULL_W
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
	hits[#hits + 1] = { id = "@drag", x = x, y = y, w = W - pad - 44, h = th }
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
		button("p_cancel", x + pad + 2 * (bwid + gap), cy, bwid, bh, nil, { icon = "⊘", tip = "Cancel" })
		button("p_dashboard", x + pad + 3 * (bwid + gap), cy, bwid, bh, nil, { icon = "⌂", tip = "Big Brother" })
		cy = cy + bh + pad
	else
		local big = 92
		button("p_hunt", x + pad, cy, big, bh, hunting and "STOP" or "HUNT", { icon = hunting and "■" or "▶", on = hunting, tip = val("p_hunt", "text", "Start Hunt") })
		local icons = { { "p_monitor", "◉", "Monitor", monitoring }, { "p_buff", "✦", "Buff" }, { "p_restock", "⇄", "Resupply" },
			{ "p_rejoin", "☗", "Looking for a fellowship" }, { "p_next", "⇢", "Next quest step" }, { "p_cancel", "⊘", "Cancel" } }
		local rest = W - 2 * pad - big - 8
		local iw = (rest - (#icons - 1) * gap) / #icons
		for i, b in ipairs(icons) do
			button(b[1], x + pad + big + 8 + (i - 1) * (iw + gap), cy, iw, bh, nil, { icon = b[2], on = b[4], tip = b[3] })
		end
		cy = cy + bh + 6
		-- The lines.
		local lines = {
			{ val("p_line", "text", ""), COL.dim },
			{ val("p_line2", "text", ""), (val("p_line2", "color", nil) ~= nil and val("p_line2", "color", nil) ~= "#A8A29A") and COL.red or COL.dim },
			{ val("p_doing", "text", ""), COL.blue },
			{ val("p_arrow", "text", ""), COL.dim },
		}
		for _, l in ipairs(lines) do
			for _, row in ipairs(LD.wrap(tostring(l[1] or ""), "body", W - 2 * pad, 3)) do
				text(x + pad, cy, row, "body", l[2])
				cy = cy + line_h("body") + 3
			end
		end
		cy = cy + 3
		-- The wide one.
		button("p_dashboard", x + pad, cy, W - 2 * pad, 24, "OPEN BIG BROTHER", { icon = "⌂" })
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
		text_right(x + W - pad, cy, os.date("%H:%M"), "mono", COL.faint, 0.6)
	end
	cy = cy + line_h("mono") + 6
	local H = cy - y
	-- The panel under it all (first), with its rim.
	table.insert(quads, 1, { x, y, x + W, y + H, WU, WV, WU, WV, COL.bg })
	outline(x, y, W, H, COL.line_hi)
	return W, H
end
LD.layout = layout

-- ---------------------------------------------------------------- the frame
local function pack(quads)
	local n = #quads
	local vb, ib = n * 4 * 20, n * 6 * 4
	local data = buffer.create(vb + ib)
	local o = 0
	for qi, q in ipairs(quads) do
		if qi % 6 == 0 then
			C.breathe(1)
		end
		local c = q[9]
		local corners = { { q[1], q[2], q[5], q[6] }, { q[3], q[2], q[7], q[6] }, { q[3], q[4], q[7], q[8] }, { q[1], q[4], q[5], q[8] } }
		for _, v in ipairs(corners) do
			buffer.writef32(data, o, v[1])
			buffer.writef32(data, o + 4, v[2])
			buffer.writef32(data, o + 8, v[3])
			buffer.writef32(data, o + 12, v[4])
			buffer.writeu8(data, o + 16, c[1])
			buffer.writeu8(data, o + 17, c[2])
			buffer.writeu8(data, o + 18, c[3])
			buffer.writeu8(data, o + 19, c[4])
			o = o + 20
		end
	end
	for i = 0, n - 1 do
		if i % 24 == 23 then
			C.breathe(1)
		end
		local b = i * 4
		local idx = { b, b + 1, b + 2, b, b + 2, b + 3 }
		for _, k in ipairs(idx) do
			buffer.writeu32(data, o, k)
			o = o + 4
		end
	end
	return data, vb, ib, n * 6
end

-- The font sheet's pixels from its text (tools/make_lilfont.py says how it's written): white, at each one's alpha.
-- `st` is where the reading is ({ src, i, run }); `npix` pixels go into `px` from its start. A pause every few
-- hundred characters, so no step of it is long.
local CLEAR = 0x00FFFFFF
function LD.decode_into(st, px, npix)
	local src, i, run = st.src, st.i, st.run
	local n = #src
	local o, last = 0, npix * 4
	local since = 0
	while o < last do
		if run > 0 then
			local k = math.min(run, (last - o) / 4, 64)
			for _ = 1, k do
				buffer.writeu32(px, o, CLEAR)
				o = o + 4
			end
			run = run - k
			since = since + k / 8
		elseif i > n then
			buffer.writeu32(px, o, CLEAR)
			o = o + 4
		else
			local c = string.byte(src, i)
			if c <= 95 then
				buffer.writeu32(px, o, CLEAR + math.floor((c - 32) * 255 / 63 + 0.5) * 0x1000000)
				o = o + 4
				i = i + 1
			elseif c == 126 then
				run = (string.byte(src, i + 1) - 33) * 90 + (string.byte(src, i + 2) - 33)
				i = i + 3
			else
				run = c - 95
				i = i + 1
			end
			since = since + 1
		end
		if since >= 64 then
			since = 0
			C.breathe(0.15)
		end
	end
	st.i, st.run = i, run
end
-- The whole sheet (for the tests).
function LD.decode(src, w, h)
	local px = buffer.create(w * h * 4)
	LD.decode_into({ src = src, i = 1, run = 0 }, px, w * h)
	return px
end

-- The font sheet to Pyreal, once, in parts (each a small piece of a frame's time).
LD.uploading = false
function LD.upload()
	if LD.ready or LD.uploading then
		return LD.ready
	end
	LD.uploading = true
	C.spawn("Lil Brother's letters", function()
		local ok, err = pcall(function()
			local src = files.package("lilfont.txt")
			if src == nil then
				error("lilfont.txt is missing")
			end
			ui.immediate.texture(TEX, FONT.width, FONT.height, nil)
			local rows = 16
			local st = { src = src, i = 1, run = 0 }
			for top = 0, FONT.height - 1, rows do
				local h = math.min(rows, FONT.height - top)
				local part = buffer.create(h * FONT.width * 4)
				LD.decode_into(st, part, h * FONT.width)
				ui.immediate.region(TEX, 0, top, FONT.width, h, part)
				C.breathe(10)
			end
		end)
		LD.uploading = false
		LD.ready = ok
		LD.failed = not ok and tostring(err) or nil
		if ok then
			dirty = true
			LD.draw()
		else
			C.info("Lil Brother: its own drawing isn't possible here (%s); the usual one instead.", tostring(err))
			if LD.on_failed ~= nil then
				pcall(LD.on_failed)
			end
		end
	end)
	return false
end

local function place(W, H)
	local s = LD.screen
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

local function clear()
	if last_rect ~= nil then
		last_rect = nil
		pcall(function() ui.immediate.frame({ windows = {} }, buffer.create(0)) end)
	end
end
function LD.draw()
	-- (One drawing at a time: what changed meanwhile, or a close, is drawn as it ends.)
	if LD.drawing then
		dirty = true
		return
	end
	LD.drawing = true
	local tries = 0
	repeat
		tries = tries + 1
		if not LD.open then
			break
		end
		if not LD.upload() then
			break
		end
		-- Measured once at the origin, then drawn where it stands.
		local W, H = layout(0, 0)
		local x, y = place(W, H)
		for _, q in ipairs(quads) do
			q[1], q[2], q[3], q[4] = q[1] + x, q[2] + y, q[3] + x, q[4] + y
		end
		for _, h in ipairs(hits) do
			h.x, h.y = h.x + x, h.y + y
		end
		dirty = false
		local okp, data, vb, ib, count = pcall(pack, quads)
		if not okp then
			C.info("Lil Brother: %s", tostring(data))
			break
		end
		if LD.open then
			last_rect = { x, y, W, H }
			local ok, err = pcall(function() ui.immediate.frame({ windows = { {
				id = WIN, rect = { x, y, W, H },
				captures = { pointer = true, keyboard = false, text = false },
				cursor = dragging and "move" or (hover ~= nil and hover ~= "@drag" and "hand" or "arrow"),
				lists = { { vertices = { at = 0, len = vb }, indices = { at = vb, len = ib },
					commands = { { clip = { x, y, x + W, y + H }, texture = TEX, first = 0, count = count } } } },
			} } }, data) end)
			if not ok then
				C.info("Lil Brother: a frame refused: %s", tostring(err))
			end
			drawn_at = os.clock()
		end
	until not dirty or tries >= 4
	if not LD.open then
		clear()
	end
	LD.drawing = false
end

-- Each of Big Brother's frames: drawn again when something changed (and its clock each half minute).
function LD.tick()
	if not LD.open then
		return
	end
	if dirty or os.clock() - drawn_at >= 30 then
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

-- A press let go on the button it began on: that button (main.lua's click handler, as the declared one's).
LD.on_click = nil
function LD.input(e)
	if type(e) ~= "table" or (e.window ~= nil and e.window ~= WIN) then
		return
	end
	local k = e.kind
	if k == "move" then
		if dragging ~= nil and last_rect ~= nil then
			-- (Kept on the screen as it goes.)
			local sw, sh = LD.screen.width, LD.screen.height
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
		else
			pressed = h
		end
		dirty = true
	elseif k == "up" and e.button == "left" then
		if dragging ~= nil then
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
				elseif LD.on_click ~= nil then
					LD.on_click(was)
				end
			end
		end
		dirty = true
	end
end
-- (What the pointer changed is drawn at once: a hover, a press, a drag.)
C.on("ui.immediate.input", function(e)
	pcall(LD.input, e)
	if dirty and LD.open then
		LD.draw()
	end
end)
C.on("ui.immediate.screen", function(e)
	if type(e) == "table" then
		LD.screen = { width = tonumber(e.width) or 1920, height = tonumber(e.height) or 1080, scale = tonumber(e.scale) or 1 }
		dirty = true
	end
end)

return LD
