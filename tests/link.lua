ROOT=ROOT or (arg and arg[0] and arg[0]:match("^(.*)/tests/[^/]*$")) or (arg and arg[0] and arg[0]:match("^tests/") and ".") or ".."

package.path=ROOT.."/tank/?.lua;"..package.path
local D={[10]={"Incantation of Mana Conversion Mastery Self",8,50,"Increases the caster's Mana Conversion skill by 45 points."},[11]={"Nuhmudira's Blessing",7,50,"Increases the caster's Mana Conversion skill by 40 points."},[12]={"Nuhmudira's Boon",7,50,"Increases the target's Mana Conversion skill by 40 points."},[13]={"Incantation of Focus Self",8,60,"Increases the caster's Focus by 45 points."},[14]={"Focus Self VI",6,60,"Increases the caster's Focus by 35 points."},[15]={"Calming Gaze",7,60,"Increases the target's Focus by 40 points."},[16]={"Inner Calm",7,60,"Increases the caster's Focus by 40 points."},[17]={"Incantation of Odd Self",8,70,"Raises the caster's oddness by 9."},[18]={"Odd Other VII",7,70,"Raises the target's oddness by 7."}}
local L={} for i=10,18 do L[#L+1]={id=i,name=D[i][1],level=D[i][2],category=D[i][3],school=4,difficulty=400} end
__acx={ipairs=ipairs,sleep=function()end,skills=function() return {} end}
package.loaded.settings={get=function() return "" end,list=function() return {} end};package.loaded.acx=__acx
magic={known=function(f,n) return f and (f==1 and L or {}) or L end,spell=function(i) return D[i] and {description=D[i][4]} end}
local M=require("spells");M.want{"Mana Conversion Mastery Self","Focus Self","Odd Self"};M.refresh(true)
local function n(s) return s and s.name end
print("mana conv best",n(M.best("Mana Conversion Mastery Self",nil,nil)),"7:",n(M.best("Mana Conversion Mastery Self",7,nil)),"lower:",n(M.lower("Mana Conversion Mastery Self",M.best("Mana Conversion Mastery Self"))))
print("focus",n(M.best("Focus Self",7,nil)),n(M.best("Focus Self",6,nil)));print("odd lower (none on self)",n(M.lower("Odd Self",M.best("Odd Self"))))
