-- Big Brother Mode's higher heal mark, monsters on you: a heal, then a blow, in turn (31 Dec 09:09: nine heals, no attack,
-- dead, over and over). Under your own mark: healed, always. Tank's own code.
local src = io.open("tank/engine.lua"):read("a")
local function cut(s, a, b) local i = assert(s:find(a, 1, true), a); return s:sub(i, assert(s:find(b, i + 1, true), b) - 1) end
local pass, fail, h, did, foe = 0, 0, 0.8, {}, true
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
local V = { ["Recharge-Norm-HitP"] = 85, ["Recharge-NoTarg-HitP"] = 100, BBOwnHeal = 60 }
local E = { can = function() return true end }
local to
local env = setmetatable({ E = E, can_heal = function() return true end, monster_near = function() return foe end, recharge = { low = function() return h < V["Recharge-Norm-HitP"] / 100 end },
	S = { share = function(k) return V[k] / 100 end, get = function(k) return V[k] end }, heal_step = function(t) to = t; did[#did + 1] = "heal" end }, { __index = _G })
assert(load(cut(src, "function E.heal_first", "-- (end heal_first)"), "heal", "t", env))()
local function step() if not E.heal_first(h) then did[#did + 1] = "fight" end end
for _ = 1, 4 do step() end
ok(table.concat(did, ",") == "heal,fight,heal,fight", "80%, the mark raised to 85, monsters on you: in turn: " .. table.concat(did, ","))
ok(to < 0.86, "and one heal, not up to 100%: " .. tostring(to))
did, h = {}, 0.55; for _ = 1, 3 do step() end
ok(table.concat(did, ",") == "heal,heal,heal", "under your own 60%: healed: " .. table.concat(did, ","))
did, h, foe = {}, 0.8, nil; step(); step()
ok(table.concat(did, ",") == "heal,heal" and to == 1, "nothing near: topped up as ever")
did, foe, V.BBOwnHeal = {}, true, 0; step(); step()
ok(table.concat(did, ",") == "heal,heal" and to == 1, "a mark you set yourself: as ever")
did, h = {}, 0.95; step(); ok(did[1] == "fight", "healthy: fights")
print("heal_fight", "pass", pass, "fail", fail)
