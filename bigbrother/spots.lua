-- Spot hunts (Progression, Ready for it?): one spawn in a UCM dungeon, gone to and hunted there. Conquest allows one
-- character on ONE spawn in a UCM dungeon, standing still: a spot hunt takes you into the dungeon, walks you to the
-- spot, anchors you there and starts hunting.
--
-- The spots: those you save yourself (stand on a spawn, Save Spot Here), and a spot list of your own, if you have one,
-- in Big Brother's data folder (extras/spots.txt, lines "Dungeon|Spot name|ns|ew|z", z in metres; # starts a note).
-- Big Brother comes with none of its own.

local C = require("core")
local SP = {}

SP.FILE = "extras/spots.txt"
SP.NEAR = 3 -- metres from the spot that count as there
local loaded = nil

local function low(s)
	return string.lower(tostring(s or ""))
end
-- A place's short name: "Abandoned Experiment (Olthoi X)" is "abandoned experiment".
function SP.short(name)
	local n = string.match(tostring(name or ""), "^(.-)%s*%(") or tostring(name or "")
	return low(n ~= "" and n or name)
end

-- The spot list file, read once.
function SP.load(again)
	if loaded ~= nil and not again then
		return loaded
	end
	loaded = {}
	local ok, text = pcall(function() return files.data(SP.FILE) end)
	if not ok or type(text) ~= "string" then
		return loaded
	end
	for line in string.gmatch(text, "[^\r\n]+") do
		if not string.find(line, "^%s*#") then
			local d, n, ns, ew, z = string.match(line, "^%s*([^|]+)|([^|]+)|([%-%d.]+)|([%-%d.]+)|?([%-%d.]*)")
			if d ~= nil then
				loaded[#loaded + 1] = { dungeon = d, name = n, ns = tonumber(ns), ew = tonumber(ew), z = tonumber(z) or 0, from = "list" }
			end
		end
	end
	return loaded
end

-- The spots of a place (a guide entry's name, or a dungeon's): your own first, then the list's.
function SP.of(place_name)
	local want = SP.short(place_name)
	local out = {}
	for _, s in ipairs(C.S.spot_hunts or {}) do
		if SP.short(s.dungeon) == want then
			out[#out + 1] = s
		end
	end
	for _, s in ipairs(SP.load()) do
		local d = SP.short(s.dungeon)
		if d == want or string.find(want, d, 1, true) or string.find(d, want, 1, true) then
			out[#out + 1] = s
		end
	end
	return out
end

-- Where a spot is, as a place the client's planner takes inside the dungeon you stand in: your own cell (which names
-- the dungeon) and the spot's offset in the landblock (as Tank takes a route's map coordinates inside a dungeon). A
-- spot you saved is its own place.
function SP.place(s)
	if s.cell ~= nil then
		return { cell = s.cell, x = s.x, y = s.y, z = s.z }
	end
	local me = game.player.position
	if me == nil or me.cell == nil or me.cell % 0x10000 < 0x100 then
		return nil
	end
	local block = math.floor(me.cell / 0x10000)
	local x = (s.ew + 101.95) * 240 - math.floor(block / 0x100) * 192
	local y = (s.ns + 101.95) * 240 - block % 0x100 * 192
	if math.abs(x) > 1000 or math.abs(y) > 1000 then
		return nil
	end
	return { cell = me.cell, x = x, y = y, z = s.z or 0 }
end

-- Save Spot Here: where you stand, a spot of the UCM dungeon you're in.
function SP.save_here()
	local RU = require("rules")
	local g = RU.ucm_at()
	local p = game.player.position
	if g == nil or p == nil then
		return false, "stand on a spawn inside a UCM dungeon first"
	end
	C.S.spot_hunts = C.S.spot_hunts or {}
	local n = 0
	for _, s in ipairs(C.S.spot_hunts) do
		if SP.short(s.dungeon) == SP.short(g.name) then
			n = n + 1
		end
	end
	local s = { dungeon = g.name, name = string.format("My spot %d", n + 1), cell = p.cell, x = p.x, y = p.y, z = p.z, from = "mine" }
	table.insert(C.S.spot_hunts, s)
	C.save()
	return true, string.format("%s: %s saved", g.name, s.name)
end

-- Hunts spot `s` of guide place `g` (in a task): into the dungeon (its portal), to the spot, anchored, hunting.
function SP.hunt(g, s)
	local RU, A = require("rules"), require("anchor")
	local name = SP.short(g.name)
	local function inside()
		local h = RU.ucm_at()
		return h ~= nil and SP.short(h.name) == name
	end
	if not inside() then
		C.say("Spot hunt: going to %s first.", g.name)
		local QSx, V = require("qscript"), require("travel")
		local via = (V.portal_called(name) ~= nil or require("places").place(name, "\tPortal\t") ~= nil) and name
			or (g.via ~= nil and V.portal_called(g.via) ~= nil and g.via) or nil
		if via == nil then
			return false, "Big Brother doesn't know the way into " .. g.name .. " yet: go in once (Go There, then its portal) and try again"
		end
		local ok, why = QSx.DO.portal({ a = via })
		if not ok then
			return false, tostring(why)
		end
		if not inside() then
			C.wait_for(inside, 15)
		end
		if not inside() then
			return false, "not inside " .. g.name .. " (its own portal is inside " .. tostring(via) .. ": take it once, and try again)"
		end
	end
	local at = SP.place(s)
	if at == nil then
		return false, "the spot couldn't be placed in this dungeon"
	end
	C.say("Spot hunt: walking to %s, %s.", g.name, s.name)
	local QSx = require("qscript")
	local ran, busy = C.run("spot hunt", function()
		local ok, why = QSx.walk(at, function() return QSx.dist(game.player.position, at) <= SP.NEAR end, s.name)
		if not ok and QSx.dist(game.player.position, at) > SP.NEAR * 3 then
			C.say("Spot hunt: couldn't get to %s (%s).", s.name, tostring(why))
			SP.failed = true
		end
		return "stay"
	end)
	if not ran then
		return false, tostring(busy)
	end
	if SP.failed then
		SP.failed = nil
		return false, "couldn't get to the spot"
	end
	A.set_here("a spot hunt")
	require("tank").hunt(true)
	C.say("Spot hunt: on %s in %s, anchored there (one spawn, standing still), and hunting.", s.name, g.name)
	return true
end

return SP
