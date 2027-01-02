__acx = __acx or require("acx")   -- ACX: the time-budget layer every call below goes through (acx.lua)
-- Tank: an unattended macro in the manner of VTank. It walks a route (a VTank .nav file), fights
-- the monsters it meets along the way, loots their corpses by a loot profile (a VTank .utl file),
-- heals and rests as it needs to, gets itself unstuck, and stops or recalls when the pack is full,
-- it has died too often, or it has run long enough.
--
-- /tank start | pause | stop    run the macro (or resume it), pause it keeping the run, or stop it
-- /tank toggle                  run (or resume) the macro, or pause it when it runs: VTank's
--                               Run Macro switch, for a hotkey
-- /tank forcebuff | cancelforcebuff   cast every buff again now (VTank's Force Buff), or stop doing so
-- /tank status                  what it is doing, and the run's tally
-- /tank log [n]                 the last n lines of the run's log
-- /tank set <setting> <value>   change a setting (/tank settings lists them)
-- /tank route <file>            the route, from the routes folder ("none" for none)
-- /tank route new [kind]        a new route (circular, linear or once), made in the game:
-- /tank route add [coords]      a point here (or at the selected portal, vendor or NPC, which the
--                               route then uses), or at coordinates
-- /tank route portal | talk | vendor   a waypoint using the selected portal or NPC (used once), the
--                               selected NPC (used until it tells the character something), or
--                               the selected vendor (opened)
-- /tank route jump <heading> <true|false> <ms> [forward|strafeleft|straferight]
--                               a jump here: faces the heading, holds shift (walks) or not, and
--                               charges the jump that long before leaping
-- /tank route pause <ms> | chat <text> | recall <spell id> | checkpoint
-- /tank route reverse | points | save <file>   run it the other way round, list it, save it as a
--                               VTank .nav
-- /tank route new follow        a follow route of the selected character (route add sets whom
--                               it follows to the selection)
-- /tank follow [name]           follow the selected character (or the one named): VTank's FC
-- /tank jump <heading> <true|false> <ms> [direction]   one jump now
-- /tank hunt <place>            travel there (walking, portals, recalls), then run the macro; a
--                               place is "42.2N 33.8E", a cell "0x019E0140", "portal <name>" (where
--                               a known portal sends), or "lifestone" / "marketplace"
-- /tank go <place>              travel there, the macro stopped (a place as hunt takes it)
-- /tank give <item> to <person> | pickup <item> | useon <item> on <target>
--                               quest steps: hand an item to a person, pick one up off the ground,
--                               use one on something (a route waiting for each, see quest.lua)
-- /tank profile <file>          the loot profile, from the profiles folder ("none" for none)
-- /tank vendor [set [name]]     go to the vendor, sell and buy there, and come back; with set, the
--                               selected vendor (or the nearest of that name) becomes the one it
--                               goes to
-- /tank buffbot [set [name]]    go to the buffbot, ask it for buffs, and come back; with set, the
--                               selected player (or the nearest of that name) becomes the buffbot
-- /tank sell                    sell and buy at the vendor whose wares are open
-- /tank lootcontainer           take from the open container what the loot profile takes (VTank's
--                               "Loot this Container")
-- /tank buy [<count> <item>]    buy the item up to the count at vendors (0 takes it off); alone,
--                               the buy list
-- /tank monsters                the monster list; /tank monster <field> <value> <name> sets a row
--                               (priority, attack, ring, streak, damage, weapon, offhand, exvuln,
--                               petdmg, or a debuff on/off)
-- /tank import <file.usd>       read a VTank settings profile from the data folder
-- /tank export <file.usd>       save the settings and monster list as one
-- /tank files                   what is in the data folder
-- /tank meta <file.met>         run a VTank meta with the macro ("none" for none)
-- /tank vt <command>            a VTank command, as a meta types it (/vt opt set, /vt nav load, ...)
--
-- Routes and profiles are looked for in the plugin's data folder (where the player puts files
-- for it) before its own routes/ and profiles/ folders.
--
-- Each thing it does without a click of yours (combat, nav, loot, heal, buff, craft) needs a world
-- that allows it.

local S = require("settings")
local monsters = require("monsters")
local spells = require("spells")
local profile = require("profile")
local metas = require("metas")
local window = require("window")
local buffs = require("buffs")
local recharge = require("recharge")
local routes = require("routes")
local vendors = require("vendor")
local fellows = require("fellows")
local quest = require("quest")
local bb = require("buffbot")

-- The words after /tank route that change the route rather than load one.
local ROUTE_EDITS = { new = true, add = true, jump = true, pause = true, chat = true, recall = true,
	checkpoint = true, reverse = true, points = true, save = true, portal = true, talk = true, vendor = true }
local E = require("engine")

-- A data file's path with its folders in lower case: a player's "Profiles" or "Routes" folder (Windows
-- doesn't mind the case) is found as profiles or routes.
local function folded(f)
	local dirs, name = string.match(f, "^(.*/)([^/]*)$")
	return dirs and (string.lower(dirs) .. name) or f
end
-- (Big Brother) Each handler of this file guarded: an error is written to Tank's log instead of reaching
-- Pyreal, which suspends a plugin after 10 errors in a minute.
local function on_guarded(event, fn)
	on(event, function(e)
		local ok, err = pcall(fn, e)
		if not ok then
			pcall(E.note, "error in the %s handler: %s", event, tostring(err))
		end
	end)
end

metas.E = E
metas.import = profile.import
metas.export = profile.export
metas.set_in_text = profile.set_in_text
E.command = metas.command
-- The meta is checked whenever the macro decides what to do; a resumed run starts its "seconds in
-- state" again.
E.before_tick = metas.decide
-- The meta in words, for the run's first line in the log: which, and whether it runs. (BigBrother.)
E.meta_words = function()
	local chosen = S.get("Meta")
	if chosen == nil or chosen == "" then
		return "none chosen"
	end
	if metas.meta == nil or metas.name ~= chosen then
		return chosen .. " (chosen, but not loaded)"
	end
	if not S.get("EnableMeta") then
		return chosen .. " (off: Run the meta while hunting is off)"
	end
	return string.format("%s (%s, state %s)", chosen, metas.meta:running() and "running" or "not running", tostring(metas.meta.state))
end
E.on_resume = metas.resumed
E.on_stop = function()
	metas.stop()
end
-- The meta the settings name, read with the other files.
E.on_load_meta = function(name)
	if name == nil or name == "" then
		metas.stop()
		metas.meta, metas.name = nil, nil
		return
	end
	if metas.name == name and metas.meta ~= nil then
		return
	end
	local text = E.read_file("metas", name)
	if text == nil then
		E.note("no meta %s", name)
		return
	end
	local m, why = metas.load(text, name)
	if m == nil then
		E.note("meta %s does not read: %s", name, tostring(why))
	else
		E.note("meta %s: %d states%s", name, (function()
			local n = 0
			for _ in pairs(m.states) do
				n = n + 1
			end
			return n
		end)(), #m.unsupported > 0 and ("; not carried: " .. table.concat(m.unsupported, "; ")) or "")
	end
end

window.build(E)

-- Services for the other plugins in this client, as VTank answered UtilityBelt: the meta's state
-- and the settings, read and set; and whether the macro is running, which a looter asks so that it
-- waits while the macro loots by its own profile.
services.offer("running", function()
	return E.running == true
end)
-- The run's tally in words, for a plugin that logs the run.
services.offer("tally", function()
	return { running = E.running, state = E.state, tally = E.tally_text() }
end)
-- BigBrother (its restock trips, its buffs for others, its death response) borrows the character:
-- Tank pauses for it, and carries on when it is done. Added for BigBrother; no other plugin may call.
local BIGBROTHER = { allow = { "com.cyberchrist.bigbrother" } }
-- Where Tank was hunting as Big Brother takes the character (gone back to if it dies on the errand).
function E.bb_took()
	local p = game.player.position
	if not E.errand and not E.quest and S.get("EnableCombat") and p ~= nil and p.cell ~= nil then
		E.bb_from = { cell = p.cell, x = p.x, y = p.y, z = p.z }
	end
end
services.offer("bb_pause", function()
	if E.running and not E.paused then
		E.bb_took()
		E.pause("Big Brother has the character")
		-- Paused for Big Brother, not for good: heals still go on (below, in the loop), so a trip through
		-- monsters doesn't leave you standing there unhealed. (BigBrother.)
		E.bb_paused = true
		-- A meta runs on through a pause: not while BigBrother walks the character.
		E.bb_meta = metas.meta ~= nil and metas.meta:running() == true
		metas.stop()
		return true
	end
	return false
end, BIGBROTHER)
-- Big Brother got the character out of a fight going badly (Big Brother Mode): as after a death, healed and
-- every buff cast, then back (the route, the one followed, or where it was hunting: `at`).
services.offer("bb_escaped", function(args)
	local p = type(args) == "table" and args.at or nil
	if type(p) == "table" and p.cell ~= nil then
		E.fell = { cell = p.cell, x = p.x, y = p.y, z = p.z }
	end
	E.target = nil
	E.carry_on = nil
	E.after_death = { since = os.clock(), buffed = false }
	E.note("out of a fight going badly: healing and rebuffing, then going back")
	return true
end, BIGBROTHER)
services.offer("bb_resume", function()
	local done = E.resume("Big Brother is done") == true
	if E.bb_meta and done then
		E.later("the meta", metas.start)
	end
	E.bb_meta = nil
	return done
end, BIGBROTHER)
-- What Tank needs set up the first time, asked for once a character. A loot profile already chosen
-- stays.
services.offer("bb_setup", function(args)
	local did = {}
	if type(args.profile) == "string" and S.get("LootProfile") == "" then
		S.set("LootProfile", args.profile)
		E.load_files()
		table.insert(did, "loot profile " .. args.profile)
	end
	if type(args.debuffs) == "table" and #args.debuffs > 0 then
		local row = monsters.find(monsters.DEFAULT)
		local d = row and row.debuffs or {}
		for _, k in __acx.ipairs(args.debuffs) do
			d[k] = true
		end
		monsters.set(monsters.DEFAULT, { debuffs = d })
		table.insert(did, table.concat(args.debuffs, ", "))
	end
	if args.pets == true and not S.get("SummonPets") then
		S.set("SummonPets", true)
		table.insert(did, "summoning pets")
	end
	window.refresh(E)
	return did
end, BIGBROTHER)
services.offer("get_meta_state", function()
	return metas.meta and metas.meta.state or nil
end)
services.offer("set_meta_state", function(args)
	local state = type(args) == "table" and args.state or args
	assert(metas.meta ~= nil, "no meta is loaded")
	assert(metas.meta.states[tostring(state)] ~= nil, "the meta has no state " .. tostring(state))
	metas.meta:set_state(tostring(state))
	return metas.meta.state
end)
services.offer("get_setting", function(args)
	local name = type(args) == "table" and args.name or args
	return S.get(tostring(name))
end)
services.offer("set_setting", function(args)
	assert(type(args) == "table", "set_setting takes { name, value }")
	local done, why = S.set(tostring(args.name), args.value, false)
	assert(done, tostring(why))
	return S.get(tostring(args.name))
end)

-- The window's live lines follow soon after, once however often they are asked for: a start notes
-- several lines, and each showed the log's hundred afresh within the same entry.
local stale = false
local function refresh()
	if stale then
		return
	end
	stale = true
	task.spawn(function()
		__acx.sleep(250)
		stale = false
		window.refresh(E)
	end)
end

E.on_state = function()
	refresh()
end
E.on_note = function()
	refresh()
end

-- Start the macro, or resume it where it was paused (`opts` as `E.start` takes them).
local function start(opts)
	if E.running then
		E.resume("by you")
		refresh()
		return
	end
	S.load()
	E.load_files()
	-- The meta is checked before the macro first acts, as VTank checks it before the macro's own
	-- work.
	-- (Not for buffs alone: a meta is for hunting.)
	if opts == nil or not opts.buff_only then
		metas.start()
	end
	E.start(opts)
	refresh()
end
E.on_start = start

-- VTank's Run Macro switch, as its hotkey works it: run (or resume), or pause the run under way.
local function toggle()
	if E.running and not E.paused then
		E.pause("by you")
	else
		E.hunt, E.hunt_name = nil, nil
		start()
	end
end

-- VTank's "Loot this Container", now: the open container taken from by the loot profile.
local function loot_container()
	if game.inventory.open_container == nil then
		return "no container is open"
	end
	task.spawn(function()
		local ok, why = E.loot_container()
		if not ok then
			E.note("%s", why)
		end
		refresh()
	end)
	return "looting the open container"
end

-- VTank's Force Buff: every buff cast again now, whatever time it has left; a pause holds it and
-- a resume carries it on. With the macro stopped, a run for the buffs alone, which ends with them.
function E.force_buff()
	E.note("%s", buffs.start_force())
	if not E.running then
		start({ buff_only = true })
	end
end

-- BigBrother's controls. It is the window the player uses: what its buttons ask for is done here.

-- While monitoring (healing and buffing, with no hunting) these are off, and the route is put by;
-- `held` keeps what they were. Nothing of it is saved.
local MONITOR_OFF = { "EnableCombat", "EnableNav", "EnableLooting" }
local held = nil
-- A fellow followed is followed while monitoring too: a healer that keeps up with the fellowship.
local function following()
	return E.route ~= nil and E.route.kind == "follow"
end
local function release()
	if held ~= nil then
		for _, k in __acx.ipairs(MONITOR_OFF) do
			S.values[k] = held[k]
		end
		if not following() then
			E.route = held.route
		else
			S.values.EnableNav = true
		end
		held = nil
	end
end
-- What monitoring switches off, switched off.
local function quiet()
	for _, k in __acx.ipairs(MONITOR_OFF) do
		S.values[k] = false
	end
	if following() then
		S.values.EnableNav = true
	else
		E.route = nil
	end
end
local function hold()
	if held == nil then
		held = { route = not following() and E.route or nil }
		for _, k in __acx.ipairs(MONITOR_OFF) do
			held[k] = S.values[k]
		end
		quiet()
	end
end

-- What Tank is doing: stopped, hunting, monitoring or buffing.
local function mode()
	if held ~= nil and S.values.EnableCombat then
		-- Started again from Tank itself, which read the settings afresh.
		held = nil
	end
	if not E.running then
		release()
		return "stopped"
	end
	return E.buff_only and "buffing" or held ~= nil and "monitoring" or "hunting"
end

services.offer("bb_state", function()
	local t = E.tally
	-- A run whose loop Pyreal ended is started again here, as it was (or stopped, if that keeps happening).
	-- (A restart that never finished, itself cut off, doesn't hold the next one back for ever.)
	if E.restarting and os.time() - (E.restarting_at or 0) > 30 then
		E.restarting = false
	end
	if E.dead ~= nil and E.dead() and not E.restarting then
		E.restarting, E.restarting_at = true, os.time()
		E.later("the stopped run", function()
			E.restart_said = E.restart()
			E.restart_at = os.time()
			E.restarting = false
		end)
	end
	-- Why nothing is being fought: worked out between calls, now and then.
	local idle = E.running and not E.paused and S.values.EnableCombat and E.state ~= "Fighting" and E.slap_home == nil and E.why_not ~= nil
	if not idle then
		E.bb_why = nil
	elseif os.clock() - (E.bb_why_at or -100) >= 2 then
		E.bb_why_at = os.clock()
		task.spawn(function()
			local ok, words = pcall(E.why_not)
			E.bb_why = ok and words or nil
		end)
	end
	-- Why no pet is summoned now (VTank's /vt testpet), every 10 seconds while summoning is on: for the report.
	if S.get("SummonPets") and E.test_pet ~= nil and os.clock() - (E.pet_why_at or -100) >= 10 then
		E.pet_why_at = os.clock()
		task.spawn(function()
			local ok, why, it, element, monster = pcall(E.test_pet)
			E.pet_why = not ok and ("couldn't tell: " .. tostring(why)) or why
				or string.format("would summon from %s (%s) for %s", tostring(it and it.name), tostring(element), tostring(monster and monster.name))
		end)
	elseif not S.get("SummonPets") then
		E.pet_why = "Summon pets is off"
	end
	return { version = E.version, pet_why = E.pet_why, pet_mastery = tostring(S.get("PetMastery") or ""), pet_element = tostring(S.get("PetElement") or "auto"), no_mana_way = E.no_mana_way == true, no_comps = os.clock() - (E.no_comps_at or -1000) < 60, restarting = E.restarting == true, restart_said = (os.time() - (E.restart_at or -100) < 10) and E.restart_said or nil, stop_reason = (not E.running) and E.stop_reason or nil, mode = mode(), running = E.running == true, paused = E.paused == true, parked = E.parked == true, corpse = E.corpse ~= nil, recovered = t.recovered or 0, state = tostring(E.state),
		target = E.target and E.target.name or nil, kills = t.kills, looted = t.looted, kept = t.kept, kept_last = E.kept_last, deaths = t.deaths,
		why = E.why_stopped, why_not = E.bb_why, loot_off = E.loot_off_full == true, no_swap = os.clock() - (E.no_swap_at or -1000) < 60,
		following = following() and tostring(E.route.target) or nil }
end, BIGBROTHER)

-- A run already under way for an errand (a force buff, a trip) becomes a whole one.
local function whole_run()
	E.buff_only, E.trip_only, E.btrip_only = false, false, false
end

-- A setting set and saved.
local function keep(args)
	mode()
	-- Saved with what monitoring put by, not with what it switched off.
	local was = held
	if was ~= nil then
		for _, k in __acx.ipairs(MONITOR_OFF) do
			S.values[k] = was[k]
		end
	end
	local done, why = S.set(tostring(args.name), args.value)
	-- The sliders and the older switch say one thing: whether the kills come before the next fight.
	if args.name == "BBFight" or args.name == "BBLoot" then
		S.set("LootPriorityBoost", S.get("BBLoot") > S.get("BBFight"))
	elseif args.name == "LootPriorityBoost" and args.value ~= (S.get("BBLoot") > S.get("BBFight")) then
		S.set("BBLoot", args.value and math.min(10, S.get("BBFight") + 1) or math.max(0, S.get("BBFight") - 1))
		if args.value and S.get("BBLoot") <= S.get("BBFight") then
			S.set("BBFight", S.get("BBLoot") - 1)
		elseif not args.value and S.get("BBLoot") > S.get("BBFight") then
			S.set("BBLoot", S.get("BBFight"))
		end
	end
	if args.name == "Route" then
		E.route_edited, E.route_name = false, nil
	end
	if args.name == "Route" or args.name == "LootProfile" then
		local held_was = was
		E.later("reading " .. tostring(args.name), function()
			E.load_files()
			if held_was ~= nil and not following() then
				held_was.route = E.route
			end
		end)
	end
	if was ~= nil then
		for _, k in __acx.ipairs(MONITOR_OFF) do
			was[k] = S.values[k]
		end
		quiet()
	end
	if args.name == "EnableMeta" then
		E.bb_run_meta()
	end
	assert(done, tostring(why))
	refresh()
	return true
end
-- The meta runs while hunting, and only then.
function E.bb_run_meta()
	if S.get("EnableMeta") and mode() == "hunting" and E.bb_meta == nil then
		metas.start()
	else
		metas.stop()
	end
end
metas.held = function()
	return E.quest or E.errand
end
local DO = {}
-- The caster selected in the game, to fight and buff with.
function DO.wand()
	local it = game.selection()
	assert(it ~= nil and it.class == "WandStaffOrb", "select your wand in your pack first")
	keep({ name = "CasterWeapon", value = it.name })
	keep({ name = "BBCasterId", value = it.id })
	keep({ name = "Weapon", value = "" })
	E.forget_caster()
	local row = monsters.find(monsters.DEFAULT)
	if row ~= nil and (row.weapon or "") ~= "" then
		monsters.set(monsters.DEFAULT, { weapon = "" })
	end
	if #S.list("Weapons") > 0 then
		keep({ name = "Weapons", value = "" })
	end
	E.put_away = nil
	if E.running and not E.paused then
		task.spawn(E.arm)
	end
	return "fighting with " .. it.name
end
-- The melee or missile weapon selected in the game, to fight with (a melee or archer build; Big Brother's Hunt tab).
-- The wand kept is left as it is, for buffing and debuffing where you cast.
function DO.weapon_take()
	local it = game.selection()
	assert(it ~= nil and (it.class == "MeleeWeapon" or it.class == "MissileWeapon"),
		"select your melee weapon, bow, crossbow or atlatl in your pack first")
	local n = string.lower(it.name or "")
	assert(not (it.class == "MissileWeapon" and (n:find("arrow") or n:find("bolt") or n:find("quarrel") or n:find("dart"))),
		"that's ammunition: Use Selected Ammo takes it")
	keep({ name = "Weapon", value = it.name })
	local row = monsters.find(monsters.DEFAULT)
	if row ~= nil and (row.weapon or "") ~= "" then
		monsters.set(monsters.DEFAULT, { weapon = "" })
	end
	if #S.list("Weapons") > 0 then
		keep({ name = "Weapons", value = "" })
	end
	E.put_away = nil
	if E.running and not E.paused then
		task.spawn(E.arm)
	end
	return "fighting with " .. it.name
end
-- The arrows, bolts, quarrels or darts selected, readied for the missile weapon.
function DO.ammo_take()
	local it = game.selection()
	local n = string.lower(it and it.name or "")
	assert(it ~= nil and it.class == "MissileWeapon" and (n:find("arrow") or n:find("bolt") or n:find("quarrel") or n:find("dart")),
		"select your arrows, bolts, quarrels or darts in your pack first")
	keep({ name = "Ammo", value = it.name })
	return "readying " .. it.name
end
-- The shield (or offhand weapon) selected, held with a one-handed melee weapon.
function DO.offhand_take()
	local it = game.selection()
	assert(it ~= nil and (it.class == "Armor" or it.class == "MeleeWeapon"), "select your shield or offhand weapon in your pack first")
	keep({ name = "Offhand", value = it.name })
	return "holding " .. it.name .. " in your other hand"
end
-- A weapon for the monsters whose names have `monster` in them; or none of their own again.
function DO.weapon(args)
	local name = string.match(tostring(args.monster or ""), "^%s*(.-)%s*$")
	assert(#name >= 3 and name ~= monsters.DEFAULT, "type at least three letters of the monster's name")
	local row = monsters.find(name)
	if args.how == "remove" then
		if row ~= nil and row.bb then
			monsters.remove(name)
		elseif row ~= nil then
			monsters.set(name, { weapon = "", weapon_id = nil })
		end
		return name .. " is fought with your usual weapon"
	end
	assert(type(args.weapon) == "string" and args.weapon ~= "", "choose a weapon first")
	local fields = { weapon = args.weapon, weapon_id = tonumber(args.id) }
	if row == nil then
		-- Fought in every other way as the rest are.
		for k, v in pairs(monsters.find(monsters.DEFAULT) or {}) do
			if k ~= "name" and fields[k] == nil then
				fields[k] = v
			end
		end
		local debuffs = {}
		for k, v in pairs(type(fields.debuffs) == "table" and fields.debuffs or {}) do
			debuffs[k] = v
		end
		fields.debuffs, fields.bb, fields.part = debuffs, true, true
	end
	monsters.set(name, fields)
	return name .. " is fought with " .. args.weapon .. E.keep_usual(args.id)
end
-- The usual wand by name once some monster has a weapon of its own, or the one last taken up would stay for
-- everything: the wand held now (not `except`). Answers words to add.
function E.keep_usual(except)
	local usual = ""
	if S.get("CasterWeapon") == "" and S.get("Weapon") == "" and #S.list("Weapons") == 0 then
		for _, it in __acx.ipairs(game.inventory.items()) do
			if it.class == "WandStaffOrb" and it.wielder == game.player.id and it.id ~= except then
				keep({ name = "CasterWeapon", value = it.name })
				keep({ name = "BBCasterId", value = it.id })
				usual = "; everything else with " .. it.name
			end
		end
		if usual == "" then
			usual = ". Now select your usual wand and press Use Selected Wand, for everything else"
		end
	end
	return usual
end
-- A kill task's monsters (BigBrother's Lazy Mode): fought before any other, or no longer.
function DO.target(args)
	local name = string.match(tostring(args.monster or ""), "^%s*(.-)%s*$")
	assert(#name >= 3 and name ~= monsters.DEFAULT, "no monster named")
	local row = monsters.find(name)
	if not args.on then
		E.focus = nil
		if row ~= nil and row.bb_target then
			if row.bb and (row.weapon or "") == "" then
				monsters.remove(name)
			else
				monsters.set(name, { priority = row.bb_was or 1, bb_target = false, bb_was = false })
			end
		end
		return name .. " is fought as any other"
	end
	if row == nil then
		local fields = {}
		for k, v in pairs(monsters.find(monsters.DEFAULT) or {}) do
			if k ~= "name" then
				fields[k] = v
			end
		end
		local debuffs = {}
		for k, v in pairs(type(fields.debuffs) == "table" and fields.debuffs or {}) do
			debuffs[k] = v
		end
		fields.debuffs, fields.bb, fields.part, fields.priority, fields.bb_target = debuffs, true, true, 5, true
		-- (An egg doesn't fight back and dies in a hit or two: no debuffs cast on it first.)
		if string.find(string.lower(name), "%f[%a]egg$") then
			fields.debuffs, fields.exvuln = {}, "none"
		end
		monsters.set(name, fields)
	elseif not row.bb_target then
		monsters.set(name, { priority = 5, bb_target = true, bb_was = row.priority or 1 })
	end
	-- (`focus`: the others are left alone too, unless they come at you, while one of these is about.)
	E.focus = args.focus == true and name or nil
	E.focus_at = os.clock()
	return name .. " is fought first"
end
-- `at`: the spot to hunt at, from Big Brother (back from a callout): what Tank remembers of where it fell is dropped.
function DO.hunt(args)
	mode()
	-- A body still to go back for, put by while monitoring.
	if E.corpse == nil and S.get("RecoverCorpse") then
		E.load_corpse()
	end
	release()
	E.hunt, E.hunt_name = nil, nil
	-- (`errand`: a fight on Big Brother's way somewhere, not a place hunted at.)
	E.errand = type(args) == "table" and args.errand == true
	-- (`quest`: hunting for a quest's or a loop's step, where Big Brother took you.)
	E.quest = type(args) == "table" and args.quest == true
	-- (`stay`: at a daily's spot, with no route of its own.)
	E.stay = type(args) == "table" and args.stay == true
	-- (A meta is for your own hunting: it would walk off, or recall, in the middle of a quest.)
	if E.quest or E.errand then
		metas.stop()
	end
	-- (`fresh`: Lazy Mode has just brought you to a kill spot. A way back from before that isn't wanted either.)
	if E.errand or E.quest or (type(args) == "table" and args.fresh == true) then
		E.carry_on = nil
	end
	if E.running then
		whole_run()
		S.set("EnableCombat", true)
		E.resume("from Big Brother")
		-- (A pause for Big Brother ends here too: the meta isn't held back afterwards.)
		E.bb_meta = nil
		metas.start()
	else
		start()
		S.set("EnableCombat", true)
	end
	local at = type(args) == "table" and args.at or nil
	if type(at) == "table" and at.cell ~= nil then
		E.spot_is({ cell = at.cell, x = at.x, y = at.y, z = at.z })
	end
	return "hunting"
end
function DO.monitor()
	-- Monitoring goes nowhere, a body or not: hunting takes that up again.
	E.corpse = nil
	if E.running then
		E.bb_took()
		whole_run()
		hold()
		metas.stop()
		combat.stop()
		nav.stop()
		E.resume("from Big Brother")
	else
		release()
		S.load()
		E.load_files()
		hold()
		E.start()
	end
	return "monitoring"
end
-- Back for the body at `at`, from nearby: to it, fighting what comes near, and everything in it taken.
function DO.recover(args)
	local at = args.at
	assert(type(at) == "table" and at.cell ~= nil, "no place to go to")
	mode()
	if E.running then
		E.stop("to go back for the body")
	end
	release()
	S.load()
	E.load_files()
	-- No route to go off to, and nothing else looted; none of it saved.
	E.route, E.route_edited = nil, false
	E.hunt, E.hunt_name = nil, nil
	S.values.EnableCombat, S.values.EnableLooting, S.values.RecoverCorpse = true, false, true
	E.start()
	E.set_corpse({ at = at, died = os.time(), name = "Corpse of " .. tostring(game.player.name), deaths = 0 })
	return "going back for your body"
end
function DO.stop()
	-- (Stopped: a way back from an earlier death isn't taken up by the next start, wherever that is.)
	E.carry_on, E.after_death, E.quest = nil, nil, false
	E.stop("stopped from Big Brother")
	mode()
	return "stopped"
end
-- A run for a body (Big Brother's callouts): no stopping to heal while it's paused for that, until told otherwise or
-- `secs` have gone.
function DO.no_heals(args)
	E.no_heals_till = args.on == true and os.clock() + (tonumber(args.secs) or 180) or nil
	return args.on == true and "no heals while Big Brother runs" or "healing as usual"
end
-- Buffs: `all` casts every one again; otherwise those missing or under five minutes.
function DO.buff(args)
	assert(S.get("EnableBuffing"), "buffing is switched off")
	buffs.forget_levels()
	buffs.start_force()
	if not args.all then
		buffs.force.margin = 300
	end
	if not E.running then
		start({ buff_only = true })
	else
		E.resume("to buff")
	end
	return args.all and "casting every buff" or "casting the buffs you need"
end
-- What to do with a full pack this once, in place of OnFullPack, until there is room again (Big Brother, when
-- your mules were full).
function DO.full_once(args)
	E.full_once = args.choice
	return "with a full pack: " .. tostring(args.choice) .. ", until there is room"
end
function DO.cancel_buff()
	local was = buffs.forcing()
	buffs.cancel_force()
	if E.running and E.buff_only then
		E.stop("the buffs were cancelled")
	end
	return was
end
function DO.loot()
	return loot_container()
end
function DO.follow(args)
	mode()
	local line = E.follow(args.name)
	assert(following(), line)
	if held ~= nil then
		S.values.EnableNav = true
	elseif E.running then
		keep({ name = "EnableNav", value = true })
	else
		DO.monitor()
	end
	if args.hunt then
		DO.hunt()
		return line .. " and hunting"
	end
	return line
end
function DO.unfollow()
	mode()
	if following() then
		E.route_edited, E.route_name, E.route = false, nil, nil
		E.load_files()
		if held ~= nil then
			held.route = E.route
			quiet()
		end
		nav.stop()
	end
	return "not following"
end
-- A change to the route (see routes.edit), with Tank stopped: `verb` and its words, or `record`.
function DO.route(args)
	mode()
	assert(not E.running, "stop hunting or monitoring before changing a route")
	if args.verb == "record" then
		if args.on and (E.route == nil or E.route.kind == "follow") then
			routes.edit(E, "new", { "", "", "circular" })
		end
		window.recording, window.recorded_at = args.on == true, nil
		return window.recording and "recording: walk the route" or "recording stopped"
	elseif args.verb == "undo" then
		return E.route ~= nil and E.route.points ~= nil and routes.remove(E, #E.route.points) or "no route"
	end
	local line = routes.edit(E, args.verb, { "", "", args.word })
	if args.verb == "save" and not E.route_edited and E.route_name ~= nil then
		window.recording = false
		keep({ name = "Route", value = E.route_name })
	end
	return line or "nothing done"
end
-- Every partial stack of one name merged (as AutoStack, all at once): one merge each 0.4 s, in a task.
local stacking = false
function DO.stack()
	if stacking then
		return "already stacking"
	end
	stacking = true
	task.spawn(function()
		local found, pack = pcall(require, "pack")
		local n = 0
		for _ = 1, found and 80 or 0 do
			local ok, line = pcall(pack.stack_step)
			if not ok or line == nil or not string.find(line, "^stacked") then
				if ok and line ~= nil then
					E.logk("Misc", "%s", line)
				end
				break
			end
			n = n + 1
			task.sleep(400)
		end
		stacking = false
		if n > 0 then
			E.logk("Misc", "stacked: %d merges", n)
		end
	end)
	return "stacking"
end
-- What starts a run (settings and files read, the meta checked, the first look round) is more than a service
-- answer may take: it is done in a task of its own, a frame later, where the time budget layer can pause it.
local LATER = { hunt = "hunting", monitor = "monitoring", recover = "going back for your body" }
-- Tank's own version, from its plugin.toml, for Big Brother's /plugin reload.
do
	local ok, toml = pcall(files.package, "plugin.toml")
	E.version = ok and type(toml) == "string" and string.match(toml, 'version%s*=%s*"([^"]+)"') or nil
end
-- A run Pyreal keeps cutting off goes back to monitoring: heals and buffs, no fights.
E.on_give_up = function()
	whole_run()
	hold()
	metas.stop()
	E.start()
end
function E.later(what, fn)
	task.spawn(function()
		task.sleep(0)
		local ok, err = pcall(fn)
		if not ok then
			if E.note ~= nil then
				E.note("%s: %s", what, tostring(err))
			else
				print("[Tank] " .. what .. ": " .. tostring(err))
			end
		end
		pcall(refresh)
	end)
end
services.offer("bb_do", function(args)
	local fn = DO[args.what]
	assert(fn ~= nil, "Tank has no " .. tostring(args.what))
	if LATER[args.what] ~= nil then
		E.later("Big Brother's " .. tostring(args.what), function() fn(args) end)
		return LATER[args.what]
	end
	local said = fn(args)
	refresh()
	return said
end, BIGBROTHER)

-- Settings, read and kept: the named ones, the files to choose from and the default debuffs.
local function listed(dir, ext)
	local out, seen = { "" }, {}
	for _, list in __acx.ipairs({ files.data_list(), files.package_list() }) do
		for _, f in __acx.ipairs(list) do
			local name = string.match(folded(f), "^" .. dir .. "/(.+)$")
			if name ~= nil and string.lower(string.sub(name, -4)) == ext and not seen[name] then
				seen[name] = true
				table.insert(out, name)
			end
		end
	end
	return out
end
services.offer("bb_settings", function(args)
	mode()
	local values = {}
	for _, name in __acx.ipairs(args.names) do
		local v = S.get(name)
		if held ~= nil and held[name] ~= nil then
			v = held[name]
		end
		values[name] = v
	end
	local row = monsters.find(monsters.DEFAULT)
	local caster = E.mage_caster()
	local weapon = #S.list("Weapons") > 0 and "the best of " .. S.get("Weapons")
		or S.get("Weapon") ~= "" and S.get("Weapon") or caster and caster.name or E.put_away or "what you hold"
	local route = held ~= nil and not following() and held.route or E.route
	local words = "No route: hunts where you stand"
	if route ~= nil and route.kind == "follow" then
		words = "Following " .. tostring(route.target)
	elseif route ~= nil then
		words = string.format("%s route, %d waypoints%s%s", tostring(route.kind), #(route.points or {}),
			E.route_edited and ", not saved" or "", window.recording and ", RECORDING" or "")
	end
	return { route = words, recording = window.recording == true, weapon = weapon, values = values, profiles = listed("profiles", ".utl"), routes = listed("routes", ".nav"),
		debuffs = row and row.debuffs or {} }
end, BIGBROTHER)
services.offer("bb_set", keep, BIGBROTHER)
-- The monsters with a weapon of their own.
services.offer("bb_weapons", function()
	local out = {}
	for _, r in __acx.ipairs(monsters.rows()) do
		if r.name ~= monsters.DEFAULT and (r.weapon or "") ~= "" then
			table.insert(out, { monster = r.name, weapon = r.weapon, id = r.weapon_id })
		end
	end
	return out
end, BIGBROTHER)
-- The monster list (VTank's, as Tank's Monsters page shows it): every row, the default first.
services.offer("bb_monsters", function()
	local out = {}
	for _, r in __acx.ipairs(monsters.rows()) do
		local d = {}
		for k, on in pairs(r.debuffs or {}) do
			d[k] = on == true
		end
		table.insert(out, { name = r.name, default = r.name == monsters.DEFAULT, priority = r.priority or 1,
			attack = r.attack ~= false, ring = r.ring == true, streak = r.streak == true, damage = r.damage or "auto",
			weapon = r.weapon or "", id = r.weapon_id, exvuln = r.exvuln or "none", petdmg = r.petdmg or "pauto", debuffs = d, task = r.bb_target == true })
	end
	return out
end, BIGBROTHER)
-- A row of the monster list set (made, after the default's way, when new), or taken out.
services.offer("bb_monster", function(args)
	local name = string.match(tostring(args.name or ""), "^%s*(.-)%s*$")
	if args.remove then
		assert(name ~= monsters.DEFAULT, "everything else can't be taken out")
		assert(monsters.remove(name), "no row for " .. name)
		return name .. " is fought as everything else"
	end
	assert(name == monsters.DEFAULT or #name >= 3, "type at least three letters of the monster's name")
	-- Only what the player changed is sent: a new row is fought as everything else in every other way (and
	-- follows its debuffs, the Hunt tab's Cast on every monster first, until its own are set).
	local f = type(args.fields) == "table" and args.fields or {}
	local fields = {}
	local new = monsters.find(name) == nil
	if new then
		for k, v in pairs(monsters.find(monsters.DEFAULT) or {}) do
			if k ~= "name" then
				fields[k] = v
			end
		end
		local d = {}
		for k, v in pairs(type(fields.debuffs) == "table" and fields.debuffs or {}) do
			d[k] = v
		end
		fields.debuffs, fields.bb, fields.part = d, name ~= monsters.DEFAULT, true
	end
	local pr = tonumber(f.priority)
	if pr ~= nil then
		fields.priority = math.max(-1, math.min(5, math.floor(pr)))
	end
	for _, k in __acx.ipairs({ "attack", "ring", "streak" }) do
		if f[k] ~= nil then
			fields[k] = f[k] == true
		end
	end
	if type(f.damage) == "string" then
		fields.damage = string.lower(f.damage)
	end
	if type(f.exvuln) == "string" then
		fields.exvuln = string.lower(f.exvuln)
	end
	if type(f.petdmg) == "string" then
		fields.petdmg = string.lower(f.petdmg)
	end
	if type(f.weapon) == "string" then
		fields.weapon, fields.weapon_id = f.weapon, f.weapon ~= "" and tonumber(f.id) or nil
	end
	if type(f.debuffs) == "table" then
		local d = {}
		for k, on in pairs(f.debuffs) do
			if k == "vuln" or spells.DEBUFFS[k] ~= nil then
				d[k] = on == true
			end
		end
		fields.debuffs = d
		-- Its own debuffs now: no longer following everything else's.
		fields.bb = false
	end
	monsters.set(name, fields)
	local more = ""
	if (fields.weapon or "") ~= "" and name ~= monsters.DEFAULT then
		more = E.keep_usual(fields.weapon_id)
	end
	refresh()
	return (name == monsters.DEFAULT and "everything else" or name) .. " saved" .. more
end, BIGBROTHER)
-- The loot file, changed (bbloot.lua).
do
	local bbloot = require("bbloot")
	bbloot.E, bbloot.S, bbloot.keep = E, S, keep
	services.offer("bb_loot_info", bbloot.info, BIGBROTHER)
	services.offer("bb_loot", bbloot.act, BIGBROTHER)
	-- For Big Brother's Collect Logs: the last of the log and the errors, and the whole kept log written to Tank's
	-- own data folder (over some frames).
	-- (The lines since line number `since`, for Big Brother's long log. Writes nothing.)
	services.offer("bb_lines", function(args)
		local all, n = E.log or {}, E.log_n or 0
		local fresh = math.min(#all, math.max(0, n - (tonumber(type(args) == "table" and args.since) or 0)), 300)
		local out = {}
		for i = #all - fresh + 1, #all do
			out[#out + 1] = string.sub(tostring(all[i]), 1, 180)
		end
		return { lines = out, at = n }
	end, BIGBROTHER)
	services.offer("bb_log", function(args)
		local n = math.min(tonumber(type(args) == "table" and args.lines) or 200, 300)
		local log, all = {}, E.log or {}
		for i = math.max(1, #all - n + 1), #all do
			log[#log + 1] = string.sub(tostring(all[i]), 1, 220)
		end
		local who = string.gsub(tostring(game.player.name), "[^%w]", "")
		local file = "tank-log-" .. who .. ".txt"
		task.spawn(function()
			pcall(function()
				if E.save_log then
					E.save_log()
				end
				__acx.sleep(0)
				local kept = store.character.tank_log or {}
				__acx.sleep(0)
				files.save_data(file, table.concat(kept, "\n") .. "\n")
			end)
		end)
		return { log = log, errors = E.err_lines or {}, state = tostring(E.state), running = E.running == true, paused = E.paused == true,
			profile = S.get("LootProfile"), route = S.get("Route"), meta = S.get("Meta"), file = file }
	end, BIGBROTHER)
end
-- The metas, and the editor of the one in use (bbmeta.lua).
do
	local bbmeta = require("bbmeta")
	bbmeta.E, bbmeta.S, bbmeta.keep, bbmeta.run = E, S, keep, E.bb_run_meta
	services.offer("bb_metas", bbmeta.info, BIGBROTHER)
	-- The nav routes, for Big Brother's Share: their names; one read, or a new one written, a piece at a time (an answer
	-- is at most 64 KiB). One that's there already is never written over.
	local writing = nil
	services.offer("bb_routes", function(args)
		args = type(args) == "table" and args or {}
		if args.read ~= nil then
			local text = E.read_file("routes", tostring(args.read))
			if text == nil then
				error("no route by that name", 0)
			end
			local from = math.max(1, tonumber(args.from) or 1)
			return { text = string.sub(text, from, from + math.min(tonumber(args.n) or 20000, 24000) - 1), size = #text }
		elseif args.write ~= nil then
			local name = tostring(args.write)
			if string.find(name, "[/\\:%c]") or string.find(name, "^%.") or not string.find(string.lower(name), "%.nav$") then
				error("not a route's name", 0)
			end
			if args.first then
				if E.read_file("routes", name) ~= nil then
					error("there's a route by that name already", 0)
				end
				writing = { name = name, parts = {} }
			elseif writing == nil or writing.name ~= name then
				error("begin at the first piece", 0)
			end
			writing.parts[#writing.parts + 1] = tostring(args.text or "")
			if args.last then
				local text = table.concat(writing.parts)
				writing = nil
				local ok, route = pcall(require("dereth.nav").load, text)
				if not ok or route == nil then
					error("it doesn't read as a route: " .. tostring(route), 0)
				end
				files.save_data("routes/" .. name, text)
			end
			return { ok = true }
		end
		return { routes = listed("routes", ".nav") }
	end, BIGBROTHER)
	services.offer("bb_meta_edit", bbmeta.edit, BIGBROTHER)
	DO.meta = bbmeta.act
end
-- Helping fellows: the vitals not helped with, each fellow's own marks, and how near to follow.
services.offer("bb_fellows", function(args)
	local fellows = require("fellows")
	fellows.off, fellows.marks = args.off or {}, args.marks or {}
	E.follow_reach = args.reach
	return true
end, BIGBROTHER)
-- The buffs, as they stand (reckoned afresh between calls, a little at a time).
local reporting = false
services.offer("bb_buffs", function()
	if not reporting and os.clock() - buffs.report.at >= 2 then
		reporting = true
		task.spawn(function()
			local ok, err = pcall(buffs.make_report)
			reporting = false
			if not ok then
				buffs.report.at = os.clock()
				E.note("buff report: %s", tostring(err))
			end
		end)
	end
	return { rows = buffs.report.rows, forcing = buffs.forcing(), casting = buffs.report.casting, read = buffs.report.at >= 0 }
end, BIGBROTHER)
-- How levels are chosen.
services.offer("bb_buff_opts", function(args)
	buffs.opts = { trust = args.trust == true, wheels = args.wheels == true, tries = math.max(1, math.floor(tonumber(args.tries) or 3)) }
	return true
end, BIGBROTHER)
-- A buff left out (`never`), put back (`cast`), added to the set (`add`) or taken off it (`remove`).
local function without(list, name)
	local out = {}
	for _, n in __acx.ipairs(list) do
		if string.lower(n) ~= string.lower(name) then
			table.insert(out, n)
		end
	end
	return out
end
local function put_list(setting, name, on)
	local list = without(S.list(setting), name)
	if on then
		table.insert(list, name)
	end
	keep({ name = setting, value = table.concat(list, ", ") })
end
-- A protection or bane family: its element letter, and which of the profile's sets ("Prots" or "Banes") has it.
local function element_of(family)
	for _, which in __acx.ipairs({ "Prots", "Banes" }) do
		for letter, f in pairs(which == "Prots" and buffs.PROTS or buffs.BANES) do
			if string.lower(f) == string.lower(family) then
				return letter, which
			end
		end
	end
	return nil
end
-- Turns an element of the profile's protections or banes on or off.
local function set_element(which, letter, on)
	local now, out = buffs.profile_letters(which), ""
	for _, l in __acx.ipairs({ "S", "P", "B", "F", "C", "A", "L" }) do
		local want = string.find(now, l, 1, true) ~= nil
		if l == letter then
			want = on
		end
		out = out .. (want and l or "")
	end
	keep({ name = "BuffProfile_" .. which, value = "Custom" })
	keep({ name = "BuffProfile-" .. which, value = out })
end
function DO.buff_edit(args)
	local f = string.match(tostring(args.family or ""), "^%s*(.-)%s*$")
	assert(f ~= "" and not string.find(f, ",", 1, true), "name the buff first (Leadership Mastery Self, say)")
	-- Protections and banes are cast by element (the Protections and Armor banes ticks), not from the list of
	-- buffs: adding, casting or taking off one ticks or unticks its element. (BigBrother.)
	local fam = spells.family_of(f) or f
	local letter, which = element_of(fam)
	if letter ~= nil then
		fam = (which == "Prots" and buffs.PROTS or buffs.BANES)[letter]
	end
	if letter ~= nil and args.how ~= "never" then
		local on = args.how ~= "remove"
		set_element(which, letter, on)
		put_list("ExcludedBuffs", fam, false)
		put_list("AddedBuffs", fam, false)
		put_list("BuffSpells", fam, false)
		buffs.want_settings()
		task.spawn(spells.refresh, true)
		buffs.report.at = -100
		local kind = which == "Prots" and "Protections" or "Armor banes"
		return string.format("%s %s (%s, under %s)", fam, on and "is cast now" or "is no longer cast",
			on and "its element is ticked" or "its element is unticked", kind)
	end
	if args.how == "never" then
		put_list("ExcludedBuffs", f, true)
	elseif args.how == "cast" then
		put_list("ExcludedBuffs", f, false)
	elseif args.how == "remove" then
		put_list("AddedBuffs", f, false)
		put_list("BuffSpells", f, false)
	elseif args.how == "add" then
		f = spells.family_of(f) or f
		put_list("ExcludedBuffs", f, false)
		put_list(#S.list("BuffSpells") > 0 and "BuffSpells" or "AddedBuffs", f, true)
		buffs.want_settings()
		task.spawn(spells.refresh, true)
	end
	buffs.report.at = -100
	return args.how == "never" and f .. " is never cast" or args.how == "add" and "also casting " .. f or args.how == "remove" and f .. " taken off" or "casting " .. f .. " again"
end
-- The item selected in the game, never buffed.
function DO.no_buff()
	local it = game.selection()
	assert(it ~= nil and it.name ~= nil, "select the item in your pack first")
	put_list("NoBuffItems", it.name, true)
	return it.name .. " is never buffed"
end
function DO.buffbot_set()
	return bb.set_buffbot(game.selection())
end
function DO.buffbot_go()
	return E.buffbot_go("from Big Brother")
end
-- Where the last body Tank knows of lies, or nil: it notes each death.
services.offer("bb_body", function()
	local c = E.corpse or store.character.tank_corpse
	return c ~= nil and { at = c.at, died = c.died } or nil
end, BIGBROTHER)
-- Several settings at once: a buff profile.
services.offer("bb_set_many", function(args)
	local last = nil
	for name, value in pairs(args.values) do
		if S.defaults[name] ~= nil and type(value) == type(S.defaults[name]) then
			S.set(name, value, false)
			last = name
		end
	end
	if last ~= nil then
		keep({ name = last, value = S.get(last) })
	end
	buffs.forget_levels()
	buffs.want_settings()
	task.spawn(spells.refresh, true)
	buffs.report.at = -100
	return true
end, BIGBROTHER)
services.offer("bb_families", function(args)
	assert(spells.ready(), "the spell book is not read yet")
	return buffs.families(args.names)
end, BIGBROTHER)
services.offer("bb_debuff", function(args)
	assert(args.name == "vuln" or spells.DEBUFFS[args.name] ~= nil, "no debuff " .. tostring(args.name))
	local row = monsters.find(monsters.DEFAULT)
	local d = row and row.debuffs or {}
	d[args.name] = args.on == true
	monsters.set(monsters.DEFAULT, { debuffs = d })
	-- Those with a weapon of their own are debuffed as the rest are.
	for _, r in __acx.ipairs(monsters.rows()) do
		if r.bb then
			local own = r.debuffs or {}
			own[args.name] = args.on == true
			monsters.set(r.name, { debuffs = own })
		end
	end
	return true
end, BIGBROTHER)

-- What changed the files or the run's state shows in the window.
E.on_files = function()
	window.build(E)
	refresh()
end

-- The character's settings come with it; the macro starts by itself if told to.
on_guarded("context.begin", function()
	monsters.forget()
	E.forget_kept_log()
	S.load()
	E.load_corpse()
	E.load_files()
	window.build(E)
	refresh()
	if S.get("StartOnLogin") then
		-- A moment in, so what other plugins type at login is done first.
		task.after(10000, function()
			if not E.running then
				E.note("starting by itself (StartOnLogin)")
				start()
			end
		end)
	end
end)

on_guarded("context.end", function()
	E.stop("left the world")
end)

on_guarded("world.object_created", function(e)
	if E.running then
		E.object_created(e.id)
	end
end)

-- An object gone: a kill counted while running, and a ghost forgotten whenever.
on_guarded("world.object_removed", function(e)
	E.object_removed(e.id)
end)

-- The Tank in the player's other clients: a fellow of its own on this machine (PeerFellow).
on_guarded("peers.message", function(e)
	fellows.heard(e)
end)

-- Tells to the character: VTank's fellowship commands, with AutoFellowManagement; the buffbot's
-- answers while the macro waits on it; and what the game says of a corpse a death left.
-- Big Brother suspended by Pyreal: reloaded after a moment, at most 3 times in 10 minutes.
local BB_ID = "com.cyberchrist.bigbrother"
local reloads = {}
local function watch_bb(text)
	if not S.get("BBWatchdog") or not string.find(text, BB_ID .. " was suspended", 1, true) then
		return
	end
	local now = os.time()
	local recent = {}
	for _, t in __acx.ipairs(reloads) do
		if now - t < 600 then
			recent[#recent + 1] = t
		end
	end
	reloads = recent
	if #reloads >= 3 then
		print("[Tank] Big Brother was suspended again: reloaded 3 times in 10 minutes already, so not this time. Type /plugin reload " .. BB_ID .. " when you're ready.")
		return
	end
	reloads[#reloads + 1] = now
	task.spawn(function()
		task.sleep(3000)
		print("[Tank] Big Brother was suspended by Pyreal: reloading it.")
		pcall(chat.command, "/plugin reload " .. BB_ID)
	end)
end
on_guarded("chat.line", function(e)
	watch_bb(tostring(e.text or ""))
	fellows.chat_line(e)
	bb.chat_line(e, fellows.parse_tell)
	E.corpse_line(tostring(e.text or ""))
	E.slap_heard(e.text, e.kind)
	require("pets").heard(e.text)
	if e.kind ~= "tell" and e.kind ~= "speech" then
		recharge.heard(e.text)
	end
end)

on_guarded("character.death", function()
	if E.running then
		E.died()
	end
end)

-- A hunting place as typed: map coordinates, a cell, a known portal's destination, a recall's.
local function hunting_place(words)
	local rest = table.concat(words, " ", 2)
	local ns, nsh, ew, ewh = string.match(rest, "^([%d%.]+)%s*([NnSs])[,%s]*([%d%.]+)%s*([EeWw])$")
	if ns ~= nil then
		local n = tonumber(ns) * ((nsh == "S" or nsh == "s") and -1 or 1)
		local e = tonumber(ew) * ((ewh == "W" or ewh == "w") and -1 or 1)
		return { ns = n, ew = e }
	end
	local cell = string.match(rest, "^0[xX](%x+)$")
	if cell ~= nil then
		return { cell = tonumber(cell, 16) }
	end
	local portal = string.match(rest, "^portal%s+(.+)$")
	if portal ~= nil then
		return { portal = portal }
	end
	if rest == "lifestone" or rest == "marketplace" then
		return { recall = rest }
	end
	return nil
end

-- The Tank goes hunting: travel to `place`, then run the macro there.
local function hunt(place, name)
	E.hunt, E.hunt_name = place, name
	-- A run under way travels there at its next step (a meta's line, say); else the run starts
	-- by traveling there.
	E.hunt_due = E.running
	start()
	chat.print("[Tank] Hunting at " .. name .. ".")
end

-- Travel to `place` by a journey, the macro stopped: a run's last step (a meta's leaving of a
-- dungeon), or the player's. The journey is the client's, through portals and by recalls, or by
-- handing a token back where a person sends the character on (asked first).
local function go(place, name)
	if E.running then
		E.stop("going to " .. name)
	end
	E.note("going to %s", name)
	task.spawn(function()
		local ok, r = E.travel(place, "to " .. name)
		E.note(ok and "arrived at %s" or "did not get to %s: %s", name, tostring(r))
		E.save_log()
		refresh()
	end)
end

-- A quest step (see quest.lua), finished before what typed it goes on when it can wait (a route's
-- chat waypoint), else in a task of its own.
local function quest_step(step)
	local function run()
		local ok, line = quest.run(E, step)
		E.note("%s", line)
		chat.print("[Tank] " .. line)
		return ok
	end
	if coroutine.isyieldable() then
		return run()
	end
	task.spawn(run)
	return true
end

-- The vendor trip, now: within the run, or a run for it alone. Answers the line to tell.
local function vendor_go(why)
	local line = E.vendor_trip(why)
	if E.trip ~= nil and not E.running then
		start({ trip_only = true })
	end
	return line
end

-- The buffbot trip, now: within the run, or a run for it alone. Answers the line to tell.
local function buffbot_go(why)
	local line = bb.start(why)
	if E.btrip ~= nil and not E.running then
		start({ btrip_only = true })
	end
	return line
end
E.buffbot_go = buffbot_go

-- Trade with the open vendor by profile, now.
local function trade_now()
	if vendor.info() == nil then
		return "no vendor's wares are open"
	end
	task.spawn(function()
		vendors.trade(E, E.note)
		refresh()
	end)
	return "selling and buying"
end

-- One jump now, as the route's jump waypoint would make it.
local function jump_now(j)
	task.spawn(function()
		local ok, why = __acx.pawait(nav.jump({ heading = j.heading, walk = j.shift, ms = j.ms, direction = j.direction }))
		E.note(ok and "jumped" or "jump: %s", tostring(why))
	end)
end

-- Follow a character, as VTank's MiniRemote FC follows the selected one: the macro's route
-- becomes a follow route of it (or of the character named, near or not). Answers the line to
-- tell.
local function follow(name)
	local who = nil
	if name ~= nil and name ~= "" then
		who = E.character_named(name) or { name = name, id = 0 }
	else
		local why
		who, why = routes.selected_character()
		if who == nil then
			return why
		end
	end
	E.set_route(routes.new("follow", who), "made in the game")
	E.route_edited, E.route_name = true, nil
	return "following " .. tostring(who.name) .. (E.running and "" or " once the macro runs")
end
E.follow = follow

-- Read a VTank settings profile from the data folder; answers the line to tell.
local function import_settings(name)
	local text = files.data(name) or files.data("profiles/" .. name)
	if text == nil then
		return "No " .. name .. " in the data folder."
	end
	local ok, line = pcall(profile.import, text)
	E.load_files()
	return ok and line or ("could not read " .. name .. ": " .. tostring(line))
end

-- Save the settings, the monster list, the items, consumables and buffs as a VTank settings
-- profile, in a task (the spell book read first where it has not been); `tell` hears the line
-- to tell.
local function export_settings(name, tell)
	if not string.find(string.lower(name), "%.usd$") then
		name = name .. ".usd"
	end
	task.spawn(function()
		local ok, why = pcall(function()
			return files.save_data(name, profile.export())
		end)
		tell(ok and ("Saved " .. name .. ".") or ("Could not save " .. name .. ": " .. tostring(why)))
		window.build(E)
		refresh()
	end)
end

on_guarded("ui.clicked", function(e)
	if e.window == "remote" then
		-- VTank's remote control: F, CF and FC.
		if e.id == "F" then
			E.force_buff()
		elseif e.id == "CF" then
			E.note("%s", buffs.cancel_force())
		elseif e.id == "FC" then
			E.note("route: %s", follow(nil))
			window.build(E)
		end
		refresh()
		return
	end
	if e.window ~= "main" then
		return
	end
	local win = window.win
	if e.id == "loot_container" then
		E.note("%s", loot_container())
	elseif e.id == "start" then
		E.hunt, E.hunt_name = nil, nil
		start()
	elseif e.id == "stop" then
		E.stop("stopped by you")
	elseif e.id == "pause" then
		E.pause("by you")
	elseif e.id == "forcebuff" then
		E.force_buff()
	elseif e.id == "cancelforcebuff" then
		E.note("%s", buffs.cancel_force())
	elseif e.id == "vendor_set" then
		E.note("%s", vendors.set_vendor(game.selection()))
		window.build(E)
	elseif e.id == "vendor_go" then
		E.note("%s", vendor_go("by you"))
	elseif e.id == "vendor_trade" then
		E.note("%s", trade_now())
	elseif e.id == "buffbot_set" then
		E.note("%s", bb.set_buffbot(game.selection()))
		window.build(E)
	elseif e.id == "buffbot_go" then
		E.note("%s", buffbot_go("by you"))
	elseif e.id == "hunt" or e.id == "go" then
		local text = win:get("hunt_at").value or ""
		local place = hunting_place({ "hunt", text })
		if place == nil then
			E.note("%s where? 42.2N 33.8E, 0x019E0140, portal <name>, lifestone or marketplace", e.id)
		elseif e.id == "go" then
			go(place, text)
		else
			hunt(place, text)
		end
	elseif string.sub(e.id or "", 1, 4) == "use:" then
		local line = window.use_selected(string.sub(e.id, 5))
		if line ~= nil then
			E.note("%s", line)
			window.build(E)
		end
	elseif e.id == "r_load_go" then
		local name = win:get("r_load").value or ""
		S.set("Route", name)
		E.route_edited = false
		E.route_name = nil
		E.load_files()
		window.build(E)
	elseif e.id == "import" then
		local name = win:get("import_file").value or ""
		if name ~= "" then
			E.note("%s", import_settings(name))
			window.build(E)
		end
	elseif e.id == "export" then
		local name = win:get("export_name").value or ""
		if name ~= "" then
			export_settings(name, function(line)
				E.note("%s", line)
			end)
		end
	else
		window.rebuild, window.files_changed, window.jump_now, window.vt = false, false, nil, nil
		window.quest = nil
		local was_meta = S.get("Meta")
		local line = window.clicked(E, e)
		if line ~= nil then
			E.note("%s", line)
		end
		-- A quest step's button does it now, as the player's /tank line does.
		if window.quest ~= nil then
			metas.command(window.quest)
		end
		-- A control that stands for one of VTank's commands runs it, as `/tank vt` does.
		if window.vt ~= nil then
			metas.command(window.vt)
		end
		if window.files_changed then
			E.load_files()
		end
		-- A new meta made: the meta the settings name now.
		if S.get("Meta") ~= was_meta then
			E.load_files()
		end
		if window.jump_now ~= nil then
			jump_now(window.jump_now)
		end
		if window.rebuild then
			window.build(E)
		else
			window.refresh_route(E)
		end
	end
	refresh()
end)

-- A setting changed in the window: kept, and the files it names read again.
on_guarded("ui.changed", function(e)
	if e.window == "remote" then
		-- VTank's remote control: C (follow around corners) and the target lock.
		local name = ({ C = "FollowAroundCorners", lock = "TargetLock" })[e.id]
		if name ~= nil then
			S.set(name, e.value == true)
			E.note("%s %s", name, e.value == true and "on" or "off")
			window.build(E)
		end
		return
	end
	if e.window ~= "main" then
		return
	end
	-- The meta editor's fields: the rule they hold follows (the window built again for a kind).
	window.rebuild, window.note = false, nil
	if window.meta_changed(e) then
		if window.note ~= nil then
			E.note("meta: %s", window.note)
		end
		if window.rebuild then
			window.build(E)
		end
		return
	end
	if e.id == "r_record" then
		window.recording = e.value == true
		window.recorded_at = nil
		E.note(window.recording and "route: recording while walking" or "route: recording stopped")
		window.refresh_route(E)
		return
	end
	-- A log type switched on or off, as VTank's /vt log <type> on|off.
	local kind = string.match(e.id or "", "^log:(.+)$")
	if kind ~= nil then
		metas.command("/vt log " .. kind .. (e.value == true and " on" or " off"))
		return
	end
	local name = window.changed(e)
	-- The remote control shown or hidden, and its switches kept with the settings they show.
	if name == "MiniRemote" or name == "FollowAroundCorners" or name == "TargetLock" then
		window.build_remote()
	end
	if name == "Route" or name == "LootProfile" or name == "Meta" then
		if name == "Route" then
			E.route_edited = false
			E.route_name = nil
		end
		E.load_files()
		-- A meta read: its states to set in the window.
		if name == "Meta" then
			window.build(E)
		end
		refresh()
	end
end)

-- The spell book read for the Buffs page's list, a page a frame, once.
local reading_book = false
local function read_book()
	if spells.ready() or reading_book then
		return
	end
	reading_book = true
	task.spawn(function()
		buffs.want_settings()
		pcall(spells.refresh, true)
		reading_book = false
		window.build(E)
	end)
end

-- The remote control opens with the window, while MiniRemote is on: a window opens only when the
-- player asks.
on_guarded("ui.opened", function(e)
	if e.window == "main" then
		window.build_remote()
	end
end)

on_guarded("ui.selected", function(e)
	if e.window ~= "main" then
		return
	end
	if e.id == "pages" then
		if e.rows and e.rows[1] == window.BUFFS_PAGE then
			read_book()
		end
		refresh()
	else
		window.rebuild = false
		window.selected(E, e)
		if window.rebuild then
			window.build(E)
		end
		refresh()
	end
end)

-- Recording a route while walking: a point each time the character has gone RouteRecordMetres
-- from the last one the recorder added.
task.every(250, function()
	if not window.recording then
		return
	end
	local x, y = E.global_of(game.player.position)
	if x == nil then
		return
	end
	local last = window.recorded_at
	if last ~= nil and math.sqrt((x - last[1]) ^ 2 + (y - last[2]) ^ 2) < S.get("RouteRecordMetres") then
		return
	end
	window.recorded_at = { x, y }
	E.note("%s", "route: " .. routes.add_point_here(E))
	window.refresh_route(E)
end)

-- With ManaChargesWhenOff, worn items are kept filled from stones and charges while the macro is
-- stopped too (VTank's option), once a minute.
task.every(60000, function()
	if not E.running and S.get("ManaChargesWhenOff") and E.can("craft") then
		task.spawn(function()
			local ok, line = recharge.refill_worn()
			if line ~= nil then
				E.note("%s", line)
			end
		end)
	end
end)

-- A heartbeat in the log: vitals and the tally once a minute while running.
task.every(60000, function()
	if E.running then
		E.note("%s: %s", E.state, E.tally_text())
	end
	refresh()
	E.save_log()
end)

local function tank_command(args, words)
	local w = words[1]
	if w == "start" then
		E.hunt, E.hunt_name = nil, nil
		start()
		chat.print("[Tank] Started.")
	elseif (w == "hunt" or w == "go") and words[2] ~= nil then
		local place = hunting_place(words)
		if place == nil then
			chat.print("[Tank] /tank " .. w .. " 42.2N 33.8E | 0x019E0140 | portal <name> | lifestone | marketplace")
		elseif w == "go" then
			-- Its notes show in the window; the window is not built again for it.
			go(place, table.concat(words, " ", 2))
			return
		else
			hunt(place, table.concat(words, " ", 2))
		end
	elseif quest.parse(words) ~= nil then
		-- As for a journey: the step's note is all it changes in the window, and the window is
		-- not built again in the moment the step ends, which would make that moment long.
		quest_step(quest.parse(words))
		return
	elseif w == "stop" then
		E.stop("stopped by you")
		chat.print("[Tank] Stopped.")
	elseif w == "pause" then
		E.pause("by you")
		chat.print("[Tank] Paused.")
	elseif w == "toggle" then
		toggle()
	elseif w == "lootcontainer" then
		chat.print("[Tank] " .. loot_container())
	elseif w == "forcebuff" then
		E.force_buff()
	elseif w == "cancelforcebuff" then
		chat.print("[Tank] " .. buffs.cancel_force())
	elseif w == "status" or w == nil then
		chat.print(string.format("[Tank] %s%s%s. %s", tostring(E.state), E.target and (" on " .. tostring(E.target.name or "a monster")) or "",
			metas.meta and (", meta " .. tostring(metas.name) .. " in " .. tostring(metas.meta.state)) or "", E.tally_text()))
	elseif w == "log" then
		local n = tonumber(words[2]) or 10
		for i = math.max(1, #E.log - n + 1), #E.log do
			chat.print("[Tank] " .. E.log[i])
		end
	elseif w == "settings" then
		-- Forty lines a frame, within what a plugin may print in one.
		task.spawn(function()
			for i, name in __acx.ipairs(S.names()) do
				chat.print(string.format("[Tank] %s = %s", name, tostring(S.get(name))))
				if i % 40 == 0 then
					__acx.sleep(0)
				end
			end
		end)
	elseif w == "set" and words[2] ~= nil and words[3] ~= nil then
		local value = table.concat(words, " ", 3)
		local ok, why = S.set(words[2], value)
		chat.print(ok and string.format("[Tank] %s = %s", words[2], tostring(S.get(words[2]))) or ("[Tank] " .. why))
		if S.name(words[2]) == "Route" or S.name(words[2]) == "LootProfile" then
			E.load_files()
		end
	elseif w == "meta" and words[2] ~= nil then
		local name = words[2] == "none" and "" or table.concat(words, " ", 2)
		S.set("Meta", name)
		E.load_files()
		if E.running then
			metas.start()
		end
		chat.print("[Tank] Meta: " .. (name ~= "" and name or "none"))
	elseif w == "vt" then
		-- VTank's commands, typed by hand as a meta types them.
		metas.command("/vt " .. args:gsub("^%s*vt%s*", ""))
	elseif w == "import" and words[2] ~= nil then
		-- A VTank settings profile from the data folder.
		chat.print("[Tank] " .. import_settings(table.concat(words, " ", 2)))
	elseif w == "export" and words[2] ~= nil then
		-- The settings and monster list, as a VTank settings profile in the data folder.
		export_settings(table.concat(words, " ", 2), function(line)
			chat.print("[Tank] " .. line)
		end)
	elseif w == "files" then
		for _, f in __acx.ipairs(files.data_list()) do
			chat.print("[Tank] " .. f)
		end
	elseif w == "monsters" then
		for _, r in __acx.ipairs(monsters.rows()) do
			local d = {}
			for k, on in pairs(r.debuffs or {}) do
				if on then
					table.insert(d, k)
				end
			end
			table.sort(d)
			chat.print(string.format("[Tank] %s: priority %d, %s%s%s, damage %s%s%s%s%s", r.name, r.priority or 1,
				r.attack == false and "debuff only" or "attack", r.ring and ", rings" or "", r.streak and ", streaks" or "",
				r.damage or "auto",
				(r.weapon or "") ~= "" and (", weapon " .. r.weapon) or "",
				(r.offhand or "") ~= "" and (", offhand " .. r.offhand) or "",
				#d > 0 and (", debuffs " .. table.concat(d, " ")) or "",
				(r.exvuln or "none") ~= "none" and (", extra vuln " .. r.exvuln) or "") ..
				((r.petdmg or "pauto") ~= "pauto" and (", pet " .. r.petdmg) or ""))
		end
	elseif w == "monster" and words[2] ~= nil and words[3] ~= nil then
		-- /tank monster <field> <value> <name ...>, or /tank monster remove <name ...>
		local field = string.lower(words[2])
		if field == "remove" then
			local name = table.concat(words, " ", 3)
			chat.print(monsters.remove(name) and ("[Tank] Removed " .. name .. ".") or ("[Tank] No row " .. name .. "."))
		else
			local value = words[3]
			local name = table.concat(words, " ", 4)
			if name == "" then
				name = monsters.DEFAULT
			end
			local row = monsters.find(name) or {}
			local fields = {}
			if field == "priority" and tonumber(value) then
				fields.priority = tonumber(value)
			elseif field == "attack" or field == "ring" or field == "streak" then
				-- VTank's A, R and S columns.
				fields[field] = value == "on" or value == "true"
			elseif field == "damage" then
				fields.damage = string.lower(value)
			elseif field == "weapon" or field == "offhand" then
				-- A weapon's name may have spaces: /tank monster weapon "Long Sword" <name> is not
				-- possible, so the weapon is named with underscores for spaces.
				fields[field] = (string.gsub(value, "_", " "))
			elseif field == "exvuln" then
				-- VTank's Ex. Vuln: an element's vulnerability cast as well, `auto` for the damage
				-- type's, `none` for none.
				fields.exvuln = string.lower(value)
			elseif field == "petdmg" then
				-- VTank's PetDmg: the element of the pet summoned for it (pauto, auto, none, or an
				-- element).
				fields.petdmg = string.lower(value)
			elseif spells.DEBUFFS[field] ~= nil or field == "vuln" then
				local d = row.debuffs or {}
				d[field] = value == "on" or value == "true"
				fields.debuffs = d
			else
				chat.print("[Tank] /tank monster priority|attack|ring|streak|damage|weapon|offhand|exvuln|petdmg|<debuff> <value> <name>")
				return
			end
			monsters.set(name, fields)
			chat.print("[Tank] " .. name .. ": " .. field .. " " .. value)
		end
	elseif w == "follow" then
		-- VTank's MiniRemote FC: a follow route of the selected character (or the one named).
		chat.print("[Tank] " .. follow(table.concat(words, " ", 2)))
	elseif w == "route" and ROUTE_EDITS[string.lower(words[2] or "")] then
		chat.print("[Tank] Route: " .. tostring(routes.edit(E, string.lower(words[2]), words)))
	elseif w == "jump" then
		local j = routes.jump_of(words, 2)
		if j == nil then
			chat.print("[Tank] /tank jump <heading> <true|false> <ms> [forward|strafeleft|straferight]")
		else
			task.spawn(function()
				local ok, why = __acx.pawait(nav.jump({ heading = j.heading, walk = j.shift, ms = j.ms, direction = j.direction }))
				chat.print(ok and "[Tank] Jumped." or ("[Tank] Jump: " .. tostring(why)))
			end)
		end
	elseif w == "vendor" then
		if string.lower(words[2] or "") == "set" then
			-- The selected vendor, or the nearest one in sight of the name given.
			local name = table.concat(words, " ", 3)
			local o = name ~= "" and game.world:first({ name = name, sort = "distance" }) or game.selection()
			chat.print("[Tank] " .. vendors.set_vendor(o))
		else
			chat.print("[Tank] Vendor trip: " .. vendor_go("by a command"))
		end
	elseif w == "buffbot" then
		if string.lower(words[2] or "") == "set" then
			-- The selected player, or the nearest one in sight of the name given.
			local name = string.lower(table.concat(words, " ", 3))
			local o = name ~= "" and game.world:first({ class = "Player", sort = "distance" }, function(p)
				return string.lower((string.gsub(p.name or "", "^%+", ""))) == name
			end) or game.selection()
			chat.print("[Tank] " .. bb.set_buffbot(o))
		else
			chat.print("[Tank] Buffbot trip: " .. buffbot_go("by a command"))
		end
	elseif w == "sell" then
		chat.print("[Tank] " .. trade_now())
	elseif w == "buy" then
		local n = tonumber(words[2] or "")
		if n ~= nil and words[3] ~= nil then
			chat.print("[Tank] " .. vendors.set_buy(table.concat(words, " ", 3), math.floor(n)))
		else
			for _, r in __acx.ipairs(vendors.buy_list()) do
				chat.print(string.format("[Tank] buy %s up to %d (%d held)", r.name, r.count, vendors.held(r.name)))
			end
		end
	elseif (w == "route" or w == "profile") and words[2] ~= nil then
		local name = words[2] == "none" and "" or words[2]
		S.set(w == "route" and "Route" or "LootProfile", name)
		if w == "route" then
			E.route_edited = false
		end
		E.load_files()
		chat.print("[Tank] " .. (w == "route" and "Route: " or "Loot profile: ") .. (name ~= "" and name or "none"))
	else
		chat.print("[Tank] /tank start | pause | stop | toggle | forcebuff | status | log [n] | settings | set <setting> <value> | route <file> | profile <file>")
	end
	-- What a command changed shows in the window.
	if w ~= "status" and w ~= "log" and w ~= "settings" and w ~= "monsters" and w ~= "files" and w ~= nil then
		window.build(E)
	end
	refresh()
end

commands.add("tank", "/tank start | pause | stop | toggle | forcebuff | status | log [n] | settings | set <setting> <value> | route <file> | profile <file> | hunt <place> | go <place> | give <item> to <person> | pickup <item> | useon <item> on <target> | vendor | buffbot | sell | buy", tank_command)

-- A `/tank` line a meta's chat action or a route's chat waypoint types is answered as the player's
-- would be (a line a plugin types never reaches its own command).
metas.tank_line = function(line)
	local rest = string.gsub(line, "^%s*[/@][Tt][Aa][Nn][Kk]%s*", "")
	local words = {}
	for word in string.gmatch(rest, "%S+") do
		table.insert(words, word)
	end
	tank_command(rest, words)
end
