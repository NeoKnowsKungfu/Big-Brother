-- Enlightenment: what it takes, buying the auras still missing, and the trip to the Font of Enlightenment and
-- Rebirth; and the record of each time, per character.
--
-- From the game's own data (the Font, Nalicana, the four Seers):
--   * The Font asks for level 275 in the game's data; Conquest goes to 300 and asks for 300. Every luminance
--     aura but the skill credits (World 10, Nalicana's eight others 5 each, the Seer's two 5 each), 25 free
--     slots in the main pack, and Nalicana's Test done. Master of a society (rank 1001): on Conquest only from
--     the 10th enlightenment (players on the server, December 2026). Then: "Would you like to become enlightened...?"
--   * Conquest's own rules (its wiki, conquestac.fandom.com, from the patch notes): level 300, no vitae penalty,
--     25 free pack slots, outdoors, out of combat; the luminance auras (all but the skill credits) only after
--     ENL 10; Master of a society only after ENL 30; at most 100. Each costs 100 Conquest Coins and 1,000,000
--     banked luminance times the level enlightened to (ENL 2: 200 coins, 2M).
--   * Conquest, at least for the first ten (players, December 2026): no trip to the Font. Typing /enl asks
--     "Enlightening to level 1 will cost: - 1,000,000 Luminance - 100 Conquest Coins. Are you sure you want
--     to enlighten?" and Yes enlightens there and then. Big Brother tries /enl first and goes to the Font only
--     when /enl asks nothing (later levels may still need the Font).
--   * An aura is bought by picking up its token where it lies by the Seer, handing it to the Seer, and
--     answering Yes to "spend ... Luminance".
--   * A Seer other than the one you walk with asks "Are you willing to be stripped of the enhancements ...":
--     Big Brother answers Yes only when you chose that Seer under Your Seer (say, after respecing from magic to
--     melee), and No any other time.

local C = require("core")
local EN = {}

EN.status = "Ready"
-- The Font, in the Temple of the Font; the portal there by the Deru Tree on the Viridian Rise; and the
-- Ancient Statue at the Menhir Ring that lets one who has done Access to the Viridian Rise in.
EN.TEMPLE = 0x596B
EN.FONT = { cell = 0x596B012A, x = 10.06, y = -108.99, z = 6.0 }
EN.PORTAL = { cell = 0xB54A002E, x = 133.54, y = 133.52, z = 114.92 }
EN.GATE = { cell = 0xB349001C, x = 83.0, y = 76.6, z = 63.2 }
EN.SEERS = { "not chosen yet", "Shade of Lady Adja", "Ka'hiri", "Liam of Gelid", "Lord Tyragar" }
EN.AFTER = { "go to your lifestone (/ls)", "go to the Marketplace", "go back where you were", "stay at the Font", "log out" }
EN.LEVEL = 300
-- The enlightenment from which Master of a society is asked for (Conquest: "required after ENL 30"), and from
-- which the auras are ("required after ENL 10"); the most there are.
EN.MASTER_AT = 31
EN.AURAS_AT = 11
EN.MOST = 100
-- What /enl asked for the 1st enlightenment (Conquest's dialog); each one /enl asks is kept in C.S.enl_cost.
EN.FIRST_COST = { level = 1, lum = 1000000, coins = 100 }

-- The token for each aura, by the Seer who takes it.
local TOKENS = {
	Nalicana = {
		["Aetheric Vision"] = "Token of the Aura of Aetheric Vision", ["Craftsman"] = "Token of the Aura of the Craftsman",
		["Glory"] = "Token of the Aura of Glory", ["Mana Flow"] = "Token of the Aura of Mana Flow",
		["Mana Infusion"] = "Token of the Aura of Mana Infusion", ["Protection"] = "Token of the Aura of Protection",
		["Purity"] = "Token of the Aura of Purity", ["Temperance"] = "Token of the Aura of Temperance",
		["Valor"] = "Token of the Aura of Valor", ["World"] = "Token of the Aura of the World",
	},
	["Shade of Lady Adja"] = { ["Specialization"] = "Light Falatacot Token of the Aura of Specialization Mastery",
		["Invulnerability"] = "Light Falatacot Token of the Aura of Invulnerability" },
	["Ka'hiri"] = { ["Specialization"] = "Dark Falatacot Token of the Aura of Specialization Mastery",
		["Destruction"] = "Dark Falatacot Token of the Aura of Destruction" },
	["Liam of Gelid"] = { ["Retribution"] = "Dericost Token of the Aura of Retribution", ["Destruction"] = "Dericost Token of the Aura of Destruction" },
	["Lord Tyragar"] = { ["Hardening"] = "Haebrean Token of the Aura of Hardening", ["Invulnerability"] = "Haebrean Token of the Aura of Invulnerability" },
}
EN.TOKENS = TOKENS

local function int(p)
	local ok, n = pcall(game.player_int, p)
	return ok and tonumber(n) or nil
end
function EN.count()
	return int(390) or 0
end
function EN.level()
	return tonumber(game.player.level) or int(25) or 0
end
-- Whether the next enlightenment asks for Master.
function EN.needs_master()
	return EN.count() + 1 >= EN.MASTER_AT
end
-- Whether the next enlightenment asks for the auras.
function EN.needs_auras()
	return EN.count() + 1 >= EN.AURAS_AT
end
-- Whether a vitae penalty is on you (Conquest won't enlighten you with one).
function EN.vitae()
	for _, e in ipairs(game.player.enchantments or {}) do
		if string.find(string.lower(e.name or ""), "vitae", 1, true) then
			return true
		end
	end
	return false
end
function EN.master()
	local best = math.max(int(287) or 0, int(288) or 0, int(289) or 0)
	return best >= 1001, best
end
function EN.free()
	local ok, n = pcall(function() return game.inventory.free_slots end)
	return ok and tonumber(n) or nil
end
function EN.luminance()
	local held, most = nil, nil
	pcall(function()
		local l = game.player.luminance
		held, most = l and tonumber(l.earned) or nil, l and tonumber(l.max) or nil
	end)
	return held, most
end

-- The Seer the character walks with, from the ranks bought (above Nalicana's five, where they share a
-- property); else the one chosen on the page. Answers the name or nil, and why when nil.
function EN.seer()
	local spec = int(344) or 0
	local dmg, red = math.max(0, (int(333) or 0) - 5), math.max(0, (int(334) or 0) - 5)
	local crit, critred = math.max(0, (int(335) or 0) - 5), math.max(0, (int(336) or 0) - 5)
	local walked = nil
	if crit > 0 then
		walked = "Liam of Gelid"
	elseif critred > 0 then
		walked = "Lord Tyragar"
	elseif spec > 0 and red > 0 then
		walked = "Shade of Lady Adja"
	elseif spec > 0 and dmg > 0 then
		walked = "Ka'hiri"
	end
	local chosen = C.S.enl_seer
	if chosen == EN.SEERS[1] or TOKENS[chosen or ""] == nil then
		chosen = nil
	end
	EN.walking = walked
	-- What you chose wins, even over the Seer you walk with now: that's a switch, and you meant it.
	if chosen ~= nil then
		return chosen
	end
	if walked ~= nil then
		return walked
	end
	-- Partly bought: only the Seers who teach that aura can be the one.
	local could = {}
	if spec > 0 then
		could = { ["Shade of Lady Adja"] = true, ["Ka'hiri"] = true }
	elseif dmg > 0 then
		could = { ["Ka'hiri"] = true, ["Liam of Gelid"] = true }
	elseif red > 0 then
		could = { ["Shade of Lady Adja"] = true, ["Lord Tyragar"] = true }
	end
	if next(could) ~= nil then
		if chosen ~= nil and could[chosen] then
			return chosen
		end
		local names = {}
		for n in pairs(could) do
			names[#names + 1] = n
		end
		table.sort(names)
		return nil, "you've bought from " .. table.concat(names, " or ") .. ": choose which under Your Seer"
	end
	if chosen ~= nil then
		return chosen
	end
	return nil, "choose Your Seer first (you can only ever use one)"
end

local function costs(a)
	local out = {}
	for n in string.gmatch(tostring(a.cost or ""), "[%d,]+") do
		local v = tonumber((string.gsub(n, ",", "")))
		if v ~= nil and v > 0 then
			out[#out + 1] = v
		end
	end
	return out
end

-- The auras enlightenment still needs, in the order to buy them (Nalicana's first: a Seer's aura needs
-- hers at five): { a, have, cost (of the next rank), left (luminance for every rank left) } each.
function EN.missing(seer)
	local AU = require("augs")
	local out = {}
	if not AU.ready then
		return out
	end
	local seers = {}
	for _, a in ipairs(AU.list) do
		if a.kind == "lum" and a.group ~= "Luminance Items" and a.name ~= "Skill" and (a.npc == "Nalicana" or a.npc == seer) then
			local have = AU.have(a) or 0
			if have < a.most then
				local c = costs(a)
				local left = 0
				for r = have + 1, a.most do
					left = left + (c[r] or c[#c] or 0)
				end
				local row = { a = a, have = have, cost = c[have + 1] or c[#c] or 0, left = left }
				if a.npc == "Nalicana" then
					out[#out + 1] = row
				else
					seers[#seers + 1] = row
				end
			end
		end
	end
	for _, r in ipairs(seers) do
		out[#out + 1] = r
	end
	return out
end

-- How many of the 65 aura ranks the character has.
function EN.ranks()
	local AU = require("augs")
	local seer = EN.seer()
	local have = 0
	if not AU.ready then
		return nil
	end
	for _, a in ipairs(AU.list) do
		if a.kind == "lum" and a.group ~= "Luminance Items" and a.name ~= "Skill" and (a.npc == "Nalicana" or a.npc == seer) then
			have = have + math.min(a.most, AU.have(a) or 0)
		end
	end
	return have
end

-- The Font's checks, as rows: { what, you, ok }.
-- "1,000,000" as 1000000.
local function num(v)
	return tonumber((string.gsub(v or "", "[^%d]", "")))
end
-- Reads /enl's question: the level and what it costs. Answers { level, lum, coins } or nil.
function EN.read_cost(text)
	local low = string.lower(text or "")
	local lvl = tonumber(string.match(low, "enlightening to level%s*(%d+)"))
	if lvl == nil then
		return nil
	end
	return { level = lvl, lum = num(string.match(low, "([%d,]+)%s*luminance")) or 0,
		coins = num(string.match(low, "([%d,]+)%s*conquest coins?")) or 0 }
end
-- What the next enlightenment costs by /enl, when known (the 1st, or the one /enl last asked for this level).
function EN.cost()
	local next_level = EN.count() + 1
	local seen = C.S.enl_cost
	if type(seen) == "table" and tonumber(seen.level) == next_level then
		return seen
	end
	-- Conquest's formula: 100 coins and 1M luminance times the level enlightened to.
	return { level = next_level, lum = 1000000 * next_level, coins = 100 * next_level }
end

-- The Conquest bank (/b b), read before enlightening: luminance and Conquest Coins kept there count too.
EN.bank = nil
local reading_bank = false
C.on("chat.line", function(e)
	if not reading_bank then
		return
	end
	for line in string.gmatch(e.text or "", "[^\r\n]+") do
		local low = string.lower(line)
		if string.find(low, "[bank]", 1, true) then
			local lum = string.match(low, "^%s*%[bank%]%s*luminance:%s*([%d,]+)")
			local coins = string.match(low, "^%s*%[bank%]%s*conquest coins[^:]*:%s*([%d,]+)")
			EN.bank = EN.bank or {}
			if lum ~= nil then
				EN.bank.lum = num(lum)
			end
			if coins ~= nil then
				EN.bank.coins = num(coins)
			end
			EN.bank.at = os.clock()
		end
	end
end)
-- Types /b b and waits for the answer (in a task). Answers EN.bank, or nil when the bank didn't answer.
function EN.read_bank()
	local at = os.clock()
	reading_bank = true
	EN.bank = nil
	if C.type("/b b") then
		C.wait_for(function()
			return (EN.bank ~= nil and EN.bank.lum ~= nil and EN.bank.coins ~= nil) or C.cancelled
		end, 6)
		task.sleep(300)
	end
	reading_bank = false
	if EN.bank ~= nil and (EN.bank.at or 0) >= at then
		return EN.bank
	end
	EN.bank = nil
	return nil
end
-- Luminance on you, and in the bank when it was read in the last 10 minutes.
local function bank_fresh()
	return EN.bank ~= nil and os.clock() - (EN.bank.at or -1e9) < 600 and EN.bank or nil
end
function EN.all_luminance()
	local held = EN.luminance()
	local b = bank_fresh()
	if b ~= nil and b.lum ~= nil then
		return (held or 0) + b.lum, held, b.lum
	end
	return held, held, nil
end

function EN.checks()
	local rows = {}
	local lvl = EN.level()
	rows[#rows + 1] = { "Level " .. EN.LEVEL, tostring(lvl), lvl >= EN.LEVEL }
	local ranks = EN.ranks()
	if EN.needs_auras() then
		rows[#rows + 1] = { "Luminance auras (all but Skill)", ranks and (ranks .. " of 65") or "?", ranks ~= nil and ranks >= 65 }
	else
		rows[#rows + 1] = { "Luminance auras (from ENL " .. EN.AURAS_AT .. ")", ranks and (ranks .. " of 65; not needed yet") or "not needed yet", true }
	end
	local master, rank = EN.master()
	if EN.needs_master() then
		rows[#rows + 1] = { "Master of a society", master and "Master" or (rank > 0 and "not Master yet" or "not in a society"), master }
	else
		rows[#rows + 1] = { "Master of a society (from ENL " .. EN.MASTER_AT .. ")", master and "Master" or "not needed yet", true }
	end
	local free = EN.free()
	rows[#rows + 1] = { "25 free slots in your main pack", free and tostring(free) or "?", free ~= nil and free >= 25 }
	local v = EN.vitae()
	rows[#rows + 1] = { "No vitae penalty", v and "vitae on you" or "none", not v }
	local cost = EN.cost()
	if cost ~= nil then
		local all, _, banked = EN.all_luminance()
		local b = bank_fresh()
		local coins = b and b.coins
		local you = (all and EN.millions(all) or "?") .. (coins and (", " .. coins .. " coins") or "")
		rows[#rows + 1] = { string.format("/enl: %s luminance, %d Conquest Coins", EN.millions(cost.lum), cost.coins or 0),
			banked == nil and (you .. " (bank not read)") or you,
			banked == nil or ((all or 0) >= (cost.lum or 0) and (coins == nil or coins >= (cost.coins or 0))) }
	else
		rows[#rows + 1] = { "/enl's cost (shown when it asks)", "not known yet", true }
	end
	return rows
end

-- Whether every check passes, but for auras that can be bought now; and what stands in the way.
function EN.ready()
	local lvl = EN.level()
	if lvl < EN.LEVEL then
		return false, string.format("level %d of %d", lvl, EN.LEVEL)
	end
	if EN.count() >= EN.MOST then
		return false, string.format("%d enlightenments is the most there are", EN.MOST)
	end
	if EN.needs_master() and not EN.master() then
		return false, "from your " .. EN.MASTER_AT .. "st enlightenment you must be a Master of a society"
	end
	if EN.vitae() then
		return false, "you have a vitae penalty; it must be gone first"
	end
	local seer, why = EN.seer()
	local missing = EN.needs_auras() and EN.missing(seer) or {}
	if seer == nil and #missing > 0 then
		return false, why
	end
	local need = 0
	for _, m in ipairs(missing) do
		need = need + m.left
	end
	local held = EN.luminance()
	if need > 0 and (held or 0) < need then
		return false, string.format("the auras left cost %s luminance; you hold %s", EN.millions(need), held and EN.millions(held) or "?")
	end
	-- /enl's cost: counted with the bank only when the bank was read (luminance kept there counts); without it,
	-- the server decides.
	local cost = EN.cost()
	local b = bank_fresh()
	if cost ~= nil and b ~= nil then
		local all = EN.all_luminance()
		if (cost.lum or 0) > 0 and (all or 0) < need + cost.lum then
			return false, string.format("%s luminance for the auras left and /enl (%s); you hold %s, the bank included",
				EN.millions(need + cost.lum), EN.millions(cost.lum), EN.millions(all or 0))
		end
		if b.coins ~= nil and (cost.coins or 0) > b.coins then
			return false, string.format("/enl costs %d Conquest Coins; the bank has %d", cost.coins, b.coins)
		end
	end
	return true
end

-- 19,000,000 as "19.0M", 850,000 as "850k".
function EN.millions(v)
	v = tonumber(v) or 0
	if v >= 1000000 then
		return string.format("%.1fM", v / 1000000)
	elseif v >= 1000 then
		return string.format("%dk", math.floor(v / 1000))
	end
	return tostring(v)
end

-- The record ---------------------------------------------------------------------------------------

-- Notes each new enlightenment, with when; the first one seen is kept as it was found.
function EN.note()
	local n = EN.count()
	local seen = tonumber(C.S.enl_seen)
	if seen == nil then
		C.S.enl_seen, C.S.enl_history = n, C.S.enl_history or {}
		if n > 0 then
			table.insert(C.S.enl_history, { n = n, at = nil })
		end
		C.save()
	elseif n > seen then
		C.S.enl_history = C.S.enl_history or {}
		table.insert(C.S.enl_history, { n = n, at = os.time() })
		C.S.enl_seen = n
		C.save()
		EN.changed = true
	end
end

-- One line: the count, and when the last and the first were.
function EN.head()
	local n = EN.count()
	local h = C.S.enl_history or {}
	if n == 0 then
		return "Not enlightened yet."
	end
	local last = h[#h]
	local first = nil
	for _, e in ipairs(h) do
		if e.at ~= nil then
			first = e
			break
		end
	end
	local function when(e)
		return e and e.at and os.date("%b %d, %Y", e.at) or nil
	end
	local s = string.format("Enlightenment %d.", n)
	if when(last) then
		local days = math.floor((os.time() - last.at) / 86400)
		s = s .. string.format(" Last: %s (%s).", when(last), days == 0 and "today" or (days .. " days ago"))
	end
	if first ~= nil and first ~= last then
		s = s .. string.format(" First Big Brother saw: ENL %d on %s.", first.n, when(first))
	end
	return s
end

-- The server's questions -----------------------------------------------------------------------------

-- Big Brother's answer to a Yes/No after its own give or use, or nil to leave it to the usual answer.
function EN.answer(text)
	local low = string.lower(text or "")
	if string.find(low, "already chosen another path", 1, true) or string.find(low, "stripped of the enhancements", 1, true) then
		-- Switching Seers loses every rank bought from the other: only when you chose the new one yourself.
		local yes = EN.buying ~= nil and EN.buying_from ~= nil and EN.buying_from == C.S.enl_seer
		if yes then
			EN.switched = os.clock()
		end
		return yes
	end
	if string.find(low, "become enlightened", 1, true) then
		return EN.armed == true
	end
	-- Conquest's /enl: "Enlightening to level N will cost: ... Are you sure you want to enlighten?"
	if string.find(low, "want to enlighten", 1, true) or string.find(low, "enlightening to level", 1, true) then
		local cost = EN.read_cost(text)
		if cost ~= nil then
			C.S.enl_cost = cost
			EN.changed = true
		end
		EN.asked = os.clock()
		return EN.armed == true
	end
	if string.find(low, "luminance", 1, true) and (string.find(low, "spend", 1, true) or string.find(low, "cost is", 1, true)) then
		return EN.buying ~= nil
	end
	return nil
end

local heard = {}
C.on("chat.line", function(e)
	if not (EN.buying or EN.armed or EN.gate) then
		return
	end
	local t = e.text or ""
	local low = string.lower(t)
	for _, w in ipairs({ "you do not have enough luminance", "maxxed out", "refuses your gesture", "come back when you are ready",
		"you must ", "already reached the highest level", "statue seems to be recharging", "statue remains inert",
		"you have become enlightened", "missing a power source", "you must wait", "not enough", "you need ",
		"unknown command", "font of enlightenment", "cannot enlighten while teleporting", "cannot enlighten while inside", "cannot enlighten while in combat", "peace mode" }) do
		if string.find(low, w, 1, true) then
			heard[#heard + 1] = { w = w, text = t, at = os.clock() }
		end
	end
end)
local function heard_since(at, words)
	for i = #heard, 1, -1 do
		local h = heard[i]
		if h.at >= at then
			for _, w in ipairs(words) do
				if h.w == w then
					return h.text
				end
			end
		end
	end
	return nil
end

-- Doing it ---------------------------------------------------------------------------------------

local function say(fmt, ...)
	EN.status = "Enlightenment: " .. string.format(fmt, ...)
	C.info("%s", EN.status)
	EN.changed = true
end
local function tell(fmt, ...)
	EN.status = "Enlightenment: " .. string.format(fmt, ...)
	C.say("%s", EN.status)
	EN.changed = true
end

local function block(p)
	return p and p.cell and math.floor(p.cell / 0x10000) or nil
end
local function in_pack(name)
	for _, it in ipairs(game.inventory.items()) do
		if it.name == name then
			return it
		end
	end
	return nil
end
local function nearest(name, class)
	local ok, o = pcall(function()
		return game.world:first({ name = name, class = class, sort = "distance" })
	end)
	return ok and o or nil
end

-- Buys one rank of an aura. Inside C.run. Answers true, or false and why.
local function buy_rank(m)
	local R, V = require("restock"), require("travel")
	local a = m.a
	local token = TOKENS[a.npc] and TOKENS[a.npc][a.name]
	if token == nil then
		return false, "no token is known for " .. a.name
	end
	local held = EN.luminance() or 0
	if held < m.cost then
		return false, string.format("%s costs %d luminance; you hold %d", a.name, m.cost, held)
	end
	local seer = nearest(a.npc)
	if seer == nil or (seer:distance() or 999) > 60 then
		if a.place == nil then
			return false, "where " .. a.npc .. " stands isn't known"
		end
		say("travelling to %s.", a.npc)
		local ok, why = V.to(a.place)
		if C.cancelled then
			return false, "cancelled"
		end
		C.wait_for(function() return nearest(a.npc) ~= nil end, 8)
		seer = nearest(a.npc)
		if seer == nil then
			return false, string.format("%s isn't in sight (%s)", a.npc, tostring(why or "travel ended short"))
		end
	end
	-- The token, from the pack, else where it lies by the Seer (it comes back a while after it is taken).
	local t = in_pack(token)
	if t == nil then
		local w = nil
		C.wait_for(function()
			w = nearest(token)
			return w ~= nil or C.cancelled
		end, 90)
		if w == nil then
			return false, "the " .. token .. " isn't lying here (someone else may have it: wait a minute and try again)"
		end
		pawait(items.move(w.id))
		C.wait_for(function() return in_pack(token) ~= nil or C.cancelled end, 15)
		t = in_pack(token)
		if t == nil then
			return false, "could not pick up the " .. token
		end
	end
	R.walk_to(function() return seer.id end, function() return (seer:distance() or 99) <= 3 end, false, "Enlightenment")
	local AU = require("augs")
	local before, at = AU.have(a) or 0, os.clock()
	EN.buying, EN.buying_from = a.name, a.npc
	local ok, why = pawait(items.give(t.id, seer.id))
	local done = ok and C.wait_for(function()
		return (AU.have(a) or 0) > before or C.cancelled
			or heard_since(at, { "you do not have enough luminance", "maxxed out", "refuses your gesture", "come back when you are ready" }) ~= nil
	end, 20)
	EN.buying, EN.buying_from = nil, nil
	if (AU.have(a) or 0) > before then
		return true
	end
	if EN.switched ~= nil and EN.switched >= at then
		-- The old Seer's gifts are gone; what's missing is worked out again, and this one bought anew.
		task.sleep(2000)
		return false, "switched"
	end
	local said = heard_since(at, { "you do not have enough luminance", "maxxed out", "refuses your gesture", "come back when you are ready" })
	return false, said or (not ok and tostring(why)) or (done and "it didn't take" or "no answer from " .. a.npc)
end

-- Buys every rank still missing that the luminance held pays for. Inside C.run. Answers the ranks bought,
-- and why it stopped (nil when nothing is left).
function EN.buy_all()
	local AU = require("augs")
	AU.load()
	local seer, why = EN.seer()
	local bought, switched = 0, false
	for _ = 1, 70 do
		if C.cancelled then
			return bought, "cancelled"
		end
		local missing = EN.missing(seer)
		if #missing == 0 then
			return bought, nil
		end
		local m = missing[1]
		if m.a.npc ~= "Nalicana" and seer == nil then
			return bought, why
		end
		say("buying %s, rank %d of %d (%d luminance).", m.a.name, m.have + 1, m.a.most, m.cost)
		local ok, err = buy_rank(m)
		if not ok and err == "switched" and not switched then
			switched = true
			say("switched to %s; the ranks bought from your old Seer are gone.", m.a.npc)
		elseif not ok then
			return bought, err
		else
			bought = bought + 1
			AU.changed = true
		end
	end
	return bought, "stopped after 70 tries"
end

-- Into the Temple of the Font. Inside C.run. Answers true, or false and why.
local function to_temple()
	local V = require("travel")
	if block(game.player.position) == EN.TEMPLE then
		return true
	end
	local function by_portal()
		local p = nil
		C.wait_for(function()
			p = nearest("Temple of the Font", "Portal")
			return p ~= nil or C.cancelled
		end, 6)
		if p == nil or (p:distance() or 999) > 80 then
			return false
		end
		V.through(p)
		return block(game.player.position) == EN.TEMPLE
	end
	say("travelling to the Temple of the Font portal by the Deru Tree.")
	V.to(EN.PORTAL)
	if C.cancelled then
		return false, "cancelled"
	elseif block(game.player.position) == EN.TEMPLE or by_portal() then
		return true
	end
	-- Not reachable on foot: the Ancient Statue at the Menhir Ring lets one with the Viridian flag in.
	say("into the Viridian Rise by the Ancient Statue at the Menhir Ring.")
	local ok, why = V.to(EN.GATE)
	if C.cancelled then
		return false, "cancelled"
	end
	local statue = nearest("Ancient Statue of the Viridian Rise")
	if statue == nil then
		return false, "couldn't reach the Ancient Statue at the Menhir Ring (" .. tostring(why or "?") .. ")"
	end
	require("restock").walk_to(function() return statue.id end, function() return (statue:distance() or 99) <= 3 end, false, "Enlightenment")
	local before, at = C.arrivals(), os.clock()
	EN.gate = true
	pawait(act.use(statue.id))
	local went = C.wait_for(function() return C.teleporting(before) or C.cancelled end, 10)
	EN.gate = nil
	if not went then
		local said = heard_since(at, { "statue seems to be recharging", "statue remains inert", "missing a power source", "you must wait" })
		if said ~= nil and string.find(string.lower(said), "inert", 1, true) then
			return false, "the statue won't let you in: do Access to the Viridian Rise first (ConQUESTS lists it)"
		end
		return false, said or "the statue didn't take you into the Viridian Rise"
	end
	C.wait_for(function() return C.arrivals() > before or C.cancelled end, 60)
	task.sleep(3000)
	say("on the Viridian Rise; to the Temple of the Font portal.")
	V.to(EN.PORTAL)
	if block(game.player.position) == EN.TEMPLE or by_portal() then
		return true
	end
	return false, "couldn't get to the Temple of the Font portal"
end

-- Conquest's way: /enl, and Yes to what it asks. Inside C.run. Answers true; false and why when it asked and
-- didn't enlighten (or the server said no); nil when /enl asked nothing, so the Font is the way.
local REFUSED = { "you must ", "already reached the highest level", "not enough", "you do not have enough luminance", "you need " }
-- "Cannot enlighten while teleporting or busy. Complete your movement and try again.": a jump clears it.
local BUSY = { "cannot enlighten while teleporting", "cannot enlighten while in combat", "peace mode" }
-- "Cannot enlighten while inside a dungeon. Find an exit or recall to begin your enlightenment." (The
-- Marketplace counts.) A lifestone recall clears it.
local DUNGEON = { "cannot enlighten while inside" }
-- Out of any dungeon or the Marketplace, by your lifestone (in a task). Answers true when outside.
function EN.outside()
	local R = require("restock")
	if not R.indoors() then
		return true
	end
	say("you're inside (a dungeon or the Marketplace), and /enl won't work there: recalling to your lifestone.")
	C.recall(function() return C.type("/ls") end)
	task.sleep(2000)
	return not R.indoors()
end
-- Peace mode (the server won't enlighten one in combat mode), a jump in place, and the landing (in a task).
function EN.peace()
	-- (Kept in peace while enlightening: "Stay in combat mode" leaves you be.)
	require("stance").peace_for(120)
	local mode = tonumber(game.player.combat_mode) or 1
	if mode > 1 then
		pcall(function() pawait(combat.set_mode("peace")) end)
		task.sleep(800)
	end
end
function EN.hop()
	EN.peace()
	pcall(function() nav.stop() end)
	local ok = pcall(function() pawait(nav.jump({ ms = 0 })) end)
	task.sleep(ok and 1500 or 500)
end
local function enl_once(before)
	local at = os.clock()
	EN.armed, EN.asked = true, nil
	local ok, why = C.type("/enl")
	if not ok then
		EN.armed = false
		return nil, why
	end
	C.wait_for(function()
		return EN.asked ~= nil or EN.count() > before or C.cancelled or heard_since(at, REFUSED) ~= nil
			or heard_since(at, BUSY) ~= nil or heard_since(at, DUNGEON) ~= nil
			or heard_since(at, { "unknown command", "font of enlightenment" }) ~= nil
	end, 8)
	if heard_since(at, BUSY) ~= nil then
		EN.armed = false
		return "busy"
	end
	if heard_since(at, DUNGEON) ~= nil then
		EN.armed = false
		return "dungeon"
	end
	if EN.asked == nil and EN.count() <= before then
		EN.armed = false
		local no = heard_since(at, REFUSED)
		if no ~= nil and heard_since(at, { "font of enlightenment" }) == nil then
			return false, no
		end
		return nil, "/enl asked nothing"
	end
	C.wait_for(function()
		return EN.count() > before or C.cancelled or heard_since(at, REFUSED) ~= nil or heard_since(at, BUSY) ~= nil
			or heard_since(at, DUNGEON) ~= nil
	end, 25)
	EN.armed = false
	if EN.count() > before then
		return true
	end
	if heard_since(at, BUSY) ~= nil then
		return "busy"
	end
	if heard_since(at, DUNGEON) ~= nil then
		return "dungeon"
	end
	return false, heard_since(at, REFUSED) or "/enl didn't enlighten you (Conquest Coins short?)"
end
-- Jumps first (the server won't enlighten one it counts as moving), and again after each "busy", 3 tries.
local function use_enl()
	local before = EN.count()
	local recalled = false
	if not EN.outside() then
		return false, "still inside after recalling to your lifestone; /enl works only outside dungeons and the Marketplace"
	end
	for try = 1, 4 do
		EN.hop()
		if C.cancelled then
			return false, "cancelled"
		end
		local ok, why = enl_once(before)
		if ok == "dungeon" then
			if recalled then
				return false, "the server says you're inside a dungeon, even after recalling to your lifestone"
			end
			recalled = true
			say("the server says you're inside a dungeon; recalling to your lifestone and asking again.")
			C.recall(function() return C.type("/ls") end)
			task.sleep(2000)
		elseif ok ~= "busy" then
			return ok, why
		else
			say("the server says you're busy, moving or in combat mode; peace mode, a jump, and asking again (%d of 4).", try)
		end
	end
	return false, "the server kept saying you're busy, moving or in combat mode; go to peace mode, jump, then press Enlighten Now again"
end
EN.use_enl = use_enl

-- Uses the Font. Inside C.run. Answers true, or false and why.
local function use_font()
	local font = nil
	C.wait_for(function()
		font = nearest("Font of Enlightenment and Rebirth")
		return font ~= nil or C.cancelled
	end, 10)
	if font == nil then
		return false, "the Font isn't in sight"
	end
	require("restock").walk_to(function() return font.id end, function() return (font:distance() or 99) <= 2 end, false, "Enlightenment")
	local before, at = EN.count(), os.clock()
	EN.armed = true
	pawait(act.use(font.id))
	C.wait_for(function()
		return EN.count() > before or C.cancelled or heard_since(at, { "you must ", "already reached the highest level" }) ~= nil
	end, 25)
	EN.armed = false
	if EN.count() > before then
		return true
	end
	return false, heard_since(at, { "you must ", "already reached the highest level" }) or "the Font didn't enlighten you"
end

local function after(origin)
	local how = C.S.enl_after or EN.AFTER[1]
	if how == "go to your lifestone (/ls)" then
		C.recall(function() return C.type("/ls") end)
	elseif how == "go to the Marketplace" then
		C.recall(function() return C.type("/mp") end)
	elseif how == "go back where you were" and origin ~= nil then
		require("travel").to(origin)
	elseif how == "log out" then
		task.sleep(2000)
		pcall(function() require("death").logout("Enlightened, and logged out as you chose") end)
	end
	if C.S.so_after_enl then
		require("society").set(true)
	end
	local lvl = tonumber(C.S.enl_resume) or 0
	if lvl > 0 then
		C.S.enl_resume_due = true
		C.save()
	end
end

-- The aura list read, once (in a task of its own).
function EN.load()
	if EN.loading or require("augs").ready then
		return
	end
	EN.loading = true
	C.spawn("enlighten", function()
		pcall(require("augs").load)
		EN.loading = false
	end)
end

EN.running = false
-- The whole thing: make room, buy what is missing, the Font, then what you chose. In a task.
function EN.run(reason)
	if EN.running then
		return false
	end
	EN.running = true
	local done = false
	local p = game.player.position
	local origin = p and { cell = p.cell, x = p.x, y = p.y, z = p.z } or nil
	-- Room first (the mule run is a trip of its own).
	local free = EN.free()
	if free ~= nil and free < 25 then
		local MU = require("mule")
		if #MU.list() > 0 then
			say("making room: your pack has %d free slots and the Font asks 25.", free)
			MU.run("making room to enlighten", false)
		end
		free = EN.free()
		if free ~= nil and free < 25 then
			tell("the Font asks 25 free slots in your main pack; you have %d. Make room, then try again.", free)
			EN.running = false
			return false
		end
	end
	local ran, busy = C.run("enlightening", function()
		tell("starting (%s).", reason)
		-- The auras only from ENL 11 (Conquest): before that, none bought and no luminance spent on them.
		local bought, why = 0, nil
		if EN.needs_auras() then
			bought, why = EN.buy_all()
		end
		if C.cancelled then
			return "stay"
		end
		if why ~= nil then
			tell("%d aura ranks bought, then stopped: %s.", bought, why)
			return "stay"
		end
		if bought > 0 then
			say("all 65 aura ranks bought (%d now).", bought)
		end
		if EN.cost() ~= nil then
			say("reading the bank (/b b) for luminance and Conquest Coins.")
			if EN.read_bank() == nil then
				say("the bank didn't answer; /enl will say if anything is short.")
			end
		end
		local ok, err = EN.ready()
		if not ok then
			tell("not ready: %s.", err)
			return "stay"
		end
		-- What you wear and your skills, noted last thing (After enlightening puts them back).
		pcall(function() require("rebuild").note() end)
		say("asking /enl (Conquest's way, no trip to the Font).")
		ok, err = use_enl()
		if C.cancelled then
			return "stay"
		end
		if ok == false then
			tell("%s.", tostring(err))
			return "stay"
		elseif ok == nil then
			say("/enl asked nothing; going to the Font instead.")
			ok, err = to_temple()
			if not ok then
				tell("%s.", tostring(err))
				return "stay"
			end
			ok, err = use_font()
			if not ok then
				tell("%s.", tostring(err))
				return "stay"
			end
		end
		done = true
		EN.note()
		tell("you are now Enlightenment %d!", EN.count())
		pcall(function() ui.toast(EN.status, 8) end)
		-- What was held for this moment, handed in at level 1 (Hold turn-ins).
		if C.S.enl_hold == true then
			pcall(function() require("qscript").hand_in_held() end)
			say("held for level 1, to hand in by hand too: Falatacot Depot, Disturbance in the Ley Lines, Virindi Rescue, a Blank Augmentation Gem (Pippin), Rescuing Mouf P, Asheron's Raiment, Hive Olthoi Carapaces, the Ice Giants kill task.")
		end
		-- Hunting where you were at level 1 would only kill you.
		require("tank").act("stop")
		after(origin)
		return "stay"
	end)
	EN.running = false
	if not ran then
		tell("can't start: %s.", tostring(busy))
	end
	return done
end

-- Just the auras, then back where you were.
function EN.buy(reason)
	local p = game.player.position
	local origin = p and { cell = p.cell, x = p.x, y = p.y, z = p.z } or nil
	local ran, busy = C.run("buying auras", function()
		local bought, why = EN.buy_all()
		if why ~= nil then
			tell("%d aura ranks bought, then stopped: %s.", bought, why)
		else
			tell("%d aura ranks bought; every aura enlightenment needs is yours.", bought)
		end
		if C.cancelled then
			return "stay"
		end
		if bought > 0 and origin ~= nil then
			local back, err = require("restock").go_back(origin)
			if not back then
				C.info("Enlightenment: not back where you started (%s).", tostring(err))
				return "stay"
			end
		end
	end)
	if not ran then
		tell("can't start: %s.", tostring(busy))
	end
end

-- Each turn: the record; enlightening by itself when it's on and everything is in hand; and hunting again
-- once the level you chose comes.
local next_try = 0
function EN.tick()
	EN.note()
	if C.S.enl_resume_due then
		local want = tonumber(C.S.enl_resume) or 0
		if want <= 0 then
			C.S.enl_resume_due = nil
		elseif EN.level() >= want and C.job == nil then
			C.S.enl_resume_due = nil
			C.save()
			if C.S.rb_on ~= false then
				-- Gear, skills, /ls and hunting (rebuild.lua).
				C.say("Enlightenment: level %d reached; putting things back.", want)
				local RB = require("rebuild")
				C.spawn("after enlightening", function() RB.run("level " .. want .. " reached") end)
			else
				C.say("Enlightenment: level %d reached; hunting again.", want)
				require("tank").act("hunt")
			end
		end
	end
	if not C.S.enl_auto or EN.running or C.job ~= nil or os.time() < next_try then
		return
	end
	local t = C.tank or {}
	if EN.level() < EN.LEVEL or not (t.running and t.mode == "hunting") then
		return
	end
	if not require("augs").ready then
		EN.load()
		return
	end
	next_try = os.time() + 600
	local ok, why = EN.ready()
	if not ok then
		if EN.last_why ~= why then
			EN.last_why = why
			C.info("Enlightenment: level %d, not enlightening yet: %s.", EN.LEVEL, tostring(why))
		end
		return
	end
	C.toast("Level %d and everything in hand: Big Brother is going to enlighten you.", EN.LEVEL)
	C.spawn("enlighten", EN.run, "level " .. EN.LEVEL .. " while hunting")
end

return EN
