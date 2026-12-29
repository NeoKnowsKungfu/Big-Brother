-- Item printout: one line for an item, as Mag-Tools printed it for Decal (29 Dec 08:47: "Is there any way we can get BB to be able
-- to print out of items, gear, etc"):
--   +(Dagger rule) Gold Khanjar (Dagger), 30.74-58, +17%a, 15%md, (99.2/68 17.0/15.0), Legendary Blood Thirst, ..., Light Weapons 430, Diff 191, Craft 8
-- + and the rule when your loot profile keeps it, - when it leaves it. The brackets: with Blood Drinker 8 on it and its tinkers used
-- (10, as Mag-Tools counted), and its cantrips: average hit / most damage, attack / melee defense.

local C = require("core")
local PR = { running = false }

local DAMAGE, VARIANCE, OFFENSE, MOD = 0x0D000022, 0x0A00000B, 0x0A00000C, 0x0A00000E
local MASTERY = { "Unarmed", "Sword", "Axe", "Mace", "Spear", "Dagger", "Staff", "Bow", "Crossbow", "Thrown", "Two Handed", "Magic" }
local IMBUES = { { 1, "CS" }, { 2, "CB" }, { 4, "AR" }, { 8, "Slash Rend" }, { 16, "Pierce Rend" }, { 32, "Bludgeon Rend" }, { 64, "Acid Rend" },
	{ 128, "Cold Rend" }, { 256, "Lightning Rend" }, { 512, "Fire Rend" }, { 1024, "+1 Melee D" }, { 2048, "+1 Missile D" }, { 4096, "+1 Magic D" },
	{ 16384, "Nether Rend" } }
local RATINGS = { { 370, "D" }, { 371, "DR" }, { 372, "C" }, { 373, "CR" }, { 374, "CD" }, { 375, "CDR" }, { 376, "HB" }, { 379, "V" } }
local SKILLS = { [31] = "Creature Enchantment", [32] = "Item Enchantment", [33] = "Life Magic", [34] = "War Magic", [41] = "Two Handed Combat",
	[43] = "Void Magic", [44] = "Heavy Weapons", [45] = "Light Weapons", [46] = "Finesse Weapons", [47] = "Missile Weapons", [48] = "Shield",
	[49] = "Dual Wield", [54] = "Summoning", [6] = "Melee Defense", [7] = "Missile Defense", [15] = "Magic Defense" }
local ATTRS = { "Strength", "Endurance", "Quickness", "Coordination", "Focus", "Self" }
-- What a weapon's own cantrip adds.
local TIERS = { Minor = 1, Major = 2, Epic = 3, Legendary = 4 }
local ADDS = { ["Blood Thirst"] = { 2, 4, 7, 10 }, ["Heart Thirst"] = { 0.03, 0.05, 0.07, 0.09 }, ["Defender"] = { 0.03, 0.05, 0.07, 0.09 },
	["Spirit Thirst"] = { 0.01, 0.03, 0.05, 0.07 } }

local function num(v)
	v = tonumber(v)
	return v ~= nil and v ~= 0 and v or nil
end
-- 58, 30.74, 7.5: no more decimals than it has.
local function short(v)
	local s = string.format("%.2f", v)
	return (string.gsub(string.gsub(s, "0+$", ""), "%.$", ""))
end
local function split_name(n)
	return (string.gsub(n, "(%l)(%u)", "%1 %2"))
end
local materials = nil
local function material(id)
	if materials == nil then
		materials = {}
		for n, i in pairs(require("tinker").MATERIAL) do
			materials[i] = split_name(n)
		end
	end
	return materials[id]
end
local function skill(id)
	for _, sk in ipairs(game.player.skills or {}) do
		if sk.id == id and sk.name ~= nil then
			return sk.name
		end
	end
	return SKILLS[id] or ("skill " .. tostring(id))
end

-- The average a hit does: a tenth of them critical, at twice the most.
local function average(most, var)
	return most * (0.9 * (2 - var) / 2 + 0.1 * 2)
end
-- With Blood Drinker 8 (+24) and `left` tinkers, each Iron or Granite, whichever does more.
function PR.tinked(most, var, left)
	for _ = 1, left do
		if average(most + 25, var) >= average(most + 24, var * 0.8) then
			most = most + 1
		else
			var = var * 0.8
		end
	end
	return average(most + 24, var)
end

-- The spells worth a word: every cantrip; on a weapon its level 7 and 8 auras; and on what can't be enchanted, its banes. All of them
-- on what isn't loot-made. Highest number first.
function PR.spells(it)
	local out = {}
	local function low_level(n)
		return string.find(n, " [IV]+$") ~= nil and string.find(n, " VII+$") == nil
	end
	for _, s in ipairs(it.spells) do
		local n = s.name
		local show = it.ints[131] == nil or string.find(n, "^Minor ") or string.find(n, "^Major ") or string.find(n, "^Epic ")
			or string.find(n, "^Legendary ") or string.find(n, "Augmented", 1, true)
			or (string.find(n, "^Aura of ") and not low_level(n))
			or ((num(it.ints[36]) or 0) >= 9999 and s.school == 3 and not low_level(n))
		if show then
			out[#out + 1] = s
		end
	end
	C.sort(out, function(a, b) return a.id > b.id end)
	return out
end

-- A summoning essence's ratings as two scores, 0 to 100% of the best there is (Oracle of Dereth's sums, MIT).
function PR.pet_score(it)
	if string.find(it.name, "Essence", 1, true) == nil or it.class == "Armor" or it.class == "Clothing" or it.class == "Jewelry" then
		return nil
	end
	local function v(k)
		return tonumber(it.ints[k]) or 0
	end
	local d, dr, c, cr, cd, cdr = v(370), v(371), v(372), v(373), v(374), v(375)
	if d + dr + c + cr + cd + cdr == 0 then
		return nil
	end
	local dmg = (0.625 * (1 + d / 100) * (0.9 - c / 100) + 2 * (1 + (d + cd) / 100) * (0.1 + c / 100) - 0.7625) * 165.9751
	local def = (0.7625 - (0.625 * (1 - dr / 100) * (0.9 + cr / 1000) + 2 * (1 - (dr + cdr) / 100) * (0.1 - cr / 1000))) / 0.002065
	return math.floor(dmg + 0.5), math.floor(def + 0.5)
end

-- The line. `it`: { name, class, ints, floats, spells = { { id, name, school } }, damage, variance, offense, mod, workmanship }.
function PR.words(it)
	local i, f, p = it.ints, it.floats, {}
	local function add(fmt, ...)
		p[#p + 1] = string.format(fmt, ...)
	end
	local mat, name = material(num(i[131]) or 0), it.name
	if mat ~= nil and string.find(string.lower(name), string.lower(mat), 1, true) == nil then
		name = mat .. " " .. name
	end
	local head = name .. (MASTERY[num(i[353]) or 0] and (" (" .. MASTERY[i[353]] .. ")") or "")
	if num(i[265]) then
		add("%s set", (string.gsub(require("lootwords").SETS[i[265]] or ("set " .. i[265]), " [Ss]et$", "")))
	end
	if num(i[28]) then
		add("AL %d", i[28])
	end
	if num(i[179]) then
		local l = {}
		for _, m in ipairs(IMBUES) do
			if bit32.band(i[179], m[1]) ~= 0 then
				l[#l + 1] = m[2]
			end
		end
		if #l > 0 then
			add("%s", table.concat(l, " "))
		end
	end
	if num(i[171]) then
		add("Tinks %d", i[171])
	end
	-- What its own cantrips add.
	local plus = {}
	for _, s in ipairs(it.spells) do
		local t, what = string.match(s.name, "^(%a+) (.+)$")
		if TIERS[t] and ADDS[what] then
			plus[what] = math.max(plus[what] or 0, ADDS[what][TIERS[t]])
		end
	end
	local melee, missile, wand = it.class == "MeleeWeapon", it.class == "MissileWeapon", it.class == "WandStaffOrb"
	local most, var = num(it.damage), tonumber(it.variance) or 0
	if most ~= nil then
		add(var > 0 and "%s-%s" or "%2$s", short(most * (1 - var)), short(most))
	end
	if num(i[204]) then
		add("+%d", i[204])
	end
	local mod = num(it.mod)
	if missile and mod ~= nil and mod ~= 1 then
		add("+%s%%", short((mod - 1) * 100))
	end
	local elem = num(f[152])
	if elem ~= nil and elem ~= 1 then
		add("+%s%%vs. Monsters", short((elem - 1) * 100))
	end
	local off, md = num(it.offense), num(f[29])
	if off ~= nil and off ~= 1 then
		add("+%s%%a", short((off - 1) * 100))
	end
	if md ~= nil and md ~= 1 then
		add("%s%%md", short((md - 1) * 100))
	end
	for _, d in ipairs({ { 150, "mgc.d" }, { 149, "msl.d" } }) do
		local v = num(f[d[1]])
		if v ~= nil and v ~= 1 then
			add("%s%%%s", short((v - 1) * 100), d[2])
		end
	end
	if num(f[144]) then
		add("%s%%mc", short(f[144] * 100))
	end
	-- With its cantrips, Blood Drinker 8 and its tinkers.
	local b = nil
	if melee and most ~= nil then
		local left = 0
		if num(i[131]) then
			left = math.max(0, 10 - (num(i[171]) or 0))
			if left > 0 and not num(i[179]) then
				left = left - 1 -- (One for an imbue.)
			end
		end
		local m = most + (plus["Blood Thirst"] or 0)
		b = string.format("%.1f/%d", PR.tinked(m, var, left), m)
	elseif missile and mod ~= nil and mod ~= 1 then
		b = string.format("%.1f", (most or 0) + (plus["Blood Thirst"] or 0) + (mod - 1) * 100 / 3 + (num(i[204]) or 0))
	elseif wand and elem ~= nil then
		b = string.format("%.1f", (elem - 1 + (plus["Spirit Thirst"] or 0)) * 100)
	end
	if b ~= nil then
		local a = off ~= nil and off ~= 1 and string.format("%.1f/", (off - 1 + (plus["Heart Thirst"] or 0)) * 100) or ""
		local d = md ~= nil and string.format("%.1f", (md - 1 + (plus["Defender"] or 0)) * 100) or "0"
		add("(%s %s%s)", b, a, d)
	end
	for _, s in ipairs(PR.spells(it)) do
		add("%s", s.name)
	end
	for _, w in ipairs({ { 158, 159, 160 }, { 270, 271, 272 }, { 273, 274, 275 } }) do
		local kind, of, n = num(i[w[1]]), num(i[w[2]]), num(i[w[3]])
		if kind ~= nil and n ~= nil then
			if kind == 7 then
				add("Wield Lvl %d", n)
			elseif kind == 1 or kind == 2 then
				add("%s%s %d", kind == 2 and "base " or "", skill(of), n)
			elseif kind == 3 or kind == 4 then
				add("%s%s %d", kind == 4 and "base " or "", ATTRS[of or 0] or "attribute", n)
			elseif kind == 8 then
				add("%s %s", skill(of), n >= 3 and "specialized" or "trained")
			end
		end
	end
	if num(i[369]) then
		add("Use Lvl %d", i[369])
	end
	if num(i[367]) and num(i[366]) then
		add("%s %d", skill(i[366]), i[367])
	end
	if num(i[109]) then
		add("Diff %d", i[109])
	end
	if num(it.workmanship) then
		add("Craft %s", short(it.workmanship))
	end
	local r = {}
	for _, x in ipairs(RATINGS) do
		if num(i[x[1]]) then
			r[#r + 1] = x[2] .. " " .. i[x[1]]
		end
	end
	if #r > 0 then
		add("[%s]", table.concat(r, ", "))
	end
	local dmg, def = PR.pet_score(it)
	if dmg ~= nil then
		add("damage score %d%%, defense score %d%%", dmg, def)
	end
	return head .. (#p > 0 and (", " .. table.concat(p, ", ")) or "")
end
-- What the loot profile does with it, in front: "+(rule) ", "-", or nothing when no profile says.
function PR.mark(said)
	if said == nil then
		return ""
	end
	local rule = string.match(said, "by the rule (.+)$")
	if rule ~= nil then
		local act = string.match(said, ": ([%a ]+), by the rule ")
		return "+(" .. rule .. ((act ~= nil and act ~= "keep") and (": " .. act) or "") .. ") "
	end
	return string.find(said, ": left", 1, true) and "-" or ""
end

-- One object's line, appraised first; in a task. Nil and why when it can't be looked at.
function PR.line(o)
	if o.class == "Player" or o.class == "Monster" or o.class == "Npc" then
		local lvl, h = nil, nil
		pcall(function() lvl = num(o:int(25)) end)
		pcall(function() h = o:health() end)
		return tostring(o.name) .. (lvl and (", Lvl " .. lvl) or "") .. (h and h.max and string.format(", health %d of %d", h.current or h.max, h.max) or "")
	end
	local it, said = PR.read(o)
	if it == nil then
		return nil, said
	end
	return PR.mark(said) .. PR.words(it)
end
-- An item appraised, as PR.words wants it, and what the loot profile said of it; or nil and why. In a task.
function PR.read(o)
	local ok, a = pawait(act.appraise(o.id))
	if not ok or type(a) ~= "table" then
		return nil, tostring(a or "the game didn't answer")
	end
	local it = { name = tostring(o.name or "?"), class = o.class, ints = a.ints or {}, floats = a.floats or {}, spells = {} }
	local function raw(kind, key)
		local good, v = pcall(function() return o[kind](o, key) end)
		return good and tonumber(v) or nil
	end
	it.damage, it.variance, it.offense, it.mod = raw("int", DAMAGE), raw("float", VARIANCE), raw("float", OFFENSE), raw("float", MOD)
	if it.ints[131] == nil then
		it.ints[131] = tonumber(o.material) or raw("int", 131)
	end
	it.workmanship = tonumber(o.workmanship) or raw("float", 0x0A000009)
	for _, sid in ipairs(a.spells or {}) do
		local sp = type(sid) == "number" and sid > 0 and sid < 0x80000000 and magic.spell(sid) or nil
		if sp ~= nil and sp.name ~= nil then
			it.spells[#it.spells + 1] = { id = sid, name = sp.name, school = sp.school }
		end
	end
	local tok, said = require("tank").ask("bb_loot", { what = "test", id = o.id })
	return it, tok and tostring(said) or nil
end

local function put(text)
	chat.print(text, "system")
end
-- The selected item.
function PR.selected()
	local o = game.selection()
	if o == nil then
		C.say("Select an item first: in your pack, on a corpse, on the ground, or in a trade or a shop.")
		return
	end
	C.spawn("printout", function()
		local line, why = PR.line(o)
		if line == nil then
			C.say("Couldn't look at %s (%s).", tostring(o.name), tostring(why))
		else
			put(line)
		end
	end)
end
-- A list of ids, by where each is worn. `missing`: names by id, for those not on you.
function PR.many(title, ids, names)
	if PR.running then
		C.say("Printing already.")
		return
	end
	if #ids == 0 then
		C.say("%s: nothing to print.", title)
		return
	end
	PR.running = true
	C.spawn("printout", function()
		local lines = {}
		-- (Whatever goes wrong with one, the button works again after.)
		local good, err = pcall(function()
			C.say("%s, %d pieces:", title, #ids)
			for _, id in ipairs(ids) do
				local o = game.world:get(id)
				local line, why
				if o ~= nil then
					line, why = PR.line(o)
				end
				line = line or string.format("%s: %s", tostring(o ~= nil and o.name or (names or {})[id] or "?"), o == nil and "not on you" or ("couldn't be looked at (" .. tostring(why) .. ")"))
				put(line)
				lines[#lines + 1] = line
				task.sleep(150)
			end
		end)
		PR.running = false
		if not good then
			C.say("Printing stopped: %s", tostring(err))
		end
		if C.S.pr_save ~= false and #lines > 0 then
			local file = "gear-" .. string.gsub(string.gsub(string.lower(title), "[^%w]+", "-"), "^%-*(.-)%-*$", "%1") .. "-" .. os.date("%Y%m%d-%H%M") .. ".txt"
			local ok = pcall(files.save_data, file, title .. ", " .. tostring(game.player.name or "?") .. ", " .. os.date("%Y-%m-%d %H:%M") .. "\n\n" .. table.concat(lines, "\n") .. "\n")
			if ok then
				C.say("Saved too: %s, in Big Brother's data folder.", file)
			end
		end
	end)
end
function PR.worn()
	local gear = require("rebuild").worn()
	C.sort(gear, function(a, b) return (a.slot or 0) < (b.slot or 0) end)
	local ids = {}
	for i, g in ipairs(gear) do
		ids[i] = g.id
	end
	PR.many("What you wear", ids)
end
-- A saved set, by its name (case doesn't matter).
function PR.set(name)
	local RB = require("rebuild")
	local want = string.lower(tostring(name or ""))
	if want == "" or want == string.lower(PR.WORN) then
		return PR.worn()
	end
	for n, s in pairs(RB.sets()) do
		if string.lower(n) == want then
			local gear, ids, names = {}, {}, {}
			for i, g in ipairs(s.gear or {}) do
				gear[i] = g
			end
			C.sort(gear, function(a, b) return (a.slot or 0) < (b.slot or 0) end)
			for i, g in ipairs(gear) do
				ids[i], names[g.id] = g.id, g.name
			end
			return PR.many("Set " .. n, ids, names)
		end
	end
	C.say("No set called \"%s\". Save what you wear as one under Progression > Gear Builder.", tostring(name))
end
PR.WORN = "What I wear now"
function PR.names()
	local out = require("rebuild").set_names()
	out[1] = PR.WORN
	return out
end

return PR
