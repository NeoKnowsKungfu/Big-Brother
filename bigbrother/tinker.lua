-- The Tinkering Guide: every salvage and what it does, your chance at each tinker by the server's own formula, a
-- plan for a piece you wear, the salvage the plan needs (and loot rules to keep it), and which pieces are worth
-- tinkering. It only advises: a failed tinker destroys the item, so you apply each bag yourself.
--
-- The chance is ACEmulator's (RecipeManager.GetTinkerChance, "thanks to Endy's Tinkering Calculator"):
--     difficulty = floor((mod x 5 + item workmanship x mod x 2 - bag workmanship x w x mod / 5) x attempt)
--     w = 2 when the bag's workmanship is at least the item's, else 1; attempt = the multiplier for the item's next
--     tinker (1, 1.1, 1.3, 1.6, 2, 2.5, 3, 3.5, 4, 4.5 for tinkers 1 to 10); mod = the salvage's own
--     chance = 1 - 1 / (1 + e^(0.03 x (skill + luminance craft augmentations - difficulty)))
--     an imbue: a third of that, + 5% for each Charmed Smith augmentation
-- Conquest allows 20 tinkers; the multipliers past the 10th aren't published, so they're taken on in steps of 0.5
-- (5, 5.5, ... 9.5) and said to be estimates. Salvage from the AC Community Wiki (CC BY-SA); Conquest's imbue rules
-- from its wiki's patch notes.

local C = require("core")
local TK = { changed = true, item = nil, plan = nil, status = "Pick a piece you wear, then Plan It.", stop = 50, bag_w = 10 }

-- Material numbers (MaterialType) and names.
local M = {
	Ceramic = 1, Porcelain = 2, Linen = 4, Satin = 5, Silk = 6, Velvet = 7, Wool = 8, Agate = 10, Amber = 11, Amethyst = 12,
	Aquamarine = 13, Azurite = 14, BlackGarnet = 15, BlackOpal = 16, Bloodstone = 17, Carnelian = 18, Citrine = 19, Diamond = 20,
	Emerald = 21, FireOpal = 22, GreenGarnet = 23, GreenJade = 24, Hematite = 25, ImperialTopaz = 26, Jet = 27, LapisLazuli = 28,
	LavenderJade = 29, Malachite = 30, Moonstone = 31, Onyx = 32, Opal = 33, Peridot = 34, RedGarnet = 35, RedJade = 36,
	RoseQuartz = 37, Ruby = 38, Sapphire = 39, SmokeyQuartz = 40, Sunstone = 41, TigerEye = 42, Tourmaline = 43, Turquoise = 44,
	WhiteJade = 45, WhiteQuartz = 46, WhiteSapphire = 47, YellowGarnet = 48, YellowTopaz = 49, Zircon = 50, Ivory = 51, Leather = 52,
	ArmoredilloHide = 53, GromnieHide = 54, ReedSharkHide = 55, Brass = 57, Bronze = 58, Copper = 59, Gold = 60, Iron = 61,
	Pyreal = 62, Silver = 63, Steel = 64, Alabaster = 66, Granite = 67, Marble = 68, Obsidian = 69, Sandstone = 70, Serpentine = 71,
	Ebony = 73, Mahogany = 74, Oak = 75, Pine = 76, Teak = 77,
}
TK.MATERIAL = M

-- The salvage's own difficulty (RecipeManager.GetMaterialMod): 20 unless named here.
local MOD = {}
for _, n in ipairs({ "Gold", "Oak" }) do MOD[M[n]] = 10 end
for _, n in ipairs({ "Alabaster", "ArmoredilloHide", "Brass", "Bronze", "Ceramic", "Granite", "Linen", "Marble", "Moonstone", "Opal",
	"Pine", "ReedSharkHide", "Velvet", "Wool" }) do MOD[M[n]] = 11 end
for _, n in ipairs({ "Ebony", "GreenGarnet", "Iron", "Mahogany", "Porcelain", "Satin", "Steel", "Teak" }) do MOD[M[n]] = 12 end
for _, n in ipairs({ "Bloodstone", "Carnelian", "Citrine", "Hematite", "LavenderJade", "Malachite", "RedJade", "RoseQuartz" }) do MOD[M[n]] = 25 end
function TK.mod(mat)
	return MOD[mat] or 20
end

-- Every salvage: { mat, name, skill, on, does, imbue ("main", "second", "armor", "jewel"), conquest }.
-- skill: Armor, Weapon, Magic Item or Item Tinkering ("" for none); on: armor, weapon (melee and missile), melee, missile,
-- caster, jewelry, any or trinket.
local A, W, MI, I = "Armor Tinkering", "Weapon Tinkering", "Magic Item Tinkering", "Item Tinkering"
TK.SALVAGE = {
	-- Armor
	{ M.Steel, "Steel", A, "armor", "Armor level +20" },
	{ M.Alabaster, "Alabaster", A, "armor", "Piercing protection +0.2" },
	{ M.Bronze, "Bronze", A, "armor", "Slashing protection +0.2" },
	{ M.Marble, "Marble", A, "armor", "Bludgeoning protection +0.2" },
	{ M.ArmoredilloHide, "Armoredillo Hide", A, "armor", "Acid protection +0.4" },
	{ M.Ceramic, "Ceramic", A, "armor", "Fire protection +0.4" },
	{ M.Wool, "Wool", A, "armor", "Cold protection +0.4" },
	{ M.ReedSharkHide, "Reedshark Hide", A, "armor", "Lightning protection +0.4" },
	{ M.Peridot, "Peridot", A, "armor", "Imbue: Melee Defense +1", "armor" },
	{ M.Zircon, "Zircon", A, "armor", "Imbue: Magic Defense +1", "armor" },
	{ M.YellowTopaz, "Yellow Topaz", A, "armor", "Imbue: Missile Defense +1", "armor" },
	{ M.GreenJade, "Green Jade", "", "armor", "+5 vitality, once a piece; counts as a tinker", "armor", true },
	-- Weapons: the main imbues (one a weapon)
	{ M.RedGarnet, "Red Garnet", W, "weapon", "Imbue: Fire Rending", "main" },
	{ M.Aquamarine, "Aquamarine", W, "weapon", "Imbue: Cold Rending", "main" },
	{ M.Emerald, "Emerald", W, "weapon", "Imbue: Acid Rending", "main" },
	{ M.Jet, "Jet", W, "weapon", "Imbue: Lightning Rending", "main" },
	{ M.ImperialTopaz, "Imperial Topaz", W, "weapon", "Imbue: Slash Rending", "main" },
	{ M.BlackGarnet, "Black Garnet", W, "weapon", "Imbue: Pierce Rending", "main" },
	{ M.WhiteSapphire, "White Sapphire", W, "weapon", "Imbue: Bludgeon Rending", "main" },
	{ M.Sunstone, "Sunstone", MI, "weapon", "Imbue: Armor Rending", "main" },
	{ M.BlackOpal, "Black Opal", MI, "weapon", "Imbue: Critical Strike", "main" },
	{ M.FireOpal, "Fire Opal", MI, "weapon", "Imbue: Crippling Blow", "main" },
	-- Weapons: Conquest's secondary imbues (any or all of them, besides the main one)
	{ M.YellowGarnet, "Yellow Garnet", W, "weapon", "Imbue (secondary): Biting Strike", "second", true },
	{ M.Turquoise, "Turquoise", W, "weapon", "Imbue (secondary): Crushing Blow", "second", true },
	{ M.WhiteQuartz, "White Quartz", W, "weapon", "Imbue (secondary): Cleave, or Arrow Split on a bow", "second", true },
	{ M.Onyx, "Onyx", W, "weapon", "Imbue: Void Rending, a void wand's main imbue (with Biting Strike and Crushing Blow)", "main", true },
	-- Weapons: tinks
	{ M.Iron, "Iron", W, "melee", "Maximum damage +1" },
	{ M.Granite, "Granite", W, "melee", "Variance 20% less (steadier hits)" },
	{ M.Brass, "Brass", W, "weapon", "Melee defense bonus +1%" },
	{ M.Velvet, "Velvet", W, "weapon", "Attack bonus +1%" },
	{ M.Mahogany, "Mahogany", W, "missile", "Damage modifier +4%" },
	{ M.Oak, "Oak", W, "weapon", "Speed: 50 faster" },
	-- Casters
	{ M.GreenGarnet, "Green Garnet", MI, "caster", "Spell damage +1%" },
	{ M.Opal, "Opal", MI, "caster", "Mana conversion bonus +1%" },
	-- Jewelry and magic items: the minor imbues
	{ M.Agate, "Agate", MI, "jewelry", "Imbue: Minor Focus", "jewel" },
	{ M.Bloodstone, "Bloodstone", MI, "jewelry", "Imbue: Minor Endurance", "jewel" },
	{ M.Carnelian, "Carnelian", MI, "jewelry", "Imbue: Minor Strength", "jewel" },
	{ M.LapisLazuli, "Lapis Lazuli", MI, "jewelry", "Imbue: Minor Willpower", "jewel" },
	{ M.RoseQuartz, "Rose Quartz", MI, "jewelry", "Imbue: Minor Quickness", "jewel" },
	{ M.SmokeyQuartz, "Smokey Quartz", MI, "jewelry", "Imbue: Minor Coordination", "jewel" },
	{ M.Citrine, "Citrine", MI, "jewelry", "Imbue: Minor Stamina Gain", "jewel" },
	{ M.LavenderJade, "Lavender Jade", MI, "jewelry", "Imbue: Minor Mana Gain", "jewel" },
	{ M.RedJade, "Red Jade", MI, "jewelry", "Imbue: Minor Health Gain", "jewel" },
	{ M.Azurite, "Azurite", MI, "jewelry", "Imbue: Wizard's Intellect", "jewel" },
	{ M.Hematite, "Hematite", MI, "jewelry", "Imbue: Warrior's Vitality", "jewel" },
	{ M.Malachite, "Malachite", MI, "jewelry", "Imbue: Warrior's Vigor", "jewel" },
	-- Trinkets (Item Tinkering armatures)
	{ M.Amber, "Amber", I, "trinket", "Trinket: stamina +10 / +20 / +30 (Trinkets page)", "jewel" },
	{ M.Diamond, "Diamond", I, "trinket", "Trinket: damage rating +1 / +2 / +3 (Trinkets page)", "jewel" },
	{ M.GromnieHide, "Gromnie Hide", I, "trinket", "Trinket: damage reduction rating +1 / +2 / +3 (Trinkets page)", "jewel" },
	{ M.Pyreal, "Pyreal", I, "trinket", "Trinket: experience +2% / +4% / +6% (Trinkets page)", "jewel" },
	{ M.Ruby, "Ruby", I, "trinket", "Trinket: health +5 / +10 / +15 (Trinkets page)", "jewel" },
	{ M.Sapphire, "Sapphire", I, "trinket", "Trinket: mana +10 / +20 / +30 (Trinkets page)", "jewel" },
	-- Any item
	{ M.Moonstone, "Moonstone", I, "any", "Maximum mana +500" },
	{ M.Linen, "Linen", I, "any", "Burden 25% less" },
	{ M.Gold, "Gold", I, "any", "Value 25% more" },
	{ M.Pine, "Pine", I, "any", "Value 25% less" },
	{ M.Copper, "Copper", I, "any", "Activation: Missile Defense instead of Melee Defense" },
	{ M.Silver, "Silver", I, "any", "Activation: Melee Defense instead of Missile Defense" },
	{ M.Teak, "Teak", I, "any", "Heritage requirement: Aluvian" },
	{ M.Ebony, "Ebony", I, "any", "Heritage requirement: Gharu'ndim" },
	{ M.Porcelain, "Porcelain", I, "any", "Heritage requirement: Sho" },
	{ M.Satin, "Satin", I, "any", "Heritage requirement: Viamontian" },
	{ M.Silk, "Silk", "", "any", "Removes the allegiance rank requirement" },
	{ M.Leather, "Leather", "", "any", "Makes it Retained (can't be sold or salvaged)" },
	{ M.Sandstone, "Sandstone", "", "any", "Removes Retained" },
	{ M.Ivory, "Ivory", "", "any", "Unattunes some quest items" },
	-- No use
	{ M.Amethyst, "Amethyst", "", "none", "No use" },
	{ M.Obsidian, "Obsidian", "", "none", "No use" }, { M.Serpentine, "Serpentine", "", "none", "No use" },
	{ M.TigerEye, "Tiger Eye", "", "none", "No use" }, { M.Tourmaline, "Tourmaline", "", "none", "No use" },
	{ M.WhiteJade, "White Jade", "", "none", "No use" },
}
local BY_MAT, BY_NAME = {}, {}
for _, s in ipairs(TK.SALVAGE) do
	local e = { mat = s[1], name = s[2], skill = s[3], on = s[4], does = s[5], imbue = s[6], conquest = s[7] == true }
	BY_MAT[e.mat] = e
	BY_NAME[string.lower(e.name)] = e
end
TK.BY_MAT, TK.BY_NAME = BY_MAT, BY_NAME
function TK.salvage(name_or_mat)
	return type(name_or_mat) == "number" and BY_MAT[name_or_mat] or BY_NAME[string.lower(tostring(name_or_mat or ""))]
end

-- Trinkets: a material on an Item Tinkering Armature, then that on the trinket. { name, spell, minor, moderate, major }.
-- (The retail wiki's Trinket Imbuing and guide to gearcrafting; the armatures' own words in the game's data. Minor and
-- moderate go as a tinker does, up to 100%; only a major as an imbue, 33% at most and 5% for each Charmed Smith.)
TK.TRINKET = {
	{ "Diamond", "Augmented Damage", "+1 damage rating", "+2", "+3" },
	{ "Gromnie Hide", "Augmented Damage Reduction", "+1 damage reduction rating", "+2", "+3" },
	{ "Ruby", "Augmented Health", "+5 health", "+10", "+15" },
	{ "Amber", "Augmented Stamina", "+10 stamina", "+20", "+30" },
	{ "Sapphire", "Augmented Mana", "+10 mana", "+20", "+30" },
	{ "Pyreal", "Augmented Understanding", "+2% experience", "+4%", "+6%" },
}
TK.TRINKET_RULES = {
	"1. Buy an Item Tinkering Armature. Minor and Moderate: most town shopkeepers. Major: a society stronghold's quartermaster.",
	"2. Use a full bag (100) of the material on it. That prepares the armature and leaves you the bag.",
	"3. Use the same bag on the prepared armature. That uses the bag up.",
	"4. Use the finished armature on the trinket. It has to be a magical one from loot, not a quest trinket.",
	"A trinket takes one Minor, one Moderate and one Major. The same kind twice doesn't add up: only the higher counts, so pick three different ones.",
	"A failure can destroy the trinket. Do the Major first, before you've put anything else into it.",
	"A Major also raises the trinket's spellcraft and the Arcane Lore it asks for by 25.",
	"On Conquest: Urza's Assistant (Marketplace) sells a sealed bag of each of the six for 10 MMDs. No foolproof bag of them is sold.",
	"The rules are the AC Community Wiki's. Conquest's wiki tells of no change to them, but doesn't confirm them either.",
}
-- The chance of one, on a trinket of workmanship `item_w` with nothing done to it yet.
function TK.trinket_chance(name, tier, you, item_w, bag_w)
	return (TK.chance(you[I] or 0, TK.salvage(name).mat, item_w, bag_w, 0, tier == "major", you.lum, you.smith))
end

-- The rules worth knowing, for the reference page.
TK.RULES = {
	"A failed tinker or imbue destroys the item. Big Brother only advises; you apply each bag yourself.",
	"Each tinker takes one full bag (100 units). Conquest allows 20 tinkers an item (retail allowed 10).",
	"Each tinker is harder than the last. A higher-workmanship item is harder to tinker than a lower one.",
	"A bag whose workmanship is at least the item's helps twice as much: use high-workmanship salvage.",
	"Imbues succeed a third as often as a tinker would (at most about 33%, +5% for each Charmed Smith augmentation).",
	"On Conquest every imbue comes as a foolproof bag, which always works. Put them LAST: each imbue counts as a tinker,",
	"  so done first it makes every tinker after it harder. So: 16 tinkers then 4 foolproof imbues (17 and 3 on a void wand).",
	"A weapon or war wand takes all three secondaries (Yellow Garnet: Biting Strike, Turquoise: Crushing Blow, White Quartz:",
	"  Cleave or Arrow Split) plus one main imbue (a rend, Fire Opal's Crippling Blow, Black Opal, Sunstone).",
	"A void wand takes Yellow Garnet and Turquoise, and Onyx (Void Rending) as its main imbue. Mixed gem bags (the triple",
	"  imbue) are wasted on one: void doesn't strike more than once, so the two bought apart cost you only one more tinker.",
	"Sunstone (Armor Rending) does nothing for spells. A rend on a wand works on war spells of its element.",
	"A wand's OD (over damage): its damage bonus vs monsters plus its Spirit Thirst (Major 3, Epic 5, Legendary 7), over",
	"  the best natural roll of +18%. OD7 is the most. Tinker wands of OD5 and up.",
	"Yellow Garnet and Turquoise: the Marketplace's 3rd floor vendor (or players, for MMDs). Onyx: there, or the Colosseum.",
	"Armor on Conquest also takes these, on top of the usual imbues:",
	"  Green Jade: +5 vitality, counts as a tinker. Urza's Assistant 20 MMDs, or foolproof from Urza the Salvager for 250 coins.",
	"  Impen Gem (Thorsten's Tears): no tinker. Spectral Plating Kit (3 Soul-Imbued Steel to Junichiro, Hoshino tent): +20 AL, no tinker.",
	"  Dedication Set Gem (Thorsten's Tears): makes a piece with no set part of the Dedication set, counts as a tinker.",
	"Under clothes: Silver Clasp of Vitality (Gokku), +8 vitality. An amulet: Immortal's Amulet Charm (Urza's Assistant, 150 MMDs),",
	"  +25 vitality, but it can fail and destroy the amulet.",
	"Your skill counts its buffs: cast your tinkering buffs (or a Divine Craftsman's Crystal) before tinkering.",
}

-- The multiplier for the item's next tinker (`done` tinkers so far); estimated past the 10th.
local ATTEMPT = { 1.0, 1.1, 1.3, 1.6, 2.0, 2.5, 3.0, 3.5, 4.0, 4.5 }
function TK.attempt(done)
	local n = (done or 0) + 1
	if n <= #ATTEMPT then
		return ATTEMPT[n], false
	end
	return 4.5 + 0.5 * (n - #ATTEMPT), true
end

-- The difficulty of a tinker.
function TK.difficulty(mat, item_w, bag_w, done)
	local mod = TK.mod(mat)
	local w = (bag_w or 0) >= (item_w or 0) and 2 or 1
	local mult, guessed = TK.attempt(done)
	return math.floor((mod * 5 + (item_w or 0) * mod * 2 - (bag_w or 0) * w * mod / 5) * mult), guessed
end

-- The chance (0 to 1) of a tinker or imbue with `skill` (augmentations: luminance craft points, Charmed Smith count).
function TK.chance(skill, mat, item_w, bag_w, done, imbue, lum, smith)
	local diff, guessed = TK.difficulty(mat, item_w, bag_w, done)
	local s = (skill or 0) + (lum or 0)
	local c = 1.0 - 1.0 / (1.0 + math.exp(0.03 * (s - diff)))
	if imbue then
		c = c / 3 + (smith or 0) * 0.05
	end
	return math.max(0, math.min(1, c)), guessed, diff
end

-- Your tinkering skills (current, with buffs), and the augmentations that count.
function TK.you()
	local out = { [A] = 0, [W] = 0, [MI] = 0, [I] = 0, Salvaging = 0 }
	for _, sk in ipairs(game.player.skills or {}) do
		if sk.name ~= nil and out[sk.name] ~= nil then
			out[sk.name] = (sk.training == "untrained") and 0 or (sk.current or sk.base or 0)
		end
	end
	local augs = game.player.augmentations or {}
	out.lum = tonumber(augs.luminance_skilled_craft) or 0
	out.smith = tonumber(augs.bonus_imbue_chance) or 0
	return out
end

-- An item's facts from its appraisal (ints by number): kind, workmanship, tinkers, imbued.
local KIND = { Armor = "armor", Clothing = "armor", MeleeWeapon = "melee", MissileWeapon = "missile", WandStaffOrb = "caster", Jewelry = "jewelry" }
function TK.facts(it)
	local ints = it.ints or {}
	local n = tonumber(ints[170]) or 1
	local w = tonumber(ints[105])
	local kind = KIND[it.class or ""]
	if kind == "armor" and (tonumber(ints[28]) or 0) <= 0 then
		kind = it.class == "Clothing" and "clothing" or kind
	end
	return { name = it.name or "?", kind = kind, work = w and (w / math.max(1, n)) or nil, done = tonumber(ints[171]) or 0,
		imbued = (tonumber(ints[179]) or 0) ~= 0, al = tonumber(ints[28]), element = tonumber(ints[45]), retained = false,
		od = TK.od and TK.od(it) or nil }
end

-- Whether salvage of `e` goes on an item of `kind`.
local function fits(e, kind)
	if e.on == "any" then
		return kind ~= nil
	elseif e.on == "weapon" then
		return kind == "melee" or kind == "missile" or (kind == "caster" and e.imbue ~= nil)
	end
	return e.on == kind
end
TK.fits = fits

-- The rend for a weapon's damage type (DamageType bits: slash 1, pierce 2, bludgeon 4, cold 8, fire 16, acid 32,
-- electric 64, nether 1024).
local REND_FOR = { [1] = "Imperial Topaz", [2] = "Black Garnet", [4] = "White Sapphire", [8] = "Aquamarine", [16] = "Red Garnet",
	[32] = "Emerald", [64] = "Jet", [1024] = "Onyx" }

-- The imbues sold foolproof (always succeed): on Conquest every imbue in the chart (Bad Magik, December 2026).
local FOOLPROOF = {}
for _, n in ipairs({ "Aquamarine", "BlackGarnet", "BlackOpal", "Emerald", "FireOpal", "ImperialTopaz", "Jet", "Peridot", "RedGarnet",
	"Sunstone", "WhiteSapphire", "YellowTopaz", "Zircon", "YellowGarnet", "Turquoise", "WhiteQuartz", "Onyx" }) do
	FOOLPROOF[M[n]] = true
end
TK.FOOLPROOF = FOOLPROOF

-- A wand's OD ("over damage"): its damage bonus against monsters, plus its Spirit Thirst, over the best natural roll
-- of +18%, one OD a percent. OD7 (+18% and Legendary Spirit Thirst) is the most; OD5 and up is worth tinkering.
-- Only a wand not yet tinkered has one (each Green Garnet adds to the bonus). (Bad Magik, December 2026.)
TK.OD_BASE, TK.OD_WORTH = 18, 5
TK.THIRST = { Minor = 1, Major = 3, Epic = 5, Legendary = 7 }
function TK.thirst(spells)
	local best = 0
	for _, n in ipairs(spells or {}) do
		local lvl = string.match(tostring(n), "^(%a+) Spirit Thirst$")
		best = math.max(best, lvl and TK.THIRST[lvl] or 0)
	end
	return best
end
function TK.od(it)
	if KIND[it.class or ""] ~= "caster" or (tonumber((it.ints or {})[171]) or 0) > 0 then
		return nil
	end
	local m = tonumber((it.floats or {})[152])
	if m == nil or m <= 0 then
		return nil
	end
	return math.floor((m - 1) * 100 + 0.5) + TK.thirst(it.spells) - TK.OD_BASE
end

-- A plan for item `f` (TK.facts) for a character whose defenses are `defense` ({ melee, missile, magic }) and fighting
-- role `role` (magic, melee, missile): each step { n, salvage, why, imbue, chance, guessed, ok, foolproof }.
-- Conquest's way (Bad Magik's chart): tinker first, and put the foolproof imbues last. They can't fail, and each one
-- counts as a tinker, so done first they'd make every tinker after them harder.
--   * armor: Steel, then its imbue (Peridot, Zircon or Yellow Topaz, for your lowest defense);
--   * a void (nether) wand: 17 Green Garnet, then Yellow Garnet, Turquoise and Onyx;
--   * any other weapon or wand: 16 tinkers, then Yellow Garnet, Turquoise, White Quartz and one main imbue (Fire Opal's
--     Crippling Blow, or the rend for its damage type; Black Opal for a wand with no element).
-- A piece already imbued gets tinkers only: which of Conquest's imbues it has can't be read.
function TK.plan(f, you, role, defense, bag_w, stop)
	local steps = {}
	local done = f.done or 0
	local work = f.work or 5
	local function add(name, why, imbue)
		local e = TK.salvage(name)
		if e == nil or done >= 20 then
			return false
		end
		local skill = you[e.skill] or 0
		local c, guessed = TK.chance(skill, e.mat, work, bag_w, done, imbue, you.lum, you.smith)
		done = done + 1
		local fp = imbue and FOOLPROOF[e.mat] == true
		steps[#steps + 1] = { n = done, salvage = e, why = why, imbue = imbue, chance = fp and 1 or c, raw = c, guessed = guessed and not fp,
			foolproof = fp, ok = fp or c * 100 >= (stop or 50) }
		return true
	end
	-- The imbues to finish with: { name, why }.
	local imbues = {}
	local kind = f.kind
	local tink
	if kind == "armor" then
		tink = { { "Steel", "Armor level +20" } }
		if not f.imbued then
			local pick, low = "Peridot", math.huge
			for _, p in ipairs({ { "Peridot", defense and defense.melee }, { "Zircon", defense and defense.magic }, { "Yellow Topaz", defense and defense.missile } }) do
				if p[2] ~= nil and p[2] < low then
					pick, low = p[1], p[2]
				end
			end
			local what = ({ Peridot = "melee", Zircon = "magic", ["Yellow Topaz"] = "missile" })[pick]
			imbues[#imbues + 1] = { pick, "Imbue last, foolproof: your " .. what .. " defense is your lowest" }
		end
	elseif kind == "melee" or kind == "missile" or kind == "caster" then
		local void = f.element == 1024
		if kind == "melee" then
			tink = { { "Granite", "Steadier hits (once is plenty)", once = true }, { "Iron", TK.salvage("Iron").does } }
		elseif kind == "missile" then
			tink = { { "Mahogany", TK.salvage("Mahogany").does } }
		else
			tink = { { "Green Garnet", TK.salvage("Green Garnet").does } }
		end
		if not f.imbued then
			imbues[#imbues + 1] = { "Yellow Garnet", "Imbue last, foolproof (Conquest secondary): Biting Strike" }
			imbues[#imbues + 1] = { "Turquoise", "Imbue last, foolproof (Conquest secondary): Crushing Blow" }
			if void then
				imbues[#imbues + 1] = { "Onyx", "Imbue last, foolproof: Void Rending, a void wand's main imbue" }
			else
				imbues[#imbues + 1] = { "White Quartz", "Imbue last, foolproof (Conquest secondary): " .. (kind == "missile" and "Arrow Split" or "Cleave") }
				local rend = f.element and REND_FOR[f.element] or nil
				if kind == "caster" and rend == nil then
					imbues[#imbues + 1] = { "Black Opal", "Imbue last, foolproof, main: Critical Strike (Sunstone does nothing for spells)" }
				else
					imbues[#imbues + 1] = { "Fire Opal", "Imbue last, foolproof, main: Crippling Blow (up to 7x crits)"
						.. (rend and ("; or " .. rend .. " for its rend") or "") }
				end
			end
		end
	else
		return steps, "Big Brother plans armor, clothing with armor level, and weapons and casters. For jewelry, see the Salvage page."
	end
	-- The tinkers: every slot the imbues leave.
	local slots = 20 - done - #imbues
	local used_once = {}
	for _ = 1, math.max(0, slots) do
		local pick = nil
		for _, t in ipairs(tink) do
			if not (t.once and used_once[t[1]]) then
				pick = t
				break
			end
		end
		used_once[pick[1]] = true
		add(pick[1], pick[2])
	end
	for _, im in ipairs(imbues) do
		add(im[1], im[2], true)
	end
	if f.imbued and kind ~= "armor" then
		return steps, nil, "Already imbued: Big Brother can't tell which of Conquest's imbues it has, so this plans tinkers only. Add any it lacks with foolproof bags, last."
	end
	return steps, nil
end

-- The steps worth doing: the tinkers until a chance first drops below the stop, and every foolproof imbue.
function TK.worth(steps)
	local out, stopped = {}, false
	for _, s in ipairs(steps) do
		if s.foolproof then
			out[#out + 1] = s
		elseif not stopped and s.ok then
			out[#out + 1] = s
		else
			stopped = true
		end
	end
	return out
end
-- How many tinkers (not foolproof imbues) are worth trying.
function TK.worth_steps(steps)
	local n = 0
	for _, s in ipairs(TK.worth(steps)) do
		if not s.foolproof then
			n = n + 1
		end
	end
	return n
end

-- The bags of salvage held: by material, each { n (full bags), best (workmanship), partial }.
function TK.held()
	local out = {}
	local ok, list = pcall(function() return game.inventory.items() end)
	for _, it in ipairs(ok and list or {}) do
		C.breathe(1)
		if it.class == "Salvage" then
			local mat, units, w, n = nil, nil, nil, nil
			pcall(function()
				mat, units, w, n = it:int(131), it:int(92), it:int(105), it:int(170)
			end)
			if mat ~= nil then
				local h = out[mat] or { n = 0, best = 0, partial = 0 }
				local work = w and (w / math.max(1, n or 1)) or 0
				if (units or 0) >= 100 then
					h.n = h.n + 1
					h.best = math.max(h.best, work)
				else
					h.partial = h.partial + 1
				end
				out[mat] = h
			end
		end
	end
	return out
end

-- The salvage a plan's worthwhile steps need, against what is held: rows { name, need, have, short }.
function TK.shopping(steps, held)
	local need, order = {}, {}
	for _, st in ipairs(TK.worth(steps)) do
		local e = st.salvage
		if st.foolproof then
			e = { mat = -e.mat, name = e.name .. " (foolproof)", skill = e.skill, foolproof = e.mat }
		end
		if need[e.mat] == nil then
			need[e.mat] = 0
			order[#order + 1] = e
		end
		need[e.mat] = need[e.mat] + 1
	end
	local out = {}
	for _, e in ipairs(order) do
		local h = held and e.mat > 0 and held[e.mat] or nil
		local have = h and h.n or 0
		out[#out + 1] = { salvage = e, need = need[e.mat], have = have, short = math.max(0, need[e.mat] - have), best = h and h.best or 0 }
	end
	return out
end

-- Is a piece worth tinkering? A line of advice from its facts.
function TK.verdict(f)
	if f.kind == nil or f.kind == "jewelry" or f.kind == "clothing" then
		return "Not planned here", "Big Brother plans armor and weapons"
	end
	if f.done >= 20 then
		return "Finished", "Tinkered 20 times"
	end
	local notes = {}
	if f.work ~= nil and f.work >= 9 then
		notes[#notes + 1] = string.format("workmanship %.0f makes every tinker harder", f.work)
	end
	if f.done >= 10 then
		notes[#notes + 1] = string.format("%d tinkers in: each more is a big risk", f.done)
	end
	if f.od ~= nil and f.od < TK.OD_WORTH then
		return "Hunt a better one", string.format("OD%d: a wand is worth tinkering from OD%d (damage bonus plus Spirit Thirst over +18%%)", f.od, TK.OD_WORTH)
	end
	if f.od ~= nil then
		notes[#notes + 1] = string.format("OD%d", f.od)
	end
	if not f.imbued then
		notes[#notes + 1] = "foolproof imbues go last"
	end
	if #notes == 0 then
		notes[1] = string.format("%d of 20 tinkers, workmanship %s", f.done, f.work and string.format("%.0f", f.work) or "?")
	end
	return f.done >= 10 and "Careful" or "Good to tinker", table.concat(notes, "; ")
end

-- Loot rules for the plan: salvage the items of each material the plan needs, of workmanship `w` or more, and keep the
-- bags of it. (The Loot tab's "Salvage for my tinkering" tick puts them in your loot file.)
function TK.loot_rules(mats, w)
	local rules = {}
	for _, mat in ipairs(mats) do
		rules[#rules + 1] = { action = 1, reqs = { { 7, { "39" } }, { 12, { tostring(mat), "131" } } } }
		rules[#rules + 1] = { action = 2, reqs = { { 12, { tostring(mat), "131" } }, { 5, { string.format("%.4f", w or 7), "167772169" } } } }
	end
	return rules
end

-- Loot rules that keep wands of OD `n` or more: the bonus needed with each Spirit Thirst, and with none.
function TK.od_rules(n)
	local rules = {}
	local function rule(need, thirst)
		local r = { { 7, { "31" } }, { 5, { string.format("%.4f", 1 + need / 100 - 0.0005), "152" } } }
		if thirst ~= nil then
			r[#r + 1] = { 0, { "^" .. thirst .. " Spirit Thirst$" } }
		end
		rules[#rules + 1] = { action = 1, reqs = r }
	end
	rule(TK.OD_BASE + n, nil)
	for _, lvl in ipairs({ "Minor", "Major", "Epic", "Legendary" }) do
		rule(TK.OD_BASE + n - TK.THIRST[lvl], lvl)
	end
	return rules
end

-- The materials the last plan needs, kept for the loot tick (and across sessions).
function TK.wanted_mats()
	local s = C.S.tink or {}
	return s.mats or {}
end
function TK.set_wanted(mats)
	C.S.tink = C.S.tink or {}
	C.S.tink.mats = mats
	C.save()
end

return TK
