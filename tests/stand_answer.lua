-- 29 Dec 12:20, from a log: navigation off, Big Brother Mode's range 20 m (his own 47 m), Bitch Slap on, cows casting from 47 m:
-- "going after it", "out of reach: another for now", again and again, and nothing cast. The one that hit is fought from here.
local src = io.open(arg[1] or "tank/engine.lua"):read("a")
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
local a = src:find("local function fight_step(target)", 1, true)
local b = src:find("\tlocal weapon_name = weapon_for(target, row)", a, true)
local c1 = src:find("E.SLAP = {", 1, true)
local c2 = src:find("local function tick()", c1, true)
local chunk = src:sub(a, b - 1) .. "\tCAST(target)\nend\n" .. src:sub(c1, c2 - 1)
local V = { EnableNav = false, BBSlap = true, EnableCombat = true, EnableLooting = false, AttackDistance = 20 / 240, BBOwnRange = 47 / 240, GiveUpSeconds = 60 }
local now, notes, cast, walked = 100, {}, 0, 0
local env = setmetatable({}, { __index = _G })
env.os = setmetatable({ clock = function() return now end }, { __index = os })
env.S = { get = function(k) return V[k] end, metres = function(k) return (V[k] or 0) * 240 end, share = function() return 0.85 end }
env.MELEE = 2.0
env.E = { running = true, can = function() return true end, follow_first = function() return false end, debuffs_anew = function() end, choose_target = function() return nil end,
	acx_gap = function() return 0 end, attack_reach = function() return 20 end, note = function(f, ...) notes[#notes + 1] = string.format(f, ...) end }
env.set_state = function() end
env.attacked, env.ignored, env.ghosts, env.dead_ids = {}, {}, {}, {}
env.is_ignored = function(id) return env.ignored[id] ~= nil and env.ignored[id] > now end
env.monsters = { match = function() return { priority = 1 } end }
env.combat = { stop = function() end }
env.in_sight, env.in_the_way = function() return true end, function() return nil end
env.wielded_weapon = function() return { class = "WandStaffOrb" } end
env.approach = function(o) walked = walked + 1; o.d = o.d - 5; return true end
env.engage_distance = function() return V.AttackDistance * 240 end
env.in_portal_space, env.can_heal, env.share, env.pack_full = function() return false end, function() return true end, function() return 1 end, function() return false end
env.CAST = function() cast = cast + 1 end
env.__acx = { ipairs = ipairs, sleep = function() end, pawait = function() return true end }
env.route_walk = function() return true end
local cow = { id = 1, name = "Hell Bovine", d = 46.8, position = {} }
cow.distance = function(o) return o.d end
env.__acx.find = function(q) return cow.d <= q.within and { cow } or {} end
env.game = { player = { position = { cell = 1, x = 0, y = 0, z = 0 } }, world = { get = function() return cow end } }
assert(load(chunk, "stand", "t", env))()
local E = env.E
local function run(n) for _ = 1, n do now = now + 1; E.slap_heard("Hell Bovine sears you for 45 points with Incantation of Acid Arc.", "magic"); E.slap_step() end end
run(10)
ok(cast >= 9 and walked == 0, "47 m off and it hit you: cast at from where you stand (" .. cast .. " casts, " .. walked .. " walks)")
-- Past his own range: Bitch Slap runs at it though navigation is off.
E.slap, E.slap_home, E.target, cast, walked, env.ignored, env.attacked = nil, nil, nil, 0, 0, {}, {}
cow.d = 60; run(8)
ok(walked >= 3 and cast >= 1, "60 m off: run at, then cast (" .. walked .. ", " .. cast .. ")")
-- Bitch Slap off: answered within his own range, left past it.
V.BBSlap = false
E.slap, E.slap_home, E.target, cast, walked, env.ignored, env.attacked = nil, nil, nil, 0, 0, {}, {}
cow.d = 40; run(5)
ok(cast >= 4 and walked == 0, "Bitch Slap off, within his own range: fought from here")
E.slap, E.slap_home, E.target, cast = nil, nil, nil, 0
cow.d = 60; run(5)
ok(cast == 0 and walked == 0 and E.slap == nil, "past it: left")
-- Big Brother Mode not shortening anything: as before.
V.BBOwnRange = 0; cow.d = 40; run(5)
ok(cast == 0 and E.slap == nil, "no shortened range and Bitch Slap off: as before")
print("stand_answer", "pass", pass, "fail", fail)
os.exit(fail == 0 and 0 or 1)
