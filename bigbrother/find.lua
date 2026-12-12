-- Finding places by name: what is in sight, what the player saved, and Dereth's towns, dungeons, shops, people,
-- lifestones and portals (places.txt, made from the ACEmulator project's public world data).

local C = require("core")
local L = { rows = {} }

local MOST, LOOKS = 60, 400
local ORDER = { ["In sight"] = 0, Saved = 1, Daily = 1, Town = 2, Dungeon = 3, NPC = 4, Shop = 4, Lifestone = 5, Portal = 6 }
-- How far short of a portal to stop, in map units (4 m): it takes whoever touches it.
local SHORT = 4 / 240

-- One line of places.txt: its name in lower case, name, kind, where, cell and offset, and map coordinates.
local all = nil
local function lines()
	all = all or files.package("places.txt") or "\n"
	return all
end

local function read(line)
	local low, name, kind, where, spot, map = string.match(line, "^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
	if low == nil then
		return nil
	end
	local cell, x, y, z = string.match(spot, "^(%d+) (%S+) (%S+) (%S+)$")
	local ns, ew = string.match(map, "^(%S+) (%S+)$")
	cell, ns, ew = tonumber(cell), tonumber(ns), tonumber(ew)
	local place = { cell = cell, x = tonumber(x), y = tonumber(y), z = tonumber(z) }
	if (kind == "Dungeon" or kind == "Portal") and ns ~= nil and cell % 0x10000 < 0x100 then
		place = { ns = ns - SHORT, ew = ew }
	end
	return { low = low, name = name, kind = kind, where = where, place = place, at = ns and { ns = ns, ew = ew } or nil }
end

local function plain(p)
	return { cell = p.cell, x = p.x, y = p.y, z = p.z }
end

-- How well a name answers the words: nil when it lacks one of them.
local function score(low, words, whole)
	for _, w in ipairs(words) do
		if not string.find(low, w, 1, true) then
			return nil
		end
	end
	if low == whole then
		return 0
	elseif string.sub(low, 1, #whole) == whole then
		return 1
	elseif string.find(" " .. low, " " .. whole, 1, true) then
		return 2
	end
	return 3
end

-- The places whose names have every word of `text`, the likeliest first: each { name, kind, where, place, at }.
-- `extra` is a list of the same from elsewhere.
function L.search(text, extra)
	local whole = string.lower(string.match(text or "", "^%s*(.-)%s*$"))
	local words, long = {}, ""
	for w in string.gmatch(whole, "%S+") do
		table.insert(words, w)
		if #w > #long then
			long = w
		end
	end
	if #long < 2 then
		return {}
	end
	local out = {}
	local function take(p)
		local s = score(p.low or string.lower(p.name), words, whole)
		if s ~= nil then
			p.score = s
			table.insert(out, p)
		end
	end
	for _, o in ipairs(game.world:find({ name_contains = long, sort = "distance", limit = 12 })) do
		if o.position ~= nil and o.id ~= game.player.id and (o.container or 0) == 0 and (o.wielder or 0) == 0 then
			local d = o:distance()
			take({ name = o.name, kind = "In sight", where = d and string.format("%.0f m away", d) or "", place = plain(o.position) })
		end
	end
	for _, p in ipairs(extra or {}) do
		take(p)
	end
	local data, from = lines(), 1
	for _ = 1, LOOKS do
		local i = string.find(data, long, from, true)
		if i == nil then
			break
		end
		local stop = string.find(data, "\n", i, true) or #data + 1
		-- The start of its line, when the word is in the first field.
		local before = string.match(string.sub(data, math.max(1, i - 120), i - 1), "\n([^\n\t]*)$")
		if before ~= nil then
			local p = read(string.sub(data, i - #before, stop - 1))
			if p ~= nil then
				take(p)
			end
		end
		from = stop
	end
	-- Of two as likely, the nearer.
	local V = require("travel")
	local n, e = V.coords(game.player.position)
	for _, p in ipairs(out) do
		local a, b = V.coords(p.at)
		p.far = n ~= nil and a ~= nil and (a - n) ^ 2 + (b - e) ^ 2 or 1e9
		p.rank = p.score * 10 + (p.learned and 1 or ORDER[p.kind] or 9)
	end
	table.sort(out, function(a, b)
		if a.rank ~= b.rank then
			return a.rank < b.rank
		elseif a.far ~= b.far then
			return a.far < b.far
		end
		return a.name < b.name
	end)
	for i = #out, MOST + 1, -1 do
		out[i] = nil
	end
	return out
end

return L
