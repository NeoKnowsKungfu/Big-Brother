-- Tank summons only from essences of the character's mastery (PetMastery, else the game's), by name too.
package.path = "tank/?.lua;" .. package.path
local set = { PetMastery = "", Pets = "", SummonPets = true }
package.preload.settings = function() return {
	get = function(n) return set[n] end, list = function(n) return {} end, listed = function() return true end,
	metres = function() return 20 end } end
package.preload.monsters = function() return {} end
package.preload.spells = function() return { auto_order = function() return {} end } end
local items = {}
__acx = { ipairs = ipairs, items = function() return items end, skills = function() return { { name = "Summoning", current = 500 } } end,
	pawait = function() return true end }
local player_mastery = 2 -- the game says Necromancer
game = { player_int = function(n) return player_mastery end }
act = { appraise = function() end }
local function dev(id, name, needs)
	return { id = id, name = name, appraised = true, int = function(_, p) if p == 362 then return needs end end }
end
local P = require("pets")
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL " .. m) end end
local function names() local t = {} for _, it in ipairs(P.devices()) do t[#t + 1] = it.name end table.sort(t) return table.concat(t, ",") end
-- Properties missing: the name decides.
items = { dev(1, "Caustic Grievver Essence (200)"), dev(2, "Blazing Wisp Essence (200)"), dev(3, "Rotting Zombie Essence (200)"), dev(4, "Iron Golem Essence (150)") }
set.PetMastery = "Primalist"
ok(names() == "Blazing Wisp Essence (200),Iron Golem Essence (150)", "PetMastery Primalist wins over the game: " .. names())
set.PetMastery = ""
ok(names() == "Iron Golem Essence (150),Rotting Zombie Essence (200)", "empty: the game's mastery: " .. names())
player_mastery = 0
ok(names() == "Blazing Wisp Essence (200),Caustic Grievver Essence (200),Iron Golem Essence (150),Rotting Zombie Essence (200)", "nothing known: all: " .. names())
-- The property says Necromancer though the name looks Primalist's: not used for a Primalist.
set.PetMastery = "Primalist"
items = { dev(5, "Blazing Wisp Essence (200)", 2), dev(6, "Blazing Wisp Essence (180)", 1) }
ok(names() == "Blazing Wisp Essence (180)", "property checked too: " .. names())
-- Refused devices are skipped.
P.refused[6] = true
ok(names() == "", "refused skipped: " .. names())
print(pass .. " pass, " .. fail .. " fail")
os.exit(fail == 0 and 0 or 1)
