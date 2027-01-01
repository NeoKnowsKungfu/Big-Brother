-- Where things in the world are: every creature, every quest item's source, and every portal into a dungeon. The one
-- place that quests, dailies, loops and Lazy Mode ask, so that none of them needs places of its own typed in.
--
-- Best first: spots you saved yourself; where Big Brother has seen the creature (kept as you play: Conquest has
-- creatures of its own, and moved others); then the game's own data (questdata/world*.txt, items.txt and ways.txt, made
-- by tools/mkworld.py from the ACEmulator world data).

local C = require("core")
local W = {}

local function low(s)
	return string.lower(tostring(s or ""))
end
local function block(p)
	return p ~= nil and p.cell ~= nil and math.floor(p.cell / 0x10000) or nil
end
W.block = block
local function read(name)
	local ok, t = pcall(function() return files.package("questdata/" .. name) end)
	return ok and type(t) == "string" and t or ""
end
local function spot(text)
	local c, x, y, z = string.match(text, "^(%x+) (%S+) (%S+) (%S+)$")
	if c == nil then
		return nil
	end
	return { cell = tonumber(c, 16), x = tonumber(x), y = tonumber(y), z = tonumber(z) }
end
W.spot = spot
local function spots(text)
	local out = {}
	for s in string.gmatch(text or "", "[^;]+") do
		out[#out + 1] = spot(s)
		C.breathe(0.2)
	end
	return out
end

-- The game's data ------------------------------------------------------------------------------------

-- The files by name, each beginning at the name worldindex.txt gives; the last used is kept.
local firsts, kept_n, kept_text = nil, nil, nil
local function file_for(name)
	if firsts == nil then
		firsts = {}
		for l in string.gmatch(read("worldindex.txt"), "[^\n]+") do
			firsts[#firsts + 1] = l
		end
	end
	local n = nil
	for i, f in ipairs(firsts) do
		if f <= name then
			n = i
		end
	end
	return n
end
local function text_of(n)
	if n ~= kept_n then
		C.breathe(math.huge)
		local text = read("world" .. n .. ".txt")
		kept_n, kept_text = n, text
		C.breathe(math.huge)
		return text
	end
	return kept_text
end
local found, found_n = {}, 0
-- Every placing of the creature of just that name: a list (empty when the data has none).
function W.creature(name)
	name = low(name)
	if name == "" then
		return {}
	elseif found[name] ~= nil then
		return found[name]
	end
	local n = file_for(name)
	local out = {}
	if n ~= nil then
		local text = text_of(n)
		local i, j = string.find(text, "\n" .. name .. "\t", 1, true)
		if i ~= nil then
			out = spots(string.sub(text, j + 1, (string.find(text, "\n", j + 1, true) or #text + 1) - 1))
		end
	end
	found_n = found_n + 1
	if found_n > 150 then
		found, found_n = {}, 1
	end
	found[name] = out
	return out
end
-- What can be read again when it's asked for, let go of (memory.lua).
function W.slim()
	found, found_n, kept_n, kept_text = {}, 0, nil, nil
	W.slim_items()
end
-- (`from`, `lies` and `at` below: the creatures' names, where it lies, and where its carriers stand.)
-- Where a quest's item comes from: { from = { creature names }, lies = { places on the ground } }, or nil.
local items_text = nil
function W.slim_items()
	items_text = nil
end
function W.item(name)
	name = low(name)
	if name == "" then
		return nil
	end
	local text = items_text
	if text == nil then
		C.breathe(math.huge)
		text = read("items.txt")
		items_text = text
		C.breathe(math.huge)
	end
	local i, j = string.find(text, "\n" .. name .. "\t", 1, true)
	if i == nil then
		return nil
	end
	local line = string.sub(text, j + 1, (string.find(text, "\n", j + 1, true) or #text + 1) - 1)
	local men, lies, at = string.match(line, "^([^\t]*)\t([^\t]*)\t?(.*)$")
	-- (`at`: where those that carry it stand, when others of the name don't.)
	local out = { from = {}, lies = spots(lies), at = spots(at) }
	for m in string.gmatch(men or "", "[^;]+") do
		out.from[#out.from + 1] = m
	end
	return out
end

-- The portals into a dungeon ------------------------------------------------------------------------

local function indoors(p)
	return p ~= nil and p.cell ~= nil and p.cell % 0x10000 >= 0x100
end
local ways = nil
local function load_ways()
	if ways ~= nil then
		return
	end
	local out = {}
	C.breathe(math.huge)
	local text = read("ways.txt")
	for l in string.gmatch(text, "[^\n]+") do
		C.breathe(1)
		local b, name, from, to, lo, hi, q = string.match(l, "^(%x%x%x%x)|([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)|(.*)$")
		if b ~= nil then
			b = tonumber(b, 16)
			out[b] = out[b] or {}
			table.insert(out[b], { name = name, from = spot(from), to = spot(to), min = tonumber(lo) or 0, max = tonumber(hi) or 0,
				quest = q ~= "" and q or nil, data = true })
		end
	end
	ways = out
end
-- The dungeon portals of just that name: { { name, from, to, b } }.
local by_portal = nil
function W.portal_named(name)
	load_ways()
	if by_portal == nil then
		local t = {}
		for b, list in pairs(ways) do
			C.breathe(0.5)
			for _, k in ipairs(list) do
				local e = { name = k.name, from = k.from, to = k.to, b = b, way = k }
				local n = low(k.name)
				-- ("Portal to X", "X Portal" and "The X" are X too.)
				local bare = string.gsub(string.gsub(string.gsub(n, "^portal to ", ""), " portal$", ""), "^the ", "")
				t[n] = t[n] or {}
				table.insert(t[n], e)
				if bare ~= n and #bare > 3 then
					t[bare] = t[bare] or {}
					table.insert(t[bare], e)
				end
			end
		end
		by_portal = t
	end
	return by_portal[low(name)] or {}
end
-- Every dungeon portal of the game's data. In a task.
function W.all_portals()
	load_ways()
	local out = {}
	for b, list in pairs(ways) do
		C.breathe(0.3)
		for _, k in ipairs(list) do
			out[#out + 1] = { name = k.name, from = k.from, to = k.to, b = b }
		end
	end
	return out
end
-- Whether an indoor place is in a house on the land: within its landblock's square (0 to 192 m), and no dungeon known to
-- be in that landblock. (The Abandoned Shops' portal stands in a house by Al-Arqas the place list doesn't have: once out,
-- there was no way back in, and so for some 200 dungeons.)
function W.house(p)
	if ways == nil or p == nil or p.cell == nil or p.x == nil or p.y == nil or not indoors(p) then
		return false
	end
	return p.x > 0 and p.x < 192 and p.y > 0 and p.y < 192 and ways[block(p)] == nil and block(p) ~= require("restock").MARKET
end
-- Where a portal leads by the game's data: the one of that name standing by `from`; or nil. Loads the ways: in a task.
function W.leads(name, from)
	for _, e in ipairs(W.portal_named(name)) do
		if from == nil or block(e.from) == block(from) and (e.from.x - (from.x or 0)) ^ 2 + (e.from.y - (from.y or 0)) ^ 2 < 400 then
			return e.to
		end
	end
	return nil
end
-- The dungeon every portal of that name leads to, wherever one stands (a place inside it); nil when they differ.
function W.leads_all(name)
	local to = nil
	for _, e in ipairs(W.portal_named(name)) do
		if e.to ~= nil then
			if to ~= nil and block(to) ~= block(e.to) then
				return nil
			end
			to = to or e.to
		end
	end
	return to
end
-- The dungeon portal standing at map coordinates as a write-up gives them (a tenth of a degree is 24 m), or nil.
W.AT_COORDS = 0.25
function W.portal_at(p)
	W.portal_named("")
	local V, best, bd = require("travel"), nil, W.AT_COORDS
	for _, list in pairs(by_portal) do
		C.breathe(0.5)
		for _, e in ipairs(list) do
			if not indoors(e.from) or require("stalk").is_building(block(e.from)) or W.house(e.from) then
				local ns, ew = V.reckon(e.from)
				local d = ns ~= nil and math.max(math.abs(ns - p.ns), math.abs(ew - p.ew)) or 99
				if d < bd then
					best, bd = e, d
				end
			end
		end
	end
	return best
end
-- Where a portal of the game's data stands on this server: yours (the Quest Knowledge Base), else the one of that name Big
-- Brother has taken, seen or scanned, else the live info's. { name, from, to, min, max, by }, or nil when none of them says
-- anything else than the data. `to`: where it must lead. (1 Jan 03:39: the Abandoned Shops' portal, found and scanned, has no
-- destination of its own in a scan, so the way into that dungeon still went to the game's old spot.)
-- (Your portals by their short names, and by the landblock they stand in: made once for a list, not gone through each time.)
local idx = { rev = -1 }
local function indexed()
	local P = require("portals")
	local l = P.list()
	if idx.list ~= l or idx.n ~= #l or idx.rev ~= P.rev then
		local new = { list = l, n = #l, rev = P.rev, name = {}, at = {} }
		for _, k in ipairs(l) do
			C.breathe(1)
			if k.from ~= nil and k.from.cell ~= nil then
				local n, b = low(P.short(k.name)), block(k.from)
				new.name[n], new.at[b] = new.name[n] or {}, new.at[b] or {}
				table.insert(new.name[n], k)
				table.insert(new.at[b], k)
			end
		end
		idx = new
	end
	return idx
end
function W.portal_now(name, to, at)
	local P, WH = require("portals"), require("where")
	local short = low(P.short(name))
	local yours = WH.portal_spot(name)
	if yours ~= nil and yours.cell ~= nil then
		return { name = name, from = yours, to = to, by = WH.YOU, data = true }
	end
	local best, rank = nil, nil
	for _, k in ipairs(indexed().name[short] or {}) do
		C.breathe(0.5)
		if k.from ~= nil and k.from.cell ~= nil then
			local known = k.to ~= nil and k.to.cell ~= nil
			-- (Another of that name, leading elsewhere or the way back out, is not it.)
			if (not known or to == nil or block(k.to) == block(to)) and (to == nil or block(k.from) ~= block(to)) then
				-- (One that stands where the data says: first; then one that's known to lead there; then a scanned one.)
				local near = at ~= nil and at.cell ~= nil and block(at) == block(k.from) and ((at.x or 0) - k.from.x) ^ 2 + ((at.y or 0) - k.from.y) ^ 2 < 900
				local r = near and 0 or known and to ~= nil and 1 or 2
				if rank == nil or r < rank then
					best, rank = k, r
				end
			end
		end
	end
	if best == nil then
		return nil
	end
	local leads = best.to ~= nil and best.to.cell ~= nil and best.to or to
	return { name = best.name, from = best.from, to = leads, min = best.min, max = best.max, by = best.seed and WH.DATA or WH.SEEN, moved = rank > 0 }
end
-- The portals known to lead into landblock `b`: Big Brother's own (taken or seen, the most up to date) first, then the
-- game's data; only those that take your level.
function W.ways_into(b)
	load_ways()
	local P = require("portals")
	local out = {}
	for i, k in ipairs(P.list()) do
		if i % 50 == 0 then
			C.breathe(0.5)
		end
		if k.to ~= nil and k.from ~= nil and block(k.to) == b and block(k.from) ~= b and P.lets(k) then
			out[#out + 1] = k
		end
	end
	-- (Found somewhere else on this server than the data has it: there first. The old spot last, where there may be a second
	-- one, looked at before it's taken; and never when another portal is known to stand there.)
	local gone, asked = {}, {}
	for _, k in ipairs(ways[b] or {}) do
		C.breathe(2)
		local n = low(P.short(k.name))
		if asked[n] == nil and k.to ~= nil then
			asked[n] = true
			-- (Of a name that leads to more than one dungeon, a scanned one says nothing of which.)
			local now = W.leads_all(k.name) ~= nil and W.portal_now(k.name, k.to, k.from) or nil
			if now ~= nil and (now.moved or now.by == require("where").YOU) and P.lets(now) then
				gone[n], now.moved = true, true
				for i = #out, 1, -1 do
					if P.same(out[i].from, now.from) then
						table.remove(out, i)
					end
				end
				table.insert(out, 1, now)
			end
		end
	end
	for _, k in ipairs(ways[b] or {}) do
		if P.lets(k) then
			local dup = false
			if gone[low(P.short(k.name))] then
				for _, o in ipairs(indexed().at[block(k.from)] or {}) do
					dup = dup or o.from ~= nil and P.same(o.from, k.from) and low(P.short(o.name)) ~= low(P.short(k.name))
				end
			end
			for _, o in ipairs(out) do
				dup = dup or P.same(o.from, k.from)
			end
			if not dup then
				out[#out + 1] = k
			end
		end
	end
	return out
end
W.indoors = indoors
-- The portals to take, in order, into landblock `b` from where you are: the first stands on the land, in the landblock
-- you're in, or in the Marketplace; each after it where the one before leaves you. Up to five deep. `without`: portals
-- that failed ([name .. cell] = true). Or nil.
function W.chain_into(b, without)
	load_ways()
	local here = block(game.player.position)
	local market = require("restock").MARKET
	local seen, front = { [b] = true }, { { b = b, chain = {} } }
	for _ = 1, 5 do
		local nxt = {}
		for _, f in ipairs(front) do
			local land = nil
			for _, k in ipairs(W.ways_into(f.b)) do
				if not (without ~= nil and without[tostring(k.name) .. tostring(k.from.cell)]) then
					local chain = { k }
					for _, c in ipairs(f.chain) do
						chain[#chain + 1] = c
					end
					local at = block(k.from)
					if at == here or at == market or at == require("travel").HUB_BLOCK and require("travel").hub_gem() ~= nil then
						return chain
					elseif not indoors(k.from) or require("stalk").is_building(at) or W.house(k.from) then
						land = land or chain
					elseif not seen[at] then
						seen[at] = true
						nxt[#nxt + 1] = { b = at, chain = chain }
					end
				end
			end
			if land ~= nil then
				return land
			end
		end
		front = nxt
	end
	return nil
end
-- Whether the way into landblock `b` is one found somewhere else than the game's data has it.
function W.moved_into(b)
	for _, k in ipairs(W.ways_into(b)) do
		if k.moved then
			return true
		end
	end
	return false
end
-- Whether there's a way into the dungeon a place is in (or it's outdoors, or where you are).
function W.open(p)
	if not indoors(p) or block(p) == block(game.player.position) or require("stalk").is_building(block(p)) then
		return true
	end
	local ok, dg = pcall(function() return require("stalk").dungeon_of(block(p)) end)
	return (ok and type(dg) == "table") or W.chain_into(block(p)) ~= nil
end

-- What Big Brother has seen --------------------------------------------------------------------------

W.SEEN_MOST, W.SEEN_EACH, W.SEEN_APART = 300, 12, 20
local function seen_store()
	local d = require("where").data()
	d.mobs = d.mobs or {}
	return d.mobs
end
local function gap(a, b)
	if block(a) ~= block(b) then
		return math.huge
	end
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + ((a.z or 0) - (b.z or 0)) ^ 2)
end
-- One creature seen at a place: kept when it's a new spot for it. Answers whether it was.
function W.note(name, at)
	local n = low(name)
	if n == "" or at == nil or at.cell == nil then
		return false
	end
	local m = seen_store()
	local e = m[n]
	if e == nil then
		local count, oldest = 0, nil
		for k, v in pairs(m) do
			count = count + 1
			if oldest == nil or (v.t or 0) < (m[oldest].t or 0) then
				oldest = k
			end
		end
		if count >= W.SEEN_MOST then
			m[oldest] = nil
		end
		e = { at = {} }
		m[n] = e
	end
	e.t = os.time()
	for _, p in ipairs(e.at) do
		if gap(p, at) < W.SEEN_APART then
			return false
		end
	end
	if #e.at >= W.SEEN_EACH then
		table.remove(e.at, 1)
	end
	e.at[#e.at + 1] = { cell = at.cell, x = at.x, y = at.y, z = at.z }
	return true
end
function W.look()
	if not C.in_world() or C.in_portal_space() then
		return
	end
	local me = low(game.player.name) .. "'s "
	local ok, list = pcall(function() return game.world:find({ monster = true, sort = "distance", within = 60, limit = 12 }) end)
	local new = false
	for _, o in ipairs(ok and list or {}) do
		if string.sub(low(o.name), 1, #me) ~= me and not string.find(low(o.name), "'s ", 1, true) and o.position ~= nil then
			new = W.note(o.name, o.position) or new
		end
	end
	W.dirty = W.dirty or new
	if W.dirty and os.clock() - (W.saved_at or 0) > 120 then
		W.dirty, W.saved_at = false, os.clock()
		C.breathe(math.huge)
		require("where").save()
	end
end
C.spawn("world", function()
	while true do
		task.sleep(10000)
		pcall(W.look)
	end
end)

-- Where to go ----------------------------------------------------------------------------------------

-- Every place known for creatures named `part` ("Pyre" for a Pyre Skeleton), or that carry `item`: yours, seen, then the
-- game's data. In the landblock `b` only, when given.
function W.places(part, item, b)
	local out = {}
	local function take(list)
		for _, p in ipairs(list or {}) do
			if p.cell ~= nil and (b == nil or block(p) == b) then
				out[#out + 1] = p
			end
		end
	end
	local QS = require("qscript")
	take(QS.my_spots(QS.spot_key(part or "", item)))
	local names, asked = {}, low(part)
	if asked ~= "" then
		names[1] = asked
	end
	local it = item ~= nil and W.item(item) or nil
	for _, n in ipairs(it and it.from or {}) do
		if low(n) ~= asked and (asked == "" or QS.name_has(n, asked)) then
			names[#names + 1] = low(n)
		end
	end
	local theirs = asked == ""
	for _, n in ipairs(it and it.from or {}) do
		theirs = theirs or QS.name_has(n, asked) or low(n) == asked
	end
	if it ~= nil and theirs and #it.at > 0 then
		-- Only those that carry it, of several by one name.
		take(it.at)
		return out
	end
	local m = seen_store()
	for _, n in ipairs(names) do
		take(m[n] and m[n].at)
		take(require("pack").seen[n])
	end
	for _, n in ipairs(names) do
		take(W.creature(n))
	end
	return out
end
-- The best place to hunt `part` (for `item`): in a landblock there's a way into, the one with most of them, nearest first
-- among those that are much alike. `without`: landblocks to leave out. Answers the place, and how many are known there.
function W.best(part, item, without)
	local by, order = {}, {}
	for _, p in ipairs(W.places(part, item)) do
		local b = block(p)
		if not (without ~= nil and without[b]) then
			if by[b] == nil then
				by[b] = {}
				order[#order + 1] = b
			end
			table.insert(by[b], p)
		end
	end
	local V, here = require("travel"), game.player.position
	local best, best_s, tried = nil, nil, 0
	table.sort(order, function(a, c) return #by[a] == #by[c] and a < c or #by[a] > #by[c] end)
	for _, b in ipairs(order) do
		C.breathe(1)
		tried = tried + 1
		if tried > 25 then
			break
		end
		local p = by[b][1]
		if W.open(p) then
			local far = b == block(here) and 0 or V.far and V.far(here, p) or 900
			local s = far - math.min(#by[b], 10) * 30
			if best_s == nil or s < best_s then
				best, best_s = p, s
			end
		end
	end
	return best, best ~= nil and #by[block(best)] or 0
end

return W
