-- The session as it went, for the Home screen and the Session Report: a figure a minute (kills an hour, mana), what the time
-- went on, what happened and when, and the experience by place. Kept with the character, so a reload or an update in the
-- middle of a run doesn't begin it again. (2 Jan 00:53: "have C as a button that pops out the Session Report".)

local C = require("core")
local P = require("progress")
local RL = { changed = true }
RL.MOST, RL.EVENTS, RL.RESUME = 720, 80, 1800
RL.ACTS = { { "fight", "Fighting" }, { "loot", "Looting" }, { "travel", "Travel and errands" }, { "buff", "Buffs and healing" }, { "wait", "Waiting for monsters" } }

function RL.reset()
	RL.track = {}            -- { t, k (kills an hour), m (mana, a share of 100) }
	RL.acts = {}             -- seconds of each of RL.ACTS
	RL.events = {}           -- { t, kind, words }
	RL.places = {}           -- name -> { xp, secs }
	RL.kept = {}             -- { t, name, why }, the newest last
	RL.since = os.time()
	-- (Counted from the report's own start, not the Session window's: that one goes on over every quick relog, for days. 2 Jan
	-- 01:59: "1191 this session, 42 deaths", seven minutes in.)
	RL.kills, RL.deaths, RL.took = 0, 0, 0
	RL.seen_kills, RL.seen_kept = nil, nil
	RL.kills0, RL.minute, RL.level, RL.best = nil, 0, nil, nil
	RL.xp0, RL.died, RL.job = nil, C.died_at, nil
	RL.changed = true
end

function RL.event(kind, words, t)
	RL.events[#RL.events + 1] = { t = t or os.time(), kind = kind, words = words }
	while #RL.events > RL.EVENTS do
		table.remove(RL.events, 1)
	end
	RL.changed = true
end

-- Kept: each minute's figures as one line of text (a table of 720 tables is slow to store).
function RL.save()
	local out = {}
	local at = {}
	for _, p in ipairs(P.track) do
		at[p.t] = p
	end
	local seen = {}
	for i, r in ipairs(RL.track) do
		if i % 40 == 0 then
			C.breathe(0.5)
		end
		local p = at[r.t]
		seen[r.t] = true
		out[i] = string.format("%d,%.0f,%.0f,%d,%d", r.t, p and p.v or -1, p and p.xp or 0, r.k or 0, r.m or 0)
	end
	pcall(function()
		store.character.bigbrother_runlog = { at = os.time(), since = RL.since, track = table.concat(out, ";"), acts = RL.acts, events = RL.events, places = RL.places, kept = RL.kept, kills = RL.kills, deaths = RL.deaths, took = RL.took }
	end)
	RL.saved = os.clock()
end
function RL.load()
	local ok, s = pcall(function() return store.character.bigbrother_runlog end)
	if not ok or type(s) ~= "table" or os.time() - (tonumber(s.at) or 0) > RL.RESUME then
		return false
	end
	RL.since = tonumber(s.since) or RL.since
	for _, k in ipairs({ "acts", "events", "places", "kept" }) do
		if type(s[k]) == "table" then
			RL[k] = s[k]
		end
	end
	RL.kills, RL.deaths, RL.took = tonumber(s.kills) or 0, tonumber(s.deaths) or 0, tonumber(s.took) or 0
	local track, xp = {}, {}
	for t, v, all, k, m in string.gmatch(tostring(s.track or ""), "(%d+),(%-?%d+),(%d+),(%d+),(%d+)") do
		C.breathe(0.5)
		track[#track + 1] = { t = tonumber(t), k = tonumber(k), m = tonumber(m) }
		if tonumber(v) >= 0 then
			xp[#xp + 1] = { t = tonumber(t), v = tonumber(v), xp = tonumber(all) }
		end
	end
	RL.track = track
	-- (The XP graph's own, where it has begun anew: what came before it.)
	local first = P.track[1]
	local more = {}
	for _, p in ipairs(xp) do
		if first == nil or p.t < first.t then
			more[#more + 1] = p
		end
	end
	local now_xp = game.player.xp and tonumber(game.player.xp.total) or nil
	if #more > 0 and (now_xp == nil or more[#more].xp <= now_xp) then
		for _, p in ipairs(P.track) do
			more[#more + 1] = p
		end
		P.track = more
	end
	RL.changed = true
	return true
end

-- What you're at, this second: one of RL.ACTS, or nil (nothing running).
function RL.doing()
	local t = C.tank or {}
	local QS = require("qscript")
	local running = t.running and t.mode == "hunting" and not t.paused
	local s = tostring(t.state or "")
	if s == "Fighting" or s == "Bitch slapping" then
		return "fight"
	elseif running and s == "Looting" then
		return "loot"
	elseif s == "Buffing" or s == "Healing" or s == "Recharging" or s == "Dispelling" or s == "Resting" or t.mode == "buffing" then
		return (running or QS.running ~= nil or t.mode == "buffing") and "buff" or nil
	elseif C.job ~= nil or C.in_portal_space() or QS.running ~= nil then
		return "travel"
	elseif running then
		return (s == "Walking" or s == "Navigating" or s == "Running" or s == "Following") and "travel" or "wait"
	end
	return nil
end

local at = nil
function RL.tick()
	local now = os.clock()
	local dt = at ~= nil and math.min(5, math.max(0, now - at)) or 0
	at = now
	local me = game.player.name
	local x = game.player.xp
	if me == nil or x == nil or x.total == nil then
		return
	end
	if RL.who ~= me then
		if RL.who ~= nil then
			RL.reset()
		end
		RL.who = me
		pcall(RL.load)
	end
	local act = RL.doing()
	if act ~= nil then
		RL.acts[act] = (RL.acts[act] or 0) + dt
	end
	local total = tonumber(x.total)
	local SE = require("session")
	-- (Where it was earned: the hunting spot, or a quest's name while one runs.)
	local place = SE.spot_named or act ~= nil and "Travel and errands" or nil
	if place ~= nil then
		local b = RL.places[place] or { xp = 0, secs = 0 }
		RL.places[place] = b
		b.secs = b.secs + dt
		if RL.xp0 ~= nil and total > RL.xp0 then
			b.xp = b.xp + (total - RL.xp0)
		end
	elseif RL.xp0 ~= nil and total > RL.xp0 then
		local b = RL.places["Everything else"] or { xp = 0, secs = 0 }
		RL.places["Everything else"] = b
		b.xp = b.xp + (total - RL.xp0)
	end
	if RL.xp0 ~= nil and total < RL.xp0 then
		-- (Enlightened: a run of its own.)
		RL.reset()
	end
	RL.xp0 = total
	-- What happened.
	local level = tonumber(game.player.level)
	if RL.level ~= nil and level ~= nil and level > RL.level then
		RL.event("level", "Level " .. level)
	end
	RL.level = level or RL.level
	if C.died_at ~= RL.died then
		RL.died = C.died_at
		if C.died_at ~= nil then
			RL.deaths = RL.deaths + 1
			RL.event("death", "Died")
		end
	end
	if C.job ~= RL.job then
		if C.job == "resupplying" then
			RL.event("supply", "Resupply")
		end
		RL.job = C.job
	end
	local kills, kept = SE.all.kills, SE.kept or 0
	RL.kills = RL.kills + (RL.seen_kills ~= nil and math.max(0, kills - RL.seen_kills) or 0)
	RL.took = RL.took + (RL.seen_kept ~= nil and math.max(0, kept - RL.seen_kept) or 0)
	RL.seen_kills, RL.seen_kept = kills, kept
	-- What the loot profile kept (Tank tells the last few of them).
	local t = C.tank
	for _, k in ipairs(t ~= nil and type(t.kept_last) == "table" and t.kept_last or {}) do
		if (tonumber(k.n) or 0) > (RL.kept_n or 0) or (RL.kept_n or 0) > (tonumber(t.kept) or 0) then
			RL.kept_n = tonumber(k.n)
			RL.kept[#RL.kept + 1] = { t = os.time(), name = tostring(k.name), why = tostring(k.why or "") }
			while #RL.kept > 12 do
				table.remove(RL.kept, 1)
			end
			RL.changed = true
		end
	end
	-- A figure a minute, at the XP graph's own minutes.
	local last = P.track[#P.track]
	if last ~= nil and last.t ~= RL.minute then
		local was, kills = RL.minute, SE.all.kills
		RL.minute = last.t
		local mana = game.player.mana
		local span = RL.track[#RL.track] ~= nil and last.t - was or 60
		local k = RL.kills0 ~= nil and kills >= RL.kills0 and span > 0 and span < 600 and (kills - RL.kills0) * 3600 / span or 0
		RL.kills0 = kills
		RL.track[#RL.track + 1] = { t = last.t, k = math.floor(k + 0.5), m = mana and (mana.max or 0) > 0 and math.floor((mana.current or 0) * 100 / mana.max + 0.5) or 0 }
		while #RL.track > RL.MOST do
			table.remove(RL.track, 1)
		end
		RL.changed = true
	end
	if now - (RL.saved or now - 1000) >= 120 and #RL.track > 0 then
		RL.save()
	end
end
C.on("session.logout", function()
	if RL.who ~= nil and #RL.track > 0 then
		RL.save()
	end
end)

-- ---------------------------------------------------------------- put together for the screens
-- The seconds of each, the most first, and all of them: { { name, secs } }, total.
function RL.time_rows()
	local out, all = {}, 0
	for _, a in ipairs(RL.ACTS) do
		local s = RL.acts[a[1]] or 0
		if s >= 1 then
			out[#out + 1] = { a[2], s, a[1] }
			all = all + s
		end
	end
	return out, all
end
-- Places by experience, the most first, `most` of them.
function RL.place_rows(most)
	local out = {}
	for name, b in pairs(RL.places) do
		if b.xp > 0 then
			out[#out + 1] = { name, b.xp, b.secs }
		end
	end
	table.sort(out, function(a, b) return a[2] == b[2] and a[1] < b[1] or a[2] > b[2] end)
	for i = #out, (most or 5) + 1, -1 do
		out[i] = nil
	end
	return out
end
-- What's earned in all, and since when.
function RL.earned()
	local sum = 0
	for _, b in pairs(RL.places) do
		sum = sum + b.xp
	end
	return sum
end
-- The last `n` minutes in `bars` bars: XP an hour in each.
function RL.bars(points, t0, t1, bars, key)
	local out = {}
	for i = 1, bars do
		out[i] = { sum = 0, n = 0, t = t0 + (i - 0.5) * (t1 - t0) / bars }
	end
	for _, p in ipairs(points) do
		if p.t >= t0 and p.t <= t1 then
			local i = math.min(bars, math.floor((p.t - t0) * bars / math.max(1, t1 - t0)) + 1)
			out[i].sum, out[i].n = out[i].sum + (p[key] or 0), out[i].n + 1
		end
	end
	for _, b in ipairs(out) do
		b.v = b.n > 0 and b.sum / b.n or 0
	end
	return out
end
-- What needs you, in short lines: { words, bad }; nothing: that all is fine.
function RL.needs()
	local out = {}
	local R = require("restock")
	local t = C.tank or {}
	local stopped = require("death").stopped_words()
	if stopped ~= "" then
		out[#out + 1] = { stopped, true }
	end
	if t.loot_off then
		out[#out + 1] = { "Your packs are full: looting is off", true }
	else
		local free = game.inventory.free_slots
		if free ~= nil and free <= 5 then
			out[#out + 1] = { free == 1 and "1 pack slot left" or free .. " pack slots left", free <= 2 }
		end
	end
	for _, n in ipairs(R.needed()) do
		out[#out + 1] = { n.name .. " running low", false }
	end
	if t.no_mana_way then
		out[#out + 1] = { "Out of mana, and nothing to recharge with", true }
	end
	if t.why_not ~= nil and t.mode == "hunting" then
		out[#out + 1] = { "Not fighting: " .. tostring(t.why_not), false }
	end
	local UP = require("update")
	if UP.behind() then
		out[#out + 1] = { "An update is ready", false }
	end
	return out
end

RL.reset()
return RL
