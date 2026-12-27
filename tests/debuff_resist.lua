-- A debuff resisted when it gets there (Pyreal 0.6.1's RynthSuite fix, Tank's too): cast again, not taken as landed.
-- Runs tank/engine.lua's own debuff code.
local src = io.open((arg[1] or "tank") .. "/engine.lua"):read("a")
local function cut(a, b) local i = assert(src:find(a, 1, true), a); return src:sub(i, assert(src:find(b, i + 1, true), b) - 1) end
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
local T, HEAR, CAST, NOTES, answer = 100, {}, {}, {}, nil
local COW = { id = 7, name = "Hell Bovine", distance = function() return 30 end }
local OTHER = { id = 8, name = "Hell Bovine", distance = function() return 10 end }
local SP = { Corrosion = { id = 1, name = "Incantation of Corrosion" }, Corruption = { id = 2, name = "Incantation of Corruption" } }
local during = nil
local env = setmetatable({ os = setmetatable({ clock = function() return T end }, { __index = os }), debuffed = {},
	E = { tally = {}, logk = function() end, note = function(f, ...) NOTES[#NOTES + 1] = string.format(f, ...) end },
	S = { get = function(k) return k == "DebuffPrecastSeconds" and 15 or 60 end },
	spells = { DOTS = { Corrosion = true, Corruption = true }, best = function(f) return SP[f] end, dot_seconds = function() return 15 end, duration = function() return 15 end },
	fellows = { peer_debuffed = function() return false end }, recharge = { other_cast = function() end }, cast_at = function() end,
	no_mana = function(w) return tostring(w):find("0x0401", 1, true) ~= nil end, mana_wait = 0, wanted_debuffs = function() return { "Corrosion", "Corruption" } end,
	magic = { cast = function(id) CAST[#CAST + 1] = id; if during then during() end; if answer then return false, answer end; return true end },
	on = function(ev, f) HEAR[ev] = f end, __acx = { ipairs = ipairs, pawait = function(...) return ... end } }, { __index = _G })
local code = cut("local function debuff_due(on)", "-- The damage types the character has") .. "\n" .. cut("E.reach = {}", "-- With DebuffEachFirst 2 (Priority)")
assert(load(code .. "\nstep = function(o) return debuff_step(o, {}) end", "debuffs", "t", env))()
local function hear(kind, e) if HEAR["combat." .. kind] then HEAR["combat." .. kind](e) end end
local RES = function(id) hear("resisted", { side = "dealt", id = id, name = "Hell Bovine" }) end
local function again() CAST = {}; env.step(COW); return CAST[1] end
env.step(COW); ok(CAST[1] == 1, "Corrosion first"); T = T + 1.5; RES(7)
ok(again() == 1, "resisted 1.5 s later, from 30 m: Corrosion cast again (cast " .. tostring(CAST[1]) .. ")")
T = T + 2; hear("landed", { id = 7, name = "Hell Bovine", spell = "Incantation of Corrosion" }); ok(again() == 2, "landed: on to Corruption")
hear("landed", { id = 7, name = "Hell Bovine", spell = "Incantation of Corruption" }); ok(again() == nil, "both on: attacks")
RES(7); ok(again() == nil, "a resist after it landed is another spell's: nothing cast again")
-- Close by: the resist before the cast's own answer.
T = T + 20; during = function() RES(7) end; env.step(COW); during = nil; ok(again() == 1, "resisted before the cast's answer: cast again")
hear("landed", { id = 7, name = "Hell Bovine", spell = "Incantation of Corrosion" })
-- Told of nothing: taken as landed; a resist long after isn't its.
T = T + 1; ok(again() == 2, "Corruption"); T = T + 6; RES(7); ok(again() == nil, "a resist 6 s later isn't its"); 
RES(8); hear("resisted", { side = "taken", id = 7, name = "Hell Bovine" }); ok(again() == nil, "another monster's, or mine: not its")
-- Three in a row: attacked without it, till the fight comes back.
T = T + 30; NOTES = {}
for i = 1, 3 do CAST = {}; env.step(COW); ok(CAST[1] == 1, "try " .. i .. " of Corrosion"); T = T + 1; RES(7) end
ok(#NOTES == 1 and NOTES[1]:find("3 in a row", 1, true), "said once: " .. tostring(NOTES[1])); ok(again() == 2, "given up on: on to Corruption")
hear("landed", { id = 7, name = "Hell Bovine", spell = "Incantation of Corruption" }); ok(again() == nil, "attacks")
if env.E.debuffs_anew then env.E.debuffs_anew(7) end; ok(again() == 1, "the fight back to it: its tries again")
-- Fizzled: again at once; refused: in five seconds, as before.
T = T + 60; answer = "failed (0x0402)"; env.step(OTHER); answer = nil; CAST = {}; env.step(OTHER); ok(CAST[1] == 1, "fizzled: again at once")
T = T + 60; answer = "refused (0x04F6)"; env.step(OTHER); answer = nil; CAST = {}; env.step(OTHER); ok(CAST[1] == 2, "refused: waits, on to the next"); T = T + 6; CAST = {}; env.step(OTHER); ok(CAST[1] == 1, "and again after five seconds")
print("debuff_resist", "pass", pass, "fail", fail)
