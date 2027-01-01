-- Sharing between players who choose to (28 Dec 05:35: "a way to export or share callouts, nav routes or quest information
-- ... so that I can then add them to my version of BB"). Nothing is ever sent: what you tick is written to one text file
-- in this plugin's share folder, and you give it to whom you like. A file someone gives you goes in the same folder; what's
-- in it is listed, against what you have, and only what you tick is added. A callout or loop added starts off.
-- Never in a file: your notes, your character's name, your timers and settings.
--
-- The file: "BIG BROTHER SHARE 1", then a line each: <kind><tab><a JSON object>. It is only ever read as data.
local C = require("core")
local WH = require("where")
local KB = require("kb")
local SH = { changed = true, ticks = {}, got = nil, got_ticks = {}, note = "", needs = true }

SH.HEAD = "BIG BROTHER SHARE 1"
SH.DIR = "share/"
SH.KINDS = { "Quest", "Callout", "Loop", "Route", "NPC place", "Item place", "Monster place", "Kill task", "Portal" }
local KNOWN = {}
for _, k in ipairs(SH.KINDS) do
	KNOWN[k] = true
end

local low = string.lower
local function trim(s)
	return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end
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

-- JSON, enough of it -------------------------------------------------------------------------------------
local ESC = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
-- (A nav route is one long string: made and read a piece at a time, or it runs past Pyreal's time budget.)
local function str(s)
	local out = {}
	for from = 1, math.max(1, #s), 500 do
		C.breathe(0.5)
		out[#out + 1] = string.gsub(string.sub(s, from, from + 499), '[%c"\\]', function(c) return ESC[c] or string.format("\\u%04x", string.byte(c)) end)
	end
	return '"' .. table.concat(out) .. '"'
end
local function encode(v)
	local t = type(v)
	if t == "string" then
		return str(v)
	elseif t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then
			return "null"
		end
		return v == math.floor(v) and string.format("%d", v) or string.format("%.4f", v)
	elseif t == "boolean" then
		return tostring(v)
	elseif t ~= "table" then
		return "null"
	end
	local out = {}
	if #v > 0 then
		for i, x in ipairs(v) do
			out[i] = encode(x)
		end
		return "[" .. table.concat(out, ",") .. "]"
	end
	local keys = {}
	for k in pairs(v) do
		keys[#keys + 1] = tostring(k)
	end
	table.sort(keys)
	for i, k in ipairs(keys) do
		out[i] = str(k) .. ":" .. encode(v[k])
	end
	return "{" .. table.concat(out, ",") .. "}"
end
local UNESC = { n = "\n", r = "\r", t = "\t", b = "", f = "", ["/"] = "/", ["\\"] = "\\", ['"'] = '"' }
local function decode(s)
	local at = 1
	local value
	local function skip()
		at = string.find(s, "[^ \t\r\n]", at) or #s + 1
	end
	local function text()
		at = at + 1
		local out = {}
		while true do
			if #out % 40 == 0 then
				C.breathe(2)
			end
			local q = string.find(s, '["\\]', at)
			if q == nil then
				error("a string without an end")
			end
			out[#out + 1] = string.sub(s, at, q - 1)
			if string.sub(s, q, q) == '"' then
				at = q + 1
				return table.concat(out)
			end
			local c = string.sub(s, q + 1, q + 1)
			if c == "u" then
				local n = tonumber(string.sub(s, q + 2, q + 5), 16) or 32
				out[#out + 1] = n < 128 and n >= 32 and string.char(n) or ""
				at = q + 6
			else
				out[#out + 1] = UNESC[c] or ""
				at = q + 2
			end
		end
	end
	local function list(close, depth, keyed)
		local out = {}
		at = at + 1
		skip()
		if string.sub(s, at, at) == close then
			at = at + 1
			return out
		end
		while true do
			skip()
			C.breathe(0.05)
			local k = #out + 1
			if keyed then
				if string.sub(s, at, at) ~= '"' then
					error("a name was expected")
				end
				k = text()
				skip()
				if string.sub(s, at, at) ~= ":" then
					error("a : was expected")
				end
				at = at + 1
			end
			out[k] = value(depth + 1)
			skip()
			local c = string.sub(s, at, at)
			at = at + 1
			if c == close then
				return out
			elseif c ~= "," then
				error("a , was expected")
			end
		end
	end
	value = function(depth)
		if depth > 12 then
			error("too deep")
		end
		skip()
		local c = string.sub(s, at, at)
		if c == "{" then
			return list("}", depth, true)
		elseif c == "[" then
			return list("]", depth, false)
		elseif c == '"' then
			return text()
		end
		local w = string.match(s, "^[%w%.%+%-]+", at)
		if w == nil then
			error("a value was expected")
		end
		at = at + #w
		if w == "true" then
			return true
		elseif w == "false" then
			return false
		elseif w == "null" then
			return nil
		end
		return tonumber(w) or error("not a number: " .. w)
	end
	return value(1)
end
SH.encode, SH.decode = encode, decode

-- Read from a file: each field checked, everything else dropped ----------------------------------------------
local function words(v, most)
	if type(v) ~= "string" then
		return nil
	end
	v = trim((string.gsub(v, "[%c]", " ")))
	return v ~= "" and string.sub(v, 1, most or 200) or nil
end
local function num(v, lo, hi)
	v = tonumber(v)
	return v ~= nil and v == v and v >= (lo or -1e9) and v <= (hi or 1e10) and v or nil
end
local function place(p)
	if type(p) ~= "table" then
		return nil
	elseif num(p.cell, 1, 0xFFFFFFFF) and num(p.x, -1e4, 1e4) and num(p.y, -1e4, 1e4) then
		return { cell = math.floor(p.cell), x = p.x, y = p.y, z = num(p.z, -1e4, 1e4) or 0 }
	elseif num(p.ns, -110, 110) and num(p.ew, -110, 110) then
		return { ns = p.ns, ew = p.ew }
	end
	return nil
end
local function places(list, most)
	local out = {}
	for _, p in ipairs(type(list) == "table" and list or {}) do
		local at = place(p)
		if at ~= nil and #out < (most or 20) then
			out[#out + 1] = at
		end
	end
	return out
end
local function steps(text)
	text = type(text) == "string" and string.sub(string.gsub(text, "[%c]", function(c) return c == "\n" and c or " " end), 1, 20000) or ""
	return trim(text) ~= "" and KB.good_steps(text) ~= nil and trim(text) .. (string.find(text, "\n", 1, true) and "\n" or "") or nil
end
local function names(list, most)
	local out = {}
	for _, n in ipairs(type(list) == "table" and list or {}) do
		out[#out + 1] = #out < most and words(n, 120) or nil
	end
	return out
end
local CLEAN = {}
CLEAN["Quest"] = function(d)
	local key = words(d.key)
	if key == nil or not string.find(key, "^%a+:.") then
		return nil
	end
	local out = { key = key, name = words(d.name, 120), mine = d.mine == true or nil, steps = steps(d.steps), facts = nil, info = nil }
	for _, r in ipairs({ "giver", "turnin" }) do
		local x = d[r]
		if type(x) == "table" and (words(x.name) or place(x.at)) then
			out[r] = { name = words(x.name, 80) or "", at = place(x.at) }
		end
	end
	for _, r in ipairs({ "hunt", "collect" }) do
		local x = d[r]
		if type(x) == "table" then
			out[r] = { what = words(x.what, 80), spots = places(x.spots, 6) }
			if out[r].what == nil and #out[r].spots == 0 then
				out[r] = nil
			end
		end
	end
	if type(d.facts) == "table" then
		local f = {}
		for k, isnum in pairs(KB.FACTS) do
			if isnum then
				f[k] = num(d.facts[k], 0, 1e5)
			else
				f[k] = words(d.facts[k], 400)
			end
		end
		out.facts = next(f) ~= nil and f or nil
	end
	if type(d.info) == "table" then
		local i = { npc = place(d.info.npc), spot = place(d.info.spot), who = words(d.info.who, 160), route = words(d.info.route, 120) }
		out.info = next(i) ~= nil and i or nil
	end
	return out.name ~= nil and out or nil
end
CLEAN["Callout"] = function(d)
	local out = { name = words(d.name, 60), words = words(d.words, 300) or "", steps = steps(d.steps) or "", daily = words(d.daily, 120), quest = words(d.quest, 160) }
	return out.name ~= nil and out or nil
end
CLEAN["Loop"] = function(d)
	local out = { name = words(d.name, 80), items = names(d.items, 200), hours = num(d.hours, 0.25, 1000) or 20, when = d.when == "ready" and "ready" or nil, market = d.market ~= false }
	return out.name ~= nil and #out.items > 0 and out or nil
end
CLEAN["Route"] = function(d)
	local n = words(d.name, 80)
	n = n and trim((string.gsub(n, "[^%w %-_%.%(%)]", "_")))
	if n == nil or string.find(n, "^%.") or type(d.text) ~= "string" or #d.text > 1000000 or not string.find(d.text, "^uTank2 NAV") then
		return nil
	end
	return { name = string.find(low(n), "%.nav$") and n or n .. ".nav", text = d.text }
end
CLEAN["NPC place"] = function(d)
	local out = { name = words(d.name, 80), at = place(d.at) }
	return out.name ~= nil and out.at ~= nil and out or nil
end
CLEAN["Item place"] = function(d)
	local out = { name = words(d.name, 80), from = words(d.from, 80), spots = places(d.spots, 6) }
	return out.name ~= nil and #out.spots > 0 and out or nil
end
CLEAN["Monster place"] = function(d)
	local out = { name = words(d.name, 160), spots = places(d.spots, 30) }
	return out.name ~= nil and #out.spots > 0 and out or nil
end
CLEAN["Kill task"] = function(d)
	local out = { name = words(d.name, 80), giver = words(d.giver, 80), count = num(d.count, 1, 1e8) }
	return out.name ~= nil and out.giver ~= nil and out or nil
end
CLEAN["Portal"] = function(d)
	local out = { name = words(d.name, 80), from = place(d.from), to = place(d.to), min = num(d.min, 0, 1000), max = num(d.max, 0, 1000) }
	return out.name ~= nil and out.from ~= nil and out or nil
end

-- Tank keeps the nav routes: read from and written to its routes folder, in pieces (a service call's size is limited).
local PIECE = 20000
local function tank(service, args)
	local good, p = pcall(services.call, C.TANK, service, args)
	if not good then
		return nil, tostring(p)
	end
	local ok, v = pawait(p)
	if ok then
		return v
	end
	return nil, tostring(v)
end
SH.tank = tank
local function route_names()
	local v = tank("bb_routes", {})
	return type(v) == "table" and v.routes or {}
end
local function route_text(name)
	local out, from = {}, 1
	while true do
		local v, why = tank("bb_routes", { read = name, from = from, n = PIECE })
		if type(v) ~= "table" or v.text == nil then
			return nil, why
		end
		out[#out + 1] = v.text
		from = from + #v.text
		if #v.text == 0 or from > (v.size or 0) then
			return table.concat(out)
		end
		task.sleep(60)
	end
end
local function route_write(name, text)
	for from = 1, #text, PIECE do
		local last = from + PIECE > #text
		local v, why = tank("bb_routes", { write = name, text = string.sub(text, from, from + PIECE - 1), first = from == 1, last = last })
		if v == nil then
			return false, why
		end
		task.sleep(60)
	end
	return true
end

-- What you have ---------------------------------------------------------------------------------------------
local function plain(at)
	return WH.place(at)
end
local function role_of(j, role)
	local r = j ~= nil and j[role] or nil
	if type(r) ~= "table" then
		return nil
	elseif role == "giver" or role == "turnin" then
		return ((r.name or "") ~= "" or r.at ~= nil) and { name = r.name or "", at = plain(r.at) } or nil
	end
	local s = {}
	for _, x in ipairs(r.spots or {}) do
		s[#s + 1] = plain(x.at)
	end
	return (r.what ~= nil or #s > 0) and { what = r.what, spots = s } or nil
end
-- One quest or daily as you've set it, by its job's key; or nil when you've nothing of your own on it.
local function quest_data(key)
	local d, Q = WH.data(), require("quests")
	local j = d.jobs[key]
	local kind, id = string.match(key, "^(%a+):(.+)$")
	local e = kind == "daily" and Q.find(id) or nil
	local name = e ~= nil and e.name or kind == "daily" and string.gsub(id, "^own:", "") or id
	local out = { key = key, name = name }
	for _, r in ipairs(WH.ROLES) do
		out[r] = role_of(j, r)
	end
	out.facts = j ~= nil and j.facts ~= nil and copy(j.facts) or nil
	local s = (d.steps or {})[low(name)]
	out.steps = s ~= nil and s.text or nil
	out.mine = (d.mine or {})[low(name)] ~= nil or string.find(id, "^own:") ~= nil or nil
	if e ~= nil then
		local i = Q.info_of(id)
		if i ~= nil then
			local x = { npc = plain(i.npc), spot = plain(i.spot), who = i.who, route = i.route }
			out.info = next(x) ~= nil and x or nil
		end
	end
	local any = out.giver or out.turnin or out.hunt or out.collect or out.facts or out.steps or out.info or out.mine
	return any and out or nil
end
local function said(d)
	local w = {}
	if d.steps ~= nil then
		local n = #KB.split(d.steps)
		w[#w + 1] = n .. " steps"
	end
	for _, r in ipairs(WH.ROLES) do
		if d[r] ~= nil then
			w[#w + 1] = low(WH.ROLE_WORDS[r])
		end
	end
	if d.facts ~= nil then
		w[#w + 1] = "facts"
	end
	if d.info ~= nil then
		w[#w + 1] = d.info.route ~= nil and "daily places, route" or "daily places"
	end
	return table.concat(w, ", ")
end
local function row(kind, name, data, note)
	return { kind = kind, name = name, data = data, note = note or "", id = kind .. ":" .. low(name) }
end

-- Everything that can be shared: a list of { kind, name, data, note, id }. In a task. (A route's text is read when a
-- file is made.)
function SH.gather()
	local d, out, seen = WH.data(), {}, {}
	local function quest(key)
		if seen[key] then
			return
		end
		seen[key] = true
		C.breathe(3)
		local q = quest_data(key)
		if q ~= nil then
			local r = row("Quest", q.name, q, said(q))
			out[#out + 1] = r
		end
	end
	local Q = require("quests")
	for key in pairs(d.jobs) do
		if string.find(key, "^daily:") or string.find(key, "^quest:") then
			quest(key)
		end
	end
	for _, id in ipairs(Q.info_keys()) do
		quest("daily:" .. id)
	end
	local by = {}
	for _, r in ipairs(out) do
		by[low(r.name)] = true
	end
	for _, list in ipairs({ d.steps or {}, d.mine or {} }) do
		for k, s in pairs(list) do
			if not by[k] then
				by[k] = true
				quest("quest:" .. (s.title or s.name or k))
			end
		end
	end
	for _, r in ipairs(require("callouts").cfg().rules) do
		C.breathe(1)
		-- (A pack's steps aren't yours to pass on.)
		local mine = not require("pack").owns_callout(r)
		out[#out + (mine and 1 or 0)] = not mine and out[#out] or row("Callout", r.name or "?", { name = r.name, words = r.words, daily = r.daily, quest = r.quest, steps = r.steps }, (r.steps or "") ~= "" and "its own steps" or require("callouts").what(r))
	end
	for _, lp in ipairs(require("loops").cfg().list) do
		out[#out + 1] = row("Loop", lp.name or "?", { name = lp.name, items = copy(lp.items), hours = lp.hours, when = lp.when, market = lp.market }, #(lp.items or {}) .. " quests")
	end
	for _, n in ipairs(route_names()) do
		if n ~= "" and not require("pack").owns_route(n) then
			out[#out + 1] = row("Route", n, nil, "nav route")
		end
	end
	C.breathe(math.huge)
	for _, p in pairs(d.people) do
		C.breathe(1)
		if p.at ~= nil and (p.name or "") ~= "" and p.by ~= WH.DATA then
			out[#out + 1] = row("NPC place", p.name, { name = p.name, at = plain(p.at) }, WH.BY_WORDS[p.by] or "")
		end
	end
	for _, it in pairs(d.items) do
		C.breathe(1)
		local s = {}
		for _, x in ipairs(it.spots or {}) do
			s[#s + 1] = plain(x.at)
		end
		if #s > 0 then
			out[#out + 1] = row("Item place", it.name, { name = it.name, from = it.from, spots = s }, it.from and ("from " .. it.from) or "")
		end
	end
	for k, list in pairs(C.S.my_spots or {}) do
		local s = places(list, 30)
		if #s > 0 then
			out[#out + 1] = row("Monster place", k, { name = k, spots = s }, #s .. " spots")
		end
	end
	for _, t in pairs(d.tasks) do
		if t.giver ~= nil then
			local n = t.many or t.monster
			out[#out + 1] = row("Kill task", n, { name = n, giver = t.giver, count = t.count }, "from " .. tostring(t.giver))
		end
	end
	for _, k in ipairs(require("portals").list()) do
		C.breathe(1)
		if not k.seed then
			out[#out + 1] = row("Portal", k.name, { name = k.name, from = plain(k.from), to = plain(k.to), min = k.min, max = k.max }, k.to and ("to " .. WH.words(k.to)) or "")
			out[#out].id = "Portal:" .. low(k.name) .. ":" .. tostring(k.from and k.from.cell)
		end
	end
	local rank = {}
	for i, k in ipairs(SH.KINDS) do
		rank[k] = i
	end
	C.sort(out, function(a, b)
		if a.kind ~= b.kind then
			return rank[a.kind] < rank[b.kind]
		end
		return low(a.name) < low(b.name)
	end)
	return out
end

-- What the ticked ones use, added: a loop's quests, a callout's quest, a quest's route, and the people, items, monsters
-- and portals its steps name. Answers the ids.
function SH.with_needs(list, ticks)
	local out, by_name = {}, {}
	for _, r in ipairs(list) do
		by_name[r.kind] = by_name[r.kind] or {}
		by_name[r.kind][low(r.name)] = by_name[r.kind][low(r.name)] or r
	end
	local add
	local function want(kind, name)
		name = low(trim(name))
		if name == "" then
			return
		end
		local r = (by_name[kind] or {})[name]
		if r == nil and #name >= 4 then
			for n, x in pairs(by_name[kind] or {}) do
				if string.find(n, name, 1, true) then
					r = x
					break
				end
			end
		end
		if r ~= nil then
			add(r)
		end
	end
	local function from_steps(text)
		for _, s in ipairs(KB.good_steps(text or "") or {}) do
			if s.op == "talk" then
				want("NPC place", s.a)
			elseif s.op == "give" then
				want("NPC place", s.b)
				want("Item place", s.a)
			elseif s.op == "portal" then
				want("Portal", s.a)
			elseif s.op == "kill" or s.op == "task" then
				want("Monster place", s.a)
				want("Kill task", s.a)
			elseif s.a ~= nil then
				want("Item place", s.a)
				want("Monster place", s.b)
			end
		end
	end
	add = function(r)
		if out[r.id] then
			return
		end
		out[r.id] = true
		C.breathe(3)
		local d = r.data or {}
		if r.kind == "Loop" then
			for _, n in ipairs(d.items or {}) do
				want("Quest", n)
			end
		elseif r.kind == "Callout" then
			from_steps(d.steps)
			if d.quest ~= nil then
				want("Quest", d.quest)
			elseif d.daily ~= nil then
				local e = require("quests").find(d.daily)
				want("Quest", e and e.name or d.daily)
			end
		elseif r.kind == "Quest" then
			from_steps(d.steps)
			want("NPC place", d.giver and d.giver.name)
			want("NPC place", d.turnin and d.turnin.name)
			want("Monster place", d.hunt and d.hunt.what)
			want("Item place", d.collect and d.collect.what)
			want("Route", d.info and d.info.route)
		end
	end
	for _, r in ipairs(list) do
		if ticks[r.id] then
			add(r)
		end
	end
	return out
end

-- The file of what's ticked. Answers its name and how many are in it, or nil and why.
function SH.write(name, list, ticks)
	local ids = SH.needs and SH.with_needs(list, ticks) or ticks
	local out, n, failed = { SH.HEAD, "# Made by Big Brother " .. tostring(C.VERSION) .. " on " .. os.date("%Y-%m-%d") .. ". Put this file in Big Brother's share folder to add what's in it." }, 0, {}
	for _, r in ipairs(list) do
		if ids[r.id] then
			C.breathe(math.huge)
			local d = r.data
			if r.kind == "Route" then
				local text, why = route_text(r.name)
				d = text ~= nil and { name = r.name, text = text } or nil
				if d == nil then
					failed[#failed + 1] = r.name .. " (" .. tostring(why) .. ")"
				end
			end
			if d ~= nil then
				out[#out + 1] = r.kind .. "\t" .. encode(d)
				n = n + 1
			end
		end
	end
	if n == 0 then
		return nil, #failed > 0 and ("couldn't read " .. table.concat(failed, ", ")) or "tick something first"
	end
	name = trim((string.gsub(tostring(name or ""), "[^%w %-_]", "")))
	name = (name ~= "" and string.sub(name, 1, 60) or "bb-share-" .. os.date("%Y%m%d-%H%M")) .. ".txt"
	C.breathe(math.huge)
	local ok, why = pcall(files.save_data, SH.DIR .. name, table.concat(out, "\n") .. "\n")
	if not ok or why == false then
		return nil, "couldn't save it: " .. tostring(why)
	end
	return name, n, failed
end

-- Bringing one in ---------------------------------------------------------------------------------------------

-- The files in the share folder, newest name last.
function SH.files()
	local out = {}
	for _, f in ipairs(files.data_list() or {}) do
		local n = string.match(string.gsub(f, "\\", "/"), "^" .. SH.DIR .. "(.+%.txt)$")
		if n ~= nil then
			out[#out + 1] = n
		end
	end
	table.sort(out, function(a, b) return low(a) < low(b) end)
	return out
end

local function near(a, b)
	if a == nil or b == nil then
		return a == b
	elseif a.cell ~= nil and b.cell ~= nil then
		return math.floor(a.cell / 0x10000) == math.floor(b.cell / 0x10000) and math.abs(a.x - b.x) < 3 and math.abs(a.y - b.y) < 3
	elseif a.ns ~= nil and b.ns ~= nil then
		return math.abs(a.ns - b.ns) < 0.06 and math.abs(a.ew - b.ew) < 0.06
	end
	return false
end
local function all_near(want, have)
	for _, a in ipairs(want or {}) do
		local ok = false
		for _, b in ipairs(have or {}) do
			ok = ok or near(a, plain(b.at or b))
		end
		if not ok then
			return false
		end
	end
	return true
end
-- What one of a file's is to you: "New", "You have it" or "Different".
local function against(mine, theirs)
	if mine == nil then
		return "New"
	end
	return theirs and "You have it" or "Different"
end
local STATUS = {}
STATUS["Quest"] = function(d)
	local m = quest_data(SH.key_here(d))
	if m == nil then
		return "New"
	end
	local same, clash = true, false
	local function cmp(has, eq)
		if not eq then
			same = false
			clash = clash or has
		end
	end
	if d.steps ~= nil then
		cmp(m.steps ~= nil, m.steps == d.steps)
	end
	for _, r in ipairs({ "giver", "turnin" }) do
		if d[r] ~= nil then
			cmp(m[r] ~= nil, m[r] ~= nil and low(m[r].name) == low(d[r].name) and (d[r].at == nil or near(d[r].at, m[r].at)))
		end
	end
	for _, r in ipairs({ "hunt", "collect" }) do
		if d[r] ~= nil then
			cmp(m[r] ~= nil, m[r] ~= nil and low(m[r].what or "") == low(d[r].what or "") and all_near(d[r].spots, m[r].spots))
		end
	end
	for k, v in pairs(d.facts or {}) do
		local x = m.facts ~= nil and m.facts[k] or nil
		cmp(x ~= nil, x == v)
	end
	for _, k in ipairs({ "npc", "spot" }) do
		if d.info ~= nil and d.info[k] ~= nil then
			local x = m.info ~= nil and m.info[k] or nil
			cmp(x ~= nil, x ~= nil and near(d.info[k], x))
		end
	end
	if d.info ~= nil and d.info.route ~= nil then
		cmp(m.info ~= nil and m.info.route ~= nil, m.info ~= nil and m.info.route == d.info.route)
	end
	return same and "You have it" or clash and "Different" or "New"
end
local function callout_of(name)
	for _, r in ipairs(require("callouts").cfg().rules) do
		if low(trim(r.name)) == low(name) then
			return r
		end
	end
end
STATUS["Callout"] = function(d)
	local r = callout_of(d.name)
	return against(r, r ~= nil and (r.steps or "") == (d.steps or "") and r.quest == d.quest and (d.daily == nil or r.daily == d.daily))
end
local function loop_of(name)
	for _, lp in ipairs(require("loops").cfg().list) do
		if low(trim(lp.name)) == low(name) then
			return lp
		end
	end
end
STATUS["Loop"] = function(d)
	local lp = loop_of(d.name)
	return against(lp, lp ~= nil and table.concat(lp.items or {}, ";") == table.concat(d.items, ";"))
end
STATUS["Route"] = function(d, routes)
	return against(routes[low(d.name)], routes[low(d.name)] ~= nil and route_text(routes[low(d.name)]) == d.text)
end
STATUS["NPC place"] = function(d)
	local p = WH.data().people[WH.key(d.name)]
	return against(p and p.at, p ~= nil and near(d.at, plain(p.at)))
end
STATUS["Item place"] = function(d)
	local it = WH.data().items[WH.key(d.name)]
	return it == nil and "New" or all_near(d.spots, it.spots) and "You have it" or "New"
end
STATUS["Monster place"] = function(d)
	local s = (C.S.my_spots or {})[low(d.name)]
	return s ~= nil and all_near(d.spots, s) and "You have it" or "New"
end
STATUS["Kill task"] = function(d)
	local t = WH.task(d.name)
	return against(t and t.giver, t ~= nil and low(t.giver or "") == low(d.giver))
end
STATUS["Portal"] = function(d)
	return require("portals").has(d.name, d.from) and "You have it" or "New"
end

-- A shared quest's key on this side: a daily you know by another key goes by its name.
function SH.key_here(d)
	local kind, id = string.match(d.key, "^(%a+):(.+)$")
	if kind == "daily" then
		local Q = require("quests")
		if Q.find(id) == nil then
			for _, e in ipairs(Q.known()) do
				if low(e.name) == low(d.name) then
					return "daily:" .. e.key
				end
			end
		end
	end
	return d.key
end

local function note_of(r)
	local d = r.data
	if r.kind == "Quest" then
		return said(d)
	elseif r.kind == "Callout" then
		return d.steps ~= "" and d.steps or d.quest or d.daily or ""
	elseif r.kind == "Loop" then
		return #d.items .. " quests"
	elseif r.kind == "Route" then
		local n = 0
		for line in string.gmatch(d.text, "[^\r\n]+") do
			C.breathe(0.02)
			n = n + (string.sub(line, 1, 1) == "/" and 1 or 0)
		end
		return n > 0 and string.format("types %d chat command%s", n, n == 1 and "" or "s") or "nav route"
	elseif r.kind == "NPC place" then
		return WH.words(d.at)
	elseif r.kind == "Kill task" then
		return "from " .. d.giver
	elseif r.kind == "Portal" then
		return d.to and ("to " .. WH.words(d.to)) or WH.words(d.from)
	end
	return WH.words(d.spots[1])
end

-- A file's text, read: a list of { kind, name, data, note, status }, and how many lines weren't understood; or nil and why.
SH.MOST = 5000
function SH.read(text)
	text = string.gsub(tostring(text or ""), "^\239\187\191", "")
	if string.sub(text, 1, #"BIG BROTHER SHARE") ~= "BIG BROTHER SHARE" then
		return nil, "that isn't a file Big Brother's Share made"
	elseif string.sub(text, 1, #SH.HEAD) ~= SH.HEAD then
		return nil, "it was made by a newer Big Brother: update yours first"
	end
	local out, bad, seen, routes = {}, 0, {}, {}
	for _, n in ipairs(route_names()) do
		routes[low(n)] = n
	end
	for line in string.gmatch(text, "[^\r\n]+") do
		C.breathe(math.huge)
		local kind, json = string.match(line, "^([^\t]+)\t(.+)$")
		if kind ~= nil and string.sub(line, 1, 1) ~= "#" then
			local ok, d = pcall(decode, json)
			d = ok and type(d) == "table" and KNOWN[kind] and CLEAN[kind](d) or nil
			if d == nil or #out >= SH.MOST then
				bad = bad + 1
			else
				local r = row(kind, d.name, d)
				if kind == "Portal" then
					r.id = r.id .. ":" .. tostring(d.from.cell)
				end
				if not seen[r.id] then
					seen[r.id] = true
					r.note = note_of(r)
					r.status = STATUS[kind](d, routes)
					out[#out + 1] = r
				end
			end
		end
	end
	return out, bad
end

-- (Not KB.edit, which copies all you have for its own Undo at each: Undo here takes the whole of it back.)
local function edit(fn)
	fn()
end
local ADD = {}
ADD["Quest"] = function(d)
	local key, Q = SH.key_here(d), require("quests")
	local kind, id = string.match(key, "^(%a+):(.+)$")
	if kind == "daily" and string.find(id, "^own:") then
		local was = Q.chosen
		Q.add(string.sub(id, 5))
		Q.chosen = was
	end
	edit(function()
		if kind == "quest" and d.mine and KB.find_name(d.name) == nil then
			WH.data().mine[low(d.name)] = { name = d.name, kind = "quest", t = os.time() }
		end
		for _, r in ipairs({ "giver", "turnin" }) do
			if d[r] ~= nil then
				WH.set_role(key, r, { name = d[r].name, at = d[r].at, label = d.name })
			end
		end
		for _, r in ipairs({ "hunt", "collect" }) do
			if d[r] ~= nil then
				WH.clear_role(key, r)
				WH.set_role(key, r, { what = d[r].what, label = d.name })
				for _, at in ipairs(d[r].spots) do
					WH.set_role(key, r, { at = at })
				end
			end
		end
		for k, v in pairs(d.facts or {}) do
			KB.set_fact(key, k, v)
		end
		if d.steps ~= nil then
			local lines = {}
			for l in string.gmatch(d.steps, "[^;]+") do
				lines[#lines + 1] = trim(l)
			end
			KB.set_steps(d.name, lines)
		end
	end)
	if kind == "daily" and d.info ~= nil then
		Q.set_info(id, { npc = d.info.npc, spot = d.info.spot, who = d.info.who, route = d.info.route })
	end
end
ADD["Callout"] = function(d)
	local CO, r = require("callouts"), callout_of(d.name)
	if r == nil then
		r = { name = d.name, words = d.words }
		table.insert(CO.cfg().rules, r)
	end
	r.steps, r.daily, r.quest, r.on = d.steps, d.daily, d.quest, false
	CO.changed = true
	C.save()
end
ADD["Loop"] = function(d)
	local LP, lp = require("loops"), loop_of(d.name)
	if lp == nil then
		lp = { name = d.name }
		table.insert(LP.cfg().list, lp)
	end
	lp.items, lp.hours, lp.when, lp.market, lp.on, lp.at = copy(d.items), d.hours, d.when, d.market, false, nil
	LP.changed = true
	C.save()
end
ADD["Route"] = function(d)
	-- (Yours of that name, if it's another, stays: this one gets a number.)
	local have = {}
	for _, n in ipairs(route_names()) do
		have[low(n)] = true
	end
	local name, i = d.name, 2
	while have[low(name)] do
		name = string.gsub(d.name, "%.%a+$", "") .. " " .. i .. ".nav"
		i = i + 1
	end
	local ok, why = route_write(name, d.text)
	return ok, why, name
end
ADD["NPC place"] = function(d, status)
	edit(function() WH.set_person(d.name, d.at, status == "Different" and WH.YOU or WH.SEEN) end)
end
ADD["Item place"] = function(d)
	edit(function()
		for _, at in ipairs(d.spots) do
			WH.add_item_spot(d.name, at, WH.SEEN, d.from)
		end
	end)
end
ADD["Monster place"] = function(d)
	edit(function()
		local s = (C.S.my_spots or {})[low(d.name)] or {}
		for _, at in ipairs(d.spots) do
			if not all_near({ at }, s) then
				s[#s + 1] = at
			end
		end
		C.S.my_spots = C.S.my_spots or {}
		C.S.my_spots[low(d.name)] = s
		C.save()
	end)
end
ADD["Kill task"] = function(d)
	WH.set_task_giver(d.name, d.giver, WH.SEEN)
end
ADD["Portal"] = function(d)
	require("portals").add_live({ d })
end

-- What an Undo of the last bringing-in puts back: copies of all that it can touch, on this PC, till you log out.
local function snapshot()
	local d = WH.data()
	C.breathe(math.huge)
	local w = {}
	for _, k in ipairs({ "people", "items", "tasks", "jobs", "steps", "mine" }) do
		w[k] = copy(d[k] or {})
		C.breathe(math.huge)
	end
	return { where = w, spots = copy(C.S.my_spots or {}), callouts = copy(C.S.callouts), loops = copy(C.S.loops), quests = require("quests").keep_copy(), portals = copy(require("portals").list()) }
end
function SH.undo()
	local s = SH.before
	if s == nil then
		return false
	end
	local d = WH.data()
	for k, v in pairs(s.where) do
		d[k] = v
	end
	C.S.my_spots, C.S.callouts, C.S.loops = s.spots, s.callouts, s.loops
	require("quests").put_back(s.quests)
	require("portals").put_back(s.portals)
	C.save()
	WH.save()
	KB.touch()
	require("callouts").changed, require("loops").changed = true, true
	SH.before = nil
	return true
end

-- Adds the ticked of what was read. In a task. Answers how many, and what couldn't be.
function SH.add(list, ticks)
	local before, n, failed, renamed = snapshot(), 0, {}, {}
	KB.ready()
	WH.holding = true
	-- (Routes first: a quest names its route by the name it got here.)
	for pass = 1, 2 do
		for _, r in ipairs(list) do
			if ticks[r.id] and (r.kind == "Route") == (pass == 1) then
				C.breathe(math.huge)
				local d = r.data
				if r.kind == "Quest" and d.info ~= nil and d.info.route ~= nil and renamed[low(d.info.route)] ~= nil then
					d = copy(d)
					d.info.route = renamed[low(d.info.route)]
				end
				local good, ok, why, as = pcall(ADD[r.kind], d, r.status)
				if not good or ok == false then
					failed[#failed + 1] = r.name .. " (" .. tostring(good and why or ok) .. ")"
				else
					n = n + 1
					if as ~= nil then
						renamed[low(d.name)] = as
					end
				end
			end
		end
	end
	WH.holding = nil
	WH.save()
	SH.before = before
	KB.touch()
	SH.changed = true
	return n, failed
end

return SH
