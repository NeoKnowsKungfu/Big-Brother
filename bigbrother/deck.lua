-- The Home screen and the Session Report, painted by Big Brother (bbui.lua's BU.PAINT): the picture of a run at a glance.
-- (2 Jan 00:43: "If we can streamline/modernize the current layout of the home screen, lets do that too." 00:53: "Lets do A,
-- and have C as a button that pops out the Session Report if selected.") In Pyreal's own look the Home tab is as it was.

local C = require("core")
local P = require("progress")
local DR = require("draw")
local RL = require("runlog")
local DK = { v = {}, have = {} }
local COL = DR.COL
local WHITE, BLUE, PURPLE, GREY = { 255, 255, 255, 255 }, { 88, 166, 255, 255 }, { 180, 140, 255, 255 }, { 96, 108, 122, 255 }
local G, PAD = 10, 10
DK.ACT = { fight = COL.green, loot = BLUE, travel = COL.amber, buff = PURPLE, wait = GREY }
DK.MARK = { level = COL.amber, death = COL.red, supply = BLUE }
DK.SPANS = { { "1h", "Last hour" }, { "4h", "Last 4 hours" }, { "12h", "Last 12 hours" } }

-- Pieces -----------------------------------------------------------------------------------------------------

local function panel(p, x, y, w, h, title)
	p.cv:rect(x, y, w, h, COL.panel)
	p.cv:outline(x, y, w, h, COL.line)
	if title ~= nil then
		p.cv:text(x + PAD, y + 8, title, "title", COL.blue, 1.2)
	end
	C.breathe(0.5)
end
local function bar(p, x, y, w, h, f, c)
	p.cv:rect(x, y, w, h, COL.bar_bg)
	p.cv:rect(x, y, math.floor(w * math.max(0, math.min(1, f or 0)) + 0.5), h, c)
end
-- A small graph with no figures: `vals` across the box.
local function spark(p, vals, x, y, w, h, c)
	local high = 0
	for _, v in ipairs(vals) do
		high = math.max(high, v)
	end
	if #vals < 2 or high <= 0 or w < 20 then
		return
	end
	local n = #vals - 1
	for i = 1, n do
		local x0, x1 = x + w * (i - 1) / n, x + w * i / n
		local a, b = y + h - (h - 2) * vals[i] / high, y + h - (h - 2) * vals[i + 1] / high
		p.cv:slope(x0, x1, a, b, y + h, y + h, p.alpha(c, 44))
		p.cv:slope(x0, x1, a - 0.8, b - 0.8, a + 0.8, b + 0.8, c)
	end
	C.breathe(0.5)
end
-- At most `most` of a list of figures, averaged.
local function thin(points, key, most)
	local out, each = {}, math.max(1, math.ceil(#points / most))
	for i = 1, #points, each do
		local s, n = 0, 0
		for j = i, math.min(#points, i + each - 1) do
			s, n = s + (points[j][key] or 0), n + 1
		end
		out[#out + 1] = s / n
	end
	return out
end
-- Buttons side by side, in as many rows as they need; answers how far down they went. With no pen: only measured.
local function flow(p, n, list, x, y, w, h, gap)
	local cx, cy = x, y
	for _, b in ipairs(list) do
		local bw = math.max(b[4] or 0, math.ceil(DR.measure(b[2], "body")) + 24)
		if cx > x and cx + bw > x + w then
			cx, cy = x, cy + h + gap
		end
		if p ~= nil then
			p.button(n, b[1], b[2], cx, cy, math.min(bw, w), h, b[3])
		end
		cx = cx + bw + gap
	end
	return cy + h
end
local function marks_of(t0, t1)
	local out = {}
	for _, e in ipairs(RL.events) do
		if e.t >= t0 and e.t <= t1 then
			out[#out + 1] = { t = e.t, words = e.words, color = DK.MARK[e.kind] or COL.dim }
		end
	end
	return out
end
local function graph_view()
	local v = P.view()
	if v.t0 ~= nil then
		v.marks = marks_of(v.t0, v.t1)
	end
	return v
end
local function spans(p, n, xr, y)
	local x = xr
	for i = #DK.SPANS, 1, -1 do
		local s = DK.SPANS[i]
		x = x - 40
		p.button(n, "xp_span_" .. i, s[1], x, y, 36, 20, { on = (C.S.xp_span or "Last hour") == s[2] })
	end
	return x
end

-- How far through this level: a share, or nil where the game doesn't tell.
function DK.level_share()
	local l, x = tonumber(game.player.level), game.player.xp
	local total = x and tonumber(x.total) or nil
	local a, b = l and (l == 275 and 191226310247 or P.LEVELS[l]), l and P.LEVELS[l + 1]
	if a ~= nil and b ~= nil and total ~= nil and total >= a and total <= b then
		return (total - a) / (b - a)
	end
	return nil
end
-- What's stocked: { name, have, want, colour }, the packs last.
function DK.supplies()
	local out = {}
	for _, i in ipairs(C.all_items()) do
		local row = C.S.items[i.key]
		if row ~= nil and row.on then
			local have, want = DK.have[i.name] or 0, math.max(1, tonumber(row.target) or 1)
			local low = tonumber(row.low) or 0
			out[#out + 1] = { i.name, have, want, have <= low * 0.5 and COL.red or have <= low and COL.amber or COL.green }
		end
	end
	-- (Those running low first.)
	C.sort(out, function(a, b) return a[2] / a[3] < b[2] / b[3] end)
	return out
end
-- The dailies Big Brother can do now, by itself.
function DK.ready(most)
	local Q, Z = require("quests"), require("lazy")
	local out = {}
	for _, e in ipairs(Q.list()) do
		if #out >= most then
			break
		end
		C.breathe(0.5)
		if e.status == "READY" and Z.alone(e) then
			out[#out + 1] = e
		end
	end
	return out
end
function DK.now_rows()
	local R, F, B = require("restock"), require("fellow"), require("buffs")
	local v = DK.v
	local function of(s, head)
		return (string.gsub(tostring(s or ""), "^" .. head .. ": ", ""))
	end
	local waiting = R.waiting()
	local out = {
		{ "Loot", tostring(v.loot or "?"), (C.tank or {}).loot_off and COL.red or COL.green },
		{ "Supplies", waiting or of(R.status, "Restock"), waiting and COL.amber or COL.green },
		{ "Bank", of(R.bank_status, "Bank"), COL.green },
		{ "Fellowship", of(F.status, "Fellowship"), game.player.fellowship ~= nil and COL.green or GREY },
		{ "Buffing others", of(B.status, "Buffing"), #(B.queue or {}) > 0 and COL.amber or GREY },
	}
	local Q = require("quests")
	local next_e = nil
	for _, e in ipairs(Q.list()) do
		if e.left ~= nil and e.left > 0 and (next_e == nil or e.left < next_e.left) then
			next_e = e
		end
	end
	if next_e ~= nil then
		out[#out + 1] = { "Next daily", next_e.name .. " " .. string.lower(next_e.status), GREY }
	end
	return out
end

-- The Home screen ---------------------------------------------------------------------------------------------

local function top_buttons()
	local T = require("tank")
	return {
		{ "hunt_toggle", T.hunt_label(), { main = true }, 120 },
		{ "monitor_toggle", T.monitor_label(), nil, 110 },
		{ "buff_full", "Full Buff" }, { "restock_now", "Resupply" }, { "body_go2", "Recover Body" }, { "cancel_all", "Cancel All" },
	}
end
DK.TOOLS = { { "report_open", "Session Report", { on = true } }, { "ses_open", "Combat and Earnings" }, { "vt_open", "Timers" }, { "bd_open", "Server Lists" },
	{ "sifter_home", "Loot Sifter" }, { "go_loot", "Loot Profiles" }, { "fellow_now", "LFG" }, { "buff_refresh", "Refresh Buffs" }, { "open_portable", "Lil Brother" },
	{ "update_check", "Check for Updates" } }
local function width_of(list)
	local w = 0
	for _, b in ipairs(list) do
		w = w + math.max(b[4] or 0, math.ceil(DR.measure(b[2], "body")) + 24) + 6
	end
	return w - 6
end
-- Where everything goes, `w` wide: the heights, and whether it's stacked.
local function plan(w)
	local L = {}
	local bw = width_of(top_buttons())
	L.one = w >= bw + 220                     -- the state and its buttons on one line
	L.head = L.one and 32 or 32 + 6 + (flow(nil, nil, top_buttons(), 0, 0, w, 28, 6))
	L.tiles = w >= 760 and 4 or 2
	L.tile_h = 78
	L.side = w >= 900                         -- the graph and what's going on side by side
	L.three = w >= 760
	L.now_h = 34 + 6 * 20
	L.low_h = 34 + 4 * 24 + 4
	L.tools = flow(nil, nil, DK.TOOLS, 0, 0, w, 24, 6)
	local rest = L.head + G + 20 + G + (4 / L.tiles) * (L.tile_h + G) + L.tools + G
	L.graph_h = math.max(200, L.side and L.now_h or 200)
	L.least = rest + L.graph_h + G + (L.side and 0 or L.now_h + G) + (L.three and L.low_h or 3 * L.low_h + 2 * G)
	return L
end
DK.plan = plan

local function tile(p, x, y, w, h, name, value, note, vals, c, share)
	panel(p, x, y, w, h)
	p.cv:text(x + PAD, y + 7, name, "body", COL.dim)
	p.cv:text(x + PAD, y + 23, value, "figure", COL.text)
	p.cv:text(x + PAD, y + h - 21, DR.fit(note, "body", w - 2 * PAD), "body", COL.dim)
	local vw = DR.measure(value, "figure")
	local room = math.min(150, w - 3 * PAD - vw - 6)
	if vals ~= nil and room > 40 then
		spark(p, vals, x + w - PAD - room, y + 14, room, 36, c)
	elseif share ~= nil and room > 40 then
		bar(p, x + w - PAD - room, y + 34, room, 8, share, c)
	end
end

function DK.supply_panel(p, x, y, w, h)
	panel(p, x, y, w, h, "SUPPLIES")
	local list = DK.supplies()
	local most = math.max(1, math.floor((h - 34) / 24))
	local free, cap = DK.free, DK.cap
	local cy = y + 32
	local lw, rw = math.min(150, math.floor(w * 0.4)), 92
	local function row(name, f, words, c)
		p.cv:text(x + PAD, cy, DR.fit(name, "body", lw - 6), "body", COL.text)
		bar(p, x + PAD + lw, cy + 4, w - 2 * PAD - lw - rw, 8, f, c)
		p.cv:text_right(x + w - PAD, cy, words, "body", COL.text)
		cy = cy + 24
	end
	if free ~= nil then
		row("Pack space", (cap or 0) > 0 and free / cap or 0, free .. " free", free <= 5 and COL.red or free <= 15 and COL.amber or COL.green)
		most = most - 1
	end
	for i = 1, math.min(most, #list) do
		local s = list[i]
		row(s[1], s[2] / s[3], P.round(s[2]) .. " / " .. P.round(s[3]), s[4])
	end
	if #list == 0 then
		p.cv:text(x + PAD, cy, DR.fit("Nothing is set to be restocked (Supplies tab)", "body", w - 2 * PAD), "body", COL.dim)
	end
end
function DK.ready_panel(p, n, x, y, w, h)
	panel(p, x, y, w, h, "READY TO DO")
	local most = math.max(1, math.floor((h - 34) / 24))
	local list = DK.ready(most)
	DK.ready_shown = list
	local cy = y + 30
	for i, e in ipairs(list) do
		p.cv:text(x + PAD, cy + 3, DR.fit(e.name, "body", w - 2 * PAD - 62), "body", COL.text)
		p.button(n, "home_do_" .. i, "Do It", x + w - PAD - 52, cy, 52, 20)
		cy = cy + 24
	end
	if #list == 0 then
		p.cv:text(x + PAD, cy + 3, DR.fit("No dailies ready that Big Brother does by itself", "body", w - 2 * PAD), "body", COL.dim)
	end
end
function DK.time_panel(p, x, y, w, h)
	panel(p, x, y, w, h, "WHERE THE TIME WENT")
	local rows, all = RL.time_rows()
	local bx, bw = x + PAD, w - 2 * PAD
	if all < 1 then
		p.cv:text(bx, y + 33, DR.fit("Nothing yet: it counts while you hunt or a job runs", "body", bw), "body", COL.dim)
		return
	end
	local cx = bx
	for _, r in ipairs(rows) do
		local rw = bw * r[2] / all
		p.cv:rect(cx, y + 32, math.max(1, rw - 2), 22, DK.ACT[r[3]])
		cx = cx + rw
	end
	local two = w >= 330
	for i, r in ipairs(rows) do
		local col, line = two and (i - 1) % 2 or 0, two and math.floor((i - 1) / 2) or i - 1
		local lx, ly = bx + col * bw / 2, y + 62 + line * 20
		if ly + 18 <= y + h then
			p.cv:rect(lx, ly + 3, 9, 9, DK.ACT[r[3]])
			p.cv:text(lx + 15, ly, DR.fit(r[1] .. "  " .. P.time(r[2]), "body", (two and bw / 2 or bw) - 20), "body", COL.text)
		end
	end
end

local function home(p, n, x, y, w, h)
	local L = plan(w)
	local v, t, xp = DK.v, C.tank or {}, P.xp
	local cy = y
	-- What it's doing, and the buttons.
	local buttons = top_buttons()
	p.cv:rect(x, cy + 11, 10, 10, v.color or COL.dim)
	local room = L.one and w - width_of(buttons) - 34 or w - 20
	p.cv:text(x + 18, cy + 6, DR.fit(v.head or "Waiting for Tank", "head", room), "head", COL.text)
	if L.one then
		flow(p, n, buttons, x + w - width_of(buttons), cy + 2, w, 28, 6)
	else
		flow(p, n, buttons, x, cy + 38, w, 28, 6)
	end
	cy = cy + L.head + G
	-- The vitals.
	local vw = (w - 2 * G) / 3
	for i, a in ipairs({ { "health", "Health", COL.health }, { "stamina", "Stamina", COL.stamina }, { "mana", "Mana", COL.mana } }) do
		local m = game.player[a[1]] or {}
		local bx = x + (i - 1) * (vw + G)
		bar(p, bx, cy, vw, 20, (m.max or 0) > 0 and (m.current or 0) / m.max or 0, a[3])
		p.cv:text_center(bx + vw / 2, cy + 2, string.format("%s %d / %d", a[2], m.current or 0, m.max or 0), "bold", WHITE)
	end
	cy = cy + 20 + G
	-- The figures.
	local tw = (w - (L.tiles - 1) * G) / L.tiles
	local track = P.view()
	local hour = {}
	for _, r in ipairs(RL.track) do
		if r.t >= os.time() - 3600 then
			hour[#hour + 1] = r
		end
	end
	local SE = require("session")
	local level = tonumber(xp.level or game.player.level)
	local share = DK.level_share()
	local kept = RL.kept[#RL.kept]
	local kills_hour = #hour > 0 and hour or {}
	local per = 0
	for i = math.max(1, #kills_hour - 4), #kills_hour do
		per = per + kills_hour[i].k / math.min(5, #kills_hour)
	end
	local tiles = {
		{ "XP an hour", P.round(xp.rate or 0), track.best and string.format("Best %s at %s", P.round(track.best.v), P.clock(track.best.t)) or "Measuring", thin(track.points, "v", 40), COL.green },
		{ "Next level", xp.seconds and P.time(xp.seconds) or "--", string.format("Level %s", tostring(level or "?")) .. (share and string.format(", %d%% there", math.floor(share * 100))
			or xp.to_level and (", " .. P.round(xp.to_level) .. " XP to go") or ""), nil, COL.amber, share },
		{ "Kills an hour", P.round(per), string.format("%d this session, %d %s", SE.all.kills, SE.deaths, SE.deaths == 1 and "death" or "deaths"), thin(hour, "k", 40), COL.red },
		{ "Kept loot", tostring(SE.kept or 0), kept and ("Last: " .. kept.name) or "Nothing kept yet", nil, BLUE },
	}
	for i, a in ipairs(tiles) do
		local col, line = (i - 1) % L.tiles, math.floor((i - 1) / L.tiles)
		tile(p, math.floor(x + col * (tw + G)), cy + line * (L.tile_h + G), math.floor(tw), L.tile_h, a[1], a[2], a[3], a[4], a[5], a[6])
	end
	cy = cy + (4 / L.tiles) * (L.tile_h + G)
	-- The graph, what's going on; then the three below, and the tools. What's over goes to the graph first.
	local over = math.max(0, h - L.least)
	local more = L.three and math.min(72, math.floor(over * 0.35)) or 0
	local gh, lh = L.graph_h + over - more, L.low_h + more
	local gw = L.side and math.floor(w * 0.66) or w
	panel(p, x, cy, gw, gh, "XP AN HOUR")
	p.button(n, "xp_reset", "Reset", x + gw - PAD - 52, cy + 6, 52, 20, { tip = "Starts the XP figures and the graph again" })
	spans(p, n, x + gw - PAD - 58, cy + 6)
	local g = p.node(n, "xp_chart", "chart")
	local view = graph_view()
	if #view.points < 2 then
		p.cv:text_center(x + gw / 2, cy + gh / 2 - 8, view.none, "body", COL.dim)
	else
		p.timeline(g, view, x + 2, cy + 32, gw - 6, gh - 36)
	end
	local nx, ny, nw = x + gw + G, cy, w - gw - G
	if not L.side then
		nx, ny, nw = x, cy + gh + G, w
	end
	panel(p, nx, ny, nw, L.side and gh or L.now_h, "RIGHT NOW")
	for i, r in ipairs(DK.now_rows()) do
		local ry = ny + 32 + (i - 1) * 20
		p.cv:rect(nx + PAD, ry + 4, 7, 7, r[3])
		p.cv:text(nx + PAD + 14, ry, r[1], "body", COL.dim)
		p.cv:text(nx + PAD + 112, ry, DR.fit(r[2], "body", nw - 2 * PAD - 112), "body", COL.text)
	end
	cy = cy + gh + G + (L.side and 0 or L.now_h + G)
	local lw = L.three and math.floor((w - 2 * G) / 3) or w
	local function spot(i)
		return L.three and x + (i - 1) * (lw + G) or x, L.three and cy or cy + (i - 1) * (lh + G)
	end
	local a, b = spot(1)
	DK.supply_panel(p, a, b, lw, lh)
	a, b = spot(2)
	DK.ready_panel(p, n, a, b, lw, lh)
	a, b = spot(3)
	DK.time_panel(p, a, b, lw, lh)
	cy = cy + (L.three and lh or 3 * lh + 2 * G) + G
	flow(p, n, DK.TOOLS, x, cy, w, 24, 6)
end

-- The Session Report ------------------------------------------------------------------------------------------

local RW = { head = 58, low = 176 }
local function lane(p, x, y, w, h, name, value)
	p.cv:text(x + PAD, y + 4, name, "body", COL.dim)
	p.cv:text(x + PAD, y + 20, value, "head", COL.text)
	p.cv:rect(x + 104, y + h, w - 104 - PAD, 1, COL.line)
end
local function report(p, n, x, y, w, h)
	local SE = require("session")
	local all, secs = RL.earned(), math.max(1, os.time() - RL.since)
	local buttons = { { "ses_open", "Combat and Earnings" }, { "rep_reset", "Start Over" } }
	local bw = width_of(buttons)
	p.cv:text(x, y + 2, DR.fit(string.format("%s XP earned since %s", P.short(all), P.clock(RL.since)), "head", w - bw - 20), "head", COL.text)
	p.cv:text(x, y + 26, DR.fit(string.format("%s, %s an hour. Level %s. %d kills, %d %s, %d kept.", P.time(secs), P.short(all * 3600 / secs), tostring(game.player.level or "?"),
		SE.all.kills, SE.deaths, SE.deaths == 1 and "death" or "deaths", SE.kept or 0), "body", w - bw - 20), "body", COL.dim)
	flow(p, n, buttons, x + w - bw, y + 6, bw + 10, 26, 6)
	local cy = y + RW.head
	local three = w >= 760
	local low = three and RW.low or 3 * RW.low + 2 * G
	local gh = math.max(300, h - RW.head - G - low)
	panel(p, x, cy, w, gh, "HOW IT WENT")
	spans(p, n, x + w - PAD, cy + 6)
	local v = P.view()
	local left, gw = x + 104, w - 104 - PAD
	if #v.points < 2 then
		p.cv:text_center(x + w / 2, cy + gh / 2 - 8, v.none, "body", COL.dim)
	else
		local function px(t) return left + gw * math.max(0, math.min(1, (t - v.t0) / math.max(1, v.t1 - v.t0))) end
		local top, room = cy + 52, gh - 52 - 26
		local h1, h2, h3 = math.floor(room * 0.5), math.floor(room * 0.25), math.floor(room * 0.25) - 4
		local y1, y2, y3 = top, top + h1, top + h1 + h2
		local last = RL.track[#RL.track] or {}
		lane(p, x, y1, w, h1, "XP an hour", P.round((P.xp or {}).rate or 0))
		lane(p, x, y2, w, h2, "Kills an hour", P.round(last.k or 0))
		lane(p, x, y3, w, h3, "Mana", (last.m or 0) .. "%")
		-- The clock.
		for _, t in ipairs(v.ticks(math.max(2, math.floor(gw / 92)))) do
			local tx = math.floor(px(t))
			p.cv:rect(tx, top, 1, room - 4, p.alpha(COL.line, 90))
			local words = v.clock(t)
			local tw = DR.measure(words, "body")
			p.cv:text(math.max(left, math.min(left + gw - tw, tx - tw / 2)), cy + gh - 22, words, "body", COL.dim)
		end
		local function ground(points, key, high, ly, lh, c)
			for i = 2, #points do
				local a, b = points[i - 1], points[i]
				local x0, x1 = px(a.t), px(b.t)
				if x1 > x0 and not b.gap then
					local ya, yb = ly + lh - (lh - 8) * math.min(1, a[key] / high), ly + lh - (lh - 8) * math.min(1, b[key] / high)
					p.cv:slope(x0, x1, ya, yb, ly + lh, ly + lh, p.alpha(c, 46))
					local th = math.min(10, math.sqrt(1 + ((yb - ya) / (x1 - x0)) ^ 2))
					p.cv:slope(x0, x1, ya - th, yb - th, ya + th, yb + th, c)
				end
			end
			C.breathe(0.5)
		end
		ground(v.points, "v", math.max(1, v.best.v), y1, h1, COL.green)
		local runs = {}
		for _, r in ipairs(RL.track) do
			if r.t >= v.t0 and r.t <= v.t1 then
				runs[#runs + 1] = r
			end
		end
		local n_bars = math.max(10, math.min(72, math.floor(gw / 14)))
		local bars, most = RL.bars(runs, v.t0, v.t1, n_bars, "k"), 1
		for _, b in ipairs(bars) do
			most = math.max(most, b.v)
		end
		for i, b in ipairs(bars) do
			local bh = (h2 - 10) * b.v / most
			p.cv:rect(left + (i - 1) * gw / n_bars + 1, y2 + h2 - bh, gw / n_bars - 2, bh, COL.red)
		end
		local mana, each = {}, math.max(1, math.ceil(#runs / 120))
		for i = 1, #runs, each do
			mana[#mana + 1] = runs[i]
		end
		ground(mana, "m", 100, y3, h3, BLUE)
		-- What happened.
		local clear = left
		local marks = marks_of(v.t0, v.t1)
		marks[#marks + 1] = { t = v.best.t, words = "Best: " .. P.round(v.best.v), color = COL.green }
		table.sort(marks, function(a, b) return a.t < b.t end)
		for _, m in ipairs(marks) do
			local mx = math.floor(px(m.t))
			for dy = 0, room - 5, 9 do
				p.cv:rect(mx, top + dy, 1, 4, m.color)
			end
			p.cv:rect(mx - 3, top - 14, 7, 7, m.color)
			local tw = DR.measure(m.words, "body")
			local tx = math.min(mx + 8, left + gw - tw)
			if tx >= clear then
				p.cv:text(tx, top - 19, m.words, "body", COL.text)
				clear = tx + tw + 14
			end
		end
	end
	cy = cy + gh + G
	local lw = three and math.floor((w - 2 * G) / 3) or w
	local lines = math.floor((RW.low - 38) / 22)
	local function at(i)
		return three and x + (i - 1) * (lw + G) or x, three and cy or cy + (i - 1) * (RW.low + G)
	end
	local a, b = at(1)
	panel(p, a, b, lw, RW.low, "XP BY PLACE")
	local rows = RL.place_rows(4)
	for i, r in ipairs(rows) do
		local ry = b + 30 + (i - 1) * 34
		p.cv:text(a + PAD, ry, DR.fit(r[1], "body", lw - 2 * PAD - 110), "body", COL.text)
		p.cv:text_right(a + lw - PAD, ry, P.short(r[2]) .. " in " .. P.time(r[3]), "body", COL.text)
		bar(p, a + PAD, ry + 19, lw - 2 * PAD, 6, r[2] / rows[1][2], COL.green)
	end
	if #rows == 0 then
		p.cv:text(a + PAD, b + 32, "Nothing earned yet", "body", COL.dim)
	end
	a, b = at(2)
	panel(p, a, b, lw, RW.low, "LOOT KEPT LATELY")
	local k = #RL.kept
	for i = 1, math.min(4, k) do
		local it = RL.kept[k - i + 1]
		local ry = b + 30 + (i - 1) * 34
		p.cv:text(a + PAD, ry, DR.fit(it.name, "body", lw - 2 * PAD - 62), "body", COL.text)
		p.cv:text_right(a + lw - PAD, ry, P.clock(it.t), "body", COL.dim)
		p.cv:text(a + PAD, ry + 15, DR.fit(it.why, "body", lw - 2 * PAD), "body", COL.dim)
	end
	if k == 0 then
		p.cv:text(a + PAD, b + 32, DR.fit(require("rynth").on() and "RynthAI doesn't tell which items it kept" or "Nothing kept yet", "body", lw - 2 * PAD), "body", COL.dim)
	end
	a, b = at(3)
	panel(p, a, b, lw, RW.low, "WHAT HAPPENED")
	local e = #RL.events
	for i = 1, math.min(lines, e) do
		local ev = RL.events[e - i + 1]
		local ry = b + 32 + (i - 1) * 22
		p.cv:text(a + PAD, ry, P.clock(ev.t), "body", COL.dim)
		p.cv:rect(a + PAD + 70, ry + 4, 7, 7, DK.MARK[ev.kind] or COL.dim)
		p.cv:text(a + PAD + 84, ry, DR.fit(ev.words, "body", lw - 2 * PAD - 84), "body", COL.text)
	end
	if e == 0 then
		p.cv:text(a + PAD, b + 32, DR.fit("Levels, deaths and supply trips are noted here", "body", lw - 2 * PAD), "body", COL.dim)
	end
end

local BU = require("bbui")
BU.PAINT.home_deck = home
BU.HIDE_EMPTY.search_results = true
BU.PAINT_H.home_deck = function(w) return plan(w).least end
BU.PAINT.report_deck = report
BU.PAINT_H.report_deck = function(w) return RW.head + 300 + G + (w >= 760 and RW.low or 3 * RW.low + 2 * G) end

local win = nil
function DK.open()
	if not BU.active() then
		-- (Pyreal's own look draws no such page: the figures in the Session window.)
		C.say("The Session Report needs Big Brother's own look (Settings, Extra Settings). Opening Combat and Earnings instead.")
		return require("session").open()
	end
	win = win or C.ui_window{ id = "report", title = "Session Report", width = 150, height = 42, resizable = true, ui.chart{ id = "report_deck", width = 620, height = 400, style = "line", min = 0, series = { { values = { 0, 0 }, color = "#7CD992", label = "XP" } } } }
	win:show()
end
function DK.clicked(e)
	if e.id == "report_open" then
		DK.open()
	elseif string.find(tostring(e.id), "^xp_span_%d$") then
		C.S.xp_span = DK.SPANS[tonumber(string.sub(e.id, -1))][2]
		C.save()
	elseif e.id == "ses_open" and e.window == "report" then
		require("session").open()
	elseif e.id == "rep_reset" then
		RL.reset()
		RL.save()
	elseif string.find(tostring(e.id), "^home_do_%d+$") then
		local d = (DK.ready_shown or {})[tonumber(string.match(e.id, "%d+"))]
		if d ~= nil then
			DK.do_daily(d)
		end
	else
		return false
	end
	DK.stamp(true)
	return true
end
function DK.do_daily(e)
	local Q, Z = require("quests"), require("lazy")
	if Z.on or C.job ~= nil or require("qscript").running ~= nil then
		C.say("Big Brother is busy with %s: Cancel All first.", tostring(C.job or require("qscript").running or Z.name()))
		return
	end
	Q.chosen = e.key
	Z.start(Q, Q.chosen_entry() or e)
end
function DK.closed(e)
	if e.window == "report" then
		win = nil
	end
end
-- Drawn again as its figures change: at most once a second, and only what's on the screen.
local stamped, last = -100, nil
function DK.stamp(now)
	if not now and os.clock() - stamped < 1 then
		return
	end
	stamped = os.clock()
	for _, a in ipairs({ { "main", "home_deck" }, { "report", "report_deck" } }) do
		local w = BU.wins[a[1]]
		local n = w ~= nil and w.open and w.nodes[a[2]] or nil
		if n ~= nil and w.visible ~= nil and w.visible[n] then
			w.dirty = true
			BU.soon(w)
		end
	end
end
function DK.tick()
	if os.clock() - (last or -100) >= 1 then
		last = os.clock()
		DK.stamp(true)
	end
end

return DK
