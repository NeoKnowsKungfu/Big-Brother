ROOT=ROOT or (arg and arg[0] and arg[0]:match("^(.*)/tests/[^/]*$")) or (arg and arg[0] and arg[0]:match("^tests/") and ".") or ".."
-- A stamina or mana spell that keeps failing (a fizzle after a death's vitae): after three in a row the recharge
-- spells wait 30 s instead of being cast every 3 s for minutes; health is never held back.
package.path = ROOT .. "/tank/?.lua;" .. package.path
local clk = 100
os.clock = function() return clk end
task = { sleep = function(ms) clk = clk + (ms or 0) / 1000 end }
function pawait(p) return p[1], p[2] end
store = { character = {}, global = {} }
files = { data = function() end, package = function() end, data_list = function() return {} end, package_list = function() return {} end }
game = { player = { id = 1, combat_mode = 8, stamina = { current = 200, max = 600 }, mana = { current = 50, max = 600 }, health = { current = 100, max = 600 } },
	inventory = { items = function() return {} end }, world = { find = function() return {} end } }
local CAST_OK = false
magic = { cast = function() return { CAST_OK, CAST_OK and nil or "failed (0x0402)" } end, spell = function(id) return { id = id, name = "Meditative Trance" } end, known = function() return {} end }
act = setmetatable({}, { __index = function() return function() return { true } end end })
combat = { stop = function() end, set_mode = function() return { true } end }
local S = require("settings"); S.load()
local R = require("recharge")
R.ready = function() return true end
local way = { kind = "spell", spell = { id = 77, name = "Meditative Trance" } }
R.choose = function() return way end
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL", m) end end
local lines = {}
for i = 1, 3 do local good, line = R.step("mana", "magic", false); lines[i] = line; ok(not good, "fails " .. i) end
ok(lines[3]:find("failed 3 times in a row", 1, true) and lines[3]:find("resting 30 s", 1, true), "third failure rests: " .. tostring(lines[3]))
ok(not lines[2]:find("resting", 1, true), "two failures don't rest yet")
-- A success clears the count.
CAST_OK = true; R.step("mana", "magic", false); CAST_OK = false
local _, l1 = R.step("mana", "magic", false); local _, l2 = R.step("mana", "magic", false)
ok(not l2:find("resting", 1, true), "a success starts the count again")
-- Health is never held back.
way = { kind = "spell", spell = { id = 78, name = "Heal Self" } }
local hl
for _ = 1, 5 do _, hl = R.step("health", "magic", false) end
ok(not hl:find("resting", 1, true), "health spells never rest: " .. tostring(hl))
print(fails == 0 and "recharge fails ok" or ("recharge fails: " .. fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
