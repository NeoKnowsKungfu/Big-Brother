-- At a wall: the pet couldn't spawn, then the essence is cooling down. Tank must not keep using it every few seconds,
-- must not write it off, and must turn away from the wall.
package.path = "tank/?.lua;" .. package.path
local set = { PetMastery = "", Pets = "", SummonPets = true, PetMonsterDensity = 1 }
package.preload.settings = function() return {
	get = function(n) return set[n] end, list = function() return {} end, listed = function() return true end,
	metres = function() return 20 end } end
package.preload.monsters = function() return { match = function() return { priority = 1, petdmg = "auto" } end } end
package.preload.spells = function() return { auto_order = function() return {} end } end
local now = 0
os.clock = function() return now end
local P
local faced, uses = {}, 0
local pet = nil
local mob = { id = 9, name = "Female Tusker", position = { 10, 0 } }
__acx = { ipairs = ipairs,
	items = function() return { { id = 1, name = "Blazing Wisp Essence (200)", appraised = true, uses = 50, int = function() return nil end } } end,
	skills = function() return { { name = "Summoning", current = 500 } } end,
	find = function(q) if q.monster then return { mob } end return { pet } end,
	pawait = function(r) return r end, sleep = function() end }
game = { player_int = function() return 0 end, player = { name = "Madoshi", position = { 0, 0 } } }
local cool_till = -1
act = { appraise = function() end, use = function()
	uses = uses + 1
	local heard = P.heard or function() end
	if now < cool_till then heard("You have used this item too recently"); return true end
	cool_till = now + 45
	-- The wall is the way the monster is (it stands round the corner): facing it, the pet can't come out.
	local h = faced[#faced]
	if h == nil or math.abs(h - 90) < 1 then heard("Couldn't spawn Madoshi's Blazing Wisp"); return true end
	pet = { id = 50, name = "Madoshi's Blazing Wisp", class = "Monster" }
	return true
end }
nav = { face = function(b) faced[#faced + 1] = b; return true end }
P = require("pets")
P.E = { set_state = function() end, note = function() end, tally = {}, global_of = function(p) return p[1], p[2] end }
-- An essence's name says it is one.
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL " .. m) end end
for t = 0, 120 do
	now = t
	P.step(nil, nil)
end
ok(uses <= 5, "at a wall over 2 minutes: the cooldown waited out, not an essence used every 10 s: " .. uses)
ok(pet ~= nil, "the pet came out once turned from the wall")
ok(next(P.refused) == nil, "an essence cooling down isn't written off for the session")
ok(faced[1] ~= nil and math.abs(faced[1] - 90) < 1, "faces the monster before summoning: " .. tostring(faced[1]))
ok(faced[2] ~= nil and math.abs(faced[2] - 270) < 1, "after Couldn't spawn, turns away from the wall: " .. tostring(faced[2]))
-- The monster behind a wall (Sir Bellas's trip, 23 Dec: a Viamontian Tribune out of sight): no summon at all.
P.forget();pet=nil;uses=0;cool_till=-1;faced={}
P.E.in_sight=function(o) return false end
for t = 200, 320 do now = t; P.step(nil, nil) end
ok(uses == 0, "a monster out of sight isn't summoned for: " .. uses)
ok(P.test(nil, nil) ~= nil, "the reason says why not: " .. tostring(P.test(nil, nil)))
P.E.in_sight=function(o) return true end;P.forget()
for t = 400, 410 do now = t; P.step(nil, nil) end
ok(uses >= 1, "in sight: summoned")
print(pass .. " pass, " .. fail .. " fail")
os.exit(fail == 0 and 0 or 1)
