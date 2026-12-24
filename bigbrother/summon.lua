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
SU.EVERY, SU.AGAIN, SU.TOO_SOON, SU.AFTER_FAILURE = 2, 10, 15, 30
-- How many of the nearest monsters are looked at for sight (a look along a line costs).
local SIGHT_LOOKS = 6
-- Properties an essence's appraisal tells: the mastery it needs, the Summoning level it needs.
local MASTERY, NEEDS_LEVEL = 362, 367
SU.MASTERY_IDS = { Primalist = 1, Necromancer = 2, Naturalist = 3 }

local tried_at, wait_until, said, blocked = -100, 0, nil, false
SU.refused = {}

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

local function value(name, default)
	local ok, T = pcall(require, "tank")
	local v = ok and type(T.values) == "table" and T.values[name] or nil
	if v == nil then
		return default
	end
	return v
end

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

-- Whether a pet of yours is out ("Madoshi's ...").
function SU.pet_out()
	local me = game.player.name
	if me == nil then
		return false
	end
	local prefix = string.lower(me .. "'s ")
	local ok, list = pcall(function() return game.world:find({ within = 60 }) end)
	for _, o in ipairs(ok and list or {}) do
		if string.sub(string.lower(o.name or ""), 1, #prefix) == prefix and o.class ~= "Corpse" then
			return true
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
function SU.devices()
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
	local out = {}
	for _, it in ipairs(game.inventory.items() or {}) do
		local name = it.name or ""
		if it.wielder == nil and not SU.refused[it.id] and of_mastery(name) then
			local okn, needs = pcall(function() return it:int(MASTERY) end)
			local okl, level = pcall(function() return it:int(NEEDS_LEVEL) end)
			needs, level = okn and tonumber(needs) or nil, okl and tonumber(level) or nil
			local charged = it.uses == nil or it.uses > 0
			if charged and (needs == nil or needs == 0 or want == nil or needs == want)
				and (level == nil or skill == nil or skill >= level) then
				out[#out + 1] = { it = it, n = tonumber(string.match(name, "%((%d+)%)")) or 0 }
			end
		end
	end
	table.sort(out, function(a, b) return a.n > b.n end)
	local devices = {}
	for i, d in ipairs(out) do
		devices[i] = d.it
	end
	if #devices == 0 then
		return devices, "no essence of your mastery, with charges, that your Summoning skill uses"
	end
	return devices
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
	local targets = SU.targets()
	if #targets < math.max(1, tonumber(value("PetMonsterDensity", 1)) or 1) then
		return false
	end
	local devices, why = SU.devices()
	if #devices == 0 then
		if why ~= nil and SU.said_why ~= why then
			SU.said_why = why
			C.say("Summoning: %s.", why)
		end
		wait_until = os.clock() + SU.AFTER_FAILURE
		return false
	end
	SU.said_why = nil
	local it, monster = devices[1], targets[1]
	tried_at = os.clock()
	face(monster, blocked)
	said = nil
	local ok, err = pawait(act.use(it.id))
	task.sleep(600)
	if said == "too soon" or string.find(tostring(err), "too recently", 1, true) then
		wait_until = os.clock() + SU.TOO_SOON
	elseif said == "blocked" then
		blocked = true
		wait_until = os.clock() + SU.TOO_SOON
	elseif said == "active" then
		wait_until = os.clock() + SU.AFTER_FAILURE
	elseif ok then
		blocked = false
		C.info("Summoning: %s for %s.", it.name, tostring(monster.name or "a monster"))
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
	for i = 1, math.min(3, #devices) do
		names[i] = tostring(devices[i].name)
	end
	return string.format("Summons now: %s (RynthAI hunting and Summon pets on). Mastery picked: %s, read as %s. Pet out: %s. "
		.. "Pet range %.0f m, %d monster(s) in it (needs %s). Essences: %s.",
		tostring(SU.wanted()), tostring(X.summon_choice()), tostring(X.mastery_of(X.summon_choice())), tostring(SU.pet_out()),
		SU.range(), #SU.targets(), tostring(value("PetMonsterDensity", 1)),
		#devices > 0 and table.concat(names, ", ") or tostring(why))
end

C.spawn("summon", function()
	while true do
		task.sleep(SU.EVERY * 1000)
		C.breathe(1)
		pcall(SU.step)
	end
end)

return SU
