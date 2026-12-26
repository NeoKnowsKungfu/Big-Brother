local function refresh() end
-- BigBrother (its restock trips, its buffs for others, its death response) borrows the character:
-- Tank pauses for it, and carries on when it is done. Added for BigBrother; no other plugin may call.
BIGBROTHER = { allow = { "com.cyberchrist.bigbrother" } }
services.offer("bb_pause", function()
	if E.running and not E.paused then
		E.pause("Big Brother has the character")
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
		for _, k in ipairs(args.debuffs) do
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
		for _, k in ipairs(MONITOR_OFF) do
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
	for _, k in ipairs(MONITOR_OFF) do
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
		for _, k in ipairs(MONITOR_OFF) do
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
	if E.dead ~= nil and E.dead() and not E.restarting then
		E.restarting = true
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
	return { version = E.version, no_mana_way = E.no_mana_way == true, restarting = E.restarting == true, restart_said = (os.time() - (E.restart_at or -100) < 10) and E.restart_said or nil, stop_reason = (not E.running) and E.stop_reason or nil, mode = mode(), running = E.running == true, paused = E.paused == true, parked = E.parked == true, corpse = E.corpse ~= nil, recovered = t.recovered or 0, state = tostring(E.state),
		target = E.target and E.target.name or nil, kills = t.kills, looted = t.looted, kept = t.kept, deaths = t.deaths,
		why = E.why_stopped, why_not = E.bb_why, loot_off = E.loot_off_full == true,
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
		for _, k in ipairs(MONITOR_OFF) do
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
		for _, k in ipairs(MONITOR_OFF) do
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
local DO = {}
-- The caster selected in the game, to fight and buff with.
function DO.wand()
	local it = game.selection()
	assert(it ~= nil and it.class == "WandStaffOrb", "select your wand in your pack first")
	keep({ name = "CasterWeapon", value = it.name })
	keep({ name = "BBCasterId", value = it.id })
	keep({ name = "Weapon", value = "" })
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
	-- The usual wand by name, or the one last taken up would stay for everything.
	local usual = ""
	if S.get("CasterWeapon") == "" and S.get("Weapon") == "" and #S.list("Weapons") == 0 then
		for _, it in ipairs(game.inventory.items()) do
			if it.class == "WandStaffOrb" and it.wielder == game.player.id and it.id ~= args.id then
				keep({ name = "CasterWeapon", value = it.name })
				keep({ name = "BBCasterId", value = it.id })
				usual = "; everything else with " .. it.name
			end
		end
		if usual == "" then
			usual = ". Now select your usual wand and press Use Selected Wand, for everything else"
		end
	end
	return name .. " is fought with " .. args.weapon .. usual
end
-- A kill task's monsters (BigBrother's Lazy Mode): fought before any other, or no longer.
function DO.target(args)
	local name = string.match(tostring(args.monster or ""), "^%s*(.-)%s*$")
	assert(#name >= 3 and name ~= monsters.DEFAULT, "no monster named")
	local row = monsters.find(name)
	if not args.on then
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
		monsters.set(name, fields)
	elseif not row.bb_target then
		monsters.set(name, { priority = 5, bb_target = true, bb_was = row.priority or 1 })
	end
	return name .. " is fought first"
end
function DO.hunt()
	mode()
	-- A body still to go back for, put by while monitoring.
	if E.corpse == nil and S.get("RecoverCorpse") then
		E.load_corpse()
	end
	release()
	E.hunt, E.hunt_name = nil, nil
	if E.running then
		whole_run()
		S.set("EnableCombat", true)
		E.resume("from Big Brother")
		metas.start()
	else
		start()
		S.set("EnableCombat", true)
	end
	return "hunting"
end
function DO.monitor()
	-- Monitoring goes nowhere, a body or not: hunting takes that up again.
	E.corpse = nil
	if E.running then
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
	E.stop("stopped from Big Brother")
	mode()
	return "stopped"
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
	for _, list in ipairs({ files.data_list(), files.package_list() }) do
		for _, f in ipairs(list) do
			local name = string.match(f, "^" .. dir .. "/(.+)$")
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
	for _, name in ipairs(args.names) do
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
	for _, r in ipairs(monsters.rows()) do
		if r.name ~= monsters.DEFAULT and (r.weapon or "") ~= "" then
			table.insert(out, { monster = r.name, weapon = r.weapon, id = r.weapon_id })
		end
	end
	return out
end, BIGBROTHER)
-- The loot file, changed (bbloot.lua).
do
	local bbloot = TANKREQ("bbloot")
	bbloot.E, bbloot.S, bbloot.keep = E, S, keep
	services.offer("bb_loot_info", bbloot.info, BIGBROTHER)
	services.offer("bb_loot", bbloot.act, BIGBROTHER)
	-- For Big Brother's Collect Logs: the last of the log and the errors, and the whole kept log written to Tank's
	-- own data folder (over some frames).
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
	local bbmeta = TANKREQ("bbmeta")
	bbmeta.E, bbmeta.S, bbmeta.keep, bbmeta.run = E, S, keep, E.bb_run_meta
	services.offer("bb_metas", bbmeta.info, BIGBROTHER)
	services.offer("bb_meta_edit", bbmeta.edit, BIGBROTHER)
	DO.meta = bbmeta.act
end
-- Helping fellows: the vitals not helped with, each fellow's own marks, and how near to follow.
services.offer("bb_fellows", function(args)
	fellows = fellows or {}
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
	for _, n in ipairs(list) do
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
function DO.buff_edit(args)
	local f = string.match(tostring(args.family or ""), "^%s*(.-)%s*$")
	assert(f ~= "" and not string.find(f, ",", 1, true), "name the buff first (Leadership Mastery Self, say)")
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
	for _, r in ipairs(monsters.rows()) do
		if r.bb then
			local own = r.debuffs or {}
			own[args.name] = args.on == true
			monsters.set(r.name, { debuffs = own })
		end
	end
	return true
end, BIGBROTHER)


-- (Big Brother 2.9.8: the whole monster list, copied from tank/main.lua.)
-- The usual wand by name once some monster has a weapon of its own, or the one last taken up would stay for
-- everything: the wand held now (not `except`). Answers words to add.
function E.keep_usual(except)
	local usual = ""
	if S.get("CasterWeapon") == "" and S.get("Weapon") == "" and #S.list("Weapons") == 0 then
		for _, it in ipairs(game.inventory.items()) do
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

-- The monster list (VTank's, as Tank's Monsters page shows it): every row, the default first.
services.offer("bb_monsters", function()
	local out = {}
	for _, r in ipairs(monsters.rows()) do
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
	for _, k in ipairs({ "attack", "ring", "streak" }) do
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
