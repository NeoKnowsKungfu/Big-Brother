-- The Progression tab's augmentations: every XP augmentation and luminance aura (from the Asheron's Call
-- Community Wiki, CC BY-SA 3.0, in questdata/augs.txt), how many the character has (read from its own
-- properties where the game keeps a count; otherwise what the player told Big Brother), and whom to see.

local C = require("core")
local AU = { list = {}, ready = false, kind = "Everything", group = "Every group", hide_done = false, shown = {}, picked = nil }

AU.KINDS = { "Everything", "XP augmentations", "Luminance auras", "Luminance items" }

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
	for line in string.gmatch(files.package("questdata/augs.txt") or "", "[^\n]+") do
		if string.sub(line, 1, 1) ~= "#" then
			local f = split(line)
			if #f >= 9 then
				list[#list + 1] = { kind = f[1], group = f[2], name = f[3], effect = f[4], cost = f[5], most = tonumber(f[6]) or 1,
					shared = f[7] == "shared", npc = f[8], where = f[9], place = RQ.place(f[10] or "") }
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
	return k == "Everything" or k == "XP augmentations" and a.kind == "xp"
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
	if a.group == "Luminance Items" then
		return nil, false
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
	local t = told()
	t[a.name] = math.max(0, math.min(a.most, (t[a.name] or 0) + by))
	C.save()
	AU.changed = true
end

-- The rows shown: { a, have, read } each.
function AU.rows()
	local out = {}
	for _, a in ipairs(AU.list) do
		if AU.of_kind(a) and (AU.group == "Every group" or a.group == AU.group) then
			local n, read = AU.have(a)
			if not (AU.hide_done and n ~= nil and n >= a.most) then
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
		local n = AU.have(a)
		if n ~= nil then
			all = all + a.most
			done = done + n
		end
	end
	return done, all
end

return AU
