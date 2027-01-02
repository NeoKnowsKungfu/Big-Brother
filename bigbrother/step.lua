-- Walking without touching portals. Pyreal's own walks keep off portals, but for those within 6 meters of
-- where the walk starts or ends: a person beside a portal, or one portal in a row of them, is walked to as
-- though the others were not there. So a walk that ends by such portals is brought to a place from which a
-- straight line to its end passes none of them; and one about to pass too near a portal is stopped and led
-- round it.

local C = require("core")
local K = {}

-- Meters: how near its ends Pyreal lets a walk come to portals (and a little); how far portals are looked
-- for; how near a way may pass one before the walk is stopped; and the room given it going round, the
-- first of these there is.
-- (Wider than at first: a portal took the character passing one by.)
local FREE, SEEN, TOUCH = 7.5, 45, 2.6
local ROOMS = { 3.6, 3.0, 2.5 }
-- How short of a person or a place to stop, and how far ahead to look.
local SHORT, AHEAD = 2.5, 7
local FLOOR = 3.5

-- A place in meters across the world: x, y and z (nil for one by map coordinates).
function K.meters(p)
	-- (Answers nil for nothing.)
	if p == nil then
		return nil
	elseif p.cell ~= nil then
		local block = math.floor(p.cell / 0x10000)
		return { x = math.floor(block / 0x100) * 192 + p.x, y = block % 0x100 * 192 + p.y, z = p.z, cell = p.cell }
	elseif p.ns ~= nil then
		return { x = (p.ew + 101.95) * 240, y = (p.ns + 101.95) * 240 }
	end
	return nil
end
-- And back, a place on the ground `like` is on.
local function place(x, y, like)
	if like.cell ~= nil and like.cell % 0x10000 >= 0x100 then
		local block = math.floor(like.cell / 0x10000)
		return { cell = like.cell, x = x - math.floor(block / 0x100) * 192, y = y - block % 0x100 * 192, z = like.z }
	end
	return { ns = y / 240 - 101.95, ew = x / 240 - 101.95 }
end

local function dist(a, b)
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end
local function level(a, b)
	return a.z == nil or b.z == nil or math.abs(a.z - b.z) < FLOOR
end
-- How near the line from a to b passes to p.
local function pass(a, b, p)
	local dx, dy = b.x - a.x, b.y - a.y
	local l = dx * dx + dy * dy
	local t = l > 0 and math.max(0, math.min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / l)) or 0
	return math.sqrt((a.x + t * dx - p.x) ^ 2 + (a.y + t * dy - p.y) ^ 2)
end
K.pass = pass

local function me()
	return K.meters(game.player.position)
end

-- How near a portal takes you, in metres: TOUCH, or more where one took the character from further off (learned,
-- and kept for the world).
local REACH_MOST = 4.5
K.reaches = nil
local function reaches()
	if K.reaches == nil then
		local ok, v = pcall(function() return store.world.bigbrother_reach end)
		K.reaches = ok and type(v) == "table" and v or {}
	end
	return K.reaches
end
function K.reach_of(m)
	local r = TOUCH
	for _, e in ipairs(reaches()) do
		if type(e) == "table" and tonumber(e.x) and math.sqrt((e.x - m.x) ^ 2 + (e.y - m.y) ^ 2) < 1.0 then
			r = math.max(r, tonumber(e.r) or r)
		end
	end
	return r
end
-- A portal that took the character when it wasn't meant to: where it stands (meters), and where the character
-- was just before. Its reach grows to cover that, and the last of the way there is marked, so the next walk keeps
-- further off and comes another way.
function K.wrong(at, name)
	if at == nil then
		return
	end
	-- (Where it last stood, looked at every 50 ms while walking; the trail is only a point a metre.)
	local before = K.last_pos ~= nil and os.clock() - (K.last_pos.when or -100) < 5 and K.last_pos or K.trail[#K.trail]
	local r = TOUCH
	if before ~= nil and level(before, at) then
		r = math.min(REACH_MOST, math.max(TOUCH, dist(before, at) + 0.3))
	end
	local list = reaches()
	local found = false
	for _, e in ipairs(list) do
		if type(e) == "table" and tonumber(e.x) and math.sqrt((e.x - at.x) ^ 2 + (e.y - at.y) ^ 2) < 1.0 then
			e.r, e.at, found = math.max(tonumber(e.r) or 0, r), os.time(), true
		end
	end
	if not found then
		table.insert(list, { x = at.x, y = at.y, z = at.z, r = r, name = name, at = os.time() })
		while #list > 200 do
			table.remove(list, 1)
		end
	end
	pcall(function() store.world.bigbrother_reach = list end)
	for i = #K.trail, math.max(1, #K.trail - 2), -1 do
		K.mark_bad(K.trail[i])
	end
end

-- The portals about that are not to be touched: all but `id`, and those the journey itself takes.
local function portals(id, journey)
	local out, takes = {}, {}
	for _, leg in ipairs(journey and journey.legs or {}) do
		if leg.kind == "portal" and leg.name ~= nil then
			takes[leg.name] = true
		end
	end
	local ok, list = pcall(function()
		return game.world:find({ class = "Portal", within = SEEN, sort = "distance", limit = 40 })
	end)
	for _, o in ipairs(ok and list or {}) do
		if o.class == "Portal" and o.id ~= id and not takes[o.name] and o.position ~= nil and o.position.cell ~= nil then
			local m = K.meters(o.position)
			m.name, m.id = o.name, o.id
			m.reach = K.reach_of(m)
			table.insert(out, m)
		end
	end
	return out
end

-- Where a movement stuck (a door frame, a corner by a portal): not chosen again for a while, so a walk tried
-- again goes another way rather than the same way into the same wall.
-- Kept for the world between sessions, so the Marketplace corner learned once stays learned. A spot's clock
-- starts again each time a walk steers clear of it, so one still in the way is never forgotten; one nobody has
-- come near in 60 days (a player who stood in a doorway, say) drops off.
local BAD_FOR, BAD_ROOM = 60 * 86400, 1.5
local saved_at = -1e9
-- A spot just steered clear of: its clock starts again (saved at most once a minute).
local function still_bad(b)
	b.at = os.time()
	if os.time() - saved_at >= 60 then
		saved_at = os.time()
		pcall(function() store.world.bigbrother_stuck = K.bad end)
	end
end
K.bad = nil
local function bad_list()
	if K.bad == nil then
		local ok, v = pcall(function() return store.world.bigbrother_stuck end)
		K.bad = {}
		for _, b in ipairs(ok and type(v) == "table" and v or {}) do
			if type(b) == "table" and tonumber(b.x) and tonumber(b.y) and os.time() - (tonumber(b.at) or 0) < BAD_FOR then
				K.bad[#K.bad + 1] = b
			end
		end
	end
	return K.bad
end
function K.mark_bad(p)
	if p ~= nil then
		local list = bad_list()
		table.insert(list, { x = p.x, y = p.y, z = p.z, at = os.time() })
		while #list > 200 do
			table.remove(list, 1)
		end
		pcall(function() store.world.bigbrother_stuck = list end)
	end
end
local function bad_near(c)
	-- (Asked for each of many spots in a row, against up to 200 marks.)
	C.breathe(3)
	local now = os.time()
	for _, b in ipairs(bad_list()) do
		if now - b.at < BAD_FOR and level(c, b) and dist(c, b) < BAD_ROOM then
			still_bad(b)
			return true
		end
	end
	return false
end
K.bad_near = bad_near
-- Whether the line a to b passes by where a movement stuck.
local function bad_on(a, b)
	local now = os.time()
	for _, p in ipairs(bad_list()) do
		if now - p.at < BAD_FOR and level(a, p) and pass(a, b, p) < BAD_ROOM then
			still_bad(p)
			return true
		end
	end
	return false
end
-- Where the character has been lately, a point every metre or so: the way back out of a corner.
K.trail = {}
local function note_trail()
	local a = me()
	local last = K.trail[#K.trail]
	if a ~= nil and (last == nil or dist(a, last) >= 1) then
		table.insert(K.trail, { x = a.x, y = a.y, z = a.z, like = game.player.position })
		while #K.trail > 40 do
			table.remove(K.trail, 1)
		end
	end
end
-- A movement to a point; one that sticks marks the point and where it stuck.
local function move(pt, range)
	local ok, why = pawait(nav.move_to(pt, range))
	if not ok and tostring(why) == "stuck" then
		K.mark_bad(K.meters(pt))
		K.mark_bad(me())
	end
	return ok, why
end
-- Two or more points in one movement (it keeps running between them, rather than stopping at each).
local function move_along(points, range)
	local ok, why = pawait(nav.move_along(points, { range = range }))
	if not ok and string.find(tostring(why), "stuck", 1, true) then
		-- (Where it stuck, and the corner it was making for; not the end, which the next way goes to as well.)
		K.mark_bad(K.meters(points[1]))
		K.mark_bad(me())
	end
	return ok, why
end

-- Whether the line a to b keeps `room` from each portal. One nearer than that at its start may be left, not neared.
local function clear(a, b, list, room)
	for _, p in ipairs(list) do
		local r = math.max(room, (p.reach or TOUCH) + (room - TOUCH > 0 and room - TOUCH or 0))
		if level(a, p) and pass(a, b, p) < math.min(r, dist(a, p) - 0.05) and K.at_height(K.z_by(a, b, p), p) then
			return false
		end
	end
	return true
end
-- Whether nothing solid stands between.
local function sight(a, b, like)
	local ok, seen = pcall(function() return nav.sight(place(b.x, b.y, like), place(a.x, a.y, like)) end)
	return not (ok and seen == false)
end

-- (`before` nil: a journey that takes portals of its own.)
local function stopped(before)
	return C.cancelled or C.hold ~= nil or before ~= nil and C.arrivals() > before
end

-- Where a walk to `to` ends: in meters, whether it is a portal's own id, and how short of it to stop.
local function goal(to)
	if type(to) == "number" then
		local o = game.world:get(to)
		local t = o ~= nil and K.meters(o.position) or nil
		if t == nil then
			return nil
		end
		t.portal = o.class == "Portal"
		t.short = t.portal and 0.3 or SHORT
		return t
	end
	local t = K.meters(to)
	if t ~= nil then
		t.short = SHORT
	end
	return t
end
local function crowded(t, list)
	for _, p in ipairs(list) do
		if dist(t, p) < FREE and level(t, p) then
			return true
		end
	end
	return false
end
-- The end of a straight walk from a to the goal.
local function finish(a, t)
	local d = dist(a, t)
	if t.portal or d <= t.short then
		return t
	end
	local f = (d - t.short + 0.3) / d
	return { x = a.x + (t.x - a.x) * f, y = a.y + (t.y - a.y) * f, z = a.z }
end

-- The height of the line a to b where it comes nearest to p (nil where a height isn't known).
function K.z_by(a, b, p)
	if a.z == nil or b.z == nil then
		return a.z
	end
	local dx, dy = b.x - a.x, b.y - a.y
	local l = dx * dx + dy * dy
	local t = l > 0 and math.max(0, math.min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / l)) or 0
	return a.z + (b.z - a.z) * t
end
-- Whether a portal at `p` stands at the height the character will be at as it passes: feet within PORTAL_HIGH of
-- the portal's foot. (A ramp or a floor above or below it passes it by.) `z` nil: can't tell, so yes.
local PORTAL_HIGH = 1.6
local function at_height(z, p)
	return z == nil or p.z == nil or math.abs(z - p.z) < PORTAL_HIGH
end
K.at_height = at_height
-- The portal the character is about to run into, by the way it is really moving (from `prev` to `here`, a moment
-- apart), or nil. Looks up to `most` metres ahead (where the walk ends), and minds the height it is climbing or
-- dropping to.
function K.ahead(here, prev, list, most)
	local mx, my = here.x - prev.x, here.y - prev.y
	local moved_m = math.sqrt(mx * mx + my * my)
	if moved_m < 0.15 then
		return nil
	end
	local l = math.max(3, moved_m * 12)
	if most ~= nil then
		l = math.min(l, most)
	end
	local ux, uy = mx / moved_m, my / moved_m
	local climb = (here.z ~= nil and prev.z ~= nil) and (here.z - prev.z) / moved_m or 0
	for _, p in ipairs(list) do
		local r = (p.reach or TOUCH) + 0.4
		-- The nearest it comes, how far along that is, and how high the character will be there.
		local along = math.max(0, math.min(l, (p.x - here.x) * ux + (p.y - here.y) * uy))
		local cx, cy = here.x + ux * along, here.y + uy * along
		local near = math.sqrt((cx - p.x) ^ 2 + (cy - p.y) ^ 2)
		local z = here.z ~= nil and here.z + climb * along or nil
		if near < r and near < dist(here, p) - 0.05 and at_height(z, p) then
			return p
		end
	end
	return nil
end

-- Awaits a movement, looking out for portals: answers "done", ok and why; or "crowd" once the goal is seen
-- to have portals by it; or "near", the portal about to be touched and the way past it.
local early = nil
-- Standing still while a journey is said to be under way (28 Dec 06:01, the Books callout: a recall Pyreal chose landed
-- in a walled town with a gatekeeper; its journey waited there three minutes, and so did Big Brother): stopped after
-- K.STALL seconds in one spot (K.STALL_RECALL while a recall is being cast), "stalled". K.break_off: asked for by the
-- idle watchdog.
K.STALL, K.STALL_RECALL, K.break_off, K.AT_DOOR = 15, 30, false, 2
-- The shut door you stand at (`id`: the one Pyreal says it's at), but for one just tried: nil when there's none.
K.doors_tried = {}
function K.shut_door(id)
	local function shut(o, by)
		local d = o ~= nil and o.open ~= true and o.position ~= nil and type(o.distance) == "function" and o:distance() or nil
		return d ~= nil and d <= by and os.clock() - (K.doors_tried[o.id] or -1e9) > 60
	end
	local ok, best = pcall(function()
		local o = id ~= nil and game.world:get(id) or nil
		if shut(o, 5) then
			return o
		end
		for _, x in ipairs(game.world:find({ class = "Door", within = 3.5, sort = "distance" })) do
			if shut(x, 3.5) then
				return x
			end
		end
	end)
	return ok and best or nil
end
local function watch(promise, to, look_goal)
	local still_at, still_since = nil, os.clock()
	local looked = nil
	K.break_off = false
	local done, ok, r = false, nil, nil
	C.spawn("step", function()
		ok, r = pawait(promise)
		done = true
	end)
	local seen_at = nil
	while not done do
		task.sleep(50)
		note_trail()
		-- Far enough: what the walk was for is done (a person in reach, short of the spot they stand on).
		if not done and early ~= nil and early() == true then
			nav.stop()
			C.wait_for(function() return done end, 3)
			return "done", true, "there"
		end
		if not done then
			local got, j = pcall(function() return nav.journey() end)
			j = got and type(j) == "table" and j or nil
			local here = me()
			if here == nil or C.in_portal_space() or still_at == nil or dist(here, still_at) > 1.5 or math.abs((here.z or 0) - (still_at.z or 0)) > 2 then
				still_at, still_since = here, os.clock()
			end
			local leg = j ~= nil and type(j.legs) == "table" and j.legs[j.leg or 0] or nil
			-- (Pyreal uses a shut door four times, 4 s apart, before it says so: the watch gave up first, and a door looked like
			-- a dead end. 2 Jan 03:14, the Empyrean Foundry: out to the Marketplace from before a door with its lever beside it.)
			local most = type(leg) == "table" and (leg.kind == "recall" or leg.kind == "hand_back" or leg.kind == "door") and K.STALL_RECALL or K.STALL
			-- Two seconds at a shut door that hasn't opened: it isn't waited out at all. Its key is used, or its lever gone to
			-- (way.lua). (2 Jan 04:00: stood before the Foundry's door with its key in the pack.)
			if still_at ~= looked and os.clock() - still_since > K.AT_DOOR and here ~= nil and not C.in_portal_space() then
				looked = still_at
				local d = K.shut_door(type(leg) == "table" and leg.kind == "door" and leg.object or nil)
				if d ~= nil then
					nav.stop()
					C.wait_for(function() return done end, 3)
					return "done", false, "door_shut: " .. tostring(d.name or "a door")
				end
			end
			if K.break_off or os.clock() - still_since > most then
				K.break_off = false
				nav.stop()
				C.wait_for(function() return done end, 3)
				return "done", false, "stalled"
			end
			local list = here ~= nil and portals(type(to) == "number" and to or nil, j) or {}
			local found, data = nil, nil
			if #list > 0 then
				local t = look_goal and goal(to) or nil
				if t ~= nil and dist(here, t) < 30 and level(here, t) and crowded(t, list) then
					found = "crowd"
				elseif j ~= nil then
					local a, left = here, AHEAD
					for i, q in ipairs(j.route or {}) do
						local b = K.meters(q)
						if b == nil or left <= 0 then
							break
						end
						for _, p in ipairs(list) do
							-- (One it is walking away from is let be.)
							if level(here, p) and dist(here, p) < AHEAD and pass(a, b, p) < (p.reach or TOUCH)
								and pass(a, b, p) < dist(here, p) - 0.1 and at_height(K.z_by(a, b, p), p) then
								found, data = "near", { portal = p, route = j.route, at = i, list = list }
							end
						end
						left = left - dist(a, b)
						a = b
						if found ~= nil then
							break
						end
					end
				end
			end
			-- What is right in front, by the way the character is really moving (a walk cuts corners its route
			-- doesn't show): a portal about to be run into stops it, whatever the route says.
			if found == nil and here ~= nil and seen_at ~= nil then
				local g = goal(to)
				local p = K.ahead(here, seen_at, list, g and level(here, g) and dist(here, g) or nil)
				if p ~= nil then
					found = "near"
					local route = j and j.route or { place(here.x + (here.x - seen_at.x) * 10, here.y + (here.y - seen_at.y) * 10, game.player.position) }
					data = { portal = p, route = route, at = 1, list = list }
					C.info("Stopped: about to walk into %s.", tostring(p.name or "a portal"))
				end
			end
			seen_at = here
			if here ~= nil then
				K.last_pos = { x = here.x, y = here.y, z = here.z, when = os.clock() }
			end
			if found ~= nil and not done then
				nav.stop()
				C.wait_for(function() return done end, 3)
				return found, data
			end
		end
	end
	return "done", ok, r
end

-- Round the portal in the way: to a place beside it, then on to where the way comes out past it.
local function dodge(d)
	local a, p = me(), d.portal
	if a == nil then
		return false
	end
	-- The first of the way that is well past it.
	local b = nil
	for i = d.at, #d.route do
		local q = K.meters(d.route[i])
		if q ~= nil and dist(q, p) >= 3 then
			b = q
			break
		end
	end
	if b == nil then
		return false
	end
	-- Not a long way on: just past it.
	local l = dist(p, b)
	if l > 5 then
		b = { x = p.x + (b.x - p.x) / l * 5, y = p.y + (b.y - p.y) / l * 5, z = b.z }
	end
	for _, room in ipairs(ROOMS) do
		local best, best_l = nil, nil
		for _, r in ipairs({ room + 0.5, room + 1.5, room + 3 }) do
			for k = 0, 15 do
				local c = { x = p.x + math.cos(k * math.pi / 8) * r, y = p.y + math.sin(k * math.pi / 8) * r, z = a.z }
				local far = dist(a, c) + dist(c, b)
				if (best_l == nil or far < best_l) and not bad_near(c) and not bad_on(a, c) and not bad_on(c, b) and clear(a, c, d.list, room) and clear(c, b, d.list, room)
					and sight(a, c, game.player.position) and sight(c, b, game.player.position) then
					best, best_l = c, far
				end
			end
			task.sleep(0)
		end
		if best ~= nil then
			C.info("Going round a portal.")
			local like = game.player.position
			-- Round it and on, in one run.
			local ok = move_along({ place(best.x, best.y, like), place(b.x, b.y, like) }, 0.8)
			return ok
		end
	end
	return false
end

-- Beside a portal, with the goal on its far side: off to one side of it before the walk begins.
local function leave(t, list)
	local a = me()
	if a == nil or t == nil or dist(a, t) < 5 then
		return
	end
	for _, p in ipairs(list) do
		if level(a, p) and dist(a, p) < 4 and pass(a, t, p) < ROOMS[2] and pass(a, t, p) < dist(a, p) - 0.1 then
			local best, best_l = nil, nil
			for k = 0, 23 do
				local c = { x = p.x + math.cos(k * math.pi / 12) * 4.5, y = p.y + math.sin(k * math.pi / 12) * 4.5, z = a.z }
				local far = dist(a, c) + dist(c, t) + (pass(c, t, p) < ROOMS[2] and 1000 or 0)
				if (best_l == nil or far < best_l) and not bad_near(c) and clear(a, c, list, ROOMS[2]) and sight(a, c, game.player.position) then
					best, best_l = c, far
				end
			end
			if best ~= nil then
				move(place(best.x, best.y, game.player.position), 0.6)
			end
			return
		end
	end
end

-- Whether a spot stands at least `room` from every portal on its floor.
local function apart(s, list, room)
	for _, p in ipairs(list) do
		if level(s, p) and dist(s, p) < math.max(room, (p.reach or TOUCH) + 0.6) then
			return false
		end
	end
	return true
end
-- The place to walk straight to a goal with portals by it from; or true, for where the character stands.
local function stand(t, list)
	local a = me()
	for _, room in ipairs(ROOMS) do
		if dist(a, t) < 15 and clear(a, finish(a, t), list, room) and sight(a, finish(a, t), game.player.position) then
			return true
		end
		local best, best_s = nil, nil
		for _, r in ipairs({ 9, 7.5, 6, 4.5 }) do
			for k = 0, 23 do
				local s = { x = t.x + math.cos(k * math.pi / 12) * r, y = t.y + math.sin(k * math.pi / 12) * r, z = t.z or a.z }
				local like = t.cell ~= nil and t or game.player.position
				if not bad_near(s) and apart(s, list, TOUCH + 0.6) and clear(s, finish(s, t), list, room) and sight(s, finish(s, t), like) then
					-- The nearest; one by no portal at all, where Pyreal's own walk keeps off them, above the rest; and
					-- one reached by a straight line clear of them above one that isn't.
					local score = dist(a, s) + (crowded(s, list) and 1000 or 0) + (clear(a, s, list, TOUCH) and 0 or 500)
					if best_s == nil or score < best_s then
						best, best_s = place(s.x, s.y, like), score
					end
				end
			end
			task.sleep(0)
		end
		if best ~= nil then
			return best
		end
	end
	-- None keeps that room: the line that keeps furthest from them all.
	local best, most = nil, -1
	for _, r in ipairs({ 10, 8, 6, 4.5 }) do
		for k = 0, 35 do
			local s = { x = t.x + math.cos(k * math.pi / 18) * r, y = t.y + math.sin(k * math.pi / 18) * r, z = t.z or a.z }
			local like = t.cell ~= nil and t or game.player.position
			local room = math.huge
			for _, p in ipairs(list) do
				if level(s, p) then
					room = math.min(room, pass(s, finish(s, t), p), dist(s, p))
				end
			end
			room = room - dist(a, s) / 1000
			if room > most and sight(s, finish(s, t), like) then
				best, most = place(s.x, s.y, like), room
			end
		end
		task.sleep(0)
	end
	return best
end

-- Walks to `to`, an object's id or a place, as nav.path_to does with `opts`, touching no portal but one that
-- is `to` itself or the journey's own. Inside a task. Answers true, or false and why.
-- Out of a spot the character stuck in: back the way it came a few metres (else a step to one side clear of
-- portals and walls), so the walk tried again starts somewhere else. Answers whether it moved.
function K.jump_over(a, list)
	local h, pos = game.player.heading, game.player.position
	local was = K.jumped_at
	if h == nil or pos == nil or pos.cell == nil or (was ~= nil and os.clock() - was.t < 60 and dist(a, was) < 3) then
		return false
	end
	local ux, uy = math.sin(math.rad(h)), math.cos(math.rad(h))
	if not clear(a, { x = a.x + ux * 14, y = a.y + uy * 14, z = a.z }, list, 4) then
		return false
	end
	local ok, way = pcall(function() return nav.walkable(pos, place(a.x + ux * 6, a.y + uy * 6, pos)) end)
	if not ok or (type(way) == "table" and way.clear == false and way.why == "drop") then
		return false
	end
	K.jumped_at = { x = a.x, y = a.y, z = a.z, t = os.clock() }
	C.info("Stuck: jumping forward over what's in the way.")
	pcall(function() pawait(nav.jump({ ms = 500, direction = "forward" })) end)
	task.sleep(1200)
	local b = me()
	return b ~= nil and dist(a, b) >= 2
end
function K.unstick()
	local a = me()
	if a == nil then
		return false
	end
	K.mark_bad(a)
	local list = portals(nil)
	-- (Over it first, as Pyreal 0.6.2 does: a jump forward at half power. Not toward a portal, nor where the ground falls
	-- away, nor twice running at one spot.)
	if K.jump_over(a, list) then
		return true
	end
	-- Back along the trail: the latest point at least 3 metres off, in sight, by no portal.
	for i = #K.trail, 1, -1 do
		local q = K.trail[i]
		if dist(a, q) >= 3 and dist(a, q) <= 12 and level(a, q) and not bad_near(q) and clear(a, q, list, ROOMS[3])
			and sight(a, q, game.player.position) then
			C.info("Stuck: backing out a few metres to try another way.")
			local ok = move(place(q.x, q.y, game.player.position), 0.8)
			if ok then
				return true
			end
			break
		end
	end
	-- Else a step aside.
	for _, r in ipairs({ 3, 2 }) do
		for k = 0, 7 do
			local c = { x = a.x + math.cos(k * math.pi / 4) * r, y = a.y + math.sin(k * math.pi / 4) * r, z = a.z }
			if not bad_near(c) and clear(a, c, list, ROOMS[3]) and sight(a, c, game.player.position) then
				C.info("Stuck: a step aside to try another way.")
				if move(place(c.x, c.y, game.player.position), 0.6) then
					return true
				end
			end
		end
	end
	return false
end

-- A ledge between you and where a walk inside a dungeon goes that Pyreal's planner has no way down (24 Dec, 03:35:
-- in Tusker Pits, stuck on a ledge until you jumped down, and then it carried on): stepped off toward it, as you did.
-- Only inside one dungeon, the spot at least K.DROP_BELOW metres below and within K.DROP_WITHIN across, your health at
-- least K.DROP_HEALTH. Answers whether you came down.
K.DROP_BELOW, K.DROP_WITHIN, K.DROP_HEALTH = 3, 80, 0.6
function K.drop_toward(to)
	local pos = game.player.position
	local tp = to
	if type(to) == "number" then
		local ok, o = pcall(function() return game.world:get(to) end)
		tp = ok and o and o.position or nil
	end
	local a, t = me(), type(tp) == "table" and K.meters(tp) or nil
	if a == nil or t == nil or pos == nil or pos.cell == nil or tp.cell == nil or a.z == nil or t.z == nil then
		return false
	end
	if pos.cell % 0x10000 < 0x100 or math.floor(pos.cell / 0x10000) ~= math.floor(tp.cell / 0x10000) then
		return false
	end
	local d = dist(a, t)
	if t.z > a.z - K.DROP_BELOW or d > K.DROP_WITHIN or d < 0.5 then
		return false
	end
	local h = game.player.health
	if h and h.max and h.max > 0 and (h.current or 0) / h.max < K.DROP_HEALTH then
		return false
	end
	local ux, uy = (t.x - a.x) / d, (t.y - a.y) / d
	for _, r in ipairs({ 3, 6, 10 }) do
		local r2 = math.min(r, d)
		C.info("Ledge: Pyreal has no way down planned; stepping off toward where the walk goes (%d m).", r)
		pcall(move, place(a.x + ux * r2, a.y + uy * r2, pos), 0.8)
		task.sleep(1500)
		local b = me()
		if b ~= nil and b.z ~= nil and b.z < a.z - 2 then
			C.say("Stepped off a ledge Pyreal had no way down from; on from below.")
			return true
		end
	end
	return false
end

-- Down off a cliff outdoors, toward `to`, the way a player does it: turned that way, run forward, and jumped when that
-- gets nowhere (28 Dec 06:19, the Books callout: left on the cliff in Patriarch's Valley, the fight 170 m off below; run
-- off by hand it cost 46 health). For when Pyreal's walk has no way down. Ends once you've come down K.FELL metres or
-- are there; never begun or gone on with under K.LEAP_HEALTH of your health. Answers whether you came down or got there.
K.FELL, K.LEAP_HEALTH = 8, 0.5
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
function K.leap_toward(to, there)
	local t, a = K.meters(to), me()
	local pos = game.player.position
	if t == nil or a == nil or a.z == nil or pos == nil or pos.cell == nil or pos.cell % 0x10000 >= 0x100 then
		return false
	end
	local top, side = a.z, 0
	local SIDES = { 0, 35, -35, 70, -70 }
	C.info("Ledge: no way down planned; running off it toward where the walk goes (%d m).", math.floor(dist(a, t)))
	for _ = 1, 24 do
		local h = game.player.health
		if C.cancelled or not C.alive() or (there ~= nil and there() == true) then
			return C.alive() and not C.cancelled
		elseif h ~= nil and (h.max or 0) > 0 and (h.current or 0) / h.max < K.LEAP_HEALTH then
			return false
		end
		local b = me()
		if b == nil or dist(b, t) < 10 then
			return b ~= nil
		end
		local heading = (math.deg(atan2(t.x - b.x, t.y - b.y)) + SIDES[side + 1]) % 360
		pcall(function() pawait(nav.face(heading)) end)
		pcall(function() pawait(nav.motion("forward", 1500)) end)
		local c = me()
		if c ~= nil and dist(b, c) < 2 then
			pcall(function() pawait(nav.jump({ ms = 500, heading = heading, direction = "forward" })) end)
			task.sleep(700)
		end
		-- Landed: the height the same for half a second.
		local z, since = nil, os.clock()
		C.wait_for(function()
			local p = me()
			if p == nil or p.z == nil or z == nil or math.abs(p.z - z) > 0.3 then
				z, since = p and p.z, os.clock()
			end
			return os.clock() - since >= 0.5
		end, 12)
		c = me()
		if c ~= nil and c.z ~= nil and c.z < top - K.FELL then
			C.info("Ledge: down (%d m); on from here.", math.floor(top - c.z))
			return true
		end
		if c == nil or dist(b, c) < 2 then
			side = (side + 1) % #SIDES
		end
	end
	return false
end

-- A person (an NPC or a shopkeeper) standing on the spot a walk goes to: places.txt and the quest data give where
-- people stand, and a walk to that very spot ran on into them, pushing, instead of stopping beside them to talk.
-- Looked for once the walk is near the spot; the walk ends within TALK metres of them.
K.TALK = 2.2
local PEOPLE = { Npc = true, Vendor = true }
function K.person_at(to)
	local t = type(to) == "table" and K.meters(to) or nil
	if t == nil then
		return nil
	end
	local ok, list = pcall(function() return game.world:find({ sort = "distance", within = 60, limit = 40 }) end)
	for _, o in ipairs(ok and list or {}) do
		if PEOPLE[o.class] and o.id ~= game.player.id then
			local m = K.meters(o.position)
			if m ~= nil and dist(m, t) < 2.5 and level(m, t) then
				return o
			end
		end
	end
	return nil
end
-- The test that ends a walk to `to` beside the person standing there, or who `to` is (nil when it's neither). (29 Dec
-- 23:51: reached by a portal, Edric Thane was walked to by his id, which had no such end: run at until Pyreal gave up.)
local function beside_person(to)
	if type(to) == "number" then
		local ok, o = pcall(function() return game.world:get(to) end)
		if not ok or o == nil or not PEOPLE[o.class] then
			return nil
		end
		return function()
			local good, d = pcall(function() return game.world:get(to):distance() end)
			return good and d ~= nil and d <= K.TALK
		end
	end
	local t = type(to) == "table" and K.meters(to) or nil
	if t == nil then
		return nil
	end
	local person, looked = nil, -100
	return function()
		local here = me()
		if here == nil or dist(here, t) > 40 then
			return false
		end
		if person == nil and os.clock() - looked >= 1 then
			looked = os.clock()
			person = K.person_at(to)
		end
		if person == nil then
			return false
		end
		local ok, d = pcall(function() return person:distance() end)
		return ok and d ~= nil and d <= K.TALK
	end
end

-- (Pyreal 0.6.4 on: a walk a creature stands in the way of ends "blocked: <its name>"; "stuck" till then, which is what
-- every walk here and the trips know how to go on from. Who it was is kept for what's said.)
function K.reason(r)
	local who = string.match(tostring(r), "^blocked: (.+)$")
	K.blocker = who ~= nil and { name = who, at = os.clock() } or nil
	return who ~= nil and "stuck" or r
end
local go_there
function K.go(to, opts)
	local ok, r, more = go_there(to, opts)
	return ok, ok and r or K.reason(r), more
end
function go_there(to, opts)
	opts = opts or {}
	-- `opts.early`: a test that ends the walk as soon as it answers true. Not passed on to Pyreal.
	local was = early
	local mine, near = opts.early, beside_person(to)
	if near ~= nil and opts.to_spot ~= true then
		early = function() return (mine ~= nil and mine() == true) or near() end
	else
		early = mine
	end
	opts.early = nil
	opts.to_spot_kept = opts.to_spot
	opts.to_spot = nil
	local guard = K.guard_person(to, opts.to_spot_kept)
	opts.to_spot_kept = nil
	local ok, a, b = pcall(K.walk, to, opts)
	early = was
	if guard ~= nil then
		guard.on = false
	end
	if not ok then
		error(a, 0)
	end
	-- (Ended by the guard: there, whatever word the walk came back with.)
	if guard ~= nil and guard.there then
		return true, "there"
	end
	return a, b
end
-- Never run at a person: whichever way a walk goes, and whatever the game calls who it's to, it ends once they're
-- within K.TALK metres by where you both stand. (31 Dec 07:11, the trip to Edric Thane: pushed at him for minutes. The
-- walk's own end is looked at only while that walk is watched, by one reading of the distance; this looks by itself.)
-- One of the same name nearer than the one it's to is as good: some stand in twos.
local NOBODY = { Player = true, Monster = true, Portal = true, Corpse = true, Door = true }
function K.guard_person(to, spot)
	if spot then
		return nil
	end
	local g = { on = true }
	local id, name = type(to) == "number" and to or nil, nil
	local t = type(to) == "table" and K.meters(to) or nil
	if id ~= nil then
		local ok, o = pcall(function() return game.world:get(id) end)
		if not ok or o == nil or NOBODY[o.class] or (o.container or 0) ~= 0 then
			return nil
		end
		name = o.name
	end
	local function off(o)
		local a, m = me(), o ~= nil and o.position ~= nil and K.meters(o.position) or nil
		return a ~= nil and m ~= nil and level(a, m) and dist(a, m) or nil
	end
	local looked, last = -100, nil
	local function at_them()
		if id == nil then
			-- (To a spot: who stands on it, once near.)
			local a = me()
			if a == nil or t == nil or dist(a, t) > 12 then
				return nil
			end
			if last == nil and os.clock() - looked >= 1 then
				looked = os.clock()
				last = K.person_at(to)
			end
			return last ~= nil and off(last) or nil
		end
		local ok, o = pcall(function() return game.world:get(id) end)
		local d = ok and off(o) or nil
		if (d == nil or d > K.TALK) and name ~= nil and os.clock() - looked >= 0.3 then
			looked = os.clock()
			local good, list = pcall(function() return game.world:find({ name = name, sort = "distance", within = 6, limit = 4 }) end)
			for _, x in ipairs(good and type(list) == "table" and list or {}) do
				local e = x.name == name and x.id ~= id and not NOBODY[x.class] and off(x) or nil
				if e ~= nil and (d == nil or e < d) then
					d = e
				end
			end
		end
		return d
	end
	C.spawn("step", function()
		while g.on do
			task.sleep(150)
			local d = g.on and at_them() or nil
			if d ~= nil and d <= K.TALK then
				if not g.there then
					g.there = true
					local ok, o = pcall(function() return id ~= nil and game.world:get(id) or last end)
					C.info(string.format("Stopped beside %s (%.1f m; the game's own reading %s, a %s).", tostring(ok and o and o.name or name), d,
						tostring(ok and o and select(2, pcall(function() return string.format("%.1f", o:distance()) end)) or "?"), tostring(ok and o and o.class or "?")))
				end
				nav.stop()
			end
		end
	end)
	return g
end
-- What a walk to `to` may cost in falls: inside one dungeon, none when there's a way without any. (31 Dec 06:40, Tusker
-- Abode: falls allowed, Pyreal's way off the bridge was a step off its side, to the pit's very bottom.) A share of your
-- health, or nil. In a task.
function K.falls(to)
	local share = math.min(0.5, (C.S and tonumber(C.S.fall_share) or 0) / 100)
	if share <= 0 then
		return nil
	end
	local p, q = game.player.position, to
	if type(to) == "number" then
		local ok, o = pcall(function() return game.world:get(to) end)
		q = ok and o and o.position or nil
	end
	if p == nil or p.cell == nil or type(q) ~= "table" or q.cell == nil or p.cell % 0x10000 < 0x100 or q.cell % 0x10000 < 0x100
		or math.floor(p.cell / 0x10000) ~= math.floor(q.cell / 0x10000) then
		return share
	end
	local ok, plan = require("way").await(nav.plan(to, { portals = false, recalls = false, max_fall_health_share = 0 }), 8)
	return ok == true and type(plan) == "table" and 0 or share
end
-- K.walk, ended as soon as `there` answers true.
function K.walk_till(to, opts, there)
	local was = early
	early = there
	local good, ok, r, more = pcall(K.walk, to, opts)
	early = was
	if not good then
		error(ok, 0)
	end
	return ok, r, more
end
function K.walk(to, opts)
	C.gone()
	-- Drops off ledges that cost some health, up to the share Settings allows (0: only unhurt ones); walks with no
	-- portals too (inside a dungeon, the way down to Sir Bellas: the setting never reached them).
	if opts.max_fall_health_share == nil then
		opts.max_fall_health_share = K.falls(to)
	end
	local before = opts.portals == false and C.arrivals() or nil
	local dodges, staged = 0, false
	local function moved(promise, target, look)
		while true do
			local what, x, y = watch(promise, target, look)
			if what == "near" and dodges < 5 and not stopped(before) then
				dodges = dodges + 1
				if not dodge(x) then
					if before == nil then
						-- A journey that takes portals of its own (whose portals the route may not name): on as it
						-- was going; a wrong one is seen by what it took, and learned.
						dodges = 5
					else
						-- No way round it from here: stopped, not on into it (as a stuck walk: the caller backs out
						-- and tries again another way).
						return "done", false, "stuck"
					end
				end
			elseif what ~= "near" then
				return what, x, y
			end
			if stopped(before) then
				return "done", false, "interrupted"
			end
			promise = nav.path_to(target, target == to and opts or { portals = false, recalls = false })
			if dodges >= 5 then
				return "done", pawait(promise)
			end
		end
	end
	-- `opts.plain`: Pyreal's own walk, without the going round and the standing off (a walk that stuck that way).
	local plain = opts.plain
	opts.plain = nil
	if plain then
		staged = true
	else
		leave(goal(to), portals(type(to) == "number" and to or nil))
	end
	while true do
		if stopped(before) then
			return false, "interrupted"
		end
		local t = goal(to)
		local here = me()
		if not staged and t ~= nil and here ~= nil and dist(here, t) < 30 and dist(here, t) > t.short and level(here, t) then
			local list = portals(type(to) == "number" and to or nil)
			if crowded(t, list) then
				staged = true
				-- A walk to where a portal stands (going to take it): the line in is chosen against the others only.
				-- (Counting it as well left no line clear, and the fallback could stand beside the one next to it.)
				local others = {}
				for _, p in ipairs(list) do
					if dist(p, t) > 1.0 or not level(p, t) then
						others[#others + 1] = p
					end
				end
				local from = stand(t, others)
				local ready = from == true
				if type(from) == "table" then
					local what, ok = moved(nav.path_to(from, { portals = false, recalls = false }), from, false)
					ready = what == "done" and ok == true
				end
				if stopped(before) then
					return false, "interrupted"
				end
				here = me()
				-- The straight line once more, from where it really stands.
				-- (The place stood at was chosen for this line: it is walked, not left to the planner, which goes
				-- near any portal close to the end.)
				if ready and here ~= nil then
					return pawait(nav.move_to(to, t.short))
				end
			end
		end
		local what, ok, r = moved(nav.path_to(to, opts), to, not staged)
		if what == "done" then
			-- (A walk with no portals of its own: stuck, as any that got nowhere.)
			if ok ~= true and r == "stalled" and opts.portals == false then
				r = "stuck"
			end
			return ok, r
		elseif stopped(before) then
			return false, "interrupted"
		end
		-- ("crowd": about again, for the last of the way.)
	end
end

-- Into the portal `id` and no other: to a spot a few metres off it from which the straight line in passes no
-- other portal (one in a row of them, like the Subway's), then straight in. Inside a task. Answers true once
-- in portal space, or false and why.
local LINE_ROOM = TOUCH + 0.4
-- Whether the straight line from here to the portal `id` passes no other portal.
function K.clear_to(id)
	local o = game.world:get(id)
	local t = o and K.meters(o.position) or nil
	local a = me()
	-- (Where either isn't known, there's nothing to tell by.)
	return t == nil or a == nil or clear(a, t, portals(id), LINE_ROOM)
end
-- Into the portal `id`: straight in, the way Pyreal walks (round walls), watched every 50 ms; only if another
-- portal is about to be touched on the way does it go the careful way (K.enter_careful). Answers true once in
-- portal space, or false and why.
function K.enter(id)
	local before = C.arrivals()
	local function gone()
		return C.teleporting and C.teleporting(before) or C.arrivals() > before
	end
	local o = game.world:get(id)
	if o == nil or o.position == nil then
		return false, "the portal is not in sight"
	end
	local list = portals(id)
	local what, ok, why = watch(nav.path_to(id, { portals = false, recalls = false }), id, false)
	if gone() or C.wait_for(gone, 2) then
		return true, "into it"
	elseif C.cancelled then
		return false, "cancelled"
	elseif what == "near" or (what == "done" and not ok and tostring(why) ~= "interrupted") then
		nav.stop()
		C.info("Into the portal: %s; going the careful way.", what == "near" and "another portal is in the way" or ("the walk stopped (" .. tostring(why) .. ")"))
		return K.enter_careful(id)
	end
	-- Reached it without being taken (stopped at its edge): the last step, straight.
	return K.step_in(id, list, gone)
end
function K.enter_careful(id)
	local before = C.arrivals()
	local function gone()
		return C.teleporting and C.teleporting(before) or C.arrivals() > before
	end
	local o = game.world:get(id)
	local t = o and K.meters(o.position) or nil
	if t == nil then
		return false, "the portal is not in sight"
	end
	local list = portals(id)
	local a = me()
	if a ~= nil and dist(a, t) <= 6 and level(a, t) and clear(a, t, list, LINE_ROOM) then
		return K.step_in(id, list, gone)
	end
	-- The spot to go in from: the line from it keeps clear of the others, and it keeps clear of them too.
	local like = o.position
	local best, best_s = nil, nil
	for _, r in ipairs({ 4, 5, 3.4, 6 }) do
		for k = 0, 23 do
			local s = { x = t.x + math.cos(k * math.pi / 12) * r, y = t.y + math.sin(k * math.pi / 12) * r, z = t.z }
			local room = math.huge
			for _, p in ipairs(list) do
				if level(s, p) then
					room = math.min(room, dist(s, p), pass(s, t, p))
				end
			end
			local need = LINE_ROOM
			for _, p in ipairs(list) do
				if level(s, p) and (dist(s, p) < (p.reach or TOUCH) + 0.6 or pass(s, t, p) < (p.reach or TOUCH) + 0.4) then
					need = math.huge
				end
			end
			if room >= need and not bad_near(s) and sight(s, t, like) then
				-- The nearest by a way that passes no portal; one only reached past others well below it.
				local score = (a and dist(a, s) or 0) - math.min(room, 8)
					+ ((a ~= nil and clear(a, s, list, TOUCH + 0.4) and not bad_on(a, s)) and 0 or 200)
				if best_s == nil or score < best_s then
					best, best_s = s, score
				end
			end
		end
		if best ~= nil then
			break
		end
		task.sleep(0)
	end
	if best == nil then
		return false, "no clear way into it: other portals stand too close"
	end
	C.info(string.format("Into the portal: from a spot %.1f m off it, clear of the others.", dist(best, t)))
	local ok, why = K.walk(place(best.x, best.y, like), { portals = false, recalls = false })
	if gone() then
		-- Another portal took the character on the way: the caller sees which.
		return true, "into a portal on the way"
	end
	if C.cancelled then
		return false, "cancelled"
	end
	-- (A walk stops short of a place: the last of the way to the spot, straight.)
	local here = me()
	if here ~= nil and dist(here, best) > 0.6 and dist(here, best) < 4 then
		local what = watch(nav.move_to(place(best.x, best.y, like), 0.4), id, false)
		if gone() then
			return true, "into a portal on the way"
		elseif what == "near" then
			return false, "another portal stood in the way to the spot"
		end
		here = me()
	end
	if here == nil or not clear(here, t, list, TOUCH) then
		return false, "couldn't reach the spot to go in from (" .. tostring(why) .. ")"
	end
	return K.step_in(id, list, gone)
end

-- The last of the way in, from where the line to it is clear: the portal is used (the client then walks straight
-- into it, as a player clicking it does), else walked into; either way watched every 50 ms, and stopped if
-- another portal is about to be touched. (A move to the portal alone stops at its edge without going in.)
function K.step_in(id, list, gone)
	local tries = { function() return nav.move_to(id, 0) end, function() return act.use(id) end,
		function() return nav.path_to(id, { portals = false, recalls = false }) end }
	for _, start in ipairs(tries) do
		if gone() then
			return true, "into it"
		end
		pcall(start)
		local prev = me()
		local t0 = os.clock()
		while os.clock() - t0 < 5 do
			task.sleep(50)
			local refused = K.refused and K.refused(t0 - 1)
			if gone() then
				return true, "into it"
			elseif C.cancelled then
				return false, "cancelled"
			elseif refused then
				nav.stop()
				return false, refused
			end
			local here = me()
			if here ~= nil and prev ~= nil then
				local o = game.world:get(id)
				local t = o and K.meters(o.position) or nil
				local p = K.ahead(here, prev, list, t and dist(here, t) or nil)
				if p ~= nil then
					nav.stop()
					C.info("Stopped: about to walk into %s.", tostring(p.name or "a portal"))
					return false, "another portal stood in the way in"
				end
			end
			prev = here
		end
		nav.stop()
	end
	return gone() or C.wait_for(gone, 2), "the portal didn't take you"
end

return K
