-- A script for any quest with a write-up, worked out as you ask for it: from its walkthrough, and from what Big Brother
-- knows of the world (who stands where, what carries what, which portal leads into which dungeon). What it can do it does;
-- a step it can't make out, or that doesn't come off, is yours: said, waited for, and gone on from once you've done it.
-- (31 Dec 08:01, the Slave Master: "I have the write up and all of the steps in BB. So it should be able to do this quest".
-- 581 quests of 779 had no script: tools/mkworld.py only writes one where every step is certain.)
--
-- Its steps are the quest scripts' own (qscript.lua), and these, for any script:
--   seek <Thing> with <Item> @ place | place    the item used at each place till the thing shows
--   sweep <Name>/<Name> @ place | place         each place gone to, and all of them there fought
--   round <Item> from <Monster>; <Item> from <Monster> @ place | place    round the places till you hold them all
--   unless <Timer> <step>, unless [Item] <step>  passed over while that timer runs, or you hold the item (qscript.lua)
--   useitem <Item>                               one of yours used
--   you <words>                                 yours to do
local C = require("core")
local QS, RQ, WH, W = require("qscript"), require("retail"), require("where"), require("world")
local M = { next = false, waiting = nil }
local made = {}

local function low(s)
	return string.lower(tostring(s or ""))
end
local function trim(s)
	return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end
local function over()
	return QS.stopping or C.cancelled or QS.give_up ~= nil
end

-- The steps -------------------------------------------------------------------------------------------

local function in_sight(name, within)
	local ok, list = pcall(function() return game.world:find({ name_contains = name, sort = "distance", within = within, limit = 6 }) end)
	for _, o in ipairs(ok and type(list) == "table" and list or {}) do
		if (o.container or 0) == 0 and o.class ~= "Corpse" and o.class ~= "Player" then
			return o
		end
	end
	return nil
end
M.SEEK_USES, M.SEEK_WAIT = 2, 5
function QS.DO.seek(s)
	local thing, item = string.match(s.a, "^(.-)%s+with%s+(.+)$")
	thing, item = thing or s.a, item
	if #(s.round or {}) == 0 then
		return false, "no places to look for the " .. thing
	end
	for _, p in ipairs(s.round) do
		if in_sight(thing, 60) ~= nil then
			return true
		elseif over() then
			return false, "stopped"
		end
		local ok, why = QS.walk(p, function() return in_sight(thing, 40) ~= nil or QS.dist(game.player.position, p) <= 3 end, "where the " .. thing .. " may be")
		if in_sight(thing, 60) ~= nil then
			return true
		elseif ok or QS.dist(game.player.position, p) <= 12 then
			for _ = 1, item ~= nil and M.SEEK_USES or 0 do
				local it = QS.in_pack(item)
				if it == nil then
					return false, "no " .. item .. " in your pack"
				end
				pawait(act.use(it.id))
				if C.wait_for(function() return in_sight(thing, 60) ~= nil or over() end, M.SEEK_WAIT) and not over() then
					return true
				end
			end
		else
			C.info("Quests: couldn't get to one of the places for the %s: %s.", thing, tostring(why))
		end
	end
	return false, "the " .. thing .. " isn't at any of its " .. #s.round .. " places"
end

M.SWEEP_NEAR, M.SWEEP_QUIET, M.SWEEP_MOST = 22, 4, 240
function QS.DO.sweep(s)
	local names = {}
	for n in string.gmatch(s.a, "[^/]+") do
		names[#names + 1] = trim(n)
	end
	local function foe()
		for _, n in ipairs(names) do
			local o = QS.monster_like(n, M.SWEEP_NEAR)
			if o ~= nil then
				return o
			end
		end
		return nil
	end
	local reached, why = 0, nil
	for i, p in ipairs(s.round or {}) do
		if over() then
			return false, "stopped"
		end
		QS.step_spot = p
		local ok, w = QS.walk(p, function() return QS.dist(game.player.position, p) <= 6 end, names[1])
		if ok or QS.dist(game.player.position, p) <= 12 then
			reached = reached + 1
		else
			why = w
		end
		if foe() ~= nil and not over() then
			local HO = require("hold")
			QS.hunting = true
			local claim = HO.want({ name = names[1], monster = names[1], close = true })
			local began, quiet = os.clock(), nil
			while not over() and os.clock() - began < M.SWEEP_MOST do
				quiet = foe() == nil and (quiet or os.clock()) or nil
				if quiet ~= nil and os.clock() - quiet >= M.SWEEP_QUIET then
					break
				end
				if not HO.keep(claim) then
					break
				end
				task.sleep(700)
			end
			HO.done(claim)
			QS.hunting = false
		end
		pcall(function() require("idle").progress("a part cleared") end)
		C.info("Quests: %d of %d parts looked through for the %s.", i, #s.round, s.a)
	end
	if reached == 0 then
		return false, why or "couldn't get to any of it"
	end
	return true
end

M.ROUNDS, M.ROUND_BOX = 3, 150
function QS.DO.round(s)
	local want = {}
	for item, from in string.gmatch(s.a .. ";", "%s*(.-)%s+from%s+(.-)%s*;") do
		want[#want + 1] = { item = item, from = from }
	end
	local function left()
		for _, w in ipairs(want) do
			if QS.in_pack(w.item) == nil then
				return w
			end
		end
		return nil
	end
	local why = nil
	for _ = 1, M.ROUNDS do
		for _, p in ipairs(s.round or {}) do
			if left() == nil then
				return true
			elseif over() then
				return false, "stopped"
			end
			local function there()
				for _, w in ipairs(want) do
					if QS.in_pack(w.item) == nil and QS.in_place(p) and QS.monster_like(w.from, 25) ~= nil then
						return true
					end
				end
				return left() == nil
			end
			QS.step_spot = p
			local ok, no = QS.walk(p, function() return there() or QS.in_place(p) and QS.dist(game.player.position, p) <= 6 end, want[1].from)
			if not ok and not there() then
				why = no
			end
			for _, w in ipairs(want) do
				if QS.in_pack(w.item) == nil and not over() and QS.monster_like(w.from, 40) ~= nil then
					local took, no2 = QS.DO.collect({ op = "collect", a = w.item, n = 1, b = w.from, at = p, line = s.line })
					why = not took and no2 or why
				end
			end
			pcall(function() require("idle").progress("a room looked in") end)
		end
	end
	local w = left()
	if w == nil then
		return true
	end
	return false, string.format("no %s (%s)", w.item, tostring(why or ("no " .. w.from .. " in any of its rooms")))
end

-- Steps passed over: a timer of theirs running, or the item held.
function M.passed(st)
	if st == nil then
		return false
	end
	return st.skip_item ~= nil and QS.in_pack(st.skip_item) ~= nil
		or st.skip_flag ~= nil and (require("quests").flag_left(st.skip_flag) or 0) > 0
end
-- (The timers read afresh, for a script that goes by them.)
function M.begin(sc)
	QS.hands = nil
	for _, st in ipairs(sc.steps) do
		if st.skip_flag ~= nil then
			local Q = require("quests")
			local before = Q.read_at()
			pcall(function() require("progress").run("/myquests") end)
			C.wait_for(function() return Q.read_at() ~= before or over() end, 10)
			return
		end
	end
end

function QS.DO.useitem(s)
	local it = QS.in_pack(s.a)
	if it == nil then
		return false, "no " .. s.a .. " in your pack"
	end
	-- (Used at a place: the Enchanted Mana Stone in a mana field, the Strange Jewel at each grave.)
	if s.at ~= nil then
		local there, why = QS.walk(s.at, function() return QS.in_place(s.at) and QS.dist(game.player.position, s.at) <= 2 end, s.a)
		if over() then
			return false, "stopped"
		elseif not there then
			return false, why
		end
	end
	local before = C.arrivals()
	local ok, err = pawait(act.use(it.id))
	task.sleep(2500)
	C.wait_for(function() return not C.in_portal_space() end, 40)
	return ok ~= false or C.arrivals() > before, tostring(err)
end

-- What the step after is for, come in sight: a sign that yours is done.
local function sign(st)
	if st == nil then
		return nil
	end
	local op = st.op
	if op == "talk" or op == "reward" then
		return st.a, function() return in_sight(st.a, 15) ~= nil end
	elseif op == "give" then
		return st.b, function() return QS.in_pack(st.a) ~= nil and in_sight(st.b, 15) ~= nil end
	elseif op == "use" or op == "portal" then
		return st.a, function() return in_sight(st.a, 10) ~= nil end
	elseif op == "kill" or op == "clear" then
		return st.a, function() return QS.monster_like(st.a, 25) ~= nil end
	elseif op == "collect" and (st.b or "") ~= "" then
		return st.b, function() return QS.monster_like(st.b, 25) ~= nil or QS.in_pack(st.a) ~= nil end
	elseif op == "loot" or op == "pickup" or op == "collect" or op == "have" then
		return "the " .. st.a, function() return QS.in_pack(st.a) ~= nil end
	end
	return nil
end
-- Yours to do: said, and waited for till Next Step is pressed, or what comes after is in front of you. Only where you
-- asked for the quest yourself (QS.assist): a loop has nobody there to do it.
function M.hand(words, why, ready, label)
	if not QS.assist then
		return false, why or "a step for you: " .. words
	end
	local i = QS.now_i or 0
	local nx = (QS.steps_now or {})[i + 1]
	local name, seen = nil, ready
	if seen == nil then
		name, seen = sign(nx ~= nil and nx.op == "guide" and nx.st or nx)
	end
	local was = seen ~= nil and seen()
	M.next, M.waiting, QS.hands = false, words, true
	QS.changed = true
	local line = string.format("%s%s: %s", label or "Your turn", why ~= nil and " (" .. why .. ")" or "", words)
	C.say("%s", line)
	C.say(ready ~= nil and "Big Brother goes on by itself once that's done, or when you press Next Step (Quests tab)." or name ~= nil and "Big Brother carries on once you're at %s, or when you press Next Step (Quests tab)." or "Press Next Step (Quests tab) when it's done; Big Brother carries on from there.", tostring(name))
	pcall(function() ui.toast(string.sub(line, 1, 180), 10) end)
	local ok = false
	while not over() do
		task.sleep(700)
		pcall(function() require("idle").progress("your turn") end)
		if M.next then
			ok = true
			break
		elseif seen ~= nil and C.in_world() and not C.in_portal_space() then
			local now = seen()
			if now and not was then
				ok = true
				break
			end
			was = now
		end
	end
	M.next, M.waiting, QS.hands = false, nil, nil
	QS.changed = true
	return ok, "stopped"
end
-- Next Step pressed: whether it was for a step of yours.
function M.pressed()
	if M.waiting == nil then
		return false
	end
	M.next = true
	return true
end
-- A step in plain words.
local SAYS = { useitem = "Use the %s", sweep = "Clear out the %s", task = "Kill what the task asks for: %s", have = "Have %s with you", wait = "Wait %s", search = "Look for %s", recall = "Recall: %s", follow = "Follow the way: %s", enter = "Go into %s", boss = "Kill %s", you = "%s", talk = "Talk to %s", kill = "Kill %s", collect = "Get %s", loot = "Get %s", pickup = "Pick up %s", use = "Use %s", portal = "Take the %s portal",
	seek = "Find %s", round = "Get %s", clear = "Kill every %s", go = "Go to the place" }
function M.plain(s)
	local out
	if s.op == "give" then
		out = string.format("Give %s to %s", s.a, s.b)
	elseif s.op == "portal" then
		out = string.format("Take the %s portal", (string.gsub(s.a, " [Pp]ortal$", "")))
	elseif s.op == "useon" then
		out = string.format("Use %s on the %s", s.a, s.b)
	elseif s.op == "combine" then
		out = string.format("Use %s on %s, both in your pack", s.a, s.b)
	elseif s.op == "loot" and (s.b or "") ~= "" then
		out = string.format("Take %s from the %s", s.a, s.b)
	else
		out = string.format(SAYS[s.op] or (s.op .. " %s"), tostring(s.a or "")) .. ((s.n or 1) > 1 and " x" .. s.n or "") .. (s.op == "collect" and (s.b or "") ~= "" and " from " .. s.b or "")
	end
	local ok, w = pcall(WH.words, s.at)
	return out .. (s.at ~= nil and ok and type(w) == "string" and w ~= "" and w ~= "indoors" and " (" .. w .. ")" or "") .. (s.hint ~= nil and ". The write-up: " .. string.gsub(s.hint, "[%. ]+$", "") or "")
end
-- Guide Me: every step of the quest's script, in turn: taken to where it is, told what to do there, and on once it's done,
-- or when Next Step is pressed. What's done there is the player's. (31 Dec, a player in Al-Arqas: Guide Me took him to the
-- quest's giver and said that was the last step: it went only by the places its write-up names.)
M.GUIDE = "Guide: "
local spoke = { at = -1e9, who = "" }
C.on("chat.line", function(e)
	local who = string.match(tostring(e.text or ""), "^(.-) tells you, ") or string.match(tostring(e.text or ""), "^(.-) gives you ")
	if who ~= nil and QS.hands then
		spoke = { at = os.clock(), who = low(string.gsub(who, "<.->", "")) }
	end
end)
local kills = {}
C.on("combat.kill", function(e)
	if QS.hands and M.guiding ~= nil then
		kills[#kills + 1] = low(type(e) == "table" and (e.name or e.target_name or e.monster) or "")
	end
end)
-- Whether a step has been done since you were told of it: a function, or nil when nothing shows it.
local function done_sign(st)
	local op, began = st.op, os.clock()
	if op == "collect" or op == "loot" or op == "pickup" or op == "have" or op == "grab" or op == "round" then
		if op == "round" then
			return nil
		end
		return function() return QS.held(st.a) >= (st.n or 1) end
	elseif op == "give" then
		local had = QS.in_pack(st.a) ~= nil
		return function()
			local has = QS.in_pack(st.a) ~= nil
			local gone = had and not has
			had = had or has
			return gone
		end
	elseif op == "talk" then
		-- (A moment more, for all they have to say and give.)
		-- And what a later step uses and they hand out, in your pack. (1 Jan 02:36: on to the portal at her greeting, 14 s
		-- before she gave the key.)
		local due = {}
		local who = M.what(st.a)
		for i = (QS.now_i or 1) + 1, #(QS.steps_now or {}) do
			local x = QS.steps_now[i]
			x = x.op == "guide" and x.st or x
			for _, h in ipairs((x.op == "useon" or x.op == "useitem" or x.op == "give") and who ~= nil and who.person ~= nil and who.person.hands or {}) do
				if low(h) == low(x.a) and QS.in_pack(x.a) == nil then
					due[#due + 1] = x.a
				end
			end
		end
		if #due > 0 then
			return function()
				for _, x in ipairs(due) do
					if QS.in_pack(x) == nil then
						return false
					end
				end
				return true
			end
		end
		return function() return spoke.at > began and os.clock() - spoke.at > 3 and string.find(spoke.who, low(st.a), 1, true) ~= nil end
	elseif op == "kill" then
		local from = #kills
		return function()
			local n = 0
			for i = from + 1, #kills do
				n = n + (string.find(kills[i], low(st.a), 1, true) and 1 or 0)
			end
			return n >= (st.n or 1)
		end
	elseif op == "use" or op == "portal" or op == "useitem" or op == "recall" then
		local before = C.arrivals()
		local to = op == "portal" and W.leads(st.a, st.at) or nil
		if to ~= nil then
			-- (There, not just through some portal.)
			return function() return not C.in_portal_space() and W.block(game.player.position) == W.block(to) end
		end
		return function() return C.arrivals() > before and not C.in_portal_space() end
	end
	return nil
end
local GOES = { go = true, portal = true, recall = true, enter = true, follow = true }
local NEAR = { talk = 4, give = 4, use = 4, useon = 4, pickup = 4, loot = 5 }
function QS.DO.guide(s)
	local st = QS.resolve(s.of, s.st)
	local i, n = QS.now_i or 1, #(QS.steps_now or {})
	-- (Where the Quest Knowledge Base has it, as Do It All goes: yours, then seen, then Big Brother's.)
	st = st ~= nil and QS.with_places(s.of, i, st, QS.job_keys_for(s.of)) or s.st
	local words = M.plain(st)
	M.guiding = string.format("Guide Me, step %d of %d: %s", i, n, words)
	QS.changed = true
	local ready = done_sign(st)
	if (st.op == "collect" or st.op == "loot" or st.op == "pickup" or st.op == "have") and ready ~= nil and ready() then
		C.say("Guide Me, step %d of %d: you already have the %s.", i, n, st.a)
		return true
	end
	if GOES[st.op] then
		C.say("Guide Me, step %d of %d: %s. Taking you.", i, n, words)
		local ok, why = QS.DO[st.op](st)
		if ok or over() or why == "stopped" then
			return ok, why
		end
		return M.hand(words, tostring(why), ready, string.format("Guide Me, step %d of %d", i, n))
	end
	local p, out = QS.pin(st)
	local at = not out and (p.at or p.round ~= nil and p.round[1]) or nil
	local trouble = nil
	if at ~= nil then
		local near = NEAR[st.op] or 15
		if not (QS.in_place(at) and QS.dist(game.player.position, at) <= near) then
			C.say("Guide Me, step %d of %d: %s. Taking you there.", i, n, words)
			QS.step_spot = at
			local ok, why = QS.walk(at, function() return QS.in_place(at) and QS.dist(game.player.position, at) <= near end, st.a or "the next step")
			if over() or not ok and why == "stopped" then
				return false, "stopped"
			elseif not ok then
				trouble = "couldn't get you all the way: " .. tostring(why)
			end
		end
	end
	return M.hand(words, trouble, ready, string.format("Guide Me, step %d of %d", i, n))
end
-- The script Guide Me goes by: the quest's own, each step guided. In a task. Or nil and why.
function M.guide_script(q, way)
	local sc = QS.find(q.title, way)
	local why = nil
	if sc == nil then
		sc, why = M.make(q)
	end
	if sc == nil then
		return nil, why
	end
	local steps = {}
	for i, st in ipairs(sc.steps) do
		steps[i] = { op = "guide", st = st, of = sc, a = st.a, line = st.line or "", skip_flag = st.skip_flag, skip_item = st.skip_item }
	end
	return { name = M.GUIDE .. q.title, steps = steps, guide = true }
end
-- Guide Me on a quest: true once it's through; false when stopped; nil when there are no steps to guide by. In a task.
function M.guide(q, way)
	local sc, why = M.guide_script(q, way)
	if sc == nil then
		return nil, why
	end
	local from = QS.step_of(sc.name)
	C.say("Guide Me: %s, %d steps%s. It takes you to each and says what to do; do it, and it goes on. Next Step skips ahead; Guide Me again stops.",
		q.title, #sc.steps, from > 1 and string.format(", from step %d where you left it (Start Script Over: from the first)", from) or "")
	QS.assist = true
	local fine, done = pcall(QS.run, sc)
	QS.assist, M.guiding = nil, nil
	QS.changed = true
	if not fine then
		error(done, 0)
	end
	if done == true then
		C.say("Guide Me: that was the last step of %s.", q.title)
	end
	return done == true
end
-- Whether Guide Me is under way, on this quest when one is named.
function M.guides(title)
	return QS.running ~= nil and (title ~= nil and QS.running == M.GUIDE .. title or title == nil and string.sub(tostring(QS.running), 1, #M.GUIDE) == M.GUIDE)
end
function QS.DO.you(s)
	return M.hand(s.a)
end

local SKIP = { "dialog", "reward", "title", "notes", "lore", "map", "trivia", "monster", "creature", "history", "using ", "loot", "timer", "tips", "video" }

-- Facts ------------------------------------------------------------------------------------------------
-- questdata/facts_*.txt (tools/mkfacts.py): who takes and hands out what, where an item comes from, what's used where.

local texts = {}
local function fact(file, name)
	local t = texts[file]
	if t == nil then
		C.breathe(math.huge)
		t = files.package("questdata/facts_" .. file .. ".txt") or ""
		texts[file] = t
		C.breathe(math.huge)
	end
	local i, j = string.find(t, "\n" .. low(name) .. "\t", 1, true)
	C.breathe(0.3)
	if i == nil then
		return nil
	end
	local f = {}
	for x in string.gmatch(string.sub(t, j + 1, (string.find(t, "\n", j + 1, true) or #t + 1) - 1) .. "\t", "([^\t]*)\t") do
		f[#f + 1] = x
	end
	return f
end
-- A file's text, held by whoever asked though it's let go of meanwhile (M.slim).
local function whole(file)
	while texts[file] == nil do
		fact(file, "?")
	end
	return texts[file]
end
-- (The items' file whole, for the Knowledge Base to look names up in.)
function M.items_text()
	return whole("items")
end
local function list(text)
	local out = {}
	for x in string.gmatch(text or "", "[^;]+") do
		out[#out + 1] = x
	end
	return out
end
local function spots(text)
	local out = {}
	for _, x in ipairs(list(text)) do
		local p = W.spot(x)
		-- (0x0007: the servers' store room, where one of everything lies.)
		if p ~= nil and W.block(p) ~= 7 then
			out[#out + 1] = p
		end
	end
	return out
end
-- What's used, by the landblock it stands in: { name, kind, keys, at }.
-- (Looked up in the text, a landblock at a time, and the last few kept: all of it as tables was 4 MB of Pyreal's 64 for a
-- plugin. 1 Jan 08:58: "stopped: out of memory".)
local blocks, blocks_n = {}, 0
local function objects_in(b)
	if blocks[b] ~= nil then
		return blocks[b]
	end
	local text, out, seen = whole("objects"), {}, {}
	local hex = string.format("%04X", b or 0)
	for _, lead in ipairs({ "\t", ";" }) do
		local from = 1
		while true do
			C.breathe(0.5)
			local i = string.find(text, lead .. hex, from, true)
			if i == nil then
				break
			end
			-- (Back to where its line begins.)
			local a, back = 1, i
			while back > 1 do
				local lo = math.max(1, back - 400)
				local nl = string.match(string.sub(text, lo, back - 1), "^.*()\n")
				if nl ~= nil then
					a = lo + nl
					break
				end
				back = lo
			end
			local z = string.find(text, "\n", i, true) or #text + 1
			from = z
			if not seen[a] then
				seen[a] = true
				local _, name, kind, keys, at = string.match(string.sub(text, a, z - 1), "^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
				for x in string.gmatch(at or "", "[^;]+") do
					local p = string.sub(x, 1, 4) == hex and b ~= 7 and W.spot(x) or nil
					if p ~= nil and W.block(p) == b then
						out[#out + 1] = { name = name, kind = kind, keys = list(keys), at = p, line = a }
					end
				end
				C.breathe(3)
			end
		end
	end
	-- (In the file's order, as they were.)
	local nth = {}
	for i, o in ipairs(out) do
		nth[o] = i
	end
	table.sort(out, function(x, y)
		if x.line ~= y.line then
			return x.line < y.line
		end
		return nth[x] < nth[y]
	end)
	if blocks_n >= 40 then
		blocks, blocks_n = {}, 0
	end
	blocks[b], blocks_n = out, blocks_n + 1
	return out
end

-- The doors of a landblock that take a key; and a door's own keys, by its name and where it stands. In a task.
function M.doors_in(b)
	local out = {}
	for _, o in ipairs(objects_in(b)) do
		if o.kind == "door" and #o.keys > 0 then
			out[#out + 1] = o
		end
	end
	return out
end
function M.door_keys(name, at)
	if at == nil or at.cell == nil then
		return {}
	end
	-- (By the door itself: most are only called "Door", and the names' list doesn't hold them all.)
	local lock = require("locks").of_place(at)
	if lock ~= nil and #lock.keys > 0 then
		local out = {}
		for _, k in ipairs(lock.keys) do
			out[#out + 1] = k.name
		end
		return out
	end
	for _, o in ipairs(M.doors_in(W.block(at))) do
		if low(o.name) == low(name) and math.abs(o.at.x - at.x) < 4 and math.abs(o.at.y - at.y) < 4 and math.abs((o.at.z or 0) - (at.z or 0)) < 4 then
			return o.keys
		end
	end
	return {}
end
local function forms(name)
	local out = { name }
	local function add(x)
		if x ~= nil and x ~= name then
			out[#out + 1] = x
		end
	end
	add(string.match(name, "^(.+)ies$") and string.match(name, "^(.+)ies$") .. "y")
	add(string.match(name, "^(.+[sxh])es$"))
	add(string.match(name, "^(.+)s$"))
	add(string.match(name, "^(.+)men$") and string.match(name, "^(.+)men$") .. "man")
	add(string.match(name, "^(.+)i$") and string.match(name, "^(.+)i$") .. "us")
	-- ("Heads of Olthoi")
	local a, b = string.match(name, "^(%S+)s( of .+)$")
	add(a and a .. b)
	return out
end
local GENERIC = {}
for w in string.gmatch("key book note letter page map gem crystal hunter collector death black temple portal chest token tome guard statue golem skeleton olthoi tusker", "%a+") do
	GENERIC[w] = true
end
-- All a name is: { name, person = { at, takes, hands }, item = { from, lies, chests, hands }, mobs, ways, object }, or nil.
local known, known_n = {}, 0
function M.what(name)
	local k = low(name)
	if #k < 3 then
		return nil
	elseif known[k] ~= nil then
		return known[k] or nil
	end
	local out = nil
	for _, f in ipairs(forms(name)) do
		C.breathe(2)
		local e = { name = f }
		local p = fact("people", f)
		-- (Someone who stands there: not a town or a portal of the place list.)
		local at = p ~= nil and WH.person(f) or WH.person_known(f)
		if p ~= nil or at ~= nil then
			e.name = p ~= nil and p[1] or f
			e.person = { at = at or spots(p[2])[1], takes = list(p and p[3]), hands = list(p and p[4]), tasks = {} }
			for _, x in ipairs(list(p and p[5])) do
				local c, names = string.match(x, "^(%d+)=(.+)$")
				if c ~= nil then
					table.insert(e.person.tasks, { n = tonumber(c), names = names })
				end
			end
		end
		local i, old = fact("items", f), W.item(f)
		if i ~= nil or old ~= nil then
			e.name = i ~= nil and i[1] or f
			e.item = { from = list(i and i[2]), lies = spots(i and i[3]), chests = {}, hands = list(i and i[5]) }
			if old ~= nil and #old.from > 0 then
				e.item.from = old.from
			end
			for _, x in ipairs(old ~= nil and i == nil and old.lies or {}) do
				if W.block(x) ~= 7 then
					table.insert(e.item.lies, x)
				end
			end
			for _, c in ipairs(list(i and i[4])) do
				local n, s = string.match(c, "^(.-)=(.+)$")
				if n ~= nil then
					table.insert(e.item.chests, { name = n, at = W.spot(s) })
				end
			end
		end
		-- (One plain word is an item only where someone takes it, or something drops it: "Olthoi", "Book", "Key".)
		if e.item ~= nil and not string.find(e.name, " ", 1, true) and (GENERIC[low(e.name)] or #e.item.from == 0 and not M.taken(e.name)) then
			e.item = nil
		end
		if e.person ~= nil and GENERIC[low(e.name)] then
			e.person = nil
		end
		local mobs = W.creature(f)
		e.mobs = #mobs > 0 and mobs or nil
		local ways = W.portal_named(f)
		e.ways = #ways > 0 and ways or nil
		local o = fact("objects", f)
		if o ~= nil then
			e.name = o[1]
			e.object = { kind = o[2], keys = list(o[3]), at = spots(o[4]) }
		end
		if e.person or e.item or e.mobs or e.ways or e.object then
			out = e
			break
		end
	end
	known[k], known_n = out or false, known_n + 1
	return out
end

-- The names in a sentence, in order: { from, to, what } for one that's known, { from, to, words } for one that isn't.
local JOIN = { of = true, the = true, al = true, bin = true, ibn = true, bint = true, du = true, von = true, ["to"] = true }
local KEEPS = { of = true, al = true, bin = true, ibn = true, bint = true, du = true, von = true }
local PLAIN = {}
for w in string.gmatch("the a an you your this that these those it its he she him her they them then once when after now next if in on at to from for with and or but as all any each both one two three four five six level levels note npc npcs xp room rooms north south east west northeast northwest southeast southwest", "%a+") do
	PLAIN[w] = true
end
-- Words a line to do something begins with.
local DOING = {}
for w in string.gmatch("jump pull follow turn open use run head go make craft combine apply stand wait buy equip unlock climb cross push read touch click light place escort protect survive enter take find get drop hit press walk continue proceed look search speak talk kill give return bring collect loot gather obtain retrieve hand deliver defeat solve start begin travel leave exit once now next then after when cast wield attack hunt slay destroy pick grab acquire recover repeat", "%a+") do
	DOING[w] = true
end
function M.names(text)
	local words, i = {}, 1
	while true do
		local a, b, w = string.find(text, "([%w'%-]+)", i)
		if a == nil then
			break
		end
		words[#words + 1] = { a = a, b = b, w = w, up = string.find(w, "^%u") ~= nil, stop = string.find(string.sub(text, b + 1, b + 1), "[%.,;:%(%)\"]") ~= nil }
		i = b + 1
	end
	local out, k = {}, 1
	while k <= #words do
		local used = nil
		local w1 = low(words[k].w)
		if words[k].up and not PLAIN[w1] then
			local last = k
			for j = k + 1, math.min(#words, k + 7) do
				if words[j - 1].stop then
					break
				elseif words[j].up and not (PLAIN[low(words[j].w)] and not JOIN[low(words[j].w)]) then
					last = j
				elseif not JOIN[words[j].w] then
					break
				end
			end
			local starts = k == 1 or string.find(string.sub(text, 1, words[k].a - 1), "[%.!%?]%s*$") ~= nil
			for j = last, k, -1 do
				if words[j].up then
					local what = M.what(string.sub(text, words[k].a, words[j].b))
					-- (One plain word a sentence begins with is no name: "Hunt", "Guard".)
					if what ~= nil and not (j == k and starts and DOING[w1]) then
						out[#out + 1] = { from = words[k].a, to = words[j].b, what = what }
						used = j
						break
					end
				end
			end
			if used == nil and not (starts and DOING[w1]) then
				-- (Not known: up to its first "the" or "to", which begins another.)
				local z = k
				for j = k + 1, last do
					if words[j].up then
						z = j
					elseif not KEEPS[words[j].w] then
						break
					end
				end
				out[#out + 1] = { from = words[k].a, to = words[z].b, words = string.sub(text, words[k].a, words[z].b) }
				used = z
			end
		end
		k = (used or k) + 1
	end
	return out
end

local function where_text(p)
	if p == nil then
		return nil
	elseif p.cell ~= nil then
		return string.format("0x%08X %.2f %.2f %.2f", p.cell, p.x or 0, p.y or 0, p.z or 0)
	elseif p.ns ~= nil then
		return string.format("%.2f%s %.2f%s", math.abs(p.ns), p.ns < 0 and "S" or "N", math.abs(p.ew), p.ew < 0 and "W" or "E")
	end
	return nil
end
-- Seconds from the coordinates last given to a place (a dungeon's, by the nearest portal into it).
local function off(now, p)
	if now.near == nil or p == nil then
		return nil
	end
	return require("travel").far(now.near, p)
end
-- Of several places, the one this part of the quest is about: in a dungeon it goes into (the last first), else nearest the
-- coordinates given last, else the best there is.
local function pick(places, now, part, item)
	for i = #now.blocks, 1, -1 do
		for _, p in ipairs(places or {}) do
			if W.block(p) == now.blocks[i] then
				return p
			end
		end
	end
	local best, bd = nil, 600
	for i, p in ipairs(places or {}) do
		C.breathe(0.5)
		if i > 60 then
			break
		end
		local d = off(now, p)
		if d ~= nil and d < bd then
			best, bd = p, d
		end
	end
	return best or part ~= nil and (W.best(part, item)) or (places or {})[1]
end

local function sentences(text)
	local out = {}
	for line in string.gmatch(text .. "\n", "([^\n]*)\n") do
		line = trim(line)
		line = trim(string.gsub(line, "^\226\128\162%s*", ""))
		line = trim(string.gsub(line, "^[%*%-|]+%s*", ""))
		local l = low(line)
		-- (What comes after the steps, or beside them.)
		if string.find(l, "^;?%s*notes?$") then
			break
		end
		local beside = string.find(l, "^route") or string.find(l, "^shortcut") or string.find(l, "^tip") or string.find(l, "^bonus") or string.find(l, "^lockpick bonus")
			or string.find(l, "^optional") or string.find(l, "^alternat") or string.find(l, "^if you ")
		if line ~= "" and not beside and not string.find(l, "tells you", 1, true) and not string.find(l, "gives you", 1, true) and not string.find(l, "^you've ")
			and not string.find(l, "^note") and not string.find(line, "^[#\"]") and not string.find(line, "\"$") and not string.find(l, "^you allow")
			and not string.find(l, "^you hand") and not string.find(line, "says?,? \"") then
			-- (". " ends one, but not in "22.2S" or after a single letter.)
			line = string.gsub(line, "(%w%w[%)\"']?)[%.!]%s+(%u)", "%1\1%2")
			for part in string.gmatch(line, "[^\1]+") do
				out[#out + 1] = trim(part)
			end
		end
	end
	return out
end

-- { what it is, its words }
local VERBS = {
	{ "talk", { "speak with", "speak to", "speaking to", "speaking with", "talk with", "talk to", "talking to", "report back to", "report to", "return to", "go back to", "head back to", "go see", "visit" } },
	{ "give", { "turn them in", "turn it in", "turn in", "hand over", "hand", "give", "giving", "handing", "deliver", "bring", "bringing", "present", "return the", "return it", "return them", "return all", "take it to", "take them to" } },
	{ "kill", { "kill", "killing", "defeat", "defeating", "slay", "destroy", "dispatch", "hunt", "attack" } },
	{ "get", { "pick up", "pick it up", "pick them up", "loot", "looting", "collect", "collecting", "obtain", "gather", "retrieve", "acquire", "grab", "recover", "find the", "find a", "get the", "get a", "to receive" } },
	{ "combine", { "combine", "combining" } },
	{ "use", { "pull", "use", "using", "open", "unlock", "click", "read", "push", "press", "touch", "activate", "flip" } },
	{ "enter", { "go into", "go inside", "go to", "go through", "head to", "head over to", "enter", "take the", "run to", "travel to", "find" } },
}
-- A line with one of these is something to do, not a direction. The rest ("take the south hall, down the ramp, stay left")
-- only say how to get to what comes next, and Big Brother finds its own way there.
local HARD = { "lever", "combine", "craft", "dye ", "apply", "puzzle", "riddle", "jump across", "jump over", "full jump", "platform", "pattern", "in order",
	"equip", "wield", "wear ", "buy ", "purchase", "emote", "say ", "type ", "stand on", "wait ", "pull", "press", "push", "unlock", "drop a", "drop the", "place the", "light the", "escort", "protect" }
local THINGS = { "lever", "chest", "switch", "button", "altar", "pedestal", "bookcase", "bookshelf", "statue", "crystal", "coffin", "sarcophagus", "door", "gate" }

-- The steps for one quest, as they're worked out -------------------------------------------------------

local function add(now, fmt, ...)
	local line = string.format(fmt, ...)
	if now.out[#now.out] ~= line then
		now.out[#now.out + 1] = line
	end
	now.did = now.did + 1
end
local obtain, meet
-- An item got: the step that gets it, or nil when nothing says where it's from.
function obtain(now, what, n, by, depth)
	local it, name = what.item, what.name
	local key = low(name)
	if now.got[key] then
		return true
	end
	now.got[key] = true
	local from = nil
	for _, f in ipairs(it.from) do
		if by ~= nil and low(f) == low(by) then
			from = f
		end
	end
	if from == nil then
		for _, f in ipairs(it.from) do
			if from == nil and now.said[low(f)] then
				from = f
			end
		end
	end
	-- (Handed out by someone this quest talks to.)
	local hand = nil
	for _, h in ipairs(it.hands) do
		if now.said[low(h)] or now.met[low(h)] then
			hand = hand or h
		end
	end
	if from == nil and hand ~= nil then
		if not now.met[low(hand)] then
			local p = M.what(hand)
			if p ~= nil and p.person ~= nil then
				meet(now, p)
				now.met[low(hand)], now.person = true, p
			end
		end
		now.did = now.did + 1
		return true
	end
	from = from or it.from[1]
	if #it.lies > 0 and (from == nil or not now.said[low(from)]) then
		add(now, "pickup %s @ %s", name, where_text(pick(it.lies, now)))
		return true
	elseif from ~= nil then
		local at = pick(W.places(from, name), now, from, name)
		if at ~= nil then
			add(now, "collect %s x%d from %s @ %s", name, math.max(1, math.min(n or 1, 60)), from, where_text(at))
			return true
		end
	end
	if #it.chests > 0 then
		local places = {}
		for _, c in ipairs(it.chests) do
			places[#places + 1] = c.at
		end
		local at = pick(places, now)
		for _, c in ipairs(it.chests) do
			if c.at == at then
				-- (Locked: its key first, when that's known.)
				for _, o in ipairs((depth or 0) < 2 and objects_in(W.block(at)) or {}) do
					local key2 = o.kind == "chest" and low(o.name) == low(c.name) and o.keys[1] and M.what(o.keys[1]) or nil
					if key2 ~= nil and key2.item ~= nil and obtain(now, key2, 1, nil, (depth or 0) + 1) then
						add(now, "useon %s > %s @ %s", key2.name, c.name, where_text(at))
						break
					end
				end
				add(now, "loot %s from %s @ %s", name, c.name, where_text(at))
				return true
			end
		end
	end
	if #it.hands > 0 then
		local p = M.what(it.hands[1])
		if p ~= nil and p.person ~= nil and p.person.at ~= nil then
			meet(now, p)
			return true
		end
	end
	now.got[key] = nil
	return false
end
-- Who takes an item, of those this quest is about.
local takers = nil
local function load_takers()
	if takers == nil then
		local t = {}
		for l in string.gmatch(whole("people"), "[^\n]+") do
			C.breathe(1)
			local name, _, takes = string.match(l, "^[^\t]*\t([^\t]*)\t([^\t]*)\t([^\t]*)")
			for x in string.gmatch(takes or "", "[^;]+") do
				x = low(x)
				t[x] = t[x] or {}
				table.insert(t[x], name)
			end
		end
		takers = t
	end
	return takers
end
function M.taken(item)
	return load_takers()[low(item)] ~= nil
end
local function taker(now, item)
	for _, n in ipairs(load_takers()[low(item)] or {}) do
		if now.said[low(n)] or now.met[low(n)] then
			local p = M.what(n)
			if p ~= nil and p.person ~= nil and p.person.at ~= nil then
				return p
			end
		end
	end
	return nil
end
-- What someone takes of what this quest has you get: handed over. Answers how many.
local function hand_in(now, p, text)
	local n, l = 0, text ~= nil and " " .. string.gsub(low(text), "[^%w']+", " ") .. " " or nil
	for _, t in ipairs(p.person.takes) do
		local k = low(t)
		local mine = now.got[k] and not now.given[k]
		if not mine and l ~= nil and not now.given[k] then
			-- Named here, whole or by its last word ("the Emerald, Shirt and Platter", "the head").
			local tail = string.match(k, "(%S+)$")
			if string.find(l, " " .. k .. " ", 1, true) or string.find(l, " " .. k .. "s ", 1, true)
				or string.find(low(text), k, 1, true) or #tail > 3 and string.find(l, " " .. tail .. " ", 1, true) and now.said[k] then
				local w = M.what(t)
				local own = false
				for _, h in ipairs(w ~= nil and w.item ~= nil and w.item.hands or {}) do
					own = own or low(h) == low(p.name)
				end
				-- (Not what they hand out themselves: that's no errand.)
				mine = w ~= nil and w.item ~= nil and not own and obtain(now, w, 1)
			end
		end
		if mine and n < 8 then
			add(now, "give %s > %s @ %s", t, p.name, where_text(p.person.at))
			now.given[k] = true
			n = n + 1
		end
	end
	return n
end
function meet(now, p, text)
	if p.person.at == nil then
		add(now, "talk %s", p.name)
		now.met[low(p.name)] = true
		return
	end
	if hand_in(now, p, text) == 0 then
		add(now, "talk %s @ %s", p.name, where_text(p.person.at))
	end
	now.met[low(p.name)], now.person = true, p
end

local function key_for(now, name)
	for i = #now.blocks, 1, -1 do
		for _, o in ipairs(objects_in(now.blocks[i])) do
			for _, k in ipairs(o.keys) do
				if low(k) == low(name) then
					return o
				end
			end
		end
	end
	return nil
end
local function read_one(text, now)
	local names = M.names(text)
	-- (Part of a name this quest has used whole: "Danira" for Danira the Dusty.)
	for _, n in ipairs(names) do
		if n.what == nil and #n.words > 3 then
			for _, w in ipairs(now.whats) do
				local a, b = string.find(low(w.name), low(n.words), 1, true)
				if a ~= nil and (a == 1 or string.sub(w.name, a - 1, a - 1) == " ") and (b == #w.name or string.find(string.sub(w.name, b + 1, b + 1), "[ ,]")) then
					n.what = w
					break
				end
			end
		end
	end
	local l = low(text)
	local places = RQ.coords_in(text)
	if #places > 0 then
		now.near = places[1]
	end
	now.did = 0
	local acts, taken = {}, {}
	for _, v in ipairs(VERBS) do
		for _, w in ipairs(v[2]) do
			local i = 1
			while true do
				local a, b = string.find(l, "%f[%w]" .. w .. "%f[%W]", i)
				if a == nil then
					break
				end
				if not taken[a] then
					taken[a] = true
					acts[#acts + 1] = { a = a, b = b, kind = v[1], w = w }
				end
				i = b + 1
			end
		end
	end
	table.sort(acts, function(x, y) return x.a < y.a end)
	for k, act in ipairs(acts) do
		C.breathe(1)
		local stop = acts[k + 1] ~= nil and acts[k + 1].a or #text + 1
		local here = string.sub(text, act.b + 1, stop - 1)
		local function first(what, wide)
			for _, n in ipairs(names) do
				if n.from > act.b and (wide or n.from < stop) and n.what ~= nil and n.what[what] ~= nil then
					return n.what, n
				end
			end
			return nil
		end
		local function unknown()
			for _, n in ipairs(names) do
				if n.from > act.b and n.from < stop and n.what == nil and string.find(n.words, " ", 1, true) then
					return n.words
				end
			end
			return nil
		end
		local n = tonumber(string.match(here, "^%D-(%d+)%s+%a"))
		if act.kind == "talk" then
			local p = first("person")
			local some = unknown()
			if p ~= nil then
				meet(now, p, text)
			elseif some ~= nil and string.find(act.w, "speak", 1, true) or some ~= nil and string.find(act.w, "talk", 1, true) then
				if not string.find(some, "Stronghold", 1, true) and not string.find(some, "Gem$") then
					add(now, "talk %s", some)
				end
			elseif some == nil and now.person ~= nil and first("ways") == nil and first("object") == nil and (string.find(here, "^ hi[ms]") or string.find(here, "^ her")
				or string.find(here, "^ them") or string.find(l, "reward", 1, true) or string.find(here, "NPC", 1, true)) then
				meet(now, now.person, text)
			end
		elseif act.kind == "give" then
			local p, named = first("person", true), nil
			named = p
			-- What's named, to whoever takes it.
			for _, x in ipairs(names) do
				local it = x.what ~= nil and x.what.item ~= nil and x.from > act.b and x.what or nil
				local to = it ~= nil and not now.given[low(it.name)] and taker(now, it.name) or nil
				for _, t in ipairs(p ~= nil and to ~= nil and p.person.takes or {}) do
					if low(t) == low(it.name) then
						to = nil
					end
				end
				if to ~= nil and (p == nil or p.name ~= to.name) and (now.got[low(it.name)] or obtain(now, it, 1)) then
					add(now, "give %s > %s @ %s", it.name, to.name, where_text(to.person.at))
					now.given[low(it.name)], now.met[low(to.name)], now.person = true, true, to
				end
			end
			if p == nil and now.did == 0 and now.person ~= nil and first("ways") == nil and (string.find(l, " hi[ms]%f[%W]") or string.find(l, " her%f[%W]")
				or string.find(l, " them%f[%W]") or string.find(l, "reward", 1, true) or string.find(here, "NPC", 1, true)) then
				p = now.person
			end
			if p ~= nil and p.person.at ~= nil then
				if hand_in(now, p, text) == 0 then
					-- (Not in the data's list of what they take: what's named, if it can be got.)
					local it = first("item")
					if it ~= nil and named ~= nil and it ~= named and not now.given[low(it.name)] and #p.person.takes == 0 and (now.got[low(it.name)] or obtain(now, it, n)) then
						add(now, "give %s > %s @ %s", it.name, p.name, where_text(p.person.at))
						now.given[low(it.name)] = true
					elseif it == nil and named ~= nil and unknown() ~= nil and act.w ~= "bring" and #p.person.takes == 0 then
						add(now, "give %s > %s @ %s", unknown(), p.name, where_text(p.person.at))
					end
				end
				if now.did > 0 then
					now.person = p
				end
			end
		elseif act.kind == "kill" then
			local m, mn = first("mobs")
			local some = unknown()
			-- ("Kill ... in the Viridian Rise": where, not what.)
			local function where_of(n)
				local gap = n ~= nil and low(string.sub(text, act.b + 1, n - 1)) or ""
				return string.find(gap, " at ", 1, true) or string.find(gap, " in ", 1, true) or string.find(gap, " near ", 1, true) or string.find(gap, " from ", 1, true)
					or string.find(gap, " inside ", 1, true) or string.find(gap, " within ", 1, true) or string.find(gap, " on ", 1, true) or string.find(gap, " to ", 1, true) or string.find(gap, " for ", 1, true) or string.find(gap, " of ", 1, true)
			end
			if some ~= nil and where_of(string.find(text, some, act.b, true)) then
				some = nil
			end
			-- A kill task of someone met: every kind the game counts for it.
			local job = nil
			local g = now.giver or now.person
			for _, who in ipairs({ now.person or false, g or false }) do
				for _, t in ipairs(who and who.person.tasks or {}) do
					local names2 = low(t.names)
					local w = m ~= nil and low(m.name) or some ~= nil and low(forms(some)[2] or some) or nil
					if job == nil and not now.used[t] and (w ~= nil and string.find("/" .. names2 .. "/", "/" .. w .. "/", 1, true)
						or #who.person.tasks == 1 and (n == nil or n == t.n) and (n ~= nil or now.kill_quest)) then
						job = t
					end
				end
			end
			if job ~= nil then
				now.used[job] = true
				local best, bs = nil, nil
				for x in string.gmatch(job.names, "[^/]+") do
					local at = pick(W.creature(x), now, x)
					local s = at ~= nil and (off(now, at) or 900) - math.min(#W.creature(x), 20) * 10 or nil
					if s ~= nil and (bs == nil or s < bs) then
						best, bs = at, s
					end
				end
				if best ~= nil then
					add(now, "task %s @ %s", string.gsub(job.names, "/", ", "), where_text(best))
				end
			elseif m ~= nil and not where_of(mn.from) then
				local at = pick(m.mobs, now, m.name)
				if at ~= nil then
					if (now.kill_quest or n ~= nil and n >= 5 and n <= 500) and now.person ~= nil then
						add(now, "task %s @ %s", m.name, where_text(at))
					else
						add(now, "kill %s%s @ %s", m.name, n ~= nil and n > 1 and n < 5 and " x" .. n or "", where_text(at))
					end
					now.mob = m.name
				end
			elseif some ~= nil and #some > 4 and act.w ~= "hunt" and act.w ~= "attack" then
				-- (None placed in the data: hunted where the write-up says, or in the dungeon it goes into.)
				some = string.gsub(some, "'s$", "")
				some = forms(some)[2] or some
				local at = now.way == nil and where_text(now.near) or nil
				add(now, at ~= nil and "kill %s @ %s" or "kill %s", some, at)
				now.mob = some
			end
		elseif act.kind == "get" then
			local it, some = first("item"), unknown()
			-- ("... to get a Vestibule Lock", after what makes it: no errand of its own.)
			local made_by = string.sub(l, act.a - 3, act.a - 1) == "to " and now.did > 0 or act.w == "to receive"
			for _, x in ipairs(names) do
				if x.from > act.b and x.from < stop and (made_by or x.what ~= nil and x.what.item ~= nil and x.what ~= it) then
					if made_by then
						now.got[low(x.what ~= nil and x.what.name or x.words)] = true
					elseif it ~= nil then
						obtain(now, x.what, 1, now.mob)
					end
				end
			end
			if made_by then
				it, some = nil, nil
			end
			if it ~= nil then
				local by = first("mobs")
				if not obtain(now, it, n, by and by.name or now.mob) and now.mob ~= nil then
					add(now, "loot %s from %s", it.name, now.mob)
					now.got[low(it.name)] = true
				end
			elseif some ~= nil and now.mob ~= nil and act.w ~= "find the" then
				add(now, "loot %s from %s", some, now.mob)
				now.got[low(some)] = true
			end
		elseif act.kind == "combine" then
			local mine = {}
			for _, x in ipairs(names) do
				if x.from > act.b then
					mine[#mine + 1] = x.what ~= nil and x.what.name or x.words
				end
			end
			if #mine >= 2 then
				add(now, "combine %s > %s", mine[1], mine[2])
				if mine[3] ~= nil then
					now.got[low(mine[3])] = true
				end
			end
		elseif act.kind == "use" then
			local it, o, way = first("item"), first("object"), first("ways")
			local block = now.blocks[#now.blocks]
			local second = nil
			for _, x in ipairs(names) do
				if it ~= nil and x.from > act.b and x.what ~= nil and x.what ~= it and x.what.item ~= nil and string.find(low(here), " on ", 1, true) then
					second = second or x.what
				end
			end
			-- (A key: on what it opens, the one in the dungeon this part is in first.)
			local lock = it ~= nil and second == nil and (o == nil or o.name == it.name) and key_for(now, it.name) or nil
			if lock ~= nil then
				if obtain(now, it, 1) then
					add(now, "useon %s > %s @ %s", it.name, lock.name, where_text(lock.at))
				end
			elseif second ~= nil and o == nil then
				if obtain(now, it, 1) and obtain(now, second, 1) then
					add(now, "combine %s > %s", it.name, second.name)
				end
			elseif it ~= nil and o ~= nil and it ~= o then
				local at = pick(o.object.at, now)
				if obtain(now, it, 1) and at ~= nil then
					add(now, "useon %s > %s @ %s", it.name, o.name, where_text(at))
				end
			elseif o ~= nil then
				local at = pick(o.object.at, now)
				if at ~= nil then
					for _, ky in ipairs(o.object.keys) do
						local w = M.what(ky)
						if w ~= nil and w.item ~= nil and obtain(now, w, 1) then
							add(now, "useon %s > %s @ %s", w.name, o.name, where_text(at))
							break
						end
					end
					add(now, "use %s @ %s", o.name, where_text(at))
				end
			elseif way == nil and block ~= nil then
				-- "pull the lever": the levers of the dungeon it's in, when they're few.
				for _, t in ipairs(THINGS) do
					if string.find(low(here), "%f[%w]" .. t) and now.did == 0 then
						local mine = {}
						for _, x in ipairs(objects_in(block)) do
							if string.find(low(x.name), t, 1, true) and not (now.used[x]) then
								mine[#mine + 1] = x
							end
						end
						if #mine > 0 and #mine <= 4 then
							for _, x in ipairs(mine) do
								now.used[x] = true
								if x.keys[1] ~= nil and (M.what(x.keys[1]) or {}).item ~= nil and obtain(now, M.what(x.keys[1]), 1) then
									add(now, "useon %s > %s @ %s", x.keys[1], x.name, where_text(x.at))
								elseif x.kind ~= "door" then
									add(now, "%suse %s @ %s", #mine > 1 and "try " or "", x.name, where_text(x.at))
								end
							end
						end
					end
				end
				if now.did == 0 and it ~= nil and act.w ~= "open" and act.w ~= "unlock" and obtain(now, it, 1) then
					add(now, "useitem %s", it.name)
				end
			elseif it ~= nil and way == nil and act.w ~= "open" and act.w ~= "unlock" and act.w ~= "read" and obtain(now, it, 1) then
				add(now, "useitem %s", it.name)
			end
		end
		-- (Into a dungeon: by its portal's name, or the one at the coordinates given.)
		if act.kind == "enter" or act.kind == "use" then
			local way = first("ways")
			local best, bd = nil, math.huge
			for _, x in ipairs(way and way.ways or {}) do
				local d = off(now, x.from) or 500
				if d < bd then
					best, bd = x, d
				end
			end
			-- (One plain word for a name ("Portal", "Temple"): only one near the place given.)
			if best ~= nil and not string.find(best.name, " ", 1, true) and bd > 60 then
				best = nil
			end
			if best == nil and #places > 0 and act.kind == "enter" and now.did == 0 then
				best = W.portal_at(places[#places])
			end
			-- ("Take the first letter to Renald the Eldest")
			local to = act.w == "take the" and best == nil and now.did == 0 and first("person") or nil
			if to ~= nil and to.person.at ~= nil then
				if hand_in(now, to, text) == 0 then
					meet(now, to, text)
				end
			end
			if best ~= nil and now.way ~= best.name then
				add(now, "portal %s @ %s", best.name, where_text(best.from))
				now.way = best.name
				now.blocks[#now.blocks + 1] = best.b
			end
		end
	end
	return now.did
end

-- Steps that show by themselves whether what came before was done: gone at first, before you're asked for anything.
local PROVES = { kill = true, collect = true, pickup = true, loot = true, give = true, use = true, useon = true, task = true, combine = true, portal = true }

function M.status(q)
	local sc = made[q.id]
	if sc then
		return string.format("%s. At step %d.%s", (string.gsub(M.words(sc), "^%l", string.upper)), QS.step_of(sc.name), M.waiting ~= nil and " Your turn: " .. string.sub(M.waiting, 1, 300) or "")
	elseif #(q.steps or {}) < 1 then
		return "No quest script and no write-up for this one."
	end
	return "No steps worked out for this one yet: Do It makes them from the write-up, does what it can, and tells you what's yours."
end
-- The steps already worked out for a quest of that title, or nil. (Not in a task.)
function M.known_script(title)
	for _, sc in pairs(made) do
		if sc.name == title then
			return sc
		end
	end
	return nil
end
-- The script for a quest of the Quests tab's list. In a task. Or nil and why.
-- (What was looked up for it is let go of once it adds up, and the last M.KEEP quests' steps are kept: kept for good, a few
-- hundred quests' worth filled the 64 MB Pyreal gives a plugin.)
M.KEEP, M.KNOWN_MOST = 25, 250
local making, order = 0, {}
local make_one
function M.make(q)
	if made[q.id] ~= nil then
		return made[q.id]
	end
	making = making + 1
	local ok, sc, why = pcall(make_one, q)
	making = making - 1
	if not ok then
		error(sc, 0)
	end
	if sc ~= nil then
		order[#order + 1] = q.id
		if #order > M.KEEP then
			made[table.remove(order, 1)] = nil
		end
	end
	if known_n > M.KNOWN_MOST then
		M.slim()
	end
	return sc, why
end
make_one = function(q)
	local now = { out = {}, got = {}, given = {}, said = {}, met = {}, whats = {}, used = {}, blocks = {}, did = 0 }
	local lines = {}
	local parts, body = RQ.walkthrough(q), false
	for _, s in ipairs(parts) do
		-- (Cut into sentences once, a part at a time, in an entry of its own when it's long.)
		C.breathe(#s.text > 1500 and math.huge or 8)
		s.cut = sentences(s.text)
		C.breathe(#s.text > 1500 and math.huge or 8)
		body = body or not string.find(low(s.title), "overview", 1, true) and not string.find(low(s.title), "dialog", 1, true) and #s.cut > 2
	end
	for _, s in ipairs(parts) do
		local t = low(s.title)
		local skip = body and string.find(t, "overview", 1, true) ~= nil
		for _, w in ipairs(SKIP) do
			skip = skip or string.find(t, w, 1, true) ~= nil
		end
		if string.find(t, "walkthrough", 1, true) or string.find(t, "part", 1, true) then
			skip = false
		end
		for _, text in ipairs(skip and {} or s.cut) do
			C.breathe(3)
			lines[#lines + 1] = text
			-- (All it names, before any of it is worked out.)
			for _, n in ipairs(M.names(text)) do
				if n.what ~= nil then
					if not now.said[low(n.what.name)] then
						now.whats[#now.whats + 1] = n.what
					end
					now.said[low(n.what.name)] = true
				end
			end
		end
	end
	local who = trim(string.match(q.who or "", "^([^,%(]+)") or "")
	now.kill_quest = string.find(low(q.title), "kill", 1, true) ~= nil or string.find(low(q.title), "hunt", 1, true) ~= nil
	if who ~= "" then
		-- ("Brighteyes, the Tailor": the whole name first.)
		local p = M.what(trim(string.match(q.who, "^([^%(]+)")))
		if p == nil or p.person == nil then
			p = M.what(who)
		end
		p = { name = p ~= nil and p.person ~= nil and p.name or who, person = p ~= nil and p.person or { takes = {}, hands = {}, tasks = {} } }
		if known[low(who)] == nil or known[low(who)] == false or known[low(who)].person == nil then
			known[low(who)] = p
		end
		now.giver, now.said[low(p.name)] = p, true
		table.insert(now.whats, 1, p)
		p.person.at = q.place or p.person.at
		if p.person.at ~= nil then
			meet(now, p)
		end
	end
	for _, text in ipairs(lines) do
		C.breathe(3)
		if read_one(text, now) == 0 then
			local first = low(string.match(text, "^%W*([%a']+)") or "")
			if DOING[first] and #text > 12 then
				local l, hard = low(text), false
				for _, w in ipairs(HARD) do
					hard = hard or string.find(l, w, 1, true) ~= nil
				end
				now.out[#now.out + 1] = { op = "you", a = text, hard = hard }
			end
		end
	end
	-- What the quest is named for, or the giver takes, and its lines never quite said.
	if now.giver ~= nil and now.giver.person.at ~= nil then
		local gave = false
		for _, x in ipairs(now.out) do
			gave = gave or type(x) == "string" and string.find(x, "> " .. now.giver.name, 1, true) ~= nil
		end
		if not gave then
			hand_in(now, now.giver, q.title)
			for _, t in ipairs(now.giver.person.takes) do
				local w = now.said[low(t)] and not now.given[low(t)] and not now.got[low(t)] and #now.giver.person.takes <= 3 and M.what(t) or nil
				if w ~= nil and w.item ~= nil and (#w.item.from > 0 or #w.item.lies > 0 or #w.item.chests > 0) and obtain(now, w, 1) then
					add(now, "give %s > %s @ %s", t, now.giver.name, where_text(now.giver.person.at))
					now.given[low(t)] = true
				end
			end
		end
	end
	-- Got and never handed in: to whoever takes it, at the end.
	local most = 0
	for _, w in ipairs(now.whats) do
		local k = low(w.name)
		if w.item ~= nil and now.got[k] and not now.given[k] and most < 4 then
			local to = taker(now, k)
			local own = false
			for _, h in ipairs(w.item.hands) do
				own = own or to ~= nil and low(h) == low(to.name)
			end
			if to ~= nil and not own then
				add(now, "give %s > %s @ %s", w.name, to.name, where_text(to.person.at))
				now.given[k], most = true, most + 1
			end
		end
	end
	-- (Portals and the like after the last of them is seen: on to some other quest.)
	local last = nil
	for i, x in ipairs(now.out) do
		if type(x) == "string" and (string.find(x, "^give ") or string.find(x, "^talk ") and i > 1) then
			last = i
		end
	end
	for i = #now.out, (last or #now.out) + 1, -1 do
		if type(now.out[i]) == "string" and (string.find(now.out[i], "^portal ") or string.find(now.out[i], "^useitem ")) then
			table.remove(now.out, i)
		else
			break
		end
	end
	local steps, mine, hint = {}, 0, nil
	local function yours(text)
		text = string.gsub(string.sub(text, 1, 400), "%.$", "")
		steps[#steps + 1] = { op = "you", a = text, line = "you: " .. (#text > 90 and string.sub(text, 1, 88) .. "..." or text), full = "you " .. text }
		mine = mine + 1
	end
	local hard = false
	for i, x in ipairs(now.out) do
		C.breathe(4)
		if type(x) == "table" then
			hint = hint ~= nil and #hint < 300 and hint .. ". " .. x.a or hint or x.a
			hard = hard or x.hard
		else
			local st = QS.parse_step(x)
			local nx = now.out[i + 1]
			-- (A kill whose corpse the next step goes for: that step's own kill.)
			local same = st ~= nil and st.op == "kill" and (st.n or 1) == 1 and type(nx) == "string" and string.find(nx, "^collect ") and string.find(nx, " from " .. st.a .. " @", 1, true) ~= nil
			if st ~= nil and QS.DO[st.op] ~= nil and not same then
				if hint ~= nil and hard and not (PROVES[st.op] and (st.at ~= nil or st.op == "combine")) then
					yours(hint)
				elseif hint ~= nil then
					st.hint = hint
				end
				hint, hard = nil, false
				steps[#steps + 1] = st
			end
		end
	end
	if hint ~= nil and hard then
		yours(hint)
	end
	local talks = 0
	for _, st in ipairs(steps) do
		talks = talks + (st.op == "talk" and 1 or 0)
	end
	local proves = false
	for _, st in ipairs(steps) do
		proves = proves or PROVES[st.op] == true and st.op ~= "portal"
	end
	if #steps - mine < 1 or #steps < 2 and not proves then
		return nil, "its write-up doesn't say enough for steps"
	end
	made[q.id] = { name = q.title, steps = steps, worked = true, yours_to_do = mine, only_talk = talks + mine == #steps }
	return made[q.id]
end
-- The quest by its title: a script written for it, else one worked out. In a task.
function M.script(title, way)
	local sc = QS.find(title, way)
	if sc ~= nil then
		return sc
	end
	RQ.load()
	for _, q in ipairs(RQ.list or {}) do
		if q.title == title then
			return M.make(q)
		end
	end
	return nil, "it isn't in the quest list"
end
function M.words(sc)
	local n = sc.yours_to_do or 0
	return string.format("worked out from its write-up: %d steps%s", #sc.steps, n > 0 and string.format(", %d of them yours (Big Brother says when)", n) or ", all for Big Brother")
end
function M.forget()
	made, order = {}, {}
	M.slim()
end
-- What can be read again when it's asked for, let go of (memory.lua, when Big Brother holds a lot).
function M.slim()
	texts = {}
	-- (Not in the middle of working one out: it goes by who's who.)
	if making == 0 then
		known, known_n, blocks, blocks_n, takers = {}, 0, {}, 0, nil
	end
end

return M
