-- What every part of BigBrother shares: chat, settings, and taking turns with Tank.

local C = {}

C.VERSION = "3.27.2"
-- The Tank that comes with this Big Brother.
C.TANK_VERSION = "0.5.2"
C.TANK = "com.cyberchrist.tank"

-- What Big Brother said (and would have said, out of Debug mode), and what went wrong: for Collect Logs.
C.lines, C.errors = {}, {}
local function keep(list, line, most)
	list[#list + 1] = os.date("%H:%M:%S ") .. line
	if #list > most then
		table.remove(list, 1)
	end
end
function C.keep_line(line)
	keep(C.lines, line, 400)
	-- (The long log, when it's on: longlog.lua.)
	if C.on_line ~= nil then
		C.on_line(line)
	end
end
function C.error(where, err)
	keep(C.errors, tostring(where) .. ": " .. tostring(err), 100)
end

function C.say(fmt, ...)
	local text = select("#", ...) > 0 and string.format(fmt, ...) or fmt
	chat.print("[Big Brother] " .. text, "system")
	C.last = text
	C.keep_line(text)
end

-- A short pop-up line at the top of the screen (Pyreal's toasts), as well as in chat; off with the Pop-up
-- messages setting, and where the host has none.
function C.toast(fmt, ...)
	local text = select("#", ...) > 0 and string.format(fmt, ...) or fmt
	C.say(text)
	if C.S ~= nil and C.S.toasts == false then
		return
	end
	pcall(function() ui.toast(text, 6) end)
end

-- What is going on (each step of a trip, a walk, a buff): said only in Debug mode, kept always.
function C.info(fmt, ...)
	if C.S.debug then
		C.say(fmt, ...)
	else
		local ok, text = pcall(string.format, fmt, ...)
		C.keep_line("(quiet) " .. (ok and text or tostring(fmt)))
	end
end

-- Settings, kept with each character ---------------------------------------------------------------

C.ITEMS = {
	{ "taper", "Prismatic Taper", true, 300, 1000 }, { "platinum", "Platinum Scarab", true, 25, 100 },
	{ "mana", "Mana Scarab", false, 25, 100 }, { "pyreal", "Pyreal Scarab", false, 25, 100 },
	{ "gold", "Gold Scarab", false, 25, 100 }, { "silver", "Silver Scarab", false, 25, 100 },
	{ "copper", "Copper Scarab", false, 25, 100 }, { "iron", "Iron Scarab", false, 25, 100 },
	{ "lead", "Lead Scarab", false, 25, 100 }, { "diamond", "Diamond Scarab", false, 10, 50 },
	{ "charge", "Massive Mana Charge", false, 5, 10 },
}
C.DEFAULT_VENDOR = "Master Raiden Stormcaller"
-- What an added item's From says when it is bought from the default vendor.
C.DEFAULT_FROM = "Default vendor"

-- Every item kept stocked: those built in, then those the player added. Each { key, name, extra }.
function C.all_items()
	local out = {}
	for _, i in ipairs(C.ITEMS) do
		out[#out + 1] = { key = i[1], name = i[2] }
	end
	for _, x in ipairs(C.S.extra_items or {}) do
		if C.S.items[x.key] ~= nil then
			out[#out + 1] = { key = x.key, name = x.name, extra = true }
		end
	end
	return out
end

C.RETURNS = { "lifestone", "journey", "portal recall", "lifestone recall", "town network", "stay" }
-- After a death: one choice. The first three Tank does itself (it heals, rebuffs and carries on, or stops); the rest
-- Big Brother does, and hunting stops. ("get my body" with nothing left behind, as with Clutch of the Miser, skips the
-- body.)
C.DEATH_KEEP, C.DEATH_BODY_KEEP, C.DEATH_STOP, C.DEATH_BODY_OUT = "keep hunting", "get my body, then keep hunting",
	"stop hunting, stay where I come back", "get my body, then log out"
C.DEATHS = { C.DEATH_KEEP, C.DEATH_BODY_KEEP, C.DEATH_STOP, "Lifestone Recall spell", "/ls to your lifestone", "marketplace",
	"/hom to your mansion", C.DEATH_BODY_OUT, "logout" }
-- Which of them Tank carries on hunting after.
function C.death_keeps_hunting(how)
	return how == C.DEATH_KEEP or how == C.DEATH_BODY_KEEP
end

-- Settings and records with no default, kept between logins as they are.
C.KEPT = { "update_every", "enl_seer", "enl_after", "enl_history", "enl_seen", "enl_resume_due", "so_join", "so_society", "so_after_enl",
	"so_log", "so_window", "so_promoted_try", "so_done", "pyauto_mode", "mansion", "qs_at", "made_mark", "qs_left", "mule_decide", "mule_full", "aug_told", "tink",
	-- (29 Dec: your augmentation counts were forgotten at each login; and the Chat and Spend XP settings.)
	"cq_augs", "pr_save", "cf_tasks", "cf_lum", "cf_heal0", "cf_pk", "cf_words", "cf_rules", "xp_weights", "xp_keep", "chat_log",
	"pet_mastery",
	-- (24 Dec: these had no default, so every login dropped them: your loops and where each got to, where the
	-- Marketplace's hand-in NPCs stand, the quest timers the game told of, your saved spots and gear sets, Callouts,
	-- the hunting engine you chose, Lil Brother's place, and the rest.)
	"uber_portals", "uber_story", "rp_now", "rp_want", "rp_skills", "rp_price", "loops", "spot_hunts", "npc_at", "quest_wait", "quest_flag", "lil_pos", "lil_drawn", "engine", "my_spots", "gear_sets", "marks",
	"callouts", "daily_fight", "daily_xp", "enl_cost", "enl_kit", "rb_set", "tank_cache", "win_pos", "vulned_first", "debuffs_only", "lil_w", "lil_wc", "task_handin", "qs_corpse_wait", "bank_5min", "bb_color", "home_layout", "telemetry", "ess_unnumbered", "build",
	-- (27 Dec: Edric's task taken by hand, the monsters' names learned, and the essence limit put right once.)
	"kill_first", "task_names", "ess_capped",
	"crier_for", "crier_keep_for", "fights_as" }

local function defaults()
	local s = {
		restock_auto = true, vendor = "Master Raiden Stormcaller", return_by = "lifestone", walk_back = true, big_brain = false,
		vendor_bank = true, withdraw_limit = 250000,
		bank_auto = true, bank_seconds = 300, bank_stack = true, bb_watchdog = true, hot_out = true,
		stalk_on = false, stalk_word = "where", stalk_who = "fellowship only", stalk_names = "", stalk_way = true, report_on = false, help_on = false, help_any = true, help_leave = false, help_names = "",
		fellow_auto = false, fellow_keyword = "",
		buff_answer = false, buff_keyword = "buff", buff_access = "fellowship", buff_profile = "full", buffs = {},
		enl_auto = false, enl_resume = 0, qs_loot = false, never_need = 1, long_log = false, hold_on = true, xp_span = "Last hour", bb_heal = true, bb_range = false, quest_tries = 0, quest_ways = {}, dash = {}, dashes = {}, qs_crowd = 8, qs_most = 15, qs_fight_all = false, qs_hurt = 60, crier_on = false, crier_keep = "", ess_drop_used = true, ess_drop_extra = false, live_on = true, qs_fight_pri = 5, qs_loot_pri = 9, death = "stop hunting, stay where I come back", restock_ask = true, toasts = true, sift_auto = false, fall_share = 0, keep_combat = true, anchor_on = true, anchor_leash = 30, pet_element = "auto", map_click = true, lil_compact = false, hotkeys = {}, tank_set_up = false, show_welcome = true, auto_waypoint = false, learn_portals = true, lazy_words = "", lazy_leash = 60, corpse_recovery = false, corpse_buff = true, death_report = "", body_done = "", body_deaths = 0, buff_set = "Default", buff_sets = {}, buff_trust = true, buff_wheels = true, buff_tries = 3, quiet = false, debug = false, bb_mode = false, bb_stick = true, bb_move = true, bb_escape = false, bb_escape_pct = 35, bb_escape_times = 2, bb_escape_how = "/ls", fellow_delay = 10,
		-- Slide casting (slide.lua): PvE only, off until turned on.
		slide_on = false, slide_dir = "Alternating", slide_ms = 600, slide_delay = 250, slide_every = 1, slide_pause = 0,
		slide_turn = false, slide_defend = true, slide_debug = false, enl_hold = false,
		support = { health = true, stamina = true, mana = true }, member_marks = {}, follow_distance = 3, places = {}, items = {}, extra_items = {}, vendors = {}, item_count = 0,
	}
	for _, i in ipairs(C.ITEMS) do
		s.items[i[1]] = { on = i[3], low = i[4], target = i[5] }
	end
	return s
end

C.S = defaults()

-- Settings as they come, but for what the player typed in that is not a choice: places and marks.
function C.reset_settings()
	local s = defaults()
	s.buff_set, s.buff_sets = C.S.buff_set, C.S.buff_sets
	s.places, s.buffs, s.buff_profile = C.S.places, C.S.buffs, C.S.buff_profile
	-- What the player added, and whom they buy from.
	s.extra_items, s.vendors, s.vendor = C.S.extra_items, C.S.vendors, C.S.vendor
	for _, x in ipairs(s.extra_items) do
		s.items[x.key] = C.S.items[x.key]
	end
	s.tank_set_up = true
	-- The enlightenment record is kept, not a setting.
	s.enl_history, s.enl_seen, s.so_society, s.so_log, s.qs_at, s.made_mark = C.S.enl_history, C.S.enl_seen, C.S.so_society, C.S.so_log, C.S.qs_at, C.S.made_mark
	C.S = s
	C.save()
end
C.loaded = false

function C.save()
	if C.loaded then
		store.character.bigbrother = C.S
	end
end

-- Loads the character's settings; false while there is no character.
function C.load()
	local ok, saved = pcall(function()
		return store.character.bigbrother
	end)
	if not ok then
		return false
	end
	local s = defaults()
	s.body = type(saved) == "table" and type(saved.body) == "table" and saved.body or nil
	s.lifestone = type(saved) == "table" and type(saved.lifestone) == "table" and saved.lifestone or nil
	s.ls_tie = type(saved) == "table" and type(saved.ls_tie) == "table" and saved.ls_tie or nil
	s.respawn = type(saved) == "table" and type(saved.respawn) == "table" and saved.respawn or nil
	s.bb_fallback = type(saved) == "table" and type(saved.bb_fallback) == "table" and saved.bb_fallback or nil
	s.bb_mode_saved = type(saved) == "table" and type(saved.bb_mode_saved) == "table" and saved.bb_mode_saved or nil
	-- Kept as they were, with no default to stand for them (nil means "not chosen yet"). Before, these were
	-- dropped at every login: your Seer, society, the enlightenment record, the mule choices, a script's place.
	if type(saved) == "table" then
		for _, k in ipairs(C.KEPT) do
			if saved[k] ~= nil then
				s[k] = saved[k]
			end
		end
	end
	if type(saved) == "table" then
		for k, v in pairs(saved) do
			if k == "items" then
				for name, row in pairs(v) do
					-- Added items' keys begin with x.
					if s.items[name] ~= nil or type(row) == "table" and string.match(name, "^x%a+$") then
						s.items[name] = row
					end
				end
			elseif s[k] ~= nil and type(s[k]) == type(v) then
				s[k] = v
			end
		end
	end
	-- The old two settings (corpse recovery, then a choice with "off") become the one choice. "off" left it to
	-- Tank's own Stop hunting when you die, which is read from Tank later (death_from_tank).
	-- Always ready before going back out after a death: the switch for it is gone (off, it only got you killed again).
	s.corpse_buff = true
	if s.corpse_recovery == true then
		s.death, s.corpse_recovery = C.DEATH_BODY_OUT, false
	end
	if s.death == "off" then
		s.death, s.death_from_tank = C.DEATH_STOP, true
	end
	-- A death choice that is no longer offered goes back to the default.
	local known = false
	for _, d in ipairs(C.DEATHS) do
		known = known or d == s.death
	end
	if not known then
		s.death = defaults().death
	end
	C.S, C.loaded = s, true
	C.save()
	return true
end

-- The world ----------------------------------------------------------------------------------------

-- Whoever goes by `name`, the nearest: by the whole name, else someone (an NPC or a vendor, never a player or a monster)
-- whose name begins with it, or has it in it as whole words: "Helsing" is "Helsing, the Ghost Hunter". Pyreal's `name` is
-- the whole name and nothing less. (29 Dec 05:46: stood beside him, and "Helsing isn't in sight".) `ok(o)`: which will do.
function C.person(name, within, ok)
	name = tostring(name or "")
	if name == "" then
		return nil
	end
	local function look(q)
		q.sort, q.within, q.limit = "distance", within, 10
		local good, list = pcall(function() return game.world:find(q) end)
		return good and type(list) == "table" and list or {}
	end
	if ok == nil then
		local good, o = pcall(function() return game.world:first({ name = name, sort = "distance", within = within }) end)
		if good and o ~= nil then
			return o
		end
	else
		for _, o in ipairs(look({ name = name })) do
			if ok(o) then
				return o
			end
		end
	end
	local part, inside = string.lower(name), nil
	for _, o in ipairs(look({ name_contains = name })) do
		local n = string.lower(tostring(o.name or ""))
		local x, y = string.find(n, part, 1, true)
		if x ~= nil and (o.class == "Npc" or o.class == "Vendor") and not string.find(string.sub(n, y + 1, y + 1), "%w")
			and (x == 1 or not string.find(string.sub(n, x - 1, x - 1), "%w")) and (ok == nil or ok(o)) then
			if x == 1 then
				return o
			end
			inside = inside or o
		end
	end
	return inside
end
function C.wait_for(fn, seconds)
	local stop = os.clock() + seconds
	C.gone()
	while not fn() do
		C.gone()
		if os.clock() >= stop then
			return false
		end
		task.sleep(100)
	end
	return true
end

function C.in_world()
	local ok, info = pcall(session.info)
	return ok and type(info) == "table" and info.phase == "in_world" and info.portal_space ~= true
end

function C.alive()
	local h = game.player.health
	return h ~= nil and (h.current or 0) > 0
end

-- Vitals first (24 Dec, the hunting bug hunt: "BB pause a few seconds before casting stam to health and quite nearly
-- die"). Pyreal's Auto-Heal casts only when the character isn't busy, and each "too busy" from the server makes its
-- next try wait longer (half a second, then 1, 2, 4, up to 8). Big Brother's own actions while hunting (a debuff cast,
-- an essence used, a stance switched, a deposit typed) made the character busy at the moments a heal was due. Each
-- of them asks this first, and holds while it answers why: the engine healing or wanting to; health, stamina or
-- (for a cast) mana within C.VITALS_MARGIN of the engine's own heal lines (Recharge, Hunting tab); or health falling
-- fast (C.FALL_SHARE in C.FALL_SECONDS: a big hit, more coming).
C.VITALS_MARGIN, C.FALL_SHARE, C.FALL_SECONDS = 5, 0.12, 3
local vit_samples = {}
local function vshare(v)
	local x = game.player[v]
	return x and x.max and x.max > 0 and (x.current or 0) / x.max or 1
end
function C.note_vitals()
	local now = os.clock()
	vit_samples[#vit_samples + 1] = { at = now, h = vshare("health") }
	while #vit_samples > 1 and now - vit_samples[1].at > C.FALL_SECONDS do
		table.remove(vit_samples, 1)
	end
end
function C.vitals_hold(for_cast)
	if not C.alive() then
		return "dead"
	end
	local okT, T = pcall(require, "tank")
	local tv = okT and type(T.values) == "table" and T.values or {}
	local function line(name, default)
		return (tonumber(tv[name]) or default) + C.VITALS_MARGIN
	end
	local h, st, m = vshare("health") * 100, vshare("stamina") * 100, vshare("mana") * 100
	if h < line("Recharge-Norm-HitP", 60) then
		return string.format("health %d%%: heals first", math.floor(h + 0.5))
	end
	if st < line("Recharge-Norm-Stam", 30) then
		return string.format("stamina %d%%: heals first", math.floor(st + 0.5))
	end
	if for_cast and m < line("Recharge-Norm-Mana", 40) then
		return string.format("mana %d%%: heals first", math.floor(m + 0.5))
	end
	local top = nil
	for _, sm in ipairs(vit_samples) do
		top = math.max(top or 0, sm.h)
	end
	if top ~= nil and top - h / 100 >= C.FALL_SHARE then
		return "health falling fast: heals first"
	end
	local okR, R = pcall(require, "rynth")
	if okR and R.on() then
		local ok, sv = pcall(function() return automation.state("vitals") end)
		local s = ok and type(sv) == "table" and tostring(sv.state or "") or ""
		if s == "Running" or s == "Wanting" or s == "WaitingForServer" then
			return "RynthAI is healing"
		end
	elseif C.tank ~= nil and tostring(C.tank.state or "") == "Healing" then
		return "Tank is healing"
	end
	return nil
end

function C.monsters_near(metres)
	return game.world:first({ monster = true, within = metres or 20 }) ~= nil
end

-- Arrivals through portal space, counted: a recall has landed when this has risen.
local arrivals = 0
C.arrived_at = -100
on("session.portal_exit", function()
	arrivals = arrivals + 1
	C.landed_at = os.clock()
	C.arrived_at = os.clock()
end)

-- Whether the character is in portal space now.
function C.in_portal_space()
	local good, info = pcall(session.info)
	return good and type(info) == "table" and info.portal_space == true
end
-- A teleport under way (begun since there were `before` arrivals, or in portal space now): waited out until the
-- character has landed and the land there has loaded. A journey's promise ends as its portal is used, not when you
-- land: looked at from portal space, where you stand was still the portal room, and the trip set off again (/mp
-- from inside the Augmentation Realm, 23 Dec 06:55). Answers whether there was one.
function C.landing(before, grace)
	if grace ~= nil and not C.teleporting(before) then
		C.wait_for(function() return C.teleporting(before) or C.cancelled end, grace)
	end
	if not C.teleporting(before) then
		return false
	end
	C.wait_for(function() return (arrivals > before and not C.in_portal_space()) or C.cancelled end, 60)
	if not C.cancelled then
		task.sleep(2500)
	end
	return true
end

-- How many arrivals there have been; and whether the character is in portal space, or has come through
-- it since there were `before`.
function C.arrivals()
	return arrivals
end
function C.teleporting(before)
	local good, info = pcall(session.info)
	return arrivals > before or good and type(info) == "table" and info.portal_space == true
end

-- Does `fn` (a recall) and waits to land. Answers true, or false and why.
-- When the game last said "You have been teleported too recently" (heard in travel.lua).
C.too_recent_at = -100
-- When the game last said "You're too busy!" (or "You can only move or use one item at a time"), and when it last
-- said you're recalling ("Alaric is recalling to the lifestone"): heard in travel.lua.
C.busy_at, C.recalling_at, C.landed_at = -100, -100, -100
-- Whether a recall has begun since `t` (the game's "<you> is recalling to", portal space) or landed.
local function begun_since(t, before)
	if arrivals > before or C.recalling_at >= t - 0.2 then
		return true
	end
	local good, info = pcall(session.info)
	return good and type(info) == "table" and info.portal_space == true
end
local function recall(fn, seconds, again)
	local before = arrivals
	-- One already under way (asked a moment ago, by this trip or another of Big Brother's): landed first, not asked
	-- again. (25 Dec: /mp, then /ls over it while it was recalling, then /mp again.)
	if os.clock() - C.recalling_at < 15 and C.recalling_at > C.landed_at then
		C.wait_for(function() return arrivals > before or C.cancelled end, 30)
		if arrivals > before then
			task.sleep(3000)
			return true
		end
	end
	local asked = os.clock()
	local ok, why = fn()
	if ok == false then
		return false, why
	end
	-- Refused as busy (a heal still being cast when /ls was typed): asked again a second later, a few times. In a
	-- log the refusal went unheard, and a recall that never began was waited for with Tank paused. (BigBrother.)
	-- A "You're too busy!" can be another thing's (a deposit, a quest list asked for): before asking again, a few
	-- seconds to see the recall begin anyway; begun, it's never asked again. (25 Dec: the first /mp went through,
	-- a "too busy" heard alongside was taken for its refusal, and /mp, /ls and /mp again followed it.)
	for try = 1, 6 do
		C.wait_for(function()
			return C.busy_at >= asked - 0.2 or begun_since(asked, before) or C.cancelled
		end, 1.5)
		if C.cancelled or begun_since(asked, before) then
			break
		end
		if C.busy_at >= asked - 0.2 and C.wait_for(function() return begun_since(asked, before) or C.cancelled end, 3.5) then
			break
		end
		if C.busy_at < asked - 0.2 then
			break
		end
		if try == 6 then
			return false, "the game kept saying you're too busy"
		end
		task.sleep(1000)
		asked = os.clock()
		ok, why = fn()
		if ok == false then
			return false, why
		end
	end
	-- Teleported too recently: the game wants a short wait, then the recall goes through.
	if C.wait_for(function() return C.too_recent_at >= asked - 0.5 or arrivals > before or C.cancelled end, 2)
		and C.too_recent_at >= asked - 0.5 and not C.cancelled then
		if (again or 0) >= 3 then
			return false, "the game says you teleported too recently"
		end
		C.info("Travel: teleported too recently; trying the recall again in a few seconds.")
		task.sleep(6000)
		if C.cancelled then
			return false, "cancelled"
		end
		return recall(fn, seconds, (again or 0) + 1)
	end
	-- Begun within so long (in portal space, or already through it), or it did not take.
	local function landed()
		return arrivals > before or C.cancelled
	end
	local function portal()
		if C.recalling_at >= asked - 0.2 then
			return true
		end
		local good, info = pcall(session.info)
		return good and type(info) == "table" and info.portal_space == true
	end
	local begun = C.wait_for(function() return landed() or portal() end, seconds or 25)
	if not begun or not C.wait_for(landed, 60) or C.cancelled then
		pcall(function() require("telemetry").event("recall", { ok = false, why = C.cancelled and "cancelled" or "did not go through" }) end)
		return false, C.cancelled and "cancelled" or "the recall did not go through"
	end
	pcall(function() require("telemetry").event("recall", { ok = true, secs = math.floor(os.clock() - asked) }) end)
	task.sleep(3000)
	return true
end
function C.recall(fn, seconds)
	-- (A portal stood by is not what takes the character: see portals.lua.)
	C.recalling = true
	local good, ok, why = pcall(recall, fn, seconds)
	C.recalling = false
	if not good then
		error(ok, 0)
	end
	return ok, why
end

-- A command typed; answers true, or false and why.
-- The guard against Pyreal's time budget (4 ms an entry: one event, or one resume of a task). A plugin
-- can't time itself (os.clock() is the frame's time, the same all through an entry), so work is counted:
-- long work calls this with what a step costs (1 = a small step, ~10 microseconds), and once an entry has
-- had LIMIT it waits for the next frame, a new entry. Where it may not wait (not in a task) it goes on.
local LIMIT = 100
C.work, C.work_frame = 0, -1
-- Gentle Mode, for slower PCs: smaller steps, more of the budget left over, and a longer pause between the
-- steps of starting up. On unless turned off for this PC (store.global); turned on again by a time budget error.
function C.gentle_saved()
	local ok, g = pcall(function() return store.global.bigbrother_gentle end)
	return not (ok and g == false)
end
C.gentle_now = C.gentle_saved()
function C.set_gentle(on)
	C.gentle_now = on == true
	pcall(function() store.global.bigbrother_gentle = C.gentle_now end)
end
-- Whether the entry under way has little of its time budget left (Pyreal 0.5.0-preview.2 and later say,
-- with task.budget_left; older ones don't, and the count below decides alone).
local function nearly_out()
	if task.budget_left == nil then
		return false
	end
	local ok, left = pcall(task.budget_left)
	return ok and type(left) == "number" and left < (C.gentle_now and 2.5 or 1.5)
end
C.nearly_out = nearly_out
-- Timing: how much of an entry's budget each step uses (from task.budget_left, read at the step's start, after
-- each pause, and at its end), kept for Collect Logs: C.timing[step] = { max, n, near, over }.
C.timing = {}
local function budget_left()
	if task.budget_left == nil then
		return nil
	end
	local ok, left = pcall(task.budget_left)
	return ok and type(left) == "number" and left or nil
end
C.timing_name, C.piece_start = nil, nil
local function piece_done()
	local name, start = C.timing_name, C.piece_start
	if name == nil or start == nil then
		return
	end
	local now = budget_left()
	if now == nil then
		return
	end
	local used = start - now
	if used < 0 then
		-- The step waited (a call to Tank, a pause) and this is another entry: not known.
		return
	end
	local t = C.timing[name]
	if t == nil then
		t = { max = 0, n = 0, near = 0, over = 0 }
		C.timing[name] = t
	end
	t.n = t.n + 1
	if used > t.max then
		t.max = used
	end
	if used > 3 then
		t.near = t.near + 1
	end
end
-- A step begins (its name), and ends.
function C.time_begin(name)
	C.timing_name, C.piece_start = name, budget_left()
end
function C.time_end()
	piece_done()
	C.timing_name, C.piece_start = nil, nil
end
function C.breathe(cost)
	local now = os.clock()
	if now ~= C.work_frame then
		C.work_frame, C.work = now, 0
	end
	C.work = C.work + (cost or 1)
	if C.work >= (C.gentle_now and LIMIT * 0.4 or LIMIT) or nearly_out() then
		local can = coroutine.isyieldable == nil or coroutine.isyieldable()
		if can then
			piece_done()
			local name = C.timing_name
			-- (Pyreal 0.5.7's task.checkpoint: yields only once the entry has used a quarter of its budget, and goes
			-- on as soon as the host has time, often in the same frame; a sleep waits for the next frame.)
			local paused = false
			if task.checkpoint ~= nil then
				paused = pcall(task.checkpoint)
			else
				paused = pcall(task.sleep, 0)
			end
			if paused then
				C.work, C.work_frame = 0, os.clock()
			end
			-- A new entry: this step's next piece is timed from here.
			C.timing_name, C.piece_start = name, budget_left()
		end
	end
end
-- table.sort can't pause, and a long list (hundreds of quests on a high-level character) sorted in one go ran past
-- the budget. C.sort sorts the same way (a stable merge sort) and pauses between pieces where it may.
function C.sort(list, less)
	local n = #list
	if n < 64 then
		table.sort(list, less)
		return list
	end
	-- Runs of 32 sorted in place, then merged in passes, a pause allowed between merges.
	local RUN = 32
	for lo = 1, n, RUN do
		local hi = math.min(lo + RUN - 1, n)
		for i = lo + 1, hi do
			local v, j = list[i], i - 1
			while j >= lo and less(v, list[j]) do
				list[j + 1] = list[j]
				j = j - 1
			end
			list[j + 1] = v
		end
		C.breathe(RUN)
	end
	local src, dst = list, {}
	local width = RUN
	while width < n do
		for lo = 1, n, 2 * width do
			local mid, hi = math.min(lo + width, n + 1), math.min(lo + 2 * width, n + 1)
			local i, j, k = lo, mid, lo
			while i < mid and j < hi do
				if less(src[j], src[i]) then
					dst[k], j = src[j], j + 1
				else
					dst[k], i = src[i], i + 1
				end
				k = k + 1
			end
			while i < mid do dst[k], i, k = src[i], i + 1, k + 1 end
			while j < hi do dst[k], j, k = src[j], j + 1, k + 1 end
			C.breathe(math.floor((hi - lo) / 2))
		end
		src, dst = dst, src
		width = width * 2
	end
	if src ~= list then
		for i = 1, n do list[i] = src[i] end
	end
	return list
end

C.RELOAD = "/plugin reload com.cyberchrist.bigbrother"
-- A frame's wait between big steps, each step then in an entry of its own; and which step is running, so
-- a time budget error can say where it happened.
C.step = nil
function C.rest(name)
	C.step = name
	if coroutine.isyieldable == nil or coroutine.isyieldable() then
		piece_done()
		local timed = C.timing_name
		pcall(task.sleep, C.gentle_now and 50 or 0)
		C.timing_name, C.piece_start = timed, budget_left()
		C.work, C.work_frame = 0, os.clock()
	end
end
-- Pyreal's time budget error, kept with where it happened (and said once a session).
C.budget_said = false
function C.over_budget(where, err)
	if not string.find(tostring(err), "time budget", 1, true) then
		return false
	end
	local at = tostring(where) .. (C.step ~= nil and (" / " .. C.step) or "")
	C.error("Time budget", at)
	local tm = C.timing[tostring(where)] or { max = 0, n = 0, near = 0, over = 0 }
	tm.over = (tm.over or 0) + 1
	C.timing[tostring(where)] = tm
	if not C.gentle_now then
		-- This PC needs smaller steps: from now on, and next time too.
		C.set_gentle(true)
		pcall(function()
			C.toast("Big Brother ran past Pyreal's time budget (%s), so it switched to Gentle Mode for this PC: smaller steps from now on. Settings > Extra Settings turns it off.", at)
		end)
		C.budget_said = true
		return true
	end
	if C.S ~= nil and C.S.debug then
		C.say("Ran past Pyreal's time budget in: %s.", at)
	elseif not C.budget_said then
		C.budget_said = true
		C.say("Big Brother ran a little long once (%s). Nothing is lost; if it keeps happening, tell CyberChrist which part it names.", at)
	end
	return true
end

-- Guarded handlers and tasks. Pyreal suspends a plugin after 10 errors in a minute, so an error in one of
-- Big Brother's handlers or tasks is caught here: kept for Collect Logs, said once per place in Debug mode,
-- and the rest of Big Brother carries on.
local said_where = {}
function C.failed(where, err)
	if C.over_budget(where, err) then
		return
	end
	C.error(where, err)
	if not said_where[where] then
		said_where[where] = true
		if C.S ~= nil and C.S.debug then
			C.say("%s: %s", tostring(where), tostring(err))
		end
	end
end
function C.guard(where, fn)
	return function(...)
		local was, was_start = C.timing_name, C.piece_start
		C.time_begin(where)
		local ok, err = pcall(fn, ...)
		C.time_end()
		C.timing_name, C.piece_start = was, was_start
		if not ok then
			C.failed(where, err)
		end
	end
end
-- An event handler, guarded (each its own entry, so its own time budget).
function C.on(event, fn, where)
	if where == nil then
		local ok, src = pcall(function()
			return debug.info and debug.info(fn, "s") or debug.getinfo(fn, "S").short_src
		end)
		where = event .. (ok and src and (" in " .. tostring(string.match(tostring(src), "([%w_]+)%.lua") or src)) or "")
	end
	local g = C.guard(where, fn)
	-- A window event: kept, so the windows Big Brother draws itself (bbui.lua) reach the same handlers; and Pyreal's
	-- own of the plugin bar's stand-in main window left to bbui.lua.
	if string.sub(event, 1, 3) == "ui." and string.sub(event, 1, 13) ~= "ui.immediate." then
		C.UIH[event] = C.UIH[event] or {}
		table.insert(C.UIH[event], g)
		on(event, function(e)
			if C.drawn_ui ~= nil and C.drawn_ui.filter(event, e) then
				return
			end
			return g(e)
		end)
		return
	end
	on(event, g)
end
C.UIH = {}
-- A task, guarded.
-- `fn` once things have been quiet for `ms`: called again and again (a line of a long list each), it keeps one
-- timer, not one a call. (Pyreal allows a plugin 256 timers at once; a /myquests list of hundreds of lines,
-- each starting its own, ran out of them.)
local soon_due, soon_fn, soon_on = {}, {}, {}
function C.soon(key, ms, fn)
	soon_due[key], soon_fn[key] = os.clock() + ms / 1000, fn
	if soon_on[key] then
		return
	end
	soon_on[key] = true
	local function check()
		local left = (soon_due[key] or 0) - os.clock()
		if left > 0 then
			task.after(math.max(50, math.floor(left * 1000)), check)
			return
		end
		soon_on[key] = nil
		local f = soon_fn[key]
		soon_fn[key] = nil
		if f ~= nil then
			local ok, err = pcall(f)
			if not ok then
				C.info("%s: %s", tostring(key), tostring(err))
			end
		end
	end
	task.after(ms, check)
end

function C.spawn(where, fn, ...)
	return task.spawn(C.guard(where, fn), ...)
end

-- Pyreal lets a plugin send one chat line a second (three at once). Big Brother's own lines wait their turn: a
-- second apart (25 Dec: /mp, /ls and /mp again in one second, from a recall refused and tried another way, were
-- each refused "a plugin may send one chat line a second").
C.typed_at = -100
function C.type(line)
	C.gone()
	local wait = 1.05 - (os.clock() - C.typed_at)
	if wait > 0 then
		pcall(task.sleep, math.ceil(wait * 1000))
	end
	local ok, why = pcall(chat.command, line)
	if not ok and string.find(tostring(why), "one chat line a second", 1, true) then
		pcall(task.sleep, 1200)
		ok, why = pcall(chat.command, line)
	end
	C.typed_at = os.clock()
	if not ok then
		return false, tostring(why)
	end
	return true
end

-- Taking turns with Tank ---------------------------------------------------------------------------

-- Tank as last asked: { here, running, paused, state, can_pause }.
C.tank = { here = false, running = false, paused = false, mode = "stopped", state = "", can_pause = false }

-- Whether Tank is out hunting now.
-- An appraisal's ints with the item's slots added: where it can go (ValidLocations, 9) and where it is worn
-- (10). An appraisal never carries them; Pyreal answers them from the item's public description, as
-- obj:int(0x0D00000E), and obj.slot.
function C.slots(o, ints)
	ints = ints or {}
	if ints[9] == nil then
		local ok, v = pcall(function() return o:int(0x0D00000E) end)
		if ok and tonumber(v) ~= nil and tonumber(v) ~= 0 then
			ints[9] = tonumber(v)
		end
	end
	if ints[10] == nil then
		local ok, v = pcall(function() return o.slot end)
		if ok and tonumber(v) ~= nil then
			ints[10] = tonumber(v)
		end
	end
	return ints
end

function C.hunting()
	return C.tank.mode == "hunting" and not C.tank.paused
end

-- A call to the hunting engine: Tank's service, or RynthAI answering it when RynthAI is the engine (rynth.lua).
-- Answers ok and the value, as pawait does.
function C.tank_call(service, args)
	local okR, R = pcall(require, "rynth")
	if okR and R.on() then
		local ok, v = R.call(service, args)
		if ok ~= nil then
			return ok, v
		end
	end
	return pawait(services.call(C.TANK, service, args))
end
function C.ask_tank()
	local ok, st = C.tank_call("bb_state")
	if ok and type(st) == "table" then
		st.here, st.can_pause = true, true
		-- A Tank from before BigBrother's controls says no mode.
		st.controls = st.mode ~= nil
		st.mode = st.mode or (st.running and "hunting" or "stopped")
		C.tank = st
		if C.on_tank ~= nil then
			pcall(C.on_tank, st)
		end
		return st
	end
	local ok2, running = C.tank_call("running")
	C.tank = { here = ok2, running = ok2 and running == true, paused = false, mode = ok2 and running == true and "hunting" or "stopped",
		state = "", can_pause = false }
	return C.tank
end

-- Whether an item of yours is a pack or a focus: never moved, given to anyone or put with a mule. Told by your own packs
-- (a focus is one that holds nothing) and by its name: its class says "Foci" only for a spell component.
-- (29 Dec 03:08: the Foci of Verdancy tried into a side pack, over and over.)
function C.is_pack(it)
	if it == nil then
		return false
	end
	local class = tostring(it.class or "")
	if class == "Container" or class == "Foci" or string.find(string.lower(tostring(it.name or "")), "^foci of ") ~= nil then
		return true
	end
	local ok, list = pcall(function() return game.inventory.packs() end)
	for _, p in ipairs(ok and type(list) == "table" and list or {}) do
		if p.id == it.id then
			return true
		end
	end
	return false
end

-- The job in hand (one at a time), and whether it has been told to stop.
C.job = nil
C.cancelled = false

-- `why` "death" when a death ends the job: Tank, if the job paused it, is handed back at once (its own after-death
-- step heals, rebuffs and goes back; your After you die choice still applies once you're back). Before, a death in
-- the middle of getting out of a fight left hunting paused until Start Hunting was pressed. (BigBrother.)
-- Cancel All and Stop Loop: everything that runs for a while (loops, the John Loop, quest scripts, Lazy Mode,
-- callouts, After enlightening, hand-ins) stops, not just the job of the moment. Each notes when it began and
-- checks C.halted(began) between steps: Cancel All once only stopped the step, and the loop went on to the next.
C.halt_at = -1
function C.halt(why)
	C.halt_at = os.clock()
	C.cancel(why or "cancelled")
end
function C.halted(since)
	return C.halt_at >= (since or 0)
end
function C.cancel(why)
	if C.job == nil then
		return false
	end
	C.cancel_why = why
	if not C.cancelled then
		C.cancelled_at = os.clock()
	end
	C.cancelled = true
	nav.stop()
	return true
end

-- A job that won't let go (waiting for something that never comes) is dropped: C.DROP_AFTER seconds after a cancel, or
-- at once when C.drop() asks. What it was doing is left where it waits; should that ever wake, it ends there (C.gone),
-- so it can't take the character from whatever runs by then.
-- (29 Dec 02:47, Tusker Abode: Cancel All said it had, Stop Loop and Pause too, and the job went on holding everything:
-- no loop could be stopped or started, nothing handed in, until Pyreal was closed.)
C.DROP_AFTER, C.cancelled_at, C.dropping = 8, -100, nil
local dropped = setmetatable({}, { __mode = "k" })
function C.drop(why)
	if C.job == nil then
		return false
	end
	C.dropping = why or "it was stuck"
	return true
end
-- Ends the task it's called in, when its job was dropped.
function C.gone()
	local co = coroutine.running()
	if co ~= nil and dropped[co] then
		error("dropped", 0)
	end
end
-- `fn` in a task of its own, waited for till it's done or dropped. Answers done, ok and what it answered.
local function carry(name, fn)
	C.dropping = nil
	if coroutine.isyieldable ~= nil and not coroutine.isyieldable() then
		return true, pcall(fn)
	end
	local done, ok, answer, co = false, false, nil, nil
	C.spawn("job", function()
		co = coroutine.running()
		ok, answer = pcall(fn)
		done = true
	end)
	while not done do
		task.sleep(50)
		if not done and (C.dropping ~= nil or (C.cancelled and os.clock() - C.cancelled_at >= C.DROP_AFTER)) then
			if co ~= nil then
				dropped[co] = true
			end
			pcall(nav.stop)
			C.say("%s was stuck fast; dropped.", name)
			C.dropping = nil
			return false
		end
	end
	return true, ok, answer
end

-- `fn` in a task of its own, waited for `secs` at most: true and what it answered (two values), or false and why. Given up,
-- it's dropped as a stuck job is.
function C.within(secs, fn)
	local done, ok, a, b, co = false, false, nil, nil, nil
	C.spawn("job", function()
		co = coroutine.running()
		ok, a, b = pcall(fn)
		done = true
	end)
	if not done then
		C.wait_for(function() return done end, secs)
	end
	if not done then
		if co ~= nil then
			dropped[co] = true
		end
		C.drop("it took too long")
		return false, "it took too long"
	elseif not ok then
		return false, tostring(a)
	end
	return true, a, b
end

-- Runs `fn` as the one job, with Tank paused for it. Tank carries on afterwards only if this paused
-- it, the job was not cancelled, and `fn` did not answer "stay". Call inside a task. Answers whether
-- it ran, and why not.
function C.run(name, fn)
	if C.job ~= nil then
		return false, "busy with " .. C.job
	end
	C.job, C.cancelled = name, false
	local tank = C.ask_tank()
	local paused = false
	if tank.running and not tank.paused then
		if not tank.can_pause then
			C.job = nil
			return false, "this copy of Tank can't be paused by Big Brother: install the Tank that came with it"
		end
		local ok, did = C.tank_call("bb_pause")
		paused = ok and did == true
		if not paused then
			C.job = nil
			return false, "Tank would not pause"
		end
		-- Tank's step in hand (a cast, an item) ends first: what it did meanwhile would break a recall.
		if tank.parked == nil then
			task.sleep(3000)
		else
			local stop = os.clock() + 6
			while os.clock() < stop and not C.ask_tank().parked do
				task.sleep(200)
			end
		end
	end
	local done, ok, answer = carry(name, fn)
	if not done then
		-- (Tank left as "hold" leaves it: whoever asked for the job takes it from here.)
		ok, answer = true, "hold"
	elseif not ok then
		C.say("%s stopped on an error: %s", name, tostring(answer))
	end
	local cancelled = C.cancelled
	local by_death = cancelled and C.cancel_why == "death"
	C.job, C.cancelled, C.cancel_why = nil, false, nil
	if paused then
		-- ("hold": left paused for a caller that hunts next itself (a quest step), so nothing's said.)
		if answer == "hold" and not by_death then
			-- (Nothing to say: whoever asked takes it from here.)
		elseif (ok and answer ~= "stay" and not cancelled) or by_death then
			local resumed = C.tank_call("bb_resume")
			if not resumed then
				C.say("Tank did not answer: press Start Hunting to carry on.")
			end
		else
			C.say("Hunting is left paused. Press Start Hunting when you want to carry on.")
		end
	end
	return true
end

-- Numbers in Big Brother's windows, as the Supplies tab has them: a box to type in, with a step down and a step up
-- either side ("-5 [ 120 ] +5"), and a label before. One so big that steps make no sense (an id) is a box alone.
-- Sliders stay sliders (a share, a distance): one is read at a glance. (2.23.3 put a second box beside every
-- control, which looked odd.) The box is id .. "_typed"; the steps id .. "_dn" and id .. "_up".
C.NUM, C.WINS = {}, {}
function C.num_text(v)
	v = tonumber(v)
	if v == nil then
		return ""
	end
	return v == math.floor(v) and string.format("%d", v) or string.format("%g", v)
end
-- (Pyreal's tables are read-only: ui itself can't be changed, so Big Brother's windows call these instead.)
function C.ui_window(spec)
	-- (Drawn by Big Brother itself, in its own look, where it can be: bbui.lua.)
	if C.drawn_ui ~= nil and C.drawn_ui.active() then
		local h = C.drawn_ui.window(spec)
		if type(spec) == "table" and spec.id ~= nil then
			C.WINS[spec.id] = h
		end
		return h
	end
	local h = ui.window(spec)
	if type(spec) == "table" and spec.id ~= nil then
		C.WINS[spec.id] = h
	end
	return h
end
function C.ui_number(spec)
	if type(spec) ~= "table" or spec.id == nil then
		return ui.number(spec)
	end
	local id, step = spec.id, tonumber(spec.step) or 1
	local lo, hi = tonumber(spec.min), tonumber(spec.max)
	C.NUM[id] = { min = lo, max = hi, step = step, value = tonumber(spec.value) }
	local box = ui.input{ id = id .. "_typed", text = "", value = C.num_text(spec.value), width = spec.width or 7 }
	local parts = { grow = spec.grow }
	if spec.text ~= nil and spec.text ~= "" then
		parts[#parts + 1] = ui.label{ text = spec.text }
	end
	if lo ~= nil and hi ~= nil and (hi - lo) / step > 2000 then
		parts[#parts + 1] = box
	else
		parts[#parts + 1] = ui.button{ id = id .. "_dn", text = "-" .. C.num_text(step) }
		parts[#parts + 1] = box
		parts[#parts + 1] = ui.button{ id = id .. "_up", text = "+" .. C.num_text(step) }
	end
	return ui.row(parts)
end
function C.ui_slider(spec)
	return ui.slider(spec)
end
-- Writes a number's box (and remembers it): `v` shown in the window `win`.
function C.num_show(win, id, v)
	local r = C.NUM[id]
	if r ~= nil then
		r.value = v
	end
	local w = C.WINS[win or "main"]
	pcall(function() w:get(id .. "_typed").value = C.num_text(v) end)
end
local function fit(r, v)
	if r.step ~= nil and r.step > 0 then
		local from = r.min or 0
		v = from + math.floor((v - from) / r.step + 0.5) * r.step
	end
	if r.max ~= nil and v > r.max then
		v = r.max
	end
	if r.min ~= nil and v < r.min then
		v = r.min
	end
	return v
end
-- A step button pressed: the number stepped, shown, and `again` (the window's ui.changed handler) called as if it
-- had changed. Answers true when it was one.
function C.num_step(e, again)
	local id = tostring(e.id or "")
	local base, way = string.match(id, "^(.+)_(dn)$")
	if base == nil then
		base, way = string.match(id, "^(.+)_(up)$")
	end
	local r = base and C.NUM[base]
	if r == nil then
		return false
	end
	local v = fit(r, (tonumber(r.value) or r.min or 0) + (way == "up" and 1 or -1) * (r.step or 1))
	C.num_show(e.window, base, v)
	again({ window = e.window, id = base, value = v, typed = true })
	return true
end
-- A typed box changed: the number handled as if the control had changed, once it's a number in range. Answers
-- true when it was a typed box.
function C.typed_number(e, again)
	local id = tostring(e.id or "")
	local base = string.match(id, "^(.+)_typed$")
	local r = base and C.NUM[base]
	if r == nil then
		return false
	end
	local v = tonumber((string.gsub(tostring(e.value or ""), "[%s,]", "")))
	-- (Typing goes a key at a time: what isn't a number yet, or is out of range, waits for more.)
	if v == nil or (r.min ~= nil and v < r.min) or (r.max ~= nil and v > r.max) then
		return true
	end
	v = fit(r, v)
	r.value = v
	again({ window = e.window, id = base, value = v, typed = true })
	return true
end

-- (The vitals sampled for C.vitals_hold, twice a second.)
C.spawn("vitals", function()
	while true do
		task.sleep(500)
		pcall(C.note_vitals)
	end
end)

return C
