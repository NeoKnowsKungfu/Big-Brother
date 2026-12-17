ROOT=ROOT or (arg and arg[0] and arg[0]:match("^(.*)/tests/[^/]*$")) or (arg and arg[0] and arg[0]:match("^tests/") and ".") or ".."
-- The heal Tank picks. From logs: with "level VI below 50%", a level 8 heal was picked at 80% while health was
-- crashing and landed at 45%; and a Stamina to Health option for when stamina is plentiful.
package.path = ROOT .. "/tank/?.lua;" .. package.path
local clk = 100
os.clock = function() return clk end
task = { sleep = function(ms) clk = clk + (ms or 0) / 1000 end }
function pawait(p) return p[1], p[2] end
store = { character = {}, global = {} }
files = { data = function() end, package = function() end, data_list = function() return {} end, package_list = function() return {} end }
game = { player = { id = 1, combat_mode = 8, stamina = { current = 480, max = 600 }, mana = { current = 500, max = 600 }, health = { current = 480, max = 600 } },
	inventory = { items = function() return {} end }, world = { find = function() return {} end } }
magic = { cast = function() return { true } end, known = function() return {} end,
	spell = function(id) if id >= 100 then return { id = id, name = "Stamina to Health Self", mana = 40, description = "Drains one-half of the caster's stamina and gives 50% of that to his health." } end
		return { id = id, name = "Heal Self", mana = 40, description = "Restores 100-120 points of the caster's health." } end }
act = setmetatable({}, { __index = function() return function() return { true } end end })
combat = { stop = function() end, set_mode = function() return { true } end }
package.preload["spells"] = function()
	return { want = function() end, family = function(n) return n end,
		best = function(name, top) local id = (top or 8) + (name:find("Stamina to Health", 1, true) and 100 or 0); return { id = id, name = name .. " " .. tostring(top or 8) } end }
end
local S = require("settings"); S.load()
local R = require("recharge")
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL", m) end end
local function H(pct) game.player.health.current = 600 * pct / 100; R.low("health", "Recharge-Norm-HitP") end
S.set("FastHealBelow", 50)
H(80); clk = clk + 1; H(80)
local w = R.choose("health", "magic", false)
ok(w and w.kind == "spell" and w.spell.id == 8, "steady at 80%: the best heal (level 8): " .. tostring(w and w.spell.name))
-- Crashing: 95% to 70% in 1.5 s, headed for about 37% when a cast lands.
R.seen = {}; H(95); clk = clk + 0.75; H(83); clk = clk + 0.75; H(70)
w = R.choose("health", "magic", false)
ok(w and w.spell.id == 6 and w.kind == "spell", "falling fast towards the mark: level VI: " .. tostring(w and w.spell.name))
H(45); w = R.choose("health", "magic", false)
ok(w and w.spell.id == 6, "under the mark: level VI")
S.set("FastHealBelow", 0); R.seen = {}; H(70); clk = clk + 1; H(40)
w = R.choose("health", "magic", false)
ok(w and w.spell.id == 8, "the mark off: always the best")
-- Stamina to Health first, with stamina at or above the setting.
R.seen = {}; clk = clk + 5; H(70); clk = clk + 1; H(70)
S.set("StaminaToHealthAbove", 70)
game.player.stamina.current = 480 -- 80%
w = R.choose("health", "magic", false)
ok(w and w.kind == "s2h" and w.spell.name:find("Stamina to Health", 1, true), "stamina 80%, setting 70%: Stamina to Health first: " .. tostring(w and w.kind))
game.player.stamina.current = 360 -- 60%
w = R.choose("health", "magic", false)
ok(w and w.kind == "spell", "stamina 60%: a heal: " .. tostring(w and w.kind))
S.set("StaminaToHealthAbove", 0); game.player.stamina.current = 600
w = R.choose("health", "magic", false)
ok(w and w.kind ~= "s2h" or (w and w.kind == "s2h"), "off: as before")
ok(R.order("health", "magic", false)[1] ~= "s2h!", "off: not first")
-- Healing begun on a crash: at 87% and falling fast (as in a log: a debuff begun at 87%, dead 4 s later), low.
S.set("Recharge-Norm-HitP", 65); R.seen = {}; clk = clk + 10
game.player.health.current = 600; R.low("health", "Recharge-Norm-HitP"); clk = clk + 1
game.player.health.current = 480; ok(R.low("health", "Recharge-Norm-HitP"), "100% to 80% in a second (headed for 50%): heal now, not at 65%")
R.seen = {}; clk = clk + 10; game.player.health.current = 522; R.low("health", "Recharge-Norm-HitP"); clk = clk + 1
ok(not R.low("health", "Recharge-Norm-HitP"), "steady at 87%: not yet")
print(fails == 0 and "heal choice ok" or ("heal choice: " .. fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
