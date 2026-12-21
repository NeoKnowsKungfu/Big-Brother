ROOT=ROOT or (arg and arg[0] and arg[0]:match("^(.*)/tests/[^/]*$")) or (arg and arg[0] and arg[0]:match("^tests/") and ".") or ".."
-- Stamina to Mana with almost no stamina left gives a few points, less than it costs: Tank cast Meditative Trance
-- over and over (21, 10, 9 ... 4 mana) and never rested. It is cast only when it gives more than it costs and at
-- least 5% of the character's mana.
package.path = ROOT .. "/tank/?.lua;" .. package.path
local clk = 100
os.clock = function() return clk end
task = { sleep = function(ms) clk = clk + (ms or 0) / 1000 end }
function pawait(p) return p[1], p[2] end
store = { character = {}, global = {} }
files = { data = function() end, package = function() end, data_list = function() return {} end, package_list = function() return {} end }
game = { player = { id = 1, combat_mode = 8, stamina = { current = 24, max = 500 }, mana = { current = 30, max = 500 }, health = { current = 400, max = 500 } },
	inventory = { items = function() return {} end }, world = { find = function() return {} end } }
local TRANCE = { id = 2345, name = "Meditative Trance", mana = 50,
	description = "Drains one-half of the caster's Stamina and gives 175% of that to his/her Mana." }
magic = { cast = function() return { true } end, spell = function(id) return id == 2345 and TRANCE or { id = id, name = "x" } end, known = function() return {} end }
act = setmetatable({}, { __index = function() return function() return { true } end end })
combat = { stop = function() end, set_mode = function() return { true } end }
local S = require("settings"); S.load()
local spells = require("spells")
spells.best = function(family) return family == "Stamina to Mana Self" and { id = 2345, name = "Meditative Trance" } or nil end
local R = require("recharge")
R.ready = function() return true end
local fails = 0
local function ok(c, m) if not c then fails = fails + 1; print("FAIL", m) end end
-- 24 stamina: 12 drained gives 21 mana, under the 50 it costs.
ok(R.choose("mana", "magic", false) == nil, "nearly no stamina: no Meditative Trance")
-- 400 stamina: 200 drained gives 350 mana.
game.player.stamina.current = 400
local w = R.choose("mana", "magic", false)
ok(w ~= nil and w.spell and w.spell.id == 2345, "plenty of stamina: Meditative Trance")
print(fails == 0 and "trance loop ok" or ("trance loop: " .. fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
