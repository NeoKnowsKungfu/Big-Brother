-- My Dashboard: the Home screen as you set it out yourself. Every button of Big Brother's, its settings, its figures, and
-- buttons of your own (a quest, a loop, a trip, a command), put where you like, at the size you like.
-- (2 Jan 05:40: "make a button for each in Big Brother so its as customizable as someone wants ... I would like to be able to
-- move any of the elements or buttons around anywhere in the Big Brother window I want".)
-- Each layout is changed by itself: Cards, Classic and the Button rail as you made them (C.S.dashes, by name), and My Dashboard
-- (C.S.dash). One you never changed is drawn as it always was. (2 Jan 06:00: "when I swap to a different layout (lets say
-- classic) and try to customize that one, it automatically swaps back to the rail layout".)
-- What's kept: { { k = kind, id, t = words, x, y, w, h }, ... }, in the window's own pixels, by character.
--   btn  a button of Big Brother's (its id)     set  one of its settings     panel  a picture or figures
--   tab  a tab opened      quest / loop / trip / cmd  run by name          text  a heading of yours
--   box  a frame with a heading: what's in it moves with it
local C = require("core")
local DR = require("draw")
local D = { edit = false, picked = nil, undo = {}, find = "", kind = "Everything", words = "", cmd = "", changed = true }
local COL = DR.COL
D.NAME = "My Dashboard"
D.SNAP, D.MOST, D.SHOWN = 8, 250, 250
-- (Never taken off: what starts and stops everything.)
D.FIXED = { hunt_toggle = true, cancel_all = true }
D.KINDS = { "Everything", "Cards", "Buttons", "Settings", "Panels", "Tabs", "Quests", "Loops", "Trips" }

local function low(s)
	return string.lower(tostring(s or ""))
end
local function DK()
	return require("deck")
end
local function BU()
	return require("bbui")
end
-- Whether a layout is drawn from what you made of it.
function D.mine(l)
	return l == D.NAME or type(C.S.dashes) == "table" and type(C.S.dashes[l]) == "table" and #C.S.dashes[l] > 0
end
local function store(list)
	local l = DK().layout()
	if l == D.NAME then
		C.S.dash = list
	else
		C.S.dashes = type(C.S.dashes) == "table" and C.S.dashes or {}
		C.S.dashes[l] = list
	end
end

-- What can be put on it -----------------------------------------------------------------------------------------

-- The pictures: { id, name, width, height, least width, least height, draw(p, n, item, x, y, w, h) }.
D.PANELS, D.PANEL = {}, {}
local function add_panel(id, name, w, h, lw, lh, draw)
	local a = { id = id, name = name, w = w, h = h, lw = lw, lh = lh, draw = draw }
	D.PANELS[#D.PANELS + 1], D.PANEL[id] = a, a
end
local function rows_panel(p, x, y, w, h, title, rows, none)
	DK().PC.panel(p, x, y, w, h, title)
	local most = math.floor((h - 34) / 22)
	for i = 1, math.min(most, #rows) do
		local r = rows[i]
		local ry = y + 30 + (i - 1) * 22
		local rw = r[2] ~= nil and math.min(w * 0.45, math.ceil(DR.measure(r[2], "body"))) or 0
		p.cv:rect(x + 10, ry + 4, 7, 7, r[3] or COL.dim)
		p.cv:text(x + 24, ry, DR.fit(r[1], "body", w - 44 - rw), "body", COL.text)
		if r[2] ~= nil then
			p.cv:text_right(x + w - 10, ry, DR.fit(r[2], "body", rw + 2), "body", COL.dim)
		end
	end
	if #rows == 0 then
		p.cv:text(x + 10, y + 32, DR.fit(none, "body", w - 20), "body", COL.dim)
	end
	C.breathe(0.5)
end
local function figure(p, x, y, w, name, value, under)
	p.cv:text(x, y, DR.fit(name, "body", w), "body", COL.dim)
	p.cv:text(x, y + 15, DR.fit(value, "figure", w), "figure", COL.text)
	if under ~= nil then
		p.cv:text(x, y + 45, DR.fit(under, "body", w), "body", COL.dim)
	end
end
add_panel("headline", "What you're doing now", 420, 28, 120, 28, function(p, _, _, x, y, w) DK().PC.headline(p, x, y, w) end)
add_panel("vitals", "Health, stamina and mana", 560, 30, 200, 30, function(p, _, _, x, y, w) DK().PC.vitals(p, x, y, w) end)
for _, v in ipairs({ { "health", "Health" }, { "stamina", "Stamina" }, { "mana", "Mana" } }) do
	add_panel("v_" .. v[1], v[2] .. " by itself", 200, 30, 80, 30, function(p, _, _, x, y, w)
		local m = game.player[v[1]] or {}
		p.cv:text(x, y, DR.fit(v[2], "body", w - 70), "body", COL.dim)
		p.cv:text_right(x + w, y, string.format("%d / %d", m.current or 0, m.max or 0), "body", COL.text)
		DK().PC.bar(p, x, y + 19, w, 8, (m.max or 0) > 0 and (m.current or 0) / m.max or 0, COL[v[1]])
	end)
end
add_panel("xp", "XP an hour, with its line", 160, 66, 90, 40, function(p, _, _, x, y, w, h)
	local P = require("progress")
	figure(p, x, y, w, "XP an hour", P.round(P.xp.rate or 0))
	if h >= 62 then
		DK().PC.spark(p, DK().PC.rate_line(), x, y + 44, w, h - 46, COL.green)
	end
end)
add_panel("next", "Next level", 160, 66, 90, 40, function(p, _, _, x, y, w, h)
	local soon, level = DK().PC.next_words()
	local share = DK().level_share()
	figure(p, x, y, w, "Next level", soon, h >= 62 and level .. (share and string.format(", %d%% there", math.floor(share * 100)) or "") or nil)
end)
add_panel("kills", "Kills", 160, 66, 90, 40, function(p, _, _, x, y, w, h)
	local RL, P = require("runlog"), require("progress")
	local secs = math.max(1, os.time() - RL.since)
	figure(p, x, y, w, "Kills", P.round(RL.kills), h >= 62 and (secs > 120 and P.round(RL.kills * 3600 / secs) .. " an hour" or "since " .. P.clock(RL.since)) or nil)
end)
add_panel("deaths", "Deaths", 120, 66, 70, 40, function(p, _, _, x, y, w, h)
	local RL, P = require("runlog"), require("progress")
	figure(p, x, y, w, "Deaths", tostring(RL.deaths), h >= 62 and "since " .. P.clock(RL.since) or nil)
end)
add_panel("kept", "Items kept", 160, 66, 90, 40, function(p, _, _, x, y, w, h)
	local RL = require("runlog")
	local k = RL.kept[#RL.kept]
	figure(p, x, y, w, "Kept", tostring(RL.took), h >= 62 and (k and "Last: " .. k.name or "Nothing yet") or nil)
end)
add_panel("xpgraph", "XP graph", 420, 170, 160, 80, function(p, _, _, x, y, w, h)
	local P = require("progress")
	DK().PC.panel(p, x, y, w, h, "XP AN HOUR")
	p.cv:text_right(x + w - 10, y + 6, P.round(P.xp.rate or 0), "bold", COL.text)
	DK().PC.spark(p, DK().PC.thin(P.view().points, "v", math.max(20, math.floor(w / 8))), x + 10, y + 32, w - 20, h - 42, COL.green)
end)
add_panel("status", "What Big Brother is doing", 620, 210, 260, 51, function(p, n, _, x, y, w, h)
	local PC = DK().PC
	local cy = PC.section(p, x, y, "WHAT BIG BROTHER IS DOING")
	for _, s in ipairs(DK().status()) do
		if cy + 31 > y + h + 1 then
			break
		end
		cy = PC.line(p, n, x, cy, w, s[3], s[1], s[2], s[4], s[5])
	end
end)
add_panel("loops", "Your loops, with Run", 620, 124, 260, 31, function(p, n, _, x, y, w, h)
	DK().PC.loop_lines(p, n, x, y, w, math.max(1, math.min(4, math.floor(h / 31))))
end)
add_panel("supplies", "Supplies", 320, 200, 200, 60, function(p, _, _, x, y, w, h) DK().supply_panel(p, x, y, w, h) end)
add_panel("timers", "Quest timers", 320, 190, 160, 60, function(p, _, _, x, y, w, h)
	local Q = require("quests")
	local l = {}
	for _, e in ipairs(Q.list()) do
		if e.ready or e.left ~= nil then
			l[#l + 1] = e
		end
	end
	C.sort(l, function(a, b) return (a.ready and -1 or a.left or 1e9) < (b.ready and -1 or b.left or 1e9) end)
	local rows = {}
	for i = 1, math.min(#l, 40) do
		rows[i] = { l[i].name, l[i].ready and "Ready" or low(l[i].status), l[i].ready and COL.green or COL.amber }
	end
	rows_panel(p, x, y, w, h, "QUEST TIMERS", rows, "Press Read Timers on the Conquest tab")
end)
add_panel("fellow", "Your fellowship", 280, 180, 160, 60, function(p, _, _, x, y, w, h)
	local fs = game.player.fellowship
	local rows = {}
	for i, m in ipairs(fs and fs.members or {}) do
		local hp = type(m.health) == "table" and m.health or nil
		local f = hp and (hp.max or 0) > 0 and hp.current / hp.max or nil
		rows[i] = { tostring(m.name or "?"), f and string.format("%d%%", math.floor(f * 100)) or m.level and "level " .. m.level or "", f and (f < 0.35 and COL.red or f < 0.7 and COL.amber) or COL.green }
	end
	rows_panel(p, x, y, w, h, fs ~= nil and string.upper(tostring(fs.name or "FELLOWSHIP")) or "FELLOWSHIP", rows, "Not in one")
end)
add_panel("events", "What happened lately", 320, 180, 160, 60, function(p, _, _, x, y, w, h)
	local RL, P = require("runlog"), require("progress")
	local rows = {}
	for i = #RL.events, math.max(1, #RL.events - 30), -1 do
		local e = RL.events[i]
		rows[#rows + 1] = { e.words, P.clock(e.t), DK().MARK[e.kind] }
	end
	rows_panel(p, x, y, w, h, "WHAT HAPPENED", rows, "Levels, deaths and supply trips are noted here")
end)
add_panel("loot", "Loot kept lately", 320, 180, 160, 60, function(p, _, _, x, y, w, h)
	local RL, P = require("runlog"), require("progress")
	local rows = {}
	for i = #RL.kept, math.max(1, #RL.kept - 30), -1 do
		rows[#rows + 1] = { RL.kept[i].name, P.clock(RL.kept[i].t), COL.green }
	end
	rows_panel(p, x, y, w, h, "LOOT KEPT LATELY", rows, "Nothing kept yet")
end)
add_panel("clock", "Clock", 110, 40, 60, 40, function(p, _, _, x, y, w) figure(p, x, y, w, os.date("%a %d %b"), require("progress").clock(os.time())) end)
for _, c in ipairs(require("deck").CARDS) do
	local key = c[1]
	add_panel("card_" .. key, c[2] .. " card", 272, 112, 130, 96, function(p, n, _, x, y, w, h) DK().card_at(p, n, key, x, y, w, h) end)
	D.PANEL["card_" .. key].card = true
end
add_panel("session", "This session, in a box", 420, 176, 260, 170, function(p, _, _, x, y, w, h) DK().session_panel(p, x, y, w, h) end)
add_panel("doing", "What Big Brother is doing, in a box", 540, 224, 300, 60, function(p, n, _, x, y, w, h) DK().doing_panel(p, n, x, y, w, h) end)
add_panel("rule", "A line across", 300, 8, 16, 8, function(p, _, _, x, y, w, h) p.cv:rect(x, y + math.floor(h / 2), w, 1, COL.line) end)

-- Every button and setting in Big Brother's window, by where it is: read off the window itself, so none is left out.
-- { k, id, t, where }.
D.PAINTED = { { "hunt_toggle", "Start Hunting" }, { "monitor_toggle", "Monitor Only" }, { "cancel_all", "Cancel All" }, { "buff_full", "Full Buff" }, { "restock_now", "Resupply" },
	{ "body_go2", "Recover Body" }, { "fellow_now", "LFG" }, { "report_open", "Session Report" }, { "ses_open", "Combat and Earnings" }, { "vt_open", "Timers" }, { "bd_open", "Server Lists" },
	{ "sifter_home", "Loot Sifter" }, { "go_loot", "Loot Profiles" }, { "open_portable", "Lil Brother" }, { "update_check", "Check for Updates" }, { "buff_refresh", "Refresh Buffs" },
	{ "go_restock", "Supply List" }, { "bank_deposit", "Deposit to Bank" }, { "lazy_all", "Do All Ready" }, { "w_gear", "Gear Builder" }, { "collect_logs", "Collect Logs" }, { "kb_open", "Quest Knowledge Base" } }
local SKIP = { home_layout = true, home_layout2 = true, home_edit = true, search_q = true }
local function label_in(n)
	for _, c in ipairs(n.children or {}) do
		if c.kind == "label" and (c.text or "") ~= "" then
			return c.text
		end
	end
	return nil
end
function D.catalog()
	local w = BU().wins.main
	if w == nil then
		return {}
	elseif D.cat ~= nil and D.cat_of == w.nodes then
		return D.cat
	end
	local out, have = {}, {}
	local function put(k, id, t, where)
		local key = k .. ":" .. id
		if have[key] or t == nil or t == "" then
			return
		end
		have[key] = true
		out[#out + 1] = { k = k, id = id, t = t, where = where }
	end
	for _, b in ipairs(D.PAINTED) do
		put("btn", b[1], b[2], "Main buttons")
	end
	local function walk(list, tab, box)
		for _, n in ipairs(list or {}) do
			C.breathe(0.2)
			local here = box
			if n.kind == "group" and (n.title or "") ~= "" then
				here = tab == nil and box or n.title
			end
			local id = type(n.id) == "string" and n.id or nil
			local where = (tab or "?") .. (here ~= nil and here ~= tab and ": " .. here or "")
			if n.kind == "tabs" then
				for _, g in ipairs(n.children or {}) do
					if tab == nil then
						put("tab", tostring(g.title), tostring(g.title) .. " tab", "Tabs")
					end
					walk(g.children, tab or g.title, tab ~= nil and g.title or nil)
				end
			else
				local number = nil
				if n.kind == "row" then
					for _, c in ipairs(n.children or {}) do
						number = number or type(c.id) == "string" and string.match(c.id, "^(.+)_typed$")
					end
				end
				if number then
					put("set", number, label_in(n), where)
				elseif id ~= nil and not SKIP[id] and n.kind == "button" then
					put("btn", id, n.text, where)
				elseif id ~= nil and not SKIP[id] and (n.kind == "toggle" or n.kind == "choice" or n.kind == "slider") then
					put("set", id, n.text, where)
				end
				if not number then
					walk(n.children, tab, here)
				end
			end
		end
	end
	walk(w.spec.children, nil, nil)
	D.cat, D.cat_of = out, w.nodes
	return out
end
-- The node a setting is drawn by: itself, or the row of a number.
local nodes_of, row_of = nil, nil
local function node_of(id)
	local w = BU().wins.main
	if w == nil then
		return nil
	end
	if nodes_of ~= w.nodes then
		nodes_of, row_of = w.nodes, {}
		local function walk(list)
			for _, n in ipairs(list or {}) do
				C.breathe(0.1)
				for _, c in ipairs(n.kind == "row" and n.children or {}) do
					local num = type(c.id) == "string" and string.match(c.id, "^(.+)_typed$")
					if num then
						row_of[num] = n
					end
				end
				walk(n.children)
			end
		end
		walk(w.spec.children)
	end
	return row_of[id] or w.nodes[id]
end

-- The layout ---------------------------------------------------------------------------------------------------

function D.items()
	local l = DK().layout()
	local list = l == D.NAME and C.S.dash or type(C.S.dashes) == "table" and C.S.dashes[l] or nil
	if type(list) ~= "table" or #list == 0 then
		list = D.start(l)
		store(list)
	end
	return list
end
-- As it starts: the layout's own (My Dashboard: the Button rail's).
local START = {}
function D.start(l)
	local f = START[l]
	if f == nil then
		return D.start_rail()
	end
	local out = {}
	local w = math.min(DK().WIDEST, math.max(320, D.wide or 1000))
	f(function(k, id, t, x, y, iw, ih)
		out[#out + 1] = { k = k, id = id, t = t, x = math.floor(x), y = math.floor(y), w = math.floor(iw), h = math.floor(ih) }
	end, w)
	return out
end
-- Buttons side by side; answers how far down they went.
local function flowed(put, list, x, y, w, h)
	local cx, cy = x, y
	for _, b in ipairs(list) do
		local bw = math.min(w, DK().button_width(b[2]))
		if cx > x and cx + bw > x + w then
			cx, cy = x, cy + h + 6
		end
		put("btn", b[1], b[2], cx, cy, bw, h)
		cx = cx + bw + 6
	end
	return cy + h
end
START["Cards"] = function(put, w)
	put("panel", "headline", nil, 0, 0, w - 112, 28)
	put("btn", "cancel_all", "Cancel All", w - 100, 0, 100, 26)
	put("panel", "vitals", nil, 0, 32, w, 30)
	local across = w >= 860 and 4 or w >= 500 and 2 or 1
	local cw = math.floor((w - (across - 1) * 10) / across)
	local y = 76
	for i, c in ipairs(DK().CARDS) do
		put("panel", "card_" .. c[1], nil, (i - 1) % across * (cw + 10), y + math.floor((i - 1) / across) * 122, cw, 112)
	end
	y = y + math.ceil(#DK().CARDS / across) * 122
	put("panel", "loops", nil, 0, y, w, 124)
	y = y + 132
	local two = w >= 560 and 4 or 2
	for i, id in ipairs({ "xp", "next", "kills", "deaths" }) do
		put("panel", id, nil, (i - 1) % two * (w / two), y + math.floor((i - 1) / two) * 74, w / two - 12, 64)
	end
	flowed(put, DK().OPEN, 0, y + 74 * (4 / two) + 6, w, 24)
end
START["Classic"] = function(put, w)
	put("panel", "headline", nil, 0, 0, w, 28)
	put("panel", "vitals", nil, 0, 32, w, 30)
	local two = w >= 740
	local cw = two and math.floor((w - 10) / 2) or w
	local K = DK()
	local quick = { { "hunt_toggle", "Start Hunting" }, { "monitor_toggle", "Monitor Only" }, { "cancel_all", "Cancel All" } }
	for _, b in ipairs(K.CARE) do
		quick[#quick + 1] = b
	end
	for _, b in ipairs({ { "buff_refresh", "Refresh Buffs" }, { "go_loot", "Loot Profiles" }, { "sifter_home", "Loot Sifter" } }) do
		quick[#quick + 1] = b
	end
	-- (A box, its buttons on it; as tall as they come to.)
	local function boxed(title, list, x, y, h, from, panel)
		local low_ = flowed(function() end, list, x + 10, y + from, cw - 20, h)
		if panel then
			put("panel", panel, nil, x, y, cw, low_ + 10 - y)
		else
			put("box", "b" .. x .. "_" .. y, title, x, y, cw, low_ + 10 - y)
		end
		return flowed(put, list, x + 10, y + from, cw - 20, h) + 10
	end
	local ly = boxed("QUICK ACTIONS", quick, 0, 76, 28, 30) + 10
	local doing = 32 + 6 * 31 + math.min(4, #K.loops(4)) * 31 + 4
	put("panel", "doing", nil, 0, ly, cw, doing)
	ly = ly + doing + 10
	local rx, ry = two and cw + 10 or 0, two and 76 or ly
	ry = boxed(nil, { { "report_open", "Session Report" }, { "ses_open", "Combat and Earnings" }, { "vt_open", "Timers" }, { "bd_open", "Server Lists" }, { "open_portable", "Lil Brother" }, { "update_check", "Check for Updates" } }, rx, ry, 24, 170, "session") + 10
	put("panel", "supplies", nil, rx, ry, cw, 182)
end
function D.start_rail()
	local out = {}
	local function put(k, id, t, x, y, w, h)
		out[#out + 1] = { k = k, id = id, t = t, x = x, y = y, w = w, h = h }
	end
	local y = 0
	local K = DK()
	for _, g in ipairs({ { "PLAY", { { "hunt_toggle", "Start Hunting" }, { "monitor_toggle", "Monitor Only" }, { "cancel_all", "Cancel All" } } }, { "QUICK ACTIONS", K.CARE }, { "OPEN", K.OPEN } }) do
		put("text", "h" .. y, g[1], 0, y, 176, 16)
		y = y + 24
		for i, b in ipairs(g[2]) do
			local h = b[1] == "hunt_toggle" and 40 or 24
			put("btn", b[1], b[2], 0, y, 176, h)
			y = y + h + 8
		end
		y = y + 8
	end
	put("panel", "headline", nil, 208, 0, 640, 28)
	put("panel", "vitals", nil, 208, 32, 640, 32)
	for i, id in ipairs({ "xp", "next", "kills", "kept" }) do
		put("panel", id, nil, 208 + (i - 1) * 164, 88, 148, 64)
	end
	put("panel", "status", nil, 208, 168, 640, 208)
	put("panel", "loops", nil, 208, 376, 640, 128)
	return out
end
local function copy(list)
	local out = {}
	for i, it in ipairs(list) do
		local c = {}
		for k, v in pairs(it) do
			c[k] = v
		end
		out[i] = c
	end
	return out
end
-- What it was, before something's done to it.
function D.mark()
	D.came = nil
	D.undo[#D.undo + 1] = copy(D.items())
	if #D.undo > 30 then
		table.remove(D.undo, 1)
	end
end
local function done()
	C.save()
	D.changed = true
	DK().stamp(true)
end
function D.back()
	local u = table.remove(D.undo)
	if u ~= nil then
		store(u)
		D.came = nil
		D.picked = nil
		done()
	end
	return u ~= nil
end
function D.reset()
	D.mark()
	store(D.start(DK().layout()))
	D.picked = nil
	done()
end
local function least(it)
	local a = it.k == "panel" and D.PANEL[it.id] or nil
	if a ~= nil then
		return a.lw, a.lh
	end
	return it.k == "set" and 90 or it.k == "box" and 80 or 32, it.k == "text" and 16 or it.k == "box" and 40 or 20
end
local function extent(list)
	local r, b = 0, 0
	for _, it in ipairs(list) do
		r, b = math.max(r, it.x + it.w), math.max(b, it.y + it.h)
	end
	return r, b
end
-- One more on it: right of the last one added when there's room, else under everything. Answers it, or nil and why.
function D.add(a)
	local list = D.items()
	if #list >= D.MOST then
		return nil, string.format("that's %d already, the most a dashboard holds", D.MOST)
	end
	local pa = a.k == "panel" and D.PANEL[a.id] or nil
	local w = pa and pa.w or math.max(a.k == "set" and 220 or 96, math.ceil((DR.measure(a.t or "", "body") + (a.k == "set" and 120 or 28)) / D.SNAP) * D.SNAP)
	w = math.min(w, pa and pa.w or 400)
	if a.k == "set" then
		-- (As wide as it needs to be: a number has its steps after its words.)
		local node = node_of(a.id)
		local ok, nw = pcall(function() return (BU().size(node)) end)
		if node ~= nil and ok and tonumber(nw) ~= nil then
			w = math.max(w, math.min(760, math.ceil((nw + 8) / D.SNAP) * D.SNAP))
		end
	end
	local h = pa and pa.h or a.k == "text" and 16 or 24
	if a.k == "box" then
		w, h = 320, 160
	end
	local it = { k = a.k, id = a.id, t = a.t, w = w, h = h }
	D.mark()
	local _, bottom = extent(list)
	local last, room = D.last, math.max(320, (D.wide or 800) - w)
	local y, x = bottom + 8, 0
	if last ~= nil and last.list == list and last.it.y + last.it.h == bottom then
		local nx = last.it.x + last.it.w + 8
		if nx <= room then
			x, y = nx, last.it.y
		end
	end
	it.x, it.y = x, y
	list[#list + 1] = it
	D.last, D.picked, D.show_end = { it = it, list = list }, it, true
	done()
	return it
end
-- What starts the hunt, and what stops everything: one of each stays. (The Hunting card has Start Hunting on it.)
function D.stays(it)
	local function gives(x)
		return x.k == "btn" and D.FIXED[x.id] and x.id or x.k == "panel" and x.id == "card_hunting" and "hunt_toggle" or nil
	end
	local what = it ~= nil and gives(it) or nil
	if what == nil then
		return false
	end
	for _, x in ipairs(D.items()) do
		if x ~= it and gives(x) == what then
			return false
		end
	end
	return true
end
function D.remove(it)
	if it == nil or D.stays(it) then
		return false
	end
	for i, x in ipairs(D.items()) do
		if x == it then
			D.mark()
			table.remove(D.items(), i)
			D.picked = nil
			done()
			return true
		end
	end
	return false
end
local function snap(v)
	return math.floor(v / D.SNAP + 0.5) * D.SNAP
end
-- Dragged: `dx`, `dy` from where it was taken hold of, in the window's pixels.
function D.moved(it, was, dx, dy, size)
	if size then
		local lw, lh = least(it)
		it.w, it.h = math.max(lw, snap(was.w + dx)), math.max(lh, snap(was.h + dy))
	else
		it.x, it.y = math.max(0, snap(was.x + dx)), math.max(0, snap(was.y + dy))
		-- (Not off to the right of what the window shows: it could not be got back.)
		it.x = math.min(it.x, math.max(0, snap((D.wide or 4000) - math.min(it.w, 40) - 4)))
	end
end

-- Drawn --------------------------------------------------------------------------------------------------------

local function over(a, b)
	return a ~= b and a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end
local function words_of(it)
	if it.named then
		return it.t
	elseif it.id == "hunt_toggle" then
		return require("tank").hunt_label()
	elseif it.id == "monitor_toggle" then
		return require("tank").monitor_label()
	elseif it.id == "lazy_all" and require("lazy").all_on then
		return "Stop"
	elseif it.k == "loop" and require("loops").running == it.id then
		return "Stop: " .. tostring(it.t)
	end
	return it.t
end
local function draw_one(p, n, it, i, x, y, w, h)
	if it.k == "panel" then
		local a = D.PANEL[it.id]
		if a ~= nil then
			a.draw(p, n, it, x, y, w, h)
		end
	elseif it.k == "box" then
		DK().PC.panel(p, x, y, w, h, DR.fit(tostring(it.t or ""), "title", w - 20, 1.2))
	elseif it.k == "text" then
		p.cv:text(x, y, DR.fit(tostring(it.t or ""), "title", w, 1.2), "title", COL.blue, 1.2)
	elseif it.k == "set" then
		local s = node_of(it.id)
		if s == nil then
			p.cv:text(x, p.mid_y(y, h), DR.fit(tostring(it.t or it.id), "body", w), "body", COL.faint)
			return
		end
		s._lw = nil
		BU().place(s, x, y, w, h)
	else
		local own = it.k ~= "btn"
		p.button(n, own and "dash_go_" .. i or it.id, words_of(it) or "?", x, y, w, h, it.id == "hunt_toggle" and { main = true } or nil)
	end
end
function D.paint(p, n, x, y, w)
	local list = D.items()
	local cy = y
	D.wide = w
	if D.edit then
		-- What you do with it, above it.
		local bx = x
		local pick = D.picked
		local l = { { "dash_done", "Done", { on = true } }, { "dash_add", "Add..." }, { "dash_undo", "Undo" } }
		if pick ~= nil then
			if not D.stays(pick) then
				l[#l + 1] = { "dash_remove", "Remove" }
			end
			if pick.k ~= "panel" and pick.k ~= "set" then
				l[#l + 1] = { "dash_rename", "Rename" }
			end
		end
		l[#l + 1] = { "dash_reset", D.sure and os.clock() - D.sure < 6 and "Sure? Press again" or "Start Over" }
		for _, b in ipairs(l) do
			local bw = math.ceil(DR.measure(b[2], "body")) + 24
			p.button(n, b[1], b[2], bx, cy, bw, 24, b[3])
			bx = bx + bw + 6
		end
		p.cv:text(x, cy + 30, DR.fit("Drag anything to move it; its corner sizes it. Click one to remove or rename it.", "body", w), "body", COL.dim)
		cy = cy + 54
		p.cv:rect(x, cy - 4, w, 1, COL.line)
	end
	-- (A window narrower than it was set out in: all of it narrower, none of it off the edge.)
	local right, bottom = extent(list)
	local f = right > w and w / right or 1
	D.f = f
	local lap = {}
	if D.edit and D.picked ~= nil then
		for _, b in ipairs(list) do
			-- (On a box is where things go; so are the buttons on the session's.)
			if b.k ~= "box" and D.picked.k ~= "box" and b.id ~= "session" and D.picked.id ~= "session" and over(D.picked, b) then
				lap[b] = true
				lap[D.picked] = true
			end
		end
	end
	-- (Boxes and pictures first, then what goes on them: the pointer finds the ones on top.)
	local order = {}
	for layer = 1, 3 do
		for i, it in ipairs(list) do
			if (it.k == "box" and 1 or it.k == "panel" and 2 or 3) == layer then
				order[#order + 1] = i
			end
		end
	end
	for _, i in ipairs(order) do
		local it = list[i]
		local ix, iy, iw = x + math.floor(it.x * f), cy + it.y, math.floor(it.w * f)
		local ok, err = pcall(draw_one, p, n, it, i, ix, iy, iw, it.h)
		if not ok then
			-- (One that can't be drawn: said where it stands, the rest as ever.)
			p.cv:text(ix, iy, DR.fit(tostring(it.t or it.id) .. ": " .. tostring(err), "body", iw), "body", COL.red)
		end
		if D.edit then
			local g = p.node(n, "dash_it_" .. i, "dash")
			g.on_drag = D.dragged
			local hov = p.hover(g, "drag")
			p.cv:outline(ix - 2, iy - 2, iw + 4, it.h + 4, lap[it] and COL.amber or D.picked == it and COL.blue or hov and COL.line_hi or COL.line)
			p.hit(ix - 2, iy - 2, iw + 4, it.h + 4, g, "drag", i)
			if D.picked == it or hov then
				p.cv:rect(ix + iw - 8, iy + it.h - 8, 10, 10, D.picked == it and COL.blue or COL.line_hi)
			end
			p.hit(ix + iw - 10, iy + it.h - 10, 14, 14, g, "drag_size", i)
		end
		C.breathe(0.6)
	end
	if D.show_end then
		D.show_end = nil
		local t = BU().wins.main and BU().wins.main.nodes.tabs
		local page = t and t.children[t.selected or 1]
		if page ~= nil then
			page._scroll = 1e6
			DK().again = true
		end
	end
	return cy - y + bottom + (D.edit and 120 or 4)
end
-- (bbui.lua tells of a drag: "start", "move" and "drop", with how far.)
function D.dragged(what, i, dx, dy, size)
	local it = D.items()[i]
	if what == "start" then
		if it == nil then
			return
		end
		D.picked, D.holding = it, { it = it, was = { x = it.x, y = it.y, w = it.w, h = it.h }, with = {} }
		-- (What's on a box goes where it goes.)
		if (it.k == "box" or it.id == "session") and not size then
			for _, b in ipairs(D.items()) do
				if b ~= it and b.x >= it.x and b.y >= it.y and b.x + b.w <= it.x + it.w and b.y + b.h <= it.y + it.h then
					D.holding.with[#D.holding.with + 1] = { it = b, x = b.x - it.x, y = b.y - it.y }
				end
			end
		end
		return
	end
	local o = D.holding
	if o == nil then
		return
	elseif what == "move" then
		if not o.marked and (math.abs(dx) > 3 or math.abs(dy) > 3) then
			D.mark()
			o.marked = true
		end
		if o.marked then
			D.moved(o.it, o.was, dx / (D.f or 1), dy, size)
			for _, b in ipairs(o.with) do
				b.it.x, b.it.y = o.it.x + b.x, o.it.y + b.y
			end
		end
	elseif what == "drop" then
		D.holding = nil
		if o.marked then
			C.save()
		end
	end
end

-- Pressed ------------------------------------------------------------------------------------------------------

function D.press(it)
	local K = it.k
	if K == "tab" then
		local t = BU().wins.main and BU().wins.main.nodes.tabs
		for i, g in ipairs(t and t.children or {}) do
			if g.title == it.id then
				t.selected = i
				BU().fire("ui.selected", { window = "main", id = "tabs", rows = { i } })
				DK().stamp(true)
			end
		end
	elseif K == "quest" then
		C.spawn("dashboard", function()
			local RQ = require("retail")
			RQ.load()
			for _, q in ipairs(RQ.list or {}) do
				if q.title == it.id then
					require("sheet").do_it(q)
					return
				end
			end
			C.say("%s isn't in the quest list.", tostring(it.id))
		end)
	elseif K == "loop" then
		for _, lp in ipairs(require("loops").cfg().list or {}) do
			if lp.name == it.id then
				DK().run_loop(lp)
				return
			end
		end
		C.say("There's no loop called %s any more.", tostring(it.id))
	elseif K == "trip" then
		for _, pl in ipairs(C.S.places or {}) do
			if pl.name == it.id then
				require("quests").travel(pl.place, pl.name)
				return
			end
		end
		C.say("%s isn't among your places any more (Nav tab).", tostring(it.id))
	elseif K == "cmd" then
		C.spawn("dashboard", function()
			local ok, why = C.type(it.id)
			if ok == false then
				C.say("%s: %s", tostring(it.id), tostring(why))
			end
		end)
	end
end

-- Add: what can be added, found by typing --------------------------------------------------------------------------

local win = nil
local function put(id, prop, v)
	local n = win ~= nil and win:get(id) or nil
	if n ~= nil then
		n[prop] = v
	end
end
local KIND_OF = { btn = "Buttons", set = "Settings", panel = "Panels", tab = "Tabs", quest = "Quests", loop = "Loops", trip = "Trips" }
local ONE = { btn = "Button", set = "Setting", panel = "Panel", tab = "Tab", quest = "Quest", loop = "Loop", trip = "Trip" }
function D.choices()
	local all = {}
	for _, a in ipairs(D.PANELS) do
		all[#all + 1] = { k = "panel", id = a.id, t = a.name, card = a.card, where = a.card and "A card, with its buttons" or "Figures and pictures" }
	end
	for _, a in ipairs(D.catalog()) do
		all[#all + 1] = a
	end
	for _, lp in ipairs(require("loops").cfg().list or {}) do
		all[#all + 1] = { k = "loop", id = lp.name, t = lp.name, where = "Runs the loop" }
	end
	for _, pl in ipairs(C.S.places or {}) do
		if pl.name ~= nil and pl.place ~= nil then
			all[#all + 1] = { k = "trip", id = pl.name, t = "Go to " .. pl.name, where = "Your places (Nav)" }
		end
	end
	for _, q in ipairs(require("retail").list or {}) do
		all[#all + 1] = { k = "quest", id = q.title, t = q.title, where = "Does the quest" }
	end
	local out, more = {}, 0
	local want, words = D.kind, low(D.find)
	for _, a in ipairs(all) do
		C.breathe(0.3)
		if (want == "Everything" or (a.card and "Cards" or KIND_OF[a.k]) == want) and (words == "" or string.find(low(a.t), words, 1, true) or string.find(low(a.where), words, 1, true)) then
			if #out < D.SHOWN then
				out[#out + 1] = a
			else
				more = more + 1
			end
		end
	end
	return out, more
end
function D.open_add()
	D.changed = true
	if require("retail").ready ~= true then
		C.spawn("dashboard", function()
			require("retail").load()
			D.changed = true
		end)
	end
	win = win or C.ui_window{ id = "dash_add", title = "Add to Home", width = 96, height = 34, resizable = true,
		ui.row{ ui.input{ id = "da_find", text = "Find", value = D.find, placeholder = "gear builder, timers, a quest...", grow = 1 }, ui.choice{ id = "da_kind", text = "", options = D.KINDS, value = D.kind } },
		ui.list{ id = "da_list", columns = { { title = "Name", grow = 2 }, { title = "Kind", width = 9 }, { title = "Where it is now", grow = 2 } }, rows = {}, height = 16, grow = 1 },
		ui.row{ ui.button{ id = "da_add", text = "Add Selected" }, ui.label{ id = "da_note", text = "", color = "#A8A29A", grow = 1 } },
		ui.row{ ui.input{ id = "da_words", text = "Words", value = D.words, placeholder = "a heading, or the button's words", grow = 1 }, ui.input{ id = "da_cmd", text = "Command", value = D.cmd, placeholder = "/hom", width = 24 } },
		ui.row{ ui.button{ id = "da_text", text = "Add Heading" }, ui.button{ id = "da_box", text = "Add Box" }, ui.button{ id = "da_cmd_add", text = "Add Command Button" }, ui.button{ id = "da_name", text = "Rename Selected One on Home" } },
	}
	win:show()
	D.tick(true)
end
local function note(fmt, ...)
	D.note = string.format(fmt, ...)
	D.changed = true
end
local function added(it, why)
	note("%s", it ~= nil and string.format("%s added (%d of %d). Drag it where you want it.", tostring(it.t or D.PANEL[it.id] and D.PANEL[it.id].name), #D.items(), D.MOST) or "Not added: " .. tostring(why) .. ".")
end
D.CLICKS = {
	home_edit = function()
		if D.edit then
			D.stop()
		else
			-- (The layout you're looking at, whichever it is.)
			D.fresh = not D.mine(DK().layout())
			D.items()
			D.edit, D.picked, D.undo, D.last = true, nil, {}, nil
		end
	end,
	dash_done = function() D.stop() end,
	dash_add = function() D.open_add() end,
	dash_undo = function() D.back() end,
	dash_remove = function() D.remove(D.picked) end,
	dash_rename = function()
		D.words = D.picked and D.picked.t or ""
		D.open_add()
		put("da_words", "value", D.words)
		note("Type its new words under Words, then Rename Selected One on Home.")
	end,
	dash_reset = function()
		-- (Twice: it's all your work. Undo brings it back too.)
		if D.sure ~= nil and os.clock() - D.sure < 6 then
			D.sure = nil
			D.reset()
			-- (As it came: Done now leaves the layout Big Brother's own again. Undo still brings yours back.)
			D.came = true
		else
			D.sure = os.clock()
		end
	end,
	da_add = function()
		local a = D.rows and D.rows[D.row or 0]
		if a == nil then
			note("Click one in the list first.")
			return
		end
		added(D.add(a))
	end,
	da_text = function()
		if string.match(D.words, "%S") == nil then
			note("Type the heading under Words first.")
			return
		end
		added(D.add({ k = "text", id = "t" .. os.time(), t = D.words }))
	end,
	da_box = function()
		added(D.add({ k = "box", id = "b" .. os.time(), t = string.match(D.words, "%S") and string.upper(D.words) or "" }))
	end,
	da_cmd_add = function()
		local cmd = string.match(D.cmd, "^%s*(/%S.-)%s*$")
		if cmd == nil then
			note("Type a command that starts with / under Command first (/hom, /mp).")
			return
		end
		added(D.add({ k = "cmd", id = cmd, t = string.match(D.words, "%S") and D.words or cmd }))
	end,
	da_name = function()
		local it = D.picked
		if it == nil or it.k == "panel" or it.k == "set" then
			note("Click a button or a heading on Home first.")
		elseif string.match(D.words, "%S") == nil then
			note("Type its new words under Words first.")
		else
			D.mark()
			it.t, it.named = D.words, true
			done()
			note("It says %s now.", D.words)
		end
	end,
}
-- Done with it. A layout nothing was changed on stays as it came.
function D.stop()
	if D.edit and (D.came or D.fresh and #D.undo == 0) and DK().layout() ~= D.NAME then
		C.S.dashes[DK().layout()] = nil
	end
	D.fresh, D.came = nil, nil
	D.edit, D.picked, D.holding = false, nil, nil
	C.save()
	if win ~= nil then
		local w = win
		win = nil
		pcall(function() w:close() end)
	end
	DK().stamp(true)
end
-- Another layout chosen: done with this one.
function D.leave()
	if D.edit then
		D.stop()
		pcall(function() C.WINS.main:get("home_edit").text = "Customize Home" end)
	end
	D.undo, D.last, D.picked = {}, nil, nil
end
function D.clicked(e)
	local i = string.match(e.id or "", "^dash_go_(%d+)$")
	if i ~= nil then
		local it = D.items()[tonumber(i)]
		if it ~= nil and not D.edit then
			D.press(it)
		end
		return true
	end
	local fn = D.CLICKS[e.id or ""]
	if fn == nil then
		return false
	end
	fn()
	pcall(function() C.WINS.main:get("home_edit").text = D.edit and "Done Customizing" or "Customize Home" end)
	DK().stamp(true)
	D.tick(true)
	return true
end
function D.change(e)
	if e.window ~= "dash_add" then
		return false
	end
	if e.id == "da_find" then
		D.find, D.row = tostring(e.value or ""), nil
	elseif e.id == "da_kind" then
		D.kind, D.row = tostring(e.value), nil
	elseif e.id == "da_words" then
		D.words = tostring(e.value or "")
		return true
	elseif e.id == "da_cmd" then
		D.cmd = tostring(e.value or "")
		return true
	end
	D.changed = true
	return true
end
function D.selected(e)
	if e.window ~= "dash_add" then
		return false
	end
	D.row = e.rows and e.rows[1]
	return true
end
function D.closed(e)
	if e.window == "dash_add" then
		win = nil
	end
end
function D.tick()
	if win == nil or not D.changed or D.reading then
		return
	end
	D.changed = false
	D.reading = true
	C.spawn("dashboard", function()
		local ok, rows, more = pcall(D.choices)
		D.reading = false
		if not ok then
			D.note = tostring(rows)
			rows, more = {}, 0
		end
		local shown = {}
		for i, a in ipairs(rows) do
			shown[i] = { a.t, a.card and "Card" or ONE[a.k] or "", a.where }
		end
		D.rows = rows
		put("da_list", "rows", shown)
		put("da_list", "selected", D.row)
		put("da_note", "text", D.note or more > 0 and string.format("%d more: type more of the name.", more) or string.format("%d to choose from.", #rows))
	end)
end
return D
