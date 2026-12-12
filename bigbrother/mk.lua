-- Markers on the game screen: Pyreal's direction arrow, marks in the world and on the radar, and lines on the
-- map. Each only where the host offers it (host.has), and every call guarded: a marker that can't be drawn
-- never stops what asked for it.

local C = require("core")
local MK = { target = nil }

local function has(cap)
	local ok, yes = pcall(function() return host.has(cap) end)
	return ok and yes == true
end
local function call(fn)
	local ok, r = pcall(fn)
	if not ok then
		C.error("Markers", r)
		return nil
	end
	return r
end

-- A place as a marker takes it: { cell, x, y, z } or { ns, ew }; nil when it has neither.
function MK.position(p)
	if type(p) ~= "table" then
		return nil
	elseif p.cell ~= nil then
		return { cell = p.cell, x = p.x or 0, y = p.y or 0, z = p.z or 0 }
	elseif p.ns ~= nil and p.ew ~= nil then
		return { ns = p.ns, ew = p.ew }
	end
	return nil
end

-- A place indoors, seen from where the character stands: in another landblock the arrow points at the
-- building from outside (the same spot on the landscape), or at a dungeon's entrance, since Pyreal can't point
-- into a landblock it hasn't loaded.
function MK.reachable(place)
	if type(place) ~= "table" or place.cell == nil or place.cell % 0x10000 < 0x100 then
		return place
	end
	local block = math.floor(place.cell / 0x10000)
	local here = game.player.position
	if here ~= nil and here.cell ~= nil and math.floor(here.cell / 0x10000) == block then
		return place
	end
	local ok, dg = pcall(function() return require("stalk").dungeon_of(block) end)
	if ok and dg then
		return dg.ns ~= nil and { ns = dg.ns, ew = dg.ew } or place
	elseif ok and dg == false then
		local x = math.max(0, math.min(191.9, place.x or 0))
		local y = math.max(0, math.min(191.9, place.y or 0))
		return { cell = block * 0x10000 + math.floor(x / 24) * 8 + math.floor(y / 24) + 1, x = x, y = y, z = place.z or 0 }
	end
	return place
end

-- Points the arrow at `place`, labelled; answers whether it could.
function MK.arrow(place, label)
	place = MK.reachable(place)
	local pos = MK.position(place)
	if pos == nil or not has("overlay.arrow") then
		return false
	end
	MK.target = { place = place, label = label }
	return call(function()
		markers.arrow:set{ position = pos, label = label }
		return true
	end) == true
end
function MK.clear_arrow()
	MK.target = nil
	if has("overlay.arrow") then
		call(function()
			markers.arrow:clear()
		end)
	end
end

-- A mark in the world and on the radar at `place`; answers whether either was drawn.
local marks = {}
function MK.mark(place, label, color)
	local pos = MK.position(place)
	if pos == nil then
		return false
	end
	local any = false
	for _, kind in ipairs({ "world", "radar" }) do
		if has("overlay." .. kind) then
			local m = call(function()
				return markers[kind]:add{ position = pos, label = label, color = color or "#E3A564" }
			end)
			if m ~= nil then
				marks[#marks + 1] = m
				any = true
			end
		end
	end
	return any
end

-- Points on the map (each a place outdoors, or { ns, ew }), joined by a line when there are several.
function MK.map(points, label)
	if not has("overlay.map") then
		return false
	end
	local V = require("travel")
	local list = {}
	for _, p in ipairs(points) do
		local ns, ew = V.coords(p)
		if ns ~= nil then
			list[#list + 1] = { ns = ns, ew = ew }
		end
	end
	if #list == 0 then
		return false
	end
	local m = call(function()
		return markers.map:add{ points = list, line = #list > 1, label = label, color = "#E3A564" }
	end)
	if m ~= nil then
		marks[#marks + 1] = m
	end
	return m ~= nil
end

-- Takes down every mark and the arrow.
function MK.clear()
	marks = {}
	MK.target = nil
	call(function()
		markers.clear()
	end)
end

-- Whether the host draws any of them.
function MK.any()
	return has("overlay.arrow") or has("overlay.world") or has("overlay.radar") or has("overlay.map")
end

return MK
