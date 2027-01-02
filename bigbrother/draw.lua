-- Big Brother's own drawing (Pyreal's ui.immediate), shared by every window it draws: the look (RynthAI's black
-- box and thin lines, in blue), the letters (a font sheet, lilfont.txt, made by tools/make_lilfont.py), and a
-- canvas each window draws into: rectangles, lines and text, as quads, in commands each with its own clip.

local C = require("core")
local DR = {}

local FONT = require("lilfont")
DR.FONT = FONT
DR.TEX = 1

-- The look: near-black panels, thin lines, blue for what's live.
DR.COL = {
	bg = { 9, 12, 16, 242 }, panel = { 13, 18, 24, 255 }, line = { 40, 56, 72, 255 }, line_hi = { 58, 82, 104, 255 },
	text = { 228, 236, 244, 255 }, dim = { 132, 146, 160, 255 }, faint = { 86, 100, 114, 255 },
	blue = { 64, 166, 255, 255 }, blue_dim = { 28, 78, 124, 255 }, red = { 236, 92, 92, 255 }, amber = { 232, 176, 74, 255 },
	green = { 110, 210, 140, 255 },
	btn = { 15, 21, 28, 255 }, hover = { 24, 34, 46, 255 }, press = { 18, 56, 90, 255 }, field = { 7, 10, 13, 255 },
	select = { 20, 52, 84, 255 }, stripe = { 12, 16, 21, 255 },
	health = { 190, 58, 58, 255 }, stamina = { 196, 150, 46, 255 }, mana = { 44, 120, 220, 255 }, bar_bg = { 22, 28, 36, 255 },
}

-- Colour schemes (Settings > Extra Settings, Big Brother's colour), as RynthAI lets you choose its own: what's
-- live, selected and outlined is drawn in the chosen colour; panels stay near-black, health red, mana blue. The
-- look's colours are changed in place, so every window and Lil Brother has them at its next drawing.
DR.THEMES = {
	{ "Blue", { 64, 166, 255 } }, { "Red", { 236, 76, 76 } }, { "Green", { 84, 206, 120 } }, { "White", { 226, 230, 236 } },
	{ "Purple", { 170, 110, 255 } }, { "Orange", { 255, 146, 52 } }, { "Teal", { 48, 200, 196 } }, { "Pink", { 255, 102, 178 } },
	{ "Gold", { 232, 190, 72 } },
}
DR.THEME_NAMES = {}
for _, t in ipairs(DR.THEMES) do
	DR.THEME_NAMES[#DR.THEME_NAMES + 1] = t[1]
end
DR.theme_name = "Blue"
local function mix(dst, acc, k, base)
	for i = 1, 3 do
		dst[i] = math.max(0, math.min(255, math.floor((base or 0) + acc[i] * k + 0.5)))
	end
end
-- Answers whether the scheme changed.
function DR.theme(name)
	local acc = nil
	for _, t in ipairs(DR.THEMES) do
		if t[1] == name then
			acc = t[2]
		end
	end
	if acc == nil then
		name, acc = "Blue", DR.THEMES[1][2]
	end
	local was = DR.theme_name
	DR.theme_name = name
	local c = DR.COL
	mix(c.blue, acc, 1)
	mix(c.blue_dim, acc, 0.44)
	mix(c.select, acc, 0.31)
	mix(c.press, acc, 0.34)
	mix(c.hover, acc, 0.07, 18)
	mix(c.line, acc, 0.15, 30)
	mix(c.line_hi, acc, 0.22, 44)
	return was ~= name
end

-- A "#RRGGBB" color as the look's: Big Brother's own colors (main.lua's GOOD, WARN, BAD, DIM, ACCENT) brought over.
local NAMED = {
	["#7CD992"] = DR.COL.green, ["#F0C955"] = DR.COL.amber, ["#F0736A"] = DR.COL.red, ["#A8A29A"] = DR.COL.dim,
	["#8FC7F0"] = DR.COL.blue, ["#E8B04A"] = DR.COL.amber,
}
local parsed = {}
function DR.color(c, default)
	if type(c) == "table" then
		return c
	end
	if type(c) ~= "string" then
		return default or DR.COL.text
	end
	local up = string.upper(c)
	if NAMED[up] then
		return NAMED[up]
	end
	local got = parsed[up]
	if got == nil then
		local r, g, b = string.match(up, "^#(%x%x)(%x%x)(%x%x)")
		got = r and { tonumber(r, 16), tonumber(g, 16), tonumber(b, 16), 255 } or false
		parsed[up] = got
	end
	return got or default or DR.COL.text
end

-- ---------------------------------------------------------------- the letters
local WU, WV = (FONT.white[1] + 0.5) / FONT.width, (FONT.white[2] + 0.5) / FONT.height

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
DR.codes = codes
local function glyph(f, cp)
	if cp == 160 then
		cp = 32
	end
	return f.glyphs[cp] or f.glyphs[63]
end
function DR.line_h(font)
	local f = FONT.fonts[font]
	return f.ascent + f.descent
end
-- A line's width in a font, with `spacing` between its letters. (Kept for each text: windows measure the same
-- words again and again.)
local widths = {}
local widths_n = 0
function DR.measure(s, font, spacing)
	s = tostring(s or "")
	local key = font .. (spacing or 0) .. "\0" .. s
	local w = widths[key]
	if w ~= nil then
		return w
	end
	local f = FONT.fonts[font]
	w = 0
	for i, cp in ipairs(codes(s)) do
		local g = glyph(f, cp)
		w = w + (g and g[7] or 0) + (spacing or 0)
		if i % 64 == 0 then
			C.breathe(0.3)
		end
	end
	if widths_n > 20000 then
		widths, widths_n = {}, 0
	end
	widths[key], widths_n = w, widths_n + 1
	return w
end
-- A line cut to fit `most` wide, with an ellipsis.
function DR.fit(s, font, most, spacing)
	s = tostring(s or "")
	if DR.measure(s, font, spacing) <= most then
		return s
	end
	local cps = codes(s)
	local f = FONT.fonts[font]
	local dots = (f.glyphs[8230] and f.glyphs[8230][7]) or DR.measure("...", font)
	local w, n = 0, 0
	for i, cp in ipairs(cps) do
		local g = glyph(f, cp)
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
function DR.wrap_parts(s, font, most, rows)
	local out = {}
	if s == nil or s == "" then
		return out
	end
	local SEP = "  ·  "
	local cur = nil
	for part in string.gmatch(s .. "|", "%s*(.-)%s*|") do
		if part ~= "" then
			local try = cur == nil and part or (cur .. SEP .. part)
			if DR.measure(try, font) <= most then
				cur = try
			else
				if cur ~= nil then
					out[#out + 1] = cur
				end
				cur = part
			end
		end
	end
	if cur ~= nil then
		out[#out + 1] = cur
	end
	if rows ~= nil and #out > rows then
		local cut = {}
		for i = 1, rows - 1 do
			cut[i] = out[i]
		end
		cut[rows] = table.concat(out, SEP, rows)
		out = cut
	end
	for i, r in ipairs(out) do
		out[i] = DR.fit(r, font, most)
	end
	return out
end
-- Text broken at its words into lines `most` wide (its own line breaks kept).
function DR.wrap_words(s, font, most)
	local out = {}
	s = tostring(s or "")
	for para in string.gmatch(s .. "\n", "(.-)\n") do
		local cur = nil
		for word in string.gmatch(para, "%S+") do
			local try = cur == nil and word or (cur .. " " .. word)
			if cur ~= nil and DR.measure(try, font) > most then
				out[#out + 1] = cur
				cur = word
			else
				cur = try
			end
			if DR.measure(cur, font) > most then
				out[#out + 1] = DR.fit(cur, font, most)
				cur = nil
			end
		end
		out[#out + 1] = cur or ""
	end
	return out
end

-- ---------------------------------------------------------------- a canvas
-- Quads in commands, each command with its clip (left, top, right, bottom). What lies wholly outside the clip is
-- left out.
local CV = {}
CV.__index = CV
function DR.canvas()
	return setmetatable({ q = {}, cmds = {}, cl = nil }, CV)
end
function CV:clip(l, t, r, b)
	local cur = self.cmds[#self.cmds]
	if cur ~= nil and cur.first == #self.q then
		cur.clip = { l, t, r, b }
	else
		self.cmds[#self.cmds + 1] = { clip = { l, t, r, b }, first = #self.q }
	end
	self.cl = { l, t, r, b }
end
function CV:get_clip()
	return self.cl
end
function CV:quad(x0, y0, x1, y1, u0, v0, u1, v1, c)
	local cl = self.cl
	if cl ~= nil and (x1 <= cl[1] or x0 >= cl[3] or y1 <= cl[2] or y0 >= cl[4]) then
		return
	end
	local q = self.q
	local n = #q + 1
	q[n] = { x0, y0, x1, y1, u0, v0, u1, v1, c }
	if n % 24 == 0 then
		C.breathe(0.5)
	end
end
function CV:rect(x, y, w, h, c)
	if w > 0 and h > 0 then
		self:quad(x, y, x + w, y + h, WU, WV, WU, WV, c)
	end
end
-- A piece with a sloping top and bottom (a graph's line, or the ground under it): from x0 to x1, its top going from `t0` to
-- `t1` and its bottom from `b0` to `b1`.
function CV:slope(x0, x1, t0, t1, b0, b1, c)
	local n = #self.q
	self:quad(x0, math.min(t0, t1), x1, math.max(b0, b1), WU, WV, WU, WV, c)
	local q = self.q[#self.q]
	if #self.q > n then
		q[10], q[11], q[12], q[13] = t0, t1, b1, b0
	end
end
function CV:outline(x, y, w, h, c, t)
	t = t or 1
	self:rect(x, y, w, t, c)
	self:rect(x, y + h - t, w, t, c)
	self:rect(x, y + t, t, h - 2 * t, c)
	self:rect(x + w - t, y + t, t, h - 2 * t, c)
end
-- Text from its top left; answers its width.
function CV:text(x, y, s, font, c, spacing)
	local f = FONT.fonts[font]
	local sc = FONT.scale
	local cl = self.cl
	if cl ~= nil and (y > cl[4] or y + f.ascent + f.descent < cl[2] or x > cl[3]) then
		return DR.measure(s, font, spacing)
	end
	local base = y + f.ascent
	local pen = x
	for _, cp in ipairs(codes(tostring(s or ""))) do
		local g = glyph(f, cp)
		if g ~= nil then
			if g[3] > 0 then
				local gx, gy = pen + g[5], base + g[6]
				self:quad(gx, gy, gx + g[3] / sc, gy + g[4] / sc, g[1] / FONT.width, g[2] / FONT.height,
					(g[1] + g[3]) / FONT.width, (g[2] + g[4]) / FONT.height, c)
			end
			pen = pen + g[7] + (spacing or 0)
			if cl ~= nil and pen > cl[3] then
				break
			end
		end
	end
	return pen - x
end
function CV:text_right(xr, y, s, font, c, spacing)
	return self:text(xr - DR.measure(s, font, spacing), y, s, font, c, spacing)
end
function CV:text_center(xc, y, s, font, c, spacing)
	return self:text(xc - DR.measure(s, font, spacing) / 2, y, s, font, c, spacing)
end
-- Moved by (dx, dy): every quad and clip (a window laid out at its origin, then placed).
function CV:shift(dx, dy)
	for _, q in ipairs(self.q) do
		q[1], q[2], q[3], q[4] = q[1] + dx, q[2] + dy, q[3] + dx, q[4] + dy
		if q[10] ~= nil then
			q[10], q[11], q[12], q[13] = q[10] + dy, q[11] + dy, q[12] + dy, q[13] + dy
		end
	end
	for _, c in ipairs(self.cmds) do
		local k = c.clip
		c.clip = { k[1] + dx, k[2] + dy, k[3] + dx, k[4] + dy }
	end
end
-- The canvas as Pyreal takes it: one buffer of vertices then indices, and its commands.
function CV:pack()
	local quads = self.q
	local n = #quads
	local vb, ib = n * 4 * 20, n * 6 * 4
	local data = buffer.create(math.max(1, vb + ib))
	local o = 0
	for qi, q in ipairs(quads) do
		if qi % 6 == 0 then
			C.breathe(1)
		end
		local c = q[9]
		local r, g, b, a = c[1], c[2], c[3], c[4]
		local x0, y0, x1, y1, u0, v0, u1, v1 = q[1], q[2], q[3], q[4], q[5], q[6], q[7], q[8]
		buffer.writef32(data, o, x0)
		buffer.writef32(data, o + 4, q[10] or y0)
		buffer.writef32(data, o + 8, u0)
		buffer.writef32(data, o + 12, v0)
		buffer.writef32(data, o + 20, x1)
		buffer.writef32(data, o + 24, q[11] or y0)
		buffer.writef32(data, o + 28, u1)
		buffer.writef32(data, o + 32, v0)
		buffer.writef32(data, o + 40, x1)
		buffer.writef32(data, o + 44, q[12] or y1)
		buffer.writef32(data, o + 48, u1)
		buffer.writef32(data, o + 52, v1)
		buffer.writef32(data, o + 60, x0)
		buffer.writef32(data, o + 64, q[13] or y1)
		buffer.writef32(data, o + 68, u0)
		buffer.writef32(data, o + 72, v1)
		for k = 0, 3 do
			local p = o + k * 20 + 16
			buffer.writeu8(data, p, r)
			buffer.writeu8(data, p + 1, g)
			buffer.writeu8(data, p + 2, b)
			buffer.writeu8(data, p + 3, a)
		end
		o = o + 80
	end
	for i = 0, n - 1 do
		if i % 24 == 23 then
			C.breathe(1)
		end
		local b = i * 4
		buffer.writeu32(data, o, b)
		buffer.writeu32(data, o + 4, b + 1)
		buffer.writeu32(data, o + 8, b + 2)
		buffer.writeu32(data, o + 12, b)
		buffer.writeu32(data, o + 16, b + 2)
		buffer.writeu32(data, o + 20, b + 3)
		o = o + 24
	end
	local cmds = {}
	-- (What was drawn before the first clip: a command of its own, unclipped.)
	local first = self.cmds[1] and self.cmds[1].first or n
	if first > 0 then
		cmds[1] = { clip = { -100000, -100000, 100000, 100000 }, texture = DR.TEX, first = 0, count = first * 6 }
	end
	for i, c in ipairs(self.cmds) do
		local last = (self.cmds[i + 1] and self.cmds[i + 1].first or n)
		if last > c.first then
			cmds[#cmds + 1] = { clip = c.clip, texture = DR.TEX, first = c.first * 6, count = (last - c.first) * 6 }
		end
	end
	return data, vb, ib, cmds
end

-- ---------------------------------------------------------------- the font sheet, to Pyreal once
-- The sheet's pixels from its text: white, at each one's alpha. `st` is where the reading is ({ src, i, run });
-- `npix` pixels go into `px` from its start. A pause every few hundred characters, so no step of it is long.
local CLEAR = 0x00FFFFFF
function DR.decode_into(st, px, npix)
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
function DR.decode(src, w, h)
	local px = buffer.create(w * h * 4)
	DR.decode_into({ src = src, i = 1, run = 0 }, px, w * h)
	return px
end

DR.ready, DR.uploading, DR.failed = false, false, nil
DR.waiting = {}
-- `then_fn` once the sheet is with Pyreal (at once, when it is); answers whether it is.
function DR.upload(then_fn)
	if DR.ready then
		return true
	end
	if then_fn ~= nil then
		DR.waiting[#DR.waiting + 1] = then_fn
	end
	if DR.uploading or DR.failed ~= nil then
		return false
	end
	DR.uploading = true
	C.spawn("Big Brother's letters", function()
		local ok, err = pcall(function()
			local src = files.package("lilfont.txt")
			if src == nil then
				error("lilfont.txt is missing")
			end
			ui.immediate.texture(DR.TEX, FONT.width, FONT.height, nil)
			local rows = 16
			local st = { src = src, i = 1, run = 0 }
			for top = 0, FONT.height - 1, rows do
				local h = math.min(rows, FONT.height - top)
				local part = buffer.create(h * FONT.width * 4)
				DR.decode_into(st, part, h * FONT.width)
				ui.immediate.region(DR.TEX, 0, top, FONT.width, h, part)
				C.breathe(10)
			end
		end)
		DR.uploading = false
		DR.ready = ok
		DR.failed = not ok and tostring(err) or nil
		if not ok then
			C.info("Big Brother's own look isn't possible here (%s); Pyreal's usual windows instead.", tostring(err))
		end
		local w = DR.waiting
		DR.waiting = {}
		for _, f in ipairs(w) do
			pcall(f, ok)
		end
	end)
	return false
end

return DR
