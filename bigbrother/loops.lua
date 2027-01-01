-- Custom loops: quests and dailies you pick, run one after another on an interval you choose (every N hours),
-- or at once with Run Now. Each is a quest script by its title, or a daily of Conquest > Dailies by its name; one
-- that can't be done (on its timer, refused, nowhere known) is left and the next done. When a loop comes due while
-- you hunt, Big Brother goes at once and brings you back after, hunting again. (BigBrother.)
local C = require("core")

local L = {}
L.changed = true
L.running = nil -- the loop being run
L.stop_asked = false

local TUSKS = { "Female Tusker Tusk", "Male Tusker Tusk", "Tusker Crimsonback Tusk", "Goldenback Tusker Tusk",
	"Tusker Redeemer Tusk", "Tusker Liberator Tusk", "Tusker Slave Tusk", "Tusker Guard Tusk", "Silver Tusker Tusk",
	"Armored Tusker Tusk", "Rampager Tusk", "Plated Tusker Tusk", "Assailer Tusk", "Devastator Tusk" }
local PINCERS = { "Harvester Pincer", "Gardener Pincer", "Worker Pincer", "Soldier Pincer", "Legionary Pincer",
	"Eviscerator Pincer", "Warrior Pincer", "Mutilator Pincer", "Hive Eviscerator Pincer", "Hive Warrior Pincer" }
-- The pincers added to the Coin run on 25 Dec (from the T_P2 coin meta): put into a Coin run you already had, once.
L.NEW_PINCERS = { "Worker Pincer", "Warrior Pincer", "Mutilator Pincer" }

-- The loop Big Brother starts you with: every tusk and pincer quest (about 70 coins a day on Conquest).
function L.coin_run()
	local items = {}
	for _, t in ipairs(TUSKS) do
		items[#items + 1] = "Tusk: " .. t
	end
	for _, p in ipairs(PINCERS) do
		items[#items + 1] = "Pincer: " .. p
	end
	return { name = "Coin run: tusks and pincers", items = items, hours = 20, on = false }
end

-- The Rynthid Infested Plains' six kill tasks (Marcus, Ranulf, Hernd, Rhys, Sylvanus and Wido, at 61.6S 63.3W):
-- each taken, hunted on the plains until the game says it's done, and handed in, one after another. Level 180+,
-- 20-hour timers. (25 Dec: asked for as a loop.) Off until you turn it on.
L.RYNTHID = { "Kill: Rynthid Minions", "Kill: Rynthid Ragers", "Kill: Rynthid Rare Boss", "Kill: Rynthid Rifts",
	"Kill: Rynthid Slayers", "Kill: Rynthid Sorcerers" }
function L.rynthid_run()
	local items = {}
	for i, n in ipairs(L.RYNTHID) do
		items[i] = n
	end
	return { name = "Rynthid kill tasks", items = items, hours = 20, when = "ready", market = false, on = false }
end

-- The kill tasks of Tou-Tou, the Frozen Valley, Hoshino and Neftet: each place's done on one trip. Off until you turn it on.
function L.places_run()
	return { name = "Kill tasks: four places", items = { "Tou-Tou kill tasks", "Frozen Valley kill tasks", "Hoshino kill tasks", "Neftet kill tasks" }, hours = 20, when = "ready", market = false, on = false }
end
function L.cfg()
	local c = C.S.loops
	if type(c) ~= "table" then
		c = { list = { L.coin_run() } }
		C.S.loops = c
	end
	c.list = c.list or {}
	-- (Added once: the Worker, Warrior and Mutilator pincers, to a Coin run made before they were in it.)
	if not c.pincers_added then
		c.pincers_added = true
		for _, lp in ipairs(c.list) do
			if lp.name == "Coin run: tusks and pincers" and type(lp.items) == "table" then
				local have = {}
				for _, it in ipairs(lp.items) do
					have[it] = true
				end
				for _, p in ipairs(L.NEW_PINCERS) do
					if not have["Pincer: " .. p] then
						lp.items[#lp.items + 1] = "Pincer: " .. p
					end
				end
			end
		end
	end
	-- (Added once: the Rynthid kill tasks' loop, for those who had loops before it.)
	if not c.rynthid_added then
		c.rynthid_added = true
		local have = false
		for _, lp in ipairs(c.list) do
			have = have or lp.name == "Rynthid kill tasks"
		end
		if not have then
			c.list[#c.list + 1] = L.rynthid_run()
		end
	end
	if not c.places_added then
		c.places_added = true
		c.list[#c.list + 1] = L.places_run()
	end
	return c
end

function L.say(fmt, ...)
	C.say("Loops: " .. fmt, ...)
	L.changed = true
end

-- Its items from text: one a line, or ; between.
function L.parse(text)
	local out = {}
	for part in string.gmatch(tostring(text or ""), "[^;\n]+") do
		part = string.gsub(part, "^%s*(.-)%s*$", "%1")
		if part ~= "" then
			out[#out + 1] = part
		end
	end
	return out
end

-- How an item is done: "script", the script; "daily", the daily; or nil and why not.
function L.resolve(name)
	local QS, Q = require("qscript"), require("quests")
	local sc = QS.find(name)
	if sc ~= nil then
		return "script", sc
	end
	local low = string.lower(name)
	for _, e in ipairs(Q.list(false)) do
		if e.count == nil and (string.lower(e.name or "") == low or string.lower(tostring(e.key)) == low) then
			return "daily", e
		end
	end
	return nil, "no quest script or daily by that name"
end

-- When a loop is next due (os.time), or nil when it is off.
function L.next_at(lp)
	if not lp.on or lp.when == "ready" or lp.paused then
		return nil
	end
	return (lp.last or 0) + math.floor((tonumber(lp.hours) or 20) * 3600)
end

-- "When ready" loops (lp.when == "ready"): instead of every so many hours, a loop runs once every quest in it is off
-- its timer (fewer trips: the tusk timers come ready minutes apart). Before leaving a hunt it finishes the fight
-- (nothing fighting or close, as Stay anchored's walk back waits for), or after L.CLEAR_WAIT seconds gets out by /mp
-- (instant, no spell); after, back to where you were hunting, hunting again.
L.MIN_GAP = 3600 -- a quest done less than this ago isn't ready, whatever an old reading of its timer says
L.CLEAR_WAIT = 120
L.ready_note = {}

local function word_set(s)
	local t, n = {}, 0
	for w in string.gmatch(string.lower(tostring(s or "")), "%a+") do
		if not t[w] then
			t[w], n = true, n + 1
		end
	end
	return t, n
end
-- The same words, in any order ("Tusker Crimsonback" is the game's "Crimsonback Tusker").
local function same_words(a, b)
	local x, nx = word_set(a)
	local y, ny = word_set(b)
	if nx ~= ny or nx == 0 then
		return false
	end
	for w in pairs(x) do
		if not y[w] then
			return false
		end
	end
	return true
end

-- The game's own timer for a quest script's pickup ("Tusk picked up from a Female Tusker."), found by the monster it's
-- collected from: seconds left (0 or less: ready), or nil when the game shows none for it.
function L.pickup_left(sc)
	-- Its timer as learned at a pickup (qscript.lua): the pincers' timers ("Olthoi Hunting 1"...) name no monster.
	local flag = sc ~= nil and C.S.quest_flag and C.S.quest_flag[sc.name] or nil
	if flag ~= nil then
		local left = require("quests").flag_left(flag)
		if left ~= nil then
			return left
		end
	end
	-- Timers the script names itself (a kill task's /myquests names).
	-- (Of several, the last to run out: a place's six tasks are ready when all six are.)
	local longest = nil
	for _, f in ipairs(require("qscript").timers_of(sc)) do
		local left = require("quests").flag_left(f)
		if left ~= nil then
			longest = math.max(longest or left, left)
		end
	end
	if longest ~= nil then
		return longest
	end
	local from = nil
	for _, st in ipairs(sc and sc.steps or {}) do
		if st.op == "collect" and st.b ~= nil and st.b ~= "" then
			from = st.b
			break
		end
	end
	if from == nil then
		return nil
	end
	local Q = require("quests")
	for _, h in ipairs({ false, true }) do
		for _, e in ipairs(Q.list(h)) do
			local who = string.match(string.lower(tostring(e.name or "")), "picked up from an? (.-)%.?$")
			if who ~= nil and same_words(who, from) then
				return tonumber(e.left) or 0
			end
		end
	end
	return nil
end

-- A quest of a loop turned off (lp.off, by its name): it stays in its place, and isn't done, waited for or counted
-- until it's turned on. (29 Dec 13:45: pincers too hard for now.) Turning in what you hold of it still works.
function L.is_off(lp, name)
	return type(lp) == "table" and type(lp.off) == "table" and lp.off[tostring(name)] == true
end
function L.flip(lp, name)
	lp.off = type(lp.off) == "table" and lp.off or {}
	lp.off[name] = lp.off[name] ~= true and true or nil
	if next(lp.off) == nil then
		lp.off = nil
	end
	return lp.off ~= nil and lp.off[name] == true
end
-- Those turned off that aren't in it any more forgotten.
function L.tidy_off(lp)
	local have, off = {}, {}
	for _, n in ipairs(lp.items or {}) do
		have[n] = true
	end
	for n in pairs(type(lp.off) == "table" and lp.off or {}) do
		off[n] = have[n]
	end
	lp.off = next(off) ~= nil and off or nil
end
function L.count_on(lp)
	local n = 0
	for _, it in ipairs(lp and lp.items or {}) do
		n = n + (L.is_off(lp, it) and 0 or 1)
	end
	return n
end
-- The first that's on, from number `at` on; or nil.
function L.next_on(lp, at)
	for i = math.max(1, math.floor(at)), #(lp.items or {}) do
		if not L.is_off(lp, lp.items[i]) then
			return i
		end
	end
	return nil
end

-- Seconds until one of a loop's quests is ready (0: now), or nil when it can't be done at all (not waited for).
-- A quest script with no timer the game shows: ready the loop's hours after Big Brother last did it.
function L.left_for(lp, name)
	local now = os.time()
	local done = lp.done and tonumber(lp.done[name]) or nil
	local gap = done ~= nil and (done + L.MIN_GAP - now) or 0
	local how, it = L.resolve(name)
	local left
	if how == "daily" then
		left = it.ready and 0 or math.max(1, tonumber(it.left) or 3600)
	elseif how == "script" then
		left = L.pickup_left(it)
		if left == nil then
			left = done ~= nil and (done + math.floor((tonumber(lp.hours) or 20) * 3600) - now) or 0
		end
		-- What the game said when it was tried too soon ("You may complete this quest again in ...").
		left = math.max(left, require("qscript").wait_left(it.name, "pickup") or 0)
	else
		return nil
	end
	return math.max(0, left, gap)
end

local function wait_text(s)
	s = math.max(0, math.floor(s))
	if s >= 3600 then
		return string.format("%dh %dm", math.floor(s / 3600), math.floor(s % 3600 / 60))
	end
	return string.format("%dm", math.max(1, math.floor(s / 60)))
end

-- Whether every quest of a loop is ready: true or false, how many are, of how many, and the longest wait (seconds).
function L.all_ready(lp)
	local n, of, longest = 0, 0, 0
	for _, name in ipairs(lp.items or {}) do
		C.breathe(2)
		local left = nil
		if not L.is_off(lp, name) then
			left = L.left_for(lp, name)
		end
		if left ~= nil then
			of = of + 1
			if left <= 0 then
				n = n + 1
			elseif left > longest then
				longest = left
			end
		end
	end
	return of > 0 and n == of, n, of, longest
end
function L.ready_text(lp)
	local all, n, of, longest = L.all_ready(lp)
	return all and string.format("all %d ready", of) or string.format("%d of %d ready; all in %s", n, of, wait_text(longest))
end

local function busy()
	local Z, QS, J, CO = require("lazy"), require("qscript"), require("johnloop"), require("callouts")
	if Z.on or Z.all_on or QS.running ~= nil or J.running or CO.busy ~= nil or L.running ~= nil then
		return "Lazy Mode, a quest script, a callout or another loop is running"
	end
	if C.job ~= nil then
		return "busy with " .. tostring(C.job)
	end
	local h = game.player.health
	if not C.in_world() or (h ~= nil and (h.current or 1) <= 0) then
		return "not in the world, or dead"
	end
	return nil
end
L.busy = busy

local function idle_for(seconds)
	local Z, QS, J = require("lazy"), require("qscript"), require("johnloop")
	local idle = 0
	while idle < seconds and not L.stop_asked do
		task.sleep(1000)
		if Z.on or QS.running ~= nil or J.running or C.job ~= nil then
			idle = 0
		else
			idle = idle + 1
		end
	end
end

-- Where a loop took you from hunting, kept with the loop until you're back there: stopped, logged out or locked up partway,
-- it's still where the loop, or Turn In What I Have, takes you after, hunting again. (29 Dec 03:09.) L.HOME_FOR: hours
-- it's good for.
L.HOME_FOR = 12
function L.keep_home(lp, at)
	lp.home = at ~= nil and at.cell ~= nil and { cell = at.cell, x = at.x, y = at.y, z = at.z, t = os.time() } or nil
	C.save()
end
function L.home_of(lp)
	local h = lp.home
	if type(h) == "table" and h.cell ~= nil and os.time() - (tonumber(h.t) or 0) < L.HOME_FOR * 3600 then
		return { cell = h.cell, x = h.x, y = h.y, z = h.z }
	end
	return nil
end

-- Runs loop `lp` once, in a task: each item in turn, then back where you were, hunting again if you were.
-- (A cut-off anywhere in it still ends the loop: it's said, and the loop no longer shows as running.)
function L.run(lp, why, was_mode, from)
	L.running, L.stop_asked = lp.name, false
	-- Room in your main pack before setting off (a tusk picked up into a full one is lost for the day).
	pcall(function() require("packroom").ensure(lp.name) end)
	local ok, err = pcall(L.run_body, lp, why, was_mode, from)
	L.stop_why = nil
	if not ok then
		lp.stopped_why = "an error: " .. tostring(err)
		pcall(C.save)
		L.running, L.status = nil, nil
		L.changed = true
		C.say("Loops: %s stopped: %s", lp.name, tostring(err))
		error(err, 0)
	end
end
-- Where a loop stopped, in words, for the Custom loops box (nil: not partway): the quest it's at, the step of that
-- quest's script it carries on from, why it stopped and when. Resume carries on from there.
function L.where(lp)
	local n = #(lp and lp.items or {})
	local at = tonumber(lp and lp.at)
	if lp == nil or at == nil or at < 1 or at > n or L.running == lp.name then
		return nil
	end
	at = L.next_on(lp, at)
	if at == nil then
		return nil
	end
	local item = lp.items[at]
	local step = ""
	pcall(function()
		if lp.mid ~= item then
			return
		end
		local QS = require("qscript")
		local sc = QS.find(item)
		local i = sc and C.S.qs_at and tonumber(C.S.qs_at[sc.name]) or nil
		if sc ~= nil and i ~= nil and sc.steps[i] ~= nil then
			step = string.format(", its step %d of %d (%s)", i, #sc.steps, tostring(sc.steps[i].line))
		end
	end)
	return string.format("%s stopped at %d of %d: %s%s. Why: %s%s. Resume carries on from there.", lp.name, at, n, item, step,
		tostring(lp.stopped_why or "the game ended or Big Brother was reloaded partway"),
		lp.ended_at and (", " .. os.date("%m/%d %H:%M", lp.ended_at)) or "")
end
-- The last round's quests not done, in words, or nil.
function L.not_done(lp)
	if lp == nil or type(lp.skipped) ~= "table" or #lp.skipped == 0 then
		return nil
	end
	return "Last round not done: " .. table.concat(lp.skipped, "; ")
end
-- Pause (the Pause/Resume button): the loop running stops where it is, as Stop Loop does, and isn't run again by
-- its schedule or "when ready" until you press Resume (or Run Now). Answers the loop's name, or nil.
-- The loop's quests moved about or changed: where it left off found again by the quest's name.
function L.reindex(lp)
	local name = lp.at ~= nil and (lp.mid or type(lp.left) == "table" and lp.left[1]) or nil
	lp.at = nil
	for i, n in ipairs(lp.items or {}) do
		if n == name then
			lp.at = i
			return
		end
	end
	lp.mid, lp.left, lp.round = nil, nil, nil
end
function L.pause()
	if L.running == nil then
		return nil
	end
	local name = L.running
	for _, lp in ipairs(L.cfg().list) do
		if lp.name == name then
			lp.paused = true
		end
	end
	L.stop_why = "paused (Pause)"
	L.stop()
	C.save()
	L.changed = true
	return name
end
-- Resume: the loop again from where it stopped.
function L.resume(lp, was)
	lp.paused = nil
	local at = tonumber(lp.at)
	L.running = lp.name
	C.spawn("loop", function() L.run(lp, "Resume", was, at) end)
	return at
end

-- Where a run starts: `from` (an item's number, chosen under Start at), else where the last run left off (lp.at,
-- kept in your settings: a Stop, a death, a logout or a server restart partway carries on there), else the first.
-- The quests left of a round broken off, by their numbers now: those left then, and any put in the loop since.
function L.left_of(lp)
	local num, out, had = {}, {}, {}
	for i, n in ipairs(lp.items or {}) do
		num[n] = num[n] or i
	end
	for _, n in ipairs(lp.round) do
		had[n] = true
	end
	for _, n in ipairs(lp.left) do
		if num[n] ~= nil and not L.is_off(lp, n) then
			out[#out + 1] = num[n]
		end
	end
	for i, n in ipairs(lp.items or {}) do
		if not had[n] and not L.is_off(lp, n) then
			out[#out + 1] = i
		end
	end
	return out
end
function L.start_at(lp, from)
	local n = #(lp.items or {})
	from = tonumber(from)
	-- (One that's off: the next that's on.)
	if from ~= nil and from >= 1 and from <= n and L.next_on(lp, from) ~= nil then
		return L.next_on(lp, from)
	end
	local at = tonumber(lp.at)
	if at ~= nil and at >= 1 and at <= n and L.next_on(lp, at) ~= nil then
		return at <= 1 and 1 or L.next_on(lp, at)
	end
	return 1
end
-- Start at's choices for a loop: where it left off (when partway), then each item by its number.
L.LEFT_OFF = "Where it left off"
function L.start_options(lp)
	local out = {}
	local at = tonumber(lp and lp.at)
	at = at ~= nil and at > 1 and L.next_on(lp, at) or nil
	if at ~= nil then
		out[#out + 1] = string.format("%s (%d: %s)", L.LEFT_OFF, at, lp.items[at])
	else
		out[#out + 1] = "The first"
	end
	for i, name in ipairs(lp and lp.items or {}) do
		out[#out + 1] = string.format("%d: %s%s", i, name, L.is_off(lp, name) and " (off)" or "")
	end
	return out
end
-- The item number a Start at choice means (nil: where it left off, or the first).
function L.option_index(text)
	return tonumber(string.match(tostring(text or ""), "^(%d+): "))
end
function L.run_body(lp, why, was_mode, from)
	local Q, Z, QS, T = require("quests"), require("lazy"), require("qscript"), require("tank")
	-- Each part in a slice of its own: the button's click (or the minute's check) has had its time, and saving and
	-- each quest's start are big. Run Now ran it all in the click and Pyreal cut it off.
	task.sleep(0)
	-- RynthAI paused (Pyreal 0.5.7 can log you in so): the loop doesn't set out; said how to go on.
	if require("rynth").engine_paused() then
		require("rynth").tell_paused(true)
		L.running, L.status = nil, nil
		L.changed = true
		return
	end
	if L.count_on(lp) == 0 then
		lp.last = os.time()
		L.running, L.status = nil, nil
		L.changed = true
		L.say("%s: every quest in it is off. Turn one on (Custom Loops, Quest On/Off).", lp.name)
		return
	end
	-- Going on with a round broken off (Resume, or run again): the same quests that were left, in the same order, and the
	-- one under way from the step it was at. (Start at another quest: from there, as listed.)
	local going_on = tonumber(lp.at) ~= nil and (from == nil or why == "Resume")
	local start = L.start_at(lp, from)
	-- (A fresh round starts the interval again; carrying on partway doesn't.)
	if start == 1 then
		lp.last = os.time()
	end
	lp.at = start
	C.save()
	C.breathe(math.huge)
	L.changed = true
	local was = was_mode or C.tank.mode
	-- Back to the hunting spot after: the anchor, when hunting anchored (fights may have carried you off it).
	local A = require("anchor")
	local back = (was == "hunting" and A.home() ~= nil) and A.home() or game.player.position
	local hunt_after = was == "hunting"
	if hunt_after then
		L.keep_home(lp, back)
	elseif (start > 1 or why == "Resume") and L.home_of(lp) ~= nil then
		-- (Carrying on a round that took you from a hunt.)
		back, hunt_after = L.home_of(lp), true
	end
	if was == "hunting" and why == L.WHY_READY then
		L.clear_first(lp)
	end
	if start > 1 then
		L.say("%s (%s): carrying on from %d of %d, %s.", lp.name, why or "Run Now", start, #(lp.items or {}), tostring(lp.items[start]))
	else
		L.say("%s (%s): %d to do.", lp.name, why or "Run Now", L.count_on(lp))
	end
	if was == "hunting" then
		pcall(function() T.ask("bb_do", { what = "monitor" }) end)
		task.sleep(1500)
	end
	local done, skipped = 0, {}
	local finished = true
	local items = lp.items or {}
	local to_hand = {}
	local began_at = os.clock()
	-- The order: as listed, those that failed their last 2 runs last (learn.lua), so the ones that work go first.
	local LN = require("learn")
	local rest, num = {}, {}
	for i = start, #items do
		if not L.is_off(lp, items[i]) then
			rest[#rest + 1] = items[i]
			num[#rest] = i
		end
	end
	local order, late
	local left = going_on and type(lp.left) == "table" and type(lp.round) == "table" and L.left_of(lp) or {}
	if #left > 0 then
		order, late = left, 0
	else
		order, late = LN.order(rest)
		for k, j in ipairs(order) do
			order[k] = num[j]
		end
		lp.round = {}
		for k, n in ipairs(items) do
			lp.round[k] = n
		end
	end
	local mid = going_on and lp.mid or nil
	local mid_lazy, mid_wait = lp.mid_lazy, lp.mid_wait
	-- (Collected earlier in this round, or by you meanwhile, and not handed in yet: handed in with the rest.)
	if going_on and lp.market ~= false then
		local ahead = {}
		for _, i in ipairs(order) do
			ahead[i] = true
		end
		for i, n in ipairs(items) do
			C.breathe(3)
			local how, it = L.resolve(n)
			local give_i, npc = nil, nil
			if how == "script" and not ahead[i] and not L.is_off(lp, n) then
				give_i, npc = L.market_step(it)
			end
			local st = give_i ~= nil and it.steps[give_i] or nil
			if st ~= nil and st.a ~= nil and (QS.exact_items(it.name) and QS.held_exact or QS.held)(st.a) >= (st.n or 1) then
				to_hand[#to_hand + 1] = { name = n, sc = it, from = give_i, item = st.a, n = st.n or 1, npc = npc }
			end
		end
	end
	local to_do = #order
	if late > 0 then
		L.say("%s: %d that failed their last runs go last this round, with less time each.", lp.name, late)
	end
	pcall(function() require("telemetry").event("loop", { name = lp.name, from = start, of = #items, why = why or "Run Now", late = late }) end)
	require("crier").begin("loop", require("crier").loop_wanted(lp), nil, lp)
	for k, i in ipairs(order) do
		local name = items[i]
		if L.stop_asked or C.halted(began_at) then
			lp.at, lp.mid = i, nil
			lp.stopped_why = L.stop_asked and not C.halted(began_at) and (L.stop_why or "stopped (Stop Loop, Cancel, or something of Big Brother's)") or "cut off"
			L.stop_asked = true
			finished = false
			break
		end
		-- (Turned off while the loop runs: passed over, whatever is being done now finished.)
		local on = not L.is_off(lp, name)
		if on then
			lp.at, lp.mid, lp.mid_lazy, lp.mid_wait = i, name, nil, nil
			lp.left = {}
			for m = k, #order do
				lp.left[#lp.left + 1] = items[order[m]]
			end
			C.save()
		end
		local item_began = os.clock()
		C.breathe(math.huge)
		L.status = string.format("%d of %d: %s", i, #lp.items, name)
		L.changed = true
		local how, it = L.resolve(name)
		if not on then
			how = "off"
		end
		C.breathe(math.huge)
		require("crier").from(name)
		local ok = false
		local give_i, npc = nil, nil
		-- On the timer the game told of: not gone to (it stood trying to pick up a pincer still on its timer).
		local wait = how == "script" and QS.wait_left(it.name, "pickup") or nil
		-- The quest it was paused in: from its step. (Its timer may have begun as it was picked up, before the pause: that
		-- doesn't count. One begun since does: you did it yourself.)
		local step = 1
		if how == "script" and mid == name then
			step = QS.step_of(it.name)
			step = step <= #it.steps and step or 1
			if step > 1 and mid_wait then
				wait = nil
			end
		end
		if wait ~= nil then
			skipped[#skipped + 1] = string.format("%s (on its timer: ready in %s)", name, QS.time_words(wait))
			how = "waiting"
		end
		if how == "script" and lp.market ~= false then
			give_i, npc = L.market_step(it)
		end
		if how == "script" and give_i ~= nil then
			-- Collected now, handed in with the rest at the Marketplace at the end (one trip for them all).
			QS.fight_all = lp.fight_all
			local st = it.steps[give_i]
			if step >= give_i and (QS.exact_items(it.name) and QS.held_exact or QS.held)(st.a) < (st.n or 1) then
				step = 1
			end
			local good = pcall(QS.run, it, step, give_i)
			QS.fight_all = nil
			if good and (QS.exact_items(it.name) and QS.held_exact or QS.held)(st.a) >= (st.n or 1) then
				ok = true
				to_hand[#to_hand + 1] = { name = name, sc = it, from = give_i, item = st.a, n = st.n or 1, npc = npc }
			end
		elseif how == "script" then
			QS.fight_all = lp.fight_all
			local good, res = pcall(QS.run, it, step)
			QS.fight_all = nil
			ok = good and res == true
		elseif how == "daily" then
			if it.ready == false then
				skipped[#skipped + 1] = name .. " (on its timer)"
			else
				QS.fight_all = Z.fight_for(it)
				Z.start(Q, it, nil, mid == name and mid_lazy or nil)
				task.sleep(2000)
				idle_for(5)
				QS.fight_all = nil
				local now = Q.find(it.key)
				ok = now ~= nil and not now.ready
			end
		elseif how ~= "waiting" and how ~= "off" then
			skipped[#skipped + 1] = name .. " (" .. tostring(it) .. ")"
		end
		-- (Gone back to after it: how that went counts, not the death.)
		-- (Stopped or paused by you after it: that's why it ended.)
		local died = not L.stop_asked and not (how == "daily" and (ok or Z.went_back)) and QS.went_back ~= true and C.died_at ~= nil and C.died_at >= item_began
		-- Learned from: how long it took, and how it ended (not when it was on its timer, or stopped).
		if how == "script" or how == "daily" then
			if not (L.stop_asked or C.cancelled) or ok then
				LN.record(name, ok, os.clock() - item_began, (not ok) and (died and "died" or require("qscript").last_fail) or nil, how == "script" and it.lent or nil)
			end
		end
		if not ok and (died or L.stop_asked or C.cancelled) then
			lp.mid_wait = how == "script" and QS.wait_left(it.name, "pickup") ~= nil or nil
			if how == "daily" and Z.e ~= nil and Z.e.key == it.key and Z.got then
				local p = Z.hunted and (died and C.S.body or game.player.position) or nil
				lp.mid_lazy = { got = true, task = Z.task, at = p and p.cell and { cell = p.cell, x = p.x, y = p.y, z = p.z } or nil }
			end
		end
		if died then
			-- (Dead partway: the loop stops, and this quest is where it carries on.)
			L.say("%s: you died during %s; the loop stops here and carries on from it next time.", lp.name, name)
			lp.stopped_why = "you died during it"
			finished = false
			-- (No walk back or hunting after: what happens after a death is Death's and Tank's.)
			L.stop_asked = true
			break
		elseif ok then
			done = done + 1
			lp.done = lp.done or {}
			lp.done[name] = os.time()
		elseif L.stop_asked or C.cancelled then
			-- (Stopped partway through it: it's where the next run carries on.)
			lp.stopped_why = L.stop_asked and (L.stop_why or "stopped (Stop Loop or Cancel)") or "cancelled"
			finished = false
			break
		elseif how ~= nil and how ~= "waiting" and how ~= "off" and not (how == "daily" and it.ready == false) then
			local QS = require("qscript")
			skipped[#skipped + 1] = QS.last_fail ~= nil and string.format("%s (%s)", name, QS.last_fail) or name
		end
		lp.at, lp.mid = order[k + 1] or #items + 1, nil
		C.save()
	end
	-- The whole round done: the next starts at the first.
	lp.skipped = skipped
	lp.ended_at = os.time()
	if finished then
		lp.at, lp.stopped_why, lp.mid, lp.left, lp.round = nil, nil, nil, nil, nil
		C.save()
	else
		lp.stopped_why = lp.stopped_why or "stopped"
		C.save()
	end
	C.breathe(math.huge)
	local since = began_at
	-- Everything collected handed in at once, in the Marketplace. (Not after a death: Death's first.)
	local died_in = lp.stopped_why == "you died during it"
	if #to_hand > 0 and not L.stop_asked and not C.cancelled then
		L.status = string.format("handing in %d at the Marketplace", #to_hand)
		L.changed = true
		L.market_hand_in(to_hand, lp.name)
	elseif #to_hand > 0 and died_in then
		-- Died partway: once you're back to life and hunting has stopped, what was collected is handed in all the same
		-- (26 Dec 01:16: died on the Hive Eviscerator pincer with 11 tusks and pincers in your pack, none handed in).
		L.status = "back to life first, then handing in what was collected"
		L.changed = true
		local waited_from = os.clock()
		local up = C.wait_for(function() return C.alive() and C.in_world() and not C.in_portal_space() end, 60)
		task.sleep(4000)
		if up and C.alive() and not C.halted(waited_from) then
			-- (The death's stop was for the quests, not this: Cancel All meanwhile still stops it.)
			L.stop_asked, since = false, waited_from
			L.say("%s: back to life; handing in the %d collected at the Marketplace before anything else.", lp.name, #to_hand)
			L.status = string.format("handing in %d at the Marketplace", #to_hand)
			L.changed = true
			pcall(L.market_hand_in, to_hand, lp.name)
		else
			L.say("%s: %d collected and in your pack, not handed in yet (Turn In What I Have).", lp.name, #to_hand)
		end
	elseif #to_hand > 0 then
		L.say("%s: %d collected and in your pack, not handed in yet (Turn In What I Have).", lp.name, #to_hand)
	end
	-- (What they gave you, where the loop is set to give it away: on the way, before going back.)
	require("crier").close("loop", true)
	if not L.stop_asked and not C.halted(since) then
		pcall(require("crier").deliver, lp.name)
	end
	if back ~= nil and back.cell ~= nil and C.in_world() and not L.stop_asked then
		pcall(QS.DO.go, { op = "go", at = back, line = "go back" })
	end
	if hunt_after and not L.stop_asked then
		pcall(function() T.hunt(true) end)
		L.keep_home(lp, nil)
	end
	pcall(function() require("telemetry").event("loop_end", { name = lp.name, done = done, of = to_do, secs = math.floor(os.clock() - began_at),
		not_done = table.concat(skipped, "; ") }) end)
	L.say("%s: %d of %d done%s%s.", lp.name, done, to_do,
		#skipped > 0 and ("; not done: " .. table.concat(skipped, ", ")) or "",
		(not finished and lp.at ~= nil) and string.format("; it carries on from %d, %s, next time", lp.at, tostring(lp.items[lp.at])) or "")
	L.running, L.status = nil, nil
	L.changed = true
end

-- Before a "when ready" loop leaves a hunt: the fight finished first, hunting on meanwhile (nothing fought or looted,
-- nothing within 15 m, health 80% or more, not hit for 8 seconds: Stay anchored's test). Not done within
-- L.CLEAR_WAIT seconds (cows come back fast): out by /mp, which is instant and no spell. Answers how it left.
L.WHY_READY = "all ready"
function L.clear_first(lp)
	local A = require("anchor")
	L.status = "finishing the fight first"
	L.changed = true
	local stop = os.clock() + L.CLEAR_WAIT
	while os.clock() < stop and not L.stop_asked do
		if not C.alive() then
			return "dead"
		end
		if C.job == nil and A.engine_idle() and A.unsafe() == nil then
			C.info("Loops: %s: nothing left to fight here; off to do it.", lp.name)
			return "clear"
		end
		task.sleep(1000)
	end
	if L.stop_asked then
		return "stopped"
	end
	L.say("%s: the fight didn't end in %d minutes; out by /mp.", lp.name, math.floor(L.CLEAR_WAIT / 60))
	pcall(function() require("tank").ask("bb_do", { what = "monitor" }) end)
	task.sleep(500)
	local ok = C.recall(function() return C.type("/mp") end)
	return ok and "mp" or "mp failed"
end

-- Once a minute: a "when ready" loop that's on, every quest in it ready, and Big Brother free, is run.
function L.check_ready()
	local c = C.S.loops
	for _, lp in ipairs(type(c) == "table" and c.list or {}) do
		if lp.on and lp.when == "ready" and not lp.paused and L.running == nil then
			local all = L.all_ready(lp)
			L.ready_note[lp.name] = L.ready_text(lp)
			L.changed = true
			if all and busy() == nil then
				L.running = lp.name
				local was = C.tank.mode
				C.spawn("loop", function() L.run(lp, L.WHY_READY, was) end)
				return lp.name
			end
		end
	end
	return nil
end
C.spawn("loops_ready", function()
	while true do
		task.sleep(60000)
		pcall(L.check_ready)
	end
end)

-- The Marketplace's own hand-ins, by whom a quest's script gives to (Conquest's Marketplace, its back room off the
-- main floor to the SW, as its wiki has it): the tusks to its Brighteyes, the pincers to Black Market Behdo.
L.MARKET_NPC = { ["brighteyes, the tailor"] = "Brighteyes, the Tailor", ["behdo yii"] = "Black Market Behdo" }
L.MARKET = 0x5756
-- Where they stand in Conquest's Marketplace (seen there, 24 Dec): gone to when Big Brother hasn't seen them yet itself
-- (the back room is out of sight from where /mp lands you; Turn In What I Have stood waiting at the landing).
L.MARKET_SPOT = {
	["Brighteyes, the Tailor"] = { cell = 0x57560123, x = 0.771, y = -74.52, z = 0.005 },
	["Black Market Behdo"] = { cell = 0x57560123, x = 4.258, y = -74.518, z = 0.005 },
}
-- A script whose last step hands in to one of them: the hand-in's step and who takes it there; or nil.
function L.market_step(sc)
	local steps = sc and sc.steps or {}
	local last = steps[#steps]
	if last ~= nil and last.op == "give" and last.b ~= nil then
		local npc = L.MARKET_NPC[string.lower(last.b)]
		if npc ~= nil then
			return #steps, npc
		end
	end
	return nil
end
-- Where a Marketplace NPC stands, once seen (kept, C.S.npc_at). In the Marketplace, everyone in it is in sight.
local function npc_object(name)
	local ok, o = pcall(function() return game.world:first({ name = name, sort = "distance" }) end)
	return ok and o or nil
end
function L.npc_at(name)
	local o = npc_object(name)
	if o ~= nil and o.position ~= nil and math.floor((o.position.cell or 0) / 0x10000) == L.MARKET then
		C.S.npc_at = C.S.npc_at or {}
		local p = o.position
		local had = C.S.npc_at[name]
		C.S.npc_at[name] = { cell = p.cell, x = p.x, y = p.y, z = p.z }
		if had == nil then
			C.info("Loops: %s seen in the Marketplace; where they stand is kept for hand-ins.", name)
			C.save()
		end
	end
	-- Yours (the Quest Knowledge Base) first, then where they were seen, then Big Brother's own spots for them.
	local WH = require("where")
	local at, by = WH.person_known(name)
	if by == WH.YOU then
		return at
	end
	if o ~= nil and o.position ~= nil and math.floor((o.position.cell or 0) / 0x10000) == L.MARKET then
		WH.saw(o)
	end
	return C.S.npc_at and C.S.npc_at[name] or at or L.MARKET_SPOT[name]
end
-- Learned whenever they're in sight in the Marketplace, not only on a hand-in: from where /mp lands you the back room
-- is out of sight, and a hand-in that had never seen them went off to Oolutanga's Refuge and Redspire instead.
C.spawn("loops", function()
	while true do
		task.sleep(3000)
		local p = game.player.position
		if p ~= nil and math.floor((p.cell or 0) / 0x10000) == L.MARKET then
			for _, name in pairs(L.MARKET_NPC) do
				if not (C.S.npc_at and C.S.npc_at[name]) then
					pcall(L.npc_at, name)
				end
			end
			if not (C.S.npc_at and C.S.npc_at["Conquest Town Crier"]) then
				pcall(L.npc_at, "Conquest Town Crier")
			end
		end
	end
end)
-- Hands each in at the Marketplace (/mp first), and only there: one it can't hand in stays in your pack, said why.
-- (Handed in where its script says instead, the tusks went to Oolutanga's Refuge, whose Brighteyes refused them, and
-- the pincers to Redspire.) Answers how many were handed in.
-- Room for what a hand-in pays (28 Dec 05:34: the main pack filled up partway, and a Conquest Coin, a trade note, kits
-- and gems Behdo "tries to give you" were lost): things moved into side packs; then what goes to the Town Crier given to
-- him now rather than at the end. Answers whether there's room.
L.REWARD_ROOM = 10
function L.room_for_rewards(who)
	local PR, CR = require("packroom"), require("crier")
	if PR.main_free() >= L.REWARD_ROOM then
		return true
	end
	PR.make_room(L.REWARD_ROOM)
	if PR.main_free() >= L.REWARD_ROOM then
		return true
	end
	local cap = CR.cap
	if cap ~= nil and cap.owner == "loop" and cap.any then
		CR.pass(who)
	end
	return PR.main_free() >= L.REWARD_ROOM
end
-- Each item's time, in seconds; past it, it's kept and the next one is handed in.
L.GIVE_MOST = 90
function L.market_hand_in(list, who)
	L.handing = true
	local good, n = pcall(L.market_all, list, who)
	L.handing = nil
	if not good then
		error(n, 0)
	end
	return n
end
function L.market_all(list, who)
	local QS = require("qscript")
	local began_at = os.clock()
	local here = game.player.position
	if here == nil or math.floor((here.cell or 0) / 0x10000) ~= L.MARKET then
		L.say("%s: to the Marketplace to hand in %d.", who or "Loops", #list)
		C.recall(function() return C.type("/mp") end)
		task.sleep(1500)
	end
	local given, other, unknown = 0, {}, {}
	for _, q in ipairs(list) do
		if L.stop_asked or C.halted(began_at) then
			break
		end
		C.breathe(math.huge)
		local have = QS.exact_items(q.sc and q.sc.name or q.name) and QS.held_exact or QS.held
		if have(q.item) >= (q.n or 1) and not L.room_for_rewards(who) then
			L.say("%s: stopped with %d free in your main pack: %s pays in up to %d items, and what doesn't fit is lost. Make room, then Turn In What I Have.",
				who or "Loops", require("packroom").main_free(), q.npc, L.REWARD_ROOM)
			break
		end
		if have(q.item) >= (q.n or 1) then
			local at = nil
			C.wait_for(function()
				at = L.npc_at(q.npc)
				return at ~= nil or C.cancelled
			end, 8)
			local ok, why = false, nil
			if at ~= nil then
				L.status = string.format("handing %s to %s", q.item, q.npc)
				L.changed = true
				QS.giving_for = q.sc and q.sc.name or q.name
				require("crier").from(QS.giving_for)
				local good
				good, ok, why = C.within(L.GIVE_MOST, function() return QS.DO.give({ op = "give", a = q.item, b = q.npc, at = at, exact = have == QS.held_exact, line = "give " .. q.item .. " > " .. q.npc }) end)
				QS.giving_for = nil
				if not good then
					ok, why = false, tostring(ok)
				end
				local w = QS.wait_left(q.sc and q.sc.name or q.name, "handin")
				if w ~= nil and have(q.item) >= (q.n or 1) then
					why = "its hand-in is on its timer: the game says ready in " .. QS.time_words(w)
				end
			else
				why = string.format("Big Brother hasn't seen where %s stands yet", q.npc)
				unknown[q.npc] = true
			end
			-- (Gone from your pack is handed in, whatever word came back: Behdo takes a pincer, pays, and the game still says
			-- "refused (0x04CD)". 28 Dec 05:33: seven he'd paid for were said to be kept.)
			if have(q.item) < (q.n or 1) then
				given = given + 1
			else
				other[#other + 1] = q
				if ok and why == "nil" or why == nil then
					why = string.format("%s gave it back", q.npc)
				end
				q.why = tostring(why)
				L.say("%s: %s kept: %s.", who or "Loops", q.item, tostring(why))
			end
		end
	end
	-- Those the Marketplace didn't take stay in your pack.
	local names = {}
	for n in pairs(unknown) do
		names[#names + 1] = n
	end
	table.sort(names)
	L.say("%s: %d of %d handed in at the Marketplace.%s%s", who or "Loops", given, #list,
		#other > 0 and string.format(" %d kept in your pack (Turn In What I Have hands them in later).", #other) or "",
		#names > 0 and string.format(" Walk into the Marketplace's back room once (off the main floor to the SW) so Big Brother sees %s and remembers where they stand.", table.concat(names, " and ")) or "")
	return given
end

-- The quests of a loop whose items are in your pack: { { name, sc, from } }, `from` the step after collecting
-- (the hand-in). A quest is in when every item its collect steps want is held.
function L.held_quests(lp)
	local QS = require("qscript")
	local out = {}
	for _, name in ipairs(lp.items or {}) do
		C.breathe(3)
		local sc = QS.find(name)
		if sc ~= nil then
			local all, first_give, any = true, nil, false
			for i, st in ipairs(sc.steps or {}) do
				if st.op == "collect" then
					any = true
					if (QS.exact_items(name) and QS.held_exact or QS.held)(st.a) < (st.n or 1) then
						all = false
					end
				elseif st.op == "give" and first_give == nil then
					first_give = i
				end
			end
			if any and all and first_give ~= nil then
				out[#out + 1] = { name = name, sc = sc, from = first_give }
			end
		end
	end
	return out
end
-- Turn In What I Have: straight to the NPCs with what's in your pack (a tusk or pincer collected, then off to an
-- event), each handed in; nothing hunted. Then back where you were.
function L.turn_in(lp, was)
	local QS = require("qscript")
	L.running, L.stop_asked = lp.name .. " (turning in)", false
	local ok, err = pcall(function()
		task.sleep(0)
		local list = L.held_quests(lp)
		if #list == 0 then
			L.say("%s: nothing of it in your pack to turn in.", lp.name)
			return
		end
		-- After: where you were hunting, hunting again; or where the loop took you from, had it been cut off.
		local T = require("tank")
		local back, hunt_after = game.player.position, (was or (C.tank or {}).mode) == "hunting"
		if hunt_after then
			back = require("anchor").home() or back
			L.keep_home(lp, back)
			pcall(function() T.ask("bb_do", { what = "monitor" }) end)
			task.sleep(1500)
		elseif L.home_of(lp) ~= nil then
			back, hunt_after = L.home_of(lp), true
		end
		L.say("%s: turning in %d: %s.", lp.name, #list, table.concat((function()
			local n = {}
			for _, q in ipairs(list) do
				n[#n + 1] = q.name
			end
			return n
		end)(), ", "))
		local done = 0
		local market = {}
		local began_at = os.clock()
		require("crier").begin("loop", require("crier").loop_wanted(lp), nil, lp)
		for i, q in ipairs(list) do
			if L.stop_asked or C.halted(began_at) then
				break
			end
			C.breathe(math.huge)
			local give_i, npc = nil, nil
			if lp.market ~= false then
				give_i, npc = L.market_step(q.sc)
			end
			if give_i ~= nil then
				local st = q.sc.steps[give_i]
				market[#market + 1] = { name = q.name, sc = q.sc, from = give_i, item = st.a, n = st.n or 1, npc = npc }
			else
				L.status = string.format("turning in %d of %d: %s", i, #list, q.name)
				require("crier").from(q.name)
				L.changed = true
				local good, res = pcall(QS.run, q.sc, q.from)
				if good and res == true then
					done = done + 1
				end
			end
		end
		if #market > 0 and not L.stop_asked then
			done = done + L.market_hand_in(market, lp.name)
		end
		require("crier").close("loop", true)
		if not L.stop_asked and not C.halted(began_at) then
			pcall(require("crier").deliver, lp.name)
		end
		if back ~= nil and back.cell ~= nil and C.in_world() and not L.stop_asked then
			pcall(QS.DO.go, { op = "go", at = back, line = "go back" })
		end
		L.say("%s: %d of %d turned in%s.", lp.name, done, #list, hunt_after and not L.stop_asked and "; hunting again" or "")
		if hunt_after and not L.stop_asked and C.alive() then
			pcall(function() T.hunt(true) end)
			L.keep_home(lp, nil)
		end
	end)
	L.running, L.status, L.handing = nil, nil, nil
	L.changed = true
	if not ok then
		C.say("Loops: turning in stopped: %s", tostring(err))
	end
end

-- For Collect Logs: each loop's state, what's in your pack to hand in, where the Marketplace's NPCs stand (when
-- seen), and the quest timers the game told of.
function L.describe()
	local QS = require("qscript")
	local out = {}
	out[#out + 1] = "Running: " .. tostring(L.running) .. (L.status and (" (" .. L.status .. ")") or "")
	for _, lp in ipairs(L.cfg().list or {}) do
		C.breathe(2)
		local held = {}
		for _, q in ipairs(L.held_quests(lp)) do
			held[#held + 1] = q.name
		end
		out[#out + 1] = string.format("%s: on=%s when=%s market=%s at=%s; stopped: %s; ready: %s; in your pack to hand in: %s",
			tostring(lp.name), tostring(lp.on == true), tostring(lp.when or "hours"), tostring(lp.market ~= false), tostring(lp.at),
			tostring(lp.stopped_why), L.ready_text(lp), #held > 0 and table.concat(held, ", ") or "none")
		local off = {}
		for _, n in ipairs(lp.items or {}) do
			if L.is_off(lp, n) then
				off[#off + 1] = n
			end
		end
		if #off > 0 then
			out[#out + 1] = "  turned off: " .. table.concat(off, ", ")
		end
		if lp.skipped and #lp.skipped > 0 then
			out[#out + 1] = "  last round not done: " .. table.concat(lp.skipped, "; ")
		end
	end
	local npcs = {}
	for _, name in pairs(L.MARKET_NPC) do
		local at = C.S.npc_at and C.S.npc_at[name]
		npcs[#npcs + 1] = string.format("%s %s", name, at and string.format("seen at %08X %.1f %.1f %.1f", at.cell or 0, at.x or 0, at.y or 0, at.z or 0) or "not seen yet")
	end
	table.sort(npcs)
	out[#out + 1] = "Marketplace hand-ins: " .. table.concat(npcs, "; ")
	local waits = {}
	for name, w in pairs(C.S.quest_wait or {}) do
		local p, h = QS.wait_left(name, "pickup"), QS.wait_left(name, "handin")
		if p or h then
			waits[#waits + 1] = string.format("%s%s%s", name, p and (" pickup in " .. QS.time_words(p)) or "", h and (" hand-in in " .. QS.time_words(h)) or "")
		end
	end
	table.sort(waits)
	out[#out + 1] = "Timers the game told of: " .. (#waits > 0 and table.concat(waits, "; ") or "none now")
	return table.concat(out, "\n")
end

function L.stop()
	if L.running == nil or L.stop_asked then
		return
	end
	L.stop_asked = true
	L.stop_why = L.stop_why or "Stop Loop (or Cancel)"
	-- (The trip or step under way stops too, not just what comes after it.)
	C.halt("loop stopped")
	pcall(function() require("lazy").stop() end)
	pcall(function() require("johnloop").stop() end)
	pcall(function()
		local QS = require("qscript")
		if QS.running ~= nil then
			QS.stop()
		end
	end)
	L.say("%s stopped.", L.running)
end

-- Called every refresh; at most once a minute: a loop that's on and due is run (one at a time), unless Big Brother
-- is busy (tried again a minute later).
L.checked_at = -1000
function L.tick()
	if os.clock() - L.checked_at < 60 then
		return
	end
	L.checked_at = os.clock()
	local c = C.S.loops
	if type(c) ~= "table" then
		return
	end
	for _, lp in ipairs(c.list or {}) do
		local at = L.next_at(lp)
		if at ~= nil and os.time() >= at and busy() == nil then
			L.running = lp.name
			local was = C.tank.mode
			C.spawn("loop", function() L.run(lp, "due", was) end)
			return
		end
	end
end

return L
