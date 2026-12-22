-- Tank's weakness catalog counts the armor a creature always wears, as Pyreal's weakness table does (Pyreal 0.5.5):
-- a Master of Breath's slashing share is Pyreal's 0.082, not 0.134 as before, and an Undead's is unchanged.
package.path = "tank/?.lua;" .. package.path
task = { sleep = function() end }
pawait = function() return true end; await = function() return true end
session = { info = function() return { world = "Conquest" } end }
game = { player = {}, world = { find = function() return {} end }, inventory = { items = function() return {} end } }
files = { save_data = function() end }
local M = require("acx")
local fails = 0
local function near(a, b) return a ~= nil and math.abs(a - b) <= 0.003 end
local m = M.weakness({ wcid = 34562 })
if not (m and near(m[1], 0.082) and near(m[5], 0.155)) then fails = fails + 1; print("FAIL Master of Breath", m and m[1], m and m[5]) end
local u = M.weakness({ wcid = 16 })
if not (u and near(u[1], 0.761) and near(u[4], 0.385)) then fails = fails + 1; print("FAIL Undead", u and u[1], u and u[4]) end
print(fails == 0 and "worn armor ok" or "worn armor: " .. fails .. " failed")
os.exit(fails == 0 and 0 or 1)
