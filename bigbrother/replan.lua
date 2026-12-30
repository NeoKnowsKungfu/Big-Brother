-- Respec (Progression tab): what a whole respec costs, and doing it for you. (30 Dec 03:28: "do a respec... that will tell
-- you how many MMDs/currency it will cost, including changing innates, training, dropping, specializing... and even going to
-- and interacting with the shrines of knowledge in the MP for the player".)
--
-- The rules are the game's own (retail's; ACE keeps them):
--   * Innate attributes: a Gem of Lowering and a Gem of Raising are combined into one that moves 10 points from the one to
--     the other (less when 10 or 100 is reached first). So 2 gems for each move. The sum never changes.
--   * A skill dropped one step (specialized to trained, trained to untrained): a Gem of Forgetfulness. Credits and
--     experience come back.
--   * A trained skill specialized: a Gem of Enlightenment, and skill credits. At most 70 credits' worth specialized,
--     counting what training them cost, and more with Conquest's Totem of Specialized Skill.
--   * Training: skill credits only, no gem. Pyreal lets a plugin train only within 30 seconds of your click, so that step
--     has its own button.
-- Conquest's Shrine of Knowledge sold every gem for 1 MMD (its shop, 28 Dec); its prices are read again on the spot.
local C = require("core")
local RP = { status = "", running = false, changed = true, picked = nil, sure = -100 }
RP.ATTR = { "strength", "endurance", "coordination", "quickness", "focus", "self" }
RP.NAME = { strength = "Strength", endurance = "Endurance", coordination = "Coordination", quickness = "Quickness", focus = "Focus", self = "Self" }
RP.RANKS = 190
-- Each skill: to train, to specialize on top (nil: only by an augmentation), and what it comes from.
local s, e_, c, q, f, w = "strength", "endurance", "coordination", "quickness", "focus", "self"
RP.SKILLS = {
	["Alchemy"] = { 6, 6, { c, f }, 3 }, ["Arcane Lore"] = { 0, 2, { f }, 3 }, ["Armor Tinkering"] = { 4, nil, { f, e_ }, 2 },
	["Assess Creature"] = { 4, 2 }, ["Assess Person"] = { 2, 2 }, ["Cooking"] = { 4, 4, { c, f }, 3 },
	["Creature Enchantment"] = { 8, 8, { f, w }, 4 }, ["Deception"] = { 4, 2 }, ["Dirty Fighting"] = { 2, 2, { s, c }, 3 },
	["Dual Wield"] = { 2, 2, { c, c }, 3 }, ["Finesse Weapons"] = { 4, 4, { c, q }, 3 }, ["Fletching"] = { 4, 4, { c, f }, 3 },
	["Healing"] = { 6, 4, { f, c }, 3 }, ["Heavy Weapons"] = { 6, 6, { s, c }, 3 }, ["Item Enchantment"] = { 8, 8, { f, w }, 4 },
	["Item Tinkering"] = { 2, nil, { f, c }, 2 }, ["Jump"] = { 0, 4, { s, c }, 2 }, ["Leadership"] = { 4, 2 },
	["Life Magic"] = { 12, 8, { f, w }, 4 }, ["Light Weapons"] = { 4, 4, { s, c }, 3 }, ["Lockpick"] = { 6, 4, { c, f }, 3 },
	["Loyalty"] = { 0, 2 }, ["Magic Defense"] = { 0, 12, { f, w }, 7 }, ["Magic Item Tinkering"] = { 4, nil, { f }, 1 },
	["Mana Conversion"] = { 6, 6, { f, w }, 6 }, ["Melee Defense"] = { 10, 10, { q, c }, 3 }, ["Missile Defense"] = { 6, 4, { q, c }, 5 },
	["Missile Weapons"] = { 6, 6, { c }, 2 }, ["Recklessness"] = { 4, 2, { s, q }, 3 }, ["Run"] = { 0, 4, { q }, 1 },
	["Salvaging"] = { 0, nil }, ["Shield"] = { 2, 2, { s, c }, 2 }, ["Sneak Attack"] = { 4, 2, { c, q }, 3 },
	["Summoning"] = { 8, 4, { e_, w }, 3 }, ["Two Handed Combat"] = { 8, 8, { s, c }, 3 }, ["Void Magic"] = { 16, 12, { f, w }, 4 },
	["War Magic"] = { 16, 12, { f, w }, 4 }, ["Weapon Tinkering"] = { 4, nil, { f, s }, 2 },
}
RP.LEVEL = { [0] = "Untrained", [1] = "Trained", [2] = "Specialized" }
local RANK = { untrained = 0, trained = 1, specialized = 2 }
RP.MAX_SPEC = 70

local function low(t)
	return string.lower(tostring(t or ""))
end
local function info(fmt, ...)
	RP.status = string.format(fmt, ...)
	RP.changed = true
	C.info("Respec: %s", RP.status)
end

-- What you are --------------------------------------------------------------------------------------------------

function RP.enl()
	local n = nil
	pcall(function() n = tonumber(game.player_int(390)) end)
	if n == nil then
		n = tonumber(require("progress").values["Enlightenment"])
	end
	return n or 0
end
-- What an attribute's innate holds past the 10 to 100 the gems go by: +1 for each enlightenment, +5 for each innate
-- augmentation (Conquest's patch notes, 11 March: "the 100 innate cap (ENL and aug bonuses subtracted)").
local function augs_of(a)
	return tonumber((game.player.augmentations or {})["innate_" .. a]) or 0
end
function RP.extra(a)
	return RP.enl() + 5 * augs_of(a)
end
local function parse(text)
	local out, n = {}, 0
	for d in string.gmatch(tostring(text or ""), "%d+") do
		n = n + 1
		if RP.ATTR[n] ~= nil then
			out[RP.ATTR[n]] = tonumber(d)
		end
	end
	return n == 6 and out or nil
end
RP.parse = parse
-- Your innates now: { strength = n... } and how they're known; or nil. Pyreal doesn't give a plugin the innates, but an
-- attribute raised to its most (190) has the rest of its base as its innate; else they're as you typed them.
function RP.innates()
	local typed = parse(C.S.rp_now)
	local out, read, missing = {}, 0, false
	for _, a in ipairs(game.player.attributes or {}) do
		local k, base = low(a.name), tonumber(a.base)
		if RP.NAME[k] ~= nil and base ~= nil then
			local cost = tonumber(a.cost)
			if (cost == nil or cost == 0) and base >= RP.RANKS + 10 then
				out[k], read = base - RP.RANKS, read + 1
			end
		end
	end
	for _, k in ipairs(RP.ATTR) do
		out[k] = out[k] or typed and typed[k]
		missing = missing or out[k] == nil
	end
	if missing then
		return nil
	end
	return out, read == 6 and "read from your character" or read > 0 and "read, the rest as you typed them" or "as you typed them"
end
function RP.words(t)
	local l = {}
	for i, k in ipairs(RP.ATTR) do
		l[i] = tostring(t[k])
	end
	return table.concat(l, " / ")
end
function RP.now_skills()
	local out = {}
	for _, sk in ipairs(game.player.skills or {}) do
		if sk.name ~= nil and RP.SKILLS[sk.name] ~= nil then
			out[sk.name] = { rank = RANK[sk.training] or 0, base = tonumber(sk.base) or 0, id = sk.id }
		end
	end
	return out
end
function RP.cap()
	local n = tonumber(((C.S.cq_augs or {})["Specialized Skill"] or {}).n) or 0
	-- (Some answers give the limit itself, others how many were bought.)
	return n >= RP.MAX_SPEC and n or RP.MAX_SPEC + n
end

-- What you want ------------------------------------------------------------------------------------------------

local function wants()
	C.S.rp_want = type(C.S.rp_want) == "table" and C.S.rp_want or {}
	return C.S.rp_want
end
local function skill_wants()
	C.S.rp_skills = type(C.S.rp_skills) == "table" and C.S.rp_skills or {}
	return C.S.rp_skills
end
function RP.want(a, n)
	wants()[a] = n
	C.save()
	RP.changed = true
end
function RP.want_skill(name, rank)
	local now = RP.now_skills()[name]
	if now == nil then
		return false, "click a skill in the list first"
	end
	local d = RP.SKILLS[name]
	if rank == 0 and d[1] == 0 then
		return false, name .. " is trained for everyone and can't be untrained"
	elseif rank == 2 and d[2] == nil and now.rank < 2 then
		return false, name .. " is specialized only by an augmentation (Augmentations, above)"
	elseif rank < 2 and d[2] == nil and now.rank == 2 then
		return false, name .. " was specialized by an augmentation, which can't be taken back"
	end
	skill_wants()[name] = rank ~= now.rank and rank or nil
	C.save()
	RP.changed = true
	return true
end
function RP.clear()
	C.S.rp_want, C.S.rp_skills = {}, {}
	C.save()
	RP.changed = true
end

-- The plan ----------------------------------------------------------------------------------------------------

-- The moves that take innates `now` as near to `want` as the gems go: { { from, to, n } }, and what they come to.
-- A move is always the most it can be (10, or up to 10 or 100): the player can't choose less.
function RP.moves(now, want)
	local at, out = {}, {}
	for k, v in pairs(now) do
		at[k] = v
	end
	while #out < 80 do
		local best, gain, size = nil, 0, 0
		for _, a in ipairs(RP.ATTR) do
			for _, b in ipairs(RP.ATTR) do
				if a ~= b and at[a] > want[a] and at[b] < want[b] then
					local n = math.min(10, at[a] - 10 - RP.extra(a), 100 + RP.extra(b) - at[b])
					if n > 0 then
						local g = math.abs(at[a] - want[a]) - math.abs(at[a] - n - want[a]) + math.abs(at[b] - want[b]) - math.abs(at[b] + n - want[b])
						if g > gain or g == gain and g > 0 and n > size then
							best, gain, size = { from = a, to = b, n = n }, g, n
						end
					end
				end
			end
		end
		if best == nil then
			break
		end
		at[best.from], at[best.to] = at[best.from] - best.n, at[best.to] + best.n
		out[#out + 1] = best
	end
	return out, at
end
-- All of it: { moves, after, drops, trains, specs, gems, mmd, credits, spec, cap, wrong = { words }, note = { words } }.
function RP.plan()
	local p = { moves = {}, drops = {}, trains = {}, specs = {}, wrong = {}, note = {} }
	local now, sum_now, sum_want = RP.innates(), 0, 0
	local W = wants()
	if now ~= nil then
		local want = {}
		for _, a in ipairs(RP.ATTR) do
			local x = RP.extra(a)
			want[a] = math.max(10 + x, math.min(100 + x, tonumber(W[a]) or now[a]))
			sum_now, sum_want = sum_now + now[a], sum_want + want[a]
		end
		p.now, p.want = now, want
		p.moves, p.after = RP.moves(now, want)
		local over = sum_want - sum_now
		if over > 0 then
			local held = 0
			for _, a in ipairs(RP.ATTR) do
				held = held + augs_of(a)
			end
			local n = math.ceil(over / 5)
			p.augs = n
			p.wrong[#p.wrong + 1] = string.format("Your innates add up to %d and you want %d. Lower something by %d, or raise it with %d innate augmentation%s (+5 and 500M XP each; %d of 10 left).", sum_now, sum_want, over, n, n == 1 and "" or "s", 10 - held)
		elseif over < 0 then
			p.note[#p.note + 1] = string.format("%d points have nowhere to go yet: raise something by that much.", -over)
		end
		if over == 0 then
			for _, a in ipairs(RP.ATTR) do
				if p.after[a] ~= want[a] then
					p.note[#p.note + 1] = "A gem always moves 10 (or up to the 10 or 100 mark), so the nearest is " .. RP.words(p.after) .. "."
					break
				end
			end
		end
	else
		for _, a in ipairs(RP.ATTR) do
			if W[a] ~= nil then
				p.wrong[#p.wrong + 1] = "Type your innates as they are now first (Pyreal's Character window, Profile tab, \"Innate attributes\")."
				break
			end
		end
	end
	local credits, spec = tonumber(game.player.skill_credits) or 0, 0
	p.credits_now = credits
	local names = {}
	local skills = RP.now_skills()
	for n in pairs(skills) do
		names[#names + 1] = n
	end
	table.sort(names)
	for _, n in ipairs(names) do
		local d, has = RP.SKILLS[n], skills[n].rank
		local to = skill_wants()[n] or has
		for r = has, to + 1, -1 do
			p.drops[#p.drops + 1] = { skill = n, to = r - 1 }
			credits = credits + (r == 2 and d[2] or d[1])
		end
		if has == 0 and to >= 1 then
			p.trains[#p.trains + 1] = { skill = n, credits = d[1] }
			credits = credits - d[1]
		end
		if has < 2 and to == 2 then
			p.specs[#p.specs + 1] = { skill = n, credits = d[2] }
			credits = credits - d[2]
		end
		if to == 2 and d[2] ~= nil then
			spec = spec + d[1] + d[2]
		end
	end
	p.credits, p.spec, p.cap = credits, spec, RP.cap()
	if credits < 0 then
		p.wrong[#p.wrong + 1] = string.format("%d skill credit%s short.", -credits, credits == -1 and "" or "s")
	end
	if spec > p.cap and #p.specs > 0 then
		p.wrong[#p.wrong + 1] = string.format("%d credits' worth would be specialized, and %d is your limit. The Spirit Keeper's Totem of Specialized Skill raises it by 1.", spec, p.cap)
	end
	p.gems = 2 * #p.moves + #p.drops + #p.specs
	p.price = tonumber(C.S.rp_price) or 1
	p.mmd = p.gems * p.price
	p.nothing = p.gems == 0 and #p.trains == 0
	return p
end
-- A skill's base after the innates have moved (its own points left as they are).
function RP.base_after(name, base, now, after)
	local d = RP.SKILLS[name]
	if d[3] == nil or now == nil or after == nil then
		return base
	end
	local a0, a1 = 0, 0
	for _, k in ipairs(d[3]) do
		local cur = 0
		for _, a in ipairs(game.player.attributes or {}) do
			if low(a.name) == k then
				cur = tonumber(a.base) or 0
			end
		end
		a0, a1 = a0 + cur, a1 + cur + after[k] - now[k]
	end
	return base + math.floor(a1 / d[4] + 0.5) - math.floor(a0 / d[4] + 0.5)
end

-- For the window ----------------------------------------------------------------------------------------------

local GOOD, BAD, DIM, WARM = "#9BD49B", "#E08A8A", "#A8A29A", "#F0C060"
RP.names = {}
function RP.skill_rows(p)
	local rows, names, skills = {}, {}, RP.now_skills()
	for n in pairs(skills) do
		names[#names + 1] = n
	end
	-- What you have first, then the rest by name.
	table.sort(names, function(a, b)
		local ra, rb = skills[a].rank, skills[b].rank
		if ra ~= rb then
			return ra > rb
		end
		return a < b
	end)
	for i, n in ipairs(names) do
		local has, d = skills[n], RP.SKILLS[n]
		local to = skill_wants()[n] or has.rank
		local cr = 0
		if to > has.rank then
			cr = (has.rank == 0 and -d[1] or 0) - (to == 2 and d[2] or 0)
		elseif to < has.rank then
			cr = (has.rank == 2 and d[2] or 0) + (to == 0 and d[1] or 0)
		end
		local after = RP.base_after(n, has.base, p.now, p.after)
		rows[i] = { n, { text = RP.LEVEL[has.rank], color = has.rank == 0 and DIM or nil },
			{ text = to ~= has.rank and RP.LEVEL[to] or "", color = to > has.rank and GOOD or BAD },
			{ text = d[1] .. " / " .. (d[2] or "aug"), color = DIM }, cr ~= 0 and string.format("%+d", cr) or "",
			to ~= has.rank and "" or after ~= has.base and string.format("%d > %d", has.base, after) or tostring(has.base) }
	end
	RP.names = names
	return rows
end
local function list_of(l)
	local t = {}
	for i, x in ipairs(l) do
		t[i] = x.skill .. (x.to ~= nil and (" to " .. string.lower(RP.LEVEL[x.to])) or "")
	end
	return table.concat(t, ", ")
end
local function mmd(n)
	return string.format("%d MMD%s", n, n == 1 and "" or "s")
end
function RP.cost_rows(p)
	local r = {}
	if #p.moves > 0 then
		local by, order = {}, {}
		for _, m in ipairs(p.moves) do
			local k = RP.NAME[m.from] .. " to " .. RP.NAME[m.to]
			if by[k] == nil then
				by[k] = 0
				order[#order + 1] = k
			end
			by[k] = by[k] + m.n
		end
		for i, k in ipairs(order) do
			order[i] = by[k] .. " " .. k
		end
		r[#r + 1] = { "Move innates", table.concat(order, ", "), mmd(2 * #p.moves * p.price) }
	end
	if #p.drops > 0 then
		r[#r + 1] = { "Drop", list_of(p.drops), mmd(#p.drops * p.price) }
	end
	if #p.trains > 0 then
		local n = 0
		for _, x in ipairs(p.trains) do
			n = n + x.credits
		end
		r[#r + 1] = { "Train", list_of(p.trains), n .. " credits" }
	end
	if #p.specs > 0 then
		local n = 0
		for _, x in ipairs(p.specs) do
			n = n + x.credits
		end
		r[#r + 1] = { "Specialize", list_of(p.specs), mmd(#p.specs * p.price) .. ", " .. n .. " credits" }
	end
	if p.nothing then
		r[#r + 1] = { "Nothing yet", "Change an innate, or click a skill and say what it should be", "" }
	else
		local _, have = require("tradebot").notes()
		r[#r + 1] = { { text = "In all", color = WARM }, string.format("%d gems at %d MMD each. You carry %s.", p.gems, p.price, mmd(have)), { text = mmd(p.mmd), color = WARM } }
	end
	r[#r + 1] = { "Skill credits", string.format("%d unspent now", p.credits_now), { text = p.credits .. " left", color = p.credits < 0 and BAD or GOOD } }
	r[#r + 1] = { "Specialized", "what training and specializing them cost, all together", { text = p.spec .. " of " .. p.cap, color = p.spec > p.cap and BAD or GOOD } }
	for _, t in ipairs(p.wrong) do
		r[#r + 1] = { { text = "Not possible yet", color = BAD }, t, "" }
	end
	for _, t in ipairs(p.note) do
		r[#r + 1] = { { text = "Note", color = DIM }, t, "" }
	end
	return r
end

-- Doing it ----------------------------------------------------------------------------------------------------

-- The skill a gem's name begins with or holds: the longest that fits ("Magic Item Tinkering", not "Item Tinkering").
function RP.skill_in(name)
	local n, best = low(name), nil
	for k in pairs(RP.SKILLS) do
		if string.find(n, low(k), 1, true) and (best == nil or #k > #best) then
			best = k
		end
	end
	return best
end
-- The stock row for a gem: what = "drop", "spec" (a skill's), "lower", "raise" (an attribute's).
function RP.gem(stock, what, name)
	for _, row in ipairs(stock or {}) do
		local n = low(row.name)
		if what == "lower" or what == "raise" then
			if string.find(n, "of " .. (what == "lower" and "lowering " or "raising ") .. low(name), 1, true) then
				return row
			end
		elseif RP.skill_in(n) == name then
			local up = string.find(n, "enlighten", 1, true) or string.find(n, "speciali", 1, true) and not string.find(n, "unspeciali", 1, true)
			local down = string.find(n, "forgetful", 1, true) or string.find(n, "untrain", 1, true) or string.find(n, "unspeciali", 1, true) or string.find(n, "lower", 1, true)
			if what == "spec" and up and not down or what == "drop" and down and not up then
				return row
			end
		end
	end
	return nil
end
local function held(name)
	for _, it in ipairs(game.inventory.items() or {}) do
		if it.name == name and it.wielder == nil then
			return it
		end
	end
	return nil
end
local function open_shop()
	if vendor.info() ~= nil and #(vendor.info().stock or {}) > 0 then
		return true
	end
	return require("restock").reach_vendor({ name = require("rebuild").SHRINE })
end
-- A row's price in MMDs. (A shop that deals in pyreals has it in pyreals.)
local function price_of(row)
	local v = vendor.info()
	local n = tonumber(row.price) or 1
	if v ~= nil and v.currency == nil and n >= 1000 then
		n = n / 250000
	end
	return n
end
-- A gem in hand: one you carry already, else bought. Answers it, or nil and why.
local function get(what, name)
	local ok, why = open_shop()
	if not ok then
		return nil, "couldn't open the Shrine of Knowledge (" .. tostring(why) .. ")"
	end
	local stock = vendor.info().stock
	local row = RP.gem(stock, what, name)
	if row == nil then
		local names = {}
		for _, x in ipairs(stock) do
			names[#names + 1] = x.name
		end
		C.info("Respec: the Shrine of Knowledge sells: %s", table.concat(names, "; "))
		return nil, "the Shrine sells no gem for " .. name .. " that I could tell (its list is in your chat; send me logs)"
	end
	local it = held(row.name)
	if it ~= nil then
		return it
	end
	local good, no = pawait(vendor.buy({ { id = row.id, count = 1 } }))
	C.wait_for(function()
		it = held(row.name)
		return it ~= nil or C.cancelled
	end, 6)
	if it == nil then
		return nil, string.format("the %s wasn't bought (%s). Out of MMDs or pack space?", row.name, good == false and tostring(no) or "it never came")
	end
	return it
end
-- Something done with the server's question answered Yes (main.lua), until `done`.
local function sure(fn, done, secs)
	local RB = require("rebuild")
	RB.using = true
	local ok = pcall(fn)
	local good = ok and C.wait_for(function() return done() or C.cancelled end, secs or 8) and done()
	RB.using = false
	return good == true
end
local function rank_of(name)
	local x = RP.now_skills()[name]
	return x and x.rank or 0
end
local function base_of(a)
	for _, x in ipairs(game.player.attributes or {}) do
		if low(x.name) == a then
			return tonumber(x.base) or 0
		end
	end
	return 0
end
local HANDS = 0x100000 + 0x200000 + 0x400000 + 0x1000000 + 0x2000000
-- What's in your hands put away: the game won't drop a skill that something you wield asks for.
local function empty_hands()
	for _, it in ipairs(game.inventory.items() or {}) do
		local slot = nil
		pcall(function() slot = tonumber(it.slot) end)
		if it.wielder ~= nil and it.wielder == game.player.id and slot ~= nil and bit32.band(slot, HANDS) ~= 0 then
			pawait(items.unwield(it.id))
			task.sleep(500)
		end
	end
end
local function drop(x)
	local it, why = get("drop", x.skill)
	if it == nil then
		return false, why
	end
	if sure(function() pawait(act.use(it.id)) end, function() return rank_of(x.skill) <= x.to end) then
		return true
	end
	return false, x.skill .. " wasn't dropped. The game refuses while you wear something that asks for that skill: take it off and press Respec for Me again (the gem is in your pack)"
end
local function specialize(x)
	local it, why = get("spec", x.skill)
	if it == nil then
		return false, why
	end
	if sure(function() pawait(act.use(it.id)) end, function() return rank_of(x.skill) == 2 end) then
		return true
	end
	return false, x.skill .. " wasn't specialized (skill credits, or your limit of specialized credits). The gem is in your pack"
end
-- One move of innate points: both gems, combined, and the gem they make used.
local function transfer(m)
	local function made()
		for _, it in ipairs(game.inventory.items() or {}) do
			if string.find(low(it.name), m.from .. " to " .. m.to, 1, true) then
				return it
			end
		end
		return nil
	end
	local gem = made()
	if gem == nil then
		local a, why = get("lower", m.from)
		if a == nil then
			return false, why
		end
		local b
		b, why = get("raise", m.to)
		if b == nil then
			return false, why
		end
		if not sure(function() pawait(act.use_on(a.id, b.id)) end, function() return made() ~= nil end, 6)
			and not sure(function() pawait(act.use_on(b.id, a.id)) end, function() return made() ~= nil end, 6) then
			return false, "the two gems didn't combine (they're in your pack)"
		end
		gem = made()
	end
	local before = base_of(m.to)
	if not sure(function() pawait(act.use(gem.id)) end, function() return base_of(m.to) > before end) then
		return false, string.format("%s to %s didn't move (the gem is in your pack)", RP.NAME[m.from], RP.NAME[m.to])
	end
	-- (What you typed kept in step, by what the game says really moved.)
	local typed = parse(C.S.rp_now)
	if typed ~= nil then
		local n = base_of(m.to) - before
		typed[m.from], typed[m.to] = typed[m.from] - n, typed[m.to] + n
		C.S.rp_now = RP.words(typed)
		C.save()
	end
	return true
end
-- Trained within 30 seconds of your click (Train Now).
local function train_all(list)
	for _, x in ipairs(list) do
		if rank_of(x.skill) == 0 then
			local sk = RP.now_skills()[x.skill]
			local called, p = pcall(character.train_skill, sk.id)
			local ok, why = false, p
			if called then
				ok, why = pawait(p)
			end
			if not (ok ~= false and C.wait_for(function() return rank_of(x.skill) >= 1 end, 5)) then
				return false, x.skill .. " wasn't trained (" .. tostring(why) .. ")"
			end
		end
	end
	return true
end
local function trains_left()
	return RP.plan().trains
end
function RP.job()
	local p = RP.plan()
	if C.hunting() then
		require("tank").ask("bb_do", { what = "stop" })
	end
	info("to the Shrine of Knowledge.")
	if p.gems > 0 then
		local ok, why = open_shop()
		if not ok then
			return false, "couldn't get to the Shrine of Knowledge (" .. tostring(why) .. ")"
		end
		-- The prices as they are now.
		local row = #p.moves > 0 and RP.gem(vendor.info().stock, "lower", p.moves[1].from) or #p.drops > 0 and RP.gem(vendor.info().stock, "drop", p.drops[1].skill)
			or #p.specs > 0 and RP.gem(vendor.info().stock, "spec", p.specs[1].skill)
		if row ~= nil then
			local price = price_of(row)
			if price ~= p.price then
				C.S.rp_price = price
				C.save()
				if price > p.price then
					return false, string.format("a gem is %g MMD now, not %g: %g in all. Press Respec for Me again if that's fine", price, p.price, price * p.gems)
				end
				p.mmd = price * p.gems
			end
		end
		local _, have = require("tradebot").notes()
		if have < p.mmd then
			info("withdrawing %d MMDs.", math.ceil(p.mmd - have))
			C.type(require("restock").bank_command("w", "Trade notes (250k)", math.ceil(p.mmd - have)))
			C.wait_for(function() return select(2, require("tradebot").notes()) >= p.mmd or C.cancelled end, 8)
			have = select(2, require("tradebot").notes())
			if have < p.mmd then
				return false, string.format("it takes %d MMDs and you carry %d; the bank didn't give the rest. Nothing was bought", math.ceil(p.mmd), have)
			end
		end
	end
	if #p.drops > 0 then
		empty_hands()
	end
	local done, all = 0, #p.drops + #p.moves + #p.specs
	for _, part in ipairs({ { p.drops, drop, function(x) return "dropping " .. x.skill end },
		{ p.moves, transfer, function(m) return string.format("%d points, %s to %s", m.n, RP.NAME[m.from], RP.NAME[m.to]) end },
		{ p.specs, specialize, function(x) return "specializing " .. x.skill end } }) do
		if part[1] == p.specs and #trains_left() > 0 and not C.cancelled then
			-- Your click first: Pyreal trains a skill only right after one.
			RP.waiting = true
			info("press Train Now (Pyreal needs your click to train a skill).")
			C.toast("Respec: press Train Now on the Progression tab, Respec.")
			C.wait_for(function() return RP.clicked or C.cancelled end, 900)
			RP.waiting = false
			if not RP.clicked then
				return false, "Train Now wasn't pressed. Press Respec for Me to go on from here"
			end
			RP.clicked = false
			info("training.")
			local ok, why = train_all(trains_left())
			if not ok then
				return false, why
			end
		end
		for _, x in ipairs(part[1]) do
			if C.cancelled then
				return false, "stopped"
			end
			info("%s (%d of %d).", part[3](x), done + 1, all)
			local ok, why = part[2](x)
			if not ok then
				return false, why
			end
			done = done + 1
			C.breathe(math.huge)
		end
	end
	return true
end
function RP.go()
	if RP.waiting then
		RP.clicked = true
		return
	elseif RP.running then
		C.say("Respec: under way: %s", RP.status)
		return
	end
	local p = RP.plan()
	if p.nothing then
		C.say("Respec: nothing to change yet. Set an innate, or click a skill and say what it should be.")
		return
	elseif #p.wrong > 0 then
		C.say("Respec: not possible yet. %s", p.wrong[1])
		return
	end
	-- Asked twice: it can't be undone for nothing.
	local mark = string.format("%d/%d/%d/%d", #p.moves, #p.drops, #p.trains, #p.specs)
	if os.clock() - RP.sure > 20 or RP.sure_of ~= mark then
		RP.sure, RP.sure_of = os.clock(), mark
		RP.status = string.format("This takes %s and changes your character. Press again to do it.", mmd(p.mmd))
		RP.changed = true
		C.say("Respec: %s", RP.status)
		return
	end
	RP.sure = -100
	RP.running, RP.clicked, RP.waiting = true, false, false
	C.spawn("respec", function()
		local why = nil
		local ran, no = C.run("Respec", function()
			local ok, w2 = RP.job()
			if not ok then
				why = w2
			end
			return true
		end)
		RP.running, RP.waiting = false, false
		if ran == false then
			why = tostring(no)
		end
		if why == nil and not RP.plan().nothing then
			why = "stopped"
		end
		RP.status = why == nil and "done. Spend the XP that came back (Spend XP), put your gear on, then hunt." or "not finished: " .. why .. "."
		RP.changed = true
		C.say("Respec: %s", RP.status)
	end)
end
function RP.train_now()
	if RP.waiting then
		RP.clicked = true
		return
	end
	local p = RP.plan()
	if #p.trains == 0 then
		C.say("Respec: no skill to train in your plan.")
	elseif p.credits_now < p.trains[1].credits then
		C.say("Respec: %d skill credits unspent, and %s takes %d. Respec for Me frees them first.", p.credits_now, p.trains[1].skill, p.trains[1].credits)
	else
		C.spawn("respec train", function()
			local ok, why = train_all(p.trains)
			C.say("Respec: %s.", ok and "trained" or why)
			RP.changed = true
		end)
	end
end

-- The box -----------------------------------------------------------------------------------------------------

-- `more`: what comes under it in the box.
function RP.nodes(more)
	RP.changed, RP.shown = true, {}
	local now = RP.innates()
	local function num(a)
		local x = RP.extra(a)
		return C.ui_number{ id = "rp_" .. a, text = RP.NAME[a], value = tonumber(wants()[a]) or now and now[a] or 10 + x, min = 10 + x, max = 100 + x, step = 10, grow = 1 }
	end
	local out = { ui.label{ text = "Set what you want to be. It says what it costs, and can go to the Shrine of Knowledge and do it.", color = DIM },
		ui.row{ ui.input{ id = "rp_now", text = "Innates now", value = C.S.rp_now or "", placeholder = "Str / End / Coord / Quick / Focus / Self", grow = 1 }, ui.label{ id = "rp_read", text = "", color = DIM, grow = 1 } },
		ui.row{ num("strength"), num("endurance") },
		ui.row{ num("coordination"), num("quickness") },
		ui.row{ num("focus"), num("self") },
		ui.list{ id = "rp_skills", columns = { { title = "Skill", grow = 1 }, { title = "Now", width = 12 }, { title = "To be", width = 12 }, { title = "Train/spec", width = 11 }, { title = "Credits", width = 8 }, { title = "Base", width = 11 } }, rows = {}, height = 9 },
		ui.row{ ui.button{ id = "rp_s2", text = "Specialized" }, ui.button{ id = "rp_s1", text = "Trained" }, ui.button{ id = "rp_s0", text = "Untrained" }, ui.button{ id = "rp_clear", text = "All as It Is Now" } },
		ui.list{ id = "rp_cost", columns = { { title = "What it takes", width = 16 }, { title = "", grow = 1 }, { title = "Cost", width = 20 } }, rows = {}, height = 8 },
		ui.row{ ui.button{ id = "rp_go", text = "Respec for Me" }, ui.button{ id = "rp_train", text = "Train Now" }, ui.label{ id = "rp_status", text = "", color = "#8FC7F0", grow = 1 } } }
	for _, n in ipairs(more or {}) do
		out[#out + 1] = n
	end
	return out
end
local function set_level(rank)
	local n = RP.picked
	if n == nil then
		C.say("Respec: click a skill in the list first.")
		return
	end
	local ok, why = RP.want_skill(n, rank)
	if not ok then
		C.say("Respec: %s.", why)
	end
end
RP.CLICKS = { rp_go = RP.go, rp_train = RP.train_now, rp_s0 = function() set_level(0) end, rp_s1 = function() set_level(1) end, rp_s2 = function() set_level(2) end,
	rp_clear = function()
		RP.clear()
		RP.show_wants()
	end }
function RP.clicked_on(e)
	local fn = RP.CLICKS[e.id]
	if fn == nil then
		return false
	end
	fn()
	return true
end
function RP.selected(e)
	if e.id == "rp_cost" then
		return true
	elseif e.id ~= "rp_skills" then
		return false
	end
	RP.picked = RP.names[e.rows and e.rows[1] or 0]
	return true
end
function RP.show_wants()
	local now = RP.innates()
	for _, a in ipairs(RP.ATTR) do
		if now ~= nil or wants()[a] ~= nil then
			C.num_show("main", "rp_" .. a, tonumber(wants()[a]) or now[a])
		end
	end
end
function RP.change(e)
	local a = string.match(tostring(e.id), "^rp_(%a+)$")
	if a == "now" then
		C.S.rp_now = tostring(e.value or "")
		C.save()
		RP.changed = true
		if parse(C.S.rp_now) ~= nil then
			RP.show_wants()
		end
		return true
	elseif a ~= nil and RP.NAME[a] ~= nil then
		RP.want(a, tonumber(e.value))
		return true
	end
	return false
end
local slow = -100
function RP.tick()
	local win = C.WINS and C.WINS.main
	if win == nil or not RP.changed and os.clock() - slow < 3 then
		return
	end
	slow, RP.changed = os.clock(), false
	RP.shown = RP.shown or {}
	local function put(id, key, value, mark)
		if RP.shown[id .. key] ~= mark then
			RP.shown[id .. key] = mark
			pcall(function() win:get(id)[key] = value end)
		end
	end
	local function mark(rows)
		local l = {}
		for _, r in ipairs(rows) do
			for _, x in ipairs(r) do
				l[#l + 1] = type(x) == "table" and x.text or x
			end
		end
		return table.concat(l, "|")
	end
	local p = RP.plan()
	local now, how = RP.innates()
	put("rp_read", "text", now and RP.words(now) .. ", " .. how or "Type them as Pyreal's Character window shows them (Profile tab)", now and RP.words(now) .. how or "")
	local rows = RP.skill_rows(p)
	local m = mark(rows)
	if RP.shown.rp_skillsrows ~= m then
		put("rp_skills", "rows", rows, m)
		for i, n in ipairs(RP.names) do
			if n == RP.picked then
				pcall(function() win:get("rp_skills").selected = i end)
			end
		end
	end
	rows = RP.cost_rows(p)
	put("rp_cost", "rows", rows, mark(rows))
	put("rp_status", "text", RP.status, RP.status)
end
return RP
