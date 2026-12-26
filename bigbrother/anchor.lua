-- Anchored hunting. Hunting where you stand (Route: none), the spot you anchored at (Anchor Here, by Stop Hunting on
-- the Hunt tab, or on the Nav tab) is the anchor: carried off it by fights and by looting bodies far out (a wide loot
-- range on purpose), you're walked back once nothing is being fought or looted and you're farther than the distance
-- set. Only an anchor you set: hunting begun doesn't anchor by itself (25 Dec: "I dont think it needs to automatically
-- anchor when you click start hunt"). Drop Anchor lets it go.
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
-- Getting back is never ahead of staying alive (23:53: walked back through a herd while being hit, healing late):
-- the walk starts only with no monster within A.CLOSE metres, health at least A.SAFE, and no health lost for A.HURT
-- seconds; on the way, a monster that close or any health lost breaks it off, hunting goes on, and it's tried again
-- once things are quiet (not counted as a walk that couldn't get there).
A.CLOSE, A.SAFE, A.HURT = 15, 0.80, 8
A.broke = 0
local last_health, hurt_at = nil, -1000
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

function A.health()
	local h = game.player.health
	return h and h.max and h.max > 0 and (h.current or 0) / h.max or 1
end

-- A monster within A.CLOSE metres (nil when none, or when Big Brother can't look).
function A.monster_close()
	local ok, list = pcall(function() return game.world:find({ monster = true, within = A.CLOSE, sort = "distance" }) end)
	return ok and type(list) == "table" and list[1] or nil
end

-- Health lost since the last look (a hit), noted.
local function note_health()
	local h = A.health()
	if last_health ~= nil and h < last_health - 0.01 then
		hurt_at = os.clock()
	end
	last_health = h
end

-- Whether it's quiet enough to walk back: why not, or nil.
function A.unsafe()
	if A.health() < A.SAFE then
		return string.format("health %d%%", math.floor(A.health() * 100 + 0.5))
	end
	if os.clock() - hurt_at < A.HURT then
		return "being hit"
	end
	local m = A.monster_close()
	if m ~= nil then
		return string.format("%s close by", tostring(m.name or "a monster"))
	end
	return nil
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
	if A.spot == nil or not hunting() or not A.no_route() or C.job ~= nil then
		return false
	end
	-- (A loop about to leave: no walk back meanwhile.)
	local okL, L = pcall(require, "loops")
	if okL and type(L) == "table" and L.running ~= nil then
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

-- Your hunting spot: the anchor, else where this hunt began (hunting where you stand), else nil.
A.began = nil
function A.home()
	return A.spot or A.began
end
-- Lets the anchor go (Drop Anchor).
function A.drop()
	A.spot, idle_since = nil, nil
	A.failed, A.retry_at = 0, 0
	A.changed = true
end
-- Anchor Here, or Drop Anchor when anchored. Answers whether you're anchored now.
function A.toggle()
	if A.spot ~= nil then
		A.drop()
		return false
	end
	A.set_here()
	return A.spot ~= nil
end
-- Anchors here (the Anchor Here button).
function A.set_here(why)
	A.changed = true
	A.spot = copy(game.player.position)
	idle_since = nil
	A.failed, A.retry_at = 0, 0
	if A.spot ~= nil and why ~= nil then
		C.info("Hunting: anchored here (%s); you're walked back after fights and looting carry you more than %d m off.", why, tonumber(C.S.anchor_leash) or 30)
	end
end

-- One look: answers true when you were walked back.
function A.look()
	note_health()
	-- (The anchor stays till you drop it: stopping and starting again, it's where you set it.)
	local h = hunting()
	if not h then
		was_hunting, idle_since, A.began = false, nil, nil
		return false
	end
	if not was_hunting and A.no_route() then
		-- Where this hunt began: never walked back to, but your hunting spot for the idle watchdog (waiting on
		-- respawns there, not nudged) and where a loop brings you back to.
		A.began = copy(game.player.position)
	end
	was_hunting = true
	if not A.applies() then
		idle_since = nil
		return false
	end
	-- Far from it (a recall, a trip): not walked back from there; back within reach, it applies again.
	local d = A.distance(A.spot, game.player.position)
	if d == nil or d > A.FAR then
		idle_since = nil
		return false
	end
	if d <= (tonumber(C.S.anchor_leash) or 30) then
		idle_since = nil
		A.failed = 0
		return false
	end
	if not A.engine_idle() or A.failed >= A.GIVE_UP or os.clock() < A.retry_at or A.unsafe() ~= nil then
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
		local start, broke = A.health(), nil
		local function home()
			local dd = A.distance(spot, game.player.position)
			return dd ~= nil and dd <= A.HOME
		end
		local back, why = require("restock").walk_to(function() return spot end, function()
			if home() then
				return true
			end
			-- A fight found you on the way: that comes first.
			local h = A.health()
			if h < start - 0.01 or h < A.SAFE then
				broke = "you were hit"
			else
				local m = A.monster_close()
				broke = m ~= nil and string.format("%s came close", tostring(m.name or "a monster")) or nil
			end
			return broke ~= nil
		end, false, "your hunting spot", true)
		if broke ~= nil and not home() then
			A.broke = A.broke + 1
			hurt_at = os.clock()
			C.info("Hunting: stopped walking back to your hunting spot (%s); fighting first, then on the way again.", broke)
			return
		end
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
	return string.format("Anchored hunting %s, within %s m; applies now: %s; anchor: %s%s; walk back waits for: %s; walks broken off for a fight: %d; walks that didn't get there: %d",
		A.spot ~= nil and "on (Anchor Here)" or "off (no anchor set)", tostring(C.S.anchor_leash or 30), A.applies() and "yes" or "no",
		A.spot and string.format("%.1f, %.1f (cell %08X)", A.spot.x, A.spot.y, A.spot.cell) or "none",
		d and string.format(", %d m away", math.floor(d + 0.5)) or "", tostring(A.unsafe() or "nothing"), A.broke, A.failed)
end

C.spawn("anchor", function()
	while true do
		task.sleep(A.EVERY * 1000)
		C.breathe(1)
		pcall(A.look)
	end
end)

return A
