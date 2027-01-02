-- Summoning when RynthAI is the hunting engine. RynthAI summons only from the essences listed in its own Items window
-- ("Summon Pets is on, but no essence is listed in the Items window, so no pet is summoned"), and Pyreal gives a
-- plugin no way to fill that list; Tank picked essences by your mastery itself. So with RynthAI hunting and Summon
-- pets on (Hunt tab), Big Brother summons as Tank did: an essence of your mastery (Hunt tab, Pets: Mastery) your
-- Summoning skill uses, with charges, once enough monsters (Monsters for a pet) are in sight within the pet range,
-- and no pet of yours is out. Facing the monster first (the pet comes out in front of you); "Couldn't spawn" (a wall)
-- turns round next time; "used this item too recently" waits the cooldown out.

local C = require("core")
local SU = {}

-- VTank's distance unit, metres.
local UNIT = 240
-- Seconds between looks; after a summon; after the essence's cooldown or a wall; after a refusal.
SU.EVERY, SU.AGAIN, SU.TOO_SOON, SU.AFTER_FAILURE = 2, 4, 15, 30
-- How many of the nearest monsters are looked at for sight (a look along a line costs).
local SIGHT_LOOKS = 6
-- Properties an essence's appraisal tells: the mastery it needs, the Summoning level it needs.
local MASTERY, NEEDS_LEVEL = 362, 367
SU.MASTERY_IDS = { Primalist = 1, Necromancer = 2, Naturalist = 3 }

-- An essence's element: its icon effects (as Tank read them), else words in its name.
local EFFECTS = 0x0D000010
local ELEMENT_BITS = { { "fire", 0x20 }, { "lightning", 0x40 }, { "cold", 0x80 }, { "acid", 0x100 }, { "bludgeon", 0x200 },
	{ "slash", 0x400 }, { "pierce", 0x800 }, { "nether", 0x1000 } }
local ELEMENT_WORDS = { { "cold", { "frost", "ice", "blizzard", "snow", "glacial", "frozen" } },
	{ "fire", { "fire", "flame", "magma", "ember", "lava", "inferno" } }, { "lightning", { "lightning", "storm", "spark", "thunder" } },
	{ "acid", { "acid", "caustic" } }, { "nether", { "nether", "void", "shadow" } }, { "bludgeon", { "golem" } } }
-- The weakness table's columns (weakness.txt, from Pyreal's): a melee blow's share that gets through, by type.
SU.TYPES = { "slash", "pierce", "bludgeon", "fire", "cold", "acid", "lightning", "nether" }
-- Pets: element (Hunt tab): "auto" picks by the monster's weakness where it's known, else your highest level.
SU.ELEMENTS = { "auto", "slash", "pierce", "bludgeon", "fire", "cold", "acid", "lightning", "nether" }

function SU.element(it)
	local okf, fx = pcall(function() return it:int(EFFECTS) end)
	fx = okf and tonumber(fx) or 0
	for _, e in ipairs(ELEMENT_BITS) do
		if fx ~= 0 and math.floor(fx / e[2]) % 2 == 1 then
			return e[1]
		end
	end
	local n = string.lower(tostring(it.name or ""))
	for _, e in ipairs(ELEMENT_WORDS) do
		for _, w in ipairs(e[2]) do
			if string.find(n, w, 1, true) then
				return e[1]
			end
		end
	end
	return nil
end

local function value(name, default)
	local ok, T = pcall(require, "tank")
	local v = ok and type(T.values) == "table" and T.values[name] or nil
	if v == nil then
		return default
	end
	return v
end

-- Whether an item is a summoning essence, by its name: any with a level ("Acid Skeleton Bushi Essence (180)"), or with a
-- summoner's creature in it ("Acid Maiden Essence"); not a quest's "Viridian Essence".
function SU.is_essence(it)
	local n = string.lower(tostring(it.name or ""))
	if string.find(n, "essence %(%d+%)$") then
		return true
	elseif not string.find(n, "essence$") then
		return false
	elseif string.find(n, "golem", 1, true) then
		return true
	end
	for _, words in pairs(require("loot").MASTERIES) do
		for w in string.gmatch(words, "[^|]+") do
			if string.find(n, string.lower(w), 1, true) then
				return true
			end
		end
	end
	return false
end
-- An essence's level: the number in its name; those with none ("Charred Zombie Essence") are the 200s.
function SU.level(it)
	return tonumber(string.match(it.name or "", "%((%d+)%)")) or 200
end
-- Whether it's your mastery's, by its name (a golem is anyone's; true when your mastery isn't known).
function SU.is_mine(it)
	local X = require("loot")
	local m = X.mastery_of(X.summon_choice())
	if m == nil then
		return true
	end
	local n = string.lower(it.name or "")
	for w in string.gmatch(string.lower(X.MASTERIES[m]) .. "|golem", "[^|]+") do
		if string.find(n, w, 1, true) then
			return true
		end
	end
	return false
end

-- What can go to make room (27 Dec 23:35): essences with no charges left, and those past the most of each element
-- (Hunt tab, Pets). Kept of an element: your mastery's first, the highest level, then the fullest. Never one marked
-- Mine or Keep, nor a pet for show (it has no charges). Answers { it, why } each, "used up" ones first.
SU.wont_drop = {}
function SU.spare()
	local most = tonumber(value("BBEssMax", 0)) or 0
	local marks = type(C.S.marks) == "table" and C.S.marks or {}
	local used, extra, by = {}, {}, {}
	for _, it in ipairs(game.inventory.items()) do
		if (it.wielder or 0) == 0 and marks[tostring(it.id)] == nil and SU.is_essence(it) then
			if it.uses == 0 then
				used[#used + 1] = { it = it, why = "used up" }
			else
				local e = SU.element(it) or "other"
				by[e] = by[e] or {}
				table.insert(by[e], { it = it, mine = SU.is_mine(it), n = SU.level(it), uses = it.uses or 1e9 })
			end
		end
	end
	for e, list in pairs(most > 0 and by or {}) do
		table.sort(list, function(a, b)
			if a.mine ~= b.mine then
				return a.mine
			elseif a.n ~= b.n then
				return a.n > b.n
			elseif a.uses ~= b.uses then
				return a.uses > b.uses
			end
			return a.it.id < b.it.id
		end)
		for i = most + 1, #list do
			extra[#extra + 1] = { it = list[i].it, why = "extra " .. e }
		end
	end
	table.sort(extra, function(a, b) return a.it.id < b.it.id end)
	return used, extra
end
local held_at, held_kept = -100, ""
local spare_at, spare_kept = -100, ""
function SU.spare_words()
	if os.clock() - spare_at >= 5 then
		spare_at = os.clock()
		local used, extra = SU.spare()
		spare_kept = #used + #extra == 0 and "Nothing to drop."
			or string.format("To drop: %d used up, %d extra.", #used, #extra)
	end
	return spare_kept
end

-- Drops them on the ground, up to `limit`. Inside a job (C.run). Answers how many of each went.
function SU.drop(list, limit)
	local used, extra = 0, 0
	for i, x in ipairs(list) do
		if i > limit or C.cancelled or not C.alive() or not C.in_world() then
			break
		end
		-- (Looked at again: it may have been moved, marked or worn since.)
		local now = game.world:get(x.it.id)
		if now ~= nil and (now.wielder or 0) == 0 and (type(C.S.marks) ~= "table" or C.S.marks[tostring(x.it.id)] == nil) then
			local good, ok = pcall(function() return pawait(items.drop(x.it.id)) end)
			if good and ok then
				if x.why == "used up" then
					used = used + 1
				else
					extra = extra + 1
				end
			else
				SU.wont_drop[x.it.id] = os.clock() + 600
			end
			task.sleep(400)
		end
	end
	spare_at, held_at = -100, -100
	if used + extra > 0 then
		C.say("Pets: dropped %d essence%s to make room (%d used up, %d extra).", used + extra, used + extra == 1 and "" or "s", used, extra)
	end
	return used, extra
end
-- The button (Hunt tab, Pets).
function SU.drop_now()
	local used, extra = SU.spare()
	for _, x in ipairs(extra) do
		used[#used + 1] = x
	end
	if #used == 0 then
		C.say("Pets: nothing to drop: no essence is used up, and none is past the most of each element%s.",
			(tonumber(value("BBEssMax", 0)) or 0) == 0 and " (no number is set)" or "")
		return
	end
	local ran, busy = C.run("dropping spare essences", function() SU.drop(used, 300) end)
	if not ran then
		C.say("Pets: not now: %s.", tostring(busy))
	end
end
-- By itself while hunting: between fights, or a few at a time in one when the main pack is nearly full.
SU.DROP_EVERY = 60
local dropped_at = -100
function SU.tidy()
	if os.clock() - dropped_at < SU.DROP_EVERY or C.job ~= nil or not C.in_world() or not C.alive() or C.in_portal_space()
		or require("tank").mode() ~= "hunting" then
		return false
	end
	local used, extra = SU.spare()
	local list = {}
	for _, x in ipairs(C.S.ess_drop_used ~= false and used or {}) do
		list[#list + 1] = x
	end
	for _, x in ipairs(C.S.ess_drop_extra == true and extra or {}) do
		list[#list + 1] = x
	end
	for i = #list, 1, -1 do
		if os.clock() < (SU.wont_drop[list[i].it.id] or 0) then
			table.remove(list, i)
		end
	end
	if #list == 0 then
		dropped_at = os.clock()
		return false
	end
	local calm = not C.monsters_near(15)
	if not calm and (tonumber(game.inventory.free_slots) or 99) > 3 or C.vitals_hold(false) ~= nil then
		return false
	end
	dropped_at = os.clock()
	C.run("dropping spare essences", function() SU.drop(list, calm and 40 or 4) end)
	return true
end

-- The essences you carry past `most`, for a mule: { [id] = true }. Kept: your mastery's first, then the highest level,
-- an element at a time so every one is covered, and `each` of an element at least (as Tank picks them up past the
-- limit), or the hunt would only pick them up again. `most` 0: no limit, none are extra.
function SU.extras(most, each)
	local out = {}
	if (most or 0) <= 0 then
		return out
	end
	local X = require("loot")
	local m = X.mastery_of(X.summon_choice())
	local mine = m ~= nil and string.lower(X.MASTERIES[m]) .. "|golem" or nil
	local by, order, total = {}, {}, 0
	for _, it in ipairs(game.inventory.items()) do
		if (it.wielder or 0) == 0 and SU.is_essence(it) then
			local e = SU.element(it) or "other"
			local n = string.lower(it.name)
			local ok = mine == nil
			for w in string.gmatch(mine or "", "[^|]+") do
				ok = ok or string.find(n, w, 1, true) ~= nil
			end
			if by[e] == nil then
				by[e] = {}
				order[#order + 1] = e
			end
			table.insert(by[e], { id = it.id, mine = ok, n = SU.level(it) })
			total = total + 1
		end
	end
	if total <= most then
		return out
	end
	table.sort(order)
	for _, list in pairs(by) do
		table.sort(list, function(a, b)
			if a.mine ~= b.mine then
				return a.mine
			elseif a.n ~= b.n then
				return a.n > b.n
			end
			return a.id < b.id
		end)
	end
	local kept, round = 0, 1
	while round <= total do
		for _, e in ipairs(order) do
			local x = by[e][round]
			if x ~= nil then
				if kept < most or (round <= (each or 0) and x.mine) then
					kept = kept + 1
				else
					out[x.id] = true
				end
			end
		end
		round = round + 1
	end
	return out
end
-- Those past your limit (Hunt tab, Pets).
function SU.over()
	local X = require("loot")
	return SU.extras(X.tick("essmax") and tonumber(X.numbers.essmax) or 0, tonumber(value("BBEssEach", 2)) or 0)
end

-- What essences you carry, for the Hunt tab: "Carrying 14: 6 lightning, 4 acid, 3 fire, 1 cold." Looked at every 5 s.
function SU.held_words()
	if os.clock() - held_at < 5 then
		return held_kept
	end
	held_at = os.clock()
	local by, total = {}, 0
	for _, it in ipairs(game.inventory.items()) do
		if SU.is_essence(it) then
			local e = SU.element(it) or "other"
			by[e], total = (by[e] or 0) + 1, total + 1
		end
	end
	local list = {}
	for e, k in pairs(by) do
		list[#list + 1] = { e, k }
	end
	table.sort(list, function(a, b) return a[2] > b[2] or a[2] == b[2] and a[1] < b[1] end)
	local words = {}
	for _, x in ipairs(list) do
		words[#words + 1] = x[2] .. " " .. x[1]
	end
	local none = total > 0 and SU.none_of(tostring(C.S.pet_element or "auto")) or nil
	held_kept = total == 0 and "Carrying no essences." or string.format("Carrying %d: %s.", total, table.concat(words, ", ")) .. (none ~= nil and " Pet element: " .. none or "")
	return held_kept
end

-- The weakness rows, read once (a page at a time): by weenie number, and by name (lower case).
local rows_by_wcid, rows_by_name = nil, nil
function SU.read_weakness()
	if rows_by_wcid ~= nil then
		return true
	end
	local ok, text = pcall(files.package, "weakness.txt")
	if not ok or type(text) ~= "string" then
		rows_by_wcid, rows_by_name = {}, {}
		return false
	end
	local by_w, by_n, n = {}, {}, 0
	for line in string.gmatch(text, "[^\n]+") do
		if string.sub(line, 1, 1) ~= "#" then
			local w, name, shares = string.match(line, "^(%d+)\t([^\t]*)\t(.*)$")
			if w ~= nil then
				local row, i = {}, 0
				for v in string.gmatch(shares .. ",", "([^,]*),") do
					i = i + 1
					row[SU.TYPES[i] or i] = tonumber(v)
				end
				by_w[tonumber(w)] = row
				by_n[string.lower(name)] = by_n[string.lower(name)] or row
			end
			n = n + 1
			if n % 200 == 0 then
				C.breathe(math.huge)
			end
		end
	end
	rows_by_wcid, rows_by_name = by_w, by_n
	return true
end

-- What of each damage type gets through to monster `o` (its weenie's row, else its name's), or nil: not in the table
-- (a server's own creature, as Conquest's Hell Bovines).
-- (What those are weakest to, as its players know it.)
SU.WEAKEST = { ["hell bovine"] = { lightning = 1 } }
function SU.weakness(o)
	SU.read_weakness()
	if o == nil then
		return nil
	end
	local own = SU.WEAKEST[string.lower(tostring(o.name or ""))]
	if own ~= nil then
		return own
	end
	local w = tonumber(o.wcid)
	return (w ~= nil and rows_by_wcid[w]) or rows_by_name[string.lower(tostring(o.name or ""))]
end

-- The essence to summon for monster `o` from `devices` (highest level first), its element, and why.
function SU.pick(devices, o)
	local want = tostring(C.S.pet_element or "auto")
	local function first_of(e)
		for _, it in ipairs(devices) do
			if SU.element(it) == e then
				return it
			end
		end
		return nil
	end
	if want ~= "auto" then
		local it = first_of(want)
		if it ~= nil then
			return it, want, "your Pet element"
		end
		return devices[1], SU.element(devices[1]), "no " .. want .. " essence: your highest level"
	end
	local row = SU.weakness(o)
	if row == nil then
		return devices[1], SU.element(devices[1]), "its weakness isn't known: your highest level"
	end
	local best, best_share = nil, -1
	for _, it in ipairs(devices) do
		local e = SU.element(it)
		local share = e ~= nil and row[e] or nil
		if share ~= nil and share > best_share then
			best, best_share = it, share
		end
	end
	if best == nil then
		return devices[1], SU.element(devices[1]), "no essence of a known element: your highest level"
	end
	return best, SU.element(best), string.format("it takes %d%% of %s", math.floor(best_share * 100 + 0.5), SU.element(best))
end

local tried_at, wait_until, said, blocked = -100, 0, nil, false
SU.refused = {}
-- An essence cooling down is passed over for SU.COOLING seconds and the next one you carry used at once: each essence
-- cools down on its own (26 Dec: the one picked was waited on while others in a side pack worked by hand).
-- (The game's own count of it, else 45 s from the last use.)
SU.COOLING = 45
SU.cooling, SU.used_at = {}, {}
function SU.is_cooling(it)
	local left = tonumber(it.cooldown)
	return left ~= nil and left > 0 or os.clock() < (SU.cooling[it.id] or 0)
end

C.on("chat.line", function(e)
	local t = type(e) == "table" and tostring(e.text or "") or ""
	if string.find(t, "Couldn't spawn ", 1, true) == 1 then
		said = "blocked"
	elseif string.find(t, "used this item too recently", 1, true) then
		said = "too soon"
	elseif string.find(t, " is already active", 1, true) then
		said = "active"
	end
end)


-- The pet range, metres: the attack range, or (Pet range: custom) the pet's own.
function SU.range()
	if tonumber(value("PetRangeMode", 0)) == 1 then
		return (tonumber(value("PetCustomRange", 15 / UNIT)) or 0) * UNIT
	end
	return (tonumber(value("AttackDistance", 25 / UNIT)) or 0) * UNIT
end

-- Whether Big Brother summons now: RynthAI hunting (not paused, not moving you), Summon pets on.
function SU.wanted()
	local okR, R = pcall(require, "rynth")
	if not okR or not R.on() or R.mode ~= "hunting" or R.paused then
		return false
	end
	return value("SummonPets", false) == true and C.job == nil and C.in_world() and C.alive()
end

SU.fighters = {}
-- Whether a pet of yours that fights is out ("Alaric's ...").
function SU.pet_out()
	local me = game.player.name
	if me == nil then
		return false
	end
	local prefix = string.lower(me .. "'s ")
	local ok, list = pcall(function() return game.world:find({ within = 60 }) end)
	for _, o in ipairs(ok and list or {}) do
		local n = string.lower(o.name or "")
		if string.sub(n, 1, #prefix) == prefix and o.class ~= "Corpse" then
			-- (One for show doesn't count: it never leaves by itself, and an essence's use puts it away.)
			if SU.fighters[n] or string.find(n, "golem", 1, true) then
				return true
			end
			for _, words in pairs(require("loot").MASTERIES) do
				for w in string.gmatch(string.lower(words), "[^|]+") do
					if string.find(n, w, 1, true) then
						return true
					end
				end
			end
			SU.show = n
		end
	end
	return false
end

-- The monsters to summon for: in sight, within the pet range, nearest first.
function SU.targets()
	local QS = require("qscript")
	local out, looks = {}, 0
	local ok, list = pcall(function() return game.world:find({ monster = true, within = SU.range(), sort = "distance" }) end)
	for _, o in ipairs(ok and list or {}) do
		if looks >= SIGHT_LOOKS then
			break
		end
		looks = looks + 1
		if QS.in_sight == nil or QS.in_sight(o) then
			out[#out + 1] = o
		end
	end
	return out
end

local function summoning_skill()
	for _, sk in ipairs(game.player.skills or {}) do
		if sk.name == "Summoning" then
			return tonumber(sk.current)
		end
	end
	return nil
end

-- The essences you may summon from now, the highest level first: of your mastery (Hunt tab, Pets: Mastery; golems
-- are anyone's), your Summoning skill enough, with charges, not refused before.
function SU.devices(all)
	local X = require("loot")
	local m = X.mastery_of(X.summon_choice())
	if m == nil then
		return {}, "Big Brother can't read your mastery: pick it on the Hunt tab, under Pets (Mastery)"
	end
	local want = SU.MASTERY_IDS[m]
	-- Its creatures' names ("Caustic Grievver Essence (200)"), and golems (anyone's).
	local words = { "golem" }
	for w in string.gmatch(X.MASTERIES[m], "[^|]+") do
		words[#words + 1] = string.lower(w)
	end
	local function of_mastery(name)
		local n = string.lower(name)
		if not string.find(n, "essence", 1, true) then
			return false
		end
		for _, w in ipairs(words) do
			if string.find(n, w, 1, true) then
				return true
			end
		end
		return false
	end
	local skill = summoning_skill()
	local out, cooling, short = {}, 0, nil
	for _, it in ipairs(game.inventory.items() or {}) do
		local name = it.name or ""
		if it.wielder == nil and SU.is_cooling(it) and of_mastery(name) then
			cooling = cooling + 1
		end
		if it.wielder == nil and not SU.refused[it.id] and (all or not SU.is_cooling(it)) and of_mastery(name) then
			local okn, needs = pcall(function() return it:int(MASTERY) end)
			local okl, level = pcall(function() return it:int(NEEDS_LEVEL) end)
			needs, level = okn and tonumber(needs) or nil, okl and tonumber(level) or nil
			local charged = it.uses == nil or it.uses > 0
			if charged and (needs == nil or needs == 0 or want == nil or needs == want)
				and level ~= nil and skill ~= nil and skill < level then
				short = math.min(short or level, level)
			end
			if charged and (needs == nil or needs == 0 or want == nil or needs == want)
				and (level == nil or skill == nil or skill >= level) then
				out[#out + 1] = { it = it, n = SU.level(it) }
			end
		end
	end
	-- (Of a level, the one with the fewest charges left first: one is used up at a time.)
	table.sort(out, function(a, b)
		if a.n ~= b.n then
			return a.n > b.n
		end
		return (a.it.uses or 1e9) < (b.it.uses or 1e9)
	end)
	local devices = {}
	for i, d in ipairs(out) do
		devices[i] = d.it
	end
	if #devices == 0 and cooling > 0 then
		return devices, string.format("every essence you can use is cooling down (%d)", cooling)
	elseif #devices == 0 and short ~= nil then
		return devices, string.format("your Summoning is %d now, and your essences need %d: buffs or vitae?", skill, short)
	elseif #devices == 0 then
		return devices, "no essence of your mastery, with charges, that your Summoning skill uses"
	end
	return devices
end

function SU.has(devices, element)
	local n = 0
	for _, it in ipairs(devices) do
		n = n + (SU.element(it) == element and 1 or 0)
	end
	return n
end
-- Why no essence of an element can be summoned from, or nil: one can.
function SU.none_of(element)
	if element == nil or element == "auto" or SU.has((SU.devices(true)), element) > 0 then
		return nil
	end
	local n = 0
	for _, it in ipairs(game.inventory.items()) do
		n = n + (SU.is_essence(it) and SU.element(it) == element and 1 or 0)
	end
	return n == 0 and string.format("you carry no %s essence, so your next best is summoned.", element)
		or string.format("you can't use any of your %d %s essences (another mastery's, used up, or too high for your Summoning), so your next best is summoned.", n, element)
end

-- Turns to face the monster (or, `away`, the other way).
local function face(o, away)
	if nav == nil or nav.face == nil or o == nil or o.position == nil then
		return
	end
	-- Degrees clockwise from north, from global metres (x east, y north), as Tank turns.
	local K = require("step")
	local ma, mb = K.meters(game.player.position), K.meters(o.position)
	if ma == nil or mb == nil then
		return
	end
	local b = math.deg(math.atan2(mb.x - ma.x, mb.y - ma.y)) % 360
	if away then
		b = (b + 180) % 360
	end
	pcall(function() pawait(nav.face(b)) end)
end

-- One summon, when one is wanted. Answers true when an essence was used.
function SU.step()
	if not SU.wanted() or os.clock() < wait_until or os.clock() - tried_at < SU.AGAIN or SU.pet_out() then
		return false
	end
	-- Vitals first: an essence's use (and the turn to face) makes you busy when a heal may be due.
	local hold = C.vitals_hold(false)
	if hold ~= nil then
		SU.held = hold
		return false
	end
	SU.held = nil
	local targets = SU.targets()
	if #targets < math.max(1, tonumber(value("PetMonsterDensity", 1)) or 1) then
		return false
	end
	local devices, why = SU.devices()
	if #devices == 0 then
		local cool = string.find(why or "", "cooling down", 1, true) ~= nil
		if why ~= nil and not cool and SU.said_why ~= why then
			SU.said_why = why
			C.say("Summoning: %s.", why)
		end
		wait_until = os.clock() + (cool and 2 or SU.AFTER_FAILURE)
		return false
	end
	SU.said_why = nil
	-- The element picked, all of it cooling down: waited for, not another element instead.
	local want = tostring(C.S.pet_element or "auto")
	if want ~= "auto" and SU.has(devices, want) == 0 and SU.has((SU.devices(true)), want) > 0 then
		wait_until = os.clock() + 2
		return false
	end
	local monster = targets[1]
	local it, element, because = SU.pick(devices, monster)
	SU.last_element = element
	SU.last_pick = string.format("%s (%s) for %s: %s", tostring(it.name), tostring(element or "element unknown"),
		tostring(monster.name or "a monster"), because)
	tried_at = os.clock()
	face(monster, blocked)
	said = nil
	local ok, err = pawait(act.use(it.id))
	task.sleep(600)
	if said == "too soon" or string.find(tostring(err), "too recently", 1, true) then
		local since = os.clock() - (SU.used_at[it.id] or -1000)
		SU.cooling[it.id] = os.clock() + (since < SU.COOLING and math.max(3, SU.COOLING - since + 1) or 15)
		C.info("Summoning: %s is still cooling down; another essence next.", tostring(it.name))
		tried_at, wait_until = -100, os.clock() + 1
	elseif said == "blocked" then
		blocked = true
		wait_until = os.clock() + SU.TOO_SOON
	elseif said == "active" then
		if SU.show ~= nil then
			SU.fighters[SU.show] = true
		end
		wait_until = os.clock() + SU.AFTER_FAILURE
	elseif ok then
		blocked = false
		SU.used_at[it.id] = os.clock()
		C.info("Summoning: %s.", SU.last_pick)
	elseif string.find(tostring(err), "automation_running", 1, true) or string.find(tostring(err), "busy", 1, true) then
		-- (03:19: Pyreal refuses an item's use while its own automation is at a step: a moment's refusal, not the
		-- essence's. It was written off for the session, and every essence after it, so none was summoned again.)
		wait_until = os.clock() + SU.TOO_SOON
		C.info("Summoning: %s not used just now (%s); trying again shortly.", it.name, tostring(err))
	else
		SU.refused[it.id] = true
		wait_until = os.clock() + SU.AFTER_FAILURE
		C.info("Summoning: %s refused (%s); not tried again this session.", it.name, tostring(err))
	end
	return true
end

-- For Collect Logs: whether Big Brother summons now, and what it would summon from.
function SU.describe()
	local X = require("loot")
	local devices, why = SU.devices()
	local names = {}
	for i = 1, math.min(4, #devices) do
		names[i] = string.format("%s (%s)", tostring(devices[i].name), tostring(SU.element(devices[i]) or "?"))
	end
	local by, usable = {}, {}
	for _, it in ipairs((SU.devices(true))) do
		local e = SU.element(it) or "other"
		by[e] = (by[e] or 0) + 1
	end
	for e, k in pairs(by) do
		usable[#usable + 1] = k .. " " .. e
	end
	table.sort(usable)
	return string.format("Usable, cooling ones too: %s. Tank summons for: element %s, mastery %s. ", #usable > 0 and table.concat(usable, ", ") or "none",
		tostring((C.tank or {}).pet_element or "not told"), tostring((C.tank or {}).pet_mastery or "?")) .. string.format("Summons now: %s (RynthAI hunting and Summon pets on). Mastery picked: %s, read as %s. Pet out: %s. "
		.. "Pet range %.0f m, %d monster(s) in it (needs %s). Pet element: %s. Last pick: %s. Essences: %s.",
		tostring(SU.wanted()), tostring(X.summon_choice()), tostring(X.mastery_of(X.summon_choice())), tostring(SU.pet_out()),
		SU.range(), #SU.targets(), tostring(value("PetMonsterDensity", 1)), tostring(C.S.pet_element or "auto"), tostring(SU.last_pick or "none yet"),
		#devices > 0 and table.concat(names, ", ") or tostring(why))
end

C.spawn("summon", function()
	while true do
		task.sleep(SU.EVERY * 1000)
		C.breathe(1)
		pcall(SU.step)
		pcall(SU.tidy)
	end
end)

return SU
