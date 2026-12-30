-- Dying: logging out, recalling, or corpse recovery (rebuff, run back, take everything from the body, log out).

local C = require("core")
local R = require("restock")
local T = require("tank")
local V = require("travel")
local D = { status = "" }

-- Shares of health: out of danger, hurt enough to stop and heal, and bad enough to leave at once.
local WELL, HURT, DANGER = 0.9, 0.6, 0.2
local DEATHS, BUFF_WAIT, LOOT_WAIT = 2, 480, 900

local function share(v)
	local h = game.player[v]
	return h ~= nil and (h.max or 0) > 0 and (h.current or 0) / h.max or 1
end
local function health()
	return share("health")
end
-- How full health, stamina and mana must be before running back, and how long to wait for them.
local READY_HEALTH, READY_WAIT = 0.9, 180
local function say(fmt, ...)
	D.status = string.format(fmt, ...)
	-- The steps, in Debug mode; what came of it is said by tell().
	C.info("Death: %s.", D.status)
end
local function tell(fmt, ...)
	D.status = string.format(fmt, ...)
	C.say("Death: %s.", D.status)
end
-- What came of it, for the player to find at the next login.
local function report(fmt, ...)
	C.S.death_report = os.date("%b %d %H:%M") .. ": " .. string.format(fmt, ...)
	C.save()
end

-- Logs out, tried again while the server is not ready to. Inside a task.
function D.logout()
	T.ask("bb_do", { what = "stop" })
	local why = nil
	for try = 1, 4 do
		if not C.in_world() and try > 1 then
			return true
		end
		local made, p = pcall(session.logout)
		if made then
			local ok, r = pawait(p)
			if ok then
				return true
			end
			why = r
		else
			why = p
		end
		task.sleep(3000)
	end
	tell("could not log out (%s)", tostring(why))
	return false
end

-- Waits to stand at the lifestone. Answers whether the character does.
-- Deaths this close together while "keeping hunting" stop the hunt (26 Dec 01:17-01:27: 18 deaths by the Hell Bovines).
D.SPIRAL_SECS = 600
local function risen(before)
	local up = C.wait_for(function()
		return (C.arrivals() > before and C.alive() and C.in_world()) or not C.loaded
	end, 30)
	task.sleep(2000)
	return up and C.loaded and C.alive()
end

-- Healed before running back: Tank monitors (a heal spell, or a rest without one) until health is back up.
-- Stamina and mana aren't waited for: buffing makes its own mana. Answers true, or false and why.
local function recover_vitals()
	local function ready()
		return share("health") >= READY_HEALTH
	end
	if ready() then
		return true
	end
	say("healing before going back")
	T.ask("bb_do", { what = "monitor" })
	C.wait_for(function() return ready() or C.cancelled or not C.alive() end, READY_WAIT)
	T.ask("bb_do", { what = "stop" })
	if C.cancelled then
		return false, "cancelled"
	elseif not C.alive() then
		return false, "you died again"
	elseif share("health") < READY_HEALTH then
		return false, string.format("health is still at %d%% after %d seconds", math.floor(share("health") * 100), READY_WAIT)
	end
	return true
end

-- Every buff cast again (`missing`: only those gone or under five minutes). Answers true once Tank has buffed and
-- finished, or false and why.
local function rebuff(missing)
	say(missing and "casting the buffs you're missing before going back" or "buffing before going back")
	local ok, why = T.ask("bb_do", { what = "buff", all = not missing })
	if not ok then
		return false, tostring(why)
	end
	-- Tank takes a moment to start buffing (it may rest for mana first): waited for, then waited out.
	local started = C.wait_for(function() return C.ask_tank().mode == "buffing" or C.cancelled end, missing and 5 or 15)
	if C.cancelled then
		return false, "cancelled"
	elseif not started and missing then
		return true -- (nothing was missing)
	elseif not started then
		return false, "Tank didn't start buffing"
	end
	local stop = os.clock() + BUFF_WAIT
	while os.clock() < stop and not C.cancelled and C.alive() do
		task.sleep(1500)
		if C.ask_tank().mode ~= "buffing" then
			return true
		end
	end
	T.ask("bb_do", { what = "stop" })
	if C.cancelled then
		return false, "cancelled"
	elseif not C.alive() then
		return false, "you died again"
	end
	return false, "buffing took too long"
end

-- Healed, then the buffs that are gone cast again: for going back into a group boss's arena (uber.lua). Not all of
-- them: with the Enduring Enchantment augmentation a death takes none (27 Dec 01:03); without it, all are gone.
-- Answers true, or false and why.
function D.make_ready()
	local ok, why = recover_vitals()
	if not ok then
		return false, why
	end
	return rebuff(true)
end

-- Tank heals, without fighting, until the character is well. Answers false when it is no use.
local function heal()
	C.info("Death: stopping to heal.")
	T.ask("bb_do", { what = "monitor" })
	local safe = true
	C.wait_for(function()
		safe = health() >= DANGER
		return health() >= WELL or not safe or C.cancelled or not C.alive()
	end, 30)
	T.ask("bb_do", { what = "stop" })
	return safe and C.alive()
end

-- The character's own body, when it is in sight.
local function in_sight()
	return game.world:first({ name = "Corpse of " .. tostring(game.player.name), sort = "distance", within = 60 })
end

-- Where the game says the character last died outdoors (its /corpse): the place and its words, or nil.
-- Inside a task.
local told, told_at = nil, -100
local function ask_game()
	local asked = os.clock()
	if not C.type("/corpse") then
		return nil
	end
	C.wait_for(function() return told_at >= asked end, 4)
	if told_at < asked then
		return nil
	end
	return told and told.place, told and told.words
end

-- Where the last body lies: as BigBrother noted it, else Tank, else the game. Answers the place, or nil and
-- why. Inside a task.
local DAY = 86400
function D.find_body()
	if C.S.body ~= nil then
		return C.S.body
	end
	local ok, t = T.ask("bb_body")
	if ok and type(t) == "table" and type(t.at) == "table" and t.at.cell ~= nil and os.time() - (t.died or 0) < DAY then
		C.info("Death: Tank knows where you last died.")
		return { cell = t.at.cell, x = t.at.x, y = t.at.y, z = t.at.z }
	end
	local place, words = ask_game()
	if place == nil then
		return nil, "neither Big Brother nor the game knows where your body is. The game only remembers deaths outdoors"
	elseif words == C.S.body_done then
		return nil, "the only body the game knows of, at " .. words .. ", is one you already got back"
	end
	C.info("Death: the game says your body is at %s.", words)
	return { ns = place.ns, ew = place.ew }
end

-- To the landblock the body lies in (or in sight of it, where only map coordinates are known), healing on the way. Answers true, or false and why.
local function approach(body)
	local block = body.cell ~= nil and math.floor(body.cell / 0x10000) or nil
	for _ = 1, 10 do
		C.hold = nil
		local going = true
		C.spawn("death", function()
			while going do
				local p = game.player.position
				if C.in_world() and p ~= nil and p.cell ~= nil then
					local h = health()
					C.hold = (math.floor(p.cell / 0x10000) == block or in_sight() ~= nil) and "near" or h < DANGER and "danger" or h < HURT and "hurt" or nil
					if C.hold ~= nil then
						going = false
						nav.stop()
						return
					end
				end
				task.sleep(300)
			end
		end)
		task.sleep(350)
		local ok, why = true, nil
		if C.hold == nil then
			if C.S.ls_tie == nil and not D.tie_tried then
				-- Where Lifestone Recall goes isn't known: cast it once and see (it is often right by where you hunt).
				D.tie_tried = true
				local okp, plan = pawait(nav.plan(body.cell ~= nil and body or { ns = body.ns, ew = body.ew }))
				local secs = okp and type(plan) == "table" and tonumber(plan.seconds) or nil
				if secs == nil or secs > 90 then
					V.probe_tie()
				end
			end
			ok, why = V.to(body)
		end
		going = false
		local held = C.hold
		C.hold = nil
		if C.cancelled then
			return false, "cancelled"
		elseif not C.alive() then
			return false, "you died on the way"
		elseif held == "near" or (held == nil and ok) then
			return true
		elseif held == "danger" then
			return false, "too dangerous to go on"
		elseif held == "hurt" then
			if not heal() then
				return false, "too dangerous to go on"
			end
		else
			return false, why
		end
	end
	return false, "kept being hurt on the way"
end

-- Tank walks to the body, fighting what comes near, and takes everything. Answers true, or false and why.
local function take(body)
	-- The body itself, once it is seen, says just where it lies.
	local o = nil
	C.wait_for(function()
		o = in_sight()
		return o ~= nil or body.cell ~= nil or C.cancelled
	end, 8)
	if o ~= nil and o.position ~= nil then
		local p = o.position
		body = { cell = p.cell, x = p.x, y = p.y, z = p.z }
	elseif body.cell == nil then
		return false, "it is not where the game said. It may have decayed, or you may have died indoors since"
	end
	say("near your body: Tank is fetching it")
	local st = C.ask_tank()
	local ok, why = T.ask("bb_do", { what = "recover", at = body })
	if not ok then
		return false, why
	end
	local stop = os.clock() + LOOT_WAIT
	task.sleep(1500)
	while os.clock() < stop do
		if C.cancelled then
			return false, "cancelled"
		elseif not C.alive() then
			return false, "you died on the way"
		elseif health() < DANGER then
			return false, "too dangerous to go on"
		end
		st = C.ask_tank()
		if (st.recovered or 0) > 0 then
			return true
		elseif not st.corpse then
			return false, "your body was not found, or could not be reached"
		elseif not st.running then
			return false, "Tank stopped" .. (st.why and (": " .. st.why) or "")
		end
		task.sleep(700)
	end
	return false, "it took too long"
end

-- The whole of it, from wherever the character stands alive. Inside a task. At its end it logs out, or
-- with `to_mp` (the player's button) recalls to the Marketplace; not when cancelled, or dead again (which is
-- dealt with by itself).
function D.recover(to_mp)
	local body, none = D.find_body()
	if body == nil then
		D.status = "no body to go back for"
		C.say("Death: %s.", none)
		return
	end
	local ok, why = false, "Big Brother was busy"
	local ended, unready = nil, false
	if C.job == nil then
		T.ask("bb_do", { what = "stop" })
	end
	local ran, busy = C.run("corpse recovery", function()
		-- Ready first: healed and rested, then buffed. Never run back unready.
		local ready, not_ready = recover_vitals()
		if ready and C.S.corpse_buff ~= false then
			ready, not_ready = rebuff()
			if ready then
				-- Buffing costs mana and stamina: back up before going.
				ready, not_ready = recover_vitals()
			end
		end
		if not ready then
			why, unready = not_ready, true
			ended = not_ready == "cancelled"
			if not ended then
				tell("not running back: %s. Get ready yourself, then press Recover Body", tostring(not_ready))
				C.toast("Corpse recovery stopped: %s. Big Brother won't run back unready.", tostring(not_ready))
			end
			T.ask("bb_do", { what = "stop" })
			return "stay"
		end
		if C.cancelled then
			why = "cancelled"
		else
			say("running back to your body")
			ok, why = approach(body)
			if ok then
				ok, why = take(body)
			end
		end
		ended = C.cancelled
		T.ask("bb_do", { what = "stop" })
		return "stay"
	end)
	C.hold = nil
	if not ran then
		C.say("%s.", tostring(busy))
		return
	end
	if unready and not ended then
		-- Left where it is, alive and not logged out, for the player to get ready.
		return
	elseif ended or why == "cancelled" then
		tell(to_mp and "corpse recovery cancelled" or "corpse recovery cancelled; you are not logged out")
		return
	elseif not ok and (why == "you died on the way" or not C.alive()) then
		-- The new death is dealt with by itself.
		return
	end
	if ok then
		C.S.body = nil
		C.S.body_deaths = 0
		-- The game goes on naming this one until the next death outdoors.
		local _, words = ask_game()
		C.S.body_done = words or C.S.body_done
		C.save()
	end
	if to_mp then
		tell(ok and "got everything back; recalling to the Marketplace" or "did not get your body back (%s); recalling to the Marketplace", tostring(why))
		-- A job of its own, so Cancel stops it and nothing else starts meanwhile.
		C.run("the recall to the Marketplace", function()
			local there, err = false, nil
			for _ = 1, 3 do
				there, err = C.recall(function() return C.type("/mp") end)
				if there or C.cancelled or not C.alive() then
					break
				end
			end
			D.status = (ok and "got everything back" or "did not get your body back (" .. tostring(why) .. ")") .. (there and ", and at the Marketplace" or "")
			if not there and C.alive() then
				C.say("Could not recall to the Marketplace: %s.", tostring(err))
			end
			return "stay"
		end)
		return
	end
	if ok then
		report("got everything back from your body, and logged out")
		tell("got everything back; logging out")
	else
		report("did not get your body back (%s), and logged out", tostring(why))
		tell("did not get your body back (%s); logging out", tostring(why))
	end
	D.logout()
end

-- A death -------------------------------------------------------------------------------------------

local handled_at, nothing_left, arrived_at, low = -100, -100, -100, 0

-- The game says nothing was left behind.
C.on("chat.line", function(e)
	local text = e.text or ""
	if e.kind == "tell" or e.kind == "speech" or e.kind == "fellowship" or e.kind == "allegiance" or e.kind == "emote" then
		return
	end
	if string.find(text, "^%s*The last time you died outside, your corpse was located at") then
		local place, words = V.read(text)
		told, told_at = place and { place = place, words = words } or nil, os.clock()
	elseif string.find(text, "^%s*We're sorry, but we have no record of your last outside corpse") then
		told, told_at = nil, os.clock()
	end
	if e.kind ~= "tell" and e.kind ~= "speech" and string.find(e.text or "", "You do not need to recover your corpse", 1, true) then
		nothing_left = os.clock()
	end
end)

function D.died()
	if not C.loaded or os.clock() - handled_at < 15 then
		return
	end
	handled_at = os.clock()
	-- (The story is written in a task of its own: it takes a few frames.)
	local body_at = game.player.position
	C.spawn("dafuq", function()
		pcall(function() require("dafuq").died() end)
		pcall(function() require("dafuq").add_body(body_at) end)
	end)
	local before = C.arrivals()
	local p = game.player.position
	local recovering = C.job == "corpse recovery"
	D.tie_tried = false
	-- (When, for a loop partway: the quest you died in is where it carries on.)
	C.died_at = os.clock()
	C.cancel("death")
	pcall(function() require("guardian").died(p) end)
	if p ~= nil and p.cell ~= nil then
		C.S.body = { cell = p.cell, x = p.x, y = p.y, z = p.z }
		C.S.body_done = ""
		C.S.body_deaths = recovering and (C.S.body_deaths or 0) + 1 or 0
		-- (Saved in a frame of its own: the whole settings are written, and this frame has had the rest.)
		C.spawn("death", function()
			C.breathe(math.huge)
			C.save()
		end)
	end
	local how = C.S.death
	local fetch = how == C.DEATH_BODY_OUT
	-- Dying during a quest script or a loop isn't dying while hunting: "Keep hunting" would hunt where you come back to
	-- life, which is nowhere you chose. (26 Dec 01:16: died in the Hive Eviscerator Burrow on the Coin run, came back at
	-- your lifestone by the Hell Bovines, and Tank "kept hunting" there: out into the field and dead, 18 times over.)
	-- Hunting stops where you come back instead; the loop hands in what it collected (loops.lua).
	-- And dying 3 times in 10 minutes while "keeping hunting" stops it too: a death that only leads to the next one.
	D.recent = D.recent or {}
	local now_t = os.time()
	local kept = {}
	for _, t0 in ipairs(D.recent) do
		if now_t - t0 <= D.SPIRAL_SECS then
			kept[#kept + 1] = t0
		end
	end
	kept[#kept + 1] = now_t
	D.recent = kept
	local okq, QSd = pcall(require, "qscript")
	local okl, Ld = pcall(require, "loops")
	local questing = (okq and QSd.running ~= nil) or (okl and Ld.running ~= nil)
	-- (How many deaths stop it is yours to set, 0 for never: 27 Dec 01:55, three deaths stopped a hunt set to Keep hunting,
	-- with nothing to change it by and only a line that had scrolled away to say so.)
	local limit = math.floor(tonumber(C.S.death_limit) or 5)
	local spiral = limit > 0 and #kept >= limit
	-- What was being hunted, and where, as the deaths began: gone back to after a rest.
	if D.going then
		-- (On the way back from a rest: it's still that spot.)
	elseif C.tank.mode == "hunting" and not questing then
		local A = require("anchor")
		if A.spot ~= nil and A.applies() then
			D.meant = { cell = A.spot.cell, x = A.spot.x, y = A.spot.y, z = A.spot.z }
		elseif D.meant == nil or #kept == 1 then
			D.meant = p ~= nil and p.cell ~= nil and { cell = p.cell, x = p.x, y = p.y, z = p.z } or nil
		end
	elseif #kept == 1 and not questing then
		D.meant = nil
	end
	-- A group boss's arena: dying there is part of it, and its step goes back in (as many times as you set), so it is
	-- no spiral, and nothing is stopped for good. Tank is held till you're up, or it would run for the arena itself.
	if okq and QSd.running ~= nil and QSd.current_step ~= nil and QSd.current_step.op == "boss" then
		D.recent = {}
		D.up = false
		T.ask("bb_do", { what = "stop" })
		C.spawn("death", function()
			risen(before)
			T.ask("bb_do", { what = "stop" })
			D.up = true
		end)
		return
	end
	local again = okq and not spiral and QSd.goes_back()
	local quest, nth, of = okq and QSd.running, 0, 0
	if again then
		QSd.fall()
		D.holding = true
		nth, of = QSd.backs, QSd.back_tries()
	elseif spiral and okq and QSd.running ~= nil then
		pcall(function() require("society").stop_all("you died") end)
		QSd.stop()
	end
	if C.death_keeps_hunting(how) and (questing or spiral) then
		T.ask("bb_do", { what = "stop" })
		if spiral then
			D.recent = {}
		end
		local why = questing and "You died during a quest: hunting stops where you come back (Keep hunting is for hunting sessions)."
			or string.format("Hunting is stopped: you died %d times in %d minutes. Start Hunting goes on; Hunt tab, When you die, sets how many deaths stop it.", #kept, math.floor(D.SPIRAL_SECS / 60))
		if spiral and not questing then
			D.stopped_why = nil
			C.spawn("death", function() D.rest(before, #kept) end)
			return
		end
		-- (On a callout answered while hunting: it's gone back to by itself, so nothing says it stopped for good.)
		local CO = require("callouts")
		local owed = questing and CO.busy ~= nil and CO.owed ~= nil
		if owed then
			why = "You died on the callout. Going back to hunting."
		end
		if again then
			owed = true
			why = string.format("You died. Going back to %s once you're up, healed and buffed (%d of %d).", tostring(quest), nth, of)
		end
		D.stopped_why = not owed and why or nil
		D.holding = true
		C.spawn("death", function()
			C.toast("%s", why)
			if risen(before) then
				-- (Tank, back to life, would go back on its own: stopped again. Said again too, now you can see it.)
				T.ask("bb_do", { what = "stop" })
				pcall(function() ui.toast(why, 10) end)
				report(again and "died during a quest, and went back to it" or owed and "died on a callout, and went back to hunting" or questing and "died during a quest; hunting stopped where you came back" or "died %d times in %d minutes; hunting stopped", #kept, math.floor(D.SPIRAL_SECS / 60))
			end
			D.holding = nil
		end)
		return
	end
	-- Keep hunting (with the body first, or not), or stop where you come back: Tank does it itself.
	if C.death_keeps_hunting(how) or how == C.DEATH_STOP or how == "off" then
		return
	end
	C.spawn("death", function()
		C.toast("You died: %s.", fetch and "corpse recovery is on. Press Cancel to stop it" or how == "logout" and "logging out" or how)
		T.ask("bb_do", { what = "stop" })
		-- What was being done ends first.
		C.wait_for(function() return C.job == nil end, 10)
		local up = risen(before)
		if up then
			-- Where dying brings the character back to life: the lifestone it last used.
			local q = game.player.position
			if q ~= nil and q.cell ~= nil then
				C.S.respawn = { cell = q.cell, x = q.x, y = q.y, z = q.z }
				C.save()
			end
		end
		if not fetch and how == "logout" then
			report("died, and logged out")
			D.logout()
			return
		elseif not up then
			tell("you have not come back to life yet, so nothing more was done")
			return
		end
		if fetch then
			if nothing_left > handled_at - 2 then
				C.S.body = nil
				report("died with nothing left on your body, and logged out")
				tell("nothing was left on your body; logging out")
				D.logout()
			elseif (C.S.body_deaths or 0) >= DEATHS then
				report("gave up on your body after dying %d times on the way back, and logged out", C.S.body_deaths)
				tell("died %d times on the way back; logging out", C.S.body_deaths)
				D.logout()
			else
				D.recover()
			end
			return
		end
		local ok, why
		if how == "Lifestone Recall spell" then
			ok, why = R.cast_recall(R.LIFESTONE_RECALL)
			if ok then
				-- Where the spell lands is the lifestone it is tied to.
				local q = game.player.position
				if q ~= nil and q.cell ~= nil then
					C.S.ls_tie = { cell = q.cell, x = q.x, y = q.y, z = q.z }
					C.save()
				end
			end
		else
			ok, why = C.type(how == "marketplace" and "/mp" or how == "/hom to your mansion" and "/hom" or "/ls")
		end
		if not ok then
			C.say("Could not recall: %s", tostring(why))
		end
		C.say("Hunting is stopped. Press Start Hunting when you are ready.")
	end)
end

-- Too many deaths, close together: to the Marketplace (/mp, at once and no spell), where nothing can reach you; the
-- lifestone may be in reach of what kills you (27 Dec: stopped at one by the Hell Bovines, and killed there all
-- evening). Then, unless that's switched off, rested, buffed, and back to hunting where the deaths began. Each rest
-- in a row is longer. Inside a task. `before`: the arrivals counted when you died; `n`: the deaths.
D.RESTS, D.REST_AGAIN = { 5, 10, 20, 30 }, 3600
function D.rest(before, n)
	local back, go = D.meant, C.S.death_rest ~= false and D.meant ~= nil
	local mins = math.floor(D.SPIRAL_SECS / 60)
	local now_t = os.time()
	D.rests = go and ((D.rested_at ~= nil and now_t - D.rested_at < D.REST_AGAIN) and (D.rests or 0) + 1 or 1) or 0
	local wait = D.RESTS[math.min(math.max(D.rests, 1), #D.RESTS)]
	local why = go and string.format("You died %d times in %d minutes. Resting in the Marketplace for %d minutes, then buffing and going back to hunting. Start Hunting goes on now; Cancel stays stopped.", n, mins, wait)
		or string.format("Hunting is stopped: you died %d times in %d minutes. Start Hunting goes on; Hunt tab, When you die, sets how many deaths stop it.", n, mins)
	D.stopped_why = why
	C.toast("%s", why)
	-- (Alive in the world is enough after half a minute: an arrival missed mustn't end the hunt for the night.)
	if not risen(before) and not C.wait_for(function() return C.alive() and C.in_world() and not C.in_portal_space() end, 120) then
		return
	end
	T.ask("bb_do", { what = "stop" })
	pcall(function() ui.toast(why, 10) end)
	report(go and "died %d times in %d minutes; resting in the Marketplace" or "died %d times in %d minutes; hunting stopped", n, mins)
	-- (What was being done ends first.)
	C.wait_for(function() return C.job == nil end, 10)
	local ready = false
	local ran = C.run("resting after " .. n .. " deaths", function()
		local ok, no = false, nil
		for _ = 1, 3 do
			ok, no = C.recall(function() return C.type("/mp") end, 15)
			if ok or C.cancelled or not C.alive() then
				break
			end
		end
		if not ok and not C.cancelled then
			C.say("Death: couldn't get to the Marketplace (%s).", tostring(no))
		end
		if not go or C.cancelled then
			return "stay"
		end
		local till = os.clock() + wait * 60
		while os.clock() < till and not C.cancelled and C.alive() do
			task.sleep(1000)
			if C.ask_tank().mode == "hunting" then
				return "stay" -- (Start Hunting pressed.)
			end
		end
		if C.cancelled or not C.alive() then
			return "stay"
		end
		D.rested_at = os.time()
		local buffed, no2 = rebuff()
		if not buffed and not C.cancelled then
			C.say("Death: not every buff was cast (%s); going back to hunting anyway.", tostring(no2))
		end
		ready = not C.cancelled and C.alive()
		return "stay"
	end)
	if not ran or not ready then
		if go and T.mode() ~= "hunting" then
			D.stopped_why = string.format("Hunting is stopped: you died %d times in %d minutes. Start Hunting goes on.", n, mins)
		end
		return
	end
	local began = os.clock()
	C.toast("Rested: going back to hunting.")
	D.going = true
	pcall(function() require("callouts").go_back(back, true) end)
	D.going = nil
	if not C.halted(began) and T.mode() ~= "hunting" then
		T.hunt(true, back)
	end
end

C.on("character.death", D.died)

-- Why hunting is stopped after deaths, for the top of the Home tab, until it's started again.
function D.stopped_words()
	if D.stopped_why ~= nil and T.mode() ~= "stopped" and C.alive() then
		D.stopped_why = nil
	end
	return D.stopped_why or ""
end

-- A death the count of deaths does not tell of.
function D.tick()
	local h = game.player.health
	if h ~= nil and (h.max or 0) > 0 and (h.current or 1) <= 0 then
		-- Seen twice, and not as the character is only coming into the world.
		low = low + 1
		if low >= 2 and os.clock() - arrived_at > 15 then
			D.died()
		end
	else
		low = 0
	end
end

-- At login: what came of the last death.
function D.arrive()
	arrived_at, low, D.status = os.clock(), 0, ""
	if (C.S.death_report or "") ~= "" then
		C.say("Last time you played, %s.", C.S.death_report)
		C.S.death_report = ""
		C.save()
	end
end

return D
