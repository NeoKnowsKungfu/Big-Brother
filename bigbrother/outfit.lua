-- Outfit Suggestions: every piece of gear Big Brother has read (what you wear, your packs, each mule's packs read
-- while logged in on it, and what a trade or a chest showed Item Scan), put together into the outfit worth most:
-- the cantrips your build wants at the best tier, then ratings, armor, tinkering and lower needs; with the next
-- best choices for each slot, and the pieces worth tinkering far (Conquest allows 20 tinkers).
-- Kept in store.world, so a mule's packs read on the mule show when you're back on your main.

local C = require("core")
local O = { status = "Press Read My Gear and Suggest. Your mules: press it once on each (it's kept for every character on the server).", rows = {}, tinks = {},
	changed = true, running = false }

-- The wield and activation numbers kept with each item, so it is checked against whoever asks (G.check reads them).
local REQ = { 158, 159, 160, 270, 271, 272, 273, 274, 275, 109, 110, 188, 115, 176, 257, 258, 259, 260 }
-- Equip slots (EquipMask): one weapon at a time, so every weapon bit counts as one.
local WEAPON_BITS = 0x100000 + 0x400000 + 0x1000000 + 0x2000000
local EITHER = { 0x30000, 0xC0000 } -- a bracelet or a ring goes on either side
local SLOT = {
	{ 0x1, "Head" }, { 0x2, "Shirt (chest)" }, { 0x4, "Shirt (abdomen)" }, { 0x8, "Shirt (upper arms)" }, { 0x10, "Shirt (lower arms)" },
	{ 0x20, "Hands" }, { 0x40, "Pants (upper legs)" }, { 0x80, "Pants (lower legs)" }, { 0x100, "Feet" }, { 0x200, "Chest" },
	{ 0x400, "Abdomen" }, { 0x800, "Upper arms" }, { 0x1000, "Lower arms" }, { 0x2000, "Upper legs" }, { 0x4000, "Lower legs" },
	{ 0x8000, "Neck" }, { 0x10000, "Left wrist" }, { 0x20000, "Right wrist" }, { 0x40000, "Left ring" }, { 0x80000, "Right ring" },
	{ 0x100000, "Weapon" }, { 0x200000, "Shield" }, { 0x4000000, "Trinket" }, { 0x8000000, "Cloak" },
	{ 0x10000000, "Sigil" }, { 0x20000000, "Sigil" }, { 0x40000000, "Sigil" },
}
local GEAR = { Armor = true, Clothing = true, Jewelry = true, MeleeWeapon = true, MissileWeapon = true, WandStaffOrb = true }
local ROLE_KIND = { magic = "caster", melee = "melee", missile = "missile" }
O.AIM = 14

-- Pyreal hands back a copy at every read of a store: the book is read once and kept here, changed here, and
-- written back. Each character's or place's pieces are a store value of their own (a night's loot and a few
-- mules read as one would take longer than a step may), with an index of their names.
local function key_of(name)
	return "bigbrother_outfit_" .. string.gsub(string.lower(tostring(name)), "[^%w]", "_")
end
local function book()
	if O.data ~= nil then
		return O.data
	end
	C.breathe(math.huge)
	local ok, s = pcall(function() return store.world.bigbrother_outfit end)
	if not ok then
		return nil
	end
	if type(s) ~= "table" then
		s = { aim = O.AIM }
	end
	local data = { aim = s.aim, from = {} }
	if type(s.from) == "table" then
		-- Kept whole before 2.17.2: written apart at the next change.
		data.from = s.from
		O.migrate = true
	else
		for _, name in ipairs(s.names or {}) do
			C.breathe(math.huge)
			local okv, v = pcall(function() return store.world[key_of(name)] end)
			if okv and type(v) == "table" then
				data.from[name] = v
			end
		end
	end
	O.data = data
	return data
end
O.book = book
-- Written back: the index, and the one place changed (all of them once, after an older save).
local function keep(which)
	local d = O.data
	if d == nil then
		return
	end
	local function put(name)
		C.breathe(math.huge)
		local v = d.from[name]
		pcall(function() store.world[key_of(name)] = v end)
	end
	if O.migrate then
		O.migrate = false
		for name in pairs(d.from) do
			put(name)
		end
	elseif which ~= nil then
		put(which)
	end
	local names = {}
	for name in pairs(d.from) do
		names[#names + 1] = name
	end
	table.sort(names)
	C.breathe(math.huge)
	pcall(function() store.world.bigbrother_outfit = { aim = d.aim, names = names } end)
end
function O.aim()
	local s = book()
	return math.max(1, math.min(20, tonumber(s and s.aim) or O.AIM))
end
function O.set_aim(n)
	local s = book()
	if s ~= nil then
		s.aim = math.max(1, math.min(20, math.floor(tonumber(n) or O.AIM)))
		keep()
		O.changed = true
	end
end

-- One slot mask as it is used: the weapon bits as one.
function O.mask(m)
	m = tonumber(m) or 0
	if bit32.band(m, WEAPON_BITS) ~= 0 then
		m = bit32.bor(bit32.band(m, bit32.bnot(WEAPON_BITS)), 0x100000)
	end
	return bit32.band(m, bit32.bnot(0x800000)) -- not ammunition
end
function O.slot_words(m)
	local out, seen = {}, {}
	for _, s in ipairs(SLOT) do
		if bit32.band(m, s[1]) ~= 0 and not seen[s[2]] then
			seen[s[2]] = true
			out[#out + 1] = s[2]
		end
	end
	return #out > 0 and table.concat(out, ", ") or "?"
end

-- Cantrips by tier: { { t = 1..4 (Minor, Major, Epic, Legendary), n = the words after the tier } }.
local TIER = { Minor = 1, Major = 2, Epic = 3, Legendary = 4 }
local TIER_SHORT = { "Minor", "Major", "Epic", "Legendary" }
function O.cantrips(spells)
	local out = {}
	for _, sp in ipairs(spells or {}) do
		local w, rest = string.match(tostring(sp), "^(%a+) (.+)$")
		if w ~= nil and TIER[w] ~= nil then
			out[#out + 1] = { t = TIER[w], n = rest }
		end
	end
	return out
end
-- "Legendary: Void Magic Aptitude, Focus; Epic: Willpower".
function O.cant_words(cants)
	local by = {}
	for _, c in ipairs(cants or {}) do
		by[c.t] = by[c.t] or {}
		table.insert(by[c.t], c.n)
	end
	local out = {}
	for t = 4, 1, -1 do
		if by[t] ~= nil then
			out[#out + 1] = TIER_SHORT[t] .. ": " .. table.concat(by[t], ", ")
		end
	end
	return #out > 0 and table.concat(out, "; ") or "none"
end

-- The numbers that make a piece better or worse to wear: ratings, armor, a caster's bonuses, set, needs.
local ST_INTS = { al = 28, lore = 109, wield = 160, set = 265, imbue = 179, d = 370, dr = 371, c = 372, cr = 373, cd = 374, cdr = 375,
	heal = 376, hp = 379, dmg = 44 }
local ST_FLOATS = { emod = 152, mdef = 150, meldef = 29, misdef = 149, manac = 144 }
function O.stats(it)
	local st = {}
	for k, n in pairs(ST_INTS) do
		local v = tonumber((it.ints or {})[n])
		if v ~= nil and v ~= 0 then
			st[k] = v
		end
	end
	for k, n in pairs(ST_FLOATS) do
		local v = tonumber((it.floats or {})[n])
		if v ~= nil and v ~= 0 and v ~= 1 then
			st[k] = v
		end
	end
	return st
end
local RATINGS = { { "d", "D" }, { "dr", "DR" }, { "c", "C" }, { "cr", "CR" }, { "cd", "CD" }, { "cdr", "CDR" }, { "heal", "Heal " }, { "hp", "Health " } }
-- "D2 CDR1, AL 620, +17% damage, Soldier's set, Lore 300, Wield 385".
function O.brief(st)
	st = st or {}
	local out, r = {}, {}
	for _, x in ipairs(RATINGS) do
		if st[x[1]] then
			r[#r + 1] = x[2] .. st[x[1]]
		end
	end
	if #r > 0 then
		out[#out + 1] = table.concat(r, " ")
	end
	if st.al then
		out[#out + 1] = "AL " .. st.al
	end
	if st.dmg then
		out[#out + 1] = "Damage " .. st.dmg
	end
	if st.emod then
		out[#out + 1] = string.format("%+.0f%% damage", (st.emod - 1) * 100)
	end
	if st.mdef then
		out[#out + 1] = string.format("%+.0f%% magic def", (st.mdef - 1) * 100)
	end
	if st.meldef then
		out[#out + 1] = string.format("%+.0f%% melee def", (st.meldef - 1) * 100)
	end
	if st.manac then
		out[#out + 1] = string.format("%+.0f%% mana conv", (st.manac - 1) * 100)
	end
	if st.set then
		local okn, N = pcall(require, "lootwords")
		out[#out + 1] = ((okn and N.SETS and N.SETS[st.set]) or ("set " .. st.set)) .. " set"
	end
	if st.lore then
		out[#out + 1] = "Lore " .. st.lore
	end
	if st.wield then
		out[#out + 1] = "Wield " .. st.wield
	end
	return #out > 0 and table.concat(out, ", ") or "-"
end

-- An item (name, class, ints, floats, spell names) as kept: nil when it isn't gear that goes in a slot.
function O.entry(it, worn)
	if not GEAR[it.class or ""] then
		return nil
	end
	local mask = O.mask((it.ints or {})[9])
	if mask == 0 then
		return nil
	end
	local f = require("tinker").facts(it)
	local req = {}
	for _, k in ipairs(REQ) do
		local v = tonumber((it.ints or {})[k])
		if v ~= nil and v ~= 0 then
			req[tostring(k)] = v
		end
	end
	-- The spells that aren't cantrips, by name (a weapon's or a piece's cast-on spells), for the Sifter.
	local other = {}
	for _, sp in ipairs(it.spells or {}) do
		local w = string.match(tostring(sp), "^(%a+) ")
		if TIER[w or ""] == nil then
			other[#other + 1] = sp
		end
	end
	local st = O.stats(it)
	st.value = tonumber((it.ints or {})[19])
	return { name = it.name or "?", class = it.class, mask = mask, cants = O.cantrips(it.spells), spells = other, st = st, kind = f.kind, done = f.done,
		work = f.work, imbued = f.imbued, element = f.element, od = f.od, req = req, worn = worn and true or nil, loot = it.loot, id = it.id }
end

-- What one source holds, kept (replacing what it held before).
function O.put(from, list, how)
	local s = book()
	if s == nil then
		return
	end
	s.from[from] = { at = os.time(), how = how, list = list }
	keep(from)
	O.changed = true
	pcall(function() require("sifter").stale() end)
end
function O.sources()
	local s = book()
	local out = {}
	for name, v in pairs(s and s.from or {}) do
		out[#out + 1] = { name = name, n = #(v.list or {}), at = v.at, how = v.how }
	end
	C.sort(out, function(a, b) return a.name < b.name end)
	return out
end
function O.forget(from)
	local s = book()
	if s ~= nil and s.from[from] ~= nil then
		s.from[from] = nil
		keep(from)
		O.changed = true
		return true
	end
	return false
end

-- The appraised item, as Item Scan and the gear readers build it.
local function appraised(o)
	local ok, a = pawait(act.appraise(o.id))
	if not ok or type(a) ~= "table" then
		return nil
	end
	local names = {}
	for _, sid in ipairs(a.spells or {}) do
		local sp = type(sid) == "number" and sid > 0 and sid < 0x80000000 and magic.spell(sid) or nil
		if sp ~= nil and sp.name ~= nil then
			names[#names + 1] = sp.name
		end
	end
	local it = { name = o.name or "?", class = o.class, class_id = o.class_id, ints = C.slots(o, a.ints), floats = a.floats or {}, spells = names, id = o.id }
	-- What your loot profile does with it (Tank's own test), for the Loot Sifter's filter.
	local tok, said = require("tank").ask("bb_loot", { what = "test", id = o.id })
	it.loot = tok and string.gsub(tostring(said), "^.-: ", "") or nil
	return it
end
-- Whether your loot profile keeps it, as Tank said it: true, false, or nil when not known.
function O.kept(e)
	local l = e and e.loot
	if l == nil or l == "?" or l == "" then
		return nil
	end
	return not string.find(l, "^left") and l ~= "no"
end

-- Everything this character wears and carries, kept under its name; inside a task.
function O.read_mine()
	if O.running then
		return
	end
	O.running = true
	local me, who = game.player.id, game.player.name or "?"
	local gear = {}
	for _, it in ipairs(game.inventory.items()) do
		if GEAR[it.class or ""] then
			gear[#gear + 1] = it
		end
	end
	local list = {}
	for i, it in ipairs(gear) do
		if C.cancelled then
			break
		end
		O.status = string.format("Reading %s's gear: %d of %d...", who, i, #gear)
		O.changed = true
		local item = appraised(it)
		local e = item and O.entry(item, it.wielder ~= nil and it.wielder == me)
		if e ~= nil then
			list[#list + 1] = e
		end
		task.sleep(150)
	end
	O.put(who, list, "worn and packs")
	O.status = string.format("%s: %d pieces read (worn and in your packs).", who, #list)
	O.running = false
	O.changed = true
	C.say("Outfit: %s", O.status)
end

-- Everything you wear and carry read anew (what you looted since included), then the outfit; inside a task.
function O.all()
	O.read_mine()
	O.work()
end

-- Auto-scan (Settings): a piece of gear you pick up is read and added to your own list; one you sell, give away
-- or drop leaves it; one you put on or take off is marked so.
O.queue = {}
local function mine_list(make)
	local s = book()
	local who = game.player and game.player.name or "?"
	if s == nil then
		return nil
	end
	if s.from[who] == nil and make then
		s.from[who] = { at = os.time(), how = "worn and packs", list = {} }
	end
	return s.from[who]
end
function O.add(e)
	local src = mine_list(true)
	if src == nil or e == nil then
		return
	end
	for i, x in ipairs(src.list) do
		if x.id ~= nil and x.id == e.id then
			src.list[i] = e
			e = nil
			break
		end
	end
	if e ~= nil then
		src.list[#src.list + 1] = e
	end
	src.at = os.time()
	keep(game.player.name or "?")
	O.changed = true
	pcall(function() require("sifter").stale() end)
end
function O.drop(id)
	local src = mine_list(false)
	for i, x in ipairs(src and src.list or {}) do
		if x.id == id then
			table.remove(src.list, i)
			keep(game.player.name or "?")
			pcall(function() require("sifter").stale() end)
			return true
		end
	end
	return false
end
local function worker()
	while #O.queue > 0 do
		local id = table.remove(O.queue, 1)
		local o = game.world:get(id)
		if o ~= nil and GEAR[o.class or ""] then
			local item = appraised(o)
			local e = item and O.entry(item, o.wielder ~= nil and o.wielder == game.player.id)
			if e ~= nil then
				O.add(e)
			end
		end
		task.sleep(300)
	end
	O.working = false
end
C.on("inventory.item_added", function(e)
	if C.S == nil or C.S.sift_auto ~= true or e.id == nil then
		return
	end
	local o = game.world:get(e.id)
	if o == nil or not GEAR[o.class or ""] then
		return
	end
	O.queue[#O.queue + 1] = e.id
	if not O.working then
		O.working = true
		C.spawn("outfit", worker)
	end
end)
-- (Many things leave your packs: components, salvage. Only a list already read is looked at, in a task.)
C.on("inventory.item_removed", function(e)
	if e.id ~= nil and O.data ~= nil then
		local id = e.id
		C.spawn("outfit", function() O.drop(id) end)
	end
end)
C.on("inventory.item_moved", function(e)
	if O.data == nil then
		return
	end
	local src = mine_list(false)
	for _, x in ipairs(src and src.list or {}) do
		if x.id ~= nil and x.id == e.id then
			local o = game.world:get(e.id)
			local worn = o ~= nil and o.wielder ~= nil and o.wielder == game.player.id or nil
			if x.worn ~= worn then
				x.worn = worn
				keep(game.player.name or "?")
				pcall(function() require("sifter").stale() end)
			end
			return
		end
	end
end)

-- Item Scan's items, kept under where they came from (a mule's name, in a trade with it).
function O.from_scan(where, items)
	local from = string.match(where or "", "^the trade with (.+)$") or where or "Item Scan"
	local list = {}
	for _, it in ipairs(items) do
		local e = O.entry(it)
		if e ~= nil then
			list[#list + 1] = e
		end
	end
	if #list > 0 then
		O.put(from, list, "Item Scan")
	end
	return #list
end

-- The suggestion ---------------------------------------------------------------------------------------

-- The catalog name of a cantrip (the words after its tier).
local function catalog_name(rest, cat)
	for _, e in ipairs(cat) do
		if string.find("Legendary " .. rest, "^Legendary " .. e[2]) ~= nil then
			return e[1]
		end
	end
	return rest
end

-- How far a piece can be tinkered at your skill: its tinkers done plus those worth trying; nil when not planned.
function O.reach(e, you)
	if e.kind ~= "armor" and e.kind ~= "melee" and e.kind ~= "missile" and e.kind ~= "caster" then
		return nil
	end
	local TK = require("tinker")
	local ok, steps = pcall(TK.plan, { name = e.name, kind = e.kind, work = e.work, done = e.done or 0, imbued = e.imbued, element = e.element, od = e.od },
		you, nil, nil, TK.bag_w, TK.stop)
	if not ok or type(steps) ~= "table" then
		return nil
	end
	return (e.done or 0) + TK.worth_steps(steps)
end

-- What a piece is worth apart from the wanted cantrips it adds: ratings, armor, a caster's bonuses, other
-- cantrips, how far it tinkers; less for higher needs.
function O.base(p, aim)
	local st, v = p.e.st or {}, 0
	for _, k in ipairs({ "d", "dr", "c", "cr", "cd", "cdr" }) do
		v = v + (st[k] or 0) * 25
	end
	v = v + ((st.heal or 0) + (st.hp or 0)) * 10
	v = v + (st.al or 0) / 10
	for _, k in ipairs({ "emod", "mdef", "meldef", "misdef", "manac" }) do
		if st[k] then
			v = v + (st[k] - 1) * 200
		end
	end
	v = v + p.others * 5
	if p.reach ~= nil then
		v = v + p.reach * 2 + (p.reach >= aim and 30 or 0)
	end
	v = v - (st.lore or 0) / 40 - (st.wield or 0) / 40
	-- Attributes first on armor: between two alike, the one with a Legendary attribute.
	if (st.al or 0) > 0 then
		for _, c in ipairs(p.e.cants or {}) do
			if c.t == 4 and require("gear").is_attr(c.n) then
				v = v + 40
				break
			end
		end
	end
	return v
end

-- Every kept piece with what it gives you: { e, from, wanted (catalog name -> best tier), legs (wanted
-- Legendaries), others (cantrips not wanted), reach, ok, why, base }.
function O.pool()
	local G = require("gear")
	if G.char == nil then
		G.read_char()
	end
	local want, cat = G.wants(), G.catalog_all()
	local okyou, you = pcall(function() return require("tinker").you() end)
	you = okyou and you or {}
	local role = G.char and G.char.fight and ROLE_KIND[G.char.fight.role] or nil
	local me, aim = game.player.name, O.aim()
	local out = {}
	local s = book()
	-- (G.check notes the last item checked, for Skill Goals: put back after.)
	local last_needs, last_lore = G.last_needs, G.last_lore
	for from, v in pairs(s and s.from or {}) do
		for _, e in ipairs(v.list or {}) do
			C.breathe(1)
			-- Kept before every cantrip was: only its Legendaries.
			if e.cants == nil then
				e.cants = {}
				for _, l in ipairs(e.legs or {}) do
					e.cants[#e.cants + 1] = { t = 4, n = l }
				end
			end
			local wanted, legs, others = {}, {}, 0
			for _, c in ipairs(e.cants) do
				local n = catalog_name(c.n, cat)
				if want[n] then
					if (wanted[n] or 0) < c.t then
						wanted[n] = c.t
					end
				else
					others = others + 1
				end
			end
			for n, t in pairs(wanted) do
				if t == 4 then
					legs[#legs + 1] = n
				end
			end
			table.sort(legs)
			local ints = {}
			for k, val in pairs(e.req or {}) do
				ints[tonumber(k)] = val
			end
			local blocked = {}
			local okc, lines = pcall(G.check, { ints = ints }, e.name)
			for _, l in ipairs(okc and lines or {}) do
				if not l[4] then
					blocked[#blocked + 1] = l[1] .. " " .. l[2]
				end
			end
			local weapon = bit32.band(e.mask, 0x100000) ~= 0
			local wrong = weapon and role ~= nil and e.kind ~= role
			local p = { e = e, from = (from == me and e.worn) and "worn" or from, wanted = wanted, legs = legs, others = others,
				reach = O.reach(e, you), ok = #blocked == 0 and not wrong,
				why = wrong and ("not your kind of weapon (" .. tostring(e.kind) .. ")") or table.concat(blocked, ", "), mine = from == me }
			p.base = O.base(p, aim)
			out[#out + 1] = p
		end
	end
	G.last_needs, G.last_lore = last_needs, last_lore
	return out
end

-- What a piece adds over what's covered: each wanted cantrip's tier above the one you'd have (Minor 1 ...
-- Legendary 4), and the cantrips it adds, by name and tier.
local function gain(p, covered)
	local g, new = 0, {}
	for n, t in pairs(p.wanted) do
		local had = covered[n] or 0
		if t > had then
			g = g + (t - had)
			new[#new + 1] = { t = t, n = n }
		end
	end
	return g, new
end
-- Your set: each of its first 5 pieces adds to its bonus, none past them (Dedication: its first 6). `sets.n`: how many
-- the outfit has so far.
O.SET_PIECE = 60
local function in_set(p, sets)
	return sets ~= nil and p.e.st ~= nil and p.e.st.set == sets.id
end
local function value(p, covered, sets)
	local g, new = gain(p, covered)
	if in_set(p, sets) and sets.n < sets.most then
		g = g + O.SET_PIECE / 100
	end
	return g * 100 + p.base + (p.from == "worn" and 5 or 0) + (p.mine and 2 or 0), new
end

-- Where a piece would go with `taken` slots filled: its mask (a ring or bracelet on a free side), or nil.
local function fits(m, taken)
	for _, pair in ipairs(EITHER) do
		if bit32.band(m, pair) == pair then
			local free = bit32.band(pair, bit32.bnot(taken))
			if free == 0 then
				return nil
			end
			local one = bit32.band(free, -free) -- the left side first
			m = bit32.bor(bit32.band(m, bit32.bnot(pair)), one)
		end
	end
	return bit32.band(m, taken) == 0 and m or nil
end

-- The outfit: slot by slot the piece worth most (wanted cantrips above all, then ratings, armor, tinkering,
-- lower needs), each slot with the next best choices. Rows { slot, p, new, alts }, and the wanted uncovered.
function O.suggest(pool)
	local G = require("gear")
	local taken, covered, rows, used = 0, {}, {}, {}
	local id, set_name = G.my_set()
	local sets = { id = id, name = set_name, n = 0, most = id == G.DEDICATION and G.DEDICATION_MOST or G.SET_MOST }
	while true do
		local best, best_m, best_new, best_v = nil, nil, nil, nil
		for i, p in ipairs(pool) do
			if p.ok and not used[i] then
				local m = fits(p.e.mask, taken)
				if m ~= nil then
					local v, new = value(p, covered, sets)
					if best_v == nil or v > best_v then
						best, best_m, best_new, best_v = i, m, new, v
					end
				end
			end
			C.breathe(1)
		end
		if best == nil then
			break
		end
		used[best] = true
		sets.n = sets.n + (in_set(pool[best], sets) and 1 or 0)
		taken = bit32.bor(taken, best_m)
		for _, c in ipairs(best_new) do
			covered[c.n] = c.t
		end
		rows[#rows + 1] = { slot = best_m, p = pool[best], new = best_new, i = best }
	end
	-- The next best for each slot, against what the rest of the outfit covers.
	for _, r in ipairs(rows) do
		local others, cov = bit32.band(taken, bit32.bnot(r.slot)), {}
		for _, o in ipairs(rows) do
			if o ~= r then
				for n, t in pairs(o.p.wanted) do
					if (cov[n] or 0) < t then
						cov[n] = t
					end
				end
			end
		end
		local alts = {}
		for i, p in ipairs(pool) do
			if p.ok and i ~= r.i and not used[i] then
				local m = fits(p.e.mask, others)
				if m ~= nil and bit32.band(m, r.slot) ~= 0 and bit32.band(m, bit32.bnot(r.slot)) == 0 then
					local v, new = value(p, cov, { id = sets.id, n = sets.n - (in_set(r.p, sets) and 1 or 0), most = sets.most })
					alts[#alts + 1] = { p = p, v = v, new = new }
				end
			end
			C.breathe(1)
		end
		C.sort(alts, function(a, b) return a.v > b.v end)
		r.alts = { alts[1], alts[2] }
	end
	C.sort(rows, function(a, b) return a.slot < b.slot end)
	local missing = {}
	for name, on in pairs(G.wants()) do
		if on and (covered[name] or 0) < 4 then
			missing[#missing + 1] = (covered[name] or 0) > 0 and (name .. " (only " .. TIER_SHORT[covered[name]] .. ")") or name
		end
	end
	table.sort(missing)
	return rows, missing, sets
end

-- The pieces with 2 or more wanted Legendary cantrips, best to tinker first.
function O.candidates(pool)
	local aim, out = O.aim(), {}
	for _, p in ipairs(pool) do
		if #p.legs >= 2 then
			out[#out + 1] = p
		end
	end
	C.sort(out, function(a, b)
		local ga, gb = (a.reach or 0) >= aim, (b.reach or 0) >= aim
		if ga ~= gb then
			return ga
		end
		if #a.legs ~= #b.legs then
			return #a.legs > #b.legs
		end
		return (a.reach or 0) > (b.reach or 0)
	end)
	return out
end

local function tink_words(p)
	local e = p.e
	if p.reach == nil then
		return "-" .. ((e.kind == "jewelry" or e.kind == "clothing" or e.kind == nil) and " (not tinkered)" or "")
	end
	local w = e.work and string.format(", work %.0f", e.work) or ""
	local od = e.od and string.format(", OD%d", e.od) or ""
	return string.format("%d of 20 done; worth to %d%s%s", e.done or 0, p.reach, w, od)
end
O.tink_words = tink_words
local function verdict(p, aim)
	if not p.ok then
		return "Can't use: " .. p.why
	end
	if #p.legs < 2 then
		return "Only " .. #p.legs .. " wanted Legendary"
	end
	if p.reach == nil then
		return "Keep it as it is"
	end
	if p.reach >= aim then
		return "Tinker it: good to " .. p.reach
	end
	return string.format("Tinkers stop paying at %d (aim %d)", p.reach, aim)
end
local function wanted_words(p)
	local l = {}
	for n, t in pairs(p.wanted) do
		l[#l + 1] = { t = t, n = n }
	end
	return O.cant_words(l)
end

-- Worked out anew into the two lists; inside a task.
function O.work()
	O.status = "Working out the outfit..."
	O.changed = true
	local G = require("gear")
	G.read_char()
	local pool = O.pool()
	if #pool == 0 then
		O.rows, O.tinks = {}, {}
		O.status = "No armor, clothing, jewelry or weapons found in what you wear and carry."
		O.changed = true
		return
	end
	local aim = O.aim()
	local rows, missing, sets = O.suggest(pool)
	O.rows = {}
	for _, r in ipairs(rows) do
		local p = r.p
		local alts = {}
		for _, a in ipairs(r.alts) do
			alts[#alts + 1] = a.p.e.name .. " (" .. a.p.from .. ")"
		end
		O.rows[#O.rows + 1] = { O.slot_words(r.slot), { text = p.e.name, color = p.from == "worn" and nil or "#8FD18F" }, p.from,
			#r.new > 0 and O.cant_words(r.new) or "-", O.brief(p.e.st), tink_words(p), #alts > 0 and table.concat(alts, "; ") or "-" }
	end
	O.tinks = {}
	for _, p in ipairs(O.candidates(pool)) do
		O.tinks[#O.tinks + 1] = { { text = p.e.name, color = (p.ok and (p.reach or 0) >= aim) and "#8FD18F" or nil }, p.from,
			O.slot_words(p.e.mask), wanted_words(p), tink_words(p), verdict(p, aim) }
	end
	local swaps = 0
	for _, r in ipairs(rows) do
		swaps = swaps + (r.p.from ~= "worn" and 1 or 0)
	end
	O.status = string.format("%d slots filled from %d pieces read; %d not worn now (green). %s set: %d piece%s%s. Not at Legendary yet: %s.", #rows, #pool, swaps,
		sets.name, sets.n, sets.n == 1 and "" or "s", sets.most < 99 and (" of " .. sets.most) or "",
		#missing == 0 and "nothing" or table.concat(missing, ", "))
	O.missing = missing
	O.changed = true
end

-- The window ------------------------------------------------------------------------------------------------
local win = nil
local DIM = "#A8A29A"
local function src_rows()
	if O.data == nil then
		return {}
	end
	local out = {}
	for _, s in ipairs(O.sources()) do
		out[#out + 1] = { s.name, tostring(s.n), s.how or "", s.at and os.date("%b %d %H:%M", s.at) or "" }
	end
	O.src_names = {}
	for i, s in ipairs(O.sources()) do
		O.src_names[i] = s.name
	end
	return out
end
function O.open()
	if win ~= nil then
		win:show()
		return
	end
	win = C.ui_window{ id = "outfit", title = "Outfit Suggestions", width = 170, height = 72, resizable = true,
		ui.label{ text = "Everything you wear and carry (and your mules') put together: the wanted cantrips first (the Gear Builder's list, best tier wins), then your armor set's first 5 pieces, ratings, armor level, tinkering and lower needs. Green: not worn now.", color = DIM },
		ui.row{ ui.button{ id = "of_go", text = "Read My Gear and Suggest" },
			C.ui_number{ id = "of_aim", text = "Tinker aim", value = O.aim(), min = 1, max = 20, step = 1 },
			ui.button{ id = "of_close", text = "Close" }, ui.label{ id = "of_status", text = O.status, grow = 1 } },
		ui.label{ text = "The outfit, slot by slot, with the next best choices for each", color = "#8FC7F0" },
		ui.list{ id = "of_rows", columns = { { title = "Slot", grow = 2 }, { title = "Piece", grow = 3 }, { title = "From", grow = 1 },
			{ title = "Wanted cantrips it adds", grow = 4 }, { title = "Stats", grow = 4 }, { title = "Tinkers", grow = 3 }, { title = "Other choices", grow = 4 } }, rows = O.rows, height = 14 },
		ui.label{ text = "Tinkering candidates: every piece with 2 or more wanted Legendary cantrips, those that tinker to your aim first", color = "#8FC7F0" },
		ui.list{ id = "of_tinks", columns = { { title = "Piece", grow = 3 }, { title = "From", grow = 1 }, { title = "Slot", grow = 2 },
			{ title = "Wanted cantrips", grow = 4 }, { title = "Tinkers", grow = 3 }, { title = "Advice", grow = 3 } }, rows = O.tinks, height = 10 },
		ui.label{ text = "Read from (your mules: log in on each and press Read My Gear and Suggest there once; or Item Scan a trade with it)", color = "#8FC7F0" },
		ui.row{ ui.list{ id = "of_src", columns = { { title = "Character or place", grow = 3 }, { title = "Pieces", grow = 1 }, { title = "How", grow = 2 },
			{ title = "When", grow = 2 } }, rows = src_rows(), height = 5, grow = 1 }, ui.button{ id = "of_forget", text = "Forget It" } },
		ui.label{ text = "Tinkers: worth to N is how far tinkering keeps above the Tinkering Guide's stop chance at your skill (Conquest allows 20).", color = DIM },
	}
	win:show()
	O.changed = true
end
function O.clicked(e)
	if e.window ~= "outfit" then
		return false
	end
	if e.id == "of_go" then
		C.spawn("outfit", O.all)
	elseif e.id == "of_forget" then
		local name = O.src_names and O.src_names[O.src_picked or 0]
		if name == nil then
			C.say("Outfit: click a row in Read From first.")
		elseif O.forget(name) then
			C.say("Outfit: forgot what %s held.", name)
		end
		O.src_picked = nil
	elseif e.id == "of_close" then
		win:close()
		win = nil
	end
	return true
end
function O.selected(e)
	if e.window ~= "outfit" then
		return false
	end
	if e.id == "of_src" then
		O.src_picked = e.rows and e.rows[1]
	end
	return true
end
function O.change(e)
	if e.window ~= "outfit" then
		return false
	end
	if e.id == "of_aim" then
		O.set_aim(e.value)
	end
	return true
end
function O.closed(e)
	if e.window == "outfit" then
		win = nil
	end
end
function O.tick()
	if win ~= nil and O.changed then
		O.changed = false
		win:get("of_status").text = O.status
		win:get("of_rows").rows = O.rows
		win:get("of_tinks").rows = O.tinks
		win:get("of_src").rows = src_rows()
	end
end

return O
