-- The Session window: what you deal and take, monster by monster, and what you earn an hour, spot by spot.
-- (29 Dec 11:10: the combat and profit trackers Mag-Tools had for Decal, and Oracle of Dereth's income page; written new, on
-- Pyreal's own combat events, which say who hit whom, for how much and with what.)

local C = require("core")
local P = require("progress")
local SE = { page = "Combat", changed = true, sort = "Damage dealt" }
local DIM, ACCENT, GOOD, BAD = "#A8A29A", "#8FC7F0", "#9BD49B", "#E08A7A"
SE.MOST = 200 -- monsters kept
SE.GAP = 6 -- seconds without a blow, and the fight is over
SE.SORTS = { "Damage dealt", "Damage taken", "Kills", "Biggest hit on you", "Name" }
SE.TYPES = { slash = "Slash", pierce = "Pierce", bludgeon = "Bludgeon", cold = "Cold", fire = "Fire", acid = "Acid", lightning = "Lightning",
	nether = "Nether", drain = "Drain", other = "Other" }

-- Combat ------------------------------------------------------------------------------------------------------

function SE.reset()
	SE.mon, SE.n = {}, 0
	SE.all = { dealt = 0, taken = 0, hits = 0, crits = 0, missed = 0, blows = 0, avoided = 0, kills = 0, most = 0, most_on = nil, most_taken = 0, most_from = nil, by = {}, on = {} }
	SE.fought, SE.last = 0, nil
	SE.money = { since = os.clock(), xp = 0, lum = 0, coins = 0, pyreals = 0, hunted = 0 }
	SE.held, SE.xp0 = nil, nil
	SE.deaths, SE.kept, SE.tally = 0, nil, nil
	SE.changed = true
end
-- The session goes on through a reload, a crash or a relog of the same character within half an hour (an overnight run's
-- figures began again at each), and begins anew with another one.
SE.RESUME = 1800
function SE.keep()
	local m = SE.money
	SE.kept_at = os.clock()
	pcall(function()
		store.character.bigbrother_session = { at = os.time(), secs = os.clock() - m.since, xp = m.xp, lum = m.lum, coins = m.coins,
			pyreals = m.pyreals, hunted = m.hunted, kills = SE.all.kills, deaths = SE.deaths, kept = SE.kept }
	end)
end
function SE.whose()
	local me = game.player.name
	if me == nil or me == SE.who then
		return
	end
	if SE.who ~= nil then
		SE.reset()
	end
	SE.who, SE.kept_at = me, os.clock()
	local ok, s = pcall(function() return store.character.bigbrother_session end)
	if ok and type(s) == "table" and os.time() - (tonumber(s.at) or 0) <= SE.RESUME then
		local m = SE.money
		m.since = m.since - (tonumber(s.secs) or 0)
		for _, k in ipairs({ "xp", "lum", "coins", "pyreals", "hunted" }) do
			m[k] = m[k] + (tonumber(s[k]) or 0)
		end
		SE.all.kills, SE.deaths = SE.all.kills + (tonumber(s.kills) or 0), SE.deaths + (tonumber(s.deaths) or 0)
		if s.kept ~= nil then
			SE.kept = (SE.kept or 0) + s.kept
		end
		SE.changed = true
	end
end
local function of(name)
	name = tostring(name or "?")
	local m = SE.mon[name]
	if m == nil then
		if SE.n >= SE.MOST then
			name = "Others"
			m = SE.mon[name]
		end
		if m == nil then
			m = { name = name, dealt = 0, hits = 0, crits = 0, crit_sum = 0, most = 0, missed = 0, kills = 0, taken = 0, blows = 0, avoided = 0, most_taken = 0, by = {}, on = {} }
			SE.mon[name], SE.n = m, SE.n + 1
		end
	end
	return m
end
-- A blow either way: the seconds since the one before count as fighting, unless the fight was over.
local function fighting()
	local now = os.clock()
	if SE.last ~= nil and now > SE.last and now - SE.last <= SE.GAP then
		SE.fought = SE.fought + (now - SE.last)
	end
	SE.last = now
	SE.changed = true
end
function SE.on_damage(e)
	if type(e) ~= "table" or e.name == nil then
		return
	end
	local m, a, amt, t = of(e.name), SE.all, tonumber(e.amount) or 0, SE.TYPES[e.type or ""] or "Other"
	fighting()
	if e.side == "dealt" then
		m.dealt, m.hits, a.dealt, a.hits = m.dealt + amt, m.hits + 1, a.dealt + amt, a.hits + 1
		m.by[t], a.by[t] = (m.by[t] or 0) + amt, (a.by[t] or 0) + amt
		if e.critical then
			m.crits, m.crit_sum, a.crits = m.crits + 1, m.crit_sum + amt, a.crits + 1
		end
		m.most = math.max(m.most, amt)
		if amt > a.most then
			a.most, a.most_on = amt, m.name
		end
	elseif e.side == "taken" then
		m.taken, m.blows, a.taken, a.blows = m.taken + amt, m.blows + 1, a.taken + amt, a.blows + 1
		m.on[t], a.on[t] = (m.on[t] or 0) + amt, (a.on[t] or 0) + amt
		m.most_taken = math.max(m.most_taken, amt)
		if amt > a.most_taken then
			a.most_taken, a.most_from = amt, m.name
		end
	end
end
-- Evaded or resisted, either way.
function SE.on_missed(e)
	if type(e) ~= "table" or e.name == nil then
		return
	end
	local m, a = of(e.name), SE.all
	fighting()
	if e.side == "dealt" then
		m.missed, a.missed = m.missed + 1, a.missed + 1
	elseif e.side == "taken" then
		m.avoided, a.avoided = m.avoided + 1, a.avoided + 1
	end
end
function SE.on_kill(e)
	if type(e) ~= "table" or e.own == false or e.name == nil then
		return
	end
	of(e.name).kills = of(e.name).kills + 1
	SE.all.kills = SE.all.kills + 1
	SE.changed = true
	local s = SE.spot_now
	if s ~= nil then
		s.kills = (s.kills or 0) + 1
	end
end
C.on("combat.damage", SE.on_damage)
C.on("combat.evaded", SE.on_missed)
C.on("combat.resisted", SE.on_missed)
C.on("combat.kill", SE.on_kill)

local function share(n, all)
	return all > 0 and string.format("%d%%", math.floor(n * 100 / all + 0.5)) or "-"
end
-- "Nether 82%, Fire 18%": the most first, three at most.
local function kinds(by)
	local l, sum = {}, 0
	for k, v in pairs(by) do
		l[#l + 1], sum = { k, v }, sum + v
	end
	C.sort(l, function(a, b) return a[2] > b[2] end)
	local out = {}
	for i = 1, math.min(3, #l) do
		out[i] = l[i][1] .. " " .. share(l[i][2], sum)
	end
	return #out > 0 and table.concat(out, ", ") or "-"
end
SE.kinds = kinds
function SE.dps()
	return SE.fought >= 1 and SE.all.dealt / SE.fought or 0
end
local KEY = { ["Damage dealt"] = "dealt", ["Damage taken"] = "taken", Kills = "kills", ["Biggest hit on you"] = "most_taken" }
function SE.monsters()
	local l = {}
	for _, m in pairs(SE.mon) do
		l[#l + 1] = m
	end
	local k = KEY[SE.sort]
	C.sort(l, function(a, b)
		if k ~= nil and a[k] ~= b[k] then
			return a[k] > b[k]
		end
		return a.name < b.name
	end)
	return l
end
function SE.combat_rows()
	local rows = {}
	for _, m in ipairs(SE.monsters()) do
		rows[#rows + 1] = { m.name, tostring(m.kills), P.short(m.dealt), m.hits > 0 and P.short(m.dealt / m.hits) or "-", P.short(m.most), share(m.crits, m.hits),
			share(m.hits, m.hits + m.missed), P.short(m.taken), m.blows > 0 and P.short(m.taken / m.blows) or "-", P.short(m.most_taken), share(m.avoided, m.avoided + m.blows) }
	end
	return rows
end
function SE.combat_words()
	local a = SE.all
	return string.format("%s damage a second while fighting (%s in all, %s of fighting). %s of your hits are critical; %s land. Biggest hit %s%s.",
		P.short(SE.dps()), P.short(a.dealt), P.time(SE.fought), share(a.crits, a.hits), share(a.hits, a.hits + a.missed), P.short(a.most), a.most_on and (" on " .. a.most_on) or ""),
		string.format("Taken: %s in all; you avoid %s. Biggest hit on you %s%s. By kind: %s.", P.short(a.taken), share(a.avoided, a.avoided + a.blows), P.short(a.most_taken),
			a.most_from and (" from " .. a.most_from) or "", kinds(a.on))
end

-- Earnings ----------------------------------------------------------------------------------------------------

-- What came in, from the game's own lines: Conquest Coins and banked luminance.
local function number(s)
	return tonumber((string.gsub(tostring(s or ""), ",", "")))
end
function SE.heard(text)
	local lum = string.match(text, "^You've banked ([%d,]+) Luminance%.")
	if lum ~= nil then
		return "lum", number(lum)
	end
	local n = string.match(text, " gives you ([%d,]+) Conquest Coins?%.") or string.match(text, "^You have received %(?([%d,]+)%)? Conquest Coins?")
	if n ~= nil then
		return "coins", number(n)
	elseif string.find(text, " gives you Conquest Coin.", 1, true) or string.find(text, "^You have received Conquest Coin") then
		return "coins", 1
	end
	return nil
end
local function gain(what, n)
	n = tonumber(n) or 0
	if n <= 0 then
		return
	end
	SE.money[what] = SE.money[what] + n
	if SE.spot_now ~= nil then
		SE.spot_now[what] = (SE.spot_now[what] or 0) + n
		SE.spots_dirty = true
	end
	SE.changed = true
end
SE.gain = gain
C.on("chat.line", function(e)
	if e.kind == "tell" or e.kind == "speech" or e.kind == "channel" then
		return
	end
	local text = tostring(e.text or "")
	if string.find(text, "withdr", 1, true) or string.find(text, "Withdr", 1, true) then
		SE.held = nil -- (Out of your own bank: not earned. Counted anew from here.)
		return
	end
	local what, n = SE.heard(text)
	if what ~= nil then
		gain(what, n)
	end
end)
-- Pyreals and trade notes carried, in pyreals.
function SE.cash()
	local sum = 0
	for _, class in ipairs({ "Money", "TradeNote" }) do
		local ok, list = pcall(function() return game.world:find({ inventory = true, class = class }) end)
		for _, o in ipairs(ok and type(list) == "table" and list or {}) do
			sum = sum + (tonumber(o.value) or 0)
		end
	end
	return sum
end

-- Where you hunt: { secs, xp, lum, coins, pyreals, kills, at } each, kept with the character.
SE.SPOTS_MOST, SE.SPOT_SECS = 60, 300
function SE.spots()
	if SE.book == nil then
		local ok, b = pcall(function() return store.character.bigbrother_spotlog end)
		SE.book = ok and type(b) == "table" and b or {}
	end
	return SE.book
end
local function save_spots()
	SE.spots_dirty, SE.saved_at = false, os.clock()
	pcall(function() store.character.bigbrother_spotlog = SE.book end)
end
-- The spot's name: the quest or loop under way, else the place.
function SE.spot_name()
	local QS = require("qscript")
	if QS.running ~= nil then
		return tostring(QS.running)
	end
	local p = game.player.position
	if p == nil or p.cell == nil then
		return nil
	end
	local ok, dg = pcall(function() return require("stalk").dungeon_of(math.floor(p.cell / 0x10000)) end)
	if ok and type(dg) == "table" and dg.name ~= nil then
		return tostring(dg.name)
	end
	-- (Out of doors: your route, while it's walked; else the coordinates, to the nearest whole ones.)
	local V = require("tank").values
	if V ~= nil and V.EnableNav == true and tostring(V.Route or "") ~= "" then
		return "Route " .. tostring(V.Route)
	end
	local c = game.player.outside ~= false and game.player.coords or nil
	if c == nil or c.x == nil or c.y == nil then
		return nil
	end
	local function side(v, plus, minus)
		return string.format("%d%s", math.floor(math.abs(v) + 0.5), v < 0 and minus or plus)
	end
	return "Around " .. side(c.y, "N", "S") .. " " .. side(c.x, "E", "W")
end
local function spot_of(name)
	local b = SE.spots()
	if b[name] == nil then
		local n, old = 0, nil
		for k, s in pairs(b) do
			n = n + 1
			if old == nil or (s.at or 0) < (b[old].at or 0) then
				old = k
			end
		end
		if n >= SE.SPOTS_MOST and old ~= nil then
			b[old] = nil
		end
		b[name] = { secs = 0, xp = 0, lum = 0, coins = 0, pyreals = 0, kills = 0 }
	end
	b[name].at = os.time()
	return b[name]
end
function SE.rate(n, secs)
	return secs > 0 and n * 3600 / secs or 0
end
function SE.spot_rows()
	local l = {}
	for name, s in pairs(SE.spots()) do
		if (s.secs or 0) >= SE.SPOT_SECS then
			l[#l + 1] = { name, s }
		end
	end
	C.sort(l, function(a, b) return SE.rate(a[2].xp or 0, a[2].secs) > SE.rate(b[2].xp or 0, b[2].secs) end)
	SE.shown = l
	local rows = {}
	for i, x in ipairs(l) do
		local s = x[2]
		local function r(k)
			return P.short(SE.rate(s[k] or 0, s.secs))
		end
		rows[i] = { x[1], P.time(s.secs), r("xp"), r("lum"), r("coins"), r("pyreals"), r("kills") }
	end
	return rows
end
function SE.money_rows()
	local m, secs = SE.money, math.max(1, os.clock() - SE.money.since)
	local rows = {}
	for _, x in ipairs({ { "Experience", "xp" }, { "Luminance", "lum" }, { "Conquest Coins", "coins" }, { "Pyreals and notes", "pyreals" } }) do
		rows[#rows + 1] = { x[1], P.short(m[x[2]]), P.short(SE.rate(m[x[2]], secs)) }
	end
	rows[#rows + 1] = { "Kills", tostring(SE.all.kills), P.short(SE.rate(SE.all.kills, secs)) }
	rows[#rows + 1] = { "Deaths", tostring(SE.deaths), P.short(SE.rate(SE.deaths, secs)) }
	if SE.kept ~= nil then
		rows[#rows + 1] = { "Items your loot profile kept", tostring(SE.kept), P.short(SE.rate(SE.kept, secs)) }
	end
	return rows
end

-- Each second or so: experience and cash gained, and the time at this spot while hunting.
local at, cash_at, spot_at = nil, -100, -100
function SE.tick()
	local now = os.clock()
	local dt = at ~= nil and math.min(5, math.max(0, now - at)) or 0
	at = now
	SE.whose()
	-- Deaths, as Death notes them; and what the loot profile took, from Tank's own count (it starts at nothing with Tank).
	if C.died_at ~= SE.died then
		SE.died = C.died_at
		SE.deaths = SE.deaths + (C.died_at ~= nil and 1 or 0)
	end
	local t = C.tank and tonumber(C.tank.kept) or nil
	if t ~= nil then
		SE.kept = (SE.kept or 0) + (SE.tally ~= nil and (t >= SE.tally and t - SE.tally or t) or 0)
		SE.tally = t
	end
	if now - (SE.kept_at or now) >= 60 then
		SE.keep()
	end
	local hunting = C.tank ~= nil and C.tank.running and C.tank.mode == "hunting" and not C.tank.paused or require("qscript").hunting == true
	SE.hunting = hunting
	if hunting then
		if now - spot_at >= 5 then
			spot_at = now
			local name = SE.spot_name()
			SE.spot_now = name ~= nil and spot_of(name) or nil
			SE.spot_named = name
		end
		SE.money.hunted = SE.money.hunted + dt
		if SE.spot_now ~= nil then
			SE.spot_now.secs = (SE.spot_now.secs or 0) + dt
			SE.spots_dirty = true
		end
	else
		SE.spot_now, SE.spot_named, spot_at = nil, nil, -100
	end
	local xp = game.player.xp
	local total = xp ~= nil and tonumber(xp.total) or nil
	if total ~= nil then
		if SE.xp0 ~= nil and total > SE.xp0 then
			gain("xp", total - SE.xp0)
		end
		SE.xp0 = total
	end
	if now - cash_at >= 10 then
		cash_at = now
		local held = SE.cash()
		if SE.held ~= nil and held > SE.held then
			gain("pyreals", held - SE.held)
		end
		SE.held = held
	end
	if SE.spots_dirty and now - (SE.saved_at or 0) >= 60 then
		save_spots()
	end
	SE.show()
end
C.on("session.logout", function()
	if SE.who ~= nil then
		SE.keep()
	end
	if SE.book ~= nil then
		save_spots()
	end
	SE.book, SE.spot_now, SE.held, SE.xp0 = nil, nil, nil, nil
end)

-- The window --------------------------------------------------------------------------------------------------

local win, shown_at = nil, -100
local function put(id, key, value)
	local ok, n = pcall(win.get, win, id)
	if ok and n ~= nil then
		n[key] = value
	end
end
function SE.show(now)
	if win == nil or not now and (os.clock() - shown_at < 2) then
		return
	end
	shown_at = os.clock()
	if SE.changed or now then
		SE.changed = false
		local a, b = SE.combat_words()
		put("ses_dealt", "text", a)
		put("ses_taken", "text", b)
		put("ses_mon", "rows", SE.combat_rows())
		put("ses_kinds", "text", "Your damage by kind: " .. kinds(SE.all.by) .. ".")
		put("ses_spots", "rows", SE.spot_rows())
	end
	put("ses_money", "rows", SE.money_rows())
	put("ses_since", "text", string.format("Since %s ago%s.", P.time(os.clock() - SE.money.since),
		SE.spot_named and (", hunting at " .. SE.spot_named) or ""))
	local CF = require("chatfix")
	put("ses_tasks", "rows", CF.task_rows())
end
function SE.open()
	if win ~= nil then
		win:show()
		return SE.show(true)
	end
	win = C.ui_window{ id = "session", title = "Session", width = 128, height = 40, resizable = true,
		ui.tabs{ id = "ses_tabs", selected = 1, grow = 1,
			ui.group{ title = "Combat",
				ui.label{ id = "ses_dealt", text = "", color = GOOD }, ui.label{ id = "ses_taken", text = "", color = BAD }, ui.label{ id = "ses_kinds", text = "", color = DIM },
				ui.row{ ui.choice{ id = "ses_sort", text = "Sort by", options = SE.SORTS, value = SE.sort }, ui.button{ id = "ses_reset", text = "Start Over" } },
				ui.list{ id = "ses_mon", columns = { { title = "Monster", grow = 1 }, { title = "Kills", width = 6 }, { title = "Dealt", width = 8 }, { title = "Average", width = 8 },
					{ title = "Biggest", width = 8 }, { title = "Crit", width = 6 }, { title = "Land", width = 6 }, { title = "Taken", width = 8 }, { title = "Average", width = 8 },
					{ title = "Biggest", width = 8 }, { title = "Avoid", width = 6 } }, rows = {}, height = 16 },
				ui.label{ id = "ses_one", text = "Click a monster for what it hits you with.", color = ACCENT } },
			ui.group{ title = "Earnings",
				ui.label{ id = "ses_since", text = "", color = ACCENT },
				ui.list{ id = "ses_money", columns = { { title = "Earned", grow = 1 }, { title = "So far", width = 14 }, { title = "An hour", width = 14 } }, rows = {}, height = 8 },
				ui.label{ text = "Your hunting spots, what each brings an hour (after 5 minutes there):", color = DIM },
				ui.list{ id = "ses_spots", columns = { { title = "Spot", grow = 1 }, { title = "Time", width = 9 }, { title = "XP", width = 9 }, { title = "Luminance", width = 10 },
					{ title = "Coins", width = 8 }, { title = "Pyreals", width = 9 }, { title = "Kills", width = 7 } }, rows = {}, height = 12 },
				ui.row{ ui.button{ id = "ses_forget", text = "Forget This Spot" }, ui.button{ id = "ses_reset2", text = "Start Over" },
					ui.label{ text = "Pyreals: coins and notes that came into your packs. Start Over keeps the spots.", color = DIM, grow = 1 } } },
			ui.group{ title = "Kill Tasks",
				ui.list{ id = "ses_tasks", columns = { { title = "Task", grow = 1 }, { title = "Killed", width = 16 }, { title = "Done", width = 8 }, { title = "An hour", width = 9 }, { title = "Left, at this rate", width = 18 } },
					rows = {}, height = 16 },
				ui.label{ text = "From the game's own \"You have killed...\" lines. Settings > Chat can keep those lines out of your chat.", color = DIM } } } }
	win:show()
	SE.show(true)
end
function SE.clicked(e)
	if e.window ~= "session" then
		return false
	end
	if e.id == "ses_reset" or e.id == "ses_reset2" then
		SE.reset()
		SE.keep()
		SE.show(true)
	elseif e.id == "ses_forget" then
		local x = (SE.shown or {})[SE.picked or 0]
		if x == nil then
			C.say("Click a hunting spot in the list first.")
		else
			SE.spots()[x[1]] = nil
			SE.picked, SE.spot_now = nil, nil
			save_spots()
			SE.changed = true
			SE.show(true)
		end
	end
	return true
end
function SE.selected(e)
	if e.window ~= "session" then
		return false
	end
	local i = e.rows and e.rows[1]
	if e.id == "ses_spots" then
		SE.picked = i
	elseif e.id == "ses_mon" and i ~= nil then
		local m = SE.monsters()[i]
		if m ~= nil then
			put("ses_one", "text", string.format("%s hits you with: %s. You hit it with: %s.", m.name, kinds(m.on), kinds(m.by)))
		end
	end
	return true
end
function SE.change(e)
	if e.window ~= "session" then
		return false
	end
	if e.id == "ses_sort" then
		SE.sort = e.value
		SE.changed = true
		SE.show(true)
	end
	return true
end
function SE.closed(e)
	if e.window == "session" then
		win = nil
	end
end

SE.reset()
return SE
