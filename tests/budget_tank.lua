ROOT=ROOT or (arg and arg[0] and arg[0]:match("^(.*)/tests/[^/]*$")) or (arg and arg[0] and arg[0]:match("^tests/") and ".") or ".."
-- Slow-PC test mode for Tank: its real acx.lua, settings.lua, spells.lua and buffs.lua (and acx's world search) over
-- a full-size level 300 character (1,122 spells, 150 enchantments, 100 monsters about), each step metered as
-- Pyreal's 4 ms budget on a slower PC (budget.lua). A step past the budget fails here, as it would for a player.
local BUD = dofile(ROOT .. "/tests/budget.lua")
package.path = ROOT .. "/tank/?.lua;" .. package.path

-- A clock and tasks, each resume one entry.
local now, q, errs = 1000, {}, {}
os.clock = function() return now end
local rtime = os.time
os.time = function() return math.floor(1796760000 + now) end
local function res(co, ...)
	local ok, e = BUD.resume(co, ...)
	if not ok then errs[#errs + 1] = debug.traceback(co, tostring(e)) end
end
local function sched(co, at) q[#q + 1] = { co = co, at = at } end
task = {
	sleep = function(ms) assert(coroutine.isyieldable(), "sleep outside a task"); sched(coroutine.running(), now + math.max(16, ms or 0) / 1000); coroutine.yield() end,
	spawn = function(f, ...) local co = coroutine.create(f); BUD.label[co] = "spawn"; res(co, ...); return co end,
	after = function(ms, f) local co = coroutine.create(f); BUD.label[co] = "after"; sched(co, now + ms / 1000) end,
	budget_left = function() return BUD.left() end,
}
local function pump(s)
	local stop = now + s
	while true do
		local b
		for i, e in ipairs(q) do if not b or e.at < q[b].at then b = i end end
		if not b or q[b].at > stop then now = stop; return end
		local e = table.remove(q, b); now = math.max(now, e.at); res(e.co)
	end
end
function pawait(p) return true, p end
function await(p) return p end
store = { character = {}, global = {} }
files = { data = function() return nil end, package = function() return nil end, data_list = function() return {} end, package_list = function() return {} end, save_data = function() return true end }
act = setmetatable({}, { __index = function() return function() return true end end })

-- The character: a level 300 mage. 150 buff families, each I to VI and its Incantation (1,050 spells), and 72 more.
local FAM = {}
for _, f in ipairs({ "Strength", "Endurance", "Coordination", "Quickness", "Focus", "Willpower" }) do FAM[#FAM + 1] = f .. " Self" end
for _, f in ipairs({ "Creature Enchantment Mastery", "Life Magic Mastery", "Item Enchantment Mastery", "War Magic Mastery", "Void Magic Mastery",
	"Mana Conversion Mastery", "Arcane Enlightenment", "Magic Resistance", "Invulnerability", "Impregnability", "Sprint", "Jumping Mastery",
	"Healing Mastery", "Fealty", "Leadership Mastery", "Deception Mastery", "Monster Attunement", "Person Attunement", "Cooking Mastery",
	"Fletching Mastery", "Alchemy Mastery", "Armor Tinkering Expertise", "Weapon Tinkering Expertise", "Item Tinkering Expertise", "Magic Item Tinkering Expertise",
	"Lockpick Mastery", "Light Weapon Mastery", "Heavy Weapon Mastery", "Finesse Weapon Mastery", "Missile Weapon Mastery", "Two Handed Combat Mastery",
	"Shield Mastery", "Dual Wield Mastery", "Recklessness Mastery", "Sneak Attack Mastery", "Dirty Fighting Mastery", "Summoning Mastery", "Salvaging Mastery" }) do
	FAM[#FAM + 1] = f .. " Self"
end
for _, f in ipairs({ "Acid Protection", "Blade Protection", "Bludgeoning Protection", "Cold Protection", "Fire Protection", "Lightning Protection", "Piercing Protection",
	"Regeneration", "Rejuvenation", "Mana Renewal", "Armor" }) do FAM[#FAM + 1] = f .. " Self" end
local n = #FAM
while #FAM < 150 do FAM[#FAM + 1] = "Filler Family " .. (#FAM - n + 1) .. " Self" end
local ROMAN = { "I", "II", "III", "IV", "V", "VI" }
local SPELLS, BYID = {}, {}
for fi, f in ipairs(FAM) do
	for l = 1, 7 do
		local id = fi * 10 + l
		local name = l <= 6 and (f .. " " .. ROMAN[l]) or ("Incantation of " .. f)
		local sp = { id = id, name = name, level = l <= 6 and l or 8, category = fi, school = 4, difficulty = 50 * l, mana = 10 * l,
			description = "Increases the caster's " .. f .. " by " .. (10 * l) .. " points." }
		SPELLS[#SPELLS + 1] = sp; BYID[id] = sp
	end
end
for i = 1, 72 do
	local sp = { id = 5000 + i, name = "Odd Spell " .. i, level = 3, category = 900 + i, school = 2, difficulty = 100, mana = 20, description = "Does odd thing " .. i .. "." }
	SPELLS[#SPELLS + 1] = sp; BYID[sp.id] = sp
end
assert(#SPELLS == 1122, #SPELLS)
BYNAME = {}
for _, sp in ipairs(SPELLS) do local k = string.lower(sp.name); BYNAME[k] = BYNAME[k] or {}; table.insert(BYNAME[k], sp) end
-- Big reads are charged as the player's PC would take them (per spell, enchantment or object brought over).
magic = {
	known = function(from, count)
		local out = {}
		from = from or 1
		local last = count and math.min(#SPELLS, from + count - 1) or #SPELLS
		for i = from, last do out[#out + 1] = SPELLS[i] end
		BUD.host(0.02 + 0.012 * #out)
		return out
	end,
	spell = function(id) BUD.host(0.015); return BYID[id] end,
	find = function(name) BUD.host(0.05); return BYNAME[name] or {} end,
}
local ENCH = {}
for i = 1, 150 do
	local f = FAM[((i - 1) % #FAM) + 1]
	local sp = BYID[((i - 1) % #FAM + 1) * 10 + 7]
	ENCH[i] = { name = sp.name, spell = sp.id, category = sp.category, remaining = 600 + i * 10, caster = 1 }
end
local SKILLS = {}
for i = 1, 55 do SKILLS[i] = { name = "Skill " .. i, training = i % 3 == 0 and "untrained" or "specialized", current = 400, base = 300 } end
local MONSTERS = {}
for i = 1, 100 do MONSTERS[i] = { id = 70000 + i, name = (i % 7 == 0) and ("Bob's Golem " .. i) or ("Infected Rat " .. i), class = "Monster", monster = true, distance = function() return 1 + i * 0.4 end } end
READ = {}
game = {
	player = setmetatable({ id = 1, name = "Maya", level = 300 }, { __index = function(_, k)
		-- (Pyreal reads each of these once an entry and keeps it: charged once an entry.)
		if k == "enchantments" then if READ.ench ~= BUD.entries then READ.ench = BUD.entries; BUD.host(0.02 + 0.02 * #ENCH) end; return ENCH
		elseif k == "skills" then if READ.skills ~= BUD.entries then READ.skills = BUD.entries; BUD.host(0.02 + 0.01 * #SKILLS) end; return SKILLS
		elseif k == "health" or k == "mana" or k == "stamina" then return { current = 600, max = 700 } end
	end }),
	world = { find = function(_, f) BUD.host(0.05 + 0.012 * #MONSTERS); return MONSTERS end,
		first = function(_, f) BUD.host(0.05); return nil end, get = function(_, id) BUD.host(0.01); return nil end },
	inventory = { items = function() return {} end, free_slots = 50 },
}

local S = require("settings")
S.load()
local spells = require("spells")
local buffs = require("buffs")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL", m) end end

-- 1. A force buff's start, as engine.lua runs it in one task: the spell book read, then the loop's first looks
-- (every buff wanted, against 150 enchantments), with no wait of its own between them.
task.spawn(function()
	buffs.want_settings()
	local known = spells.refresh(true)
	ok(known == 1122, "spell book: " .. tostring(known))
	buffs.forget_levels(); buffs.start_force()
	for _ = 1, 3 do buffs.needed(false) end
end)
pump(30)
-- 2. The same again a minute later (the book read already, the enchantments changed).
for i = 1, 150 do ENCH[i].remaining = ENCH[i].remaining - 60 end
task.spawn(function() for _ = 1, 3 do buffs.needed(false); task.sleep(0) end end)
pump(30)
-- 3. Picking a target among 100 monsters (acx's world search and its pet filter).
task.spawn(function() for _ = 1, 5 do local l = __acx.find({ monster = true, sort = "distance" }); ok(type(l) == "table", "find"); task.sleep(100) end end)
pump(30)
-- 4. BigBrother's buff page report.
task.spawn(function() buffs.make_report() end)
pump(30)

for _, e in ipairs(errs) do if not e:find("ran past", 1, true) then fails = fails + 1; print("ERROR", e) end end
local over = BUD.report("tank")
print(string.format("budget_tank: %d over, %d fails", over, fails))
os.exit((over == 0 and fails == 0) and 0 or 1)
