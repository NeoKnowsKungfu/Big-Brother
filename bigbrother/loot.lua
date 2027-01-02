-- The loot file, changed from here: ticks that put common rules at its top, and a window its rules are edited
-- in. Tank has the file; what is done here is sent to it.

local C = require("core")
local T = require("tank")
local N = require("lootwords")
local X = { info = nil, changed = true, name = "" }

-- The ticks ----------------------------------------------------------------------------------------

-- A rule that keeps what meets each of `reqs`.
local function keep(...)
	return { action = 1, reqs = { ... } }
end
local function spell(s)
	return { 0, { s } }
end
local function spells(s, n)
	return { 9, { s, "", tostring(n) } }
end
local function named(s)
	return { 1, { s, "1" } }
end
local function class(n)
	return { 7, { tostring(n) } }
end
local function at_least(v, key)
	return { 3, { tostring(v), tostring(key) } }
end
local function exactly(v, key)
	return { 12, { tostring(v), tostring(key) } }
end
local function up_to(n, ...)
	return { action = 10, count = n, reqs = { ... } }
end
local function leave(...)
	return { action = 0, reqs = { ... } }
end
-- The Legendary cantrips typed ("Void Magic, Focus, Arcane Prowess"), as words the spell's name begins with.
local function cantrip_words(s)
	local out = {}
	for w in string.gmatch(tostring(s or ""), "[^,;|]+") do
		w = string.gsub(string.gsub(w, "[^%w%s']", ""), "^%s*(.-)%s*$", "%1")
		w = string.gsub(w, "^[Ll]egendary%s+", "")
		if w ~= "" then
			out[#out + 1] = w
		end
	end
	return out
end
X.cantrip_words = cantrip_words
-- Summoning: the creatures of each mastery's essences ("Caustic Grievver Essence (200)"), its number
-- on the character (property 362), and the levels essences come in.
X.MASTERIES = {
	Primalist = "Elemental|Child|Wisp|Knight|K'nath",
	Necromancer = "Zombie|Spectre|Skeleton|Maiden",
	Naturalist = "Grievver|Moar|Phyntos",
}
X.MASTERY_IDS = { [1] = "Primalist", [2] = "Necromancer", [3] = "Naturalist" }
X.ESSENCE_LEVELS = { 15, 30, 50, 80, 100, 125, 150, 180, 200 }
-- The character's mastery, or nil when it has none (or it can't be read).
function X.my_mastery()
	local ok, n = pcall(game.player_int, 362)
	return ok and X.MASTERY_IDS[tonumber(n) or 0] or nil
end
-- Which mastery a choice means: "my mastery" is the character's.
local function mastery_of(choice)
	if choice == nil or choice == "my mastery" then
		return X.my_mastery()
	end
	return X.MASTERIES[choice] and choice or nil
end
X.mastery_of = mastery_of
-- A pattern for any whole number at least n (up to 9999), n itself first: "215|21[6-9]|2[2-9][0-9]|[3-9][0-9][0-9]|[1-9][0-9][0-9][0-9]".
function X.at_least(n)
	n = math.max(0, math.floor(tonumber(n) or 0))
	local s = tostring(n)
	local alts = { s }
	local any = function(k) return string.rep("[0-9]", k) end
	for i = #s, 1, -1 do
		local d = tonumber(string.sub(s, i, i))
		if d < 9 then
			local lo = d + 1
			alts[#alts + 1] = string.sub(s, 1, i - 1) .. (lo == 9 and "9" or ("[" .. lo .. "-9]")) .. any(#s - i)
		end
	end
	for k = #s + 1, 4 do
		alts[#alts + 1] = "[1-9]" .. any(k - 1)
	end
	return table.concat(alts, "|")
end
-- The name pattern of the essences of a mastery from a level up (golems are anyone's), or nil.
function X.essence_pattern(choice, from)
	local m = mastery_of(choice)
	if m == nil then
		return nil
	end
	return "(" .. X.MASTERIES[m] .. "|Golem).*Essence \\((" .. X.at_least(from) .. ")\\)"
end
-- The essences of a mastery whose names carry no level ("Blistered Zombie Essence"): the level pattern never
-- matched them, so none was picked up (25 Dec). Kept whatever their level, since their name doesn't say it.
function X.unnumbered_pattern(choice)
	local m = mastery_of(choice)
	if m == nil then
		return nil
	end
	return "^[^(]*(" .. X.MASTERIES[m] .. "|Golem)[^(]*Essence$"
end
-- Every mastery's, with no level in the name (never a quest's "Viridian Essence").
function X.any_unnumbered()
	local w = {}
	for _, m in ipairs({ "Primalist", "Necromancer", "Naturalist" }) do
		w[#w + 1] = X.MASTERIES[m]
	end
	return "^[^(]*(" .. table.concat(w, "|") .. "|Golem)[^(]*Essence$"
end
-- What a pattern was made from: its mastery and lowest level.
local function essence_read(s)
	s = tostring(s or "")
	for m, words in pairs(X.MASTERIES) do
		if string.sub(s, 1, #words + 2) == "(" .. words .. "|" then
			local low = tonumber(string.match(s, "Essence \\%((%d+)"))
			return m, low
		end
	end
	return nil
end
X.essence_read = essence_read
X.now_on = {}
local function set_of(n)
	return function() return { keep(exactly(n, 265), class(2)) } end
end
local ARMOR, CLOTHING, WAND = 2, 3, 31
local MELEE, MISSILE = 1, 9
-- The kinds of weapon, and for each the two kinds a "Legendary weapons: only" tick leaves (the first tells it apart).
local LEG_KINDS = { "casting (wands, staves, orbs)", "melee", "missile (bows, crossbows, atlatls, thrown)" }
local LEG_WEAPONS = { [LEG_KINDS[1]] = { MELEE, MISSILE }, [LEG_KINDS[2]] = { MISSILE, WAND }, [LEG_KINDS[3]] = { WAND, MELEE } }
-- The rends' flags, and the other imbues'.
local RENDS, IMBUES = 0x8 + 0x10 + 0x20 + 0x40 + 0x80 + 0x100 + 0x200 + 0x4000, 0x1 + 0x2 + 0x4

-- Each group of ticks: its title, and each tick { id, its words, the rules it makes (given its number) }. `number`
-- is { what it starts at, least, most, step }; `last`, at the file's end in place of its top.
X.GROUPS = {
	{ "Cantrips", {
		{ "leg1", "Any Legendary", function() return { keep(spell("^Legendary ")) } end },
		{ "leg2", "2+ Legendaries", function() return { keep(spells("^Legendary ", 2)) } end },
		{ "leg3", "3+ Legendaries", function() return { keep(spells("^Legendary ", 3)) } end },
		{ "legpick", "Only these Legendaries", function(_, words)
			local w = cantrip_words(words)
			return #w > 0 and { keep(spell("^Legendary (" .. table.concat(w, "|") .. ")")) } or {}
		end, words = "Void Magic, Focus, Willpower, Arcane Prowess", read_words = function(s)
			return string.match(tostring(s or ""), "^%^Legendary %((.*)%)$") and string.gsub(string.match(s, "^%^Legendary %((.*)%)$"), "|", ", ") or nil
		end },
		{ "legskip", "Leave every other Legendary", function() return { leave(spell("^Legendary ")) } end, order = -1 },
		-- Weapons with Legendaries of the other two kinds left, on top of the file, so no rule below (the profile's own
		-- included) keeps them. Each choice's first rule names a different kind, so the choice can be read back.
		{ "legweap", "Legendary weapons: only", function(_, _, choice)
			local others = LEG_WEAPONS[choice] or LEG_WEAPONS[LEG_KINDS[1]]
			return { leave(class(others[1]), spell("^Legendary ")), leave(class(others[2]), spell("^Legendary ")) }
		end, order = 1, choice = LEG_KINDS,
		read_choice = function(s)
			for kind, others in pairs(LEG_WEAPONS) do
				if tostring(others[1]) == tostring(s) then
					return kind
				end
			end
			return nil
		end },
		{ "legmage", "Caster Legendaries", function() return { keep(spell("^Legendary (Void Magic|War Magic|Life Magic|Creature Enchantment|Item Enchantment|Summoning|Mana Conversion|Focus|Willpower|Hermetic Link|Spirit Thirst)")) } end },
		{ "epic1", "Any Epic", function() return { keep(spell("^Epic ")) } end },
		{ "epic2", "2+ Epics", function() return { keep(spells("^Epic ", 2)) } end },
		{ "epic3", "3+ Epics", function() return { keep(spells("^Epic ", 3)) } end },
	} },
	{ "Armor sets", {
		{ "set", "Any set", function() return { keep(at_least(1, 265), class(ARMOR)) } end },
		{ "setleg", "Any set + Legendary", function() return { keep(spell("^Legendary "), at_least(1, 265), class(ARMOR)) } end },
		{ "adept", "Adept's", set_of(14) }, { "wise", "Wise", set_of(21) }, { "defender", "Defender's", set_of(16) }, { "hearty", "Hearty", set_of(19) },
		{ "dexterous", "Dexterous", set_of(20) }, { "swift", "Swift", set_of(22) }, { "soldier", "Soldier's", set_of(13) }, { "archer", "Archer's", set_of(15) },
		{ "dedication", "Dedication", set_of(30) },
	} },
	{ "Ratings and armor", {
		{ "critdmg", "Crit damage rating", function(n) return { keep(at_least(n, 374)) } end, number = { 2, 1, 20, 1 } },
		{ "dmg", "Damage rating", function(n) return { keep(at_least(n, 370)) } end, number = { 2, 1, 20, 1 } },
		{ "critres", "Crit damage resist", function(n) return { keep(at_least(n, 375)) } end, number = { 2, 1, 20, 1 } },
		{ "dmgres", "Damage resist rating", function(n) return { keep(at_least(n, 371)) } end, number = { 2, 1, 20, 1 } },
		{ "al", "Armor level", function(n) return { keep(at_least(n, 28), class(ARMOR)) } end, number = { 500, 50, 2000, 10 } },
	} },
	{ "Weapons", {
		{ "nether", "Nether wand, damage bonus %", function(n)
			return { keep({ 5, { string.format("%.2f", 1 + n / 100), "152" } }, exactly(1024, 45), class(WAND)) }
		end, number = { 15, 1, 100, 1 }, read = function(s) return math.floor((tonumber(s) or 1) * 100 - 100 + 0.5) end },
		{ "wandod", "Wand of OD (over damage) at least", function(n) return require("tinker").od_rules(n) end, number = { 5, 1, 7, 1 } },
		{ "slayer", "Any slayer", function() return { keep(at_least(1, 166), class(WAND)), keep(at_least(1, 166), class(1)), keep(at_least(1, 166), class(9)) } end },
		{ "rend", "Any rend", function() return { keep({ 11, { tostring(RENDS), "179" } }) } end },
		{ "imbue", "Crit strike, crippling blow or armor rend", function() return { keep({ 11, { tostring(IMBUES), "179" } }) } end },
	} },
	{ "Summoning", {
		{ "summon", "Only essences I can use", function(n, _, choice)
			local pat = X.essence_pattern(choice, n)
			if pat == nil then
				C.say("Summoning: Big Brother can't read your mastery. Pick it on the Hunt tab under Pets (Mastery), then turn the pick-up switch on again.")
				return {}
			end
			-- Those of the mastery kept (with a level in the name from that level; with none, all); every other essence
			-- with a level in its name left (below the other ticks).
			return { keep(named(pat)), keep(named(X.unnumbered_pattern(choice))), leave(named("Essence \\(")) }
		end, number = { 150, 15, 600, 5 }, says = "from level", choice = { "my mastery", "Primalist", "Necromancer", "Naturalist" },
		read = function(s) return select(2, essence_read(s)) end,
		read_choice = function(s, was)
			local m = essence_read(s)
			if m ~= nil and was == "my mastery" and X.my_mastery() == m then
				return "my mastery"
			end
			return m
		end, order = -1 },
		{ "essmax", "At most this many essences", function(n)
			-- Two rules of one name, counted together: those with a level in the name and those without. (27 Dec 04:17, "my bag
			-- is filling up": "Acid Maiden Essence" and "Blistered Zombie Essence" were never counted, nor held back.)
			local mine = X.now_on.summon
			local pat = mine and X.essence_pattern(X.choices.summon, X.numbers.summon) or "Essence \\("
			local bare = mine and X.unnumbered_pattern(X.choices.summon) or X.any_unnumbered()
			return { up_to(n, named(pat)), up_to(n, named(bare)) }
		end, number = { 10, 0, 200, 1 }, says = "keep at most", count = true, order = 1 },
	} },
	{ "Other finds", {
		{ "rare", "Rares", function() return { keep(exactly(100686604, 218103850)), keep(exactly(23308, 218103850)) } end },
		{ "peas", "Pyreal peas", function() return { keep(named("^Pyreal Peas?$")) } end },
		{ "aetheria", "Aetheria", function() return { keep(named("Aetheria")) } end },
		{ "cloak", "Cloaks", function() return { keep(named("Cloak"), class(CLOTHING)) } end },
		{ "essence", "Pet essences 180+", function() return { keep(named("Essence \\((180|200)\\)")) } end },
		{ "scroll8", "Level 8 scrolls", function() return { keep(named("Incantation"), class(42)) } end },
		{ "legkey", "Legendary keys", function() return { keep(named("Legendary Key")) } end },
		{ "keys", "All keys", function() return { keep(class(13)) } end },
		{ "auggem", "Blank augmentation gems", function() return { keep(named("^Blank Augmentation Gem$")) } end },
		{ "maps", "Treasure maps", function() return { keep(named("Treasure Map")) } end },
		{ "notes", "Trade notes", function() return { keep(class(15)) } end },
		{ "money", "Pyreals", function() return { keep(class(7)) } end },
		{ "stones", "Mana stones", function() return { keep(class(16)) } end },
		{ "worth", "Anything worth", function(n) return { keep(at_least(n, 19)) } end, number = { 50000, 1000, 1000000, 1000 } },
	} },
	{ "Salvage (goes last, so nothing above is salvaged)", {
		{ "tinksalv", "Salvage for my tinkering plan", function(n)
			return require("tinker").loot_rules(require("tinker").wanted_mats(), n)
		end, number = { 7, 1, 10, 1 } },
		{ "salvage", "Salvage workmanship", function(n)
			return { { action = 2, reqs = { { 5, { tostring(n), "167772169" } }, at_least(1, 131) } } }
		end, number = { 8, 1, 10, 1 }, last = true },
	} },
}
-- Never Loot ------------------------------------------------------------------------------------------
-- What's never picked up, whatever else says to: Legendary cantrips of no use to you, kinds of weapon, and words
-- in a name. Put at the very top of the loot file, above every Always Loot tick, so nothing below keeps them.
-- A cantrip ticked: an item whose Legendaries are all ticked ones is left. One that also has a Legendary you
-- didn't tick is kept (it has something you want; the patterns can't say "only these", so it's kept rather than
-- judged by the rules below).
-- The weapon kinds, by the game's WeaponType (property 353).
X.NEVER_WEAPONS = { { 2, "Swords" }, { 3, "Axes" }, { 4, "Maces" }, { 5, "Spears" }, { 6, "Daggers" }, { 7, "Staves" },
	{ 1, "Unarmed (cestus, knuckles)" }, { 11, "Two-handed" }, { 8, "Bows" }, { 9, "Crossbows" }, { 10, "Thrown (atlatls, darts)" },
	{ 12, "Casters (wands, staves, orbs)" } }
X.NEVER_TITLES = { cantrips = "Never: these Legendaries", weapons = "Never: these weapons", names = "Never: names with" }
X.never = { cantrips = {}, weapons = {}, names = "" }
-- What your clicks change, not in the file yet: { what, key, v } each. What shows is the file's with these on it.
X.never_changes = {}
X.own, X.own_ticks, X.own_never, X.saves = {}, {}, {}, {}
-- The Legendary cantrips there are to tick: what follows "Legendary " in each, and the words its spells start with.
-- (The Gear Builder's, and those no build looks for.)
X.CRAFTS = { { "Alchemy", "Alchemical" }, { "Armor Tinkering", "Armor Tinkering" }, { "Cooking", "Cooking" }, { "Deception", "Deception" },
	{ "Fletching", "Fletching" }, { "Item Tinkering", "Item Tinkering" }, { "Lockpick", "Lockpick" }, { "Magic Item Tinkering", "Magic Item Tinkering" },
	{ "Monster Attunement", "Monster Attunement" }, { "Person Attunement", "Person Attunement" }, { "Salvaging", "Salvaging" },
	{ "Weapon Tinkering", "Weapon Tinkering" } }
local catalog = nil
function X.never_catalog()
	if catalog == nil then
		catalog = {}
		for _, e in ipairs(require("gear").CATALOG) do
			catalog[#catalog + 1] = e
		end
		for _, e in ipairs(X.CRAFTS) do
			catalog[#catalog + 1] = e
		end
		table.sort(catalog, function(a, b) return a[1] < b[1] end)
	end
	return catalog
end
local function bare(w)
	return (string.gsub(w, "%$$", ""))
end
local function esc(w)
	return (string.gsub(w, "[%^%$%(%)%%%.%[%]%*%+%-%?|\\]", "\\%0"))
end
-- The pattern of the ticked cantrips' spells, and of every other known one; or nil with none ticked.
function X.never_patterns()
	local no, yes = {}, {}
	for _, e in ipairs(X.never_catalog()) do
		-- ("Armor$": the ward, not Armor Tinkering.)
		local words = e[2]
		if X.never.cantrips[e[1]] then
			no[#no + 1] = words
		else
			yes[#yes + 1] = words
		end
	end
	if #no == 0 then
		return nil
	end
	return "^Legendary (" .. table.concat(no, "|") .. ")", #yes > 0 and ("^Legendary (" .. table.concat(yes, "|") .. ")") or nil
end
-- The words typed, as a pattern: "Lorica, Gauntlets" -> "(Lorica|Gauntlets)".
function X.never_names_pattern(s)
	local out = {}
	for w in string.gmatch(tostring(s or ""), "[^,;|]+") do
		w = string.gsub(w, "^%s*(.-)%s*$", "%1")
		if w ~= "" then
			out[#out + 1] = esc(w)
		end
	end
	return #out > 0 and ("(" .. table.concat(out, "|") .. ")") or nil
end
function X.never_need()
	return math.max(0, math.min(5, math.floor(tonumber(C.S.never_need) or 1)))
end
-- Changed: the cantrips' rules put again.
function X.set_never_need(n)
	C.S.never_need = math.floor(tonumber(n) or 1)
	C.save()
	for _, e in ipairs(X.never_catalog()) do
		if X.never.cantrips[e[1]] then
			X.set_never("cantrip", e[1], true)
			break
		end
	end
	X.changed = true
end
-- The three sets of rules, last in a send so they land on top. `only`: just these sections.
function X.never_sets(only)
	local sets = {}
	local no, yes = X.never_patterns()
	local r = {}
	if no ~= nil then
		-- (Kept anyway with so many others you didn't tick: yours to say, 0 for never. 1 Jan: "never anything on the Never loot
		-- list, no matter if its 2 or more": one other was enough, and so it kept what nothing else wanted.)
		local need = X.never_need()
		if yes ~= nil and need == 1 then
			r[#r + 1] = keep(spell(no), spell(yes))
		elseif yes ~= nil and need > 1 then
			r[#r + 1] = keep(spell(no), spells(yes, need))
		end
		r[#r + 1] = leave(spell(no))
	end
	if only == nil or only.cantrips then
		sets[#sets + 1] = { title = X.NEVER_TITLES.cantrips, rules = r }
	end
	local w = {}
	for _, k in ipairs(X.NEVER_WEAPONS) do
		if X.never.weapons[k[1]] then
			w[#w + 1] = leave(exactly(k[1], 353))
		end
	end
	if only == nil or only.weapons then
		sets[#sets + 1] = { title = X.NEVER_TITLES.weapons, rules = w }
	end
	local n = X.never_names_pattern(X.never.names)
	if only == nil or only.names then
		sets[#sets + 1] = { title = X.NEVER_TITLES.names, rules = n and { leave(named(n)) } or {} }
	end
	return sets
end
-- Whether the file has been read. (29 Dec 12:19: not read yet, or being read, it was taken for a file with nothing in it; and
-- the next save of any other tick wrote that over the Never Loot picks.)
function X.known()
	local i = X.info
	return i ~= nil and i.why == nil and not i.busy and i.count ~= nil and i.ticks ~= nil
end
-- "^Legendary (Strength|Healing)" as the catalogue's names; nil with a word that isn't one of them.
local function cantrips_of(p)
	local inner = string.match(tostring(p), "^%^?Legendary (.+)$")
	if inner == nil then
		return nil
	end
	local out, any = {}, false
	for w in string.gmatch(string.match(inner, "^%((.*)%)%$?$") or inner, "[^|]+") do
		w = bare(w)
		local best = nil
		for _, e in ipairs(X.never_catalog()) do
			local c = bare(e[2])
			-- (The whole cantrip's name, or the words it starts with. "Armor" is the ward alone.)
			if w == c or e[2] == c and string.sub(w, 1, #c + 1) == c .. " " and not string.find(w, "[%[%]%*%+%?%.]") then
				best = (best == nil or #bare(e[2]) > #bare(best[2])) and e or best
			end
		end
		if best == nil then
			return nil
		end
		out[best[1]], any = true, true
	end
	return any and out or nil
end
-- "(Lorica|Gauntlets)" as "Lorica, Gauntlets"; nil for a pattern that's more than words.
local function names_of(p)
	local inner = string.match(tostring(p), "^%((.*)%)$") or tostring(p)
	local plain = string.gsub(inner, "\\.", "")
	if inner == "" or string.find(plain, "[%^%$%(%)%[%]%*%+%?%.{}\\]") then
		return nil
	end
	return (string.gsub(string.gsub(inner, "|", ", "), "\\(.)", "%1"))
end
local function same_rule(a, b, number)
	if a.action ~= b.action or a.action == 10 and number == nil and tonumber(a.count) ~= tonumber(b.count) or #a.reqs ~= #b.reqs then
		return false
	end
	local function text(q, blank)
		local t = { tostring(q[1]) }
		for i, v in ipairs(q[2] or {}) do
			t[#t + 1] = blank and i == 1 and "#" or tostring(tonumber(v) or v)
		end
		return table.concat(t, "\1")
	end
	local have = {}
	for i, q in ipairs(b.reqs) do
		have[i] = text(q, number and i == 1)
	end
	local n = nil
	for i, q in ipairs(a.reqs) do
		local hit = nil
		for j, h in ipairs(have) do
			if h == text(q) or number and j == 1 and h == text(q, true) then
				hit = j
				break
			end
		end
		if hit == nil then
			return false
		end
		if number and have[hit] == text(b.reqs[1], true) then
			n = q[2][1]
		end
		have[hit] = "\0"
	end
	return true, n
end
-- The file's own rules (none of a tick's), read when the file has changed: what they never pick up shows ticked in Never Loot,
-- those that say just what an Always Loot tick says show ticked there, and all are listed in the two windows. In a task.
function X.read_own()
	if not X.known() or X.own_rev == X.info.rev and X.own_name == X.info.name then
		return
	end
	local list, from = {}, 1
	local rev, name = X.info.rev, X.info.name
	for _ = 1, 60 do
		local ok, v = T.ask("bb_loot", { what = "own", from = from })
		if not ok or type(v) ~= "table" then
			-- (A Tank from before this: only the ticks' own rules are known.)
			return
		end
		for _, r in ipairs(v.rules or {}) do
			list[#list + 1] = { name = r[1], on = r[2], action = tonumber(r[3]), count = r[4], reqs = r[5] or {}, text = r[6] }
		end
		from = v.next
		if from == nil then
			break
		end
		C.breathe(4)
	end
	X.own, X.own_rev, X.own_name = list, rev, name
	local nv, ticks = {}, {}
	for _, r in ipairs(list) do
		C.breathe(1)
		local q = r.reqs[1]
		if r.on and r.action == 0 and #r.reqs == 1 then
			r.never = q[1] == 0 and { "cantrips", cantrips_of(q[2][1]) } or q[1] == 12 and tostring(q[2][2]) == "353" and { "weapons", tonumber(q[2][1]) }
				or q[1] == 1 and tostring(q[2][2] or "1") == "1" and { "names", names_of(q[2][1]) } or nil
			if r.never ~= nil and r.never[1] == "weapons" then
				local there = false
				for _, k in ipairs(X.NEVER_WEAPONS) do
					there = there or k[1] == r.never[2]
				end
				r.never[2] = there and r.never[2] or nil
			end
			if r.never ~= nil and r.never[2] ~= nil then
				nv[#nv + 1] = r
			else
				r.never = nil
			end
		elseif r.on and string.sub(r.name or "", 1, 7) ~= "[Gear] " then
			for id, t in pairs(X.TICKS) do
				-- (One rule, and nothing to choose: only then does the rule say all the tick says.)
				if t.choice == nil and t.words == nil and id ~= "tinksalv" and id ~= "wandod" and id ~= "essmax" and ticks[id] == nil then
					local made = t[3](X.numbers[id])
					if #made == 1 then
						local hit, n = same_rule(r, made[1], t.number and true or nil)
						if hit then
							r.tick = id
							ticks[id] = { text = r.text, n = t.number and (t.read and t.read(n) or tonumber(n)) or nil }
							break
						end
					end
				end
			end
		end
	end
	X.own_never, X.own_ticks = nv, ticks
	X.changed = true
end
local function apply_never(nv, c)
	if c[1] == "cantrip" then
		nv.cantrips[c[2]] = c[3]
	elseif c[1] == "weapon" then
		nv.weapons[c[2]] = c[3]
	else
		nv.names = c[3]
	end
end
-- What the file says is never looted: read back from its rules (Tank's word on the file), the file's own among them.
function X.read_never()
	if not X.known() then
		return
	end
	local nv = { cantrips = {}, weapons = {}, names = "" }
	for _, t in ipairs(X.info.ticks) do
		if t[1] == X.NEVER_TITLES.cantrips then
			for k in pairs(cantrips_of(t[3]) or {}) do
				nv.cantrips[k] = true
			end
		elseif t[1] == X.NEVER_TITLES.weapons then
			local k = tonumber(t[3])
			if k ~= nil then
				nv.weapons[k] = true
			end
		elseif t[1] == X.NEVER_TITLES.names then
			nv.names = names_of(t[3]) or ""
		end
	end
	for _, r in ipairs(X.own_name == X.info.name and X.own_never or {}) do
		if r.never[1] == "cantrips" then
			for k in pairs(r.never[2]) do
				nv.cantrips[k] = true
			end
		elseif r.never[1] == "weapons" then
			nv.weapons[r.never[2]] = true
		elseif not string.find(", " .. nv.names .. ", ", ", " .. r.never[2] .. ", ", 1, true) then
			nv.names = (nv.names ~= "" and (nv.names .. ", ") or "") .. r.never[2]
		end
	end
	for _, c in ipairs(X.never_changes) do
		apply_never(nv, c)
	end
	X.never = nv
end
-- The file's own rules as rows for the two windows: those that leave things (`never`), or those that keep or salvage them.
function X.own_rows(never)
	local rows = {}
	for _, r in ipairs(X.own or {}) do
		if (r.action == 0) == never and r.on then
			local w = {}
			for i, q in ipairs(r.reqs) do
				w[i] = N.words(q)
			end
			rows[#rows + 1] = { string.sub(tostring(r.name), 1, 60), (N.of(N.ACTIONS, r.action) or "?") .. (r.action == 10 and (" " .. tostring(r.count)) or ""),
				string.sub(#w > 0 and table.concat(w, ";  ") or "everything", 1, 200) }
		end
	end
	return rows
end
-- In words, for the Loot tab.
function X.never_summary()
	if not X.known() and next(X.never.cantrips) == nil and next(X.never.weapons) == nil and (X.never.names or "") == "" then
		return "Not read yet: " .. X.status()
	end
	local parts = {}
	local c = {}
	for _, e in ipairs(X.never_catalog()) do
		if X.never.cantrips[e[1]] then
			c[#c + 1] = e[1]
		end
	end
	if #c > 0 then
		parts[#parts + 1] = "Legendary " .. table.concat(c, ", ")
	end
	for _, k in ipairs(X.NEVER_WEAPONS) do
		if X.never.weapons[k[1]] then
			parts[#parts + 1] = k[2]
		end
	end
	if (X.never.names or "") ~= "" then
		parts[#parts + 1] = "names with " .. X.never.names
	end
	return #parts == 0 and "Nothing: your loot file and Always Loot decide." or ("Never picked up: " .. table.concat(parts, "; "))
end

local TICKS = {}
X.numbers, X.words, X.choices = {}, {}, {}
for _, g in ipairs(X.GROUPS) do
	for _, t in ipairs(g[2]) do
		TICKS[t[1]] = t
		t.title = t[2]
		if t.number ~= nil then
			X.numbers[t[1]] = t.number[1]
		end
		if t.words ~= nil then
			X.words[t[1]] = t.words
		end
		if t.choice ~= nil then
			X.choices[t[1]] = t.choice[1]
		end
	end
end
X.TICKS = TICKS

-- Those the player has changed and Tank has not yet: id -> on.
local waiting, sending = {}, false

-- Tank's word on the file; inside a task.
function X.read()
	local ok, v = T.ask("bb_loot_info", {})
	X.info = ok and type(v) == "table" and v or { why = tostring(v) }
	X.read_own()
	X.read_never()
	X.changed = true
	-- (Once: the essences pick-up put again with the rule for essences whose names carry no level.)
	if ok and C.S ~= nil and not C.S.ess_unnumbered and X.tick("summon") then
		C.S.ess_unnumbered = true
		pcall(C.save)
		X.set_tick("summon", true)
	end
	-- (Once: the cap put again with the rule that counts them too.)
	if ok and C.S ~= nil and not C.S.ess_capped and X.tick("essmax") then
		C.S.ess_capped = true
		pcall(C.save)
		X.set_tick("essmax", true)
	end
end

-- Whether a tick is on, and its number, by the file: by a rule the tick made, or one of the file's own that says the same.
function X.tick(id)
	if waiting[id] ~= nil then
		return waiting[id]
	end
	if X.ticked(id) then
		return true
	end
	local o = X.known() and X.own_name == X.info.name and X.own_ticks[id] or nil
	if o ~= nil and o.n ~= nil then
		X.numbers[id] = o.n
	end
	return o ~= nil
end
function X.ticked(id)
	for _, t in ipairs(X.info and X.info.ticks or {}) do
		if t[1] == TICKS[id].title and t[2] then
			local T0 = TICKS[id]
			if T0.choice ~= nil and T0.read_choice ~= nil then
				X.choices[id] = T0.read_choice(t[3], X.choices[id]) or X.choices[id]
			end
			if T0.words ~= nil and T0.read_words ~= nil then
				X.words[id] = T0.read_words(t[3]) or X.words[id]
			end
			local n = T0.number and (T0.count and tonumber(t[4]) or T0.read and T0.read(t[3]) or tonumber(t[3]))
			if n ~= nil then
				X.numbers[id] = n
			end
			return true
		end
	end
	return false
end

function X.status()
	local i = X.info
	if i == nil then
		return "Waiting for Tank"
	elseif i.busy then
		return tostring(i.name) .. ": reading..."
	elseif i.why ~= nil then
		return i.why
	end
	return string.format("%s: %d rules%s", i.name, i.count or 0, (i.changes or 0) > 0 and string.format(", %d change%s not saved", i.changes, i.changes == 1 and "" or "s")
		or i.note and (".  " .. i.note) or "")
end

local function send_ticks()
	if sending then
		return
	end
	sending = true
	C.spawn("loot", function()
		-- A few ticked together are one save.
		local was
		repeat
			was = X.ticked_at
			task.sleep(900)
		until X.ticked_at == was
		-- (Nothing is written over a file that hasn't been read.)
		if not X.known() then
			C.wait_for(function()
				X.read()
				return X.known()
			end, 15)
		end
		if not X.known() then
			sending, waiting, X.never_changes = false, {}, {}
			X.changed = true
			C.say("Loot file: not changed, it couldn't be read (%s).", X.status())
			return
		end
		-- Every tick that is on is put again, those with an order last (or first), so a rule that has to be on top
		-- (a cap) or below the others (leave the rest) stays there.
		local sets, sent, all = {}, {}, {}
		for id, on in pairs(waiting) do
			sent[id] = on
		end
		for gi, g in ipairs(X.GROUPS) do
			for ti, t in ipairs(g[2]) do
				local id = t[1]
				local on
				if sent[id] ~= nil then
					on = sent[id]
				else
					-- (One of the file's own rules stays where it is until you change its tick.)
					on = X.ticked(id)
				end
				if sent[id] ~= nil or on then
					all[#all + 1] = { t = t, on = on, key = (t.order or 0) * 10000 + gi * 100 + ti }
				end
			end
		end
		C.sort(all, function(a, b) return a.key < b.key end)
		X.now_on = {}
		for _, a in ipairs(all) do
			X.now_on[a.t[1]] = a.on
		end
		for _, a in ipairs(all) do
			local t = a.t
			sets[#sets + 1] = { title = t.title, rules = a.on and t[3](X.numbers[t[1]], X.words[t[1]], X.choices[t[1]]) or {}, last = t.last }
		end
		-- Never Loot last: put on top of everything. Only what you changed, and what's in the file already.
		X.read_never()
		local secs, drop, changes = {}, {}, #X.never_changes
		local SEC = { cantrip = "cantrips", weapon = "weapons", names = "names" }
		for _, c in ipairs(X.never_changes) do
			secs[SEC[c[1]]] = true
		end
		for _, r in ipairs(X.own_never) do
			if secs[r.never[1]] then
				drop[#drop + 1] = r.text
			end
		end
		for id in pairs(sent) do
			if X.own_ticks[id] ~= nil then
				drop[#drop + 1] = X.own_ticks[id].text
			end
		end
		for _, t in ipairs(X.info.ticks) do
			for sec, title in pairs(X.NEVER_TITLES) do
				if t[1] == title and not secs[sec] then
					-- (The file's own rules of the kind go in with it, so they're not lost from what shows.)
					secs[sec] = true
					for _, r in ipairs(X.own_never) do
						if r.never[1] == sec then
							drop[#drop + 1] = r.text
						end
					end
				end
			end
		end
		for _, nv in ipairs(X.never_sets(secs)) do
			sets[#sets + 1] = nv
		end
		local ok, said = T.ask("bb_loot", { what = "ticks", sets = sets, drop = drop })
		-- (The last saves, for Collect Logs.)
		local did = {}
		for id, on in pairs(sent) do
			did[#did + 1] = TICKS[id].title .. (on and " on" or " off")
		end
		for i = 1, changes do
			local c = X.never_changes[i]
			did[#did + 1] = "never " .. tostring(c[2] or c[1]) .. " " .. (c[1] == "names" and c[3] or c[3] and "on" or "off")
		end
		X.saves[#X.saves + 1] = string.format("%s %s: %s (%s)", os.date("%H:%M:%S"), tostring(X.info.name), table.concat(did, ", "), tostring(said))
		if #X.saves > 12 then
			table.remove(X.saves, 1)
		end
		for _ = 1, changes do
			table.remove(X.never_changes, 1)
		end
		for id, on in pairs(sent) do
			if waiting[id] == on then
				waiting[id] = nil
			end
		end
		sending = false
		if not ok then
			C.say("Loot file: %s.", tostring(said))
		end
		X.read()
		X.refresh_editor()
		if next(waiting) ~= nil or #X.never_changes > 0 then
			send_ticks()
		end
	end)
end
-- A Never Loot change: `what` "cantrip" (a catalog name), "weapon" (a WeaponType) or "names" (the words).
function X.set_never(what, key, v)
	local c = { what, key, what == "names" and tostring(v or "") or v == true or nil }
	X.never_changes[#X.never_changes + 1] = c
	apply_never(X.never, c)
	X.ticked_at = os.clock()
	X.changed = true
	send_ticks()
end
function X.set_tick(id, on)
	waiting[id] = on
	X.ticked_at = os.clock()
	send_ticks()
end
-- The mastery Tank should summon for: the one picked for Summoning, or "" (the character's own).
-- The Mastery picked (Hunt tab, Pets), as kept in Big Brother's settings; "my mastery" until one is picked.
function X.summon_choice()
	local kept = C.S and C.S.pet_mastery or nil
	if kept ~= nil and kept ~= "" then
		X.choices.summon = kept
	end
	return X.choices.summon or "my mastery"
end
function X.pet_mastery()
	local c = X.summon_choice()
	return (c ~= nil and X.MASTERIES[c] ~= nil) and c or ""
end
-- Tells Tank the mastery, when Tank's differs (`st`, Tank's state).
function X.sync_mastery(st)
	if type(st) == "table" and st.pet_mastery ~= nil and st.pet_mastery ~= X.pet_mastery() then
		T.set("PetMastery", X.pet_mastery())
	end
	-- (And the Pet element, which Tank was never told till 2 Jan.)
	if type(st) == "table" and st.pet_element ~= nil and st.pet_element ~= tostring(C.S.pet_element or "auto") then
		T.set("PetElement", tostring(C.S.pet_element or "auto"))
	end
end
function X.set_choice(id, s)
	local on = X.tick(id)
	X.choices[id] = s
	if id == "summon" then
		-- Kept in Big Brother's own settings: told only to Tank, it was lost whenever Tank wasn't running (RynthAI hunting).
		C.S.pet_mastery = s
		C.save()
		T.set("PetMastery", X.pet_mastery())
	end
	if on then
		X.set_tick(id, true)
	end
end
function X.set_words(id, s)
	local on = X.tick(id)
	X.words[id] = s
	if on then
		X.set_tick(id, true)
	end
end
function X.set_number(id, n)
	local on = X.tick(id)
	X.numbers[id] = n
	if on then
		X.set_tick(id, true)
	end
end

local function tell(args)
	C.spawn("loot", function()
		local ok, said = T.ask("bb_loot", args)
		C.say("Loot file: %s.", tostring(said))
		X.read()
		X.refresh_editor()
	end)
end
function X.undo()
	tell({ what = "undo" })
end
function X.save_as()
	tell({ what = "save_as", to = X.name })
	T.changed = true
end
function X.test()
	local o = game.selection()
	if o == nil then
		C.say("Select an item first: in your pack, on a corpse, or on the ground.")
		return
	end
	C.spawn("loot", function()
		if not o.appraised then
			pawait(act.appraise(o.id))
		end
		local ok, said = T.ask("bb_loot", { what = "test", id = o.id })
		C.say("%s.", tostring(said))
	end)
end

-- The editor ---------------------------------------------------------------------------------------

local win, open = nil, false
-- What is shown: the words looked for, the page's first, its rows and how many there are; the rule chosen, its
-- number, and which of its conditions.
local E = { find = "", from = 1, rows = {}, total = 0, i = nil, rule = nil, cond = nil, note = "", other = false }

local OTHER = "Another (by number)"
local function field(id, f, value)
	local list = f[2] == "int" and N.INTS or f[2] == "float" and N.FLOATS or f[2] == "class" and N.CLASSES or nil
	if list == nil then
		return { ui.input{ id = id, text = f[1], value = value, grow = 1 } }
	end
	local options = N.names(list)
	table.insert(options, OTHER)
	local name = not E.other and N.of(list, tonumber(value)) or OTHER
	local out = { ui.choice{ id = id .. "_pick", text = f[1], options = options, value = name, grow = 1 } }
	if name == OTHER then
		table.insert(out, ui.input{ id = id, text = "Number", value = value, grow = 1 })
	end
	return out
end

local function cond_rows()
	local out = {}
	for _, q in ipairs(E.rule and E.rule.reqs or {}) do
		if q[1] ~= 9999 then
			out[#out + 1] = { string.sub(N.words(q), 1, 200) }
		end
	end
	return out
end
-- The conditions without the one that switches a rule off.
local function conds()
	local out = {}
	for _, q in ipairs(E.rule and E.rule.reqs or {}) do
		if q[1] ~= 9999 then
			out[#out + 1] = q
		end
	end
	return out
end
local function rule_rows()
	local rows, at = {}, nil
	for n, r in ipairs(E.rows) do
		local dim = not r[2] and "#A8A29A" or nil
		rows[n] = { tostring(r[1]), { text = r[3], color = dim }, r[2] and r[4] or "Off", { text = r[5], color = dim } }
		at = r[1] == E.i and n or at
	end
	return rows, at
end
local function status()
	if E.note ~= "" then
		return E.note
	end
	local i = X.info
	return i ~= nil and (i.changes or 0) > 0 and string.format("%d change%s not saved yet", i.changes, i.changes == 1 and "" or "s") or i and i.note or ""
end

local function draw()
	local rows, at = rule_rows()
	local last = math.min(E.total, E.from + #E.rows - 1)
	local w = { id = "loot", title = "Loot file: " .. tostring(X.info and X.info.name or ""), width = 112, height = 42, resizable = true,
		ui.row{ ui.button{ id = "le_save", text = "Save Changes" }, ui.button{ id = "le_discard", text = "Discard Changes" },
			ui.label{ id = "le_status", text = status(), color = "#8FC7F0", grow = 1 } },
		ui.row{ ui.input{ id = "le_find", text = "Find", value = E.find, placeholder = "Legendary", grow = 1 },
			ui.label{ id = "le_page", text = E.total > 0 and string.format("%d to %d of %d", E.from, last, E.total) or "none" },
			ui.button{ id = "le_prev", text = "Back", enabled = E.from > 1 }, ui.button{ id = "le_next", text = "More", enabled = last < E.total } },
		ui.list{ id = "le_rules", columns = { { title = "#", width = 5 }, { title = "Rule", width = 30 }, { title = "Does", width = 12 }, { title = "When", grow = 1 } },
			rows = rows, selected = at, height = 12, grow = 1 },
		ui.row{ ui.button{ id = "le_new", text = "New Rule at Top" }, ui.button{ id = "le_copy", text = "Copy" }, ui.button{ id = "le_remove", text = "Delete" },
			ui.button{ id = "le_switch", text = "On / Off" }, ui.button{ id = "le_top", text = "To Top" }, ui.button{ id = "le_up", text = "Up" },
			ui.button{ id = "le_down", text = "Down" } } }
	if E.rule ~= nil then
		local actions = N.names(N.ACTIONS)
		local does = N.of(N.ACTIONS, E.rule.action)
		if does == nil then
			does = "Action " .. tostring(E.rule.action)
			table.insert(actions, does)
		end
		local top = { ui.input{ id = "le_name", text = "Name", value = string.sub(E.rule.name, 1, 200), grow = 1 }, ui.choice{ id = "le_does", text = "", options = actions, value = does } }
		if E.rule.action == 10 then
			table.insert(top, C.ui_number{ id = "le_count", text = "", value = math.max(0, math.min(9999, E.rule.count or 1)), min = 0, max = 9999, step = 1 })
		end
		local list = conds()
		local g = { title = "Rule " .. tostring(E.i) .. ": an item must meet every condition", ui.row(top),
			ui.list{ id = "le_conds", columns = { { title = "Condition", grow = 1 } }, rows = cond_rows(), selected = E.cond, height = 4 },
			ui.row{ ui.button{ id = "le_cond_add", text = "Add Condition" }, ui.button{ id = "le_cond_remove", text = "Remove Condition" } } }
		local q = E.cond ~= nil and list[E.cond] or nil
		if q ~= nil then
			local k = N.kind(q[1])
			if k == nil then
				table.insert(g, ui.label{ text = "This kind of condition can't be changed here." })
			else
				local line = { ui.choice{ id = "le_kind", text = "", options = N.names((function()
					local out = {}
					for n, x in ipairs(N.KINDS) do
						out[n] = { x[1], x[2] }
					end
					return out
				end)()), value = k[2] } }
				for n, f in ipairs(k[3]) do
					for _, node in ipairs(field("le_f" .. n, f, string.sub(q[2][n] or "", 1, 3000))) do
						table.insert(line, node)
					end
				end
				-- Two controls a line, so each has room.
				local row = {}
				for _, node in ipairs(line) do
					row[#row + 1] = node
					if #row == 2 then
						table.insert(g, ui.row(row))
						row = {}
					end
				end
				if #row > 0 then
					table.insert(g, ui.row(row))
				end
				if k[3][1][2] == "text" then
					table.insert(g, ui.label{ text = "Part of a name is enough. | means or, ^ the start, $ the end: ^Legendary |^Epic ", color = "#A8A29A" })
				end
			end
		end
		table.insert(w, ui.group(g))
	end
	win = C.ui_window(w)
end
local function redraw()
	if open then
		local ok, err = pcall(draw)
		if not ok then
			C.say("The loot editor: %s", tostring(err))
		end
	end
end

-- The list and the words by it, set without drawing the window afresh (which the player may be typing in).
local function show_list()
	if not open or win == nil then
		return
	end
	local rows, at = rule_rows()
	local last = math.min(E.total, E.from + #E.rows - 1)
	win:get("le_rules").rows = rows
	win:get("le_rules").selected = at
	win:get("le_page").text = E.total > 0 and string.format("%d to %d of %d", E.from, last, E.total) or "none"
	win:get("le_prev").enabled = E.from > 1
	win:get("le_next").enabled = last < E.total
	win:get("le_status").text = status()
end

-- Asked of Tank one after another, in order.
local queue, busy = {}, false
local function ask(args, after)
	table.insert(queue, { args, after })
	if busy then
		return
	end
	busy = true
	C.spawn("loot", function()
		while #queue > 0 do
			local q = table.remove(queue, 1)
			if q[1].text ~= nil and q[1].i == E.i then
				q[1].text = E.text
			end
			local ok, v = T.ask("bb_loot", q[1])
			E.note = ok and "" or tostring(v)
			local good, err = pcall(function()
				if q[2] ~= nil then
					q[2](ok, v)
				end
			end)
			if not good then
				C.say("The loot editor: %s", tostring(err))
			end
		end
		busy = false
	end)
end

local function list(then_do)
	ask({ what = "list", find = E.find, from = E.from }, function(ok, v)
		if ok then
			E.rows, E.total = v.rows or {}, v.total or 0
		end
		X.read()
		if then_do ~= nil then
			then_do()
		end
		show_list()
	end)
end
local function choose(i)
	if i == nil then
		E.i, E.rule, E.cond = nil, nil, nil
		redraw()
		return
	end
	ask({ what = "rule", i = i }, function(ok, v)
		if ok then
			for n, q in ipairs(v.reqs or {}) do
				v.reqs[n] = { q[1], q[2] or {} }
			end
			v.reqs = v.reqs or {}
			E.text, v.text = v.text, nil
			E.i, E.rule, E.cond, E.other = i, v, #v.reqs > 0 and v.reqs[1][1] ~= 9999 and 1 or nil, false
		end
		redraw()
	end)
end

-- The rule as its fields hold it, sent once the typing stops (or before anything else is done).
local dirty = 0
local function flush()
	if dirty == 0 or E.rule == nil then
		return
	end
	dirty = 0
	local i = E.i
	local rule = E.rule
	ask({ what = "put", i = i, rule = rule, text = E.text }, function(ok, v)
		if ok then
			if E.rule == rule then
				E.text = v.text
			end
			for n, r in ipairs(E.rows) do
				if r[1] == i and v.row ~= nil then
					E.rows[n] = v.row
				end
			end
		end
		X.read()
		if open and win ~= nil then
			show_list()
			if E.rule ~= nil and E.i == i then
				win:get("le_conds").rows = cond_rows()
			end
		end
	end)
end
local function edited()
	dirty = dirty + 1
	C.soon("loot edit", 500, flush)
end

function X.refresh_editor()
	if open then
		-- The rules may stand elsewhere now.
		E.i, E.rule, E.cond = nil, nil, nil
		redraw()
		list()
	end
end

-- The player's press: the window is drawn and shown at once, and filled in as Tank answers.
function X.edit()
	open = true
	E.find, E.from, E.i, E.rule, E.cond, E.note, E.rows, E.total = "", 1, nil, nil, nil, "Reading...", {}, 0
	draw()
	win:show()
	C.spawn("loot", function()
		T.ask("bb_loot", { what = "sync" })
		C.wait_for(function()
			X.read()
			return X.info == nil or not X.info.busy
		end, 10)
		redraw()
		list()
	end)
end

local function step(what)
	return function()
		if E.i == nil then
			E.note = "Click a rule first"
			redraw()
			return
		end
		local i = E.i
		local args = { what = what, i = i, text = E.text }
		if what == "top" or what == "up" or what == "down" then
			args.what, args.to = "move", what == "top" and 1 or what == "up" and i - 1 or i + 1
		end
		ask(args, function(ok, v)
			if not ok then
				redraw()
				return
			end
			if what == "remove" then
				E.i, E.rule, E.cond = nil, nil, nil
			elseif type(v) == "table" and v.i ~= nil then
				E.i = v.i
			end
			list(function()
				if E.i ~= nil then
					choose(E.i)
				end
			end)
		end)
	end
end
local BUTTONS = { le_remove = step("remove"), le_copy = step("copy"), le_switch = step("switch"), le_top = step("top"), le_up = step("up"), le_down = step("down") }
function BUTTONS.le_save()
	ask({ what = "save" }, function(ok, v)
		list(function()
			E.note = ok and "" or tostring(v)
		end)
	end)
end
function BUTTONS.le_discard()
	E.i, E.rule, E.cond = nil, nil, nil
	ask({ what = "discard" }, function()
		-- The file is read again over a few frames.
		C.wait_for(function()
			X.read()
			return X.info == nil or not X.info.busy
		end, 5)
		list()
	end)
end
function BUTTONS.le_new()
	ask({ what = "put", at = 1, rule = { name = "New rule", action = 1, reqs = { { 1, { "Name of the item", "1" } } } } }, function(ok)
		if ok then
			E.find, E.from = "", 1
			list(function() choose(1) end)
		else
			redraw()
		end
	end)
end
function BUTTONS.le_prev()
	E.from = math.max(1, E.from - 60)
	list()
end
function BUTTONS.le_next()
	E.from = E.from + 60
	list()
end
function BUTTONS.le_cond_add()
	if E.rule ~= nil then
		local k = N.KINDS[1]
		-- Before a switch-off, if there is one.
		local at = #conds() + 1
		table.insert(E.rule.reqs, at, { k[1], { k[3][1][3] } })
		E.cond, E.other = at, false
		edited()
		flush()
		redraw()
	end
end
function BUTTONS.le_cond_remove()
	local q = E.cond ~= nil and conds()[E.cond] or nil
	if q ~= nil then
		for n, x in ipairs(E.rule.reqs) do
			if x == q then
				table.remove(E.rule.reqs, n)
				break
			end
		end
		E.cond = nil
		edited()
		flush()
		redraw()
	end
end

-- The window's events: each answers whether it was one.
function X.clicked(e)
	if e.window ~= "loot" then
		return false
	end
	flush()
	local fn = BUTTONS[e.id]
	if fn ~= nil then
		fn()
	end
	return true
end
local finding = 0
function X.change(e)
	if e.window ~= "loot" then
		return false
	end
	local id, v = e.id, e.value
	if id == "le_find" then
		E.find, E.from = v or "", 1
		finding = finding + 1
		C.soon("loot find", 500, list)
		return true
	elseif E.rule == nil then
		return true
	end
	local q = E.cond ~= nil and conds()[E.cond] or nil
	local n, pick = string.match(id, "^le_f(%d+)(.*)$")
	n = tonumber(n)
	if id == "le_name" then
		E.rule.name = v
		edited()
	elseif id == "le_does" then
		E.rule.action = N.number(N.ACTIONS, v) or E.rule.action
		E.rule.count = E.rule.count or 1
		edited()
		redraw()
	elseif id == "le_count" then
		E.rule.count = v
		edited()
	elseif q ~= nil and id == "le_kind" then
		local k = N.kind_named(v)
		if k ~= nil and k[1] ~= q[1] then
			q[1], q[2] = k[1], {}
			for j, f in ipairs(k[3]) do
				q[2][j] = f[3]
			end
			E.other = false
			edited()
			redraw()
		end
	elseif q ~= nil and n ~= nil and pick == "_pick" then
		local f = N.kind(q[1])[3][n]
		local l = f[2] == "int" and N.INTS or f[2] == "float" and N.FLOATS or N.CLASSES
		E.other = v == OTHER
		if not E.other then
			q[2][n] = tostring(N.number(l, v))
			edited()
		end
		redraw()
	elseif q ~= nil and n ~= nil then
		q[2][n] = v
		local f = N.kind(q[1])[3][n]
		-- Half a number typed is not sent.
		if f[2] == "text" or tonumber(v) ~= nil then
			edited()
		end
	end
	return true
end
function X.selected(e)
	if e.window ~= "loot" then
		return false
	end
	flush()
	local row = e.rows and e.rows[1]
	if e.id == "le_rules" then
		local r = E.rows[row or 0]
		if r ~= nil then
			choose(r[1])
		end
	elseif e.id == "le_conds" then
		E.cond, E.other = row, false
		redraw()
	end
	return true
end
function X.closed(e)
	if e.window == "loot" then
		flush()
		open = false
	end
end

return X
