-- Room in your main pack for what a quest or a loop picks up (25 Dec 23:37 and 23:42: the Liberator and Slave tusks
-- were picked up into a full main pack; Conquest started each one's 20-hour timer, and the tusk never came, so both
-- were lost for the day). Before a quest script or a loop starts, and before any pickup, items in the main pack are
-- moved into side packs with room (loot and gear first; what you use, components, kits, wands, food, only when
-- nothing else is left), as Tank does for its own looting. With no room in any pack, nothing is picked up: trying
-- would only start the quest's timer.
local C = require("core")
local PR = {}

-- Main pack slots kept free while a quest or loop runs.
PR.KEEP_FREE = 3
-- Seconds spent making room, at most.
PR.MOST = 45
-- What you use (left in the main pack while anything else can go).
PR.SUPPLY = { SpellComponent = true, HealingKit = true, ManaStone = true, Lockpick = true, Food = true, WandStaffOrb = true }
-- (Never moved: packs themselves, foci: C.is_pack.)

-- The packs, the main pack first: { id, name, free } each (a pack that holds nothing, a focus, left out).
function PR.packs()
	local out = {}
	local ok, list = pcall(function() return game.inventory.packs() end)
	for i, p in ipairs(ok and type(list) == "table" and list or {}) do
		local cap = tonumber(p.capacity) or 0
		if i == 1 or cap > 0 then
			out[#out + 1] = { id = p.id, name = p.name, free = cap - (tonumber(p.used) or 0) }
		end
	end
	return out
end

function PR.main_free()
	local ps = PR.packs()
	return ps[1] and ps[1].free or tonumber(game.inventory.free_slots) or 0
end

-- The side pack with the most room, or nil.
function PR.side_with_room()
	local best = nil
	for i, p in ipairs(PR.packs()) do
		if i > 1 and p.free > 0 and (best == nil or p.free > best.free) then
			best = p
		end
	end
	return best
end

-- The main pack's items that may go into a side pack, loot and gear first, what you use last.
function PR.movable()
	local ps = PR.packs()
	local main = ps[1] and ps[1].id or game.player.id
	local me = game.player.id
	local first, last = {}, {}
	for _, it in ipairs(game.inventory.items()) do
		local worn = it.wielder ~= nil and it.wielder ~= 0 and it.wielder == me
		if not worn and it.container == main and not C.is_pack(it) then
			if PR.SUPPLY[tostring(it.class)] then
				last[#last + 1] = it
			else
				first[#first + 1] = it
			end
		end
	end
	for _, it in ipairs(last) do
		first[#first + 1] = it
	end
	return first
end

-- Fights, or busy: an item moved now is "too busy" (23:47:52, essences that wouldn't go into a pack mid-fight).
local function calm()
	local ok, o = pcall(function() return game.world:first({ monster = true, within = 15 }) end)
	return not (ok and o ~= nil)
end

-- Moves items out of the main pack until it has `want` free slots (or no side pack has room). Inside a task. Answers
-- the main pack's free slots after, and how many items were moved.
function PR.make_room(want)
	want = want or PR.KEEP_FREE
	local moved = 0
	local tries = 0
	local wont = {}          -- (Refused twice: left where it is, and the next one taken.)
	local stop = os.clock() + PR.MOST
	while PR.main_free() < want and tries < 40 and os.clock() < stop do
		tries = tries + 1
		local into = PR.side_with_room()
		if into == nil then
			break
		end
		local list = PR.movable()
		local it = nil
		for _, x in ipairs(list) do
			if (wont[x.id] or 0) < 2 then
				it = x
				break
			end
		end
		if it == nil then
			break
		end
		local id = it.id
		local ok = pcall(function() return pawait(items.move(id, into.id)) end)
		local went = C.wait_for(function()
			local got, o = pcall(function() return game.world:get(id) end)
			return got and o ~= nil and o.container == into.id
		end, 4)
		if went then
			moved = moved + 1
		elseif not ok then
			break
		else
			wont[id] = (wont[id] or 0) + 1
			task.sleep(800)
		end
	end
	return PR.main_free(), moved
end

-- Room made for what's coming (`what`: the quest or loop), said once. Inside a task. Answers whether the main pack
-- has room for at least one pickup.
function PR.ensure(what, want)
	local before = PR.main_free()
	want = want or PR.KEEP_FREE
	if before >= want then
		return true
	end
	local after, moved = PR.make_room(want)
	if moved > 0 then
		C.say("Packs: moved %d item%s out of your main pack into your side packs, to make room for %s (%d free now).", moved,
			moved == 1 and "" or "s", tostring(what or "what you pick up"), after)
	end
	if after < 1 and PR.side_with_room() == nil then
		C.say("Packs: every pack is full. Nothing will be picked up for %s until there's room (a quest item picked up into a full pack starts its timer and is lost).",
			tostring(what or "it"))
		return false
	end
	return true
end

-- Where a pickup goes: nil (the main pack) when it has room, else a side pack's id with room (the main pack's items
-- moved out first when that can be done now); or false with no room anywhere. Inside a task.
function PR.dest()
	if PR.main_free() >= 1 then
		return nil
	end
	if calm() then
		PR.make_room(1)
		if PR.main_free() >= 1 then
			return nil
		end
	end
	local side = PR.side_with_room()
	if side ~= nil then
		return side.id
	end
	return false
end

-- A quest or loop is running: once in a while, when calm, the main pack kept with room.
PR.WATCH_EVERY = 20
C.spawn("pack room", function()
	while true do
		task.sleep(PR.WATCH_EVERY * 1000)
		local okq, QS = pcall(require, "qscript")
		local okl, L = pcall(require, "loops")
		local busy = (okq and QS.running ~= nil) or (okl and L.running ~= nil)
		if busy and C.job == nil and C.in_world() and C.alive() and not C.in_portal_space() and PR.main_free() < PR.KEEP_FREE and calm() then
			pcall(PR.make_room, PR.KEEP_FREE)
		end
	end
end)

return PR
