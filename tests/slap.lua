local src=io.open(arg[1] or "tank/engine.lua"):read("a");local c1=src:find("E.SLAP = {",1,true);local c2=src:find("local function tick()",c1,true);local CODE=src:sub(c1,c2-1)
local now=100;os.clock=function() return now end
local V={BBSlap=true,EnableCombat=true,EnableLooting=true,EnableNav=true};local S={get=function(k) return V[k] end,metres=function() return 0 end,share=function() return .5 end}
local ME={x=0,y=0};local MON={};local did,hp,CORPSE={},1,nil;local RANGE=20
local function O(id,n,x) local o={id=id,name=n,x=x};o.distance=function(s) return math.abs(s.x-ME.x) end;MON[#MON+1]=o;return o end
E={running=true,paused=false,profile={},can=function() return true end,follow_first=function() return false end,note=function(f,...) did[#did+1]=string.format(f,...) end,acx_gap=function(a,b) return math.abs(a.x-b.x) end,choose_target=function(r) for _,o in ipairs(MON) do if o:distance()<=r then return o end end end}
game={player=setmetatable({},{__index=function(_,k) return k=="position" and {cell=1,x=ME.x,y=0,z=0} or nil end}),world={get=function(_,id) for _,o in ipairs(MON) do if o.id==id then return o end end end}}
__acx={ipairs=ipairs,sleep=function(ms) now=now+ms/1000 end,find=function(f) local o={};for _,x in ipairs(MON) do if x:distance()<=f.within then o[#o+1]=x end end return o end}
local ghosts,dead_ids,IGN={},{},{};local function is_ignored(id) return IGN[id] end;local monsters={match=function(o) return {priority=o.pri} end}
local function engage_distance() return RANGE end;local function in_portal_space() return false end;local function share() return hp end;local function can_heal() return true end;local function pack_full() return false end;local function set_state(s) did[#did+1]=s end
local function next_corpse() return CORPSE end;local function loot_step() did[#did+1]="loot";CORPSE=nil end
local function kill(id) for i,o in ipairs(MON) do if o.id==id then table.remove(MON,i) end end end
local function fight_step(o) now=now+1;if o:distance()>RANGE-1 then did[#did+1]="run";ME.x=ME.x+(o.x>ME.x and 10 or -10) else did[#did+1]="kill "..o.name;kill(o.id);CORPSE=o end end
local function route_walk(p,there,stop) while not there() do if stop() then return false,"stopped" end;ME.x=ME.x+(p.x>ME.x and 1 or -1);now=now+.2 end return true end
do local env=setmetatable({MELEE=2},{__index=_G});for i=1,200 do local n,v=debug.getlocal(1,i);if not n then break end;env[n]=v end;E.attack_reach=function() return RANGE end;assert(load(CODE,"slap","t",env))() end
local nm=E.slap_name;assert(nm("Drudge Stalker nicks your upper arm for 12 points of Piercing damage!\n")=="Drudge Stalker");assert(nm("Critical hit! Overpower! Tusker Guard mangles your chest for 1 point of Slashing damage!")=="Tusker Guard");assert(nm("You evaded Hell Bovine Archer!")=="Hell Bovine Archer");assert(nm("Virindi Master withers you for 1,204 points with Nether Bolt VI.")=="Virindi Master");assert(nm("You resist the spell cast by K'nath the Mage")=="K'nath the Mage");assert(nm("You slash Drudge for 12 points of Slashing damage!")==nil);assert(nm("Bob says, hello your friend")==nil)
local function run(n) local k=0;while k<n and E.slap_step() do k=k+1 end return k end
local function log() local s=table.concat(did,"|");did={};return s end
-- an archer 60 m off: run down, killed, looted, and back
local a=O(1,"Archer",60);E.slap_heard("You evaded Archer!","speech");assert(E.slap==nil,"speech is nothing");E.slap_heard("You evaded Archer!","combat_enemy");assert(E.slap and E.slap.id==1);run(60);local s=log();assert(s:find("run|run") and s:find("kill Archer") and s:find("loot") and s:find("Running back"),s);assert(math.abs(ME.x)<=3 and E.slap_home==nil and E.slap==nil,"back at "..ME.x)
-- one of the name in range: nothing
O(2,"Archer",15);O(3,"Archer",50);now=now+5;E.slap_heard("You evaded Archer!","combat_enemy");assert(E.slap==nil,"one in range is fought as ever");MON={}
-- off, not running, left alone
O(4,"Mage",50);V.BBSlap=false;now=now+5;E.slap_heard("You evaded Mage!","combat_enemy");assert(not E.slap);V.BBSlap=true;MON[1].pri=-1;now=now+5;E.slap_heard("You evaded Mage!","combat_enemy");assert(not E.slap);MON[1].pri=1;MON[1].x=130;now=now+5;E.slap_heard("You evaded Mage!","combat_enemy");assert(not E.slap,"too far")
-- something at hand comes first
MON[1].x=50;ME.x=0;now=now+5;E.slap_heard("Mage blasts you for 30 points with Lightning Bolt.","magic");assert(E.slap);O(5,"Rat",3);E.slap_step();assert(log():find("kill Rat"));CORPSE=nil;run(60);assert(log():find("kill Mage") and math.abs(ME.x)<=3)
-- one that can't be reached is left, and the character goes back
ME.x=0;MON={};O(6,"Ledge",60);now=now+5;E.slap_heard("You evaded Ledge!","combat_enemy");E.slap_step();E.slap_step();IGN[6]=true;run(60);s=log();assert(not s:find("kill") and s:find("Running back") and math.abs(ME.x)<=3 and E.slap_home==nil,s)
-- one that flees is not chased for ever
ME.x=0;IGN={};MON={};local f=O(7,"Runner",60);now=now+5;E.slap_heard("You evaded Runner!","combat_enemy");for k=1,200 do f.x=ME.x+60;if not E.slap_step() then break end end;assert(E.slap==nil and math.abs(ME.x)<=3,"left off; at "..ME.x)
-- hurt: the run stops
hp=.2;assert(E.slap_stop());hp=1;MON={};assert(not E.slap_stop());V.BBSlap=true;MON={};O(8,"X",60);now=now+5;E.slap_heard("You evaded X!","combat_enemy");E.slap_step();V.BBSlap=false;assert(not E.slap_step() and E.slap_home==nil,"switched off midway");print("slap ok")
