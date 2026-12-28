__acx = __acx or require("acx")   -- ACX: the time-budget layer every call below goes through (acx.lua)
-- Getting health, stamina and mana back, and keeping worn items' mana up, as VTank does.
--
-- VTank checks a list of ways in order and uses the first it can, the list chosen by the vital and
-- the stance (its FAQ, "What are Virindi Tank's priorities for which type of recharge to use?"):
--
--   health, magic stance:   under 15%: stamina to health, mana to health, heal self, a health
--                           food; then a kit (UseKitsInMagicMode), stamina to health, mana to
--                           health, heal self, a health food
--   health, other stances:  under 15%: a health food; then a kit, a health food, stamina to
--                           health, heal self
--   stamina or mana, magic: a kit of that vital (UseKitsInMagicMode), a food of that vital, the
--                           spell (Stamina to Mana Self, or Revitalize Self for stamina)
--   stamina or mana, other: a kit of that vital, a food of that vital, the spell
--
-- Kits, foods and potions are those the Consumables setting names (empty: any the pack holds). A
-- food's vital is the one its spell restores, read from an appraisal (else from its name). Stamina
-- to Health and Mana to Health are weighed against a heal (and the restam or the mana each costs to
-- get back), as VTank weighs them, and cast when they beat it by StaminaToHealthMultiplier or
-- ManaToHealthMultiplier. With GoToPeaceModeToUseKits a kit is used in peace mode. After switching to magic stance for a
-- restoring spell, the marks are raised by RechargeBoostAmount points for RechargeBoostTimeSeconds
-- (VTank's recharge boost: its options say it then prefers to recharge), until the next spell of
-- another kind with ClearLevelBoostFlagOnCast. A caster's own spell (the Casting Stein's Stamina
-- to Mana, any "X to Y" spell built into a wand) is a restoring spell too, checked with the
-- character's own of its kind and used before them (VTank's FAQ: wand spells are "treated as normal
-- recharge spells and checked along with them"): the caster magic stance takes up, used on the
-- character where it is held, its spell cast. Mana stones and charges refill the worn items under
-- RefillWornMana-Item-ManaPercent, used on the character; empty stones are filled from looted
-- items the loot profile does not keep.

local S = require("settings")
local spells = require("spells")

local R = {}

-- The spell for each vital, and the two transfers to health VTank weighs against a heal.
R.SPELLS = { health = "Heal Self", stamina = "Revitalize Self", mana = "Stamina to Mana Self" }
R.S2H, R.M2H = "Stamina to Health Self", "Mana to Health Self"
spells.want({ R.SPELLS.health, R.SPELLS.stamina, R.SPELLS.mana, R.S2H, R.M2H })

-- Int properties an appraisal tells of an item's mana.
local CUR_MANA, MAX_MANA = 107, 108
-- An item's own spell, as its description tells it.
local OWN_SPELL = 0x0D000008

-- The spell families a caster's own spell may be of, at each step of the lists that casts one: the
-- transfers to health, and the spell of each vital.
local WAND_FAMILIES = {
	s2h = { ["stamina to health self"] = true },
	m2h = { ["mana to health self"] = true },
	health = { ["heal self"] = true },
	stamina = { ["revitalize self"] = true, ["mana to stamina self"] = true },
	mana = { ["stamina to mana self"] = true },
}

-- The caster magic stance takes up (as the combat library's ready_magic chooses it): the one held
-- when CasterWeapon names none or names it, else the one CasterWeapon names, else the first in the
-- pack; or nil.
local function stance_caster()
	local me = game.player.id
	local want = string.lower(S.get("CasterWeapon") or "")
	local first = nil
	local picked = tonumber(S.get("BBCasterId")) or 0
	for _, it in __acx.ipairs(__acx.items()) do
		-- (BigBrother: the very one picked, of several by one name.)
		if it.class == "WandStaffOrb" and picked ~= 0 and it.id == picked and want ~= "" and string.lower(it.name or "") == want then
			return it
		end
	end
	for _, it in __acx.ipairs(__acx.items()) do
		if it.class == "WandStaffOrb" then
			local named = want == "" or string.lower(it.name or "") == want
			if it.wielder == me and named then
				return it
			end
			if first == nil and named then
				first = it
			end
		end
	end
	return first
end

-- A caster's magic works for a character whose Arcane Lore is at least the caster's difficulty
-- (its appraisal tells it); one whose spell did nothing is left a while.
local ITEM_DIFFICULTY = 109
local wand_difficulty, wand_rest = {}, {}
local WAND_REST = 120

local function arcane_lore()
	for _, sk in __acx.ipairs(__acx.skills() or {}) do
		if sk.name == "Arcane Lore" then
			return sk.current
		end
	end
	return nil
end

-- Whether the character can use `it`'s own spell now.
local function wand_usable(it)
	if (wand_rest[it.id] or 0) > os.clock() then
		return false
	end
	local d = wand_difficulty[it.id]
	if d == nil then
		local ok, a = __acx.pawait(act.appraise(it.id))
		d = ok and a and a.ints and a.ints[ITEM_DIFFICULTY] or 0
		wand_difficulty[it.id] = d
	end
	local lore = arcane_lore()
	return d == 0 or lore == nil or lore >= d
end

-- The caster whose own spell serves step `kind` (s2h, m2h) or the spell of `vital`, and its spell,
-- or nil.
local function wand_for(kind, vital)
	local families = WAND_FAMILIES[kind == "spell" and vital or kind]
	local it = families and stance_caster()
	local id = it and it:int(OWN_SPELL)
	local sp = id and id > 0 and magic.spell(id) or nil
	if sp ~= nil and families[string.lower(spells.family(sp.name))] and wand_usable(it) then
		return it, sp
	end
	return nil
end
R.wand_for = wand_for

local function consumable(name)
	local list = S.get("Consumables") or ""
	if not string.find(list, "%S") then
		return true
	end
	local want = string.lower(name or "")
	for part in string.gmatch(list, "[^,]+") do
		if string.lower(string.match(part, "^%s*(.-)%s*$")) == want then
			return true
		end
	end
	return false
end

R.consumable = consumable

-- A kit's vital, by its name (kits name what they restore).
local function kit_vital(name)
	local n = string.lower(name or "")
	if string.find(n, "stamina", 1, true) then
		return "stamina"
	elseif string.find(n, "mana", 1, true) then
		return "mana"
	end
	return "health"
end

-- The recharge boost: until when it lasts (nil: none).
R.boost_until = nil

-- Whether the recharge boost lasts.
function R.boosted()
	return R.boost_until ~= nil and os.clock() < R.boost_until
end

-- A spell of another kind than a restoring one was cast: with ClearLevelBoostFlagOnCast, the boost
-- ends.
function R.other_cast()
	if S.get("ClearLevelBoostFlagOnCast") then
		R.boost_until = nil
	end
end

-- Whether `vital` is under the mark the setting `setting` names (a percent of its maximum), the
-- mark raised by RechargeBoostAmount points while the boost lasts (a full vital is never low).
-- (BigBrother) Health of the last few seconds, as { at, percent }: a heal chosen while health crashes is chosen
-- for where health will be when it lands, not where it was when it was picked.
R.seen = {}
function R.note_health()
	local h = game.player.health
	if h == nil or (h.max or 0) <= 0 or h.current == nil then
		return
	end
	local now = os.clock()
	local last = R.seen[#R.seen]
	if last == nil or now - last[1] >= 0.25 then
		R.seen[#R.seen + 1] = { now, h.current / h.max * 100 }
	end
	while #R.seen > 0 and now - R.seen[1][1] > 3 do
		table.remove(R.seen, 1)
	end
end
-- Health percent, and where it is headed `ahead` seconds on at the fall of the last 3 seconds (never higher).
function R.health_pct(ahead)
	local h = game.player.health
	if h == nil or (h.max or 0) <= 0 or h.current == nil then
		return nil, nil
	end
	local pct = h.current / h.max * 100
	local first = R.seen[1]
	local headed = pct
	if first ~= nil and os.clock() - first[1] >= 0.5 and first[2] > pct then
		headed = pct - (first[2] - pct) / (os.clock() - first[1]) * (ahead or 2)
	end
	return pct, headed
end

function R.low(vital, setting)
	if vital == "health" then
		R.note_health()
	end
	local v = game.player[vital]
	if v == nil or v.max == nil or v.max == 0 or v.current == nil then
		return false
	end
	local mark = v.max * S.share(setting)
	if R.boosted() then
		mark = math.min(mark + S.get("RechargeBoostAmount"), v.max)
	end
	-- (BigBrother) Health crashing: healed for where it's headed in a second and a half, not where it is. In a log
	-- a debuff was begun at 87% and health was 17% before the next heal could land.
	if vital == "health" then
		local _, headed = R.health_pct(1.5)
		if headed ~= nil and headed / 100 * v.max < mark then
			return true
		end
	end
	return v.current < mark
end

-- The vital a text names, or nil.
local function vital_in(text)
	local n = string.lower(text or "")
	if string.find(n, "mana", 1, true) then
		return "mana"
	elseif string.find(n, "stamina", 1, true) or string.find(n, "revitaliz", 1, true) then
		return "stamina"
	elseif string.find(n, "heal", 1, true) or string.find(n, "health", 1, true) then
		return "health"
	end
	return nil
end

-- Foods by name: the vital each restores (false: none of the three), from an appraisal.
local food_vitals = {}

local function food_vital(item)
	local known = food_vitals[item.name]
	if known ~= nil then
		return known or nil
	end
	local ok, a = __acx.pawait(act.appraise(item.id))
	local v = nil
	if ok and a ~= nil then
		for _, id in __acx.ipairs(a.spells or {}) do
			local sp = magic.spell(id)
			v = sp and vital_in(sp.name)
			if v ~= nil then
				break
			end
		end
	end
	v = v or vital_in(item.name)
	food_vitals[item.name] = v or false
	return v
end

function R.forget()
	food_vitals = {}
end

-- Kits by name: { boost, uses } from an appraisal (the kit's bonus to the skill, its uses left).
local kit_facts = {}
local BOOST, USES = 90, 92

local function facts(it)
	local f = kit_facts[it.id]
	if f == nil then
		local ok, a = __acx.pawait(act.appraise(it.id))
		local ints = ok and a and a.ints or {}
		f = { boost = ints[BOOST] or 0, uses = ints[USES] or 0 }
		kit_facts[it.id] = f
	end
	return f
end

-- A heal with a kit lands, as the game rolls it: the healing skill and the kit's bonus (half as
-- much again when specialised, a tenth when trained) against twice the health missing (a tenth
-- more in a combat stance), on the usual skill curve.
function R.kit_chance(boost)
	local h = game.player.health
	local skill, spec = nil, false
	for _, sk in __acx.ipairs(__acx.skills() or {}) do
		if sk.name == "Healing" then
			skill, spec = sk.current, sk.training == "specialized"
		end
	end
	if h == nil or h.max == nil or skill == nil then
		return 1
	end
	local effective = math.floor((skill + (boost or 0)) * (spec and 1.5 or 1.1) + 0.5)
	local combat_mod = (game.player.combat_mode or 1) == 1 and 1.0 or 1.1
	local difficulty = math.floor((h.max - h.current) * 2 * combat_mod + 0.5)
	return 1 - 1 / (1 + math.exp(0.03 * (effective - difficulty)))
end

-- The kit of `vital` to use: as VTank chooses, of those likely enough to succeed
-- (MinimumHealKitSuccessChance, for health) the one with the highest bonus, and of equals the one
-- with the fewest uses left.
local function kit(vital)
	-- The server refuses a kit to a character without the Healing skill (0x04FC), every time.
	local skills = __acx.skills() or {}
	if #skills > 0 then
		local trained = false
		for _, sk in __acx.ipairs(skills) do
			if sk.name == "Healing" and sk.training ~= "untrained" then
				trained = true
			end
		end
		if not trained then
			return nil
		end
	end
	local best, best_f = nil, nil
	local min = S.share("MinimumHealKitSuccessChance")
	for _, it in __acx.ipairs(__acx.items()) do
		if it.class == "HealingKit" and kit_vital(it.name) == vital and consumable(it.name) then
			local f = facts(it)
			if vital ~= "health" or R.kit_chance(f.boost) >= min then
				if best == nil or f.boost > best_f.boost or (f.boost == best_f.boost and f.uses < best_f.uses) then
					best, best_f = it, f
				end
			end
		end
	end
	return best
end

-- The first food or potion that restores `vital`.
local function food(vital)
	for _, it in __acx.ipairs(__acx.items()) do
		if it.class == "Food" and consumable(it.name) and food_vital(it) == vital then
			return it
		end
	end
	return nil
end

-- The spell for `vital`: for health the HealSpells setting first, else the best Heal Self known.
local function spell(vital)
	if vital == "health" then
		for _, id in __acx.ipairs(S.numbers("HealSpells")) do
			local sp = magic.spell(id)
			if sp ~= nil then
				return { id = id, name = sp.name }
			end
		end
	end
	-- Cast when mana is low, so held to the hunting margin, as VTank holds them.
	local top = S.get("MaxSpellLevel")
	if vital == "health" and (S.get("FastHealBelow") or 0) > 0 then
		-- Near death, a level VI (or lower) heal: quicker to cast than the higher levels. (BigBrother) Judged by
		-- where health is headed over the next 2 seconds (a cast's time) as well as where it is: in a log, a level
		-- 8 heal picked at 80% landed at 45%, with the mark at 50%.
		R.note_health()
		local pct, headed = R.health_pct(2)
		if pct ~= nil and math.min(pct, headed) < S.get("FastHealBelow") then
			top = math.min(top or 6, 6)
		end
	end
	local sp = spells.best(R.SPELLS[vital], top, S.get("SpellDiffExcessThreshold-Hunt"))
	if sp ~= nil and vital == "mana" and not R.trance_worth(sp) then
		return nil
	end
	return sp
end

-- What a restoring spell gives, from its description: the average of "Restores A-B points", or for
-- a transfer the share it drains and the percentage it gives (with any maximum).
local told = {}
local function said(id)
	local t = told[id]
	if t == nil then
		local sp = magic.spell(id)
		local d = string.lower(sp and sp.description or "")
		t = {}
		local a, b = string.match(d, "restores (%d+)%-(%d+) points")
		if a ~= nil then
			t.amount = (tonumber(a) + tonumber(b)) / 2
		end
		local share = string.match(d, "drains (%S+) of")
		local shares = { ["one-half"] = 0.5, ["one-quarter"] = 0.25, ["one-third"] = 1 / 3 }
		t.share = shares[share or ""] or (share and tonumber(string.match(share, "(%d+)%%") or "") or 0) / 100
		t.pct = tonumber(string.match(d, "gives (%d+)%%") or "")
		t.max = tonumber(string.match(d, "maximum of (%d+)") or "")
		t.mana = sp and sp.mana or 0
		told[id] = t
	end
	return t
end

-- (BigBrother) Whether Stamina to Mana is worth casting now: it drains a share of what stamina is left, so with
-- little stamina it gives a few points, less than the spell costs, and mana never climbs. A log showed Meditative
-- Trance cast again and again for 21, 10, 9 ... 4 mana. It must give more than it costs, and at least 5% of
-- the character's mana; otherwise Revitalize or a rest comes first.
function R.trance_worth(sp)
	local st, mn = game.player.stamina, game.player.mana
	if st == nil or st.current == nil or mn == nil or (mn.max or 0) <= 0 then
		return true
	end
	local t = said(sp.id)
	if (t.share or 0) <= 0 or t.pct == nil then
		return true
	end
	local gain = st.current * t.share * t.pct / 100
	if t.max ~= nil then
		gain = math.min(gain, t.max)
	end
	return gain > (t.mana or 0) and gain >= mn.max * 0.05
end

-- Health a mana spends, for a heal spell, and for Stamina to Health and Mana to Health as VTank
-- weighs them: a transfer must beat a heal by its multiplier, counting the restam (Revitalize) it
-- costs to get the stamina back, and for Mana to Health the mana it drains too.
local function per_mana(kind)
	local h = game.player.health
	local st, mn = game.player.stamina, game.player.mana
	if h == nil or st == nil or mn == nil then
		return nil
	end
	local function gain(t, from)
		local g = (from or 0) * (t.share or 0) * (t.pct or 0) / 100
		if t.max ~= nil then
			g = math.min(g, t.max)
		end
		return math.min(g, h.max - h.current)
	end
	if kind == "spell" then
		local s = spell("health")
		local t = s and said(s.id)
		return t and t.amount and (t.mana or 0) > 0 and t.amount / t.mana or nil, s
	end
	local revit = spells.best(R.SPELLS.stamina, S.get("MaxSpellLevel"), S.get("SpellDiffExcessThreshold-Hunt"))
	local rt = revit and said(revit.id)
	if kind == "s2h" then
		local s = spells.best(R.S2H, S.get("MaxSpellLevel"), S.get("SpellDiffExcessThreshold-Hunt"))
		if s == nil then
			return nil
		end
		local t = said(s.id)
		local drained = st.current * (t.share or 0)
		local restam = (rt and rt.amount and rt.amount > 0) and (drained / rt.amount) * (rt.mana or 0) or 0
		local g = gain(t, st.current)
		return g / math.max(1, (t.mana or 0) + restam), s
	end
	local s = spells.best(R.M2H, S.get("MaxSpellLevel"), S.get("SpellDiffExcessThreshold-Hunt"))
	if s == nil then
		return nil
	end
	local t = said(s.id)
	local drained = mn.current * (t.share or 0)
	return gain(t, mn.current) / math.max(1, (t.mana or 0) + drained), s
end

-- A transfer to health, when it beats a heal by its multiplier (StaminaToHealthMultiplier,
-- ManaToHealthMultiplier): the spell, or nil.
local function transfer(kind)
	local heal = per_mana("spell")
	local e, s = per_mana(kind)
	if e == nil or s == nil then
		return nil
	end
	local mult = kind == "s2h" and S.get("StaminaToHealthMultiplier") or S.get("ManaToHealthMultiplier")
	if heal == nil or e >= heal * mult then
		return s
	end
	return nil
end

-- VTank's list for `vital` in `stance` ("magic" or another), `low` when health is under 15%: the
-- ways to try, in order, each { kind = "kit" | "food" | "spell" | "s2h" | "m2h" }.
function R.order(vital, stance, low)
	local magic_stance = stance == "magic"
	local kits_ok = not magic_stance or S.get("UseKitsInMagicMode")
	local out = {}
	local function add(kind)
		table.insert(out, kind)
	end
	-- (BigBrother) StaminaToHealthAbove: with that much stamina (a percent; 0 is off), Stamina to Health comes
	-- first, whatever it gives against a heal: the stamina is there to spend, and the mana is kept.
	if vital == "health" and (S.get("StaminaToHealthAbove") or 0) > 0 then
		local st = game.player.stamina
		if st ~= nil and (st.max or 0) > 0 and st.current ~= nil and st.current / st.max * 100 >= S.get("StaminaToHealthAbove") then
			add("s2h!")
		end
	end
	if vital == "health" then
		if magic_stance then
			if low then
				add("s2h")
				add("m2h")
				add("spell")
				add("food")
			end
			if kits_ok and S.get("UseHealingKits") then
				add("kit")
			end
			add("s2h")
			add("m2h")
			add("spell")
			add("food")
		else
			if low then
				add("food")
			end
			if S.get("UseHealingKits") then
				add("kit")
			end
			add("food")
			add("s2h")
			add("spell")
		end
	else
		if kits_ok then
			add("kit")
		end
		if vital == "stamina" and magic_stance then
			-- In magic stance VTank tries the spell before stamina foods.
			add("spell")
			add("food")
		else
			add("food")
			add("spell")
		end
	end
	return out
end

-- Until when the restoring spells wait, after one the character had too little mana for.
local spell_wait = 0
-- (BigBrother) Each recharge spell's failures in a row.
local fails_in_row = {}

-- The first way `R.order` gives that is at hand: { kind, item | spell }, or nil.
function R.choose(vital, stance, low)
	for _, kind in __acx.ipairs(R.order(vital, stance, low)) do
		if kind == "kit" then
			local it = kit(vital)
			if it ~= nil then
				return { kind = kind, item = it }
			end
		elseif kind == "food" then
			local it = food(vital)
			if it ~= nil then
				return { kind = kind, item = it }
			end
		else
			-- A caster's own spell of the kind first: the caster pays its mana.
			local wand, wand_spell = wand_for(kind == "s2h!" and "s2h" or kind, vital)
			if wand ~= nil then
				return { kind = "wand", item = wand, spell = wand_spell }
			end
			if kind == "s2h!" then
				local sp = os.clock() >= spell_wait and spells.best(R.S2H, S.get("MaxSpellLevel"), S.get("SpellDiffExcessThreshold-Hunt")) or nil
				if sp ~= nil then
					return { kind = "s2h", spell = sp }
				end
			elseif kind == "s2h" or kind == "m2h" then
				local sp = os.clock() >= spell_wait and transfer(kind) or nil
				if sp ~= nil then
					return { kind = kind, spell = sp }
				end
			elseif os.clock() >= spell_wait then
				local sp = spell(vital)
				if sp ~= nil then
					return { kind = kind, spell = sp }
				end
			end
		end
	end
	return nil
end

-- Use one way of getting `vital` back; answers ok, a line for the log (nil when none was at hand).
function R.step(vital, stance, low)
	local way = R.choose(vital, stance, low)
	if way == nil then
		return false, nil
	end
	local ok, why
	if way.kind == "kit" then
		-- With GoToPeaceModeToUseKits, a kit is used in peace mode.
		if S.get("GoToPeaceModeToUseKits") and (game.player.combat_mode or 1) > 1 then
			combat.stop()
			__acx.pawait(combat.set_mode("peace"))
		end
		ok, why = __acx.pawait(act.use_on(way.item.id, game.player.id))
	elseif way.kind == "food" then
		ok, why = __acx.pawait(act.use(way.item.id))
	elseif way.kind == "wand" then
		-- The caster's own spell: in magic stance with it in hand, it is used on the character.
		local was = game.player.combat_mode
		if R.ready ~= nil and not R.ready() then
			return false, string.format("%s: %s: not in magic stance", vital, way.spell.name)
		end
		if was ~= 8 and S.get("RechargeBoostTimeSeconds") > 0 then
			R.boost_until = os.clock() + S.get("RechargeBoostTimeSeconds")
		end
		local before = game.player[vital] and game.player[vital].current or 0
		ok, why = __acx.pawait(act.use_on(way.item.id, game.player.id, { purpose = "heal" }))
		local what = string.format("%s's %s", way.item.name, way.spell.name)
		if ok then
			-- A use the server takes without casting (the caster's magic beyond the character)
			-- gives nothing back: the caster is left a while.
			__acx.sleep(500)
			local now = game.player[vital] and game.player[vital].current or 0
			if now <= before then
				wand_rest[way.item.id] = os.clock() + WAND_REST
				return false, string.format("%s: %s did nothing; left %d s", vital, what, WAND_REST)
			end
		end
		return ok, ok and string.format("%s: %s", vital, what) or string.format("%s: %s: %s", vital, what, tostring(why))
	else
		-- Spells are cast in magic stance; the macro gets into it (R.ready). Switching to it for
		-- the spell starts the recharge boost.
		local was = game.player.combat_mode
		if R.ready ~= nil and not R.ready() then
			return false, string.format("%s: %s: not in magic stance", vital, way.spell.name)
		end
		if was ~= 8 and S.get("RechargeBoostTimeSeconds") > 0 then
			R.boost_until = os.clock() + S.get("RechargeBoostTimeSeconds")
		end
		ok, why = __acx.pawait(magic.cast(way.spell.id, nil, vital == "health" and { purpose = "heal" } or nil))
		-- Too little mana for the spell: the spells wait a while (a kit or a food may serve meanwhile,
		-- or a rest), rather than being tried again and again.
		if not ok and string.find(tostring(why), "0x0401", 1, true) then
			spell_wait = os.clock() + 15
		end
		-- (BigBrother) A stamina or mana spell that keeps failing (fizzling, after a death's vitae say): after three
		-- in a row the spells wait 30 s, and the character rests meanwhile, rather than casting it every 3 s for
		-- minutes, burning components and switching stance each time. Health is never held back.
		if vital ~= "health" then
			if ok then
				fails_in_row[way.spell.id] = nil
			else
				local n = (fails_in_row[way.spell.id] or 0) + 1
				fails_in_row[way.spell.id] = n
				if n >= 3 then
					fails_in_row[way.spell.id] = nil
					spell_wait = os.clock() + 30
					return false, string.format("%s: %s failed %d times in a row (%s): resting 30 s before casting again", vital,
						way.spell.name, n, tostring(why))
				end
			end
		end
	end
	local what = way.item and way.item.name or way.spell.name
	return ok, ok and string.format("%s: %s", vital, what) or string.format("%s: %s: %s", vital, what, tostring(why))
end

-- Whether anything is at hand for `vital`.
function R.can(vital, stance, low)
	return R.choose(vital, stance, low) ~= nil
end

-- Worn items' mana --------------------------------------------------------------------------------

-- Item id -> { cur, max, at } from the last appraisal.
local mana_of = {}
local LOOK_AGAIN = 120

local function mana(it, fresh)
	local m = mana_of[it.id]
	if m ~= nil and not fresh and os.clock() - m.at < LOOK_AGAIN then
		return m
	end
	local ok, a = __acx.pawait(act.appraise(it.id))
	if not ok or a == nil or a.ints == nil then
		return m
	end
	m = { cur = a.ints[CUR_MANA], max = a.ints[MAX_MANA], at = os.clock(), spells = a.spells }
	mana_of[it.id] = m
	return m
end

local function worn()
	local me = game.player.id
	local out = {}
	for _, it in __acx.ipairs(__acx.items()) do
		if it.wielder == me then
			table.insert(out, it)
		end
	end
	return out
end

-- Mana stones and charges in the pack, with what each holds (appraised).
local function stones()
	local out = {}
	for _, it in __acx.ipairs(__acx.items()) do
		if it.class == "ManaStone" and it.wielder == nil then
			table.insert(out, { item = it, mana = mana(it) })
		end
	end
	return out
end

-- (BigBrother, 28 Dec 05:02: "I am missing a good 10-15 of my buffs ... my legendary cantrips".) When a worn item runs
-- out of mana the server ends its spells and marks it off, and a mana stone or charge gives it mana but doesn't turn it
-- on again: only putting it on does. So:
--   it's filled in time: the server says "Your X is low on Mana." about two minutes before, and that's acted on at
--   once, in a fight too (it was looked at only with nothing to fight);
--   and one that did run out is taken off and put back on once it holds mana, one piece at a time.
-- R.urgent: names the server warned of. R.off: item id -> when it was found switched off. R.bare: taken off and not back
-- on yet. R.tried: put back on, and its spells still didn't come (a requirement not met): left alone till it runs dry again.
R.urgent, R.off, R.bare, R.tried = {}, {}, {}, {}
local no_charge_at, room_at, looked_at = nil, nil, nil
local WORN = { Armor = true, Clothing = true, Jewelry = true, Misc = true }

function R.heard(text)
	text = tostring(text or "")
	local name = string.match(text, "^Your (.+) is low on Mana%.?%s*$")
	local dry = string.match(text, "^Your (.+) is out of Mana%.?%s*$")
	if name == nil and dry == nil then
		return
	end
	R.urgent[name or dry] = os.clock()
	for _, it in __acx.ipairs(worn()) do
		if it.name == (name or dry) then
			mana_of[it.id] = nil
			if dry ~= nil then
				R.tried[it.id] = nil
			end
		end
	end
end

-- The worn item lowest on mana under the setting's mark (or one the server warned of), or nil.
function R.worn_needing_mana()
	if not S.get("RefillWornMana") then
		return nil
	end
	local mark = S.share("RefillWornMana-Item-ManaPercent")
	local worst, share = nil, nil
	for _, it in __acx.ipairs(worn()) do
		local m = mana(it)
		if m ~= nil and m.max ~= nil and m.max > 0 and m.cur ~= nil then
			if m.cur <= 0 and WORN[it.class or ""] then
				R.off[it.id], R.tried[it.id] = R.off[it.id] or os.clock(), nil
			end
			local s = m.cur / m.max
			if (s < mark or (R.urgent[it.name or ""] ~= nil and s < 0.9)) and (share == nil or s < share) then
				worst, share = it, s
			end
		end
	end
	return worst, share
end

-- Refill the worn items from a charged stone or a charge: answers ok and a line, or false, nil when
-- none needs it or nothing can fill it. (One use fills every worn item, so all are looked at afresh after it, not
-- another charge spent on each by what they held before.)
function R.refill_worn()
	local item, share = R.worn_needing_mana()
	if item == nil then
		R.urgent = {}
		return false, nil
	end
	for _, s in __acx.ipairs(stones()) do
		if consumable(s.item.name) and s.mana ~= nil and (s.mana.cur or 0) > 0 then
			local ok, why = __acx.pawait(act.use_on(s.item.id, game.player.id))
			if ok then
				mana_of, R.urgent = {}, {}
				return true, string.format("refilled worn mana (%s at %d%%) from %s", item.name, math.floor(share * 100), s.item.name)
			end
			mana_of[item.id] = nil
			mana_of[s.item.id] = nil
			return false, string.format("%s: %s", s.item.name, tostring(why))
		end
	end
	R.urgent = {}
	if no_charge_at == nil or os.clock() - no_charge_at > 600 then
		no_charge_at = os.clock()
		return false, string.format("%s is at %d%% mana, and there's no charged mana stone or mana charge in your packs: its spells end when it runs out", tostring(item.name), math.floor(share * 100))
	end
	return false, nil
end

-- What the character's enchantments cover: by spell, and by category for those that don't run out (an item's). Nil when
-- the host tells of none (just logged in).
local function covered()
	local list = game.player.enchantments
	if type(list) ~= "table" or #list == 0 then
		return nil
	end
	local by_spell, by_kind = {}, {}
	for _, e in __acx.ipairs(list) do
		by_spell[e.spell or 0] = true
		if e.remaining == nil and e.category ~= nil then
			by_kind[e.category] = true
		end
	end
	return by_spell, by_kind
end
-- How many of an item's spells for the wearer (creature and life; an item's banes are on the item) aren't on you.
local function missing_of(m, by_spell, by_kind)
	local n, all = 0, 0
	for _, id in __acx.ipairs(m.spells or {}) do
		if type(id) == "number" and id > 0 and id < 0x80000000 then
			local sp = magic.spell(id)
			if sp ~= nil and (sp.school == "Creature Enchantment" or sp.school == "Life Magic") and sp.beneficial ~= false then
				all = all + 1
				if not by_spell[id] and not (sp.category ~= nil and by_kind[sp.category]) then
					n = n + 1
				end
			end
		end
	end
	return n, all
end
-- Every worn item that holds mana and none of whose spells are on you, noted in R.off; those back on, taken off it.
function R.find_off()
	looked_at = os.clock()
	local by_spell, by_kind = covered()
	if by_spell == nil then
		return
	end
	for _, it in __acx.ipairs(worn()) do
		if WORN[it.class or ""] and not R.tried[it.id] then
			local m = mana(it)
			if m ~= nil and (m.max or 0) > 0 and (m.cur or 0) > 1 then
				local n, all = missing_of(m, by_spell, by_kind)
				if all > 0 then
					R.off[it.id] = n == all and (R.off[it.id] or os.clock()) or nil
				end
			end
		end
	end
end

local function put_on(id, name)
	for _ = 1, 4 do
		local ok = __acx.pawait(items.wield(id))
		if ok then
			R.bare[id] = nil
			return true
		end
		__acx.sleep(800)
	end
	R.bare[id] = { name = name, at = os.clock() }
	return false
end

-- One switched-off item taken off and put back on, or one that didn't go back on tried again. Answers whether anything
-- was done, and a line.
function R.rewear()
	local me = game.player.id
	local by_id = {}
	for _, it in __acx.ipairs(__acx.items()) do
		by_id[it.id] = it
	end
	for id, b in pairs(R.bare) do
		local it = by_id[id]
		if it == nil or it.wielder == me then
			R.bare[id] = nil
		elseif os.clock() - b.at >= 5 then
			b.at = os.clock()
			if put_on(id, b.name) then
				return true, string.format("%s is back on", tostring(b.name))
			end
			return true, string.format("%s didn't go back on yet; trying again", tostring(b.name))
		end
	end
	-- (Never a second piece off while one is still in the pack.)
	if next(R.bare) ~= nil or not S.get("RewearDryItems") then
		return false, nil
	end
	for id in pairs(R.off) do
		local it = by_id[id]
		if it == nil or it.wielder ~= me then
			R.off[id] = nil
		else
			local m = mana(it)
			if m ~= nil and (m.cur or 0) > 1 then
				if (game.inventory.free_slots or 1) < 1 then
					if room_at == nil or os.clock() - room_at > 600 then
						room_at = os.clock()
						return false, string.format("%s has mana again but its spells are off; putting it back on needs one free slot in your main pack", tostring(it.name))
					end
					return false, nil
				end
				local ok, why = __acx.pawait(items.unwield(id))
				if not ok then
					R.off[id], R.tried[id] = nil, true
					return false, string.format("%s has mana again but its spells are off, and it wouldn't come off (%s): take it off and put it on", tostring(it.name), tostring(why))
				end
				R.off[id] = nil
				local on = put_on(id, it.name)
				if not on then
					return true, string.format("%s didn't go back on yet; trying again", tostring(it.name))
				end
				__acx.sleep(1000)
				mana_of[id] = nil
				local by_spell, by_kind = covered()
				local now = mana(it)
				if by_spell ~= nil and now ~= nil then
					local n, all = missing_of(now, by_spell, by_kind)
					if all > 0 and n == all then
						R.tried[id] = true
						return true, string.format("put %s off and on, but its spells didn't come back (a requirement you don't meet just now?)", tostring(it.name))
					end
				end
				return true, string.format("put %s off and back on: its spells had ended when it ran out of mana", tostring(it.name))
			end
		end
	end
	return false, nil
end

-- Whether worn items need seeing to with monsters about: the server warned of one, one is off you, or one has been
-- switched off a minute; or nothing's been looked at yet.
function R.pressing()
	if S.get("RefillWornMana") and next(R.urgent) ~= nil then
		return "mana"
	end
	for _, b in pairs(R.bare) do
		if os.clock() - b.at >= 5 then
			return "wear"
		end
	end
	if S.get("RewearDryItems") then
		if looked_at == nil then
			return "look"
		end
		for id, at in pairs(R.off) do
			if os.clock() - at > 60 and (game.inventory.free_slots or 1) >= 1 and mana_of[id] ~= nil and (mana_of[id].cur or 0) > 1 then
				return "wear"
			end
		end
	end
	return nil
end

-- Mana stones the pack holds: charged and empty.
function R.stone_counts()
	local full, empty = 0, 0
	for _, s in __acx.ipairs(stones()) do
		if s.mana ~= nil and (s.mana.cur or 0) > 0 then
			full = full + 1
		else
			empty = empty + 1
		end
	end
	return full, empty
end

-- Whether a looted mana stone is to be kept (fewer than ManaStoneLootCount held).
function R.wants_stone(item)
	if item.class ~= "ManaStone" or S.get("ManaStoneLootCount") <= 0 or not consumable(item.name) then
		return false
	end
	local full, empty = R.stone_counts()
	return full + empty < S.get("ManaStoneLootCount")
end

-- A looted item the profile does not keep: when it holds ManaTankMinimumMana or more and an empty
-- stone is held, take it and drain it into the stone. Answers a line when it did.
function R.drain_into_stone(item)
	if S.get("ManaStoneLootCount") <= 0 then
		return nil
	end
	local empty_stone = nil
	for _, s in __acx.ipairs(stones()) do
		if consumable(s.item.name) and (s.mana == nil or (s.mana.cur or 0) == 0) then
			empty_stone = s.item
			break
		end
	end
	if empty_stone == nil then
		return nil
	end
	local m = mana(item, true)
	if m == nil or (m.cur or 0) < S.get("ManaTankMinimumMana") then
		return nil
	end
	local took, why = __acx.pawait(items.move(item.id))
	if not took then
		return string.format("could not take %s for its mana: %s", item.name, tostring(why))
	end
	local ok, why2 = __acx.pawait(act.use_on(empty_stone.id, item.id))
	mana_of[empty_stone.id] = nil
	if ok then
		return string.format("drained %s (%d mana) into %s", item.name, m.cur, empty_stone.name)
	end
	return string.format("could not drain %s: %s", item.name, tostring(why2))
end

return R
