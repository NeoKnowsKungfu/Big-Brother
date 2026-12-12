package.path="tank/?.lua;"..package.path
__acx={ipairs=ipairs,sleep=function() end}
local SP={
 {id=10,name="Meditative Trance",category=77,level=7,school="Life Magic",difficulty=300,mana=70,description="Drains one-half of the caster's Stamina and gives 175% of that to his/her Mana."},
 {id=11,name="Some Other Boon",category=77,level=7,school="Life Magic",difficulty=300,mana=70,description="Drains one-half of the target's Stamina and gives 175% of that to his/her Mana."},
 {id=12,name="Robustification",category=78,level=7,school="Life Magic",difficulty=300,mana=70,description="Restores 120-140 points of the caster's Stamina."},
 {id=13,name="Flame Bolt VI",category=5,level=6,school="War Magic",difficulty=250,mana=40,description="Shoots a bolt of flame."},
}
magic={known=function(a,b) if a and a>1 then return {} end return SP end,spell=function(id) for _,s in ipairs(SP) do if s.id==id then return s end end end}
S={list=function() return {} end}
package.loaded["settings"]=S
game={player={skills={}}}
local ok,M=pcall(require,"spells")
if not ok then print("load",M) return end
M.want({"Stamina to Mana Self","Revitalize Self"})
M.refresh(true)
local s=M.best("Stamina to Mana Self",8,nil);print("stm",s and s.name)
local r=M.best("Revitalize Self",8,nil);print("rev",r and r.name)
