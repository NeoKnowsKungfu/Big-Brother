-- Callouts: someone calls a daily in chat ("Darsh", "FO down", "Books") and Big Brother goes at once: the daily
-- is done (its own steps if the callout has some, else Lazy Mode: its script or its kill task), then you're
-- taken back to where you were and hunting goes on if it was. (BigBrother.)
local C = require("core")

local CO = {}
CO.log = {}
CO.busy = nil -- the callout being answered
CO.changed = true

-- Darsh down: the Lifestone Recall spell (to where you linked, right outside Aimaru Fort; not /ls, your attuned
-- lifestone), his finger from his body, then to Vovran.
local DARSH = "recall spell; loot Darshmaul's Finger from Darshmaul @ 34.1S 80.7E; give Darshmaul's Finger > Vovran @ 33.4S 72.8E"
CO.DARSH = DARSH
-- Books (T'thuun's summoning, in Patriarch's Valley): the valley's portal by Eastham's Meeting Hall (17.6N 63.5E), then
-- down off the cliff the portal leaves you on, into the valley (59.2N 10.3W, where you fought them on 26 Dec), to kill
-- the ritual's three bosses, Kazyk Ri, Minik Ra and Nivinizk T'thuunixis (their names share "T'thuunixis"), then Captain
-- Tulmada, who appears down in the valley once they're dead (26 Dec 06:46), gives the reward (he stays only a
-- short while). 26 Dec 06:38: the old steps fought "Falatacot", which
-- no monster there is called, and never left the cliff ("I just stand at the drop").
local BOOKS = "portal Patriarch's Valley; clear T'thuunixis @ 59.2N 10.3W; talk Captain Tulmada"
CO.BOOKS = BOOKS
-- Said when it's starting, or its reward is up. (Just "books" was said long before anyone began: 29 Dec.)
CO.BOOKS_WORDS = "dropping books, books dropping, books npc up, books up"
-- Uber Bellas: a group's boss (uber.lua). Ambassador Fehyin is in the middle of Hebian-To; his own spot is learned
-- when he's seen.
local UBER = "enter Fehyin @ 38.9S 82.6E; boss Bellas; reward Fehyin @ 38.9S 82.6E"
CO.UBER = UBER
-- (Whatever he drops with his name on it: his head.)
-- FO down: the Den of Ghosts by its portal (82.4N 41.4W), the Forgotten One's head from his body, wherever in there he
-- fell, then to Helsing, by where the Desolation Beach portal leaves you. (28 Dec 13:16: it had no steps, so the callout
-- only went to the one who gives the quest.)
local FO = "portal Den of Ghosts @ 0x4BE6002C 132.20 77.17 40.37; loot Forgotten One from Forgotten One; give Forgotten One > Helsing @ 82.4N 43.5W"
CO.FO = FO
-- The steps Books had before, put right in callouts saved with them.
CO.OLD_BOOKS = { ["portal Patriarch's Valley; clear Falatacot; talk Captain Tulmada"] = true }

-- Cur going down: the Curator of Torment. By the Subway's Rynthid Plains portal to the Catacombs' (62.3S 65.5W; open only
-- while the four crystals are down), its Inner Sanctum portal near the top (where Conquest put it in April), the shard of
-- his mask from his body, and to Morgethais at the camp above. "Cur hot" is a warning on Conquest, not a call: his guards
-- have just come (its wiki's Glossary). (30 Dec 10:12.)
local CUR = "portal Catacombs of Torment @ 0x2D310025 104.96 105.61 131.83; portal Inner Sanctum @ 0x59540636 146.38 -144.89 -21.66; "
	.. "loot Shard of the Curator of Torment's Mask from Curator of Torment @ 0x59540141 28.4 -99.7 -41.9; "
	.. "give Shard of the Curator of Torment's Mask > Morgethais @ 0x30320014 50.39 76.54 132.01"
CO.CUR = CUR
CO.CUR_WORDS = "cur down, cur going down, cur is down, cur is going down, cur dead, cur is dead, curator down, curator going down, curator is down, curator is going down, curator dead, curator is dead"

-- Starting callouts, for dailies Big Brother lists; their words and steps are yours to change.
CO.DEFAULTS = {
	{ name = "Darsh", words = "darsh, darshmaul", daily = "aimaru", steps = DARSH, on = true },
	{ name = "FO down", words = "fo down, fo is down, forgotten one", daily = "denofghosts", steps = FO, on = true },
	{ name = "Books", words = CO.BOOKS_WORDS, daily = "thuun", steps = BOOKS, on = true },
	{ name = "Ice Giants", words = "ice giants, ice giant", daily = "icegiants", steps = "", on = true },
	{ name = "Uber Bellas", words = "uber bellas, uber bella, uber bella's", daily = "uberbellas", steps = UBER, group = true, on = true },
	{ name = "Curator", words = CO.CUR_WORDS, daily = "curator", steps = CUR, on = true },
}

local function low(s)
	return string.lower(tostring(s or ""))
end
local function trim(s)
	return (string.gsub(tostring(s or ""), "^%s*(.-)%s*$", "%1"))
end

function CO.cfg()
	local c = C.S.callouts
	if type(c) ~= "table" then
		c = { on = false, channels = "General, Allegiance, Fellowship", rules = {} }
		for _, r in ipairs(CO.DEFAULTS) do
			local n = {}
			for k, v in pairs(r) do
				n[k] = v
			end
			c.rules[#c.rules + 1] = n
		end
		C.S.callouts = c
	end
	c.rules = c.rules or {}
	-- (2.23.2: Conquest's global chat is General; "Global" is no channel there.)
	if not c.general then
		c.general = true
		local ch = string.lower(c.channels or "")
		if not string.find(ch, "general", 1, true) then
			c.channels = "General" .. ((c.channels or "") ~= "" and (", " .. c.channels) or "")
		end
	end
	-- (A Darsh callout with no steps of its own, or 2.23.2's /ls ones, gets the Lifestone Recall spell's way.)
	if not c.darsh_spell then
		c.darsh_spell = true
		for _, r in ipairs(c.rules) do
			if r.daily == "aimaru" and ((r.steps or "") == "" or string.sub(r.steps, 1, 8) == "recall; ") then
				r.steps = DARSH
			end
		end
	end
	-- (A Books callout with no steps of its own gets the valley's; one with Big Brother's old steps, the new ones.)
	if not c.books_steps2 then
		c.books_steps, c.books_steps2 = true, true
		for _, r in ipairs(c.rules) do
			if r.daily == "thuun" and ((r.steps or "") == "" or CO.OLD_BOOKS[r.steps]) then
				r.steps = BOOKS
			end
		end
	end
	-- (A Books callout still answering to any "books": to the words said as it starts.)
	if not c.books_words then
		c.books_words = true
		for _, r in ipairs(c.rules) do
			if r.daily == "thuun" and trim(low(r.words)) == "books" then
				r.words = CO.BOOKS_WORDS
			end
		end
	end
	-- (An FO down callout with no steps of its own gets the way to his body.)
	if not c.fo_steps2 then
		c.fo_steps, c.fo_steps2 = true, true
		for _, r in ipairs(c.rules) do
			if r.daily == "denofghosts" and ((r.steps or "") == "" or string.sub(r.steps, 1, 24) == string.sub(FO, 1, 24)) then
				r.steps = FO
			end
		end
	end
	-- (Uber Bellas, once, for callouts kept from before it.)
	if not c.uber_bellas then
		c.uber_bellas = true
		local have = false
		for _, r in ipairs(c.rules) do
			have = have or r.daily == "uberbellas"
		end
		if not have then
			c.rules[#c.rules + 1] = { name = "Uber Bellas", words = "uber bellas, uber bella, uber bella's", daily = "uberbellas", steps = UBER, group = true, on = true }
		end
	end
	-- (The Curator, once, the same way.)
	if not c.curator then
		c.curator = true
		local have = false
		for _, r in ipairs(c.rules) do
			have = have or r.daily == "curator"
		end
		if not have then
			c.rules[#c.rules + 1] = { name = "Curator", words = CO.CUR_WORDS, daily = "curator", steps = CUR, on = true }
		end
	end
	return c
end

-- The live info's words and steps for callouts (`live`: by daily), put in place of the ones Big Brother shipped or
-- last gave. One you changed is yours and stays; one you removed isn't brought back.
function CO.live(live)
	local c = CO.cfg()
	local shipped = {}
	for _, r in ipairs(CO.DEFAULTS) do
		shipped[r.daily] = r
	end
	local seen, any = {}, false
	for _, r in ipairs(c.rules) do
		local d = r.daily
		if d ~= nil and r.quest == nil then
			seen[d] = true
			local x, was, base = (live or {})[d] or {}, r.live or {}, shipped[d] or {}
			local now = {}
			for _, f in ipairs({ "steps", "words" }) do
				local own = r[f] ~= base[f] and r[f] ~= was[f] and (r[f] or "") ~= ""
				if not own then
					local v = x[f] or base[f]
					if v ~= nil and r[f] ~= v then
						r[f] = v
						any = true
					end
					now[f] = x[f]
				end
			end
			r.live = next(now) ~= nil and now or nil
		end
	end
	c.live_added = c.live_added or {}
	for d, x in pairs(live or {}) do
		if not seen[d] and shipped[d] == nil and not c.live_added[d] and x.name and x.words and x.steps then
			c.live_added[d] = true
			c.rules[#c.rules + 1] = { name = x.name, words = x.words, steps = x.steps, daily = d, on = true, live = { steps = x.steps, words = x.words } }
			any = true
		end
	end
	if any then
		C.save()
		CO.changed = true
	end
end

function CO.say(fmt, ...)
	local line = os.date("%H:%M:%S ") .. string.format(fmt, ...)
	table.insert(CO.log, 1, line)
	while #CO.log > 12 do
		table.remove(CO.log)
	end
	CO.changed = true
	C.say("Callouts: " .. string.format(fmt, ...))
end

local function list(text)
	local out = {}
	for w in string.gmatch(tostring(text or ""), "[^,]+") do
		w = low(trim(w))
		if w ~= "" then
			out[#out + 1] = w
		end
	end
	return out
end

-- A channel line: its channel (the bracketed name: "[Global]", "[Allegiance]") and what was said, or nil.
function CO.parse(text)
	text = tostring(text or "")
	local channel = nil
	for tag in string.gmatch(text, "%[([^%]]+)%]") do
		if not string.match(tag, "^%d+$") then
			channel = tag
			break
		end
	end
	if channel == nil then
		return nil
	end
	local said = string.match(text, 'says?, "(.*)"%s*$') or string.match(text, ':%s*(.*)$')
	if said == nil then
		return nil
	end
	local who = string.match(text, "<Tell:[^>]*>([^<]*)<\\Tell>")
	return channel, said, who
end

-- Whether `said` has `word` as whole words.
local function has_word(said, word)
	local s = " " .. string.gsub(low(said), "[^%w']", " ") .. " "
	local w = string.gsub(word, "[^%w' ]", " ")
	w = string.gsub(w, "%s+", "%%s+")
	return string.find(s, "[%s]" .. w .. "[%s]") ~= nil
end

-- Whether a line with a callout's one-word name in it only talks of it: a question, thanks, or somebody called that. "Darsh
-- down" always calls. A phrase of several words ("fo down", or your own) is meant as it stands, unless it's asked ("is fo down?").
-- (30 Dec 09:04: "Darsh, I thought somebody said you dont play?!", to a player named Darsh, was heard as his body; as were
-- "what is darsh weak to?" and "ty for darsh :)". Only its timer kept Big Brother from leaving the hunt for it.)
local STATE = { down = true, dead = true, dying = true, killed = true, dropped = true, dropping = true, going = true, up = true, corpse = true, body = true }
local ASKS = { is = true, was = true, did = true, has = true, who = true, whos = true, what = true, whats = true, when = true, where = true, why = true,
	how = true, does = true, can = true, any = true, anyone = true, anybody = true, someone = true, wheres = true, whens = true }
local THANKS = { ty = true, tyvm = true, thx = true, thanks = true, thank = true, tysm = true }
function CO.talk(said, word)
	word = low(word)
	if string.find(word, "%s") then
		-- ("is cur down?" asks; a phrase that's a question itself is meant so.)
		for part, mark in string.gmatch(low(said) .. ".", "([^%.!%?]*)([%.!%?]+)") do
			if has_word(part, word) then
				local one = string.match((string.gsub(part, "'", "")), "%w+") or ""
				return string.find(mark, "?", 1, true) ~= nil and ASKS[one] == true and string.match(word, "%w+") ~= one
			end
		end
		return false
	end
	-- The sentence it's in, and how that ends.
	for part, mark in string.gmatch(low(said) .. ".", "([^%.!%?]*)([%.!%?]+)") do
		if has_word(part, word) then
			local words, at = {}, nil
			for w in string.gmatch((string.gsub(part, "'", "")), "%w+") do
				words[#words + 1] = w
				at = at or w == word and #words or nil
			end
			at = at or 1
			local state = STATE[words[at + 1] or ""] or STATE[words[at + 2] or ""] or false
			local asked = string.find(mark, "?", 1, true) ~= nil
			if state then
				return asked and (ASKS[words[1]] == true or #words <= at + 1)
			end
			return asked or THANKS[words[1]] == true or string.find(part, "^%s*" .. string.gsub(word, "%W", "%%%0") .. "%s*,") ~= nil
		end
	end
	return false
end

-- The callout a chat line calls, or nil.
function CO.match(text)
	local c = CO.cfg()
	local channel, said, who = CO.parse(text)
	if channel == nil then
		return nil
	end
	local ok = false
	for _, ch in ipairs(list(c.channels)) do
		if string.find(low(channel), ch, 1, true) then
			ok = true
		end
	end
	if not ok then
		return nil
	end
	for _, r in ipairs(c.rules) do
		if r.on ~= false then
			for _, w in ipairs(list(r.words)) do
				-- (An uber boss by the same name is another: "uber curator going down".)
				if has_word(said, w) and not CO.talk(said, w) and (string.find(w, "uber", 1, true) ~= nil or not has_word(said, "uber " .. w)) then
					return r, channel, said, who
				end
			end
		end
	end
	return nil
end

-- Starting words for a callout from a daily's or quest's name: what comes after its place ("Aimaru Fort: Darshmaul"
-- is called "darshmaul"), and the name itself. Yours to change.
function CO.words_for(name)
	local out, seen = {}, {}
	local function add(w)
		w = low(trim(w))
		w = string.gsub(w, "[,;]", " ")
		w = trim(string.gsub(w, "%s+", " "))
		if w ~= "" and not seen[w] then
			seen[w] = true
			out[#out + 1] = w
		end
	end
	local after = string.match(tostring(name or ""), ":%s*(.+)$")
	if after ~= nil then
		add((string.gsub(after, "%b()", "")))
	end
	add((string.gsub(tostring(name or ""), "%b()", "")))
	return table.concat(out, ", ")
end

-- A callout for a daily (`kind` "daily", `key` its Dailies key) or a quest (`kind` "quest", `key` its title on the
-- Quests tab), made with starting words, or the one already made for it. Answers the callout, its place in the list
-- and whether it is new.
function CO.add(kind, key, name)
	local c = CO.cfg()
	for i, r in ipairs(c.rules) do
		if (kind == "daily" and r.quest == nil and r.daily == key) or (kind == "quest" and r.quest == key) then
			return r, i, false
		end
	end
	local r = { on = true, name = tostring(name or key), words = CO.words_for(name or key), steps = "" }
	if kind == "quest" then
		r.quest = key
	else
		r.daily = key
	end
	c.rules[#c.rules + 1] = r
	C.save()
	CO.changed = true
	return r, #c.rules, true
end

-- What a callout does, in words: its daily's name or its quest's title.
function CO.what(r)
	if r.quest ~= nil then
		return "Quest: " .. r.quest
	end
	local e = require("quests").find(r.daily or "")
	for _, g in ipairs(e == nil and require("guide").all() or {}) do
		if g.key ~= nil and g.key == r.daily then
			e = g
		end
	end
	return e and e.name or tostring(r.daily or "")
end

-- The hours a callout's daily waits between runs: its daily's, else 20.
function CO.hours(r)
	local e = require("quests").find(r.daily or "")
	-- (A guide's boss, not among your dailies until it's added or first done: its hours from the guide.)
	if e == nil then
		for _, g in ipairs(require("guide").all()) do
			if g.key ~= nil and g.key == r.daily then
				e = g
			end
		end
	end
	return tonumber(e and e.hours) or 20
end
-- Who finishes a callout's steps: the last step's NPC (a talk, or a give's taker), or nil.
function CO.finisher(r)
	local sc = CO.script(r)
	local last = sc and sc.steps[#sc.steps]
	if last == nil then
		return nil
	elseif last.op == "give" then
		return last.b
	elseif last.op == "talk" or last.op == "reward" then
		return last.a
	end
	return nil
end
-- A callout's daily done (by Big Brother, or by you by hand): not answered again until its timer is up. Its daily is
-- marked done too, where the game gives no timer of its own.
function CO.done(r, how)
	r.done_at = os.time()
	C.save()
	CO.changed = true
	local e = require("quests").find(r.daily or "")
	if e ~= nil then
		pcall(require("quests").mark_entry_done, e)
	end
	C.info("Callouts: %s done (%s); not answered again for %d hours.", r.name, how, CO.hours(r))
end

-- Since when a daily isn't ready, by whom, and for how long yet: "done 05:26, ready in 1h 37m"; "the game's timer:
-- ready in 6h 5m". (29 Dec 23:49: "on its timer" alone looked like a callout marked done and never gone to.)
function CO.why_not(r, e)
	local words = require("qscript").time_words
	local left = "ready in " .. words(math.max(60, e.left or 0))
	if r.done_at ~= nil and os.time() - r.done_at < CO.hours(r) * 3600 then
		return "done " .. os.date("%H:%M", r.done_at) .. ", " .. left
	elseif e.marked and e.done ~= nil then
		return "marked done " .. os.date("%H:%M", e.done) .. ", " .. left
	end
	return "the game's timer: " .. left
end
-- What the list shows of a callout: whether it would be answered now, by its timers.
function CO.state(r)
	local e = require("quests").find(r.daily or "")
	local words = require("qscript").time_words
	if CO.busy == r.name then
		return "Going now", true
	elseif e ~= nil and e.ready == false then
		return CO.why_not(r, e), false
	end
	local left = math.max(r.done_at ~= nil and (r.done_at + CO.hours(r) * 3600 - os.time()) or 0, (tonumber(r.wait_until) or 0) - os.time())
	if left > 0 then
		return "ready in " .. words(left), false
	end
	return "Ready", true
end
-- A callout said to be done that wasn't: answered again at the next call, unless the game's own timer says no.
function CO.not_done(r)
	local Q = require("quests")
	r.done_at, r.wait_until, r.last = nil, nil, nil
	Q.unmark(Q.find(r.daily or ""))
	C.save()
	CO.changed, Q.changed = true, true
	local e = Q.find(r.daily or "")
	if e ~= nil and e.ready == false then
		C.say("Callouts: %s: the mark is off, but the game itself has it on a timer (%s).", r.name, CO.why_not(r, e))
	else
		C.say("Callouts: %s: not done. It's answered at the next call.", r.name)
	end
end
-- Whether a run that went through all its steps was paid. A last step that only talks proves nothing (Captain Tulmada
-- answers whoever talks to him): it takes his "gives you", or the game's stamp, since the run began.
function CO.paid(r, sc, since)
	local last = sc.steps[#sc.steps]
	if last == nil or last.op ~= "talk" then
		return true
	end
	return (r.done_at or 0) >= since or (CO.stamped or 0) >= since
end

-- Why a callout can't be answered now, or nil. (`by_hand`: Run It Now, which pauses what's running whatever the toggle says.)
function CO.blocked(r, by_hand)
	local Q = require("quests")
	local e = Q.find(r.daily or "")
	if e ~= nil and e.ready == false then
		return e.name .. " isn't ready (" .. CO.why_not(r, e) .. ")"
	end
	-- (26 Dec 06:51: "I already did the quest and BB should know that": done, by Big Brother or by hand, counts.)
	local left = r.done_at ~= nil and (r.done_at + CO.hours(r) * 3600 - os.time()) or 0
	if left > 0 then
		return string.format("done %s ago, ready again in %s", require("qscript").time_words(os.time() - r.done_at),
			require("qscript").time_words(left))
	end
	if tonumber(r.wait_until) ~= nil and r.wait_until > os.time() then
		return "on its timer (the game said so): ready in " .. require("qscript").time_words(r.wait_until - os.time())
	end
	if r.last ~= nil and os.time() - r.last < 600 then
		return "answered less than 10 minutes ago"
	end
	if CO.busy ~= nil then
		return "already answering " .. CO.busy
	end
	if require("where").busy then
		return "handing in a kill task"
	end
	local held, no = require("aside").what()
	if no ~= nil then
		return no
	elseif held ~= nil and not by_hand and CO.cfg().pause ~= true then
		return held.name .. " is running (tick Answer during a loop or quest too, under Callouts, to have it paused for one)"
	end
	if held == nil and C.job ~= nil then
		return "busy with " .. tostring(C.job)
	end
	local h = game.player.health
	if not C.in_world() or (h ~= nil and (h.current or 1) <= 0) then
		return "not in the world, or dead"
	end
	return nil
end

-- the Quest Knowledge Base keeps a callout's places by what it answers: its daily's, or its quest's, so the Dailies, the
-- Quests tab and the callout share them; a callout of neither has its own.
function CO.job_key(r)
	local WH = require("where")
	if r.daily ~= nil and r.quest == nil then
		return WH.job_key("daily", r.daily)
	elseif r.quest ~= nil then
		return WH.job_key("quest", r.quest)
	end
	return WH.job_key("callout", r.name or "?")
end

-- The steps of a callout's own (separated by ;), as a quest script, or nil.
function CO.script(r)
	local QS = require("qscript")
	local sc = { name = "Callout: " .. (r.name or "?"), steps = {} }
	for line in string.gmatch(tostring(r.steps or ""), "[^;]+") do
		local s = QS.parse_step(line)
		if s ~= nil then
			sc.steps[#sc.steps + 1] = s
		end
	end
	return #sc.steps > 0 and sc or nil
end

-- The step to begin at: the hand-in, when what it takes is in your pack from an earlier try; else the first. (29 Dec
-- 05:48: the Head in the pack, and Run It Now went back for the dungeon.)
function CO.begin_at(sc)
	local QS = require("qscript")
	for k = #sc.steps, 2, -1 do
		local g = sc.steps[k]
		if g.op == "give" and g.a ~= nil then
			for j = 1, k - 1 do
				local st = sc.steps[j]
				if (st.op == "loot" or st.op == "grab" or st.op == "collect" or st.op == "pickup") and low(st.a) == low(g.a) then
					local it = QS.in_pack(g.a)
					return it ~= nil and not C.is_pack(it) and (tonumber(st.n) or 1) <= 1 and k or 1
				end
			end
			return 1
		end
	end
	return 1
end

-- With no steps of its own: steps from where you told Big Brother things are (the Quest Knowledge Base). To the quest
-- giver if there is one; where its monster is hunted when nothing is to be collected; where its item is collected
-- (lying there, or off the corpse someone else made); then handed in. Nil when none of that is known.
function CO.from_places(r)
	local WH = require("where")
	local jk = CO.job_key(r)
	local giver, turnin = WH.role(jk, "giver"), WH.role(jk, "turnin")
	local hunt, collect = WH.role(jk, "hunt"), WH.role(jk, "collect")
	local sc = { name = "Callout: " .. (r.name or "?"), steps = {}, built = true }
	local function add(st)
		sc.steps[#sc.steps + 1] = st
	end
	if giver ~= nil and (giver.name or "") ~= "" then
		add({ op = "talk", a = giver.name, at = WH.role_place(giver, "giver"), line = "talk " .. giver.name })
	end
	local item = collect and collect.what or nil
	if collect ~= nil and item ~= nil then
		local at = WH.role_place(collect, "collect")
		local from = hunt and hunt.what or nil
		add({ op = "grab", a = item, b = from, at = at, line = "grab " .. item .. (from and (" from " .. from) or "") })
	elseif hunt ~= nil and hunt.what ~= nil then
		add({ op = "kill", a = hunt.what, n = 1, at = WH.role_place(hunt, "hunt"), line = "kill " .. hunt.what })
	end
	if turnin ~= nil and (turnin.name or "") ~= "" then
		local at = WH.role_place(turnin, "turnin")
		if item ~= nil then
			add({ op = "give", a = item, b = turnin.name, at = at, line = "give " .. item .. " > " .. turnin.name })
		elseif giver == nil or giver.name ~= turnin.name then
			add({ op = "talk", a = turnin.name, at = at, line = "talk " .. turnin.name })
		end
	end
	return #sc.steps > 0 and sc or nil
end

local function idle_for(seconds)
	local Z, QS, J = require("lazy"), require("qscript"), require("johnloop")
	local idle = 0
	while idle < seconds do
		task.sleep(1000)
		if Z.on or QS.running ~= nil or J.running or C.job ~= nil then
			idle = 0
		else
			idle = idle + 1
		end
	end
end

-- A quest from the Quests tab, done (in a task): its quest script, else a kill task as Lazy Mode does it. Answers
-- whether it was done. (`CO.quest_entry`, set by the window, makes a quest a Lazy Mode task.)
function CO.run_quest(title)
	local RQ, QS, SO, Z, Q = require("retail"), require("qscript"), require("society"), require("lazy"), require("quests")
	local q = nil
	for _, it in ipairs(RQ.list or {}) do
		if it.title == title then
			q = it
		end
	end
	if q == nil then
		CO.say("%s isn't in the Quests tab's list.", title)
		return false
	end
	local s = SO.mine()
	if QS.find(title, s and s.name or C.S.so_join or C.S.so_society) ~= nil then
		local good, ok = pcall(SO.go_quest, title)
		return good and ok ~= false
	end
	if q.tags ~= nil and q.tags.kill and CO.quest_entry ~= nil then
		local e = CO.quest_entry(q)
		if e.npc == nil then
			CO.say("%s: where its giver stands isn't known (set them in the Quest Knowledge Base, or go to them once and Save This Spot).", title)
			return false
		end
		Z.start(Q, e)
		task.sleep(2000)
		idle_for(5)
		return not Z.on
	end
	CO.say("%s has no quest script and isn't a kill task: give the callout its own steps.", title)
	return false
end

-- Back to life and in the world (up to 2 minutes), and what a death stops already stopped.
function CO.up()
	local D = require("death")
	return C.wait_for(function() return C.alive() and C.in_world() and not C.in_portal_space() and D.holding ~= true end, 120)
end
-- Died on the callout, and came back near your hunting spot: whether you can hunt from right here. (28 Dec 03:42: died at
-- Darsh, back to life 108 m from the anchor with the cows about, and stood there 50 seconds for a trip back first.)
CO.NEAR = 300
function CO.hunt_from_here(back)
	local A, here = require("anchor"), game.player.position
	local d = A.spot ~= nil and A.distance(A.spot, here) or nil
	if d ~= nil and d <= CO.NEAR then
		return true -- (Anchored: walked back there between fights.)
	end
	d = A.distance(back, here)
	return d ~= nil and d <= CO.NEAR and C.monsters_near(35)
end
-- Hunting that's owed: it was on when a callout was answered, so it's on again after, whatever went wrong between. Looked
-- at every 5 s until you've been hunting for CO.SURE seconds; let go when you stop it yourself.
CO.owed, CO.SURE = nil, 30
function CO.settle()
	local o = CO.owed
	if o == nil then
		return
	end
	if C.halted(o.from) then
		CO.owed = nil
		return
	end
	local okL, L = pcall(require, "loops")
	if CO.busy ~= nil or C.job ~= nil or require("qscript").running ~= nil or (okL and L.running ~= nil) or require("lazy").on == true
		or require("death").holding == true or not C.alive() or not C.in_world() or C.in_portal_space() then
		o.on, o.off = nil, nil
		return
	end
	local now, mode = os.clock(), require("tank").mode()
	if mode == "hunting" or mode == "paused" then
		o.off, o.on = nil, o.on or now
		if now - o.on >= CO.SURE then
			CO.owed = nil
		end
		return
	end
	o.on, o.off = nil, o.off or now
	if now - o.off < 10 then
		return
	end
	o.off, o.tries = nil, (o.tries or 0) + 1
	if o.tries > 5 then
		CO.owed = nil
		C.toast("Hunting couldn't be started again after the callout. Press Start Hunting.")
		return
	end
	C.say("Callouts: you were hunting before the callout and aren't now: hunting again.")
	pcall(require("tank").hunt, true, o.at)
end
C.spawn("callout", function()
	while true do
		task.sleep(5000)
		pcall(CO.settle)
	end
end)

-- Answers callout `r` (in a task): the daily done, then back where you were, hunting again if you were.
-- Back to `back` after a callout. Not done, with monsters at you: /ls first (at once, not a spell), or you stand in the
-- crowd while the way back is worked out (27 Dec 08:18: 15 seconds of it, and dead). Died on the way: once more, from
-- where you came back to life.
-- (Stood still that long on the way, alive and not fighting: the trip is broken off and tried once more.)
CO.STILL = 30
function CO.go_back(back, done)
	local QS = require("qscript")
	if back == nil or back.cell == nil then
		return false
	end
	-- (Dead or between places, "not in the world" ended this at once, with nobody hunting: waited out.)
	if not CO.up() then
		return false
	end
	if not done and C.alive() and QS.struck_lately() and C.monsters_near(15) then
		C.say("Callouts: leaving by /ls: monsters are at you.")
		local before = C.arrivals()
		C.type("/ls")
		C.landing(before, 8)
	end
	for _ = 1, 2 do
		local began = os.clock()
		local going, still = true, false
		C.spawn("callout", function()
			local dist = require("anchor").distance
			local at, since = game.player.position, os.clock()
			while going do
				task.sleep(1000)
				local p = game.player.position
				local d = dist(at, p)
				if not C.alive() or C.in_portal_space() or QS.fighting or d == nil or d > 3 then
					at, since = p, os.clock()
				elseif going and os.clock() - since >= CO.STILL then
					still = true
					C.say("Callouts: stood still for %d seconds on the way back: starting the trip over.", CO.STILL)
					C.cancel("stood still")
					return
				end
			end
		end)
		local good, ok, why = pcall(QS.DO.go, { op = "go", at = back, line = "go back" })
		going = false
		if good and ok == true then
			return true
		end
		if (C.died_at or -1) < began and C.alive() and not still then
			C.say("Callouts: couldn't get back to where you were (%s).", tostring(good and why or ok))
			return false
		end
		if not CO.up() then
			return false
		end
		task.sleep(3000)
	end
	return false
end

-- False alarm: called, and never started. The steps wait CO.wait() seconds for it once there (QS.event_wait); behind that,
-- whatever a callout is stuck at: CO.SPARE seconds longer in one place, with nothing of what it's for in sight, ends it
-- too. Then back to where you were, doing what you were. (29 Dec 05:20: Books called, and nobody there to start it.)
CO.WAIT, CO.SPARE, CO.AGAIN = 3, 60, 30
function CO.wait()
	return math.max(1, math.min(30, tonumber(CO.cfg().wait) or CO.WAIT)) * 60
end
-- Whether what the step at hand is for is about: its monster, its body, its person.
function CO.started()
	local QS = require("qscript")
	local st = QS.current_step
	if st == nil or st.op == "portal" or st.op == "recall" or st.op == "go" then
		return false
	end
	for _, n in ipairs({ st.a or false, st.b or false }) do
		if n and (QS.monster_like(n, 120) ~= nil or (st.op ~= "give" and game.world:first({ name_contains = n, within = 60 }) ~= nil)) then
			return true
		end
	end
	return false
end
function CO.watch(r)
	local w = { on = true }
	C.spawn("callout", function()
		local QS, dist = require("qscript"), require("anchor").distance
		local at, since = game.player.position, os.clock()
		while w.on do
			task.sleep(2000)
			local p = game.player.position
			local d = dist(at, p)
			local ok, on = pcall(CO.started)
			if not C.alive() or C.in_portal_space() or d == nil or d > 20 or (ok and on) then
				at, since = p, os.clock()
			elseif w.on and os.clock() - since >= CO.wait() + CO.SPARE then
				w.why = "nothing happened there for " .. QS.time_words(os.clock() - since)
				QS.give_up = w.why
				QS.stop()
				task.sleep(5000)
				if w.on and C.job ~= nil then
					C.drop("the callout was a false alarm")
				end
				return
			end
		end
	end)
	return w
end

function CO.answer(r, why, who)
	local Q, Z, QS = require("quests"), require("lazy"), require("qscript")
	local T = require("tank")
	CO.busy = r.name
	task.sleep(0)
	-- A group's boss: into the caller's fellowship first, while you hunt on; no invite, and nothing's lost.
	if r.group then
		local UB = require("uber")
		local ok, no = false, require("live").off("uber") or UB.lacks(r.daily)
		if no == nil then
			ok, no = UB.join(who, CO.cfg().leave == true)
		end
		if not ok then
			CO.say("%s: not going: %s.", r.name, tostring(no))
			CO.busy = nil
			CO.changed = true
			return
		end
		-- (Each run is a new one, from its first step.)
		require("qscript").start_over("Callout: " .. (r.name or "?"))
	end
	r.last = os.time()
	C.save()
	C.breathe(math.huge)
	-- A loop, quest or task under way: paused where it is, and gone on with after. (Before `began_at`: its stop is ours.)
	local AS = require("aside")
	local held = AS.what()
	if held ~= nil then
		CO.held = held.name
		CO.say("%s: pausing %s for it.", r.name, held.name)
		if not AS.pause(held) then
			CO.say("%s: not going: %s didn't stop in time. Press Resume (or run it again) to carry it on.", r.name, held.name)
			CO.busy, CO.held, CO.changed = nil, nil, true
			return
		end
		CO.up()
	end
	local back = game.player.position
	local was = held ~= nil and "monitoring" or C.tank.mode
	CO.say("%s (%s): going.", r.name, why or "Run It Now")
	CO.owed = was == "hunting" and { at = back, from = os.clock() } or nil
	if was == "hunting" then
		pcall(function() T.ask("bb_do", { what = "monitor" }) end)
		task.sleep(1500)
	end
	local e = Q.find(r.daily or "")
	-- Its own steps; else, when it has an item to collect (or nothing else to go by: no daily, no quest), steps from
	-- the Quest Knowledge Base; else its daily as Lazy Mode does it, or its quest.
	local sc = CO.script(r)
	if sc == nil and (require("where").role(CO.job_key(r), "collect") ~= nil or (e == nil and r.quest == nil)) then
		sc = CO.from_places(r)
	end
	local done, alarm = false, nil
	local began_at = os.clock()
	if r.quest ~= nil and sc == nil then
		QS.job_keys = { CO.job_key(r) }
		done = CO.run_quest(r.quest)
		QS.job_keys = nil
	elseif sc ~= nil then
		QS.fight_all = e ~= nil and Z.fight_for(e) or nil
		-- (Its places: the Quest Knowledge Base's, for its daily or quest, over the steps' own.)
		QS.job_keys = { CO.job_key(r) }
		-- (The body someone else made: a dash for it, no fighting on the way. Back in the way the callout went.)
		QS.dash, QS.dash_back = r.group ~= true, nil
		-- (Every recall and portal it begins with: the Curator lies behind two.)
		local ways = {}
		for _, st in ipairs(sc.steps) do
			if st.op ~= "recall" and st.op ~= "portal" then
				break
			end
			ways[#ways + 1] = st
		end
		if #ways > 0 then
			QS.dash_back = function()
				for _, st in ipairs(ways) do
					local fine, went = pcall(QS.DO[st.op], st)
					if not fine or went == false or QS.stopping or C.cancelled then
						return
					end
				end
			end
		end
		QS.body_run = nil
		for _, st in ipairs(QS.dash and sc.steps or {}) do
			if st.op == "loot" or st.op == "grab" then
				QS.body_run = { item = st.a, since = os.clock() }
				break
			end
		end
		QS.event_wait, QS.no_show = r.group ~= true and CO.wait() or nil, nil
		local w = r.group ~= true and CO.watch(r) or {}
		local since = os.time()
		local good, ok = pcall(QS.run, sc, CO.begin_at(sc))
		w.on = false
		alarm = QS.no_show or w.why
		QS.event_wait, QS.no_show = nil, nil
		QS.dash, QS.dash_back, QS.body_run = false, nil, nil
		QS.job_keys = nil
		QS.fight_all = nil
		done = good and ok == true
		if done and not CO.paid(r, sc, since) then
			done = false
			CO.say("%s: %s gave you nothing, so it isn't marked done.", r.name, tostring(sc.steps[#sc.steps].a))
		end
	elseif e ~= nil then
		Z.start(Q, e)
		task.sleep(2000)
		idle_for(5)
		local now = Q.find(e.key)
		done = now ~= nil and not now.ready
	else
		CO.say("%s: Big Brother doesn't know where to go for it. Select it under Callouts and press Knowledge Base: set who gives it, where to collect its item (or hunt), and who to hand it in to.", r.name)
	end
	-- (Not done, and not stopped by you: another call for it is answered soon, "books npc up" say.)
	if not done and not C.halted(began_at) then
		r.last = os.time() - 600 + CO.AGAIN
	end
	if alarm ~= nil and not done then
		CO.say("%s: false alarm (%s). Back to %s.", r.name, alarm, was == "hunting" and "hunting" or held ~= nil and held.name or "where you were")
	else
		CO.say("%s: %s.", r.name, done and "done" or "not done (see what Big Brother said above)")
	end
	if done then
		CO.done(r, "by Big Brother")
	end
	-- Back where you were, and hunting again (not after Cancel All).
	if C.halted(began_at) then
		if held ~= nil then
			CO.say("cancelled, so %s stays paused where it was.", held.name)
		end
		CO.busy, CO.held, CO.changed = nil, nil, true
		return
	end
	if held ~= nil and (C.died_at or -1) >= began_at and CO.up() then
		pcall(require("death").make_ready)
	end
	if was == "hunting" and (C.died_at or -1) >= began_at and CO.up() and CO.hunt_from_here(back) then
		CO.say("you died on it: hunting on from here.")
		C.wait_for(function() return C.job == nil end, 10)
	else
		CO.go_back(back, done)
	end
	-- (Hunting at that spot, whatever Tank remembers: it had died on the callout, and went back to where it fell.)
	if was == "hunting" and not C.halted(began_at) then
		pcall(T.hunt, true, back)
	end
	if held ~= nil then
		CO.carry_on(held, began_at)
	end
	CO.busy, CO.held, CO.changed = nil, nil, true
end
-- What was paused for a callout, gone on with. (Cancelled on the way back, or out of the world: left paused, and said.)
function CO.carry_on(held, began_at)
	C.wait_for(function() return C.job == nil end, 10)
	if C.halted(began_at) or not C.alive() or not C.in_world() then
		CO.say("%s stays paused where it was.", held.name)
		return
	end
	local on, home = require("aside").resume(held)
	if on then
		CO.say("carrying on with %s.", held.name)
	elseif home ~= nil then
		-- (Its round was over already, and it was on its way back to your hunt.)
		CO.go_back(home, true)
		if not C.halted(began_at) then
			pcall(require("tank").hunt, true, home)
		end
	end
end

-- Done by hand, or by Big Brother: the one who finishes a callout's steps gives you its reward ("Captain Tulmada gives
-- you Pack T'thuun"); and the game's "solved too recently" while one is being answered.
C.on("chat.line", function(e)
	local c = C.S.callouts
	if type(c) ~= "table" or type(c.rules) ~= "table" or e == nil then
		return
	end
	local text = tostring(e.text or "")
	local giver = string.match(text, "^(.-) gives you ")
	if giver ~= nil and giver ~= "" then
		for _, r in ipairs(c.rules) do
			local who = CO.finisher(r)
			if who ~= nil and string.find(string.lower(giver), string.lower(who), 1, true) and
				(r.done_at == nil or os.time() - r.done_at > 60) then
				CO.done(r, giver .. " gave you its reward")
			end
		end
		return
	end
	if CO.busy ~= nil and string.find(text, "You've stamped", 1, true) ~= nil then
		CO.stamped = os.time()
	end
	if CO.busy ~= nil then
		local secs = require("qscript").again_seconds(text)
		if secs ~= nil then
			for _, r in ipairs(c.rules) do
				if r.name == CO.busy and secs > 0 then
					r.wait_until = os.time() + secs
					C.save()
				end
			end
		end
	end
end)

C.on("chat.line", function(e)
	local c = C.S.callouts
	if type(c) ~= "table" or not c.on or e.kind == "tell" then
		return
	end
	local r, channel, said, who = CO.match(e.text)
	if r == nil or require("live").off("callouts") ~= nil then
		return
	end
	-- (Your own words, and talk of a group's boss that calls nobody: "what's the timer on Uber Bellas?")
	if who ~= nil and string.lower(who) == string.lower(tostring(game.player.name or "")) then
		return
	end
	if r.group and (who == nil or not require("uber").recruiting(said)) then
		return
	end
	local no = CO.blocked(r)
	if no ~= nil then
		CO.say("%s heard on %s (\"%s\"), not answered: %s.", r.name, channel, string.sub(said, 1, 60), no)
		return
	end
	CO.busy = r.name
	C.spawn("callout", function() CO.answer(r, "heard on " .. channel, who) end)
end)

return CO
