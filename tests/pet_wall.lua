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
game = { player_int = function() return 0 end, player = { name = "Alaric", position = { 0, 0 } } }
local cool_till = -1
act = { appraise = function() end, use = function()
	uses = uses + 1
	local heard = P.heard or function() end
	if now < cool_till then heard("You have used this item too recently"); return true end
	cool_till = now + 45
	-- The wall is the way the monster is (it stands round the corner): facing it, the pet can't come out.
	local h = faced[#faced]
	if h == nil or math.abs(h - 90) < 1 then heard("Couldn't spawn Alaric's Blazing Wisp"); return true end
	pet = { id = 50, name = "Alaric's Blazing Wisp", class = "Monster" }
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
-- Two essences, the first cooling down (26 Dec 05:48, Alaric: the Lightning Spectre Essence was waited on every
-- 15 s while the Lightning Zombie Essences in a side pack were ready, and worked by hand): the next one is used at once.
P.forget();pet=nil;uses=0;faced={};local used={}
local two={ { id = 1, name = "Lightning Spectre Essence (180)", appraised = true, uses = 50, int = function() return nil end },
	{ id = 2, name = "Lightning Zombie Essence (180)", appraised = true, uses = 50, int = function() return nil end } }
__acx.items=function() return two end
local cool={[1]=1e9}
act.use=function(id) used[#used+1]=id;if (cool[id] or -1)>now then P.heard("You have used this item too recently");return true end;pet={id=51,name="Alaric's Zombie",class="Monster"};return true end
for t = 600, 615 do now = t; P.step(nil, nil) end
ok(used[1]==1 and used[2]==2,"an essence cooling down: the next one you carry is used at once ("..table.concat(used,",")..")")
ok(#used==2,"and the cooling one isn't tried again meanwhile ("..#used..")")
-- 27 Dec 23:35: a pet for show out (Rare Mattekar Essence, used for want of a better one) stopped every summon after it.
P.forget();P.cooling,P.used_at={},{};used={};now=1000;local two2=two
two={ { id = 5, name = "Rare Mattekar Essence", appraised = true, int = function() return nil end } }
pet=nil;act.use=function(id) used[#used+1]=id;return true end
for t=1000,1040 do now=t;P.step(nil,nil) end;ok(#used==0,"an essence of a pet for show is never used in a fight ("..#used..")")
two[2]={ id = 6, name = "Charred Zombie Essence", appraised = true, uses = 50, int = function() return nil end }
pet={id=52,name="Alaric's Rare Mattekar",class="Monster"};act.use=function(id) used[#used+1]=id;pet={id=53,name="Alaric's Charred Zombie",class="Monster"};return true end
for t=1050,1060 do now=t;P.step(nil,nil) end;ok(used[1]==6 and #used==1,"with a show pet out a fighter is still summoned, once: "..table.concat(used,","))
-- The game's own count of the cooldown: used the moment it's over, not a minute later.
P.forget();P.cooling,P.used_at={},{};used={};pet=nil;two={ { id = 7, name = "Acid Zombie Essence (180)", appraised = true, uses = 9, cooldown = 20, int = function() return nil end } }
local first=nil;act.use=function(id) used[#used+1]=id;first=first or now;pet={id=54,name="Alaric's Zombie",class="Monster"};return true end
for t=2000,2060 do now=t;two[1].cooldown=math.max(0,2020-t);P.step(nil,nil) end
ok(first==2020 and #used==1,"summoned the second its cooldown is over: "..tostring(first))
-- The element the row asks for isn't carried: the next best, not nothing.
local F=function(id,n,u,el) return { id=id, name=n, uses=u, int=function(_,k) return k==0x0D000010 and ({acid=0x100,fire=0x20})[el] or nil end } end
local d={F(1,"Acid Zombie Essence (150)",50,"acid"),F(2,"Acid Zombie Essence (180)",50,"acid"),F(3,"Acid Spectre Essence (180)",7,"acid")}
local it=P.choose(d,{petdmg="fire"},nil);ok(it~=nil,"no fire essence: another is summoned")
it=P.choose(d,{petdmg="acid"},nil);ok(it and it.id==3,"the highest level, and of those the one nearest used up")
-- 2 Jan 05:57: the Pet element picked in Big Brother, told to Tank; a void mage on Hell Bovines got fire every time.
d={F(1,"Fire Maiden Essence",50,"fire"),{id=2,name="Lightning Maiden Essence",uses=50,appraised=true,int=function(_,k) return k==0x0D000010 and 0x40 or nil end}};d[1].appraised=true
package.loaded.spells.auto_order=function() return {"nether","fire","lightning"} end
local cow={name="Hell Bovine"}
set.PetElement="lightning";local e;it,e=P.choose(d,{petdmg="pauto"},"auto",{name="Drudge"});ok(e=="lightning","the element picked, whatever the monster: "..tostring(e))
it,e=P.choose(d,{petdmg="fire"},"auto",{name="Drudge"});ok(e=="fire","a monster's own row comes first: "..tostring(e))
set.PetElement="auto";it,e=P.choose(d,{petdmg="pauto"},"auto",cow);ok(e=="lightning","auto: Hell Bovines get lightning: "..tostring(e))
__acx.weakness=function() return {0.1,0.1,0.1,0.2,0.3,0.1,0.9,0.1} end;it,e=P.choose(d,{petdmg="pauto"},"auto",{name="Drudge"});ok(e=="lightning","auto: what it's weakest to: "..tostring(e))
__acx.weakness=function() return nil end;it,e=P.choose(d,{petdmg="pauto"},"auto",{name="Unknown"});ok(e=="fire","auto, its weakness not known: as before: "..tostring(e))
-- All the lightning cooling down: waited for. None of it usable: another.
set.PetElement="lightning";P.forget();P.cooling,P.used_at={},{};pet=nil;now=3000;two=d;d[2].cooldown=30;ok(tostring((P.test(nil,nil))):find("every lightning essence"),"the element picked cooling down: waited for: "..tostring((P.test(nil,nil))))
d[2].cooldown=0;local w_,i_=P.test(nil,nil);ok(w_==nil and i_.id==2,"and used once it's ready");d[2].uses=0;w_,i_=P.test(nil,nil);ok(w_==nil and i_.id==1,"none left of it: the next best, not no pet")
print(pass .. " pass, " .. fail .. " fail")
os.exit(fail == 0 and 0 or 1)
