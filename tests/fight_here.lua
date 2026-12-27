-- Hunting with navigation off, a void mage, your pet standing by a dragon 3.1 m off: Tank chose the dragon and
-- dropped it ten times a second ("target Black Dragon (3.1 m), again"), never casting. A caster in hand casts over
-- someone in the way; one that truly can't be fought from here is left 10 s, not chosen again at once.
local src = io.open(arg[1] or "tank/engine.lua"):read("a")
local a = src:find("local function fight_step(target)", 1, true)
local b = src:find("\tlocal weapon_name = weapon_for(target, row)", a, true)
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
local chunk = src:sub(a, b - 1) .. "\treturn 'attack'\nend\nE.fs = fight_step\n"
local V = { EnableNav = false, AttackDistance = 34 / 240, GiveUpSeconds = 60, DeleteGhostMonstersByHPTracker = false }
local held = { class = "WandStaffOrb", name = "Nether Staff" }
local pet = { id = 77, name = "your pet" }
local notes = {}
local env = setmetatable({}, { __index = _G })
env.S = { get = function(k) return V[k] end, metres = function(k) return (V[k] or 0) * 240 end }
env.E = { debuffs_anew = function() end, note = function(f, ...) notes[#notes + 1] = string.format(f, ...) end, meta_state = nil }
env.MELEE = 2.0
env.set_state = function() end
env.attacked, env.ignored = {}, {}
env.monsters = { match = function() return { priority = 1 } end }
env.combat = { stop = function() end }
env.blacklist = function() end
env.ghost = function() end
env.in_sight = function() return true end
env.in_the_way = function() return pet end
env.wielded_weapon = function() return held end
env.approach = function() return false, "walking" end
env.unstick = function() end
env.__acx = { sleep = function() end }
assert(load(chunk, "fight", "t", env))()
local dragon = { id = 5, name = "Black Dragon", position = {}, distance = function() return 3.1 end }
ok(env.E.fs(dragon) == "attack", "a caster in hand: cast at the dragon though your pet stands in the line")
held = { class = "MeleeWeapon", name = "Sword" }
env.E.target = nil
local r = env.E.fs(dragon)
ok(r == nil and env.ignored[5] ~= nil and env.ignored[5] > os.clock() + 5, "a sword, someone in the way, navigation off: left 10 s, not chosen again at once")
print("fight_here", "pass", pass, "fail", fail)
os.exit(fail == 0 and 0 or 1)
