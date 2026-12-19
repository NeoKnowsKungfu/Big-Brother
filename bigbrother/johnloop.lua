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
J.COUNTER, J.NEED = "legendaryquestcounter_0913", 30

local function say(fmt, ...)
	J.status = string.format(fmt, ...)
	C.say("John Loop: %s", J.status)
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
	for _, q in ipairs(J.QUESTS) do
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

-- In a task: John, then every scripted quest off its timer, then John again if the count reaches 30.
function J.run()
	if J.running then
		say("already running.")
		return
	end
	local QS = require("qscript")
	if QS.running ~= nil then
		say("a quest script is running (%s); Cancel stops it.", QS.running)
		return
	end
	-- Pyreal's own Follow or hunts would refuse every step: asked once for the whole loop.
	local PA = require("pyauto")
	if not PA.clear("travel", "the John Loop") or not PA.clear("tank", "the John Loop") then
		return
	end
	J.running, J.stopping = true, false
	QS.no_ask, QS.keep_monitor = true, true
	fresh()
	local had = J.count()
	say("starting%s.", had ~= nil and string.format(" (%d of %d done)", had, J.NEED) or "")
	local done, skipped, failed = {}, {}, nil
	local john = QS.find("Legendary Quests")
	if john ~= nil and (had == nil or had == 0) then
		QS.run(john, 1)
	end
	for _, q in ipairs(J.list()) do
		if J.stopping or C.cancelled then
			break
		end
		if not q.scripted then
			skipped[#skipped + 1] = q.title .. " (no script)"
		elseif not q.ready then
			skipped[#skipped + 1] = q.title .. " (on its timer)"
		else
			say("%s.", q.title)
			if QS.run(QS.find(q.title)) then
				done[#done + 1] = q.title
			else
				-- Stopped part-way (a death, a door that wouldn't open): the loop stops too, wherever you are.
				failed = q.title
				break
			end
		end
	end
	QS.no_ask, QS.keep_monitor = false, false
	fresh()
	local n = J.count()
	local line = string.format("%d done (%s)%s%s.", #done, #done > 0 and table.concat(done, ", ") or "none",
		#skipped > 0 and ("; skipped " .. table.concat(skipped, ", ")) or "", failed and ("; stopped at " .. failed .. ": see its step in Quests") or "")
	if n ~= nil and n >= J.NEED and not failed and not J.stopping then
		say("%s %d of %d: back to John for the reward.", line, n, J.NEED)
		if john ~= nil then
			QS.run(john, 1)
		end
	else
		say("%s %s of %d towards John (the rest by hand).", line, n ~= nil and tostring(n) or "?", J.NEED)
	end
	pcall(function() require("tank").act("stop") end)
	pcall(function() ui.toast("John Loop: " .. J.status, 10) end)
	J.running = false
	J.changed = true
end
function J.stop()
	if J.running then
		J.stopping = true
		require("qscript").stop()
	end
end

return J
