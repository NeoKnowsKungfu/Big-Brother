__acx={ipairs=ipairs,sleep=function() end}
local BOOK={{id=3001,name="Electric Bane",level=7,category=77,difficulty=300,mana=70,school=3},{id=10,name="Strength Self I",level=1,category=1,school=4}}
local TABLE={[3001]={id=3001,name="Electric Bane",level=7,category=77,description="Increases a shield or piece of armor's resistance to electric damage by 170%. Target yourself to cast this spell on all of your equipped armor."},
 [2001]={id=2001,name="Lightning Bane I",level=1,category=77,description="Increases a shield or piece of armor's resistance to electric damage by 10%. Target yourself to cast this spell on all of your equipped armor."},
 [10]={id=10,name="Strength Self I",level=1,category=1,description="Raises the caster's strength by 10."}}
magic={known=function(from,count) if from==nil then return BOOK end local out={} for i=from,math.min(#BOOK,from+count-1) do out[#out+1]=BOOK[i] end return out end,
 spell=function(id) return TABLE[id] end,
 find=function(name) local out={} for _,s in pairs(TABLE) do if string.lower(s.name)==string.lower(name) then out[#out+1]=s end end return out end}
local root=(arg and arg[0] and arg[0]:match("^(.*)/tests/[^/]*$")) or ".";package.path=root.."/tank/?.lua;"..package.path
local M=require("spells")
M.want({"Lightning Bane","Flame Bane","Strength Self"})
local co=coroutine.create(function() M.refresh(true) end);assert(coroutine.resume(co))
local fails=0
local function ok(c,what) print(c and "pass" or "FAIL",what) if not c then fails=fails+1 end end
ok(M.family_of("Electric Bane")=="lightning bane","a named level 7 (Electric Bane) known alone is found as its family")
local b=M.best("Lightning Bane");ok(b and b.name=="Electric Bane","and is the family's best known spell")
ok(M.family_of("Flame Bane")==nil,"a family with nothing known stays unknown")
os.exit(fails==0 and 0 or 1)
