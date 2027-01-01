-- follow <route>: a recorded run played back, the way it was recorded: its points run through in order (Pyreal's move
-- along), its jumps with the heading and the charge they were made with, its doors, levers and portals used where they
-- were used. For what no planner finds a way through: jump puzzles, platforms, mazes. The routes are a pack's
-- (pack.lua); Big Brother comes with none.
--
-- A route is a text file, a thing a line:
--   p <ns> <ew> <z>            a point, in map coordinates (inside a dungeon, those of the dungeon you're in), z in metres
--   j <heading> <ms> <run or walk> <forward, backward, strafe_left or strafe_right>
--   u <what to use>            the nearest thing of that name: a portal, a lever, a door, an item lying there
--   i <item> > <what>          an item of yours used on something
--   g <item> > <who>           one of an item given to someone or something
--   h <heading>                a turn
--   m <ms>                     straight ahead for so long, walls or not (into an opening, off an edge)
--   w <ms>                     a wait
--   d                          a dungeon's route: you have to be in it
local C = require("core")
local QS = require("qscript")
local F = { at = nil }

F.RANGE, F.TRIES, F.FALLS = 1.2, 3, 3
local NEAR = 25 -- metres from a route's nearest point that still count as on it

function F.parse(text)
	local out = {}
	for line in string.gmatch(text or "", "[^\r\n]+") do
		C.breathe(1)
		local k, rest = string.match(line, "^(%a)%s+(.+)$")
		if line == "d" then
			out.inside = true -- (A dungeon's: you have to be in it.)
		end
		if k == "p" then
			local a, b, z = string.match(rest, "^(%S+)%s+(%S+)%s+(%S+)")
			a, b, z = tonumber(a), tonumber(b), tonumber(z)
			if a ~= nil and b ~= nil and z ~= nil then
				out[#out + 1] = { k = "p", ns = a, ew = b, z = z }
			end
		elseif k == "j" then
			local h, ms, how, dir = string.match(rest, "^(%S+)%s+(%S+)%s+(%S+)%s*(%S*)")
			if tonumber(h) ~= nil and tonumber(ms) ~= nil then
				out[#out + 1] = { k = "j", heading = tonumber(h) % 360, ms = math.max(1, math.min(1000, tonumber(ms))), walk = how == "walk",
					direction = dir ~= "" and dir or "forward" }
			end
		elseif k == "u" then
			out[#out + 1] = { k = "u", name = rest }
		elseif k == "i" or k == "g" then
			local a, b = string.match(rest, "^(.-)%s*>%s*(.+)$")
			if a ~= nil then
				out[#out + 1] = { k = k, a = a, b = b }
			end
		elseif (k == "h" or k == "m") and tonumber(rest) ~= nil then
			out[#out + 1] = { k = k, n = tonumber(rest) }
		elseif k == "w" and tonumber(rest) ~= nil then
			out[#out + 1] = { k = "w", ms = math.min(10000, tonumber(rest)) }
		end
	end
	return out
end
local function block(p)
	return p ~= nil and p.cell ~= nil and math.floor(p.cell / 0x10000) or nil
end
local function indoors(p)
	return p ~= nil and p.cell ~= nil and p.cell % 0x10000 >= 0x100
end
-- A point as a place Pyreal takes. In a dungeon by its offset in the dungeon you're in (as a spot hunt's), outside by
-- the land's own cell.
function F.place(pt)
	local me = game.player.position
	local gx, gy = (pt.ew + 101.95) * 240, (pt.ns + 101.95) * 240
	if me ~= nil and me.cell ~= nil then
		local b = block(me)
		local x, y = gx - math.floor(b / 0x100) * 192, gy - b % 0x100 * 192
		if indoors(me) and math.abs(x) <= 1000 and math.abs(y) <= 1000 then
			return { cell = me.cell, x = x, y = y, z = pt.z, loose = true }
		end
	end
	local bx, by = math.floor(gx / 192), math.floor(gy / 192)
	local x, y = gx - bx * 192, gy - by * 192
	return { cell = (bx * 256 + by) * 0x10000 + math.floor(x / 24) * 8 + math.floor(y / 24) + 1, x = x, y = y, z = pt.z }
end
-- How far you are from a point; huge when it isn't where you are (another dungeon, or outside).
function F.off(pt)
	local me = game.player.position
	if me == nil or me.cell == nil then
		return math.huge
	end
	local b = block(me)
	local x = (pt.ew + 101.95) * 240 - math.floor(b / 0x100) * 192
	local y = (pt.ns + 101.95) * 240 - b % 0x100 * 192
	return math.sqrt((x - me.x) ^ 2 + (y - me.y) ^ 2 + ((pt.z or 0) - (me.z or 0)) ^ 2)
end
-- The point to go on from: the first, when you're by it; else the nearest (a run broken off, or started partway).
function F.start(r)
	local first, best, bd = nil, nil, math.huge
	for i, s in ipairs(r) do
		if s.k == "p" then
			local d = F.off(s)
			if first == nil then
				first = i
				if d <= 6 then
					return i, d
				end
			end
			if d < bd then
				best, bd = i, d
			end
		end
	end
	if best == nil or bd > NEAR then
		return first, bd
	end
	return best, bd
end
local function landed()
	local z, since = nil, os.clock()
	C.wait_for(function()
		local p = game.player.position
		if p == nil or z == nil or math.abs((p.z or 0) - z) > 0.3 then
			z, since = p and p.z or nil, os.clock()
		end
		return os.clock() - since >= 0.4
	end, 12)
end
local function over()
	return QS.stopping or C.cancelled or not C.alive()
end
-- Runs through the points i..j. Answers the last one reached (i - 1 for none), and what ended it.
local function run_points(name, r, i, j)
	local at, met, ended = i - 1, nil, nil
	local ran, busy = C.run("quest script: route " .. name, function()
		local list = {}
		for k = i, j do
			if (k - i) % 40 == 39 then
				C.breathe(1)
			end
			list[#list + 1] = F.place(r[k])
		end
		local p = nav.move_along(list, { range = F.RANGE, on_point = function(n) at = i + n - 1 end })
		local going = true
		C.spawn("quest script route", function()
			while going do
				task.sleep(400)
				local corpse = going and not over() and require("needs").due()
				if going and (over() or corpse or QS.attacked()) then
					met = not over() and (corpse and "corpse" or QS.why_attacked or true) or nil
					pcall(nav.stop, p)
					return
				end
			end
		end)
		local ok, why = pawait(p)
		going = false
		if ok then
			at = j
		else
			ended = tostring(why)
		end
		return "hold"
	end)
	if not ran then
		return at, tostring(busy), nil
	end
	return at, ended, met
end
-- By Pyreal's own planner to one point, where the straight run stuck. Broken off when you're set upon: then what met you, too.
local function plan_to(name, pt)
	local ok, why, met = false, nil, nil
	local function set_upon()
		if met == nil and QS.attacked() then
			met = QS.why_attacked or true
		end
		return met ~= nil
	end
	C.run("quest script: route " .. name, function()
		local to = F.place(pt)
		ok, why = require("step").walk({ cell = to.cell, x = to.x, y = to.y, z = to.z }, { portals = false, recalls = false, early = set_upon })
		if met == nil and not ok and F.off(pt) > 3 then
			local no
			ok, no = require("way").past(to, function() return F.off(pt) <= 3 or set_upon() end)
			why = no or why
		end
		return "hold"
	end)
	return F.off(pt) <= 3 or ok and met == nil, why, met
end
local function use(name)
	local ok, list = pcall(function() return game.world:find({ name_contains = name, sort = "distance", within = 30, limit = 5 }) end)
	local o = ok and list and list[1] or nil
	if o == nil then
		return false, "no " .. name .. " here"
	end
	local portal = o.class == "Portal"
	local before = C.arrivals()
	if (o:distance() or 99) > 3 then
		o = QS.to_object(o, 3) or o
	end
	if portal and C.teleporting(before) then
		C.landing(before, 5)
		return true
	end
	pawait(act.use(o.id))
	if portal then
		if not C.landing(before, 12) then
			return false, name .. " didn't take you"
		end
	else
		task.sleep(1500)
	end
	return true
end
-- The whole route, in a task. Answers true, or false and why.
function F.run(name, r)
	if #r == 0 then
		return false, "the route " .. name .. " is empty or isn't there"
	end
	local i, d = F.start(r)
	if i == nil then
		i = 1
	elseif d > NEAR then
		-- Not on it: to where it starts, when that's outside.
		if indoors(game.player.position) then
			return false, string.format("you're nowhere on the route %s", name)
		end
		local pt = r[i]
		local ok, why = QS.walk({ ns = pt.ns, ew = pt.ew }, function() return F.off(pt) <= 4 end, "the start of " .. name)
		if not ok and F.off(pt) > 10 then
			return false, why
		end
	elseif d > 3 then
		plan_to(name, r[i])
	end
	local tries, falls, doors = 0, 0, 0
	while i <= #r do
		F.at = { name = name, i = i, n = #r }
		if over() then
			return false, "stopped"
		end
		local s = r[i]
		if s.k == "p" then
			local j = i
			while j < #r and r[j + 1].k == "p" and j - i < 400 do
				j = j + 1
			end
			local at, ended, met = run_points(name, r, i, j)
			if at >= i then
				tries = 0
			end
			i = math.max(i, at + 1)
			if met ~= nil and not over() then
				if met == "corpse" then
					pcall(require("needs").glean)
				else
					QS.fight(met == "blocked" and "clearing the way" or "on the route " .. name, met == "blocked")
				end
				-- (A fight moves you: on from the nearest point, never one further on than was next.)
				local k, kd = F.start(r)
				if k ~= nil and kd <= NEAR and k < i then
					i = k
				end
				if r[i] ~= nil and r[i].k == "p" and F.off(r[i]) > 3 then
					plan_to(name, r[i])
				end
			elseif at < j and not over() then
				-- (A locked door the game's data has the key for: got, if you haven't it, and the door opened.)
				if doors < 4 then
					local open, no = require("needs").unlock(string.find(tostring(ended), "door", 1, true) and 12 or 5)
					if open ~= nil then
						doors = doors + 1
						if over() then
							return false, "stopped"
						elseif not open then
							return false, string.format("the route %s, at point %d of %d: %s", name, i, #r, tostring(no))
						end
						local k, kd = F.start(r)
						if k ~= nil and kd <= NEAR and k < i then
							i = k
						end
						ended = "door"
					end
				end
				tries = ended == "door" and 0 or tries + 1
				if tries > F.TRIES then
					return false, string.format("stuck on the route %s, at point %d of %d (%s)", name, i, #r, tostring(ended))
				end
				local there, no, set = plan_to(name, r[i])
				if there then
					i = i + 1
				elseif set ~= nil and not over() then
					-- (Fought where you stand, not stood there under: 1 Jan 08:00.)
					QS.fight("on the route " .. name, set == "blocked")
					tries = math.max(0, tries - 1)
				elseif no ~= nil then
					ended = no
				end
			end
		elseif s.k == "j" then
			C.run("quest script: route " .. name, function()
				pawait(nav.jump({ heading = s.heading, ms = s.ms, walk = s.walk, direction = s.direction }))
				landed()
				return "hold"
			end)
			local nx = r[i + 1]
			i = i + 1
			if nx ~= nil and nx.k == "p" and F.off(nx) < 1000 and (game.player.position.z or 0) < nx.z - 4 then
				-- Fallen short: back to the nearest point before it, and again.
				falls = falls + 1
				local k, kd = F.start(r)
				if falls > F.FALLS or k == nil or k >= i or kd > NEAR then
					return false, string.format("missed a jump on the route %s, at point %d of %d", name, i - 1, #r)
				end
				C.info("Route %s: missed a jump; back to try it again (%d of %d).", name, falls, F.FALLS)
				i = k
				plan_to(name, r[i])
			end
		elseif s.k == "u" then
			local ok, why = use(s.name)
			if not ok then
				tries = tries + 1
				if tries > F.TRIES then
					return false, why
				end
				task.sleep(2000)
			else
				tries, i = 0, i + 1
			end
		elseif s.k == "i" then
			local ok, why = QS.DO.useon({ a = s.a, b = s.b, line = "useon" })
			if not ok and QS.in_pack(s.a) ~= nil then
				return false, why
			end
			i = i + 1
		elseif s.k == "h" or s.k == "m" then
			C.run("quest script: route " .. name, function()
				if s.k == "h" then
					pawait(nav.face(s.n % 360))
				else
					pawait(nav.motion("forward", math.min(8000, s.n)))
					landed()
				end
				return "hold"
			end)
			i = i + 1
		elseif s.k == "g" then
			local before = C.arrivals()
			local ok, why = QS.DO.give({ a = s.a, b = s.b, n = 1, line = "give" })
			if not ok and QS.in_pack(s.a) ~= nil then
				return false, why
			end
			-- (Some take you somewhere for it.)
			if C.arrivals() <= before then
				C.landing(before, 3)
			end
			i = i + 1
		else
			task.sleep(s.ms)
			i = i + 1
		end
	end
	F.at = nil
	return true
end
function QS.DO.follow(s)
	local r = require("pack").route(s.a)
	if r == nil then
		return false, "there's no route called " .. tostring(s.a) .. " in your pack"
	end
	local ok, why = F.run(s.a, r)
	F.at = nil
	return ok, why
end

return F
