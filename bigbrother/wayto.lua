-- The way to you from the Marketplace, in words, for a player who asks where you are (Stalk Me Mode): the portals to
-- take, which way to run and how far, and the dungeon's portal. (30 Dec 08:24.)
--
-- For somebody else, so only what anyone can use: the Marketplace's and the Town Network's portals, and the portals Big
-- Brother has seen. Never your recalls, your lifestones, a mansion, or a player's Gateway.

local C = require("core")
local P = require("portals")
local TOWNS = require("towns")
local W = {}

local NETWORK = 0x0007                -- the Town Network's landblock
local UNIT = 240                      -- metres to a map unit
local PORTAL, LIMITED, HOPS = 25, 60, 4   -- seconds: a portal with the walk to it, and one only some levels may take

local function V()
	return require("travel")
end
local function SK()
	return require("stalk")
end
local function block(p)
	return P.block(p)
end
local function market()
	return require("restock").MARKET
end
-- Whether a place is inside a dungeon (not a town's building).
local function in_dungeon(p)
	return p.cell ~= nil and p.cell % 0x10000 >= 0x100 and not SK().is_building(block(p))
end
local function map(n, e)
	return string.format("%.1f%s, %.1f%s", math.abs(n), n < 0 and "S" or "N", math.abs(e), e < 0 and "W" or "E")
end
-- Map coordinates of a place out of doors or in a town's building; nil inside a dungeon.
local function coords(p)
	if p == nil or p.cell ~= nil and in_dungeon(p) then
		return nil
	end
	return V().reckon(p)
end
local function portal_name(k)
	local n = P.short(k.name)
	if string.lower(n) == "town network" then
		return "Town Network"
	end
	local lv = ""
	if (k.min or 0) > 1 and (k.max or 0) > 0 then
		lv = string.format(" (level %d-%d)", k.min, k.max)
	elseif (k.min or 0) > 1 then
		lv = string.format(" (level %d+)", k.min)
	elseif (k.max or 0) > 0 then
		lv = string.format(" (up to level %d)", k.max)
	end
	return n .. " portal" .. lv
end
W.portal_name = portal_name

-- Everywhere portals alone take you from the Marketplace: { to, s, names }, and the portals known.
local function landings()
	local ports, mansion = {}, V().mansion_block()
	for i, k in ipairs(P.list()) do
		if i % 40 == 0 then
			C.breathe(0.5)
		end
		local from = block(k.from)
		if k.to ~= nil and from ~= nil and from ~= mansion and block(k.to) ~= mansion and from ~= block(k.to)
			and not string.find(string.lower(k.name or ""), "gateway", 1, true) then
			local limited = (k.min or 0) > 1 or (k.max or 0) > 0
			ports[#ports + 1] = { name = portal_name(k), from = from, at = k.from, to = k.to, lands = block(k.to), s = PORTAL + (limited and LIMITED or 0) }
		end
	end
	ports[#ports + 1] = { name = "Town Network", from = market(), to = { cell = NETWORK * 0x10000 + 0x145 }, lands = NETWORK, s = PORTAL }
	for _, t in ipairs(TOWNS) do
		ports[#ports + 1] = { name = portal_name({ name = t[1] }), from = NETWORK, to = { ns = t[2], ew = t[3] }, s = PORTAL }
	end
	local best, out = { [market()] = 0 }, {}
	local frontier = { [market()] = { s = 0, names = {} } }
	for _ = 1, HOPS do
		local nxt = {}
		for i, p in ipairs(ports) do
			if i % 40 == 0 then
				C.breathe(0.5)
			end
			local r = frontier[p.from]
			if r ~= nil then
				local names = {}
				for j, n in ipairs(r.names) do
					names[j] = n
				end
				names[#names + 1] = p.name
				local l = { to = p.to, lands = p.lands, s = r.s + p.s, names = names }
				out[#out + 1] = l
				if p.lands ~= nil and (best[p.lands] == nil or l.s < best[p.lands]) then
					best[p.lands] = l.s
					nxt[p.lands] = l
				end
			end
		end
		frontier = nxt
		if next(frontier) == nil then
			break
		end
	end
	return out, ports
end

local DIRS = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local function run_words(n1, e1, n2, e2)
	local m = math.sqrt((n1 - n2) ^ 2 + (e1 - e2) ^ 2) * UNIT
	if m < 40 then
		return nil, m
	end
	local dir = DIRS[math.floor((math.deg(atan2(e2 - e1, n2 - n1)) % 360) / 45 + 0.5) % 8 + 1]
	local far = m >= 1000 and string.format("%.1f km", m / 1000) or string.format("%d m", math.floor(m / 10 + 0.5) * 10)
	return string.format("run %s %s to %s", far, dir, map(n2, e2)), m
end

-- The quickest way to `goal`: { s, steps }, or nil. A dungeon is reached by a portal seen to land in it, or by its entrance.
local function way(goal, all, ports, seen)
	local best = nil
	local function take(s, steps)
		if best == nil or s < best.s then
			best = { s = s, steps = steps }
		end
	end
	local function with(steps, more)
		local out = {}
		for i, x in ipairs(steps) do
			out[i] = x
		end
		if more ~= nil then
			out[#out + 1] = more
		end
		return out
	end
	local n2, e2 = coords(goal)
	if n2 ~= nil then
		for i, l in ipairs(all) do
			if i % 40 == 0 then
				C.breathe(0.5)
			end
			local n1, e1 = coords(l.to)
			if n1 ~= nil then
				local run, m = run_words(n1, e1, n2, e2)
				take(l.s + m * 0.26, with(l.names, run))
			end
		end
		return best
	end
	local b = block(goal)
	if b == nil or seen[b] then
		return nil
	end
	seen[b] = true
	for _, l in ipairs(all) do
		if l.lands == b then
			take(l.s, with(l.names))
		end
	end
	for _, p in ipairs(ports) do
		if p.lands == b and p.at ~= nil and p.from ~= b then
			local w = way(p.at, all, ports, seen)
			if w ~= nil then
				take(w.s + p.s, with(w.steps, p.name))
			end
		end
	end
	local dg = SK().dungeon_of(b)
	if dg and dg.ns ~= nil then
		local w = way({ ns = dg.ns, ew = dg.ew }, all, ports, seen)
		if w ~= nil then
			take(w.s + PORTAL, with(w.steps, dg.name .. " portal"))
		end
	end
	seen[b] = nil
	return best
end

-- The way to a place (default: where you stand), in words, or nil and why there's none. Inside a task.
function W.words(p)
	p = p or game.player.position
	if p == nil or p.cell == nil then
		return nil, "my place can't be read right now"
	end
	SK().where(p)       -- (Has the places read.)
	if block(p) == market() then
		return "I'm in the Marketplace: type /mp"
	end
	local all, ports = landings()
	local w = way(p, all, ports, {})
	if w == nil then
		return nil, "I don't know how this place is reached"
	end
	return "/mp > " .. table.concat(w.steps, " > ")
end

return W
