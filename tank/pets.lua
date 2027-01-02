__acx = __acx or require("acx")   -- ACX: the time-budget layer every call below goes through (acx.lua)
-- Summoning, as VTank summons (its SummonPets and pet options, its monster list's PetDmg column):
-- with SummonPets on and no pet of the character's out, once PetMonsterDensity monsters that their
-- rows summon for (PetDmg not none, priority 0 or more) are within the pet range (PetRangeMode 0:
-- AttackDistance; 1: PetCustomRange), a summoning device is used: one the Pets setting names (VTank's
-- Items tab; empty: any in the pack), of the character's summoning mastery, its skill enough for it,
-- with charges left; its element chosen by the row of the highest-priority monster in range:
-- `pauto` (VTank's PAuto, the default) the element the character fights it with, else the first of
-- the auto list it has a device of; `auto` that first; or an element. How VTank refills a device's
-- charges (PetRefillCount-Idle, -Normal) is not published, so it is not carried.

local S = require("settings")
local monsters = require("monsters")
local spells = require("spells")

local P = {}

-- The macro (set by the engine).
P.E = nil

-- The property numbers a device's appraisal tells: the mastery it needs, the skill and level of
-- it, and its icon effects (its element).
local MASTERY, NEEDS_SKILL_LEVEL, EFFECTS = 362, 367, 0x0D000010
-- The character's own mastery.
local PLAYER_MASTERY = 362
-- The elements, by a device's effect bits.
local ELEMENT_BITS = { fire = 0x20, lightning = 0x40, cold = 0x80, acid = 0x100, blunt = 0x200, slash = 0x400,
	pierce = 0x800, nether = 0x1000 }

-- How long after a summon (or a try) before another is tried, seconds.
-- (A pet that came out is seen at once; none after a few seconds, and the next essence is used: the first one may only
-- have put a show pet away.)
local AGAIN, AFTER_FAILURE = 4, 30
-- After "You have used this item too recently" (the essence's cooldown): tried again this much later, and again, till
-- the cooldown is over; the essence isn't written off for it.
local TOO_SOON = 15
-- (BigBrother, 26 Dec) An essence cooling down is passed over for this long, and the next essence you carry is used
-- at once: each essence has its own cooldown (another from a side pack worked by hand while the first was waited on).
-- (27 Dec 23:35: "BB is not summoning them as soon as they are off cooldown". 60 s was longer than the cooldown: the
-- game's own count of it is used, else 45 s from the last use.)
local COOLDOWN = 45
P.cooling, P.used_at = {}, {}
local function cooling(it)
	local left = tonumber(it.cooldown)
	return left ~= nil and left > 0 or os.clock() < (P.cooling[it.id] or 0)
end
local tried_at, wait = nil, 0
-- What the game said after the last summon: "Couldn't spawn <pet>" (no room in front of you: a wall), "too recently".
local said = nil
-- The last summon that couldn't spawn (the character faced a wall): the next one faces the monster, else turns away.
local blocked = false

function P.forget()
	tried_at, wait, said, blocked = nil, 0, nil, false
end

-- The game's lines (ACE's transient strings come to the chat): a summon that couldn't spawn, an essence on cooldown,
-- a pet already out.
function P.heard(text)
	text = tostring(text or "")
	if string.find(text, "Couldn't spawn ", 1, true) == 1 then
		said = "blocked"
	elseif string.find(text, "used this item too recently", 1, true) then
		said = "too soon"
	elseif string.find(text, " is already active", 1, true) then
		said = "active"
	end
end

-- The pet range, metres.
function P.range()
	if S.get("PetRangeMode") == 1 then
		return S.metres("PetCustomRange")
	end
	return S.metres("AttackDistance")
end

-- A device's element, from its effects, or nil.
function P.element(it)
	local fx = it:int(EFFECTS) or 0
	for name, bit in pairs(ELEMENT_BITS) do
		if bit32.band(fx, bit) ~= 0 then
			return name
		end
	end
	return nil
end

-- Whether an item is a summoning device (an essence) whose pet fights. (27 Dec 13:15 and 22:32: with no better one at
-- hand the "Rare Mattekar Essence" was used, a pet for show. It never leaves by itself, "a pet of yours is out", and
-- nothing was summoned from then on.) One the Pets setting names is used whatever it is.
local function is_device(it)
	local n = string.lower(it.name or "")
	if it.wielder ~= nil or string.find(n, "essence", 1, true) == nil then
		return false
	elseif #S.list("Pets") > 0 then
		return S.listed("Pets", it.name)
	end
	return P.fights(n)
end

-- The masteries by number (property 362), and the creatures of each one's essences, by name.
P.MASTERY_IDS = { Primalist = 1, Necromancer = 2, Naturalist = 3 }
P.CREATURES = {
	[1] = { "elemental", "child", "wisp", "knight", "k'nath" },
	[2] = { "zombie", "spectre", "skeleton", "maiden" },
	[3] = { "grievver", "moar", "phyntos" },
}

-- The character's mastery as a number: the PetMastery setting's (what Big Brother was told), else the
-- game's, else nil.
function P.my_mastery()
	local set = P.MASTERY_IDS[tostring(S.get("PetMastery") or "")]
	if set ~= nil then
		return set
	end
	local ok, n = pcall(game.player_int, PLAYER_MASTERY)
	n = ok and tonumber(n) or nil
	if n ~= nil and P.CREATURES[n] ~= nil then
		return n
	end
	return nil
end

-- The mastery an essence's name says (golems, anyone's: nil).
function P.mastery_by_name(name)
	name = string.lower(name or "")
	for id, words in pairs(P.CREATURES) do
		for _, w in __acx.ipairs(words) do
			if string.find(name, w, 1, true) ~= nil then
				return id
			end
		end
	end
	return nil
end

-- Whether a pet or an essence of this name fights: a summoner's creature, a golem, or an essence with a level. Pets for
-- show have none of these.
P.known_fighter = {}
function P.fights(name)
	name = string.lower(name or "")
	return P.known_fighter[name] == true or P.mastery_by_name(name) ~= nil or string.find(name, "golem", 1, true) ~= nil
		or string.find(name, "essence %(%d+%)") ~= nil
end

-- An essence's level: the number in its name; those with none ("Charred Zombie Essence") are the 200s.
function P.level(it)
	return tonumber(string.match(it.name or "", "%((%d+)%)")) or 200
end

-- Devices that failed to summon (the game said no) three times, by id: not tried again this session.
P.refused, P.fails = {}, {}

-- The character's summoning skill, or nil.
local function summoning()
	for _, sk in __acx.ipairs(__acx.skills() or {}) do
		if sk.name == "Summoning" then
			return sk.current, sk.training
		end
	end
	return nil
end

-- The devices the character may summon from now: of its mastery (by the device's appraisal, and by
-- its name), its skill enough, with charges left, not refused before. Each is appraised once.
function P.devices(all)
	-- (`all`: those cooling down too.)
	local out = {}
	local mine = P.my_mastery()
	local skill = summoning()
	for _, it in __acx.ipairs(__acx.items()) do
		if is_device(it) and not P.refused[it.id] and (all or not cooling(it)) then
			local by_name = P.mastery_by_name(it.name)
			if mine == nil or by_name == nil or by_name == mine then
				if not it.appraised then
					__acx.pawait(act.appraise(it.id))
				end
				local needs = tonumber(it:int(MASTERY))
				local level = it:int(NEEDS_SKILL_LEVEL)
				local charged = it.uses == nil or it.uses > 0
				if charged and (needs == nil or needs == 0 or mine == nil or needs == mine)
					and (level == nil or skill == nil or skill >= level) then
					table.insert(out, it)
				end
			end
		end
	end
	return out
end

-- Whether a pet of the character's is out ("<name>'s ..." near it).
function P.pet_out()
	local me = game.player.name
	if me == nil then
		return false
	end
	local prefix = string.lower(me .. "'s ")
	for _, o in __acx.ipairs(__acx.find({ within = 60 })) do
		if string.sub(string.lower(o.name or ""), 1, #prefix) == prefix and o.class ~= "Corpse" then
			-- (One for show doesn't count: an essence's use puts it away.)
			if P.fights(o.name) then
				return true
			end
			P.show = string.lower(o.name)
		end
	end
	return false
end

-- The monsters in pet range that their rows summon for, the highest priority first: each { o, row }.
-- Only monsters in sight: one behind a wall (Tank, standing its ground, never fights it) was summoned for over and
-- over, the pet unable to come out or to reach it. (A look along a line is costly: a few nearest only.)
local SIGHT_LOOKS = 6
function P.targets(meta_state)
	local out, looks = {}, 0
	local E = P.E
	for _, o in __acx.ipairs(__acx.find({ monster = true, within = P.range(), sort = "distance" })) do
		local row = monsters.match(o, meta_state)
		if (row.priority or 1) >= 0 and (row.petdmg or "pauto") ~= "none" and looks < SIGHT_LOOKS then
			looks = looks + 1
			if E == nil or E.in_sight == nil or E.in_sight(o) then
				table.insert(out, { o = o, row = row })
			end
		end
	end
	table.sort(out, function(a, b)
		return (a.row.priority or 1) > (b.row.priority or 1)
	end)
	return out
end

-- The device to summon for a monster's row: its PetDmg's element (pauto: the element the
-- character fights it with), else the first of the auto list a device has.
-- (2 Jan 05:57: "see why BB is not summoning lightening pets even though I have them and even though I have it selected". The
-- Pet element picked in Big Brother was only kept for RynthAI; Tank was never told, and a void mage, whose own element no
-- essence has, got the first of the auto list every time: fire.)
-- A server's own creatures, which no table has: what they're weakest to.
P.WEAKEST = { ["hell bovine"] = "lightning" }
local TYPES = { "slash", "pierce", "blunt", "cold", "fire", "acid", "lightning", "nether" }
-- The element picked, or nil for auto.
function P.element_set()
	local e = string.lower(tostring(S.get("PetElement") or "auto"))
	e = e == "bludgeon" and "blunt" or e
	return ELEMENT_BITS[e] ~= nil and e or nil
end
-- Of the elements carried (`by`), the one that gets the most through to monster `o`, or nil: not known.
function P.weakest(o, by)
	if o == nil then
		return nil
	end
	local own = P.WEAKEST[string.lower(tostring(o.name or ""))]
	if own ~= nil then
		return by[own] ~= nil and own or nil
	end
	local ok, shares = pcall(function() return __acx.weakness(o) end)
	local best, most = nil, -1
	for i, e in __acx.ipairs(TYPES) do
		local v = ok and type(shares) == "table" and tonumber(shares[i]) or nil
		if v ~= nil and by[e] ~= nil and v > most then
			best, most = e, v
		end
	end
	return best
end
function P.choose(devices, row, damage, o)
	local by = {}
	-- Of an element, the highest level; of those, the one with the fewest charges left, so one is used up at a time.
	local best = nil
	local function better(a, b)
		if b == nil then
			return true
		end
		local la, lb = P.level(a), P.level(b)
		return la > lb or la == lb and (a.uses or 1e9) < (b.uses or 1e9)
	end
	for _, it in __acx.ipairs(devices) do
		local e = P.element(it) or "none"
		if better(it, by[e]) then
			by[e] = it
		end
		if better(it, best) then
			best = it
		end
	end
	local want = row.petdmg or "pauto"
	-- (A monster's own row first, then the element picked for all, then what it's weakest to.)
	if want == "pauto" or want == "auto" then
		local set = P.element_set()
		if set ~= nil and by[set] ~= nil then
			return by[set], set
		end
		local weak = P.weakest(o, by)
		if weak ~= nil then
			return by[weak], weak
		end
	end
	if want == "pauto" then
		if damage ~= nil and by[damage] ~= nil then
			return by[damage], damage
		end
		want = "auto"
	end
	if want == "auto" then
		for _, t in __acx.ipairs(spells.auto_order()) do
			if by[t] ~= nil then
				return by[t], t
			end
		end
		return best, best and P.element(best)
	end
	if by[want] ~= nil then
		return by[want], want
	end
	-- None of the element the row asks for: the next best, not no pet at all. (27 Dec 23:35.)
	return P.choose(devices, { petdmg = "auto" }, damage, o)
end

-- Why no pet would be summoned now, or nil and the device and element that would be (`damage`, the
-- element the macro fights the first monster with). VTank's /vt testpet.
function P.test(meta_state, damage_of)
	if not S.get("SummonPets") then
		return "SummonPets is off"
	end
	if P.pet_out() then
		return "a pet of yours is out"
	end
	local targets = P.targets(meta_state)
	if #targets < math.max(1, S.get("PetMonsterDensity")) then
		return string.format("%d monsters to summon for within %d m, %d wanted", #targets, math.floor(P.range()),
			S.get("PetMonsterDensity"))
	end
	local devices = P.devices()
	if #devices == 0 then
		return "no summoning device of your mastery, with charges, that your skill uses"
	end
	local first = targets[1]
	-- The element picked, all of it cooling down: waited for, not another element instead. (None of it you can use: the next best.)
	local set, own = P.element_set(), first.row.petdmg or "pauto"
	if set ~= nil and (own == "pauto" or own == "auto") then
		local ready, later = false, false
		for _, d in __acx.ipairs(devices) do
			ready = ready or P.element(d) == set
		end
		if not ready then
			for _, d in __acx.ipairs(P.devices(true)) do
				later = later or P.element(d) == set
			end
			if later then
				return "every " .. set .. " essence you can use is cooling down"
			end
		end
	end
	local it, element = P.choose(devices, first.row, damage_of and damage_of(first.o, first.row) or nil, first.o)
	if it == nil then
		return "no device of the element " .. tostring(first.row.petdmg) .. " for " .. tostring(first.o.name)
	end
	return nil, it, element, first.o
end

-- Turns to face the monster (or, `away`, the other way) before a summon.
local function face(monster, away)
	if nav == nil or nav.face == nil or monster == nil or P.E == nil or P.E.global_of == nil then
		return
	end
	local ax, ay = P.E.global_of(game.player.position)
	local bx, by = P.E.global_of(monster.position)
	if ax == nil or bx == nil then
		return
	end
	local b = math.deg(math.atan2(bx - ax, by - ay)) % 360
	if away then
		b = (b + 180) % 360
	end
	pcall(function() __acx.pawait(nav.face(b)) end)
end

-- One summon, when one is wanted. Answers true when it used a device.
function P.step(meta_state, damage_of)
	if not S.get("SummonPets") or os.clock() < wait then
		return false
	end
	if tried_at ~= nil and os.clock() - tried_at < AGAIN then
		return false
	end
	local E = P.E
	local why, it, element, monster = P.test(meta_state, damage_of)
	if why ~= nil then
		return false
	end
	tried_at = os.clock()
	E.set_state("Summoning")
	-- The pet comes out in front of you: facing the monster (open ground, where the fight is), not the wall the
	-- character may stand at; after a summon that couldn't spawn even so, turned the other way round.
	face(monster, blocked)
	said = nil
	local ok, err = __acx.pawait(act.use(it.id))
	-- The game's answer comes as a line just after the use.
	if __acx.sleep ~= nil then
		__acx.sleep(600)
	end
	if said == "too soon" or string.find(tostring(err), "too recently", 1, true) then
		-- Another essence next (each cools down on its own); this one again once it has.
		local since = os.clock() - (P.used_at[it.id] or -1000)
		P.cooling[it.id] = os.clock() + (since < COOLDOWN and math.max(3, COOLDOWN - since + 1) or 15)
		E.note("summoning from %s: the essence is still cooling down; another essence next", it.name)
		tried_at = nil
		wait = os.clock() + 1
	elseif said == "blocked" then
		blocked = true
		E.note("summoning from %s: no room for the pet in front of you (a wall); turning round for the next one", it.name)
		wait = os.clock() + TOO_SOON
	elseif said == "active" then
		-- (The one out is a fighter by a name not known: known from now on.)
		if P.show ~= nil then
			P.known_fighter[P.show] = true
		end
		E.note("summoning from %s: a pet of yours is already out", it.name)
		wait = os.clock() + AFTER_FAILURE
	elseif ok then
		blocked = false
		P.used_at[it.id], P.fails[it.id] = os.clock(), nil
		E.note("summoning from %s (%s) for %s", it.name, tostring(element), monster.name)
		E.tally.summons = (E.tally.summons or 0) + 1
	else
		E.note("summoning from %s (%s) for %s: %s", it.name, tostring(element), monster.name, tostring(err))
		-- (Being busy a moment is no fault of the essence's: another next, and this one again later.)
		P.fails[it.id] = (P.fails[it.id] or 0) + 1
		P.refused[it.id] = P.fails[it.id] >= 3 or nil
		P.cooling[it.id] = os.clock() + AFTER_FAILURE
		wait = os.clock() + 3
	end
	return true
end

return P
