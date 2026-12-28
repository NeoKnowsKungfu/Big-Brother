-- Essences up to a limit, but an element you have few of still picked up (27 Dec 04:17). Runs tank/engine.lua's own code.
local src = io.open("tank/engine.lua"):read("a")
local function cut(a, b) local i = assert(src:find(a, 1, true), a); return src:sub(i, assert(src:find(b, i, true), b) - 1) end
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
local BITS = { fire = 0x20, lightning = 0x40, cold = 0x80, acid = 0x100 }
local function ess(name, el) return { name = name, int = function() return BITS[el] or 0 end, el = el } end
local PACK, EACH = {}, 2
local E = { logk = function() end, profile = { known = function(_, it) return it.name:find("Essence") and { name = "cap" } or { name = "other" } end } }
local pets = { element = function(it) local fx = it:int() for n, b in pairs(BITS) do if fx == b then return n end end end }
local env = setmetatable({ E = E, pets = pets, S = { get = function() return EACH end }, __acx = { ipairs = ipairs, items = function() return PACK end } }, { __index = _G })
assert(load(cut("local function held_by_rule(rule)", "-- A scroll's spell: the spell its properties name"), "essences", "t", env))()
local hit = { name = "cap", count = 10 }
local function takes(it) return E.keep_up_to(it, hit) end
for i = 1, 9 do PACK[i] = ess(i % 2 == 0 and "Acid Maiden Essence" or "Lightning Spectre Essence (180)", i % 2 == 0 and "acid" or "lightning") end
ok(takes(ess("Acid Zombie Essence (180)", "acid")), "9 of 10 held: any is taken")
PACK[10] = ess("Lightning Spectre Essence (180)", "lightning")
ok(not takes(ess("Acid Zombie Essence (180)", "acid")), "10 held, 4 acid: acid left")
ok(takes(ess("Frost Skeleton Samurai Essence", "cold")), "10 held, no cold: cold taken")
PACK[11] = ess("Frost Skeleton Samurai Essence", "cold"); ok(takes(ess("Frost Zombie Essence (180)", "cold")), "1 cold: taken")
PACK[12] = ess("Frost Zombie Essence (180)", nil); ok(not takes(ess("Frost Zombie Essence (180)", "cold")), "2 cold (one told by its name alone): left")
ok(not takes(ess("K'nath R'ajed Essence", nil)), "one of no element: the limit alone")
PACK[13] = { name = "Viridian Shard", int = function() return 0x20 end }; ok(takes(ess("Fire Spectre Essence (180)", "fire")), "something else with fire's glow is no fire essence")
EACH = 0; ok(not takes(ess("Fire Spectre Essence (180)", "fire")), "set to 0: the limit is the limit")
EACH = 2; ok(not E.keep_up_to({ name = "Mana Stone", int = function() return 0 end }, { name = "other", count = 1 }), "other Keep up to rules as before")
-- 27 Dec 23:35: "keep only a certain number": the most of each element, whatever rule keeps it.
pets.fights = function(n) n = n:lower(); return n:find("zombie") ~= nil or n:find("spectre") ~= nil or n:find("%(%d+%)") ~= nil or n:find("maiden") ~= nil or n:find("skeleton") ~= nil end
local MOST = 0; env.S.get = function(k) return k == "BBEssMax" and MOST or EACH end
PACK = {}; for i = 1, 5 do PACK[i] = ess("Acid Zombie Essence (180)", "acid") end
ok(E.essence_over and not E.essence_over(ess("Acid Zombie Essence", "acid")), "no number set: no limit"); MOST = 5
ok(E.essence_over and E.essence_over(ess("Acid Spectre Essence", "acid")), "5 acid of 5: left")
ok(E.essence_over and not E.essence_over(ess("Fire Spectre Essence", "fire")), "no fire yet: taken")
ok(E.essence_over and not E.essence_over({ name = "Mana Stone", int = function() return 0 end }), "nothing else is touched")
print("essences", "pass", pass, "fail", fail)
