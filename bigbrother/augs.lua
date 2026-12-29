-- The Progression tab's augmentations: every XP augmentation and luminance aura (from the Asheron's Call
-- Community Wiki, CC BY-SA 3.0, in questdata/augs.txt), how many the character has (read from its own
-- properties where the game keeps a count; otherwise what the player told Big Brother), and whom to see.

local C = require("core")
local AU = { list = {}, ready = false, kind = "Everything", group = "Every group", hide_done = false, shown = {}, picked = nil }

AU.KINDS = { "Everything", "Conquest's own", "XP augmentations", "Luminance auras", "Luminance items" }

-- The character's property that counts each, by name (game property numbers); `seer`: a Seer's aura that
-- counts in the same property as Nalicana's, above her five.
AU.PROP = {
	["Might of the Seventh Mule"] = 230, ["Shadow of the Seventh Mule"] = 229,
	["Infused War Magic"] = 297, ["Infused Life Magic"] = 296, ["Infused Item Magic"] = 295,
	["Infused Creature Magic"] = 294, ["Infused Void Magic"] = 328,
	["Clutch of the Miser"] = 231, ["Enduring Enchantment"] = 232, ["Quick Learner"] = 234, ["Innate Renewal"] = 237,
	["Reinforcement of the Lugians"] = 218, ["Bleeargh's Fortitude"] = 219, ["Oswald's Enhancement"] = 220,
	["Siraluun's Blessing"] = 221, ["Enduring Calm"] = 222, ["Steadfast Will"] = 223,
	["Enhancement of the Mace Turner"] = 242, ["Enhancement of the Blade Turner"] = 240,
	["Enhancement of the Arrow Turner"] = 241, ["Storm's Enhancement"] = 246, ["Fiery Enhancement"] = 244,
	["Icy Enhancement"] = 245, ["Caustic Enhancement"] = 243,
	["Critical Protection"] = 233, ["Frenzy of the Slayer"] = 309, ["Iron Skin of the Invincible"] = 310,
	["Eye of the Remorseless"] = 298, ["Hand of the Remorseless"] = 299,
	["Ciandra's Fortune"] = 235, ["Charmed Smith"] = 236, ["Jibril's Essence"] = 226, ["Yoshi's Essence"] = 225,
	["Celdiseth's Essence"] = 227, ["Koga's Essence"] = 228, ["Ciandra's Essence"] = 224,
	["Master of the Steel Circle"] = 300, ["Master of the Five Fold Path"] = 302, ["Master of the Focused Eye"] = 301,
	["Jack of All Trades"] = 326, ["Archmage's Endurance"] = 238,
	-- Luminance auras.
	["Aetheric Vision"] = 338, ["Craftsman"] = 343, ["Glory"] = 335, ["Mana Flow"] = 339, ["Mana Infusion"] = 340,
	["Protection"] = 334, ["Purity"] = 342, ["Temperance"] = 336, ["Valor"] = 333, ["World"] = 365,
	["Specialization"] = 344, ["Invulnerability"] = 334, ["Destruction"] = 333, ["Retribution"] = 335, ["Hardening"] = 336,
}
local SEER = { Invulnerability = true, Destruction = true, Retribution = true, Hardening = true }

local function split(line)
	local out = {}
	for f in string.gmatch(line .. "\t", "([^\t]*)\t") do
		out[#out + 1] = f
	end
	return out
end

-- Reads the list; inside a task.
function AU.load()
	if AU.ready then
		return
	end
	local RQ = require("retail")
	local list = {}
	for line in string.gmatch((files.package("questdata/conquestaugs.txt") or "") .. "\n" .. (files.package("questdata/augs.txt") or ""), "[^\n]+") do
		if string.sub(line, 1, 1) ~= "#" then
			local f = split(line)
			if #f >= 9 then
				list[#list + 1] = { kind = f[1], group = f[2], name = f[3], effect = f[4], cost = f[5], most = tonumber(f[6]) or 1,
					shared = f[7] == "shared", npc = f[8], where = f[9], place = RQ.place(f[10] or ""), word = f[11] ~= "" and f[11] or nil, how = f[12] }
			end
		end
		C.breathe(2)
	end
	-- A group whose first row says "across all" (innate attributes, resistances): every row of it shares that most.
	local shared = {}
	for _, a in ipairs(list) do
		if a.shared then
			shared[a.group] = a.most
		elseif shared[a.group] ~= nil then
			a.shared, a.most = true, shared[a.group]
		end
	end
	AU.list, AU.ready, AU.changed = list, true, true
end

-- The groups for the chosen kind.
function AU.groups()
	local out, seen = { "Every group" }, {}
	for _, a in ipairs(AU.list) do
		if AU.of_kind(a) and not seen[a.group] then
			seen[a.group] = true
			out[#out + 1] = a.group
		end
	end
	return out
end
function AU.of_kind(a)
	local k = AU.kind
	return k == "Everything" or k == "Conquest's own" and a.kind == "cq" or k == "XP augmentations" and a.kind == "xp"
		or k == "Luminance auras" and a.kind == "lum" and a.group ~= "Luminance Items"
		or k == "Luminance items" and a.group == "Luminance Items"
end

-- What the player said they have (for those the game keeps no count of), by name.
local function told()
	C.S.aug_told = C.S.aug_told or {}
	return C.S.aug_told
end

-- How many the character has, and whether that was read from the character; nil for an item (not counted).
function AU.have(a)
	if a.group == "Luminance Items" or a.how == "item" then
		return nil, false
	end
	if a.kind == "cq" then
		if a.how == "enl" then
			return require("enlighten").count(), true
		end
		local k = (C.S.cq_augs or {})[a.name]
		return k and tonumber(k.n) or nil, k ~= nil and k.read == true
	end
	local p = AU.PROP[a.name]
	if p ~= nil then
		local ok, n = pcall(game.player_int, p)
		n = ok and tonumber(n) or nil
		if n ~= nil then
			if a.kind == "lum" then
				-- Nalicana's five come first; a Seer's count above them.
				if SEER[a.name] or a.name == "Specialization" and a.npc ~= "Nalicana" then
					n = a.name == "Specialization" and n or math.max(0, n - 5)
				else
					-- Nalicana's own (World counts to 10).
					n = math.min(n, a.most)
				end
			end
			return math.min(n, a.most), true
		end
	end
	return told()[a.name] or 0, false
end
function AU.tell(a, by)
	if a.kind == "cq" then
		if a.how ~= "item" and a.how ~= "enl" then
			AU.keep(a.name, math.max(0, (AU.have(a) or 0) + by), false)
		end
		return
	end
	local t = told()
	t[a.name] = math.max(0, math.min(a.most, (t[a.name] or 0) + by))
	C.save()
	AU.changed = true
end

-- Conquest's own -----------------------------------------------------------------------------------------
-- Each totem's luminance goes up with how many of that kind you have (patch notes, 9 March 2026): by tier, and 5% of the
-- tier's price more for each one inside it. Dearer still past 65 of a kind (26 May 2026; by how much, it doesn't say).
AU.TIERS = { { 0, 2500000 }, { 15, 6000000 }, { 30, 12000000 }, { 60, 30000000 } }
AU.DEARER = 65
function AU.price(n)
	local at, base = 0, 0
	for _, t in ipairs(AU.TIERS) do
		if n >= t[1] then
			at, base = t[1], t[2]
		end
	end
	return base * (1 + 0.05 * (n - at))
end
function AU.cost_to(from, to)
	local sum = 0
	for n = from, to - 1 do
		sum = sum + AU.price(n)
	end
	return sum
end
local function mil(v)
	return string.format(v < 10000000 and "%.1f million" or "%.0f million", v / 1000000)
end
-- The cost as the list shows it: the next one's.
function AU.cost_of(a)
	if a.how ~= "tier" then
		return a.cost
	end
	return string.format("%s coins, %sM lum", a.cost, (string.gsub(string.format("%.1f", AU.price(AU.have(a) or 0) / 1000000), "%.0$", "")))
end
-- What the next one costs, and the way to the next round numbers.
function AU.plan(a)
	local n = AU.have(a)
	local from, coins = n or 0, tonumber(a.cost) or 0
	local out = { string.format("%s: its totem (%d Conquest Coins), then about %s luminance to use it.", n == nil and "The first" or "Next", coins, mil(AU.price(from))) }
	if n == nil then
		table.insert(out, 1, "Yours aren't read yet: press Read My Augs. These are from none.")
	end
	local shown = 0
	for _, goal in ipairs({ 10, 20, 30, 65 }) do
		if goal > from and shown < 2 then
			shown = shown + 1
			out[#out + 1] = string.format("To %d: about %s luminance and %d coins.", goal, mil(AU.cost_to(from, goal)), coins * (goal - from))
		end
	end
	if from >= AU.DEARER then
		out[#out + 1] = "Past 65 of a kind it costs more than this."
	end
	return out
end

-- Read from what the server answers to /augs, /aug info and /enl augs, whoever typed them. (A word its line begins with, in
-- the order tried.)
AU.WORDS = { { "creature", "Creature Magic" }, { "item", "Item Magic" }, { "life", "Life Magic" }, { "void", "Void Magic" }, { "war", "War Magic" },
	{ "melee", "Melee Damage" }, { "missile", "Missile Damage" }, { "spell duration", "Spell Duration" }, { "duration", "Spell Duration" },
	{ "speciali", "Specialized Skill" }, { "max speciali", "Specialized Skill" }, { "maximum speciali", "Specialized Skill" } }
AU.PERKS = { { "critical damage red", "Gem of the Warding" }, { "crit damage red", "Gem of the Warding" }, { "warding", "Gem of the Warding" },
	{ "critical damage", "Gem of the Devastation" }, { "crit damage", "Gem of the Devastation" }, { "devastation", "Gem of the Devastation" },
	{ "damage red", "Gem of the Bulwark" }, { "bulwark", "Gem of the Bulwark" }, { "damage", "Gem of the Berserker" }, { "berserker", "Gem of the Berserker" },
	{ "skill credit", "Gem of Aptitude" }, { "aptitude", "Gem of Aptitude" }, { "imbue", "Gem of Artifice" }, { "artifice", "Gem of Artifice" },
	{ "salvage", "Gem of Refinement" }, { "refinement", "Gem of Refinement" }, { "stamina", "Gem of Thorsten's Benediction" }, { "thorsten", "Gem of Thorsten's Benediction" },
	{ "mana", "Gem of Nuhmudira's Benediction" }, { "nuhmudira", "Gem of Nuhmudira's Benediction" }, { "cleav", "Gem of Cleaving Strikes" },
	{ "missile split", "Gem of Splitting Arrows" }, { "arrow split", "Gem of Splitting Arrows" }, { "split", "Gem of Splitting Arrows" },
	{ "spell chain", "Gem of Spell Chaining" }, { "corruption", "Gem of Corruption" }, { "void", "Gem of Corruption" }, { "surg", "Gem of the Surging" }, { "aetheria", "Gem of the Surging" } }
function AU.keep(name, n, read)
	C.S.cq_augs = C.S.cq_augs or {}
	C.S.cq_augs[name] = { n = n, read = read, at = os.time() }
	C.save()
	AU.changed = true
end
-- One line of an answer: whose it is, and how many; or nil. `perks`: /enl augs' answer.
function AU.line(line, perks)
	local low = string.lower(line)
	low = string.gsub(string.gsub(low, "^%s*%b[]", ""), "^[%s%p]+", "")
	low = string.gsub(string.gsub(low, "^gem of the ", ""), "^gem of ", "")
	low = string.gsub(low, "^totem of ", "")
	if string.find(low, "defense", 1, true) then
		return nil
	end
	for _, w in ipairs(perks and AU.PERKS or AU.WORDS) do
		if string.sub(low, 1, #w[1]) == w[1] then
			local rest = string.sub(low, #w[1] + 1)
			local n = string.match(rest, "[:=]%s*%+?(%d[%d,]*)") or string.match(rest, "^[^%d]-(%d[%d,]*)")
			if n ~= nil then
				return w[2], tonumber((string.gsub(n, ",", "")))
			elseif perks then
				if string.find(rest, "not ", 1, true) or string.find(rest, "locked", 1, true) and not string.find(rest, "unlocked", 1, true)
					or string.find(rest, "%f[%a]no%f[%A]") or string.find(rest, "none", 1, true) or string.find(rest, "inactive", 1, true) then
					return w[2], 0
				elseif string.find(rest, "%f[%a]yes%f[%A]") or string.find(rest, "unlocked", 1, true) or string.find(rest, "owned", 1, true) or string.find(rest, "active", 1, true) then
					return w[2], 1
				end
			end
			return nil
		end
	end
	return nil
end
-- Listening for an answer: until, whether it's the perks', whether in a part of it that isn't Conquest's, and how many were read.
local hear = { till = -1, perks = false, off = false, n = 0 }
AU.raw = {}
function AU.expect(command)
	command = string.lower(tostring(command or ""))
	if command == "/augs" or command == "/aug info" or command == "/enl augs" then
		hear = { till = os.clock() + 6, perks = command == "/enl augs", off = false, n = 0 }
		AU.raw = { command }
	end
end
C.on("chat.line", function(e)
	local text = tostring(e.text or "")
	if e.kind == "tell" or string.find(text, "says, \"", 1, true) or string.find(text, "tells you, \"", 1, true) or string.find(text, "[Big Brother]", 1, true) then
		return
	end
	-- (A totem used: "You have successfully increased your Creature casting abilities by 1.")
	local what, by = string.match(string.lower(text), "successfully increased your (.-) by (%d+)")
	if what ~= nil then
		for _, w in ipairs(AU.WORDS) do
			local k = string.find(what, w[1], 1, true) and (C.S.cq_augs or {})[w[2]] or nil
			if k ~= nil then
				AU.keep(w[2], (tonumber(k.n) or 0) + tonumber(by), k.read)
				break
			end
		end
		return
	end
	if os.clock() > hear.till then
		-- (Typed by you: known by the answer's own first line.)
		local low = string.lower(text)
		-- ("Your augmentation prevents the tides of death...": a death's own words.)
		if string.find(low, "^%s*your augmentation ") then
			return
		elseif string.find(low, "augmentation", 1, true) and string.find(low, ":%s*[\r\n]") or string.find(low, "^[%s%p]*%a*%s?%a*%s?augmentations?[%a ]*:?[%s%p]*$") then
			hear = { till = os.clock() + 3, perks = string.find(low, "enl", 1, true) ~= nil, off = false, n = 0 }
			AU.raw = { "(typed)" }
		else
			return
		end
	end
	for line in string.gmatch(text, "[^\r\n]+") do
		if #AU.raw < 60 then
			AU.raw[#AU.raw + 1] = string.sub(line, 1, 160)
		end
		local low = string.lower(line)
		if not string.find(low, "%d") then
			-- (A heading: retail's own part of the answer isn't read for Conquest's.)
			if string.find(low, "aura", 1, true) or string.find(low, "experience aug", 1, true) or string.find(low, "xp aug", 1, true) or string.find(low, "innate", 1, true) then
				hear.off = true
			elseif string.find(low, "augment", 1, true) then
				hear.off = false
			end
		end
		if not hear.off then
			local name, n = AU.line(line, hear.perks)
			if name ~= nil and n < 100000 then
				hear.n = hear.n + 1
				AU.keep(name, n, true)
			end
		end
	end
end)
-- Asks the server for yours; in a task. Answers how many augmentations and perks were read.
function AU.read()
	if AU.reading then
		return
	end
	AU.reading = true
	local got, raw = {}, {}
	for _, cmd in ipairs({ "/augs", "/enl augs" }) do
		AU.expect(cmd)
		local mine = hear
		local ok = C.type(cmd)
		if ok then
			C.wait_for(function() return mine.n > 0 or C.cancelled end, 5)
			task.sleep(1500)
		end
		got[#got + 1] = mine.n
		for _, l in ipairs(AU.raw) do
			raw[#raw + 1] = l
		end
		mine.till = -1
	end
	AU.raw, AU.reading, AU.changed = raw, false, true
	return got[1], got[2]
end

-- The rows shown: { a, have, read } each.
function AU.rows()
	local out = {}
	for _, a in ipairs(AU.list) do
		if AU.of_kind(a) and (AU.group == "Every group" or a.group == AU.group) then
			local n, read = AU.have(a)
			if not (AU.hide_done and n ~= nil and a.most > 0 and n >= a.most) then
				out[#out + 1] = { a = a, have = n, read = read }
			end
		end
	end
	return out
end

-- How many augmentations (XP) are done out of all.
-- The luminance each rank of an aura costs, in order ("100,000 / 150,000 / ... luminance").
local function rank_costs(a)
	local out = {}
	for n in string.gmatch(tostring(a.cost or ""), "[%d,]+") do
		local v = tonumber((string.gsub(n, ",", "")))
		if v ~= nil and v > 0 then
			out[#out + 1] = v
		end
	end
	return out
end

-- The luminance still to spend on the auras enlightenment needs (every aura but the two skill-credit ranks):
-- Nalicana's, and your Seer's two (the Seer you've bought from, else one Seer's price). Answers what you hold
-- (nil where Pyreal can't tell), what the rest costs, and how many ranks are left.
function AU.luminance()
	local held = nil
	pcall(function()
		local l = game.player.luminance
		held = l and tonumber(l.earned) or nil
	end)
	local need, ranks = 0, 0
	local seers = {}
	for _, a in ipairs(AU.list or {}) do
		if a.kind == "lum" and a.group ~= "Luminance Items" and a.name ~= "Skill" then
			local have = AU.have(a) or 0
			local costs = rank_costs(a)
			local left, cost = 0, 0
			for r = have + 1, a.most do
				left, cost = left + 1, cost + (costs[r] or costs[#costs] or 0)
			end
			if a.group == "Nalicana's Auras" then
				need, ranks = need + cost, ranks + left
			else
				-- A Seer's auras: counted for the Seer you've bought from (or the first, priced alike).
				local s = seers[a.npc] or { have = 0, cost = 0, left = 0, n = 0 }
				s.have, s.cost, s.left, s.n = s.have + have, s.cost + cost, s.left + left, s.n + 1
				seers[a.npc] = s
			end
		end
	end
	local pick = nil
	for _, s in pairs(seers) do
		if pick == nil or s.have > pick.have then
			pick = s
		end
	end
	if pick ~= nil then
		need, ranks = need + pick.cost, ranks + pick.left
	end
	return held, need, ranks
end

function AU.totals()
	local done, all = 0, 0
	for _, a in ipairs(AU.list) do
		local n = a.kind ~= "cq" and AU.have(a) or nil
		if n ~= nil then
			all = all + a.most
			done = done + n
		end
	end
	return done, all
end

return AU
