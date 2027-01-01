-- The Gear Builder: reads the character (how it fights, its skills, its level and Arcane Lore), works out what
-- gear it should be building towards, shows what it wears against that, and makes a loot profile of it that
-- keeps only what the character can wield and activate. Its own window; opened from the Loot tab.

local C = require("core")
local T = require("tank")
local N = require("lootwords")
local G = { char = nil, worn = nil, rows = {}, picked = nil, status = "Press Read Character", changed = true }

-- What fights, by the skill: its number (Skill), the kind of weapon and the item class of it.
local FIGHT = {
	{ "Void Magic", 43, "magic" }, { "War Magic", 34, "magic" },
	{ "Two Handed Combat", 41, "melee" }, { "Heavy Weapons", 44, "melee" }, { "Light Weapons", 45, "melee" },
	{ "Finesse Weapons", 46, "melee" }, { "Missile Weapons", 47, "missile" },
}
local WEAPON = { magic = { 31, "Caster" }, melee = { 1, "Melee weapon" }, missile = { 9, "Missile weapon" } }
-- The words a skill's cantrips are known by (Legendary ... ).
local CANTRIP = {
	["Void Magic"] = "Void Magic", ["War Magic"] = "War Magic", ["Life Magic"] = "Life Magic",
	["Creature Enchantment"] = "Creature Enchantment", ["Item Enchantment"] = "Item Enchantment",
	["Two Handed Combat"] = "Two Handed", ["Heavy Weapons"] = "Heavy Weapon", ["Light Weapons"] = "Light Weapon",
	["Finesse Weapons"] = "Finesse Weapon", ["Missile Weapons"] = "Missile Weapon", ["Summoning"] = "Summoning",
	["Mana Conversion"] = "Mana Conversion", ["Arcane Lore"] = "Arcane", ["Dual Wield"] = "Dual Wield", ["Shield"] = "Shield",
	["Sneak Attack"] = "Sneak Attack", ["Recklessness"] = "Recklessness", ["Dirty Fighting"] = "Dirty Fighting",
	["Healing"] = "Healing", ["Melee Defense"] = "Invulnerability", ["Missile Defense"] = "Impregnability",
	["Magic Defense"] = "Magic Resistance",
}
G.CANTRIP = CANTRIP
-- Every Legendary cantrip worth looking for: { what it's called after "Legendary ", the words its spells start with,
-- the skill or attribute it's for (to suggest it), where it's found }.
G.CATALOG = {
	{ "Strength", "Strength", attr = "Strength" }, { "Endurance", "Endurance", attr = "Endurance" },
	{ "Coordination", "Coordination", attr = "Coordination" }, { "Quickness", "Quickness", attr = "Quickness" },
	{ "Focus", "Focus", attr = "Focus" }, { "Willpower", "Willpower", attr = "Willpower" },
}
for skill, words in pairs(CANTRIP) do
	G.CATALOG[#G.CATALOG + 1] = { skill, words, skill = skill }
end
for _, w in ipairs({ "Acid", "Bludgeoning", "Flame", "Frost", "Piercing", "Slashing", "Storm" }) do
	G.CATALOG[#G.CATALOG + 1] = { w .. " Ward", w .. " Ward", ward = true }
end
for _, x in ipairs({ { "Armor", "Armor$" }, { "Health Gain", "Health Gain" }, { "Stamina Gain", "Stamina Gain" }, { "Mana Gain", "Mana Gain" },
	{ "Blood Thirst", "Blood Thirst", "weapon" }, { "Spirit Thirst", "Spirit Thirst", "weapon" }, { "Heart Thirst", "Heart Thirst", "weapon" },
	{ "Swift Hunter", "Swift Hunter", "weapon" }, { "Defender", "Defender", "weapon" }, { "Hermetic Link", "Hermetic Link", "weapon" },
	{ "Leadership", "Leadership" }, { "Fealty", "Fealty" }, { "Jumping", "Jumping" }, { "Sprint", "Sprint" } }) do
	G.CATALOG[#G.CATALOG + 1] = { x[1], x[2], where = x[3] }
end
table.sort(G.CATALOG, function(a, b) return a[1] < b[1] end)
-- Skills that help whatever the build, when trained.
local SUPPORT = { "Life Magic", "Creature Enchantment", "Item Enchantment", "Summoning", "Mana Conversion", "Arcane Lore", "Dual Wield", "Shield",
	"Sneak Attack", "Recklessness", "Dirty Fighting", "Healing" }
local DEFENSE = { "Melee Defense", "Missile Defense", "Magic Defense" }
-- The attributes a way of fighting leans on.
local ATTRS = {
	["Void Magic"] = { "Focus", "Willpower" }, ["War Magic"] = { "Focus", "Willpower" },
	-- (Retail's own: two handed, heavy and light are (Strength + Coordination) / 3 with damage by Strength; finesse is
	-- (Coordination + Quickness) / 3 with damage by Coordination. Endurance for health.)
	["Two Handed Combat"] = { "Strength", "Coordination", "Endurance" }, ["Heavy Weapons"] = { "Strength", "Coordination", "Endurance" },
	["Light Weapons"] = { "Strength", "Coordination", "Endurance" }, ["Finesse Weapons"] = { "Coordination", "Quickness", "Endurance" },
	["Missile Weapons"] = { "Coordination", "Quickness" },
}
-- The set a way of fighting starts from (a guess: any set can be chosen, by name or number).
-- (The Conquest wiki's starter suit: Adept for mages, Hearty for melee, Dexterous for archers, with 5 Defender pieces.)
local SET_FOR = { magic = 14, melee = 19, missile = 20 }
local DEFENDER = 16
-- A suit is built on armor with Legendary attributes first, the rest filled in around them (Conquest's players, 28 Dec
-- 2026); loot armor's own ratings go to 2 (retail). Dedication is the one set worth more than 5 pieces: retail
-- 9 for all of its +15, 6 on Conquest since May 2026 (its wiki).
local ATTR_WORDS = { "Strength", "Endurance", "Quickness", "Coordination", "Focus", "Willpower" }
local ATTR_SPELL = "^Legendary (" .. table.concat(ATTR_WORDS, "|") .. ")$"
G.DEDICATION, G.SET_MOST, G.DEDICATION_MOST = 30, 5, 6
function G.is_attr(name)
	for _, a in ipairs(ATTR_WORDS) do
		if a == name then
			return true
		end
	end
	return false
end
-- Imbues: the rends, and crit strike, crippling blow and armor rend (ImbuedEffectType flags).
local ELEMENT_RENDS, NETHER_REND, STRIKES = 0x8 + 0x10 + 0x20 + 0x40 + 0x80 + 0x100 + 0x200, 0x4000, 0x1 + 0x2 + 0x4
local MARK = "[Gear] "

-- Saved for the character: what was turned off, the numbers, the set, the player's own wishes, the file's name.
-- Pyreal hands back a copy at every read of a store: read once per character, changed here, written back whole.
local held, held_for = nil, nil
local function saved()
	local who = game.player and game.player.name
	if held ~= nil and held_for == who then
		return held
	end
	local s = store.character.bigbrother_gear
	if type(s) ~= "table" then
		s = { off = {}, on = {}, n = {}, set = nil, mine = {}, file = nil, keep = true, made = {} }
		store.character.bigbrother_gear = s
	end
	held, held_for = s, who
	return s
end
local function save()
	store.character.bigbrother_gear = saved()
end

-- Conditions, as loot files have them.
local function spell(p) return { 0, { p } } end
local function named(p) return { 1, { p, "1" } } end
local function class(n) return { 7, { tostring(n) } } end
local function at_least(v, k) return { 3, { tostring(v), tostring(k) } } end
local function at_most(v, k) return { 2, { tostring(v), tostring(k) } } end
local function exactly(v, k) return { 12, { tostring(v), tostring(k) } } end
local function flags(v, k) return { 11, { tostring(v), tostring(k) } } end
local function decimal(v, k) return { 5, { string.format("%.4f", v), tostring(k) } } end

-- The character -------------------------------------------------------------------------------------

-- Your buffed numbers: the highest each skill, attribute and maximum vital has been seen, kept for the
-- character. Whether you can use a piece is always judged buffed, though you may not be buffed right now
-- (base requirements still go by base, as in the game). (Read once per character: Pyreal hands back copies.)
local buffed, buffed_for = nil, nil
local function buffed_book()
	local who = game.player and game.player.name
	if buffed == nil or buffed_for ~= who then
		local ok, b = pcall(function() return store.character.bigbrother_buffed end)
		buffed = (ok and type(b) == "table") and b or {}
		buffed.skills, buffed.attrs, buffed.vitals = buffed.skills or {}, buffed.attrs or {}, buffed.vitals or {}
		buffed_for = who
	end
	return buffed
end
-- The higher of now and the best seen; a new best is kept. Answers the number to judge by.
local function at_best(part, name, now)
	now = tonumber(now) or 0
	local b = buffed_book()
	local best = tonumber(b[part][name]) or 0
	if now > best then
		b[part][name] = now
		b.dirty = true
		return now
	end
	return best
end

-- After a respec the best seen is someone else's: a skill trained then and not now, or an attribute's own points moved
-- away (enlightening does both). All of it begins again; vitae and buffs change neither.
local function respecced()
	local b, moved = buffed_book(), false
	b.base, b.train = b.base or {}, b.train or {}
	local any = false
	for _, sk in ipairs(game.player.skills or {}) do
		local on = sk.training == "specialized" and 2 or sk.training == "trained" and 1 or 0
		any = any or on > 0
		if sk.name ~= nil then
			moved = moved or (b.train[sk.name] or 0) > on
		end
	end
	for _, a in ipairs(game.player.attributes or {}) do
		local n = string.lower(tostring(a.name or a.id))
		moved = moved or (tonumber(a.base) ~= nil and (b.base[n] or 0) > a.base)
	end
	-- (Nothing trained at all: not read yet, or halfway through.)
	if not any then
		return
	end
	-- (Books from before this was kept have no training of their own: a skill's best with the skill now untrained says it.)
	if next(b.train) == nil then
		for _, f in ipairs(FIGHT) do
			for _, sk in ipairs(game.player.skills or {}) do
				moved = moved or (sk.name == f[1] and sk.training == "untrained" and (tonumber(b.skills[f[1]]) or 0) > (sk.current or 0) + 100)
			end
		end
	end
	if moved then
		b.skills, b.attrs, b.vitals = {}, {}, {}
		b.dirty = true
	end
	for _, sk in ipairs(game.player.skills or {}) do
		if sk.name ~= nil then
			local on = sk.training == "specialized" and 2 or sk.training == "trained" and 1 or 0
			if b.train[sk.name] ~= on then
				b.train[sk.name], b.dirty = on, true
			end
		end
	end
	for _, a in ipairs(game.player.attributes or {}) do
		local n = string.lower(tostring(a.name or a.id))
		if tonumber(a.base) ~= nil and b.base[n] ~= a.base then
			b.base[n], b.dirty = a.base, true
		end
	end
end

function G.read_char()
	respecced()
	local skills = {}
	local by_id = {}
	for _, sk in ipairs(game.player.skills or {}) do
		if sk.name ~= nil then
			local now = sk.current or sk.base or 0
			skills[sk.name] = { value = at_best("skills", sk.name, now), now = now, base = sk.base or sk.current or 0, training = sk.training or "untrained", id = sk.id }
			if sk.id ~= nil then
				by_id[sk.id] = sk.name
			end
		end
	end
	local best = nil
	for _, f in ipairs(FIGHT) do
		local s = skills[f[1]]
		if s ~= nil and (s.training == "specialized" or s.training == "trained") then
			local rank = (s.training == "specialized" and 100000 or 0) + s.value
			if best == nil or rank > best.rank then
				best = { name = f[1], id = f[2], role = f[3], value = s.value, training = s.training, rank = rank }
			end
		end
	end
	local arcane = skills["Arcane Lore"]
	local attrs = {}
	-- By name, as the host gives them (strength ... self; health, stamina, mana).
	for _, a in ipairs(game.player.attributes or {}) do
		local n = string.lower(tostring(a.name or a.id))
		attrs[n] = { current = at_best("attrs", n, a.current), now = a.current, base = a.base }
	end
	local vitals = {}
	for _, v in ipairs(game.player.vital_stats or {}) do
		local n = string.lower(tostring(v.name or v.id))
		vitals[n] = { current = at_best("vitals", n, v.current), now = v.current, base = v.base }
	end
	local b = buffed_book()
	if b.dirty then
		b.dirty = nil
		pcall(function() store.character.bigbrother_buffed = b end)
	end
	local ok, heritage = pcall(game.player_int, 188)
	local al = game.player.allegiance
	local defense = 0
	for _, d in ipairs(DEFENSE) do
		local sk = skills[d]
		if sk ~= nil and sk.training ~= "untrained" then
			defense = math.max(defense, sk.value)
		end
	end
	G.char = { name = game.player.name or "?", level = game.player.level or 1, skills = skills, by_id = by_id, fight = best,
		arcane = arcane and arcane.value or 0, attrs = attrs, vitals = vitals, heritage = ok and heritage or nil,
		rank = al and al.rank or 0, defense = defense }
	return G.char
end

-- How the character reads, in a line.
function G.summary()
	local c = G.char
	if c == nil then
		return "Press Read Character: Big Brother reads your skills and what you wear."
	end
	local f = c.fight
	local also = {}
	for _, n in ipairs(SUPPORT) do
		local s = c.skills[n]
		if s ~= nil and s.training == "specialized" and (f == nil or f.name ~= n) then
			also[#also + 1] = n
		end
	end
	return string.format("%s, level %d. %s.%s  Arcane Lore %d.", c.name, c.level,
		f and string.format("Fights with %s (%s, %d)", f.name, f.training, f.value) or "No fighting skill trained",
		#also > 0 and ("  Also specialized: " .. table.concat(also, ", ") .. ".") or "", c.arcane)
end

-- What to build towards ------------------------------------------------------------------------------

-- Each wish: { id, group, text (with %d for its number), on, where ("weapon", "wear" or "any"), reqs(n), n, why }.
-- The catalog, and any other Legendary cantrip worn that it doesn't name.
function G.catalog_all()
	local out, words = {}, {}
	for _, e in ipairs(G.CATALOG) do
		out[#out + 1] = e
	end
	for _, it in ipairs(G.worn or {}) do
		for _, sp in ipairs(it.spells) do
			local rest = string.match(sp, "^Legendary (.+)$")
			if rest ~= nil then
				local known = false
				for _, e in ipairs(out) do
					known = known or string.find(sp, "^Legendary " .. e[2]) ~= nil
				end
				if not known and not words[rest] then
					words[rest] = true
					out[#out + 1] = { rest, (string.gsub(rest, "[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) }
				end
			end
		end
	end
	return out
end
-- The ones your build would want: what you fight with and its attributes, your trained defenses, your specialized
-- skills, and the seven wards.
function G.build_wants()
	local c, want = G.char, {}
	if c == nil then
		return want
	end
	local f = c.fight
	for _, e in ipairs(G.CATALOG) do
		local sk = e.skill and c.skills[e.skill]
		if e.ward then
			want[e[1]] = true
		elseif f ~= nil and (e.skill == f.name or (e.attr and (function()
			for _, a in ipairs(ATTRS[f.name] or {}) do
				if a == e.attr then
					return true
				end
			end
			return false
		end)())) then
			want[e[1]] = true
		elseif sk ~= nil and (sk.training == "specialized" or (sk.training == "trained" and (e.skill == "Melee Defense"
			or e.skill == "Missile Defense" or e.skill == "Magic Defense"))) then
			want[e[1]] = true
		end
	end
	return want
end
-- The cantrips you want, by name: your own list once you've changed it, your build's until then.
function G.wants()
	local s = saved()
	if type(s.cwant) == "table" then
		return s.cwant
	end
	return G.build_wants()
end
function G.set_want(name, on)
	local s = saved()
	if type(s.cwant) ~= "table" then
		s.cwant = G.build_wants()
	end
	s.cwant[name] = on and true or nil
	save()
	G.changed = true
end
-- A different way of fighting: the set and the cantrips chosen for the old one are put aside (kept under its name, and
-- back if you go back), and the list is your new build's. Answers true.
function G.respec(old)
	local s = saved()
	s.aside = s.aside or {}
	s.aside[old or "?"] = { cwant = s.cwant, set = s.set }
	local now = G.char and G.char.fight and G.char.fight.role
	local back = now ~= nil and s.aside[now] or nil
	s.cwant, s.set = back and back.cwant or nil, back and back.set or nil
	save()
	G.changed = true
	return true
end
-- Where each cantrip is worn: { name = { item, ... } }.
function G.worn_cantrips()
	local out = {}
	for _, e in ipairs(G.catalog_all()) do
		for _, it in ipairs(G.worn or {}) do
			for _, sp in ipairs(it.spells) do
				if string.find(sp, "^Legendary " .. e[2]) ~= nil then
					out[e[1]] = out[e[1]] or {}
					table.insert(out[e[1]], it.name)
					break
				end
			end
		end
	end
	return out
end
-- An item's Legendary cantrips against what you wear, its OD (a wand), and what you wear in its slot now, for
-- Item Scan: { list = { { name, worn = { item names } or nil, wanted }, ... }, new = count not worn, od, slot = { { name,
-- legendaries } } or nil (nil: its slot unknown) }. `it` is { class, ints, floats, spells (names) }.
function G.legendaries(it)
	local out = { list = {}, new = 0 }
	local want = G.wants()
	local worn_by = {}
	for _, w in ipairs(G.worn or {}) do
		for _, sp in ipairs(w.spells) do
			if string.find(sp, "^Legendary ") then
				worn_by[sp] = worn_by[sp] or {}
				table.insert(worn_by[sp], w.name)
			end
		end
	end
	local function wanted(sp)
		for _, e in ipairs(G.catalog_all()) do
			if want[e[1]] and string.find(sp, "^Legendary " .. e[2]) ~= nil then
				return true
			end
		end
		return false
	end
	for _, sp in ipairs(it.spells or {}) do
		local rest = string.match(sp, "^Legendary (.+)$")
		if rest ~= nil then
			local w = worn_by[sp]
			out.list[#out.list + 1] = { name = rest, worn = w, wanted = wanted(sp) }
			if w == nil then
				out.new = out.new + 1
			end
		end
	end
	local ok, od = pcall(function() return require("tinker").od(it) end)
	out.od = ok and od or nil
	-- Its slot: where it can be worn (ValidLocations), against where each worn item is (CurrentWieldedLocation).
	local can = tonumber((it.ints or {})[9])
	if can ~= nil and can ~= 0 and G.worn ~= nil then
		out.slot = {}
		for _, w in ipairs(G.worn) do
			local at = tonumber(w.ints[10])
			if at ~= nil and at ~= 0 and bit32.band(at, can) ~= 0 then
				local legs = {}
				for _, sp in ipairs(w.spells) do
					local rest = string.match(sp, "^Legendary (.+)$")
					if rest ~= nil then
						legs[#legs + 1] = rest
					end
				end
				out.slot[#out.slot + 1] = { name = w.name, legendaries = legs }
			end
		end
	end
	return out
end
-- The same in words: the Legendaries column, and the In That Slot Now one.
function G.legend_words(L)
	local parts = {}
	for _, l in ipairs(L.list) do
		parts[#parts + 1] = l.name .. (l.worn and (" (you wear one: " .. table.concat(l.worn, ", ") .. ")") or " (new to you)")
			.. (l.wanted and "" or " [not on your list]")
	end
	local legs = #L.list == 0 and "none" or string.format("%d: %s", #L.list, table.concat(parts, "; "))
	if L.od ~= nil then
		legs = string.format("OD%d%s. %s", L.od, L.od >= 5 and " (worth tinkering)" or "", legs)
	end
	local slot
	if L.slot == nil then
		slot = "-"
	elseif #L.slot == 0 then
		slot = "nothing worn there"
	else
		local p = {}
		for _, w in ipairs(L.slot) do
			p[#p + 1] = w.name .. (#w.legendaries > 0 and (" (" .. table.concat(w.legendaries, ", ") .. ")") or " (no Legendary)")
		end
		slot = table.concat(p, "; ")
	end
	return legs, slot
end

G.CSHOW = { "Still looking for", "Wanted", "Worn", "Every one" }
G.cshow = G.CSHOW[1]
-- The Legendary Cantrips list's rows, and the names behind them.
function G.cantrip_rows()
	local rows, names = {}, {}
	if G.worn == nil then
		return { { "", "Press Read Character and Gear first", "" } }, names
	end
	local want, worn = G.wants(), G.worn_cantrips()
	local n_worn, n_look = 0, 0
	for _, e in ipairs(G.catalog_all()) do
		local w, on = worn[e[1]], want[e[1]] == true
		n_worn = n_worn + (w and 1 or 0)
		n_look = n_look + ((on and not w) and 1 or 0)
		local show = G.cshow == "Every one" or (G.cshow == "Worn" and w ~= nil) or (G.cshow == "Wanted" and on)
			or (G.cshow == "Still looking for" and on and w == nil)
		if show then
			rows[#rows + 1] = { "Legendary " .. e[1], w and table.concat(w, ", ") or "not worn",
				on and (w and "Wanted (you have one)" or "Wanted: in your loot profile") or "-" }
			names[#rows] = e[1]
		end
	end
	G.cantrip_counts = { worn = n_worn, looking = n_look }
	if #rows == 0 then
		rows[1] = { "", G.cshow == "Still looking for" and "Nothing: every one you want is worn" or "None", "" }
	end
	return rows, names
end

local function wishes()
	local c, s = G.char, saved()
	local out = {}
	local function add(w)
		out[#out + 1] = w
	end
	if c == nil then
		return out
	end
	local f = c.fight
	if f ~= nil then
		local wp = WEAPON[f.role]
		local imbue, imbue_words = STRIKES + ELEMENT_RENDS, "a rend or imbue"
		if f.name == "Void Magic" then
			imbue, imbue_words = NETHER_REND + STRIKES, "Nether rend or an imbue"
		end
		add({ id = "wpn_leg", group = "Weapon", text = wp[2] .. " with a Legendary cantrip", where = "weapon",
			reqs = function() return { spell("^Legendary ") } end, why = "the best weapons carry Legendary spells" })
		add({ id = "wpn_slayer", group = "Weapon", text = wp[2] .. " with a slayer", where = "weapon",
			reqs = function() return { at_least(1, 166) } end, why = "extra damage against one kind of monster" })
		add({ id = "wpn_imbue", group = "Weapon", text = wp[2] .. " with " .. imbue_words, where = "weapon",
			reqs = function() return { flags(imbue, 179) } end, why = f.name == "Void Magic" and "you need no rend to start; on Conquest Onyx (Void Rend) is a void wand's main imbue, with Yellow Garnet and Turquoise. A triple imbue (mixed gem bag) is wasted on void: its third, the extra strike, does nothing for you"
				or "one main imbue (a rend, Fire Opal, Sunstone or Black Opal); secondary gems stack on it" })
		if f.role == "magic" then
			add({ id = "wpn_bonus", group = "Weapon", text = wp[2] .. " with a damage bonus of %d%% or more", where = "weapon", n = 10,
				reqs = function(n)
					local r = { decimal(1 + n / 100, 152) }
					if f.name == "Void Magic" then
						r[#r + 1] = exactly(1024, 45)
					end
					return r
				end, why = f.name == "Void Magic" and "a Nether caster's damage bonus is your spells' damage" or "a caster's damage bonus is your spells' damage" })
		else
			add({ id = "wpn_dmg", group = "Weapon", text = wp[2] .. " of %d or more damage", where = "weapon", n = 50, on = false,
				reqs = function(n) return { at_least(n, 218103842) } end, why = "its most damage, before buffs" })
		end
	end
	local set = s.set or (f and SET_FOR[f.role]) or 16
	local set_name = N.SETS[set] or ("set " .. set)
	add({ id = "set", group = "Armor set", text = set_name .. " armor", where = "wear",
		reqs = function() return { exactly(set, 265), class(2) } end, why = "a whole set adds its bonus; pick the set on the right" })
	add({ id = "set_leg", group = "Armor set", text = set_name .. " armor with a Legendary cantrip", where = "wear",
		reqs = function() return { exactly(set, 265), class(2), spell("^Legendary ") } end, why = "set pieces worth tinkering" })
	for _, r in ipairs({ { 374, "Crit Damage", "cd" }, { 375, "Crit Damage Resist", "cdr" } }) do
		add({ id = "attr_" .. r[3], group = "Armor set", text = "Armor with a Legendary attribute and " .. r[2] .. " %d", where = "wear", n = 2,
			reqs = function(n) return { class(2), spell(ATTR_SPELL), at_least(n, r[1]) } end,
			why = "attributes first, then fill in the rest around them; 2 is the most loot armor has. Any set: a Dedication gem can make a piece without one Dedication" })
	end
	if set ~= DEFENDER then
		add({ id = "set_def", group = "Armor set", text = "Defender's armor (5 for a starter suit)", where = "wear",
			reqs = function() return { exactly(DEFENDER, 265), class(2) } end, why = "the wiki's starter suit: 5 Defender pieces with a 4-piece class set" })
	end
	-- The Legendary cantrips you want (the Legendary Cantrips list): each looked for by the loot profile.
	local want = G.wants()
	for _, e in ipairs(G.catalog_all()) do
		if want[e[1]] then
			add({ id = "cw_" .. string.gsub(e[1], "%W", ""), group = "Cantrips", text = "Legendary " .. e[1], where = e.where or "any",
				reqs = function() return { spell("^Legendary " .. e[2]) } end, why = "on your Legendary cantrips list" })
		end
	end
	for _, r in ipairs({ { 370, "Damage rating" }, { 374, "Crit damage rating" }, { 371, "Damage resist rating" }, { 375, "Crit damage resist rating" } }) do
		add({ id = "r_" .. r[1], group = "Ratings", text = r[2] .. " %d or more", where = "any", n = 1,
			reqs = function(n) return { at_least(n, r[1]) } end, why = "ratings add up across everything you wear" })
	end
	-- The player's own, for what BigBrother doesn't know (and what new content brings).
	for i, m in ipairs(s.mine) do
		add({ id = "m_" .. i, group = "Yours", text = m.text, where = m.where, mine = i, n = m.n,
			reqs = function(n)
				if m.kind == "spell" then
					return { spell(m.words) }
				elseif m.kind == "name" then
					return { named(m.words) }
				elseif m.kind == "set" then
					return { exactly(m.n, 265) }
				end
				return { at_least(n, m.key) }
			end, why = "added by you" })
	end
	for _, w in ipairs(out) do
		if s.n[w.id] ~= nil and w.n ~= nil and w.mine == nil then
			w.n = s.n[w.id]
		end
		local default = w.on ~= false
		w.on = default and not s.off[w.id] or not default and s.on[w.id] == true
	end
	return out
end

-- The set you're building (the Gear Builder's choice, else your way of fighting's), and its name.
function G.my_set()
	local s = saved()
	local f = G.char and G.char.fight
	local id = s.set or (f and SET_FOR[f.role]) or DEFENDER
	return id, N.SETS[id] or ("set " .. id)
end

-- What is worn --------------------------------------------------------------------------------------

-- Each worn item appraised: { name, class, ints, floats, spells (names) }. Inside a task.
function G.read_worn()
	local me = game.player.id
	local out = {}
	for _, it in ipairs(game.inventory.items()) do
		if it.wielder ~= nil and it.wielder == me then
			local ok, a = pawait(act.appraise(it.id))
			local names = {}
			for _, sid in ipairs(ok and a and a.spells or {}) do
				local sp = type(sid) == "number" and sid > 0 and sid < 0x80000000 and magic.spell(sid) or nil
				if sp ~= nil and sp.name ~= nil then
					names[#names + 1] = sp.name
				end
			end
			out[#out + 1] = { name = it.name or "?", class = it.class, class_id = it.class_id, ints = C.slots(it, ok and a and a.ints or {}),
				floats = ok and a and a.floats or {}, spells = names }
		end
	end
	G.worn = out
	return out
end

local CLASS_OF = { Armor = 2, Clothing = 3, Jewelry = 4, WandStaffOrb = 31, MeleeWeapon = 1, MissileWeapon = 9 }
-- Whether a worn item meets one condition (the wield conditions are not asked: it is worn).
local meets
function meets(q, it)
	local k, b = q[1], q[2]
	local function int(key) return tonumber(it.ints[tonumber(key)] or 0) or 0 end
	if k == 0 then
		-- ("Legendary (Focus|Willpower)", as a loot file has it: each in turn.)
		local pats, a, list, z = { b[1] }, string.match(b[1], "^(.-)%(([^()]*)%)(.*)$")
		if a ~= nil then
			pats = {}
			for w in string.gmatch(list, "[^|]+") do
				pats[#pats + 1] = a .. w .. z
			end
		end
		for _, s in ipairs(it.spells) do
			for _, p in ipairs(pats) do
				local ok, hit = pcall(string.find, s, p)
				if ok and hit then
					return true
				end
			end
		end
		return false
	elseif k == 1 then
		-- (Words as they are, or a file's pattern: "(Lorica|Cloak)", "^Pyreal Peas?$".)
		if string.find(b[1], "[%^%$|]") ~= nil or string.find(b[1], "^%(.*%)$") ~= nil then
			return meets({ 0, { b[1] } }, { spells = { it.name } })
		end
		return string.find(string.lower(it.name), string.lower(b[1]), 1, true) ~= nil
	elseif k == 7 then
		return (it.class_id or CLASS_OF[it.class or ""]) == tonumber(b[1])
	elseif k == 3 then
		return int(b[2]) >= tonumber(b[1])
	elseif k == 2 then
		return int(b[2]) <= tonumber(b[1])
	elseif k == 12 then
		return int(b[2]) == tonumber(b[1])
	elseif k == 11 then
		return bit32.band(int(b[2]), tonumber(b[1])) ~= 0
	elseif k == 4 then
		-- (Workmanship, by its loot file number.)
		local v = tonumber(it.floats[tonumber(b[2])]) or tonumber(b[2]) == 167772169 and tonumber(it.work) or 0
		return v <= tonumber(b[1]) + 0.00005
	elseif k == 9 then
		local n = 0
		for _, s in ipairs(it.spells) do
			if meets({ 0, { b[1] } }, { spells = { s } }) and not ((b[2] or "") ~= "" and meets({ 0, { b[2] } }, { spells = { s } })) then
				n = n + 1
			end
		end
		return n >= (tonumber(b[3]) or 1)
	elseif k == 5 then
		return (tonumber(it.floats[tonumber(b[2])] or 0) or 0) >= tonumber(b[1]) - 0.00005
	end
	return false
end
local function is_weapon(it)
	local c = it.class_id or CLASS_OF[it.class or ""]
	return c == 31 or c == 1 or c == 9
end
-- What is worn of a wish, in words.
local function have(w)
	if G.worn == nil then
		return "?"
	end
	local reqs = w.reqs(w.n)
	local hits, names, sum = 0, {}, 0
	for _, it in ipairs(G.worn) do
		if (w.where ~= "weapon" or is_weapon(it)) and (w.where ~= "wear" or not is_weapon(it)) then
			local all = true
			for _, q in ipairs(reqs) do
				all = all and meets(q, it)
			end
			if all then
				hits = hits + 1
				names[#names + 1] = it.name
			end
		end
	end
	if w.distinct ~= nil then
		-- How many different spells of it are worn.
		local seen, n = {}, 0
		local pat = reqs[1][2][1]
		for _, it in ipairs(G.worn) do
			for _, s in ipairs(it.spells) do
				local ok, hit = pcall(string.find, s, pat)
				if ok and hit and not seen[s] then
					seen[s], n = true, n + 1
				end
			end
		end
		return string.format("%d of %d", n, w.distinct)
	elseif w.group == "Ratings" then
		local key = tonumber(reqs[1][2][2])
		for _, it in ipairs(G.worn) do
			sum = sum + (tonumber(it.ints[key] or 0) or 0)
		end
		return sum > 0 and string.format("%d in all", sum) or "none"
	elseif hits == 0 then
		return "missing"
	elseif w.group == "Armor set" then
		return string.format("%d piece%s", hits, hits == 1 and "" or "s")
	end
	return hits == 1 and names[1] or string.format("%d items", hits)
end

-- The wishes (turned on) an appraised item meets: { name, class, ints, floats, spells (names) }. Answers their words.
function G.matches(it)
	if G.char == nil then
		G.read_char()
	end
	local out = {}
	for _, w in ipairs(wishes()) do
		if w.on and (w.where ~= "weapon" or is_weapon(it)) and (w.where ~= "wear" or not is_weapon(it)) then
			local all = true
			for _, q in ipairs(w.reqs(w.n)) do
				all = all and meets(q, it)
			end
			if all then
				out[#out + 1] = w.n and string.format(w.text, w.n) or w.text
			end
		end
	end
	return out
end

-- The rows of the window's list, and the wishes behind them.
function G.list()
	local rows, ws = {}, wishes()
	for i, w in ipairs(ws) do
		rows[i] = { w.on and "On" or "Off", w.group, w.n and string.format(w.text, w.n) or w.text, have(w), w.why }
	end
	G.wished = ws
	return rows
end

-- The rules --------------------------------------------------------------------------------------------

-- The conditions that keep only what the character can use: wielded by its skill or level, activated by
-- its Arcane Lore. Answers a list of alternatives (a file's rule has no "or": each becomes a rule).
-- An item's three wield requirements (each kind, what it names, how much) and what activates it: the
-- property numbers the client reads them from.
local TRIPLES = { { 158, 159, 160 }, { 270, 271, 272 }, { 273, 274, 275 } }
local function usable(where)
	local c = G.char
	-- Arcane Lore can't be tinkered down, so it is kept to; a defense activation one only to the best defense (Copper and
	-- Silver swap Melee and Missile Defense); rank and heritage are left out: Silk, Teak, Ebony, Porcelain and Satin fix those.
	local function after(list)
		list[#list + 1] = at_most(math.max(0, c.arcane), 109)
		list[#list + 1] = at_most(math.max(0, c.defense), 115)
		-- The second and third requirements: mostly a level, else a skill (by then most of yours are above your level).
		list[#list + 1] = at_most(c.level, 272)
		list[#list + 1] = at_most(c.level, 275)
		return list
	end
	if where == "weapon" and c.fight ~= nil then
		local wp = WEAPON[c.fight.role]
		return { after({ class(wp[1]), exactly(c.fight.id, 159), at_most(c.fight.value, 160) }) }
	end
	local out = {
		-- No wield requirement, or a level one.
		after({ exactly(0, 158) }),
		after({ exactly(7, 158), at_most(c.level, 160) }),
	}
	if where == "wear" then
		for _, o in ipairs(out) do
			table.insert(o, 1, class(2))
		end
	end
	return out
end

-- The rules of every wish turned on; or nil and why.
function G.rules()
	if G.char == nil then
		return nil, "press Read Character first"
	end
	local out = {}
	for _, w in ipairs(G.wished or wishes()) do
		if w.on and (w.where ~= "weapon" or G.char.fight ~= nil) then
			for _, u in ipairs(usable(w.where)) do
				local reqs = {}
				for _, q in ipairs(w.reqs(w.n)) do
					reqs[#reqs + 1] = q
				end
				for _, q in ipairs(u) do
					local dup = false
					for _, h in ipairs(reqs) do
						dup = dup or (h[1] == q[1] and h[2][1] == q[2][1] and h[2][2] == q[2][2])
					end
					if not dup then
						reqs[#reqs + 1] = q
					end
				end
				out[#out + 1] = { name = MARK .. (w.n and string.format(w.text, w.n) or w.text), action = 1, reqs = reqs }
			end
		end
	end
	if #out == 0 then
		return nil, "turn something on first"
	end
	return out
end

-- The short file --------------------------------------------------------------------------------------
-- Only the best, and nothing else (1 Jan 05:47: "I think I am grabbing too many items ... only pick up items that have two or
-- more legendary cantrips that I am looking for, never anything on the Never loot list ... adept gear with good workmanship
-- (no higher than 9) with 2 or more ... high damage caster weapons, but only ones with 1 or more"). One rule counts the
-- cantrips on an item, where the profile above has a rule for each, any one of which keeps it.
G.meets = meets
-- The cantrips that are good on a weapon whatever your list says, by how you fight.
local ON_WEAPON = { magic = { "Spirit Thirst", "Defender", "Hermetic Link" }, melee = { "Blood Thirst", "Heart Thirst", "Defender", "Swift Hunter" },
	missile = { "Blood Thirst", "Heart Thirst", "Defender", "Swift Hunter" } }
-- What else it can keep: the Always Loot ticks, and whether they're on to start with.
G.STRICT_KEEPS = { { "rare", "Rares", true }, { "peas", "Pyreal peas", true }, { "summon", "Essences I can use", false }, { "legkey", "Legendary keys", false } }
function G.strict()
	local s = saved()
	local f = G.char and G.char.fight
	s.strict = type(s.strict) == "table" and s.strict or {}
	local t = s.strict
	t.min, t.setmin, t.work, t.dmg = t.min or 2, t.setmin or 2, t.work or 9, t.dmg or 15
	t.maxdmg, t.plan = t.maxdmg or 0, t.plan or "both"
	if t.weapons == nil then
		t.weapons = true
	end
	t.keep = type(t.keep) == "table" and t.keep or {}
	for _, k in ipairs(G.STRICT_KEEPS) do
		if t.keep[k[1]] == nil then
			t.keep[k[1]] = k[3]
		end
	end
	return t, t.set or G.suit_set(), t.set2
end
-- The suits it can build towards. First a base suit: every Legendary your build wants, on whatever pieces have them; then a set
-- suit to go with your way of fighting. (Conquest's players, and 1 Jan: "build a basic suit with all your legendaries covered
-- for your build and then work on a set suit that matches your build".)
G.PLANS = { { "base", "1. A base suit: my build's Legendaries, any pieces" }, { "set", "2. A set suit" }, { "both", "Both at once" } }
-- The set for your way of fighting: Adept's for mages, Dexterous for archers; for melee Hearty to start, and Dedication (its gems
-- go on pieces with no set) from the level its quest takes.
function G.suit_set()
	local f = G.char and G.char.fight
	if f ~= nil and f.role == "melee" and (G.char.level or 1) >= 225 then
		return G.DEDICATION
	end
	return f ~= nil and SET_FOR[f.role] or DEFENDER
end
function G.plan_words(id)
	for _, p in ipairs(G.PLANS) do
		if p[1] == id then
			return p[2]
		end
	end
	return G.PLANS[3][2]
end
-- The file's name, each suit its own, so several can be kept and picked from under Loot: "Mad-Base", "Mad-Adepts", "Mad-Base-Adepts".
function G.strict_file()
	local t, set = G.strict()
	if type(t.file) == "string" and string.match(t.file, "%S") then
		return t.file
	end
	local parts = { (string.gsub(game.player.name or "My", "[^%w]", "")) }
	if t.plan ~= "set" then
		parts[#parts + 1] = "Base"
	end
	if t.plan ~= "base" then
		parts[#parts + 1] = (string.gsub(N.SETS[set] or ("Set" .. set), "[^%w]", ""))
	end
	return table.concat(parts, "-")
end
-- The cantrips it counts on armor, clothing and jewelry: those you want that aren't on your Never Loot list. Their names, and
-- the words their spells start with.
function G.strict_counts()
	local want, never = G.wants(), require("loot").never.cantrips
	-- (Only what's still missing, when asked.)
	local worn = G.strict().missing and G.worn ~= nil and G.worn_cantrips() or nil
	local names, words = {}, {}
	for _, e in ipairs(G.catalog_all()) do
		if want[e[1]] and not never[e[1]] and e.where ~= "weapon" and not (worn ~= nil and worn[e[1]] ~= nil) then
			names[#names + 1], words[#words + 1] = e[1], e[2]
		end
	end
	return names, words
end
local function any_of(words)
	return "^Legendary (" .. table.concat(words, "|") .. ")"
end
-- Its rules, in order; or nil and why.
function G.strict_rules()
	local X = require("loot")
	if G.char == nil then
		return nil, "press Read Character and Gear first"
	elseif not X.known() then
		return nil, "your loot file is still being read, for your Never Loot list: try again in a moment"
	end
	local t, set, set2 = G.strict()
	local names, words = G.strict_counts()
	if #words < t.min and (t.plan ~= "set" or set == G.DEDICATION) then
		return nil, "fewer cantrips are wanted than it has to find on one piece: pick more in the Legendary cantrips list"
	end
	local out = {}
	local function put(name, r)
		r.name = name
		out[#out + 1] = r
	end
	-- What's never picked up, over everything.
	for _, sec in ipairs({ "names", "weapons", "cantrips" }) do
		for _, s in ipairs(X.never_sets({ [sec] = true })) do
			for _, r in ipairs(s.rules) do
				put("[BB] " .. s.title, r)
			end
		end
	end
	for _, k in ipairs(G.STRICT_KEEPS) do
		local tick = X.TICKS[k[1]]
		if t.keep[k[1]] and tick ~= nil then
			for _, r in ipairs(tick[3](X.numbers[k[1]], X.words[k[1]], X.choices[k[1]]) or {}) do
				put("[BB] " .. tick.title, r)
			end
		end
	end
	local function usables(name, where, cls, reqs)
		for _, u in ipairs(usable(where)) do
			local r = {}
			if cls ~= nil then
				r[1] = class(cls)
			end
			for _, q in ipairs(reqs) do
				r[#r + 1] = q
			end
			for _, q in ipairs(u) do
				r[#r + 1] = q
			end
			put(MARK .. name, { action = 1, reqs = r })
		end
	end
	local count = { 9, { any_of(words), "", tostring(t.min) } }
	local work = t.work < 10 and { 4, { tostring(t.work), "167772169" } } or nil
	local upto = work ~= nil and string.format(", workmanship %d or less", t.work) or ""
	if t.plan ~= "set" then
		for _, c in ipairs({ { 2, "Armor" }, { 3, "Clothing" }, { 4, "Jewelry" } }) do
			usables(string.format("%s with %d+ wanted Legendaries", c[2], t.min), "any", c[1], { count })
		end
	end
	if t.plan ~= "base" then
		for _, id in ipairs({ set, set2 ~= set and set2 or nil }) do
			usables(string.format("%s armor, %d+ Legendaries%s", N.SETS[id] or ("Set " .. id), t.setmin, upto), "any", 2,
				{ exactly(id, 265), { 9, { "^Legendary ", "", tostring(t.setmin) } }, work })
			if id == G.DEDICATION then
				-- (Its gems make a piece with no set Dedication: those are what it's built on.)
				usables(string.format("Armor for a Dedication gem (no set), %d+ wanted Legendaries%s", t.min, upto), "any", 2, { exactly(0, 265), count, work })
			end
		end
	end
	local f = G.char.fight
	if f ~= nil and t.weapons then
		-- On a weapon: one you want, or one that's good on any.
		local w, have = {}, {}
		local never = X.never.cantrips
		for _, x in ipairs(words) do
			w[#w + 1] = x
		end
		for _, x in ipairs(ON_WEAPON[f.role]) do
			if not never[x] and not have[x] then
				w[#w + 1], have[x] = x, true
			end
		end
		local leg = spell(any_of(w))
		if f.role == "magic" then
			local function wand(name, pct, q)
				local r = { q, decimal(1 + pct / 100 - 0.0005, 152) }
				if f.name == "Void Magic" then
					r[#r + 1] = exactly(1024, 45)
				end
				usables(name, "weapon", nil, r)
			end
			wand(string.format("Caster, %d%%+ damage, with a good Legendary", t.dmg), t.dmg, leg)
			-- (Legendary Spirit Thirst is 7% more of it.)
			if t.dmg > 7 and have["Spirit Thirst"] then
				wand(string.format("Caster, %d%%+ damage by its Legendary Spirit Thirst", t.dmg), t.dmg - 7, spell("^Legendary Spirit Thirst"))
			end
		else
			usables(t.maxdmg > 0 and string.format("%s of %d+ damage, with a good Legendary", WEAPON[f.role][2], t.maxdmg) or WEAPON[f.role][2] .. " with a good Legendary",
				"weapon", nil, { leg, t.maxdmg > 0 and at_least(t.maxdmg, 218103842) or nil })
		end
	end
	return out, names
end

-- What stands between the character and an item --------------------------------------------------------

local ATTR_NAMES = { "Strength", "Endurance", "Quickness", "Coordination", "Focus", "Self" }
local VITAL_NAMES = { [1] = "Health", [3] = "Stamina", [5] = "Mana" }
local HERITAGES = { "Aluvian", "Gharu'ndim", "Sho", "Viamontian", "Umbraen", "Gear Knight", "Tumerok", "Lugian", "Empyrean", "Penumbraen",
	"Undead", "Olthoi", "Olthoi (acid)" }
-- The salvage that turns a heritage activation requirement into one heritage (Item Tinkering).
local HERITAGE_SALVAGE = { [1] = "Teak", [2] = "Ebony", [3] = "Porcelain", [4] = "Satin" }
local MELEE_D, MISSILE_D = 6, 7

local function skill_by_id(id)
	local c = G.char
	local name = c.by_id[id]
	return name, name and c.skills[name]
end
local function raise_tip(name, short, base)
	local sk = G.char.skills[name]
	if sk == nil or sk.training == "untrained" then
		return "train " .. name .. " first, then raise it " .. short .. " more"
	end
	return base and string.format("raise %s's base by %d (experience or skill augmentations; buffs don't count)", name, short)
		or string.format("raise %s by %d: experience, buffs, or gear with its cantrips", name, short)
end

-- Each requirement of an appraised item: { what, needs, have, ok, advice }.
function G.check(a, name)
	local c = G.char
	local ints = a.ints or {}
	local out = {}
	-- The skill numbers it asks, for Skill Goals: { skill, need, base, what, ok }.
	local needs = {}
	local function line(what, needs, have, ok, advice)
		out[#out + 1] = { what, tostring(needs), tostring(have), ok, ok and "" or advice }
	end
	for _, t in ipairs(TRIPLES) do
		local kind, sid, d = ints[t[1]], ints[t[2]], ints[t[3]]
		if kind ~= nil and kind ~= 0 and d ~= nil then
			if kind == 1 or kind == 2 then
				local sname, sk = skill_by_id(sid)
				sname = sname or ("skill " .. tostring(sid))
				local have = sk and (kind == 2 and sk.base or sk.value) or 0
				line("Wield: " .. (kind == 2 and "base " or "") .. sname, d, have, have >= d, raise_tip(sname, d - have, kind == 2) ..
					". No salvage lowers a wield requirement")
				needs[#needs + 1] = { skill = sname, need = d, base = kind == 2, what = "wield", ok = have >= d }
			elseif kind == 3 or kind == 4 then
				local an = ATTR_NAMES[sid] or ("attribute " .. tostring(sid))
				local at = c.attrs[string.lower(an)]
				local have = at and (kind == 4 and at.base or at.current) or 0
				line("Wield: " .. (kind == 4 and "base " or "") .. an, d, have, have >= d, string.format("raise %s by %d", an, d - have))
			elseif kind == 5 or kind == 6 then
				local vn = VITAL_NAMES[sid] or ("vital " .. tostring(sid))
				local v = c.vitals[string.lower(vn)]
				local have = v and (kind == 6 and v.base or v.current) or 0
				line("Wield: " .. (kind == 6 and "base " or "") .. "max " .. vn, d, have, have >= d, string.format("raise your maximum %s by %d", vn, d - have))
			elseif kind == 7 then
				line("Wield: level", d, c.level, c.level >= d, string.format("reach level %d (%d to go)", d, d - c.level))
			elseif kind == 8 then
				local sname, sk = skill_by_id(sid)
				sname = sname or ("skill " .. tostring(sid))
				local tr = sk and sk.training or "untrained"
				local rank = tr == "specialized" and 3 or tr == "trained" and 2 or 1
				line("Wield: " .. sname .. " " .. (d >= 3 and "specialized" or "trained"), d >= 3 and "specialized" or "trained", tr, rank >= d,
					(d >= 3 and "specialize " or "train ") .. sname)
			elseif kind == 12 then
				local mine = c.heritage
				line("Wield: heritage", HERITAGES[d] or d, HERITAGES[mine or 0] or "?", mine == d, "only that heritage can wield it; no salvage changes a wield heritage")
			else
				line("Wield: requirement " .. kind, d, "?", true, "")
			end
		end
	end
	local lore = ints[109]
	G.last_lore = lore ~= nil and lore > 0 and { lore = lore, name = name } or G.last_lore
	if lore ~= nil and lore > 0 then
		needs[#needs + 1] = { skill = "Arcane Lore", need = lore, base = false, what = "activate", ok = c.arcane >= lore }
		line("Activate: Arcane Lore", lore, c.arcane, c.arcane >= lore, string.format(
			"raise Arcane Lore by %d: %s, Arcane Enlightenment buffs, a Legendary Arcane Prowess cantrip in your gear, or a Trapped Virindi Essence (Gearcrafting, +8 to +40). No salvage lowers it",
			lore - c.arcane, (c.skills["Arcane Lore"] and c.skills["Arcane Lore"].training ~= "untrained") and "specialize it or add experience" or "train or specialize it"))
	end
	local rank = ints[110]
	if rank ~= nil and rank > 0 then
		line("Activate: allegiance rank", rank, c.rank, c.rank >= rank, "tinker it with Silk salvage (Item Tinkering): it removes the rank requirement")
	end
	local h = ints[188]
	if h ~= nil and h ~= 0 then
		local fix = c.heritage and HERITAGE_SALVAGE[c.heritage]
		line("Activate: heritage", HERITAGES[h] or h, HERITAGES[c.heritage or 0] or "?", c.heritage == h,
			fix and ("tinker it with " .. fix .. " salvage (Item Tinkering): it changes the requirement to " .. HERITAGES[c.heritage])
				or "only Teak, Ebony, Porcelain and Satin change it, to Aluvian, Gharu'ndim, Sho and Viamontian")
	end
	local need, sid = ints[115], ints[176]
	if need ~= nil and need > 0 then
		local sname, sk = skill_by_id(sid)
		sname = sname or ("skill " .. tostring(sid))
		local have = sk and sk.value or 0
		local advice = raise_tip(sname, need - have, false)
		local other = sid == MISSILE_D and MELEE_D or sid == MELEE_D and MISSILE_D or nil
		if other ~= nil then
			local oname, osk = skill_by_id(other)
			if osk ~= nil and osk.value >= need then
				advice = string.format("tinker it with %s salvage (Item Tinkering): it makes it need %s instead, and yours is %d", sid == MISSILE_D and "Copper" or "Silver", oname, osk.value)
			end
		end
		line("Activate: " .. sname, need, have, have >= need, advice)
		needs[#needs + 1] = { skill = sname, need = need, base = false, what = "activate", ok = have >= need }
	end
	for _, p in ipairs({ { 258, 257, ATTR_NAMES, "attrs" }, { 260, 259, VITAL_NAMES, "vitals" } }) do
		local n, id = ints[p[1]], ints[p[2]]
		if n ~= nil and n > 0 then
			local nm = p[3][id] or "?"
			local v = p[4] == "attrs" and c.attrs[string.lower(nm)] or c.vitals[string.lower(nm)]
			local have = v and v.current or 0
			line("Activate: " .. nm, n, have, have >= n, string.format("raise %s by %d", nm, n - have))
		end
	end
	local tinks = ints[171]
	if tinks ~= nil and tinks > 0 then
		line("Tinkered", tinks .. " of 20", "", true, "")
	end
	if #out == 0 then
		line("Requirements", "none", "", true, "")
	end
	G.last_needs = { name = name, list = needs }
	return out
end

-- The selected item checked, into the window; inside a task.
function G.check_selected()
	local o = game.selection()
	if o == nil then
		G.status = "Select an item first: click it in your pack, on a corpse or on the ground."
		G.changed = true
		return
	end
	if G.char == nil then
		G.read_char()
	end
	local ok, a = pawait(act.appraise(o.id))
	if not ok or type(a) ~= "table" then
		G.status = "Couldn't appraise " .. tostring(o.name) .. ": " .. tostring(a)
		G.changed = true
		return
	end
	local lines = G.check(a, o.name)
	local blocked = 0
	G.checked = {}
	for i, l in ipairs(lines) do
		if not l[4] then
			blocked = blocked + 1
		end
		G.checked[i] = { l[4] and "Yes" or "No", l[1], l[2], l[3], l[5] }
	end
	G.status = blocked == 0 and string.format("%s: you can use it.", tostring(o.name))
		or string.format("%s: %d thing%s in the way (see What to do).", tostring(o.name), blocked, blocked == 1 and "" or "s")
	G.changed = true
end

-- The window ------------------------------------------------------------------------------------------

local win = nil
local KINDS = { "Spell name has", "Item name has", "Set number is", "Number at least" }
local WHERES = { "Anything you can use", "Armor", "Your weapon" }
local WHERE_OF = { ["Anything you can use"] = "any", ["Armor"] = "wear", ["Your weapon"] = "weapon" }
local typed = { kind = KINDS[1], words = "", key = 370, n = 1, where = WHERES[1] }

local function set_names()
	local out, ids = {}, {}
	for id in pairs(N.SETS) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	for _, id in ipairs(ids) do
		out[#out + 1] = N.SETS[id]
	end
	return out, ids
end

function G.file_name()
	local s = saved()
	return s.file or ((string.gsub(game.player.name or "My", "[^%w]", "")) .. "-Gear")
end

local function node(id)
	return win ~= nil and win:get(id) or nil
end
function G.refresh()
	if win == nil then
		return
	end
	node("gb_who").text = G.summary()
	node("gb_status").text = G.status
	node("gb_list").rows = G.list()
	node("gb_check").rows = G.checked or {}
	local crows, cnames = G.cantrip_rows()
	node("gb_cantrips").rows = crows
	G.cnames = cnames
	local cc = G.cantrip_counts
	node("gb_ccount").text = cc and string.format("%d Legendary cantrips worn; %d wanted that you don't wear yet.", cc.worn, cc.looking) or ""
	node("gs_words").text = G.strict_words()
	G.changed = false
end
function G.strict_words()
	if G.char == nil then
		return "Press Read Character and Gear first."
	end
	local names = G.strict_counts()
	return string.format("Counts these %d (Want It / Don't Want It in the list above changes them): %s", #names, table.concat(names, ", "))
end

function G.open()
	if win ~= nil then
		win:show()
		return
	end
	local s = saved()
	if G.char == nil then
		G.read_char()
	end
	local names, ids = set_names()
	local cur = N.SETS[s.set or 0] or names[1]
	if s.set == nil and G.char ~= nil and G.char.fight ~= nil then
		cur = N.SETS[SET_FOR[G.char.fight.role]] or cur
	end
	win = C.ui_window{ id = "gear", title = "Gear Builder", width = 130, height = 74, resizable = true,
		ui.label{ id = "gb_who", text = G.summary(), color = "#8FC7F0" },
		ui.row{ ui.button{ id = "gb_read", text = "Read Character and Gear" }, ui.button{ id = "gb_outfit", text = "Suggest My Outfit" }, ui.button{ id = "gb_sifter", text = "Loot Sifter" },
			ui.label{ id = "gb_status", text = G.status, grow = 1 } },
		ui.label{ text = "Suggest My Outfit: reads everything you wear and carry (and what your mules hold) and picks the best piece for each slot for what this list wants.", color = "#A8A29A" },
		ui.list{ id = "gb_list", columns = { { title = "", grow = 0 }, { title = "Kind", grow = 1 }, { title = "Building towards", grow = 3 },
			{ title = "You wear now", grow = 2 }, { title = "Why", grow = 3 } }, rows = G.list(), height = 16 },
		ui.row{ ui.button{ id = "gb_toggle", text = "Turn On/Off" }, C.ui_number{ id = "gb_n", text = "Its number", value = 1, min = 0, max = 100000, step = 1 },
			ui.choice{ id = "gb_set", text = "Armor set", options = names, value = cur }, ui.button{ id = "gb_mine_remove", text = "Remove Mine" } },
		ui.group{ title = "Legendary cantrips: what you wear, and what you're still looking for",
			ui.row{ ui.choice{ id = "gb_cshow", text = "Show", options = G.CSHOW, value = G.cshow },
				ui.label{ id = "gb_ccount", text = "", color = "#8FC7F0", grow = 1 } },
			ui.list{ id = "gb_cantrips", columns = { { title = "Cantrip", grow = 2 }, { title = "Worn on", grow = 3 }, { title = "Loot profile", grow = 2 } },
				rows = {}, height = 8 },
			ui.row{ ui.button{ id = "gb_cwant", text = "Want It" }, ui.button{ id = "gb_cdrop", text = "Don't Want It" },
				ui.button{ id = "gb_cbuild", text = "Back to My Build's" },
				ui.label{ text = "Wanted ones go in the profile you make below (Make Profile and Use It).", color = "#A8A29A", grow = 1 } } },
		ui.group{ title = "Can I use it? Select an item in the game, then check it",
			ui.row{ ui.button{ id = "gb_check_btn", text = "Check Selected Item" },
				ui.label{ text = "Wield and activation requirements against yours, and what gets you there (skill, level, salvage).", color = "#A8A29A", grow = 1 } },
			ui.list{ id = "gb_check", columns = { { title = "OK", grow = 0 }, { title = "Requirement", grow = 2 }, { title = "Needs", grow = 1 },
				{ title = "You", grow = 1 }, { title = "What to do", grow = 6 } }, rows = G.checked or {}, height = 6 } },
		ui.group{ title = "Add your own (for anything Big Brother doesn't know yet)",
			ui.row{ ui.choice{ id = "gb_kind", text = "", options = KINDS, value = typed.kind },
				ui.input{ id = "gb_words", text = "Words", value = "", placeholder = "Legendary Void, Shadow, ...", grow = 1 },
				C.ui_number{ id = "gb_key", text = "Property", value = typed.key, min = 1, max = 999999999, step = 1 },
				C.ui_number{ id = "gb_value", text = "At least / set", value = typed.n, min = 0, max = 100000000, step = 1 } },
			ui.row{ ui.choice{ id = "gb_where", text = "On", options = WHERES, value = typed.where }, ui.button{ id = "gb_add", text = "Add" },
				ui.label{ text = "Property numbers: see Edit Rules' list, e.g. 370 damage rating, 28 armor level.", color = "#A8A29A", grow = 1 } } },
		ui.group{ title = "Quick loot file for a suit (picks up only what the suit needs)",
			ui.label{ text = "First a base suit: every Legendary your build wants, on any pieces. Then the set that suits how you fight.", color = "#A8A29A" },
			ui.row{ ui.choice{ id = "gs_plan", text = "Building", options = (function()
					local o = {}
					for k, p in ipairs(G.PLANS) do
						o[k] = p[2]
					end
					return o
				end)(), value = G.plan_words(G.strict().plan) },
				ui.choice{ id = "gs_set", text = "Set", options = names, value = N.SETS[select(2, G.strict())] or names[1] },
				ui.choice{ id = "gs_settwo", text = "And", options = (function()
					local o = { "No other set" }
					for _, n in ipairs(names) do
						o[#o + 1] = n
					end
					return o
				end)(), value = N.SETS[G.strict().set2 or 0] or "No other set" } },
			ui.row{ C.ui_number{ id = "gs_min", text = "Base: wanted Legendaries on a piece, at least", value = G.strict().min, min = 1, max = 5, step = 1 },
				ui.toggle{ id = "gs_missing", text = "Count only those I don't wear yet", value = G.strict().missing == true } },
			ui.row{ C.ui_number{ id = "gs_setmin", text = "Set: Legendaries of any kind on a piece, at least", value = G.strict().setmin, min = 1, max = 5, step = 1 },
				C.ui_number{ id = "gs_work", text = "Workmanship at most (lower tinkers better; 10: any)", value = G.strict().work, min = 1, max = 10, step = 1 } },
			ui.row{ ui.toggle{ id = "gs_weapons", text = "Weapons for my build too, with a good Legendary", value = G.strict().weapons == true },
				(G.char == nil or G.char.fight == nil or G.char.fight.role == "magic")
					and C.ui_number{ id = "gs_dmg", text = "Damage bonus % at least", value = G.strict().dmg, min = 1, max = 40, step = 1 }
					or C.ui_number{ id = "gs_maxdmg", text = "Most damage at least (0: any)", value = G.strict().maxdmg, min = 0, max = 500, step = 5 } },
			ui.row((function()
				local r = { ui.label{ text = "Also:", color = "#A8A29A" } }
				for _, k in ipairs(G.STRICT_KEEPS) do
					r[#r + 1] = ui.toggle{ id = "gs_k_" .. k[1], text = k[2], value = G.strict().keep[k[1]] == true }
				end
				return r
			end)()),
			ui.label{ id = "gs_words", text = "", color = "#A8A29A" },
			ui.row{ ui.input{ id = "gs_file", text = "File name", value = G.strict_file(), grow = 1 }, ui.button{ id = "gs_make", text = "Make It and Use It" } },
			ui.label{ text = "Each name is its own file: pick between them on the Loot tab (Loot file). Never Loot goes on top, with no exceptions.", color = "#A8A29A" } },
		ui.group{ title = "Make a loot profile of what is turned on",
			ui.row{ ui.input{ id = "gb_file", text = "Profile name", value = G.file_name(), grow = 1 },
				ui.toggle{ id = "gb_keep", text = "Then your usual loot file's rules", value = s.keep ~= false } },
			ui.row{ ui.button{ id = "gb_make", text = "Make Profile and Use It" }, ui.button{ id = "gb_close", text = "Close" },
				ui.label{ text = "Keeps only what you can wield and activate (skill, level, Arcane Lore). Your file isn't changed.",
					color = "#A8A29A", grow = 1 } } },
	}
	win:show()
	G.sets = ids
	if G.worn == nil then
		C.spawn("gear", G.read)
	end
end

-- The character and its gear read anew; inside a task.
function G.read()
	G.status = "Reading your skills and what you wear..."
	G.changed = true
	G.read_char()
	local ok, err = pcall(G.read_worn)
	G.status = ok and string.format("Read %d worn items.", #(G.worn or {})) or ("Couldn't read what you wear: " .. tostring(err))
	G.changed = true
end

local function picked()
	return G.wished and G.wished[G.picked or 0] or nil
end

-- A loot file made by Tank of `rules`, and used. `how`: keep (the usual file's rules after them), only (nothing else in it).
function G.make(file, rules, how)
	local s = saved()
	local name = string.match(file, "^%s*(.-)%s*$")
	local full = string.lower(string.sub(name, -4)) == ".utl" and name or name .. ".utl"
	G.status = "Making " .. full .. "..."
	G.changed = true
	C.spawn("gear", function()
		local ok, said = T.ask("bb_loot", { what = "create", to = name, rules = rules, keep = how.keep == true, only = how.only, replace = s.made[full] == true })
		-- Tank makes it over some frames; asked how it went until it is done.
		if ok then
			ok, said = false, "Tank did not finish making it"
			for _ = 1, 120 do
				task.sleep(500)
				local asked, st = T.ask("bb_loot", { what = "made" })
				if asked and type(st) == "table" and st.done then
					ok, said = st.ok, st.said
					break
				end
			end
		end
		if not ok and string.find(tostring(said), "nothing to do", 1, true) then
			said = "Tank needs updating: install the Tank that came with this Big Brother"
		end
		if ok then
			s.made[full] = true
			save()
		end
		G.status = ok and ("Done: " .. tostring(said) .. ". Edit Rules on the Loot tab shows them; Test Selected Item tries one.") or ("Not made: " .. tostring(said))
		C.say("Gear Builder: %s.", tostring(said))
		G.changed = true
		require("loot").read()
	end)
end

function G.clicked(e)
	if e.window ~= "gear" then
		return false
	end
	local s = saved()
	local id = e.id
	if id == "gb_read" then
		C.spawn("gear", G.read)
	elseif id == "gb_sifter" then
		require("sifter").open()
	elseif id == "gb_outfit" then
		local OF = require("outfit")
		OF.open()
		C.spawn("outfit", OF.all)
	elseif id == "gb_check_btn" then
		C.spawn("gear", G.check_selected)
	elseif id == "gb_cwant" or id == "gb_cdrop" then
		local name = G.cnames and G.cnames[G.cpicked or 0]
		if name == nil then
			C.say("Gear Builder: pick a cantrip in the list first.")
		else
			G.set_want(name, id == "gb_cwant")
			G.cpicked = nil
			C.say("Gear Builder: Legendary %s %s. Make Profile and Use It to put it in your loot profile.", name,
				id == "gb_cwant" and "is wanted" or "is no longer wanted")
		end
	elseif id == "gb_cbuild" then
		s.cwant = nil
		save()
		G.changed = true
		C.say("Gear Builder: your Legendary cantrips list is your build's again.")
	elseif id == "gb_toggle" then
		local w = picked()
		if w == nil then
			C.say("Gear Builder: click a row first.")
		else
			if w.on then
				s.off[w.id], s.on[w.id] = true, nil
			else
				s.off[w.id], s.on[w.id] = nil, true
			end
			save()
			G.changed = true
		end
	elseif id == "gb_mine_remove" then
		local w = picked()
		if w == nil or w.mine == nil then
			C.say("Gear Builder: click one of yours (Kind: Yours) first.")
		else
			table.remove(s.mine, w.mine)
			save()
			G.picked = nil
			G.changed = true
		end
	elseif id == "gb_add" then
		local where = WHERE_OF[typed.where] or "any"
		local m = { kind = ({ ["Spell name has"] = "spell", ["Item name has"] = "name", ["Set number is"] = "set", ["Number at least"] = "int" })[typed.kind],
			words = string.match(typed.words or "", "^%s*(.-)%s*$"), key = math.floor(typed.key or 0), n = math.floor(typed.n or 0), where = where }
		if (m.kind == "spell" or m.kind == "name") and m.words == "" then
			C.say("Gear Builder: type the words first.")
			return true
		end
		if m.kind == "spell" then
			m.text = "Spell named " .. m.words
		elseif m.kind == "name" then
			m.text = "Item named " .. m.words
		elseif m.kind == "set" then
			m.text = (N.SETS[m.n] or ("Set number " .. m.n)) .. " pieces"
		else
			m.text = (N.of(N.INTS, m.key) or ("Property " .. m.key)) .. " %d or more"
		end
		table.insert(s.mine, m)
		save()
		G.changed = true
		C.say("Gear Builder: added %s.", m.kind == "int" and string.format(m.text, m.n) or m.text)
	elseif id == "gb_make" then
		local rules, why = G.rules()
		if rules == nil then
			C.say("Gear Builder: %s.", why)
			return true
		end
		-- The field as it reads now (a typed name may not have been sent as a change yet).
		local typed_name = node("gb_file") and node("gb_file").value
		if type(typed_name) == "string" and string.match(typed_name, "%S") then
			s.file = typed_name
			save()
		end
		G.make(s.file or G.file_name(), rules, { keep = s.keep ~= false })
	elseif id == "gs_make" then
		local have = C.tank and C.tank.version
		if have ~= nil and require("update").newer("0.5.0", tostring(have)) then
			C.say("Gear Builder: this needs Tank 0.5.0, and yours is %s. Update Tank first (sign-in screen, Plugins, Refresh, Update by Tank).", tostring(have))
			return true
		end
		-- (A Never Loot list with "one other saves it" would keep what this file is meant to leave.)
		if C.S.never_need ~= 0 then
			C.S.never_need = 0
			C.save()
		end
		local rules, why = G.strict_rules()
		if rules == nil then
			C.say("Gear Builder: %s.", why)
			return true
		end
		-- (The name as it reads now: typed, it may not have been sent as a change yet.)
		local name = node("gs_file") and node("gs_file").value
		G.make(type(name) == "string" and string.match(name, "%S") and name or G.strict_file(), rules, { only = true })
	elseif id == "gb_close" then
		win:close()
		win = nil
	end
	return true
end

function G.change(e)
	if e.window ~= "gear" then
		return false
	end
	local s = saved()
	local id, v = e.id, e.value
	if id == "gb_cshow" then
		G.cshow, G.cpicked = v, nil
		G.changed = true
		return true
	end
	local part = string.match(tostring(id), "^gs_(%a+)$")
	-- (The name goes with the suit until you type your own.)
	local function renamed()
		save()
		G.strict().file = nil
		if win ~= nil then
			node("gs_file").value = G.strict_file()
		end
		G.changed = true
		return true
	end
	if part == "min" or part == "dmg" or part == "setmin" or part == "work" or part == "maxdmg" then
		G.strict()[part] = math.floor(tonumber(v) or 2)
		save()
		return true
	elseif part == "missing" or part == "weapons" then
		G.strict()[part] = v == true
		save()
		G.changed = true
		return true
	elseif part == "file" then
		G.strict().file = v
		save()
		return true
	elseif part == "plan" then
		for _, p in ipairs(G.PLANS) do
			if p[2] == v then
				G.strict().plan = p[1]
			end
		end
		return renamed()
	elseif part == "set" or part == "settwo" then
		local names, ids = set_names()
		local id2 = nil
		for i, n in ipairs(names) do
			if n == v then
				id2 = ids[i]
			end
		end
		G.strict()[part == "set" and "set" or "set2"] = id2
		return renamed()
	elseif string.find(tostring(id), "^gs_k_") then
		G.strict().keep[string.sub(id, 6)] = v == true
		save()
		return true
	end
	if id == "gb_n" then
		local w = picked()
		if w ~= nil and w.n ~= nil then
			if w.mine ~= nil then
				s.mine[w.mine].n = v
			else
				s.n[w.id] = v
			end
			save()
			G.changed = true
		end
	elseif id == "gb_set" then
		local names, ids = set_names()
		for i, n in ipairs(names) do
			if n == v then
				s.set = ids[i]
			end
		end
		save()
		G.changed = true
	elseif id == "gb_kind" then
		typed.kind = v
	elseif id == "gb_words" then
		typed.words = v or ""
	elseif id == "gb_key" then
		typed.key = v
	elseif id == "gb_value" then
		typed.n = v
	elseif id == "gb_where" then
		typed.where = v
	elseif id == "gb_file" then
		s.file = v
		save()
	elseif id == "gb_keep" then
		s.keep = v == true
		save()
	end
	return true
end

function G.selected(e)
	if e.window ~= "gear" then
		return false
	end
	if e.id == "gb_cantrips" then
		G.cpicked = e.rows and e.rows[1]
	elseif e.id == "gb_list" then
		G.picked = e.rows and e.rows[1]
		local w = picked()
		if w ~= nil and w.n ~= nil and win ~= nil then
			node("gb_n").value = w.n
		end
	end
	return true
end

function G.closed(e)
	if e.window == "gear" then
		win = nil
	end
end

-- Kept up to date while the window is open.
function G.tick()
	if win ~= nil and G.changed then
		G.refresh()
	end
end

return G
