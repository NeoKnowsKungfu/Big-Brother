-- Society: the Celestial Hand, the Eldrytch Web or the Radiant Blood, from Initiate up to Master. On Conquest
-- enlightenment asks for Master only from the 10th, and takes your society away; this works you back up.
--
-- From the game's own data: your rank is a number on the character (Celestial Hand 287, Eldrytch Web 288, Radiant
-- Blood 289). Handing Commendation Ribbons to the Commendations Officer raises it, as far as the rank allows in
-- 20 hours; near the top of a rank the Officer sends you to a test, and the Promotions Officer gives the new rank
-- once it's done. Every quest at the strongholds is the same in all three; only who gives it differs.
--
-- RANKS holds retail's numbers. Conquest may differ: each hand-in is logged (ribbons given, rank before and
-- after) so they can be checked against what the game does, and changed here.

local C = require("core")
local SO = { status = "Off", on = false, changed = true }

SO.SOCIETIES = {
	{ tag = "CH", name = "Celestial Hand", prop = 287 },
	{ tag = "EW", name = "Eldrytch Web", prop = 288 },
	{ tag = "RB", name = "Radiant Blood", prop = 289 },
}
SO.NAMES = { "Celestial Hand", "Eldrytch Web", "Radiant Blood" }

-- Each rank: where its number starts, where its test comes due, the test, and the ribbons it may hand in per 20h.
SO.RANKS = {
	{ title = "Initiate", from = 1, test_at = 98, test = "Adept Test", cap = 50 },
	{ title = "Adept", from = 101, test_at = 298, test = "Knight Test", cap = 100 },
	{ title = "Knight", from = 301, test_at = 598, test = "Lord Test", cap = 150 },
	{ title = "Lord", from = 601, test_at = 998, test = "Master Test", cap = 200 },
	{ title = "Master", from = 1001 },
}
SO.WINDOW = 20 * 3600

-- The ribbon quests, by the rank that may first do them (a rank may do its own and every one below).
SO.QUESTS = {
	{ "Collect Gear Knight Parts", "Dark Isle Delivery", "Defeating Vaeshok", "Disrupting the Mana Siphon", "Gear Knight Phalanx Kill Task",
		"Shambling Archivist Destroyer", "Undead Jaw Collection", "Wight Blade Sorcerer Kill Task" },
	{ "Black Coral Collection", "Dark Isle Scouting", "Falatacot Report Collector", "Graveyard Delivery", "Tracing The Stone" },
	{ "Blessed Moarsman Kill Task", "Commendation Ribbon Recovery", "Defeating Bandit Mana Hunter Boss", "Glowing Jungle Lily Collector",
		"Glowing Moar Gland Collector", "Killer Phyntos Wasp Kill Task", "Mana-Infused Jungle Flower Collector", "Phyntos Honey Collector",
		"Phyntos Larva Kill Task", "Phyntos Queen Quest", "Phyntos Splinter Collector" },
	{ "Artifact Collection", "Coral Tower Destroyer", "High Priest of T'thuun Kill Task", "Magshuth Moarsmen Kill Task", "Moarsman Spawning Pools",
		"Moguth Moarsman Kill Task", "Palm Fort", "Shoguth Moarsman Kill Task", "Supply Saboteur" },
}

local function int(p)
	local ok, n = pcall(game.player_int, p)
	return ok and tonumber(n) or nil
end

-- The society you're in and your rank's number, or nil.
function SO.mine()
	local best, rank = nil, 0
	for _, s in ipairs(SO.SOCIETIES) do
		local n = int(s.prop) or 0
		if n > rank then
			best, rank = s, n
		end
	end
	if best ~= nil and C.S.so_society ~= best.name then
		C.S.so_society = best.name
		C.save()
	end
	return best, rank
end
-- The society by name.
function SO.called(name)
	for _, s in ipairs(SO.SOCIETIES) do
		if s.name == name then
			return s
		end
	end
	return nil
end

-- The rank a number is, its place in RANKS, and whether its test is due.
function SO.rank_of(n)
	n = tonumber(n) or 0
	if n <= 0 then
		return nil, 0, false
	end
	local at = 1
	for i, r in ipairs(SO.RANKS) do
		if n >= r.from then
			at = i
		end
	end
	local r = SO.RANKS[at]
	return r, at, r.test_at ~= nil and n >= r.test_at
end

-- What's left to the next test, or 0.
function SO.to_test(n)
	local r = SO.rank_of(n)
	if r == nil or r.test_at == nil then
		return 0
	end
	return math.max(0, r.test_at - n)
end

-- Ribbons in the pack, and the stack.
function SO.ribbons(s)
	s = s or SO.mine()
	if s == nil then
		return 0, nil
	end
	local name = s.name .. " Commendation Ribbon"
	local n, first = 0, nil
	for _, it in ipairs(game.inventory.items()) do
		if it.name == name then
			n = n + (tonumber(it.stack) or 1)
			first = first or it
		end
	end
	return n, first
end

-- Hand-ins in this 20-hour window: { start, given, rises }; a new window once the old one is over.
function SO.window()
	local w = C.S.so_window
	if w == nil or os.time() - (w.start or 0) >= SO.WINDOW then
		return { start = nil, given = 0, rises = 0, full = false }
	end
	return w
end
function SO.window_left()
	local w = SO.window()
	return w.start and (w.start + SO.WINDOW - os.time()) or 0
end

-- Where a stronghold NPC stands, from places.txt: "Commendations Officer" in your society's stronghold.
local function place_of(name, s)
	return require("places").place(name, "in " .. s.name .. " Stronghold")
end
SO.place_of = place_of

-- Who gives a society quest in your society: "Erline the Fleet (CH) Aisley Swiftfoot (EW) ..." read for EW.
function SO.giver(q, s)
	local who = q and q.who or ""
	local name = string.match(who, "([^()]-)%s*%(" .. s.tag .. "%)")
	if name ~= nil then
		name = string.match(name, "^%s*(.-)%s*$")
		return name ~= "" and name or nil
	end
	return nil
end

-- Whether a quest is one of the society's ribbon quests (any rank's), by title.
local all_titles = nil
function SO.is_society(title)
	if all_titles == nil then
		all_titles = {}
		for _, tier in ipairs(SO.QUESTS) do
			for _, t in ipairs(tier) do
				all_titles[t] = true
			end
		end
	end
	return all_titles[title] == true
end
-- What kind of quest a title is, in a word.
function SO.kind_of(title)
	local t = string.lower(title)
	if string.find(t, "kill task", 1, true) then
		return "Kill"
	elseif string.find(t, "collect", 1, true) or string.find(t, "recovery", 1, true) then
		return "Collect"
	elseif string.find(t, "deliver", 1, true) then
		return "Deliver"
	elseif string.find(t, "defeating", 1, true) or string.find(t, "destroyer", 1, true) or string.find(t, "queen", 1, true) then
		return "Boss"
	elseif string.find(t, "scouting", 1, true) or string.find(t, "report", 1, true) or string.find(t, "tracing", 1, true) then
		return "Errand"
	end
	return "Quest"
end

-- The ribbon quests your rank may do, as the quest index has them: { q, tier } each.
function SO.quests(n)
	local RQ = require("retail")
	local _, at = SO.rank_of(n)
	local out = {}
	if not RQ.ready then
		return out
	end
	local by = {}
	for _, q in ipairs(RQ.list) do
		by[q.title] = q
	end
	for tier = 1, math.min(math.max(at, 1), #SO.QUESTS) do
		for _, name in ipairs(SO.QUESTS[tier]) do
			if by[name] ~= nil then
				out[#out + 1] = { q = by[name], tier = tier }
			end
		end
	end
	return out
end

local function say(fmt, ...)
	SO.status = string.format(fmt, ...)
	C.info("Society: %s", SO.status)
	SO.changed = true
end
local function tell(fmt, ...)
	SO.status = string.format(fmt, ...)
	C.say("Society: %s", SO.status)
	SO.changed = true
end

-- Your society's quests added to Dailies, each with who gives it in your stronghold and where they stand.
function SO.add_dailies()
	local s, n = SO.mine()
	if s == nil then
		tell("you aren't in a society yet: join one first.")
		return 0
	end
	local Q = require("quests")
	local added = 0
	for _, it in ipairs(SO.quests(n)) do
		C.breathe(math.huge)
		local q = it.q
		local who = SO.giver(q, s)
		C.breathe(3)
		local key = "own:" .. q.title
		if Q.find(key) == nil then
			Q.add(q.title)
			added = added + 1
		end
		if who ~= nil then
			local at = place_of(who, s)
			Q.set_info(key, { who = who .. ", " .. s.name .. " Stronghold", npc = at })
		end
	end
	tell("%d society quests added to Dailies (%s, %s). Save a kill spot on the kill tasks and Society Mode runs them with Lazy Mode.",
		added, s.name, (SO.rank_of(n)).title)
	return added
end

-- Walks to an NPC of your stronghold. Inside C.run. Answers them, or nil and why.
local function to_officer(name, s)
	local V, R = require("travel"), require("restock")
	local function near()
		local ok, o = pcall(function() return game.world:first({ name = name, sort = "distance" }) end)
		return ok and o or nil
	end
	local o = near()
	if o == nil or (o:distance() or 999) > 60 then
		local at = place_of(name, s)
		if at == nil then
			return nil, "where the " .. name .. " stands isn't known"
		end
		say("travelling to the %s in the %s Stronghold.", name, s.name)
		local ok, why = V.to(at)
		if C.cancelled then
			return nil, "cancelled"
		end
		C.wait_for(function() return near() ~= nil end, 8)
		o = near()
		if o == nil then
			return nil, string.format("couldn't reach the %s (%s)", name, tostring(why or "travel ended short"))
		end
	end
	R.walk_to(function() return o.id end, function() return (o:distance() or 99) <= 3 end, false, "Society")
	return o
end

local heard, listening = {}, false
C.on("chat.line", function(e)
	if listening then
		heard[#heard + 1] = tostring(e.text or "")
	end
end)
local function said(words)
	for i = #heard, 1, -1 do
		local low = string.lower(heard[i])
		for _, w in ipairs(words) do
			if string.find(low, w, 1, true) then
				return heard[i]
			end
		end
	end
	return nil
end
local FULL = { "maximum number of commendation ribbons", "may not turn in commendations again", "qualify to take the tests",
	"presently qualified to take the tests" }

-- Hands in your ribbons. Inside C.run. Answers how many went.
function SO.hand_in_now()
	local s, before = SO.mine()
	if s == nil then
		tell("you aren't in a society.")
		return 0
	end
	local have, stack = SO.ribbons(s)
	if have == 0 then
		say("no %s Commendation Ribbons in your pack.", s.name)
		return 0
	end
	local o, why = to_officer("Commendations Officer", s)
	if o == nil then
		tell("%s.", tostring(why))
		return 0
	end
	local w = SO.window()
	local start_rank, gave = before, 0
	heard, listening = {}, true
	for _ = 1, 40 do
		have, stack = SO.ribbons(s)
		if have == 0 or stack == nil or C.cancelled then
			break
		end
		pawait(items.give(stack.id, o.id))
		task.sleep(2500)
		local went = have - SO.ribbons(s)
		gave = gave + math.max(0, went)
		if went <= 0 or said(FULL) ~= nil then
			break
		end
	end
	listening = false
	local _, after = SO.mine()
	local stop = said(FULL)
	-- The record that checks RANKS against the game.
	C.S.so_log = C.S.so_log or {}
	table.insert(C.S.so_log, { at = os.time(), gave = gave, from = start_rank, to = after, said = stop and string.sub(stop, 1, 160) or nil })
	while #C.S.so_log > 40 do
		table.remove(C.S.so_log, 1)
	end
	w.start = w.start or os.time()
	w.given = (w.given or 0) + gave
	w.rises = (w.rises or 0) + math.max(0, after - start_rank)
	w.full = stop ~= nil and string.find(string.lower(stop), "maximum", 1, true) ~= nil
	C.S.so_window = w
	C.save()
	tell("handed in %d ribbons: rank %d to %d (+%d).%s", gave, start_rank, after, after - start_rank,
		stop and (" The Officer: " .. string.sub(stop, 1, 160)) or "")
	return gave
end

-- To the Promotions Officer for the new rank. Inside C.run. Answers whether the rank rose.
function SO.promote_now()
	local s, before = SO.mine()
	if s == nil then
		tell("you aren't in a society.")
		return false
	end
	local o, why = to_officer("Promotions Officer", s)
	if o == nil then
		tell("%s.", tostring(why))
		return false
	end
	heard, listening = {}, true
	pawait(act.use(o.id))
	C.wait_for(function() return (select(2, SO.mine())) > before end, 8)
	listening = false
	local _, after = SO.mine()
	C.S.so_promoted_try = os.time()
	if after > before then
		local r = SO.rank_of(after)
		tell("promoted: you are now %s of the %s (rank %d).", r.title, s.name, after)
		pcall(function() ui.toast("Society: you are now " .. r.title .. " of the " .. s.name, 8) end)
		return true
	end
	local r, _, due = SO.rank_of(after)
	tell("no promotion yet.%s", due and (" Do the " .. tostring(r.test) .. " first.") or "")
	return false
end

-- A trip of its own, then back where you were.
local function trip(what, fn)
	local p = game.player.position
	local origin = p and { cell = p.cell, x = p.x, y = p.y, z = p.z } or nil
	local ran, busy = C.run(what, function()
		local r = fn()
		if C.cancelled then
			return "stay"
		end
		if SO.on then
			return "stay"
		end
		if origin ~= nil and r ~= false then
			require("restock").go_back(origin)
		end
		return "stay"
	end)
	if not ran then
		tell("can't start: %s.", tostring(busy))
	end
	return ran
end
function SO.hand_in()
	return trip("handing in ribbons", SO.hand_in_now)
end
function SO.promote()
	return trip("seeing the Promotions Officer", SO.promote_now)
end

-- Quests a quest giver sends you to first, by a word in what they say.
SO.FIRST = { { title = "Investigating the Societies", word = "Jondor Torgren" } }

-- Goes to the start of a quest from the index (a test, an initiation) and talks to who gives it.
function SO.go_quest(title, assist)
	local RQ = require("retail")
	local q = nil
	for _, it in ipairs(RQ.list) do
		if it.title == title then
			q = it
		end
	end
	if q == nil then
		tell("the %s isn't in the quest list.", title)
		return false
	end
	-- Shown under Quests, its walkthrough with Guide Me.
	RQ.picked, RQ.changed = q, true
	-- Who: the one named, or your society's of "A (CH) B (EW) C (RB)"; where: the index's, else the stronghold's.
	local s = SO.mine() or SO.called(C.S.so_join or C.S.so_society or "")
	local who = s and SO.giver(q, s) or nil
	if who == nil and not string.find(q.who or "", "(", 1, true) and (q.who or "") ~= "" then
		who = string.match(q.who, "^%s*(.-)%s*$")
	end
	-- A script does the whole quest (to the dungeon and back to hand it in).
	local QS = require("qscript")
	local way = s and s.name or C.S.so_join or SO.NAMES[1]
	local sc = QS.find(title, way)
	if sc == nil and assist then
		-- None written: worked out now from its write-up.
		sc = require("maker").make(q)
		if sc ~= nil then
			tell("%s: %s.", title, require("maker").words(sc))
		end
	end
	if sc ~= nil then
		QS.sent = nil
		QS.assist = assist == true
		local fine, done = pcall(QS.run, sc)
		QS.assist = nil
		if not fine then
			error(done, 0)
		end
		if not done and QS.sent ~= nil then
			-- Sent elsewhere first (to Jondor Torgren): that quest's script, then this one from its start.
			local word = QS.sent
			QS.sent = nil
			for _, pre in ipairs(SO.FIRST) do
				local sc2 = string.find(word, pre.word, 1, true) and QS.find(pre.title, way) or nil
				if sc2 ~= nil then
					tell("%s first: Big Brother does that, then the %s.", pre.title, title)
					QS.start_over(sc.name)
					if QS.run(sc2) then
						return QS.run(sc)
					end
					return false
				end
			end
		end
		return done
	end
	local at = q.place or (who and s and place_of(who, s)) or nil
	if at == nil then
		tell("no place is known for the %s: see its walkthrough under Quests.", title)
		return false
	end
	local ran, busy = C.run("the " .. title, function()
		pcall(function() require("mk").arrow(at, title) end)
		say("travelling to %s for the %s.", who or "its start", title)
		local V = require("travel")
		V.to(at, who and V.near(who) or nil)
		if C.cancelled then
			return "stay"
		end
		if who == nil then
			tell("you're at the start of the %s.", title)
			return "stay"
		end
		C.wait_for(function() return V.near(who, 60)() end, 8)
		if not V.up_to(who) then
			tell("couldn't get up to %s.", who)
			return "stay"
		end
		local o = game.world:first({ name = who, sort = "distance" })
		heard, listening = {}, true
		pawait(act.use(o.id))
		task.sleep(5000)
		listening = false
		local words = {}
		for _, l in ipairs(heard) do
			if string.find(l, who, 1, true) == 1 then
				words[#words + 1] = l
			end
		end
		local all = table.concat(words, " ")
		-- Sent on first: Ayesha and the other recruiters send you to Jondor Torgren (Investigating the Societies).
		local first = nil
		for _, pre in ipairs(SO.FIRST) do
			if pre.title ~= title and require("qscript").sent_away(words, pre.word) then
				first = pre.title
			end
		end
		if first ~= nil then
			SO.next_quest = first
			tell("%s sends you to do %s first. Going there now; its walkthrough is under Quests (Guide Me).", who, first)
			return "stay"
		end
		tell("talked to %s for the %s.%s Its walkthrough is under Quests (Guide Me): the rest is yours to do.", who, title,
			#words > 0 and (" " .. string.sub(words[#words], 1, 200)) or "")
		return "stay"
	end)
	if not ran then
		tell("can't start: %s.", tostring(busy))
	elseif SO.next_quest ~= nil then
		-- On to the quest sent to first (a trip of its own, once this one has ended).
		local nq = SO.next_quest
		SO.next_quest = nil
		C.wait_for(function() return C.job == nil end, 10)
		return SO.go_quest(nq)
	end
	return ran
end

-- The way from no society to Master, a step a row: { step, status, what (the action Do Next Step takes) }, and
-- which row is the one to do now.
local function done_once(title, flag)
	if C.S.so_done ~= nil and C.S.so_done[title] ~= nil then
		return true
	end
	local ok, f = pcall(function() return require("quests").flag(flag) end)
	return ok and f ~= nil
end
-- Whether the quest a giver sends you to first (SO.FIRST: Jondor Torgren's Investigating the Societies) is done.
function SO.first_done(word)
	for _, pre in ipairs(SO.FIRST) do
		if string.find(word, pre.word, 1, true) or string.find(pre.word, word, 1, true) then
			local rows = SO.path()
			for _, r in ipairs(rows) do
				if r.what and r.what.quest == pre.title then
					return r.done
				end
			end
		end
	end
	return false
end
function SO.path()
	local s, n = SO.mine()
	local want = s and s.name or C.S.so_join or C.S.so_society or SO.NAMES[1]
	local rows, now = {}, nil
	local function add(step, status, done, what)
		rows[#rows + 1] = { step = step, status = status, done = done, what = what }
		if not done and now == nil then
			now = #rows
		end
	end
	n = n or 0
	local joined = s ~= nil and n > 0
	local marked = C.S.so_done or {}
	-- (Conquest's flags: jondorturnin, "turned one or more faction books to Jondor"; societyflag, "flagged for
	-- access to one or more societies". Retail's: JondorTurnInWait.)
	local looked = joined or done_once("Investigating the Societies", "jondorturnin") or done_once("Investigating the Societies", "societyflag")
		or done_once("Investigating the Societies", "JondorTurnInWait")
	add("Investigating the Societies (Jondor Torgren, Zaikhal)", looked and "Done" or "To do", looked,
		{ quest = "Investigating the Societies" })
	local inited = joined or marked[want .. " Initiation"] ~= nil
	add(string.format("Join: %s Initiation", want), joined and ("Done: " .. s.name) or inited and "Marked done" or "To do", inited,
		{ quest = want .. " Initiation" })
	for i, r in ipairs(SO.RANKS) do
		if r.test_at ~= nil then
			local reached = joined and n >= r.test_at
			local here = joined and n >= r.from and n < r.test_at
			add(string.format("%s: Commendation Ribbons to rank %d", r.title, r.test_at),
				reached and "Done" or here and string.format("Rank %d of %d", n, r.test_at) or "-", reached, { ribbons = true })
			local passed = joined and SO.RANKS[i + 1] ~= nil and n >= SO.RANKS[i + 1].from
			local was = not passed and reached and marked[r.test] ~= nil
			add(string.format("%s, then the Promotions Officer", r.test), passed and "Done" or was and "Marked done" or reached and "Due now" or "-", passed or was,
				{ quest = r.test })
		end
	end
	local master = joined and n >= SO.RANKS[#SO.RANKS].from
	add("Master: what Enlightenment asks from ENL 10", master and "Done" or "-", master, nil)
	return rows, now
end

-- Marks the step to do now as done (a quest Big Brother couldn't see you finish), or takes the marks away.
function SO.mark_now()
	local rows, now = SO.path()
	local r = now and rows[now] or nil
	if r == nil or r.what == nil or r.what.quest == nil then
		tell("the step to do now (%s) is counted from your rank in the game, so it can't be marked.", r and r.step or "none")
		return
	end
	C.S.so_done = C.S.so_done or {}
	C.S.so_done[r.what.quest] = os.time()
	C.save()
	SO.changed = true
	tell("%s marked done. Next: %s", r.what.quest, SO.path_words())
end
function SO.unmark()
	C.S.so_done = {}
	C.save()
	SO.changed = true
	tell("marks taken away: the Society steps go by what the game shows again.")
end

-- Your society quests for the window: { q, tier, kind, who, ribbons, status, ready, key }, the ready ones first,
-- then by rank.
function SO.my_quests()
	local RQ = require("retail")
	local Q = require("quests")
	local s, n = SO.mine()
	local out = {}
	if not RQ.ready then
		return out
	end
	for _, it in ipairs(SO.quests(n)) do
		local q = it.q
		local st, ready = RQ.status(q)
		local rib = string.match(q.reward or "", "Commendation Ribbon %(x(%d+)%)") or (q.title == "Commendation Ribbon Recovery" and "up to 25") or "-"
		local e = Q.find("own:" .. q.title)
		out[#out + 1] = { q = q, tier = it.tier, kind = SO.kind_of(q.title), who = s and SO.giver(q, s) or nil, ribbons = rib,
			status = st, ready = ready ~= false and st ~= "Done", key = "own:" .. q.title, entry = e }
	end
	C.sort(out, function(a, b)
		if a.ready ~= b.ready then
			return a.ready
		end
		if a.tier ~= b.tier then
			return a.tier < b.tier
		end
		return a.q.title < b.q.title
	end)
	return out
end

-- The quest picked in the list, by its title (the list's order changes as quests come ready).
function SO.picked_quest(shown, title)
	for _, it in ipairs(shown or {}) do
		if it.q.title == title then
			return it
		end
	end
	return nil
end

-- A few words about a society quest: who gives it, where, what it asks, what it pays.
local about_cache = {}
function SO.about(it)
	if it == nil then
		return "Click a quest to read about it."
	end
	if about_cache[it.q.title] ~= nil then
		return about_cache[it.q.title]
	end
	about_cache[it.q.title] = SO.about_now(it)
	return about_cache[it.q.title]
end
function SO.about_now(it)
	local RQ = require("retail")
	local text = ""
	local ok, steps = pcall(RQ.walkthrough, it.q)
	if ok and type(steps) == "table" then
		for _, st in ipairs(steps) do
			text = text .. (st.text or "") .. " "
			if #text > 500 then
				break
			end
		end
	end
	text = string.gsub(text, "%s+", " ")
	if #text > 500 then
		text = string.sub(text, 1, 497) .. "..."
	end
	local s = SO.mine()
	return string.format("%s (%s, %s rank). From %s%s. Pays: %s. %s", it.q.title, it.kind, SO.RANKS[it.tier].title,
		it.who or "your society's stronghold", s and (" in the " .. s.name .. " Stronghold") or "",
		it.q.reward ~= "" and it.q.reward or "ribbons", text)
end

-- Does one society quest: its script where there is one; a kill task with a kill spot saved, by Lazy Mode;
-- else to who gives it, talks to them, and its walkthrough under Quests (Guide Me).
function SO.do_quest(it)
	if it == nil then
		tell("pick a quest in the list first.")
		return
	end
	local Q = require("quests")
	local s = SO.mine()
	local QS = require("qscript")
	local e = Q.find(it.key)
	if QS.find(it.q.title, s and s.name) == nil and e ~= nil and e.spot ~= nil and e.npc ~= nil and it.kind == "Kill" then
		say("doing %s with Lazy Mode.", it.q.title)
		require("lazy").start(Q, e)
		return
	end
	if e == nil then
		pcall(SO.add_dailies)
	end
	require("retail").load()
	SO.go_quest(it.q.title)
end

-- Where each scripted ribbon quest is done, so Do All Ready does a place's quests together.
SO.AREAS = {
	["Shambling Archivist Destroyer"] = 1, ["Wight Blade Sorcerer Kill Task"] = 1, ["Undead Jaw Collection"] = 1,
	["Gear Knight Phalanx Kill Task"] = 2, ["Collect Gear Knight Parts"] = 2, ["Disrupting the Mana Siphon"] = 2,
	["Dark Isle Delivery"] = 3, ["Defeating Vaeshok"] = 3,
}
SO.AREA_NAMES = { "the Graveyard", "the Direlands", "the Dark Isle" }

-- The ready ribbon quests that have a script, a place at a time: { it, sc } each.
function SO.scripted_ready()
	local QS = require("qscript")
	local s = SO.mine()
	local out = {}
	for _, it in ipairs(SO.my_quests()) do
		local sc = QS.find(it.q.title, s and s.name)
		if sc ~= nil and it.ready and not QS.untried(sc) then
			out[#out + 1] = { it = it, sc = sc, area = SO.AREAS[it.q.title] or 9 }
		end
	end
	C.sort(out, function(a, b)
		if a.area ~= b.area then
			return a.area < b.area
		end
		return a.it.q.title < b.it.q.title
	end)
	return out
end

-- Ends a Do All Ready run (a Cancel, a death).
function SO.stop_all(why)
	if SO.all_running then
		SO.all_stop = why or "cancelled"
	end
end
C.on("character.death", function()
	-- (One that's gone back to after a death goes on: qscript.lua; death.lua says when it isn't.)
	local QSd = require("qscript")
	if QSd.fell or QSd.goes_back() then
		return
	end
	SO.stop_all("you died")
	-- (Not a group's boss: dying in his arena is part of it, and its own step goes back in while it's open.)
	if QSd.running ~= nil and QSd.current_step ~= nil and QSd.current_step.op == "boss" then
		return
	end
	pcall(function() QSd.stop() end)
end)

-- Do All Ready: every ready ribbon quest with a script. First all of them picked up (their givers are all in your
-- Stronghold), then each done, a place at a time, then all handed in, and the ribbons to the Commendations Officer.
-- One that fails is skipped (and said) and the rest go on.
SO.all_running = false
function SO.do_all()
	if SO.all_running then
		tell("Do All Ready is already running; Cancel stops it.")
		return
	end
	local s = SO.mine()
	if s == nil then
		tell("join a society first.")
		return
	end
	require("retail").load()
	local QS = require("qscript")
	local list = SO.scripted_ready()
	if #list == 0 then
		tell("no ribbon quest Big Brother can do is ready now.")
		return
	end
	-- Asked once for the whole run: Pyreal's own features that would stop the walking, or Tank's heals and buffs.
	local PA = require("pyauto")
	if not PA.clear("travel", "Do All Ready") or not PA.clear("tank", "Do All Ready") then
		return
	end
	SO.all_running = true
	-- Tank monitoring (heals and buffs) the whole run, the scripts asking nothing more.
	local Tk = require("tank")
	local was_stopped = Tk.mode() == "stopped"
	if was_stopped then
		Tk.act("monitor")
	end
	QS.no_ask, QS.keep_monitor = true, true
	local function done_all()
		QS.no_ask, QS.keep_monitor = nil, nil
		SO.all_running = false
		if was_stopped then
			Tk.act("stop")
		end
	end
	local names = {}
	for _, x in ipairs(list) do
		names[#names + 1] = x.it.q.title
	end
	tell("Do All Ready: %d quests (%s). Picking them all up first.", #list, table.concat(names, ", "))
	local ok_pick, ok_done, failed = {}, {}, {}
	-- Cancel (Cancel, Cancel All) or a death ends the whole run, not only the quest under way.
	SO.all_stop = nil
	local function stopped()
		return C.cancelled or QS.stopping or SO.all_stop ~= nil
	end
	-- 1. Picked up: each giver talked to.
	for _, x in ipairs(list) do
		if stopped() then
			break
		end
		QS.run(x.sc, 1, 2)
		if QS.reached == 2 then
			ok_pick[x] = true
		else
			failed[#failed + 1] = x.it.q.title .. " (couldn't pick it up)"
		end
	end
	-- 2. Done, a place at a time.
	local area = nil
	for _, x in ipairs(list) do
		if stopped() then
			break
		end
		if ok_pick[x] then
			if x.area ~= area then
				area = x.area
				tell("Do All Ready: now %s.", SO.AREA_NAMES[area] or "the rest")
			end
			local n = #x.sc.steps
			QS.run(x.sc, 2, n)
			if QS.reached == n then
				ok_done[x] = true
			else
				failed[#failed + 1] = x.it.q.title .. " (stopped partway: Do It carries on from there)"
			end
		end
	end
	-- 3. Handed in: back to the Stronghold, each giver in turn.
	local handed = 0
	for _, x in ipairs(list) do
		if stopped() then
			break
		end
		if ok_done[x] then
			local n = #x.sc.steps
			QS.run(x.sc, n, n + 1)
			if QS.reached == n + 1 then
				handed = handed + 1
			else
				failed[#failed + 1] = x.it.q.title .. " (done, but not handed in: Do It hands it in)"
			end
		end
	end
	done_all()
	if stopped() then
		tell("Do All Ready stopped (%s): %d handed in. Do All Ready again carries on.", SO.all_stop or "cancelled", handed)
		SO.all_stop = nil
		return
	end
	tell("Do All Ready: %d of %d quests handed in.%s", handed, #list, #failed > 0 and (" Not: " .. table.concat(failed, "; ") .. ".") or "")
	-- 4. The ribbons to the Commendations Officer (as many as your rank may hand in).
	if SO.ribbons(s) > 0 then
		SO.hand_in()
	end
end

-- The step to do now, in words.
function SO.path_words()
	local rows, now = SO.path()
	local r = now and rows[now] or nil
	if r == nil then
		return "Society: Master. Nothing more to do for Enlightenment."
	end
	local EN = require("enlighten")
	if not EN.needs_master() then
		return string.format("Enlightenment doesn't ask for Master until your %dth, so there's no hurry here. When you want the rank: ", EN.MASTER_AT)
			.. SO.path_words_step(r)
	end
	return SO.path_words_step(r)
end
function SO.path_words_step(r)
	if r.what and r.what.ribbons then
		return "Next: earn Commendation Ribbons from the society quests (the list below) and hand them in. Society Mode does the ones it can, hands in, and sees the Promotions Officer when a test is due."
	elseif r.what and r.what.quest then
		return "Next: " .. r.step .. ". Do Next Step does it" .. (require("qscript").find(r.what.quest, C.S.so_join or C.S.so_society) and " (a quest script, there and back)." or ": it takes you to who gives it.")
	end
	return "Next: " .. r.step .. "."
end

-- Does the step to do now: the quest (its script where there is one), or Society Mode for ribbons.
function SO.do_next()
	local rows, now = SO.path()
	local r = now and rows[now] or nil
	if r == nil or r.what == nil then
		tell("you're a Master; there's nothing left to do here.")
		return
	end
	if r.what.ribbons then
		if not SO.on then
			SO.set(true)
		end
		tell("Society Mode is on: it hands in ribbons, runs the society quests it can, and sees the Promotions Officer when a test is due. The ribbon quests it can't do are in Dailies.")
		pcall(SO.add_dailies)
		return
	end
	require("retail").load()
	SO.go_quest(r.what.quest)
end

-- The one thing to do next, in words, for the window.
function SO.next_words()
	local s, n = SO.mine()
	if s == nil then
		local want = C.S.so_society or C.S.so_join or SO.NAMES[1]
		return string.format("You aren't in a society. Join: the %s Initiation.", want)
	end
	local r, _, due = SO.rank_of(n)
	if r.test_at == nil then
		return string.format("%s of the %s (rank %d): Master. Enlightenment asks no more.", r.title, s.name, n)
	end
	local w = SO.window()
	local left = SO.window_left()
	local s1 = string.format("%s of the %s (rank %d).", r.title, s.name, n)
	if due then
		return s1 .. string.format(" The %s is due: do it, then see the Promotions Officer.", r.test)
	end
	local have = SO.ribbons(s)
	return s1 .. string.format(" %d more to the %s. Ribbons in your pack: %d. Handed in this window: %d (allowed about %d)%s.",
		SO.to_test(n), r.test, have, w.given or 0, r.cap or 0, w.start and string.format(", a new window in %dh %dm", math.floor(left / 3600), math.floor(left % 3600 / 60)) or "")
end

-- Society Mode, each turn: hand in ribbons when there are some and the window allows, see the Promotions Officer
-- when a test is due (every few hours, in case it's done), and run the next ready society daily Lazy Mode can.
local next_look = 0
function SO.tick()
	if not SO.on or C.job ~= nil or os.time() < next_look then
		return
	end
	local Z = require("lazy")
	if Z.on then
		return
	end
	next_look = os.time() + 30
	local RQ = require("retail")
	if not RQ.ready then
		C.spawn("society", RQ.load)
		return
	end
	local s, n = SO.mine()
	if s == nil then
		if SO.last ~= "join" then
			SO.last = "join"
			tell("you aren't in a society: join with the %s Initiation (Go to the Test or Initiation), then Society Mode carries on.",
				C.S.so_society or C.S.so_join or SO.NAMES[1])
		end
		return
	end
	local r, _, due = SO.rank_of(n)
	if r.test_at == nil then
		SO.on = false
		tell("you are a Master of the %s. Society Mode is off.", s.name)
		return
	end
	local w = SO.window()
	if not due and SO.ribbons(s) > 0 and not w.full then
		SO.last = "hand"
		C.spawn("society", SO.hand_in)
		return
	end
	if due and os.time() - (tonumber(C.S.so_promoted_try) or 0) > 4 * 3600 then
		SO.last = "promote"
		C.spawn("society", SO.promote)
		return
	end
	-- The next ready society daily with a kill spot saved.
	local Q = require("quests")
	local mine = {}
	for _, it in ipairs(SO.quests(n)) do
		mine["own:" .. it.q.title] = true
	end
	for _, e in ipairs(Q.list()) do
		if mine[e.key] and e.ready and e.spot ~= nil and e.npc ~= nil then
			SO.last = e.key
			say("doing %s with Lazy Mode.", e.name)
			Z.start(Q, e)
			return
		end
	end
	local words = due and string.format("the %s is due: do it yourself, and Society Mode sees the Promotions Officer after.", r.test)
		or "nothing ready that Big Brother can do: the rest of your society quests are in Dailies for you."
	if SO.last ~= words then
		SO.last = words
		tell("%s", words)
	end
	next_look = os.time() + 300
end

function SO.set(on)
	SO.on = on == true
	SO.last = nil
	next_look = 0
	if SO.on then
		C.spawn("society", require("retail").load)
		tell("Society Mode on.")
	else
		tell("Society Mode off.")
	end
end

return SO
