-- The Quest Knowledge Base: every quest, daily, guide entry, person, item and monster Big Brother knows of, looked up in
-- one place, each with what you set over it. (27 Dec: "some sort of database or inventory of all of the quest, dailies,
-- points of interests ... so that any user can always update any of the quest information", and "those changes belong to
-- that end user ... not to be shared or distributed".)
--
-- What's known comes from, the better first:
--   yours   set in the window: kept in store.world.bigbrother_where (where.lua's), on this PC only. Never sent, never in
--           chat, never in Collect Logs or the telemetry.
--   seen    what Big Brother saw in the game (where.lua)
--   data    what Big Brother comes with: the dailies, the guide, the quest scripts, the retail quests, places.txt, and
--           questdata/knowledge.txt; then the live info's own `know` lines, in the same words.
-- Everything that needs a place, a timer, a monster's name or a quest's steps reads it through here or where.lua: Lazy
-- Mode, quest scripts, callouts, loops and trips all see a change at once.

local C = require("core")
local WH = require("where")
local KB = { changed = true, rev = 0, shown = {}, more = 0 }

KB.FILTERS = { "Everything", "Dailies", "Conquest guide", "Quests", "People", "Items and monsters", "Portals", "Mine" }
KB.MOST = 120 -- rows shown; the rest are found by typing
KB.UNDOS = 20
-- The facts of a quest that can be set, and whether they're numbers.
KB.FACTS = { level = true, enl = true, hours = true, reward = false, note = false }

local function trim(s)
	return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end
local low = string.lower
local function copy(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in pairs(v) do
		out[k] = copy(x)
	end
	return out
end
local function same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for k, v in pairs(a) do
		if not same(v, b[k]) then
			return false
		end
	end
	for k in pairs(b) do
		if a[k] == nil then
			return false
		end
	end
	return true
end

-- What Big Brother comes with ------------------------------------------------------------------------------

-- One `know` line: "know <key> :: <field> = <value>", the key a daily's ("daily:edric") or a quest's ("quest:<title>").
--   giver, turnin   Name @ place         hunt, collect   What @ place (either part alone will do)
--   steps           a quest script's steps, ; between     level, enl, hours, reward, note
-- And "called <what an NPC calls it> = <the monster's name in the game>". Answers whether it could be read.
function KB.parse_line(word, rest, into)
	into.know, into.called = into.know or {}, into.called or {}
	if word == "called" then
		local a, b = string.match(rest, "^(.-)%s*=%s*(.+)$")
		if a == nil or a == "" then
			return false
		end
		into.called[require("lazy").plain(a)] = trim(b)
		return true
	end
	local key, field, v = string.match(rest, "^(.-)%s+::%s+(%a+)%s*=%s*(.+)$")
	if key == nil or (string.sub(key, 1, 6) ~= "daily:" and string.sub(key, 1, 6) ~= "quest:") then
		return false
	end
	local val = nil
	if field == "giver" or field == "turnin" or field == "hunt" or field == "collect" then
		local what, where = string.match(v, "^(.-)%s*@%s*(.+)$")
		what = trim(what or v)
		local at = where ~= nil and require("qscript").parse_place(where) or nil
		if where ~= nil and at == nil then
			return false
		elseif field == "giver" or field == "turnin" then
			val = what ~= "" and { name = what, at = at, by = WH.DATA } or nil
		else
			val = { what = what ~= "" and what or nil, by = WH.DATA, spots = at ~= nil and { { at = at, by = WH.DATA } } or {} }
		end
	elseif field == "steps" then
		val = KB.good_steps(v) and v or nil
	elseif KB.FACTS[field] == true then
		val = tonumber(v)
	elseif KB.FACTS[field] == false then
		val = v
	end
	if val == nil then
		return false
	end
	local k = low(key)
	into.know[k] = into.know[k] or {}
	into.know[k][field] = val
	into.know[k].title = into.know[k].title or string.sub(key, 7)
	return true
end
-- A quest's steps as kept, apart: a line each, or with " || " between (the live info's one line), or the plain ones with ;.
function KB.split(text)
	text = tostring(text or "")
	local sep = string.find(text, "\n", 1, true) and "\n" or string.find(text, "||", 1, true) and "||" or ";"
	local out, from = {}, 1
	while true do
		local i = string.find(text, sep, from, true)
		local one = trim(string.sub(text, from, (i or #text + 1) - 1))
		if one ~= "" then
			out[#out + 1] = one
		end
		if i == nil then
			return out
		end
		from = i + #sep
	end
end
-- A step as it's kept and shared: its whole line, and the write-up's words for it.
function KB.full_line(st)
	return (st.full or st.line) .. (st.hint ~= nil and " ~~ " .. (string.gsub(st.hint, "[%c]+", " ")) or "")
end
-- Whether every step can be done by this version; and the steps.
function KB.good_steps(text)
	local QS, out = require("qscript"), {}
	for _, line in ipairs(KB.split(text)) do
		local s = QS.parse_step(line)
		if s == nil or QS.DO[s.op] == nil then
			return nil
		end
		out[#out + 1] = s
	end
	return #out > 0 and out or nil
end

local shipped = nil
function KB.shipped()
	if shipped == nil then
		shipped = { know = {}, called = {}, bad = {}, portals = {}, renamed = {} }
		for line in string.gmatch(files.package("questdata/knowledge.txt") or "", "[^\r\n]+") do
			local word, rest = string.match(line, "^(%a+)%s+(.+)$")
			if word == "renamed" then
				local a, b = string.match(rest, "^(.-)%s*=%s*(.-)%s*$")
				if a ~= nil and b ~= "" then
					shipped.renamed[low(a)], shipped.renamed[low(b)] = b, a
				else
					shipped.bad[#shipped.bad + 1] = line
				end
			elseif word == "portal" then
				local k = require("portals").parse(trim(rest))
				shipped.portals[#shipped.portals + 1] = k
				if k == nil then
					shipped.bad[#shipped.bad + 1] = line
				end
			elseif (word == "know" or word == "called") and not KB.parse_line(word, trim(rest), shipped) then
				shipped.bad[#shipped.bad + 1] = line
			end
		end
	end
	return shipped
end
-- Whether Big Brother came with anything here at all (asked for every daily, several times each: with nothing to look
-- in, nothing's done). Looked at again when the knowledge base changes.
local any, any_rev = false, -1
function KB.has_data()
	if any_rev ~= KB.rev then
		any_rev = KB.rev
		local l = require("live").data().know
		any = next(KB.shipped().know) ~= nil or (l ~= nil and next(l) ~= nil)
	end
	return any
end
local function base(jk, field)
	if not KB.has_data() then
		return nil
	end
	local l, own_data = require("live").data().know, KB.shipped().know
	local k = low(jk)
	local v = l ~= nil and l[k] ~= nil and l[k][field] or nil
	if v == nil then
		local s = own_data[k]
		v = s ~= nil and s[field] or nil
	end
	return v
end
-- A role as Big Brother's own data has it (where.lua asks when neither you nor the game said).
function KB.base_role(jk, role)
	return base(jk, role)
end
function KB.called(plain)
	local l = require("live").data().called
	return l ~= nil and l[plain] or KB.shipped().called[plain]
end

-- Yours ----------------------------------------------------------------------------------------------------

local function own()
	local d = WH.data()
	d.steps, d.mine, d.undo, d.portals = d.steps or {}, d.mine or {}, d.undo or {}, d.portals or {}
	return d
end
-- Something of the knowledge base changed: whatever was made from it is made again.
function KB.touch()
	KB.rev = KB.rev + 1
	KB.changed, WH.changed = true, true
	require("guide").refresh()
	require("quests").remake()
	require("qscript").kb_changed()
end
-- Runs `fn`, which changes something, and keeps what it was for Undo.
function KB.edit(label, fn)
	local d = own()
	local function parts()
		C.S.my_spots = C.S.my_spots or {}
		return { jobs = d.jobs, people = d.people, items = d.items, steps = d.steps, mine = d.mine, portals = d.portals, spots = C.S.my_spots }
	end
	local before = copy(parts())
	local r = fn()
	local was = {}
	for name, now in pairs(parts()) do
		for k, v in pairs(before[name]) do
			if not same(v, now[k]) then
				was[#was + 1] = { part = name, key = k, old = v }
			end
		end
		for k in pairs(now) do
			if before[name][k] == nil then
				was[#was + 1] = { part = name, key = k }
			end
		end
	end
	if #was > 0 then
		d.undo[#d.undo + 1] = { label = label, was = was }
		while #d.undo > KB.UNDOS do
			table.remove(d.undo, 1)
		end
		WH.save()
		KB.touch()
	end
	return r, #was > 0
end
-- What Undo would take back, or nil.
function KB.last()
	local u = own().undo
	return u[#u] and u[#u].label or nil
end
function KB.undo()
	local d = own()
	local u = table.remove(d.undo)
	if u == nil then
		return nil
	end
	local spots = false
	for _, w in ipairs(u.was) do
		if w.part == "spots" then
			C.S.my_spots = C.S.my_spots or {}
			C.S.my_spots[w.key] = copy(w.old)
			spots = true
		else
			d[w.part][w.key] = copy(w.old)
		end
	end
	if spots then
		C.save()
	end
	WH.save()
	KB.touch()
	return u.label
end

-- A fact of a quest (level, enl, hours, reward, note): yours, else Big Brother's own; and where it's from.
function KB.fact(jk, field)
	local j = WH.job(jk)
	local v = j ~= nil and j.facts ~= nil and j.facts[field] or nil
	if v ~= nil then
		return v, WH.YOU
	end
	v = base(jk, field)
	return v, v ~= nil and WH.DATA or nil
end
-- `v` nil: Big Brother's own again.
function KB.set_fact(jk, field, v)
	local j = WH.job(jk, true)
	j.facts = j.facts or {}
	j.facts[field] = v
	if next(j.facts) == nil then
		j.facts = nil
	end
end
-- Your notes: nobody else's business. Kept as you type (WH.save by the window, a moment later).
function KB.notes(jk)
	local j = WH.job(jk)
	return j ~= nil and j.notes or ""
end
function KB.set_notes(jk, text)
	local j = WH.job(jk, true)
	j.notes = trim(text) ~= "" and text or nil
end

-- Steps ----------------------------------------------------------------------------------------------------

-- The quest script by that title as you wrote it, else as knowledge.txt or the live info has it; or nil (the shipped
-- scripts are qscript.lua's).
local made, made_rev = {}, -1
function KB.script(title)
	if made_rev ~= KB.rev then
		made, made_rev = {}, KB.rev
	end
	local k = low(title or "")
	if made[k] == nil then
		local s = own().steps[k]
		local text = s ~= nil and s.text or base("quest:" .. k, "steps")
		local steps = text ~= nil and KB.good_steps(text) or nil
		-- (Yours are said and logged as they run without their places: Collect Logs keeps what's said.)
		for _, st in ipairs(s ~= nil and steps or {}) do
			st.full, st.line = st.line, string.match(st.line, "^(.-)%s+@%s") or (st.op == "go" and "go there") or st.line
		end
		made[k] = steps ~= nil and { name = s and s.title or title, steps = steps, yours = s ~= nil, lent = s == nil } or false
	end
	return made[k] or nil
end
-- Every title with steps of yours or of the knowledge base's.
function KB.titles()
	local out = {}
	for _, s in pairs(own().steps) do
		out[s.title] = true
	end
	for _, from in ipairs({ KB.shipped().know, require("live").data().know or {} }) do
		for k, v in pairs(from) do
			if v.steps ~= nil and string.sub(k, 1, 6) == "quest:" and own().steps[string.sub(k, 7)] == nil then
				out[v.title] = true
			end
		end
	end
	return out
end
-- Your steps for a quest, a list of lines (nil or none: Big Brother's own again).
function KB.set_steps(title, lines)
	local d = own()
	local text = nil
	if lines ~= nil and #lines > 0 then
		-- (; between, as always, unless a step has one of its own.)
		local own_sign = false
		for _, l in ipairs(lines) do
			own_sign = own_sign or string.find(l, ";", 1, true) ~= nil or string.find(l, "||", 1, true) ~= nil
		end
		text = table.concat(lines, own_sign and "\n" or "; ") .. (own_sign and "\n" or "")
	end
	d.steps[low(title)] = text ~= nil and { title = title, text = text } or nil
	-- (Where the old steps had got to is no place in the new ones.)
	if C.S.qs_at ~= nil and require("qscript").running ~= title then
		C.S.qs_at[title] = nil
	end
end

-- The steps as they're picked in the window: what it's called, the script's word, and what it asks for.
KB.STEPS = {
	{ "Talk to", "talk", a = "Who" }, { "Go to a place", "go" }, { "Kill", "kill", a = "Monster", n = true },
	{ "Collect from monsters", "collect", a = "Item", b = "From (monster)", n = true }, { "Loot from a corpse", "loot", a = "Item", b = "From (monster)" },
	{ "Pick up", "pickup", a = "Item" }, { "Give", "give", a = "Item", b = "To (who)", need_b = true }, { "Use", "use", a = "What" },
	{ "Use an item on", "useon", a = "Item", b = "On (what)", need_b = true }, { "Go through a portal", "portal", a = "Portal's name" },
	{ "Clear out", "clear", a = "Monster" }, { "Recall to the lifestone (/ls)", "recall", none = true },
	{ "Lifestone Recall spell", "recall spell", none = true }, { "Wait (seconds)", "wait", n = true, none = true },
}
function KB.place_text(p)
	if p.cell ~= nil then
		return string.format("0x%08X %.3f %.3f %.3f", p.cell, p.x or 0, p.y or 0, p.z or 0)
	end
	return string.format("%.2f%s %.2f%s", math.abs(p.ns), p.ns < 0 and "S" or "N", math.abs(p.ew), p.ew < 0 and "W" or "E")
end
-- A step's line from what was picked, or nil and what's missing.
function KB.step_line(kind, a, b, n, at)
	local k = nil
	for _, s in ipairs(KB.STEPS) do
		if s[1] == kind then
			k = s
		end
	end
	if k == nil then
		return nil, "pick what the step does"
	end
	-- (; @ > and # are the steps' own signs.)
	a, b = trim(string.gsub(a or "", "[;@>#]", " ")), trim(string.gsub(b or "", "[;@>#]", " "))
	n = math.max(1, math.floor(tonumber(n) or 1))
	local w, line = k[2], nil
	if w == "go" then
		return at ~= nil and ("go " .. KB.place_text(at)) or nil, "a place: stand there and choose Where I stand"
	elseif w == "wait" then
		return "wait " .. n
	elseif k.none then
		return w
	elseif a == "" then
		return nil, low(k.a) .. ": select it in the game and press Use Selected, or type its name"
	elseif k.need_b and b == "" then
		return nil, low(k.b)
	end
	if w == "give" or w == "useon" then
		line = w .. " " .. a .. " > " .. b
	elseif w == "kill" then
		line = n > 1 and string.format("kill %s x %d", a, n) or "kill " .. a
	elseif w == "collect" then
		if b == "" then
			return nil, "the monster it comes from"
		end
		line = string.format("collect %s x %d from %s", a, n, b)
	elseif w == "loot" then
		line = "loot " .. a .. (b ~= "" and (" from " .. b) or "")
	else
		line = w .. " " .. a
	end
	return line .. (at ~= nil and (" @ " .. KB.place_text(at)) or "")
end
-- (The worked-out steps' own kinds, as Guide Me says them, without the place.)
function KB.said(s)
	return require("maker").plain({ op = s.op, a = s.a, b = s.b, n = s.n })
end
-- A step in plain words, and its place.
function KB.step_words(s)
	local a, b, n = s.a or "", s.b or "", s.n or 1
	local w = s.op == "talk" and "Talk to " .. a or s.op == "go" and "Go there" or s.op == "kill" and ("Kill " .. (n > 1 and (n .. " ") or "") .. a)
		or s.op == "collect" and string.format("Collect %d %s from %s", n, a, b) or s.op == "loot" and ("Loot " .. a .. (b ~= "" and (" from " .. b) or ""))
		or s.op == "pickup" and "Pick up " .. a .. (n > 1 and string.format(" (number %d)", n) or "") or s.op == "grab" and "Grab " .. a or s.op == "give" and ("Give " .. a .. " to " .. b) or s.op == "use" and "Use " .. a
		or s.op == "useon" and ("Use " .. a .. " on " .. b) or s.op == "portal" and "Through the portal: " .. a or s.op == "clear" and "Clear out " .. a
		or s.op == "recall" and (string.find(low(s.line or ""), "spell", 1, true) and "Lifestone Recall spell" or "Recall to the lifestone (/ls)")
		or s.op == "wait" and string.format("Wait %d seconds", n) or s.op == "you" and "You: " .. a
		or (s.op == "seek" or s.op == "sweep" or s.op == "round" or s.op == "useitem" or s.op == "have" or s.op == "combine") and KB.said(s) or trim(string.gsub(s.line or s.op, "%s+@%s+.*$", ""))
	return w, s.at ~= nil and WH.words(s.at) or ""
end

-- Everything, in one list ----------------------------------------------------------------------------------

-- Whether you changed anything of it (or wrote notes).
function KB.is_mine(e)
	local d = own()
	if e.mine or (e.script_name ~= nil and d.steps[low(e.script_name)] ~= nil) or d.steps[low(e.name)] ~= nil then
		return true
	end
	if e.kind == "person" then
		local p = d.people[WH.key(e.name)]
		if p ~= nil and p.by == WH.YOU then
			return true
		end
	elseif e.kind == "monster" then
		return e.part ~= nil or #((C.S.my_spots or {})[low(e.name)] or {}) > 0
	elseif e.kind == "portal" then
		return WH.portal_spot(e.name) ~= nil
	elseif e.kind == "item" then
		local _, by = WH.item_spot(e.name)
		if by == WH.YOU then
			return true
		end
	end
	local j = d.jobs[e.jk]
	if j == nil then
		return false
	elseif j.notes ~= nil or j.facts ~= nil or j.things ~= nil then
		return true
	end
	for _, role in ipairs(WH.ROLES) do
		local r = j[role]
		if r ~= nil and (r.by == WH.YOU or r.spots ~= nil) then
			return true
		end
	end
	return false
end
KB.KIND_WORDS = { daily = "Daily", guide = "Conquest guide", quest = "Quest", person = "Person", item = "Item", monster = "Monster", portal = "Portal", place = "Place" }
local FILTER_OF = { daily = "Dailies", guide = "Conquest guide", quest = "Quests", person = "People", item = "Items and monsters", monster = "Items and monsters", portal = "Portals" }

local index, index_rev = nil, -1
-- The list, made in a task (a little a frame) and kept until something changes.
function KB.build()
	local Q, G, QS, RQ = require("quests"), require("guide"), require("qscript"), require("retail")
	pcall(RQ.load)
	local rev = KB.rev
	local out, by = {}, {}
	local function add(e)
		C.breathe(2)
		e.low = low(e.name .. " " .. (e.words or ""))
		out[#out + 1] = e
		by[low(e.name)] = by[low(e.name)] or e
		return e
	end
	local have = {}
	for _, hidden in ipairs({ false, true }) do
		for _, d in ipairs(Q.list(hidden)) do
			if d.count == nil and not have[d.key] then
				have[d.key] = true
				add({ kind = "daily", name = d.name, jk = "daily:" .. d.key, key = d.key, words = d.who })
			end
		end
	end
	for _, g in ipairs(G.all()) do
		if not have[g.key] then
			have[g.key] = true
			add({ kind = "guide", name = g.name, jk = "daily:" .. g.key, key = g.key, guide = g.id, words = (g.who or "") .. " " .. (g.reward or "") })
		else
			for _, e in ipairs(out) do
				if e.key == g.key then
					e.guide = g.id
				end
			end
		end
	end
	local names = {}
	for name in pairs(QS.all()) do
		names[#names + 1] = name
	end
	C.sort(names, function(a, b) return a < b end)
	for _, name in ipairs(names) do
		local e = by[low(name)]
		if e ~= nil then
			e.script_name = name
		else
			add({ kind = "quest", name = name, jk = "quest:" .. (string.match(name, "^(.-) / ") or name), script_name = name })
		end
	end
	for _, q in ipairs(RQ.list) do
		local e = by[low(q.title)]
		if e ~= nil then
			e.retail = e.retail or q
			C.breathe(1)
		else
			add({ kind = "quest", name = q.title, jk = "quest:" .. q.title, retail = q, words = q.who .. " " .. q.at .. " " .. q.reward })
		end
	end
	for id, m in pairs(own().mine) do
		if by[low(m.name)] == nil then
			add({ kind = m.kind or "quest", name = m.name, jk = "quest:" .. m.name, mine = id })
		else
			by[low(m.name)].mine = id
		end
	end
	for _, p in ipairs(WH.people()) do
		add({ kind = "person", name = p.name, jk = "person:" .. low(p.name) })
	end
	for _, it in ipairs(WH.items()) do
		add({ kind = "item", name = it.name, jk = "item:" .. low(it.name), words = it.from })
	end
	for k in pairs(C.S.my_spots or {}) do
		if string.find(k, " > ", 1, true) == nil then
			add({ kind = "monster", name = (string.gsub(k, "%f[%a]%a", string.upper)), jk = "monster:" .. k, part = k })
		end
	end
	-- (Every portal seen, scanned or set.)
	local P = require("portals")
	local function portal(name)
		local short = P.short(name)
		if #short > 2 and not by["portal " .. low(short)] then
			by["portal " .. low(short)] = true
			add({ kind = "portal", name = name, jk = "portal:" .. low(short), words = "portal" })
		end
	end
	for _, k in ipairs(P.list()) do
		portal(k.name)
	end
	for _, p in pairs(own().portals) do
		portal(p.name)
	end
	index, index_rev = out, rev
	return out
end
-- (In a task: the list made if it hasn't been, so KB.find_name knows them all.)
function KB.ready()
	if index == nil or index_rev ~= KB.rev then
		KB.build()
	end
end
function KB.find_name(name)
	for _, e in ipairs(index or {}) do
		if low(e.name) == low(name) then
			return e
		end
	end
	return nil
end
-- Quest items of the game's data (facts_items.txt), by a part of their name.
local function items_like(words, have, out)
	local text, from, n = require("maker").items_text(), 1, 0
	while n < 40 do
		local i = string.find(text, words, from, true)
		if i == nil then
			return
		end
		C.breathe(2)
		local a = i
		while a > 1 and string.byte(text, a - 1) ~= 10 do
			a = a - 1
			if i - a > 80 then
				break
			end
		end
		local eol = string.find(text, "\n", i, true) or #text
		local tab = string.find(text, "\t", a, true) or eol
		if i < tab and i - a <= 80 then
			local name = string.sub(text, a, tab - 1)
			if not have[name] and string.sub(name, 1, 1) ~= "#" then
				have[name] = true
				n = n + 1
				name = string.match(string.sub(text, tab + 1, eol), "^([^\t\n]+)") or name
				out[#out + 1] = { kind = "item", name = name, jk = "item:" .. low(name) }
			end
		end
		from = eol
	end
end
-- People and portals Big Brother's own data places (places.txt), by a part of their name.
local function placed(words, have, out, want)
	local PL = require("places")
	local text, from, n, looked = PL.text(), 1, 0, 0
	while n < 40 and looked < 600 do
		local i = string.find(text, words, from, true)
		if i == nil then
			return
		end
		looked = looked + 1
		-- (Only in the line's first column, the name in small letters.)
		local tab = string.find(text, "\t", i, true) or #text
		local head = string.sub(text, math.max(1, i - 80), i - 1)
		local tail = string.match(head, "([^\n]*)$") or ""
		local eol = string.find(text, "\n", i, true) or #text
		if tab < eol and not string.find(tail, "\t", 1, true) then
			local name, kind = string.match(string.sub(text, tab + 1, eol), "^([^\t]+)\t([^\t]+)\t")
			local portal = kind == "Portal"
			local id = portal and "portal " .. low(require("portals").short(name or "")) or low(name or "")
			if name ~= nil and (kind == "NPC" or portal) and (want == nil or want == kind) and not have[id] then
				have[id] = true
				n = n + 1
				out[#out + 1] = portal and { kind = "portal", name = name, jk = "portal:" .. string.sub(id, 8) } or { kind = "person", name = name, jk = "person:" .. low(name) }
			end
		end
		from = eol
		C.breathe(3)
	end
end
-- Looks up `words` in `filter`, in a task; the answer is KB.shown (and how many more there are, KB.more).
function KB.search(words, filter)
	local list = (index ~= nil and index_rev == KB.rev) and index or KB.build()
	words = low(trim(words))
	filter = filter or KB.FILTERS[1]
	local first, rest, n, have = {}, {}, 0, {}
	for i, e in ipairs(list) do
		if e.kind == "person" or e.kind == "item" then
			have[low(e.name)] = true
		elseif e.kind == "portal" then
			have["portal " .. string.sub(e.jk, 8)] = true
		end
		local mine = nil
		local hit = words == "" or string.find(e.low, words, 1, true) ~= nil
		if not hit and #words >= 3 then
			hit = string.find(low(KB.notes(e.jk)), words, 1, true) ~= nil
		end
		if hit and filter == "Mine" then
			mine = KB.is_mine(e)
			hit = mine
		elseif hit and filter ~= KB.FILTERS[1] then
			hit = FILTER_OF[e.kind] == filter
		end
		if hit then
			n = n + 1
			-- (Those whose name starts with the words first.)
			if words ~= "" and string.sub(low(e.name), 1, #words) == words then
				first[#first + 1] = e
			elseif #rest < KB.MOST then
				rest[#rest + 1] = e
			end
		end
		if i % 20 == 0 then
			C.breathe(4)
		end
	end
	for _, e in ipairs(rest) do
		first[#first + 1] = e
	end
	if #words >= 3 and (filter == KB.FILTERS[1] or filter == "People" or filter == "Portals" or filter == "Items and monsters") then
		local had = #first
		if filter == KB.FILTERS[1] or filter == "Items and monsters" then
			items_like(words, have, first)
		end
		if filter ~= "Items and monsters" then
			placed(words, have, first, filter == "People" and "NPC" or filter == "Portals" and "Portal" or nil)
		end
		n = n + #first - had
	end
	while #first > KB.MOST do
		table.remove(first)
	end
	KB.shown, KB.more = first, math.max(0, n - #first)
	KB.changed = true
	return first
end

-- Entries of your own ----------------------------------------------------------------------------------------

-- A new quest of yours. Answers its entry, or nil and why not.
function KB.new(name)
	name = trim(string.gsub(name or "", "[;@>#]", " "))
	if #name < 3 then
		return nil, "type its name in the Find box first"
	end
	local e = KB.find_name(name)
	if e ~= nil then
		return e, "there already"
	end
	KB.edit("the new entry " .. name, function()
		own().mine[low(name)] = { name = name, kind = "quest", t = os.time() }
	end)
	return { kind = "quest", name = name, jk = "quest:" .. name, mine = low(name) }
end
-- Everything you set for an entry taken off, your notes aside: Big Brother's own again.
function KB.restore(e)
	return select(2, KB.edit("everything you'd set for " .. e.name, function()
		local d = own()
		local j = d.jobs[e.jk]
		if j ~= nil then
			d.jobs[e.jk] = j.notes ~= nil and { notes = j.notes } or nil
		end
		-- (The portals its steps go by, too: set on its page, they're put back from it.)
		for _, st in ipairs(j ~= nil and (require("sheet").script(e.script_name or e.name) or {}).steps or {}) do
			if st.op == "portal" then
				WH.set_portal(st.a, nil)
			end
		end
		KB.set_steps(e.script_name or e.name, nil)
		if e.kind == "person" then
			d.people[WH.key(e.name)] = nil
		elseif e.kind == "item" then
			d.items[WH.key(e.name)] = nil
		elseif e.kind == "monster" then
			C.S.my_spots[e.part or low(e.name)] = nil
			C.save()
		elseif e.kind == "portal" then
			WH.set_portal(e.name, nil)
		end
		if e.mine then
			d.mine[e.mine] = nil
			d.jobs[e.jk] = nil
		end
	end))
end

return KB
