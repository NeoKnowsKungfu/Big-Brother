local src=io.open("tank/engine.lua"):read("a")
local a=src:find("%-%- Walk to `where` %(an object or a place%)"); local b=src:find("\nE.walk = walk",a,true)
local chunk=src:sub(a,b).."\nreturn walk"
local pass,fail=0,0
local function ok(c,m) if c then pass=pass+1 else fail=fail+1; print("FAIL",m) end end
-- a tiny scheduler: timers fire when pawait polls
local timers={}; local calls={}; local MON={id=5,position={x=0,y=0}}
local cur
local function mk(kind,pt) local p={kind=kind,pt=pt,ticks=0}; calls[#calls+1]=p; if cur and not cur.done then cur.done,cur.ok,cur.r=true,false,"replaced" end; cur=p; return p end
local ARRIVE=5
local env=setmetatable({
 host={has=function() return true end},
 E={global_of=function(p) return p.x,p.y end},
 game={world={get=function(_,id) return MON end}},
 task={every=function(ms,f) timers[#timers+1]=f; return #timers end, cancel=function(i) timers[i]=nil end},
 nav={move_along=function(pts,o) return mk("along",pts[1]) end, move_to=function(w,r) return mk("to",w) end,
   stop=function() if cur and not cur.done then cur.done,cur.ok,cur.r=true,false,"stopped" end end},
 __acx={pawait=function(p) while not p.done do for _,f in pairs(timers) do f() end; if p.done then break end; p.ticks=p.ticks+1; if p.ticks>=ARRIVE then p.done,p.ok,p.r=true,true,{} end end; return p.ok,p.r end},
},{__index=_G})
local walk=assert(load(chunk,"w","t",env))()
-- a place: one move_along, no autorun
local okk=walk({x=10,y=0},2); ok(okk and #calls==1 and calls[1].kind=="along","a place: one run with the forward key")
-- a monster that moves: aimed again
calls={}; local n=0
timers={}; local moved=false
env.task.every=function(ms,f) timers[#timers+1]=function() n=n+1; if n==2 then MON.position={x=5,y=0} end; f() end; return #timers end
okk=walk(MON,2); ok(okk and #calls==2 and calls[2].pt.x==5,"a monster that moved: run at where it is now ("..#calls..")")
-- interrupted
calls={}; timers={}
okk,why=walk({x=10,y=0},2,function() return true end); ok(not okk and why=="stopped","interrupted: stopped")
-- gone
calls={}; timers={}; n=0; env.task.every=function(ms,f) timers[#timers+1]=function() MON=nil; f() end; return #timers end
okk,why=walk({id=5,position={x=0,y=0}},2); ok(not okk and why=="target_gone","gone: "..tostring(why))
print("walk","pass",pass,"fail",fail)
