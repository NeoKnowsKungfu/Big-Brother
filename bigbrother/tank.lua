-- Working Tank from BigBrother: its buttons, and its settings as controls of BigBrother's window.

local C = require("core")
local T = {}

-- Asks Tank to do something; inside a task. Answers true and what it said, or false and why.
function T.ask(service, args)
	-- RynthAI as the engine (Hunt tab): hunting, monitoring, pausing and its state are answered by it.
	local okR, R = pcall(require, "rynth")
	if okR and R.on() then
		local ok, v = R.call(service, args)
		if ok ~= nil then
			return ok, v
		end
	end
	-- Pyreal allows a plugin 20 service calls a second: over that, a moment's wait and once more.
	local good, p = pcall(services.call, C.TANK, service, args)
	if not good and string.find(tostring(p), "services a second", 1, true) then
		task.sleep(1100)
		good, p = pcall(services.call, C.TANK, service, args)
	end
	if not good then
		return false, (string.gsub(tostring(p), "^.-:%d+: ", ""))
	end
	local ok, v = pawait(p)
	if ok then
		return true, v
	end
	v = tostring(v)
	if v == "no_plugin" then
		return false, "Tank isn't running: tick it on Pyreal's Plugins screen"
	elseif v == "no_service" then
		return false, "Tank needs updating: install the Tank that came with this Big Brother"
	end
	-- The plugin's own words, without where in its code they were said.
	return false, (string.gsub(v, "^.-:%d+: ", ""))
end

-- What each action leaves Tank doing, for the buttons.
local EXPECT = { hunt = "hunting", monitor = "monitoring", stop = "stopped" }

-- A button's work: `what` for Tank, with `args`; `after(said)` when it is done.
function T.act(what, args, after)
	args = args or {}
	args.what = what
	local expect = EXPECT[what]
	if expect ~= nil then
		-- The buttons say what was asked for at once; Tank takes a moment to get there.
		T.expect = { mode = expect, till = os.clock() + 20 }
		T.changed = true
	end
	C.spawn("tank", function()
		if C.job ~= nil and what ~= "stop" and what ~= "cancel_buff" then
			T.expect = nil
			C.toast("Busy with %s. Press Cancel All on the Home tab first, or wait for it to finish.", C.job)
			return
		end
		local ok, said = T.ask("bb_do", args)
		if not ok then
			T.expect = nil
			C.say("%s.", said)
		elseif after ~= nil then
			after(said)
		elseif type(said) == "string" then
			C.info("Tank: %s.", said)
		end
		C.ask_tank()
		T.changed = true
		-- Asked again until Tank is there (it starts hunting or monitoring on its next turn).
		for _ = 1, 20 do
			if T.expect == nil or T.mode() == T.expect.mode then
				break
			end
			task.sleep(500)
			C.ask_tank()
		end
		if T.expect ~= nil and T.mode() == T.expect.mode then
			T.expect = nil
		end
		T.changed = true
	end)
end

-- What Tank is doing as the buttons show it: what was just asked for, until Tank gets there (20 seconds at most).
function T.mode()
	if C.tank.mode == "hunting" and C.tank.paused then
		return "paused"
	elseif C.tank.mode == "hunting" then
		return "hunting"
	elseif (C.tank.mode == "monitoring") and C.tank.running then
		return "monitoring"
	end
	return "stopped"
end
local function shown_mode()
	if T.expect ~= nil then
		if os.clock() < T.expect.till and T.mode() ~= T.expect.mode then
			return T.expect.mode
		end
		T.expect = nil
	end
	return T.mode()
end

-- Whether hunting was started out of monitoring, which Stop Hunting then goes back to.
local from_monitor = false
-- `at`: hunting again at that spot (back from a callout): Tank's spot is there, not where it last fell.
function T.hunt(on, at)
	if on == nil then
		on = shown_mode() ~= "hunting"
	end
	if on then
		if not require("pyauto").clear("tank", "Start Hunt") then
			return
		end
		T.act("hunt", at ~= nil and at.cell ~= nil and { at = { cell = at.cell, x = at.x, y = at.y, z = at.z } } or nil)
	else
		require("death").meant = nil
		require("callouts").owed = nil
		-- Hunting is monitoring and fighting: Stop Hunting stops the fighting, and the healing and buffing go on.
		-- (Stop Monitor stops both.)
		require("hold").let_go("you pressed Stop Hunting")
		C.cancel()
		T.act("monitor")
	end
end

function T.monitor(on)
	from_monitor = false
	if on == nil then
		-- Monitoring is on while hunting too (hunting heals and buffs as it fights): Stop Monitor stops both.
		on = shown_mode() == "stopped"
	end
	if on then
		if not require("pyauto").clear("tank", "Start Monitor") then
			return
		end
		T.act("monitor")
	else
		require("death").meant = nil
		require("callouts").owed = nil
		require("hold").let_go("you pressed Stop Monitor")
		C.cancel()
		T.act("stop")
	end
end

-- What the two buttons say now.
function T.hunt_label(short)
	local word = short and "Hunt" or "Hunting"
	local m = shown_mode()
	if m == "paused" then
		return "Resume " .. word
	end
	return (m == "hunting" and "Stop " or "Start ") .. word
end
function T.monitor_label(short)
	local word = short and "Mon" or "Monitor"
	local m = shown_mode()
	return ((m == "monitoring" or m == "hunting" or m == "paused") and "Stop " or "Start ") .. word
end

-- What comes first, by the sliders, in words.
function T.first_words()
	local v = T.values
	local list = { { "fight", v.BBFight or 8, 1 }, { "loot", v.BBLoot or 5, 2 }, { "follow", v.BBFollow or 2, 3 } }
	table.sort(list, function(a, b)
		if a[2] ~= b[2] then
			return a[2] > b[2]
		end
		return a[3] < b[3]
	end)
	return string.format("Now: %s first, then %s, then %s", list[1][1], list[2][1], list[3][1])
end

function T.status()
	local t = C.tank
	if not t.here then
		return "Tank is not running"
	end
	local s = ({ stopped = "Stopped", hunting = "Hunting", monitoring = "Monitoring", buffing = "Buffing" })[t.mode] or t.mode
	if t.running and t.paused then
		return s .. " (paused)"
	elseif t.running and (t.state or "") ~= "" then
		s = s .. ": " .. t.state .. (t.target and (" " .. t.target) or "")
	elseif t.mode == "stopped" and (t.why or "") ~= "" then
		s = s .. " (" .. t.why .. ")"
	end
	return s
end

-- Settings -----------------------------------------------------------------------------------------

-- Each control: Tank's setting, its label, its kind, and a number's least, most and step. `m` is a
-- distance, kept in map units of 240 meters and shown in meters; `range`, one with a slider and a box to type in.
-- The build's own (Hunt tab, Fighting: build.lua), each shown only for the builds it's for. The same control as
-- Every Other Tank Setting's where it's there too.
local POWER = { "AttackPower", "Power (%)", "number", 0, 100, 10 }
local AUTO_POWER = { "AutoAttackPower", "Power by damage type", "toggle" }
local TIRED = { "TiredAttackPower", "Power when tired (%)", "number", 0, 100, 10 }
local RECKLESS = { "UseRecklessness", "Recklessness", "toggle" }
local HEIGHT = { "DefaultMeleeAttackHeight", "Aim at", "pick", { { 1, "high" }, { 2, "medium" }, { 3, "low" } } }
local ARCS = { "UseArcs", "Arcs instead of bolts", "toggle" }
local RING_AT = { "MinimumRingTargets", "Ring at (monsters)", "number", 1, 20, 1 }
local RING_M = { "RingDistance", "Ring range (m)", "m", 1, 30, 1 }
T.PAGES = {
	hunt = {
		{ "AttackDistance", "Attack range (m)", "range", 1, 60, 1 },
		{ "ApproachDistance", "Run at monsters within (m)", "range", 0, 150, 1 },
	},
	hunt_magic = { ARCS, RING_AT, RING_M },
	hunt_melee = { HEIGHT, POWER, AUTO_POWER, TIRED, RECKLESS },
	hunt_missile = { HEIGHT, POWER, TIRED },
	first = {
		{ "BBFight", "Fight", "slider", 0, 10, 1 },
		{ "BBLoot", "Loot", "slider", 0, 10, 1 },
		{ "BBFollow", "Follow", "slider", 0, 10, 1 },
	},
	meta = {
		{ "EnableMeta", "Run the meta while hunting", "toggle" },
	},
	pets = {
		{ "SummonPets", "Summon pets", "toggle" },
		{ "PetMonsterDensity", "Summon at (monsters)", "number", 1, 20, 1 },
		{ "BBEssMax", "Carry at most this many of each element (0: no limit)", "number", 0, 50, 1 },
		{ "BBEssEach", "Past the limit, still pick up an element I have fewer than", "number", 0, 20, 1 },
	},
	nav = {
		{ "Route", "Route", "routes" },
		{ "EnableNav", "Walk the route while hunting", "toggle" },
		{ "NavPriorityBoost", "Walk the route before fighting", "toggle" },
	},
	loot = {
		{ "EnableLooting", "Loot corpses", "toggle" },
		{ "LootProfile", "Loot file", "profiles" },
		{ "LootPriorityBoost", "Loot before fighting on", "toggle" },
		{ "LootFellowCorpses", "Loot fellows' kills", "toggle" },
		{ "CorpseApproachRange-Max", "Corpses within (m)", "m", 2, 60, 2 },
	},
	pack = {
		{ "CombineSalvage", "Combine salvage bags", "toggle" },
		{ "ReadUnknownScrolls", "Read scrolls you don't know", "toggle" },
		{ "OnFullPack", "When your pack is full (after moving loot into side packs)", "choice", { "marketplace", "marketplace, log out", "mule", "stop looting, keep hunting", "stop", "recall", "vendor", "keep" } },
	},
	buffs = {
		{ "EnableBuffing", "Keep your buffs up", "toggle" },
		{ "RebuffTimeRemainingSeconds", "Rebuff with under (seconds) left", "number", 0, 3600, 30 },
	},
	level = {
		{ "MaxSpellLevel", "Highest spell level (hunting too)", "number", 1, 8, 1 },
	},
	idle = {
		{ "IdleBuffTopoff", "Top up early when idle", "toggle" },
		{ "IdleBuffTopoffTimeSeconds", "under (seconds)", "number", 0, 3600, 60 },
	},
	together = {
		{ "BuffCastRecast_Seconds", "After one buff, cast others early by (seconds)", "number", 0, 3600, 30 },
		{ "BuffCastRecastReset_Seconds", "for (seconds)", "number", 0, 3600, 30 },
	},
	gear = {
		{ "BuffItems", "Buff your weapon and armor", "toggle" },
		{ "FastCastBuffs", "Fast-cast (step back while casting)", "toggle" },
	},
	nobuff = {
		{ "NoBuffItems", "Never buff (names, with commas)", "text" },
	},
	helper = {
		{ "RandomHelperBuffs", "Buff passers-by now and then", "toggle" },
		{ "RandomHelperIntervalSeconds", "every (seconds)", "number", 5, 3600, 5 },
	},
	bot = {
		{ "Buffbot", "Buffbot", "text" },
		{ "BuffbotRequest", "Tell it", "text" },
	},
	bot_times = {
		{ "BuffbotMinutes", "Go with under (minutes)", "number", 0, 120, 1 },
		{ "BuffbotWaitSeconds", "Wait (seconds)", "number", 30, 3600, 30 },
		{ "BuffbotRetryMinutes", "Ask again (minutes)", "number", 1, 240, 1 },
	},
	vitals = {
		{ "Recharge-Norm-HitP", "Heal below %", "slider", 0, 100, 5 },
		{ "FastHealBelow", "Below this health % (or falling fast towards it), heal with level VI spells: they cast quicker (0 is off)", "slider", 0, 100, 5 },
		{ "StaminaToHealthAbove", "With stamina at or above this %, heal with Stamina to Health first, saving mana (0 is off)", "slider", 0, 100, 5 },
		{ "Recharge-Norm-Stam", "Stamina below %", "slider", 0, 100, 5 },
		{ "Recharge-Norm-Mana", "Mana below %", "slider", 0, 100, 5 },
	},
	-- The Vitals window (Settings tab): the lines RynthAI takes from Big Brother, named as its Recharge window names
	-- them (Heal At, Re-stam At, Get Mana At; with nothing to fight, its idle lines), and Tank's own.
	vitals_rynth = {
		{ "Recharge-Norm-HitP", "Heal At %", "slider", 0, 100, 5 },
		{ "Recharge-Norm-Stam", "Re-stam At %", "slider", 0, 100, 5 },
		{ "Recharge-Norm-Mana", "Get Mana At %", "slider", 0, 100, 5 },
		{ "Recharge-NoTarg-HitP", "With nothing to fight: heal (top up) at %", "slider", 0, 100, 5 },
		{ "Recharge-NoTarg-Stam", "With nothing to fight: re-stam at %", "slider", 0, 100, 5 },
		{ "Recharge-NoTarg-Mana", "With nothing to fight: get mana at %", "slider", 0, 100, 5 },
	},
	vitals_tank = {
		{ "FastHealBelow", "Below this health % (or falling fast towards it), heal with level VI spells: they cast quicker (0 is off)", "slider", 0, 100, 5 },
		{ "StaminaToHealthAbove", "With stamina at or above this %, heal with Stamina to Health first, saving mana (0 is off)", "slider", 0, 100, 5 },
		{ "RestWhenIdle", "Stand and rest when low, with nothing to fight", "toggle" },
	},
	rest = {
		{ "RestWhenIdle", "Stand and rest when low, with nothing to fight", "toggle" },
		{ "Recharge-NoTarg-Stam", "until stamina is %", "slider", 0, 100, 5 },
		{ "Recharge-NoTarg-Mana", "until mana is %", "slider", 0, 100, 5 },
	},
	death = {
		{ "StopMacroOnDeath", "Stop hunting when you die", "toggle" },
		{ "RecoverCorpse", "Get your body first when you next hunt", "toggle" },
	},
	fellow = {
		{ "DoHelp", "Support your fellows", "toggle" },
	},
	-- The rest of Tank's own settings, so nothing needs Tank's window. `pick`: a number setting shown by words,
	-- its options { value, words }.
	fight_more = {
		{ "EnableCombat", "Fight at all", "toggle" },
		POWER, AUTO_POWER, TIRED, RECKLESS, HEIGHT,
		{ "ArcRange", "Arcs from (m)", "m", 0, 60, 1 },
		RING_M, RING_AT,
		{ "SwitchWandsToDebuff", "Take up the debuff wand to debuff", "toggle" },
		{ "DebuffEachFirst", "Debuff first", "pick", { { 1, "the target" }, { 2, "by its priority" }, { 3, "all of them" } } },
		{ "DebuffPrecastSeconds", "Recast debuffs with (seconds) left", "number", 0, 600, 5 },
		{ "TargetLock", "Attack the one you select first", "toggle" },
		{ "TargetSelectMethod", "Pick targets", "pick", { { 1, "closest" }, { 2, "least turning" }, { 3, "turning, then nearest" } } },
		{ "TargetSelectAngleRange", "By turning, within (m)", "m", 0, 60, 1 },
		{ "DoJiggle", "Dodge spells", "toggle" },
		{ "BreakableTurn", "Look again after turning", "toggle" },
		{ "GiveUpSeconds", "Give up on one after (seconds)", "number", 10, 600, 10 },
		{ "BlacklistMonsterAttemptCount", "Failed attacks before leaving one", "number", 1, 100, 1 },
		{ "DeleteGhostMonsters", "Find ghosts by casts that never begin", "toggle" },
		{ "GhostMonsterSpellAttemptCount", "after (casts)", "number", 1, 50, 1 },
		{ "DeleteGhostMonstersByHPTracker", "Find ghosts by health that never moves", "toggle" },
		{ "GhostDeleteHPTrackerSeconds", "for (seconds)", "number", 5, 600, 5 },
		{ "IdlePeaceMode", "Peace mode when idle", "toggle" },
		{ "Weapon", "Melee or missile weapon (name)", "text" },
		{ "CasterWeapon", "Wand (name)", "text" },
		{ "Ammo", "Ammo (name)", "text" },
		{ "Offhand", "Shield or offhand (name)", "text" },
	},
	pets_more = {
		{ "PetRangeMode", "Pet range", "pick", { { 0, "attack range" }, { 1, "custom" } } },
		{ "PetCustomRange", "Custom pet range (m)", "m", 1, 60, 1 },
	},
	nav_more = {
		{ "NavJourneys", "Travel by portals and recalls", "toggle" },
		{ "JourneyToRouteMetres", "Travel to a route farther than (m)", "number", 50, 100000, 50 },
		{ "NavCloseStopRange", "Arrived (and following) within (m)", "m", 1, 10, 0.5 },
		{ "FollowAroundCorners", "Follow around corners", "toggle" },
		{ "OpenDoors", "Open doors", "toggle" },
		{ "DoorOpenRange", "Doors within (m) of the way", "m", 0.5, 10, 0.5 },
		{ "DoorIDRange", "Look at locks within (m)", "m", 1, 60, 1 },
		{ "DoorLockpickDiffExcessThreshold", "Pick locks beaten by", "number", -100, 500, 5 },
		{ "StuckTries", "Tries at getting unstuck", "number", 0, 10, 1 },
	},
	loot_more = {
		{ "LootAllCorpses", "Loot others' kills", "toggle" },
		{ "LootOnlyRareCorpses", "Only corpses with a rare", "toggle" },
		{ "CorpseApproachRange-Min", "Walk to within (m)", "m", 0.5, 10, 0.5 },
		{ "AutoStack", "Stack", "toggle" },
		{ "AutoCram", "Cram into side packs", "toggle" },
		{ "MinFreeSlots", "Pack full below (free slots)", "number", 0, 50, 1 },
		{ "CorpseOpenTimeoutSeconds", "Open again after (seconds)", "number", 1, 120, 1 },
		{ "BlacklistCorpseOpenAttemptCount", "Tries at opening", "number", 1, 100, 1 },
		{ "BlacklistCorpseOpenTimeoutSeconds", "then leave it (seconds)", "number", 10, 3600, 10 },
		{ "CorpseItemAppearanceTimeoutSeconds", "Wait for items (seconds)", "number", 1, 60, 1 },
		{ "CorpseItemIDTimeoutSeconds", "Wait for appraisals (seconds)", "number", 1, 60, 1 },
		{ "CorpseLootItemMaxAttempts", "Tries at an item", "number", 1, 100, 1 },
		{ "CorpseCacheTimeoutMinutes", "Remember corpses (minutes)", "number", 1, 60, 1 },
	},
	vitals_more = {
		{ "Recharge-NoTarg-HitP", "With nothing to fight, top health up to %", "slider", 0, 100, 5 },
		{ "UseHealingKits", "Healing kits", "toggle" },
		{ "UseKitsInMagicMode", "Kits in the magic stance", "toggle" },
		{ "GoToPeaceModeToUseKits", "Peace mode for kits", "toggle" },
		{ "RechargeBoostTimeSeconds", "Recharge boost (seconds)", "number", 0, 600, 5 },
		{ "RechargeBoostAmount", "Boost by (points)", "number", 0, 1000, 10 },
		{ "ClearLevelBoostFlagOnCast", "Boost ends at another spell", "toggle" },
		{ "RefillWornMana", "Refill worn items' mana", "toggle" },
		{ "ManaChargesWhenOff", "Refill while stopped too", "toggle" },
		{ "RewearDryItems", "Re-equip items whose spells ended", "toggle" },
		{ "RefillWornMana-Item-ManaPercent", "Refill items under (%)", "number", 0, 100, 5 },
		{ "ManaStoneLootCount", "Mana stones to keep", "number", 0, 20, 1 },
		{ "ManaTankMinimumMana", "Drain items with (mana)", "number", 0, 10000, 100 },
		{ "UseDispelItems", "Dispel items when vulned", "toggle" },
		{ "CastDispelSelf", "Dispel spell when vulned", "toggle" },
		{ "UseHealersHeart", "Healer's Heart", "toggle" },
		{ "JumpOutWandCasting", "Jump out of the heart's cast", "toggle" },
		{ "HelperDistanceHitP", "Heal fellows within (m)", "m", 1, 60, 1 },
		{ "HelperDistanceStam", "Stamina to fellows within (m)", "m", 1, 60, 1 },
		{ "HelperDistanceMana", "Mana to fellows within (m)", "m", 1, 60, 1 },
		{ "AutoFellowManagement", "Run the fellowship (xp tells)", "toggle" },
		{ "PeerFellow", "Your own fellow on this computer", "text" },
	},
	buffs_more = {
		{ "BlacklistedSpellComps", "Never use these components", "text" },
	},
	vendor = {
		{ "VendorSell", "Sell by the loot file's Sell rules", "toggle" },
		{ "VendorBuy", "Buy Tank's buy list", "toggle" },
		{ "Vendor", "Vendor", "text" },
	},
	stop = {
		{ "StopAfterDeaths", "Stop after (deaths, 0 is never)", "number", 0, 100, 1 },
		{ "StopAfterMinutes", "Stop after (minutes, 0 is never)", "number", 0, 1440, 15 },
		{ "StartOnLogin", "Start hunting at login", "toggle" },
		{ "MiniRemote", "Remote control by tells (F, CF, FC, C, lock)", "toggle" },
	},
}
T.DEBUFFS = { { "corrosion", "Corrosion" }, { "corruption", "Corruption" }, { "destructive", "Destructive" },
	{ "festering", "Festering" }, { "weaken", "Weakening" }, { "imperil", "Imperil" }, { "vuln", "Vuln" },
	-- Magic Yield lowers the monster's Magic Defense: your spells (and the other debuffs) are resisted less.
	{ "yield", "Magic Yield" } }

-- The controls by their id in the window, and Tank's values as last read.
local by_id, names = {}, {}
for _, page in pairs(T.PAGES) do
	for _, c in ipairs(page) do
		by_id["t_" .. c[1]] = c
		table.insert(names, c[1])
	end
end
-- Read too, though other controls show them: the marks fellows are helped at.
T.HELP = { health = "Recharge-Helper-HitP", stamina = "Recharge-Helper-Stam", mana = "Recharge-Helper-Mana" }
for _, n in pairs(T.HELP) do
	table.insert(names, n)
end
table.insert(names, "BBSlap")
table.insert(names, "BBOwnHeal") -- (none from a Tank before 0.4.8)
table.insert(names, "BBOwnRange") -- (none from a Tank before 0.4.4: then it isn't sent)
table.insert(names, "BBCasterId") -- which staff, of several by one name (Use Selected Wand)
T.values = {}
-- More settings to read, for what other parts show.
function T.want(more)
	for _, n in ipairs(more) do
		if by_id["t_" .. n] == nil then
			table.insert(names, n)
		end
	end
end

-- The page's controls, for the window.
function T.nodes(page)
	local out = {}
	for _, c in ipairs(T.PAGES[page]) do
		local id, kind = "t_" .. c[1], c[3]
		if kind == "toggle" then
			table.insert(out, ui.toggle{ id = id, text = c[2], value = false })
		elseif kind == "range" then
			table.insert(out, ui.row{ C.ui_slider{ id = id, text = c[2], value = c[4], min = c[4], max = c[5], step = c[6], grow = 1 },
				ui.input{ id = "tb_" .. c[1], text = "", value = "", width = 8 } })
		elseif kind == "slider" then
			table.insert(out, C.ui_slider{ id = id, text = c[2], value = c[4], min = c[4], max = c[5], step = c[6], grow = 1 })
		elseif kind == "number" or kind == "m" then
			table.insert(out, C.ui_number{ id = id, text = c[2], value = c[4], min = c[4], max = c[5], step = c[6] })
		elseif kind == "text" then
			table.insert(out, ui.input{ id = id, text = c[2], value = "", grow = 1 })
		elseif kind == "choice" then
			table.insert(out, ui.choice{ id = id, text = c[2], options = c[4], value = c[4][1] })
		elseif kind == "pick" then
			local words = {}
			for i, o in ipairs(c[4]) do
				words[i] = o[2]
			end
			table.insert(out, ui.choice{ id = id, text = c[2], options = words, value = words[1] })
		else
			table.insert(out, ui.choice{ id = id, text = c[2], options = { "" }, value = "" })
		end
	end
	return out
end

-- Changes of the player's still on their way to Tank: what it answers meanwhile is out of date.
local pending = 0

-- Reads Tank's settings; inside a task. Answers whether they were read.
function T.read()
	local ok, v = T.ask("bb_settings", { names = names })
	if pending > 0 then
		return false
	end
	-- Kept: with RynthAI hunting and Tank not running, the Hunt tab shows (and changes) what was last read.
	if ok and type(v) == "table" then
		C.S.tank_cache = { values = v.values, profiles = v.profiles, routes = v.routes, debuffs = v.debuffs, weapon = v.weapon }
	elseif require("rynth").on() and type(C.S.tank_cache) == "table" and type(C.S.tank_cache.values) == "table" then
		v = C.S.tank_cache
		-- (Changes made since, kept in the copy.)
		for k, x in pairs(T.values or {}) do
			v.values[k] = x
		end
	else
		return false
	end
	T.weapon, T.route, T.recording = v.weapon, v.route, v.recording
	T.values, T.profiles, T.routes, T.debuffs = v.values, v.profiles, v.routes, v.debuffs
	T.known = true
	return true
end

-- What sets the caster picked with Use Selected Wand apart from others of its name (its rends, how often it's
-- tinkered), as " [Nether Rend, tinkered 10]"; "" with nothing to tell, or when another weapon is the usual one.
-- (27 Dec: two Nether Staffs, and nothing on the Hunt tab said which.)
local picked_at, picked_kept, picked_id = -100, "", nil
function T.picked_words()
	local id = tonumber(T.values.BBCasterId) or 0
	if id == 0 or string.lower(tostring(T.weapon or "")) ~= string.lower(tostring(T.values.CasterWeapon or "")) then
		return ""
	end
	if id == picked_id and os.clock() - picked_at < 10 then
		return picked_kept
	end
	picked_at, picked_id, picked_kept = os.clock(), id, " (the one you picked isn't in your packs: another by that name)"
	for _, it in ipairs(game.inventory.items()) do
		if it.id == id then
			local more = require("arms").words(it)
			picked_kept = string.sub(more, #tostring(it.name) + 1)
			local ok, n = pcall(function() return it:int(171) end)
			if ok and (tonumber(n) or 0) > 0 then
				picked_kept = picked_kept .. string.format(" (tinkered %d times)", n)
			end
		end
	end
	return picked_kept
end

-- The usual weapon in a few words: a long "the best of" list is named by its first few and how many more.
function T.weapon_words()
	local w = tostring(T.weapon or "?") .. T.picked_words()
	local list = string.match(w, "^the best of (.+)$")
	if list == nil or #w <= 80 then
		return w
	end
	local names = {}
	for n in string.gmatch(list, "[^,]+") do
		names[#names + 1] = (string.gsub(n, "^%s+", ""))
	end
	if #names <= 3 then
		return w
	end
	return string.format("the best of %d (%s, %s, %s and %d more)", #names, names[1], names[2], names[3], #names - 3)
end

-- Shows what was read: `set(id, key, value)` sets a node's property.
function T.show(set)
	if not T.known then
		return
	end
	set("nav_route", "text", tostring(T.route or ""))
	set("nav_record", "text", T.recording and "Stop Recording" or "Record")
	set("first_words", "text", T.first_words())
	set("hunt_weapon", "text", "Usual weapon: " .. T.weapon_words())
	for id, c in pairs(by_id) do
		local v, kind = T.values[c[1]], c[3]
		if v ~= nil then
			if kind == "pick" then
				local w = tostring(v)
				for _, o in ipairs(c[4]) do
					if o[1] == v then
						w = o[2]
					end
				end
				v = w
			elseif kind == "m" or kind == "range" then
				v = math.max(c[4], math.min(c[5], math.floor(v * 240 * 10 + 0.5) / 10))
			elseif kind == "number" or kind == "slider" then
				v = math.max(c[4], math.min(c[5], v))
			elseif kind == "profiles" or kind == "routes" then
				local options, found = {}, false
				-- A route can be none: hunting where you stand.
				if kind == "routes" then
					options[1] = T.NO_ROUTE
					if v == "" then
						v, found = T.NO_ROUTE, true
					end
				end
				for _, o in ipairs(T[kind] or {}) do
					table.insert(options, o)
					found = found or o == v
				end
				if not found then
					table.insert(options, v)
				end
				-- The list is set anew only when it differs.
				set(id, "options", options, table.concat(options, "|"))
			end
			set(id, "value", v)
			if kind == "range" then
				set("tb_" .. c[1], "value", string.format("%g", v))
			end
		end
	end
	set("slap", "text", T.values.BBSlap and "Bitch Slap Mode: On" or "Bitch Slap Mode: Off")
	for _, d in ipairs(T.DEBUFFS) do
		set("d_" .. d[1], "value", (T.debuffs or {})[d[1]] == true)
	end
end

-- Sent to Tank once the player stops changing it: a slider tells each step it is dragged over.
local latest = {}
local function send(id, service, args)
	if latest[id] == nil then
		pending = pending + 1
	end
	local mine = {}
	latest[id] = mine
	C.spawn("tank", function()
		task.sleep(400)
		if latest[id] ~= mine then
			return
		end
		-- RynthAI as the engine: the setting into RynthAI too (those it has), and Tank kept in step if it's running.
		local R = require("rynth")
		local rynth = R.on() and service == "bb_set"
		if rynth then
			local put, pwhy = R.put(args.name, args.value)
			if not put and R.shared(args.name) then
				C.say("RynthAI didn't take %s: %s.", tostring(args.name), tostring(pwhy))
			end
		end
		local ok, why = T.ask(service, args)
		if latest[id] == mine then
			latest[id] = nil
			pending = pending - 1
		end
		-- (With RynthAI hunting, Tank not running is no news.)
		if not ok and not (rynth and string.find(tostring(why), "Tank isn't running", 1, true)) then
			C.say("%s.", why)
			T.changed = true
		end
	end)
end

-- The player changed control `id`. Answers whether it is one of these, and another control that shows the same
-- thing, with its value.
-- An attack range past this many meters pulls: monsters that far off are targets, and one out of sight is
-- walked to, through whatever stands between.
T.FAR = 35
-- Says so, once a session (or whenever the player sets one that far).
local range_warned = false
function T.warn_range(now)
	local m = (tonumber(T.values.AttackDistance) or 0) * 240
	if now then
		-- Set by the player: said once the slider has settled (3 seconds), not for every step of a drag.
		T.range_due = os.time() + 3
		return false
	end
	local due = T.range_due ~= nil and os.time() >= T.range_due
	if due then
		T.range_due = nil
	end
	if m > T.FAR and (due or not range_warned) then
		range_warned = true
		C.say("Your attack range is %d m. Monsters that far off become targets, and one out of sight is walked to through whatever is in between, pulling more. About 25 m suits a mage (Hunting tab, Attack range).", math.floor(m + 0.5))
		return true
	end
	return false
end
T.NO_ROUTE = "none (hunt where you stand)"
function T.change(id, value)
	local service, args
	local also, as = nil, nil
	local box = string.match(id, "^tb_(.+)$")
	if box ~= nil then
		id = "t_" .. box
		local c = by_id[id]
		value = tonumber((string.gsub(tostring(value or ""), "[^%d%.]", "")))
		if c == nil or value == nil then
			-- Nothing typed yet.
			return c ~= nil
		end
		value = math.max(c[4], math.min(c[5], value))
		also, as = id, value
	end
	local c = by_id[id]
	if c ~= nil then
		if c[3] == "range" and also == nil then
			also, as = "tb_" .. c[1], string.format("%g", value)
		end
		if c[3] == "m" or c[3] == "range" then
			value = value / 240
		end
		if c[3] == "routes" and value == T.NO_ROUTE then
			value = ""
		end
		if c[3] == "pick" then
			for _, o in ipairs(c[4]) do
				if o[2] == value then
					value = o[1]
				end
			end
		end
		service, args = "bb_set", { name = c[1], value = value }
		T.values[c[1]] = value
		if c[1] == "AttackDistance" then
			T.warn_range(true)
		end
	else
		local d = string.match(id, "^d_(%a+)$")
		if d == nil then
			return false
		end
		service, args = "bb_debuff", { name = d, on = value }
		T.debuffs = T.debuffs or {}
		T.debuffs[d] = value
	end
	send(id, service, args)
	return true, also, as
end

-- A setting of Tank's that a control of another kind shows.
function T.set(name, value)
	T.values[name] = value
	send(name, "bb_set", { name = name, value = value })
end

-- Who BigBrother's fellowship page says to help, and how; inside a task.
function T.send_fellows()
	local off, marks = {}, {}
	for vital, on in pairs(C.S.support) do
		off[vital] = not on
	end
	for name, m in pairs(C.S.member_marks) do
		marks[string.lower(name)] = { health = m.health / 100, stamina = m.stamina / 100, mana = m.mana / 100 }
	end
	return T.ask("bb_fellows", { off = off, marks = marks, reach = C.S.follow_distance })
end


return T
