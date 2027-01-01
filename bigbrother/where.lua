-- Where things are: one place for everything Big Brother knows of where to go, and for what you tell it.
--
-- By name, for every quest script, daily, callout and loop at once:
--   people   an NPC by name: where they stand (Vovran, Dec Kane, Brighteyes)
--   items    an item by name: where it's collected (Darshmaul's Finger, off his corpse)
--   tasks    a kill task by its monsters: who gave it, and how far along it is ("You have killed 44507 Hell Bovines!")
-- By what you're doing (a daily, a quest, a callout: its "job"), the roles of its own:
--   giver    who gives it          turnin   who it's handed in to
--   hunt     where its monsters are killed (and which)
--   collect  where its item is picked up when someone else has killed the boss (and which item)
--
-- Every place says where it came from, and the better one is used: yours (you set it) over seen (Big Brother saw
-- it in the game: an NPC talking to you, an item picked up) over data (what Big Brother came with: places.txt, the
-- quest scripts, the dailies' list). As the quest timers are: the game's word over the guess, and yours over both.
-- Kept in store.world: one world's people stand in the same places for every character on it.

local C = require("core")
local WH = { changed = true }

WH.YOU, WH.SEEN, WH.DATA = "you", "seen", "data"
local RANK = { you = 3, seen = 2, data = 1 }
WH.ROLES = { "giver", "turnin", "hunt", "collect" }
WH.ROLE_WORDS = { giver = "Quest giver", turnin = "Hand in to", hunt = "Hunt", collect = "Collect" }

local function trim(s)
	return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end
-- A name as it's kept by: lower case, single spaces, no "the".
local function key(s)
	s = string.lower(trim(s))
	s = string.gsub(s, "%s+", " ")
	return s
end
WH.key = key
function WH.place(p)
	if type(p) ~= "table" then
		return nil
	elseif p.cell ~= nil then
		return { cell = p.cell, x = p.x, y = p.y, z = p.z }
	elseif p.ns ~= nil and p.ew ~= nil then
		return { ns = p.ns, ew = p.ew }
	end
	return nil
end

-- The store --------------------------------------------------------------------------------------------

local D = nil
function WH.data()
	if D ~= nil then
		return D
	end
	local ok, v = pcall(function() return store.world.bigbrother_where end)
	D = ok and type(v) == "table" and v or {}
	D.people, D.items, D.tasks, D.jobs = D.people or {}, D.items or {}, D.tasks or {}, D.jobs or {}
	-- (3.5.0 kept where the Marketplace's hand-in NPCs stand by character: seen, here now.)
	if not D.took_npc_at and type(C.S.npc_at) == "table" then
		D.took_npc_at = true
		for name, at in pairs(C.S.npc_at) do
			if D.people[key(name)] == nil and WH.place(at) ~= nil then
				D.people[key(name)] = { name = name, at = WH.place(at), by = WH.SEEN, t = os.time() }
			end
		end
	end
	return D
end
function WH.save()
	-- (Held while a shared file is added: saved once, after.)
	if WH.holding then
		return
	end
	if D ~= nil then
		pcall(function() store.world.bigbrother_where = D end)
	end
	WH.changed = true
end
function WH.reset()
	D = nil
	WH.changed = true
end
C.on("session.login", function()
	D, WH.pending, WH.busy = nil, nil, false
end)

-- People -----------------------------------------------------------------------------------------------

-- The person kept by that name, or by a part of it ("Vovran" for "Vovran of the Web"); or nil.
local function person_of(name)
	local d, k = WH.data(), key(name)
	if k == "" then
		return nil
	end
	local p = d.people[k]
	if p == nil and #k >= 4 then
		for kk, v in pairs(d.people) do
			if string.find(kk, k, 1, true) == 1 or string.find(k, kk, 1, true) == 1 then
				p = v
				break
			end
		end
	end
	return p
end
-- Where someone stands, as you set it or Big Brother saw: the place, where it came from, their whole name. Or nil.
function WH.person_known(name)
	local p = person_of(name)
	if p ~= nil and p.at ~= nil then
		return p.at, p.by, p.name
	end
	return nil
end
-- Where someone stands, by the best word there is: yours, seen, then the world's data (places.txt).
function WH.person(name)
	local at, by, full = WH.person_known(name)
	if at ~= nil then
		return at, by, full
	end
	local okl, l = pcall(function() return require("live").person(name) end)
	if okl and l ~= nil then
		return l, WH.DATA, name
	end
	local ok, p = pcall(function() return require("places").place(name) end)
	if ok and p ~= nil then
		return p, WH.DATA, name
	end
	return nil
end
-- Keeps where `name` stands. A place Big Brother sees never takes the place of yours (yours is kept; what was seen
-- is kept beside it, to show).
function WH.set_person(name, at, by)
	name, at = trim(name), WH.place(at)
	if name == "" or at == nil then
		return false
	end
	local d = WH.data()
	local p = d.people[key(name)] or person_of(name)
	if p ~= nil and p.by == WH.YOU and by ~= WH.YOU then
		p.seen_at = at
		WH.save()
		return false
	end
	if p == nil then
		p = {}
		d.people[key(name)] = p
	end
	p.name, p.at, p.by, p.t, p.seen_at = name, at, by or WH.SEEN, os.time(), nil
	WH.save()
	return true
end
function WH.forget_person(name)
	local d = WH.data()
	local p = person_of(name)
	for k, v in pairs(d.people) do
		if v == p then
			d.people[k] = nil
		end
	end
	WH.save()
end
-- An NPC in the world (an object of the game's): where they stand is seen.
function WH.saw(o)
	if type(o) ~= "table" or o.name == nil or o.position == nil or o.class == "Player" or o.class == "Monster" or o.class == "Corpse" then
		return false
	end
	local p = person_of(o.name)
	local at = WH.place(o.position)
	-- (The same place again isn't news.)
	if p ~= nil and p.at ~= nil and p.at.cell ~= nil and at.cell == p.at.cell and math.abs((p.at.x or 0) - (at.x or 0)) < 2
		and math.abs((p.at.y or 0) - (at.y or 0)) < 2 then
		return false
	end
	return WH.set_person(tostring(o.name), at, WH.SEEN)
end
function WH.people()
	local out = {}
	for _, p in pairs(WH.data().people) do
		out[#out + 1] = p
	end
	table.sort(out, function(a, b) return key(a.name) < key(b.name) end)
	return out
end

-- The NPC of that name in sight (within `within` m), or nil.
local function npc_named(name, within)
	local ok, list = pcall(function() return game.world:find({ name_contains = name, sort = "distance", within = within or 40, limit = 10 }) end)
	for _, o in ipairs(ok and type(list) == "table" and list or {}) do
		if tostring(o.name) == name and o.class ~= "Player" and o.class ~= "Monster" and o.class ~= "Corpse"
			and (o.container or 0) == 0 and (o.wielder or 0) == 0 then
			return o
		end
	end
	return nil
end
WH.npc_named = npc_named

-- Portals and things ------------------------------------------------------------------------------------
-- Where a portal stands, as you set it (by its name, without "Portal to" and the like: every quest and trip that takes it).
local function portal_key(name)
	return key(require("portals").short(name))
end
function WH.portal_spot(name)
	local p = (WH.data().portals or {})[portal_key(name)]
	return p and p.at or nil
end
function WH.set_portal(name, at)
	local d = WH.data()
	d.portals = d.portals or {}
	at = WH.place(at)
	d.portals[portal_key(name)] = at ~= nil and { name = trim(name), at = at, by = WH.YOU } or nil
	WH.save()
	return at ~= nil
end
-- A quest's door, lever or chest, as you set where it is: kept by the quest, its name, and where the quest's steps have it
-- (two doors of one quest are two). `keys`: the job's.
local function thing_key(name, was)
	local cell = was ~= nil and was.cell ~= nil and string.format("@%08X:%d:%d", was.cell, math.floor((was.x or 0) + 0.5), math.floor((was.y or 0) + 0.5)) or ""
	return key(name) .. cell
end
function WH.thing(keys, name, was)
	for _, jk in ipairs(keys or {}) do
		local j = WH.job(jk)
		local t = j ~= nil and j.things ~= nil and j.things[thing_key(name, was)] or nil
		if t ~= nil then
			return t
		end
	end
	return nil
end
function WH.set_thing(jk, name, was, at)
	local j = WH.job(jk, true)
	j.things = j.things or {}
	j.things[thing_key(name, was)] = WH.place(at)
	if next(j.things) == nil then
		j.things = nil
	end
	WH.save()
end

-- Items ------------------------------------------------------------------------------------------------

-- Where an item is collected: the best spot (yours, then the newest seen), where it came from, and the item's
-- record. Or nil.
function WH.item_spot(item)
	local d = WH.data()
	local it = d.items[key(item)]
	if it == nil and #key(item) >= 4 then
		for k, v in pairs(d.items) do
			if string.find(k, key(item), 1, true) or string.find(key(item), k, 1, true) then
				it = v
				break
			end
		end
	end
	if it == nil then
		return nil
	end
	local best = nil
	for _, s in ipairs(it.spots or {}) do
		if best == nil or (RANK[s.by] or 0) > (RANK[best.by] or 0) or (s.by == best.by and (s.t or 0) > (best.t or 0)) then
			best = s
		end
	end
	return best and best.at or nil, best and best.by or nil, it
end
-- Where `item` was collected (`from`: the monster whose corpse it was on). Seen: the newest of each landblock kept
-- (three in all); yours: the one place, in place of your others.
function WH.add_item_spot(item, at, by, from)
	item, at = trim(item), WH.place(at)
	if item == "" or at == nil then
		return false
	end
	local d = WH.data()
	local it = d.items[key(item)] or { name = item, spots = {} }
	d.items[key(item)] = it
	it.from = from or it.from
	local keep = {}
	for _, s in ipairs(it.spots or {}) do
		local same = s.at.cell ~= nil and at.cell ~= nil and math.floor(s.at.cell / 0x10000) == math.floor(at.cell / 0x10000)
		if by == WH.YOU and s.by == WH.YOU then
			-- (Yours replaces yours.)
		elseif by == WH.SEEN and s.by == WH.SEEN and same then
			-- (The newest of a place.)
		else
			keep[#keep + 1] = s
		end
	end
	keep[#keep + 1] = { at = at, by = by or WH.SEEN, t = os.time() }
	while #keep > 4 do
		table.remove(keep, 1)
	end
	it.spots = keep
	WH.save()
	return true
end
function WH.forget_item(item)
	WH.data().items[key(item)] = nil
	WH.save()
end
function WH.items()
	local out = {}
	for _, it in pairs(WH.data().items) do
		out[#out + 1] = it
	end
	table.sort(out, function(a, b) return key(a.name) < key(b.name) end)
	return out
end

-- Kill tasks -------------------------------------------------------------------------------------------

-- "Hell Bovines" and "Hell Bovine" are one task.
local function one(name)
	local ok, Z = pcall(require, "lazy")
	return key(ok and Z.one and Z.one(name) or name)
end
function WH.task(monster)
	return WH.data().tasks[one(monster)]
end
function WH.tasks()
	local out = {}
	for _, t in pairs(WH.data().tasks) do
		out[#out + 1] = t
	end
	table.sort(out, function(a, b) return key(a.many or a.monster) < key(b.many or b.monster) end)
	return out
end
-- Who to hand a kill task in to: yours, the one who gave it (seen as they gave it), else a daily of the list whose
-- words are the monster's ("hellbovine": Dec Kane). The name and where that came from, or nil.
function WH.giver_for(monster)
	local t = WH.task(monster)
	if t ~= nil and t.giver ~= nil then
		return t.giver, t.giver_by or WH.SEEN
	end
	local squash = string.gsub(string.lower(monster or ""), "[^%a]", "")
	local ok, Q = pcall(require, "quests")
	for _, k in ipairs(ok and Q.KNOWN or {}) do
		for _, w in ipairs(k.words or {}) do
			if k.person ~= nil and #w >= 5 and string.find(squash, w, 1, true) then
				return k.person, WH.DATA
			end
		end
	end
	return nil
end
function WH.set_task_giver(monster, name, by)
	local d = WH.data()
	local t = d.tasks[one(monster)] or { monster = trim(monster), many = trim(monster) }
	d.tasks[one(monster)] = t
	if t.giver_by == WH.YOU and by ~= WH.YOU and t.giver ~= nil then
		return false
	end
	t.giver, t.giver_by = trim(name), by or WH.SEEN
	WH.save()
	return true
end
function WH.forget_task(monster)
	WH.data().tasks[one(monster)] = nil
	WH.save()
end

-- Jobs: a daily, a quest, a callout ------------------------------------------------------------------------

-- "daily:aimaru", "quest:Tusk: Female Tusker Tusk", "callout:FO down".
function WH.job_key(kind, name)
	return tostring(kind) .. ":" .. tostring(name)
end
function WH.job(jk, make)
	local d = WH.data()
	local j = d.jobs[jk]
	if j == nil and make then
		j = {}
		d.jobs[jk] = j
	end
	return j
end
-- A role of the first job of `keys` that has it set (a callout's own, then its daily's), or nil.
function WH.role(keys, role)
	if type(keys) == "string" then
		keys = { keys }
	end
	for _, k in ipairs(keys or {}) do
		local j = WH.job(k)
		local r = j and j[role]
		if r ~= nil and (type(r) ~= "table" or next(r) ~= nil) then
			return r, k
		end
	end
	-- (Not yours nor seen: as the knowledge base has it.)
	local KB = require("kb")
	if not KB.has_data() then
		return nil
	end
	for _, k in ipairs(keys or {}) do
		local r = KB.base_role(k, role)
		if r ~= nil then
			return r, k
		end
	end
	return nil
end
-- Sets a role: giver and turnin { name, at }; hunt and collect a list of { at } and the monster (hunt) or item
-- (collect) they're for. An NPC's place is kept with the people too, so every script that names them goes there.
function WH.set_role(jk, role, f)
	local j = WH.job(jk, true)
	if role == "giver" or role == "turnin" then
		local r = { name = trim(f.name), at = WH.place(f.at), by = f.by or WH.YOU }
		j[role] = r
		if r.name ~= "" and r.at ~= nil then
			WH.set_person(r.name, r.at, r.by)
		end
	elseif role == "hunt" or role == "collect" then
		local r = j[role] or { spots = {} }
		r.spots = r.spots or {}
		if f.at ~= nil then
			r.spots[#r.spots + 1] = { at = WH.place(f.at), by = f.by or WH.YOU, t = os.time() }
			while #r.spots > 6 do
				table.remove(r.spots, 1)
			end
		end
		if f.what ~= nil and trim(f.what) ~= "" then
			r.what = trim(f.what)
		end
		j[role] = r
		-- Kept by name too: the monster's hunting spot (every quest step that hunts them) and the item's.
		if f.at ~= nil and r.what ~= nil then
			if role == "hunt" then
				pcall(function() require("qscript").add_spot(r.what, f.at) end)
			else
				WH.add_item_spot(r.what, f.at, f.by or WH.YOU)
			end
		end
	end
	if f.label ~= nil then
		j.label = f.label
	end
	WH.save()
	return j[role]
end
-- The place of a role: a giver's or hand-in's (theirs as kept by name when the role has none), the last of a hunt's
-- or collect's spots. And where it came from.
function WH.role_place(r, role)
	if r == nil then
		return nil
	elseif role == "giver" or role == "turnin" then
		-- (Big Brother's own data gives way to where you or the game put them.)
		local at, by = nil, nil
		if r.at == nil or r.by == WH.DATA then
			at, by = WH.person_known(r.name or "")
		end
		if at == nil and r.at ~= nil then
			return r.at, r.by
		elseif at == nil then
			at, by = WH.person(r.name or "")
		end
		return at, by
	end
	local s = r.spots and r.spots[#r.spots]
	if s ~= nil then
		return s.at, s.by
	end
	if role == "collect" and r.what ~= nil then
		local at, by = WH.item_spot(r.what)
		return at, by
	end
	return nil
end
function WH.clear_role(jk, role)
	local j = WH.job(jk)
	if j ~= nil then
		j[role] = nil
		WH.save()
	end
end

-- A place in words: "34.1S 80.7E", or "in a dungeon (0x00560124)".
function WH.words(at)
	if at == nil then
		return "not known"
	end
	local ok, n, e = pcall(function() return require("travel").coords(at) end)
	if ok and n ~= nil then
		return string.format("%.1f%s %.1f%s", math.abs(n), n < 0 and "S" or "N", math.abs(e), e < 0 and "W" or "E")
	end
	local nm = nil
	pcall(function() nm = require("qscript").place_name(at) end)
	if at.cell ~= nil and math.floor(at.cell / 0x10000) == require("restock").MARKET then
		return "Marketplace"
	elseif nm == "the step's dungeon" then
		nm = nil
	end
	return nm or (at.cell and "indoors") or "?"
end
WH.BY_WORDS = { you = "yours", seen = "seen in game", data = "Big Brother's data" }

-- Learning from the game -----------------------------------------------------------------------------------

-- "Dec Kane tells you, ..." (an NPC talking to you, by you or by Big Brother): where they stand is seen; and a kill
-- task in what they say is theirs ("...slay 50000 Hell Bovines..."). "You have killed 44507 Hell Bovines! You must
-- kill 50000 to complete your task.": how far along, and once it's done, handed in.
local function spoken_by(text)
	local who, said = string.match(text, '^(.-) tells you, "(.*)$')
	if who == nil then
		who, said = string.match(text, '^(.-) says, "(.*)$')
	end
	if said ~= nil then
		said = string.gsub(said, '"%s*$', "")
	end
	return who, said
end
WH.spoken_by = spoken_by
function WH.hear(e)
	local text = string.gsub(tostring(e.text or ""), "%s+$", "")
	if string.find(text, "[Big Brother]", 1, true) or string.find(text, "[Tank]", 1, true) or e.kind == "tell_sent"
		or e.kind == "channel" or e.kind == "channel_sent" then
		return
	end
	local ok, Z = pcall(require, "lazy")
	if not ok then
		return
	end
	local who, said = spoken_by(text)
	if who ~= nil and not string.find(who, "^%[") then
		local o = npc_named(who, 40)
		if o ~= nil then
			WH.saw(o)
			local t = Z.task_of(said or "")
			if t ~= nil and t.count ~= nil then
				WH.set_task_giver(t.many or t.monster, o.name, WH.SEEN)
				local tk = WH.task(t.many or t.monster)
				tk.count, tk.given = tk.count or t.count, os.time()
				WH.save()
			end
		end
		return
	end
	local k, name, all, done = Z.progress(text)
	if k ~= nil then
		WH.progress(name, k, all, done)
	end
end
-- A kill task's count from the game.
function WH.progress(name, k, all, done)
	local d = WH.data()
	local t = d.tasks[one(name)] or { monster = name, many = name }
	d.tasks[one(name)] = t
	local was_done = t.done
	t.many, t.k, t.count, t.at = name, k, all, os.time()
	t.done = done or (all ~= nil and k >= all) or nil
	-- (Saved now and then: a line comes with every kill.)
	if t.done ~= was_done or os.time() - (t.saved or 0) > 60 then
		t.saved = os.time()
		WH.save()
	end
	WH.changed = true
	if t.done and not was_done then
		WH.task_done(t)
	end
end
C.on("chat.line", function(e)
	if C.loaded then
		WH.hear(e)
	end
end)

-- An item into the pack that a job or the store knows of (a quest item off a corpse): where it was is seen.
C.on("inventory.item_added", function(e)
	if not C.loaded or D == nil then
		return
	end
	local ok, o = pcall(function() return game.world:get(e.id) end)
	if not ok or o == nil or o.name == nil then
		return
	end
	-- (Known to the store, or an item a quest script collects or loots: Darshmaul's Finger, looted by hand many
	-- times, was never learned, as nothing had told the store of it.)
	local known = WH.data().items[key(o.name)] ~= nil
	if not known then
		local okq, QS = pcall(require, "qscript")
		known = okq and QS.scripts_ready and QS.is_item(o.name) or false
	end
	if known then
		local _, by = WH.item_spot(o.name)
		if by ~= WH.YOU then
			WH.add_item_spot(o.name, game.player.position, WH.SEEN)
		end
	end
end)

-- Handing a kill task in -------------------------------------------------------------------------------

-- Whether Big Brother hands a kill task in by itself when the game says it's done (on unless turned off).
function WH.handing_in()
	return C.S.task_handin ~= false
end
function WH.task_done(t)
	if not WH.handing_in() then
		C.say("Kill task done: %s %s. (Hand in kill tasks by themselves is off: Quest Knowledge Base, Kill tasks.)", tostring(t.k), tostring(t.many))
		return
	end
	-- Lazy Mode doing this very task hands it in itself.
	local Z = require("lazy")
	if Z.on and Z.task ~= nil and one(Z.task.many or Z.task.monster or "") == one(t.many or t.monster) then
		return
	end
	WH.pending = t
	C.say("Kill task done: %s %s. Big Brother hands it in as soon as nothing else is going on.", tostring(t.k), tostring(t.many))
end
-- What's keeping a hand-in from going now, or nil.
function WH.held()
	local Z, QS = require("lazy"), require("qscript")
	local h = game.player.health
	if not C.in_world() or (h ~= nil and (h.current or 1) <= 0) then
		return "not in the world, or dead"
	elseif C.job ~= nil then
		return "busy with " .. tostring(C.job)
	elseif Z.on or QS.running ~= nil or require("johnloop").running or require("loops").running ~= nil or require("callouts").busy ~= nil then
		return "Lazy Mode, a quest script, a loop or a callout is running"
	elseif QS.attacked() or (h ~= nil and (h.max or 0) > 0 and h.current < h.max * 0.6) then
		return "in a fight"
	end
	return nil
end
function WH.tick()
	if WH.pending ~= nil and not WH.busy and WH.held() == nil then
		local t = WH.pending
		WH.pending, WH.busy = nil, true
		C.spawn("hand in", function()
			local good, err = pcall(WH.hand_in, t)
			WH.busy = false
			if not good then
				C.say("Kill task hand-in stopped: %s", tostring(err))
			end
		end)
	end
end
-- To whoever the task is handed in to, a word with them, and back where you were (hunting again, if you were).
-- In a task. Answers whether it was handed in.
function WH.hand_in(t)
	local who, from = WH.giver_for(t.many or t.monster)
	if who == nil then
		C.say("Kill task %s is done, but who to hand it in to isn't known. Talk to them once (Big Brother sees who gives a task), or set them in the Quest Knowledge Base.", tostring(t.many))
		return false
	end
	local at = WH.person(who)
	if at == nil and npc_named(who, 200) == nil then
		C.say("Kill task %s is done: hand it in to %s, but where %s stands isn't known yet. Go there once (Big Brother sees them when they talk to you), or set them in the Quest Knowledge Base.",
			tostring(t.many), who, who)
		return false
	end
	local QS, T = require("qscript"), require("tank")
	local back, was = WH.place(game.player.position), C.tank.mode
	local began = os.clock()
	C.say("Kill task %s done: handing it in to %s (%s), then back.", tostring(t.many), who, WH.BY_WORDS[from] or from)
	if was == "hunting" then
		pcall(function() T.ask("bb_do", { what = "monitor" }) end)
		task.sleep(1500)
	end
	local ok, why = QS.DO.talk({ op = "talk", a = who, at = at, line = "talk " .. who })
	pcall(function() require("telemetry").event("hand_in", { task = t.many, to = who, ok = ok == true, why = ok and "" or tostring(why) }) end)
	if ok then
		t.done, t.k, t.handed = nil, 0, os.time()
		WH.save()
		C.say("Kill task %s handed in to %s.", tostring(t.many), who)
	else
		C.say("Kill task %s: couldn't hand it in to %s: %s.", tostring(t.many), who, tostring(why))
	end
	if C.halted(began) then
		return ok
	end
	if back ~= nil and C.in_world() then
		pcall(QS.DO.go, { op = "go", at = back, line = "go back" })
	end
	if was == "hunting" then
		pcall(function() T.hunt(true) end)
	end
	return ok
end
-- Hand In Now, from the window: the task named, whatever its count.
function WH.hand_in_now(monster)
	local t = WH.task(monster)
	if t == nil then
		return
	end
	WH.pending = t
	local why = WH.held()
	if why ~= nil then
		C.say("Kill task %s: handed in as soon as Big Brother is free (%s).", tostring(t.many), why)
	end
end

return WH
