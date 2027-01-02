-- Getting there inside a dungeon when Pyreal's own walk says there is no way: past a ledge it won't step off, a door it
-- found shut, a pit in the floor, a doorway something stands in. Every walk of Big Brother's comes here when it fails
-- (restock.lua's walk_to), so no quest, loop or errand needs a way typed in for it.
--
-- (Tusker Redeemer's and Rampager's tusks: never once collected. Pyreal's planner answered "no_path" from where the
-- portal leaves you, the same was asked again, and the step was given up on.)
--
-- Pyreal tells what a dungeon is made of (nav.rooms): its rooms, and the ways between them, each with its door, its drop
-- or what blocks it. The way is worked out over those; the walk goes as far as Pyreal's planner takes it, and what stops
-- it there is dealt with for what it is: a door is opened (with your key, when it's locked and you have it), a ledge or a
-- pit stepped off, anything else pushed past. One that can't be passed is left out, and the next way tried.
-- Falls: only as far as your setting allows (Settings, "Trips may jump down ledges...").

local C = require("core")
local Y = { status = "" }

Y.STEPS, Y.MOST = 24, 360          -- hindrances dealt with, and seconds, for one walk
Y.SAFE_DROP = 4.5                  -- metres anyone lands from unhurt
Y.SHUT_FOR = 600                   -- seconds a way that couldn't be passed is left out

local function K()
	return require("step")
end
local function block(p)
	return p ~= nil and p.cell ~= nil and math.floor(p.cell / 0x10000) or nil
end
local function indoors(p)
	return p ~= nil and p.cell ~= nil and p.cell % 0x10000 >= 0x100
end
local function flat(a, b)
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end
local function gap(a, b)
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + ((a.z or 0) - (b.z or 0)) ^ 2)
end
local function health()
	local h = game.player.health
	return h ~= nil and (h.max or 0) > 0 and (h.current or 0) / h.max or 1
end
local function share()
	return math.min(0.5, (tonumber(C.S.fall_share) or 0) / 100)
end
-- The longest drop your setting allows, in metres: a fall costs more the further it is.
function Y.drop_most()
	local s = share()
	return s <= 0 and Y.SAFE_DROP or Y.SAFE_DROP + 40 * s
end

-- What a promise of Pyreal's answers, waited for `secs` at most: true and its answer, or false and why. One that never
-- answers would hold the job, and Tank with it, for good.
Y.WAIT = 20
function Y.await(q, secs, there)
	local done, ok, r = false, false, nil
	C.spawn("the way", function()
		ok, r = pawait(q)
		done = true
	end)
	C.wait_for(function() return done or C.cancelled or (there ~= nil and there() == true) end, secs or Y.WAIT)
	if not done then
		return false, "no answer from Pyreal"
	end
	return ok, r
end
-- Pyreal's rooms of the dungeon you're in. Pyreal (to 0.6.3 at least) throws the answer away unless a walk is under way
-- when it's ready, and never answers then; so a walk to where you stand is asked for right behind it, which ends after
-- it by itself. (29 Dec 02:34, Tusker Abode: waited for an answer that never came, Tank held paused, Tusker Redeemers
-- striking at you for minutes.)
Y.ROOMS_WAIT = 8
function Y.ask_rooms(there)
	local p = game.player.position
	local good, q = pcall(nav.rooms, p)
	if not good then
		return false, tostring(q)
	end
	local lent, walk = pcall(nav.path_to, { cell = p.cell, x = p.x, y = p.y, z = p.z }, { portals = false, recalls = false })
	if lent then
		C.spawn("the way", function() pawait(walk) end)
	end
	return Y.await(q, Y.ROOMS_WAIT, there)
end

-- What it met on the way, for Collect Logs: where you stood, the way chosen, each drop, each thing not passed.
Y.notes = {}
function Y.note(fmt, ...)
	local ok, t = pcall(string.format, fmt, ...)
	local p = game.player.position or {}
	Y.notes[#Y.notes + 1] = string.format("%s at %X %.1f %.1f %.1f: %s", os.date("%H:%M:%S"), p.cell or 0, p.x or 0, p.y or 0, p.z or 0, ok and t or tostring(fmt))
	if #Y.notes > 80 then
		table.remove(Y.notes, 1)
	end
end
local function spot(q)
	return q ~= nil and string.format("%.1f %.1f %.1f", q.x or 0, q.y or 0, q.z or 0) or "none"
end
function Y.note_route(m, here, to, route)
	if route == nil then
		Y.note("room %s to %s: no way", tostring(here), tostring(to))
		return
	end
	local out = {}
	for _, x in ipairs(route) do
		local w = x.way
		if (w.blocked or (tonumber(w.drop) or 0) > 1) and #out < 6 then
			out[#out + 1] = string.format("%s>%s %s%sopening %s, stand %s then %s", tostring(x.from), tostring(x.to), w.blocked and "blocked " or "",
				w.drop and string.format("drop %.1f ", tonumber(w.drop) or 0) or "", spot(w.at), spot(m.rooms[x.from].middle), spot(m.rooms[x.to].middle))
		end
	end
	Y.note("room %s to %s: %d rooms; %s", tostring(here), tostring(to), #route, #out > 0 and table.concat(out, " | ") or "all walked")
end

-- The dungeon -----------------------------------------------------------------------------------------

local shut = {}      -- ways that couldn't be passed: [key] = when
local function way_key(b, w)
	return string.format("%x:%s:%s:%d:%d", b or 0, tostring(w.a), tostring(w.b), math.floor((w.at and w.at.x or 0) + 0.5), math.floor((w.at and w.at.y or 0) + 0.5))
end
-- The rooms about you: { block, rooms = by id, of = room id by cell, ways = by room id }, or nil and why.
function Y.map(there)
	if nav.rooms == nil then
		return nil, "this Pyreal can't tell a dungeon's rooms"
	end
	local p = game.player.position
	local good, ok, r = pcall(Y.ask_rooms, there)
	if not good or not ok or type(r) ~= "table" or type(r.rooms) ~= "table" or #r.rooms == 0 then
		return nil, tostring(good and r or ok)
	end
	local m = { block = block(p), rooms = {}, of = {}, ways = {}, near = {} }
	for i, room in ipairs(r.rooms) do
		if i % 40 == 0 then
			C.breathe(1)
		end
		m.rooms[room.id], m.ways[room.id] = room, {}
		for _, c in ipairs(room.cells or {}) do
			m.of[c] = room.id
		end
	end
	for i, w in ipairs(r.ways or {}) do
		if i % 40 == 0 then
			C.breathe(1)
		end
		if w.b ~= nil and m.rooms[w.a] ~= nil and m.rooms[w.b] ~= nil then
			table.insert(m.ways[w.a], { w = w, to = w.b })
			if not w.one_way then
				table.insert(m.ways[w.b], { w = w, to = w.a })
			end
			m.near[w.a], m.near[w.b] = m.near[w.a] or {}, m.near[w.b] or {}
			table.insert(m.near[w.a], w.b)
			table.insert(m.near[w.b], w.a)
		end
	end
	return m
end
-- The room a place is in: by its cell, else the one whose middle is nearest at about its height.
function Y.room_of(m, p)
	if p == nil or p.cell == nil then
		return nil
	end
	-- (A place known by its offset alone has your cell, not its own: told by its being away from you in "your" cell.)
	local me = game.player.position
	local borrowed = me ~= nil and p.cell == me.cell and gap(p, me) > 12
	local id = not borrowed and m.of[p.cell] or nil
	if id ~= nil then
		return id
	end
	local best, bd = nil, 30
	for rid, r in pairs(m.rooms) do
		if r.middle ~= nil and math.abs((r.middle.z or 0) - (p.z or 0)) < 4 then
			local d = gap(r.middle, p)
			if d < bd then
				best, bd = rid, d
			end
		end
	end
	return best
end
-- What was found shut is tried again (a door unlocked since).
function Y.reopen()
	shut = {}
end
local function key_for(door)
	-- (The game's data says which key it takes: that one, or none. 1 Jan 07:58: the Aetherium Vault tried with a Virindi
	-- Singularity Key.)
	local okk, keys = pcall(require("maker").door_keys, door and door.name, door and door.position)
	if okk and #keys > 0 then
		for _, it in ipairs(game.inventory.items()) do
			for _, k in ipairs(keys) do
				if string.lower(it.name or "") == string.lower(k) then
					return it, true
				end
			end
		end
		return nil, false, keys[1]
	end
	-- A key named for the door ("Sapphire Door Key" for the Sapphire Door), else any key or lockpick in your pack.
	local name, any = string.lower(tostring(door and door.name or "")), nil
	for _, it in ipairs(game.inventory.items()) do
		local n = string.lower(it.name or "")
		if string.find(n, "%f[%a]key%f[%A]") then
			if name ~= "" and name ~= "door" and string.find(n, name, 1, true) then
				return it, true
			end
			any = any or it
		end
	end
	return any, false
end
-- What going from room `from` by `e` costs, in metres of walking; nil when it can't be gone.
local function cost(m, from, e, at)
	local w = e.w
	local t = shut[way_key(m.block, w)]
	if t ~= nil and os.clock() - t < Y.SHUT_FOR then
		return nil
	end
	local a, b = m.rooms[from].middle, m.rooms[e.to].middle
	local s = (at and w.at and gap(at, w.at) or 0) + 1
	local down = (a and b and a.z and b.z) and a.z - b.z or 0
	local drop = tonumber(w.drop) or 0
	if drop > 0 then
		if w.one_way and from ~= w.a then
			return nil
		elseif drop > Y.drop_most() then
			return nil
		end
		s = s + 15 + drop * 3
	end
	if w.blocked then
		if down < -1.5 then
			return nil               -- (An opening overhead: no way up.)
		elseif down > 1.5 then
			if down > Y.drop_most() then
				return nil
			end
			s = s + 60 + down * 3    -- (A pit in the floor.)
		else
			s = s + 250              -- (Something stands in it: the last thing tried.)
		end
	end
	if w.door then
		s = s + 10
	end
	return s
end
-- The way from one room to another over the map: { { way, from, to } ... }, or nil.
function Y.route(m, from, to)
	local best, prev, done = { [from] = 0 }, {}, {}
	local at = { [from] = game.player.position }
	local n = 0
	while true do
		local u, du = nil, math.huge
		for id, d in pairs(best) do
			if not done[id] and d < du then
				u, du = id, d
			end
		end
		if u == nil then
			return nil
		elseif u == to then
			break
		end
		done[u] = true
		n = n + 1
		if n % 8 == 0 then
			C.breathe(1)
		end
		for _, e in ipairs(m.ways[u] or {}) do
			if not done[e.to] then
				local c = cost(m, u, e, at[u])
				if c ~= nil and du + c < (best[e.to] or math.huge) then
					best[e.to], prev[e.to], at[e.to] = du + c, { way = e.w, from = u, to = e.to }, e.w.at or m.rooms[e.to].middle
				end
			end
		end
	end
	local out, id = {}, to
	while id ~= from do
		table.insert(out, 1, prev[id])
		id = prev[id].from
	end
	return out, best[to]
end

-- Past what's in the way -------------------------------------------------------------------------------

local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local function face(to)
	local p = game.player.position
	local h = math.deg(atan2(to.x - p.x, to.y - p.y)) % 360
	pcall(function() pawait(nav.face(h)) end)
	return h
end
local function landed()
	local z, since = nil, os.clock()
	C.wait_for(function()
		local p = game.player.position
		if p == nil or z == nil or math.abs((p.z or 0) - z) > 0.3 then
			z, since = p and p.z or nil, os.clock()
		end
		return os.clock() - since >= 0.5
	end, 10)
end
-- Whether a portal stands where a run from here toward `to` would touch it.
local function portal_ahead(to, most)
	local p = game.player.position
	local d = math.max(0.1, flat(p, to))
	local ux, uy = (to.x - p.x) / d, (to.y - p.y) / d
	local ok, list = pcall(function() return game.world:find({ class = "Portal", within = 25 }) end)
	for _, o in ipairs(ok and list or {}) do
		local q = o.position
		if q ~= nil and block(q) == block(p) and math.abs((q.z or 0) - (p.z or 0)) < 4 then
			local along = (q.x - p.x) * ux + (q.y - p.y) * uy
			local off = math.abs((q.x - p.x) * uy - (q.y - p.y) * ux)
			if along > -1 and along < most + 2 and off < 3 then
				return o
			end
		end
	end
	return nil
end
-- (Ended as soon as `there` answers true: there, or something to be fought first.)
-- A shut door it ends at is seen to, and the walk goes on through it.
local function walk(to, there)
	local ok, r = nil, nil
	for _ = 1, 6 do
		ok, r = K().walk_till({ cell = to.cell, x = to.x, y = to.y, z = to.z }, { portals = false, recalls = false }, there)
		if ok == true or string.find(tostring(r), "^door_shut") == nil or C.cancelled or there ~= nil and there() == true then
			break
		end
		local opened, why = Y.at_door(there)
		if not opened then
			r = why or r
			break
		end
	end
	return ok == true, tostring(r)
end
local function reachable(to)
	local s = share()
	local ok, plan = Y.await(nav.plan({ cell = to.cell, x = to.x, y = to.y, z = to.z }, { portals = false, recalls = false,
		max_fall_health_share = s > 0 and s or nil }))
	return ok == true and type(plan) == "table"
end
local function door_near(at)
	local ok, list = pcall(function() return game.world:find({ class = "Door", within = 40, sort = "distance" }) end)
	local best, bd = nil, 5
	for _, o in ipairs(ok and list or {}) do
		if o.position ~= nil and block(o.position) == block(at) and gap(o.position, at) < bd then
			best, bd = o, gap(o.position, at)
		end
	end
	return best
end
-- A door no hand opens, by what works it: its lever gone to (by whatever way leads there: one behind another such door, that
-- door's lever first), the very one that the game's data ties to it, used, and back to the door. The ones beside it are
-- often traps. (2 Jan 02:41, the Empyrean Foundry: "I think it needs to pull a lever to go through a door, but its just stuck
-- at the door running back and forth into it". The lever was two rooms back, in the middle of three.)
-- (Five, one behind the other, in that Foundry; 2 Jan 02:56: given up at the fifth, the only one that stood open. A door
-- already being seen to ends a round of them.)
Y.LEVER_AT, Y.PLATE_AT, Y.LEVERS_DEEP = 1.8, 0.7, 12
local pulling, deep = {}, 0
function Y.pull(d, levers, there)
	local id, name = d.id, string.lower(tostring(d.name or "door"))
	local function open()
		local ok, o = pcall(function() return game.world:get(id) end)
		return not ok or o == nil or o.open == true
	end
	local function stop()
		return C.cancelled or not C.alive() or C.in_portal_space() or there ~= nil and there() == true
	end
	if pulling[id] or deep >= Y.LEVERS_DEEP then
		return false, "a " .. name .. " worked by a lever there's no way to"
	end
	pulling[id], deep = true, deep + 1
	local good, done, why = pcall(function()
		local last = nil
		for _, l in ipairs(levers) do
			-- (A pressure plate works by being stood on.)
			local plate = string.find(string.lower(l.name), "plate", 1, true) ~= nil
			local function near()
				local p = game.player.position
				return p ~= nil and block(p) == block(l.at) and flat(p, l.at) <= (plate and Y.PLATE_AT or Y.LEVER_AT) and math.abs((p.z or 0) - (l.at.z or 0)) < 4
			end
			local function till()
				return near() or stop()
			end
			C.info("The way: %s opens with the %s at %s; going to it.", tostring(d.name or "a door"), string.lower(l.name), spot(l.at))
			Y.note("the door at %s: its %s at %s", spot(d.position), string.lower(l.name), spot(l.at))
			if not near() and not Y.levers_before(l.at) then
				walk(l.at, till)
			end
			if not till() then
				local _, w = Y.through(l.at, till)
				last = w
			end
			if stop() then
				return false, "stopped"
			end
			if plate and not open() then
				C.wait_for(function() return open() or stop() end, 3)
			end
			local best, bd = nil, 2
			local ok, list = pcall(function() return game.world:find({ name = l.name, within = 12 }) end)
			for _, o in ipairs(ok and type(list) == "table" and list or {}) do
				local q = o.position
				if q ~= nil and block(q) == block(l.at) and gap(q, l.at) < bd then
					best, bd = o, gap(q, l.at)
				end
			end
			-- (One on a wall, which no walk ends at: up to it where it can be seen, and the use goes the last step.)
			if best ~= nil and not near() and flat(game.player.position, l.at) > 8 then
				best = nil
			end
			if best ~= nil and not open() then
				for _ = 1, 2 do
					pawait(act.use(best.id))
					if C.wait_for(function() return open() or stop() end, 4) and open() then
						break
					elseif stop() then
						return open(), "stopped"
					end
				end
			end
			if open() then
				C.info("The way: the %s opened it; on.", string.lower(l.name))
				return true
			end
			last = best ~= nil and "its " .. string.lower(l.name) .. " didn't open it" or last or "no way to its " .. string.lower(l.name)
		end
		return false, string.format("a %s worked by a lever (%s)", name, tostring(last))
	end)
	pulling[id], deep = nil, deep - 1
	if not good then
		error(done, 0)
	end
	return done, why
end
-- Opens a door you're by. Answers true once it's open (and true again when it took its lever), or false and why.
function Y.open_door(d, there)
	local id = d.id
	local function open()
		local ok, o = pcall(function() return game.world:get(id) end)
		return not ok or o == nil or o.open == true
	end
	if open() then
		return true
	end
	local _, sure = key_for(d)
	local levers = not sure and require("needs").levers_of(d) or nil
	if levers ~= nil and #levers > 0 then
		local done, why = Y.pull(d, levers, there)
		return done, why, done
	end
	for try = 1, 2 do
		pawait(act.use(id))
		-- (With its own key in hand, a moment is enough to see it's locked. The key isn't used before that: it has only so
		-- many uses.)
		if C.wait_for(function() return open() or C.cancelled end, try == 1 and sure and 1.5 or 3) and open() then
			return true
		end
		if try == 1 then
			local key, sure, takes = key_for(d)
			-- (Not its key, but your lockpicks, when your skill is up to it.)
			if not sure and require("locks").pick(d) then
				return true
			end
			local wants = not sure and require("locks").wants(d) or nil
			if takes ~= nil or wants ~= nil then
				return false, string.format("a locked door (%s, which takes %s)", tostring(d.name or "Door"), wants or "the " .. takes)
			end
			if key ~= nil then
				C.info("The way: %s is locked; trying %s on it.", tostring(d.name or "a door"), tostring(key.name))
				pawait(act.use_on(key.id, id))
				C.wait_for(open, 3)
				if open() then
					return true
				end
			end
			if key == nil then
				break
			end
		end
	end
	return false, string.format("a locked door (%s)", tostring(d.name or "Door"))
end
-- Down a drop, as a player does it: walked to its edge, and a small hop off it at a walk, only as strong as it takes to
-- come down on `land`. (At a run, or with a longer jump, you clear Tusker Abode's 10 m pit altogether, or come down past
-- the bridge in it. 31 Dec 06:39.) Answers true once down.
-- The shut door you stand at, whatever opens it: its key, its lever, your hand. True once it's open; false and why; nil
-- when there's none there.
function Y.at_door(there)
	local d = door_near(game.player.position)
	if d == nil or d.open == true then
		return nil
	end
	K().doors_tried[d.id] = os.clock()
	local ok, why = Y.open_door(d, there)
	Y.note("the door at %s: %s", spot(d.position), ok and "open" or tostring(why))
	if ok then
		K().doors_tried[d.id] = nil
	end
	return ok == true, why
end

Y.WALK, Y.HOPS = 3.12, { 50, 100, 150, 200, 300 } -- (metres a second at a walk; how long the jump is held, ms)
function Y.hop_far(ms, drop)
	local h = math.max(0.35, Y.jump_up() * ms / 1000)
	return Y.WALK * (math.sqrt(2 * h / 9.8) + math.sqrt(2 * (h + drop) / 9.8))
end
function Y.hop(aim, drop, past)
	local last = flat(game.player.position, aim)
	for _ = 1, 6 do
		face(aim)
		pcall(function() pawait(nav.motion("forward", 600, { walk = true })) end)
		landed()
		if past() then
			return true
		end
		local d = flat(game.player.position, aim)
		if last - d < 0.3 then
			break
		end
		last = d
	end
	for try = 1, 2 do
		local d, best, off = flat(game.player.position, aim), 1, math.huge
		for i, ms in ipairs(Y.HOPS) do
			local o = math.abs(Y.hop_far(ms, drop) - d)
			if o < off then
				best, off = i, o
			end
		end
		local ms = Y.HOPS[math.min(#Y.HOPS, best + try - 1)]
		Y.note("hop: %.1f m to where it should land, %d m down, jump held %d ms", d, math.floor(drop + 0.5), ms)
		local h = face(aim)
		pcall(function() pawait(nav.jump({ ms = ms, heading = h, walk = true, direction = "forward" })) end)
		landed()
		if past() then
			return true
		end
		if C.cancelled or not C.alive() then
			return false
		end
	end
	return false
end
-- Through one way, from the near side of it. Answers true once past, or false and what stopped you.
function Y.pass(m, s, there, route)
	local w, next_mid = s.way, m.rooms[s.to].middle
	local at = w.at or next_mid
	if at == nil then
		return false, "a way with no place"
	end
	local z0 = game.player.position.z or 0
	local function past()
		local p = game.player.position
		-- (Come down at all, wherever it landed: the way on is worked out from there. 31 Dec 06:08, Tusker Abode's pit: a jump
		-- falls past the level right below, onto the bridge; taken for one that hadn't worked, it jumped again, off the bridge.)
		return p ~= nil and (Y.room_of(m, p) == s.to or (p.z or 0) < z0 - 2)
	end
	if w.door ~= nil or door_near(at) ~= nil then
		local d = type(w.door) == "number" and select(2, pcall(function() return game.world:get(w.door) end)) or door_near(at)
		if type(d) == "table" or type(d) == "userdata" then
			if (d:distance() or 99) > 3 then
				require("step").go(d.id, { portals = false, recalls = false, early = function() return (d:distance() or 99) <= 2.5 end })
			end
			local ok, why, pulled = Y.open_door(d, there)
			if not ok then
				return false, why
			end
			if next_mid ~= nil and walk(next_mid, there) then
				return true
			elseif pulled then
				-- (At the lever, not the door: the way on worked out from here.)
				return true
			end
		end
	end
	local aim = next_mid or at
	if flat(game.player.position, aim) < 1 then
		aim = at
	end
	if portal_ahead(aim, math.max(4, flat(game.player.position, aim))) ~= nil then
		return false, "a portal stands in the way"
	end
	local down = next_mid ~= nil and (game.player.position.z or 0) - (next_mid.z or 0) or 0
	if (tonumber(w.drop) or 0) > 1.5 or down > 1.5 then
		if health() < 0.5 then
			return false, "a drop, and you're under half health"
		end
		C.info("The way: down a drop of about %d m toward where it goes.", math.floor(math.max(tonumber(w.drop) or 0, down)))
	end
	-- A drop, or an opening nobody can stand past (a pit's): off its edge at a walk, to land where the way goes on.
	if (tonumber(w.drop) or 0) > 1.5 or w.blocked and (down > 1.5 or next_mid == nil and (at.z or 0) - z0 < 1) then
		local land, on = nil, false
		for _, x in ipairs(route or {}) do
			on = on or x == s
			local q = on and m.rooms[x.to].middle or nil
			if q ~= nil then
				land = land or (z0 - (q.z or 0) > 1.5 and flat(q, at) <= 9) and q or nil
				break
			end
		end
		if land ~= nil or next_mid == nil or down > 1.5 then
			local to_z = land or next_mid
			if Y.hop(land or at, math.max(1.5, tonumber(w.drop) or 0, to_z ~= nil and z0 - (to_z.z or 0) or 6), past) then
				return true
			end
		end
		if C.cancelled or not C.alive() or (there ~= nil and there()) then
			return false, "stopped"
		end
	end
	for try = 1, 3 do
		local p0 = game.player.position
		face(try == 1 and flat(p0, at) > 1.5 and at or aim)
		pcall(function() pawait(nav.motion("forward", try == 1 and 1500 or 1200)) end)
		landed()
		if past() then
			return true
		end
		if gap(p0, game.player.position) < 1.5 then
			local h = face(aim)
			pcall(function() pawait(nav.jump({ ms = 400, heading = h, direction = "forward" })) end)
			landed()
			if past() then
				return true
			end
		end
		if C.cancelled or not C.alive() or (there ~= nil and there()) then
			return false, "stopped"
		end
	end
	return past(), w.blocked and "something standing in a doorway" or "a ledge that couldn't be stepped off"
end

-- Up out of a pit, as a player does it: a jump at full power onto a ledge or bridge above that the way on leads from.
-- (Pyreal's rooms tell of no jumps up; from the bottom of Tusker Abode's pit every doorway was pushed at instead.)
Y.JUMPS = 5                        -- tries at one ledge; two ledges at most
-- How high your jump goes, in metres (the game's own reckoning, unburdened), less a little.
function Y.jump_up()
	local skill = 0
	for _, sk in ipairs(game.player.skills or {}) do
		if sk.name == "Jump" then
			skill = tonumber(sk.current) or 0
		end
	end
	return math.min(12, (skill / (skill + 1300) * 22.2) * 0.9)
end
function Y.climb(m, to, tried, there)
	local p, high = game.player.position, Y.jump_up()
	local list = {}
	-- (Only what opens onto where you are, a few rooms off: not a floor above, with solid rock between.)
	local by, edge = { [Y.room_of(m, p) or 0] = true }, { Y.room_of(m, p) }
	for _ = 1, 4 do
		local nxt = {}
		for _, id in ipairs(edge) do
			for _, k in ipairs(m.near[id] or {}) do
				if not by[k] then
					by[k] = true
					nxt[#nxt + 1] = k
				end
			end
		end
		edge = nxt
	end
	for id in pairs(by) do
		local q = m.rooms[id] ~= nil and m.rooms[id].middle or nil
		if q ~= nil and not tried[id] and (q.z or 0) - (p.z or 0) > 1 and (q.z or 0) - (p.z or 0) <= high and flat(p, q) <= 18 then
			C.breathe(3)
			local way = id == to and {} or Y.route(m, id, to)
			local good = way ~= nil
			for _, s in ipairs(way or {}) do
				good = good and not s.way.blocked
			end
			if good then
				list[#list + 1] = { id = id, at = q, d = flat(p, q) }
			end
		end
	end
	table.sort(list, function(a, b) return a.d < b.d or a.d == b.d and a.id < b.id end)
	if #list == 0 then
		local up = {}
		for id in pairs(by) do
			local q = m.rooms[id] ~= nil and m.rooms[id].middle or nil
			if q ~= nil and (q.z or 0) - (p.z or 0) > 1 and #up < 5 then
				up[#up + 1] = spot(q)
			end
		end
		Y.note("nowhere to jump up to (your jump: %.1f m); above here: %s", high, #up > 0 and table.concat(up, " | ") or "nothing")
	end
	for i = 1, math.min(2, #list) do
		local up = list[i]
		tried[up.id] = true
		C.info("The way: down in a pit; jumping up to where the way goes on (%d m up).", math.floor((up.at.z or 0) - (p.z or 0) + 0.5))
		for try = 1, Y.JUMPS do
			local a = game.player.position
			if C.cancelled or not C.alive() or (there ~= nil and there() == true) then
				return false
			end
			local h = face(up.at)
			-- (Right under it, or a jump that hit it from below: some way back first, a little further each time.)
			if flat(a, up.at) < 3 or try > 1 then
				pcall(function() pawait(nav.motion("backward", 250 + 200 * try)) end)
				h = face(up.at)
			end
			if portal_ahead(up.at, math.max(6, flat(game.player.position, up.at))) ~= nil then
				break
			end
			pcall(function() pawait(nav.jump({ ms = 1000, heading = h, direction = "forward" })) end)
			landed()
			local b = game.player.position
			if b ~= nil and (b.z or 0) > (a.z or 0) + 1 then
				return true
			end
		end
	end
	return false
end

-- The first shut door on a route that no hand opens, one a lever works or one that takes a key: nil when there's none, or
-- it's been seen to (`but`: by id). Also: the way it's in, and "lever" or "key".
function Y.lever_ahead(m, route, but)
	local ok, list = pcall(function() return game.world:find({ class = "Door", within = 80 }) end)
	local shut_ones = {}
	for _, d in ipairs(ok and type(list) == "table" and list or {}) do
		if d.open ~= true and d.position ~= nil and block(d.position) == m.block and not (but ~= nil and but[d.id]) and not pulling[d.id] then
			shut_ones[#shut_ones + 1] = d
		end
	end
	if #shut_ones == 0 then
		return nil
	end
	for _, s in ipairs(route) do
		C.breathe(1)
		for _, d in ipairs(shut_ones) do
			local at = s.way.at
			if s.way.door == d.id or at ~= nil and gap(at, d.position) < 3 then
				local _, sure, takes = key_for(d)
				if sure then
					return d, s.way, "key"
				elseif require("needs").levers_of(d) ~= nil then
					return d, s.way, "lever"
				elseif takes ~= nil or require("locks").of(d) ~= nil then
					return d, s.way, "key"
				end
			end
		end
	end
	return nil
end

-- Whether such a door is in the way to a place: no use asking Pyreal for a walk there.
function Y.levers_before(at)
	local m = Y.map(nil)
	if m == nil or not indoors(at) then
		return false
	end
	local from, to = Y.room_of(m, game.player.position), Y.room_of(m, at)
	local route = from ~= nil and to ~= nil and from ~= to and Y.route(m, from, to) or nil
	return route ~= nil and Y.lever_ahead(m, route, {}) ~= nil
end

-- To `goal` (a place inside the dungeon you're in), whatever it takes of the above. Inside a job (C.run). `there` ends it
-- as soon as it answers true. Answers true, or false and what stopped it, in words.
function Y.through(goal, there)
	local began, last = os.clock(), "no way there"
	if goal == nil or not indoors(goal) or block(goal) ~= block(game.player.position) then
		return false, "not in the same dungeon"
	end
	local function done()
		return there ~= nil and there() == true
	end
	local function over()
		return C.cancelled or not C.alive() or block(game.player.position) ~= block(goal) or C.in_portal_space()
	end
	-- (Come in anew: what couldn't be passed last time is tried again. 31 Dec 06:45: back in a minute later, with the pit
	-- still left out, it stood at the entrance: "no room of this dungeon leads there from here".)
	if Y.arrived ~= C.arrivals() then
		Y.arrived = C.arrivals()
		shut = {}
	end
	local m, why = Y.map(done)
	if done() then
		return true
	end
	if m == nil then
		return false, "the dungeon's rooms aren't known (" .. tostring(why) .. ")"
	end
	local to = Y.room_of(m, goal)
	if to == nil then
		return false, "that spot isn't in any room of this dungeon"
	end
	local said, tried_door, climbed, reopened = false, nil, {}, false
	local pulled = {}
	for _ = 1, Y.STEPS do
		if done() then
			return true
		elseif over() then
			return false, C.cancelled and "cancelled" or "stopped on the way"
		elseif os.clock() - began > Y.MOST then
			return false, last
		end
		local here = Y.room_of(m, game.player.position)
		if here == nil then
			return false, "which room you're in can't be told"
		end
		if here == to then
			local ok, r = walk(goal, there)
			if ok or done() then
				return true
			end
			-- (In a doorway the game has you in the next room already: the door shut in front of you is still to be opened.)
			local d = door_near(game.player.position)
			if d == nil or d.open == true or tried_door == d.id then
				return false, last ~= "no way there" and last or r
			end
			tried_door = d.id
			local opened, w = Y.open_door(d, there)
			if not opened then
				return false, w
			end
			last = r
			ok, r = walk(goal, there)
			if ok or done() then
				return true
			end
		end
		local route = Y.route(m, here, to)
		if route == nil and not reopened then
			-- (Nothing left but what was shut out before: that, once more.)
			reopened, shut = true, {}
			route = Y.route(m, here, to)
		end
		reopened = true
		Y.note_route(m, here, to, route)
		-- (No way on but past something standing in a doorway: up out of here first, where a jump reaches.)
		local pushed = route == nil
		for _, x in ipairs(route or {}) do
			local a, b = m.rooms[x.from].middle, m.rooms[x.to].middle
			pushed = pushed or x.way.blocked == true and not (a ~= nil and b ~= nil and (a.z or 0) - (b.z or 0) > 1.5)
		end
		if here ~= to and pushed and Y.climb(m, to, climbed, there) then
			here = Y.room_of(m, game.player.position)
			route = here ~= nil and Y.route(m, here, to) or nil
		end
		if done() then
			return true
		elseif over() then
			return false, C.cancelled and "cancelled" or "stopped on the way"
		end
		if route ~= nil and #route == 0 then
			return false, last
		elseif route == nil then
			return false, last == "no way there" and Y.why_none(m, here, to) or last
		end
		if not said then
			said = true
			C.info("The way: Pyreal has none planned; finding one through the dungeon's rooms (%d).", #route)
		end
		-- The first door on it that only a lever opens: its lever first, from here. (Each door was run to before its lever was
		-- looked for, and Pyreal asked for a way through it, which took 10 seconds to say there's none.)
		for _ = 1, 8 do
			local ahead, by, how = Y.lever_ahead(m, route, pulled)
			if ahead == nil then
				break
			end
			pulled[ahead.id] = true
			local ok, w = nil, nil
			if how == "lever" then
				ok, w = Y.pull(ahead, require("needs").levers_of(ahead), there)
			else
				-- (Up to it, and its key used. 2 Jan 04:00: the lever doors past a locked one were looked at first.)
				if gap(game.player.position, ahead.position) > 3 then
					K().doors_tried[ahead.id] = os.clock()
					walk(by.at or ahead.position, function()
						return gap(game.player.position, ahead.position) <= 2.5 and math.abs((game.player.position.z or 0) - (ahead.position.z or 0)) < 3
							or there ~= nil and there() == true
					end)
				end
				if done() then
					return true
				elseif over() then
					return false, C.cancelled and "cancelled" or "stopped on the way"
				end
				ok, w = Y.open_door(ahead, there)
				Y.note("the door at %s: %s", spot(ahead.position), ok and "open" or tostring(w))
			end
			if done() then
				return true
			elseif over() then
				return false, C.cancelled and "cancelled" or "stopped on the way"
			end
			if not ok then
				last = w or last
				shut[way_key(m.block, by)] = os.clock()
			end
			-- (Somewhere else by now: the way from here.)
			here = Y.room_of(m, game.player.position)
			route = here ~= nil and Y.route(m, here, to) or nil
			if route == nil or #route == 0 then
				break
			end
		end
		if route == nil then
			return false, last
		elseif #route == 0 then
			-- (In the goal's own room.)
			local ok, r = walk(goal, there)
			return ok or done(), r
		end
		-- As far along it as Pyreal's planner goes: the furthest room first, halving.
		local lo, hi = 0, #route
		local mid = m.rooms[route[hi].to].middle
		if mid ~= nil and reachable(mid) then
			lo = hi
		else
			while hi - lo > 1 do
				local k = math.floor((lo + hi) / 2)
				local q = m.rooms[route[k].to].middle
				if q ~= nil and reachable(q) then
					lo = k
				else
					hi = k
				end
			end
		end
		if done() then
			return true
		elseif over() then
			return false, "stopped on the way"
		end
		local moved = true
		if lo > 0 then
			local ok, r = walk(m.rooms[route[lo].to].middle, there)
			if done() then
				return true
			end
			-- (A walk that stuck: what it stuck at is the way after the room it's in now.)
			if not ok and Y.room_of(m, game.player.position) == here then
				moved, last = false, "the walk stopped (" .. r .. ")"
			end
		end
		here = Y.room_of(m, game.player.position)
		if here ~= to then
			-- The way on from the room you're in.
			local s = nil
			for _, x in ipairs(route) do
				if x.from == here then
					s = x
				end
			end
			if s == nil and moved then
				-- (Off the route: worked out anew from here.)
				last = "off the way"
			else
				s = s or route[1]
				-- Up to its edge first, by Pyreal's walk when it goes there.
				if s.way.at ~= nil and gap(game.player.position, s.way.at) > 3 and reachable(s.way.at) then
					walk(s.way.at, there)
				end
				if done() then
					return true
				elseif over() then
					return false, "stopped on the way"
				end
				if Y.room_of(m, game.player.position) ~= s.to then
					local ok, w = Y.pass(m, s, there, route)
					Y.note("%s %s to %s", ok and "past" or "not past", tostring(s.from), tostring(s.to))
					if not ok and not done() then
						if w == "stopped" then
							return false, w
						end
						last = w or last
						shut[way_key(m.block, s.way)] = os.clock()
						pcall(function()
							require("telemetry").event("way_shut", { block = string.format("%04X", m.block or 0), why = last,
								drop = s.way.drop, blocked = s.way.blocked, door = s.way.door ~= nil })
						end)
						C.info("The way: couldn't get past %s; trying another.", last)
					end
				end
			end
		end
	end
	return done(), last
end
-- Through the dungeon you're in, room by room, the nearest not looked in first, till `there` answers true: for a body that
-- lies somewhere in it, nobody knows where. `stop`: ends it. `most`: seconds. Inside a job (C.run). Answers true once
-- there, or false and why.
-- (28 Dec 13:16, FO down: nothing said where the Forgotten One dies, so the callout only went to the one who gives it.)
Y.LOOK_MOST = 240
function Y.search(there, stop, most)
	local began = os.clock()
	local home = block(game.player.position)
	if not indoors(game.player.position) then
		return false, "not in a dungeon"
	end
	local m, why = Y.map()
	if m == nil then
		return false, "the dungeon's rooms aren't known (" .. tostring(why) .. ")"
	end
	local looked, rooms = {}, 0
	local function over()
		return C.cancelled or not C.alive() or C.in_portal_space() or block(game.player.position) ~= home
			or os.clock() - began > (most or Y.LOOK_MOST) or (stop ~= nil and stop() == true)
	end
	local function done()
		-- (A room gone through on the way to another has been looked in too.)
		local id = m.of[(game.player.position or {}).cell or 0]
		if id ~= nil then
			looked[id] = true
		end
		return there() == true
	end
	while not done() do
		if over() then
			return false, "looked through " .. rooms .. " rooms of it"
		end
		local here = Y.room_of(m, game.player.position)
		if here == nil then
			return false, "which room you're in can't be told"
		end
		looked[here] = true
		-- The nearest room not looked in, by the ways between them.
		local best, closed, at, goal, n = { [here] = 0 }, {}, { [here] = game.player.position }, nil, 0
		while goal == nil do
			local u, du = nil, math.huge
			for id, d in pairs(best) do
				if not closed[id] and (d < du or d == du and u ~= nil and id < u) then
					u, du = id, d
				end
			end
			if u == nil then
				break
			end
			closed[u] = true
			n = n + 1
			if n % 8 == 0 then
				C.breathe(1)
			end
			if not looked[u] and m.rooms[u].middle ~= nil then
				goal = u
			end
			for _, e in ipairs(m.ways[u] or {}) do
				local c = not closed[e.to] and cost(m, u, e, at[u]) or nil
				if c ~= nil and du + c < (best[e.to] or math.huge) then
					best[e.to], at[e.to] = du + c, e.w.at or m.rooms[e.to].middle
				end
			end
		end
		if goal == nil then
			return false, "looked through all " .. rooms .. " rooms of it that can be reached"
		end
		looked[goal], rooms = true, rooms + 1
		local mid = m.rooms[goal].middle
		local function enough()
			return done() or over()
		end
		if not walk(mid, enough) and not enough() then
			Y.through(mid, enough)
		end
		C.breathe(1)
	end
	return true
end
-- Whether a place, or an object by its id, is in the dungeon you're in.
function Y.same_dungeon(to)
	local p = to
	if type(to) == "number" then
		local ok, o = pcall(function() return game.world:get(to) end)
		p = ok and o and o.position or nil
	end
	local here = game.player.position
	return type(p) == "table" and here ~= nil and indoors(p) and indoors(here) and block(p) == block(here)
end
-- After a walk to `to` (a place, or an object's id) that Pyreal had no way for: through the dungeon as above, or, on the
-- land with the place well below you, off the cliff toward it (when your setting allows falls). Answers true once there.
function Y.past(to, there)
	local p = to
	if type(to) == "number" then
		local ok, o = pcall(function() return game.world:get(to) end)
		p = ok and o and o.position or nil
	end
	local here = game.player.position
	if type(p) ~= "table" or here == nil then
		return false, nil
	end
	if indoors(p) and indoors(here) and block(p) == block(here) then
		return Y.through(p, there)
	end
	local a, b = K().meters(here), K().meters(p)
	if not indoors(here) and not indoors(p) and share() > 0 and a ~= nil and b ~= nil and a.z ~= nil and b.z ~= nil
		and b.z < a.z - 8 and flat(a, b) <= 600 then
		-- (Down, and not there yet: the third answer. The walk goes on from below. 2 Jan 00:45, Eastwatch: "down (170 m); on
		-- from here", and the trip took it for no way at all: back to the Marketplace, the same portal, the same cliff.)
		local down = K().leap_toward(p, there) == true
		return down and there ~= nil and there() == true, "a cliff with no way down it", down
	end
	return false, nil
end
-- Why the map has no way: with a longer drop allowed, or what was shut out.
function Y.why_none(m, from, to)
	local most, saved = Y.drop_most, share()
	Y.drop_most = function() return 1000 end
	local r = Y.route(m, from, to)
	Y.drop_most = most
	if r ~= nil then
		local d = 0
		for _, s in ipairs(r) do
			local a, b = m.rooms[s.from].middle, m.rooms[s.to].middle
			d = math.max(d, tonumber(s.way.drop) or 0, s.way.blocked and a and b and (a.z or 0) - (b.z or 0) or 0)
		end
		return string.format("the way there is down a %d m drop, more than your setting allows (Settings, \"Trips may jump down ledges that cost up to this much health\": %d%%)",
			math.floor(d + 0.5), math.floor(saved * 100 + 0.5))
	end
	return "no room of this dungeon leads there from here"
end
function Y.forget()
	shut = {}
end
C.on("session.login", Y.forget)

return Y
