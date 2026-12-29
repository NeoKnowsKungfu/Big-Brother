-- Edric Thane's dragon eggs (27 Dec): told "Dragon Eggs", the monster is a Dragon's Egg; eggs before dragons, and
-- dragons further off left alone while an egg is about. Runs tank's own monsters.lua, choose_target and DO.target.
local dir = arg[1] or "tank"
local src = io.open(dir .. "/engine.lua"):read("a"); local msrc = io.open(dir .. "/main.lua"):read("a")
local function cut(s, a, b) local i = assert(s:find(a, 1, true), a); return s:sub(i, assert(s:find(b, i + 1, true), b) - 1) end
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
local T, W, HP = 100, {}, 100
local function mon(id, name, d) return { id = id, name = name, distance = function() return d end, position = { cell = 0x1, x = d, y = 0, z = 0 } } end
local CFG = { AttackDistance = 45, AttackMinimumDistance = 0, EnableNav = false }
local kept = nil
local acx = { ipairs = ipairs, find = function(f) local o = {} for _, m in ipairs(W) do if m:distance() <= f.within then o[#o + 1] = m end end return o end, cost = function() end }
local base = setmetatable({ __acx = acx, os = setmetatable({ clock = function() return T end }, { __index = os }), act = { appraise = function() end },
	store = { character = {}, global = {} }, require = function() return setmetatable({}, { __index = function() return function() end end }) end }, { __index = _G })
base.game = { player = { position = { cell = 1, x = 0, y = 0, z = 0 }, health = { current = 100, max = 100 } }, world = { get = function(_, id) for _, m in ipairs(W) do if m.id == id then return m end end end }, selection = function() end }
local rows
local M = assert(load(io.open(dir .. "/monsters.lua"):read("a"), "monsters", "t", base))()
rows = { { name = M.DEFAULT, priority = 1, attack = true, damage = "auto", weapon = "", debuffs = { corrosion = true, destructive = true }, exvuln = "none" } }
M.rows = function() return rows end; M.save = function(r) rows = r end
local E = { SWITCH = 3, ON_YOU = 5, route = nil, target = nil, attack_reach = function() return 45 end }
local IGN = {}
local env = setmetatable({ E = E, S = { get = function(k) return CFG[k] end, metres = function(k) return CFG[k] or 0 end }, monsters = M, MELEE = 3, FLOOR = 5, ghosts = {}, dead_ids = {}, strikes = {},
	is_ignored = function(id) return IGN[id] == true end, engage_distance = function() return 45 end, in_sight = function() return true end, before = function(_, a, _, b) return a < b end,
	fellows = { in_peer_fellow = function() return false end }, DO = {}, ipairs = ipairs }, { __index = base })
local a = src:find("E.AFTER_DEATH_NEAR = 12", 1, true)
assert(load(cut(src, "E.AFTER_DEATH_NEAR = 12", "local function monster_near"), "choose", "t", env))()
assert(load(cut(msrc, "function DO.target(", "-- `at`: the spot to hunt at"), "target", "t", env))()
-- As in the field: dragons nearer than the egg.
W = { mon(1, "Bronze Dragon", 20), mon(2, "Black Dragon", 25), mon(3, "Dragon's Egg", 40) }
env.DO.target({ monster = "Dragon Egg", on = true }); ok(E.choose_target().id == 3, "told \"Dragon Egg\": the Dragon's Egg first, past two nearer dragons (chose " .. tostring(E.choose_target().name) .. ")")
env.DO.target({ monster = "Dragon Egg", on = false }); ok(E.choose_target().id == 1, "task over: the nearest again")
env.DO.target({ monster = "Dragon's Egg", on = true, focus = true })
local r = M.match(W[3]); ok(r.priority == 5 and next(r.debuffs) == nil, "no debuffs wasted on an egg"); ok(M.match(W[1]).debuffs.corrosion == true, "dragons still debuffed")
-- The egg out of reach: the far dragons are left, one that comes at you is fought.
W = { mon(1, "Bronze Dragon", 20), mon(3, "Dragon's Egg", 55) }; T = T + 5
ok(E.choose_target() == nil, "an egg 55 m off: the dragon at 20 m is left, so you're walked to the egg")
W[1] = mon(1, "Bronze Dragon", 6); ok(E.choose_target().id == 1, "a dragon at you is fought")
W[1] = mon(1, "Bronze Dragon", 20); base.game.player.health.current = 60; ok(E.choose_target().id == 1, "hurt: whatever is near is fought"); base.game.player.health.current = 100
T = T + 70; ok(E.choose_target().id == 1, "no egg got to for a minute: dragons fought again")
T = T + 65; E.choose_target(); T = T + 2; ok(E.choose_target() == nil, "a minute on: the eggs tried again")
W = { mon(1, "Bronze Dragon", 20) }; T = T + 5; ok(E.choose_target().id == 1, "no egg about: hunts as ever")
W = { mon(1, "Bronze Dragon", 20), mon(3, "Dragon's Egg", 55) }; T = T + 5; IGN[3] = true; ok(E.choose_target().id == 1, "an egg given up on doesn't hold it"); IGN = {}
-- Bronze Dragons as the task: plain names as before.
env.DO.target({ monster = "Dragon's Egg", on = false }); env.DO.target({ monster = "Bronze Dragon", on = true, focus = true })
W = { mon(2, "Black Dragon", 14), mon(1, "Bronze Dragon", 40), mon(3, "Dragon's Egg", 10) }; T = T + 5; ok(E.choose_target().id == 1, "Bronze Dragons as the task: them first"); ok(M.match(W[2]).debuffs.corrosion and M.match(W[2+0]).priority == 5 and next(M.match(W[2]).debuffs) ~= nil, "and debuffed as set")
print("task_first", "pass", pass, "fail", fail)
