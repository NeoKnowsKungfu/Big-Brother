package.path="tank/?.lua;"..package.path
task={sleep=function() coroutine.yield() end}
pawait=function() return true end; await=function() return true end
game={player={},world={find=function() local t={} for i=1,120 do t[i]={id=i} end return t end},inventory={items=function() return {} end}}
files={save_data=function() end}
local M=require("acx")
local co=coroutine.create(function()
  M.tick(); M.cost(10); M.alone(); M.alone(); local f=M.find({monster=false}); assert(#f==120)
  M.items(); M.sleep(0); assert(M.tighten()>0 and M.limit()>0)
end)
local n=0
while coroutine.status(co)~="dead" do local ok,e=coroutine.resume(co); assert(ok,e); n=n+1 end
print("acx calls ok",n)
