-- What's running put aside for a callout, and gone on with after it. (31 Dec 04:57: Books was called in the middle of a
-- tusk loop and not answered; paused by hand, Run It Now did it, and Resume carried the loop on. The same, by itself.)
-- A custom loop, a quest's script run by itself, or a Lazy Mode task: each knows how to carry on from where it was.
local C = require("core")
local A = {}

-- Steps that take a few seconds and would lose something broken off (a tusk lying in a corpse): let finish first.
A.SHORT = { loot = true, grab = true, pickup = true, give = true, talk = true, reward = true }
A.SHORT_WAIT, A.STOP_WAIT = 45, 90

-- What's running that can be paused: { kind, name, ... }; or nil and why it can't be; or nil alone, nothing running.
function A.what()
	local Z, QS, J, L = require("lazy"), require("qscript"), require("johnloop"), require("loops")
	if L.running == nil and not (Z.on or Z.all_on or QS.running ~= nil or J.running) then
		return nil
	end
	if require("death").holding == true or QS.rising or Z.rising then
		return nil, "coming back from a death"
	end
	if L.running ~= nil then
		if L.handing or L.stop_asked then
			return nil, L.handing and "handing in at the Marketplace" or L.running .. " is stopping"
		end
		for _, lp in ipairs(L.cfg().list) do
			if lp.name == L.running then
				return { kind = "loop", name = lp.name, lp = lp }
			end
		end
		return nil, L.running
	end
	if J.running or Z.all_on then
		return nil, (J.running and (J.label or "the John Loop") or "Do All Ready") .. " is running, which can't be paused for a callout"
	end
	if QS.running ~= nil then
		if QS.sc_now == nil or QS.sc_now.name ~= QS.running or QS.part_now ~= nil then
			return nil, QS.running .. " is running"
		end
		return { kind = "quest", name = QS.running, sc = QS.sc_now }
	end
	if Z.e == nil or Z.e.boss ~= nil then
		return nil, "Lazy Mode is at a boss"
	end
	return { kind = "lazy", name = Z.e.name, e = Z.e }
end

local function idle()
	local Z, QS, L = require("lazy"), require("qscript"), require("loops")
	return L.running == nil and QS.running == nil and not Z.on and C.job == nil
end

-- Paused where it is; answers whether it stopped. In a task.
function A.pause(h)
	local Z, QS, L = require("lazy"), require("qscript"), require("loops")
	C.wait_for(function()
		local st = QS.running ~= nil and QS.current_step or nil
		return st == nil or not A.SHORT[st.op or ""]
	end, A.SHORT_WAIT)
	if h.kind == "loop" then
		if L.running == h.name then
			L.stop_why = "paused for a callout"
			L.stop()
		end
	elseif h.kind == "quest" then
		h.fight_all, h.keys, h.crier = QS.fight_all, QS.job_keys, QS.crier_as
		if QS.running == h.name then
			C.halt("paused for a callout")
			QS.stop()
		end
	elseif Z.on then
		local p = Z.hunted and game.player.position or nil
		h.back = { got = Z.got, task = Z.task, at = p and p.cell and { cell = p.cell, x = p.x, y = p.y, z = p.z } or nil }
		C.halt("paused for a callout")
		Z.stop()
	end
	return C.wait_for(idle, A.STOP_WAIT) == true
end

-- Gone on with, from where it was. Answers true, or nil and where to hunt (a loop whose round was just over).
function A.resume(h)
	local Z, QS, L = require("lazy"), require("qscript"), require("loops")
	if h.kind == "loop" then
		if L.where(h.lp) == nil then
			return nil, L.home_of(h.lp)
		end
		L.resume(h.lp, "monitoring")
		return true
	elseif h.kind == "quest" then
		-- (Done just as it was paused: nothing left to go on with.)
		if type(C.S.qs_left) ~= "table" or C.S.qs_left[h.sc.name] == nil then
			return nil
		end
		C.spawn("qscript", function()
			QS.fight_all, QS.job_keys, QS.crier_as = h.fight_all, h.keys, h.crier
			pcall(QS.run, h.sc)
			QS.fight_all, QS.job_keys, QS.crier_as = nil, nil, nil
		end)
		return true
	end
	Z.start(require("quests"), h.e, nil, h.back and h.back.got and h.back or nil)
	return true
end

return A
