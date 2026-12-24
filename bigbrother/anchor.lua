-- Anchored hunting (Nav tab, Hunting route; on unless switched off). Hunting where you stand (Route: none), the spot
-- where hunting began is the anchor: carried off it by fights and by looting bodies far out (a wide loot range on
-- purpose), you're walked back once nothing is being fought or looted and you're farther than the distance set.
-- Lazy Mode keeps to its own kill spot, and RynthAI's dungeon hunt patrols a dungeon on purpose: neither is anchored.

local C = require("core")
local A = {}

-- Seconds between looks; seconds the engine must have nothing to fight or loot before the walk back; metres past
-- which an anchor is too far to walk back to (a death, a recall): you're anchored where you are instead.
A.EVERY, A.IDLE, A.FAR = 2, 4, 400
A.spot = nil
local idle_since = nil
local was_hunting = false

local function copy(p)
	return p and { cell = p.cell, x = p.x, y = p.y, z = p.z } or nil
end

-- Metres between two places, across the ground (nil when they can't be compared: different dungeons).
function A.distance(a, b)
	if a == nil or b == nil or a.cell == nil or b.cell == nil then
		return nil
	end
	local inside = function(p) return p.cell % 0x10000 >= 0x100 end
	if (inside(a) or inside(b)) and math.floor(a.cell / 0x10000) ~= math.floor(b.cell / 0x10000) then
		-- (A building's inside and the ground round it share a landblock; two dungeons don't.)
		return nil
	end
	local K = require("step")
	local ma, mb = K.meters(a), K.meters(b)
	if ma == nil or mb == nil then
		return nil
	end
	return math.sqrt((ma.x - mb.x) ^ 2 + (ma.y - mb.y) ^ 2)
end

-- Hunting where you stand: no route.
function A.no_route()
	local T = require("tank")
	local r = type(T.values) == "table" and T.values.Route or nil
	return r == nil or r == "" or r == T.NO_ROUTE
end

local function hunting()
	return C.tank ~= nil and C.tank.mode == "hunting"
end

-- Whether the anchor applies now (hunting where you stand, not Lazy Mode, not a dungeon hunt, no job of Big Brother's).
function A.applies()
	if C.S.anchor_on == false or not hunting() or not A.no_route() or C.job ~= nil then
		return false
	end
	local okZ, Z = pcall(require, "lazy")
	if okZ and type(Z) == "table" and Z.on == true then
		return false
	end
	local R = require("rynth")
	if R.on() and R.dunhunt then
		return false
	end
	return C.in_world() and C.alive()
end

-- Nothing being fought or looted: RynthAI's fighting and looting not at work; Tank idle.
function A.engine_idle()
	local R = require("rynth")
	if R.on() then
		for _, key in ipairs({ "combat", "loot" }) do
			local ok, st = pcall(function() return automation.state(key) end)
			local s = ok and type(st) == "table" and tostring(st.state or "") or ""
			if s == "Running" or s == "Wanting" or s == "WaitingForServer" then
				return false
			end
		end
		return true
	end
	local s = tostring(C.tank and C.tank.state or "")
	return s == "Idle" or s == "" or s == "Hunting"
end

-- Anchors here (the Anchor Here button, or hunting begun).
function A.set_here(why)
	A.spot = copy(game.player.position)
	idle_since = nil
	if A.spot ~= nil and why ~= nil then
		C.info("Hunting: anchored here (%s); you're walked back after fights and looting carry you more than %d m off.", why, tonumber(C.S.anchor_leash) or 30)
	end
end

-- One look: answers true when you were walked back.
function A.look()
	local h = hunting()
	if not h then
		A.spot, was_hunting, idle_since = nil, false, nil
		return false
	end
	if not was_hunting then
		was_hunting = true
		if A.no_route() then
			A.set_here("hunting began")
		end
	end
	if not A.applies() then
		idle_since = nil
		return false
	end
	if A.spot == nil then
		A.set_here("hunting where you stand")
		return false
	end
	local d = A.distance(A.spot, game.player.position)
	if d == nil or d > A.FAR then
		A.set_here("too far from the old spot to walk back")
		return false
	end
	if d <= (tonumber(C.S.anchor_leash) or 30) or not A.engine_idle() then
		idle_since = nil
		return false
	end
	idle_since = idle_since or os.clock()
	if os.clock() - idle_since < A.IDLE then
		return false
	end
	idle_since = nil
	local spot = A.spot
	C.info("Hunting: %d m from where you started hunting, nothing left to fight or loot here; walking back.", math.floor(d + 0.5))
	C.run("back to your hunting spot", function()
		require("restock").walk_to(spot, nil, false, "your hunting spot")
	end)
	return true
end

function A.describe()
	local d = A.spot and A.distance(A.spot, game.player.position) or nil
	return string.format("Anchored hunting %s, within %s m; applies now: %s; anchor: %s%s",
		C.S.anchor_on == false and "off" or "on", tostring(C.S.anchor_leash or 30), A.applies() and "yes" or "no",
		A.spot and string.format("%.1f, %.1f (cell %08X)", A.spot.x, A.spot.y, A.spot.cell) or "none",
		d and string.format(", %d m away", math.floor(d + 0.5)) or "")
end

C.spawn("anchor", function()
	while true do
		task.sleep(A.EVERY * 1000)
		C.breathe(1)
		pcall(A.look)
	end
end)

return A
