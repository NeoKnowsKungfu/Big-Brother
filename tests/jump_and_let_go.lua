-- From Pyreal 0.6.2: stuck, a jump forward first; and a monster that runs off is let go of. Tank's own code.
local src = io.open("tank/engine.lua"):read("a")
local function cut(a, b) local i = assert(src:find(a, 1, true), a); return src:sub(i, assert(src:find(b, i + 1, true), b) - 1) end
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL " .. m) end end
local now, log, pos, portals, way, leap, mob = 1000, {}, { cell = 1, x = 0, y = 0, z = 0 }, {}, { clear = false, why = "wall" }, 5, nil
local E = { tally = { stuck = 0 }, note = function() end, global_of = function(p) return p and p.x, p and p.y end }
local env = setmetatable({ E = E, MELEE = 3, S = { metres = function() return 10 end }, os = { clock = function() return now end }, game = { player = { heading = 0, position = pos }, world = { get = function() return mob end } },
	combat = { stop = function() log[#log + 1] = "stop" end },
	nav = { face = function() log[#log + 1] = "face" end, motion = function() log[#log + 1] = "back" end, walkable = function() return way end, jump = function(o) log[#log + 1] = "jump " .. tostring(o.direction); pos.y = pos.y + leap end },
	__acx = { ipairs = ipairs, find = function() return portals end, pawait = function(x) return x end, sleep = function(ms) now = now + ms / 1000 end } }, { __index = _G })
local unstick = assert(load(cut("local stuck_side = 1", "-- Doors (VTank's OpenDoors)") .. "\nreturn unstick", "u", "t", env))()
local function try() log = {}; unstick(); return table.concat(log, ",") end
ok(try() == "jump forward", "stuck: jumped over it"); now = now + 100; pos.y = 0; leap = 0
ok(try() == "jump forward,face,back", "the jump got nowhere: backs off as before")
ok(try() == "face,back", "not jumped twice running at one spot"); now = now + 100
portals = { { position = { x = 0, y = 9 } } }; ok(try() == "face,back", "a portal ahead: no jump"); portals = { { position = { x = 0, y = -9 } } }; ok(try():find("^jump") ~= nil, "a portal behind: jumps"); now = now + 100; portals = {}
way = { clear = false, why = "drop" }; ok(try() == "face,back", "the ground falls away ahead: no jump")
assert(load(cut("function E.let_go()", "local function fight_step(target)"), "l", "t", env))()
local d = 12; mob = { name = "Hell Bovine", distance = function() return d end }
log = {}; E.swung = 7; ok(E.let_go() == false and #log == 0, "12 m with a 10 m range: kept (3 m of grace)")
d = 14; ok(E.let_go() == true and log[1] == "stop" and E.swung == nil, "14 m: let go"); ok(E.let_go() == false and #log == 1, "once")
E.swung, E.slap = 7, { id = 7 }; ok(E.let_go() == false, "one you chose to slap is followed")
print(string.format("jump and let go: %d pass, %d fail", pass, fail)); if fail > 0 then os.exit(1) end
