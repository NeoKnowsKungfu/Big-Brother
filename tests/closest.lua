-- 29 Dec 12:29: the closest first; only what the player named goes before it. Hundreds of made-up fights, each choice checked.
local src = io.open(arg[1] or "tank/engine.lua"):read("a")
local b1 = src:find("local function before(a, da, b, db)", 1, true)
local b2 = src:find("-- How near a monster must be to be engaged", b1, true)
local a = src:find("function E.attack_reach()", 1, true)
local b = src:find("local function monster_near", a, true)
local chunk = src:sub(b1, b2 - 1) .. src:sub(a, b - 1)
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
local V = { EnableNav = true, AttackDistance = 40 / 240, AttackMinimumDistance = 0, TargetLock = false, TargetSelectMethod = 1, TargetSelectAngleRange = 10 / 240 }
local env = setmetatable({}, { __index = _G })
env.S = { get = function(k) return V[k] end, metres = function(k) return (V[k] or 0) * 240 end }
env.E = {}
local E = env.E
env.MELEE, env.FLOOR = 2.0, 3
local mons, peer = {}, false
local function M(id, d, o) o = o or {}; return { id = id, name = o.name or "Cow", d = d, pri = o.pri or 1, seen = o.seen ~= false, vuln = o.vuln, turn = o.turn or 90, position = { cell = 0x11110000, z = 0 }, distance = function(s) return s.d end } end
env.__acx = { ipairs = ipairs, find = function(q) local o = {}; for _, m in ipairs(mons) do if m.d <= q.within then o[#o + 1] = m end end; return o end }
env.ignored = {}
env.is_ignored = function(id) return env.ignored[id] == true end
env.game = { player = { position = { cell = 0x11110000, z = 0 } }, selection = function() return nil end, world = { get = function(_, id) for _, m in ipairs(mons) do if m.id == id then return m end end end } }
env.fellows = { in_peer_fellow = function() return peer end }
E.vulned_by_any = function(o) return o.vuln == true end
env.monsters = { match = function(o) return { priority = o.pri } end, DEFAULT = "d" }
env.in_sight = function(o) return o.seen end
env.turn_to = function(o) return o.turn end
env.dead_ids, env.ghosts, env.strikes = {}, {}, {}
env.bit32 = { rshift = function(x, n) return math.floor(x / 2 ^ n) end }
env.engage_distance = function() return 40 end
assert(load(chunk, "closest", "t", env))()
local function pick(cur) E.target = cur and { id = cur } or nil; local t = E.choose_target(); return t and t.id end
math.randomseed(7)
local bad = 0
for _ = 1, 600 do
	mons = {}
	for i = 1, math.random(1, 12) do
		mons[i] = M(i, math.random(10, 400) / 10, { turn = math.random(0, 180), vuln = math.random() < 0.3 })
	end
	peer = false
	V.EnableNav = math.random() < 0.5
	local best = nil
	for _, m in ipairs(mons) do if best == nil or m.d < best.d then best = m end end
	if pick(nil) ~= best.id then bad = bad + 1 end
	-- With one being fought: that one, or one clearly closer; never one further off.
	local cur = mons[math.random(#mons)]
	local got = env.game.world:get(pick(cur.id))
	if got ~= cur and (got ~= best or not (cur.d - best.d >= 3)) or got == cur and cur.d - best.d >= 3 and best.d <= cur.d * 0.75 then bad = bad + 1 end
end
ok(bad == 0, "600 fights: the closest, every time (" .. bad .. " wrong)")
V.EnableNav = true
mons = { M(1, 9, { turn = 0 }), M(2, 2, { turn = 170 }) }
ok(pick(nil) == 2, "one at your back before one 9 m ahead")
mons = { M(1, 20), M(2, 3) }
ok(pick(1) == 2, "one comes up beside you: turned to")
mons = { M(1, 10), M(2, 9) }
ok(pick(1) == 1, "a metre's difference: no swapping about")
mons = { M(1, 30, { pri = 5 }), M(2, 3) }
ok(pick(nil) == 1 and pick(2) == 1, "a priority target (a quest's, a kill task's, a boss) goes first")
peer = true
mons = { M(1, 25, { vuln = true }), M(2, 6) }
ok(pick(nil) == 2, "a fellow's vulnerability doesn't beat closeness")
mons = { M(1, 8, { vuln = true }), M(2, 7) }
ok(pick(nil) == 1, "but of two about as near, the vulnerable one")
peer = false
mons = { M(1, 12, { seen = false }), M(2, 18) }
ok(pick(nil) == 2, "one behind a wall waits for one that can be hit")
mons = { M(1, 3, { seen = false }), M(2, 18) }
ok(pick(nil) == 1, "unless it's right on you")
V.TargetSelectMethod = 3
mons = { M(1, 9, { turn = 0 }), M(2, 2, { turn = 170 }) }
ok(pick(nil) == 1, "by turning, for a player who picks that")
print("closest", "pass", pass, "fail", fail)
os.exit(fail == 0 and 0 or 1)
