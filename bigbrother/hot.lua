-- Out of acid, magma and poisoned air. (31 Dec 05:59, the Olthoi Warrior Nest: rebuffed standing in a pool of acid, some
-- 45 health every few seconds, till the buffs were done: Tank buffs where it stands, and nothing looked at the floor.)
-- Where the pools lie is the game's own data (questdata/hot.txt); one it doesn't have is known by what the game says as it
-- burns you. Burned while standing still, you're walked back out the way you came, and what was going on goes on there.
-- With RynthAI fighting, Pyreal's own Escape Acid and Lava does this.
local C = require("core")
local K = require("step")
local H = {}

H.HALF = 5            -- a pool is a floor tile, 10 m across
H.STILL, H.FRESH = 1.5, 5   -- standing this long, burned this lately (seconds)
H.TIMES, H.SPAN = 4, 120    -- at most this many walks out in this long (a melee fight goes back in)
H.found = {}          -- pools the data doesn't have, learned as they burn you: { block, x, y, z }
H.block, H.pools, H.trail = nil, {}, {}
local text, says = nil, nil
local hits, outs = {}, {}
local still_at, still_since = nil, 0

local function load()
	if text ~= nil then
		return
	end
	local ok, t = pcall(function() return files.package("questdata/hot.txt") end)
	says = {}
	if not ok or type(t) ~= "string" then
		return -- (Asked again next time.)
	end
	text = "\n" .. t
	for s in string.gmatch(text, "\nsay\t([^\n]+)") do
		local a, b = string.match(s, "^(.-)%%i(.*)$")
		if a ~= nil then
			says[#says + 1] = { a, b }
		end
	end
end

-- The pools of a landblock, in metres across the world.
function H.of(block)
	load()
	if H.block ~= block then
		H.block, H.pools, H.trail = block, {}, {}
		local line = string.match(text or "", "\n" .. string.format("%04X", block) .. "\t([^\n]+)")
		for x, y, z in string.gmatch(line or "", "([%d%.%-]+) ([%d%.%-]+) ([%d%.%-]+)") do
			C.breathe(1)
			local m = K.meters({ cell = block * 0x10000 + 0x100, x = tonumber(x), y = tonumber(y), z = tonumber(z) })
			H.pools[#H.pools + 1] = m
		end
		for _, f in ipairs(H.found) do
			if f.block == block then
				H.pools[#H.pools + 1] = f
			end
		end
	end
	return H.pools
end
-- Whether `m` (metres) is in a pool, or within `room` of one.
local function hot(m, room)
	for _, p in ipairs(H.pools) do
		local r = (p.half or H.HALF) + (room or 0)
		if math.abs(m.x - p.x) <= r and math.abs(m.y - p.y) <= r and math.abs((m.z or p.z) - p.z) <= 3 then
			return p
		end
	end
	return nil
end
H.hot = hot

-- Damage a pool's line says it did, or nil.
function H.burn(line)
	load()
	for _, s in ipairs(says) do
		if string.sub(line, 1, #s[1]) == s[1] and (s[2] == "" or string.sub(line, -#s[2]) == s[2]) then
			return tonumber(string.sub(line, #s[1] + 1, #line - #s[2]))
		end
	end
	return nil
end
C.on("chat.line", function(e)
	if type(e) ~= "table" or e.kind == "tell" or e.kind == "channel" or tonumber(e.kind) ~= nil then
		return
	end
	local n = H.burn(tostring(e.text or ""))
	if n ~= nil and n > 0 then
		hits[#hits + 1] = os.clock()
		if #hits > 5 then
			table.remove(hits, 1)
		end
	end
end)

local function dist(a, b)
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

-- Whether what you do now is Big Brother's or Tank's: standing somewhere yourself, you're left alone.
local function in_charge()
	local QS, L, Z = require("qscript"), require("loops"), require("lazy")
	return C.tank ~= nil and C.tank.mode == "hunting" or QS.running ~= nil or L.running ~= nil or Z.on == true or require("callouts").busy ~= nil
end

-- Why you're not to be walked out now, or nil.
function H.wait_for()
	local now = os.clock()
	if C.S.hot_out == false then
		return "off"
	elseif #hits == 0 or now - hits[#hits] > H.FRESH then
		return "not burned"
	elseif not C.alive() or not C.in_world() or C.in_portal_space() then
		return "not in the world"
	elseif C.job ~= nil then
		return "busy with " .. tostring(C.job)
	elseif require("rynth").on() then
		return "RynthAI does it"
	elseif not in_charge() then
		return "you're playing"
	elseif still_at == nil or now - still_since < (game.inventory.open_container ~= nil and 8 or H.STILL) then
		return "on the move"
	elseif #outs >= H.TIMES and now - outs[#outs - H.TIMES + 1] < H.SPAN then
		return "walked out several times already"
	elseif now < (H.again or 0) then
		return "no way out a moment ago"
	end
	-- (Swinging a weapon at something in it: it's fought first, while your health is good.)
	local h = game.player.health
	if tonumber(game.player.combat_mode) == 2 and tostring(C.ask_tank().state) == "Fighting" and h ~= nil and (h.current or 0) > 0.6 * (h.max or 1) then
		return "fighting hand to hand"
	end
	return nil
end

-- Where to stand: the last place you came through that's well clear of every pool, else one just clear of them, else the
-- floor beside the pools. Places in metres, in the order to try.
function H.ways(m)
	local out = {}
	for _, room in ipairs({ 3, 1.5 }) do
		for i = #H.trail, 1, -1 do
			local q = H.trail[i]
			if not hot(q, room) then
				out[#out + 1] = q
				break
			end
		end
	end
	local beside = {}
	for r = 8, 24, 4 do
		for k = 0, 7 do
			C.breathe(2)
			local q = { x = m.x + math.cos(k * math.pi / 4) * r, y = m.y + math.sin(k * math.pi / 4) * r, z = m.z }
			if not hot(q, 1.5) then
				beside[#beside + 1] = q
			end
		end
	end
	for i = 1, math.min(6, #beside) do
		out[#out + 1] = beside[i]
	end
	return out
end

-- Out of it. In a task.
function H.leave()
	local began = K.meters(game.player.position)
	outs[#outs + 1] = os.clock()
	if #outs > 10 then
		table.remove(outs, 1)
	end
	C.say("Standing in something that burns you: stepping out of it.")
	local ran = C.run("stepping out of the acid", function()
		for _, q in ipairs(H.ways(began)) do
			if C.cancelled or not C.alive() then
				return
			end
			local pos = game.player.position
			local block = math.floor(pos.cell / 0x10000)
			if block ~= H.block then
				return
			end
			local function out()
				local m = K.meters(game.player.position)
				return m ~= nil and not hot(m, 1) and dist(m, q) <= 3
			end
			pcall(K.go, { cell = q.cell or pos.cell, x = q.x - math.floor(block / 0x100) * 192, y = q.y - block % 0x100 * 192, z = q.z },
				{ portals = false, recalls = false, early = out })
			local m = K.meters(game.player.position)
			if m ~= nil and not hot(m) then
				hits = {}
				C.info("Out of it: %d m from where you stood.", math.floor(dist(m, began) + 0.5))
				return
			end
		end
		H.again = os.clock() + 30
		C.say("Couldn't find a way out of it from here; trying again in half a minute.")
	end)
	if not ran then
		H.again = os.clock() + 3
	end
end

-- One look, twice a second. Answers true when it's walking you out.
function H.look()
	local p = game.player.position
	local m = p ~= nil and p.cell ~= nil and K.meters(p) or nil
	if m == nil then
		return false
	end
	H.of(math.floor(p.cell / 0x10000))
	local now = os.clock()
	if still_at == nil or dist(still_at, m) > 1.5 then
		still_at, still_since = m, now
	end
	local burned = #hits > 0 and now - hits[#hits] < 4
	if not burned and not hot(m, 1) then
		local last = H.trail[#H.trail]
		if last == nil or dist(last, m) >= 1.5 then
			H.trail[#H.trail + 1] = { x = m.x, y = m.y, z = m.z, cell = p.cell }
			if #H.trail > 60 then
				table.remove(H.trail, 1)
			end
		end
	end
	if not burned or H.wait_for() ~= nil then
		return false
	end
	-- (Not in the data: burned twice standing here, so it's here.)
	if hot(m, 1) == nil then
		if #hits < 2 or hits[#hits - 1] < still_since then
			return false
		end
		local f = { block = H.block, x = m.x, y = m.y, z = m.z, half = 4 }
		H.found[#H.found + 1] = f
		H.pools[#H.pools + 1] = f
		if #H.found > 100 then
			table.remove(H.found, 1)
		end
	end
	H.leave()
	return true
end
function H.describe()
	return string.format("Out of acid: %s; pools known here: %d; now: %s; walked out %d times", C.S.hot_out == false and "off" or "on",
		#H.pools, H.wait_for() or "walking out", #outs)
end
C.spawn("hot", function()
	while true do
		task.sleep(500)
		if C.loaded and C.in_world() then
			local ok, err = pcall(H.look)
			if not ok and H.err ~= err then
				H.err = err
				C.info("Out of acid: %s", tostring(err))
			end
		end
	end
end)

return H
