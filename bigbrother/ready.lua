-- Ready for it? (Progression tab): your defenses, health, armor and protections against the monsters of a place, a
-- quest or a loop, and where you could fight. The monsters' figures are retail's (the ACE World Database, in
-- questdata/monsters.txt and areas.txt); Conquest may have changed some, and has creatures of its own that aren't in
-- it. What a monster really did to you on Conquest (its blows, your evades, its biggest hit) is kept as you fight it,
-- and counts over the estimate once there's enough of it.
--
-- The sums are ACE's: a blow lands at 1 - 1/(1 + e^(0.03 x (attack - defense))) (spells: 0.07, magic defense
-- against the caster's skill); a blow does its most x (1 + (strength - 55) x 0.011) x its damage rating, cut by
-- armor (66.7 / (66.7 + armor level against its kind)), protections and resistance augmentations. Damage ratings
-- and damage resistance ratings aren't something Pyreal reads, so they're left out of yours.
local C = require("core")
local BE = require("bestiary")
local R = {}

-- Damage kinds: their bit in the data, their words, and the armor profile's float (0x0A000000 + n).
R.KINDS = {
	{ bit = 1, name = "slash", key = 0, words = { "slash" }, aug = { "slash" } },
	{ bit = 2, name = "pierce", key = 1, words = { "pierc" }, aug = { "pierc" } },
	{ bit = 4, name = "bludgeon", key = 2, words = { "bludg" }, aug = { "blunt", "bludg" } },
	{ bit = 8, name = "cold", key = 6, words = { "cold", "frost" }, aug = { "frost", "cold" } },
	{ bit = 16, name = "fire", key = 5, words = { "fire", "flame" }, aug = { "fire" } },
	{ bit = 32, name = "acid", key = 3, words = { "acid" }, aug = { "acid" } },
	{ bit = 64, name = "lightning", key = 4, words = { "lightning", "electric" }, aug = { "lightning", "electric" } },
}
-- The body's parts: the armor layers (coverage bits) on each, and the share of blows taken there (about).
R.PARTS = {
	{ "head", 0x4000, 0.10 }, { "chest", 0x0408, 0.16 }, { "abdomen", 0x0810, 0.14 }, { "upper arms", 0x1020, 0.10 },
	{ "lower arms", 0x2040, 0.10 }, { "hands", 0x8000, 0.05 }, { "upper legs", 0x0102, 0.15 }, { "lower legs", 0x0204, 0.15 },
	{ "feet", 0x10000, 0.05 },
}
R.VERDICTS = { [0] = "Easy", [1] = "OK", [2] = "Tough", [3] = "Too hard" }
-- Enough of a monster's blows seen on Conquest to count them over the estimate.
R.SEEN_ENOUGH = 15
R.KILLS_ENOUGH = 10
R.SEEN_MAX = 400

-- ACE's chance a skill beats a difficulty.
function R.chance(skill, diff, factor)
	local c = 1 - 1 / (1 + math.exp((factor or 0.03) * ((skill or 0) - (diff or 0))))
	return math.max(0, math.min(1, c))
end
function R.armor_mod(al)
	if al > 0 then
		return (200 / 3) / (al + 200 / 3)
	elseif al < 0 then
		return 1 - al / (200 / 3)
	end
	return 1
end

local function low(s) return string.lower(tostring(s or "")) end
local function split(s)
	local t = {}
	for f in string.gmatch(s .. "|", "([^|]*)|") do
		t[#t + 1] = f
	end
	return t
end
local function pct(x) return string.format("%d%%", math.floor((x or 0) * 100 + 0.5)) end

-- The data ---------------------------------------------------------------------------------------------------

R.mons, R.by_name, R.areas, R.area_list, R.ready = {}, {}, {}, {}, false
function R.parse_monster(line)
	local f = split(line)
	if #f < 16 then
		return nil
	end
	local n = function(i) return tonumber(f[i]) or 0 end
	local m = { wcid = n(1), name = f[2], level = n(3), health = n(4), melee = n(5), missile = n(6), melee_d = n(7),
		missile_d = n(8), magic_d = n(9), war = n(10), void = n(11), life = n(12), str = n(13), attacks = {},
		xp = n(15), dr = n(16), spells = {} }
	for a in string.gmatch(f[14] or "", "[^,]+") do
		local t, most, var, b = string.match(a, "^(%d+):(%d+):([%d.]+)(b?)$")
		if t ~= nil then
			m.attacks[#m.attacks + 1] = { types = tonumber(t), most = tonumber(most), var = tonumber(var), breath = b == "b" }
		end
	end
	for s in string.gmatch(f[17] or "", "[^;]+") do
		m.spells[#m.spells + 1] = s
	end
	return m
end
-- Read once, a slice at a time. Inside a task.
function R.load()
	if R.ready or R.loading then
		return R.ready
	end
	R.loading = true
	local text = files.package("questdata/monsters.txt") or ""
	for line in string.gmatch(text, "[^\n]+") do
		C.breathe(1)
		if string.sub(line, 1, 1) ~= "#" then
			local m = R.parse_monster(line)
			if m ~= nil then
				R.mons[m.wcid] = m
				local k = low(m.name)
				R.by_name[k] = R.by_name[k] or {}
				table.insert(R.by_name[k], m)
			end
		end
	end
	text = files.package("questdata/areas.txt") or ""
	for line in string.gmatch(text, "[^\n]+") do
		C.breathe(1)
		local lb, name, ws = string.match(line, "^(%x%x%x%x)|([^|]*)|(.*)$")
		if lb ~= nil then
			local a = { lb = string.upper(lb), name = name, mons = {} }
			for w in string.gmatch(ws, "%d+") do
				local m = R.mons[tonumber(w)]
				if m ~= nil then
					a.mons[#a.mons + 1] = m
				end
			end
			R.areas[a.lb] = a
			R.area_list[#R.area_list + 1] = a
		end
	end
	R.ready, R.loading = true, false
	return true
end
-- The strongest of that name (several kinds can share one).
function R.monster(name)
	local best = nil
	for _, m in ipairs(R.by_name[low(name)] or {}) do
		if best == nil or m.level > best.level then
			best = m
		end
	end
	-- (What the server itself said of it goes over that; one retail never had is known only by it.)
	return BE.over(name, best)
end

-- You --------------------------------------------------------------------------------------------------------

-- Each worn piece's armor against each kind, by body part, from appraisals. Inside a task.
function R.read_armor()
	local me = game.player.id
	local parts, pieces, unknown = {}, 0, 0
	for i = 1, #R.PARTS do
		parts[i] = {}
		for _, k in ipairs(R.KINDS) do
			parts[i][k.name] = 0
		end
	end
	for _, it in ipairs(game.inventory.items()) do
		C.breathe(1)
		if it.wielder ~= nil and it.wielder == me then
			local okc, cover = pcall(function() return it:int(0x0D00000D) end)
			cover = okc and tonumber(cover) or 0
			if cover > 0 then
				pawait(act.appraise(it.id))
				local o = game.world:get(it.id) or it
				local oka, al = pcall(function() return o:int(28) end)
				al = oka and tonumber(al) or 0
				local mods, known = {}, false
				for _, k in ipairs(R.KINDS) do
					local okm, v = pcall(function() return o:float(0x0A000000 + k.key) end)
					mods[k.name] = okm and tonumber(v) or nil
					known = known or mods[k.name] ~= nil
				end
				if al > 0 then
					pieces = pieces + 1
					if not known then
						unknown = unknown + 1
					end
					for i, p in ipairs(R.PARTS) do
						if bit32.band(cover, p[2]) ~= 0 then
							for _, k in ipairs(R.KINDS) do
								parts[i][k.name] = parts[i][k.name] + al * (mods[k.name] or 1)
							end
						end
					end
				end
			end
		end
	end
	R.armor = { parts = parts, pieces = pieces, unknown = unknown, at = os.time() }
	pcall(function() store.character.bigbrother_armor = R.armor end)
	return R.armor
end
function R.armor_now()
	if R.armor == nil then
		local ok, a = pcall(function() return store.character.bigbrother_armor end)
		R.armor = ok and type(a) == "table" and a.parts ~= nil and a or nil
	end
	return R.armor
end

-- What a spell's description says: { protect = {kind=share}, vuln = {kind=share}, armor = points, damage = {lo, hi, kind} }.
local said_cache = {}
function R.spell_says(id_or_name)
	if said_cache[id_or_name] ~= nil then
		return said_cache[id_or_name]
	end
	local sp = nil
	pcall(function()
		if type(id_or_name) == "number" then
			sp = magic.spell(id_or_name)
		else
			local l = magic.find(id_or_name)
			sp = l and l[1]
		end
	end)
	local d = low(sp and sp.description or "")
	local out = { protect = {}, vuln = {} }
	local share = tonumber(string.match(d, "(%d+)%%") or "")
	local kind = nil
	for _, k in ipairs(R.KINDS) do
		for _, w in ipairs(k.words) do
			if kind == nil and string.find(d, w, 1, true) then
				kind = k.name
			end
		end
	end
	if share ~= nil and kind ~= nil and string.find(d, "damage", 1, true) then
		if string.find(d, "reduces", 1, true) or string.find(d, "decreases", 1, true) then
			out.protect[kind] = share / 100
		elseif string.find(d, "increases", 1, true) then
			out.vuln[kind] = share / 100
		end
	end
	local pts = tonumber(string.match(d, "armor by (%d+) points") or string.match(d, "armor by (%d+)") or "")
	if pts ~= nil and string.find(d, "natural armor", 1, true) then
		out.armor = (string.find(d, "decreases", 1, true) or string.find(d, "reduces", 1, true)) and -pts or pts
	end
	local lo, hi = string.match(d, "(%d+)%s*%-%s*(%d+) points")
	if lo ~= nil then
		out.damage = { tonumber(lo), tonumber(hi), kind }
	end
	said_cache[id_or_name] = out
	return out
end

-- Your protections now: { protect, vuln, armor, aug } (kind -> share), from your spells and augmentations.
function R.protections()
	local p = { protect = {}, vuln = {}, armor = 0, aug = {} }
	local up, down = 0, 0
	for _, e in ipairs(game.player.enchantments or {}) do
		C.breathe(1)
		local s = R.spell_says(e.spell or e.name)
		for k, v in pairs(s.protect) do
			p.protect[k] = math.max(p.protect[k] or 0, v)
		end
		for k, v in pairs(s.vuln) do
			p.vuln[k] = math.max(p.vuln[k] or 0, v)
		end
		if s.armor ~= nil then
			if s.armor > 0 then
				up = math.max(up, s.armor)
			else
				down = math.min(down, s.armor)
			end
		end
	end
	p.armor = up + down
	for key, n in pairs(game.player.augmentations or {}) do
		local k0 = low(key)
		if string.find(k0, "resist", 1, true) then
			for _, k in ipairs(R.KINDS) do
				for _, w in ipairs(k.aug) do
					if string.find(k0, w, 1, true) then
						p.aug[k.name] = tonumber(n) or 1
					end
				end
			end
		end
	end
	return p
end

-- You, as the sums want you: { level, health, melee_d, missile_d, magic_d, attack = {name, value, role}, armor, prot }.
function R.me()
	local G = require("gear")
	local ch = G.read_char()
	local function v(n)
		local s = ch.skills[n]
		return s and s.value or 0
	end
	local hp = ch.vitals and ch.vitals.health and ch.vitals.health.current or nil
	if hp == nil then
		local h = game.player.health
		hp = type(h) == "table" and h.max or 100
	end
	return { level = ch.level or 1, health = math.max(1, hp), melee_d = v("Melee Defense"), missile_d = v("Missile Defense"),
		magic_d = v("Magic Defense"), attack = ch.fight, armor = R.armor_now(), prot = R.protections() }
end

-- What a blow of `kind` keeps of its damage on you: { avg, worst, part } (worst: on your weakest part).
function R.taken(me, kind)
	local p = me.prot
	local resist = (1 - (p.protect[kind] or 0)) * (1 + (p.vuln[kind] or 0)) * math.max(0, 1 - 0.1 * (p.aug[kind] or 0))
	local parts = me.armor and me.armor.parts
	local avg, worst, at = 0, 0, nil
	for i, part in ipairs(R.PARTS) do
		local al = (parts and parts[i] and parts[i][kind] or 0) + (p.armor or 0)
		local m = R.armor_mod(al) * resist
		avg = avg + m * part[3]
		if m > worst then
			worst, at = m, part[1]
		end
	end
	return { avg = avg, worst = worst, part = at, resist = resist }
end

-- Fights seen on Conquest ---------------------------------------------------------------------------------------

function R.seen_book()
	if R.seen == nil then
		local ok, s = pcall(function() return store.character.bigbrother_seen end)
		R.seen = ok and type(s) == "table" and s or {}
	end
	return R.seen
end
local function seen_of(name)
	local book = R.seen_book()
	local k = low(name)
	local s = book[k]
	if s == nil then
		local n = 0
		for _ in pairs(book) do
			n = n + 1
		end
		if n >= R.SEEN_MAX then
			return nil
		end
		s = { blows = 0, evaded = 0, sum = 0, most = 0, spells = 0, resisted = 0, spell_most = 0, hits = 0, misses = 0, kills = 0 }
		book[k] = s
	end
	R.seen_dirty = true
	return s
end
function R.on_damage(e)
	if e == nil or e.name == nil then
		return
	end
	local s = seen_of(e.name)
	if s == nil then
		return
	end
	local amt = tonumber(e.amount) or 0
	if e.side == "taken" then
		if e.spell ~= nil then
			s.spells = s.spells + 1
			s.spell_most = math.max(s.spell_most, amt)
		else
			s.blows, s.sum, s.most = s.blows + 1, s.sum + amt, math.max(s.most, amt)
		end
	elseif e.side == "dealt" then
		s.hits = s.hits + 1
		s.cast = (s.cast or 0) + (e.spell ~= nil and 1 or 0)
	end
end
function R.on_evaded(e)
	local s = e and e.name and seen_of(e.name)
	if s == nil then
		return
	end
	if e.side == "taken" then
		s.blows, s.evaded = s.blows + 1, s.evaded + 1
	elseif e.side == "dealt" then
		s.misses = s.misses + 1
	end
end
function R.on_resisted(e)
	local s = e and e.name and seen_of(e.name)
	if s and e.side == "taken" then
		s.spells, s.resisted = s.spells + 1, s.resisted + 1
	elseif s and e.side == "dealt" then
		s.unhurt = (s.unhurt or 0) + 1
	end
end
C.on("combat.kill", function(e)
	local s = e.own == true and e.name ~= nil and seen_of(e.name)
	if s then
		s.kills = (s.kills or 0) + 1
	end
end)
C.on("combat.damage", R.on_damage)
C.on("combat.evaded", R.on_evaded)
C.on("combat.resisted", R.on_resisted)
-- Written back now and then (a store hands back copies: a change counts once written).
R.saved_at = 0
function R.tick()
	BE.tick()
	if R.seen_dirty and os.clock() - R.saved_at > 30 then
		R.seen_dirty, R.saved_at = false, os.clock()
		pcall(function() store.character.bigbrother_seen = R.seen end)
	end
end

-- A monster against you -----------------------------------------------------------------------------------------

-- { m, rate (0 easy .. 3 too hard), hit_you, you_hit, big, avg, spell, why = {...}, fix = {...}, seen }.
function R.vs(m, me)
	local r = { m = m, why = {}, fix = {} }
	local missile = m.missile > m.melee
	local atk = missile and m.missile or m.melee
	local def = missile and me.missile_d or me.melee_d
	local def_name = missile and "Missile Defense" or "Melee Defense"
	r.hit_you = atk > 0 and R.chance(atk, def) or 0
	-- Its blows' damage on you.
	local attr = math.max(1, 1 + (m.str - 55) * 0.011)
	local rating = 1 + (m.dr or 0) / 100
	local avg_sum, avg_n, big, big_kind, big_part, breath = 0, 0, 0, nil, nil, 0
	for _, a in ipairs(m.attacks) do
		for _, k in ipairs(R.KINDS) do
			if bit32.band(a.types, k.bit) ~= 0 then
				local t = R.taken(me, k.name)
				local raw = a.most * attr * rating
				local hi = raw * t.worst
				if a.breath then
					breath = math.max(breath, hi)
				else
					avg_sum, avg_n = avg_sum + raw * (1 - a.var / 2) * t.avg, avg_n + 1
				end
				if hi > big then
					big, big_kind, big_part, r.big_breath = hi, k.name, t.part, a.breath
				end
			end
		end
	end
	r.avg = avg_n > 0 and avg_sum / avg_n or 0
	r.big, r.big_kind = big, big_kind
	-- What Conquest showed.
	local s = R.seen_book()[low(m.name)]
	-- (One known only from fighting it: judged by your fights alone, once there are enough, or not at all.)
	local fought = s ~= nil and (s.blows + s.spells >= R.SEEN_ENOUGH or (s.kills or 0) >= R.KILLS_ENOUGH)
	if m.learned ~= nil and not fought then
		r.why[1] = BE.words(m.learned)
		r.why[2] = string.format("too few fights with it to say (%d of %d blows at you, %d of %d kills)", s and s.blows + s.spells or 0, R.SEEN_ENOUGH, s and s.kills or 0, R.KILLS_ENOUGH)
		if r.why[1] == "" then
			table.remove(r.why, 1)
		end
		r.big, r.rate = 0, nil
		return r
	end
	if s ~= nil and (s.blows >= R.SEEN_ENOUGH or m.learned ~= nil and s.blows > 0) then
		r.seen = s
		r.hit_you = (s.blows - s.evaded) / s.blows
		local landed = s.blows - s.evaded
		if landed > 0 then
			r.avg = s.sum / landed
		end
		r.big = math.max(r.big * 0.5, s.most)
	end
	-- Yours on it.
	local a = me.attack
	if a ~= nil then
		if a.role == "magic" then
			r.you_hit = 1 - R.chance(m.magic_d, a.value, 0.07)
		elseif a.role == "missile" then
			r.you_hit = R.chance(a.value, m.missile_d)
		else
			r.you_hit = R.chance(a.value, m.melee_d)
		end
		if m.learned ~= nil then
			-- (Its defenses aren't told: only how yours went.)
			local hit = a.role == "magic" and (s.cast or 0) or s.hits - (s.cast or 0)
			local all = hit + (a.role == "magic" and (s.unhurt or 0) or s.misses)
			r.you_hit = all >= R.SEEN_ENOUGH and hit / all or nil
		elseif s ~= nil and (s.hits + s.misses) >= R.SEEN_ENOUGH and a.role ~= "magic" then
			r.you_hit = s.hits / (s.hits + s.misses)
		end
	end
	-- Its spells.
	local caster = math.max(m.war, m.void)
	local spell_big, spell_name = 0, nil
	if caster > 0 then
		r.lands = 1 - R.chance(me.magic_d, caster, 0.07)
		for _, name in ipairs(m.spells) do
			local d = R.spell_says(name).damage
			if d ~= nil then
				local t = R.taken(me, d[3] or "fire")
				local hi = d[2] * t.resist
				if hi > spell_big then
					spell_big, spell_name = hi, name
				end
			end
		end
		if s ~= nil and s.spells >= R.SEEN_ENOUGH then
			r.lands = (s.spells - s.resisted) / s.spells
			spell_big = math.max(spell_big, s.spell_most)
		end
	end
	if m.learned ~= nil and s.spells > 0 then
		r.lands, spell_big = (s.spells - s.resisted) / s.spells, s.spell_most
	end
	r.spell, r.spell_name = spell_big, spell_name
	-- The verdict.
	local hp = me.health
	local per = r.hit_you * r.avg / hp
	local function score(big_share, per_share, hit)
		if big_share >= 0.5 or per_share >= 0.2 or (hit ~= nil and hit < 0.25) then
			return 3
		elseif big_share >= 0.3 or per_share >= 0.1 or (hit ~= nil and hit < 0.5) then
			return 2
		elseif big_share >= 0.15 or per_share >= 0.05 or (hit ~= nil and hit < 0.75) then
			return 1
		end
		return 0
	end
	r.rate = score(math.max(r.big, breath) / hp, per, r.you_hit)
	if spell_big > 0 and (r.lands or 0) > 0.2 then
		r.rate = math.max(r.rate, score(spell_big / hp, spell_big * r.lands * 0.3 / hp, nil))
	end
	-- Why, in a few words.
	if atk > 0 or r.seen then
		r.why[#r.why + 1] = string.format("hits you %s", pct(r.hit_you))
	end
	if r.big > 0 then
		r.why[#r.why + 1] = string.format("big hit ~%d%s%s (%s of your health)", math.floor(r.big + 0.5),
			r.big_kind and (" " .. r.big_kind) or "", r.big_breath and not r.seen and " breath" or "", pct(r.big / hp))
	end
	if r.you_hit ~= nil then
		r.why[#r.why + 1] = string.format("you hit it %s", pct(r.you_hit))
	end
	if caster > 0 or r.lands ~= nil then
		r.why[#r.why + 1] = string.format("its spells land %s%s", pct(r.lands),
			spell_big > 0 and string.format(" (%s ~%d)", string.gsub(spell_name or "spell", "^Incantation of ", ""), math.floor(spell_big + 0.5)) or "")
	end
	if r.seen then
		r.why[#r.why + 1] = string.format("seen on Conquest: %d blows, biggest %d", r.seen.blows, r.seen.most)
	end
	if m.learned ~= nil then
		r.why[#r.why + 1] = string.format("%d kills; %s", s.kills or 0, BE.words(m.learned))
		r.fix = {}
	elseif m.changed then
		r.why[#r.why + 1] = string.format("level and health are Conquest's own (health %d)", m.health)
	end
	-- What would help most.
	if atk > 0 and r.hit_you > 0.5 then
		r.fix[#r.fix + 1] = { (r.hit_you - 0.5) * 2, string.format("+%d %s (%d) to make its blows 50/50 (its attack %d)",
			math.ceil(atk - def), def_name, def, atk) }
	end
	if r.big / hp >= 0.3 and big_kind ~= nil then
		local p = me.prot.protect[big_kind]
		local words = p and string.format("your %s protection spell is %s", big_kind, pct(p)) or string.format("no %s protection spell on you", big_kind)
		r.fix[#r.fix + 1] = { r.big / hp, string.format("%s armor (weakest on your %s; banes on that armor) and %s", big_kind,
			big_part or "?", words) }
	end
	if r.you_hit ~= nil and r.you_hit < 0.75 and a ~= nil and m.learned == nil then
		local need = a.role == "magic" and (m.magic_d + math.log(3) / 0.07) or ((a.role == "missile" and m.missile_d or m.melee_d) + math.log(3) / 0.03)
		r.fix[#r.fix + 1] = { 0.75 - r.you_hit, string.format("+%d %s (%d) to hit it 75%%", math.ceil(need - a.value), a.name, a.value) }
	end
	if caster > 0 and (r.lands or 0) > 0.5 and spell_big / hp >= 0.15 then
		r.fix[#r.fix + 1] = { r.lands - 0.5, string.format("+%d Magic Defense (%d) to resist its spells half the time (its %d)",
			math.ceil(caster - me.magic_d), me.magic_d, caster) }
	end
	for _, name in ipairs(m.spells) do
		local l = low(name)
		if string.find(l, "vulnerab", 1, true) or string.find(l, "imperil", 1, true) then
			r.fix[#r.fix + 1] = { 0.05, string.format("it casts %s on you: keep your protections up", (string.gsub(name, "^Incantation of ", ""))) }
			break
		end
	end
	table.sort(r.fix, function(x, y) return x[1] > y[1] end)
	return r
end

-- Checks ---------------------------------------------------------------------------------------------------------

-- The monsters of a check: a list of monster records. From a place's name or landblock, a quest script, a loop, a
-- monster's name. Answers the list and what it is, or nil and why.
function R.find(words)
	local w = low(string.gsub(tostring(words or ""), "^%s*(.-)%s*$", "%1"))
	if w == "" then
		return nil, "type a place, a quest, a loop or a monster"
	end
	-- A loop: its scripts' monsters.
	local ok, LP = pcall(require, "loops")
	if ok then
		for _, lp in ipairs(LP.cfg().list or {}) do
			if low(lp.name) == w or string.find(low(lp.name), w, 1, true) == 1 then
				local list, seen = {}, {}
				for _, item in ipairs(lp.items or {}) do
					C.breathe(1)
					for _, m in ipairs(LP.is_off(lp, item) and {} or R.script_monsters(item)) do
						if not seen[m] then
							seen[m] = true
							list[#list + 1] = m
						end
					end
				end
				return list, "the loop " .. lp.name
			end
		end
	end
	-- A quest script.
	local QS = require("qscript")
	if QS.find(words) ~= nil then
		return R.script_monsters(words), "the quest " .. words
	end
	for name in pairs(QS.all()) do
		C.breathe(1)
		if low(name) == w or string.find(low(name), w, 1, true) then
			return R.script_monsters(name), "the quest " .. name
		end
	end
	-- A place.
	local hex = string.match(w, "^0x(%x%x%x%x)") or string.match(w, "^(%x%x%x%x)$")
	if hex ~= nil and R.areas[string.upper(hex)] ~= nil then
		local a = R.areas[string.upper(hex)]
		return R.with_met(a), a.name ~= "" and a.name or ("landblock " .. a.lb)
	end
	for _, a in ipairs(R.area_list) do
		if low(a.name) == w then
			return R.with_met(a), a.name
		end
	end
	for _, a in ipairs(R.area_list) do
		if a.name ~= "" and string.find(low(a.name), w, 1, true) then
			return R.with_met(a), a.name
		end
	end
	-- A monster.
	local m = R.monster(words)
	if m ~= nil then
		return { m }, m.name
	end
	for k, l in pairs(BE.book or {}) do
		if string.find(k, w, 1, true) then
			return { R.monster(l.name) }, l.name
		end
	end
	for k, list in pairs(R.by_name) do
		C.breathe(1)
		if string.find(k, w, 1, true) then
			return { R.monster(list[1].name) }, list[1].name
		end
	end
	return nil, string.format("\"%s\" isn't in Big Brother's data (Conquest's own places aren't): go in and press Monsters Around Me", words)
end
-- A script's monsters: whom it collects from or kills, and what else lives where it does.
function R.script_monsters(name)
	local sc = require("qscript").find(name)
	local out, seen = {}, {}
	local function add(m)
		if m ~= nil and not seen[m] then
			seen[m] = true
			out[#out + 1] = m
		end
	end
	for _, s in ipairs(sc and sc.steps or {}) do
		if s.op == "collect" or s.op == "kill" or s.op == "loot" then
			local who = s.op == "kill" and s.a or s.b
			add(who and R.monster(who))
			if s.at ~= nil and s.at.cell ~= nil then
				local a = R.areas[string.format("%04X", bit32.band(bit32.rshift(s.at.cell, 16), 0xFFFF))]
				for _, m in ipairs(a and a.mons or {}) do
					add(m)
				end
			end
		end
	end
	return out
end
-- A place's monsters, those you've met there that the data doesn't have among them.
function R.with_met(a)
	local out, has = {}, {}
	for i, m in ipairs(a.mons) do
		out[i] = m
		has[low(m.name)] = true
	end
	for _, m in ipairs(BE.at(a.lb, has)) do
		out[#out + 1] = m
	end
	return out
end
-- The monsters around you, by name, each examined (what the server says of it is kept), and the names nothing is known of.
R.LOOK = 25 -- (the most examined at a press)
function R.around(within)
	local out, unknown, seen, looked = {}, {}, {}, 0
	local ok, list = pcall(function() return game.world:find{ monster = true, within = within or 80, sort = "distance" } end)
	for _, o in ipairs(ok and list or {}) do
		C.breathe(1)
		local n = o.name
		if n ~= nil and not seen[n] then
			seen[n] = true
			if looked < R.LOOK then
				looked = looked + 1
				pcall(BE.examine, o)
			end
			local m = BE.over(n, o.wcid and R.mons[o.wcid] or nil)
			if m == nil or m.learned ~= nil then
				m = R.monster(n) or m
			end
			if m ~= nil then
				out[#out + 1] = m
			else
				unknown[#unknown + 1] = n
			end
		end
	end
	return out, unknown
end

-- You as a place's casters leave you: their vulnerabilities and imperils (the ones that get through your Magic
-- Defense half the time or more) on top of your own protections. Answers the debuffed you and what did it (a list of
-- { who, spell, lands }), or nil when nothing there debuffs you. (25 Dec, the Hive Eviscerator Burrow: the Virindi
-- Sentry's Lightning Vulnerability and Imperil land on you nearly every time, and the Eviscerators breathe
-- lightning.)
function R.debuffed(me, mons)
	local p = { protect = me.prot.protect, vuln = {}, armor = me.prot.armor or 0, aug = me.prot.aug }
	for k, v in pairs(me.prot.vuln) do
		p.vuln[k] = v
	end
	local by, worst_armor = {}, 0
	for _, m in ipairs(mons) do
		local caster = math.max(m.war, m.void, m.life)
		local lands = caster > 0 and R.chance(caster, me.magic_d, 0.07) or 0
		if lands >= 0.5 then
			for _, name in ipairs(m.spells) do
				local l = low(name)
				if string.find(l, "vulnerab", 1, true) or string.find(l, "imperil", 1, true) then
					C.breathe(1)
					local said = R.spell_says(name)
					local did = false
					for k, v in pairs(said.vuln) do
						if v > (p.vuln[k] or 0) then
							p.vuln[k], did = v, true
						end
					end
					if said.armor ~= nil and said.armor < worst_armor then
						worst_armor, did = said.armor, true
					end
					if did then
						by[#by + 1] = { who = m.name, spell = (string.gsub(name, "^Incantation of ", "")), lands = lands }
					end
				end
			end
		end
	end
	if #by == 0 then
		return nil
	end
	p.armor = p.armor + worst_armor
	local d = {}
	for k, v in pairs(me) do
		d[k] = v
	end
	d.prot = p
	return d, by
end

-- A check: { title, rate, rows = { r ... } (worst first), fixes = {...}, unknown }. Inside a task.
function R.check(mons, title, unknown)
	local me = R.me()
	local hurt, by = R.debuffed(me, mons)
	-- (rate: nil while nothing there can be judged. 29 Dec 12:03: three unknown monsters were "Easy for you".)
	local rows, rate, by_name, unsure = {}, nil, {}, #(unknown or {})
	for _, m in ipairs(mons) do
		C.breathe(3)
		local r = R.vs(m, me)
		if hurt ~= nil then
			local r2 = R.vs(m, hurt)
			if r.rate ~= nil and m.learned == nil and (r2.rate > r.rate or r2.big > r.big * 1.25) then
				r2.why[#r2.why + 1] = "with " .. by[1].who .. "'s " .. by[1].spell .. " on you"
				r2.debuffed = true
				r = r2
			end
		end
		-- One row a name: the hardest of the kinds that share it.
		local had = by_name[m.name]
		if had == nil then
			by_name[m.name] = #rows + 1
			rows[#rows + 1] = r
		elseif (r.rate or -1) > (rows[had].rate or -1) or (r.rate == rows[had].rate and r.big > rows[had].big) then
			rows[had] = r
		end
		if r.rate ~= nil then
			rate = math.max(rate or 0, r.rate)
		else
			unsure = unsure + 1
		end
	end
	table.sort(rows, function(x, y)
		if x.rate ~= y.rate then
			return (x.rate or -1) > (y.rate or -1)
		end
		return x.m.level > y.m.level
	end)
	local fixes, have = {}, {}
	if by ~= nil then
		local names = {}
		for _, b in ipairs(by) do
			if not have[b.spell] then
				have[b.spell] = true
				names[#names + 1] = b.spell
			end
		end
		fixes[#fixes + 1] = string.format("Kill the %s first, or dispel: its %s land on you %s of the time (your Magic Defense %d), and the rest hit harder with them on",
			by[1].who, table.concat(names, " and "), pct(by[1].lands), me.magic_d)
	end
	for _, r in ipairs(rows) do
		if (r.rate or 0) >= 2 then
			for _, f in ipairs(r.fix) do
				if not have[f[2]] and #fixes < 4 then
					have[f[2]] = true
					fixes[#fixes + 1] = r.m.name .. ": " .. f[2]
				end
			end
		end
	end
	R.last = { title = title, rate = rate, rows = rows, fixes = fixes, unknown = unknown or {}, me = me, unsure = unsure }
	R.changed = true
	return R.last
end

-- Where to fight: named places whose every monster is Easy or OK for you, toughest (most experience) first.
-- Inside a task.
function R.where()
	local me = R.me()
	local out = {}
	for _, a in ipairs(R.area_list) do
		if a.name ~= "" and #a.mons > 0 then
			local worst, top, xp = 0, 0, 0
			local here = R.debuffed(me, a.mons) or me
			for _, m in ipairs(a.mons) do
				C.breathe(3)
				local r = R.vs(m, here)
				worst = math.max(worst, r.rate)
				top = math.max(top, m.level)
				xp = math.max(xp, m.xp)
				if worst > 1 then
					break
				end
			end
			if worst <= 1 then
				out[#out + 1] = { area = a, rate = worst, level = top, xp = xp }
			end
		end
	end
	table.sort(out, function(x, y)
		if x.level ~= y.level then
			return x.level > y.level
		end
		return x.rate < y.rate
	end)
	for i, p in ipairs(out) do
		if i > 40 then
			break
		end
		C.breathe(5)
		p.at = R.coords(p.area.name)
	end
	R.places = out
	R.conquest = R.conquest_places()
	R.changed = true
	return out
end

-- Conquest's own hunting places (the Conquest tab's guide, which knows them; the game's data doesn't): each with
-- `lacks` (what you still need: "ENL 3"), those you can enter first, then the ones nearest your reach. Player-killer
-- places are left out (Big Brother never hunts in PvP).
function R.conquest_places()
	local okG, G = pcall(require, "guide")
	if not okG then
		return {}
	end
	local out = {}
	for _, g in ipairs(G.all()) do
		if g.kind == "Hunting areas" and not g.pk then
			out[#out + 1] = { g = g, lacks = G.lacks(g), level = tonumber(g.level) or 0, enl = tonumber(g.enl) or 0 }
		end
	end
	table.sort(out, function(a, b)
		if (a.lacks == nil) ~= (b.lacks == nil) then
			return a.lacks == nil
		end
		-- What you can enter: the hardest first (it pays best); what you can't: the nearest first.
		if a.enl ~= b.enl then
			if a.lacks == nil then
				return a.enl > b.enl
			end
			return a.enl < b.enl
		end
		if a.lacks == nil then
			return a.level > b.level
		end
		return a.level < b.level
	end)
	return out
end

-- A Conquest place by (part of) its name: the guide's entry, or nil.
function R.conquest_find(words)
	local w = string.lower(tostring(words or ""))
	if #w < 3 then
		return nil
	end
	for _, p in ipairs(R.conquest_places()) do
		local n = string.lower(p.g.name)
		if string.find(n, w, 1, true) or string.find(w, string.lower(string.match(p.g.name, "^([^%(]-)%s*%(") or p.g.name), 1, true) then
			return p
		end
	end
	return nil
end
-- A dungeon's map coordinates, as places.txt has them ("88.5N 50.3W"), or "".
function R.coords(name)
	local ok, PL = pcall(require, "places")
	if not ok then
		return ""
	end
	for _, line in ipairs(PL.lines(name)) do
		local f = split(string.gsub(line, "\t", "|"))
		if f[3] == "Dungeon" and f[4] ~= nil then
			return f[4]
		end
	end
	return ""
end

-- Your armor and protections against each kind, in a line: "slash 640 (68%), ...; weakest: hands".
function R.me_words(me)
	if me == nil then
		return ""
	end
	local out, weak = {}, {}
	for _, k in ipairs(R.KINDS) do
		local al, low_al, low_at = 0, nil, nil
		for i, part in ipairs(R.PARTS) do
			local v = (me.armor and me.armor.parts[i] and me.armor.parts[i][k.name] or 0) + (me.prot.armor or 0)
			al = al + v * part[3]
			if low_al == nil or v < low_al then
				low_al, low_at = v, part[1]
			end
		end
		local p = me.prot.protect[k.name]
		out[#out + 1] = string.format("%s %d%s", k.name, math.floor(al + 0.5), p and (" +" .. pct(p)) or "")
		if low_at ~= nil and low_al < al * 0.6 then
			weak[low_at] = true
		end
	end
	local w = {}
	for part in pairs(weak) do
		w[#w + 1] = part
	end
	table.sort(w)
	return "Your armor (and protection spells): " .. table.concat(out, ", ") .. (#w > 0 and ("; thin on your " .. table.concat(w, ", ")) or "")
end

-- The headline of a check, in a line.
function R.head(c)
	local me = c.me
	local armor = me.armor and string.format("armor read from %d piece%s", me.armor.pieces, me.armor.pieces == 1 and "" or "s")
		or "armor not read yet (press Read My Armor)"
	local said = c.rate == nil and "can't say yet" or R.VERDICTS[c.rate] .. " for you" .. ((c.unsure or 0) > 0 and string.format(", but %d can't be judged yet", c.unsure) or "")
	return string.format("%s: %s (level %d, health %d, Melee D %d, Missile D %d, Magic D %d; %s).", c.title,
		said, me.level, me.health, me.melee_d, me.missile_d, me.magic_d, armor)
end

return R
