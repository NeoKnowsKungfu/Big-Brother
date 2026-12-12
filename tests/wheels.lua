ROOT=ROOT or (arg and arg[0] and arg[0]:match("^(.*)/tests/[^/]*$")) or (arg and arg[0] and arg[0]:match("^tests/") and ".") or ".."
-- The real buffs.lua casting over a stand-in game: what the player sees cast, by how often a level works.
package.path=ROOT.."/tank/?.lua;"..package.path
local clk=0;os.clock=function() return clk end
LAYERS={};local FAIL,CASTS,ON,SKILL={},{},{},390
local BOOK={["strength self"]={{id=8,name="Incantation of Strength Self",level=8,difficulty=400,school=4},{id=7,name="Might of the Lugians",level=7,difficulty=300,school=4},{id=6,name="Strength Self VI",level=6,difficulty=250,school=4}}}
local vals={MaxSpellLevel=8,["SpellDiffExcessThreshold-Buff"]=5,EnableBuffing=true,RebuffTimeRemainingSeconds=300,BuffCastRecastReset_Seconds=0,BuffCastRecast_Seconds=0,BuffItems=false,BuffSpells="Strength Self",ItemBuffMinutes=25}
package.loaded.settings={get=function(k) return vals[k] end,list=function(k) local o={} for w in (vals[k] or ""):gmatch("[^,]+") do o[#o+1]=w end return o end,listed=function() return false end}
package.loaded.spells={want=function()end,ready=function() return true end,SCHOOL_SKILL={},skill=function() return nil end,category_of=function() return 1 end,family=function(n) return n end,duration=function() return 3600 end,
 lower=function(f,sp) for _,s in ipairs(BOOK[f:lower()]) do if s.level<sp.level then return s end end end,
 best=function(f,max,ex) for _,s in ipairs(BOOK[f:lower()] or {}) do if (not max or s.level<=max) and (ex==nil or SKILL>=s.difficulty+ex) then return s end end end}
local function pk(p) return p[1],p[2] end
__acx={ipairs=ipairs,enchantments=function() local o={} for l,till in pairs(LAYERS) do if till>clk then o[#o+1]={category=1,spell=l,remaining=till-clk,name="x"} end end return o end,skills=function() return {} end,items=function() return {} end,pawait=pk,cost=function()end}
magic={spell=function(i) return {level=i} end,cast=function(id) CASTS[#CASTS+1]=id;local f=FAIL[id];if f and f~=0 then if f>0 then FAIL[id]=f-1 end;return {false,"failed (0x0402)"} end;LAYERS[id]=clk+3600;return {true} end}
game={player={id=1},player_int=function() end};store={character={}}
local B=require("buffs");B.note=function(f,...) LAST=string.format(f,...) end
local function run(n) CASTS={};B.start_force();for _=1,n or 60 do clk=clk+5;if not B.forcing() then break end;local w=B.needed(false);if w then B.cast(w) end end;return table.concat(CASTS,"") end
local function t(name,got,want) print(got==want and "ok  " or "FAIL",name,got,want) end
LAYERS={};t("Tank's own rule: skill 390, no 8",run(),"7")
B.opts={trust=true,wheels=false,tries=3};LAYERS={};t("trusting: 8 at once",run(),"8")
LAYERS={};FAIL={[8]=2};t("trusting: fizzles, kept at 8",run(),"888")
B.opts.wheels=true;LAYERS={};FAIL={[8]=2};t("wheels: two fizzles stay at 8",run(),"888")
LAYERS={};FAIL={[8]=4};t("wheels: three fizzles, the 7, then the 8 lands",run(),"888788")
LAYERS={};FAIL={[8]=-1};t("wheels: never lands, left at 7",run(),"8887888")
LAYERS={};t("wheels: next full buff (levels not forgotten) goes to 7",run(),"7");B.forget_levels()
LAYERS={};FAIL={[8]=-1,[7]=-1};t("wheels: down to 6",run(100),"888777688"..string.sub("8",1,1))
B.forget_levels();FAIL={};SKILL=500;LAYERS={};t("skill high: 8",run(),"8")
vals.MaxSpellLevel=7;LAYERS={};t("highest level 7 set",run(),"7");vals.MaxSpellLevel=8
-- usual upkeep after settling does not chase the 8
B.forget_levels();SKILL=390;FAIL={[8]=-1};LAYERS={};run();CASTS={};for _=1,20 do clk=clk+5;local w=B.needed(false);if w then B.cast(w) end end;t("upkeep leaves the 7 alone",table.concat(CASTS,""),"")
magic.cast=function(id) CASTS[#CASTS+1]=id;if id==8 then return {false,"failed (0x0400)"} end;LAYERS[id]=clk+3600;return {true} end;B.forget_levels();LAYERS={};t("no components for 8: the 7",run(),"87")

magic.cast=function(id) CASTS[#CASTS+1]=id;return {false,"refused (0x0402)"} end;BOOK["strength self"]={BOOK["strength self"][1]};B.forget_levels();LAYERS={};t("no lower level: left, not tried for ever",run(),"888")

BOOK["strength self"]={{id=8,name="Incantation of Strength Self",level=8,difficulty=400,school=4},{id=7,name="Might of the Lugians",level=7,difficulty=300,school=4}}
magic.cast=function(id) CASTS[#CASTS+1]=id;if id==8 then return {false,"refused (0x0402)"} end;LAYERS[id]=clk+3600;return {true} end
B.forget_levels();LAYERS={[8]=clk+5000};t("your log: the 8 still on from before",run(),"888");
CASTS={};for _=1,200 do clk=clk+5;local w=B.needed(false);if w then B.cast(w) end end;t("and upkeep does not chase it",table.concat(CASTS,""),"")
B.forget_levels();LAYERS={[8]=clk+200};t("the 8 nearly gone: the 7 goes on",run(),"8887888")
B.forget_levels();magic.cast=function(id) CASTS[#CASTS+1]=id;return {true} end;LAYERS={[8]=clk+5000};B.opts.wheels=false;t("casts that never show end",run(200),"888")
