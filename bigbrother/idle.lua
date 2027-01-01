-- The idle watchdog: Big Brother busy (hunting, a quest script, a loop) and nothing happening for minutes, with no
-- reason for it (24 Dec, 03:19: in a custom loop, Tusker Pits, the walk to the Silver Tuskers' spot had no way, and
-- RynthAI stood "No monster in range to fight" for minutes, the step waiting out its twenty). Waiting on respawns is a
-- reason, and left alone: standing where it should be (a quest step's spot, your anchor) with nothing in range.
-- Anything else: after IW.IDLE seconds (30: "a timeout of like 30 seconds or less"), Big Brother says so and gets it going (a step out of where it stands, RynthAI's
-- hunt started again, a quest step's walk to its spot again); after as long again, a quest step is given up (the loop
-- goes on to its next quest) and plain hunting is walked back to your anchor.

local C = require("core")
local IW = {}

IW.IDLE, IW.EVERY, IW.MOVED = 30, 2, 3
IW.stage, IW.last_action = 0, nil
IW.NUDGES, IW.NUDGE_WINDOW = 3, 900
IW.LET_GO = 5        -- seconds a job given up has to let go
local nudges = {}
local progress_at, mark, stage_at = os.clock(), nil, 0
local seen = {}

function IW.progress(why)
	progress_at, IW.stage = os.clock(), 0
	IW.last_progress = why
end
C.on("combat.kill", function() IW.progress("a kill") end)
C.on("combat.attack", function() IW.progress("an attack") end)
C.on("combat.damage", function(e)
	if type(e) == "table" and e.side == "dealt" then
		IW.progress("damage dealt")
	end
end)
-- Your own casts and looting, as the game tells them.
C.on("chat.line", function(e)
	local t = type(e) == "table" and tostring(e.text or "") or ""
	if e.kind == "tell" or e.kind == "channel" then
		return
	end
	if string.find(t, "^You cast ") or string.find(t, "^You say, \"") or string.find(t, "^Using the Corpse")
		or string.find(t, "^You've banked") then
		IW.progress("a cast or a corpse")
	end
end)

local function dist(a, b)
	local A = require("anchor")
	return A.distance(a, b)
end

-- Big Brother's jobs that wait on their own, with their own time limits: not watched.
local OWN_WAITS = { "mule", "enlighten", "trade", "logout", "buff", "fellow" }
local function own_wait(job)
	local j = string.lower(tostring(job or ""))
	for _, w in ipairs(OWN_WAITS) do
		if string.find(j, w, 1, true) then
			return true
		end
	end
	return false
end

-- What Big Brother is busy with that should show progress, or nil.
function IW.busy()
	if not C.in_world() or not C.alive() or C.in_portal_space() then
		return nil
	end
	if C.job ~= nil then
		return not own_wait(C.job) and tostring(C.job) or nil
	end
	local QS, L = require("qscript"), require("loops")
	if QS.running ~= nil then
		local st = QS.current_step
		-- (Waiting for a group's way in to open, and a boss's arena between his phases, are the step itself.)
		if st ~= nil and (st.op == "wait" or st.op == "enter" or st.op == "boss" or st.op == "you" or QS.hands) then
			return nil
		end
		return "the quest script " .. tostring(QS.running)
	end
	-- (Handing in at the Marketplace has a time limit for each item, and is no hunt: nothing here to get going.)
	if L.handing then
		return nil
	end
	if L.running ~= nil then
		return "the loop " .. tostring(L.running)
	end
	local R = require("rynth")
	if R.on() then
		if R.mode == "hunting" and not R.paused then
			return "hunting"
		end
	elseif C.tank ~= nil and C.tank.mode == "hunting" and not C.tank.paused then
		return "hunting"
	end
	return nil
end

local function monster_in_range()
	local T = require("tank")
	local range = (tonumber(type(T.values) == "table" and T.values.AttackDistance) or 25 / 240) * 240
	local ok, o = pcall(function() return game.world:first({ monster = true, within = math.max(10, range) }) end)
	return ok and o or nil
end

-- Waiting on respawns where it should be, in words; or nil. A monster in range with nothing done to it is no wait.
function IW.waiting()
	if require("qscript").rising or require("lazy").rising then
		return "getting ready after a death"
	end
	if monster_in_range() ~= nil then
		return nil
	end
	local p = game.player.position
	local QS = require("qscript")
	local spot = QS.step_spot
	if QS.running ~= nil and spot ~= nil then
		local d = dist(spot, p)
		if d ~= nil and d <= 30 then
			return "at the quest step's spot, nothing in range: waiting on respawns"
		end
		return nil
	end
	-- (Your hunting spot is for hunting: a job or a quest's step stuck near it isn't waiting on respawns, and was never dropped.)
	if C.job ~= nil or (QS.running ~= nil and not QS.hunting) then
		return nil
	end
	local A = require("anchor")
	if A.home() ~= nil then
		local d = dist(A.home(), p)
		if d ~= nil and d <= (tonumber(C.S.anchor_leash) or 30) then
			return "at your hunting spot, nothing in range: waiting on respawns"
		end
	end
	return nil
end

-- One look. Answers what was done, or nil.
function IW.look()
	local p = game.player.position
	if p ~= nil and p.cell ~= nil then
		local d = mark and dist(mark, p) or nil
		if mark == nil or d == nil or d > IW.MOVED then
			mark = { cell = p.cell, x = p.x, y = p.y, z = p.z }
			if d ~= nil or mark ~= nil then
				IW.progress("moving")
			end
		end
	end
	-- A quest's step, a loop's quest, a job: each change is progress.
	local QS, L = require("qscript"), require("loops")
	-- (A quest step's own walks aren't a new step: each "quest script: ..." walk that went nowhere was taken for one,
	-- and a step going round spots it couldn't get to was never seen to be stuck. 25 Dec 23:10, Tusker Abode.)
	local job = tostring(C.job)
	if string.find(job, "^quest script: ") then
		job = "nil"
	end
	local now_doing = table.concat({ tostring(QS.running), tostring(QS.reached), tostring(L.status), job }, "|")
	if seen.doing ~= now_doing then
		seen.doing = now_doing
		IW.progress("a new step")
	end
	local what = IW.busy()
	if what == nil then
		IW.progress("nothing to watch")
		IW.why = nil
		return nil
	end
	local w = IW.waiting()
	if w ~= nil then
		IW.why = w
		progress_at = os.clock()
		return nil
	end
	local idle = os.clock() - progress_at
	if idle < IW.IDLE or os.clock() - stage_at < IW.IDLE then
		return nil
	end
	-- (Never while the vitals want seeing to: a pause or a step aside then would hold a heal back.)
	if C.vitals_hold(false) ~= nil then
		return nil
	end
	IW.stage = IW.stage + 1
	stage_at = os.clock()
	local secs = math.floor(idle + 0.5)
	-- Nudged IW.NUDGES times for one quest step (or one hunt) in IW.NUDGE_WINDOW: no more nudges, it's given up.
	-- (25 Dec: the nudge walks you back to the step's spot; that walking was progress, which set the stage back to
	-- 0, so a step that kept failing was nudged for half an hour and never given up.)
	local key = QS.running ~= nil and (tostring(QS.running) .. " / " .. tostring(QS.reached)) or tostring(what)
	local times = {}
	for _, t in ipairs(nudges[key] or {}) do
		if os.clock() - t < IW.NUDGE_WINDOW then
			times[#times + 1] = t
		end
	end
	nudges[key] = times
	if IW.stage == 1 and #times >= IW.NUDGES then
		IW.stage = 2
		C.say("Big Brother: %s got going again %d times in %d minutes and still stalls; no more of that.", what, #times, math.floor(IW.NUDGE_WINDOW / 60))
	end
	if IW.stage == 1 then
		times[#times + 1] = os.clock()
		pcall(function() require("telemetry").event("nudge", { what = what, secs = secs, n = #times }) end)
		C.say("Big Brother: nothing has happened for %d seconds (%s), and it isn't waiting on respawns; getting it going again.", secs, what)
		IW.last_action = "unstuck, and the hunt started again"
		C.spawn("idle", function()
			-- (Never a step back or aside by the dungeon's exit: that walked you out through it.)
			local QSn = require("qscript")
			local sp, p = QSn.step_spot, game.player.position
			local by_exit = (sp ~= nil and sp.portal and p ~= nil and QSn.dist(sp, p) <= QSn.PORTAL_KEEP + 10)
				or (p ~= nil and QSn.inside_of_any(p) and QSn.portal_near({ cell = p.cell, x = p.x, y = p.y, z = p.z }, QSn.PORTAL_KEEP + 5) ~= nil)
			if C.job ~= nil then
				-- (A trip under way: its walk broken off, so it takes another way. A step aside of ours would only fight it.)
				require("step").break_off = true
				IW.last_action = "the trip's walk broken off, to go another way"
			elseif not by_exit then
				pcall(function() require("step").unstick() end)
			end
			if QS.running ~= nil and QS.step_spot ~= nil then
				QS.rewalk = true
				IW.last_action = "unstuck, and the quest step's walk to its spot again"
			end
			local R = require("rynth")
			if R.on() and R.mode ~= "stopped" and C.job == nil then
				R.call("bb_pause")
				task.sleep(1000)
				R.call("bb_resume")
			end
		end)
		return "nudged"
	end
	IW.stage = 0
	progress_at = os.clock()
	nudges[key] = nil
	if QS.running ~= nil then
		-- (A step that's a trip doesn't look at give_up: its walk is broken off too.)
		require("step").break_off = C.job ~= nil
		QS.give_up = string.format("nothing happened for %d seconds, not even after getting it going", secs)
		pcall(function() require("telemetry").event("give_up", { what = what, secs = secs }) end)
		C.say("Big Brother: still nothing in %s; giving that step up, on to what's next.", what)
		-- (A job that won't let go is dropped, so what comes next can: never stood there being hit with Tank paused, the
		-- loop locked. 29 Dec, Tusker Abode.)
		local held = C.job
		if held ~= nil then
			C.spawn("idle", function()
				task.sleep(IW.LET_GO * 1000)
				if C.job == held and C.alive() and not C.in_portal_space() then
					IW.last_action = "the job dropped, stuck fast"
					C.drop("the step was given up")
				end
			end)
		end
		IW.last_action = "the quest step given up"
		return "gave up"
	end
	local A = require("anchor")
	-- (Never mid-fight: the anchor's own test, nothing close, health good, no hits.)
	if A.spot ~= nil and C.job == nil and A.unsafe() == nil and monster_in_range() == nil then
		local spot = A.spot
		C.say("Big Brother: still nothing while hunting; going back to your hunting spot.")
		IW.last_action = "back to the hunting spot"
		C.spawn("idle", function()
			C.run("back to your hunting spot", function()
				require("restock").walk_to(function() return spot end, function()
					local d = dist(spot, game.player.position)
					return d ~= nil and d <= 5
				end, true, "your hunting spot")
			end)
		end)
		return "back"
	end
	C.say("Big Brother: still nothing while %s; Collect Logs will show it.", what)
	IW.last_action = "said so"
	return "said"
end

function IW.describe()
	return string.format("Watching: %s. Last progress: %s, %d s ago. Waiting on respawns: %s. Stage: %d. Last action: %s.",
		tostring(IW.busy() or "nothing"), tostring(IW.last_progress or "none"), math.floor(os.clock() - progress_at),
		tostring(IW.why or "no"), IW.stage, tostring(IW.last_action or "none"))
end

C.spawn("idle watchdog", function()
	while true do
		task.sleep(IW.EVERY * 1000)
		C.breathe(1)
		pcall(IW.look)
	end
end)

return IW
