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
local function width_of(list)
	local w = 0
	for _, b in ipairs(list) do
		w = w + math.max(b[4] or 0, math.ceil(DR.measure(b[2], "body")) + 24) + 6
	end
	return w - 6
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
-- The Home screen ---------------------------------------------------------------------------------------------
-- Three layouts to choose from (Home itself, or Settings, Extra Settings): the same buttons and figures, set out another way.
-- None of them is stretched over a wide window, and the graph is the Session Report's. (2 Jan 01:59: "having all the buttons
-- all the way over to the right and having the XP meter take a good third of the home page is very very distracting". 02:05:
-- "could we make a few different options for the Home screen and allow the player to change it".)

DK.LAYOUTS = { "Button rail", "Cards", "Classic", "My Dashboard" }
DK.WIDEST = 1120
function DK.layout()
	for _, l in ipairs(DK.LAYOUTS) do
		if l == C.S.home_layout then
			return l
		end
	end
	return DK.LAYOUTS[1]
end

-- What there is to say: { name, words, colour, button id, its words } each, and the same for every layout.
local function bare(s, head)
	return (string.gsub(tostring(s or ""), "^" .. head .. ": ", ""))
end
function DK.supply_words()
	local low = {}
	for _, s in ipairs(DK.supplies()) do
		if s[4] ~= COL.green then
			low[#low + 1] = s[1] .. " " .. P.round(s[2])
		end
	end
	return #low > 0 and "Low: " .. table.concat(low, ", ") or "All above their marks", #low > 0
end
-- The dailies off their timers, and the next to come: words, and how many are ready.
function DK.daily_words()
	local Q = require("quests")
	local list = Q.list()
	local ready, all = Q.count(list)
	local next_e = nil
	for _, e in ipairs(list) do
		if e.left ~= nil and e.left > 0 and (next_e == nil or e.left < next_e.left) then
			next_e = e
		end
	end
	if all == 0 then
		return "Press Read Timers on the Conquest tab", 0, nil, nil
	end
	-- (What they pay, added up now and then: it reads every reward.)
	if DK.worth_of ~= ready or os.clock() - (DK.worth_at or -100) > 30 then
		DK.worth_of, DK.worth_at, DK.worth = ready, os.clock(), Q.worth(list)
	end
	return string.format("%d of %d ready", ready, all), ready, DK.worth, next_e and "Next: " .. next_e.name .. " " .. string.lower(next_e.status) or nil
end
-- Your loops, those ready first: { { loop, words, ready } }.
function DK.loops(most)
	local L = require("loops")
	local out = {}
	for i, lp in ipairs(L.cfg().list or {}) do
		local all, n, of = L.all_ready(lp)
		if of > 0 then
			out[#out + 1] = { lp = lp, i = i, words = L.running == lp.name and "Running now" or L.ready_text(lp), all = all, n = n, running = L.running == lp.name }
		end
	end
	C.sort(out, function(a, b)
		local x, y = (a.running and 2 or 0) + (a.all and 1 or 0), (b.running and 2 or 0) + (b.all and 1 or 0)
		return x > y or x == y and a.i < b.i
	end)
	for i = #out, most + 1, -1 do
		out[i] = nil
	end
	return out
end
local function where_body()
	local ok, words = pcall(function() return require("stalk").where(C.S.body) end)
	return ok and tostring(words) or ""
end
function DK.body_words()
	local b = C.S.body
	local lying = b ~= nil and (C.S.body_done or "") == "" and C.died_at ~= nil
	return lying and "Not recovered yet" or "Nothing to recover", lying
end
function DK.status()
	local R, F, B, M = require("restock"), require("fellow"), require("buffs"), require("mybuffs")
	local t = C.tank or {}
	local free = DK.free
	local sup, low = DK.supply_words()
	local waiting = C.job == "resupplying" and bare(R.status, "Restock") or nil
	local daily, ready, worth, next_words = DK.daily_words()
	local fs = game.player.fellowship
	local out = {
		{ "Buffs", tostring(M.status), COL.green, "buff_refresh", "Refresh" },
		{ "Supplies", waiting or sup, low and COL.amber or COL.green, "go_restock", "Edit List" },
		{ "Loot", tostring(DK.v.loot or "?") .. (t.loot_off and ", packs full: looting is off" or free and ", " .. free .. " pack slots free" or ""), t.loot_off and COL.red or free and free <= 5 and COL.amber or COL.green,
			"go_loot", "Profiles" },
		{ "Bank", bare(R.bank_status, "Bank"), COL.green, "bank_deposit", "Deposit" },
		{ "Fellowship", fs ~= nil and string.format("%s (%d)", tostring(fs.name), #(fs.members or {})) or bare(F.status, "Fellowship"), fs ~= nil and COL.green or GREY },
		{ "Dailies", daily .. (ready > 0 and worth and ": " .. worth or ""), ready > 0 and BLUE or GREY, "lazy_all", require("lazy").all_on and "Stop" or "Do All Ready" },
	}
	if #(B.queue or {}) > 0 then
		table.insert(out, 2, { "Buffing others", bare(B.status, "Buffing"), COL.amber })
	end
	out.next_daily = next_words
	return out
end

local function play_buttons()
	local T = require("tank")
	return { { "hunt_toggle", T.hunt_label(), { main = true } }, { "monitor_toggle", T.monitor_label() }, { "cancel_all", "Cancel All" } }
end
DK.CARE = { { "buff_full", "Full Buff" }, { "restock_now", "Resupply" }, { "body_go2", "Recover Body" }, { "fellow_now", "LFG" } }
DK.OPEN = { { "report_open", "Session Report" }, { "ses_open", "Combat and Earnings" }, { "vt_open", "Timers" }, { "bd_open", "Server Lists" }, { "sifter_home", "Loot Sifter" },
	{ "go_loot", "Loot Profiles" }, { "open_portable", "Lil Brother" }, { "update_check", "Check for Updates" } }

local function headline(p, x, y, w)
	p.cv:rect(x, y + 6, 9, 9, DK.v.color or COL.dim)
	p.cv:text(x + 17, y, DR.fit(DK.v.head or "Waiting for Tank", "head", w - 17), "head", COL.text)
	return y + 30
end
local function vitals(p, x, y, w)
	local vw = (w - 2 * 20) / 3
	for i, a in ipairs({ { "health", "Health", COL.health }, { "stamina", "Stamina", COL.stamina }, { "mana", "Mana", COL.mana } }) do
		local m = game.player[a[1]] or {}
		local bx = x + (i - 1) * (vw + 20)
		p.cv:text(bx, y, a[2], "body", COL.dim)
		p.cv:text_right(bx + vw, y, string.format("%d / %d", m.current or 0, m.max or 0), "body", COL.text)
		bar(p, bx, y + 19, vw, 8, (m.max or 0) > 0 and (m.current or 0) / m.max or 0, a[3])
	end
	return y + 27
end
local function rate_line()
	return thin(P.view().points, "v", 30)
end
local function next_words()
	local xp = P.xp
	return xp.seconds and P.time(xp.seconds) or "--", string.format("Level %s", tostring(xp.level or game.player.level or "?"))
end
local function section(p, x, y, words)
	p.cv:text(x, y, words, "title", COL.blue, 1.2)
	return y + 20
end
-- A line of what's going on: a light, its name, the words, and its button.
local function line(p, n, x, y, w, c, name, words, id, label)
	local bw = id ~= nil and math.ceil(DR.measure(label, "body")) + 22 or 0
	p.cv:rect(x, y + 11, 7, 7, c)
	p.cv:text(x + 15, y + 6, DR.fit(name, "body", 142), "body", COL.dim)
	p.cv:text(x + 165, y + 6, DR.fit(words, "body", w - 165 - bw - 10), "body", COL.text)
	if id ~= nil then
		p.button(n, id, label, x + w - bw, y + 3, bw, 22)
	end
	p.cv:rect(x, y + 29, w, 1, COL.line)
	C.breathe(0.3)
	return y + 31
end
local function loop_lines(p, n, x, y, w, most)
	local list = DK.loops(most or 4)
	DK.loops_shown = list
	for i, l in ipairs(list) do
		y = line(p, n, x, y, w, (l.all or l.running) and BLUE or GREY, l.lp.name, l.words, "home_loop_" .. i, l.running and "Stop" or "Run")
	end
	return y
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

local LAY = {}
-- D: every button in one column at the left, grouped by what it's for; the rest read from top to bottom.
LAY["Button rail"] = function(p, n, x, y, w)
	local side = w >= 620
	local rw = 176
	local cy, rail = y, 0
	local groups = { { "PLAY", play_buttons(), 30 }, { "QUICK ACTIONS", DK.CARE, 26 }, { "OPEN", DK.OPEN, 24 } }
	if side then
		for g, a in ipairs(groups) do
			cy = section(p, x, cy, a[1])
			for i, b in ipairs(a[2]) do
				local h = g == 1 and i == 1 and 36 or a[3]
				p.button(n, b[1], b[2], x, cy, rw, h, b[3])
				cy = cy + h + 5
			end
			cy = cy + 9
		end
		rail = cy - y
		p.cv:rect(x + rw + 14, y, 1, rail - 12, COL.line)
		x, w, cy = x + rw + 30, w - rw - 30, y
	else
		for _, a in ipairs(groups) do
			cy = flow(p, n, a[2], x, cy, w, 26, 6) + 8
		end
	end
	cy = headline(p, x, cy, w)
	cy = vitals(p, x, cy, w) + 18
	-- Four figures, no boxes.
	local across = w >= 560 and 4 or 2
	local cw = (w - (across - 1) * 20) / across
	local next_in, level = next_words()
	local share = DK.level_share()
	local kept = RL.kept[#RL.kept]
	local secs = math.max(1, os.time() - RL.since)
	local figures = {
		{ "XP an hour", P.round(P.xp.rate or 0), nil, rate_line() },
		{ "Next level", next_in, level .. (share and string.format(", %d%% there", math.floor(share * 100)) or "") },
		{ "Kills", P.round(RL.kills), secs > 120 and P.round(RL.kills * 3600 / secs) .. " an hour" or "since " .. P.clock(RL.since) },
		{ "Kept", tostring(RL.took), kept and "Last: " .. kept.name or "Nothing yet" },
	}
	for i, f in ipairs(figures) do
		local fx, fy = math.floor(x + (i - 1) % across * (cw + 20)), cy + math.floor((i - 1) / across) * 74
		p.cv:text(fx, fy, f[1], "body", COL.dim)
		p.cv:text(fx, fy + 15, f[2], "figure", COL.text)
		if f[4] ~= nil then
			spark(p, f[4], fx, fy + 44, math.min(cw, 150), 18, COL.green)
		else
			p.cv:text(fx, fy + 45, DR.fit(f[3], "body", cw), "body", COL.dim)
		end
	end
	cy = cy + (4 / across) * 74 + 8
	cy = section(p, x, cy, "WHAT BIG BROTHER IS DOING")
	for _, s in ipairs(DK.status()) do
		cy = line(p, n, x, cy, w, s[3], s[1], s[2], s[4], s[5])
	end
	cy = loop_lines(p, n, x, cy, w)
	return math.max(rail, cy - y)
end

-- The cards: { key, name, light, words, under them, its buttons }. Read anew twice a second at most: each is drawn by itself on a
-- layout of your own.
DK.CARDS = { { "hunting", "Hunting" }, { "buffs", "Buffs" }, { "supplies", "Supplies" }, { "loot", "Loot" }, { "fellowship", "Fellowship" }, { "bank", "Bank" }, { "dailies", "Dailies" }, { "body", "Your body" } }
local cards_at, cards_kept = -100, nil
function DK.cards()
	if cards_kept ~= nil and os.clock() - cards_at < 0.5 then
		return cards_kept
	end
	local R, F = require("restock"), require("fellow")
	local play, t = play_buttons(), C.tank or {}
	local s = {}
	for _, r in ipairs(DK.status()) do
		s[r[1]] = r
	end
	local sup, low = DK.supply_words()
	local daily, ready, worth, soon = DK.daily_words()
	local fs = game.player.fellowship
	local body, lying = DK.body_words()
	local free = DK.free
	local out = {
		{ "hunting", "Hunting", DK.v.color or GREY, t.running and tostring(t.state or "Hunting") or "Stopped", t.target and "Target: " .. tostring(t.target) or t.why_not and tostring(t.why_not) or "", { play[1], play[2] } },
		{ "buffs", "Buffs", COL.green, string.match(s.Buffs[2], "^(%d+ up, %d+ off)") or s.Buffs[2], string.match(s.Buffs[2], "^%d+ up, %d+ off,%s*(.+)$") or "", { { "buff_full", "Full Buff" }, { "buff_refresh", "Refresh" } } },
		{ "supplies", "Supplies", low and COL.amber or COL.green, C.job == "resupplying" and "On a supply trip" or low and "Running low" or "All stocked", low and sup or bare(R.status, "Restock"), { { "restock_now", "Resupply" }, { "go_restock", "Edit List" } } },
		{ "loot", "Loot", s.Loot[3], tostring(DK.v.loot or "?"), (free and free .. " pack slots free, " or "") .. RL.took .. " kept", { { "go_loot", "Profiles" }, { "sifter_home", "Loot Sifter" } } },
		{ "fellowship", "Fellowship", fs ~= nil and COL.green or GREY, fs ~= nil and tostring(fs.name) or "Not in one", fs ~= nil and #(fs.members or {}) .. (#(fs.members or {}) == 1 and " member" or " members") or bare(F.status, "Fellowship"), { { "fellow_now", "LFG" } } },
		{ "bank", "Bank", COL.green, C.S.bank_auto and "Deposits by itself" or "Only when you press", bare(R.bank_status, "Bank"), { { "bank_deposit", "Deposit" } } },
		{ "dailies", "Dailies", ready > 0 and BLUE or GREY, daily, ready > 0 and worth or soon or "", { { "lazy_all", s.Dailies[5] }, { "w_conquest", "Pick One" } } },
		{ "body", "Your body", lying and COL.amber or GREY, body, lying and where_body() or "", { { "body_go2", "Recover Body" } } },
	}
	cards_at, cards_kept = os.clock(), out
	return out
end
local function card(p, n, a, bx, by, cw, ch)
	panel(p, bx, by, cw, ch)
	p.cv:rect(bx + PAD, by + 13, 7, 7, a[3])
	p.cv:text(bx + PAD + 14, by + 8, DR.fit(a[2], "body", cw - 2 * PAD - 14), "body", COL.dim)
	p.cv:text(bx + PAD, by + 28, DR.fit(a[4], "head", cw - 2 * PAD), "head", COL.text)
	p.cv:text(bx + PAD, by + 52, DR.fit(a[5], "body", cw - 2 * PAD), "body", COL.dim)
	flow(p, n, a[6], bx + PAD, by + ch - 34, cw - 2 * PAD, 24, 6)
end
function DK.card_at(p, n, key, x, y, w, h)
	for _, a in ipairs(DK.cards()) do
		if a[1] == key then
			card(p, n, a, x, y, w, h)
		end
	end
end

-- E: a card for each thing, its buttons under it.
LAY["Cards"] = function(p, n, x, y, w)
	local cy = headline(p, x, y, w - 110)
	p.button(n, "cancel_all", "Cancel All", x + w - 100, y - 3, 100, 26)
	cy = vitals(p, x, cy, w) + 14
	local cards = DK.cards()
	local across = w >= 860 and 4 or w >= 500 and 2 or 1
	local cw, ch = math.floor((w - (across - 1) * G) / across), 112
	for i, a in ipairs(cards) do
		card(p, n, a, x + (i - 1) % across * (cw + G), cy + math.floor((i - 1) / across) * (ch + G), cw, ch)
	end
	cy = cy + math.ceil(#cards / across) * (ch + G)
	-- The loops, when there are any, and the run in one line.
	cy = loop_lines(p, n, x, cy, w) + 8
	local next_in, level = next_words()
	local words = { { "XP an hour", P.round(P.xp.rate or 0) }, { level .. ", next in", next_in }, { "Kills", P.round(RL.kills) }, { "Deaths", tostring(RL.deaths) } }
	local cx = x
	for _, a in ipairs(words) do
		local a1, a2 = DR.measure(a[1], "body"), DR.measure(a[2], "bold")
		if cx > x and cx + a1 + a2 + 6 > x + w then
			break
		end
		p.cv:text(cx, cy + 2, a[1], "body", COL.dim)
		p.cv:text(cx + a1 + 6, cy + 2, a[2], "bold", COL.text)
		cx = cx + a1 + a2 + 30
	end
	if x + w - cx > 120 then
		spark(p, rate_line(), cx, cy, math.min(150, x + w - cx), 20, COL.green)
	end
	cy = cy + 30
	return flow(p, n, DK.OPEN, x, cy, w, 24, 6) - y
end

function DK.session_panel(p, rx, ry, cw, h)
	local inner = cw - 2 * PAD
	panel(p, rx, ry, cw, h, "THIS SESSION")
	local next_in, level = next_words()
	local rate = P.round(P.xp.rate or 0)
	p.cv:text(rx + PAD, ry + 28, rate, "figure", COL.text)
	local fw = DR.measure(rate, "figure")
	p.cv:text(rx + PAD + fw + 8, ry + 37, "XP an hour", "body", COL.dim)
	p.cv:text(rx + PAD, ry + 60, level .. ", next in " .. next_in, "body", COL.dim)
	local room = inner - fw - 100
	if room > 60 then
		spark(p, rate_line(), rx + cw - PAD - math.min(190, room), ry + 30, math.min(190, room), 42, COL.green)
	end
	local acts, all = RL.time_rows()
	table.sort(acts, function(a, b) return a[2] > b[2] end)
	local spent = {}
	for i = 1, math.min(3, #acts) do
		spent[i] = string.format("%s %d%%", acts[i][1], math.floor(acts[i][2] * 100 / math.max(1, all) + 0.5))
	end
	local kept = RL.kept[#RL.kept]
	for i, a in ipairs({ { "Kills", string.format("%d, %d %s", RL.kills, RL.deaths, RL.deaths == 1 and "death" or "deaths") }, { "Kept", RL.took .. (kept and ", last a " .. kept.name or "") },
		{ "Time", #spent > 0 and table.concat(spent, ", ") or "Counts while you hunt" }, { "Since", P.clock(RL.since) } }) do
		p.cv:text(rx + PAD, ry + 64 + i * 20, a[1], "body", COL.dim)
		p.cv:text(rx + PAD + 76, ry + 64 + i * 20, DR.fit(a[2], "body", inner - 76), "body", COL.text)
	end
end
-- F: the boxes Home always had, in two columns, the buttons first.
LAY["Classic"] = function(p, n, x, y, w)
	local cy = headline(p, x, y, w)
	cy = vitals(p, x, cy, w) + 14
	local two = w >= 740
	local cw = two and math.floor((w - G) / 2) or w
	local inner = cw - 2 * PAD
	local quick = {}
	for _, b in ipairs(play_buttons()) do
		quick[#quick + 1] = b
	end
	for _, b in ipairs(DK.CARE) do
		quick[#quick + 1] = b
	end
	for _, b in ipairs({ { "buff_refresh", "Refresh Buffs" }, { "go_loot", "Loot Profiles" }, { "sifter_home", "Loot Sifter" } }) do
		quick[#quick + 1] = b
	end
	local ly, ry = cy, cy
	-- Left: the buttons, and what's going on.
	local h = flow(nil, nil, quick, 0, 0, inner, 28, 6) + 32 + PAD
	panel(p, x, ly, cw, h, "QUICK ACTIONS")
	flow(p, n, quick, x + PAD, ly + 30, inner, 28, 6)
	ly = ly + h + G
	local rows = DK.status()
	h = 32 + #rows * 31 + #DK.loops(4) * 31 + 4
	panel(p, x, ly, cw, h, "WHAT BIG BROTHER IS DOING")
	local ty = ly + 28
	for _, s in ipairs(rows) do
		ty = line(p, n, x + PAD, ty, inner, s[3], s[1], s[2], s[4], s[5])
	end
	loop_lines(p, n, x + PAD, ty, inner)
	ly = ly + h
	-- Right: the session, and the supplies.
	local rx = two and x + cw + G or x
	ry = two and ry or ly + G
	local open = { { "report_open", "Session Report", { on = true } }, { "ses_open", "Combat and Earnings" }, { "vt_open", "Timers" }, { "bd_open", "Server Lists" }, { "open_portable", "Lil Brother" }, { "update_check", "Check for Updates" } }
	local bh = flow(nil, nil, open, 0, 0, inner, 24, 6)
	h = 170 + bh + PAD
	DK.session_panel(p, rx, ry, cw, h)
	flow(p, n, open, rx + PAD, ry + 170, inner, 24, 6)
	ry = ry + h + G
	local most = 6
	h = 34 + math.max(1, math.min(most, #DK.supplies() + 1)) * 24 + 4
	DK.supply_panel(p, rx, ry, cw, h)
	ry = ry + h
	return math.max(ly, ry) - y
end

-- The one you set out yourself (dash.lua), of these pieces.
DK.PC = { panel = panel, bar = bar, spark = spark, thin = thin, headline = headline, vitals = vitals, rate_line = rate_line, next_words = next_words, section = section, line = line, loop_lines = loop_lines }
LAY["My Dashboard"] = function(p, n, x, y, w)
	return require("dash").paint(p, n, x, y, w)
end
-- What's going on, in a box, the loops under it.
function DK.doing_panel(p, n, x, y, w, h)
	panel(p, x, y, w, h, "WHAT BIG BROTHER IS DOING")
	local ty = y + 28
	for _, s in ipairs(DK.status()) do
		if ty + 31 > y + h + 2 then
			return
		end
		ty = line(p, n, x + PAD, ty, w - 2 * PAD, s[3], s[1], s[2], s[4], s[5])
	end
	local room = math.min(4, math.floor((y + h - ty) / 31))
	if room > 0 then
		loop_lines(p, n, x + PAD, ty, w - 2 * PAD, room)
	end
end
function DK.button_width(words)
	return math.ceil(DR.measure(words, "body")) + 24
end

-- The height each came to when last drawn, at that width (the page scrolls by it).
local tall = {}
local function home(p, n, x, y, w, h)
	local l = DK.layout()
	local key = l .. math.floor(w)
	-- (A layout you've changed is drawn from what you made of it.)
	local D = require("dash")
	D.wide = w
	local came = math.ceil(D.mine(l) and D.paint(p, n, x, y + 4, w) or LAY[l](p, n, x, y + 4, math.min(w, DK.WIDEST))) + 10
	if tall[l] ~= came then
		tall[l] = came
		DK.again = true
	end
	tall[key] = came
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
		RL.kills, RL.deaths, RL.deaths == 1 and "death" or "deaths", RL.took), "body", w - bw - 20), "body", COL.dim)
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
		-- The minute pointed at: when, and each figure then.
		local g = p.node(n, "xp_chart", "chart")
		for i, q in ipairs(v.points) do
			local a = v.points[i - 1] and (px(v.points[i - 1].t) + px(q.t)) / 2 or px(q.t) - 6
			local z = v.points[i + 1] and (px(v.points[i + 1].t) + px(q.t)) / 2 or px(q.t) + 6
			p.hit(a, top, math.max(1, z - a), room, g, "point", i)
			if p.hover(g, "point", i) then
				local near = nil
				for _, r in ipairs(runs) do
					if near == nil or math.abs(r.t - q.t) < math.abs(near.t - q.t) then
						near = r
					end
				end
				local words = string.format("%s   %s an hour%s", v.clock(q.t), P.round(q.v), near and string.format("   %s kills an hour   mana %d%%", P.round(near.k), near.m) or "")
				local tw = DR.measure(words, "body") + 14
				local hx = math.floor(px(q.t))
				local bx = hx + 8 + tw > left + gw and hx - 8 - tw or hx + 8
				p.cv:rect(hx, top, 1, room - 4, COL.text)
				p.cv:rect(bx, top + 4, tw, 22, { 9, 12, 16, 245 })
				p.cv:outline(bx, top + 4, tw, 22, COL.line_hi)
				p.cv:text(bx + 7, top + 7, words, "body", COL.text)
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
BU.HIDE_EMPTY.search_results, BU.HIDE_EMPTY.home_update = true, true
BU.PAINT_H.home_deck = function() return tall[DK.layout()] or 620 end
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
	elseif string.find(tostring(e.id), "^home_loop_%d+$") then
		local l = (DK.loops_shown or {})[tonumber(string.match(e.id, "%d+"))]
		if l ~= nil then
			DK.run_loop(l.lp)
		end
	else
		return false
	end
	DK.stamp(true)
	return true
end
function DK.run_loop(lp)
	local L = require("loops")
	if L.running ~= nil then
		if L.running == lp.name then
			return L.stop()
		end
		C.say("Loops: %s is running; stop it first.", tostring(L.running))
		return
	end
	local no = L.busy()
	if no ~= nil then
		C.say("Loops: %s can't run now: %s.", lp.name, no)
		return
	end
	lp.paused = nil
	L.running = lp.name
	local was = C.tank.mode
	C.spawn("loop", function() L.run(lp, nil, was, nil) end)
end
-- The layout chosen, from Home or from Settings.
function DK.change(e)
	if e.id ~= "home_layout" and e.id ~= "home_layout2" then
		return false
	end
	require("dash").leave()
	C.S.home_layout = tostring(e.value)
	C.save()
	for _, id in ipairs({ "home_layout", "home_layout2" }) do
		pcall(function() C.WINS.main:get(id).value = DK.layout() end)
	end
	DK.stamp(true)
	return true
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
	elseif DK.again then
		-- (Its height was another than thought: the page drawn again by it.)
		DK.again = nil
		DK.stamp(true)
	end
end

return DK
