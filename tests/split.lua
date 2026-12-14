ROOT=ROOT or (arg and arg[0] and arg[0]:match("^(.*)/tests/[^/]*$")) or (arg and arg[0] and arg[0]:match("^tests/") and ".") or ".."
-- Every profile cut into parts and put together again must be the original rules, in order.
__acx={cost=function()end,sleep=function()end,ipairs=ipairs};package.preload["dereth.loot"]=function() return {load=function(t) LOADS=(LOADS or 0)+1;return {t=t,classify=function(_,it) for n in t:gmatch("[^\n]+") do if n:find(it.k,1,true) then return {name=n} end end end,needs_appraisal=function() return false end,salvage_combine=function() return t:find("SalvageCombine")~=nil end} end} end
local T={};task={spawn=function(f) T[#T+1]=f end}
package.path=ROOT.."/tank/?.lua;"..package.path
local M=require("lootfile")
for _,f in ipairs(arg) do local h=io.open(f,"rb");local t=h:read("a");h:close()
 local rests=0;local ok,p,n=pcall(M.split,t,function() rests=rests+1 end)
 if ok and p then local body,c="",0;for _,x in ipairs(p) do local k,b=x:match("^UTL\r\n1\r\n(%d+)\r\n(.*)$");c=c+k;body=body..b end
 local orig=t:match("^UTL\r?\n1\r?\n%d+\r?\n(.*)$");io.write(f:match("[^/]+$")," parts ",#p," rules ",c,"/",n," same ",tostring(body==orig)," rests ",rests,"\n");for _,x in ipairs(p) do io.write(" ",#x) end print() else print(f,"whole",p) end
end
local h=io.open(arg[1],"rb");local t=h:read("a");local got
assert(M.load(t,function(p,w) got=p or w end)==nil);assert(M.load(t)==nil and #T==1);T[1]();assert(type(got)=="table",got);local n=LOADS;assert(M.load(t)==got and LOADS==n);print("reloads cost nothing",n,got.count,got:salvage_combine(),got:classify{k="Renegade Herbal Kit"}.name)
