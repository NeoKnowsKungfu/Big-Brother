-- Anchored hunting (Nav tab, Hunting route; on unless switched off). Hunting where you stand (Route: none), the spot
-- where hunting began is the anchor: carried off it by fights and by looting bodies far out (a wide loot range on
-- purpose), you're walked back once nothing is being fought or looted and you're farther than the distance set.
-- Lazy Mode keeps to its own kill spot, and RynthAI's dungeon hunt patrols a dungeon on purpose: neither is anchored.

local C = require("core")
local A = {}

-- Seconds between looks; seconds the engine must have nothing to fight or loot before the walk back; metres past
-- which an anchor is too far to walk back to (a death, a recall): you're anchored where you are instead.
A.EVERY, A.IDLE, A.FAR = 2, 4, 400
-- Metres from the anchor that count as back; seconds before trying again after a walk that didn't get there; walks in a
-- row that didn't get there before giving up until the anchor is set again (or you come back within the distance).
A.HOME, A.RETRY, A.GIVE_UP = 5, 60, 3
A.failed, A.retry_at = 0, 0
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
	A.failed, A.retry_at = 0, 0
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
	if d <= (tonumber(C.S.anchor_leash) or 30) then
		idle_since = nil
		A.failed = 0
		return false
	end
	if not A.engine_idle() or A.failed >= A.GIVE_UP or os.clock() < A.retry_at then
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
		-- (The walk takes a function answering where to, and one answering whether you're there: 254 passed the spot
		-- itself, an error that left hunting paused every time.)
		local back, why = require("restock").walk_to(function() return spot end, function()
			local dd = A.distance(spot, game.player.position)
			return dd ~= nil and dd <= A.HOME
		end, false, "your hunting spot")
		if back then
			A.failed = 0
			return
		end
		A.failed = A.failed + 1
		A.retry_at = os.clock() + A.RETRY
		if A.failed >= A.GIVE_UP then
			C.say("Hunting: couldn't walk back to your hunting spot (%s), %d times; hunting on from here. Anchor Here (Nav tab) makes this the spot.", tostring(why), A.failed)
		else
			C.info("Hunting: the walk back to your hunting spot didn't get there (%s); trying again in a minute.", tostring(why))
		end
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
