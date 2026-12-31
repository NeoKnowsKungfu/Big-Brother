ROOT=ROOT or (arg and arg[0] and arg[0]:match("^(.*)/tests/[^/]*$")) or (arg and arg[0] and arg[0]:match("^tests/") and ".") or ".."
-- The character walked about among portals; a portal within TAKE of it takes it.
package.path="";local TAKE=1.3
local now,q=0,{};os.clock=function() return now end
local function res(co,...) local ok,e=coroutine.resume(co,...);assert(ok,e and debug.traceback(co,e)) end
task={sleep=function(ms) q[#q+1]={coroutine.running(),now+math.max(16,ms)/1000};coroutine.yield() end,spawn=function(f) res(coroutine.create(f)) end}
local me,PORT,OBJ,took,log,arr,move=nil,{},{},nil,{},0,nil
local BLOCK=0x57560000;local function pos(x,y) return {cell=BLOCK+0x150,x=x,y=y,z=0} end
C={gone=function() end,in_portal_space=function() return false end,breathe=function() end,S={},spawn=function(_,f) task.spawn(f) end,info=function(s) log[#log+1]=s end,arrivals=function() return arr end,cancelled=false,wait_for=function(f,s) local t=now+s;while not f() do if now>t then return false end;task.sleep(100) end return true end}
local mod;function require(n) assert(n=="core");return C end
function pawait(p) while not p.done do task.sleep(16) end;return p.ok,p.r end
local function start(target,range) if move then move.done,move.ok,move.r=true,false,"replaced" end;local p={target=target,range=range};move=p;return p end
local function at(t) if type(t)=="number" then local o=OBJ[t];return o.position.x,o.position.y end;return t.x,t.y end
nav={move_along=function(pts,o) local p={done=false};task.spawn(function() for _,pt in ipairs(pts) do local m=start(pt,(o and o.range) or 1);while not m.done do task.sleep(16) end;if not m.ok then p.done,p.ok,p.r=true,false,m.r;return end end;p.done,p.ok,p.r=true,true,{} end);return p end,stop=function() if move then move.done,move.ok,move.r=true,false,"stopped";move=nil end end,move_to=function(t,r) return start(t,r) end,
 path_to=function(t,o) local r=type(t)=="number" and (OBJ[t].class=="Portal" and 0.2 or 1) or .3;return start(t,r) end,
 journey=function() if not move then return nil end;local x,y=at(move.target);return {legs={},leg=1,route={pos(x,y)}} end,sight=function(a,b) return not WALL or not WALL(a,b) end}
local function O(id,name,class,x,y) local o={id=id,name=name,class=class,position=pos(x,y)};OBJ[id]=o;if class=="Portal" then PORT[#PORT+1]=o end return o end
game={player=setmetatable({},{__index=function(_,k) if k=="position" then return pos(me.x,me.y) end end}),world={get=function(_,id) return OBJ[id] end,find=function(_,f) local o={};for _,p in ipairs(PORT) do if (p.position.x-me.x)^2+(p.position.y-me.y)^2<f.within^2 then o[#o+1]=p end end return o end}}
K=assert(loadfile(ROOT.."/bigbrother/step.lua"))()
local function run(name,x,y,to,want,opts) me={x=x,y=y};took,arr,move,log,q=nil,0,nil,{},{};local done,ok,r=false;task.spawn(function() ok,r=K.go(to,opts or {portals=false});done=true end)
 local t0=now;while not done and now-t0<120 do now=now+.02
  if move then local tx,ty=at(move.target);local d=math.sqrt((tx-me.x)^2+(ty-me.y)^2);if d<=move.range then move.done,move.ok,move.r=true,true,{};move=nil else local s=math.min(d,.1);local nx,ny=me.x+(tx-me.x)/d*s,me.y+(ty-me.y)/d*s
   if BLOCKED and BLOCKED(nx,ny) then move.since=move.since or now;if now-move.since>6 then move.done,move.ok,move.r=true,false,"stuck";move=nil end else me.x,me.y=nx,ny;move.since=nil end end end
  if not took then for _,p in ipairs(PORT) do if (p.position.x-me.x)^2+(p.position.y-me.y)^2<TAKE^2 then took=p.name;arr=1;if move then move.done,move.ok,move.r=true,false,"interrupted";move=nil end end end end
  local due={};for i=#q,1,-1 do if q[i][2]<=now then due[#due+1]=table.remove(q,i) end end;for _,e in ipairs(due) do res(e[1]) end end
 local good=done and took==want and (want or ok);print(good and "pass" or "FAIL",name,"took",took,ok,r,string.format("%.1f s at %.1f %.1f",now-t0,me.x,me.y),table.concat(log,";"));if not good then BAD=true end end
local function clear() PORT,OBJ={},{} end
for _,gap in ipairs{3,4,2.8} do clear();for i=0,6 do O(10+i,"P"..i,"Portal",60+i*gap,60) end
 run("row "..gap.." along it",45,60.4,13,"P3");run("row "..gap.." from in front",70,40,13,"P3");run("row "..gap.." end on",60+3*gap,75,12,"P2");run("row "..gap.." slantwise",50,50,16,"P6") end
WALL=function(a,b) return (a.y>60.8 or b.y>60.8) end;run("row by a wall",45,60.4,13,"P3");WALL=nil
clear();O(1,"Alessia","Npc",60,60);O(2,"Hatchery","Portal",62.5,60);run("person behind a portal",85,60.3,1,nil);run("person before it",40,60,1,nil);run("by her place",85,60.2,pos(60,60),nil);O(1,"Alessia","Npc",60,60);run("walk of a journey",100,60.2,pos(60,60),nil,{})
clear();O(2,"Hatchery","Portal",60,60);run("the place is the portal's own",80,61,pos(60,60),nil);run("a portal on the way",40,60.2,pos(90,60),nil)
O(3,"Other","Portal",60,63.5);run("two on the way",40,61,pos(90,60.5),nil);run("starting beside one",61.8,60,pos(30,60.5),nil);clear();O(1,"N","Npc",60,60);run("none about",20,20,1,nil)
-- Stuck: a wall on one side of the way round a portal. The walk sticks, backs out, and the next goes the other way.
local function again(name,x,y,to,tries)
 me={x=x,y=y};took,arr,move,log,q=nil,0,nil,{},{};local done,ok,r=false;K.bad,K.trail={},{}
 task.spawn(function() for i=1,tries do ok,r=K.go(to,{portals=false,plain=(i>=3) or nil});if ok or took then break end;if r=="stuck" then K.unstick() end end;done=true end)
 local t0=now;while not done and now-t0<200 do now=now+.02
  if move then local tx,ty=at(move.target);local d=math.sqrt((tx-me.x)^2+(ty-me.y)^2);if d<=move.range then move.done,move.ok,move.r=true,true,{};move=nil else local s=math.min(d,.1);local nx,ny=me.x+(tx-me.x)/d*s,me.y+(ty-me.y)/d*s
   if BLOCKED and BLOCKED(nx,ny) then move.since=move.since or now;if now-move.since>6 then move.done,move.ok,move.r=true,false,"stuck";move=nil end else me.x,me.y=nx,ny;move.since=nil end end end
  if not took then for _,p in ipairs(PORT) do if (p.position.x-me.x)^2+(p.position.y-me.y)^2<TAKE^2 then took=p.name;arr=1;if move then move.done,move.ok,move.r=true,false,"interrupted";move=nil end end end end
  local due={};for i=#q,1,-1 do if q[i][2]<=now then due[#due+1]=table.remove(q,i) end end;for _,e in ipairs(due) do res(e[1]) end end
 local good=done and ok and not took;print(good and "pass" or "FAIL",name,"took",took,ok,r,string.format("%.1f s at %.1f %.1f",now-t0,me.x,me.y),table.concat(log,";"));if not good then BAD=true end end
for _,side in ipairs({1,-1}) do clear();O(2,"Hatchery","Portal",60,60);BLOCKED=function(x,y) return x>56 and x<64 and (y-60)*side>1.2 and (y-60)*side<8 end
 again("a wall on one side of the way round ("..(side>0 and "north" or "south")..")",40,60.2,pos(90,60),5) end;BLOCKED=nil
-- The Subway's row: the Graveyard portal with Path of the Blind 4.6 m beside it, and more about. Into the Graveyard
-- from each side, never Path of the Blind.
local function enter(name,x,y,id,want,place)
 me={x=x,y=y};took,arr,move,log,q=nil,0,nil,{},{};local done,ok,r=false;K.bad,K.trail={},{}
 task.spawn(function() if place then ok,r=K.go(place,{portals=false}) else ok,r=K.enter(id) end;done=true end)
 local t0=now;while not done and now-t0<120 do now=now+.02
  if move then local tx,ty=at(move.target);local d=math.sqrt((tx-me.x)^2+(ty-me.y)^2);if d<=move.range then move.done,move.ok,move.r=true,true,{};move=nil else local s=math.min(d,.1);local nx,ny=me.x+(tx-me.x)/d*s,me.y+(ty-me.y)/d*s
   if BLOCKED and BLOCKED(nx,ny) then move.since=move.since or now;if now-move.since>3 then move.done,move.ok,move.r=true,false,"stuck";move=nil end else me.x,me.y=nx,ny;move.since=nil end end end
  if not took then for _,p in ipairs(PORT) do if (p.position.x-me.x)^2+(p.position.y-me.y)^2<TAKE^2 then took=p.name;arr=1;if move then move.done,move.ok,move.r=true,false,"interrupted";move=nil end end end end
  local due={};for i=#q,1,-1 do if q[i][2]<=now then due[#due+1]=table.remove(q,i) end end;for _,e in ipairs(due) do res(e[1]) end end
 local good=done and took==want;print(good and "pass" or "FAIL",name,"took",took,ok,r,string.format("%.1f s at %.1f %.1f",now-t0,me.x,me.y),table.concat(log,";"));if not good then BAD=true end end
local function subway() clear();O(20,"Graveyard","Portal",64.5,40);O(21,"Path of the Blind","Portal",69.1,40);O(22,"Egg Orchard","Portal",73.3,40)
 O(23,"Insatiable Vault","Portal",69.4,33.2);O(24,"Legend of the Tusker King","Portal",73.3,33.1);O(25,"Candeth Keep Portal","Portal",57.1,37.1);O(26,"Ridge Citadel Portal","Portal",58.3,33) end
for _,s in ipairs({{"from the east, along the row",85,40.3},{"from the south",69,26},{"from the north",69,55},{"from the west",45,40},{"standing right by Path of the Blind",69.1,42.6}}) do
 subway();enter("into the Graveyard "..s[1],s[2],s[3],20,"Graveyard") end
subway();enter("walking to where the Graveyard portal stands (a place, not its id): up to it, past no other",85,40.3,nil,nil,pos(64.5,40))
-- The Subway as learned on Conquest (y + 120): two rows 7 m apart, the Graveyard west of Path of the Blind, and the
-- way in from the east between them. Walking to where the Graveyard portal stands takes no portal; going in takes
-- the Graveyard. Also with portals that take you from further off.
local function subway2() clear();O(30,"Graveyard","Portal",64.5,43.4);O(31,"Path of the Blind","Portal",69.1,43.4);O(32,"Egg Orchard","Portal",73.3,43.3)
 O(33,"Augmentation Realm","Portal",65.0,36.4);O(34,"Insatiable Vault","Portal",69.4,36.6);O(35,"Legend of the Tusker King","Portal",73.3,36.5);O(36,"Candeth Keep Portal","Portal",57.1,40.5);O(37,"Ridge Citadel Portal","Portal",58.3,36.4) end
for _,tk in ipairs({1.3,2.2}) do TAKE=tk
 subway2();enter("Subway: walking from the way in to where the Graveyard portal stands (takes "..tk.." m)",90,40,nil,nil,pos(64.5,43.4))
 subway2();enter("Subway: from the way in, into the Graveyard (takes "..tk.." m)",90,40,30,"Graveyard") end
TAKE=1.3
-- As the video showed it: the Mine corridor comes in from the east between the rows (walls either side), Egg Orchard
-- right by its mouth, and portals that take you from 2.6 m. A walk aimed past Egg Orchard is stopped before it, and
-- going into the Graveyard never takes another.
TAKE=2.6;BLOCKED=function(x,y) return x>76 and (y<38.6 or y>41.4) end
subway2();enter("Subway, out of the corridor: a walk aimed past Egg Orchard's edge isn't taken by it",95,40,nil,nil,pos(66,47.5))
subway2();enter("Subway, out of the corridor: into the Graveyard, no other portal",95,40,30,"Graveyard")
BLOCKED=nil;TAKE=1.3
-- Taken by the wrong portal from 3.8 m: that portal's reach is learned (kept for the world) and the way is marked.
K.reaches,K.bad={},{};K.trail={{x=10,y=10,z=0}};K.last_pos={x=13.8,y=10,z=0,when=os.clock()}
K.wrong({x=10,y=10,z=0},"Egg Orchard");local rr=K.reach_of({x=10.2,y=10})
local okr=rr>4 and rr<4.3 and #K.bad>=1 and K.reach_of({x=30,y=30})==2.6
print(okr and "pass" or "FAIL","a portal that took you from further off: its reach is learned and the way marked",rr);if not okr then BAD=true end
K.reaches,K.bad={},{}
-- Height: going up a ramp that passes over a portal on the floor below isn't "about to walk into it"; on its
-- floor, the same line is.
do local port={{x=10,y=10,z=0,reach=2.6,name="Abandoned Mine"}}
 local up=K.ahead({x=8,y=10.5,z=3.0},{x=7.5,y=10.5,z=2.6},port,nil)
 local flat=K.ahead({x=8,y=10.5,z=0},{x=7.5,y=10.5,z=0},port,nil)
 local down=K.ahead({x=8,y=10.5,z=1.4},{x=7.5,y=10.5,z=1.7},port,nil)
 local okh=up==nil and flat~=nil and down~=nil
 print(okh and "pass" or "FAIL","a ramp over a portal on the floor below passes it; on its floor, or coming down to it, it stops",tostring(up),tostring(flat),tostring(down));if not okh then BAD=true end end
-- A stuck spot steered clear of has its clock start again; one left alone 60 days is forgotten.
K.bad={{x=10,y=10,z=0,at=os.time()-50*86400},{x=50,y=50,z=0,at=os.time()-61*86400}}
local near=K.bad_near({x=10.5,y=10,z=0});local gone=K.bad_near({x=50,y=50,z=0})
local ok1=near and K.bad[1].at>=os.time()-5 and not gone
print(ok1 and "pass" or "FAIL","a stuck spot steered clear of is kept (its clock starts again); one left 60 days is forgotten");if not ok1 then BAD=true end
-- A walk to where a person stands (places.txt gives their very spot) stops beside them, to talk, rather than running
-- on into them; told to (to_spot), it goes to the spot itself.
do
 local ofind=game.world.find
 game.world.find=function(_,f) local o={};for _,x in pairs(OBJ) do o[#o+1]=x end;return o end
 clear();local npc=O(1,"Gem Collector","Npc",60,60);npc.distance=function(o) return math.sqrt((o.position.x-me.x)^2+(o.position.y-me.y)^2) end
 local function walk(opts,to) me={x=85,y=60.1};took,arr,move,log,q=nil,0,nil,{},{};local done,ok,r=false
  task.spawn(function() ok,r=K.go(to or pos(60,60),opts);done=true end)
  local t0=now;while not done and now-t0<60 do now=now+.02
   if move then local tx,ty=at(move.target);local d=math.sqrt((tx-me.x)^2+(ty-me.y)^2);if d<=move.range then move.done,move.ok,move.r=true,true,{};move=nil else local st=math.min(d,.1);me.x,me.y=me.x+(tx-me.x)/d*st,me.y+(ty-me.y)/d*st end end
   local due={};for i=#q,1,-1 do if q[i][2]<=now then due[#due+1]=table.remove(q,i) end end;for _,e in ipairs(due) do res(e[1]) end end
  return ok,math.sqrt((me.x-60)^2+(me.y-60)^2) end
 local ok1,d1=walk({portals=false})
 local good=ok1 and d1<=K.TALK+0.2 and d1>=1.2
 print(good and "pass" or "FAIL","a walk to a person's spot stops beside them",ok1,string.format("%.1f m from them",d1));if not good then BAD=true end
 local ok2,d2=walk({portals=false,to_spot=true})
 good=ok2 and d2<1
 print(good and "pass" or "FAIL","told to, it goes to the spot itself",ok2,string.format("%.1f m",d2));if not good then BAD=true end
 -- 29 Dec 23:51: Edric Thane, walked to by his id: run at.
 local ok3,d3=walk({portals=false},1);good=ok3 and d3<=K.TALK+0.2 and d3>=1.2
 print(good and "pass" or "FAIL","a walk to a person by his id stops beside him",ok3,string.format("%.1f m from him",d3));if not good then BAD=true end
 -- 31 Dec 07:11: Edric Thane again, pushed at for minutes: the game's own reading of the distance no use, or a class of
 -- its own; two of one name, the one it's to behind the other; and a walk nobody watches (dodged portals five times).
 OBJ[1].distance=function() return nil end;local ok4,d4=walk({portals=false},1);good=ok4 and d4<=K.TALK+0.4 and d4>=1.2
 print(good and "pass" or "FAIL","no distance from the game: still stops beside him",ok4,string.format("%.1f m",d4));if not good then BAD=true end
 OBJ[1].class="Misc";local ok5,d5=walk({portals=false},1);good=ok5 and d5<=K.TALK+0.4 and d5>=1.2
 print(good and "pass" or "FAIL","an odd class: still stops beside him",ok5,string.format("%.1f m",d5));if not good then BAD=true end
 OBJ[1].class="Npc";O(2,"Gem Collector","Npc",64,60);BLOCKED=function(x) return x<65 end;local ok6,d6=walk({portals=false},1);BLOCKED=nil;good=ok6 and d6>5
 print(good and "pass" or "FAIL","one of his name stands before him: stops beside that one",ok6,string.format("%.1f m from the other",d6));if not good then BAD=true end
 game.world.find=ofind
end
os.exit(BAD and 1 or 0)
