-- Quest scripts: a quest done step by step, to the dungeon and through it and back to hand in. The scripts are
-- in questdata/scripts.txt, a step a line, so another quest is a few lines there, not code.
--
-- Steps (an NPC's place comes from places.txt when none is given; `@ place` is "0x00BA0231 202.2 -112.0 -24.0",
-- a cell and offset, or "65.3S 42.3W"):
--   talk <NPC> [! <words>] [@ place]     to them, and a word; with `! words`, the script stops there when
--                                        they say those words (a quest giver who sends you elsewhere first)
--   go <place>                           there, fighting what attacks on the way
--   kill <Monster> [x N] [@ place]       there, and Tank hunts it first until N of their corpses lie about
--   loot <Item> [from <Monster or chest>] from a corpse (or chest) nearby: opened, and the item taken
--   collect <Item> x N from <Monster> [@ place]  there, hunting what has that in its name and taking the item from
--                                        their corpses until N are in the pack (kill also goes by part of a name)
--   @giver, in place of an NPC: who gives the quest in your society
--   pickup <Item> [@ place]              lying on the ground: picked up
--   use <Object> [@ place]               used (a pedestal, a lever)
--   useon <Item> > <Object> [@ place]    the item used on it (a key on a door)
--   give <Item> > <NPC> [@ place]        handed to them
--   grab <Item> [from <Monster>] [@ place]  there, and the item taken: lying on the ground, or off the corpse
--                                        (someone else killed the boss; everyone runs in to collect it)
--   search <Item>                        Pyreal's own dungeon patrol (Hunting an area) until it is in sight;
--                                        then picked up. For an item whose place isn't known.
--   portal <name>                        through a portal Big Brother has learned, by its name (the Subway's
--                                        Graveyard portal): for a place travel can't plan a way to
--   have <Item>                          stops the script if it isn't in the pack
--   recall                               /ls, to the lifestone you're attuned to (where you come back to life)
--   recall spell                         the Lifestone Recall spell, to where you linked a lifestone (its own
--                                        place: not /ls)
--   wait <seconds>
-- Items are matched by part of their name ("Letter of Introduction" finds "Radiant Blood Letter of Introduction").
-- the Quest Knowledge Base (where.lua) comes first for every place: where you said someone stands, or an item is collected,
-- or a quest's giver, hand-in, hunt or collect is; then where Big Brother saw them in the game; then the step's own
-- `@ place` and places.txt.
-- Where a script is up to is kept, so it carries on from there; Start Over goes back to its first step.

local C = require("core")
local QS = { status = "", running = nil, changed = true }

local function low(s)
	return string.lower(s or "")
end
local function trim(s)
	return (string.match(s or "", "^%s*(.-)%s*$"))
end

-- The scripts: by name, { name, steps = { { op, a, b, at, n } } }.
local scripts = nil
function QS.parse_place(text)
	text = trim(text)
	local c, x, y, z = string.match(text, "^(0x%x+)%s+(%S+)%s+(%S+)%s+(%S+)$")
	if c == nil then
		c, x, y, z = string.match(text, "^(%d+)%s+(%S+)%s+(%S+)%s+(%S+)$")
	end
	if c ~= nil then
		return { cell = tonumber(c), x = tonumber(x), y = tonumber(y), z = tonumber(z) }
	end
	-- (~ 35.4S 29.3W -6: a spot in the dungeon you'll be in, by map coordinates; see QS.pin.)
	local ns, ew, h = string.match(text, "^~%s*(%S+)%s+(%S+)%s+(%S+)$")
	if ns ~= nil then
		if tonumber(ns) == nil or tonumber(ew) == nil or tonumber(h) == nil then
			return nil
		end
		return { inside = true, ns = tonumber(ns), ew = tonumber(ew), z = tonumber(h) }
	end
	-- (in 100.6 -71.8 1.75: a spot in the dungeon you'll be in, by its own offsets, whichever landblock the server has it in.)
	local lx, ly, lz = string.match(text, "^in%s+([%-%d%.]+)%s+([%-%d%.]+)%s+([%-%d%.]+)$")
	if tonumber(lx) ~= nil and tonumber(ly) ~= nil and tonumber(lz) ~= nil then
		return { inside = true, x = tonumber(lx), y = tonumber(ly), z = tonumber(lz) }
	end
	local list = require("retail").coords_in(text)
	return list[1]
end
-- A step inside a dungeon by coordinates alone (a ~ place, or a recorded route of a dungeon's): its place made one in
-- the dungeon you're in. Answers the step, and whether you still have to go in first.
function QS.pin(s)
	if s == nil then
		return s, false
	end
	local at = s.at ~= nil and s.at.inside and s.at or nil
	local r = s.op == "follow" and require("pack").route(s.a) or nil
	if at == nil and s.round ~= nil and s.round[1] ~= nil and s.round[1].inside then
		at = s.round[1]
	end
	if at == nil and not (r ~= nil and r.inside) then
		return s, false
	end
	local p = game.player.position
	if p == nil or p.cell == nil or p.cell % 0x10000 < 0x100
		or math.floor(p.cell / 0x10000) == require("restock").MARKET and QS.not_market ~= C.arrivals() then
		return s, true
	end
	if at == nil then
		return s, false
	end
	local function put(x)
		if x.x ~= nil then
			return { cell = p.cell, x = x.x, y = x.y, z = x.z, loose = true }
		end
		return require("follow").place(x)
	end
	local place = put(at)
	if place == nil or not place.loose then
		return s, true
	end
	local c = {}
	for k, v in pairs(s) do
		c[k] = v
	end
	if s.at ~= nil then
		c.at = place
	end
	if s.round ~= nil then
		c.round = {}
		for i, x in ipairs(s.round) do
			c.round[i] = x.inside and put(x) or x
		end
	end
	return c, false
end
-- The step before `i` that goes into its dungeon: the last use or portal step with a place of its own outside.
function QS.way_in(sc, i)
	for j = i - 1, 1, -1 do
		local s = sc.steps[j]
		local r = s.op == "follow" and require("pack").route(s.a) or nil
		if s.op == "portal" or r ~= nil and not r.inside or (s.op == "use" or s.op == "go") and s.at ~= nil and not s.at.inside then
			return j
		end
	end
	return nil
end
function QS.parse_step(line)
	-- (use Lever @ place ~~ Go left at the fork: the write-up's own words for it, for Guide Me.)
	local plain, hint = string.match(line, "^(.-)%s+~~%s+(.+)$")
	if plain ~= nil then
		local s = QS.parse_step(plain)
		if s ~= nil then
			s.hint = trim(hint)
		end
		return s
	end
	-- (you <what's yours to do>: words, whatever's in them.)
	local yours = string.match(line, "^%s*you:?%s+(.+)$")
	if yours ~= nil then
		return { op = "you", a = trim(yours), line = "you " .. trim(yours) }
	end
	line = trim(string.gsub(line, "%s+#.*$", ""))
	if line == "" or string.sub(line, 1, 1) == "#" then
		return nil
	end
	local op, rest = string.match(line, "^(%a+)%s*(.*)$")
	if op == nil then
		return nil
	end
	op = low(op)
	-- (try use Shadow Captive: a step that may have nothing to do; what it couldn't do doesn't end the quest.)
	if op == "try" then
		local s = QS.parse_step(rest)
		if s ~= nil then
			s.try, s.line = true, line
		end
		return s
	end
	-- unless <Timer> <step>, unless [Item] <step>: passed over while that quest timer runs, or while you hold the item.
	if op == "unless" then
		local item, line2 = string.match(rest, "^%[([^%]]+)%]%s+(.+)$")
		local flag, line3 = string.match(rest, "^(%S+)%s+(.+)$")
		local s = QS.parse_step(line2 or line3 or "")
		if s ~= nil then
			s.skip_item = item or s.skip_item
			s.skip_flag = item == nil and flag or s.skip_flag
		end
		return s
	end
	local at = nil
	local body, where = string.match(rest, "^(.-)%s+@%s+(.+)$")
	if body ~= nil then
		rest, at = body, QS.parse_place(where)
	end
	local s = { op = op, at = at, line = line }
	if op == "tasks" or op == "seek" or op == "sweep" or op == "round" then
		-- tasks A = Timer; B = Timer @ place | place | place
		s.round = {}
		for w in string.gmatch(where or "", "[^|]+") do
			s.round[#s.round + 1] = QS.parse_place(trim(w))
		end
	end
	if op == "useon" or op == "give" or op == "combine" then
		s.a, s.b = string.match(rest, "^(.-)%s*>%s*(.+)$")
		s.a, s.b = trim(s.a), trim(s.b)
		-- (give Aetherium Oil x1 > Ore: that many of a stack.)
		local a, n = string.match(s.a, "^(.-)%s+x%s*(%d+)$")
		if op == "give" and a ~= nil then
			s.a, s.n = a, tonumber(n)
		end
	elseif op == "loot" or op == "grab" then
		local item, from = string.match(rest, "^(.-)%s+from%s+(.+)$")
		s.a, s.b = trim(item or rest), from and trim(from) or nil
	elseif op == "collect" then
		-- collect <Item> x N from <Monster words>
		local item, n, from = string.match(rest, "^(.-)%s+x%s*(%d+)%s+from%s+(.+)$")
		s.a, s.n, s.b = trim(item or rest), tonumber(n) or 1, trim(from or "")
	elseif op == "pickup" then
		local item, n = string.match(rest, "^(.-)%s+x(%d+)$")
		s.a, s.n = trim(item or rest), tonumber(n)
	elseif op == "kill" then
		local m, n = string.match(rest, "^(.-)%s+x%s*(%d+)$")
		s.a, s.n = trim(m or rest), tonumber(n) or 1
	elseif op == "go" then
		s.at = QS.parse_place(rest)
	elseif op == "wait" then
		s.n = tonumber(rest) or 1
	elseif op == "talk" then
		local who, unless = string.match(rest, "^(.-)%s*!%s*(.+)$")
		s.a, s.unless = trim(who or rest), unless and trim(unless) or nil
	else
		s.a = trim(rest)
	end
	return s
end
local all_made = nil -- QS.all's, with the knowledge base's steps
local ways_of = {}   -- title -> { "Ler Rhan's side", "Isin Dule's side" }
function QS.load(text)
	-- (questdata/made.txt: the quests worked out from the wiki's walkthroughs and the game's data (tools/mkworld.py); one
	-- written by hand comes first.)
	local made = text == nil and files.package("questdata/made.txt") or nil
	text = text or files.package("questdata/scripts.txt") or ""
	local out, cur = {}, nil
	ways_of = {}
	local function read(all, is_made)
	cur = nil
	for line in string.gmatch(all .. "\n", "([^\n]*)\n") do
		-- A line at a time, a fresh slice when this one is used up: read all at once (350 lines and more) it ran
		-- past Pyreal's time budget, and Pyreal stopped Big Brother. (In a handler that can't wait, it can't
		-- yield: the scripts are read at start-up, in a task, so that is never the first read.)
		C.breathe(2)
		local name = string.match(line, "^@@%s*(.-)%s*$")
		if name ~= nil then
			cur = { name = name, steps = {}, made = is_made or nil }
			if not is_made or out[name] == nil then
				out[name] = cur
				-- (Ler Rhan's side, Isin Dule's side: a quest of more than one way, its ways in order.)
				local title, way = string.match(name, "^(.-) / (.+)$")
				if title ~= nil then
					ways_of[title] = ways_of[title] or {}
					ways_of[title][#ways_of[title] + 1] = way
				end
			end
		elseif cur ~= nil and line == "# (part)" then
			-- (Its write-up names more than these steps cover.)
			cur.part = true
		elseif cur ~= nil then
			local s = QS.parse_step(line)
			if s ~= nil then
				cur.steps[#cur.steps + 1] = s
			end
		end
	end
	end
	read(text)
	if made ~= nil then
		read(made, true)
		QS.made_mark = #made
	end
	scripts, all_made = out, nil
	QS.scripts_ready = true
	return out
end
-- A quest done more than one way: its ways, in order (empty for most), and the one it's done by: the one you chose in the
-- Quests tab, else the first. A society's own (Radiant Blood, ...) goes by your society, not by this: nil then.
QS.SOCIETIES = { ["Radiant Blood"] = true, ["Celestial Hand"] = true, ["Eldrytch Web"] = true }
function QS.ways(title)
	scripts = scripts or QS.load()
	return ways_of[title or ""] or {}
end
function QS.way(title)
	local l = QS.ways(title)
	if l[1] == nil or QS.SOCIETIES[l[1]] then
		return nil
	end
	local mine = type(C.S.quest_ways) == "table" and C.S.quest_ways[title] or nil
	for _, w in ipairs(l) do
		if w == mine then
			return w
		end
	end
	return l[1]
end
function QS.set_way(title, way)
	C.S.quest_ways = type(C.S.quest_ways) == "table" and C.S.quest_ways or {}
	C.S.quest_ways[title] = way
	C.save()
	QS.changed = true
end
-- The script for a quest: "Radiant Blood Initiation", or "Investigating the Societies / Radiant Blood" for a
-- quest of more than one way (`way`).
function QS.find(title, way)
	scripts = scripts or QS.load()
	-- (Steps you wrote in the Quest Knowledge Base, or that came with it, over the script's own.)
	local KB = require("kb")
	local made = way ~= nil and KB.script(title .. " / " .. way) or KB.script(title)
	local shipped = way ~= nil and scripts[title .. " / " .. way] or scripts[title]
	if shipped == nil and made == nil then
		local one = QS.way(title)
		if one ~= nil then
			return KB.script(title .. " / " .. one) or scripts[title .. " / " .. one]
		end
	end
	-- (A pack's steps, or the live info's: not over Big Brother's own that work for you.)
	if made ~= nil and (made.yours or shipped == nil or not require("learn").works(shipped.name)) then
		-- (A pack's or the live info's, where there are steps written here too: what theirs leave out, added.)
		if made.lent and shipped ~= nil and not shipped.made then
			if made.full == nil then
				made.full = require("needs").filled(made, shipped)
			end
			return made.full
		end
		return made
	end
	return shipped
end
-- Whether there's a script for a quest of that title (one way or another).
function QS.can(title)
	local all = QS.all()
	if all[title] ~= nil then
		return true
	end
	if QS.many == nil or QS.many_of ~= all then
		QS.many, QS.many_of = {}, all
		for name in pairs(all) do
			local t = string.match(name, "^(.-) / ")
			if t ~= nil then
				QS.many[t] = true
			end
		end
	end
	return QS.many[title] == true
end
-- Whether a script was worked out (made.txt) and has never been run to its end yet: said when it's run, and left out of
-- what runs quests by itself.
function QS.untried(sc)
	return sc ~= nil and sc.made == true and not (type(C.S.so_done) == "table" and C.S.so_done[sc.name])
end
function QS.all()
	scripts = scripts or QS.load()
	if all_made == nil then
		local KB = require("kb")
		local titles = KB.titles()
		all_made = scripts
		if next(titles) ~= nil then
			all_made = {}
			for name, sc in pairs(scripts) do
				all_made[name] = sc
			end
			for title in pairs(titles) do
				all_made[title] = KB.script(title) or all_made[title]
			end
		end
	end
	return all_made
end
local item_has                -- (written further down; used in QS.is_item before it)
local items_of, parts_of = nil, {}
function QS.kb_changed()
	all_made, items_of = nil, nil
end
-- Whether an item is one a script collects or loots (so where you take it by hand is learned too).
function QS.is_item(name)
	if items_of == nil then
		items_of, parts_of = {}, {}
		local function take(steps)
			for _, st in ipairs(steps or {}) do
				if (st.op == "collect" or st.op == "loot" or st.op == "grab" or st.op == "pickup") and st.a ~= nil then
					items_of[low(st.a)] = true
				end
			end
		end
		for _, sc in pairs(QS.all()) do
			take(sc.steps)
		end
		-- (And the callouts' own: the Forgotten One's head is in no script.)
		pcall(function()
			local CO = require("callouts")
			for _, r in ipairs(CO.cfg().rules) do
				local sc = CO.script(r)
				take(sc and sc.steps)
				-- (A callout's item may be part of its name.)
				for _, st in ipairs(sc and sc.steps or {}) do
					if (st.op == "loot" or st.op == "grab") and #(st.a or "") >= 6 then
						parts_of[#parts_of + 1] = st.a
					end
				end
			end
		end)
	end
	if items_of[low(name)] == true then
		return true
	end
	for _, p in ipairs(parts_of) do
		if item_has(name, p) then
			return true
		end
	end
	return false
end

-- What the step is, in words, for the window.
function QS.words(s)
	return s.line
end

local function say(fmt, ...)
	QS.status = string.format(fmt, ...)
	C.info("Quest script: %s", QS.status)
	QS.changed = true
end
local function tell(fmt, ...)
	QS.status = string.format(fmt, ...)
	C.say("Quest script: %s", QS.status)
	QS.changed = true
end


-- Whether `name` has `part` as whole words: "Male Tusker" is in "Male Tusker" and "Corpse of Male Tusker", not in
-- "Female Tusker" (the male tusk step hunted, looted and counted female tuskers).
local function is_letter(ch)
	return ch ~= "" and string.find(ch, "[%w']") ~= nil
end
local function name_has(name, part)
	local n, p = low(tostring(name or "")), low(tostring(part or ""))
	if p == "" then
		return false
	end
	local from = 1
	while true do
		local i, j = string.find(n, p, from, true)
		if i == nil then
			return false
		end
		if not is_letter(string.sub(n, i - 1, i - 1)) and not is_letter(string.sub(n, j + 1, j + 1)) then
			return true
		end
		from = i + 1
	end
end
QS.name_has = name_has
-- The same for an item, which may be someone's: "Forgotten One" is the Forgotten One's Head too.
item_has = function(name, part)
	return name_has(name, part) or name_has(name, tostring(part or "") .. "'s")
end

-- The world and the pack ---------------------------------------------------------------------------

local function first(q)
	local ok, o = pcall(function() return game.world:first(q) end)
	return ok and o or nil
end
-- A monster within `within` that isn't one of your own pets ("Alaric's Elemental" counted as a monster at you, and
-- a step waited on it).
local function foe_near(within)
	local me = low(tostring(game.player.name or "")) .. "'s "
	local ok, list = pcall(function() return game.world:find({ monster = true, sort = "distance", within = within }) end)
	for _, o in ipairs(ok and list or {}) do
		if string.sub(low(tostring(o.name or "")), 1, #me) ~= me then
			return o
		end
	end
	return nil
end
QS.foe_near = foe_near
local function named(name, within)
	return C.person(name, within)
end
-- The same, and about as high as you are: a person of one name can stand at the top of a cliff and at its foot. (Captain
-- Tulmada, Books: the one at the top takes the books, and stands there till someone starts it; the one in the valley, once
-- it's won, gives the reward. 29 Dec 05:08: the first seen from the valley floor, 92 m up, was taken for the second.)
QS.LEVEL = 30
local function level_with(o)
	local p = game.player.position
	return o.position == nil or p == nil or o.position.z == nil or p.z == nil or math.abs(o.position.z - p.z) <= QS.LEVEL
end
local function named_here(name, within)
	return C.person(name, within, level_with)
end
QS.named_here = named_here
-- (`exact`: that name and no other. A tusk or pincer is named exactly: "Sharp Tusker Slave Tusk", the hollow left
-- tusk, has "Tusker Slave Tusk" in it, and Brighteyes gives it back.)
function QS.in_pack(part, exact)
	local p = low(part)
	local like = nil
	for _, it in ipairs(game.inventory.items()) do
		if low(it.name) == p then
			return it
		elseif not exact and like == nil and item_has(it.name, p) then
			like = it
		end
	end
	return like
end
-- An item lying in the world (not in a pack or a corpse) whose name has `part`.
local function lying(part, within)
	local p = low(part)
	local ok, list = pcall(function() return game.world:find({ name_contains = part, sort = "distance", within = within or 80, limit = 10 }) end)
	for _, o in ipairs(ok and list or {}) do
		-- (Nor the monster itself, or its body: "Corpse of The Forgotten One" has the name in it.)
		if item_has(o.name, p) and (o.container == nil or o.container == 0) and o.class ~= "Npc" and o.class ~= "Corpse"
			and o.class ~= "Monster" and o.class ~= "Player" and string.sub(low(o.name), 1, 10) ~= "corpse of " then
			return o
		end
	end
	return nil
end
local function npc_place(name)
	return (require("where").person(name))
end
QS.npc_place = npc_place

-- Walking, and fighting on the way ---------------------------------------------------------------------

local T = function() return require("tank") end
-- Whether to stop and fight on the way: with "fight everything on the way" (qs_fight_all), a monster close
-- enough to be fighting you; else (the default) only once you're hurt, so the quest's low monsters are run past.
local function hurt()
	local h = game.player.health
	return h ~= nil and (h.max or 0) > 0 and h.current < h.max * (tonumber(C.S.qs_hurt) or 60) / 100
end
-- Well enough to stop at a quest's corpse: not hurt (Quests' own line). With Loot above Fight that's all it takes: waiting for
-- full vitals, in a room that keeps filling up, was never. (1 Jan 08:33, Nexus Crawl: Masters dead at your feet, unopened.)
function QS.can_loot()
	if QS.loot_priority() == "loot" and not require("rynth").on() then
		return not hurt()
	end
	return C.vitals_hold(false) == nil
end
-- Hurt counts any monster in casting or bow range (35 m): archers and mages hit from well past 6 m, and the
-- Spectral ones at the Ninja Academy's portal killed you while you stood there.
-- "Fight everything on the way" is chosen per daily (Conquest > Dailies), else Quests' own setting: QS.fight_all,
-- set by Lazy Mode for the daily it runs, is true, false, or nil for Quests' setting. On, a monster close by is
-- fought, and so is one in range while your health is going down (an archer or a mage hitting you).
QS.fight_all = nil
local function fight_all()
	if QS.fight_all ~= nil then
		return QS.fight_all
	end
	return C.S.qs_fight_all == true
end
local was = {}
local function losing()
	local h = game.player.health
	if h == nil or h.current == nil then
		return false
	end
	local now = os.clock()
	while #was > 0 and now - was[1].t > 4 do
		table.remove(was, 1)
	end
	was[#was + 1] = { t = now, v = h.current }
	return h.current < was[1].v
end
-- Crowded, or struck at and getting nowhere: fought, hurt or not (25 Dec 23:03, Tusker Cavern: Goldenback Tuskers all
-- round, every blow at you evaded, health full, so "run past"; but there was nowhere to run, and Tank was held
-- paused while the walk stood there six minutes, then the step was given up). The T_P2 meta's "Crowded" rule
-- (8 of a kind within 6 m) has VTank ghost them and walk on; Big Brother can't walk through them, so it fights.
-- Struck at (a blow, or one you evaded or resisted) in the last QS.STRUCK_FOR seconds, and QS.CROWD monsters within
-- QS.CROWD_AT m, or one there and the walk under QS.STUCK_M m on in the last QS.STUCK_FOR seconds.
QS.CROWD, QS.CROWD_AT, QS.STRUCK_FOR, QS.STUCK_FOR, QS.STUCK_M = 4, 6, 5, 5, 2
local struck_at = -math.huge
local function struck(e)
	if type(e) == "table" and e.side == "taken" then
		struck_at = os.clock()
	end
end
C.on("combat.damage", struck)
C.on("combat.evaded", struck)
C.on("combat.resisted", struck)
-- (A curse does no harm to see, and is the first sign they're after you.)
C.on("chat.line", function(e)
	local t = e.text or ""
	if string.find(t, " cast ", 1, true) ~= nil and string.find(t, " on you", 1, true) ~= nil and string.sub(t, 1, 4) ~= "You " then
		struck_at = os.clock()
	end
end)
function QS.struck_lately()
	return os.clock() - struck_at <= QS.STRUCK_FOR
end
local trail = {}
-- Whether you've got nowhere (under QS.STUCK_M m) in the last QS.STUCK_FOR seconds; sampled as it's asked.
local function stuck()
	local p = game.player.position
	local now = os.clock()
	if p == nil or p.cell == nil then
		return false
	end
	-- (Not asked for a while: a new walk, its own trail.)
	if #trail > 0 and now - trail[#trail].t > 3 then
		trail = {}
	end
	trail[#trail + 1] = { t = now, p = { cell = p.cell, x = p.x, y = p.y, z = p.z } }
	while #trail > 1 and now - trail[2].t >= QS.STUCK_FOR do
		table.remove(trail, 1)
	end
	if now - trail[1].t < QS.STUCK_FOR then
		return false
	end
	return QS.dist(trail[1].p, p) < QS.STUCK_M
end
QS.stuck = stuck
-- (In sight, that is: 2 Jan 02:56, the Empyrean Foundry: Zealots striking through the walls of the rooms beside you. Each time
-- you stood at a lever's door for a moment that was a fight to be had, with nobody Tank could reach, and the levers begun
-- again from the last door.)
local function close_count()
	local ok, list = pcall(function() return game.world:find({ monster = true, within = QS.CROWD_AT }) end)
	local me = low(tostring(game.player.name or "")) .. "'s "
	local n = 0
	for _, o in ipairs(ok and type(list) == "table" and list or {}) do
		if string.sub(low(tostring(o.name or "")), 1, #me) ~= me and QS.in_sight(o) then
			n = n + 1
			break
		end
	end
	return n
end
function QS.crowded()
	-- (Only once something is striking at you: monsters standing about that leave you be are walked past, as before.)
	local blocked = stuck()
	if not QS.struck_lately() then
		return false
	end
	-- (Only when it's actually holding you up: 26 Dec 00:27, a fight with every group met on the way, each until none
	-- was left within 15 m, made a tusk dungeon take forever. Struck at and getting nowhere, with one right by you.)
	return blocked and close_count() >= 1
end
local function attacked()
	local down = losing()
	if fight_all() then
		if first({ monster = true, within = 6 }) ~= nil or (down and first({ monster = true, within = 35 }) ~= nil) then
			return true
		end
	end
	QS.why_attacked = "hurt"
	if hurt() and first({ monster = true, within = 35 }) ~= nil then
		return true
	end
	-- (Grabbing a quest item with Loot first: only being hurt breaks the walk to its corpse.)
	if QS.grabbing then
		return false
	end
	if QS.crowded() then
		QS.why_attacked = "blocked"
		return true
	end
	local why = require("inroad").met()
	if why ~= nil then
		QS.why_attacked = why
		return true
	end
	return false
end
-- Your loot priority for quest scripts, loops and dailies: "loot" (Loot above Fight), "even", or "fight". Loot first
-- unless you choose otherwise: the quest's item is what the step is for.
QS.LOOT_PRI, QS.FIGHT_PRI = 9, 5
function QS.loot_priority()
	local f = tonumber(C.S.qs_fight_pri) or QS.FIGHT_PRI
	local l = tonumber(C.S.qs_loot_pri) or QS.LOOT_PRI
	return l > f and "loot" or l == f and "even" or "fight"
end
QS.attacked = attacked
-- Tank fights what is about, until nothing is left near for a few seconds. One fight at a time: a step that
-- meets one already going waits for it to end.
QS.fighting = false
-- `short`: only the way cleared (blocked on a walk): over once nothing is within QS.CROWD_AT m for a moment, or after
-- QS.SHORT_FIGHT seconds, and the walk goes on; the rest of the group is left behind.
QS.SHORT_FIGHT = 20
local function fight(why, short, reach, no_loot)
	if QS.fighting then
		local began = os.clock()
		while QS.fighting and not QS.stopping and os.clock() - began < 200 do
			task.sleep(1000)
		end
		return
	end
	QS.fighting = true
	say("fighting (%s).", why)
	T().ask("bb_do", { what = "hunt", errand = true })
	local IN = require("inroad")
	local calm, began = nil, os.clock()
	local ND, gleaned, fell = require("needs"), os.clock(), false
	-- (Three minutes; ten while they're still at you: left at three, 1 Jan 07:58, with the Master and a dozen more round you.)
	while not QS.stopping and os.clock() - began < (QS.struck_lately() and 600 or 180) do
		task.sleep(1000)
		-- (One fell that carries what the quest needs: its corpse now, by your loot priority, unless you're hurt; then back to it.)
		if not no_loot and os.clock() - gleaned > 3 then
			gleaned = os.clock()
			if QS.loot_priority() == "loot" and ND.due() then
				fell = true
				break
			end
		end
		if not short and IN.give_ground() then
			T().ask("bb_do", { what = "hunt", errand = true })
			calm = nil
		end
		-- (One carrying the step's item fell, and Loot is above Fight: its corpse first.)
		if QS.carrier ~= nil and QS.loot_priority() == "loot" then
			break
		end
		if short and os.clock() - began >= QS.SHORT_FIGHT then
			break
		end
		-- Over once nothing you can fight is left: none in sight within reach, or Tank idle (26 Dec 00:21, Tusker
		-- Tunnels: monsters behind walls 15 m off kept a "fight" going three minutes with Tank idle, you standing there).
		local st = C.ask_tank()
		local idle = tostring(st and st.state or "") == "Idle"
		local clear = true
		if reach ~= nil then
			clear = IN.near(reach) == nil
		else
			clear = QS.foe_at_hand(short and QS.CROWD_AT or 15) == nil
		end
		if idle or clear then
			calm = calm or os.clock()
			if os.clock() - calm > (short and 1 or 3) then
				if idle then
					IN.pass()
				end
				break
			end
		else
			calm = nil
		end
	end
	-- (Back to the fight this one interrupted, when there is one; it was always switched to monitoring.)
	require("hold").back()
	task.sleep(1000)
	QS.fighting = false
	if not no_loot then
		pcall(ND.glean)
		if fell and not QS.stopping and C.alive() and QS.struck_lately() then
			return fight(why, short, reach)
		end
	end
end
QS.fight = function(why, short, reach) fight(why, short, reach) end
-- To `place`, ending early once `there` says so; a monster that comes at you is fought and the walk taken up
-- again. Answers true, or false and why.
-- A portal, from Big Brother's portal data or in sight, within `within` m of `at` (same landblock, about the same
-- height): the portal's record and how far. Or nil.
QS.PORTAL_KEEP, QS.AROUND = 15, 5
function QS.portal_near(at, within)
	if at == nil or at.cell == nil then
		return nil
	end
	local P = require("portals")
	local b = math.floor(at.cell / 0x10000)
	local best, bd = nil, within or QS.PORTAL_KEEP
	local function consider(name, from)
		if from ~= nil and from.cell ~= nil and math.floor(from.cell / 0x10000) == b and math.abs((from.z or 0) - (at.z or 0)) < 4 then
			local d = math.sqrt((from.x - at.x) ^ 2 + (from.y - at.y) ^ 2)
			if d <= bd then
				best, bd = { name = name, at = from }, d
			end
		end
	end
	for i, k in ipairs(P.list()) do
		if i % 100 == 0 then
			C.breathe(0.5)
		end
		consider(k.name, k.from)
	end
	pcall(function()
		for _, o in ipairs(game.world:find({ class = "Portal", limit = 30 })) do
			consider(o.name, o.position)
		end
	end)
	return best, best and bd or nil
end
-- How near a walk to `at` goes: a place by a portal is stopped short of, QS.PORTAL_KEEP m off. (25 Dec, Tusker
-- Cavern: the Goldenback tusk's hunting spot was the Surface portal's own; the walk's guard stops short only of a
-- portal on the way, not the one it's going to, so every walk there went through it and out of the dungeon.)
function QS.arrive_within(at, plain)
	-- (A dungeon's exit as the spot is a portal, known or not: 26 Dec 00:42, Tusker Honeycombs, its Surface not seen
	-- yet when the walk was planned, so nothing kept you off it, and you walked straight out through it.)
	-- (A spot with a portal near it: hunted around it, not on top of it. A portal takes you the moment you touch it;
	-- 26 Dec 00:51: "it should hunt AROUND the exit, not on top of it or even right next to it.")
	if type(at) == "table" and at.portal then
		return math.max(plain or 8, QS.PORTAL_KEEP + QS.AROUND), { name = "the dungeon's exit", at = at }
	end
	local p, d = QS.portal_near(at, QS.PORTAL_KEEP)
	if p ~= nil then
		return math.max(plain or 8, QS.PORTAL_KEEP + QS.AROUND - (d or 0)), p
	end
	return plain or 8, nil
end
-- A dungeon's exit as a step's spot: marked as a portal, so every walk there stops QS.PORTAL_KEEP m short of it.
function QS.as_portal(spot)
	if spot == nil then
		return nil
	end
	return { cell = spot.cell, x = spot.x, y = spot.y, z = spot.z, portal = true }
end

-- The collect step under way's item and count (collect_at sets it): a walk ends once it's in your pack.
QS.want = nil
function QS.got_it()
	local w = QS.want
	return w ~= nil and QS.held_exact(w.a) >= (w.n or 1)
end
local function walk(place, there, what)
	local V = require("travel")
	-- (A walk of a collect step: done once the item's held; broken off for the corpse of one that carried it.)
	do
		local inner = there
		there = function()
			if QS.got_it() then
				return true
			end
			return inner ~= nil and inner() or false
		end
	end
	-- Never on to a portal by the place: there once QS.PORTAL_KEEP m off it.
	local keep, near_portal = QS.arrive_within(place)
	if near_portal ~= nil then
		local inner = there
		there = function()
			if inner ~= nil and inner() then
				return true
			end
			local p = game.player.position
			return p ~= nil and QS.dist(p, place) <= keep
		end
	end
	-- (Fighting the way in to a hunting ground is as many fights as it takes.)
	local ND = require("needs")
	for _ = 1, require("inroad").on and 400 or 40 do
		if QS.stopping then
			return false, "stopped"
		end
		if there ~= nil and there() then
			return true
		end
		local met = false
		local ran, ok, why, ran_why = false, false, nil, nil
		-- (The walk's own reason kept apart from C.run's answer, which wrote over it: "couldn't walk to Sir Bellas (nil)".)
		ran, ran_why = C.run("quest script: " .. what, function()
			ok, why = V.to(place, function()
				if there ~= nil and there() then
					return true
				end
				if attacked() then
					met = QS.why_attacked or true
					return true
				end
				if QS.carrier ~= nil and QS.want ~= nil and (QS.loot_priority() ~= "fight" or QS.foe_at_hand(10) == nil) then
					return true
				end
				-- (One fell that carries what the quest needs, on the way to wherever: its corpse, then on.)
				if ND.due() then
					met = "corpse"
					return true
				end
				return false
			end)
			return "hold"
		end)
		-- The corpse of one that carried the step's item: taken now, then on with the walk.
		if QS.carrier ~= nil and QS.want ~= nil and not QS.stopping then
			pcall(QS.grab_carrier)
			if QS.got_it() then
				return true
			end
		end
		-- (A restock trip has the character: waited for, and on from the vendor. 31 Dec 09:36: a quest's search for a thing
		-- at four places ended in one second, "busy with the restock trip" at each.)
		if not ran and string.find(tostring(ran_why), "restock trip", 1, true) then
			say("waiting for the restock trip.")
			C.wait_for(function()
				pcall(function() require("idle").progress("restocking") end)
				return C.job == nil or QS.stopping
			end, 1200)
			ran, met = C.job == nil or QS.stopping, "restocked"
		end
		if not ran then
			return false, tostring(ran_why)
		end
		if C.cancelled or QS.stopping then
			return false, "stopped"
		end
		if met == "restocked" then
			-- (Round again.)
		elseif met == "corpse" and not (there ~= nil and there()) then
			pcall(ND.glean)
		elseif met and not (there ~= nil and there()) then
			local IN = require("inroad")
			fight((met == "blocked" and "clearing the way to " or met == "in reach" and "the way in to " or "on the way to ") .. what, met == "blocked",
				met == "in reach" and IN.reach() or met == "a crowd" and 15 or nil)
		elseif there == nil or there() then
			return ok ~= false, why
		elseif not ok then
			return false, tostring(why)
		else
			return true
		end
	end
	return false, "too many fights on the way"
end
QS.walk = walk
-- Up to this object (by its id, within `most` m): the object, or nil when it's gone or out of reach.
function QS.to_object(o, most)
	local id = o.id
	local function get()
		local ok, x = pcall(function() return game.world:get(id) end)
		return ok and x or nil
	end
	local function d()
		local x = get()
		return x ~= nil and (x:distance() or 99) or 99
	end
	if get() == nil then
		return nil
	end
	if d() > most then
		QS.walk(o.position, function() return d() <= most + 2 end, o.name)
		if d() > most and get() ~= nil then
			require("restock").walk_to(function() return id end, function() return d() <= most end, false, "Quest")
		end
	end
	if d() > most then
		return nil
	end
	return get()
end
-- Up to an object by name (within 3 m), from `at` or its place.
QS.SIGHT_WAIT = 10
-- Of two or more of exactly this name about, the one nearest `at` (within 15 m of it); nil when there's no choosing to do.
function QS.one_at(name, at)
	local ok, list = pcall(function() return game.world:find({ name = name, within = 60, sort = "distance", limit = 10 }) end)
	if not ok or type(list) ~= "table" or #list < 2 then
		return nil
	end
	local ST = require("step")
	local a = ST.meters(at)
	local best, bd = nil, 15
	for _, o in ipairs(list) do
		local p = o.position ~= nil and o.name == name and ST.meters(o.position) or nil
		if a ~= nil and p ~= nil then
			local d = math.sqrt((a.x - p.x) ^ 2 + (a.y - p.y) ^ 2)
			if d < bd then
				best, bd = o, d
			end
		end
	end
	return best
end
local function reach(name, at, most)
	most = most or 3
	-- (Several of one name side by side, each with a task of his own: Tou-Tou's Royal Guards. The one at the step's place.)
	local function named(who, within)
		if at ~= nil and at.cell ~= nil then
			local one = QS.one_at(who, at)
			if one ~= nil then
				return one
			end
		end
		return C.person(who, within)
	end
	local near = function()
		local o = named(name, 60)
		return o ~= nil and (o:distance() or 99) <= most
	end
	if near() then
		return named(name, 60)
	end
	local place = at or npc_place(name)
	if place == nil then
		local o = named(name, 200)
		if o == nil then
			return nil, "where " .. name .. " is isn't known"
		end
		place = o.position
	end
	local ok, why = walk(place, near, name)
	if not ok and not near() then
		return nil, why or ("couldn't reach " .. name)
	end
	-- (Just out of a portal, people come into sight over the next seconds.)
	C.wait_for(function() return named(name, 60) ~= nil or QS.stopping or C.cancelled end, QS.SIGHT_WAIT)
	local o = named(name, 60)
	if o == nil then
		return nil, name .. " isn't in sight"
	end
	if (o:distance() or 99) > most then
		require("restock").walk_to(function() return o.id end, function() return (o:distance() or 99) <= most end, false, "Quest")
	end
	return o
end
QS.reach = reach

local heard, listening = {}, false
C.on("chat.line", function(e)
	if listening then
		heard[#heard + 1] = tostring(e.text or "")
	end
end)

-- The steps ------------------------------------------------------------------------------------------

local DO = {}
-- On a callout, one who only turns up once the fight's won, and not for long (Captain Tulmada, Books; 28 Dec 06:23:
-- "it didn't go over and talk to the NPC either"): waited for where he comes, and walked straight to, never by a trip.
QS.NPC_WAIT = 180
local function meet(s)
	local place = s.at or npc_place(s.a)
	local function seen()
		return named_here(s.a, 200)
	end
	local p = game.player.position
	-- (Where one of that name stands far above or below isn't where this one comes.)
	if place ~= nil and place.z ~= nil and p ~= nil and p.z ~= nil and (QS.flat(place) or math.huge) <= QS.LOCAL and math.abs(place.z - p.z) > QS.LEVEL then
		place = nil
	end
	if seen() == nil and place ~= nil and (QS.flat(place) or math.huge) <= QS.LOCAL and QS.flat(place) > 20 then
		QS.go_down_to(place, function() return seen() ~= nil or (QS.flat(place) or 0) <= 15 end, s.a)
	end
	local far = place ~= nil and (QS.flat(place) or math.huge) > QS.LOCAL
	if seen() == nil and not far then
		say("waiting for %s to turn up.", s.a)
		local stop = os.clock() + QS.NPC_WAIT
		while seen() == nil and os.clock() < stop and not QS.stopping and not C.cancelled and C.alive() do
			pcall(function() require("idle").progress("waiting for " .. s.a) end)
			task.sleep(1000)
		end
	end
	-- Straight to him, past what's about (he doesn't stay long), and tried again when the walk is broken off.
	for _ = 1, 4 do
		local o = seen()
		if o == nil then
			break
		end
		local id = o.id
		local function by()
			local ok, x = pcall(function() return game.world:get(id) end)
			return ok and x ~= nil and (x:distance() or 99) <= 3
		end
		if by() then
			return true, far
		end
		if QS.flat(o.position) == nil or QS.flat(o.position) > QS.LOCAL or QS.stopping or C.cancelled or not C.alive() then
			break
		end
		QS.go_down_to(o.position, by, s.a, true)
	end
	return false, far
end
function DO.talk(s)
	if QS.dash then
		local by, far = meet(s)
		if QS.stopping or C.cancelled then
			return false, "stopped"
		end
		-- (Not here, or not to be got to: never a trip out of here to look for him. 29 Dec 05:09: off by Portal Recall and
		-- the Marketplace, 16 minutes' walk planned, for one who had stood in this valley.)
		if not by and not far then
			return false, s.a .. (QS.named_here(s.a, 200) ~= nil and " is here, but couldn't be got to" or " didn't turn up")
		end
	end
	local o, why = reach(s.a, s.at, 3)
	if o == nil then
		return false, why
	end
	require("where").saw(o)
	heard, listening = {}, true
	-- (Asked again when nothing came back: "You're too busy", straight after a cast.)
	for _ = 1, QS.dash and 3 or 1 do
		pawait(act.use(o.id))
		task.sleep(4000)
		local answered = false
		for _, l in ipairs(heard) do
			answered = answered or string.find(l, tostring(o.name or s.a), 1, true) == 1
		end
		if answered or QS.stopping or C.cancelled then
			break
		end
	end
	listening = false
	local said = nil
	for _, l in ipairs(heard) do
		if string.find(l, tostring(o.name or s.a), 1, true) == 1 then
			said = l
		end
	end
	if said ~= nil then
		C.info("%s", string.sub(said, 1, 240))
	end
	if s.unless ~= nil and QS.sent_away(heard, s.unless) then
		QS.sent = s.unless
		return false, s.a .. " sends you to " .. s.unless .. " first"
	end
	return true
end

-- Whether what was heard sends you to `name` first (Ayesha, before Investigating the Societies is done), rather
-- than only mentioning them ("I see that you have aided Jondor Torgren..." once it is). Never when the quest that
-- person gives is already done, nor when the talk moved the quest on (a stamp: "You've stamped ...").
function QS.sent_away(heard, name)
	local ok, done = pcall(function() return require("society").first_done(name) end)
	if ok and done then
		return false
	end
	for _, l in ipairs(heard) do
		if string.find(l, "You've stamped", 1, true) or string.find(l, "gives you", 1, true) then
			return false
		end
	end
	for _, l in ipairs(heard) do
		local i = string.find(l, name, 1, true)
		if i ~= nil then
			local before = string.lower(string.sub(l, math.max(1, i - 60), i - 1))
			if not (string.find(before, "aided", 1, true) or string.find(before, "helped", 1, true)
				or string.find(before, "you have", 1, true) or string.find(before, "you've", 1, true)) then
				return true
			end
		end
	end
	return false
end
function DO.go(s)
	if s.at == nil then
		return false, "no place in: " .. s.line
	end
	return walk(s.at, nil, "there")
end
-- A monster whose name has `part` ("Phalanx" for every Invading ... Phalanx), nearest first; or nil.
local function monster_like(part, within)
	local ok, list = pcall(function() return game.world:find({ name_contains = part, monster = true, sort = "distance", within = within }) end)
	for _, o in ipairs(ok and list or {}) do
		if name_has(o.name, part) then
			return o
		end
	end
	return nil
end
QS.monster_like = monster_like
-- Whether a straight line to `o` is clear (Pyreal's nav.sight; true where it can't tell), looked at once a second.
-- Tank stands its ground and fights only what it sees: one a few metres off behind a wall is not one it fights, and
-- Big Brother counting it as "there" left you standing at the wall, Tank idle, both waiting (3.0.0).
local sight_seen = {}
local function in_sight(o)
	local c = sight_seen[o.id]
	if c ~= nil and os.clock() - c.at < 1 then
		return c.clear
	end
	local ok, clear = pcall(function() return nav.sight(o) end)
	clear = not ok or clear ~= false
	sight_seen[o.id] = { clear = clear, at = os.clock() }
	return clear
end
QS.in_sight = in_sight
-- The nearest monster named `part` within `within` m that you can see from where you stand, or nil.
local function seen_like(part, within)
	local ok, list = pcall(function() return game.world:find({ name_contains = part, monster = true, sort = "distance", within = within }) end)
	for _, o in ipairs(ok and list or {}) do
		if name_has(o.name, part) and in_sight(o) then
			return o
		end
	end
	return nil
end
QS.seen_like = seen_like
-- A monster at you: within `within` m, not one of your pets, and in sight (one behind a wall or on the floor below isn't
-- fighting you, and Tank won't fight it: waited on, the corpses were never opened).
local function foe_at_hand(within)
	local me = low(tostring(game.player.name or "")) .. "'s "
	local ok, list = pcall(function() return game.world:find({ monster = true, sort = "distance", within = within }) end)
	for _, o in ipairs(ok and list or {}) do
		if string.sub(low(tostring(o.name or "")), 1, #me) ~= me and in_sight(o) then
			return o
		end
	end
	return nil
end
QS.foe_at_hand = foe_at_hand
-- Opens a corpse (by its id) and answers its contents once they have come, or nil. One already open (Tank's looting
-- opened it, or you did) is not used again: using an open corpse closes it, and its contents were never seen.
local function open_box(id)
	if game.inventory.open_container ~= id then
		pawait(act.use(id))
		if not C.wait_for(function() return game.inventory.open_container == id or QS.stopping end, 6) or QS.stopping then
			return nil
		end
	end
	task.sleep(700)
	local got, inside = pcall(function() return game.world:find({ container = id }) end)
	return got and inside or {}
end
QS.open_box = open_box
QS.take_from = function(inside, part, most) return QS._take_from(inside, part, most) end
-- Takes `part` items out of an open corpse, `most` of them (all, when not said): how many were taken. None more once the
-- game says the item is on its timer: Sir Bellas's corpse holds eighteen gems and gives one.
QS.timer_at = -100
local function take_from(inside, part, most)
	local n = 0
	for _, it in ipairs(inside or {}) do
		-- (The game said it's on its timer: no more tries, from this corpse or the next.)
		if QS.give_up ~= nil or (most ~= nil and n >= most) then
			break
		end
		if item_has(it.name, part) then
			-- Into a pack with room: one picked up into a full main pack started its quest's timer and never came (25
			-- Dec 23:37, the Liberator tusk). No room anywhere: not picked up at all.
			local dest = require("packroom").dest()
			if dest == false then
				QS.give_up = string.format("every pack is full: the %s wasn't picked up (it would have started its timer and been lost)", tostring(it.name))
				break
			end
			local began = os.clock()
			local took = pawait(items.move(it.id, dest))
			C.wait_for(function() return QS.in_pack(part) ~= nil end, 5)
			if QS.timer_at >= began then
				break
			end
			if took ~= false then
				n = n + 1
			end
		end
	end
	return n
end
QS._take_from = take_from
-- Whether `o` is one Tank fights from here: close and in sight.
local function at_hand(o, within)
	return (o:distance() or 0) <= within and in_sight(o)
end
-- Tank only fights what it can see from where you stand: in a dungeon the monsters a step wants are round corners
-- and down halls, and it stood there. While Tank has had nothing to fight for a few seconds, Big Brother walks you
-- to the nearest one (or, with none known, back to where they spawn, `home`), and hunting takes up again there.
-- In a dungeon: Pyreal's own patrol (Auto-Combat with Hunting an area) roams it and fights what it meets, the way
-- the search step always has. Answers true once on; false and why when it can't be (the server refuses it).
function QS.in_dungeon()
	local p = game.player.position
	if p == nil or p.cell == nil or p.cell % 0x10000 < 0x100 then
		return false
	end
	local ok, b = pcall(function() return require("stalk").is_building(math.floor(p.cell / 0x10000)) end)
	return not (ok and b)
end
-- Whether you're where a step's monsters are: for a spot inside a dungeon, in that dungeon (its landblock). Never
-- hunting the wrong one: Tusker Burrow's female tuskers were taken for the Male Tusker step's.
function QS.in_place(at)
	if at == nil or at.cell == nil or at.cell % 0x10000 < 0x100 then
		return true
	end
	local b = math.floor(at.cell / 0x10000)
	local okb, building = pcall(function() return require("stalk").is_building(b) end)
	if okb and building then
		return true
	end
	local p = game.player.position
	return p ~= nil and p.cell ~= nil and math.floor(p.cell / 0x10000) == b
end
function QS.place_name(at)
	local ok, dg = pcall(function() return require("stalk").dungeon_of(math.floor(at.cell / 0x10000)) end)
	return ok and type(dg) == "table" and dg.name or "the step's dungeon"
end
-- Already inside the dungeon `at` is in (just through its portal): the patrol finds them from here.
function QS.inside_of(at)
	local p = game.player.position
	return at ~= nil and at.cell ~= nil and p ~= nil and p.cell ~= nil and QS.in_dungeon()
		and math.floor(p.cell / 0x10000) == math.floor(at.cell / 0x10000)
end
function QS.patrol_on(why_for, again)
	-- RynthAI as the engine: the patrol is the engine hunting in a dungeon (combat and its dungeon patrol on, with
	-- heals, buffs and looting). One switched on beside it was switched off by the engine at the next pause for an
	-- auto-deposit, and not back: you stood there.
	local R = require("rynth")
	if R.on() then
		local ok, said = R.call("bb_do", { what = "hunt", quest = true })
		if not ok or not R.dunhunt then
			local why = not ok and tostring(said) or tostring(R.dunhunt_said or "its dungeon hunt didn't start")
			C.say("Quest script: RynthAI wouldn't patrol the dungeon (%s).", why)
			return false, why
		end
		if not again then
			C.say("Quest script: RynthAI is patrolling the dungeon for %s.", why_for)
		end
		return true
	end
	local st = nil
	pcall(function() st = automation.state("combat_roam") end)
	if st ~= nil and st.gate == "not_allowed" then
		return false, "this server doesn't allow Pyreal's dungeon patrol (" .. tostring(st.sentence) .. ")"
	end
	-- Tank looks after heals and buffs; Pyreal fights and roams. What was on before goes back after: Pyreal turns
	-- Auto-Heal on with Auto-Combat and leaves it on, which would stop Tank's heals and buffs.
	T().ask("bb_do", { what = "monitor" })
	local PA = require("pyauto")
	if QS.before_patrol == nil then
		QS.before_patrol = PA.snapshot()
	end
	PA.ours.combat, PA.ours.combat_roam, PA.ours.vitals = true, true, true
	-- (automation.set answers { ok, why } rather than failing: a refusal not looked at left you standing there.)
	local why = nil
	for _, key in ipairs({ "combat", "combat_roam" }) do
		local good, r = pcall(function() return automation.set(key, true) end)
		if not good then
			why = tostring(r)
		elseif type(r) == "table" and r.ok == false then
			why = tostring(r.why or "refused")
		end
		if why ~= nil then
			break
		end
	end
	if why ~= nil then
		QS.end_patrol()
		C.say("Quest script: Pyreal wouldn't start its dungeon patrol (%s); Tank hunts instead.", why)
		return false, why
	end
	if not again then
		C.say("Quest script: patrolling the dungeon with Pyreal for %s.", why_for)
	end
	return true
end
-- Whether Pyreal's patrol is still on; when it isn't, why (said once), and Tank hunts instead.
function QS.patrol_check(part)
	local R = require("rynth")
	if R.on() then
		-- Paused while Big Brother moves you (a deposit, a corpse): not off; it starts again after.
		if R.paused then
			return true
		end
		-- (Its dungeon hunt: on while the engine hunts there.)
		if R.mode == "hunting" and not R.dunhunt then
			R.dungeon_hunt()
		end
		return R.dunhunt == true
	end
	local st = nil
	pcall(function() st = automation.state("combat_roam") end)
	if type(st) == "table" and st.on == false then
		C.say("Quest script: Pyreal's dungeon patrol went off (%s); Tank hunts %s instead.", tostring(st.reason or st.sentence or st.state or "no reason given"), part)
		QS.end_patrol()
		T().ask("bb_do", { what = "target", monster = part, on = true })
		T().ask("bb_do", { what = "hunt", quest = true })
		return false
	end
	return true
end
local SEEK_AFTER = 6
-- Metres between two places in the same landblock (a dungeon's), or a great many in different ones.
function QS.dist(a, b)
	if a == nil or b == nil or a.cell == nil or b.cell == nil or math.floor(a.cell / 0x10000) ~= math.floor(b.cell / 0x10000) then
		return math.huge
	end
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + ((a.z or 0) - (b.z or 0)) ^ 2)
end
-- Whether a step's place is a spot inside a dungeon: there the item drops only from the few monsters placed there
-- (Tusker Lodge's 4 male tuskers with tusks stand by its Surface portal; its 53 others carry none), so the step
-- hunts there, not the whole dungeon.
function QS.dungeon_spot(at)
	if at == nil or at.cell == nil or at.cell % 0x10000 < 0x100 then
		return false
	end
	local ok, b = pcall(function() return require("stalk").is_building(math.floor(at.cell / 0x10000)) end)
	return not (ok and b)
end
-- Every spot the monsters an item drops from are placed (questdata/spots.txt, from the game's data), by name: in
-- some dungeons they stand far apart (Tusker Crimsonback's four over 139 m), so the step goes round them all.
local SPOTS = nil
-- Spots you saved yourself (Quests tab, Add a Spot Here): C.S.my_spots[key] = { { cell, x, y, z } }, the same keys.
function QS.my_spots(key)
	C.S.my_spots = C.S.my_spots or {}
	return C.S.my_spots[low(key)] or {}
end
function QS.add_spot(key, p)
	if p == nil or p.cell == nil then
		return false
	end
	C.S.my_spots = C.S.my_spots or {}
	local list = C.S.my_spots[low(key)] or {}
	list[#list + 1] = { cell = p.cell, x = p.x, y = p.y, z = p.z }
	C.S.my_spots[low(key)] = list
	C.save()
	return #list
end
function QS.clear_spots(key)
	C.S.my_spots = C.S.my_spots or {}
	local n = #(C.S.my_spots[low(key)] or {})
	C.S.my_spots[low(key)] = nil
	C.save()
	return n
end
-- The key a step's spots are kept by: "Monster > Item" for a collect step, the monster for a kill.
function QS.spot_key(part, item)
	return item ~= nil and (part .. " > " .. item) or part
end
local function load_spots()
	if SPOTS ~= nil then
		return
	end
	SPOTS = {}
	local ok, text = pcall(function() return files.package("questdata/spots.txt") end)
	for line in string.gmatch(ok and text or "", "[^\n]+") do
		C.breathe(1)
		local name, rest = string.match(line, "^([^#\t][^\t]*)\t(.+)$")
		if name ~= nil then
			local list = {}
			for c, x, y, z in string.gmatch(rest, "(0x%x+) (%S+) (%S+) ([^;%s]+)") do
				list[#list + 1] = { cell = tonumber(c), x = tonumber(x), y = tonumber(y), z = tonumber(z) }
			end
			SPOTS[low(name)] = list
		end
	end
end
-- Where a step's monsters stand: from the game's data (questdata/spots.txt) and your own, in the step's place
-- (its landblock). `known` says whether any were found; with none, the step's own spot.
function QS.spots_for(part, at, item)
	load_spots()
	local out = {}
	local function take(list)
		for _, p in ipairs(list or {}) do
			if at == nil or at.cell == nil or math.floor(p.cell / 0x10000) == math.floor(at.cell / 0x10000) then
				out[#out + 1] = p
			end
		end
	end
	if item ~= nil then
		take(SPOTS[low(part .. " > " .. item)])
		take(QS.my_spots(part .. " > " .. item))
	end
	if #out == 0 then
		take(SPOTS[low(part or "")])
		take(QS.my_spots(part or ""))
	end
	-- (Those neither has: every place known for it, seen in the game or in its data.)
	if #out == 0 and at ~= nil and at.cell ~= nil then
		local W = require("world")
		out = W.places(part, item, W.block(at))
	end
	local known = #out > 0
	if not known and at ~= nil then
		out[1] = at
	end
	return out, known
end
-- Every hunting step of every script, for Where the monsters stand: { { label, key, part, item, at } }, by label. Of the
-- worked-out ones (hundreds: too many for one list, and for Pyreal's window) only `also`'s, the quest picked above it.
function QS.hunt_steps(also)
	local out, seen = {}, {}
	for name, sc in pairs(QS.all()) do
		for _, st in ipairs((not sc.made or name == also) and sc.steps or {}) do
			local part, item = nil, nil
			if st.op == "collect" then
				part, item = st.b, st.a
			elseif st.op == "kill" then
				part = st.a
			end
			if part ~= nil then
				local key = QS.spot_key(part, item)
				if not seen[low(key)] then
					seen[low(key)] = true
					out[#out + 1] = { label = (item and (part .. " for the " .. item) or part) .. "  (" .. name .. ")", key = key, part = part, item = item, at = st.at }
				end
			end
		end
	end
	table.sort(out, function(a, b) return a.label < b.label end)
	return out
end
-- What's known of a step's spots, in words.
function QS.spot_words(h)
	if h == nil then
		return "Pick a step."
	end
	load_spots()
	local data = 0
	for _, p in ipairs(SPOTS[low(h.key)] or {}) do
		if h.at == nil or h.at.cell == nil or math.floor(p.cell / 0x10000) == math.floor(h.at.cell / 0x10000) then
			data = data + 1
		end
	end
	local mine = #QS.my_spots(h.key)
	if data + mine == 0 then
		return "No spots known: Big Brother hunts where the step says, and a dungeon is patrolled. Stand where they spawn and press Add a Spot Here."
	end
	return string.format("%d spot%s from the game's data, %d of yours. Big Brother goes straight there and hunts round them.", data, data == 1 and "" or "s", mine)
end

-- The nearest monster named `part` within `radius` of any of `homes` (a list of spots, or one), or nil.
local function near_home(part, homes, radius)
	if homes ~= nil and homes.cell ~= nil then
		homes = { homes }
	end
	local ok, list = pcall(function() return game.world:find({ name_contains = part, monster = true, sort = "distance", within = 500 }) end)
	for _, o in ipairs(ok and list or {}) do
		if name_has(o.name, part) then
			for _, h in ipairs(homes or {}) do
				if QS.dist(o.position, h) <= radius then
					return o
				end
			end
		end
	end
	return nil
end
QS.near_home = near_home
local function seeker(part, home, radius)
	local busy_at = os.clock()
	-- Spots no walk could get to (no way there): left out of the rounds. (25 Dec 23:10, Tusker Abode: every walk to the
	-- next Tusker Redeemer spot broke off at once, "no_path", so the nearest stayed the same and "on to the next of
	-- its 4" was said every 8 seconds for as long as you let it; each walk counted as something happening.)
	local unreachable = {}
	return function()
		local st = C.ask_tank()
		local state = tostring(st and st.state or "")
		if state == "Fighting" or state == "Bitch slapping" or state == "Looting" or state == "Healing"
			or state == "Dispelling" or state == "Buffing" or state == "Recharging" or foe_at_hand(8) ~= nil then
			busy_at = os.clock()
			return
		end
		if os.clock() - busy_at < SEEK_AFTER or QS.stopping then
			return
		end
		busy_at = os.clock()
		if radius ~= nil and home ~= nil then
			-- Only the ones at their spots; none there, on to the next spot (round them in turn) to wait for them.
			local homes = home.cell ~= nil and { home } or home
			local m = near_home(part, homes, radius)
			if m ~= nil and not at_hand(m, 12) then
				tell((m:distance() or 0) <= 12 and "going round to the %s %d m off, behind a wall, at its spot." or "going to the %s %d m off, at its spot.",
					m.name, math.floor(m:distance() or 0))
				QS.walk(m.position, function() return seen_like(part, 12) ~= nil end, part)
			elseif m == nil then
				-- The spot after the nearest (with one spot, it: back there to wait); spots there's no way to, left out.
				local near_i, near_d = 1, math.huge
				for i, h in ipairs(homes) do
					local d = QS.dist(game.player.position, h)
					if d < near_d then
						near_i, near_d = i, d
					end
				end
				local to_i = nil
				-- (A spot by a portal is reached a way off it: there counts as at it.)
				local at_spot = math.max(10, (QS.arrive_within(homes[near_i])))
				if near_d > at_spot and not unreachable[near_i] then
					to_i = near_i
				else
					for k = 1, #homes do
						local i = (near_i - 1 + k) % #homes + 1
						if not unreachable[i] and (i ~= near_i or near_d > at_spot) then
							to_i = i
							break
						end
					end
				end
				if to_i == nil then
					if near_d <= at_spot then
						-- (At a spot, the only one there's a way to: waiting there.)
						return
					end
					QS.give_up = string.format("there's no way to any of the %s's %d spots from here", part, #homes)
					return
				end
				local to = homes[to_i]
				tell(#homes > 1 and "no %s at this spot: on to the next of its %d." or "back to the spot to wait for the %s.", part, #homes)
				local okw, whyw = QS.walk(to, function() return QS.dist(game.player.position, to) <= 6 or near_home(part, homes, radius) ~= nil end, part)
				if not okw and not QS.stopping and QS.dist(game.player.position, to) > math.max(10, (QS.arrive_within(to))) and near_home(part, homes, radius) == nil then
					unreachable[to_i] = true
					tell("couldn't get to that %s spot (%s); leaving it out.", part, tostring(whyw))
				end
			else
				return
			end
			busy_at = os.clock()
			if not QS.stopping then
				require("hold").back("hunt")
			end
			return
		end
		local m = monster_like(part, 500)
		if m ~= nil and not at_hand(m, 12) then
			tell("Tank has nothing in sight: going to the %s %d m off.", m.name, math.floor(m:distance() or 0))
			QS.walk(m.position, function() return seen_like(part, 12) ~= nil end, part)
		elseif m == nil and home ~= nil and home.cell ~= nil then
			tell("no %s in sight: going to where they spawn.", part)
			QS.walk(home, function() return monster_like(part, 30) ~= nil end, part)
		else
			return
		end
		busy_at = os.clock()
		if not QS.stopping then
			require("hold").back("hunt")
		end
	end
end
QS.seeker = seeker
function DO.kill(s)
	if s.at ~= nil and not QS.inside_of(s.at) then
		local ok, why = QS.walk(s.at, function() return QS.in_place(s.at) and monster_like(s.a, 40) ~= nil end, s.a)
		-- (In the right dungeon, short of the spot: the patrol takes it from here.)
		if not ok and not (QS.in_place(s.at) and (monster_like(s.a, 60) ~= nil or QS.inside_of(s.at))) then
			return false, why
		end
	end
	if s.at ~= nil and not QS.in_place(s.at) then
		local here = "somewhere else"
		pcall(function() here = require("stalk").where() end)
		return false, string.format("not in %s, where the %s are (you're %s); not hunting the wrong place", QS.place_name(s.at), s.a, here)
	end
	local seen, count = {}, 0
	local function corpses()
		local ok, list = pcall(function() return game.world:find({ name_contains = "Corpse of", within = 120 }) end)
		for _, o in ipairs(ok and list or {}) do
			if name_has(o.name, s.a) and not seen[o.id] then
				seen[o.id] = true
				count = count + 1
			end
		end
	end
	-- (Corpses already lying about aren't ours.)
	corpses()
	count = 0
	QS.hunting = true
	-- Where they're placed known (the game's data, or spots you saved): straight round those, as a tusk's. A boss
	-- stands in one place; patrolling the whole dungeon for it was the long way round.
	local kspots, known = QS.spots_for(s.a, s.at)
	local rynth = require("rynth").on() and QS.in_dungeon()
	local patrol = (not known or rynth) and QS.in_dungeon() and QS.patrol_on(s.a) == true
	if known and patrol then
		tell("RynthAI is hunting %s%s, from where they stand.", s.a, s.n > 1 and (" (" .. s.n .. ")") or "")
	elseif known then
		tell("hunting %s%s where they stand (%d spot%s).", s.a, s.n > 1 and (" (" .. s.n .. ")") or "", #kspots, #kspots == 1 and "" or "s")
	elseif not patrol then
		say("hunting %s%s.", s.a, s.n > 1 and (" (" .. s.n .. ")") or "")
	end
	local HO, ended = require("hold"), nil
	local claim = HO.want({ name = s.a, monster = s.a, patrol = patrol })
	local began = os.clock()
	local patrol_looked = nil
	local seek = known and seeker(s.a, kspots, #kspots > 1 and 20 or 30) or seeker(s.a, s.at)
	while not QS.stopping and count < s.n and QS.give_up == nil do
		task.sleep(1000)
		corpses()
		if count < s.n and patrol and os.clock() - (patrol_looked or began) > 10 then
			patrol_looked = os.clock()
			patrol = QS.patrol_check(s.a)
		end
		if count < s.n and not patrol then
			seek()
		end
		if os.clock() - began > 1800 then
			break
		end
		claim.patrol = patrol
		local on, whyoff = HO.keep(claim)
		if not on then
			ended = whyoff
			break
		end
		patrol = claim.patrol
	end
	if patrol then
		QS.end_patrol()
	end
	HO.done(claim)
	task.sleep(1500)
	QS.hunting = false
	if count < s.n then
		if QS.give_up ~= nil then
			return false, string.format("%d of %d %s killed: %s", count, s.n, s.a, QS.give_up)
		end
		return false, string.format("%d of %d %s killed%s", count, s.n, s.a, ended ~= nil and (": " .. ended) or " in half an hour")
	end
	return true
end
-- Hunts monsters whose names have `s.b` where the step says, taking `s.a` from their corpses, until the pack holds
-- `s.n` of it (a stack counts as many). Twenty minutes at most.
local function held(part)
	local n = 0
	local p = low(part)
	for i, it in ipairs(game.inventory.items()) do
		if i % 50 == 0 then
			C.breathe(1)
		end
		if item_has(it.name, p) then
			n = n + (tonumber(it.stack) or 1)
		end
	end
	return n
end
QS.held = held
local function held_exact(name)
	local n = 0
	local p = low(name)
	for i, it in ipairs(game.inventory.items()) do
		if i % 50 == 0 then
			C.breathe(1)
		end
		if low(it.name) == p then
			n = n + (tonumber(it.stack) or 1)
		end
	end
	return n
end
QS.held_exact = held_exact
-- Whether a quest script's items are matched by their exact names (a tusk or a pincer).
function QS.exact_items(name)
	name = tostring(name or "")
	return string.find(name, "^Tusk: ") ~= nil or string.find(name, "^Pincer: ") ~= nil
end
-- Tusks and pincers drop near a dungeon's end, by its exit (its Surface portal): hunted there, the spot taken from
-- Big Brother's portal data, RynthAI's navigation getting there and its dungeon hunt hunting from it. Not known yet:
-- the script's own spot, and looked for again as Big Brother learns the dungeon's portals (it does, as it sees them).
QS.EXIT_AGAIN = 15
function QS.hunts_by_exit()
	local n = tostring(QS.running or "")
	return string.find(n, "^Tusk: ") ~= nil or string.find(n, "^Pincer: ") ~= nil
end
-- Dungeons whose exit put you out of them while hunting by it (by landblock): their exit isn't hunted by again.
QS.bad_exit = {}
function QS.exit_spot(at)
	if at == nil or not QS.inside_of_any(at) or QS.bad_exit[math.floor(at.cell / 0x10000)] then
		return nil
	end
	local e = require("portals").exit_of(at)
	return e and e.spot or nil, e and e.name or nil
end
-- Whether a place is inside a dungeon (an indoor cell).
function QS.inside_of_any(at)
	return at ~= nil and at.cell ~= nil and at.cell % 0x10000 >= 0x100
end

local collect_at, collect_body
-- Where an item came into your pack last time, as the Quest Knowledge Base keeps it (seen, or yours), by its exact name:
-- in the same dungeon as the step's own spot, or nil.
local function learned_spot(item, at)
	local WH = require("where")
	local it = WH.data().items[WH.key(item)]
	if it == nil or at == nil or at.cell == nil then
		return nil
	end
	local spot, by = WH.item_spot(it.name)
	if spot ~= nil and spot.cell ~= nil and math.floor(spot.cell / 0x10000) == math.floor(at.cell / 0x10000) then
		return spot, by
	end
	return nil
end
QS.learned_spot = learned_spot
function DO.collect(s)
	-- The time it's given, learned from its last runs (learn.lua): 20 minutes until it has been done twice.
	local box, why = require("learn").time_box(QS.running)
	if s.at ~= nil and QS.hunts_by_exit() then
		local by = setmetatable({ script_at = s.at, exact = true, box = box }, { __index = s })
		local learned = learned_spot(s.a, s.at)
		local spot, name = QS.exit_spot(s.at)
		spot = QS.as_portal(spot)
		-- Where the ones carrying it stand known (the game's own data, questdata/spots.txt): hunted there, not by the
		-- dungeon's exit. (26 Dec 00:41-00:45, Tusker Honeycombs: by the exit, walked out through its Surface twice;
		-- at the script's own spot, the carrier was killed and the tusk taken in under two minutes.) The exit is kept
		-- for a tusk whose spots aren't known.
		local _, known = QS.spots_for(s.b, s.at, s.a)
		if known then
			spot = nil
			by.script_at = nil
		end
		if learned ~= nil then
			-- (Where it dropped last time, over where it should.)
			by.at = learned
			tell("hunting %s where you got the %s last time.", s.b, s.a)
		elseif spot ~= nil then
			by.at = spot
			tell("hunting %s by the dungeon's %s (Big Brother's portal data), where they drop.", s.b, tostring(name))
		end
		if box < 1200 then
			tell("given %s for it (%s).", require("learn").words(box), why)
		end
		QS.step_spot = by.at or s.at
		return collect_at(by)
	end
	if box < 1200 then
		local learned = learned_spot(s.a, s.at)
		local by = setmetatable({ box = box, at = learned or s.at }, { __index = s })
		tell("given %s for it (%s).", require("learn").words(box), why)
		return collect_at(by)
	end
	local learned = learned_spot(s.a, s.at)
	if learned ~= nil then
		return collect_at(setmetatable({ at = learned }, { __index = s }))
	end
	return collect_at(s)
end
function collect_at(s)
	local held = s.exact and held_exact or held
	if held(s.a) >= s.n then
		return true
	end
	QS.want, QS.carrier = { a = s.a, n = s.n, b = s.b }, nil
	local okc, a, b = pcall(collect_body, s, held)
	QS.want, QS.carrier = nil, nil
	if not okc then
		error(a, 0)
	end
	return a, b
end
function collect_body(s, held)
	local spot = QS.dungeon_spot(s.at)
	local spots = spot and QS.spots_for(s.b, s.at, s.a) or nil
	if spot then
		-- Straight to where the ones with the item stand (fighting whatever comes at you on the way).
		local near = QS.arrive_within(s.at)
		local ok, why = QS.walk(s.at, function() return QS.in_place(s.at) and QS.dist(game.player.position, s.at) <= near end, s.b)
		-- (In the right dungeon, short of the spot: the patrol takes it from here.)
		if not ok and not (QS.in_place(s.at) and (QS.dist(game.player.position, s.at) <= 30 or QS.inside_of(s.at))) then
			if not QS.in_place(s.at) then
				local here = "somewhere else"
				pcall(function() here = require("stalk").where() end)
				return false, string.format("not in %s, where the %s are (you're %s): %s; not hunting the wrong place", QS.place_name(s.at), s.b, here, tostring(why))
			end
			return false, why
		end
	elseif s.at ~= nil and not QS.inside_of(s.at) then
		local ok, why = QS.walk(s.at, function() return QS.in_place(s.at) and monster_like(s.b, 40) ~= nil end, s.b)
		if not ok and not (QS.in_place(s.at) and monster_like(s.b, 60) ~= nil) then
			return false, why
		end
	end
	if s.at ~= nil and not QS.in_place(s.at) then
		local here = "somewhere else"
		pcall(function() here = require("stalk").where() end)
		return false, string.format("not in %s, where the %s are (you're %s); not hunting the wrong place", QS.place_name(s.at), s.b, here)
	end
	-- RynthAI the engine: in the dungeon (you were walked to the spot first, so the ones with it are nearest), its
	-- dungeon hunt takes it from there; Big Brother's own walks round the spots would fight it for the character.
	local rynth = require("rynth").on() and QS.in_dungeon()
	local patrol = (not spot or rynth) and QS.in_dungeon() and QS.patrol_on(s.b) == true
	if spot and patrol then
		tell("RynthAI is hunting %s for %d %s, from where the ones with it spawn.", s.b, s.n, s.a)
	elseif spot then
		tell("hunting %s for %d %s where the ones with it spawn.", s.b, s.n, s.a)
	elseif not patrol then
		tell("hunting %s for %d %s.", s.b, s.n, s.a)
	end
	local HO, ended = require("hold"), nil
	local claim = HO.want({ name = string.format("%d %s", s.n, s.a), monster = s.b, patrol = patrol })
	QS.looked = {}
	local looked, began = QS.looked, os.clock()
	local patrol_looked = nil
	-- (Round its spots, 20 m about each; one spot alone, 30 m about it.)
	local seek = seeker(s.b, spot and spots or s.at, spot and (#spots > 1 and 20 or 30) or nil)
	-- (The step's place changed: its exit learned, or put out by it. The rounds are of the new place's spots.)
	local function reseek()
		spots = spot and QS.spots_for(s.b, s.at, s.a) or nil
		seek = seeker(s.b, spot and spots or s.at, spot and (#spots > 1 and 20 or 30) or nil)
	end
	local exit_checked = os.clock()
	local box = tonumber(s.box) or 1200
	local had = held(s.a)
	while not QS.stopping and held(s.a) < s.n and os.clock() - began < box and QS.give_up == nil do
		task.sleep(1500)
		-- One that carried it just fell (the game says so): its corpse first, by your loot priority.
		if QS.carrier ~= nil and (QS.loot_priority() ~= "fight" or foe_at_hand(12) == nil) then
			pcall(QS.grab_carrier)
			if held(s.a) >= s.n then
				break
			end
		end
		-- The dungeon's exit learned since (Big Brother notes every portal it sees): hunted there from now on.
		if s.script_at ~= nil and os.clock() - exit_checked >= QS.EXIT_AGAIN then
			exit_checked = os.clock()
			local e, ename = QS.exit_spot(s.script_at)
			e = QS.as_portal(e)
			if e ~= nil and not require("portals").same(e, s.at) then
				rawset(s, "at", e)
				QS.step_spot = e
				QS.rewalk = true
				reseek()
				tell("found the dungeon's %s; hunting %s there, where they drop.", tostring(ename), s.b)
			end
		end
		-- The idle watchdog: nothing happening, and not at the spot: walked there again (the patrol off meanwhile).
		if QS.rewalk and s.at ~= nil then
			QS.rewalk = nil
			if patrol then
				QS.end_patrol()
			end
			local near = QS.arrive_within(s.at)
			pcall(QS.walk, s.at, function() return QS.in_place(s.at) and QS.dist(game.player.position, s.at) <= near end, s.b)
			if patrol then
				patrol = QS.patrol_on(s.b, true) == true
			end
		end
		-- Put out of the step's dungeon (a portal walked into, in a fight or a patrol's walk): back in at once, not
		-- after the watchdog's 30 seconds; the second time, its exit is hunted by no more (the script's own spot);
		-- the third, the step is given up, and a loop goes on to its next quest. (25 Dec: in and out of Tusker
		-- Cavern's Surface portal for half an hour.)
		if QS.inside_of_any(s.at) and not QS.in_place(s.at) and not C.in_portal_space() and C.alive() then
			local out = (rawget(s, "thrown") or 0) + 1
			rawset(s, "thrown", out)
			pcall(function() require("telemetry").event("put_out", { script = QS.running, place = QS.place_name(s.at), n = out }) end)
			if out >= 3 then
				if patrol then
					QS.end_patrol()
				end
				return false, string.format("put out of %s %d times (through a portal); given up", QS.place_name(s.at), out)
			end
			local by = QS.portal_near(s.at, 6)
			if out >= 2 and s.script_at ~= nil and not require("portals").same(s.script_at, s.at) then
				QS.bad_exit[math.floor(s.script_at.cell / 0x10000)] = true
				rawset(s, "at", s.script_at)
				QS.step_spot = s.at
				reseek()
				tell("put out of %s again by its %s: hunting %s at the script's own spot instead.", QS.place_name(s.at), by and tostring(by.name) or "portal", s.b)
			else
				tell("put out of %s (a portal, %d of 3); back in, keeping %d m off its portals.", QS.place_name(s.at), out, QS.PORTAL_KEEP)
			end
			if patrol then
				QS.end_patrol()
			end
			local near = QS.arrive_within(s.at)
			local okw = pcall(QS.walk, s.at, function() return QS.in_place(s.at) and QS.dist(game.player.position, s.at) <= near end, s.b)
			if not okw or not QS.in_place(s.at) then
				return false, string.format("couldn't get back into %s", QS.place_name(s.at))
			end
			if patrol then
				patrol = QS.patrol_on(s.b, true) == true
			end
		end
		if patrol and os.clock() - (patrol_looked or began) > 10 then
			patrol_looked = os.clock()
			patrol = QS.patrol_check(s.b)
		end
		if not patrol then
			seek()
		end
		-- Their corpses, each opened once, and the item taken: once the fight about you is over, every one in the area
		-- in one go (nearest first), and only then on with the patrol. (One a pass, it patrolled on a few steps, ran
		-- back for one, patrolled on, ran back for the next...)
		local ok, list = pcall(function() return game.world:find({ name_contains = "Corpse of", sort = "distance", within = 40 }) end)
		local todo = {}
		for _, o in ipairs(ok and list or {}) do
			if not looked[o.id] and name_has(o.name, s.b) then
				todo[#todo + 1] = o
			end
		end
		-- Not while something is still at you: the fight first, the corpses wait (they last). With RynthAI hunting
		-- there's always another monster in sight in a tusker dungeon and it fights on, so: only one right on you
		-- waits the corpses (10 m), and RynthAI is paused while they're opened (its fighting, looting and dungeon
		-- hunt), then started again. (Its Auto-Loot opened them by your loot profile, which has no tusk; and waiting
		-- for no monster within 20 m, Big Brother never looked: the tusk was left.)
		local R = require("rynth")
		local rynth = R.on() and R.mode ~= "stopped"
		-- (Vitals first: RynthAI's fighting isn't paused for a corpse while you're being hurt or a heal is due.)
		-- Your loot priority for quests (Quests tab, Custom loops, Dailies: Fight and Loot, as the Hunting tab's): Loot
		-- above Fight, the item is taken at once, fight or no fight (25 Dec 23:56: "just standing here not looting
		-- waiting for a fight"); level, once nothing is right on you; Fight above, once the fight about you is over.
		local pri = QS.loot_priority()
		local wait_r = pri == "loot" and nil or pri == "even" and (rynth and 6 or 8) or (rynth and 10 or 20)
		local break_r = pri == "loot" and nil or pri == "even" and 4 or (rynth and 5 or 12)
		if #todo > 0 and (wait_r == nil or foe_at_hand(wait_r) == nil) and QS.can_loot() and QS.give_up == nil then
			local paused = false
			if rynth then
				local okp, did = R.call("bb_pause")
				paused = okp == true and did == true
				task.sleep(800)
			elseif patrol then
				-- (The patrol off while the corpses are walked to and opened: it would walk off with you.)
				QS.end_patrol()
				task.sleep(1000)
			end
			for _, o in ipairs(todo) do
				if QS.stopping or held(s.a) >= s.n or QS.give_up ~= nil or (break_r ~= nil and foe_at_hand(break_r) ~= nil) then
					break
				end
				-- This corpse, by its id: by its name it was the nearest of that name every time (all "Corpse of
				-- Tusker Crimsonback"), the one already opened, over and over, and the rest left.
				-- (Loot first: the walk to it isn't broken off for a crowd, only when you're hurt.)
				QS.grabbing = pri == "loot"
				local okb, box = pcall(QS.to_object, o, 2.5)
				QS.grabbing = false
				box = okb and box or nil
				local inside = box ~= nil and open_box(box.id) or nil
				-- Done with only once its contents were seen (a corpse not reached or not opened is tried again).
				if inside ~= nil then
					looked[o.id] = true
					take_from(inside, s.a, math.max(1, s.n - held(s.a)))
					pcall(require("needs").also, o, inside)
				else
					looked[o.id] = (looked[o.id] == nil) and false or true
				end
			end
			if paused then
				-- RynthAI on again: hunting on (and its dungeon hunt), or as it was if the step is done.
				R.call("bb_resume")
			elseif held(s.a) < s.n and not QS.stopping then
				if patrol then
					patrol = QS.patrol_on(s.b, true) == true
				end
				claim.patrol = patrol
				if not patrol then
					HO.back()
				end
			end
		end
		claim.patrol = patrol
		if held(s.a) < s.n then
			local on, whyoff = HO.keep(claim)
			if not on then
				ended = whyoff
				break
			end
			patrol = claim.patrol
		end
	end
	if patrol then
		QS.end_patrol()
	end
	HO.done(claim)
	if held(s.a) < s.n then
		if QS.give_up ~= nil then
			return false, string.format("%d of %d %s: %s", held(s.a), s.n, s.a, QS.give_up)
		end
		return false, string.format("%d of %d %s in %s", held(s.a), s.n, s.a, ended ~= nil and (string.sub(QS.place_name(s.at or game.player.position), 1, 60) .. ": " .. ended) or box >= 1200 and "twenty minutes" or require("learn").words(box))
	end
	-- Where it came into your pack: hunted there first next time (seen; yours stays first).
	if held(s.a) > had then
		local WH = require("where")
		local _, by = WH.item_spot(s.a)
		if by ~= WH.YOU then
			WH.add_item_spot(s.a, game.player.position, WH.SEEN, s.b)
		end
	end
	-- Picked up: its timer starts now. The game's quest timers asked for again, so the loops see it; and the timer
	-- that started just now is learned as this quest's (the pincers' are "Olthoi Hunting 1" to 5, which name no
	-- pincer).
	if QS.running ~= nil then
		QS.learn_flag = { script = QS.running, at = os.time() }
	end
	pcall(function() require("quests").refresh() end)
	return true
end

local loot_step
local took
-- How far off a named corpse is gone to straight (it's in the client's world that far).
QS.LOOT_SIGHT = 300
-- A loot step: RynthAI (hunting) paused while the corpse is reached and opened, and started again after.
-- Where a loot step goes when no corpse is in sight: where the item was taken last time, when that's by the step's place
-- (within 2 map units, about 480 m), else the step's place.
function QS.loot_spot(s)
	local spot = require("where").item_spot(s.a)
	local function nsew(p)
		if p == nil then
			return nil
		end
		if p.ns ~= nil then
			return p.ns, p.ew
		end
		if p.cell == nil or p.x == nil then
			return nil
		end
		local b = math.floor(p.cell / 0x10000)
		return (b % 256 * 192 + p.y) / 240 - 101.95, (math.floor(b / 256) * 192 + p.x) / 240 - 101.95
	end
	local sn, se = nsew(spot)
	local an, ae = nsew(s.at)
	if sn ~= nil and an ~= nil and math.abs(sn - an) <= 2 and math.abs(se - ae) <= 2 then
		return spot
	end
	return s.at
end
-- A callout's body (28 Dec 05:42: "it runs to right in front of the fort and then tries to strafe and fight/heal when it
-- should be running in and looting the body and recalling to MP or /LS ASAP"). The walk to a corpse broke off for a fight
-- whenever you were hurt or hemmed in, up to three minutes at the fort's gate, and the step's guard began another while
-- the corpse was being opened. For a boss someone else killed: Tank is held the whole time (no fighting, no healing, no
-- slide), peace mode (picking up and recalling are quicker in it), straight to the corpse, the item, and out by /mp at
-- once. Nearly dead before it's there: out by /ls, healed, and in again, three times in all.
QS.DASH_LOW, QS.DASH_TRIES, QS.DASH_MOST, QS.DASH_WAIT = 0.25, 3, 90, 8
QS.DASH_ALIVE = 420 -- seconds waited where you land for a dungeon's boss still being killed ("cur going down")
local function health_share()
	local h = game.player.health
	return h ~= nil and (h.max or 0) > 0 and (h.current or 0) / h.max or 1
end
local function healed(share, secs)
	C.wait_for(function() return health_share() >= share or QS.stopping or C.cancelled or not C.alive() end, secs)
end
local function get_out(first_way)
	for _, w in ipairs(first_way == "/ls" and { "/ls", "/mp" } or { "/mp", "/ls" }) do
		if C.cancelled or not C.alive() then
			return false
		end
		if C.recall(function() return C.type(w) end) then
			return true
		end
	end
	return false
end
local dash_run
-- (No stopping to heal on the way in or out. 30 Dec 04:45: on the Forgotten One's, Tank cast Heal Self at every scratch,
-- three seconds standing still each, until they had you.)
local function dash(s)
	T().ask("bb_do", { what = "no_heals", on = true, secs = 240 })
	local good, ok, why = pcall(dash_run, s)
	require("stance").peace_for(0)
	T().ask("bb_do", { what = "no_heals", on = false })
	if not good then
		error(ok, 0)
	end
	return ok, why
end
dash_run = function(s)
	local names = s.b ~= nil and { "Corpse of " .. s.b, s.b } or { "Corpse of" }
	local function corpse()
		for i, n in ipairs(names) do
			local ok, list = pcall(function() return game.world:find({ name_contains = n, sort = "distance", within = QS.LOOT_SIGHT, limit = 10 }) end)
			for _, o in ipairs(ok and list or {}) do
				-- (The boss himself, alive, isn't his corpse.)
				if o.class ~= "Monster" and o.class ~= "Player" and (i == 1 or o.class == "Corpse") then
					return o
				end
			end
		end
		return lying ~= nil and lying(s.a, QS.LOOT_SIGHT) or nil
	end
	local got = function() return QS.in_pack(s.a) ~= nil end
	local why, RS = "no body", require("restock")
	for try = 1, QS.DASH_TRIES do
		if try > 1 then
			-- (Out by /ls: Tank heals you there, then the callout's way back in.)
			T().ask("bb_do", { what = "monitor" })
			say("healing up, then in for %s again (try %d of %d).", s.a, try, QS.DASH_TRIES)
			healed(0.9, 45)
			if QS.stopping or C.cancelled or not C.alive() then
				return false, "stopped"
			end
			if QS.dash_back ~= nil then
				QS.dash_back()
			end
		end
		-- Where you land, before going in: the body in sight, and healed if you're not.
		healed(0.8, 10)
		T().ask("bb_do", { what = "no_heals", on = true, secs = 240 })
		C.wait_for(function() return corpse() ~= nil or QS.stopping or C.cancelled end, QS.DASH_WAIT)
		if QS.stopping or C.cancelled then
			return false, "stopped"
		end
		-- Called while he's still being killed: not run at, but waited for where the portal left you.
		if corpse() == nil and s.b ~= nil and QS.in_dungeon() and QS.monster_like(s.b, QS.LOOT_SIGHT) ~= nil then
			say("%s is still alive: waiting here till he's dead.", s.b)
			T().ask("bb_do", { what = "no_heals", on = false })
			local gone_at, low = nil, false
			C.wait_for(function()
				if QS.monster_like(s.b, QS.LOOT_SIGHT) ~= nil then
					gone_at = nil
				else
					gone_at = gone_at or os.clock()
				end
				low = health_share() < 0.5
				return corpse() ~= nil or low or gone_at ~= nil and os.clock() - gone_at > 10 or QS.stopping or C.cancelled or not C.alive()
			end, QS.DASH_ALIVE)
			if QS.stopping or C.cancelled or not C.alive() then
				return false, C.alive() and "stopped" or "you died waiting for him to be killed"
			elseif corpse() == nil then
				C.run("quest script: out", function()
					get_out("/ls")
					return "hold"
				end)
				return false, low and "you were being killed where you waited, and he was still alive"
					or gone_at ~= nil and "he was gone, and left no body" or "he wasn't dead after " .. QS.time_words(QS.DASH_ALIVE)
			end
			T().ask("bb_do", { what = "no_heals", on = true, secs = 240 })
		end
		local low_out, taken, searched = false, false, nil
		local ran, ran_why = C.run("quest script: dash for " .. s.a, function()
			local began, best, best_at = os.clock(), math.huge, os.clock()
			-- (And left in it: "Stay in combat mode" took the stance back two seconds later.)
			require("stance").peace_for(240)
			pcall(function()
				if (tonumber(game.player.combat_mode) or 1) ~= 1 then
					pawait(combat.set_mode("peace"))
				end
			end)
			local function gone_wrong()
				if QS.stopping or C.cancelled or not C.alive() then
					return true
				elseif health_share() < QS.DASH_LOW then
					low_out = true
					return true
				end
				return os.clock() - began > QS.DASH_MOST
			end
			-- (Whatever goes wrong in there, out it is, below.)
			local fine, err = pcall(function()
			-- To where he lies when his body isn't in sight yet.
			if corpse() == nil then
				local to = QS.loot_spot(s)
				if to ~= nil then
					local ok, w = require("travel").to(to, function() return corpse() ~= nil or gone_wrong() end)
					why = ok == false and tostring(w) or why
				end
				began, best_at = os.clock(), os.clock()
				if to == nil and QS.in_dungeon() then
					-- Nowhere known for it: where he's been seen in here, else room by room till his body's in sight.
					local seen = require("world").places(s.b, nil, math.floor(game.player.position.cell / 0x10000))[1]
					if seen ~= nil then
						require("travel").to(seen, function() return corpse() ~= nil or gone_wrong() end)
					end
					if corpse() == nil and not gone_wrong() then
						say("looking through the dungeon for %s's body.", tostring(s.b or s.a))
						local WY = require("way")
						local found, w = WY.search(function() return corpse() ~= nil end, function()
							return QS.stopping or health_share() < QS.DASH_LOW
						end)
						why = not found and tostring(w) or why
						searched = not found and why or nil
					end
					began, best_at = os.clock(), os.clock()
				end
				if searched == nil then
					C.wait_for(function() return corpse() ~= nil or gone_wrong() end, 15)
				else
					gone_wrong()
				end
			end
			local box = corpse()
			if box == nil then
				why = low_out and "nearly dead before his body was in sight" or searched ~= nil and names[1] .. " wasn't found: " .. searched or "no " .. names[1] .. " in sight there"
			else
				local id = box.id
				local function far()
					local ok, o = pcall(function() return game.world:get(id) end)
					return ok and o ~= nil and (o:distance() or 99) or 99
				end
				-- Straight at it: broken off only when nearly dead with some way still to go, or getting nowhere.
				local function near_or_out()
					local d = far()
					if d <= 2.5 then
						return true
					end
					if d < best - 1 then
						best, best_at = d, os.clock()
					end
					if d > 8 and gone_wrong() then
						return true
					end
					low_out = false
					return os.clock() - best_at > 15 or os.clock() - began > QS.DASH_MOST or QS.stopping or C.cancelled or not C.alive()
				end
				for _ = 1, 3 do
					if far() > 2.5 and not (low_out or os.clock() - best_at > 15) then
						RS.walk_to(function() return id end, near_or_out, false, "Callout", true)
					end
				end
				if far() > 4 then
					why = low_out and "nearly dead on the way to the body" or string.format("couldn't get through to the body (%d m off)", math.floor(far()))
				elseif lying(s.a, 5) ~= nil then
					pawait(items.move(lying(s.a, 5).id))
				else
					for _ = 1, 4 do
						if got() or QS.stopping or C.cancelled or not C.alive() or QS.give_up ~= nil then
							break
						end
						take_from(open_box(id), s.a, 1)
						why = s.a .. " wasn't on his body"
					end
				end
			end
			end)
			if not fine then
				why = tostring(err)
			end
			taken = got()
			-- (Where he lay, for the next time: straight there.)
			if taken then
				pcall(took, s)
			end
			-- Out at once, with it or without.
			if C.alive() and not C.cancelled then
				get_out(low_out and "/ls" or "/mp")
			end
			return "hold"
		end)
		T().ask("bb_do", { what = "monitor" })
		if not ran then
			return false, tostring(ran_why)
		elseif taken or got() then
			-- (Where it was is learned as it's picked up, where.lua: by now you're in the Marketplace.)
			return true
		elseif not C.alive() or C.died_at ~= nil and os.clock() - C.died_at < 60 then
			return false, "you died on the way to it"
		elseif not low_out then
			return false, why
		end
	end
	return false, why
end
QS.dash = false
function DO.loot(s)
	if QS.dash and QS.in_pack(s.a) == nil then
		QS.dashing = true
		local good, ok, why = pcall(dash, s)
		QS.dashing = false
		if not good then
			error(ok, 0)
		end
		return ok, why
	end
	local R = require("rynth")
	local paused = false
	if R.on() and R.mode ~= "stopped" then
		local okp, did = R.call("bb_pause")
		paused = okp == true and did == true
	end
	local ok, a, b = pcall(loot_step, s)
	if paused then
		R.call("bb_resume")
	end
	if ok and a == true then
		took(s)
	end
	if not ok then
		error(a, 0)
	end
	return a, b
end
loot_step = function(s)
	if QS.in_pack(s.a) ~= nil then
		return true
	end
	local from = s.b
	local names = from and { "Corpse of " .. from, from } or nil
	local function a_corpse(within)
		if names ~= nil then
			for _, n in ipairs(names) do
				local o = named(n, within)
				if o ~= nil then
					return o
				end
			end
			return nil
		end
		return first({ name_contains = "Corpse of", sort = "distance", within = within })
	end
	-- The corpse in sight, however far (26 Dec: from the lifestone by Aimaru Fort, Darshmaul's corpse is in the fort
	-- 150 m off; Big Brother walked for the fort gate's coordinates and gave up on the way, though the corpse was
	-- right there to path to): straight to it. Else to where the item was taken last time (the Quest Knowledge Base learns
	-- it, by hand too), else to the step's place.
	local SIGHT = QS.LOOT_SIGHT
	if names ~= nil and s.at ~= nil and a_corpse(SIGHT) == nil then
		local to = QS.loot_spot(s)
		local ok, why = walk(to, function() return a_corpse(SIGHT) ~= nil end, from or s.a)
		if not ok and a_corpse(SIGHT) == nil then
			return false, why
		end
	elseif names == nil and s.at ~= nil and a_corpse(40) == nil then
		local ok, why = walk(s.at, function() return a_corpse(40) ~= nil end, s.a)
		if not ok and a_corpse(60) == nil then
			return false, why
		end
	end
	local reach_r = names ~= nil and SIGHT or 60
	-- Not there yet (still being killed): a while to wait.
	if a_corpse(reach_r) == nil then
		C.wait_for(function() return a_corpse(reach_r) ~= nil or QS.stopping end, tonumber(C.S.qs_corpse_wait) or 30)
	end
	for _ = 1, 6 do
		local box = nil
		if names ~= nil then
			for _, n in ipairs(names) do
				box = box or named(n, reach_r)
			end
		else
			box = first({ name_contains = "Corpse of", sort = "distance", within = 60 })
		end
		if box == nil then
			return false, "no " .. tostring(from or "corpse") .. " nearby to loot " .. s.a .. " from"
		end
		local o, why = reach(box.name, box.position, 2.5)
		if o == nil then
			return false, why
		end
		take_from(open_box(o.id), s.a)
		if QS.in_pack(s.a) ~= nil then
			return true
		end
		if names == nil then
			return false, s.a .. " wasn't on the nearest corpse"
		end
		task.sleep(1000)
	end
	return false, "couldn't take " .. s.a
end
-- An item collected: where it was is seen (the Quest Knowledge Base), unless you set its place yourself.
took = function(s)
	if QS.in_pack(s.a) ~= nil then
		local WH = require("where")
		local _, by = WH.item_spot(s.a)
		if by ~= WH.YOU then
			WH.add_item_spot(s.a, game.player.position, WH.SEEN, s.b)
		end
	end
end
QS.took = took
-- Collecting what someone else killed: there, then the item lying on the ground, else off a corpse.
function DO.grab(s)
	if QS.in_pack(s.a) ~= nil then
		return true
	end
	if QS.dash and s.b ~= nil then
		QS.dashing = true
		local good, ok, why = pcall(dash, s)
		QS.dashing = false
		if not good then
			error(ok, 0)
		end
		return ok, why
	end
	if s.at ~= nil and lying(s.a, 40) == nil then
		local cor = function()
			return lying(s.a, 40) ~= nil or first({ name_contains = s.b and ("Corpse of " .. s.b) or "Corpse of", sort = "distance", within = 40 }) ~= nil
		end
		local ok, why = walk(s.at, cor, s.b or s.a)
		if not ok and not cor() then
			return false, why
		end
	end
	if lying(s.a, 60) ~= nil then
		return DO.pickup({ op = "pickup", a = s.a, line = s.line })
	end
	return DO.loot({ op = "loot", a = s.a, b = s.b, line = s.line })
end
QS.PICK_TRIES = 3
local pick_broken = nil
C.on("chat.line", function(e)
	if string.find(tostring(e.text or ""), "can't be picked up", 1, true) ~= nil then
		pick_broken = os.clock()
	end
end)
function DO.pickup(s)
	-- (pickup Enchanted Decanter x3: till you hold three.)
	local function got()
		return QS.in_pack(s.a) ~= nil and ((s.n or 1) <= 1 or QS.held_exact(s.a) >= s.n)
	end
	if got() then
		return true
	end
	if lying(s.a, 60) == nil and s.at ~= nil then
		local ok, why = walk(s.at, function() local o = lying(s.a, 60); return o ~= nil and (o:distance() or 99) <= 15 end, s.a)
		if not ok and lying(s.a, 60) == nil then
			return false, why
		end
	end
	local o = nil
	C.wait_for(function()
		o = lying(s.a, 80)
		return o ~= nil or QS.stopping
	end, 60)
	if QS.stopping then
		return false, "stopped"
	elseif o == nil then
		return false, s.a .. " isn't lying here (someone may have taken it: it comes back a while later)"
	end
	-- (Into a pack with room; none: not picked up, which would start its timer and lose it.)
	local dest = require("packroom").dest()
	if dest == false then
		return false, "every pack is full: " .. s.a .. " not picked up (it would have started its timer and been lost)"
	end
	-- Right up to it first, by the way there. (1 Jan, the drudges' Hideout: the Bag of Corn Seed, seen through a wall, was picked
	-- up from where he stood, and the game walks you at it in a straight line: into the wall, for 20 seconds, then "can't be picked
	-- up - action cancelled". Each run anew.)
	local why = nil
	for try = 1, QS.PICK_TRIES do
		if try > 1 then
			o = lying(s.a, 80)
			if got() or o == nil or QS.stopping then
				break
			end
			-- (They're at you: a blow or a push breaks a pickup off.)
			if QS.struck_lately() and foe_at_hand(8) ~= nil then
				QS.fight("for room to pick up the " .. s.a, true)
			end
		end
		local by = QS.to_object(o, 1.8)
		-- (On a shelf or a table: as near as it gets.)
		if by == nil and (o:distance() or 99) <= 4 then
			by = o
		end
		if QS.stopping then
			return false, "stopped"
		elseif by == nil then
			why = "couldn't get to the " .. s.a
		else
			why = nil
			local off = nil
			pick_broken = nil
			off = pawait(items.move(o.id, dest))
			C.wait_for(function() return got() or QS.stopping or off == false or pick_broken ~= nil end, 8)
			if not got() then
				C.wait_for(got, 1)
			end
		end
		if got() then
			break
		end
	end
	took(s)
	return got(), why or "couldn't pick up " .. s.a
end
function DO.use(s)
	local o, why = reach(s.a, s.at, 3)
	if o == nil then
		return false, why
	end
	pawait(act.use(o.id))
	task.sleep(2500)
	return true
end
function DO.useon(s)
	local it = QS.in_pack(s.a)
	if it == nil then
		return false, "no " .. s.a .. " in your pack"
	end
	local o, why = reach(s.b, s.at, 3)
	if o == nil then
		return false, why
	end
	local ok, err = pawait(act.use_on(it.id, o.id))
	task.sleep(2000)
	return ok ~= false, tostring(err)
end
-- Two items of yours put together ("combine Torn Strip of Parchment > Torn Strip of Parchment"): of several by one name,
-- each pair till one takes.
function DO.combine(s)
	local function list(part)
		local out = {}
		for _, it in ipairs(game.inventory.items()) do
			if item_has(it.name, part) then
				out[#out + 1] = it.id
			end
		end
		return out
	end
	local function gone(id)
		for _, it in ipairs(game.inventory.items()) do
			if it.id == id then
				return false
			end
		end
		return true
	end
	local why = "you don't have both"
	for _, a in ipairs(list(s.a)) do
		for _, b in ipairs(list(s.b)) do
			if a ~= b and not QS.stopping then
				pawait(act.use_on(a, b))
				if C.wait_for(function() return gone(a) or gone(b) end, 4) then
					return true
				end
				why = "they didn't go together"
			end
		end
	end
	return false, why
end
-- Turn-ins kept for after enlightening (Enlightenment box, "Hold turn-ins for after I enlighten"; off until turned
-- on): handed in at level 1 they pay far more (Conquest's pre-enlightenment checklist). Big Brother keeps these and
-- hands them in itself once you've enlightened; the guide lists the rest to do by hand.
QS.HOLD = { { item = "Darshmaul's Finger", to = "Vovran", at = "33.4S 72.8E" } }
local handing_held = false
function QS.hold_of(item)
	if C.S.enl_hold ~= true or handing_held then
		return nil
	end
	for _, h in ipairs(QS.HOLD) do
		if h.item == item then
			return h
		end
	end
	return nil
end
-- After enlightening: each held turn-in you carry, handed in. Inside a job. Answers how many.
function QS.hand_in_held()
	local n = 0
	for _, h in ipairs(QS.HOLD) do
		if QS.in_pack(h.item, true) ~= nil then
			C.say("Handing in %s at level 1 (held for after enlightening).", h.item)
			handing_held = true
			local ok, why = pcall(DO.give, { a = h.item, b = h.to, at = QS.parse_place(h.at), exact = true })
			handing_held = false
			if ok and why ~= false then
				n = n + 1
			else
				C.say("Couldn't hand in %s: %s.", h.item, tostring(why))
			end
		end
	end
	return n
end

QS.HANDED_WAIT = 6
-- Whether what was heard has this person giving you something.
function QS.paid_by(said, name)
	for _, l in ipairs(said) do
		if string.find(l, tostring(name) .. " gives you ", 1, true) == 1 then
			return true
		end
	end
	return false
end
function DO.give(s)
	local it = QS.in_pack(s.a, s.exact or QS.exact_items(QS.running))
	-- (Just handed over by the last step's person, it comes into your pack a moment after they've said so. 1 Jan 16:54, Fort
	-- Tethana Tug of War: stopped for want of The Queen's Missive in the same second Jin Ghao gave it.)
	if it == nil and not QS.dash then
		C.wait_for(function()
			it = QS.in_pack(s.a, s.exact or QS.exact_items(QS.running))
			return it ~= nil or QS.stopping or C.cancelled
		end, QS.HANDED_WAIT)
	end
	if it == nil then
		return false, "no " .. s.a .. " in your pack"
	end
	-- (Only ever what the step names; never a pack, a focus or what you're wearing, whatever its name.)
	if C.is_pack(it) or (it.wielder ~= nil and it.wielder ~= 0) then
		return false, tostring(it.name) .. " is a pack, a focus or worn: not given"
	end
	if QS.hold_of(s.a) ~= nil then
		C.say("Keeping %s to hand in after you enlighten: at level 1 it pays far more (Hold turn-ins, Enlightenment box).", s.a)
		return true, "held"
	end
	local o, why = reach(s.b, s.at, 3)
	if o == nil then
		return false, why
	end
	require("where").saw(o)
	local before, trips = held(s.a), C.arrivals()
	heard, listening = {}, true
	local ok, err = pawait(items.give(it.id, o.id, s.n))
	task.sleep(3000)
	-- (Looked at, and given back: "You allow Subway to examine your Aetheric Resonator.", and the game answers "refused
	-- (0x04CD)". Some take you somewhere for showing it: a moment for that to begin.)
	local looked = false
	if ok == false and not C.teleporting(trips) then
		for _, l in ipairs(heard) do
			if string.find(l, "^You allow .+ to examine your ") ~= nil then
				C.wait_for(function() return C.teleporting(trips) or QS.stopping or held(s.a) < before or QS.paid_by(heard, o.name or s.b) end, 7)
				looked = true
				break
			end
		end
	end
	listening = false
	for _, l in ipairs(heard) do
		if string.find(l, tostring(o.name or s.b), 1, true) == 1 then
			C.info("%s", string.sub(l, 1, 240))
		end
	end
	-- (It took you somewhere: that's what it was shown for. 1 Jan 08:26, Nexus Crawl: taken for a failure, and the quest
	-- stopped on the other side each time. Through portal space first, so nothing is asked of the game in it.)
	if C.landing(trips) then
		return true
	end
	-- (Looked at, given back, and something else given for it: done. The Ivory Crafter and the Brass Knuckles, Hamud's Demise.)
	if looked and QS.paid_by(heard, o.name or s.b) then
		return true
	end
	-- (Taken and paid for, though the game answers "refused (0x04CD)": it's gone from your pack, so it's handed in.)
	if ok == false then
		local good, still = pcall(function() return game.world:get(it.id) end)
		if good and (still == nil or still.container ~= it.container) and QS.in_pack(s.a, true) == nil then
			return true
		end
		-- (Many retail quests' people "refuse" the item and take it all the same, some out of a stack: fewer now.)
		if C.wait_for(function() return held(s.a) < before end, 3) then
			return true
		end
	end
	return ok ~= false, tostring(err)
end
function DO.have(s)
	return QS.in_pack(s.a) ~= nil, "no " .. s.a .. " in your pack"
end
function DO.recall(s)
	local ok, why = false, nil
	local spell = s ~= nil and string.find(low(s.a or s.line or ""), "spell", 1, true) ~= nil
	C.run(spell and "quest script: Lifestone Recall" or "quest script: recall", function()
		if spell then
			ok, why = require("travel").ls_spell()
		else
			ok, why = C.recall(function() return C.type("/ls") end)
		end
		return "hold"
	end)
	return ok, why
end
-- Through a learned portal by its name: to where it stands (another floor, the Subway), then through it.
local function indoors_to(s)
	return require("world").leads_all(s.a)
end
function DO.portal(s)
	local V = require("travel")
	if string.find(low(s.a), "facility hub", 1, true) and V.hub_gem() ~= nil then
		local there = nil
		local free = C.run("quest script: Facility Hub", function()
			there = V.by_hub_gem()
			return "hold"
		end)
		if free and (there or C.cancelled) then
			return there == true, "cancelled"
		end
	end
	-- (Where it stands on this server: yours, then found; else the step's own.)
	local now = require("world").portal_now(s.a, indoors_to(s), s.at)
	local best = now ~= nil and { name = now.name, from = now.from, to = now.to, min = now.min, max = now.max, unseen = now.by == require("where").YOU or nil } or V.portal_called(s.a)
	-- Not learned yet: where the game's own data puts a portal of that name (places.txt), and Big Brother learns it
	-- once through (25 Dec: the Books callout's Patriarch's Valley portal, by Eastham's Meeting Hall).
	if best == nil then
		local at = s.at ~= nil and s.at.cell ~= nil and s.at or require("places").place(s.a, "\tPortal\t")
		if at ~= nil then
			best = { name = s.a, from = at, unseen = true }
		end
	end
	-- (Its place given, and the one learned is of another name: "Temple" is no "Temple of the Three".)
	if best ~= nil and s.at ~= nil and s.at.cell ~= nil and low(best.name) ~= low(s.a) and low(require("portals").short(best.name)) ~= low(s.a) then
		best = { name = s.a, from = s.at, unseen = true }
	end
	if best == nil then
		return false, "no portal called " .. s.a .. " has been learned yet (take it once, or Scan for Portals where it stands)"
	end
	local ok, why = false, nil
	local ran, busy = C.run("quest script: " .. best.name, function()
		if best.unseen and best.to == nil then
			best.to = require("world").leads(s.a, best.from)
		end
		-- (Scanned, never taken: where it leads is the data's, wherever this server has put it.)
		if not best.unseen and best.to == nil and s.at ~= nil and indoors_to(s) ~= nil then
			best = { name = best.name, from = best.from, to = indoors_to(s), min = best.min, max = best.max }
		end
		ok, why = V.by_portal(best)
		return "hold"
	end)
	if not ran then
		return false, tostring(busy)
	end
	-- (A dungeon that shares the Marketplace's landblock: the Temple at Neftet. In by its own portal, it isn't the Marketplace.)
	local p = game.player.position
	if ok and p ~= nil and p.cell ~= nil and math.floor(p.cell / 0x10000) == require("restock").MARKET then
		QS.not_market = C.arrivals()
	end
	return ok, why
end
-- task <Monster words>[/<other words>...] @ place: a kill task you've been given, hunted at its place until the
-- game says it's done ("You have killed 25 Rynthid Minions! Your task is complete"), counted by the game's own lines,
-- not by corpses: every monster there is fought (a task counts several kinds, as the Rynthid Rare Boss task's
-- Berserkers, Ravagers and Aspects). Done at once if the game already said that task was done since its giver gave it
-- (the talk step just before). No count from the game in QS.TASK_SILENT seconds: given up (the task wasn't given,
-- or on its timer). An hour at most. The script hands it in itself (the Quest Knowledge Base's own hand-in is let go).
QS.TASK_SILENT, QS.TASK_MOST = 600, 3600
local function task_words(a)
	local out = {}
	for w in string.gmatch(string.lower(a or ""), "[^/]+") do
		w = string.gsub(w, "^%s*(.-)%s*$", "%1")
		w = string.gsub(w, "s$", "")
		if w ~= "" then
			out[#out + 1] = w
		end
	end
	return out
end
local function task_named(words, name)
	local n = string.lower(name or "")
	for _, w in ipairs(words) do
		if string.find(n, w, 1, true) then
			return true
		end
	end
	return false
end
QS.task_line = nil
C.on("chat.line", function(e)
	if QS.task_line == nil then
		return
	end
	local t = QS.task_line
	local okZ, Z = pcall(require, "lazy")
	if not okZ or (Z.spoken and Z.spoken(e, e.text or "")) then
		return
	end
	local k, name, all, done = Z.progress(string.gsub(e.text or "", "%s+$", ""))
	if k ~= nil and task_named(t.words, name) then
		t.heard, t.k, t.all, t.name = os.clock(), k, all, name
		t.done = done or (all ~= nil and k >= all)
	end
end)
function DO.task(s)
	local words = task_words(s.a)
	if #words == 0 then
		return false, "no monsters named in: " .. s.line
	end
	local t = { words = words, began = os.clock() }
	QS.task_line = t
	if s.at ~= nil and not QS.inside_of(s.at) then
		local ok, why = QS.walk(s.at, nil, s.a)
		if not ok then
			QS.task_line = nil
			return false, why
		end
	end
	say("hunting here for the kill task (%s) until the game says it's done.", s.a)
	-- (With nothing in sight, round the places they stand here, as a kill step does. It only ever stood where it was.)
	local seek = nil
	if s.at ~= nil then
		local part, spots = nil, {}
		for n in string.gmatch(s.a, "[^,]+") do
			local list, known = QS.spots_for(trim(n), s.at)
			if known and #list > #spots then
				part, spots = trim(n), list
			end
		end
		if part ~= nil then
			seek = QS.seeker(part, spots, #spots > 1 and 20 or 30)
		end
	end
	QS.hunting = true
	local HO = require("hold")
	local claim = HO.want({ name = s.a })
	local why = nil
	while not QS.stopping and QS.give_up == nil and not t.done do
		task.sleep(1000)
		local quiet = os.clock() - (t.heard or t.began)
		if t.heard == nil and quiet >= QS.TASK_SILENT then
			why = string.format("no kill count for %s from the game in %d minutes (the task wasn't given, or it's on its timer)", s.a, math.floor(QS.TASK_SILENT / 60))
			break
		elseif os.clock() - t.began >= QS.TASK_MOST then
			why = string.format("%s: %s of %s after an hour", s.a, tostring(t.k or 0), tostring(t.all or "?"))
			break
		end
		if seek ~= nil then
			seek()
		end
		local on, whyoff = HO.keep(claim)
		if not on then
			why = s.a .. ": " .. whyoff
			break
		end
	end
	QS.task_line = nil
	HO.done(claim)
	QS.hunting = false
	if t.done then
		-- (Handed in by the script's next step, not again by the Quest Knowledge Base.)
		pcall(function()
			local WH = require("where")
			if WH.pending ~= nil and task_named(words, WH.pending.many or WH.pending.monster) then
				WH.pending = nil
			end
		end)
		say("kill task done: %s %s.", tostring(t.k or ""), tostring(t.name or s.a))
		return true
	end
	return false, why or QS.give_up or "stopped"
end
-- tasks <Monster words>[/<other words>...][ = <its timer>]; ... @ place [| place ...]: several kill tasks you've been given,
-- hunted together round the places until the game says each is done, so one trip does them all. One whose timer is still
-- running is left out from the start; one whose kills aren't counted (TASKS_DEAF of them) wasn't given, and is let go. What's
-- done is handed in by the steps after, though another wasn't got done in TASKS_MOST seconds. (29 Dec 12:52.)
QS.TASKS_MOST, QS.TASKS_DEAF, QS.TASKS_ROAM = 7200, 8, 150
function QS.parse_tasks(a)
	local out = {}
	for part in string.gmatch(a or "", "[^;]+") do
		local what, flag = string.match(part, "^(.-)%s*=%s*(%S+)%s*$")
		what = trim(what or part)
		if what ~= "" then
			out[#out + 1] = { a = what, words = task_words(what), flag = flag, deaf = 0 }
		end
	end
	return out
end
-- Whose of the tasks a monster is: the longest words its name has ("Snow Tusker Warriors" isn't the Snow Tuskers').
function QS.task_of(list, name)
	local n = string.gsub(string.lower(name or ""), "henchmen", "henchman")
	local best, len = nil, 0
	for _, t in ipairs(list) do
		for _, w in ipairs(t.words) do
			if #w > len and string.find(n, w, 1, true) then
				best, len = t, #w
			end
		end
	end
	return best
end
QS.tasks_on = nil
C.on("chat.line", function(e)
	local T0 = QS.tasks_on
	if T0 == nil then
		return
	end
	local okZ, Z = pcall(require, "lazy")
	if not okZ or (Z.spoken and Z.spoken(e, e.text or "")) then
		return
	end
	for line in string.gmatch(e.text or "", "[^\r\n]+") do
		local k, name, all, done = Z.progress(string.gsub(line, "%s+$", ""))
		local t = k ~= nil and QS.task_of(T0.list, name) or nil
		if t ~= nil then
			T0.heard = os.clock()
			t.k, t.all, t.deaf = k, all, 0
			if (done or all ~= nil and k >= all) and not t.done then
				t.done = true
				say("kill task done: %d %s.", k, name)
			end
		end
	end
end)
C.on("combat.kill", function(e)
	local T0 = QS.tasks_on
	local t = T0 ~= nil and e.own == true and QS.task_of(T0.list, e.name) or nil
	if t ~= nil and t.k == nil and not t.done then
		t.deaf = t.deaf + 1
	end
end)
local function tasks_left(list)
	local n = {}
	for _, t in ipairs(list) do
		if not t.done and not t.out then
			n[#n + 1] = t.a
		end
	end
	return n
end
function DO.tasks(s)
	local list, left_out = QS.parse_tasks(s.a), {}
	if #list == 0 then
		return false, "no monsters named in: " .. s.line
	end
	local Q = require("quests")
	for _, t in ipairs(list) do
		local wait = t.flag ~= nil and Q.flag_left(t.flag) or nil
		if wait ~= nil and wait > 0 then
			t.out = true
			left_out[#left_out + 1] = t.a
		end
	end
	-- (Done before a death broke the step off: they stay done.)
	local kept = QS.tasks_kept ~= nil and QS.tasks_kept.line == s.line and QS.tasks_kept.done or {}
	for _, t in ipairs(list) do
		if kept[t.a] then
			t.done, t.out = true, nil
		end
	end
	if #left_out == #list and next(kept) == nil then
		return false, "every one of these tasks is on its timer"
	end
	local T0 = { list = list, began = os.clock() }
	QS.tasks_on = T0
	local round = s.round ~= nil and #s.round > 0 and s.round or { s.at }
	local i, bad = 1, {}
	-- One still wanted, in reach and in sight: hunted from here, not walked up to the middle of them.
	local IN = require("inroad")
	local short_of = false
	local function wanted()
		for _, o in ipairs(IN.foes(IN.reach())) do
			local t = QS.task_of(list, o.name)
			if t ~= nil and not t.done and not t.out and in_sight(o) then
				return true
			end
		end
		return false
	end
	-- To the next place there's a way to; false once there's none.
	local function onward(first)
		for _ = 1, #round do
			if QS.stopping or not C.alive() then
				return true
			end
			-- (Stopped short of the last place, at its edge: on to it, not the next.)
			if not first and not short_of then
				i = i % #round + 1
			end
			first, short_of = false, false
			if not bad[i] then
				local ok = QS.walk(round[i], function()
					short_of = wanted()
					return short_of
				end, "the kill tasks")
				short_of = short_of and (QS.flat(round[i]) or 0) > 20
				if ok or (QS.flat(round[i]) or 1e9) <= 40 then
					return true
				end
				bad[i] = not QS.stopping and C.alive() or nil
			end
		end
		return false
	end
	if not onward(true) then
		QS.tasks_on = nil
		return false, "there's no way to where they're hunted"
	end
	say("hunting for %s until the game says each is done.%s", table.concat(tasks_left(list), ", "),
		#left_out > 0 and (" On its timer: " .. table.concat(left_out, ", ") .. ".") or "")
	QS.hunting = true
	local HO = require("hold")
	local claim = HO.want({ name = "the kill tasks" })
	local why, busy_at = nil, os.clock()
	while not QS.stopping and QS.give_up == nil do
		task.sleep(1000)
		for _, t in ipairs(list) do
			if not t.done and not t.out and t.deaf >= QS.TASKS_DEAF then
				t.out = true
				say("%d %s killed and none counted: that task isn't yours just now. Left out.", t.deaf, t.a)
			end
		end
		if #tasks_left(list) == 0 then
			break
		end
		if T0.heard == nil and os.clock() - T0.began >= QS.TASK_SILENT then
			why = string.format("no kill count from the game in %d minutes (the tasks weren't given, or they're on their timers)", math.floor(QS.TASK_SILENT / 60))
			break
		elseif os.clock() - T0.began >= QS.TASKS_MOST then
			why = string.format("not done in %d hours: %s", QS.TASKS_MOST / 3600, table.concat(tasks_left(list), ", "))
			break
		end
		if IN.give_ground() then
			HO.moved(claim)
			HO.back("hunt")
		end
		-- Nothing to do here: to the nearest one still wanted, else on to the next place.
		local st = C.ask_tank()
		local state = tostring(st and st.state or "")
		if state ~= "Idle" and state ~= "Paused" and state ~= "" or foe_at_hand(8) ~= nil then
			busy_at = os.clock()
		elseif os.clock() - busy_at >= SEEK_AFTER then
			local good, near = pcall(function() return game.world:find({ monster = true, within = QS.TASKS_ROAM, sort = "distance" }) end)
			local pick = nil
			for _, o in ipairs(good and near or {}) do
				local t = QS.task_of(list, o.name)
				if t ~= nil and not t.done and not t.out and not T0[o.id] then
					pick = o
					break
				end
			end
			if pick ~= nil then
				-- (Each gone to once: one that can't be got to isn't tried for ever.)
				T0[pick.id] = true
				QS.walk(pick.position, function()
					local d = pick:distance() or 99
					return d <= 12 or d <= IN.reach() and in_sight(pick)
				end, pick.name)
			elseif not onward() then
				why = "there's no way to any of the places they're hunted"
				break
			end
			busy_at = os.clock()
			if not QS.stopping then
				HO.back("hunt")
			end
		end
		local on, whyoff = HO.keep(claim)
		if not on then
			why = whyoff
			break
		end
	end
	QS.tasks_on = nil
	HO.done(claim)
	QS.hunting = false
	local done = 0
	local keep = { line = s.line, done = {} }
	for _, t in ipairs(list) do
		done = done + (t.done and 1 or 0)
		keep.done[t.a] = t.done or nil
	end
	QS.tasks_kept = (QS.fell or QS.stopping or C.cancelled) and keep or nil
	if QS.stopping or done == 0 then
		return false, why or QS.give_up or (QS.stopping and "stopped" or "none of them was yours to do")
	end
	if why ~= nil then
		say("%s. Handing in the %d done.", why, done)
	end
	pcall(function() require("where").pending = nil end)
	return true
end
-- timer <name>[, <name>...]: the game's own timers for this quest (as /myquests names them), so a loop knows when
-- it's ready. Nothing to do when run.
function DO.timer(s)
	return true
end
-- The timers a script names (its timer lines).
function QS.timers_of(sc)
	local out = {}
	for _, st in ipairs(sc and sc.steps or {}) do
		if st.op == "timer" then
			for f in string.gmatch(st.a or "", "[^,%s]+") do
				out[#out + 1] = f
			end
		end
	end
	return out
end
-- clear <Monster words> [@ place]: hunts them until none is left about (a boss fight a whole crowd is in, as the Books
-- event's Falatacot in Patriarch's Valley): done once none has been in sight for CLEAR_GONE seconds after one was;
-- none seen at all in CLEAR_NONE seconds, or half an hour gone, it's given up.
-- The one the step after this talks to, when that's what it does.
local function next_person(s)
	for i, st in ipairs(QS.steps_now or {}) do
		if st.line == s.line then
			local n = QS.steps_now[i + 1]
			return n ~= nil and n.op == "talk" and n.a or nil
		end
	end
	return nil
end
QS.CLEAR_GONE, QS.CLEAR_NONE, QS.CLEAR_MOST, QS.CLEAR_WITHIN = 20, 180, 1800, 120
-- (With one who turns up when it's won: none left for this long and no sign of him, before he's waited for alone.)
QS.CLEAR_THEN = 45
-- How far you are from a place, on the map (map coordinates, or a cell's); nil when either isn't known.
function QS.flat(at)
	local ST = require("step")
	local a, b = ST.meters(at), ST.meters(game.player.position)
	return a ~= nil and b ~= nil and math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) or nil
end
-- To an outdoor spot not far off (QS.LOCAL m), on foot alone: Pyreal's walk (it takes the drops your setting allows), and
-- where it has no way down, off the ledge toward it. Never a trip: with no way planned, that one recalled out of the
-- valley. Answers whether you're there.
QS.LOCAL = 600
-- What strikes at you on the way is fought, and the way gone on with. (29 Dec 05:20, Books: monsters on him from the drop
-- down, and nothing done about them.)
QS.FOE_ON_YOU = 15
local function on_you()
	return QS.struck_lately() and QS.foe_at_hand(QS.FOE_ON_YOU) ~= nil
end
function QS.go_down_to(at, reached, what, run_past)
	local ok, why, hit = nil, nil, false
	for round = 1, 6 do
		hit = false
		ok, why = QS.down_once(at, function()
			hit = hit or (not run_past and round < 6 and not reached() and on_you())
			return hit or reached()
		end, what)
		if not hit or reached() or QS.stopping or C.cancelled or not C.alive() then
			break
		end
		fight("monsters on you on the way")
		if QS.stopping or C.cancelled or not C.alive() then
			break
		end
	end
	return ok and reached(), why
end
function QS.down_once(at, there, what)
	local why = nil
	local ran = C.run("quest script: " .. tostring(what), function()
		for _ = 1, 4 do
			if there() or QS.stopping or C.cancelled or not C.alive() then
				break
			end
			local ok, w = require("restock").walk_to(function() return at end, there, false, "Quest", true)
			why = w
			if ok or there() or QS.stopping or C.cancelled or not C.alive() then
				break
			end
			if not require("step").leap_toward(at, there) then
				why = "no way down to it from here"
			end
		end
		return "hold"
	end)
	return ran and there(), why
end
function DO.clear(s)
	-- (28 Dec 06:19: "already in place" was asked by QS.in_place, which is about dungeons and says yes to any spot given by
	-- map coordinates: the walk down never began, and you stood at the drop until you jumped yourself.)
	local function one_near()
		local o = monster_like(s.a, 40)
		local p = game.player.position
		if o == nil then
			return false
		end
		-- (Seen from the top of the cliff isn't near.)
		return o.position == nil or p == nil or o.position.z == nil or p.z == nil or math.abs(o.position.z - p.z) < 15
	end
	local d = s.at ~= nil and QS.flat(s.at) or nil
	if s.at ~= nil and QS.dungeon_spot(s.at) then
		if not QS.in_place(s.at) then
			local ok, why = QS.walk(s.at, function() return monster_like(s.a, 60) ~= nil end, s.a)
			if not ok and monster_like(s.a, 60) == nil then
				return false, why
			end
		end
	elseif d ~= nil and d > 20 and not one_near() then
		local function there()
			return one_near() or (QS.flat(s.at) or 0) <= 20
		end
		local ok, why
		if d <= QS.LOCAL then
			ok, why = QS.go_down_to(s.at, there, s.a)
		else
			ok, why = QS.walk(s.at, there, s.a)
		end
		if not ok and not there() then
			return false, why
		end
	end
	say("fighting the %s until none is left.", s.a)
	QS.hunting = true
	local HO = require("hold")
	local claim = HO.want({ name = s.a, monster = s.a, close = true })
	local began, last = os.clock(), nil
	local done, why = false, nil
	-- (How long none of them may be here: a callout's false alarm time, when it's one. Said, and no stall to the watchdog.)
	local none = tonumber(QS.event_wait) or QS.CLEAR_NONE
	if QS.event_wait ~= nil and monster_like(s.a, QS.CLEAR_WITHIN) == nil then
		C.info("Not started yet: fighting what's here, and waiting up to %s for it.", QS.time_words(none))
	end
	while not QS.stopping and QS.give_up == nil do
		local foe = monster_like(s.a, QS.CLEAR_WITHIN)
		if foe ~= nil then
			last = os.clock()
		elseif last == nil then
			pcall(function() require("idle").progress("waiting for " .. s.a) end)
		end
		-- (He's here, and none of them are: won. No waiting it out; he doesn't stay long.)
		local who = foe == nil and next_person(s) or nil
		if who ~= nil and named_here(who, 200) ~= nil then
			done = true
			break
		end
		if last ~= nil and os.clock() - last >= (next_person(s) ~= nil and QS.CLEAR_THEN or QS.CLEAR_GONE) then
			done = true
			break
		elseif last == nil and os.clock() - began >= none then
			why = string.format("no %s here in %s", s.a, QS.time_words(none))
			QS.no_show = why
			break
		elseif os.clock() - began >= QS.CLEAR_MOST then
			why = string.format("%s still about after half an hour", s.a)
			break
		end
		local on, whyoff = HO.keep(claim)
		if not on then
			why = whyoff
			break
		end
		task.sleep(1000)
	end
	HO.done(claim)
	QS.hunting = false
	if done then
		say("none of the %s left.", s.a)
		return true
	end
	return false, why or QS.give_up or "stopped"
end
function DO.wait(s)
	task.sleep(s.n * 1000)
	return true
end
-- Pyreal's dungeon patrol until the item is in sight.
function DO.search(s)
	if QS.in_pack(s.a) ~= nil then
		return true
	end
	if lying(s.a, 80) == nil then
		local on, why = QS.patrol_on(s.a)
		if not on then
			return false, why
		end
		local HO, began = require("hold"), os.clock()
		local claim = HO.want({ name = "the search for " .. s.a, patrol = true })
		QS.hunting = true
		local whyoff = nil
		while lying(s.a, 80) == nil and not QS.stopping and QS.give_up == nil and os.clock() - began < 1800 do
			task.sleep(1000)
			on, whyoff = HO.keep(claim)
			if not on then
				break
			end
		end
		if claim.patrol then
			QS.end_patrol()
		end
		HO.done(claim)
		QS.hunting = false
		if not on and lying(s.a, 80) == nil then
			return false, whyoff
		end
		task.sleep(1500)
	end
	if lying(s.a, 80) == nil then
		return false, s.a .. " wasn't found"
	end
	return DO.pickup({ a = s.a })
end
-- A hunting step whose place can't be got to: another place its monsters are known to be, twice at most, before it's
-- given up on. Not for one that got there and was stopped by you, a death, a timer or a full pack.
QS.OTHERS = 2
-- Landblocks no way led to this session.
QS.shut = {}
local NO_WAY = { "no way", "couldn't get into", "couldn't get to", "could not get to", "couldn't find the portal", "^not in ", "no portal into",
	"which room", "isn't in any room", "drop, more than", "could not walk there" }
function QS.no_way(why)
	why = tostring(why or "")
	for _, w in ipairs(NO_WAY) do
		if string.find(why, w) ~= nil then
			return true
		end
	end
	return false
end
for _, op in ipairs({ "kill", "collect", "task" }) do
	local plain = DO[op]
	DO[op] = function(s)
		local V, W0 = require("travel"), require("world")
		local function go(st, without, n)
			-- (Whether there's another place to hunt them, once this one can't be got to.)
			local more = {}
			for b in pairs(without) do
				more[b] = true
			end
			if st.at ~= nil and st.at.cell ~= nil then
				more[W0.block(st.at)] = true
			end
			local was = V.others
			V.others = n < QS.OTHERS and st.at ~= nil and st.at.cell ~= nil and QS.best_place(st, more) ~= nil
			local good, a, b = pcall(plain, st)
			V.others = was
			if not good then
				error(a, 0)
			end
			if not a and st.at ~= nil and st.at.cell ~= nil and not QS.stopping and C.alive() and QS.no_way(b) then
				QS.shut[W0.block(st.at)] = true
			end
			return a, b
		end
		-- (A place no way led to earlier this session: the other one first.)
		if s.at ~= nil and s.at.cell ~= nil and QS.shut[W0.block(s.at)] then
			local at = QS.best_place(s, QS.shut)
			if at ~= nil then
				tell("no way was found to %s earlier; going where else they're known to be: %s.", require("stalk").where(s.at), require("stalk").where(at))
				s = setmetatable({ at = at }, { __index = s })
				QS.step_spot = at
			end
		end
		local ok, why = go(s, {}, 0)
		local without, tried, first_why = {}, 0, why
		while not ok and not QS.stopping and C.alive() and tried < QS.OTHERS and s.at ~= nil and s.at.cell ~= nil and QS.no_way(why) do
			tried = tried + 1
			local W = require("world")
			without[W.block(s.at)] = true
			local at = QS.best_place(s, without)
			if at == nil then
				break
			end
			tell("%s; trying another place they're known to be: %s.", tostring(why), require("stalk").where(at))
			local s2 = {}
			for _, k in ipairs({ "op", "a", "b", "n", "line", "part" }) do
				s2[k] = s[k]
			end
			for k, v in pairs(s) do
				s2[k] = v
			end
			s2.at, s2.script_at = at, nil
			QS.give_up, QS.step_spot = nil, at
			s = s2
			ok, why = go(s2, without, tried)
		end
		if not ok and tried > 0 and why ~= first_why then
			return false, string.format("%s (and elsewhere: %s)", tostring(first_why), tostring(why))
		end
		return ok, why
	end
end
QS.DO = DO

-- Running --------------------------------------------------------------------------------------------

local function at_of(name)
	C.S.qs_at = C.S.qs_at or {}
	-- (Worked-out steps written anew by an update: step 4 of the old ones is some other step of the new, so those begin
	-- again.)
	if QS.made_mark ~= nil and C.loaded and C.S.made_mark ~= QS.made_mark then
		for n in pairs(C.S.qs_at) do
			if scripts ~= nil and scripts[n] ~= nil and scripts[n].made then
				C.S.qs_at[n] = nil
			end
		end
		C.S.made_mark = QS.made_mark
		C.save()
	end
	return tonumber(C.S.qs_at[name]) or 1
end
local function set_at(name, i)
	C.S.qs_at = C.S.qs_at or {}
	C.S.qs_at[name] = i
	C.save()
end
function QS.step_of(name)
	return at_of(name)
end
function QS.start_over(name)
	QS.shut = {}
	set_at(name, 1)
	QS.changed = true
end

-- Runs a script from where it was left. In a task. Answers true once every step is done.
-- "@giver" in a step: who gives the quest being run in your society (Drocogst for the Radiant Blood's Collect Gear
-- Knight Parts), from the quest list's "A (CH) B (EW) C (RB)".
local function giver_of(title)
	local ok, who = pcall(function()
		local SO, RQ = require("society"), require("retail")
		local s = SO.mine() or SO.called(C.S.so_join or C.S.so_society or "")
		for _, q in ipairs(RQ.list or {}) do
			if q.title == title then
				return s and SO.giver(q, s) or nil
			end
		end
		return nil
	end)
	return ok and who or nil
end
local function resolve(sc, s)
	if s.a ~= "@giver" and s.b ~= "@giver" then
		return s
	end
	local who = giver_of(string.match(sc.name, "^(.-) / ") or sc.name)
	if who == nil then
		return nil, "who gives " .. sc.name .. " in your society isn't known (join one first)"
	end
	local r = {}
	for k, v in pairs(s) do
		r[k] = v
	end
	if r.a == "@giver" then
		r.a = who
	end
	if r.b == "@giver" then
		r.b = who
	end
	r.line = string.gsub(r.line, "@giver", who)
	return r
end
QS.resolve = resolve

-- A step with the Quest Knowledge Base's places (where.lua): the quest's own roles first (`keys`: the job's, then the
-- quest's), then where its NPC or item is known by name (yours, then seen), then the step's own `@ place`.
--   giver: the script's first talk step goes to them; turnin: its last give step; collect: its loot, pickup and
--   grab steps (of the role's item, or every one when it names none); hunt: its kill and collect steps.
local function copy(s)
	local r = {}
	for k, v in pairs(s) do
		r[k] = v
	end
	return r
end
function QS.namesakes(sc, s)
	local function who(st)
		return st.op == "talk" and st.a or st.op == "give" and st.b or nil
	end
	local name, at = who(s), s.at
	if name == nil or at == nil or at.cell == nil then
		return false
	end
	for _, st in ipairs(sc.steps or {}) do
		local o = st.at
		if who(st) == name and o ~= nil and o.cell ~= nil and (o.cell ~= at.cell or o.x ~= at.x or o.y ~= at.y) then
			return true
		end
	end
	return false
end
QS.resolve = resolve
-- What a step is about, for a place of your own for it in this quest: the door, the item, the monster; and where the steps
-- have it.
function QS.thing_of(s)
	if s.op == "useon" then
		return s.b
	elseif s.op == "talk" or s.op == "give" or s.op == "portal" or s.op == "go" or s.op == "you" then
		return nil
	end
	return (s.a or "") ~= "" and s.a or nil
end
function QS.thing_was(s)
	return s.at or s.round ~= nil and s.round[1] or nil
end
function QS.with_places(sc, i, s, keys)
	if s == nil then
		return s
	end
	keys = keys or QS.job_keys_for(sc)
	local name = QS.thing_of(s)
	local yours = name ~= nil and require("where").thing(keys, name, QS.thing_was(s)) or nil
	if yours ~= nil then
		local out = copy(s)
		out.at = yours
		if s.round ~= nil and #s.round > 0 then
			out.at, out.round = s.at ~= nil and yours or nil, { yours }
		end
		return out
	end
	return QS.known_places(sc, i, s, keys)
end
function QS.known_places(sc, i, s, keys)
	local WH = require("where")
	-- (A spot inside, by coordinates: the step's own, where a person of that name may stand outside too.)
	if s == nil or s.at ~= nil and s.at.inside then
		return s
	end
	keys = keys or QS.job_keys_for(sc)
	local function first_or_last(op, last)
		local found = nil
		for k, st in ipairs(sc.steps or {}) do
			if st.op == op then
				found = k
				if not last then
					break
				end
			end
		end
		return found
	end
	-- (Several of one name, each at a place of his own in these steps: that's where he is. 30 Dec 00:21: once one Royal
	-- Guard was met, where he stood was taken for all four, and he was asked four times.)
	if (s.op == "talk" or s.op == "give") and QS.namesakes(sc, s) then
		return s
	end
	local out = s
	local function set(field, v)
		if out == s then
			out = copy(s)
		end
		out[field] = v
	end
	if s.op == "talk" or s.op == "give" or s.op == "use" or s.op == "useon" then
		local role = (s.op == "talk" and i == first_or_last("talk")) and "giver" or (s.op == "give" and i == first_or_last("give", true)) and "turnin" or nil
		local r = role and WH.role(keys, role) or nil
		if r ~= nil and (r.name or "") ~= "" then
			local field = s.op == "talk" and "a" or "b"
			if s[field] ~= r.name then
				set(field, r.name)
				local line, old = s.line or "", s[field] or ""
				local x, y = string.find(line, old, 1, true)
				set("line", x and (string.sub(line, 1, x - 1) .. r.name .. string.sub(line, y + 1)) or line)
			end
			local at = WH.role_place(r, role)
			if at ~= nil then
				set("at", at)
			end
		elseif s.op == "talk" or s.op == "give" then
			local at = WH.person_known(s.op == "talk" and s.a or s.b)
			if at ~= nil then
				set("at", at)
			end
		end
	elseif s.op == "portal" then
		local now = require("world").portal_now(s.a or "", require("world").leads_all(s.a or ""), s.at)
		if now ~= nil then
			set("at", now.from)
		end
	elseif s.op == "pickup" and (s.n or 1) > 1 and s.at ~= nil then
		return s -- (One of several, each lying somewhere else.)
	elseif s.op == "loot" or s.op == "pickup" or s.op == "grab" then
		local r = WH.role(keys, "collect")
		if r ~= nil and (r.what == nil or name_has(s.a or "", low(r.what)) or name_has(r.what, low(s.a or ""))) then
			local at = WH.role_place(r, "collect")
			if at ~= nil then
				set("at", at)
				return out
			end
		end
		local at = WH.item_spot(s.a or "")
		if at == nil and s.at == nil and s.b == nil then
			-- (Where the game's data has it lying.)
			local it = require("world").item(s.a or "")
			at = it ~= nil and it.lies[1] or nil
		end
		if at ~= nil then
			set("at", at)
		end
	elseif s.op == "kill" or s.op == "collect" or s.op == "task" then
		local r = WH.role(keys, "hunt")
		local at = r and WH.role_place(r, "hunt") or nil
		if at ~= nil then
			set("at", at)
		elseif s.at == nil then
			-- No place of its own: the best one known for what it hunts (world.lua).
			if s.op == "collect" and (s.b or "") == "" then
				local it = require("world").item(s.a or "")
				if it ~= nil and it.from[1] ~= nil then
					set("b", it.from[1])
				end
			end
			local best = QS.best_place(out)
			if best ~= nil then
				set("at", best)
			end
		end
	end
	return out
end
-- The best place known for a hunting step's monsters, by any of a kill task's names. `without`: landblocks to leave out.
function QS.best_place(s, without)
	local W = require("world")
	if s.op == "collect" then
		return (W.best(s.b, s.a, without))
	end
	local best, most = nil, 0
	for n in string.gmatch(s.a or "", "[^,]+") do
		local p, count = W.best(trim(n), nil, without)
		if p ~= nil and count > most then
			best, most = p, count
		end
	end
	return best
end
-- The jobs a script's places are kept by: the one it's run for (a callout's, a daily's: QS.job_keys, set by who
-- runs it), then its own quest's.
function QS.job_keys_for(sc)
	local out = {}
	for _, k in ipairs(QS.job_keys or {}) do
		out[#out + 1] = k
	end
	local name = sc and sc.name or ""
	out[#out + 1] = "quest:" .. (string.match(name, "^(.-) / ") or name)
	return out
end

-- `from`, `upto`: steps from..upto-1 only (Do All runs every script's first step, then their middles, then their
-- hand-ins). Nil: from where the script was left, to its end.
-- After a death on a quest script: back to it, instead of the script ending there. (30 Dec 00:21: died on the Tou-Tou
-- kill tasks, and that was that.) So many times a run (Quests, Settings; 0: no
-- limit, to start with), and only where dying is set to keep
-- hunting; not on a callout (back to hunting from those) nor in a group boss's arena (uber.lua goes back in itself).
function QS.back_tries()
	return math.max(0, math.floor(tonumber(C.S.quest_tries) or 0))
end
-- `n` deaths so far, and whether one more try is within what you set.
function QS.may_go_back(n)
	return QS.back_tries() == 0 or (n or 0) < QS.back_tries()
end
function QS.nth(n, of)
	return (of or 0) > 0 and string.format("%d of %d", n, of) or string.format("death %d", n)
end
-- On a callout for a body someone else made (Darsh, the Forgotten One): gone back to as well, while the body can still be
-- there, or with its item in your pack, to hand it in. (30 Dec 05:01: "the most important thing is getting his finger
-- before his body decays and turning it back in".)
QS.BODY_FOR = 900
QS.body_run = nil -- { item, since }
function QS.body_on()
	local b = QS.body_run
	return b ~= nil and (QS.in_pack(b.item) ~= nil or os.clock() - b.since < QS.BODY_FOR)
end
function QS.goes_back()
	return QS.running ~= nil and not (QS.stopping and not QS.fell) and C.death_keeps_hunting(C.S.death) and QS.may_go_back(QS.backs)
		and (require("callouts").busy == nil or QS.body_on()) and not (QS.current_step ~= nil and QS.current_step.op == "boss")
end
-- Said by death.lua as you die: the step under way ends, as when it's stopped.
function QS.fall()
	QS.backs = (QS.backs or 0) + 1
	QS.fell, QS.stopping, QS.fell_at = true, true, game.player.position
	QS.end_patrol()
end
-- Up again, healed, the buffs that are gone cast. Answers true, or false and why not.
function QS.rise(sc)
	local D = require("death")
	QS.rising, QS.hunting = true, false
	local function up()
		return C.alive() and C.in_world() and not C.in_portal_space() and D.holding ~= true and C.job == nil
	end
	local good, no = false, "you died"
	while QS.fell do
		QS.fell, QS.stopping = nil, false
		local n = QS.backs
		-- (Dead still, for a moment.)
		task.sleep(3000)
		C.wait_for(function() return up() or QS.stopping or QS.fell end, 900)
		if QS.stopping and not QS.fell then
			no = "stopped"
			break
		elseif not QS.fell then
			if not up() then
				no = "you died, and didn't come back to life in 15 minutes"
				break
			end
			pcall(function() require("idle").progress("getting ready after a death") end)
			tell("%s: you died. Healing, casting any buffs you lost, and going back to it (%s).", sc.name, QS.nth(n, QS.back_tries()))
			local set, unready = D.make_ready()
			if QS.fell then
				-- (Killed again meanwhile: up again, while there are tries left.)
			elseif QS.stopping then
				no = "stopped"
			elseif not C.alive() then
				-- (Dead again before it was ready: that counts as a try too, and up again.)
				no = "you died again"
				if QS.may_go_back(QS.backs) then
					QS.backs, QS.fell = QS.backs + 1, true
				end
			else
				if not set then
					C.info("Quests: going back as you are: %s.", tostring(unready))
				end
				-- (What the deaths cost, said once each time it changes: no pets, at 20% less of everything.)
				pcall(function()
					local _, why = require("summon").devices()
					if string.find(tostring(why), "vitae", 1, true) and require("enlighten").vitae() and QS.vitae_said ~= why then
						QS.vitae_said = why
						C.say("The deaths' vitae is telling: %s No pets until it's worked off (experience does that).", (string.gsub(why, ": buffs or vitae%?$", ".")):gsub("^%l", string.upper))
					end
				end)
				require("tank").ask("bb_do", { what = "monitor" })
				good = true
			end
		end
	end
	QS.rising = false
	QS.give_up = nil
	return good, no
end
-- The step to go on from, from step `i` on: that one, when it says where it is; for a fight or a pick-up that doesn't,
-- the way there again, from the first of the portals, recalls and walks before it; with none, where you fell. Nil and why,
-- when that can't be reached: a lifestone is no place to hunt.
local GETS_THERE = { portal = true, recall = true, go = true, use = true, follow = true, enter = true }
local AT_A_PLACE = { kill = true, collect = true, task = true, tasks = true, loot = true, grab = true, pickup = true, clear = true, search = true,
	use = true, useon = true, follow = true }
function QS.back_at(sc, i, no_walk)
	local s = sc.steps[i] ~= nil and resolve(sc, sc.steps[i]) or nil
	if s == nil or not AT_A_PLACE[s.op] then
		return i
	end
	-- (A callout's body: its item in hand, on to the hand-in; else by the callout's own quick way in again.)
	if QS.body_run ~= nil and (s.op == "loot" or s.op == "grab") then
		if QS.in_pack(s.a) ~= nil then
			return i + 1
		end
		local j = i
		while j > 1 and GETS_THERE[sc.steps[j - 1].op] do
			j = j - 1
		end
		return j
	end
	s = QS.with_places(sc, i, s)
	if s.at ~= nil or s.round ~= nil and #s.round > 0 then
		return i
	end
	for j = i - 1, 1, -1 do
		local p = sc.steps[j]
		if GETS_THERE[p.op] then
			while j > 1 and GETS_THERE[sc.steps[j - 1].op] do
				j = j - 1
			end
			return j
		elseif p.at ~= nil and AT_A_PLACE[p.op] then
			return j
		end
	end
	local at, ok, why = QS.fell_at, false, nil
	if at ~= nil and at.cell ~= nil and not no_walk then
		ok, why = QS.walk({ cell = at.cell, x = at.x, y = at.y, z = at.z }, nil, "where you left off")
	end
	if ok then
		return i
	end
	return nil, "couldn't get back to where you left off (" .. tostring(why or "place not known") .. ")"
end

-- A script broken off partway (paused, stopped, a failed step): where you stood, and the kill tasks done, kept under its
-- name for when it's gone on with. (30 Dec 02:32: pause a loop, do something by hand, and resume from anywhere.)
QS.LEFT_TASKS, QS.LEFT_FOR = 12 * 3600, 3 * 86400
local function leave_off(name, at)
	local all = type(C.S.qs_left) == "table" and C.S.qs_left or {}
	for k, v in pairs(all) do
		if type(v) ~= "table" or os.time() - (tonumber(v.when) or 0) > QS.LEFT_FOR then
			all[k] = nil
		end
	end
	all[name] = at ~= nil and at.cell ~= nil and { at = { cell = at.cell, x = at.x, y = at.y, z = at.z }, tasks = QS.tasks_kept, when = os.time() } or nil
	C.S.qs_left = all
	C.save()
end
-- Going on with step `i` from wherever you are now: the step to begin at (its way there first, when it needs one).
-- Nil and why, when where you left off can't be reached.
local function rejoin(sc, i)
	local left = type(C.S.qs_left) == "table" and C.S.qs_left[sc.name] or nil
	QS.fell_at = left ~= nil and left.at or nil
	if left == nil then
		return QS.back_at(sc, i, true) or i
	end
	QS.tasks_kept = os.time() - left.when < QS.LEFT_TASKS and left.tasks or nil
	local p = game.player.position
	if p ~= nil and p.cell ~= nil then
		local inside = p.cell % 0x10000 >= 0x100
		if inside == (left.at.cell % 0x10000 >= 0x100) and (inside and math.floor(p.cell / 0x10000) == math.floor(left.at.cell / 0x10000)
			or not inside and QS.dist(p, left.at) <= 60) then
			return i -- (There still.)
		end
	end
	return QS.back_at(sc, i)
end

function QS.run(sc, from, upto)
	if QS.running ~= nil then
		tell("%s is running; Cancel stops it.", QS.running)
		return false
	end
	if C.job ~= nil then
		tell("can't start: Big Brother is busy (%s).", tostring(C.job))
		return false
	end
	-- RynthAI paused (Pyreal 0.5.7 can log you in so): nothing would fight or heal on the way.
	if require("rynth").engine_paused() then
		require("rynth").tell_paused(true)
		QS.last_fail = "RynthAI is paused (press Start on its panel)"
		return false
	end
	-- Pyreal's own Follow or hunts would refuse every step; its Auto-Heal or Auto-Buff, every heal and buff of
	-- Tank's on the way (Do All Ready asked once for all of them).
	if not QS.no_ask then
		local PA = require("pyauto")
		if not PA.clear("travel", "Do It") or not PA.clear("tank", "Do It") then
			return false
		end
	end
	QS.running, QS.stopping, QS.last_fail = sc.name, false, nil
	QS.steps_now, QS.sc_now, QS.part_now = sc.steps, sc, upto
	QS.fighting, QS.hunting = false, false
	require("hold").reset()
	-- Room in your main pack first, for a script that picks something up (side packs take what can go).
	for _, st in ipairs(sc.steps or {}) do
		if st.op == "collect" or st.op == "loot" or st.op == "search" or st.op == "pickup" then
			pcall(function() require("packroom").ensure(sc.name) end)
			break
		end
	end
	-- Steps that stand still (talking, using a portal, waiting) are guarded too: hurt, with a monster about, Tank
	-- fights. Walks and kill steps see to their own.
	local mine = sc.name
	C.spawn("quest script guard", function()
		while QS.running == mine do
			task.sleep(1000)
			if QS.running == mine and not QS.stopping and not QS.rising and not QS.hands and C.job == nil and not QS.dashing and not QS.fighting and not QS.hunting and attacked() then
				fight("attacked during a step", nil, nil, true)
			end
		end
	end)
	-- Tank keeps you healed and buffed the whole way (monitoring), and goes back to as it was after.
	local Tk = require("tank")
	local was_stopped = Tk.mode() == "stopped"
	if was_stopped then
		T().ask("bb_do", { what = "monitor" })
	end
	-- Looting while the script runs as chosen (off by default: the quests' monsters drop little); put back after.
	local T = require("tank")
	local looting = T.values and T.values.EnableLooting
	pcall(T.set, "EnableLooting", C.S.qs_loot == true)
	local i = from or at_of(sc.name)
	if i > #sc.steps then
		i = 1
	end
	QS.fell, QS.backs, QS.went_back, QS.rising = nil, 0, nil, false
	if i == 1 then
		QS.tasks_kept = nil
	end
	local last = math.min(#sc.steps, (upto or (#sc.steps + 1)) - 1)
	tell("%s, from step %d of %d.", sc.name, i, #sc.steps)
	QS.fell_at = nil
	local run_began, astray = os.clock(), nil
	if i > 1 and i <= last then
		local j, no = rejoin(sc, i)
		if j == nil then
			astray = no
		else
			i = j
		end
	end
	if at_of(sc.name) ~= i then
		set_at(sc.name, i)
	end
	if QS.untried(sc) and not (QS.made_said or {})[sc.name] then
		QS.made_said = QS.made_said or {}
		QS.made_said[sc.name] = true
		C.say("These steps were worked out from the wiki's walkthrough and the game's data, and nobody has tried them yet. If one is wrong, set it right in the Quest Knowledge Base."
			.. (sc.part and " Its write-up has more to it than these steps do: read it as well." or ""))
	end
	local done, ins, doors = false, {}, {}
	if astray ~= nil and not QS.stopping then
		QS.last_fail = astray
		tell("%s: %s.", sc.name, astray)
	end
	require("maker").begin(sc)
	local died_on = {}
	while i <= last and astray == nil do
		while i <= last and require("maker").passed(sc.steps[i]) do
			say("%s: step %d of %d already done.", sc.name, i, #sc.steps)
			i = i + 1
			set_at(sc.name, i)
		end
		if i > last then
			break
		end
		pcall(require("needs").glean)
		QS.now_i = i
		local s, unknown = resolve(sc, sc.steps[i])
		s = QS.with_places(sc, i, s)
		-- Inside a dungeon you're no longer in (a death, or run again later): back in first, and on from there.
		local out
		s, out = QS.pin(s)
		if out then
			local j = QS.way_in(sc, i)
			if j ~= nil and (ins[i] or 0) < 2 then
				ins[i] = (ins[i] or 0) + 1
				tell("%s: step %d is inside, and you're not: going in first.", sc.name, i)
				i = j
				s, unknown = resolve(sc, sc.steps[i])
				s = QS.with_places(sc, i, s)
			else
				s, unknown = nil, "you're not in its dungeon"
			end
		end
		local fn = s and DO[s.op]
		local good, ok, why = false, false, unknown or ("no such step: " .. tostring(s and s.op))
		if s ~= nil then
			say("%s: step %d of %d, %s", sc.name, i, #sc.steps, s.line)
		end
		if fn ~= nil then
			-- (For the idle watchdog: the step at hand, and where its monsters are; a give-up of its is this step's.)
			QS.current_step, QS.step_spot, QS.give_up, QS.rewalk = s, s.at, nil, nil
			local step_began = os.clock()
			local IN = require("inroad")
			IN.forget()
			-- Fought in: to a hunting ground; to a thing looked for among monsters (31 Dec 08:43, the Slave Master's device);
			-- and to any step you died on, so the next try isn't the same run into the same crowd.
			IN.on = (s.op == "tasks" or s.op == "task" or s.op == "clear" or s.op == "seek" or s.op == "sweep" or died_on[i])
				and require("callouts").busy == nil and QS.body_run == nil or nil
			if died_on[i] and IN.on then
				say("%s: you died on this step, so the way there is fought, not run.", sc.name)
			end
			good, ok, why = pcall(fn, s)
			IN.on = nil
			-- (A step that ended on an error leaves no fight of its own behind.)
			require("hold").reset()
			QS.current_step, QS.step_spot, QS.rewalk = nil, nil, nil
			pcall(function()
				require("telemetry").event("step", { script = sc.name, i = i, op = s.op, ok = good and ok == true,
					secs = math.floor(os.clock() - step_began), why = (good and ok) and "" or tostring(good and why or ok) })
			end)
			if not good then
				why, ok = tostring(ok), false
			end
		end
		-- Stopped by a locked door whose key is known, or the lever that works it: opened, and the step again; and so at the
		-- next door on its way.
		while s ~= nil and not ok and not QS.fell and C.alive() and not QS.stopping and not C.cancelled
			and (string.find(tostring(why), "locked", 1, true) or string.find(tostring(why), "door_shut", 1, true)) and (doors[i] or 0) < 6 do
			doors[i] = (doors[i] or 0) + 1
			local okd, open, no = pcall(require("needs").unlock)
			if okd and open and not QS.stopping then
				good, ok, why = pcall(fn, s)
				if not good then
					why, ok = tostring(ok), false
				end
			else
				why = okd and no or why
				break
			end
		end
		s = s or sc.steps[i]
		-- You died on it: up, healed and buffed, and back to it.
		local again = nil
		if QS.fell then
			died_on[i] = not ok or nil
			local ready, no = QS.rise(sc, s)
			if ready then
				again, no = QS.back_at(sc, ok and i + 1 or i)
			end
			if again == nil then
				QS.went_back = nil
				if not QS.stopping then
					QS.last_fail = no or "you died"
					tell("%s stopped at step %d (%s): %s. Run it again to carry on from there.", sc.name, i, s.line, QS.last_fail)
					break
				end
			else
				ins = {}
				QS.went_back = true
				if again > last then
					i = again
					set_at(sc.name, i)
					break
				end
				set_at(sc.name, ok and i + 1 or i)
			end
		end
		if again == nil and not ok and s.try and C.alive() and not QS.stopping and not C.cancelled then
			say("%s: nothing done at step %d (%s); on to the next.", sc.name, i, tostring(why))
			ok = true
		end
		-- A script worked out from a write-up: what didn't come off is yours, and on from there.
		if again == nil and not ok and sc.worked and QS.assist and s.op ~= "you" and C.alive() and not QS.stopping and not C.cancelled then
			ok, why = require("maker").hand(require("maker").plain(s), tostring(why))
		end
		if again ~= nil and not QS.stopping then
			ok, i = true, again - 1
		end
		if QS.stopping or C.cancelled then
			tell("%s stopped at step %d (%s). Run it again to carry on from there.", sc.name, i, s.line)
			break
		end
		if not ok then
			QS.last_fail = string.format("step %d: %s", i, tostring(why))
			tell("%s stopped at step %d (%s): %s. Run it again to carry on from there.", sc.name, i, s.line, tostring(why))
			break
		end
		i = i + 1
		if again == nil then
			set_at(sc.name, i)
		end
	end
	QS.reached = i
	if i > last then
		if type(C.S.qs_left) == "table" then
			C.S.qs_left[sc.name] = nil
		end
	elseif astray == nil then
		-- (Dead, and not gone back to: where you fell, not the lifestone.)
		local fell = not QS.went_back and (C.died_at or -1) >= run_began and (QS.fell_at or C.S.body)
		leave_off(sc.name, fell or game.player.position)
	end
	if i > #sc.steps then
		set_at(sc.name, 1)
		-- Kept: a quest done once (Investigating the Societies, an initiation), for the Society path.
		C.S.so_done = C.S.so_done or {}
		C.S.so_done[string.match(sc.name, "^(.-) / ") or sc.name] = os.time()
		C.save()
		tell("%s is done.", sc.name)
		pcall(function() ui.toast(sc.name .. " is done.", 8) end)
		done = true
	end
	if looting ~= nil then
		pcall(T.set, "EnableLooting", looting)
	end
	if was_stopped and not QS.keep_monitor then
		pcall(function() require("tank").act("stop") end)
	end
	QS.running, QS.stopping, QS.fell, QS.rising = nil, false, nil, false
	QS.changed = true
	return done
end
-- The patrol off, and Pyreal's features as they were before it.
function QS.end_patrol()
	local R = require("rynth")
	if R.on() then
		-- (The engine back to heals and buffs; its fighting and patrol off.)
		if R.mode == "hunting" then
			R.call("bb_do", { what = "monitor" })
		end
		return
	end
	local PA = require("pyauto")
	pcall(function()
		automation.set("combat_roam", false)
		automation.set("combat", false)
	end)
	if QS.before_patrol ~= nil then
		PA.restore(QS.before_patrol)
		QS.before_patrol = nil
	end
	PA.ours.combat, PA.ours.combat_roam, PA.ours.vitals = nil, nil, nil
end
function QS.stop()
	if QS.running ~= nil then
		QS.fell = nil
		QS.stopping = true
		QS.end_patrol()
	end
end
-- Pyreal's Pause or Stop All (or the player taking the patrol over) ends a patrol Big Brother runs: the script
-- stops with it, as Cancel stops it.
C.on("automation.lease_lost", function(e)
	-- (Pyreal's 8-hour stop: Big Brother starts it again at once, and the script carries on.)
	local R = require("rynth")
	if R.on() and R.is_hours_stop(e.reason) then
		return
	end
	if QS.running ~= nil and QS.before_patrol ~= nil and (e.activity == "combat" or e.activity == "combat_roam") then
		tell("Pyreal's automation stopped the patrol (%s): the script stops here.", tostring(e.reason))
		QS.stop()
	end
end)

-- 24 Dec: the game's "You may complete this quest again in 19h 40m." (a pincer or tusk on its timer, picked up or
-- handed in too soon). Kept for the quest it was heard for (C.S.quest_wait[script] = { pickup = os.time it's ready,
-- handin = ... }): a collect step on its timer gives up at once instead of hunting on (it stood trying to pick up the
-- pincer), and the loops count it in their timers.
QS.AGAIN = "You may complete this quest again in "
-- The seconds such a line gives (nil: another line; -1: "too recently", with no time given).
function QS.again_seconds(text)
	text = tostring(text or "")
	if string.find(text, "You have solved this quest too recently", 1, true) == 1 then
		return -1
	end
	if string.find(text, QS.AGAIN, 1, true) ~= 1 then
		return nil
	end
	local span = string.match(string.sub(text, #QS.AGAIN + 1), "^([^%.]*)")
	local total, any = 0, false
	for n, unit in string.gmatch(span or "", "(%d+)%s*([dhms])") do
		total = total + tonumber(n) * (unit == "d" and 86400 or unit == "h" and 3600 or unit == "m" and 60 or 1)
		any = true
	end
	return any and total or nil
end
function QS.time_words(secs)
	secs = math.max(0, math.floor(secs or 0))
	if secs >= 86400 then
		return string.format("%dd %dh", math.floor(secs / 86400), math.floor(secs % 86400 / 3600))
	elseif secs >= 3600 then
		return string.format("%dh %dm", math.floor(secs / 3600), math.floor(secs % 3600 / 60))
	end
	return string.format("%dm", math.max(1, math.floor(secs / 60)))
end
-- Seconds until a quest's pickup (or hand-in) is off the timer the game told of; nil when none was told, or it's past.
function QS.wait_left(name, kind)
	local w = C.S.quest_wait and C.S.quest_wait[name]
	local at = w and tonumber(w[kind or "pickup"])
	if at == nil then
		return nil
	end
	local left = at - os.time()
	return left > 0 and left or nil
end
function QS.note_wait(name, kind, secs)
	if name == nil or secs == nil or secs <= 0 then
		return
	end
	C.S.quest_wait = C.S.quest_wait or {}
	local w = C.S.quest_wait[name] or {}
	w[kind] = os.time() + secs
	C.S.quest_wait[name] = w
	pcall(C.save)
	C.info("Quests: %s's %s is on its timer: ready in %s (the game said so).", name, kind == "handin" and "hand-in" or "pickup", QS.time_words(secs))
end
-- The quest timer that started at a pickup, learned as that quest's (C.S.quest_flag[script] = the timer's name):
-- the timers read after a pickup, the one solved since it (and no other quest's already) is the one.
function QS.learn_flags()
	local want = QS.learn_flag
	if want == nil then
		return
	end
	local Q = require("quests")
	local taken = {}
	for sc, f in pairs(C.S.quest_flag or {}) do
		if sc ~= want.script then
			taken[f] = true
		end
	end
	for _, f in ipairs(Q.recent(want.at - 300)) do
		if not taken[f.name] then
			C.S.quest_flag = C.S.quest_flag or {}
			if C.S.quest_flag[want.script] ~= f.name then
				C.S.quest_flag[want.script] = f.name
				C.info("Quests: %s's timer is the game's %s.", want.script, f.name)
				pcall(C.save)
			end
			QS.learn_flag = nil
			return f.name
		end
	end
	-- (Not in this reading: kept for the next, for an hour.)
	if os.time() - want.at > 3600 then
		QS.learn_flag = nil
	end
end
pcall(function()
	local Q = require("quests")
	Q.on_read[#Q.on_read + 1] = QS.learn_flags
end)
-- One that carries the step's item fell: the game says so as it dies ("The force of your killing blow breaks Silver
-- Tusker's tusk!", "...breaks off Olthoi Hive Warrior's pincer!"; only the ones with the item say it, ACE's world
-- data). 25 Dec 23:54-23:55, Tusker Pits: four Silver Tuskers that carried the tusk were killed on the way to the
-- spot, and not one corpse was opened: Big Brother looked only once it got there. Now that corpse is taken at once
-- (by your loot priority), wherever it fell. { name, at, where }.
QS.carrier = nil
function QS.carrier_of(text)
	return string.match(text, "^The force of your killing blow breaks off (.-)'s ")
		or string.match(text, "^The force of your killing blow breaks (.-)'s ")
end
C.on("chat.line", function(e)
	local t = string.gsub(tostring(e and e.text or ""), "^%s+", "")
	local who = QS.carrier_of(t)
	local w = QS.want
	if who ~= nil and w ~= nil and w.b ~= nil and name_has(who, w.b) then
		local p = game.player.position
		QS.carrier = { name = who, at = os.clock(), where = p and { cell = p.cell, x = p.x, y = p.y, z = p.z } or nil }
	end
end)
QS.looked = {}
-- Takes the step's item from the corpse of the one that carried it (the nearest of its name not opened yet). Inside a
-- task. Answers whether the item is in your pack now.
function QS.grab_carrier()
	local c, w = QS.carrier, QS.want
	QS.carrier = nil
	if c == nil or w == nil or os.clock() - c.at > 120 then
		return false
	end
	local corpse = nil
	C.wait_for(function()
		local ok, list = pcall(function() return game.world:find({ name_contains = "Corpse of " .. c.name, sort = "distance", within = 40 }) end)
		for _, o in ipairs(ok and list or {}) do
			if not QS.looked[o.id] then
				corpse = o
				return true
			end
		end
		return QS.stopping
	end, 5)
	if corpse == nil or QS.stopping then
		return QS.got_it()
	end
	local R = require("rynth")
	local paused = false
	if R.on() and R.mode ~= "stopped" then
		local okp, did = R.call("bb_pause")
		paused = okp == true and did == true
	end
	tell("one carrying the %s fell: taking it from its corpse now.", w.a)
	QS.grabbing = QS.loot_priority() == "loot"
	local okb, box = pcall(QS.to_object, corpse, 2.5)
	QS.grabbing = false
	local inside = okb and box ~= nil and QS.open_box(box.id) or nil
	if inside ~= nil then
		QS.looked[corpse.id] = true
		QS.take_from(inside, w.a, w.n ~= nil and math.max(1, w.n - held(w.a)) or nil)
		C.wait_for(function() return QS.got_it() end, 3)
	end
	if paused then
		R.call("bb_resume")
	elseif not QS.got_it() and not QS.stopping then
		require("hold").back("hunt")
	end
	return QS.got_it()
end
-- Who a hand-in at the Marketplace is for, while it's under way (loops.lua sets it).
QS.giving_for = nil
C.on("chat.line", function(e)
	local text = string.gsub(tostring(e and e.text or ""), "^%s+", "")
	local secs = QS.again_seconds(text)
	if secs == nil then
		return
	end
	QS.timer_at = os.clock()
	local step = QS.current_step
	if QS.running ~= nil and step ~= nil and (step.op == "collect" or step.op == "loot" or step.op == "search") then
		if secs > 0 then
			QS.note_wait(QS.running, "pickup", secs)
		end
		QS.give_up = secs > 0 and ("on its timer: the game says ready in " .. QS.time_words(secs)) or "on its timer (the game says solved too recently)"
	elseif QS.running ~= nil and step ~= nil and step.op == "give" then
		QS.note_wait(QS.running, "handin", secs)
	elseif QS.giving_for ~= nil then
		QS.note_wait(QS.giving_for, "handin", secs)
	end
end)

-- Read at start-up, in a task of their own and a slice at a time, so no click or loop reads them all at once.
C.spawn("quest scripts", function()
	task.sleep(2000)
	if scripts == nil then
		scripts = QS.load()
	end
end)

-- A quest run by itself (or a callout): what it gave you goes to the Town Crier after, where that's switched on.
do
	local run = QS.run
	function QS.run(sc, from, upto)
		local CR = require("crier")
		local mine = QS.running == nil and upto == nil and sc ~= nil and CR.begin("quest", CR.wanted(QS.crier_as or sc.name), QS.crier_as or sc.name)
		local ok = run(sc, from, upto)
		if mine then
			CR.finish("quest", ok == true, sc.name)
		end
		return ok
	end
end

return QS
