-- With navigation off, Tank chooses only a monster it can fight from where it stands.
local src = io.open(arg[1] or "tank/engine.lua"):read("a")
local a = src:find("function E.attack_reach%(%)")
local b = src:find("local function monster_near")
local chunk = src:sub(a, b - 1)
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
local V = { EnableNav = false, AttackDistance = 25 / 240, AttackMinimumDistance = 0, TargetLock = false }
local env = setmetatable({}, { __index = _G })
env.S = { get = function(k) return V[k] end, metres = function(k) return (V[k] or 0) * 240 end }
env.E = { route = nil }
env.MELEE, env.FLOOR = 2.0, 3
local mons = {}
local function M(id, d, seen) return { id = id, name = "Dragon", position = { cell = 0x11110000, z = 0 }, distance = function() return d end, _seen = seen } end
env.__acx = { ipairs = ipairs, find = function(q) local o = {}; for _, m in ipairs(mons) do if m.distance() <= q.within then o[#o + 1] = m end end; return o end }
env.is_ignored = function() return false end
env.game = { player = { position = { cell = 0x11110000, z = 0 } }, selection = function() return nil end, world = { get = function() return nil end } }
env.fellows = { in_peer_fellow = function() return false end }
env.monsters = { match = function() return { priority = 1 } end }
env.in_sight = function(o) return o._seen end
env.dead_ids, env.ghosts, env.strikes = {}, {}, {}
env.bit32 = { rshift = function(x, n) return math.floor(x / 2 ^ n) end }
env.before = function(a, da, b, db) return da < db end
env.engage_distance = function() return math.max(V.AttackDistance * 240, V.EnableNav and 0 or 0) end
assert(load(chunk, "chunk", "t", env))()
local E = env.E
mons = { M(1, 50, true), M(2, 18, false), M(3, 12, true) }
local t = E.choose_target(60)
ok(t and t.id == 3, "nav off: the one in reach and in sight (12 m), not 50 m away or 18 m behind a wall: " .. tostring(t and t.id))
mons = { M(1, 50, true), M(2, 18, false) }
ok(E.choose_target(60) == nil, "nav off: none in reach and in sight, so none")
mons = { M(4, 1.5, false) }
ok(E.choose_target(60) ~= nil, "nav off: one right beside you is fought")
V.EnableNav = true
mons = { M(1, 50, true), M(2, 18, false) }
ok(E.choose_target(60) ~= nil, "nav on: as before")
-- Outside there are no floors: you in the water, a monster on the shore 5 m above, right beside you, is fought.
V.EnableNav = false
env.game.player.position = { cell = 0x4AE10021, z = 52 }
mons = { { id = 5, name = "Dragon Worshipper", position = { cell = 0x4AE10021, z = 57.5 }, distance = function() return 1.6 end, _seen = true } }
ok(E.choose_target(60) ~= nil and E.choose_target(60).id == 5, "outside: a monster 5 m up the shore from you in the water is fought")
-- Inside, another floor is still another floor.
env.game.player.position = { cell = 0x4AE10121, z = 52 }
mons = { { id = 6, name = "Upstairs", position = { cell = 0x4AE10125, z = 58 }, distance = function() return 6 end, _seen = true } }
V.EnableNav = true
ok(E.choose_target(60) == nil, "inside: one on the floor above is still left")
print("pass", pass, "fail", fail)
