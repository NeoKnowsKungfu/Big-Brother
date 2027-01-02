-- What a quest needs off the monsters on its way, and the doors on it that are locked.
-- (1 Jan 07:50-08:02, Nexus Crawl: two Apostate Nexus Masters killed and neither corpse opened, then the Aetherium Vault's door,
-- locked, tried with whatever key was in the pack; its own was on the Masters. Then it stood there, struck at, till it died.)
--   * ND.list(): the items the running quest still needs that monsters carry: its steps' own, and the keys of the doors in the
--     dungeon you're in. Taken off those monsters' corpses as they fall, whatever step it's on (ND.glean).
--   * ND.unlock(): the door that stopped you, when the game's data knows its key: the key used on it; not held, got first.
--     Or the lever or button that works it (questdata/levers.txt), gone to and used.
local C = require("core")
local QS = require("qscript")
local ND = { looked = {} }

local function low(s)
	return string.lower(tostring(s or ""))
end
local function M()
	return require("maker")
end
local function block(p)
	return p ~= nil and p.cell ~= nil and math.floor(p.cell / 0x10000) or nil
end
-- What the game's data has of an item, or nil.
local function item(name)
	local w = M().what(name)
	return w ~= nil and w.item or nil
end

-- Whether this script's corpses are its own business while it collects: a loop's tusk is only on one the game names.
local function its_own(sc)
	return string.find(sc.name, "^%a+: ") ~= nil and QS.want ~= nil
end
-- The items still needed: { item, n, from = { monsters } }. In a task; made once for a step and a landblock.
local kept = nil
function ND.list()
	local sc, b = QS.sc_now, block(game.player.position)
	if QS.running == nil or sc == nil or its_own(sc) then
		return {}
	end
	if kept == nil or kept.sc ~= sc or kept.b ~= b then
		local out, have = {}, {}
		local function add(name, n, who)
			name = tostring(name or "")
			if name == "" or string.find(name, "[", 1, true) or have[low(name)] then
				return
			end
			have[low(name)] = true
			C.breathe(6)
			local it = item(name)
			-- (Who the step says has it, when the game's data doesn't.)
			if it ~= nil and #(it.from or {}) > 0 or (who or "") ~= "" then
				out[#out + 1] = { item = name, n = n or 1, from = it ~= nil and it.from or {}, who = who }
			end
		end
		for _, st in ipairs(sc.steps or {}) do
			if st.op == "collect" or st.op == "give" then
				add(st.a, type(st.n) == "number" and st.n or 1, st.op == "collect" and st.b or nil)
			elseif st.op == "useon" then
				add(st.a, 1)
			end
		end
		-- (A loop's tusk, a callout: in and out for one thing. Not their dungeons' keys.)
		if not string.find(sc.name, "^%a+: ") then
			for _, o in ipairs(b ~= nil and M().doors_in(b) or {}) do
				for _, k in ipairs(o.keys) do
					add(k, 1)
				end
			end
		end
		kept = { sc = sc, b = b, list = out }
	end
	local still = {}
	for _, w in ipairs(kept.list) do
		if QS.held_exact(w.item) < w.n then
			still[#still + 1] = w
		end
	end
	return still
end
-- Those of them a monster of this name carries.
local function of(want, corpse)
	local who, all = string.match(low(corpse.name), "^corpse of (.+)$"), {}
	for _, w in ipairs(want) do
		local has = w.who ~= nil and who ~= nil and string.find(who, low(w.who), 1, true) ~= nil
		for _, m in ipairs(w.from) do
			has = has or low(m) == who
		end
		if has then
			all[#all + 1] = w
		end
	end
	return all
end
-- A corpse open before you for something else: the rest of what's needed off it, too (the key along with the mask).
function ND.also(corpse, inside)
	for _, w in ipairs(of(ND.list(), corpse)) do
		if QS.take_from(inside, w.item, w.n - QS.held_exact(w.item)) > 0 then
			C.say("Quest script: got the %s.", w.item)
		end
	end
	ND.looked[corpse.id] = 99
end
-- The nearest corpse not looked in yet of a monster that carries one of them; and what.
function ND.corpse()
	local want = ND.list()
	if #want == 0 then
		return nil
	end
	local ok, list = pcall(function() return game.world:find({ name_contains = "Corpse of", sort = "distance", within = 40 }) end)
	for _, o in ipairs(ok and type(list) == "table" and list or {}) do
		if (ND.looked[o.id] or 0) < 3 then
			local all = of(want, o)
			if #all > 0 then
				return o, all
			end
		end
	end
	return nil
end
-- Whether there's one to go to now. Asked all the time on a walk or in a fight: looked for every two seconds.
local asked, was = -100, false
function ND.due()
	if ND.busy or QS.grabbing or QS.running == nil or QS.stopping or not C.alive() then
		return false
	end
	if os.clock() - asked >= 2 then
		asked = os.clock()
		was = (QS.loot_priority() ~= "fight" or QS.foe_at_hand(12) == nil) and QS.can_loot() and ND.corpse() ~= nil
	end
	return was
end
-- Takes them, corpse after corpse. In a task, outside a job. Answers whether anything was taken.
ND.busy = false
function ND.glean()
	asked, was = os.clock(), false
	if ND.busy or QS.running == nil or QS.stopping or not C.alive() then
		return false
	end
	ND.busy = true
	local got = false
	local ok, err = pcall(function()
		for _ = 1, 6 do
			local corpse, all = ND.corpse()
			if corpse == nil or QS.stopping or not QS.can_loot() then
				return
			end
			ND.looked[corpse.id] = (ND.looked[corpse.id] or 0) + 1
			C.info("Quest script: %s may have the %s: looking.", tostring(corpse.name), all[1].item)
			QS.grabbing = QS.loot_priority() == "loot"
			local okb, box = pcall(QS.to_object, corpse, 2.5)
			QS.grabbing = false
			local inside = okb and box ~= nil and QS.open_box(box.id) or nil
			if inside ~= nil then
				ND.looked[corpse.id] = 99
				for _, w in ipairs(all) do
					if QS.take_from(inside, w.item, w.n - QS.held_exact(w.item)) > 0 then
						got = true
						C.say("Quest script: got the %s.", w.item)
					end
				end
			end
		end
	end)
	QS.grabbing, ND.busy = false, false
	if not ok then
		error(err, 0)
	end
	return got
end

-- The shut door by you that the game's data has a key for: the door, and its keys' names. Or nil.
function ND.door(within)
	local me = game.player.position
	local ok, list = pcall(function() return game.world:find({ class = "Door", within = within or 12, sort = "distance" }) end)
	for _, o in ipairs(me ~= nil and ok and type(list) == "table" and list or {}) do
		if o.open ~= true then
			local keys = M().door_keys(o.name, o.position)
			if #keys > 0 then
				return o, keys
			end
		end
	end
	return nil
end
local function opened(id)
	local ok, o = pcall(function() return game.world:get(id) end)
	return not ok or o == nil or o.open == true
end
-- What works a door that no hand opens, by where it stands: { { name, at } }, nearest to you first; or nil.
function ND.levers_of(o)
	local p = o ~= nil and o.position or nil
	local b = block(p)
	if b == nil then
		return nil
	end
	local W, me = require("world"), game.player.position
	for door, levers in string.gmatch(files.package("questdata/levers.txt") or "", string.format("\n(%04X%%x%%x%%x%%x [^|\n]+)|([^\n]+)", b)) do
		C.breathe(1)
		local at = W.spot(door)
		if at ~= nil and math.abs(at.x - p.x) < 3 and math.abs(at.y - p.y) < 3 and math.abs((at.z or 0) - (p.z or 0)) < 4 then
			local out = {}
			for name, place in string.gmatch(levers, "([^=;]+)=([^;]+)") do
				out[#out + 1] = { name = name, at = W.spot(place) }
			end
			table.sort(out, function(x, y) return QS.dist(me, x.at) < QS.dist(me, y.at) end)
			return out
		end
	end
	return nil
end
-- The shut door by you that a lever or a button works, and those: { { name, at } }, nearest first. Or nil.
function ND.lever_door(within, not_id)
	local me = game.player.position
	local b = block(me)
	local ok, list = pcall(function() return game.world:find({ class = "Door", within = within or 12, sort = "distance" }) end)
	if b == nil or not ok or type(list) ~= "table" or #list == 0 then
		return nil
	end
	for _, o in ipairs(list) do
		if o.open ~= true and o.id ~= not_id then
			local levers = ND.levers_of(o)
			if levers ~= nil then
				return o, levers
			end
		end
	end
	return nil
end
-- Past the locked door by you (within `within` m): answers true once it's open; false and why; nil when there's no such door.
local pulling = 0
local function pull(within, not_id)
	local d, levers = ND.lever_door(within, not_id)
	if d == nil then
		return nil
	end
	local id, name, why = d.id, tostring(d.name), nil
	pulling = pulling + 1
	for _, l in ipairs(levers) do
		if QS.stopping or not C.alive() then
			why = "stopped"
			break
		end
		C.say("Quest script: %s opens with the %s: going to it.", name, string.lower(l.name))
		local done, no
		if string.find(low(l.name), "plate", 1, true) then
			done, no = require("way").pull(d, { l }, nil)
		else
			done, no = QS.DO.use({ op = "use", a = l.name, at = l.at, line = "use " .. l.name })
		end
		-- (The way to it is shut by a door of its own: that one first.)
		if not done and pulling < 3 and string.find(tostring(no), "door", 1, true) and not QS.stopping and ND.unlock(within, id) then
			done, no = QS.DO.use({ op = "use", a = l.name, at = l.at, line = "use " .. l.name })
		end
		if done and C.wait_for(function() return opened(id) end, 3) then
			pulling = pulling - 1
			require("way").reopen()
			return true
		end
		why = done and "the " .. string.lower(l.name) .. " didn't open it" or tostring(no)
	end
	pulling = pulling - 1
	return false, string.format("%s is locked, and is worked by a lever (%s)", name, tostring(why))
end
function ND.unlock(within, not_id)
	local d, keys = ND.door(within)
	if d == nil or d.id == not_id then
		return pull(within, not_id)
	end
	local id, name = d.id, tostring(d.name)
	local function held()
		for _, k in ipairs(keys) do
			if QS.held_exact(k) > 0 then
				return QS.in_pack(k)
			end
		end
		return nil
	end
	if held() == nil then
		ND.glean()
	end
	if held() == nil then
		local why = "it isn't known who carries it"
		for _, k in ipairs(keys) do
			local it = item(k)
			for _, m in ipairs(it and it.from or {}) do
				C.breathe(8)
				local at = require("world").best(m, k)
				if at ~= nil and block(at) == block(game.player.position) and not QS.stopping then
					C.say("Quest script: %s is locked and takes the %s, which the %s carries: getting it.", name, k, m)
					local got
					got, why = QS.DO.collect({ op = "collect", a = k, b = m, n = 1, at = at, line = "collect " .. k })
					if got and held() ~= nil then
						break
					end
				end
			end
			if held() ~= nil then
				break
			end
		end
		-- (Lying there, in a chest there, or on a monster the list above hasn't.)
		if held() == nil and not QS.stopping then
			local _, no = require("locks").fetch(d)
			why = no or why
		end
		if held() == nil and not QS.stopping and QS.to_object(d, 2.5) ~= nil and require("locks").pick(d) then
			require("way").reopen()
			return true
		end
		if held() == nil then
			return false, string.format("%s is locked and takes %s (%s)", name, require("locks").wants(d) or "the " .. table.concat(keys, " or "), tostring(why))
		end
	end
	require("way").reopen()
	for _ = 1, 3 do
		if opened(id) then
			return true
		elseif QS.stopping or not C.alive() then
			return false, "stopped"
		end
		local o = QS.to_object(d, 2.5)
		local key = held()
		C.run("quest script: " .. name, function()
			if key ~= nil then
				pawait(act.use_on(key.id, id))
				C.wait_for(function() return opened(id) end, 2)
			end
			if not opened(id) then
				pawait(act.use(id))
				C.wait_for(function() return opened(id) end, 3)
			end
			return "hold"
		end)
		if opened(id) then
			C.info("Quest script: %s is open.", name)
			return true
		elseif o == nil and QS.struck_lately() then
			QS.fight("at " .. name)
		end
	end
	return false, name .. " didn't open with the " .. table.concat(keys, " or ")
end

-- A pack's steps for a quest Big Brother has steps written for too: theirs for the way (their route), and after it what they
-- leave out: an item got or handed in, and who's seen at the end. (Theirs for Nexus Crawl ends at the Deposit: no mask, and not
-- back to Ned, who pays for it.)
local ITEMS = { collect = true, loot = true, grab = true, give = true }
function ND.filled(theirs, ours)
	local named, at = {}, {}
	for i, s in ipairs(theirs.steps) do
		if (s.a or "") ~= "" then
			named[low(s.a)] = true
			at[s.op .. ":" .. low(s.a) .. ":" .. low(s.b)] = i
		end
	end
	-- (A door's key: got and used as the way needs it.)
	local key = {}
	for _, s in ipairs(ours.steps) do
		if s.op == "useon" then
			key[low(s.a)] = true
		end
	end
	local before, last = {}, 0
	local function shared(s)
		return at[s.op .. ":" .. low(s.a) .. ":" .. low(s.b)]
	end
	for i, s in ipairs(ours.steps) do
		if shared(s) ~= nil and (shared(s) > 1 or i == 1) then
			last = i
		end
	end
	local missing, n = {}, 0
	for i, s in ipairs(ours.steps) do
		local to = shared(s)
		if to ~= nil and i <= last then
			before[to] = before[to] or {}
			for _, m in ipairs(missing) do
				table.insert(before[to], m)
			end
			missing = {}
		elseif ITEMS[s.op] and not named[low(s.a)] and not key[low(s.a)] or last > 0 and i > last and s.op == "talk" then
			missing[#missing + 1] = s
			n = n + 1
		end
	end
	if n == 0 or last == 0 then
		return theirs
	end
	local steps = {}
	for i, s in ipairs(theirs.steps) do
		for _, m in ipairs(before[i] or {}) do
			steps[#steps + 1] = m
		end
		steps[#steps + 1] = s
	end
	for _, m in ipairs(missing) do
		steps[#steps + 1] = m
	end
	local out = {}
	for k, v in pairs(theirs) do
		out[k] = v
	end
	out.steps = steps
	return out
end
return ND
