-- The John Loop: John in Arwic (33.6N 56.7E) rewards 30 different Legendary quests (Conquest: up to 3B XP and
-- 100 coins, every 20 hours). Every Legendary quest Big Brother has a script for is run in turn, those still on
-- their own timer skipped. The count is the server's own: every Legendary quest's reward adds one to
-- LegendaryQuestCounter_0913 (the ACEmulator project's world data), read by Pyreal's quest flags. John is seen
-- again at the end once it reaches 30.

local C = require("core")
local J = { status = "Not run yet.", changed = true }

-- Each scripted Legendary quest: its script's title, and the flag its reward stamps (its own 20-hour timer).
J.QUESTS = {
	{ "Ninja Academy", "ninjaacademyfinished_0812" },
	{ "Foundry of Izexi Quest", "foundryofizexicompleted_1212" },
	{ "Janthef's Release", "escapecompleted_0213" },
}
-- Big Brother's own, and those your pack has steps for (pack.lua).
function J.quests()
	local out, have = {}, {}
	for _, list in ipairs({ J.QUESTS, require("pack").john }) do
		for _, q in ipairs(list) do
			if not have[q[1]] then
				have[q[1]] = true
				out[#out + 1] = q
			end
		end
	end
	return out
end
J.COUNTER, J.NEED = "legendaryquestcounter_0913", 30

local function say(fmt, ...)
	J.status = string.format(fmt, ...)
	C.say("%s: %s", J.label == "the Facility Hub" and "Facility Hub" or "John Loop", J.status)
	J.changed = true
end

-- Legendary quests done towards John's 30, as the server last said; nil when not known.
function J.count()
	local f = require("quests").flag(J.COUNTER)
	return f and tonumber(f.solves) or nil
end
-- Whether a quest's own timer has run out (or it was never done).
function J.ready(flag)
	local f = require("quests").flag(flag)
	if f == nil or (tonumber(f.last) or 0) == 0 then
		return true
	end
	return os.time() >= (tonumber(f.last) or 0) + (tonumber(f.delta) or 0)
end
-- The scripted quests now: { title, flag, ready, scripted }.
function J.list()
	local QS = require("qscript")
	local out = {}
	for _, q in ipairs(J.quests()) do
		out[#out + 1] = { title = q[1], flag = q[2], ready = J.ready(q[2]), scripted = QS.find(q[1]) ~= nil }
	end
	return out
end

-- Asks Pyreal for the quest list again and waits a moment for it.
local function fresh()
	local Q = require("quests")
	local before = Q.read_at and Q.read_at() or nil
	if Q.refresh ~= nil and Q.refresh() then
		C.wait_for(function() return Q.read_at() ~= before end, 10)
	end
end

-- A chain of scripted quests run one after another, in a task. opts: label; start (script run first, while
-- `counter` is 0 or not known); counter and need (the server's count, John at 30); once (a quest done once is
-- never done again: the Facility Hub's wardens reward once); level (the warden's own: skipped below it).
function J.chain(opts, list)
	if J.running then
		say("already running.")
		return
	end
	local QS = require("qscript")
	if QS.running ~= nil then
		say("a quest script is running (%s); Cancel stops it.", QS.running)
		return
	end
	-- Pyreal's own Follow or hunts would refuse every step: asked once for the whole chain.
	local PA = require("pyauto")
	if not PA.clear("travel", opts.label) or not PA.clear("tank", opts.label) then
		return
	end
	local Q = require("quests")
	J.running, J.stopping, J.label = true, false, opts.label
	local began_at = os.clock()
	QS.no_ask, QS.keep_monitor = true, true
	fresh()
	local had = opts.counter and J.count() or nil
	say("starting%s.", had ~= nil and string.format(" (%d of %d done)", had, opts.need) or "")
	local done, skipped, failed = {}, {}, nil
	local first = opts.start and QS.find(opts.start) or nil
	if first ~= nil and (had == nil or had == 0) then
		QS.run(first, 1)
		if C.halted(began_at) then
			J.stopping = true
		end
	end
	local level = tonumber(game.player and game.player.level) or 999
	for _, q in ipairs(list) do
		if J.stopping or C.cancelled or C.halted(began_at) then
			J.stopping = true
			break
		end
		local sc = QS.find(q[1])
		local f = Q.flag(q[2])
		if sc == nil then
			skipped[#skipped + 1] = q[1] .. " (no script)"
		elseif opts.once and f ~= nil and (tonumber(f.solves) or 0) > 0 then
			skipped[#skipped + 1] = q[1] .. " (done)"
		elseif not opts.once and not J.ready(q[2]) then
			skipped[#skipped + 1] = q[1] .. " (on its timer)"
		elseif q.level ~= nil and level < q.level then
			skipped[#skipped + 1] = string.format("%s (level %d+)", q[1], q.level)
		else
			say("%s.", q[1])
			if QS.run(sc) then
				done[#done + 1] = q[1]
			else
				-- Stopped part-way (a death, a door that wouldn't open): the chain stops too, wherever you are.
				failed = q[1]
				break
			end
		end
	end
	QS.no_ask, QS.keep_monitor = false, false
	fresh()
	local line = string.format("%d done (%s)%s%s.", #done, #done > 0 and table.concat(done, ", ") or "none",
		#skipped > 0 and ("; skipped " .. table.concat(skipped, ", ")) or "", failed and ("; stopped at " .. failed .. ": see its step in Quests") or "")
	local n = opts.counter and J.count() or nil
	if opts.counter and n ~= nil and n >= opts.need and not failed and not J.stopping then
		say("%s %d of %d: back to John for the reward.", line, n, opts.need)
		if first ~= nil then
			QS.run(first, 1)
		end
	elseif opts.counter then
		say("%s %s of %d towards John (the rest by hand).", line, n ~= nil and tostring(n) or "?", opts.need)
	else
		say("%s", line)
	end
	pcall(function() require("tank").act("stop") end)
	pcall(function() ui.toast(opts.label .. ": " .. J.status, 10) end)
	J.running = false
	J.changed = true
end

-- In a task: John, then every scripted Legendary quest off its timer, then John again if the count reaches 30.
function J.run()
	J.chain({ label = "the John Loop", start = "Legendary Quests", counter = true, need = J.NEED }, J.quests())
end

-- The Facility Hub's wardens (by the Steward, through the Town Network's portal): each sets a task once per
-- character, and rewards it once (its flag stamped). Every scripted one not yet done, and that you're the
-- warden's level for, in turn. Their tasks, places and drops are the ACEmulator project's world data.
J.HUB = {
	{ "Facility Hub: Mosswart Camp", "fachubmosswartcamp", level = 10 },
	{ "Facility Hub: Hunter's Leap", "fachubhuntersleap", level = 20 },
	{ "Facility Hub: Dangerous Cave", "fachubdangerouscatacombs", level = 20 },
	{ "Facility Hub: Fledgemaster's Camp", "fachubfledgemasterscamp", level = 25 },
	{ "Facility Hub: Catacombs of the Forgotten", "fachubcatacombs", level = 25 },
	{ "Facility Hub: Mountain Sewer", "fachubmountainsewer", level = 30 },
	{ "Facility Hub: Suntik", "fachubsuntik", level = 35 },
	{ "Facility Hub: Banderling Camp", "fachubbanderlingcamp", level = 35 },
	{ "Facility Hub: Skeleton Fort", "fachubskeletonfort", level = 35 },
	{ "Facility Hub: Castle of Baron Nuvillus", "fachubcastle", level = 40 },
	{ "Facility Hub: Bellig Tower Base", "fachubbellig", level = 40 },
}
function J.hub()
	J.chain({ label = "the Facility Hub", once = true }, J.HUB)
end

function J.stop()
	if J.running then
		J.stopping = true
		require("qscript").stop()
	end
end

return J
