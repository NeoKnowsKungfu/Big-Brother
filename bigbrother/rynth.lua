-- RynthAI as Big Brother's hunting engine (3.0.0): Pyreal's own automation (RynthAi's features, ported whole into
-- Pyreal: Auto-Combat with spell combat and ranges, dungeon patrols and outdoor hunts, Auto-Loot with .utl loot
-- profiles, Auto-Buff, Auto-Heal) does the hunting, and Big Brother drives it: every Start Hunting, Lazy Mode, loop,
-- quest step and callout. Tank stays for whoever chooses it (Hunt tab, Hunting engine).
--
-- Big Brother talks to its engine as it always talked to Tank (C.tank_call: bb_state, bb_pause, bb_resume, bb_do
-- hunt / monitor / stop / target): with RynthAI chosen, those are answered here, by switching RynthAI's features.
-- What only Tank has (its loot rule editor, its metas) still goes to Tank when it is running.
--
-- Big Brother is in control: its Hunt tab's settings are written into RynthAI's (automation.set_option takes Tank's
-- own VTank names and values), and what you change in RynthAI's own window is shown back in Big Brother.

local C = require("core")
local R = { mode = "stopped", paused = false }

R.TANK, R.RYNTH = "Tank", "RynthAI (Pyreal)"
R.ENGINES = { R.TANK, R.RYNTH }

local function state_of(key)
	local ok, st = pcall(function() return automation.state(key) end)
	return ok and type(st) == "table" and st or nil
end

-- Whether Pyreal's automation is there, and the server lets it fight.
function R.available()
	if automation == nil or automation.state == nil or automation.set == nil then
		return false
	end
	local st = state_of("combat")
	return st ~= nil and st.gate ~= "not_allowed"
end

-- Whether RynthAI is the engine: chosen, and available (a server that refuses it: Tank). Tank is the default (24 Dec:
-- Pyreal 0.5.7 can log you in with RynthAI paused, and no plugin may start it; RynthAI is chosen on the Hunt tab, with
-- a word on Start Macro On Login).
function R.on()
	return C.S.engine == R.RYNTH and not R.held and R.available()
end

-- Pyreal 0.5.7 logs a character in with RynthAI paused (whatever was on last time comes back paused, and a stop of
-- its own stays until Start is pressed, Start Macro On Login or not), and no plugin may press Start. 24 Dec: Big
-- Brother walked to Sir Bellas and nothing fought or healed; with Tank chosen, RynthAI's switches kept from login to
-- login (on, though paused) refused every heal, buff and fight of Tank's. So: paused at login, Tank hunts for Big
-- Brother this session (RynthAI held), RynthAI's switches off; once RynthAI's Start is pressed, RynthAI again. A
-- pause of the player's own later on (its panel's Pause) is theirs: RynthAI stays the engine, paused.
R.held = false
R.LOGIN_WINDOW = 90
R.login_at = os.clock()
R.cleared = false
C.on("session.login", function()
	R.login_at, R.cleared, R.held = os.clock(), false, false
end)
-- Logging out: RynthAI's switches off (Big Brother turns them on again as it needs them), so Pyreal doesn't bring
-- them back paused at the next login.
C.on("session.logout", function()
	if C.S.engine == R.RYNTH then
		R.mode, R.paused = "stopped", false
		pcall(function() require("pyauto").clear_all() end)
	end
end)
local function T() return require("tank") end
-- RynthAI held: what Big Brother was doing goes on with Tank, Pyreal's switches off (Tank's way clear, and the next
-- login not paused for them).
function R.hand_to_tank()
	pcall(function() require("telemetry").event("engine", { held = true, why = "RynthAI paused at login" }) end)
	local mode = R.mode
	R.mode, R.paused, R.dunhunt = "stopped", false, false
	R.held = true
	local names = require("pyauto").clear_all()
	C.say("Pyreal logged you in with RynthAI paused, and no plugin may press its Start. Tank hunts, heals and buffs for Big Brother this session%s. Press Start on RynthAI's panel any time and Big Brother goes back to RynthAI.",
		#names > 0 and (" (RynthAI's " .. table.concat(names, ", ") .. " turned off)") or "")
	if mode == "hunting" or mode == "monitoring" then
		pcall(function() T().ask("bb_do", { what = mode == "hunting" and "hunt" or "monitor" }) end)
	end
end
-- RynthAI running again (Start pressed): Tank stops, RynthAI takes over what Tank was doing.
function R.hand_back()
	local mode = C.tank and C.tank.mode or "stopped"
	pcall(function() T().ask("bb_do", { what = "stop" }) end)
	R.held = false
	local tv = T().values
	R.put_all(tv)
	if tv ~= nil and tv.LootProfile ~= nil then
		R.loot_profile(tv.LootProfile)
	end
	C.say("RynthAI is running: it hunts, heals and buffs for Big Brother again.")
	if mode == "hunting" or mode == "monitoring" then
		pcall(function() T().ask("bb_do", { what = mode == "hunting" and "hunt" or "monitor" }) end)
	end
end
-- Your usual weapon back in hand when RynthAI is done with another (25 Dec: the Cow King's Darkness, a Bovine
-- slayer, stayed in hand for the tuskers after the cows). RynthAI picks a slayer, or a monster rule's weapon, for the
-- monsters it's for, and for every other monster keeps whatever is in hand, as RynthAi does; no plugin may set its
-- weapon. So with RynthAI fighting: the held caster not your usual one (Tank's Wand, the Hunt tab's Usual weapon),
-- and no monster in range it's for (one whose row on the Hunt tab names it, or of the kind it slays), your usual
-- one is wielded. RynthAI then keeps that for them, and swaps to the slayer for the cows by itself.
R.SWAP_EVERY = 4
R.swaps, R.swap_off = {}, {}
local swapped_at = -100
local function int_of(o, k)
	local ok, n = pcall(function() return o:int(k) end)
	return ok and tonumber(n) or 0
end
-- The usual weapon carried, by the build (build.lua): a mage's caster, a melee or archer's weapon; by name, one with
-- Nether Rend (or any rend) first. Nil when there's none.
function R.usual_weapon()
	local T = require("tank")
	local BL = require("build")
	local setting = BL.weapon_setting()
	local classes = BL.weapon_classes()
	local name = string.match(tostring(T.values and T.values[setting] or ""), "^%s*([^,;]-)%s*$")
	if name == nil or name == "" then
		name = string.match(tostring(T.values and T.values[setting] or ""), "^%s*([^,;]+)")
		name = name and string.match(name, "^(.-)%s*$") or nil
	end
	if name == nil or name == "" then
		return nil
	end
	local best, rend = nil, -1
	-- (The very one picked with Use Selected Wand first, of several by that name.)
	local picked = setting == "CasterWeapon" and tonumber(T.values and T.values.BBCasterId) or 0
	for _, it in ipairs(game.inventory.items()) do
		if picked ~= 0 and it.id == picked and classes[it.class] and string.lower(tostring(it.name)) == string.lower(name) then
			return it
		end
	end
	for _, it in ipairs(game.inventory.items()) do
		if classes[it.class] and string.lower(tostring(it.name)) == string.lower(name) then
			local r = int_of(it, 179) > 0 and 1 or 0
			if r > rend then
				best, rend = it, r
			end
		end
	end
	return best
end
-- The Hunt tab row's weapon for a monster's name (part of a name, as Tank matches), or nil.
local function row_weapon(name)
	local Y = require("arms")
	local low = string.lower(tostring(name or ""))
	for _, r in ipairs(Y.rows or {}) do
		if not r.default and (r.weapon or "") ~= "" and r.name ~= nil and string.find(low, string.lower(r.name), 1, true) then
			return r.weapon
		end
	end
	return nil
end
R.row_weapon = row_weapon
function R.keep_weapon()
	if not R.on() or R.mode == "stopped" or os.clock() - swapped_at < R.SWAP_EVERY then
		return nil
	end
	local st = state_of("combat")
	if not (st and st.on == true) then
		return nil
	end
	local me = game.player.id
	local held = nil
	local classes = require("build").weapon_classes()
	for _, it in ipairs(game.inventory.items()) do
		if classes[it.class] and it.wielder ~= nil and it.wielder == me then
			local n = string.lower(tostring(it.name))
			-- (Ammunition is a missile weapon too, held as well: never taken for the bow.)
			if not (it.class == "MissileWeapon" and (n:find("arrow") or n:find("bolt") or n:find("quarrel") or n:find("dart"))) then
				held = it
			end
		end
	end
	local usual = R.usual_weapon()
	if held == nil or usual == nil or held.id == usual.id then
		return nil
	end
	local T = require("tank")
	-- (Another by the same name is left in hand, unless you picked the very one with Use Selected Wand.)
	if string.lower(tostring(held.name)) == string.lower(tostring(usual.name)) and usual.id ~= tonumber(T.values and T.values.BBCasterId) then
		return nil
	end
	-- (The Hunt tab's rows, read once if they haven't been.)
	local Y = require("arms")
	if #(Y.rows or {}) == 0 and not R.rows_read then
		R.rows_read = true
		pcall(Y.read)
	end
	local range = (tonumber(T.values and T.values.AttackDistance) or 25 / 240) * 240
	local slays = int_of(held, 166)
	local ok, mons = pcall(function() return game.world:find({ monster = true, within = math.max(20, range), limit = 25 }) end)
	for _, m in ipairs(ok and type(mons) == "table" and mons or {}) do
		local w = row_weapon(m.name)
		if w ~= nil and string.lower(w) == string.lower(tostring(held.name)) then
			return nil
		end
		if slays > 0 and int_of(m, 2) == slays then
			return nil
		end
	end
	-- (Never a tug of war: put back 3 times in 2 minutes, it's left to RynthAI for 10 minutes, and said.)
	local key = string.lower(tostring(held.name))
	local recent = {}
	for _, t in ipairs(R.swaps[key] or {}) do
		if os.clock() - t < 120 then
			recent[#recent + 1] = t
		end
	end
	R.swaps[key] = recent
	if (R.swap_off[key] or 0) > os.clock() then
		return nil
	elseif #recent >= 3 then
		R.swap_off[key] = os.clock() + 600
		C.say("Hunting: RynthAI keeps taking the %s back out; left to it for 10 minutes. (On the Hunt tab, give the monsters it's for a row naming it.)", tostring(held.name))
		return nil
	end
	recent[#recent + 1] = os.clock()
	swapped_at = os.clock()
	local okw, err = pcall(function() return pawait(items.wield(usual.id)) end)
	C.info("Hunting: %s back in hand (the %s was for other monsters, none of them in range)%s.", tostring(usual.name), tostring(held.name),
		okw and "" or (": " .. tostring(err)))
	return okw
end

-- Each tick: held at login, given back after Start; and with Tank hunting, Pyreal's own switches left on from a
-- RynthAI session (kept by Pyreal) turned off once a login, as they'd refuse Tank's every heal, buff and fight.
function R.tick()
	if automation == nil or automation.state == nil then
		return
	end
	pcall(R.keep_weapon)
	local chosen = C.S.engine == R.RYNTH and R.available()
	if chosen then
		local ph = R.engine_phase()
		if R.handing then
			return
		elseif R.held and ph ~= nil and ph ~= "paused" then
			R.handing = true
			C.spawn("engine", function()
				pcall(R.hand_back)
				R.handing = false
			end)
		elseif not R.held and ph == "paused" and os.clock() - R.login_at < R.LOGIN_WINDOW then
			R.held, R.handing = true, true
			C.spawn("engine", function()
				pcall(R.hand_to_tank)
				R.handing = false
			end)
		end
	elseif R.held then
		R.held = false
	end
	if not R.cleared and not R.on() and state_of("combat") ~= nil then
		R.cleared = true
		if not R.held then
			local names = require("pyauto").clear_all()
			if #names > 0 then
				C.say("Turned off Pyreal's own %s, left on from a RynthAI session: Tank hunts for Big Brother, and they'd stop its heals, buffs and fights.", table.concat(names, ", "))
			end
		end
	end
end
function R.name()
	return R.on() and "RynthAI" or "Tank"
end

-- The features Big Brother switches, and which are wanted for each mode. (Hunting a route and Follow are left to
-- the player and to Tank's own route and follow.)
R.KEYS = { "vitals", "self_buff", "loot", "combat", "combat_roam", "combat_route" }
local MOVES = { combat = true, combat_roam = true, combat_route = true, loot = true }
local function in_dungeon()
	local ok, inside = pcall(function() return require("qscript").in_dungeon() end)
	return ok and inside == true
end
-- Whether corpses are looted while hunting: the Loot tab's Loot corpses (Tank's EnableLooting, as Big Brother
-- shows it), on unless turned off.
local function looting()
	local ok, T = pcall(require, "tank")
	return not (ok and T.values ~= nil and T.values.EnableLooting == false)
end
-- The hunting route chosen on the Hunt tab (Tank's Route), or nil for none.
local function route()
	local ok, T = pcall(require, "tank")
	local r = ok and T.values ~= nil and T.values.Route or nil
	return (type(r) == "string" and r ~= "") and r or nil
end
function R.wanted()
	local w = {}
	if R.mode == "monitoring" or R.mode == "hunting" then
		w.vitals, w.self_buff = true, os.clock() >= (R.buff_hold_until or 0)
	end
	if R.mode == "hunting" then
		w.combat = true
		w.loot = looting()
		-- In a dungeon, RynthAI's dungeon hunt (/ra dunhunt) walks to the monsters and the rooms not seen yet; it is
		-- started below, not by Hunting an area (switched on alone, that left you standing: "No monster in range to
		-- fight"; and Pyreal runs it or a route, one at a time). Outside, it fights what comes within its range where
		-- you hunt, or along the route chosen on the Hunt tab (Hunting a route).
		w.combat_roam = false
		w.combat_route = not in_dungeon() and route() ~= nil and R.route_loaded == route()
	end
	if R.paused then
		for k in pairs(MOVES) do
			w[k] = nil
		end
		-- (A run for a body: no stopping to heal or buff either.)
		if os.clock() < (R.no_heals_till or 0) then
			w.vitals, w.self_buff = nil, nil
		end
	end
	return w
end

-- Switches one feature, as ours (Pyreal's-own-automation warnings leave it alone). Answers ok, why.
local function set(key, on)
	local PA = require("pyauto")
	local good, r = pcall(function() return automation.set(key, on) end)
	if not good then
		return false, tostring(r)
	elseif type(r) == "table" and r.ok == false then
		return false, tostring(r.why or "refused")
	end
	PA.ours[key] = on or nil
	return true
end

-- RynthAI's features as the mode wants them. Answers nil, or why one wouldn't come on.
-- RynthAI casting a buff over and over that a stronger one already on you outdoes ("You cast Aura of Infected Caress on
-- yourself, but it is surpassed by Aura of Incantation of Blood Drinker Self", again and again): its self-buffing is
-- paused a while, said in chat, and turned back on after. (Its own back-off only waits 2 minutes and starts again;
-- no plugin setting tells it to leave that one buff alone.)
R.BUFF_HOLD, R.SURPASSED_TIMES = 300, 2
R.buff_hold_until = 0
local surpassed = {}
C.on("chat.line", function(e)
	local t = type(e) == "table" and tostring(e.text or "") or ""
	local mine, over = string.match(t, "^You cast (.-) on yourself, but it is surpassed by (.-)%.?$")
	if mine == nil or not R.on() or os.clock() < (R.buff_hold_until or 0) then
		return
	end
	local s = surpassed[mine]
	if s == nil or os.clock() - s.at > 120 then
		s = { n = 0 }
		surpassed[mine] = s
	end
	s.n, s.at = s.n + 1, os.clock()
	if s.n < R.SURPASSED_TIMES then
		return
	end
	surpassed[mine] = nil
	R.buff_hold_until = os.clock() + R.BUFF_HOLD
	C.say("RynthAI kept casting %s, which %s already on you outdoes; its self-buffing is paused %d minutes.", mine, over, math.floor(R.BUFF_HOLD / 60))
	C.spawn("rynth", function()
		R.apply()
		task.sleep(R.BUFF_HOLD * 1000 + 500)
		if R.on() then
			R.apply()
		end
	end)
end)

-- Pyreal's watchdog stops all its automation after deaths (its Staying Safe: 3 deaths within an hour, a fixed limit):
-- every feature Big Brother turned on is let go ("automation.lease_lost"), and you stood at the lifestone with nothing
-- running while Big Brother still thought you were hunting. After You Die (keep hunting, or get my body then keep
-- hunting) says to carry on: once you're alive and out of portal space a few seconds, Big Brother turns them on again,
-- which starts Pyreal's run again, and says so. A stop of yours (Stop All, Pause, taking a feature over) stays a stop.
R.RESTART_AFTER = 6
local restarting = false
-- What was going on at the last death, for after Pyreal's stop (24 Dec, 02:28: the third death on Crater Village's
-- dragons, a quest script, left everything stopped; and plain hunting was started again at the lifestone, not where
-- you were hunting): the quest script running then (a Lazy Mode daily runs one), its fight choice, and where you were
-- hunting (the anchor, else where you died).
R.at_death = nil
R.CARRY_ON_WITHIN = 900
-- After a death, RynthAI rebuffs (it forgets what it cast on your armor at every death and reads each piece again,
-- an augmentation that keeps enchantments or not). Big Brother carried on 6 seconds after you were alive, so the
-- rebuff went on at the hunting spot with the monsters on you (25 Dec: a whole buff cycle among 20+ dragons at Crater
-- Village). Now it waits for RynthAI's self-buffing to be done (up to R.BUFF_WAIT_MOST seconds) before going back.
R.BUFF_WAIT_MOST = 120
R.BUFF_SETTLED = 4
local BUFF_BUSY = { Running = true, Wanting = true, ["Waiting for the server"] = true }
function R.wait_buffs()
	local st = state_of("self_buff")
	if st == nil or st.on ~= true then
		return true
	end
	local began, settled, said = os.clock(), nil, false
	while os.clock() - began < R.BUFF_WAIT_MOST do
		if not C.alive() then
			return false
		end
		st = state_of("self_buff")
		if st ~= nil and st.on == true and BUFF_BUSY[tostring(st.state or "")] then
			settled = nil
			if not said then
				said = true
				C.say("After the death: waiting for RynthAI to finish buffing here before going back.")
			end
		else
			settled = settled or os.clock()
			if os.clock() - settled >= R.BUFF_SETTLED then
				return true
			end
		end
		task.sleep(1000)
	end
	C.say("RynthAI was still buffing after %d seconds; going back anyway.", R.BUFF_WAIT_MOST)
	return true
end
function R.on_death()
	local okQ, QS = pcall(require, "qscript")
	local okA, A = pcall(require, "anchor")
	local p = game.player.position
	local spot = okA and A.spot or nil
	local okL, L = pcall(require, "loops")
	local in_loop = okL and type(L) == "table" and L.running ~= nil
	R.at_death = { at = os.clock(), mode = R.mode, script = (okQ and not in_loop) and QS.running or nil,
		fight_all = okQ and QS.fight_all or nil, spot = spot or (p and { cell = p.cell, x = p.x, y = p.y, z = p.z }) }
	-- A death partway through a quest script ends it (the walk it was on is cancelled), deaths Pyreal doesn't stop for
	-- too: with After You Die keeping hunting, it carries on once you're alive again. (A loop's script is the loop's
	-- to carry on: it does, at the quest it stopped in.)
	local d = R.at_death
	if R.on() and d.script ~= nil and C.death_keeps_hunting(C.S.death) then
		C.spawn("rynth", function()
			C.wait_for(function() return C.alive() and C.in_world() and not C.in_portal_space() end, 300)
			task.sleep(R.RESTART_AFTER * 1000)
			R.wait_buffs()
			if R.at_death == d and not restarting and require("qscript").running == nil then
				pcall(R.carry_on)
			end
		end)
	end
end
C.on("character.death", function() R.on_death() end)
-- Carrying on after Pyreal's stop: the quest script again from the step it stopped at (its own steps take you back),
-- else hunting where you were (by any way there is, then hunting there). Answers what was done.
function R.carry_on()
	if R.engine_paused() then
		R.tell_paused(true)
		return "paused"
	end
	local d = R.at_death
	if d == nil or os.clock() - d.at > R.CARRY_ON_WITHIN then
		R.apply()
		return "here"
	end
	local QS = require("qscript")
	if d.script ~= nil then
		local sc = QS.find(d.script)
		if sc ~= nil and QS.running == nil and C.job == nil then
			R.at_death = nil
			C.say("Carrying on with %s from the step it stopped at.", d.script)
			R.apply()
			QS.fight_all = d.fight_all
			pcall(QS.run, sc)
			QS.fight_all = nil
			return "script"
		end
		R.apply()
		return "script running"
	end
	if R.mode == "hunting" and d.spot ~= nil and d.spot.cell ~= nil then
		local A = require("anchor")
		local dd = A.distance(d.spot, game.player.position)
		if dd == nil or dd > (tonumber(C.S.anchor_leash) or 30) then
			R.at_death = nil
			local spot = d.spot
			C.say("Going back to where you were hunting, then hunting again.")
			local ran = C.run("back to where you were hunting", function()
				local RS = require("restock")
				local back, why = RS.walk_to(function() return spot end, function()
					local x = A.distance(spot, game.player.position)
					return x ~= nil and x <= 10
				end, true, "where you were hunting")
				if not back then
					C.say("Couldn't get back to where you were hunting (%s); hunting here.", tostring(why))
				end
			end)
			if not ran then
				R.apply()
			end
			return "back"
		end
	end
	R.at_death = nil
	R.apply()
	return "here"
end
function R.restart_after_deaths(reason)
	if restarting or not R.on() or (R.mode ~= "hunting" and R.mode ~= "monitoring") then
		return false
	end
	if not C.death_keeps_hunting(C.S.death) then
		C.say("Pyreal's automation stopped (%s). After You Die says not to keep hunting, so it stays stopped.", tostring(reason))
		R.mode = "stopped"
		return false
	end
	restarting = true
	C.spawn("rynth", function()
		C.wait_for(function() return C.alive() and C.in_world() and not C.in_portal_space() end, 300)
		task.sleep(R.RESTART_AFTER * 1000)
		R.wait_buffs()
		restarting = false
		if not R.on() or (R.mode ~= "hunting" and R.mode ~= "monitoring") then
			return
		end
		C.say("Pyreal's automation stopped (%s). After You Die is \"%s\", so Big Brother carries on.", tostring(reason), tostring(C.S.death))
		pcall(R.carry_on)
	end)
	return true
end
-- Pyreal's other fixed limit: a run stops after 8 hours ("Automation stopped because it reached your limit of 8
-- hours."), its own Staying Safe, nothing can change it. Conquest has no limit on how long you run, and the server's
-- rules come first: Big Brother starts it again at once, which starts a new run (and a new 8 hours), and a quest
-- script in the middle of it carries on. A server's own limit ("this server allows it for at most N hours") is the
-- server's rule, and is kept.
function R.is_hours_stop(reason)
	return string.find(string.lower(tostring(reason or "")), "reached your limit of", 1, true) ~= nil
end
function R.restart_after_hours(reason)
	if restarting or not R.on() or (R.mode ~= "hunting" and R.mode ~= "monitoring") then
		return false
	end
	restarting = true
	C.spawn("rynth", function()
		C.wait_for(function() return C.in_world() and not C.in_portal_space() end, 300)
		task.sleep(2000)
		restarting = false
		if not R.on() or (R.mode ~= "hunting" and R.mode ~= "monitoring") then
			return
		end
		R.restarts = (R.restarts or 0) + 1
		C.say("Pyreal stopped its automation at its own time limit (%s). Conquest has no limit on how long you run, so Big Brother starts it again.", tostring(reason))
		R.apply()
	end)
	return true
end
-- (From Pyreal 0.5.7 these stops are the player's own choice, RynthSuite's Safety Stops: Stop Macro After Deaths and
-- After Hours, off until set. One the player set is theirs, and is kept: said, not undone.)
function R.own_stop(reason)
	local r = string.lower(tostring(reason or ""))
	return string.find(r, "(stop macro", 1, true) ~= nil
end
C.on("automation.lease_lost", function(e)
	local why = type(e) == "table" and tostring(e.reason or "") or ""
	if R.own_stop(why) and R.on() and (R.mode == "hunting" or R.mode == "monitoring") then
		C.say("Pyreal's automation stopped by your own Safety Stops setting (%s). Big Brother leaves it stopped: that's RynthSuite's Settings, General tab, Safety Stops.", why)
		R.mode = "stopped"
		return
	end
	if string.find(string.lower(why), "died", 1, true) then
		R.restart_after_deaths(why)
	elseif R.is_hours_stop(why) then
		R.restart_after_hours(why)
	end
end)

function R.apply()
	local w = R.wanted()
	local refused = nil
	for _, key in ipairs(R.KEYS) do
		local st = state_of(key)
		local is_on = st ~= nil and st.on == true
		local want = w[key] == true
		if want ~= is_on then
			-- Only ours are turned off: one the player turned on stays theirs.
			if want or require("pyauto").ours[key] then
				local ok, why = set(key, want)
				if not ok and want then
					refused = refused or string.format("%s: %s", st and st.name or key, why)
				end
			end
		end
	end
	if refused ~= nil then
		C.say("RynthAI wouldn't start %s.", refused)
	end
	local dh = R.dungeon_hunt()
	return refused or dh
end

-- What RynthAI is doing, in words: its fight's line, else its patrol's, else the mode.
local function doing()
	for _, key in ipairs({ "combat", "combat_roam", "loot", "vitals", "self_buff" }) do
		local st = state_of(key)
		if st ~= nil and st.on == true then
			local d = st.doing or st.state
			if type(d) == "string" and d ~= "" then
				return d
			end
		end
	end
	if R.engine_phase() == "paused" then
		return "RynthAI paused: press Start on its panel"
	end
	return R.paused and "Paused" or R.mode == "hunting" and "Hunting" or R.mode == "monitoring" and "Monitoring" or "Idle"
end

-- A bot's command word for RynthAI (/ra dunhunt start): answers ok, and what it said.
local function say_word(line)
	local ok, B = pcall(require, "dereth.botwords")
	if not ok or B == nil or B.run == nil then
		return false, "this Pyreal can't take " .. line
	end
	local said, failed = nil, false
	pcall(B.run, line, { note = function(text, bad) said, failed = text, bad end })
	return not failed, said
end
-- Pyreal 0.5.7 can log a character in with RynthAI's macro paused ("Automation is paused at login. Press Start to go
-- on, or turn on Start Macro On Login."): its features switch on, and nothing runs, no fighting and no healing. No
-- plugin may press that Start (Pyreal answers /ra start "for the client's own meta runner only"), so Big Brother
-- doesn't hunt, monitor or set out on a quest while it is paused, and says how to go on. (24 Dec, Sir Bellas: Big
-- Brother walked up to him with RynthAI paused, and nothing fought or healed.)
R.PAUSED_WORDS = "RynthAI is paused (its panel's Pause). Press Start on RynthAI's panel, then try again"
function R.engine_phase()
	local ok, ph = pcall(function() return automation.engine().running() end)
	return ok and ph or nil
end
function R.engine_paused()
	return R.on() and R.engine_phase() == "paused"
end
local told_paused = -1000
function R.tell_paused(force)
	if force or os.clock() - told_paused > 60 then
		told_paused = os.clock()
		C.say("%s.", R.PAUSED_WORDS)
		pcall(function() ui.toast("RynthAI is paused: press Start on its panel first.", 8) end)
	end
end

-- RynthAI's dungeon hunt, on while hunting in a dungeon (not paused), off otherwise. Answers why it wouldn't start.
R.dunhunt = false
-- Held off (true) while Lazy Mode fights a boss at his own spot: the dungeon hunt goes to every monster in the
-- dungeon, whatever "Fight everything on the way" says (Sir Bellas's trip killed everything on the way to him).
R.no_dunhunt = false
function R.dungeon_hunt()
	local want = R.mode == "hunting" and not R.paused and not R.no_dunhunt and in_dungeon()
	if want and not R.dunhunt then
		local ok, said = say_word("/ra dunhunt start")
		R.dunhunt = ok
		R.dunhunt_said = said
		if not ok then
			C.say("RynthAI wouldn't hunt the dungeon: %s", tostring(said))
			return tostring(said)
		end
	elseif not want and R.dunhunt then
		say_word("/ra dunhunt stop")
		R.dunhunt = false
	end
	return nil
end
-- Started again (the watchdog: standing still with it on).
function R.dungeon_hunt_again()
	if R.dunhunt then
		say_word("/ra dunhunt stop")
		R.dunhunt = false
	end
	return R.dungeon_hunt()
end

-- RynthAI's features as it shows them, in a line: each on, with its state and why (for the log and the watchdog).
function R.describe()
	local parts = {}
	local run = nil
	pcall(function() run = automation.engine().running() end)
	parts[#parts + 1] = "automation " .. tostring(run or "?")
	parts[#parts + 1] = "dungeon hunt " .. (R.dunhunt and "on" or "off") .. (R.dunhunt_said and (" (" .. tostring(R.dunhunt_said) .. ")") or "")
	for _, key in ipairs({ "combat", "combat_roam", "combat_route", "loot", "vitals", "self_buff", "follow" }) do
		local st = state_of(key)
		if st ~= nil then
			local bits = { (st.on and "on" or "off") }
			for _, f in ipairs({ "state", "doing", "reason", "gate" }) do
				if st[f] ~= nil and st[f] ~= "" and not (f == "gate" and st[f] == "allowed") then
					bits[#bits + 1] = f .. " " .. tostring(st[f])
				end
			end
			if type(st.holder) == "table" then
				bits[#bits + 1] = "held by " .. tostring(st.holder.name or st.holder.plugin)
			end
			parts[#parts + 1] = key .. ": " .. table.concat(bits, ", ")
		end
	end
	return table.concat(parts, "; ")
end

-- Big Brother's view of its engine, as Tank's bb_state gives it.
function R.status()
	-- The player turned RynthAI's fighting off in its own window while hunting: hunting has stopped.
	if R.mode == "hunting" and not R.paused and not restarting then
		local st = state_of("combat")
		if st ~= nil and st.on == false and not require("pyauto").ours.combat then
			R.mode, R.why = "monitoring", "RynthAI's Auto-Combat was turned off"
		end
	end
	-- RynthAI's own pause (its panel's, or Pyreal's at login): nothing runs, whatever Big Brother asked for; said once.
	if R.mode ~= "stopped" and R.engine_phase() == "paused" then
		R.tell_paused()
	end
	return { here = true, can_pause = true, controls = true, running = R.mode ~= "stopped", mode = R.mode,
		paused = R.paused or R.engine_phase() == "paused", parked = true, state = doing(), why = R.why, version = R.RYNTH, engine = "rynthai",
		kills = 0, deaths = 0, following = R.following }
end

-- The Tank services Big Brother calls, answered by RynthAI: ok and what Tank would have said. `nil` for one this
-- doesn't answer (it goes to Tank).
local DO = {}
function DO.hunt()
	if R.engine_paused() then
		R.tell_paused(true)
		return false, "RynthAI is paused: press Start on its panel first"
	end
	-- (Paused for a job of Big Brother's under way: hunting resumes when it's done, not in the middle of it.)
	R.mode, R.why = "hunting", nil
	if C.job == nil then
		R.paused = false
	end
	if route() ~= nil and R.route_loaded ~= route() and not in_dungeon() then
		R.load_route(route())
	end
	local refused = R.apply()
	if refused ~= nil then
		return false, "RynthAI wouldn't start " .. refused
	end
	return true, in_dungeon() and "RynthAI is patrolling the dungeon and fighting" or "RynthAI is hunting"
end
function DO.monitor()
	if R.engine_paused() then
		R.tell_paused(true)
		return false, "RynthAI is paused: press Start on its panel first"
	end
	R.mode, R.paused, R.why = "monitoring", false, nil
	R.apply()
	return true, "RynthAI is healing and buffing"
end
function DO.stop()
	R.mode, R.paused = "stopped", false
	R.apply()
	return true, "RynthAI stopped"
end
-- RynthAI fights every monster by its own rules (priorities in its Monsters list): one asked for first is simply
-- fought as it comes.
function DO.target()
	return true, "RynthAI fights by its own monster rules"
end
function DO.cancel_buff()
	return true, "nothing to cancel"
end
function DO.unfollow()
	local st = state_of("follow")
	if (st ~= nil and st.on == true and require("pyauto").ours.follow) or R.following ~= nil then
		say_word("/ra follow off")
		set("follow", false)
	end
	R.following = nil
	return true, "not following"
end
-- Following a player (Fellow tab): RynthAI's Follow (Pyreal 0.5.7's /ra follow <name>; before, only RynthAI's own
-- window could turn it on, and Big Brother's Follow asked Tank). Hunting while following, or healing and buffing.
function DO.follow(args)
	local name = args and args.name
	if name == nil or name == "" then
		local sel = game.selection()
		name = sel and sel.name or nil
	end
	if name == nil or name == "" then
		return false, "Click a member in the list, or a player in the game, first"
	end
	local ok, said = say_word("/ra follow " .. name)
	if not ok then
		return false, "RynthAI wouldn't follow " .. name .. (said and (": " .. said) or "")
	end
	require("pyauto").ours.follow = true
	R.following = name
	local _, how = (args and args.hunt) and DO.hunt() or DO.monitor()
	return true, string.format("following %s and %s", name, (args and args.hunt) and "hunting" or "healing and buffing")
end

function DO.no_heals(args)
	R.no_heals_till = args.on == true and os.clock() + (tonumber(args.secs) or 180) or nil
	R.apply()
	return true, args.on == true and "no heals while Big Brother runs" or "healing as usual"
end

function R.call(service, args)
	if service == "bb_state" then
		return true, R.status()
	elseif service == "running" then
		return true, R.mode ~= "stopped"
	elseif service == "bb_pause" then
		-- Big Brother moves you (a trip, a corpse): RynthAI's moving features off meanwhile (Pyreal refuses a
		-- plugin's movement while its automation moves you). Heals and buffs go on.
		if R.mode == "stopped" then
			return true, false
		end
		R.paused = true
		R.apply()
		return true, true
	elseif service == "bb_resume" then
		R.paused = false
		R.apply()
		return true, true
	elseif service == "bb_do" and type(args) == "table" and DO[args.what] ~= nil then
		return DO[args.what](args)
	end
	return nil
end

-- Settings ------------------------------------------------------------------------------------------------------

-- Tank's settings (VTank's names) RynthAI has too: written into RynthAI as Tank's values are (VTank's units; Pyreal
-- reads them), each time one is changed in Big Brother, and all of them when RynthAI is chosen.
R.SHARED = { "AttackDistance", "ApproachDistance", "SummonPets", "PetMonsterDensity", "PetCustomRange", "AutoAttackPower",
	"IdlePeaceMode", "CastDispelSelf", "UseDispelItems", "DefaultMeleeAttackHeight", "LootPriorityBoost", "LootFellowCorpses",
	"LootAllCorpses", "CombineSalvage", "ReadUnknownScrolls", "CorpseApproachRange-Max", "NavCloseStopRange", "OpenDoors",
	"NavPriorityBoost", "Recharge-Norm-HitP", "Recharge-Norm-Stam", "Recharge-Norm-Mana", "Recharge-NoTarg-HitP",
	"Recharge-NoTarg-Stam", "Recharge-NoTarg-Mana", "RebuffTimeRemainingSeconds", "IdleBuffTopoff",
	-- (Pyreal 0.5.7: Auto Stack, Auto Cram and Loot only rare corpses, which RynthAI's looter now takes; and its two new
	-- combat options, Vulned monsters first and Debuffs only, Big Brother's own settings on the Hunt tab.)
	"AutoStack", "AutoCram", "LootOnlyRareCorpses", "VulnedFirst", "DebuffsOnly",
	-- (A build's own, the Hunt tab's Fighting box: the rings and arcs a mage casts, a melee character's Recklessness.
	-- RynthAI takes no fixed power from a plugin: Power by damage type on is its auto power; off, its own.)
	"UseArcs", "MinimumRingTargets", "RingDistance", "UseRecklessness" }
-- Big Brother's own settings that are RynthAI options (not Tank's): by RynthAI's name, the setting's key.
R.OWN = { VulnedFirst = "vulned_first", DebuffsOnly = "debuffs_only" }
local SHARED = {}
for _, n in ipairs(R.SHARED) do
	SHARED[string.lower(n)] = n
end
function R.shared(name)
	return SHARED[string.lower(tostring(name or ""))] ~= nil
end

local function value_text(v)
	if type(v) == "boolean" then
		return v and "True" or "False"
	end
	return tostring(v)
end
-- One setting into RynthAI. Answers ok, why.
function R.put(name, value)
	if not R.on() then
		return false, "RynthAI isn't the engine"
	end
	if string.lower(tostring(name)) == "lootprofile" then
		return R.loot_profile(value)
	elseif string.lower(tostring(name)) == "route" then
		R.route_loaded = nil
		if value ~= nil and value ~= "" then
			R.load_route(value)
		end
		R.apply()
		return true
	elseif string.lower(tostring(name)) == "enablelooting" then
		R.apply()
		return true
	elseif not R.shared(name) then
		return false, tostring(name) .. " is Tank's own"
	end
	-- "Stay in combat mode" on (Settings): RynthAI's Peace Mode When Idle off, or the two would take turns.
	if string.lower(tostring(name)) == "idlepeacemode" and C.S.keep_combat ~= false then
		value = false
	end
	local good, r = pcall(function() return automation.set_option(name, value_text(value)) end)
	if not good then
		return false, tostring(r)
	elseif type(r) == "table" and r.ok == false then
		return false, tostring(r.why or "refused")
	end
	R.sent = R.sent or {}
	R.sent[name] = value
	return true
end
-- Every shared one, from Big Brother's values (`values`: Tank's, as the Hunt tab shows them).
function R.put_all(values)
	local n = 0
	for _, name in ipairs(R.SHARED) do
		local v = nil
		if values ~= nil then
			v = values[name]
		end
		if R.OWN[name] ~= nil then
			v = C.S[R.OWN[name]]
		end
		if v ~= nil and R.put(name, v) then
			n = n + 1
		end
	end
	return n
end

-- A bot's command word for RynthAI (/vt loot load, /vt nav load): answers ok, and what was said when it failed.
local function word(line)
	local ok, B = pcall(require, "dereth.botwords")
	if not ok or B == nil or B.run == nil then
		return false, "this Pyreal can't take " .. line
	end
	local said, failed = nil, false
	pcall(B.run, line, { note = function(text, bad) said, failed = text, bad end })
	return not failed, said
end
-- The hunting route into RynthAI (/vt nav load): from Pyreal's Nav folder.
function R.load_route(file)
	local name = string.gsub(tostring(file or ""), "%.nav$", "")
	local ok, said = word("/vt nav load " .. name)
	if ok then
		R.route_loaded = file
	else
		C.say("RynthAI's route: %s Run Big Brother's Setup again (it copies your routes into RynthAI's RynthSuite\\<server>\\Nav folder), or put %s.nav there yourself. Hunting where you stand meanwhile.", tostring(said), name)
	end
	return ok
end

-- The loot profile: RynthAI's Auto-Loot loads the .utl of that name from Pyreal's loot folder (/vt loot load).
function R.loot_profile(file)
	file = tostring(file or "")
	if file == "" then
		return true
	end
	local name = string.gsub(file, "%.utl$", "")
	local okw, said = word("/vt loot load " .. name)
	local failed = not okw
	if failed then
		C.say("RynthAI's looting: %s Run Big Brother's Setup again (it copies your loot profiles into RynthAI's RynthSuite\\<server>\\Loot folder), or put %s.utl there yourself.", tostring(said), name)
		return false, tostring(said)
	end
	return true
end

-- What you changed in RynthAI's own window, back into Big Brother: RynthAI's settings as it shows them (Pyreal's
-- units: metres, percents, yes/no), each to Tank's name and units. Answers { name = value } of those that differ.
local BACK = {
	{ "combat", "range", "AttackDistance", "metres" },
	{ "combat", "approach", "ApproachDistance", "metres" },
	{ "combat", "summon", "SummonPets", "bool" },
	{ "combat", "pet_monsters", "PetMonsterDensity", "count" },
	{ "vitals", "health_below", "Recharge-Norm-HitP", "count" },
	{ "vitals", "stamina_below", "Recharge-Norm-Stam", "count" },
	{ "vitals", "mana_below", "Recharge-Norm-Mana", "count" },
}
local function setting(st, key)
	local s = st and st.settings
	if type(s) ~= "table" then
		return nil
	end
	return s[key]
end
function R.read_back(values)
	local out = {}
	if not R.on() then
		return out
	end
	for _, b in ipairs(BACK) do
		local v = setting(state_of(b[1]), b[2])
		if v ~= nil then
			if b[4] == "metres" then
				v = tonumber(v) and tonumber(v) / 240 or nil
			elseif b[4] == "bool" then
				v = v == true or v == "yes" or v == "True" or v == "true"
			else
				v = tonumber(v)
			end
			local now = values and values[b[3]]
			local differs = v ~= nil and now ~= nil and (type(v) == "number" and math.abs(v - (tonumber(now) or 0)) > 1e-4 or type(v) ~= "number" and v ~= now)
			-- (Not what Big Brother itself just wrote: that's its own value coming back.)
			if differs and not (R.sent ~= nil and R.sent[b[3]] ~= nil and R.sent[b[3]] == now) then
				out[b[3]] = v
			end
		end
	end
	return out
end

-- Choosing the engine (Hunt tab). Switching stops what the old one was doing; the new one starts as you left it.
function R.choose(name)
	local was = R.name()
	if name ~= R.TANK and name ~= R.RYNTH then
		return
	end
	if (name == R.RYNTH) == (C.S.engine == R.RYNTH) then
		return
	end
	local T = require("tank")
	local mode = was == "RynthAI" and R.mode or (C.tank and C.tank.mode) or "stopped"
	-- The old one stopped.
	if was == "RynthAI" then
		R.mode, R.paused = "stopped", false
		R.apply()
	else
		pcall(function() T.ask("bb_do", { what = "stop" }) end)
	end
	C.S.engine = name
	C.save()
	-- RynthAI chosen while Pyreal has it paused (no plugin may press Start): Tank goes on for now, as at login.
	R.held = name == R.RYNTH and R.available() and R.engine_phase() == "paused"
	if R.held then
		require("pyauto").clear_all()
		C.say("RynthAI is your hunting engine. Pyreal has it paused, and no plugin may press its Start: Tank hunts for Big Brother until you press Start on RynthAI's panel.")
	end
	if R.on() then
		R.put_all(T.values)
		if T.values ~= nil and T.values.LootProfile ~= nil then
			R.loot_profile(T.values.LootProfile)
		end
	end
	C.say("Hunting engine: %s. %s", R.name() == "RynthAI" and R.RYNTH or R.TANK,
		R.name() == "RynthAI" and "Big Brother writes its Hunt tab settings into RynthAI; you never have to open RynthAI's window (you can)."
			or "Tank hunts, as before.")
	if mode == "hunting" or mode == "monitoring" then
		pcall(function() T.ask("bb_do", { what = mode == "hunting" and "hunt" or "monitor" }) end)
	end
end

return R
