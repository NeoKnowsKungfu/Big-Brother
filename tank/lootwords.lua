__acx = __acx or require("acx")
-- A loot rule's conditions, named for people: what each kind is, what it is filled in with, and how it reads.
-- The same file is in Tank and in BigBrother.

local N = {}

-- What a rule does with what it matches, by the file's number for it.
N.ACTIONS = { { 1, "Keep" }, { 2, "Salvage" }, { 3, "Sell" }, { 4, "Read" }, { 10, "Keep up to" }, { 0, "Leave it" }, { 5, "User 1" }, { 6, "User 2" },
	{ 7, "User 3" }, { 8, "User 4" }, { 9, "User 5" } }

-- Whole-number properties, decimal ones and kinds of item.
N.INTS = { { 374, "Crit damage rating" }, { 370, "Damage rating" }, { 372, "Crit rating" }, { 375, "Crit damage resist rating" }, { 371, "Damage resist rating" },
	{ 373, "Crit resist rating" }, { 376, "Healing rating" }, { 379, "Health rating" }, { 265, "Armor set number" }, { 28, "Armor level" },
	{ 218103842, "Maximum damage" }, { 45, "Damage type" }, { 204, "Elemental damage bonus" }, { 179, "Rends and imbues" }, { 166, "Slayer" }, { 160, "Wield level needed" },
	{ 159, "Wield skill needed" }, { 158, "Wield requirement type" }, { 353, "Weapon type" }, { 19, "Value" }, { 5, "Burden" }, { 131, "Material" },
	{ 106, "Spellcraft" }, { 107, "Mana" }, { 109, "Arcane lore needed" }, { 171, "Times tinkered" }, { 36, "Magic resistance" }, { 352, "Cloak proc" },
	{ 218103821, "Armor coverage" }, { 218103849, "Icon overlay" }, { 218103850, "Icon underlay" } }
N.FLOATS = { { 152, "Caster damage bonus" }, { 29, "Melee defense bonus" }, { 150, "Magic defense bonus" }, { 149, "Missile defense bonus" }, { 167772172, "Attack bonus" },
	{ 167772174, "Missile damage bonus" }, { 144, "Mana conversion bonus" }, { 167772171, "Damage variance" }, { 136, "Crit multiplier" }, { 147, "Crit chance" },
	{ 167772169, "Workmanship" } }
N.CLASSES = { { 2, "Armor" }, { 3, "Clothing" }, { 4, "Jewelry" }, { 31, "Wand, staff or orb" }, { 1, "Melee weapon" }, { 9, "Missile weapon" }, { 11, "Gem" },
	{ 42, "Scroll" }, { 13, "Key" }, { 15, "Trade note" }, { 7, "Money" }, { 16, "Mana stone" }, { 12, "Spell component" }, { 39, "Salvage" }, { 29, "Healing kit" },
	{ 30, "Lockpick" }, { 8, "Misc" }, { 6, "Food" }, { 10, "Container" }, { 33, "Book" }, { 38, "Focus" } }

-- Each kind of condition: its number in the file, its name, and its lines, each { label, type, what it starts as }.
N.KINDS = {
	{ 0, "Has a spell named", { { "Spell", "text", "^Legendary " } } },
	{ 9, "Has several spells named", { { "Spell", "text", "^Legendary " }, { "But not", "text", "" }, { "How many", "whole", "2" } } },
	{ 1, "Name has", { { "Words", "text", "" }, { "Text property (1 is the name)", "whole", "1" } } },
	{ 7, "Item type is", { { "Type", "class", "2" } } },
	{ 3, "Number is at least", { { "At least", "whole", "1" }, { "Property", "int", "374" } } },
	{ 2, "Number is at most", { { "At most", "whole", "0" }, { "Property", "int", "160" } } },
	{ 12, "Number is exactly", { { "Exactly", "whole", "14" }, { "Property", "int", "265" } } },
	{ 13, "Number is not", { { "Not", "whole", "0" }, { "Property", "int", "265" } } },
	{ 11, "Number has any flag of", { { "Flags", "whole", "1" }, { "Property", "int", "179" } } },
	{ 5, "Decimal is at least", { { "At least", "decimal", "1.15" }, { "Property", "float", "152" } } },
	{ 4, "Decimal is at most", { { "At most", "decimal", "1" }, { "Property", "float", "167772171" } } },
	{ 8, "Spells, at least", { { "How many", "whole", "1" } } },
	{ 10, "Least damage, at least", { { "Damage", "decimal", "50" } } },
	{ 1000, "Your skill is at least", { { "Skill", "whole", "300" }, { "Skill number", "whole", "43" } } },
	{ 1004, "Your base skill is between", { { "Skill number", "whole", "43" }, { "From", "whole", "0" }, { "To", "whole", "500" } } },
	{ 1002, "Your level is at least", { { "Level", "whole", "1" } } },
	{ 1003, "Your level is at most", { { "Level", "whole", "275" } } },
	{ 1001, "Free pack slots, at least", { { "Slots", "whole", "5" } } },
}

N.SETS = { [13] = "Soldier's", [14] = "Adept's", [15] = "Archer's", [16] = "Defender's", [17] = "Tinker's", [18] = "Crafter's", [19] = "Hearty", [20] = "Dexterous",
	[21] = "Wise", [22] = "Swift", [23] = "Hardened", [24] = "Reinforced", [25] = "Interlocking", [26] = "Flame Proof", [27] = "Acid Proof", [28] = "Cold Proof",
	[29] = "Lightning Proof", [30] = "Dedication" }

function N.of(list, number)
	for _, x in __acx.ipairs(list) do
		if x[1] == number then
			return x[2]
		end
	end
	return nil
end
function N.number(list, name)
	for _, x in __acx.ipairs(list) do
		if x[2] == name then
			return x[1]
		end
	end
	return nil
end
function N.names(list)
	local out = {}
	for i, x in __acx.ipairs(list) do
		out[i] = x[2]
	end
	return out
end
function N.kind(number)
	for _, k in __acx.ipairs(N.KINDS) do
		if k[1] == number then
			return k
		end
	end
	return nil
end
function N.kind_named(name)
	for _, k in __acx.ipairs(N.KINDS) do
		if k[2] == name then
			return k
		end
	end
	return nil
end

local function prop(list, key)
	return N.of(list, tonumber(key)) or "property " .. tostring(key)
end

-- One condition in words.
function N.words(q)
	local k, b = q[1], q[2]
	local x, y = b[1] or "", b[2] or ""
	if k == 0 then
		return "spell " .. x
	elseif k == 9 then
		return (b[3] or "1") .. "+ spells " .. x .. (string.match(y, "%S") and " but not " .. y or "")
	elseif k == 1 then
		return (y == "1" and "name has " or "text " .. y .. " has ") .. x
	elseif k == 7 then
		return "is " .. (N.of(N.CLASSES, tonumber(x)) or "item type " .. x)
	elseif (k == 12 or k == 13) and y == "265" and N.SETS[tonumber(x) or 0] then
		return (k == 13 and "not " or "") .. N.SETS[tonumber(x)] .. " set"
	elseif k == 3 or k == 2 or k == 12 or k == 13 or k == 11 then
		return prop(N.INTS, y) .. (({ [3] = " >= ", [2] = " <= ", [12] = " = ", [13] = " not ", [11] = " flags " })[k]) .. x
	elseif k == 5 or k == 4 then
		return prop(N.FLOATS, y) .. (k == 5 and " >= " or " <= ") .. x
	elseif k == 8 then
		return x .. "+ spells"
	elseif k == 10 then
		return "least damage >= " .. x
	elseif k == 1000 then
		return "your skill " .. y .. " >= " .. x
	elseif k == 1004 then
		return "your base skill " .. x .. " " .. y .. " to " .. (b[3] or "")
	elseif k == 1001 then
		return x .. "+ free pack slots"
	elseif k == 1002 or k == 1003 then
		return "your level " .. (k == 1002 and ">= " or "<= ") .. x
	elseif k == 14 or k == 15 or k == 16 or k == 17 then
		return "a color (Pyreal can't read it)"
	elseif k == 9999 then
		return x == "true" and "switched off" or ""
	end
	return "condition " .. tostring(k) .. " (Pyreal can't read it)"
end

return N
