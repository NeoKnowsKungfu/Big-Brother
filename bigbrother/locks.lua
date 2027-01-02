-- Every locked door of the dungeons, from the game's own data (questdata/locks.txt, tools/doors.py): what Lockpick it takes,
-- its keys, and where each key is: lying there, in a chest there, carried by a monster there, or from someone elsewhere.
-- (2 Jan 04:19: "These are the kind of common sense issues we need to eliminate. Why was it trying to work out levers BEHIND
-- the door that is LOCKED without unlocking the door first?" The first thing in your way is dealt with first, in every
-- dungeon: its key if you hold it; else your lockpicks, when your skill is up to it; else its key got, when it's to be had in
-- that dungeon; else said whose it is.)
--   L.of(door)      { pick = resistance, keys = { { name, here = { { how, who, at } }, from = "who has it elsewhere" } } }, or nil
--   L.pick(door)    your lockpicks tried on it: true once it's open
--   L.fetch(door)   a key of its got in this dungeon: the key, or nil and why
local C = require("core")
local L = { PICKS = 12, LEAST = 0.05, getting = {} }

local function low(s)
	return string.lower(tostring(s or ""))
end
local function block(p)
	return p ~= nil and p.cell ~= nil and math.floor(p.cell / 0x10000) or nil
end
local function spot(s)
	return require("world").spot(s)
end
local kept_b, kept = nil, {}
-- The locked doors of a landblock.
function L.doors(b)
	if b == nil then
		return {}
	elseif kept_b == b then
		return kept
	end
	local out = {}
	for at, r, keys in string.gmatch(files.package("questdata/locks.txt") or "", string.format("\n(%04X%%x%%x%%x%%x [^|\n]+)|(%%d+)|([^\n]*)", b)) do
		C.breathe(1)
		local d = { at = spot(at), pick = tonumber(r) or 0, keys = {} }
		for name, from in string.gmatch(keys, "([^=;]+)=([^;]*)") do
			local k = { name = name, here = {} }
			for x in string.gmatch(from, "[^,]+") do
				local how, who, place = string.match(x, "^(%u):?([^@]*)@?(.*)$")
				if how == "L" or how == "C" or how == "M" then
					k.here[#k.here + 1] = { how = how, who = who, at = spot(place) }
				elseif how ~= nil and k.from == nil then
					k.from = who
				end
			end
			d.keys[#d.keys + 1] = k
		end
		out[#out + 1] = d
	end
	kept_b, kept = b, out
	return out
end
function L.of_place(p)
	local best, bd = nil, 3
	for _, d in ipairs(L.doors(block(p))) do
		local a = d.at
		if a ~= nil and math.abs((a.z or 0) - (p.z or 0)) < 4 then
			local g = math.sqrt((a.x - p.x) ^ 2 + (a.y - p.y) ^ 2)
			if g < bd then
				best, bd = d, g
			end
		end
	end
	return best
end
function L.of(door)
	return door ~= nil and door.position ~= nil and L.of_place(door.position) or nil
end
local function held(name)
	for _, it in ipairs(game.inventory.items()) do
		if low(it.name) == low(name) then
			return it
		end
	end
	return nil
end
function L.held(d)
	for _, k in ipairs(d ~= nil and d.keys or {}) do
		local it = held(k.name)
		if it ~= nil then
			return it
		end
	end
	return nil
end
function L.skill()
	for _, sk in ipairs(game.player.skills or {}) do
		if sk.name == "Lockpick" and (sk.training == nil or low(sk.training) == "trained" or low(sk.training) == "specialized") then
			return tonumber(sk.current) or 0
		end
	end
	return 0
end
local function picks()
	for _, it in ipairs(game.inventory.items()) do
		if string.find(low(it.name), "lockpick", 1, true) then
			return it
		end
	end
	return nil
end
-- How likely one go of your lockpicks is to open it: 0 when you've no skill or no picks.
function L.chance(d)
	if d == nil or (d.pick or 0) <= 0 or picks() == nil then
		return 0
	end
	local s = L.skill()
	return s > 0 and 1 / (1 + math.exp(0.03 * (d.pick - s))) or 0
end
local function is_open(id)
	local ok, o = pcall(function() return game.world:get(id) end)
	return not ok or o == nil or o.open == true
end
function L.pick(door)
	local d = L.of(door)
	local odds = L.chance(d)
	if odds < L.LEAST then
		return false
	end
	C.info("%s is locked (%d): trying your lockpicks, %d%% a go.", tostring(door.name or "The door"), d.pick, math.floor(odds * 100))
	for _ = 1, L.PICKS do
		local p = picks()
		if p == nil or C.cancelled or not C.alive() or C.in_portal_space() then
			break
		end
		pawait(act.use_on(p.id, door.id))
		C.wait_for(function() return is_open(door.id) or C.cancelled end, 1.5)
		if not is_open(door.id) then
			pawait(act.use(door.id))
			C.wait_for(function() return is_open(door.id) or C.cancelled end, 1.5)
		end
		if is_open(door.id) then
			return true
		end
	end
	return false
end
-- What a door with no key in hand wants, in words.
function L.wants(door)
	local d = L.of(door)
	if d == nil then
		return nil
	end
	local w = {}
	for _, k in ipairs(d.keys) do
		w[#w + 1] = "the " .. k.name .. (k.here[1] == nil and k.from ~= nil and " from " .. k.from or "")
	end
	if d.pick > 0 then
		w[#w + 1] = string.format("Lockpick %d (yours %d%s)", d.pick, L.skill(), L.skill() > 0 and picks() == nil and ", and no lockpicks in your pack" or "")
	end
	return w[1] ~= nil and table.concat(w, ", or ") or nil
end
-- A key of its, got in this dungeon: lying first, then out of a chest, then off who carries it. In a quest's task.
function L.fetch(door)
	local d = L.of(door)
	local QS = require("qscript")
	local why = nil
	for _, how in ipairs({ "L", "C", "M" }) do
		for _, k in ipairs(d ~= nil and d.keys or {}) do
			for _, s in ipairs(k.here) do
				local mark = k.name .. "@" .. tostring(s.at and s.at.cell)
				if s.how == how and not L.getting[mark] and not QS.stopping and C.alive() then
					L.getting[mark] = true
					local where = how == "L" and "it lies in this dungeon" or "the " .. s.who .. (how == "C" and " here holds it" or " here carries it")
					C.say("Quest script: %s is locked and takes the %s; %s: getting it.", tostring(door.name or "a door"), k.name, where)
					local good, ok, no = pcall(function()
						if how == "L" then
							return QS.DO.pickup({ op = "pickup", a = k.name, at = s.at, line = "pickup " .. k.name })
						elseif how == "C" then
							return QS.DO.loot({ op = "loot", a = k.name, b = s.who, at = s.at, line = "loot " .. k.name })
						end
						return QS.DO.collect({ op = "collect", a = k.name, b = s.who, n = 1, at = s.at, line = "collect " .. k.name })
					end)
					L.getting[mark] = nil
					why = good and no or ok
					if held(k.name) ~= nil then
						return held(k.name)
					end
				end
			end
		end
	end
	return nil, why
end
return L
