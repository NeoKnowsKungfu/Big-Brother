-- Group bosses called out in chat (Uber Bellas): into the caller's fellowship, to the one who opens the way, through
-- the portal that opens, the fight, the reward. What Conquest has told (its patch notes of 20 July and 1 September, and
-- players' chat): six at most, the first six of the fellowship through the portal after its NPC locks it; level 180,
-- ENL 2; green warnings in chat during the fight; the reward from Ambassador Fehyin himself. What nobody has written
-- down isn't guessed at here: the portal is the one that opens by him, and its name is learned the first time through.

local C = require("core")
local QS = require("qscript")
local P = require("portals")
local UB = { story = {}, changed = true }

UB.ASK_WAIT = 90 -- seconds for an invite after "xp"
UB.ENTER_WAIT = 1200 -- ... for the portal to open (someone fetches the jaw, the group gathers)
UB.TALK_EVERY = 120 -- ... between talks to its NPC while waiting
UB.BOSS_MOST = 3600 -- ... in the arena, each time in
UB.BACK_IN = 10 -- times back in after dying or getting out of it, till you set your own (Callouts)
UB.NEAR = 60 -- metres from the NPC its portal opens within
UB.GONE = 15 -- seconds his corpse lies there with no living one about: beaten

local function low(s)
	return string.lower(tostring(s or ""))
end
local function say(fmt, ...)
	C.say("Group boss: " .. fmt, ...)
end
-- What was heard and met on the run, for Collect Logs: how the next version learns the fight.
local function note(fmt, ...)
	local ok, text = pcall(string.format, fmt, ...)
	UB.story[#UB.story + 1] = os.date("%H:%M:%S ") .. (ok and text or tostring(fmt))
	while #UB.story > 150 do
		table.remove(UB.story, 1)
	end
end

-- Whether a line calls a group together (against one that only talks of it): "LF2M for Uber Bellas", "running uber
-- bellas, xp for invite, 5 slots", "1 spot open for uber bellas"; not "what's the timer on Uber Bellas?", "how much xp
-- we get from uber bellas?", nor one for later tonight.
local CALLS = { "lfm", "lf ?%d+ ?m?", "lf an?y? ", "lf %a* ?few", "iso ", "looking for", "need %d", "need an? ", "need a few", "%d ?more", "slots?", "spots?",
	"room for", "xp me", "xp for", "xp on me", "xp to join", "forming", "for group", "running ", "%d/6", "last call" }
local LATER = { "tomorrow", "tonight", "later", "timer", "how much", "next week", "yesterday", "last night", " full", "filled", "thanks", "ty for" }
function UB.recruiting(said)
	local s = " " .. low(said) .. " "
	for _, w in ipairs(LATER) do
		if string.find(s, w, 1, true) then
			return false
		end
	end
	for _, w in ipairs(CALLS) do
		if string.find(s, "[^%a]" .. w) then
			return true
		end
	end
	return false
end

-- Your fellowship; whether `who` is in it.
local function fellowship()
	return game.player.fellowship
end
function UB.with(who)
	local f = fellowship()
	for _, m in ipairs(f and f.members or {}) do
		if low(m.name) == low(who) then
			return true
		end
	end
	return false
end

-- How many times to go back in after dying (Callouts: Go back in after dying).
function UB.tries()
	local c = C.S.callouts
	return math.max(0, math.min(50, math.floor(tonumber(type(c) == "table" and c.tries) or UB.BACK_IN)))
end

-- What keeps you out (the guide's level and ENL), or nil.
function UB.lacks(key)
	for _, g in ipairs(require("guide").all()) do
		if g.key == key then
			local EN = require("enlighten")
			if g.level ~= nil and EN.level() < g.level then
				return string.format("it asks level %d and you're %d", g.level, EN.level())
			elseif g.enl ~= nil and EN.count() < g.enl then
				return string.format("it asks ENL %d and you're ENL %d", g.enl, EN.count())
			end
		end
	end
	return nil
end

-- Into `who`'s fellowship (nil: Run It Now, with the group you're in). Asked before hunting is stopped: no invite, and
-- nothing was given up for it. Your own fellowship is left only with `leave`. Inside a task. Answers true, or false and why.
function UB.join(who, leave)
	if who == nil then
		if fellowship() == nil then
			return false, "you're in no fellowship: join the group's (or make one), then Run It Now"
		end
		return true
	end
	if UB.with(who) then
		return true
	end
	if fellowship() ~= nil then
		if not leave then
			return false, "you're in another fellowship; tick Leave my fellowship for it (Callouts) to go anyway"
		end
		local ok, why = pawait(social.fellowship_quit())
		if not ok and fellowship() ~= nil then
			return false, "couldn't leave your fellowship (" .. tostring(why) .. ")"
		end
	end
	local F = require("fellow")
	F.expect(who, UB.ASK_WAIT)
	C.type("/tell " .. who .. ", xp")
	say("told %s \"xp\"; waiting up to %d seconds for the invite.", who, UB.ASK_WAIT)
	C.wait_for(function() return fellowship() ~= nil or C.halted(F.asked_at) end, UB.ASK_WAIT)
	F.expect(nil)
	if fellowship() == nil then
		return false, "no invite from " .. who
	end
	return true
end

-- The NPC in sight, by a part of the name ("Fehyin": "Ambassador Fehyin"), or nil.
local function person(part, within)
	local ok, list = pcall(function() return game.world:find({ name_contains = part, sort = "distance", within = within or 200 }) end)
	for _, o in ipairs(ok and type(list) == "table" and list or {}) do
		if o.class ~= "Player" and o.class ~= "Portal" and o.class ~= "Corpse" and not string.find(tostring(o.name), "^Corpse of ") then
			return o
		end
	end
	return nil
end
local function portals_by(at)
	local out = {}
	local ok, list = pcall(function() return game.world:find({ class = "Portal", sort = "distance", within = 150 }) end)
	for _, o in ipairs(ok and type(list) == "table" and list or {}) do
		if o.position ~= nil and (QS.dist(o.position, at) or 999) <= UB.NEAR then
			out[#out + 1] = o
		end
	end
	return out
end
-- Whether a portal is one of the town's own: learned standing here before, to the Town Network, or a player's.
local function town_own(o)
	local n = low(o.name)
	if n == "gateway" or string.find(n, "town network", 1, true) or string.find(n, "^portal to ") then
		return true
	end
	for _, k in ipairs(P.list()) do
		if low(k.name) == n and P.block(k.from) == P.block(o.position) then
			return true
		end
	end
	return false
end
-- The portal that opened by the NPC at `at`: the one taken before; else one not there when you came (`before`: ids);
-- else one that isn't the town's own. `wrong`: ids that led elsewhere. Nil when there's none yet.
function UB.portal(part, at, before, wrong)
	local known = (C.S.uber_portals or {})[low(part)]
	local fresh, other = nil, nil
	for _, o in ipairs(portals_by(at)) do
		if not (wrong and wrong[o.id]) then
			if known ~= nil and low(o.name) == low(known) then
				return o
			end
			if not town_own(o) then
				if before ~= nil and not before[o.id] then
					fresh = fresh or o
				else
					other = other or o
				end
			end
		end
	end
	return fresh or other
end

local heard, listening = {}, false
-- Talks to the NPC in sight; answers what it said to you.
local function talk(o)
	local near = QS.to_object(o, 3)
	if near == nil then
		return nil
	end
	pcall(function() require("where").saw(near) end)
	heard, listening = {}, true
	pawait(act.use(near.id))
	task.sleep(4000)
	listening = false
	local said = {}
	for _, l in ipairs(heard) do
		if string.find(l, tostring(near.name), 1, true) == 1 then
			said[#said + 1] = l
		end
	end
	if #said > 0 then
		C.info("%s", string.sub(table.concat(said, " / "), 1, 300))
	end
	return table.concat(said, " ")
end

-- The run's own state: won (the reward or its stamp heard), and the boss's words to watch for.
UB.won, UB.watch, UB.giver = nil, nil, nil
local seen_at = {}
-- Lines of the arena that are the fight's own warnings (green: Pyreal's "default"), not your kills and pay.
local NOT_WARNING = { "^You have killed", "^You've banked", "^You've stamped", " is now level ", " gives you ", "^Your ", "last strength", "^You gain", "^You've earned",
	"^You receive", "is recalling", "has killed", "^%[" }
function UB.warning(e)
	if tostring(e.kind) ~= "default" and tostring(e.kind) ~= "broadcast" then
		return nil
	end
	local text = (string.gsub(tostring(e.text or ""), "%s+$", ""))
	if text == "" then
		return nil
	end
	for _, w in ipairs(NOT_WARNING) do
		if string.find(text, w) then
			return nil
		end
	end
	return text
end
C.on("chat.line", function(e)
	if UB.watch == nil and not listening then
		return
	end
	local text = tostring(e.text or "")
	if e.kind == "channel" or e.kind == "tell" or e.kind == "speech" then
		return
	end
	if listening then
		heard[#heard + 1] = text
	end
	if UB.watch == nil then
		return
	end
	local l = low(text)
	if (string.find(l, "you've stamped", 1, true) and string.find(l, UB.watch.stamp, 1, true))
		or (UB.giver ~= nil and string.find(l, "^[^,\"]*" .. UB.giver .. " gives you ")) then
		UB.won = UB.won or text
		UB.paid = UB.paid or string.find(l, " gives you ", 1, true) ~= nil
		note("%s", text)
		return
	end
	if not UB.watch.fighting then
		return
	end
	local w = UB.warning(e)
	if w ~= nil and os.clock() - (seen_at[w] or -100) > 10 then
		seen_at[w] = os.clock()
		note("%s", w)
		pcall(function() ui.toast(string.sub(w, 1, 160), 5) end)
	end
end)

local DO = QS.DO
-- (Which script this step is of: a new run starts afresh.)
local function begin(giver)
	UB.won, UB.paid, UB.giver = nil, nil, giver and low(giver) or UB.giver
end

-- enter <NPC> @ place: to the NPC, talked to, then through the portal that opens by them.
function DO.enter(s)
	begin(s.a)
	UB.watch = { stamp = "zzz" }
	if person(s.a) == nil then
		local ok, why = QS.walk(s.at, function() return person(s.a) ~= nil end, s.a)
		if person(s.a) == nil then
			return false, ok and (s.a .. " isn't in sight where the town's portal leaves you") or why
		end
	end
	local at = person(s.a).position
	local before, wrong = {}, {}
	for _, o in ipairs(portals_by(at)) do
		before[o.id] = true
	end
	local began, talked, tries, told = os.clock(), -1000, 0, false
	local f = fellowship()
	while not QS.stopping and QS.give_up == nil do
		-- (Standing here is the step: people gather, someone fetches the jaw. The idle watchdog leaves it be.)
		if f ~= nil and fellowship() == nil then
			return false, "you're no longer in the fellowship"
		end
		local door = UB.portal(s.a, at, before, wrong)
		if door == nil then
			local npc = person(s.a)
			if npc ~= nil and os.clock() - talked >= UB.TALK_EVERY then
				talked = os.clock()
				local said = talk(npc)
				note("%s: %s", s.a, tostring(said))
			end
			door = UB.portal(s.a, at, before, wrong)
		end
		if door ~= nil then
			local from, name, id = P.block(game.player.position), door.name, door.id
			note("portal: %s", tostring(name))
			local near = QS.to_object(door, 3)
			if near ~= nil then
				heard, listening = {}, true
				pawait(act.use(id))
				C.wait_for(function() return P.block(game.player.position) ~= from and not C.in_portal_space() end, 20)
				listening = false
			end
			if P.block(game.player.position) ~= from then
				if QS.in_dungeon() then
					C.S.uber_portals = C.S.uber_portals or {}
					C.S.uber_portals[low(s.a)] = name
					C.save()
					say("inside, by %s.", tostring(name))
					return true
				end
				wrong[id] = true
				return false, tostring(name) .. " led somewhere else, outdoors"
			end
			tries = tries + 1
			local last = heard[#heard]
			if tries >= 6 then
				return false, string.format("%s didn't let you in%s", tostring(name), last and (": " .. string.sub(last, 1, 160)) or "")
			end
			talked = -1000
			local npc = person(s.a)
			if npc ~= nil then
				talk(npc)
			end
			task.sleep(5000)
		elseif not told then
			told = true
			say("by %s, waiting for the way in to open (up to %d minutes). Whoever leads hands in the Insatiable Eater Jaw.", s.a, math.floor(UB.ENTER_WAIT / 60))
		end
		if os.clock() - began >= UB.ENTER_WAIT then
			return false, string.format("no way in opened by %s in %d minutes", s.a, math.floor(UB.ENTER_WAIT / 60))
		end
		task.sleep(1000)
	end
	return false, QS.give_up or "stopped"
end

-- His corpse in sight, and no living one.
local function beaten(part)
	local ok, list = pcall(function() return game.world:find({ name_contains = part, within = 200 }) end)
	local corpse = false
	for _, o in ipairs(ok and type(list) == "table" and list or {}) do
		if o.class == "Monster" then
			return false
		elseif o.class == "Corpse" or string.find(tostring(o.name), "^Corpse of ") then
			corpse = true
		end
	end
	return corpse
end

-- boss <part of his name>: everything in the arena fought, him first, until he's beaten: his reward or stamp heard, or
-- his corpse there with none of him alive. Phases with only his helpers about are part of it, so nobody in sight is no
-- end. Dead or out of it, back in by the same way while it's open (the step before), UB.tries() times.
function DO.boss(s)
	if not QS.in_dungeon() then
		return false, "you're not in his dungeon"
	end
	local T = require("tank")
	local arena = P.block(game.player.position)
	UB.watch = { stamp = low(s.a), fighting = true }
	local began, corpse_at, backs = os.clock(), nil, 0
	local ok, why = false, nil
	local met = {}
	QS.hunting = true
	T.ask("bb_do", { what = "target", monster = s.a, on = true })
	local function hunt()
		if C.tank.mode ~= "hunting" and C.job == nil then
			T.ask("bb_do", { what = "hunt", quest = true })
		end
	end
	T.ask("bb_do", { what = "hunt", quest = true })
	say("in the arena: fighting everything, %s first. Watch for his green warnings (they pop up at the top too).", s.a)
	while not QS.stopping and QS.give_up == nil do
		if UB.won ~= nil then
			ok = true
			break
		end
		local here = game.player.position
		local inside = C.in_world() and C.alive() and not C.in_portal_space() and P.block(here) == arena
		if inside then
			hunt()
			local m = QS.foe_near(60)
			if m ~= nil and not met[m.name] then
				met[m.name] = true
				note("monster: %s", tostring(m.name))
			end
			if beaten(s.a) then
				corpse_at = corpse_at or os.clock()
				if os.clock() - corpse_at >= UB.GONE then
					ok = true
					break
				end
			else
				corpse_at = nil
			end
		elseif C.in_world() and C.alive() and not C.in_portal_space() then
			-- Out of the arena: beaten (the corpse was there), or you died or got out.
			if corpse_at ~= nil then
				ok = true
				break
			end
			-- (Up again after a death first: death.lua says when.)
			C.wait_for(function() return UB.won ~= nil or QS.stopping or (C.job == nil and require("death").up ~= false) end, 60)
			if UB.won ~= nil then
				ok = true
				break
			end
			backs = backs + 1
			note("out of the arena (%d)", backs)
			local step = nil
			for _, st in ipairs(QS.steps_now or {}) do
				step = st.op == "enter" and st or step
			end
			if step == nil or backs > UB.tries() then
				why = string.format("out of the arena %d time%s, and Go back in after dying is set to %d", backs, backs == 1 and "" or "s", UB.tries())
				break
			end
			say("out of the arena; healing, casting any buffs you lost and going back in while it's open (%d of %d).", backs, UB.tries())
			QS.hunting = false
			C.cancelled = false
			local set, unready = require("death").make_ready()
			if QS.stopping then
				break
			end
			if not set then
				C.info("Group boss: going back in as you are: %s.", tostring(unready))
			end
			T.ask("bb_do", { what = "monitor" })
			local won = UB.won
			local wait = UB.ENTER_WAIT
			UB.ENTER_WAIT = 120
			local good, in_again, w = pcall(DO.enter, step)
			UB.ENTER_WAIT = wait
			UB.won = UB.won or won
			UB.watch = { stamp = low(s.a), fighting = true }
			QS.hunting = true
			if not good or not in_again then
				why = "couldn't get back in (" .. tostring(good and w or in_again) .. ")"
				break
			end
			arena = P.block(game.player.position)
			began = os.clock() -- (UB.BOSS_MOST is for each time in.)
			T.ask("bb_do", { what = "target", monster = s.a, on = true })
			T.ask("bb_do", { what = "hunt", quest = true })
		end
		if os.clock() - began >= UB.BOSS_MOST then
			why = string.format("%s still up after %d minutes", s.a, math.floor(UB.BOSS_MOST / 60))
			break
		end
		task.sleep(1000)
	end
	T.ask("bb_do", { what = "monitor" })
	T.ask("bb_do", { what = "target", monster = s.a, on = false })
	QS.hunting = false
	UB.watch.fighting = false
	if ok then
		say("%s is beaten.", s.a)
		return true
	end
	UB.watch = nil
	return false, why or QS.give_up or "stopped"
end

-- reward <NPC> @ place: what they give for it, from them where you stand if they're in sight, else at their place.
-- Done already when the reward was heard.
function DO.reward(s)
	UB.giver = low(s.a)
	UB.watch = UB.watch or { stamp = "zzz" }
	local said = nil
	for _ = 1, 3 do
		if UB.paid or QS.stopping then
			break
		end
		if person(s.a) == nil then
			local ok, why = QS.walk(s.at, function() return person(s.a) ~= nil end, s.a)
			if person(s.a) == nil then
				UB.watch = nil
				return false, ok and (s.a .. " isn't in sight") or why
			end
		end
		said = talk(person(s.a))
		C.wait_for(function() return UB.paid end, 6)
	end
	UB.watch = nil
	if UB.paid then
		return true
	end
	return false, s.a .. " gave you nothing" .. ((said or "") ~= "" and (": " .. string.sub(said, 1, 200)) or "")
end

return UB
