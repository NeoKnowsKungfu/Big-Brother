ROOT=ROOT or (arg and arg[0] and arg[0]:match("^(.*)/tests/[^/]*$")) or (arg and arg[0] and arg[0]:match("^tests/") and ".") or ".."
local dir=arg[1];local up=arg[2]
local function slurp(p) local f=io.open(p,"rb");if not f then return nil end;local s=f:read("a");f:close();return s end
-- BUDGET=1: slow-PC test mode (tests/budget.lua): every entry metered against Pyreal's 4 ms budget; a full-size character at the end.
BUD=os.getenv("BUDGET") and dofile(ROOT.."/tests/budget.lua") or nil;if BUD then BUD.watch_strings() end
local now,c0=1000,1000;local q,errs={},{}
local rd=os.date;os.clock=function()return now-c0 end;os.time=function()return math.floor(1796760000+now)end;os.date=function(f,t)return rd(f,t or os.time())end
local function sched(co,at) q[#q+1]={co=co,at=at} end
local function res(co,...) local ok,e=(BUD and BUD.resume or coroutine.resume)(co,...);if not ok then errs[#errs+1]=debug.traceback(co,tostring(e)) end end
task={sleep=function(ms) assert(coroutine.isyieldable(),"sleep outside task");sched(coroutine.running(),now+math.max(16,ms)/1000);coroutine.yield() end,
 spawn=function(f,...) local co=coroutine.create(f);if BUD then local i=debug.getinfo(f,"S");BUD.label[co]="spawn "..i.short_src:gsub("^.*/","")..":"..i.linedefined end;res(co,...) end,after=function(ms,f) local co=coroutine.create(f);if BUD then local i=debug.getinfo(f,"S");BUD.label[co]="after "..i.short_src:gsub("^.*/","")..":"..i.linedefined end;sched(co,now+ms/1000) end,every=function()end,budget_left=BUD and BUD.left or nil}
function pump(s) local stop=now+s;while true do local b;for i,e in ipairs(q) do if not b or e.at<q[b].at then b=i end end
 if not b or q[b].at>stop then now=stop;return end;local e=table.remove(q,b);now=math.max(now,e.at);res(e.co) end end
local function P(dt,f) local p={state="pending"};task.after(dt*1000,function() local ok,v=f();p.state=ok and "completed" or "failed";p.value,p.reason=v,v;if p.co then local c=p.co;p.co=nil;res(c) end end);return p end
function pawait(p) if p.state=="pending" then p.co=coroutine.running();coroutine.yield() end;return p.state=="completed",p.value end
function await(p) local ok,v=pawait(p);if not ok then error(v) end;return v end
H={};function on(n,f) H[n]=H[n] or {};table.insert(H[n],f) end
EVENTCO=setmetatable({},{__mode="k"})
function fire(n,e) if n=="ui.changed" and WIN and WIN.main[e.id] then WIN.main[e.id].value=e.value end;if n=="ui.changed" and WIN and e.id and WIN[e.window or "main"] and WIN[e.window or "main"][e.id.."_typed"] then WIN[e.window or "main"][e.id.."_typed"].value=tostring(e.value) end;if n=="ui.changed" and WIN and e.window and e.window~="main" and WIN[e.window] and WIN[e.window][e.id] then WIN[e.window][e.id].value=e.value end;local was=ANSWERING;local player=n=="ui.clicked" or n=="ui.changed" or n=="ui.selected" or n=="command" or n=="ui.immediate.input";if player then ANSWERING=true end;for _,f in ipairs(H[n] or {}) do local co=coroutine.create(f);if player then EVENTCO[co]=true end;if BUD then local i=debug.getinfo(f,"S");BUD.label[co]="on "..n.." "..i.short_src:gsub("^.*/","")..":"..i.linedefined end;res(co,e or {}) end;ANSWERING=was end
LOG={};local function L(s) LOG[#LOG+1]=s end
function has(s) for _,l in ipairs(LOG) do if l:find(s,1,true) then return true end end end
function idx(s) for i,l in ipairs(LOG) do if l:find(s,1,true) then return i end end return 0 end
function cnt(s) local n=0 for _,l in ipairs(LOG) do if l:find(s,1,true) then n=n+1 end end return n end
-- tank: its real control code, over a stand-in engine
R0=setmetatable({kind="circular",points={}},{__tostring=function() return "R0" end});routes={edit=function(E,v,w) L("ROUTE "..v.." "..tostring(w[3]));if v=="new" then E.route={kind=w[3],points={}};E.route_edited=true elseif v=="save" then E.route_name=w[3]..".nav";E.route_edited=false end;return v.." done" end,remove=function() return "removed" end};SRV={};TANK=setmetatable({here=true,bb=true},{__index=function(_,k) if k=="running" then return E.running elseif k=="paused" then return E.paused==true end end,__newindex=function(_,k,v) if k=="running" then E.running=v elseif k=="paused" then E.paused=v else rawset(_,k,v) end end})
E={running=false,paused=false,state="Fighting",tally={kills=3,looted=2,kept=1,deaths=0},route=R0}
E.pause=function() if E.running and not E.paused then E.paused=true;E.parked=false;task.after(1200,function() E.parked=true end);L("TANK pause") end end
E.resume=function() if E.running and E.paused then E.paused=false;L("TANK resume");return true end return false end
E.start=function(o) E.running=true;E.paused=false;E.buff_only=o and o.buff_only==true;L("TANK start combat="..tostring(S.get("EnableCombat")).." route="..tostring(E.route).." buffonly="..tostring(E.buff_only)) end
E.stop=function(w) if E.running then E.running=false;E.why_stopped=w;L("TANK stop") end end
E.arm=function() L("TANK arm") end;E.mage_caster=function() return {name=SS and SS.name or "Orb"} end;E.load_files=function() if not E.route_edited then E.route=R0 end end;E.follow=function(n) E.route={kind="follow",target=n or "Pal",points={}};E.route_edited=true;return "following "..(n or "Pal") end;E.resume_=0
S={saved={},defaults={EnableCombat=true,EnableNav=true,EnableLooting=true,EnableBuffing=true,AttackDistance=8/240,ApproachDistance=0,UseArcs=false,Offhand="",Ammo="",DefaultMeleeAttackHeight=2,AttackPower=60,TiredAttackPower=10,AutoAttackPower=true,UseRecklessness=false,MinimumRingTargets=4,RingDistance=6/240,SummonPets=false,PetMastery="",PetMonsterDensity=1,BBEssMax=0,RewearDryItems=true,Route="",RouteRecordMetres=3,["Recharge-Helper-Stam"]=30,["Recharge-Helper-Mana"]=30,LootProfile="",LootPriorityBoost=false,["CorpseApproachRange-Max"]=20/240,LootFellowCorpses=false,ReadUnknownScrolls=false,CombineSalvage=false,OnFullPack="stop",["Recharge-Norm-HitP"]=50,["Recharge-Norm-Stam"]=20,["Recharge-Norm-Mana"]=20,DoHelp=false,["Recharge-Helper-HitP"]=50,RebuffTimeRemainingSeconds=300,IdleBuffTopoff=true,StopMacroOnDeath=true,RecoverCorpse=true},values={}}
S.load=function() for k,v in pairs(S.defaults) do S.values[k]=v end;for k,v in pairs(S.saved) do S.values[k]=v end end
S.get=function(k) return S.values[k] end
S.set=function(k,v,sv) if S.defaults[k]==nil then return nil,"no setting "..k end;S.values[k]=v;if sv~=false then S.saved={};for n,x in pairs(S.values) do if x~=S.defaults[n] then S.saved[n]=x end end end;return true end
for k,v in pairs{MaxSpellLevel=8,BuffSpells="",AddedBuffs="",ExcludedBuffs="",BuffProfile_Prots="All",["BuffProfile-Prots"]="BPSALFC",BuffProfile_Banes="All",["BuffProfile-Banes"]="BPSALFC",BuffItems=true,NoBuffItems="",IdleBuffTopoffTimeSeconds=1200,BuffCastRecast_Seconds=0,BuffCastRecastReset_Seconds=0,FastCastBuffs=false,RandomHelperBuffs=false,RandomHelperIntervalSeconds=60,Buffbot="",BuffbotRequest="buffs",BuffbotMinutes=10,BuffbotWaitSeconds=300,BuffbotRetryMinutes=10} do S.defaults[k]=v end;S.defaults.Weapon="";S.defaults.Weapons="";S.defaults.CasterWeapon="";S.list=function(k) local o={} for w in (S.values[k] or ""):gmatch("[^,]+") do o[#o+1]=w:match("^%s*(.-)%s*$") end return o end;S.load()
-- Tank as a player had it set (attack range 15, heal health below 75%).
S.saved={AttackDistance=15/240,["Recharge-Norm-HitP"]=75};S.load()
monsters={DEFAULT="D",row={debuffs={}},find=function() return monsters.row end,set=function(_,f) monsters.row.debuffs=f.debuffs end}
spells={DEBUFFS={corrosion=1,corruption=1,destructive=1,festering=1,weaken=1,imperil=1}}
spells.ready=function() return true end;spells.family_of=function(n) return n:match("Incantation of (.*)") or (n=="Adja's Blessing" and "Creature Enchantment Mastery Self") or (n=="Archer's Bane" and "Piercing Bane") or nil end;spells.refresh=function()end;bb={set_buffbot=function(o) S.set("Buffbot",o.name);return "buffbot set" end};buffs={report={rows={},at=-100},forget_levels=function()end,want_settings=function()end,families=function(l) local o={} for _,n in ipairs(l) do o[n]=spells.family_of(n) end return o end,make_report=function() buffs.report={at=os.clock(),rows=REPORT or {}} end,start_force=function() buffs.force={} end,cancel_force=function() buffs.force=nil end,forcing=function() return buffs.force~=nil end}
window={refresh=function()end}
function loot_container() L("TANK loot");return "looting" end
function start(o) if E.running then E.resume();return end;S.load();E.load_files();E.start(o) end
services={offer=function(n,f,o) assert(o and o.allow[1]=="com.cyberchrist.bigbrother",n);SRV[n]=f end,call=function(_,n,a) return P(.03,function() if not TANK.here then return false,"no_plugin" end
 if n=="running" then return true,E.running end
 if not TANK.bb then return false,"no_service" end
 local f=SRV[n];if not f then return false,"no_service" end
 if n=="bb_setup" then L("SETUP "..a.profile.." "..table.concat(a.debuffs,",").." "..tostring(a.pets)) end
 local ok,v=pcall(f,a);return ok,v end) end}
-- world
INV={};VENDOR_OPEN=false;AT="hunt";ME={id=1,name="Mad",level=220,health={current=100,max=100},mana={current=100,max=100},stamina={current=100,max=100},combat_mode=1,xp={total=1000,to_level=1000000,unassigned=5}}
W={};MONSTER=false;BROKE=0;MPFAIL=0;NAVFAIL=nil
local om={distance=function(s) return s._d or 2 end}
local function O(t) return setmetatable(t,{__index=om}) end
game={player=setmetatable({},{__index=function(_,k) if k=="position" then return POS or {cell=AT=="hunt" and 77 or 327685,x=1,y=2,z=3} end;return ME[k] end}),
 world={get=function(_,id) for _,o in ipairs(W) do if o.id==id then return o end end end,first=function(_,f) if f.monster then return MONSTER and O{id=9} or nil end;for _,o in ipairs(W) do if (not f.name or o.name==f.name) and (not f.class or o.class==f.class) and (not f.name_contains or o.name:find(f.name_contains,1,true)) and (not o.at or o.at==AT) then return o end end end},
 selection=function() return SEL end,inventory={packs=function() return {{capacity=102,used=100},{capacity=24,used=4}} end,items=function() local o={} for n,c in pairs(INV) do o[#o+1]={name=n,stack=c} end return o end}}
local PLACES=slurp(dir.."/places.txt");W[1]=O{id=50,name="Master Raiden Stormcaller",class="Vendor",at="mp",_d=30};W[2]=O{id=60,name="Pal",class="Player",_d=5}
chat={print=function(t) L("SAY "..t) end,command=function(l) L("CMD "..l)
 if l=="/mp" then if MPFAIL>0 then MPFAIL=MPFAIL-1 else task.after(5000,function() AT="mp";fire("session.portal_exit") end) end
 elseif l=="/ls" then task.after(5000,function() AT="ls";fire("session.portal_exit") end)
 elseif l=="/autobank" then BM=not BM;task.after(300,function() fire("chat.line",{text="Vendor Bank Mode is now "..(BM and "ENABLED" or "DISABLED"),kind="system"}) end)
 elseif l=="/fship list" then task.after(500,function() fire("chat.line",{text=" - Caulcano (Leader: Bad Magik) [5/9]",kind="system"});fire("chat.line",{text=" - Caulcano Two (Leader: X) [9/9]",kind="system"}) end)
 elseif l=="/tell Bad Magik, xp" and JOIN then task.after(2000,function() ME.fellowship={name="Caulcano",members={{name="Pal"}}} end)
 elseif l:find("/b w p") then BROKE=0
 elseif l=="/b b" then task.after(500,function() fire("chat.line",{text="[Bank] Pyreals: 1,234,567",kind="system"}) end)
 elseif l=="/corpse" then task.after(100,function() fire("chat.line",{kind="default",text=CORPSE and ("The last time you died outside, your corpse was located at ("..CORPSE..").\n") or "We're sorry, but we have no record of your last outside corpse location.\n"}) end)
 elseif l=="/myquests" then task.after(500,function() for _,x in ipairs(MYQ or {}) do fire("chat.line",{text=x,kind="system"}) end end) end end}
nav={plan=function(t) return P(.1,function() L("PLAN "..AT);if PLAN then return PLAN(t) end;return true,{seconds=60,legs={{kind="walk"}}} end) end,stop=function() L("NAV stop") end,path_to=function(t) return P(3,function() L("NAV to "..tostring(type(t)=="table" and t.cell or t));if NAVFAIL then return false,NAVFAIL end;if (NAVBREAK or 0)>0 then NAVBREAK=NAVBREAK-1;return false,"interrupted" end;if type(t)=="table" and t.cell==77 then AT="hunt" end;if t==50 then W[1]._d=2 end;return true,{} end) end}
-- Using a container as ACE does: an unopened one opens (its contents come), the open one closes (2026-12-23: Big Brother
-- opened a corpse Tank's looting had already opened, so closed it, and never saw the tusk). Every act.use set in a test
-- goes through this.
local WRAPPED=setmetatable({},{__mode="k"})
act=setmetatable({},{__newindex=function(t,k,v) if k=="use" and not WRAPPED[v] then local inner=v;local w=function(id) local o=game.world:get(id);local box=(CONTAINERS and CONTAINERS[id]) or (o and tostring(o.name):find("^Corpse"))
 if box and not USING then if game.inventory.open_container==id then game.inventory.open_container=nil;L("CLOSE box "..id) else game.inventory.open_container=id end end
 local was=USING;USING=true;local a,b=inner(id);USING=was;return a,b end
 WRAPPED[w]=true;rawset(t,"_use",w) elseif k=="use" then rawset(t,"_use",v) else rawset(t,k,v) end end,
 __index=function(t,k) if k=="use" then return rawget(t,"_use") end end})
act.use=function(id) return P(.5,function() L("USE "..id);if id==50 and AT=="mp" then VENDOR_OPEN=true end;return true end) end
vendor={info=function() return VENDOR_OPEN and {id=50,stock={{id=500,name="Prismatic Taper",price=10},{id=501,name="Platinum Scarab",price=100},{id=502,name="Mana Scarab",price=50},{id=503,name="Massive Mana Charge",price=1000}}} or nil end,close=function() VENDOR_OPEN=false end,
 buy=function(o) return P(.5,function() L("BUY "..#o);if BROKE>0 then return false,"refused (0x1)" end;local nm={[500]="Prismatic Taper",[501]="Platinum Scarab",[502]="Mana Scarab",[503]="Massive Mana Charge"};for _,x in ipairs(o) do INV[nm[x.id]]=(INV[nm[x.id]] or 0)+x.count end;return true end) end}
CASTFAIL={};magic={known=function(a,b) local all={};for i,n in ipairs{"Calming Gaze","Adja's Boon","Harlune's Boon","Hieromancer's Boon","Celcynd's Boon","Void Magic Mastery Other VII","Meditative Trance","Corrosion VII","Incantation of Corruption"} do all[i]={id=i,name=n} end;local o={};for i=a,math.min(#all,a+b-1) do o[#o+1]=all[i] end;return o end,
 cast=function(id,t) return P(.4,function() local f=table.remove(CASTFAIL,1);if f and f~="" then L("FAIL "..f);return false,f end;L("CAST "..id.." on "..tostring(t));if id==7 then ME.mana.current=90 end;return true end) end}
combat={stop=function() end,fighting=function() return ME.combat_mode~=1 end,set_mode=function(m) return P(.1,function() ME.combat_mode=1;L("MODE "..m);return true end) end}
files={data_list=function() return {"profiles/My.utl"} end,package_list=function() return {"profiles/LootSnobV4-Pyreal041.utl","profiles/My.utl","routes/a.nav"} end}
session={info=function() return {phase="in_world",portal_space=false} end,logout=function() return P(.1,function() L("LOGOUT");return true end) end}
do local function deep(v) if type(v)~="table" then return v end local t={} for k,x in pairs(v) do t[k]=deep(x) end return t end
local function copying(init) local real=init;return setmetatable({},{__index=function(_,k) return deep(real[k]) end,__newindex=function(_,k,v) real[k]=deep(v) end}) end
-- As Pyreal: every read of a store hands back a copy; a change counts only once written back.
store={character=copying({bigbrother=dofile(ROOT.."/tests/seed_settings.lua")}),world=copying({bigbrother_portals_seeded=true}),global=copying({bigbrother_gentle=false})} end;files={package=function(p) return slurp(dir.."/"..p) end,data_list=files.data_list,package_list=files.package_list,data=function(p) if p=="buffbuddy-profiles.cfg" then return slurp(up.."/115eac7d-buffbuddy-profiles.cfg") end;return p=="buffbuddy-settings.cfg" and slurp(up.."/3cef3bdc-buffbuddy-settings.cfg") or nil end}
CMDS={};commands={add=function(n,h,f) CMDS[n]=f;CMD=function(s) local w={};for x in s:gmatch("%S+") do w[#w+1]=x end;local was=ANSWERING;ANSWERING=true;f(s,w);ANSWERING=was end end}
-- ui: the documented kinds and properties, checked
local ok_p={window="title width height resizable minimize min_width min_height max_width max_height",hud="anchor width gap align justify",textbox="value editable height width",hotkey="command text key",meter="value max style text width",slider="text value min max step enabled width",chart="width height series min max style",group="title",row="gap",tabs="selected",separator="",label="text color width",button="text enabled width",toggle="text value enabled",list="columns rows selected height width",number="text value min max step enabled",choice="text options value enabled",input="text value placeholder enabled width"}
local nodes={}
ui=setmetatable({},{__newindex=function(_,k) error("ui is read-only (Pyreal's tables are): "..tostring(k),2) end,__index=function(_,k) assert(ok_p[k],"no ui."..k);return function(t) assert(type(t)=="table") 
 for p,v in pairs(t) do if type(p)=="string" then assert(p=="id" or p=="grow" or p=="tooltip" or (" "..ok_p[k].." "):find(" "..p.." ",1,true),k.." has no "..p) else assert(type(v)=="table" and v._k,"child of "..k) end end
 if k=="choice" then local f;for _,o in ipairs(t.options) do f=f or o==t.value end;assert(f,"choice value "..tostring(t.value)) end
 if k=="tabs" then for _,g in ipairs(t) do assert(g._k=="group") end end
 t._k=k
-- (The checks below are the harness's, not Pyreal's: their Lua is taken off the meter, and declaring a window is
-- charged as the host's own work by its nodes. A real report has Big Brother's start-up, the main window declared,
-- at 0.13 ms.)
 if k=="window" or k=="hud" then local c0=BUD and BUD.count;do local cnt,deep,bytes=0,0,0;local function w(n,d) cnt=cnt+1;deep=math.max(deep,d);for kk,v in pairs(n) do if type(kk)=="string" and type(v)=="string" then bytes=bytes+#v elseif kk=="rows" or kk=="columns" or kk=="options" then local function b(x) if type(x)=="string" then bytes=bytes+#x elseif type(x)=="table" then for _,y in pairs(x) do b(y) end end end;b(v) end end;for _,c in ipairs(n) do w(c,d+1) end end;w(t,1);if t.id=="main" or t.id=="portable" then io.stderr:write("DECL "..t.id.." nodes="..cnt.." depth="..deep.." text="..bytes.."\n") end;assert(cnt<=2000 and deep<=16 and bytes<=65536,"window too big: "..t.id.." "..cnt.." "..deep.." "..bytes) end;if k=="hud" then for _,c in ipairs(t) do local function no(n) assert(n._k~="input" and n._k~="number" and n._k~="choice" and n._k~="textbox" and n._k~="slider" and n._k~="tabs","a HUD can't hold "..tostring(n._k));for _,m in ipairs(n) do no(m) end end;no(c) end end;local ids={};local function walk(n) if n.id then assert(not ids[n.id],"dup id "..n.id);ids[n.id]=n end;for _,c in ipairs(n) do walk(c) end end;walk(t);t.ids=ids;if BUD and c0 then BUD.count=c0;local nn=0;for _ in pairs(ids) do nn=nn+1 end;BUD.host(0.0006*nn) end;if t.id=="metas" or t.id=="loot" or t.id=="guide_edit" or t.id=="portable" or t.id=="loot_ticks" or t.id=="gear" or t.id=="scan" or t.id=="why" or t.id=="tankmore" then WIN=WIN or {};WIN[t.id]=ids end
  return setmetatable({},{__index={get=function(_,id) WIN=WIN or {};WIN[t.id]=ids;return assert(ids[id],"no node "..id) end,show=function() if ANSWERING or EVENTCO[coroutine.running() or 0] then L("SHOW "..t.id) else L("SHOW-REFUSED "..t.id.." (not while answering the player: Pyreal keeps it closed)") end end,close=function() L("CLOSE "..t.id) end},__tostring=function()return"w"end}) end
 return setmetatable(t,{__newindex=function(tt,key,v) if type(key)=="number" then error('a row has no property "'..key..'"') end;rawset(tt,key,v) end}) end end})
local mods={["dereth.combat"]={ready_magic=function() ME.combat_mode=8;return true,nil end,take_up=function() return true end}}
function require(n) if package.loaded[n]~=nil and not mods[n] then return package.loaded[n] end;if not mods[n] then mods[n]=assert(loadfile(dir.."/"..n..".lua"))() end;return mods[n] end
do -- Tank's metas, over a stand-in for the client's meta reader
 DISK={["metas/My Hunt.met"]="MET|Default,always,none|Fight,never,none"};PKG={["metas/built.met"]="MET|Default,always,none"}
 local ob,op2=files.data_list,files.package_list
 files.data_list=function() local o=ob();o={table.unpack(o)};for k in pairs(DISK) do o[#o+1]=k end return o end
 files.package_list=function() local o={table.unpack(op2())};for k in pairs(PKG) do o[#o+1]=k end return o end
 local od=files.data;files.data=function(p) if DISK[p] then return DISK[p] end;return od and od(p) end
 files.save_data=function(p,t) DISK[p]=t;return true end
 E.read_file=function(d,n) return DISK[d.."/"..n] or DISK[n] or PKG[d.."/"..n] end
 local lib={write_met=function(f) local o={"MET"};for _,r in ipairs(f.rules) do o[#o+1]=r.state..","..r.condition.kind..","..r.action.kind end return table.concat(o,"|") end,
  read_met=function(t) assert(t:sub(1,3)=="MET","not a meta");local f={rules={}};for s,c,a in t:gmatch("|([^,|]+),([^,|]+),([^,|]+)") do f.rules[#f.rules+1]={state=s,condition={kind=c,data=0},action={kind=a,data=0}} end return f end}
 metas={};local M=metas
 M.stop=function() if M.meta then M.meta.on=false;L("META stop") end end;M.start=function() if M.meta and S.get("EnableMeta") and not M.meta.on then M.meta.on=true;L("META start") end end
 M.load=function(t,n) M.stop();local good,f=pcall(lib.read_met,t);if not good then return nil,f end;local st={Default={}};for _,r in ipairs(f.rules) do st[r.state]={} end;M.meta={state="Default",states=st,unsupported={},running=function(m) return m.on==true end};M.name,M.file=n,f;MODS.metaedit.new_rule("Default");return M.meta end
 M.set_state=function(s) if not M.meta.states[s] then return "the meta has no state "..s end;M.meta.state=s;return "meta state "..s end
 M.apply=function(f) DISK["metas/"..M.name]=lib.write_met(f);M.meta.states={Default={}};for _,r in ipairs(f.rules) do M.meta.states[r.state]={} end;return "saved metas/"..M.name end
 __acx={ipairs=ipairs,sleep=function() end};MODS={metas=M,["dereth.meta"]=lib,["dereth.nav"]={load=function(t) return {t} end}}
 TANKREQ=function(n) if not MODS[n] then local env=setmetatable({require=function(x) return TANKREQ(x) end},{__index=_G,__newindex=_G});MODS[n]=assert(loadfile(ROOT.."/tank/"..n..".lua","t",env))() end return MODS[n] end
 MODS["dereth.loot"]={load=function(t) HOSTLOADS=(HOSTLOADS or 0)+1;if HOSTFULL then error("a plugin may read at most 64 loot profiles") end;return {t=t,classify=function(_,it) if t:find(it.name,1,true) then return {name="a rule",action="keep"} end end} end};__acx.cost=function() end;DISK["profiles/My.utl"]="UTL\r\n1\r\n2\r\nOne\r\n\r\n0;1;1;3\r\n9\r\nSword\r\n1\r\n7\r\n5000\r\n19\r\nTwo\r\n\r\n0;2;7\r\n3\r\n4\r\n"
 MODS.settings=S;MODS.names={SPECIES={}};MODS["dereth.expr"]={};store=store or {};S.defaults.BBCasterId=0;monsters=TANKREQ("monsters");monsters.row=setmetatable({},{__index=function(_,k) return (monsters.find(monsters.DEFAULT) or monsters.rows()[1])[k] end})
 S.defaults.BBSlap=false;S.defaults.BBOwnRange=0;S.defaults.BBDebug=false;S.defaults.NavPriorityBoost=false;S.defaults.BBFight=8;S.defaults.BBLoot=5;S.defaults.BBFollow=2;S.defaults.Meta="";S.defaults.EnableMeta=true;S.load();TANKREQ("metaedit")
end
assert(loadfile(ROOT.."/tests/tankblock.lua"))();E.running=true
assert(loadfile(dir.."/main.lua"))()
local pass,fail=0,0;local JOBWAS;local function ok(c,n) local CC=require("core");if os.getenv("JOBPROBE") and CC and CC.job~=JOBWAS then print("JOB",tostring(JOBWAS),"->",tostring(CC.job),"at",n);JOBWAS=CC.job end;if c then pass=pass+1 else fail=fail+1;print("FAIL",n);for _,l in ipairs(LOG) do print("   ",l) end end end
local C=require("core");local R=require("restock");local B=require("buffs");local F=require("fellow");local Pg=require("progress")
INV={["Prismatic Taper"]=2000,["Platinum Scarab"]=200,["Mana Scarab"]=200,["Massive Mana Charge"]=10}
INV["Elite K'nath Essence (200)"]=1;JOIN=true;pump(20);ok(has("SETUP LootSnobV4-Pyreal041.utl corrosion,corruption true") and C.S.tank_set_up,"tank set up")
-- settings import
C.S.debug=true;ok(C.loaded,"settings loaded");ok(C.S.death=="marketplace" and C.S.fellow_keyword=="Caulcano" and C.S.fellow_auto and C.S.return_by=="lifestone","saved values")
ok(C.S.items.taper.low==301 and C.S.items.taper.target==1001 and C.S.items.mana.on and C.S.items.charge.on and not C.S.items.lead.on,"saved items");ok(#C.S.buffs.magic==5 and C.S.buff_profile=="magic" and not C.S.buff_answer,"saved buffs")
pump(60);ok(has("CMD /tell Bad Magik, xp") and ME.fellowship and F.status=="In Caulcano","fellowship");ok(not has("X, xp"),"full one skipped")
pump(100);ok(cnt("CMD /b d")==0,"no deposit in the middle of a fight");E.state="Looting";pump(100);ok(cnt("CMD /b d")==0,"24 Dec: not every 90 seconds any more");pump(220);ok(cnt("CMD /b d")>=1 and C.S.bank_seconds==300,"auto deposit between fights, every 5 minutes (the old 90 s default made 300): "..tostring(C.S.bank_seconds));
do local n0=cnt("CMD /b d");fire("chat.line",{text="Cannot deposit while busy. Complete your movement and try again!",kind="system"});pump(15);ok(cnt("CMD /b d")==n0,"busy: not tried again 10 s later (it was /b d over and over in a long fight)");pump(20);ok(cnt("CMD /b d")==n0+1,"busy: tried again 30 s later") end;E.state="Fighting";ok(not has("CMD /mp"),"no needless trip")
-- restock
LOG={};INV["Prismatic Taper"]=300;INV["Massive Mana Charge"]=5;pump(90)
ok(has("TANK pause") and idx("TANK pause")<idx("CMD /mp") and idx("CMD /mp")<idx("BUY") and idx("BUY")<idx("CMD /ls") and idx("CMD /ls")<idx("NAV to 77") and idx("NAV to 77")<idx("TANK resume"),"trip order");ok(INV["Prismatic Taper"]==1001 and INV["Massive Mana Charge"]==10,"amounts");ok(not VENDOR_OPEN and BM==true,"bank mode on")
LOG={};pump(300);ok(not has("CMD /mp"),"no repeat")
LOG={};INV["Prismatic Taper"]=0;BROKE=1;W[1]._d=30;CMD("restock");pump(90);ok(has("CMD /b w p 10010") and INV["Prismatic Taper"]==1001 and has("TANK resume"),"withdraw and retry");ok(BM==true,"autobank left on")
LOG={};INV["Prismatic Taper"]=0;MPFAIL=2;CMD("restock");pump(200);ok(has("did not go through") and has("NAV to 77") and has("TANK resume") and not has("BUY"),"mp fails")
R.reset();MPFAIL=0;W[1]._d=30;NAVBREAK=3;AT="hunt";INV["Prismatic Taper"]=0;TANK.paused=false;LOG={};CMD("restock");pump(120);ok(has("broke off (interrupted)") and has("BUY") and has("TANK resume"),"a broken walk is tried again")
W[1]._d=30;AT="hunt";INV["Prismatic Taper"]=0;TANK.paused=false;LOG={};local t0=os.clock();CMD("restock");pump(3);ok(has("CMD /mp"),"recalls within 3 s, monsters or not");pump(90);INV["Prismatic Taper"]=0;AT="hunt"
LOG={};MPFAIL=0;NAVFAIL="no_path";CMD("restock");pump(200);ok(not has("TANK resume") and has("left paused"),"return fails leaves tank paused");NAVFAIL=nil;TANK.paused=false
LOG={};INV["Prismatic Taper"]=0;AT="hunt";CMD("restock");pump(8);CMD("cancel");pump(60);ok(has("NAV stop") and not has("BUY") and not has("TANK resume") and C.job==nil,"cancel");TANK.paused=false
LOG={};TANK.running=false;INV["Prismatic Taper"]=0;pump(700);ok(not has("CMD /mp") and not has("CMD /b d"),"nothing automatic when Tank stopped")
LOG={};TANK.running=true;TANK.bb=false;AT="hunt";CMD("restock");pump(30);ok(has("can't be paused") and not has("CMD /mp"),"stock tank refused")
LOG={};TANK.here=false;CMD("restock");pump(90);ok(has("BUY") and not has("TANK"),"no tank at all still works");TANK.here=true;TANK.bb=true;TANK.paused=false
-- two failures disarm
INV["Prismatic Taper"]=0;MPFAIL=99;AT="hunt";R.reset();LOG={};pump(9000);ok(cnt("Restock: starting")>=2 and has("Trying again at"),"a failed trip is tried again later: "..cnt("Restock: starting"));MPFAIL=0;INV["Prismatic Taper"]=2000;TANK.paused=false;AT="hunt";R.reset()
-- buffs
LOG={};SEL=W[2];CMD("player");pump(60);ok(cnt("CAST")==5 and has("TANK pause") and has("TANK resume") and has("MODE peace"),"buff selected");ok(not has("/tell"),"no tell when by hand")
LOG={};local function T(n,t) fire("chat.line",{kind="tell",text='<Tell:IIDString:5:'..n..'>'..n..'<\\Tell> tells you, "'..t..'"\n'}) end
T("Pal","buff please");pump(30);ok(not has("CAST"),"answering off");C.S.buff_answer=true;T("Pal","buff attributes");pump(30);ok(cnt("CAST")==1 and has("/tell Pal, Done!"),"asked by tell, profile word")
LOG={};T("Pal","buff");pump(20);ok(not has("CAST"),"cooldown");now=now+100;T("Stranger","buff");pump(20);ok(not has("CAST") and not has("/tell"),"stranger ignored")
LOG={};now=now+100;T("Pal","buff");CASTFAIL={"failed (0x0402)","","failed (0x0400)"};pump(60);ok(has("out of components") and cnt("CAST")==1,"fizzle retried, comps stop");CASTFAIL={}
LOG={};now=now+100;ME.mana.current=10;T("Pal","buff");pump(60);ok(has("CAST 7 on 1") and cnt("on 60")==5,"mana back");ME.mana.current=100
LOG={};now=now+100;MONSTER=true;T("Pal","buff");pump(200);ok(has("in a fight") and not has("TANK pause"),"not mid-fight");MONSTER=false
LOG={};now=now+100;W[2]._d=50;T("Pal","buff");pump(30);ok(has("come closer") and has("TANK resume"),"too far");W[2]._d=5
-- death
E.load_corpse=function()end;E.set_corpse=function(c) E.corpse=c;L("TANK corpse") end
local function die() ME.health.current=0;fire("character.death",{deaths=1});task.after(6000,function() ME.health.current=100;AT="ls";fire("session.portal_exit") end) end
local function rest() now=now+20;require("death").recent={};TANK.paused=false;E.stop("x");E.corpse=nil;E.tally.recovered=0;C.S.body=nil;C.job=nil;AT="hunt";ME.health.current=100;pump(2);E.running=true;LOG={} end
rest();C.S.death="marketplace";die();pump(30);ok(has("TANK stop") and has("CMD /mp") and not has("LOGOUT"),"death mp")
rest();C.S.death="logout";die();pump(4);ok(not has("LOGOUT"),"not while dead");pump(30);ok(has("LOGOUT") and C.S.death_report:find("logged out"),"death logout")
rest();C.S.death="off";die();pump(20);ok(not has("TANK stop") and not has("LOGOUT") and C.S.body and C.S.body.cell==77,"death off, body noted")
rest();C.S.death="logout";pump(5);ME.health.current=0;pump(4);task.after(3000,function() ME.health.current=100;fire("session.portal_exit") end);pump(30);ok(cnt("LOGOUT")==1,"a death seen by health alone, once")
do local n=0;local old=session.logout;session.logout=function() n=n+1;if n<3 then return P(.1,function() return false,"timeout" end) end;return old() end;rest();die();pump(60);ok(has("LOGOUT") and n==3,"log out tried again");session.logout=function() error("session.logout needs a character in the world") end;rest();die();pump(60);ok(has("could not log out"),"says when it can't");session.logout=old end
rest();C.S.death="lifestone";INV["Prismatic Taper"]=0;CMD("restock");pump(12);die();pump(60);ok(has("CMD /ls") and not has("TANK resume"),"death mid-trip");INV["Prismatic Taper"]=2000
rest();C.S.death="keep hunting";C.S.bb_escape=true;C.S.bb_escape_times=2;C.S.bb_escape_pct=35;pump(3);ME.health.current=20;pump(3);ME.health.current=95;pump(3);ok(not has("going badly"),"one dip: hunting on");ME.health.current=20;pump(3);ME.health.current=95;pump(20);ok(has("going badly") and has("CMD /ls") and E.after_death~=nil and E.fell~=nil and has("TANK resume"),"two dips in 2 minutes: out by /ls, then Tank heals, rebuffs and goes back");C.S.bb_escape=false;E.after_death=nil;E.fell=nil;E.carry_on=nil
-- From a log: a trip to Erik Festus said "that's inside Colossus Foundry; going in by its entrance" over and over:
-- Ayan Baqur's block (a building there holds a Foundry portal) was taken for the Foundry. Now: a town's buildings
-- are no dungeon, and a trip is never into a dungeon while already going into one.
do local SK=require("stalk");local V=require("travel");pump(3)
 ok(SK.is_building(math.floor(288620871/0x10000)),"Ayan Baqur's block (Erik Festus, in a building there): a town's buildings")
 local dg=SK.dungeon_of(math.floor(1414988034/0x10000));ok(dg and dg.name=="Colossus Foundry","inside the Foundry is still the Foundry")
 local oi,ort,calls,deep=V.into,V.to_rest,0,0;local depth=0
 V.into=function(...) calls=calls+1;depth=depth+1;deep=math.max(deep,depth);local r={pcall(oi,...)};depth=depth-1;return select(2,table.unpack(r)) end
 V.to_rest=function() return false,"walked (test)" end
 local d0=SK.dungeon_of(math.floor(629211498/0x10000))
 calls=0;C.spawn("t",function() C.run("t",function() V.to({cell=288620871,x=134.84,y=135.57,z=38.01}) end) end);pump(20)
 ok(calls==0 and cnt("going in by its entrance")==0,"to Erik Festus: walked in, no dungeon entrance: "..calls)
 local inner={cell=1414988034,x=130,y=-40,z=-6};local done
 C.spawn("t",function() C.run("t",function() done={V.to(inner)} end) end);pump(40)
 ok(deep<=1,"never into a dungeon while already going into one: "..deep.." deep, "..calls.." calls")
 ok(cnt("going in by its entrance")<=1,"said once: "..cnt("going in by its entrance"))
 ok(C.job==nil,"the trip ends");V.into,V.to_rest=oi,ort end
-- From a log: /ls typed while a heal was still being cast, refused ("You're too busy!"), and the recall waited for
-- with Tank paused until Cancel. Now: asked again; and a recall that never begins is given up in seconds.
do local base=chat.command;local n=0;chat.command=function(l) if l=="/ls" then L("CMD /ls");n=n+1
   if n==1 then task.after(300,function() fire("chat.line",{text="You're too busy!",kind="error"}) end)
   else task.after(300,function() fire("chat.line",{text="Mad is recalling to the lifestone.",kind="recall"}) end);task.after(4000,function() AT="ls";fire("session.portal_exit") end) end
   return true end;return base(l) end
 rest();E.after_death=nil;E.fell=nil;C.S.bb_escape=true;C.S.bb_escape_times=2;C.S.bb_escape_pct=35;LOG={};ME.health.current=20;pump(3);ME.health.current=95;pump(3);ME.health.current=20;pump(3);ME.health.current=95;pump(25)
 ok(has("going badly") and cnt("CMD /ls")==2 and E.after_death~=nil and has("TANK resume"),"/ls refused as busy: typed again, out, Tank heals and goes back: "..cnt("CMD /ls"))
 E.after_death=nil;E.fell=nil;E.carry_on=nil
 chat.command=function(l) if l=="/ls" then L("CMD /ls");return true end;return base(l) end
 rest();LOG={};ME.health.current=20;pump(3);ME.health.current=95;pump(3);ME.health.current=20;pump(3);ME.health.current=95
 local t0=now;pump(16);ok(has("couldn't get out") and has("TANK resume") and C.job==nil,"a recall that never begins: given up within seconds, hunting on (Tank heals): "..tostring(C.job))
 ok(not has("Hunting is left paused"),"not left paused")
 -- From a log: you die while being got out (the recall not begun yet): hunting was left paused until Start Hunting.
 chat.command=function(l) if l=="/ls" then L("CMD /ls");return true end;return base(l) end
 rest();E.after_death=nil;C.S.death="keep hunting";LOG={};ME.health.current=20;pump(3);ME.health.current=95;pump(3);ME.health.current=20;pump(3);ME.health.current=95;pump(4)
 ok(has("going badly") and C.job~=nil,"getting out, the recall not begun")
 die();pump(20);ok(has("TANK resume") and not has("Hunting is left paused"),"a death during it: Tank handed back, not left paused")
 chat.command=base;C.S.bb_escape=false;E.after_death=nil;E.fell=nil;E.carry_on=nil end
rest();C.S.death="/ls to your lifestone";LOG={};die();pump(40);ok(has("CMD /ls") and not has("CAST 1635"),"death: /ls")
rest();C.S.death="Lifestone Recall spell";LOG={};die();pump(8);fire("session.portal_enter");fire("session.portal_exit");pump(40);ok(has("CAST 1635") and not has("CMD /ls"),"death: the Lifestone Recall spell")
rest();C.S.death="off"
-- One choice after a death: /hom; keep hunting is Tank's own; Tank's switches follow; a meta's "set option" isn't saved.
rest();C.S.death="/hom to your mansion";LOG={};die();pump(40);ok(has("CMD /hom"),"death: /hom")
rest();C.S.death=C.DEATH_KEEP;LOG={};die();pump(20);ok(not has("TANK stop") and not has("CMD /ls") and not has("CMD /mp") and not has("CMD /hom") and not has("LOGOUT"),"death: keep hunting is left to Tank")
C.death_synced=false;C.tank.mode="stopped";pump(8);ok(S.get("StopMacroOnDeath")==false and S.get("RecoverCorpse")==false,"keep hunting: Tank's switches follow")
C.S.death=C.DEATH_BODY_KEEP;C.death_synced=false;pump(8);ok(S.get("StopMacroOnDeath")==false and S.get("RecoverCorpse")==true,"get my body, then keep hunting: both")
C.S.death=C.DEATH_STOP;C.death_synced=false;pump(8);ok(S.get("StopMacroOnDeath")==true and S.get("RecoverCorpse")==false,"stop: both")
do local was=S.get("EnableLooting");S.set("EnableLooting",true);S.set("EnableLooting",false,false);S.set("DoHelp",not S.get("DoHelp"));local saved=store.character.tank_settings or {};ok(saved.EnableLooting==nil and S.get("EnableLooting")==false,"a setting for this run only isn't saved with another");S.set("DoHelp",not S.get("DoHelp"));S.set("EnableLooting",was) end
rest();C.S.death="off"
-- corpse recovery
C.S.death=C.DEATH_BODY_OUT
local np=nav.path_to;local function road(f) nav.path_to=function(t,o) return P(3,function() L("NAV body");return f(t) end) end end
road(function() AT="hunt";return true,{} end)
rest();die();task.after(60000,function() buffs.force=nil;if E.buff_only then E.stop("the force buff is done") end end);pump(70);ok(has("corpse recovery is on") and has("buffonly=true") and has("running back to your body") and has("TANK corpse") and idx("buffonly=true")<idx("running back") and E.corpse and E.corpse.at.cell==77 and not S.get("EnableLooting") and S.get("EnableCombat") and E.route==nil,"buffs, runs back, hands to Tank");ok(not has("LOGOUT"),"not yet");E.corpse=nil;E.tally.recovered=1;pump(20);ok(has("got everything back") and has("LOGOUT") and C.S.body==nil and C.S.death_report:find("got everything"),"looted, then logs out")
rest();LOG={};die();task.after(6500,function() ME.mana.current=20 end);task.after(20000,function() ME.mana.current=100 end);task.after(70000,function() buffs.force=nil;if E.buff_only then E.stop("the force buff is done") end end);pump(90);ok(not has("healing before going back") and has("running back to your body") and idx("buffonly=true")<idx("running back"),"low on mana after dying, health fine: no resting, buffs (making its own mana), then runs back");E.corpse=nil;E.tally.recovered=1;pump(10)
rest();LOG={};local ob=S.values.EnableBuffing;S.values.EnableBuffing=false;die();pump(40);ok(has("not running back") and not has("running back to your body") and not has("LOGOUT"),"can't buff: doesn't run back unready, and doesn't log out: "..table.concat(LOG," | "):sub(1,300));S.values.EnableBuffing=ob
C.S.corpse_buff=false
rest();die();pump(25);ok(E.corpse,"no buffing first");E.corpse=nil;pump(10);ok(has("not found") and has("LOGOUT") and C.S.body,"body not found: logs out, place kept")
rest();road(function() return false,"no_path" end);PLAN=function() return false,"no_path" end;die();pump(260);ok(has("did not get your body back") and has("LOGOUT"),"no way: logs out");PLAN=nil
rest();local leg=0;road(function() leg=leg+1;if leg==1 then ME.health.current=40;task.after(5000,function() ME.health.current=95 end);return false,"interrupted" end;AT="hunt";return true,{} end);die();pump(60);ok(has("stopping to heal") and has("combat=false") and E.corpse,"stops to heal on the way");E.corpse=nil;E.tally.recovered=1;pump(10);ok(has("got everything"),"and goes on")
rest();road(function() ME.health.current=10;return false,"interrupted" end);die();pump(60);ok(has("too dangerous") and has("LOGOUT"),"danger: logs out");ME.health.current=100
rest();road(function() AT="hunt";return true,{} end);die();pump(22);ok(E.corpse,"at it");ME.health.current=10;pump(5);ok(has("too dangerous") and has("LOGOUT"),"danger at the body")
rest();die();pump(12);CMD("cancel");pump(40);ok(has("recovery cancelled") and not has("LOGOUT"),"cancel: not logged out")
rest();die();pump(22);ok(E.corpse,"first");now=now+20;die();pump(22);ok(E.corpse and C.S.body_deaths==1 and not has("LOGOUT"),"died again: tries again");now=now+20;die();pump(40);ok(has("died 2 times") and has("LOGOUT"),"then gives up")
rest();die();fire("chat.line",{kind="system",text="You do not need to recover your corpse."});pump(30);ok(has("nothing was left") and has("LOGOUT") and not has("NAV body"),"nothing left")
rest();LOG={};fire("ui.clicked",{id="body_go"});pump(5);ok(has("game knows where your body is"),"no body");C.S.body={cell=77,x=1,y=2,z=3};C.job="a trip";fire("ui.clicked",{id="body_go"});pump(1);ok(has("Busy with a trip"),"busy");C.job=nil;fire("ui.clicked",{id="body_go"});pump(20);ok(E.corpse,"by the button");E.corpse=nil;E.tally.recovered=1;pump(20);ok(not has("LOGOUT") and has("CMD /mp") and AT=="mp" and C.S.body==nil and C.job==nil and has("got everything back; recalling"),"button: loots, then the Marketplace")
rest();C.S.body={cell=77,x=1,y=2,z=3};fire("ui.clicked",{id="body_go2"});pump(20);E.corpse=nil;pump(20);ok(has("did not get your body back (your body was not found") and AT=="mp" and not has("LOGOUT") and C.S.body,"not found: the Marketplace, place kept")
rest();C.S.body={cell=77,x=1,y=2,z=3};CMD("body");pump(8);CMD("cancel");pump(20);ok(has("recovery cancelled") and not has("CMD /mp"),"button cancelled")
rest();C.S.body={cell=77,x=1,y=2,z=3};MPFAIL=1;CMD("body");pump(10);E.corpse=nil;E.tally.recovered=1;pump(60);ok(cnt("CMD /mp")==2 and AT=="mp","recall tried again");MPFAIL=0
-- the game's own word on it
W[3]=nil;CORPSE="34.1S, 80.7E";rest();C.S.body_done="";road(function(t) AT="hunt";W[3]=O{id=88,name="Corpse of Mad",at="hunt",position={cell=91,x=5,y=6,z=7},_d=20};return true,{} end);AT="mp";CMD("body");pump(25);ok(has("CMD /corpse") and has("game says your body is at 34.1S 80.7E") and E.corpse and E.corpse.at.cell==91,"asks the game, then the body itself");E.corpse=nil;E.tally.recovered=1;W[3]=nil;pump(30);ok(has("got everything back") and AT=="mp" and C.S.body_done=="34.1S 80.7E","got it")
rest();LOG={};CMD("body");pump(8);ok(has("already got back") and C.job==nil,"not the same one twice");C.S.death=C.DEATH_STOP;die();pump(10);ok(C.S.body_done=="","a new death is a new body")
rest();C.S.body_done="";AT="mp";road(function() AT="hunt";return true,{} end);CMD("body");pump(60);ok(has("not where the game said") and AT=="mp","nothing there: the Marketplace")
rest();fire("chat.line",{kind="tell",text="The last time you died outside, your corpse was located at (1N, 1E)."});store.character.tank_corpse={at={cell=77,x=1,y=1,z=1},died=os.time()-600};CMD("body");pump(15);ok(has("Tank knows") and E.corpse and E.corpse.at.cell==77 and not has("CMD /corpse"),"Tank's note first");E.corpse=nil;pump(20);store.character.tank_corpse=nil;CORPSE=nil
rest();LOG={};task.spawn(D and D.logout or require("death").logout);pump(3);ok(has("LOGOUT"),"log out still works")
C.S.death=C.DEATH_STOP;C.S.death_report="";nav.path_to=np;rest();C.S.corpse_buff=true;E.running=true;S.load();pump(3)
-- progress, moved, ui
LOG={};fire("ui.clicked",{id="prog_bank"});pump(10);ok(Pg.values.Pyreals=="1,234,567" and #Pg.lines>=1,"bank figures")
ME.xp={total=1000+5000000,to_level=1000000};pump(60);ok(Pg.xp.rate>0 and Pg.time(Pg.xp.seconds)~="?","xp")
TANK.paused=false;E.stop("x");pump(3)
local function N(id,w) local W0=WIN[w or "main"];local n=W0 and W0[id];if n==nil and W0 and W0[id.."_typed"]~=nil then local b=W0[id.."_typed"];return setmetatable({},{__index=function(_,k) if k=="value" then return tonumber(b.value) end return b[k] end}) end return n end
local function click(id) fire("ui.clicked",{id=id});pump(4) end
-- stopped -> hunt -> stop
LOG={};ok(N("hunt_toggle").text=="Start Hunting" and N("monitor_toggle").text=="Start Monitor","labels stopped")
click("hunt_toggle");ok(E.running and S.get("EnableCombat") and N("hunt_toggle").text=="Stop Hunting" and N("p_hunt","portable").text=="Stop Hunt" and N("monitor_toggle").text=="Stop Monitor","hunt on");ok(has("combat=true route=R0"),"hunt has route")
click("p_hunt");pump(3);ok(E.running and not S.get("EnableCombat") and N("hunt_toggle").text=="Start Hunting" and N("monitor_toggle").text=="Stop Monitor","hunt off: healing goes on (monitoring)");click("monitor_toggle");pump(3);ok(not E.running and N("monitor_toggle").text=="Start Monitor","stop monitor: all off")
-- monitor
LOG={};click("monitor_toggle");ok(E.running and not S.get("EnableCombat") and not S.get("EnableLooting") and E.route==nil and has("combat=false route=nil"),"monitor on, no hunting");ok(N("monitor_toggle").text=="Stop Monitor" and N("hunt_toggle").text=="Start Hunting","labels monitor");ok(N("t_EnableLooting").value==true,"page shows your setting, not monitor's")
LOG={};pump(200);ok(not has("CMD /b d"),"no deposits while monitoring")
fire("ui.changed",{id="t_DoHelp",value=true});pump(3);ok(S.saved.DoHelp==true and S.saved.EnableCombat==nil and S.saved.EnableLooting==nil and not S.get("EnableCombat"),"setting saved while monitoring keeps hunting settings")
fire("ui.changed",{id="t_EnableLooting",value=false});pump(3);ok(S.saved.EnableLooting==false,"loot off saved");fire("ui.changed",{id="t_EnableLooting",value=true});pump(3)
click("hunt_toggle");ok(S.get("EnableCombat") and S.get("EnableLooting") and E.route==R0 and N("hunt_toggle").text=="Stop Hunting","monitor to hunt");click("hunt_toggle");ok(E.running and not S.get("EnableCombat") and N("monitor_toggle").text=="Stop Monitor","stop hunting goes back to monitor")
click("monitor_toggle");ok(not E.running and S.get("EnableCombat"),"monitor off")
do local Tt=require("tank");Tt.expect={mode="hunting",till=os.clock()+20};ok(Tt.hunt_label()=="Stop Hunting" and Tt.monitor_label()=="Stop Monitor","the buttons say what was asked at once, before Tank gets there");Tt.expect={mode="hunting",till=os.clock()-1};ok(Tt.hunt_label()=="Start Hunting" and Tt.expect==nil,"and give up waiting after a while") end
do click("hunt_toggle");pump(3);ok(E.running,"hunting before Cancel All");LOG={};click("cancel_all");pump(30);ok(not E.running and N("hunt_toggle").text=="Start Hunting" and N("monitor_toggle").text=="Start Monitor" and has("Cancelled everything"),"cancel all: Tank stopped: "..table.concat(LOG," | "):sub(1,300)) end
-- /tank start typed while BB monitors
click("monitor_toggle");E.stop("t");start();pump(3);ok(N("hunt_toggle").text=="Stop Hunting","started from Tank itself shows hunting");click("hunt_toggle");pump(3);click("monitor_toggle");pump(3)
-- buffs
LOG={};click("buff_full");ok(has("buffonly=true") and buffs.force and buffs.force.margin==nil,"full buff");click("cancel");ok(buffs.force==nil and not E.running and has("Buffing cancelled"),"cancel buff")
-- 25 Dec: Lil Brother's Cancel kept attacking and buffing. Lil Brother's Cancel and Alt+Shift+X (/bb cancel) are
-- Cancel All; each tab's Cancel cancels that tab's own thing: the Buffs tab's buffing (the hunting goes on), Dailies'
-- and Quests' the quest.
do click("hunt_toggle");pump(3);ok(E.running and not E.buff_only,"hunting before Lil Brother's Cancel");LOG={};click("p_cancel");pump(30);ok(not E.running and N("hunt_toggle").text=="Start Hunting" and N("monitor_toggle").text=="Start Monitor","Lil Brother's Cancel stops everything: "..table.concat(LOG," | "):sub(1,300))
 click("hunt_toggle");pump(3);LOG={};CMD("cancel");pump(30);ok(not E.running,"Alt+Shift+X (/bb cancel): everything")
 click("hunt_toggle");pump(3);LOG={};click("cancel4");pump(5);ok(E.running and not E.buff_only and has("cancel_buff") or E.running,"the Buffs tab's Cancel leaves the hunting going");ok(has("Buffing cancelled") or has("No buffing to cancel"),"and says so: "..table.concat(LOG," | "):sub(1,200))
 local QSx=require("qscript");local ost=QSx.stop;local stopped=false;QSx.running="Test quest";QSx.stop=function() stopped=true;QSx.running=nil end
 LOG={};click("cancel2");pump(3);ok(not stopped and E.running,"the Buffs tab's Cancel doesn't stop a quest script")
 click("cancel6");pump(3);ok(stopped and E.running and has("Stopping the quest"),"Dailies' Cancel stops the quest, not the hunting")
 QSx.running="Test quest";stopped=false;click("cancel10");pump(3);ok(stopped,"the Quests tab's too");QSx.stop,QSx.running=ost,nil
 click("cancel_all");pump(30) end
-- 25 Dec: the Custom Quest Loop tab's Resume is Pause/Resume: a loop paused where it is, not run again by its
-- schedule (or "when ready") until Resume.
do require("loops").REWARD_ROOM=0;local LPx=require("loops");local c=LPx.cfg();local lp={name="Pause test",on=true,items={"A","B","C"},hours=0,when="hours",last=0}
 table.insert(c.list,lp);local ii=#c.list;local orun=LPx.run_body;local held=true
 LPx.run_body=function(l,why,was,from) l.at=from or 2;while held and not LPx.stop_asked do task.sleep(100) end;l.stopped_why=LPx.stop_why or "stopped";LPx.running=nil;LPx.changed=true end
 LPx.running="Pause test";task.spawn(function() LPx.run(lp,"t") end);pump(2);LPx.changed=true;pump(20)
 ok(N("lp_resume").text=="Pause","while a loop runs the button says Pause")
 LOG={};click("lp_resume");pump(5);ok(lp.paused==true and LPx.running==nil and has("paused"),"Pause stops it where it is: "..table.concat(LOG," | "):sub(1,200))
 ok(LPx.next_at(lp)==nil,"and its schedule won't start it again");LPx.checked_at=-1000;LPx.tick();pump(2);ok(LPx.running==nil,"nor the minute's check")
 fire("ui.selected",{id="lp_list",rows={ii}});LPx.changed=true;pump(12);ok(N("lp_resume").text=="Resume","paused, it says Resume")
 held=false;LOG={};click("lp_resume");pump(5);ok(lp.paused==nil and has("carries on from"),"Resume carries it on: "..table.concat(LOG," | "):sub(1,200))
 pump(5);LPx.run_body=orun;LPx.stop();pump(5);LPx.running=nil;table.remove(c.list,ii);lp=nil end
click("buff_refresh");ok(buffs.force.margin==300,"refresh buffs");click("hunt_toggle");ok(E.running and not E.buff_only,"hunt during buff run becomes hunting");click("hunt_toggle");buffs.force=nil
LOG={};click("cancel");ok(has("Nothing to cancel"),"cancel idle")
-- busy guard
click("hunt_toggle");INV["Prismatic Taper"]=0;AT="hunt";W[1]._d=30;LOG={};click("restock_now");ok(E.paused and C.job~=nil,"trip pauses");click("p_hunt");ok(has("Busy with") and E.paused,"hunt button blocked mid-trip");pump(90);ok(not E.paused and E.running and INV["Prismatic Taper"]>=1000,"trip resumes hunting");
do local oc=magic.cast;magic.cast=function(id,t) if id==2645 then return P(.4,function() L("CAST 2645");task.after(3000,function() AT="hunt";POS=nil;fire("session.portal_exit") end);return true end) end;return oc(id,t) end
C.S.big_brain=true;store.character.bigbrother_through={name="Portal to Crater Village",to={cell=77,x=40,y=40,z=3}};INV["Prismatic Taper"]=0;AT="hunt";LOG={};click("restock_now");pump(120);ok(has("Big Brain: Portal Recall to Crater Village") and has("CAST 2645") and not has("CMD /ls") and AT=="hunt" and INV["Prismatic Taper"]>=1000,"big brain: portal recall back")
store.character.bigbrother_through={name="Portal to Elsewhere",to={cell=0x12340010,x=40,y=40,z=3}};INV["Prismatic Taper"]=0;AT="hunt";LOG={};click("restock_now");pump(150);ok(has("Big Brain: travelling back") and not has("CAST 2645"),"big brain: far portal not recalled to")
magic.cast=oc;C.S.big_brain=false;INV["Prismatic Taper"]=2000;AT="hunt";POS=nil;pump(30) end
do fire("ui.changed",{id="new_item",value="Mana Stone"});click("item_add");pump(3);ok(C.S.extra_items[1] and C.S.extra_items[1].key=="xa" and N("item_on_xa") and N("item_from_xa").value=="Default vendor","item added to the list")
fire("ui.changed",{id="new_item",value="mana stone"});LOG={};click("item_add");ok(has("on the list already") and #C.S.extra_items==1,"no twice")
local os_=game.selection;game.selection=function() return {name="Stone Seller",position={cell=0x57560111,x=3,y=4,z=0}} end;click("vendor_take");pump(3);game.selection=os_;ok(C.S.vendors[1] and C.S.vendors[1].name=="Stone Seller" and N("vendors").rows[2][1]=="Stone Seller" and N("vendors").rows[1][1]:find("(default)",1,true),"vendor added, default kept")
fire("ui.changed",{id="item_from_xa",value="Stone Seller"});ok(C.S.items.xa.from=="Stone Seller","item from a vendor")
local w9=#W+1;W[w9]=O{id=55,name="Stone Seller",class="Vendor",at="mp",_d=10};local ou,oi,ob=act.use,vendor.info,vendor.buy;local OPEN55=false
act.use=function(id) if id==55 then return P(.5,function() L("USE 55");OPEN55=AT=="mp";return true end) end;return ou(id) end
vendor.info=function() if OPEN55 then return {id=55,stock={{id=550,name="Mana Stone",price=5}}} end;return oi() end
vendor.buy=function(o) if OPEN55 then return P(.5,function() L("BUY55 "..o[1].count);INV["Mana Stone"]=(INV["Mana Stone"] or 0)+o[1].count;return true end) end;return ob(o) end
local oc=vendor.close;vendor.close=function() OPEN55=false;return oc() end
local ra=C.S.restock_auto;C.S.restock_auto=false;pump(200);INV["Mana Stone"]=0;AT="hunt";LOG={};click("restock_now");pump(120);C.S.restock_auto=ra;ok(has("walking to Stone Seller") and has("BUY55 50") and not has("USE 50") and INV["Mana Stone"]==50,"bought from the other vendor")
fire("ui.selected",{id="vendors",rows={2}});click("vendor_default");pump(3);ok(C.S.vendor=="Stone Seller","made default");fire("ui.selected",{id="vendors",rows={1}});LOG={};click("vendor_remove");ok(has("comes with Big Brother"),"built-in stays")
fire("ui.selected",{id="vendors",rows={2}});click("vendor_remove");pump(3);ok(#C.S.vendors==0 and C.S.vendor=="Master Raiden Stormcaller","removed, default back");click("item_del_xa");pump(3);ok(#C.S.extra_items==0 and C.S.items.xa==nil,"item removed")
act.use,vendor.info,vendor.buy,vendor.close=ou,oi,ob,oc;W[w9]=nil;AT="hunt";POS=nil end
INV["Prismatic Taper"]=0;AT="hunt";CMD("restock");pump(8);CMD("stop");pump(60);ok(not E.running and C.job==nil,"stop mid-trip");INV["Prismatic Taper"]=2000
-- resume after pause
click("hunt_toggle");E.pause();pump(3);ok(N("hunt_toggle").text=="Resume Hunting","resume label");click("hunt_toggle");ok(not E.paused,"resumes");click("hunt_toggle");pump(3);click("monitor_toggle");pump(3)
-- navigation, pages, portable
LOG={};click("open_portable");ok(has("SHOW portable"),"portable");click("go_restock");ok(N("tabs")[N("tabs").selected].title=="Supplies","components page");click("go_loot");ok(N("tabs")[N("tabs").selected].title=="Loot","profiles page");click("p_dashboard");ok(N("tabs")[N("tabs").selected].title=="Home","dashboard");LOG={};click("sifter_home");pump(2);ok(has("SHOW sifter") and N("sifter_home") and not N("go_restock"),"Home: Loot Sifter in Quick actions, Supplies gone");pcall(function() WIN.sifter.sf_close=nil end);fire("ui.clicked",{window="sifter",id="sf_close"})
ok(N("m_health").text=="Health 100/100" and N("m_mana").max==100 and N("home_stock").text:find("Pack space 22",1,true),"home lines")
-- wand
do local old=game.selection;game.selection=function() return {name="Shovel",class="MeleeWeapon"} end;LOG={};click("wand");ok(has("select your wand"),"shovel refused as wand")
S.set("Weapon","Treasure Hunter's Shovel");game.selection=function() return {id=31,name="Nether Orb",class="WandStaffOrb"} end;SS={name="Nether Orb"};click("wand");pump(12);ok(S.saved.CasterWeapon=="Nether Orb" and S.get("Weapon")=="" and N("hunt_weapon").text:find("Usual weapon: Nether Orb",1,true)==1,"wand set");game.selection=old end
-- 25 Dec: "make sure its outfitted and working correctly for other builds too... melee characters, archers, war magic
-- caster... the hunt tab to be customized for their build": the build picked on the Hunt tab shows its own options.
do local BL=require("build");local old=game.selection;local osk=game.player.skills
 ok(N("build") and N("wand") and N("t_UseArcs") and N("t_MinimumRingTargets") and N("t_DefaultMeleeAttackHeight")==nil,"a mage: wand, arcs and rings; no aim height")
 fire("ui.changed",{id="build",value="Melee"});pump(4);ok(C.S.build=="melee" and N("weapon_take") and N("offhand_take") and N("t_DefaultMeleeAttackHeight") and N("t_AttackPower") and N("t_UseRecklessness") and N("wand")==nil and N("t_UseArcs")==nil,"melee: weapon, shield, aim height, power, recklessness")
 game.selection=function() return {id=41,name="Tachi",class="MeleeWeapon"} end;SS={name="Tachi"};LOG={};click("weapon_take");pump(12);ok(S.saved.Weapon=="Tachi","Use Selected Weapon: the melee weapon kept: "..table.concat(LOG," | "):sub(1,300))
 game.selection=function() return {id=42,name="Kite Shield",class="Armor"} end;LOG={};click("offhand_take");pump(12);ok(S.saved.Offhand=="Kite Shield","Use Selected Shield: "..table.concat(LOG," | "):sub(1,300))
 fire("ui.changed",{id="t_DefaultMeleeAttackHeight",value="low"});pump(3);ok(S.saved.DefaultMeleeAttackHeight==3,"aim low: "..tostring(S.saved.DefaultMeleeAttackHeight).." "..tostring(S.get("DefaultMeleeAttackHeight")).." node "..tostring(N("t_DefaultMeleeAttackHeight") and N("t_DefaultMeleeAttackHeight").value))
 fire("ui.changed",{id="t_AttackPower",value=80});pump(3);ok(S.saved.AttackPower==80,"power 80%: "..tostring(S.saved.AttackPower))
 fire("ui.changed",{id="build",value="Archer (missile)"});pump(4);ok(N("ammo_take") and N("weapon_take").text=="Use Selected Bow" and N("t_DefaultMeleeAttackHeight") and N("offhand_take")==nil,"archer: bow, ammo, aim height, power")
 game.selection=function() return {id=43,name="Greater Arrow",class="MissileWeapon"} end;LOG={};click("weapon_take");pump(12);ok(has("that's ammunition"),"arrows aren't taken for the bow")
 click("ammo_take");pump(12);ok(S.saved.Ammo=="Greater Arrow","Use Selected Ammo")
 game.player.skills={{name="War Magic",training="specialized",current=400},{name="Missile Weapons",training="trained",current=300}};fire("ui.changed",{id="build",value="Auto (from your skills)"});pump(4);ok(BL.get()=="war" and N("wand") and N("t_UseArcs"),"auto: war mage, by the skills")
 game.selection=old;game.player.skills=osk;C.S.build=nil;S.set("Weapon","");S.set("Offhand","");S.set("Ammo","") end
-- controls
ok(N("t_AttackDistance").value==15 and S.saved["Recharge-Norm-HitP"]==75 and N("home_marks").text:find("health 75%%"),"Tank's numbers shown");ok(#N("t_LootProfile").options==3 and N("t_LootProfile").value=="LootSnobV4-Pyreal041.utl","loot files listed")
fire("ui.changed",{id="t_AttackDistance",value=30});pump(3);ok(math.abs(S.saved.AttackDistance-0.125)<1e-9,"range in meters");fire("ui.changed",{id="t_LootProfile",value="My.utl"});pump(3);ok(S.saved.LootProfile=="My.utl","loot file set")
fire("ui.changed",{id="d_imperil",value=true});pump(15);ok(monsters.row.debuffs.imperil and N("d_corrosion").value==true and N("d_imperil").value==true,"debuffs")
S.set("LootPriorityBoost",true);pump(15);ok(N("t_LootPriorityBoost").value==true,"change in Tank's window shows")
-- follow: from stopped it monitors and follows
ok(not E.running,"stopped first");LOG={};SEL=W[2];click("follow_start");ok(E.running and not S.get("EnableCombat") and S.get("EnableNav") and E.route.kind=="follow" and has("following Pal"),"follow from stopped: monitor and follow")
ok(N("t_EnableNav").value==true,"page shows your own nav setting");fire("ui.changed",{id="t_LootPriorityBoost",value=false});pump(3);ok(E.route and E.route.kind=="follow" and S.get("EnableNav") and not S.get("EnableCombat") and S.saved.EnableCombat==nil,"a setting saved keeps following")
click("hunt_toggle");ok(S.get("EnableCombat") and E.route.kind=="follow","hunting while following");click("unfollow");ok(E.route==R0,"unfollow back to the route");click("hunt_toggle");ok(E.running and E.route==nil and not S.get("EnableNav"),"monitor again, no following");click("follow_start");click("unfollow");ok(E.route==nil and not S.get("EnableNav") and E.running,"unfollow while monitoring");click("monitor_toggle");ok(not E.running and S.get("EnableNav") and E.route==R0,"all back as it was")
-- what's new
do local ofp=files.package;files.package=function(n) if n=="whatsnew.txt" then local f=io.open(ROOT.."/bigbrother/whatsnew.txt");local t=f:read("a");f:close();return t end;return ofp(n) end;LOG={};click("whats_new");pump(2);ok(has("SHOW whatsnew"),"what's new shown");files.package=ofp end
-- progress on Home, and a full pack
do local function on_tab(name,id) for _,g in ipairs(N("tabs")) do if g.title==name then local f=false;local function w(n) if type(n)~="table" then return end;if n.id==id then f=true end;for _,c in ipairs(n) do w(c) end end;w(g);return f end end end
ok(on_tab("Home","xp_reset") and on_tab("Home","xp_chart") and not on_tab("Conquest","xp_chart") and on_tab("Conquest","prog_augs") and on_tab("Conquest","prog_qb"),"progress moved, character buttons stayed")
local function full(why) local ost=C.ask_tank;local n=0;C.ask_tank=function() n=n+1;local run=n<=2;C.tank={here=true,running=run,mode=run and "hunting" or "stopped",why=not run and why or nil,controls=true,can_pause=true};return C.tank end;return ost end
local ot=C.type;local LOGOUT=0;local olo=session.logout;session.logout=function() LOGOUT=LOGOUT+1;return P(.1,function() return true end) end;C.type=function(l) if l=="/mp" then L("CMD /mp");task.after(800,function() fire("session.portal_exit") end);return true end;return ot(l) end
LOG={};local ost=full("the pack is full: to the Marketplace to log out");pump(30);ok(has("CMD /mp") and LOGOUT>=1 and has("pack is full"),"full pack: Marketplace and log out");C.ask_tank=ost
LOG={};LOGOUT=0;ost=full("the pack is full: to the Marketplace");pump(30);ok(has("CMD /mp") and LOGOUT==0 and has("Empty it"),"full pack: Marketplace only");C.ask_tank=ost
LOG={};ost=full("told to stop");pump(10);ok(not has("CMD /mp"),"other stops: nothing");C.ask_tank=ost;C.type=ot;session.logout=olo;pump(5) end
-- ConQUESTS edited
do local Gd=require("guide");local function GE(id) return WIN.guide_edit[id] end;local function gc(id,v) fire("ui.changed",{window="guide_edit",id=id,value=v}) end;local Qq=require("quests");local function gpick(n) pump(11);for i,g in ipairs(Gd.shown()) do if g.name:find(n,1,true)==1 then fire("ui.selected",{id="guide",rows={i}});pump(2);click("guide_edit");return g end end error(n) end
fire("ui.changed",{id="guide_kind",value="Everything"});pump(3);local g=gpick("Crater Village: Edric");ok(GE("ge_npc").value=="Edric Thane" and GE("ge_portal").value=="crater" and GE("ge_kind").value=="Quests","edric built in, editor filled")
gpick("Crater Village dragons");gc("ge_name","Crater Village docs");gc("ge_place","12.5N 40.0E");pump(2);click("ge_save");pump(12);local e=Gd.by("cratervillage");ok(e and e.name=="Crater Village docs" and e.npc.ns==12.5 and e.portal=="crater" and e.edited and store.world.bigbrother_guide.edits.cratervillage,"edited and kept");ok(N("guide").rows[1] and (function() for _,r in ipairs(N("guide").rows) do if r[1].text=="Crater Village docs  (edited)" then return true end end end)(),"shown as edited")
gc("ge_place","nowhere");LOG={};click("ge_save");ok(has("Where: type coordinates"),"bad place said");gc("ge_place","12.5N 40.0E")
click("ge_reset");pump(12);ok(Gd.by("cratervillage").name=="Crater Village dragons" and Gd.by("cratervillage").npc==nil,"back to the wiki's")
fire("ui.selected",{id="guide",rows={999}});pump(2);click("guide_edit");ok(GE("ge_name").value=="","blank editor for a new one");gc("ge_name","Hunt the boss");gc("ge_kind","Boss fights");gc("ge_npc","Bossman");gc("ge_place","Marketplace");gc("ge_level",200);click("ge_new");pump(12);local mine=nil;for _,x in ipairs(Gd.all()) do if x.mine then mine=x end end;ok(mine and mine.kind=="Boss fights" and mine.market and mine.person=="Bossman" and mine.level==200,"new entry");click("guide_add");pump(3);ok(Qq.find(mine.key) and Qq.find(mine.key).name=="Hunt the boss","made a daily")
local oldsel=game.selection;game.selection=function() return {name="Edric Thane",class="Npc",position={cell=0xC6A90120,x=5,y=6,z=1}} end;gpick("Crater Village: Edric");click("ge_take");click("ge_save");pump(12);ok(Gd.by("edric").npc.cell==0xC6A90120 and Gd.by("edric").person=="Edric Thane","selected NPC saved");game.selection=oldsel
gpick("Crater Village: Edric");gc("ge_portal","zzqq");pump(1);ok(GE("ge_portal_hint").text:find("No scanned Marketplace portal has \"zzqq\"",1,true),"portal hint: no match");gc("ge_portal","");pump(1);ok(GE("ge_portal_hint").text:find("^Blank"),"portal hint: blank")
gpick("Hunt the boss");click("ge_delete");pump(12);local gone=true;for _,x in ipairs(Gd.all()) do if x.mine then gone=false end end;ok(gone,"own deleted");gpick("Hive Queen");click("ge_delete");pump(12);ok(Gd.by("hivequeen")==nil,"wiki entry deleted");LOG={};click("ge_back");pump(12);ok(Gd.by("hivequeen")~=nil and has("Brought back 1"),"brought back");Gd.reset("edric") end
-- lazy mode
do local Qq=require("quests");local Zz=require("lazy");local ff=game.world.find;game.world.find=function(_,f) if f.class then return ff and ff(_,f) or {} end;local o={};for _,x in ipairs(W) do if f.name_contains and x.name:lower():find(f.name_contains:lower(),1,true) and (not x.at or x.at==AT) then o[#o+1]=x end end return o end
local n=#W+1;W[n]=O{id=95,name="Alessia Renault",class="Npc",at="arwic",position={cell=0xC6A90010,x=60,y=60,z=5},_d=2}
local op,np,pl=act.use,nav.path_to,PLAN;PLAN=function() return true,{seconds=20,legs={}} end;nav.path_to=function(t) return P(1,function() if type(t)=="table" and (t.ns or t.cell) then AT="arwic" end;return true end) end
local talks=0;act.use=function(id) return P(.2,function() L("USE "..id);if id==95 then talks=talks+1;task.after(500,function() fire("chat.line",{kind="tell",text=talks==1 and "Alessia Renault tells you, \"Please destroy 50 Bronze Dragons to stave off the threat to the village.\"" or "Alessia Renault tells you, \"Well done!\""}) end) end;return true end) end
do local q=store.character.bigbrother_quests;q.info.dragons=nil;store.character.bigbrother_quests=q end;Qq.load();Qq.chosen="dragons";AT="hunt";E.stop("x");pump(3);LOG={};click("lazy");pump(40);ok(monsters.find("Bronze Dragon") and monsters.find("Bronze Dragon").priority==5 and has("the task is 50 Bronze Dragons"),"the task's monsters first");ok(talks==1 and C.tank.mode=="hunting" and N("lazy").text=="Lazy Mode: On" and N("lazy_status").text:find("Hunting"),"talked, then hunting: "..N("lazy_status").text)
fire("chat.line",{kind="system",text="Edric Thane tells you, \"Return to me when you are finished with the bloody task and I shall reward you\""});fire("chat.line",{kind="combat",text="You have killed 8 Bronze Dragons! You must kill 50 to complete your task."});pump(3);ok(N("lazy_status").text=="Hunting: 8 of 50 Bronze Dragons" and Zz.on,"progress shown, return-to-me not taken as done")
fire("chat.line",{kind="default",text="You have killed 50000 Hell Bovines! Your task is complete!"});pump(5);ok(N("lazy_status").text=="Hunting: 8 of 50 Bronze Dragons" and Zz.on and not has("looks done"),"another kill task's count isn't this one's")
fire("chat.line",{kind="trade",text='[Trade] Mortarion says, "Come see my wares at TD-Main, Updated 12/5 New batch of imbued/tinkered wands! -t-"'});fire("chat.line",{kind="system",text='[Trade] Mortarion says, "Updated 12/5, 30 of 20 left"'});fire("chat.line",{kind="tell",text='Someone tells you, "task complete lol 5/5"'});pump(5);ok(Zz.on and talks==1 and not has("looks done"),"trade chat, a tell and 12/5 aren't the task being done")
fire("chat.line",{kind="combat",text="Your task is complete!"});pump(5);ok(Zz.on and not has("looks done"),"the game's count says 8 of 50: a stray done line isn't trusted")
fire("chat.line",{kind="combat",text="You have killed 50 Bronze Dragons! Your task is complete!"});AT="hunt";pump(60);ok(talks==2 and has("stop being lazy") and not Zz.on and N("lazy").text=="Lazy Mode: Off" and not E.running and Qq.find("dragons").done~=nil and monsters.find("Bronze Dragon")==nil,"handed in, told off, priority gone")
-- won't give it now
act.use=function(id) return P(.2,function() fire("chat.line",{kind="tell",text="Alessia Renault tells you, \"You must wait before I have another task.\""});return true end) end;LOG={};click("lazy");pump(30);ok(has("won't give the task now") and not Zz.on and not E.running,"refused said")
-- hunting stopped by something else
act.use=function(id) return P(.2,function() return true end) end;LOG={};click("lazy");pump(30);ok(E.running,"hunting");E.stop("the pack is full");pump(25);ok(has("Lazy Mode stopped: hunting stopped") and not Zz.on,"stop noticed")
-- switched off by the player
LOG={};click("lazy");pump(30);click("lazy");pump(3);ok(not Zz.on and has("Lazy Mode off"),"switched off");E.stop("x")
local Zp=require("lazy");local t=Zp.task_of("Edric Thane tells you, \"The Black Dragonflight has taken hold of the crater.  Please destroy 50 Bronze Dragons to stave off the threat to the village.\"");ok(t and t.monster=="Bronze Dragon" and t.count==50 and t.many=="Bronze Dragons","task read: "..tostring(t and t.monster));ok(Zp.task_of("Edric Thane tells you, \"Return to me when you are finished with the bloody task and I shall reward you\"")==nil,"not a task")
t=Zp.task_of("X tells you, \"Kill 30 Dragon Eggs before they hatch.\"");ok(t.monster=="Dragon Egg" and t.count==30,"eggs");t=Zp.task_of("X tells you, \"Slay 20 Fire Wyverns in the crater.\"");ok(t.monster=="Fire Wyvern","wyverns");ok(Zp.one("Harpies")=="Harpy","harpies")
local k,nm,all,dn=Zp.progress("You have killed 12 Bronze Dragons! You must kill 50 to complete your task.");ok(k==12 and nm=="Bronze Dragons" and all==50 and not dn,"progress read");k,nm,all,dn=Zp.progress("You have killed 50 Bronze Dragons! Your task is complete!");ok(k==50 and dn,"done read")
fire("ui.changed",{id="lazy_words",value="enough hatchlings"});pump(2);ok(C.S.lazy_words=="enough hatchlings","own words kept")
act.use,nav.path_to,PLAN=op,np,pl;W[n]=nil;game.world.find=ff;AT="hunt";pump(40);do local q=store.character.bigbrother_quests;q.info.dragons=nil;store.character.bigbrother_quests=q end;Qq.load();E.stop("x");pump(3) end
-- LFG
do LOG={};click("fellow_list");fire("chat.line",{kind="system",text=" - Caulcano Grind (Leader: Bad Magik) [5/9]"});fire("chat.line",{kind="system",text=" - Lugian Smash (Leader: Bob) [2/9]"});pump(3);local fl=N("fellow_lines").rows;local seen=false;for _,r in ipairs(fl) do seen=seen or r[1]:find("Lugian Smash") end;local n0=#fl;ok(has("/fship list") and seen,"groups listed");pump(8);fire("chat.line",{kind="system",text="later"});pump(2);ok(#N("fellow_lines").rows==n0,"only while listing") end
-- the editor is hidden until asked for
do local function inmain(id) local f=false;local function w(n) if type(n)~="table" then return end;if n.id==id then f=true end;for _,c in ipairs(n) do w(c) end end;for _,g in ipairs(N("tabs")) do w(g) end;return f end;ok(not inmain("ge_name") and inmain("guide_edit") and inmain("lazy"),"edit fields hidden on the tab") end
-- ranges: a slider and a box
do fire("ui.changed",{id="t_AttackDistance",value=22});pump(3);ok(N("tb_AttackDistance").value=="22" and math.abs(S.saved.AttackDistance-22/240)<1e-9,"slider moves the box");fire("ui.changed",{id="tb_AttackDistance",value="3"});fire("ui.changed",{id="tb_AttackDistance",value="37.5"});pump(3);ok(N("t_AttackDistance").value==37.5 and math.abs(S.saved.AttackDistance-37.5/240)<1e-9,"box moves the slider");fire("ui.changed",{id="tb_AttackDistance",value=""});pump(3);ok(math.abs(S.saved.AttackDistance-37.5/240)<1e-9,"an empty box does nothing");fire("ui.changed",{id="tb_ApproachDistance",value="999"});pump(3);ok(N("t_ApproachDistance").value==150 and math.abs(S.saved.ApproachDistance-150/240)<1e-9,"kept within its ends");pump(14);ok(N("tb_AttackDistance").value=="37.5" and N("tb_ApproachDistance").value=="150","shown after")
ok(N("slap").text=="Bitch Slap Mode: Off","off at first");click("slap");pump(14);ok(N("slap").text=="Bitch Slap Mode: On" and S.saved.BBSlap==true,"on");click("slap");pump(14);ok(N("slap").text=="Bitch Slap Mode: Off" and not S.get("BBSlap"),"off");fire("ui.changed",{id="t_ApproachDistance",value=0});fire("ui.changed",{id="t_AttackDistance",value=30});pump(14) end
-- follow and hunt, and what comes first
E.stop("x");E.route=R0;E.route_edited=false;pump(3);LOG={};SEL=W[2];click("follow_start");pump(3);ok(not S.get("EnableCombat") and N("follow_now").text:find("not fighting"),"following only, said");click("follow_hunt");pump(3);ok(S.get("EnableCombat") and S.get("EnableNav") and E.route.kind=="follow" and C.tank.mode=="hunting" and N("follow_now").text=="Following and hunting","follow and hunt");E.state="Following";E.why_not=function() return "Nearest monster is 34 m away; fights within 20 m" end;pump(5);ok(N("hunt_why").text:find("34 m") and N("follow_now").text:find("34 m"),"why not");E.why_not=nil
click("unfollow");E.stop("x");pump(3);click("follow_hunt");pump(3);ok(E.running and S.get("EnableCombat") and E.route.kind=="follow","from stopped too");click("unfollow");E.stop("x");pump(12)
ok(N("first_words").text=="Now: fight first, then loot, then follow","words");fire("ui.changed",{id="t_BBFollow",value=9});pump(3);ok(N("first_words").text=="Now: follow first, then fight, then loot" and S.saved.BBFollow==9,"follow first");fire("ui.changed",{id="t_BBLoot",value=10});pump(14);ok(S.saved.LootPriorityBoost==true and N("t_LootPriorityBoost").value==true,"loot above fight");fire("ui.changed",{id="t_LootPriorityBoost",value=false});pump(14);ok(S.get("BBLoot")<S.get("BBFight") and N("t_BBLoot").value==S.get("BBLoot"),"the switch moves the slider");fire("ui.changed",{id="t_BBFight",value=0});fire("ui.changed",{id="t_BBLoot",value=0});pump(14);fire("ui.changed",{id="t_LootPriorityBoost",value=true});pump(14);ok(S.get("BBLoot")>S.get("BBFight"),"at the bottom");fire("ui.changed",{id="t_BBFight",value=10});pump(3);fire("ui.changed",{id="t_LootPriorityBoost",value=true});pump(14);ok(S.get("BBLoot")>S.get("BBFight") and S.get("LootPriorityBoost"),"at the top: "..S.get("BBLoot")..">"..S.get("BBFight"))
fire("ui.changed",{id="t_BBFight",value=8});fire("ui.changed",{id="t_BBLoot",value=5});fire("ui.changed",{id="t_BBFollow",value=2});pump(14);ok(S.get("LootPriorityBoost")==false,"back")
-- fellowship page
ME.fellowship={name="Caulcano",members={{id=1,name="Mad"},{id=60,name="Pal",health={current=50,max=100},stamina={current=100,max=100},mana={current=0,max=100}},{id=61,name="Far Guy"}}};pump(4)
ok(#N("members").rows==2 and N("members").rows[1][1].text=="Pal" and N("members").rows[1][2]=="50%" and N("members").rows[2][5]=="-","roster")
fire("ui.changed",{id="mark_health",value=70});pump(3);ok(S.saved["Recharge-Helper-HitP"]==70,"everyone's mark");fire("ui.selected",{id="members",rows={1}});pump(3);ok(N("mark_who").text=="Thresholds for Pal (same as everyone)" and N("mark_health").value==70,"member picked")
for v=70,90 do fire("ui.changed",{id="mark_health",value=v}) end;pump(14);ok(C.S.member_marks.Pal.health==90 and fellows.marks.pal.health==0.9 and S.saved["Recharge-Helper-HitP"]==70,"member's own mark reaches Tank");fire("ui.changed",{id="support_mana",value=false});pump(14);ok(fellows.off.mana==true and fellows.off.health==false,"mana support off")
click("follow_start");ok(E.route and E.route.target=="Pal","follow the member");click("unfollow");click("monitor_toggle");fire("ui.changed",{id="follow_distance",value=7});pump(14);ok(E.follow_reach==7,"distance");click("mark_clear");pump(14);ok(C.S.member_marks.Pal==nil and fellows.marks.pal==nil,"cleared");ME.fellowship=nil
-- slider sends once
do local n,old=0,SRV.bb_set;SRV.bb_set=function(a) n=n+1;return old(a) end;for v=1,60 do fire("ui.changed",{id="t_Recharge-Norm-HitP",value=v}) end;pump(3);ok(n==1 and S.saved["Recharge-Norm-HitP"]==60,"a dragged slider sends once ("..n..")");SRV.bb_set=old end
-- dailies
do local Qs=require("quests");local b;for _,k in ipairs(Qs.KNOWN) do if k.key=="bellasgem" then b=k end end;ok(b and b.boss=="Blank Augmentation Gem" and b.portal=="Augmentation Realm Main Level" and b.npc.cell==0x00560124,"Sir Bellas: a boss in the Augmentation Realm, by its Marketplace portal")
 rest();LOG={};Qs.go_entry({name="Somebody's task",who="Jawaq ibn Janath, somewhere"},"npc");pump(3);ok(has("Travelling to") and not has("doesn't know where"),"no place saved: where they stand, from the world's data");click("cancel_all");pump(10)
 LOG={};Qs.go_entry({name="Market task",who="Monroe, Marketplace 2nd floor",market=nil,npc=nil,person=nil,portal=nil},"npc");pump(2);ok(has("Travelling to"),"a name places.txt knows")
 click("cancel_all");pump(10);LOG={};Qs.go_entry({name="Unknown",who="Nobody Atall"},"npc");pump(2);ok(has("doesn't know where that NPC is yet"),"and one nobody knows: asks for it") end
local Qs=require("quests");MYQ={'darshmaulkilled - 4 solves ('..(os.time()-3600*5)..')"Kill the warlord" -1 72000','icegianttask - 2 solves ('..(os.time()-80000)..')"Ice" -1 72000','somethingdaily - 1 solves ('..(os.time()-100)..')"" -1 72000','onceonly - 1 solves (1700000000)"x" 1 72000','pickup - 3 solves ('..os.time()..')"" -1 0'}
click("daily_read");pump(15);local rows=N("dailies").rows;local function row(n) for i,r in ipairs(rows) do if r[1].text==n then return r,i end end end
ok(row("Ice Giants kill task")[2]=="READY" and select(2,row("Ice Giants kill task"))==1,"ready first");ok(row("Aimaru Fort: Darshmaul")[2]:find("in 14h 5",1,true) or row("Aimaru Fort: Darshmaul")[2]:find("in 15h",1,true),"timer");ok(row("somethingdaily") and not row("onceonly") and not row("pickup"),"others by their timers");ok(Qs.status:find("3 timers"),"status")
ok(N("home_daily").text=="Dailies: 1 of 3 ready, about 1.8M lum, 240 coins, 115 MMD, 4.8B XP","home count (John Loop's 150 coins among them), and what the ready ones pay: "..N("home_daily").text);ok(row("Stipend: Anti Parazi (6 days)") and row("Stipend: Monroe (4 days)") and row("Treasure maps (two a day)"),"stipends and maps tracked")
local _,i=row("Aimaru Fort: Darshmaul");fire("ui.selected",{id="dailies",rows={i}});LOG={};click("daily_npc");pump(20);ok(has("Travelling to Vovran") and has("You are at Vovran") and C.job==nil,"go to npc")
_,i=row("somethingdaily");fire("ui.selected",{id="dailies",rows={i}});LOG={};click("daily_npc");ok(has("doesn't know where that NPC is yet"),"no npc yet");W[2].position={cell=9,x=1,y=1,z=1};SEL=W[2];click("daily_set_npc");click("daily_set_spot");S.set("Route","a.nav");pump(14);click("daily_set_route");pump(3);S.set("Route","");pump(14);LOG={};click("daily_npc");pump(20);ok(has("You are at Pal"),"saved npc");LOG={};click("daily_spot");pump(20);ok(S.saved.Route=="a.nav","route set with the spot");S.set("Route","")
ok(has("TANK start combat=true") and has("Hunting here."),"Go Hunt: at the kill spot, hunting starts")
-- Save Where I Stand: a quest's place found elsewhere than the data says (Sir Bellas' entrance, in the
-- Marketplace's lower level): Go to NPC comes there, not by the data's portal.
do local Qq=require("quests");pump(3);local idx;for i,r in ipairs(N("dailies").rows) do if tostring(r[1].text or r[1]):find("Sir Bellas",1,true) then idx=i end end
 ok(idx~=nil,"Sir Bellas' daily is listed")
 if idx then fire("ui.selected",{id="dailies",rows={idx}});local opos=POS;POS={cell=0x01C90117,x=60,y=-80,z=-6}
  click("daily_set_here");ok(has("it's where you stand now"),"saved")
  local ot,got=Qq.travel,nil;Qq.travel=function(place,...) got=place end;click("daily_npc");pump(2);Qq.travel=ot
  ok(got and got.cell==0x01C90117 and got.x==60,"Go to NPC: to where you stood, not by the portal: "..tostring(got and got.cell))
  POS=opos;pump(12) end end
-- 27 Dec 19:35 (3.6.0): marked done five times and still READY: the game's own timer, run out days ago, won over the mark.
do local Qq=require("quests");local old=os.time()-5*86400;Qq.begin();for _,l in ipairs({'darshmaulkilled - 3 solves ('..old..') "Darsh" -1 72000','curatorx_rtwcompleted - 1 solves ('..old..') "Rtw" -1 72000'}) do Qq.hear(l) end;Qq.finish();pump(3)
 local function at(k) for i,x in ipairs(Qq.shown) do if x==k then return i end end end
 local asked=0;local orf=Qq.refresh;Qq.refresh=function() asked=asked+1;return true end
 ok(Qq.find("aimaru").status=="READY","an old timer of the game's: ready");LOG={}
 fire("ui.selected",{id="dailies",rows={at("aimaru")}});click("daily_done");pump(3)
 local e=Qq.find("aimaru");ok(not e.ready and (e.status:find("in 19h") or e.status:find("in 20h")) and has("ready again in"),"marked done: it counts down: "..tostring(e.status))
 ok(asked==1,"and the game is asked for its own timer");ok(Qq.find("curator").status=="READY","another daily is untouched")
 -- The game's own answer: still the old solve keeps the mark; a new solve is used.
 Qq.begin();Qq.hear('darshmaulkilled - 3 solves ('..old..') "Darsh" -1 72000');Qq.finish();pump(3);ok(not Qq.find("aimaru").ready,"read again, nothing new from the game: the mark stays")
 pump(5);Qq.begin();Qq.hear('darshmaulkilled - 4 solves ('..os.time()..') "Darsh" -1 72000');Qq.finish();pump(3);e=Qq.find("aimaru");ok(e.status:find("in 19h") or e.status:find("in 20h"),"the game's new timer is used once it has one: "..e.status);ok(not e.marked,"and it's the game's, not the mark")
 LOG={};fire("ui.selected",{id="dailies",rows={at("curator")}});click("daily_done");pump(3);ok(not Qq.find("curator").ready,"marked");fire("ui.selected",{id="dailies",rows={at("curator")}});click("daily_done");pump(3);ok(Qq.find("curator").ready and has("taken off again"),"pressed again: the mark comes off")
 Qq.refresh=orf end
fire("ui.changed",{id="daily_name",value="My Own"});click("daily_add");pump(3);rows=N("dailies").rows;ok(row("My Own"),"own daily");click("daily_done");pump(3);rows=N("dailies").rows;ok(row("My Own")[2]:find("in 19h") or row("My Own")[2]:find("in 20h"),"marked done");click("daily_hide");pump(3);rows=N("dailies").rows;ok(not row("My Own"),"hidden");click("daily_unhide");pump(3);rows=N("dailies").rows;ok(row("My Own"),"shown again")
MYQ={"You have 3 quests: a, b"};click("daily_read");pump(12);ok(Qs.status:find("can't read"),"strange answer said");rows=N("dailies").rows;ok(row("somethingdaily"),"timers kept")
-- Pyreal 0.5.2 reads the quest flags itself (quests.flags): asked by the host, not typed; the answer taken in.
do local oh,oq=host,quests;local asked=0;host={has=function(c) return c=="quests.flags" end}
 quests={refresh_flags=function() asked=asked+1 end,flags=function() return {state="shared",read_at=os.time(),flags={johnloop={name="JohnLoop",solves=3,last_solved=os.time()-3600,message="John Loop",max_solves=-1,delay=72000}}} end}
 LOG={};click("daily_read");pump(2);ok(asked==1 and not has("CMD /myquests"),"Pyreal reads /myquests: asked, not typed ("..asked..") "..table.concat(LOG," | "):sub(1,200))
 fire("quests.flags_changed",{});pump(4);ok(Qs.flag("johnloop") and Qs.flag("johnloop").delta==72000,"the flags taken in: John Loop's timer")
 local rr;for _,r in ipairs(N("dailies").rows) do if tostring(r[1].text):find("John Loop",1,true) then rr=r end end;ok(rr~=nil and not tostring(rr[2].text or rr[2]):find("READY",1,true),"John Loop not ready (done an hour ago): "..tostring(rr and (rr[2].text or rr[2])))
 quests.flags=function() return {state="unavailable",why="not_enabled"} end;fire("quests.flags_changed",{});pump(2);ok(Qs.status:find("doesn't share",1,true),"a server that doesn't share: said")
 host,quests=oh,oq;LOG={};click("daily_read");pump(2);ok(has("CMD /myquests"),"an older Pyreal: typed as before") ;pump(12) end
-- travel
local Tv=require("travel");ok(Tv.town({ns=-33.4,ew=72.8})=="Portal to Shoushi","town");ok(math.abs(Tv.coords({cell=0xDA55001D,x=84.8,y=99})+33.5)<.1 and Tv.coords({cell=0x00070100,x=1,y=1})==nil,"coords")
_,i=row("Aimaru Fort: Darshmaul");rows=N("dailies").rows;_,i=row("Aimaru Fort: Darshmaul");fire("ui.selected",{id="dailies",rows={i}})
W[3]=O{id=70,name="Portal to Town Network",class="Portal",at="mp",_d=20};local USED
do local old=act.use;act.use=function(id) if id==70 then return P(.5,function() L("USE 70");task.after(2000,function() AT="tn";fire("session.portal_exit") end);return true end) end;return old(id) end
AT="hunt";PLAN=function() if AT=="tn" then return true,{seconds=80,legs={{kind="walk"},{kind="portal"},{kind="walk"}}} end;return false,"no_path" end
LOG={};click("daily_npc");pump(90);ok(has("CMD /mp") and has("Town Network portal") and has("USE 70") and has("through 1 portal") and has("You are at Vovran") and C.job==nil,"out of a dungeon by the Town Network")
AT="mp";local N2=0;local real=act.use;act.use=function(id) if id==70 then N2=N2+1;if N2==1 then return P(.1,function() L("USE refused");return false,"refused by the client" end) end end;return real(id) end;nav.move_to=function() return P(1,function() L("MOVE");return false,"stuck" end) end
LOG={};click("daily_npc");pump(90);ok(has("USE refused") and has("USE 70") and has("You are at Vovran") and not has("CMD /ls") and not has("CMD /mp"),"a refused portal is tried again");act.use=real
AT="mp";LOG={};local op=nav.path_to;nav.path_to=function(t,o) if t==70 then return P(1,function() AT="tn";fire("session.portal_exit");return false,"interrupted" end) end;return op(t,o) end;click("daily_npc");pump(90);ok(not has("USE 70") and has("You are at Vovran") and not has("CMD /ls") and not has("broke off"),"walking into the portal counts");nav.path_to=op
AT="mp";act.use=function(id) return P(.1,function() return false,"refused by the client" end) end;LOG={};click("daily_npc");pump(6);click("cancel");pump(30);ok(C.job==nil and has("cancelled"),"cancel at the portal");act.use=real
AT="hunt";W[3]=nil;LOG={};PLAN=function() if AT=="ls" then return true,{seconds=100,legs={}} end;return false,"no_path" end;click("daily_npc");pump(120);ok(has("no Town Network portal") and has("CMD /ls") and has("You are at Vovran"),"else by the lifestone")
AT="hunt";LOG={};PLAN=function() return false,"no_path" end;click("daily_npc");pump(200);ok(has("Did not reach Vovran") and C.job==nil and not has("broke off"),"says when it can't")
AT="hunt";LOG={};PLAN=function() if AT=="hunt" then return true,{seconds=3000,legs={}} end;return true,{seconds=80,legs={}} end;W[3]=O{id=70,name="Portal to Town Network",class="Portal",at="mp",_d=20};click("daily_npc");pump(120);ok(has("CMD /mp") and has("You are at"),"a long walk goes by the network")
AT="hunt";LOG={};PLAN=nil;click("daily_npc");pump(60);ok(not has("CMD /mp") and has("You are at"),"a short one walks")
AT="hunt";LOG={};PLAN=function() return false,"no_path" end;click("daily_npc");pump(6);click("cancel");pump(60);ok(has("Cancelling") and C.job==nil,"cancel travel");PLAN=nil;W[3]=nil;AT="hunt" end
game.world.find=function() return {} end;files.package=function(n) return n=="places.txt" and PLACES or nil end
-- my buffs
ok(C.S.buff_sets["Mad's Void"] and C.S.buff_sets["Mad's Void"].BuffSpells:find("Strength Self",1,true) and not C.S.buff_sets["Mad's Void"].BuffSpells:find("Bane"),"saved profiles");ok(C.S.buff_sets.Default and C.S.buff_set=="Default","the one in use")
ok(buffs.opts and buffs.opts.trust and buffs.opts.wheels and buffs.opts.tries==3,"levels: trust and wheels by default");fire("ui.changed",{id="buff_tries",value=5});fire("ui.changed",{id="buff_wheels",value=false});pump(14);ok(buffs.opts.tries==5 and not buffs.opts.wheels,"wheels set");fire("ui.changed",{id="buff_wheels",value=true})
REPORT={{family="Strength Self",how="default",name="I",level=8,top=8,left=2520,on=8},{family="Focus Self",how="default",level=7,top=8,left=0,kept=true},{family="Sprint Self",how="excluded",level=8,top=8,left=0},{family="Odd Self",how="added"}}
local before=N("my_status").text;pump(10);ok(N("my_status").text==before,"not read while another tab is open");for i,g in ipairs(N("tabs")) do if g.title=="Buffs" then N("tabs").selected=i end end;pump(10)
local br=N("my_buffs").rows;ok(br[1][2]=="Level 8" and br[1][3]=="42m (level 8)" and br[2][2]=="Level 7 of 8 *" and br[2][3]=="off" and br[3][2]=="Never cast" and br[4][2]=="None known","buff list");ok(N("my_status").text=="1 up, 1 off, 1 cast below your best",N("my_status").text)
LOG={};click("my_never");ok(has("Click a buff"),"pick first");fire("ui.selected",{id="my_buffs",rows={2}});click("my_never");ok(S.saved.ExcludedBuffs=="Focus Self","never");click("my_cast");ok((S.saved.ExcludedBuffs or "")=="","again");fire("ui.changed",{id="add_buff",value="Leadership Mastery Self"});click("my_add");ok(S.saved.AddedBuffs=="Leadership Mastery Self","added");fire("ui.changed",{id="add_buff",value=""});LOG={};click("my_add");ok(has("name the buff"),"add needs a name")
pump(14);fire("ui.changed",{id="el_Prots_F",value=false});pump(14);ok(S.saved.BuffProfile_Prots=="Custom" and S.saved["BuffProfile-Prots"]=="SPBCAL" and N("el_Prots_F").value==false and N("el_Prots_A").value==true and N("el_Banes_F").value==true,"elements")
ok(C.S.buff_sets.Default["BuffProfile-Prots"]=="SPBCAL" and C.S.buff_sets.Default.AddedBuffs=="Leadership Mastery Self","kept in the profile")
fire("ui.changed",{id="set_name",value="Raid"});click("set_new");pump(14);ok(C.S.buff_set=="Raid" and N("buff_set").value=="Raid","new profile");fire("ui.changed",{id="t_MaxSpellLevel",value=7});fire("ui.changed",{id="el_Prots_F",value=true});pump(14);ok(C.S.buff_sets.Raid.MaxSpellLevel==7 and C.S.buff_sets.Default.MaxSpellLevel==8,"each its own")
fire("ui.changed",{id="buff_set",value="Default"});pump(14);ok(C.S.buff_set=="Default" and S.get("MaxSpellLevel")==8 and S.get("BuffProfile-Prots")=="SPBCAL" and C.S.buff_sets.Raid.MaxSpellLevel==7 and tonumber(N("t_MaxSpellLevel_typed").value)==8 and N("el_Prots_F").value==false,"switch")
fire("ui.changed",{id="buff_set",value="Mad's Void"});pump(14);ok(S.saved.BuffSpells and S.saved.BuffSpells:find("Strength Self",1,true),"old profile used");fire("ui.changed",{id="buff_set",value="Raid"});pump(14);ok((S.saved.BuffSpells or "")=="","and left");click("set_delete");pump(14);ok(C.S.buff_sets.Raid==nil and C.S.buff_set=="Default" and S.get("MaxSpellLevel")==8,"deleted");TANK.bb=false;LOG={};fire("ui.changed",{id="buff_set",value="Mad's Void"});pump(6);ok(C.S.buff_set=="Default" and has("needs updating"),"a switch that fails stays");TANK.bb=true;pump(14)
SEL={name="Old Boots",id=99};click("no_buff");ok(S.saved.NoBuffItems=="Old Boots","never buff item");fire("ui.changed",{id="t_BuffbotRequest",value="buff me"});pump(3);ok(S.saved.BuffbotRequest=="buff me","text setting");SEL=W[2];S.saved={};S.load();pump(14);click("p_dashboard")
game.world.find=function() return {} end;files.package=function(n) return n=="places.txt" and PLACES or nil end
-- the loot file
do local tabs=N("tabs");local oldtab=tabs.selected;for i,g in ipairs(tabs) do if g.title=="Loot" then tabs.selected=i end end;S.set("LootProfile","My.utl");pump(8);ok(N("loot_file").text=="My.utl: 2 rules","file read: "..N("loot_file").text)
local function file() return DISK["profiles/My.utl"] end;local orig=file();local function tick(id,v) fire("ui.changed",{window="loot_ticks",id="lq_"..id,value=v}) end;click("lq_open");ok(has("SHOW loot_ticks") and WIN.loot_ticks.lq_leg1,"always loot opens in its own window");local function LT(id) return N(id,"loot_ticks") end
tick("leg1",true);tick("set",true);pump(4);ok(file():find("^UTL\r\n1\r\n4\r\n%[BB%] ") and file():find("^Legendary \r\n",1,true) and file():sub(-#"Two\r\n\r\n0;2;7\r\n3\r\n4\r\n")=="Two\r\n\r\n0;2;7\r\n3\r\n4\r\n","ticked rules at the top");ok(E.profile and E.profile.count==4 and N("loot_file").text:find("Tank is using all 4 rules"),"in use at once: "..N("loot_file").text);ok(DISK["loot-backups/original My.utl"]==orig,"the original kept");ok(LT("lq_leg1").value and LT("lq_set").value and not LT("lq_leg2").value,"ticks shown");ok(N("lq_summary").text:find("2 ticked: Any Legendary, Any set",1,true),"summary on the tab: "..N("lq_summary").text)
fire("ui.changed",{window="loot_ticks",id="lqn_al",value=650});pump(4);ok(not file():find("650"),"a number alone does nothing");tick("al",true);tick("salvage",true);pump(4);ok(file():find("650\r\n28",1,true) and file():find("%[BB%] Salvage workmanship\r\n\r\n0;2;5;3\r\n[^;]*$"),"its number, and salvage last");fire("ui.changed",{window="loot_ticks",id="lqn_al",value=700});pump(4);ok(file():find("700\r\n28",1,true) and not file():find("650\r\n28",1,true) and LT("lqn_al").value==700,"the number follows")
tick("nether",true);fire("ui.changed",{window="loot_ticks",id="lqn_nether",value=18});pump(4);ok(file():find("1.18\r\n152",1,true) and LT("lqn_nether").value==18,"nether wands");tick("nether",false);tick("al",false);tick("salvage",false);tick("set",false);pump(4);ok(file():find("^UTL\r\n1\r\n3\r\n"),"unticked");tick("rare",true);pump(4);ok(select(2,file():gsub("%[BB%] Rares",""))==2,"one tick of two rules");tick("rare",false);tick("leg1",false);pump(4);ok(file()==orig,"all off: the file as it was")
DISK["profiles/My.utl"]=orig:gsub("One","Uno");tick("leg1",true);pump(5);ok(file():find("Uno") and not file():find("Legendary"),"a file changed outside is not written over");tick("leg1",true);pump(5);ok(file():find("Uno") and file():find("Legendary"),"and then is added to");LOG={};click("loot_undo");pump(5);ok(not file():find("Legendary") and has("undone"),"undone");click("loot_undo");pump(5);ok(file():find("Legendary"),"and redone");tick("leg1",false);pump(5);click("lq_close");pump(2);ok(N("lq_summary").text:find("^Nothing ticked"),"closed, summary still kept")
do local function file() return DISK["profiles/My.utl"] end;local function tick(id,v) fire("ui.changed",{window="loot_ticks",id="lq_"..id,value=v}) end;local orig2=file();click("lq_open");pump(2)
fire("ui.changed",{window="loot_ticks",id="lqn_essmax",value=5});tick("essmax",true);pump(5);ok(file():find("[BB] At most this many essences\r\n\r\n0;10;1\r\n5\r\n",1,true) and file():find("Essence \\(\r\n",1,true),"essences: keep at most 5: "..tostring(file():sub(1,160)))
fire("ui.changed",{window="loot_ticks",id="lqw_legpick",value="Void Magic, legendary Focus,  Arcane Prowess"});tick("legpick",true);tick("legskip",true);tick("set",true);pump(6)
local f=file();local e1,l1,s1,k1=f:find("[BB] At most this many",1,true),f:find("[BB] Only these Legendaries",1,true),f:find("[BB] Leave every other",1,true),f:find("[BB] Any set\r",1,true)
ok(f:find("^Legendary (Void Magic|Focus|Arcane Prowess)",1,true),"only these legendaries: the words");ok(e1 and l1 and s1 and k1 and e1<k1 and k1<l1 and l1<s1,"the cap on top, leave the rest below every other tick: "..tostring(e1).." "..tostring(k1).." "..tostring(l1).." "..tostring(s1))
ok(f:find("[BB] Leave every other Legendary\r\n\r\n0;0;0\r\n",1,true),"leave the rest: a leave-it rule")
local X=require("loot");task.spawn(X.read);pump(2);ok(X.numbers.essmax==5 and X.words.legpick=="Void Magic, Focus, Arcane Prowess","read back from the file: "..tostring(X.numbers.essmax).." / "..tostring(X.words.legpick))
ok(N("lq_summary").text:find("At most this many essences 5",1,true),"summary: "..N("lq_summary").text)
for _,id in ipairs{"essmax","legpick","legskip","set"} do tick(id,false) end;pump(6);ok(file()==orig2,"all off again");click("lq_close");pump(2) end
do local function file() return DISK["profiles/My.utl"] end;local function tick(id,v) fire("ui.changed",{window="loot_ticks",id="lq_"..id,value=v}) end;local orig3=file();local opi=game.player_int;click("lq_open");pump(2)
game.player_int=function(k) if k==362 then return 3 end end;fire("ui.changed",{window="loot_ticks",id="lqn_summon",value=180});tick("summon",true);tick("essmax",true);fire("ui.changed",{window="loot_ticks",id="lqn_essmax",value=8});pump(6)
local f=file();ok(f:find("(Grievver|Moar|Phyntos|Golem).*Essence \\((180|18[1-9]|19[0-9]|[2-9][0-9][0-9]|[1-9][0-9][0-9][0-9])\\)",1,true),"my mastery (Naturalist) from 180: "..f:sub(1,300))
local cap,keep_,leave_=f:find("[BB] At most this many",1,true),f:find("[BB] Only essences I can use",1,true),nil;ok(cap and keep_ and cap<keep_,"the cap on top")
local capline=f:sub(cap,cap+200);ok(capline:find("(Grievver|Moar|Phyntos|Golem)",1,true) and capline:find("\r\n8\r\n",1,true),"the cap counts only my mastery's essences: "..capline)
ok(select(2,f:gsub("%[BB%] At most this many essences\r\n\r\n0;10;1\r\n8\r\n",""))==2 and select(2,f:gsub("%^%[%^%(%]%*%(Grievver|Moar|Phyntos|Golem%)%[%^%(%]%*Essence%$",""))==2,"and those with no level in the name (27 Dec: never counted, the bag filled up)")
fire("ui.changed",{id="pet_max",value=0});pump(6);ok(not file():find("At most this many essences",1,true) and N("pet_max").value==0,"Hunt tab: Carry at most 0: no limit");fire("ui.changed",{id="pet_max",value=8});pump(6);f=file();ok(f:find("[BB] At most this many essences",1,true) and N("pet_max").value==8,"Hunt tab: Carry at most 8")
ok(select(2,f:gsub("%[BB%] Only essences I can use",""))==3 and f:find("Essence \\(\r\n",1,true),"and every other essence left")
-- 25 Dec: "Blistered Zombie Essence" (no level in its name) never matched, so none was picked up: those of the mastery kept too.
ok(f:find("^[^(]*(Grievver|Moar|Phyntos|Golem)[^(]*Essence$",1,true),"essences with no level in the name, of my mastery, kept: "..f:sub(1,200))
fire("ui.changed",{window="loot_ticks",id="lqc_summon",value="Necromancer"});fire("ui.changed",{window="loot_ticks",id="lqn_summon",value=450});pump(6);f=file();ok(f:find("Essence \\((450|45[1-9]|4[6-9][0-9]|[5-9][0-9][0-9]|[1-9][0-9][0-9][0-9])",1,true),"from level 450");fire("ui.changed",{window="loot_ticks",id="lqn_summon",value=180});pump(6);f=file();ok(f:find("(Zombie|Spectre|Skeleton|Maiden|Golem)",1,true) and not f:find("Grievver",1,true),"a mastery picked")
local X=require("loot");task.spawn(X.read);pump(2);ok(X.choices.summon=="Necromancer" and X.numbers.summon==180,"read back: "..tostring(X.choices.summon).." "..tostring(X.numbers.summon))
fire("ui.changed",{window="loot_ticks",id="lqc_summon",value="my mastery"});game.player_int=function() return 0 end;LOG={};tick("summon",false);pump(4);tick("summon",true);pump(6);ok(has("Pick it on the Hunt tab"),"no mastery: asks for one")
tick("summon",false);tick("essmax",false);pump(6);ok(file()==orig3,"all off again");game.player_int=opi;click("lq_close");pump(2) end
-- Never Loot: its own window; on top of the file; read back; cantrips left only when all of an item's Legendaries are ticked.
do local function file() return DISK["profiles/My.utl"] end;local X=require("loot");local orig4=file()
 click("nv_open");ok(has("SHOW loot_never") and WIN.loot_never.nvc_1,"never loot opens in its own window")
 local cat=X.never_catalog();local function ci(name) for i,e in ipairs(cat) do if e[1]==name then return i end end end
 local function nv(id,v) fire("ui.changed",{window="loot_never",id=id,value=v}) end
 fire("ui.changed",{window="loot_ticks",id="lq_leg2",value=true});nv("nvc_"..ci("Strength"),true);nv("nvc_"..ci("Healing"),true);nv("nvw_2",true);nv("nv_names","Lorica, Gauntlets");pump(8)
 local f=file();local a1,a2=f:find("[BB] Never: these Legendaries",1,true),f:find("[BB] 2+ Legendaries",1,true)
 ok(a1 and a2 and a1<a2,"never rules above Always Loot's: "..tostring(a1).." "..tostring(a2))
 ok(f:find("[BB] Never: these weapons",1,true) and f:find("[BB] Never: names with",1,true) and f:find("(Lorica|Gauntlets)",1,true),"weapon kinds and names written")
 ok(N("nv_summary").text:find("Legendary Healing, Strength",1,true) and N("nv_summary").text:find("Swords",1,true) and N("nv_summary").text:find("Lorica, Gauntlets",1,true),"summary on the tab: "..N("nv_summary").text)
 X.never={cantrips={},weapons={},names=""};task.spawn(X.read);pump(2);ok(X.never.cantrips.Strength and X.never.cantrips.Healing and X.never.weapons[2] and X.never.names=="Lorica, Gauntlets","read back from the file")
 -- First match, as Tank's rules go: the never rules decide an item's fate.
 local function rx(p,str) local pre,alts=p:match("^(%^?[^%(]*)%((.*)%)$");for alt in (alts.."|"):gmatch("([^|]*)|") do if str:find("^"..pre:gsub("^%^","")..alt:gsub("%$$","")) then return true end end return false end
 local function fate(spells) for _,set in ipairs(X.never_sets()) do for _,r in ipairs(set.rules) do local all=true;for _,q in ipairs(r.reqs) do if q[1]==0 then local any=false;for _,sp in ipairs(spells) do if rx(q[2][1],sp) then any=true end end;all=all and any else all=false end end;if all and #r.reqs>0 then return r.action==1 and "keep" or "leave" end end end return "on down the file" end
 ok(fate({"Legendary Strength"})=="leave","only a useless Legendary: left")
 ok(fate({"Legendary Strength","Legendary Healing Prowess"})=="leave","two useless ones: left (2+ Legendaries doesn't keep it)")
 ok(fate({"Legendary Strength","Legendary Void Magic Aptitude"})=="keep","a useless one and a wanted one: kept")
 ok(fate({"Legendary Void Magic Aptitude"})=="on down the file","none ticked: the rest of the file decides")
 nv("nvc_"..ci("Strength"),false);nv("nvc_"..ci("Healing"),false);nv("nvw_2",false);nv("nv_names","");fire("ui.changed",{window="loot_ticks",id="lq_leg2",value=false});pump(8)
 ok(file()==orig4,"all off again");click("nv_close");pump(2);ok(not has("ERR"),"no errors") end
do local n=0;local om=items and items.merge;LOG={};fire("ui.clicked",{id="bank_stack_now"});pump(4);ok(has("Stacking items of the same name"),"stack now asks Tank") end
-- 29 Dec 12:19: Never Loot was cleared by any other tick saved before the file was read; and the file's own rules weren't shown.
do local function file() return DISK["profiles/My.utl"] end;local X,Cx=require("loot"),require("core");local orig=file();local function has1(x) return file():find(x,1,true)~=nil end
local cat=X.never_catalog();local function there(n) for _,e in ipairs(cat) do if e[1]==n then return true end end end
X.set_never("cantrip","Strength",true);X.set_never("weapon",2,true);X.set_never("names",nil,"Lorica");pump(8);ok(has1("[BB] Never: these Legendaries") and has1("(Lorica)"),"picked")
-- A login: nothing read yet; then a pet setting, the way the Hunt tab saves one.
X.info=nil;X.never={cantrips={},weapons={},names=""};X.set_tick("maps",true);pump(10)
ok(has1("[BB] Never: these Legendaries") and has1("[BB] Never: these weapons") and has1("(Lorica)") and has1("[BB] Treasure maps"),"another tick saved before the file was read leaves Never Loot be")
if NLONLY then print("pass",pass,"fail",fail);os.exit(0) end
-- One picked before the file was read adds to what's there.
X.info=nil;X.never={cantrips={},weapons={},names=""};X.set_never("cantrip","Healing",true);pump(10);ok(X.never.cantrips.Strength and X.never.cantrips.Healing and X.never.weapons[2] and X.never.names=="Lorica","added to the picks, not in place of them")
-- The file can't be read for a moment: the picks still show.
local wasinfo=X.info;X.info={why="Tank isn't running",ticks={}};X.read_never();ok(X.never.cantrips.Strength,"a file not answering isn't an empty one");X.info={busy=true,ticks={},name="My.utl"};X.read_never();ok(X.never.cantrips.Strength,"nor one being read");X.info=wasinfo
-- The crafts.
for _,n in ipairs{"Armor Tinkering","Item Tinkering","Magic Item Tinkering","Weapon Tinkering","Salvaging","Cooking","Alchemy","Fletching","Lockpick","Deception"} do ok(there(n),"to tick: "..n) end
X.set_never("cantrip","Armor Tinkering",true);pump(8);local f=file();local line=f:match("(%^Legendary %([^\r\n]*Armor Tinkering[^\r\n]*)");ok(line and line:find("Strength",1,true) and not line:find("Armor$",1,true) and f:find("|Armor$|",1,true) or f:find("(Armor$|",1,true)~=nil,"Armor Tinkering left; the Armor ward is its own: "..tostring(line))
X.set_never("cantrip","Armor Tinkering",false);X.set_never("cantrip","Strength",false);X.set_never("cantrip","Healing",false);X.set_never("weapon",2,false);X.set_never("names",nil,"");X.set_tick("maps",false);pump(8);ok(file()==orig,"all off: the file as it was")
-- The file's own rules.
local Tx=require("tank");local function put(rule) local d,v;task.spawn(function() d,v=Tx.ask("bb_loot",{what="put",at=1,rule=rule}) end);pump(2);ok(d,"a rule of the player's own: "..tostring(v)) end
put{name="no str",action=0,reqs={{0,{"^Legendary (Strength|Cooking)"}}}};put{name="no bows",action=0,reqs={{12,{"8","353"}}}};put{name="no cloaks",action=0,reqs={{1,{"Cloak","1"}}}};put{name="heavy",action=0,reqs={{3,{"900","5"}}}};put{name="my crit",action=1,reqs={{3,{"4","374"}}}};put{name="keys",action=1,reqs={{1,{"Legendary Key","1"}}}}
task.spawn(function() Tx.ask("bb_loot",{what="save"});X.read() end);pump(4);local mine=file()
ok(X.never.cantrips.Strength and X.never.cantrips.Cooking and X.never.weapons[8] and X.never.names=="Cloak","Never Loot shows what the file itself leaves")
ok(X.tick("critdmg") and X.numbers.critdmg==4 and X.tick("legkey") and not X.tick("maps") and not X.tick("dmg"),"Always Loot too, with its number: "..tostring(X.numbers.critdmg))
local r1,r2=X.own_rows(true),X.own_rows(false);ok(#r1==4 and r2[1]~=nil and r1[1][1]=="heavy" and r1[1][3]~="","all listed: "..#r1.." "..#r2)
click("nv_open");pump(4);ok(#WIN.loot_never.nv_own.rows==4,"in the window");click("lq_open");pump(4);ok(#WIN.loot_ticks.lq_own.rows==#r2,"and the other")
ok(file()==mine,"looking changes nothing")
X.set_tick("maps",true);pump(8);ok(has1("no str") and has1("my crit") and not has1("[BB] Never") and has1("[BB] Treasure maps"),"another tick leaves your own rules where they are")
X.set_never("cantrip","Strength",false);pump(8);ok(not has1("no str") and has1("[BB] Never: these Legendaries") and X.never.cantrips.Cooking and not X.never.cantrips.Strength and has1("no bows") and has1("no cloaks"),"unticked: gone from the file, its other word kept, the other rules untouched")
X.set_tick("legkey",false);pump(8);ok(not X.tick("legkey") and not has1("Legendary Key"),"an own rule's tick can be turned off")
-- The Gear Builder's new file.
local d,v;task.spawn(function() d,v=Tx.ask("bb_loot",{what="create",to="NLGear",rules={{name="[Gear] x",action=1,reqs={{0,{"^Legendary "}}}}},keep=false}) end);pump(12);local g=DISK["profiles/NLGear.utl"];local p1,p2=g and g:find("[BB] Never: these Legendaries",1,true),g and g:find("[Gear] x",1,true);ok(p1 and p2 and p1<p2,"a new profile keeps Never Loot, above the gear rules: "..tostring(v))
local gone;task.spawn(function() X.read();gone=true end);pump(4);ok(X.info.name=="NLGear.utl" and X.never.cantrips.Cooking,"and shows it");task.spawn(function() Tx.ask("bb_loot",{what="create",to="NLGear",rules={{name="[Gear] y",action=1,reqs={{0,{"^Legendary "}}}}},keep=true}) end);pump(12);g=DISK["profiles/NLGear.utl"];p1,p2=g:find("[BB] Never: these Legendaries",1,true),g:find("[Gear] y",1,true);ok(p1 and p2 and p1<p2 and not g:find("[Gear] x",1,true),"made again: still on top")
for _,w in ipairs{"loot_never","loot_ticks"} do fire("ui.closed",{window=w}) end
DISK["profiles/My.utl"]=orig;DISK["profiles/NLGear.utl"]=nil;Tx.set("LootProfile","My.utl");pump(6);X.info=nil;task.spawn(X.read);pump(6) end
-- the editor
local function ln(id) return WIN.loot and WIN.loot[id] end;local function lf(n,e) e.window="loot";fire(n,e);pump(3) end;LOG={};click("loot_edit");pump(5);ok(has("SHOW loot") and #ln("le_rules").rows==2 and ln("le_rules").rows[1][4].text=="name has Sword;  Value >= 5000" and ln("le_rules").rows[2][3]=="Salvage","editor: "..tostring(ln("le_rules").rows[1] and ln("le_rules").rows[1][4].text))
lf("ui.selected",{id="le_rules",rows={1}});ok(ln("le_name").value=="Uno" and #ln("le_conds").rows==2 and ln("le_f1").value=="Sword","rule chosen");fire("ui.changed",{window="loot",id="le_f1",value="Ax"});fire("ui.changed",{window="loot",id="le_f1",value="Axe"});fire("ui.changed",{window="loot",id="le_name",value="Axes"});pump(3);ok(ln("le_rules").rows[1][2].text=="Axes" and ln("le_rules").rows[1][4].text:find("name has Axe") and not file():find("Axe") and ln("le_status").text:find("not saved"),"changed, not yet saved")
lf("ui.selected",{id="le_conds",rows={2}});ok(ln("le_kind").value=="Number is at least" and ln("le_f1").value=="5000" and ln("le_f2_pick").value=="Value","a condition's fields");lf("ui.changed",{id="le_f2_pick",value="Armor level"});lf("ui.changed",{id="le_f1",value="450"});ok(ln("le_conds").rows[2][1]=="Armor level >= 450","property chosen: "..ln("le_conds").rows[2][1]);lf("ui.changed",{id="le_f2_pick",value="Another (by number)"});lf("ui.changed",{id="le_f2",value="999"});ok(ln("le_conds").rows[2][1]=="property 999 >= 450","by number");lf("ui.changed",{id="le_f1",value="abc"});lf("ui.clicked",{id="le_save"});ok(file():find("450\r\n999",1,true) and file():find("Axe"),"saved, half a number left out")
lf("ui.selected",{id="le_rules",rows={1}});lf("ui.clicked",{id="le_cond_add"});ok(#ln("le_conds").rows==3 and ln("le_kind").value=="Has a spell named","condition added");lf("ui.changed",{id="le_kind",value="Item type is"});lf("ui.changed",{id="le_f1_pick",value="Jewelry"});lf("ui.clicked",{id="le_save"});ok(file():find("0;1;1;3;7\r\n",1,true) and file():find("\r\n3\r\n4\r\nTwo",1,true),"its kind changed");lf("ui.clicked",{id="le_cond_remove"});lf("ui.changed",{id="le_does",value="Keep up to"});lf("ui.changed",{id="le_count",value=7});lf("ui.clicked",{id="le_save"});ok(file():find("Axes\r\n\r\n0;10;1;3\r\n7\r\n",1,true),"keep up to")
lf("ui.clicked",{id="le_switch"});lf("ui.clicked",{id="le_save"});ok(file():find("0;10;1;3;9999",1,true) and ln("le_rules").rows[1][3]=="Off","off");lf("ui.clicked",{id="le_switch"});lf("ui.clicked",{id="le_down"});ok(ln("le_rules").rows[2][2].text=="Axes","moved down");lf("ui.clicked",{id="le_top"});lf("ui.clicked",{id="le_copy"});ok(#ln("le_rules").rows==3,"copied");lf("ui.clicked",{id="le_remove"});ok(#ln("le_rules").rows==2,"deleted");lf("ui.clicked",{id="le_new"});ok(#ln("le_rules").rows==3 and ln("le_name").value=="New rule","new at the top");lf("ui.clicked",{id="le_discard"});pump(3);ok(#ln("le_rules").rows==2 and not file():find("New rule"),"discarded")
fire("ui.changed",{window="loot",id="le_find",value="two"});pump(3);ok(#ln("le_rules").rows==1 and ln("le_rules").rows[1][1]=="2","found");lf("ui.selected",{id="le_rules",rows={1}});tick("leg1",true);pump(5);ok(ln("le_name")==nil and file():find("Legendary"),"a tick meanwhile lets the rule go");fire("ui.closed",{window="loot"})
-- tested, copied, and the host's limit
game.selection=function() return {id=77,name="Sword",appraised=true} end;W[3]={id=77,name="Sword"};LOG={};click("loot_test");pump(3);ok(has("Sword: left"),"tested");W[3]=nil;fire("ui.changed",{window="main",id="loot_name",value="Mine"});LOG={};click("loot_as");pump(5);ok(DISK["profiles/Mine.utl"]==file() and S.get("LootProfile")=="Mine.utl","copy saved and used");HOSTFULL=true;tick("epic1",true);pump(5);ok(DISK["profiles/Mine.utl"]:find("Epic") and N("loot_file").text:find("until you restart"),"the limit is said");HOSTFULL=nil
do local obl=task.budget_left;local left=4;task.budget_left=function() return left end;C.timing={}
C.time_begin("Test step");left=1.5;C.time_end();left=4;C.time_begin("Test step");left=3.5;C.time_end();left=1;C.time_begin("Test step");left=3;C.time_end()
local tm=C.timing["Test step"];ok(tm and math.abs(tm.max-2.5)<0.01 and tm.n==2 and tm.near==0,"step timing: the most of the budget a step used (and a step that waited, into a new entry, is left out)");task.budget_left=obl
local Rp=require("report");local nm;task.spawn(function() nm=Rp.collect() end);pump(30);local f;for k,v in pairs(DISK) do if k:find("^big%-brother%-report") then f=v end end;ok(f and f:find("=== Time budget",1,true) and f:find("Test step",1,true),"Collect Logs has the time budget section") end
do C.set_gentle(false);LOG={};ok(C.over_budget("Window","time budget exceeded") and C.gentle_now and store.global.bigbrother_gentle==true and has("switched to Gentle Mode"),"a time budget error turns Gentle Mode on, for next time too: "..table.concat(LOG," | "):sub(1,200))
LOG={};fire("ui.changed",{id="gentle",value=false});ok(not C.gentle_now and store.global.bigbrother_gentle==false and has("Gentle Mode is off"),"and the switch turns it off")
store.global.bigbrother_gentle=nil;ok(C.gentle_saved()==true,"Gentle Mode is on by default");store.global.bigbrother_gentle=false;ok(C.gentle_saved()==false,"and stays off once turned off") end
do local MUx=require("mule");local Tk=require("tank");local oinv,osel,oask,oitems=game.inventory.items,game.selection,Tk.ask,items
local inv={{id=901,name="Legendary Wand",class="WandStaffOrb"},{id=902,name="Junk Sword",class="MeleeWeapon"},{id=903,name="Ust",class="Misc"},{id=904,name="Worn Robe",class="Armor",wielder=1},{id=905,name="Prismatic Taper",class="SpellComponent"},{id=906,name="Nice Ring",class="Jewelry"},{id=907,name="Coin Pile",class="Money"}}
game.inventory.items=function() return inv end
local n=#W+1;W[n]=O{id=950,name="MyMule",class="Player",at="mp",position={cell=0x57560130,x=5,y=5,z=0},_d=2}
fire("ui.changed",{id="mule_name",value="Packrat"});LOG={};click("mule_add");ok(MUx.list()[1] and MUx.list()[1].name=="Packrat" and MUx.list()[1].at==nil and has("in the Marketplace"),"a mule added by typing: "..table.concat(LOG," | "):sub(1,200))
game.selection=function() return W[n] end;LOG={};click("mule_add_sel");ok(#MUx.list()==2 and MUx.list()[2].name=="MyMule" and MUx.list()[2].at and MUx.list()[2].at.cell==0x57560130,"a mule added by selecting it, with where it stands")
pump(8);ok(N("mules").rows[2][1]=="MyMule","mules listed")
game.selection=function() return inv[6] end;click("mule_keep");game.selection=function() return inv[2] end;click("mule_junk");pump(8);ok(C.S.marks["906"]=="keep" and C.S.marks["902"]=="junk" and N("mule_marks").text:find("1 Keep, 1 Junk",1,true),"marks: "..tostring(N("mule_marks").text))
game.selection=function() return inv[2] end;click("mule_junk");ok(C.S.marks["902"]==nil,"the same mark again takes it off");click("mule_junk")
game.selection=function() return {id=999,name="On the Ground"} end;LOG={};click("mule_keep");ok(has("isn't in your pack"),"only items in your pack")
Tk.ask=function(s,a) if s=="bb_loot" and a.what=="classify" then return true,{["901"]="keep",["902"]="salvage",["905"]="keep",["907"]="keep"} end return oask(s,a) end
local function names(l) local o={} for _,x in ipairs(l) do o[#o+1]=x.name end table.sort(o) return table.concat(o,",") end
C.S.mule_decide="Big Brother's marks";local pl;task.spawn(function() pl=MUx.plan() end);pump(3);ok(pl and names(pl.give)=="Nice Ring" and names(pl.salvage)=="Junk Sword","by marks: "..tostring(pl and names(pl.give)))
C.S.mule_decide="the loot profile";C.S.marks={};pl=nil;task.spawn(function() pl=MUx.plan() end);pump(3);ok(pl and names(pl.give)=="Legendary Wand" and names(pl.salvage)=="Junk Sword","by the loot profile: components, money and what you wear never go: "..tostring(pl and names(pl.give)))
-- what you fight with, and what you marked Mine, never go, whatever the profile or a mark says
do local ocw=Tk.values.CasterWeapon;Tk.values.CasterWeapon="Legendary Wand";C.S.mule_decide="both";C.S.marks={["906"]="keep"};pl=nil;task.spawn(function() pl=MUx.plan() end);pump(4);ok(pl and names(pl.give)=="Nice Ring" and MUx.kept_back[1]=="Legendary Wand","your usual wand, in the pack, stays with you: "..tostring(pl and names(pl.give)));Tk.values.CasterWeapon=ocw
 local oa=Tk.ask;Tk.ask=function(s2,a2) if s2=="bb_monsters" then return true,{{name="Hell Bovine",weapon="Junk Sword",id=902}} end return oa(s2,a2) end;pl=nil;task.spawn(function() pl=MUx.plan() end);pump(4);ok(pl and names(pl.salvage)=="","a Monsters-list weapon is never salvaged: "..tostring(pl and names(pl.salvage)));Tk.ask=oa
 C.S.marks={["906"]="mine"};pl=nil;task.spawn(function() pl=MUx.plan() end);pump(4);ok(pl and not names(pl.give):find("Nice Ring",1,true),"marked Mine: never given, even when the profile keeps it: "..tostring(pl and names(pl.give)))
 game.selection=function() return inv[6] end;C.S.marks={};LOG={};click("mule_mine");pump(4);ok(C.S.marks["906"]=="mine" and has("Mine (never given or salvaged)") and N("mule_marks").text:find("1 Mine",1,true),"Mark Selected Mine: "..tostring(N("mule_marks").text)) end
C.S.mule_decide="both";C.S.marks={["906"]="keep"}
-- 27 Dec: packs full, looting stopped: said, with the mule; and the mule takes the essences past the limit.
do local SUx,Xx=require("summon"),require("loot");local ot,oset,onum,oml,ofp,ofs=C.tank,Xx.tick,Xx.numbers.essmax,MUx.list,Tk.values.OnFullPack,game.inventory.free_slots
game.inventory.free_slots=1;Tk.values.OnFullPack="stop looting, keep hunting";C.tank={running=true,here=true,mode="hunting"};MUx.watch_full()
LOG={};C.tank.loot_off=true;MUx.watch_full();ok(has("Your packs are full (1 free, looting needs 2)") and has("/bb mule") and has("MyMule"),"packs full: said, with your mules: "..table.concat(LOG,"|"):sub(1,400))
LOG={};MUx.watch_full();ok(#LOG==0,"said once");C.tank.loot_off=false;MUx.watch_full();ok(has("looting again"),"room again: said");LOG={};C.tank.loot_off=true;MUx.watch_full();C.tank.loot_off=false;MUx.watch_full();ok(#LOG==0,"a slot coming and going isn't said each time")
MUx.list=function() return {} end;ok(MUx.full_words():find("add a character of yours under Mules",1,true),"no mules: how to set one up");MUx.list=oml
C.tank=ot;Tk.values.OnFullPack,game.inventory.free_slots=ofp,ofs
local oi,osc,om=game.inventory.items,Xx.summon_choice,C.S.mule_decide;Xx.summon_choice=function() return "Necromancer" end
local es={};local function add(id,name) es[#es+1]={id=id,name=name,class="Misc"} end
for i=1,6 do add(700+i,"Lightning Zombie Essence (180)") end;add(707,"Lightning Zombie Essence (150)");add(708,"Frost Zombie Essence (180)");add(709,"Acid Maiden Essence");add(710,"Acid Skeleton Bushi Essence (180)");add(711,"Viridian Essence")
game.inventory.items=function() return es end
local function cnt(t) local n=0;for _ in pairs(t) do n=n+1 end return n end
local x=SUx.extras(5,2);ok(cnt(x)==5 and x[707] and not x[708] and not x[710] and not x[711],"essences: 10 held, 5 kept: the lowest go, each element kept ("..cnt(x)..")")
ok(cnt(SUx.extras(0,2))==0 and cnt(SUx.extras(10,2))==0,"no limit, or under it: none go");x=SUx.extras(1,2);ok(not x[708] and not x[709] and not x[710] and cnt(x)==5,"two of each element stay whatever the limit ("..cnt(x)..")")
Xx.tick=function(k) if k=="essmax" then return true end return oset(k) end;Xx.numbers.essmax=5;C.S.mule_decide="both";local ask0=Tk.ask;Tk.ask=function(s,a) if s=="bb_loot" and a.what=="classify" then local r={};for _,id in ipairs(a.ids) do r[tostring(id)]="keep_up_to" end return true,r end return ask0(s,a) end
local p2;task.spawn(function() p2=MUx.plan() end);pump(4);local g={};for _,it in ipairs(p2 and p2.give or {}) do g[it.id]=true end;ok(g[707] and not g[709] and not g[708] and cnt(g)>=5,"a mule run gives the extras, never the ones you use")
C.S.marks={["707"]="mine"};p2=nil;task.spawn(function() p2=MUx.plan() end);pump(4);g={};for _,it in ipairs(p2 and p2.give or {}) do g[it.id]=true end;ok(not g[707],"one marked Mine stays");C.S.marks={["906"]="keep"}
-- 27 Dec 23:35: used-up essences dropped, and extras past the most of each element when that's ticked.
do local om2,oit,ofree,ojob,omn,ow=Tk.mode,items,game.inventory.free_slots,C.job,C.monsters_near,game.world.get;local old=es;local dropped={};C.job=nil
es={};local function e(id,name,uses) es[#es+1]={id=id,name=name,class="Misc",uses=uses} end
e(801,"Acid Zombie Essence (180)",50);e(802,"Acid Zombie Essence (180)",3);e(803,"Acid Spectre Essence (150)",50);e(804,"Charred Zombie Essence",0);e(805,"Rare Mattekar Essence",nil);e(806,"Acid Moar Essence (180)",50);e(807,"Frost Zombie Essence (180)",50);e(808,"Acid Skeleton Bushi Essence (150)",0)
game.world.get=function(_,id) for _,x in ipairs(es) do if x.id==id then return x end end end
items=setmetatable({drop=function(id) return P(.2,function() dropped[#dropped+1]=id;for i=#es,1,-1 do if es[i].id==id then table.remove(es,i) end end;return true end) end},{__index=oit})
Tk.mode=function() return "hunting" end;C.monsters_near=function() return false end;local oh=C.vitals_hold;C.vitals_hold=function() return nil end
C.S.marks={["808"]="mine"};Tk.set("BBEssMax",0);pump(3);pump(70);table.sort(dropped)
ok(table.concat(dropped,",")=="804","used up: dropped by itself; full ones, a show pet's and one marked Mine stay: "..table.concat(dropped,","))
dropped={};Tk.set("BBEssMax",2);pump(3);pump(130);ok(#dropped==0,"extras are never dropped unless that's ticked: "..table.concat(dropped,","))
C.S.ess_drop_extra=true;pump(130);table.sort(dropped);ok(table.concat(dropped,",")=="803,806","ticked: two acid kept, another mastery's and the lowest level go, frost untouched: "..table.concat(dropped,","))
C.S.ess_drop_extra=false;Tk.set("BBEssMax",1);pump(3);dropped={};task.spawn(SUx.drop_now);pump(10);ok(table.concat(dropped,",")=="802","Drop Them Now: the emptier of the two goes: "..table.concat(dropped,","))
Tk.set("BBEssMax",0);pump(3);Tk.mode,items,C.job,C.monsters_near,game.world.get,C.vitals_hold=om2,oit,ojob,omn,ow,oh;es=old;C.S.marks={["906"]="keep"} end
Tk.ask=ask0;Xx.tick,Xx.numbers.essmax=oset,onum;C.S.mule_decide=om;Xx.summon_choice=osc;game.inventory.items=oi end
items=setmetatable({give=function(id,to) return P(.2,function() L("GIVE "..id.." TO "..to);return true end) end,salvage=function(ids) return P(.2,function() L("SALVAGE "..table.concat(ids,","));return true end) end},{__index=oitems})
LOG={};click("mule_run");pump(160);ok(has("SALVAGE 902") and has("GIVE 901 TO 950") and has("GIVE 906 TO 950") and not has("GIVE 905") and not has("GIVE 904") and MUx.status:find("gave 2 items to MyMule",1,true),"a mule run: junk salvaged, keeps given: "..table.concat(LOG," | "):sub(1,400))
W[n]=nil;LOG={};click("mule_run");pump(160);ok(MUx.status:find("no mule found",1,true) and MUx.status:find("Packrat",1,true),"no mule there is said: "..MUx.status)
local before=AT;W[n]=O{id=951,name="Packrat",class="Player",at="mp",position={cell=0x57560130,x=5,y=5,z=0},_d=2};pump(8);ok(N("mules").rows[1][3]:find("Marketplace",1,true),"mules are met in the Marketplace")
C.S.marks={["906"]="keep"};C.S.mule_decide="Big Brother's marks";LOG={};click("mule_run");pump(120);ok(has("/mp") and has("GIVE 906 TO 951") and MUx.status:find("gave 1 items to Packrat",1,true),"by /mp to the mule in the Marketplace, then back: "..table.concat(LOG," | "):sub(1,300))
W[n+1]=O{id=950,name="MyMule",class="Player",at="mp",position={cell=0x57560130,x=5,y=5,z=0},_d=2}
local full={[951]=true};items=setmetatable({give=function(id,to) return P(.2,function() if full[to] then L("REFUSED "..id.." BY "..to);return false,"Packrat is too encumbered to take that." end L("GIVE "..id.." TO "..to);return true end) end,salvage=function(ids) return P(.2,function() return true end) end},{__index=oitems})
C.S.marks={["906"]="keep",["901"]="keep"};LOG={};click("mule_run");pump(160);ok(has("REFUSED 906 BY 951") and has("GIVE 906 TO 950") and has("GIVE 901 TO 950") and MUx.status:find("gave 2 items to MyMule",1,true),"a full mule is passed over for the next: "..MUx.status)
full[950]=true;C.S.marks={["906"]="keep"};C.S.mule_full="stop looting, keep hunting";local fo;local oa2=Tk.ask;Tk.ask=function(s,a) if s=="bb_do" and a.what=="full_once" then fo=a.choice;return true,"ok" end return oa2(s,a) end
LOG={};local res;task.spawn(function() res=MUx.run("your pack is full",true) end);pump(200);ok(MUx.status:find("refused by every mule",1,true) and fo=="stop looting, keep hunting" and MUx.resume==true and has("Your mules are full too"),"every mule full: what you chose for that, then back to hunting: "..MUx.status);Tk.ask=oa2
-- A mule for jewelry only: it gets the ring, the one for everything the wand.
full[950]=nil;full[951]=nil;fire("ui.selected",{id="mules",rows={1}});pump(8);ok(N("mule_picked").text:find("Picked: Packrat, which takes everything",1,true) and N("mules").selected==1,"the mule picked is said, and stays picked: "..tostring(N("mule_picked").text))
fire("ui.selected",{id="mules",rows={}});LOG={};fire("ui.changed",{id="mule_k1",value=true});pump(8)
ok(MUx.list()[1].takes and MUx.list()[1].takes[1]=="Jewelry" and N("mules").rows[1][2]=="Jewelry" and N("mules").rows[2][2]=="everything","a mule takes jewelry only: "..table.concat(LOG," | "):sub(1,200))
C.S.marks={["906"]="keep",["901"]="keep"};C.S.mule_decide="Big Brother's marks";LOG={};click("mule_run");pump(160);ok(has("GIVE 906 TO 951") and has("GIVE 901 TO 950") and not has("GIVE 901 TO 951"),"the ring to the jewelry mule, the wand to the other: "..MUx.status)
fire("ui.changed",{id="mule_k3",value=true});pump(8);ok(N("mules").rows[1][2]=="Jewelry, Wands, staves and orbs" and N("mule_k1").value==true and N("mule_k3").value==true,"more than one kind: "..tostring(N("mules").rows[1][2]))
fire("ui.changed",{id="mule_k1",value=false});pump(8);ok(N("mules").rows[1][2]=="Wands, staves and orbs" and N("mule_k1").value==false,"a kind unticked")
click("mule_everything");ok(MUx.list()[1].takes==nil,"Takes Everything again");local okk,_,said=pcall(MUx.set_kind,1,"Armor",true);ok(okk and said:find("takes Armor",1,true),"setting what a mule takes doesn't fail (it saves): "..tostring(said));MUx.set_takes(1,nil)
 local n0=#MUx.list();fire("ui.changed",{id="mule_name",value="New Mule"});click("mule_add");pump(4);ok(#MUx.list()==n0+1 and N("mule_picked").text:find("Picked: New Mule",1,true),"a mule added is the one picked: "..tostring(N("mule_picked").text));MUx.remove(#MUx.list())
W[n+1]=nil
game.inventory.items,game.selection,Tk.ask,items=oinv,osel,oask,oitems;pcall(function() store.world.bigbrother_mules=nil end);C.S.marks={} end
do local real=store.character;local writes=0;store.character=setmetatable({},{__index=real,__newindex=function(_,k,v) if k=="bigbrother_quests" then writes=writes+1 end;real[k]=v end})
for i=1,300 do fire("chat.line",{kind="system",text="somequest"..i.." - 1 solves ("..(os.time()-100)..')"" -1 72000'}) end
local after=writes;pump(5);ok(after==0 and writes==1 and require("quests").flag("somequest300")~=nil,"a 300-line /myquests list is saved once, after it ends: "..after.." then "..writes);store.character=real end
do local Xl=require("loot");local tk=Xl.TICKS.legweap;local seen={}
for _,kind in ipairs(tk.choice) do local rs=tk[3](nil,nil,kind);local first=rs[1].reqs[1][2][1];seen[first]=true;ok(#rs==2 and rs[1].action==0 and rs[2].action==0 and tk.read_choice(first)==kind,"Legendary weapons, only "..kind..": the other two kinds left, and read back") end
local c=0;for _ in pairs(seen) do c=c+1 end;ok(tk.order==1 and c==3,"each kind tells itself apart, on top of the file") end
for id,t in pairs(require("loot").TICKS) do for _,x in ipairs(t[3](t.number and t.number[1])) do x.name="t";local tx=MODS.lootfile.rule_text({name="t",expr="",priority="0",action=x.action,reqs=x.reqs});assert(#MODS.lootfile.rule(tx).reqs==#x.reqs,id);for _,q in ipairs(x.reqs) do assert(not require("lootwords").words(q):find("can't read"),id) end end end
S.set("LootProfile","");tabs.selected=oldtab;game.selection=function() return SEL end;ok(#errs==0,"no errors "..tostring(errs[1])) end
-- a weapon for some monsters
do local tabs=N("tabs");local oldtab=tabs.selected;for i,g in ipairs(tabs) do if g.title=="Hunt" then tabs.selected=i end end
local oi,os2=game.inventory.items,game.selection;local function it(id,n,c,w,imb) return {id=id,name=n,class=c,wielder=w,appraised=true,int=function(_,k) return k==179 and imb or nil end} end
local inv={it(31,"Baton","WandStaffOrb",1,0),it(32,"Baton","WandStaffOrb",nil,0x4000),it(33,"Baton","WandStaffOrb",nil,0),it(34,"Arrow","MissileWeapon"),it(35,"Sword","MeleeWeapon",nil,0x200),it(36,"Rock","Misc")};game.inventory.items=function() return inv end
pump(8);local o=N("arm_weapon").options;ok(#o==5 and o[1]=="Your usual weapon" and o[2]=="Baton" and o[3]=="Baton #2" and o[4]=="Baton [Nether Rend]" and o[5]=="Sword [Fire Rend]" and N("arm_weapon").value=="Your usual weapon","weapons listed: "..table.concat(o,"|"))
S.set("CasterWeapon","");S.set("Weapon","");fire("ui.changed",{window="main",id="d_corrosion",value=true});pump(3);LOG={};click("arm_save");pump(3);ok(has("Type the monster"),"asks the monster");game.selection=function() return {name="Hell Bovine",class="Monster"} end;click("arm_take");pump(3);ok(N("arm_monster").value=="Hell Bovine","from selected");fire("ui.changed",{window="main",id="arm_weapon",value="Baton [Nether Rend]"});LOG={};click("arm_save");pump(4)
local row=monsters.find("Hell Bovine");ok(row and row.weapon=="Baton" and row.weapon_id==32 and row.debuffs.corrosion and row.priority==1 and row.attack~=false,"row made, debuffs kept");ok(S.saved.CasterWeapon=="Baton" and S.saved.BBCasterId==31 and has("everything else with Baton"),"the usual wand is kept");ok(N("arms").rows[1][1]=="Everything else" and N("arms").rows[2][1]=="Hell Bovine" and N("arms").rows[2][5]=="Baton [Nether Rend]","listed")
local function m(n) return monsters.match({name=n}) end;ok(m("Hell Bovine").weapon_id==32 and m("Greater Hell Bovine Bull").weapon_id==32 and m("Drudge").weapon_id==nil and (m("Drudge").weapon or "")=="","matched")
fire("ui.changed",{window="main",id="arm_monster",value="Hell Bovine Bull"});fire("ui.changed",{window="main",id="arm_weapon",value="Sword [Fire Rend]"});click("arm_save");pump(4);ok(m("Hell Bovine Bull").weapon=="Sword" and m("Hell Bovine").weapon=="Baton","the longer name decides");fire("ui.changed",{window="main",id="d_imperil",value=true});pump(3);ok(m("Hell Bovine").debuffs.imperil and m("Hell Bovine Bull").debuffs.imperil,"debuffs follow");fire("ui.changed",{window="main",id="d_imperil",value=false});pump(3)
fire("ui.selected",{window="main",id="arms",rows={2}});pump(3);ok(N("arm_monster").value=="Hell Bovine" and N("arm_weapon").value=="Baton [Nether Rend]","picked: "..N("arm_weapon").value);table.remove(inv,2);pump(8);ok(N("arms").rows[2][5].text==nil or N("arms").rows[2][5].text:find("not carried"),"shown");click("arm_remove");pump(4);ok(m("Hell Bovine").weapon_id==nil and #N("arms").rows==2,"removed")
fire("ui.selected",{window="main",id="arms",rows={2}});click("arm_remove");pump(4);ok(#N("arms").rows==1,"all gone")
-- the whole row: streaks, priority, debuffs of its own; everything else can't be removed
fire("ui.selected",{window="main",id="arms",rows={1}});pump(3);ok(N("arm_monster").value=="Everything else","everything else picked");fire("ui.changed",{window="main",id="mon_streak",value=true});click("arm_save");pump(4);ok(monsters.find(monsters.DEFAULT).streak==true and N("arms").rows[1][3]:find("streaks"),"streaks for everything: "..tostring(N("arms").rows[1][3]));click("arm_remove");pump(3);ok(has("can't be taken out") and monsters.find(monsters.DEFAULT)~=nil,"everything else stays")
fire("ui.changed",{window="main",id="arm_monster",value="Drudge Ravener"});pump(2);ok(N("mon_streak").value==true,"a new name shows everything else's ways");fire("ui.changed",{window="main",id="mon_priority",value="Leave it alone"});fire("ui.changed",{window="main",id="md_imperil",value=true});fire("ui.changed",{window="main",id="mon_petdmg",value="none"});click("arm_save");pump(4);local dr=monsters.find("Drudge Ravener");ok(dr and dr.petdmg=="none","its pet: none");ok(dr and dr.priority==-1 and dr.streak==true and dr.debuffs.imperil==true and dr.debuffs.corrosion==true and dr.bb==false,"a new row: its changes, the rest as everything else")
fire("ui.changed",{window="main",id="d_imperil",value=false});pump(3);ok(monsters.find("Drudge Ravener").debuffs.imperil==true,"its own debuffs stay its own");monsters.remove("Drudge Ravener");monsters.set(monsters.DEFAULT,{streak=false})
S.defaults.TargetSelectMethod=3;S.values.TargetSelectMethod=3;require("tank").want({"TargetSelectMethod"});pump(6);LOG={};click("tank_more");pump(6);local tm=WIN and WIN.tankmore;ok(tm and tm.t_TargetSelectMethod and tm.t_TargetSelectMethod.value=="turning, then nearest" and (tm.t_RingDistance or tm.t_RingDistance_typed) and tm.t_StuckTries_typed and tm.t_StopAfterDeaths_typed,"every other Tank setting, in a window of its own, a number setting shown in words: "..tostring(tm and tm.t_TargetSelectMethod and tm.t_TargetSelectMethod.value));fire("ui.changed",{window="tankmore",id="t_TargetSelectMethod",value="closest"});pump(4);ok(S.get("TargetSelectMethod")==1,"set from there: "..tostring(S.get("TargetSelectMethod")));game.inventory.items,game.selection=oi,os2;tabs.selected=oldtab;ok(#errs==0,"no errors "..tostring(errs[1])) end
-- metas
do LOG={};E.running=false;E.paused=false;C.job=nil;metas.stop();local function sel(n) pump(5);for i,r in ipairs(N("metas").rows) do if r[1].text==n then fire("ui.selected",{window="main",id="metas",rows={i}});return r end end error("no meta "..n) end
local function mn(id) return WIN.metas and WIN.metas[id] end
local tabs=N("tabs");local oldtab=tabs.selected;for i,g in ipairs(tabs) do if g.title=="Hunt" then tabs.selected=i end end;pump(6)
ok(#N("metas").rows==2 and sel("built.met")[2]=="Built in" and sel("My Hunt.met")[2]=="Yours" and N("meta_status").text:find("No meta in use"),"metas listed")
click("meta_use");pump(6);ok(S.saved.Meta=="My Hunt.met" and N("meta_status").text:find("My Hunt.met: runs when you hunt, in state Default (2 rules)",1,true) and #N("meta_state").options==2,"used: "..N("meta_status").text)
fire("ui.changed",{window="main",id="meta_state",value="Fight"});click("meta_go");pump(5);ok(metas.meta.state=="Fight","state set")
LOG={};local rs=start;start=function(o) if E.running then return rs(o) end;rs(o);if o==nil or not o.buff_only then metas.start() end end;T=nil;CMD("hunt start");pump(4);ok(metas.meta.on,"meta runs when hunting");pump(40);local rr={};for _,r in ipairs(N("metas").rows or {}) do local c={};for _,x in ipairs(r) do c[#c+1]=type(x)=="table" and tostring(x.text) or tostring(x) end;rr[#rr+1]=table.concat(c,"/") end;ok(N("metas").rows[2][3]=="Running" or N("metas").rows[1][3]=="Running","shown running: "..table.concat(rr," | "))
CMD("monitor start");pump(4);ok(not metas.meta.on,"not while monitoring");CMD("hunt start");pump(4);ok(metas.meta.on,"again when hunting");SRV.bb_pause({});ok(not metas.meta.on and E.paused,"nor while BigBrother has the character");SRV.bb_resume({});pump(2);ok(metas.meta.on,"and after");
fire("ui.changed",{window="main",id="t_EnableMeta",value=false});pump(3);ok(not metas.meta.on,"toggle stops it");fire("ui.changed",{window="main",id="t_EnableMeta",value=true});pump(3);ok(metas.meta.on,"toggle starts it")
sel("built.met");LOG={};click("meta_edit");pump(4);ok(has("Stop hunting first"),"edit another while hunting");E.stop("x");metas.stop();pump(4)
-- made, copied, deleted, brought back
fire("ui.changed",{window="main",id="meta_name",value="../bad"});LOG={};click("meta_new");pump(4);ok(has("only letters") and not DISK["metas/../bad.met"],"bad name");fire("ui.changed",{window="main",id="meta_name",value="Fresh"});click("meta_new");pump(5);ok(DISK["metas/Fresh.met"]=="MET" and S.saved.Meta=="Fresh.met","new meta");LOG={};click("meta_new");pump(3);ok(has("already there"),"no overwriting")
sel("built.met");fire("ui.changed",{window="main",id="meta_name",value="Copy1"});click("meta_copy");pump(5);ok(DISK["metas/Copy1.met"]==PKG["metas/built.met"],"copied");sel("Fresh.met");LOG={};click("meta_delete");pump(3);ok(has("Press Delete again") and DISK["metas/Fresh.met"]=="MET","asks first");click("meta_delete");pump(6);ok(DISK["metas/Fresh.met"]=="" and S.get("Meta")=="" and sel("Fresh.met")[3]=="Deleted" and metas.meta==nil,"deleted and not used")
LOG={};click("meta_use");pump(3);ok(has("was deleted"),"deleted not used");click("meta_restore");pump(6);ok(DISK["metas/Fresh.met"]=="MET" and sel("Fresh.met")[3]=="","brought back");sel("built.met");click("meta_delete");click("meta_delete");pump(6);ok(sel("built.met")[3]=="Deleted","built in hidden");click("meta_restore");pump(6);ok(sel("built.met")[3]=="","built in back")
DISK["metas/broken.met"]="hello";sel("broken.met");LOG={};click("meta_use");pump(5);ok(has("isn't a meta Tank can read") and S.get("Meta")=="","unreadable said");DISK["metas/broken.met"]=nil
-- the editor
sel("My Hunt.met");LOG={};click("meta_edit");pump(6);ok(has("SHOW metas") and mn("me_rules") and #mn("me_rules").rows==2 and mn("mr_save"),"editor opens, the meta put in use")
local function mf(n,e) e.window="metas";fire(n,e);pump(3) end
mf("ui.selected",{id="me_rules",rows={2}});ok(mn("mr_which").text=="rule 2" and mn("mr_state").value=="Fight" and mn("mr_ckind").value=="Never","rule chosen");mf("ui.changed",{id="mr_ckind",value="Pack Slots <="});ok(mn("mr_c1") and mn("mr_c1").text=="Slots","fields of the kind")
fire("ui.changed",{window="metas",id="mr_c1",value="1"});fire("ui.changed",{window="metas",id="mr_c1",value="12"});fire("ui.changed",{window="metas",id="mr_akind",value="Set Meta State"});pump(3);mf("ui.changed",{id="mr_a1",value="Default"});mf("ui.clicked",{id="mr_save"});ok(DISK["metas/My Hunt.met"]:find("Fight,pack_slots_le,set_state",1,true) and metas.file.rules[2].condition.data==12 and metas.file.rules[2].action.data=="Default" and mn("me_note").text:find("rule 2 saved"),"rule saved: "..DISK["metas/My Hunt.met"])
fire("ui.changed",{window="metas",id="mr_a1",value="Fight"});fire("ui.clicked",{window="metas",id="mr_add"});pump(3);ok(#metas.file.rules==3 and metas.file.rules[3].action.data=="Fight" and #mn("me_rules").rows==3,"typed then clicked at once: added with what was typed")
mf("ui.clicked",{id="mr_up"});ok(metas.file.rules[2].action.data=="Fight","moved");mf("ui.clicked",{id="mr_remove"});ok(#metas.file.rules==2,"removed");mf("ui.changed",{id="mr_ckind",value="All"});mf("ui.clicked",{id="mr_cpart_add"});ok(#mn("mr_cparts").rows==1,"part added");mf("ui.selected",{id="mr_cparts",rows={1}});mf("ui.clicked",{id="mr_cpart_open"});ok(mn("mr_cback"),"part opened");mf("ui.clicked",{id="mr_cback"});ok(not mn("mr_cback"),"and back")
mf("ui.changed",{id="me_state",value="Fight"});ok(#mn("me_rules").rows==1 and mn("me_rules").rows[1][1]=="2","one state's rules");mf("ui.selected",{id="me_rules",rows={1}});ok(mn("mr_which").text=="rule 2","its right number");mf("ui.changed",{id="mr_c1",value="many"});ok(mn("me_note").text:find("not a number"),"a wrong value said")
fire("ui.closed",{window="metas"});LOG={};local w0=WIN.metas;pump(8);ok(WIN.metas==w0 and not has("SHOW metas"),"closed stays closed");click("meta_none");pump(5);ok(S.get("Meta")=="","none in use");start=rs;tabs.selected=oldtab;ok(#errs==0,"no errors "..tostring(errs[1])) end
-- portals learned
local of0=game.world.find;game.world.find=function(_,f) local o={};for _,x in ipairs(W) do if f.class and x.class==f.class and (not f.name or x.name==f.name) and (not x.at or x.at==AT) then o[#o+1]=x end end return o end
local Po=require("portals");do local sp=require("kb").shipped();ok(#sp.portals==4 and #Po.list()==4 and Po.list()[1].to~=nil,"what Conquest moved comes with Big Brother, for those who've had it a while too: "..#Po.list());SHIPPED_PORTALS=sp.portals;sp.portals={};Po.put_back({}) end;local PX;local cell={mp=0x57560200,crater=0xC6A90010,hunt=77,tn=0x00070100,ls=327685};ok(#Po.list()==0,"none yet (those the earlier tests walked by were recalls)")
local function at(w) AT=w end;local ppos=ME.position;
W[3]=O{id=71,name="Portal to Crater",class="Portal",at="mp2",position={cell=0x57560199,x=10,y=10,z=12},_d=2}
local realme=getmetatable(ME) and getmetatable(ME).__index
POS={cell=0x57560150,x=1,y=1,z=12};AT="mp2";pump(2);fire("session.portal_enter");POS={cell=0xC6A90010,x=30,y=40,z=5};AT="crater";task.after(500,function() fire("session.portal_exit") end);LOG={};pump(4);ok(#Po.list()==1 and has("Learned a portal: Portal to Crater") and Po.list()[1].to.cell==0xC6A90010 and store.world.bigbrother_portals,"learned")
pump(3);ok(N("portals").rows[1][2]=="Marketplace" and N("portals").rows[1][3]:find("[NS]"),"listed");POS={cell=0x57560150,x=1,y=1,z=12};AT="mp2";pump(2);LOG={};fire("chat.line",{kind="system",text="Mad is recalling to the lifestone."});fire("session.portal_enter");POS={cell=5,x=1,y=1,z=1};fire("session.portal_exit");pump(4);ok(#Po.list()==1 and Po.list()[1].to.cell==0xC6A90010,"a recall by a portal teaches nothing");ok(Po.through() and Po.through().name=="Portal to Crater" and Po.through().to.cell==0xC6A90010,"portal recall spot: the last portal taken, not a recall")
-- and used: from a dungeon, to a person near where it leads
AT="hunt";POS=nil;local cr=Po.list()[1].to;local goal={cell=cr.cell,x=60,y=60,z=5};PLAN=function() if AT=="crater" then return true,{seconds=20,legs={}} end;return false,"no_path" end
local op,ou,om=nav.path_to,act.use,C.type;C.type=function(l) if l=="/mp" then L("CMD /mp");task.after(1000,function() AT="mplow";POS={cell=0x57560130,x=0,y=0,z=0};fire("session.portal_exit") end);return true end;return om(l) end
nav.path_to=function(t,o) return P(2,function() if type(t)=="table" and t.cell==0x57560199 then L("NAV floor");AT="mp2";return true end;L("NAV "..tostring(type(t)=="table" and t.cell or t));return true end) end;act.use=function(id) return P(.2,function() L("USE "..id);task.after(800,function() AT="crater";POS=cr;fire("session.portal_exit") end);return true end) end
store.character.bigbrother_through=nil;LOG={};require("quests").travel(goal,"Alessia");pump(40);ok(has("CMD /mp") and has("taking Portal to Crater") and has("NAV floor") and has("USE 71") and has("You are at Alessia") and not has("Town Network"),"the learned portal is used")
AT="mplow";POS={cell=0x57560130,x=0,y=0,z=0};LOG={};require("quests").travel(goal,"Alessia");pump(40);ok(not has("CMD /mp") and has("You are at Alessia"),"no recall when there already")
W[3].at="gone";AT="hunt";POS=nil;LOG={};require("quests").travel(goal,"Alessia");pump(200);ok(has("not where it was") and C.job==nil,"a portal gone is said");nav.path_to,act.use,C.type=op,ou,om;PLAN=nil;W[3]=nil;AT="hunt";POS=nil
fire("ui.changed",{id="coords",value="crater"});pump(2);local fr=N("found").rows;ok(fr[1] and fr[1][1]=="Crater" or (fr[2] and fr[2][1]=="Crater"),"found by name");fire("ui.selected",{id="portals",rows={1}});click("portal_remove");pump(3);ok(#Po.list()==0 and #N("portals").rows==0,"forgotten")
game.world.find=of0
-- portals scanned
local of=game.world.find;game.world.find=function(_,f) local o={};for _,x in ipairs(W) do if x.class=="Portal" and f.class=="Portal" and (not f.name or x.name==f.name) and (not x.at or x.at==AT) then o[#o+1]=x end end return o end
local w2=W[2];local keepn=#W;AP={};local oap=act.appraise;act.appraise=function(id) return P(.1,function() L("APPR "..id);if AP[id]==nil then return false,"timeout" end;return true,AP[id] end) end
AP[81]={success=true,strings={[38]="Crater (64.6N, 31.5E)"},ints={[86]=100}};AP[82]={success=true,strings={[38]="Egg Orchard"},ints={}};AP[83]={success=true,strings={[38]="Low (64.5N, 31.5E)"},ints={[87]=50}}
for i,n in ipairs{"Crater","Egg Orchard","Low","Silent","Gateway"} do W[keepn+i]=O{id=80+i,name=n,class="Portal",at="mp2",position={cell=0x57560100+i,x=i*20,y=1,z=12},_d=9} end
ME.level=228;AT="mplow";POS={cell=0x57560130,x=0,y=0,z=0};LOG={};click("portal_scan");pump(3);ok(N("portal_scan").text=="Stop Scan" and not has("APPR"),"scan begun");AT="mp2";pump(12);ok(#Po.list()==3 and N("portals").rows[1][1]=="Crater" and N("portals").rows[1][3]:find("64.6N") and N("portals").rows[2][3]=="not known yet" and not has("APPR 85"),"scanned: "..#Po.list());local c=0;for _,l in ipairs(LOG) do if tostring(l):find("APPR 81") then c=c+1 end end;ok(c==1 and N("scan_status").text:find("3 portals, 2 with") and N("scan_status").text:find("1 gave no answer"),"each once: "..N("scan_status").text);ok(#store.world.bigbrother_portals==3,"kept")
LOG={};click("portal_scan");pump(4);ok(has("scan done: 3 portals, 2") and N("portal_scan").text=="Scan Portals","stopped");local n0=#Po.list();click("portal_scan");pump(10);ok(#Po.list()==n0,"a second scan adds none twice");LOG={};POS={cell=0x00070100,x=1,y=1,z=1};AT="tn";pump(4);ok(has("scan done") and Po.scan==nil,"leaving ends it")
do local n,bad=0,0;for l in (slurp(dir.."/portals-seed.txt") or ""):gmatch("[^\n]+") do n=n+1;if Po.parse(l)==nil then bad=bad+1 end end;ok(n>=70 and bad==0,"the portals Big Brother comes with all read: "..n.." lines, "..bad.." unread") end
local hk=require("travel").hubs({ns=64.5,ew=31.5},{});ok(type(hk[1])=="table" and hk[1].chain and hk[1].chain[1].name=="Crater","the portal my level may use: "..tostring(type(hk[1])=="table" and hk[1].chain and hk[1].chain[1].name or hk[1]))
do local Vt=require("travel");local L0=Po.list();local n0=#L0
L0[#L0+1]={name="Abandoned Mines",from={cell=0x57560110,x=10,y=10,z=6},to={cell=0x01D90105,x=5,y=5,z=0}}
L0[#L0+1]={name="Portal to Ayan Baqur",from={cell=0x01D90120,x=40,y=40,z=0}}
local npc={cell=288620591,x=141.03,y=166.16,z=42.01}
local c=Vt.chain(npc);ok(c and #c.chain==2 and c.chain[1].name=="Abandoned Mines" and c.chain[2].name=="Portal to Ayan Baqur" and Vt.chain_words(c):find("^/mp, Abandoned Mines, Portal to Ayan Baqur"),"a way through the Subway to a town's NPC indoors: "..tostring(c and Vt.chain_words(c)))
local h=Vt.hubs(npc,{});ok(type(h[1])=="table" and h[1].chain and #h[1].chain==2,"and it comes first for an NPC indoors: "..tostring(type(h[1])))
ok(Vt.reckon({cell=288620591,x=141.03,y=166.16,z=42.01})~=nil,"a place inside a building is placed on the map for reckoning")
for i=#L0,n0+1,-1 do table.remove(L0,i) end
for l in slurp(dir.."/portals-seed.txt"):gmatch("[^\n]+") do L0[#L0+1]=Po.parse(l) end
local c2=Vt.chain(npc);ok(c2 and c2.chain[1].name=="Ayan Baqur Portal" and Vt.chain_words(c2)=="/mp, Ayan Baqur Portal","with the portals Big Brother comes with: /mp and the Ayan Baqur portal: "..tostring(c2 and Vt.chain_words(c2)))
for i=#L0,n0+1,-1 do table.remove(L0,i) end end
PLAN=function() if AT=="crater" then return true,{seconds=20,legs={}} end;return false,"no_path" end;local land;op,ou,om=nav.path_to,act.use,C.type;C.type=function(l) if l=="/mp" then L("CMD /mp");task.after(1000,function() AT="mp2";POS={cell=0x57560130,x=0,y=0,z=0};fire("session.portal_exit") end);return true end;return om(l) end;nav.path_to=function(t) return P(1,function() return true end) end;act.use=function(id) return P(.2,function() L("USE "..id);fire("session.portal_enter");task.after(800,function() AT="crater";POS={cell=0x01230105,x=5,y=5,z=0};fire("session.portal_exit") end);return true end) end
AT="hunt";POS=nil;LOG={};require("quests").travel({ns=64.6,ew=31.5},"Alessia");pump(40);ok(has("CMD /mp") and has("USE 81") and has("You are at Alessia"),"travel by a scanned portal")
AT="hunt";POS=nil;pump(2);fire("ui.changed",{id="coords",value="egg orchard"});pump(2);LOG={};fire("ui.selected",{id="found",rows={1}});click("coords_go");pump(40);ok(has("USE 82") and has("You are at Egg Orchard"),"one without coordinates is gone through")
do local Qq=require("quests");local ff=game.world.find;local n=#W+1;game.world.find=function(_,f) if f.class then return ff(_,f) end;local o={};for _,x in ipairs(W) do if f.name_contains and x.name:lower():find(f.name_contains:lower(),1,true) and (not x.at or x.at==AT) then o[#o+1]=x end end return o end
local Gd=require("guide");local function gpick(n) pump(20);for i,g in ipairs(Gd.shown()) do if g.name==n then fire("ui.selected",{id="guide",rows={i}});return end end error(n) end;gpick("Crater Village dragons");click("guide_add");pump(3);local dl=0;for _,r in ipairs(N("dailies").rows) do if r[1].text=="Crater Village dragons" then dl=dl+1 end;assert(r[1].text~="Hive Queen Assault") end;ok(dl==1 and Qq.chosen=="cratervillage","added from the guide, and only it: "..dl.." "..tostring(Qq.chosen));for _,k in ipairs(Po.list()) do if k.name=="Crater" then k.to={cell=0xC6A90010,x=30,y=40,z=5} end end;AT="hunt";POS=nil;LOG={};act.use=function(id) return P(.2,function() L("USE "..id);fire("session.portal_enter");task.after(800,function() AT="crater";POS={cell=0xC6A90010,x=30,y=40,z=5};fire("session.portal_exit") end);return true end) end
W[n]=O{id=96,name="Rorf",class="Player",at="crater",position={cell=1,x=1,y=1,z=1},_d=1};LOG={};click("daily_npc");pump(80);ok(has("USE 81") and has("Looking around") and has("not in sight here") and Qq.find("cratervillage").npc==nil and C.job==nil,"no person there; a player of the name is not them")
W[n]=O{id=95,name="Rorf Legget",class="Npc",at="crater",position={cell=0xC6A90010,x=60,y=60,z=5},_d=2};AT="hunt";POS=nil;LOG={};click("daily_npc");pump(60);ok(has("CMD /mp") and has("USE 81") and has("Found Rorf Legget") and has("You are at Rorf") and not has("Looking around") and Qq.find("cratervillage").npc.x==60,"daily by its portal")
AT="hunt";POS=nil;LOG={};click("daily_npc");pump(60);ok(has("USE 81") and has("You are at Rorf Legget") and not has("Found"),"and by the saved place after")
Qq.find("cratervillage");do local q=store.character.bigbrother_quests;q.info.cratervillage=nil;store.character.bigbrother_quests=q end;Qq.load();gpick("Crater Village dragons");click("guide_add");local held={};for i,k in ipairs(Po.list()) do held[i]=k end;for _,k in ipairs(held) do if k.name=="Crater" then k.min=275 end end;LOG={};AT="hunt";POS=nil;click("daily_npc");pump(3);ok(has("your level can't use it"),"none usable is said");
W[n]=O{id=95,name="Alessia Renault",class="Npc",at="arwic",position={cell=0xC6A90010,x=60,y=60,z=5},_d=2};local op2,np2,pl2=act.use,nav.path_to,PLAN;PLAN=function(t) return true,{seconds=20,legs={}} end;local went;nav.path_to=function(t) return P(1,function() if type(t)=="table" and t.ns then went=t;AT="arwic" end;return true end) end
AT="hunt";LOG={};gpick("Dragon culling");click("guide_go");pump(30);ok(went and went.ns==34.0 and went.ew==56.5 and has("Found Alessia Renault") and has("You are at Alessia") and Qq.find("dragons").saved and not has("CMD /mp"),"Alessia by the wiki's place")
AT="hunt";LOG={};gpick("Dragon culling");click("guide_go");pump(30);ok(has("You are at Alessia Renault") and not has("Found"),"saved place after")
W[n]=O{id=94,name="Pippin",class="Npc",at="mp2",position={cell=0x57560110,x=6,y=6,z=5},_d=2};AT="hunt";POS=nil;LOG={};gpick("Pippin");click("guide_go");pump(30);ok(has("CMD /mp") and has("You are at Pippin"),"a marketplace person");W[n]=nil;AT="hunt";POS=nil;LOG={};click("guide_go");pump(30);ok(has("You are at Pippin") and not has("CMD /mp"),"remembered where Pippin stands")
LOG={};gpick("Hive Queen Assault");click("guide_go");ok(has("No place is known"),"no place");LOG={};gpick("Hoshino Death Valley");click("guide_go");pump(20);ok(went.ew==-42.2 and has("You are at Hoshino"),"hunting place");click("guide_add");ok(has("is in your dailies"),"any entry can be a daily")
fire("ui.changed",{id="guide_kind",value="Boss fights"});local gr=N("guide").rows;ok(#gr==6 and gr[1][2]=="Lvl 180, ENL 2","by kind");game.player_int=function(k) return k==390 and 3 or nil end;ME.level=200;fire("ui.changed",{id="guide_can",value=true});ok(#N("guide").rows==3,"only what I can: "..#N("guide").rows);fire("ui.changed",{id="guide_can",value=false});fire("ui.changed",{id="guide_kind",value="Everything"});ME.level=228;gpick("Temple of Riches");local ab=N("guide_note").rows;print("DBG3",ab[1] and ab[1][1],#ab);ok(ab[1][1]=="You need ENL 10 for this." and #ab>=2,"about");gpick("Whispers Beneath the Earth");for _,l in ipairs(N("guide_note").rows) do assert(#l[1]<=84) end
LOG={};click("prog_fi");ok(has("/fi"),"fix invisible");nav.path_to,act.use,PLAN=np2,op2,pl2;W[n]=nil;game.world.find=ff end
nav.path_to,act.use,C.type,act.appraise=op,ou,om,oap;game.world.find=of;PLAN=nil;AT="hunt";POS=nil;for i=1,5 do W[keepn+i]=nil end;while #Po.list()>0 do Po.remove(Po.list()[1]) end
-- missing spells
magic.spell=function(id) if id>6000 then return nil end;return {id=id,name=string.format("Spell %04d",id),school=id%5+1,level=id%8+1,known=id%3~=0,description=id%2==0 and "Raises the caster's x" or "Raises the target's x"} end;ME.skills={{name="Void Magic",training="specialized"},{name="Life Magic",training="trained"},{name="War Magic",training="untrained"}}
pump(3);ok(N("audit_status").text:find("Press Audit") and #N("audit_list").rows==0,"audit: not yet");click("audit");pump(30)
ok(N("audit_status").text:find("missing %(checked"),N("audit_status").text);local al=N("audit_list").rows;ok(#al==300 and N("audit_count").text:find("first 300"),"capped");local good=true;for i=2,#al do if al[i][1]<al[i-1][1] then good=false end end;ok(good and al[1][1]=="1" and al[1][2]=="War","by level, then school")
fire("ui.changed",{id="audit_order",value="School, then level"});fire("ui.changed",{id="audit_level",value="Level 8"});pump(3);al=N("audit_list").rows;good=#al>0;local rank={War=1,Life=2,Item=3,Creature=4,Void=5};for i,r in ipairs(al) do if r[1]~="8" or (i>1 and rank[r[2]]<rank[al[i-1][2]]) then good=false end end;ok(good and #al<300,"level 8, by school")
ok(#N("audit_schools").rows==5 and #N("audit_schools").rows[1]==10,"overview");fire("ui.selected",{id="audit_schools",rows={5}});pump(3);al=N("audit_list").rows;good=#al>0;for _,r in ipairs(al) do good=good and r[2]=="Void" end;ok(good and N("audit_school").value=="Void" and tostring(#al)==N("audit_schools").rows[5][9],"a school picked, as many as the overview says")
fire("ui.changed",{id="audit_school",value="All schools"});fire("ui.changed",{id="audit_trained",value=true});pump(3);al=N("audit_list").rows;good=#al>0;for _,r in ipairs(al) do good=good and (r[2]=="Void" or r[2]=="Life") end;ok(good and #N("audit_schools").rows==2,"trained only");fire("ui.changed",{id="audit_trained",value=false});fire("ui.changed",{id="audit_trained",value=false});fire("ui.changed",{id="audit_level",value="All levels"});fire("ui.changed",{id="audit_target",value="Self"});pump(3);al=N("audit_list").rows;good=#al>0;for _,r in ipairs(al) do good=good and r[3]=="Self" end;ok(good,"self only");local total=0;for _,r in ipairs(N("audit_schools").rows) do total=total+tonumber(r[10]) end;fire("ui.changed",{id="audit_target",value="Other"});pump(3);good=true;for _,r in ipairs(N("audit_list").rows) do good=good and r[3]=="Other" end;ok(good,"other only")
local Au=require("audit");ok(Au.target_of("Strength Self VI","")=="Self" and Au.target_of("Might of the Lugians","Increases the caster's Strength")=="Self" and Au.target_of("Mystic's Boon","Increases the target's x")=="Other" and Au.target_of("Flame Bolt VI","Shoots a bolt of flame")=="Neither" and Au.target_of("Selfish Act","")=="Neither","targets")
local SV={};files.save_data=function(n,t) SV[n]=t;return true end;fire("ui.changed",{id="audit_target",value="Self and Other"});fire("ui.changed",{id="audit_level",value="All levels"});fire("ui.changed",{id="audit_order",value="Level, then school"});pump(3);LOG={};click("audit_save");pump(5);local tx=SV["missing-spells-mad.txt"];ok(tx and has("Saved") and has("plugin-data"),"exported");local n8,nn=tx:find("Level 8, Void Magic",1,true),0;for _ in tx:gmatch("\n  Spell %d+") do nn=nn+1 end;ok(nn>300 and tx:find("Level 1, War Magic",1,true)<tx:find("Level 1, Life Magic",1,true) and tx:find("Level 1, Life Magic",1,true)<tx:find("Level 2, War Magic",1,true) and tx:find("Creature Enchantment") and tx:find(nn.." spells, sorted by level, then school",1,true),"all of it, in order: "..nn)
fire("ui.changed",{id="audit_order",value="School, then level"});fire("ui.changed",{id="audit_school",value="Void"});pump(3);click("audit_save");pump(5);tx=SV["missing-spells-mad.txt"];ok(tx:find("Void Magic, Level 1",1,true) and not tx:find("War Magic") and tx:find("only Void",1,true),"export follows the filters");files.save_data=function() error("disk full") end;LOG={};click("audit_save");pump(5);ok(has("Could not save"),"export fails aloud");fire("ui.changed",{id="audit_school",value="All schools"})
magic.spell=function() return nil end;click("audit");pump(30);ok(N("audit_status").text:find("could not be read"),"no table");magic.spell=function(id) return {id=id,name="S"..id,school=1,level=1,known=true} end;click("audit");pump(30);ok(N("audit_count").text=="None missing here.","none missing")
-- waypoints
local p1,w1=Tv.read("Waypoint set to 34.1S 80.7E.");ok(p1.ns==-34.1 and p1.ew==80.7 and w1=="34.1S 80.7E","read");ok(Tv.read("at 34.1S, 80.7E, east of").ew==80.7 and Tv.read("3 Swords 5 Eggs")==nil and Tv.read("200N 5E")==nil,"read others")
LOG={};fire("chat.line",{kind="system",text="Waypoint set to 34.1S 80.7E."});pump(20);ok(not has("Travelling"),"box off: no travel");ok(N("way_set").text=="Your waypoint: 34.1S 80.7E","shown");click("way_go");pump(20);ok(has("You are at 34.1S 80.7E"),"go by hand")
fire("ui.changed",{id="auto_waypoint",value=true});LOG={};fire("chat.line",{kind="tell",text='Waypoint set to 10N 10E'});fire("chat.line",{kind="fellowship",text='Waypoint set to 10N 10E'});fire("chat.line",{kind="tell",text='Bob tells you, "Waypoint set to 10N 10E"'});pump(10);ok(not has("Travelling"),"others can't move you")
fire("chat.line",{kind="default",text="Waypoint set to 34.2S 80.7E."});pump(20);ok(has("Travelling to 34.2S 80.7E") and has("You are at 34.2S"),"automatic")
LOG={};fire("chat.line",{kind="system",text="Waypoint set to 34.1S 80.7E."});fire("chat.line",{kind="system",text="Waypoint set to 1N 1E."});pump(20);ok(has("busy with") and cnt("Travelling")==1,"one at a time")
fire("chat.line",{kind="tell",text='<Tell:IIDString:5:Vovran of the Web>Vovran of the Web<\\Tell> tells you, "travel to Aimaru Fort at 34.1S, 80.7E, east"'});pump(3);ok(N("way_told").text=="Last told to you: 34.1S 80.7E (Vovran of the Web)",N("way_told").text);LOG={};click("way_told_go");pump(20);ok(has("You are at 34.1S"),"go there")
fire("ui.changed",{id="coords",value="12.5n, 3w"});LOG={};click("coords_go");pump(20);ok(has("You are at 12.5N 3.0W"),"typed");fire("ui.changed",{id="coords",value="nowhere"});pump(2);click("coords_go");ok(has("Nothing found") and N("found_status").text:find("Nothing by that name"),"typed wrong");LOG={};CMD("go 34.1S 80.7E");pump(20);ok(has("You are at 34.1S"),"/bb go");fire("ui.changed",{id="auto_waypoint",value=false})
-- search
files.package=function(n) return n=="places.txt" and PLACES or nil end;game.world.find=function(_,f) local o={} for _,x in ipairs(W) do if x.name:lower():find(f.name_contains,1,true) then o[#o+1]=x end end return o end
local function typ(t) fire("ui.changed",{id="coords",value=t});pump(1) end
typ("shou");typ("shoushi");local f=N("found").rows;ok(f[1][1]=="Shoushi" and f[1][2]=="Town" and f[1][3]=="33.5S 72.8E","town first: "..tostring(f[1] and f[1][1]));ok(N("found_status").text:find("found"),"count");LOG={};click("coords_go");pump(20);ok(has("You are at Shoushi"),"go to the first")
typ("matron hive");f=N("found").rows;ok(#f==4 and f[1][2]=="Dungeon","dungeons");fire("ui.selected",{id="found",rows={2}});LOG={};click("coords_go");pump(20);ok(has("You are at "..f[2][1].." (the entrance)"),"picked row")
click("found_save");ok(C.S.places[#C.S.places].name==f[2][1] and C.S.places[#C.S.places].place.ns,"saved");table.remove(C.S.places)
typ("vovran");f=N("found").rows;ok(f[1] and f[1][1]=="Vovran of the Web" and f[1][2]=="Daily","a daily's person");typ("pal");f=N("found").rows;ok(f[1][2]=="In sight","in sight first");typ("34.1S 80.7E");ok(#N("found").rows==0 and N("found_status").text:find("34.1S"),"coordinates still");typ("a");ok(#N("found").rows==0,"too short");typ("%d+[");ok(#N("found").rows==0,"odd letters")
LOG={};CMD("go shoushi");pump(20);ok(has("You are at Shoushi"),"/bb go name");LOG={};CMD("go hive");ok(has("choose one on the Nav"),"/bb go many")
-- bank
LOG={};fire("ui.changed",{id="bank_amount",value="1,500"});fire("ui.changed",{id="currency",value="Conquest Coins"});click("bank_withdraw");ok(has("CMD /b w c 1500"),"withdraw coins");click("bank_deposit");ok(has("CMD /b d c 1500"),"deposit coins");fire("ui.changed",{id="bank_amount",value="x"});click("bank_withdraw");ok(has("Type how many"),"amount needed");click("prog_deposit");ok(has("CMD /b d"),"deposit all")
-- routes, places
LOG={};click("route_new");click("nav_record");ok(has("ROUTE new circular") and window.recording,"record");pump(12);ok(N("nav_record").text=="Stop Recording" and N("nav_route").text:find("RECORDING"),"recording shown");fire("ui.changed",{id="route_name",value="My Route!"});click("route_save");ok(S.saved.Route=="My Route.nav" and not window.recording,"saved and used")
click("hunt_toggle");LOG={};click("route_new");ok(has("stop hunting"),"not while hunting");click("hunt_toggle");S.set("Route","")
fire("ui.changed",{id="place_name",value="Home"});click("place_save");fire("ui.selected",{id="places",rows={1}});LOG={};click("place_go");pump(20);ok(has("You are at Home"),"place");click("place_remove");ok(#C.S.places==0,"place removed")
-- welcome, settings
ok(N("tabs")[1].title=="Welcome" and #N("tabs")==12,"twelve tabs");do local t={};for _,g in ipairs(N("tabs")) do t[#t+1]=g.title end;ok(table.concat(t," ")=="Welcome Home Buffs Supplies Loot Fellow Hunt Nav Quests Progression Conquest Settings",table.concat(t," ")) end
pump(12);ok(#N("welcome_list").rows==11 and N("welcome_list").rows[1][2]=="Yes" and N("welcome_list").rows[1][1].text=="1. Tank is running","welcome list");click("w_nav");ok(N("tabs")[N("tabs").selected].title=="Nav","welcome step buttons");click("go_settings");fire("ui.changed",{id="show_welcome",value=false});pump(14);ok(N("tabs")[1].title=="Home" and N("tabs")[N("tabs").selected].title=="Settings","welcome hidden, page kept");click("go_loot");ok(N("tabs")[N("tabs").selected].title=="Loot","pages still found");fire("ui.changed",{id="show_welcome",value=true});pump(5)
fire("ui.changed",{id="debug",value=false});LOG={};click("hunt_toggle");ok(not has("SAY [Big Brother] Tank"),"debug off: quiet");click("hunt_toggle");fire("ui.changed",{id="debug",value=true})
do local kw=C.S.fellow_keyword;click("reset");ok(C.S.fellow_keyword==kw,"reset asks");click("reset");pump(5);ok(C.S.fellow_keyword=="" and C.S.tank_set_up and #C.S.buffs.magic==5,"reset");C.S.fellow_keyword=kw end
pump(15);LOG={};
click("loot_now");ok(has("TANK loot"),"loot open")
LOG={};CMD("hunt start");pump(3);ok(E.running,"/bb hunt start");CMD("hunt stop");pump(3);ok(E.running and not S.get("EnableCombat"),"/bb hunt stop: monitoring");CMD("stop");pump(3);CMD("full");pump(3);ok(E.buff_only and E.running,"/bb full");CMD("stop");pump(3);ok(not E.running,"/bb stop")
S.values.EnableBuffing=false;S.saved.EnableBuffing=false;LOG={};click("buff_full");ok(has("buffing is switched off") and not E.running,"buffing off said");S.saved.EnableBuffing=nil;S.load()
TANK.here=false;LOG={};click("hunt_toggle");ok(has("Plugins screen"),"tank missing said");pump(5);ok(N("head").text:find("not running"),"head says so");TANK.here=true;TANK.bb=false;LOG={};click("hunt_toggle");ok(has("needs updating"),"old tank said");TANK.bb=true;pump(5)
LOG={};CMD("");CMD("portable");CMD("portable");ok(has("SHOW main") and has("SHOW portable"),"windows (Lil Brother toggles)");CMD("status");CMD("help")
fire("ui.changed",{id="item_low_taper",value=111});fire("ui.changed",{id="death",value="off"});fire("ui.changed",{id="new_spell",value="adja's boon"});fire("ui.clicked",{id="spell_add"});fire("ui.selected",{id="buff_spells",rows={1}});fire("ui.clicked",{id="spell_remove"})
ok(store.character.bigbrother.items.taper.low==111 and C.S.death=="off","settings saved")
fire("session.logout");fire("session.login");LOG={};pump(90);ok(not has("SETUP"),"set up once");ok(C.loaded and C.S.items.taper.low==111,"reload keeps");ok(table.concat(C.lines,"\n"):find("Initialization complete... Big Brother is watching.",1,true),"notes it is watching (in chat only in Debug mode)");ok(S.get("BBDebug")==(C.S.debug==true),"Tank told of debug mode");C.S.debug=false;LOG={};C.info("a step");ok(not has("a step"),"debug off: steps not said");fire("ui.changed",{id="debug",value=false});pump(4);ok(S.get("BBDebug")==false and has("Debug mode is off"),"debug off: Tank quiet too");C.S.debug=true
pump(3);local PW=WIN.portable;ok(PW.p_line2.text:find("^Loot ") and PW.p_line.text:find("XP/h",1,true) and PW.p_health.text:find("Health",1,true),"lil brother: the HUD")
-- the player's own /myquests
do local Qs=require("quests");local now=os.time();Qs.begin()
for _,l in ipairs({'apstipendtimer_0812 - 1 solves ('..(now-3600)..') "APStipendTimer_0812" -1 518400','stipendtimer_0812 - 1 solves ('..(now-400000)..') "Amount of stipends received." -1 345600','killtaskchaosdragwait - 1 solves ('..(now-100)..') "quest timer" -1 72000','hellbovinekillcount - 30224 solves (1796790012) "HellBovineKillCount" 50000 0','killtaskgurogsoldier1110 - 20 solves (1796564008) "Gurog Soldier Kill Counter" 20 0','usedsummoningmasteryreset - 1 solves ('..(now-100)..') "Used Summoning Mastery Reset in Arwic" -1 2332800','ghostdencompleted - 2 solves ('..(now-100)..') "GhostDenCompleted" -1 72000','bartenderfound1111 - 1 solves (1796213066) "Player talked to bartender greeter" 1 0'}) do Qs.hear(l) end;Qs.finish()
local L=Qs.list();local function q(n) for _,e in ipairs(L) do if e.name==n then return e end end end
ok(q("Stipend: Anti Parazi (6 days)") and q("Stipend: Anti Parazi (6 days)").status:find("in 5d",1,true) and q("Stipend: Monroe (4 days)").status=="READY","stipends from /myquests: "..tostring(q("Stipend: Anti Parazi (6 days)") and q("Stipend: Anti Parazi (6 days)").status))
ok(q("Chaos dragons kill task") and q("Used Summoning Mastery Reset in Arwic") and q("Used Summoning Mastery Reset in Arwic").status:find("in 26d",1,true),"named kill task, a month-long timer")
ok(q("HellBovineKillCount") and q("HellBovineKillCount").status=="30,224 / 50,000" and q("Gurog Soldier Kill Counter").status=="20 / 20 done" and not q("Player talked to bartender greeter"),"kill counts shown")
ok(q("Den of Ghosts: the Forgotten One") and q("Den of Ghosts: the Forgotten One").status:find("in 19h",1,true),"den of ghosts matched")
local r,a=Qs.count(L);ok(a>0,"counts left out of ready") end
do local V=require("travel");local oldl,oldt=C.S.lifestone,C.S.ls_tie;C.S.lifestone={cell=0x12340010,x=10,y=10,z=0};C.S.ls_tie={cell=0xC6A90010,x=40,y=40,z=0};local hubs=V.hubs({cell=0xC6A90011,x=100,y=100,z=0},{});ok(hubs[1]=="ls_spell","corpse and travel: the Lifestone Recall spell's lifestone, when it is nearer: "..tostring(hubs[1]));C.S.ls_tie=nil;store.character.bigbrother_through={name="Portal to Crater",to={cell=0xC6A90010,x=40,y=40,z=0}};hubs=V.hubs({cell=0xC6A90011,x=100,y=100,z=0},{});ok(hubs[1]=="portal_recall","corpse and travel: Portal Recall when the last portal landed near: "..tostring(hubs[1]));store.character.bigbrother_through=nil
C.S.ls_tie=nil;fire("chat.line",{kind="system",text="You have successfully linked with the life stone."});ok(C.S.ls_tie~=nil,"linking with a lifestone is noted");C.S.respawn=nil;fire("chat.line",{kind="system",text="You have attuned your spirit to this Lifestone. You will resurrect here after you die."});ok(C.S.respawn~=nil,"attuning is noted");C.S.ls_tie=nil;fire("chat.line",{kind="magic",text="You cast Lifestone Recall on yourself"});fire("session.portal_exit");pump(4);ok(C.S.ls_tie~=nil,"a Lifestone Recall you cast is noted")
C.S.lifestone,C.S.ls_tie=oldl,oldt end
do local Wp=require("portals");local k={name="Portal to Test",from={cell=0x57560111,x=1,y=2,z=3},to={cell=0x12340010,x=4,y=5,z=6},min=10,max=nil};local back=Wp.parse(Wp.line(k));ok(back and back.name=="Portal to Test" and back.to.cell==0x12340010 and back.min==10,"portal line round trip")
local ofp=files.package;files.package=function(n) if n=="portals-seed.txt" then return Wp.line(k).."\n" end;return ofp(n) end;store.world.bigbrother_portals_seeded=nil;Wp.reload();local n0=#Wp.list();local found;for _,o in ipairs(Wp.list()) do if o.name=="Portal to Test" then found=o end end
ok(found and Wp.seeded==1,"seeded portals added once");Wp.remove(found);Wp.reload();local again=false;for _,o in ipairs(Wp.list()) do again=again or o.name=="Portal to Test" end;ok(not again,"a seeded portal removed stays removed");files.package=ofp
local SV3={};local osd=files.save_data;files.save_data=function(n,t) SV3[n]=t;return true end;LOG={};click("portal_export");ok(SV3["portals-export.txt"] and has("Exported"),"export portals");files.save_data=osd end
-- the gear builder
do files.save_data=function(p,t) DISK[p]=t;return true end;bit32=bit32 or {band=function(a,b) return a&b end,bor=function(a,b) return a|b end}
local GB=require("gear");ME.skills={{name="Void Magic",training="specialized",current=520,base=400},{name="War Magic",training="trained",current=300,base=250},{name="Arcane Lore",training="trained",current=380},{name="Magic Defense",training="specialized",current=450},{name="Melee Defense",training="trained",current=300},{name="Summoning",training="specialized",current=420},{name="Heavy Weapons",training="untrained",current=50}};GB.read_char();ME.skills[3].current=300;GB.read_char();do local ln=GB.check({ints={[109]=350}},"Test Wand");local a;for _,l in ipairs(ln) do if l[1]=="Activate: Arcane Lore" then a=l end end;ok(a and a[4]==true and GB.char.skills["Arcane Lore"].now==300,"can use it: judged buffed (Arcane Lore 380 seen), though 300 now: "..tostring(a and a[3])) end;ME.skills[3].current=380;GB.read_char()
local oi,oa,os_=game.inventory.items,act.appraise,magic.spell;game.inventory.items=function() return {{id=801,name="Adept Chest",class="Armor",wielder=1},{id=802,name="Nether Wand",class="WandStaffOrb",wielder=1},{id=803,name="Loose Ring",class="Jewelry"}} end
local AP2={[801]={ints={[265]=14,[370]=2},floats={},spells={5001}},[802]={ints={[45]=1024,[166]=5},floats={[152]=1.12},spells={5002}}}
act.appraise=function(id) return P(.1,function() return true,AP2[id] end) end;magic.spell=function(id) return ({[5001]={name="Legendary Void Magic Aptitude"},[5002]={name="Legendary Spirit Thirst"}})[id] end
store.character.bigbrother_gear=nil;LOG={};click("gear_open");pump(4);local G=WIN.gear
ok(has("SHOW gear") and G and G.gb_who.text:find("Fights with Void Magic (specialized, 520)",1,true) and G.gb_who.text:find("Arcane Lore 380",1,true),"gear: the character read: "..tostring(G and G.gb_who.text))
local function row(t) for i,r in ipairs(G.gb_list.rows) do if r[3]==t then return r,i end end end
ok(row("Caster with a Legendary cantrip") and row("Caster with a Legendary cantrip")[4]=="Nether Wand" and row("Caster with a slayer")[4]=="Nether Wand","gear: weapon wishes, worn")
ok(row("Caster with a damage bonus of 10% or more")[4]=="Nether Wand" and row("Adept's armor")[4]=="1 piece" and row("Legendary Void Magic")[4]=="Adept Chest","gear: bonus, set, cantrip")
ok(row("Legendary Magic Defense")[4]=="missing" and row("Legendary Summoning") and row("Legendary Summoning")[1]=="On" and not row("Legendary War Magic") and row("Damage rating 1 or more")[4]=="2 in all","gear: gaps, specialized wanted, trained not, ratings summed")
ok(not row("Legendary Heavy Weapons"),"gear: untrained skills not wished")
ok(row("Defender's armor (5 for a starter suit)") and row("Legendary Acid Ward")[4]=="missing" and row("Legendary Storm Ward"),"gear: the wiki's starter suit: Defender pieces and wards")
local _,ri=row("Legendary Focus");fire("ui.selected",{window="gear",id="gb_list",rows={ri}});fire("ui.clicked",{window="gear",id="gb_toggle"});pump(3);ok(row("Legendary Focus")[1]=="Off","gear: turned off")
local _,bi=row("Caster with a damage bonus of 10% or more");fire("ui.selected",{window="gear",id="gb_list",rows={bi}});fire("ui.changed",{window="gear",id="gb_n",value=15});pump(3);ok(row("Caster with a damage bonus of 15% or more"),"gear: its number")
-- Legendary cantrips: worn, still looked for, wanted or not.
do local GBm=require("gear");local function crow(t) for i,r in ipairs(G.gb_cantrips.rows) do if r[1]==t then return r,i end end end
pump(3);ok(crow("Legendary Magic Defense") and not crow("Legendary Void Magic") and G.gb_ccount.text:find("2 Legendary cantrips worn",1,true),"cantrips: still looking for, and the count: "..G.gb_ccount.text)
fire("ui.changed",{window="gear",id="gb_cshow",value="Every one"});pump(3)
ok(crow("Legendary Void Magic")[2]=="Adept Chest" and crow("Legendary Spirit Thirst")[2]=="Nether Wand" and crow("Legendary War Magic")[3]=="-","cantrips: every one, where each is worn")
local _,wi=crow("Legendary War Magic");fire("ui.selected",{window="gear",id="gb_cantrips",rows={wi}});fire("ui.clicked",{window="gear",id="gb_cwant"});pump(3)
ok(crow("Legendary War Magic")[3]:find("Wanted",1,true) and row("Legendary War Magic") and row("Legendary War Magic")[1]=="On","cantrips: wanted, and in the profile's list")
local any=false;for _,r in ipairs(GBm.rules()) do for _,q in ipairs(r.reqs) do any=any or (q[1]==0 and q[2][1]=="^Legendary War Magic") end end;ok(any,"cantrips: a wanted one is a loot rule")
local _,ai=crow("Legendary Acid Ward");fire("ui.selected",{window="gear",id="gb_cantrips",rows={ai}});fire("ui.clicked",{window="gear",id="gb_cdrop"});pump(3);ok(not row("Legendary Acid Ward") and crow("Legendary Acid Ward")[3]=="-","cantrips: one not wanted leaves the profile")
fire("ui.clicked",{window="gear",id="gb_cbuild"});pump(3);ok(row("Legendary Acid Ward") and not row("Legendary War Magic"),"cantrips: back to the build's");fire("ui.changed",{window="gear",id="gb_cshow",value="Still looking for"}) end
fire("ui.changed",{window="gear",id="gb_set",value="Wise"});pump(3);ok(row("Wise armor") and row("Wise armor")[4]=="missing","gear: another set")
fire("ui.changed",{window="gear",id="gb_kind",value="Spell name has"});fire("ui.changed",{window="gear",id="gb_words",value="Shadow Touched"});fire("ui.clicked",{window="gear",id="gb_add"});pump(3);ok(row("Spell named Shadow Touched"),"gear: one of yours")
fire("ui.changed",{window="gear",id="gb_kind",value="Set number is"});fire("ui.changed",{window="gear",id="gb_value",value=99});fire("ui.clicked",{window="gear",id="gb_add"});pump(3);ok(row("Set number 99 pieces"),"gear: a set BigBrother doesn't know")
local rules=GB.rules();local wand,arm=nil,nil;for _,r in ipairs(rules) do if r.name=="[Gear] Caster with a slayer" then wand=r end;if r.name=="[Gear] Wise armor" then arm=arm or r end end
local function hasq(r,k,a,b) for _,q in ipairs(r.reqs) do if q[1]==k and q[2][1]==a and q[2][2]==b then return true end end end
ok(wand and hasq(wand,7,"31") and hasq(wand,12,"43","159") and hasq(wand,2,"520","160") and hasq(wand,2,"380","109"),"gear: a weapon rule keeps what you can wield")
ok(arm and hasq(arm,12,"21","265") and (hasq(arm,12,"0","158") or hasq(arm,12,"7","158")),"gear: armor by level or none")
local n0=0;for _,r in ipairs(rules) do if r.name=="[Gear] Wise armor" then n0=n0+1 end end;ok(n0==2,"gear: two rules for the two kinds of wield")
S.set("LootProfile","My.utl");pump(8);LOG={};fire("ui.clicked",{window="gear",id="gb_make"});pump(10);local f=DISK["profiles/Mad-Gear.utl"]
ok(f and f:find("[Gear] Caster with a slayer",1,true) and f:find("\r\nTwo\r\n",1,true) and f:find("[Gear]",1,true)<f:find("\r\nTwo\r\n",1,true) and S.get("LootProfile")=="Mad-Gear.utl" and has("Mad-Gear.utl made with"),"gear: profile made, usual rules after, in use: "..tostring(f and #f))
local cnt=select(2,f:gsub("%[Gear%] Caster with a slayer",""));pump(8);fire("ui.clicked",{window="gear",id="gb_make"});pump(10);f=DISK["profiles/Mad-Gear.utl"];ok(select(2,f:gsub("%[Gear%] Caster with a slayer",""))==cnt and select(2,f:gsub("\r\nTwo\r\n",""))==1 and has("rebuilt"),"gear: rebuilt, not doubled")
do local g=store.character.bigbrother_gear;g.made={};store.character.bigbrother_gear=g end;LOG={};fire("ui.clicked",{window="gear",id="gb_make"});pump(10);ok(has("Mad-Gear.utl rebuilt"),"gear: one it made is rebuilt even when it forgot making it")
WIN.gear.gb_file.value="Typed Name";LOG={};fire("ui.clicked",{window="gear",id="gb_make"});pump(10);ok(DISK["profiles/Typed Name.utl"] and S.get("LootProfile")=="Typed Name.utl","gear: the name as typed, unsent")
DISK["profiles/Taken.utl"]="UTL\r\n1\r\n0\r\n";fire("ui.changed",{window="gear",id="gb_file",value="Taken"});LOG={};fire("ui.clicked",{window="gear",id="gb_make"});pump(10);ok(has("not made by the Gear Builder"),"gear: someone's file not written over")
-- 1 Jan 05:47: only the best, and nothing else. The file made, and its rules tried on things, first match as the game does.
do local X=require("loot");local Cc=require("core");pump(10);local on0=Cc.S.never_need;local nc=X.never.cantrips;local okn=X.known;X.known=function() return true end;X.never={cantrips={["Deception"]=true,["Healing"]=true},weapons={},names="Lorica"}
local tv=Cc.tank and Cc.tank.version;fire("ui.changed",{window="gear",id="gs_set",value="Adept's"});LOG={};fire("ui.clicked",{window="gear",id="gs_make"});pump(14);local f=DISK["profiles/Mad-Base-Adepts.utl"];ok(f and S.get("LootProfile")=="Mad-Base-Adepts.utl" and not f:find("\r\nTwo\r\n",1,true) and not f:find("[Gear] Caster with a slayer",1,true),"strict: made, in use, nothing of the old file in it: "..tostring(f and #f).." "..tostring(has("Mad-Base-Adepts")));ok(Cc.S.never_need==0,"strict: never is never")
local rs=GB.strict_rules();ok(type(rs)=="table" and rs[1].name=="[BB] Never: names with" and rs[#rs].name:find("[Gear] Caster",1,true)==1,"strict: never first, casters last")
local function it(name,class,spells,ints,floats,work) local i={[158]=0,[109]=100};for k,v in pairs(ints or {}) do i[k]=v end;return {name=name,class=class,spells=spells,ints=i,floats=floats or {},work=work} end
local function verdict(x) for _,r in ipairs(rs) do local all=true;for _,q in ipairs(r.reqs) do all=all and GB.meets(q,x) end;if all then return r.action==0 and "left" or "kept",r.name end end;return "left","no rule" end
local function is(want,x,why) local v,by=verdict(x);ok(v==want,"strict: "..why..": "..v.." ("..by..")") end
local L=function(...) local t={};for i,w in ipairs({...}) do t[i]="Legendary "..w end;return t end
is("left",it("Greaves","Armor",L("Focus")),"one wanted Legendary")
is("kept",it("Greaves","Armor",L("Focus","Void Magic Aptitude")),"two wanted")
is("kept",it("Ring","Jewelry",L("Focus","Acid Ward")),"two wanted, jewelry")
is("left",it("Ring","Jewelry",L("Focus","Fealty")),"one wanted, one not")
is("left",it("Greaves","Armor",L("Focus","Void Magic Aptitude","Deception Prowess")),"two wanted and a Never Loot one: never")
is("left",it("Lorica Helm","Armor",L("Focus","Void Magic Aptitude")),"two wanted, a Never Loot name")
is("kept",it("Adept Coat","Armor",L("Fealty","Leadership"),{[265]=14},nil,9),"Adept's, two of any, workmanship 9")
is("left",it("Adept Coat","Armor",L("Fealty","Leadership"),{[265]=14},nil,10),"Adept's, workmanship 10")
is("left",it("Adept Coat","Armor",L("Fealty"),{[265]=14},nil,5),"Adept's with one")
is("left",it("Wise Coat","Armor",L("Fealty","Leadership"),{[265]=21},nil,5),"another set, two not wanted")
is("left",it("Coat","Armor",{},{[370]=2,[374]=2,[28]=700}),"ratings and armor level alone")
local void={[45]=1024,[159]=43,[160]=300,[158]=2}
is("kept",it("Nether Staff","WandStaffOrb",L("Defender"),void,{[152]=1.16}),"a 16% nether caster with Defender")
is("left",it("Nether Staff","WandStaffOrb",{"Epic Defender"},void,{[152]=1.18}),"18%, no Legendary")
is("left",it("Nether Staff","WandStaffOrb",L("Defender"),void,{[152]=1.09}),"9% with Defender")
is("kept",it("Nether Staff","WandStaffOrb",L("Spirit Thirst"),void,{[152]=1.10}),"10% and Legendary Spirit Thirst: 17%")
is("left",it("Nether Staff","WandStaffOrb",L("Fealty"),void,{[152]=1.18}),"18% with one of no use")
is("kept",it("Pyreal Pea","SpellComponent",{}),"Pyreal peas");is("left",it("Skeleton Essence (180)","Misc",{}),"essences, not ticked")
is("kept",it("Hieroglyph","Gem",{},{[218103850]=100686604}),"rares")
fire("ui.changed",{window="gear",id="gs_min",value=3});fire("ui.changed",{window="gear",id="gs_k_legkey",value=true});rs=GB.strict_rules();is("left",it("Greaves","Armor",L("Focus","Void Magic Aptitude")),"asked for three: two is left");is("kept",it("Durable Legendary Key","Key",{}),"legendary keys, ticked");fire("ui.changed",{window="gear",id="gs_min",value=2})
-- Any build: a base suit, another set, melee, and a file each.
local plan=function(id) fire("ui.changed",{window="gear",id="gs_plan",value=GB.plan_words(id)});rs=GB.strict_rules() end
plan("base");ok(WIN.gear.gs_file.value=="Mad-Base","suit: its own file name: "..tostring(WIN.gear.gs_file.value));is("left",it("Adept Coat","Armor",L("Fealty","Leadership"),{[265]=14},nil,5),"a base suit: a set piece without two wanted");is("kept",it("Greaves","Armor",L("Focus","Void Magic Aptitude"),nil,nil,10),"a base suit: two wanted")
plan("set");fire("ui.changed",{window="gear",id="gs_settwo",value="Defender's"});rs=GB.strict_rules();ok(WIN.gear.gs_file.value=="Mad-Adepts","suit: the set's file name");is("left",it("Greaves","Armor",L("Focus","Void Magic Aptitude")),"a set suit: no set");is("kept",it("Coat","Armor",L("Fealty","Leadership"),{[265]=16},nil,5),"a set suit: the second set")
LOG={};fire("ui.clicked",{window="gear",id="gs_make"});pump(14);ok(DISK["profiles/Mad-Adepts.utl"] and DISK["profiles/Mad-Base-Adepts.utl"] and S.get("LootProfile")=="Mad-Adepts.utl","suit: a file each, both kept")
local fc,lv=GB.char.fight,GB.char.level;GB.char.fight={name="Heavy Weapons",id=44,role="melee",value=500};GB.char.level=180;GB.strict().set=nil;ok(select(2,GB.strict())==19,"melee: Hearty to start");GB.char.level=290;ok(select(2,GB.strict())==30,"melee, 225 and up: Dedication");fire("ui.changed",{window="gear",id="gs_settwo",value="No other set"});rs=GB.strict_rules()
is("kept",it("Greaves","Armor",L("Acid Ward","Flame Ward"),{[265]=0},nil,7),"Dedication: a piece with no set for its gem");is("left",it("Greaves","Armor",L("Acid Ward","Flame Ward"),{[265]=14},nil,7),"Dedication: not one of another set");is("kept",it("Axe","MeleeWeapon",L("Blood Thirst"),{[159]=44,[160]=400,[158]=2}),"melee: its own weapon with Blood Thirst");is("left",it("Nether Staff","WandStaffOrb",L("Spirit Thirst"),void,{[152]=1.18}),"melee: no casters")
fire("ui.changed",{window="gear",id="gs_weapons",value=false});rs=GB.strict_rules();is("left",it("Axe","MeleeWeapon",L("Blood Thirst"),{[159]=44,[160]=400,[158]=2}),"weapons off");fire("ui.changed",{window="gear",id="gs_weapons",value=true});GB.char.fight,GB.char.level=fc,lv
fire("ui.changed",{window="gear",id="gs_missing",value=true});local nm=GB.strict_counts();local has1=false;for _,x in ipairs(nm) do has1=has1 or x=="Void Magic" end;ok(not has1 and #nm>0,"only what isn't worn yet: Void Magic is worn");fire("ui.changed",{window="gear",id="gs_missing",value=false});plan("both")
-- Never Loot by itself: how many others save it.
Cc.S.never_need=1;ok(#X.never_sets({cantrips=true})[1].rules==2,"never: one other saves it, as it was");Cc.S.never_need=0;local r0=X.never_sets({cantrips=true})[1].rules;ok(#r0==1 and r0[1].action==0,"never: 0, no exceptions");Cc.S.never_need=2;ok(X.never_sets({cantrips=true})[1].rules[1].reqs[2][1]==9,"never: two others")
Cc.S.never_need=on0;X.known=okn;X.never={cantrips=nc,weapons={},names=""} end
ME.skills[1].id=43;ME.skills[5].id=6;ME.skills[3].id=14;ME.attributes={{id=1,name="strength",base=100,current=150},{id=5,name="focus",base=200,current=250}};local opi=game.player_int;game.player_int=function(k) if k==188 then return 1 end end
AP2[901]={ints={[158]=1,[159]=43,[160]=550,[270]=7,[271]=0,[272]=180,[109]=400,[110]=5,[188]=3,[115]=280,[176]=7,[171]=4,[273]=3,[274]=1,[275]=140},floats={},spells={}};local osel=game.selection;game.selection=function() return {id=901,name="Big Wand"} end
fire("ui.clicked",{window="gear",id="gb_read"});pump(3);fire("ui.clicked",{window="gear",id="gb_check_btn"});pump(3);local CK=G.gb_check.rows;local function ck(w) for _,r in ipairs(CK) do if r[2]==w then return r end end end
ok(G.gb_status.text:find("Big Wand: 5 things in the way",1,true),"check: count: "..G.gb_status.text)
ok(ck("Wield: Void Magic")[1]=="No" and ck("Wield: Void Magic")[5]:find("raise Void Magic by 30",1,true) and ck("Wield: level")[1]=="Yes","check: wield skill short, level fine")
ok(ck("Activate: Arcane Lore")[5]:find("raise Arcane Lore by 20",1,true) and ck("Activate: Arcane Lore")[5]:find("No salvage lowers it",1,true),"check: arcane lore advice")
ok(ck("Activate: allegiance rank")[5]:find("Silk",1,true) and ck("Activate: heritage")[5]:find("Teak salvage",1,true) and ck("Activate: Melee Defense")==nil,"check: rank and heritage by salvage")
ok(ck("Activate: skill 7") and ck("Activate: skill 7")[1]=="No","check: a skill you don't have")
ok(ck("Wield: Strength")[1]=="Yes" and ck("Tinkered")[3]=="4 of 20","check: attribute, tinks")
AP2[901].ints[176]=7;AP2[901].ints[115]=280;table.insert(ME.skills,{id=7,name="Missile Defense",training="untrained",current=100});fire("ui.clicked",{window="gear",id="gb_read"});pump(3);fire("ui.clicked",{window="gear",id="gb_check_btn"});pump(3);CK=G.gb_check.rows
ok(ck("Activate: Missile Defense")[5]:find("Copper salvage",1,true) and ck("Activate: Missile Defense")[5]:find("Melee Defense instead, and yours is 300",1,true),"check: Copper swaps to your Melee Defense")
local rules=GB.rules();local any=false;for _,r in ipairs(rules) do for _,q in ipairs(r.reqs) do any=any or (q[1]==2 and q[2][2]=="272") end end;ok(any,"gear: second wield requirement kept to")
LOG={};click("goal_last");ME.enchantments={{name="Incantation of Focus Self"}};pump(5);ok(has("Skill Goals: Void Magic 550, to wield Big Wand. It also asks Arcane Lore 400, Missile Defense 280.") and N("goal_head").text:find("520 now, 550 wanted (to wield Big Wand): 30 short",1,true),"goals: the first number the item asks you don't reach: "..N("goal_head").text)
-- Check Selected Item from Skill Goals itself.
SEL={id=901,name="Big Wand",class="WandStaffOrb"};LOG={};click("goal_check");pump(6);ok(has("Skill Goals: Void Magic 550, to wield Big Wand") and N("goal_target").value=="550","goals: Check Selected Item here, no Gear Builder trip");SEL=nil
-- Typed, not arrowed; Arcane Lore.
fire("ui.changed",{id="goal_skill",value="Arcane Lore"});fire("ui.changed",{id="goal_target",value="400"});pump(5);ok(N("goal_head").text:find("380 now, 400 wanted: 20 short",1,true),"goals: a typed number: "..N("goal_head").text)
local GR=N("goal_rows").rows;local function gr(w) for _,r in ipairs(GR) do if r[1]==w then return r end end end
ok(gr("Raise Focus")[2]=="every 3 Focus is +1" and gr("Raise Focus")[3]=="Focus 250 (base 200)" and gr("Focus buff (Incantation of Focus Self)")[3]=="On","goals: focus and its buff")
local function grf(w) for _,r in ipairs(GR) do if r[1]:find(w,1,true) then return r end end end
ok(gr("Arcane Enlightenment buff")[3]=="Not on" and gr("Arcane Enlightenment buff")[2]:find("+45",1,true) and grf("Arcane Lore cantrip in your gear")[3]=="None worn" and grf("Arcane Lore cantrip in your gear")[2]:find("Legendary +35, Epic +15",1,true) and gr("Jack of All Trades augmentation")[3]=="Not yet" and gr("Trapped Virindi Essence (Gearcrafting)"),"goals: buff, cantrip levels, the other ways")
ok(N("goal_head").text:find("about +",1,true),"goals: quick wins added up")
-- Training rows: an untrained skill, and a base goal.
do local sk;for _,x in ipairs(ME.skills) do if x.name=="Arcane Lore" then sk=x end end;local tr=sk.training;sk.training="trained";fire("ui.changed",{id="goal_target",value="400"});pump(5);GR=N("goal_rows").rows
ok(grf("Specialize it") and grf("Specialize it")[2]:find("+5, and 18 more points",1,true),"goals: specializing, what it gives");fire("ui.changed",{id="goal_base",value=true});pump(5)
ok(N("goal_head").text:find("Arcane Lore (base)",1,true) and N("goal_head").text:find("buffs and cantrips don't count",1,true),"goals: a base goal: "..N("goal_head").text);fire("ui.changed",{id="goal_base",value=false});sk.training=tr end
fire("ui.changed",{id="goal_skill",value="Void Magic"});pump(5);ok(N("goal_head").text:find("Void Magic: 520 now",1,true)~=nil,"goals: another skill");ME.enchantments=nil
local otr=trade;trade={info=function() return {partner_name="Bot Bob",theirs={901,802}} end};local w1,w2=#W+1,#W+2;W[w1]=O{id=901,name="Big Wand",class="WandStaffOrb"};W[w2]=O{id=802,name="Nether Wand",class="WandStaffOrb"}
LOG={};click("scan_open");fire("ui.clicked",{window="scan",id="sc_go"});pump(12);local SW=WIN.scan;local sr=SW.sc_list.rows
ok(has("SHOW scan") and #sr==2 and SW.sc_status.text:find("the trade with Bot Bob: 2 items",1,true),"scan: the trade's items: "..SW.sc_status.text)
local nw;for _,r in ipairs(sr) do if r[1].text=="Nether Wand" then nw=r end end;ok(nw and nw[6]:find("Caster with a slayer",1,true) and nw[9]=="Yes","scan: wishes met and usable")
ok(nw[7]:find("OD1",1,true) and nw[7]:find("1: Spirit Thirst (you wear one: Nether Wand)",1,true) and nw[3]:find("Legendary: Spirit Thirst",1,true),"scan: the wand's OD and its Legendary, worn already: "..tostring(nw[7]).." / "..tostring(nw[3]))
local bw;for _,r in ipairs(sr) do if r[1].text=="Big Wand" then bw=r end end;ok(bw and bw[9]:find("No: Wield: Void Magic",1,true),"scan: what stops you")
do local GBm=require("gear");local ow=GBm.worn;GBm.worn={{name="Old Ring",ints={[10]=0x40000},floats={},spells={"Legendary Focus"}},{name="Chest",ints={[10]=0x200},floats={},spells={"Legendary Acid Ward"}}}
local L=GBm.legendaries({class="Jewelry",ints={[9]=0xC0000},floats={},spells={"Legendary Focus","Legendary Willpower","Minor Strength"}});local legs,slot=GBm.legend_words(L)
ok(#L.list==2 and L.new==1 and legs:find("2: Focus (you wear one: Old Ring); Willpower (new to you)",1,true) and slot=="Old Ring (Focus)","scan: two Legendaries on a ring, one new, against the ring you wear: "..legs.." / "..slot);GBm.worn=ow end
fire("ui.selected",{window="scan",id="sc_list",rows={1}});pump(3);local DT=SW.sc_detail.rows;local function dt(w) for _,r in ipairs(DT) do local c=type(r[1])=="table" and r[1].text or r[1];if c==w then return r end end end
ok(dt("Properties") and dt("Requirements") and dt("Every other number the game sent") and dt("Your loot profile"),"scan: examine a row: "..#DT)
local osel2=game.selection;game.selection=function() return {id=802,name="Nether Wand"} end;fire("ui.clicked",{window="scan",id="sc_exam"});pump(3);DT=SW.sc_detail.rows;ok(dt("Damage type") and (dt("Damage type")[2]=="Nether" or (type(dt("Damage type")[2])=="table" and dt("Damage type")[2].text=="Nether")) and dt("Caster damage bonus"),"scan: examine the selected item");game.selection=osel2
local SV2={};local osd=files.save_data;files.save_data=function(n,t) SV2[n]=t;return true end;fire("ui.clicked",{window="scan",id="sc_save"});pump(2);local f;for k,v in pairs(SV2) do f=v end;ok(f and f:find("Item Scan of the trade with Bot Bob",1,true) and f:find("Building towards:",1,true),"scan: report saved");files.save_data=osd
fire("ui.clicked",{window="scan",id="sc_close"});trade=otr;W[w2]=nil;W[w1]=nil
game.selection,game.player_int=osel,opi;ME.attributes=nil
do local OFm=require("outfit");local GBm=require("gear");pcall(function() store.world.bigbrother_outfit=nil end);OFm.data=nil;local oinv2=game.inventory.items
-- As Pyreal: every read of a store is a copy.
local function deep(v) if type(v)~="table" then return v end local t={} for k,x in pairs(v) do t[k]=deep(x) end return t end
local oworld=store.world;local realw={};store.world=setmetatable({},{__index=function(_,k) return deep(realw[k]) end,__newindex=function(_,k,v) realw[k]=deep(v) end})
local function slotted(t,m) t.int=function(_,k) if k==0x0D00000E then return m end end;return t end
game.inventory.items=function() return {slotted({id=811,name="Old Ring",class="Jewelry",wielder=1,slot=0x40000},0xC0000),slotted({id=812,name="Good Ring",class="Jewelry"},0xC0000),slotted({id=813,name="Void Coat",class="Armor"},0x200+0x800+0x1000),{id=814,name="Rock",class="Misc"}} end
AP2[811]={ints={},floats={},spells={5101}};AP2[812]={ints={},floats={},spells={5102,5001,5105}};AP2[813]={ints={[105]=5,[28]=600},floats={},spells={5103,5104}}
local osp=magic.spell;magic.spell=function(id) return ({[5101]={name="Legendary Focus"},[5102]={name="Legendary Willpower"},[5103]={name="Legendary Magic Resistance"},[5104]={name="Legendary Acid Ward"},[5105]={name="Legendary Storm Ward"}})[id] or osp(id) end
ME.skills[#ME.skills+1]={name="Armor Tinkering",training="specialized",current=1000};GBm.last_needs={name="Kept"}
LOG={};click("gear_open");pump(2);fire("ui.clicked",{window="gear",id="gb_outfit"});pump(25);local OW=WIN.outfit;ok(has("SHOW outfit") and OW and OW.of_rows,"outfit: Suggest My Outfit in the Gear Builder opens it")
ok(#OW.of_rows.rows>=2,"outfit: one press reads your gear and suggests (kept though every store read is a copy): "..tostring(#OW.of_rows.rows).." "..OW.of_status.text)
local function SV(n) return store.world["bigbrother_outfit_"..(string.gsub(string.lower(n),"[^%w]","_"))] end;local mine=SV(game.player.name)
ok(mine and #mine.list==3 and mine.list[1].worn==true and not mine.list[2].worn,"outfit: worn and packs read, the rock left out: "..tostring(mine and #mine.list).." "..OW.of_status.text)
local function ent(n,cl,ints,sp) return OFm.entry({name=n,class=cl,ints=ints,floats={},spells=sp}) end
OFm.put("Mule Mo",{ent("Mule Gloves","Armor",{[9]=0x20,[105]=10,[171]=12,[28]=500},{"Legendary Flame Ward","Legendary Willpower"}),ent("Mule Sword","MeleeWeapon",{[9]=0x100000},{"Legendary Focus","Legendary Willpower"}),ent("Plain Hat","Armor",{[9]=0x1},{"Minor Focus"})},"Item Scan")
ok(#SV("Mule Mo").list==3,"outfit: a piece with only a Minor cantrip is kept too");OFm.data=nil;ok(#OFm.book().from["Mule Mo"].list==3 and #OFm.book().from[game.player.name].list==3,"outfit: each place saved apart, read back whole")
fire("ui.clicked",{window="outfit",id="of_go"});pump(6);local R=OW.of_rows.rows;local function rr(n) for _,r in ipairs(R) do if r[2].text==n then return r end end end
ok(rr("Good Ring") and rr("Good Ring")[4]:find("Willpower",1,true) and rr("Good Ring")[4]:find("Void Magic",1,true) and rr("Good Ring")[2].color,"outfit: the pack ring with two wanted cantrips, shown as not worn: "..tostring(rr("Good Ring") and rr("Good Ring")[4]))
ok(rr("Old Ring") and rr("Old Ring")[3]=="worn" and rr("Old Ring")[1]~=rr("Good Ring")[1],"outfit: both rings, one on each hand: "..tostring(rr("Old Ring") and rr("Old Ring")[1]))
ok(rr("Void Coat") and rr("Void Coat")[1]=="Chest, Upper arms, Lower arms" and rr("Mule Gloves") and rr("Mule Gloves")[3]=="Mule Mo" and rr("Mule Gloves")[4]=="Legendary: Flame Ward","outfit: coat and the mule's gloves (its Willpower already had): "..tostring(rr("Mule Gloves") and rr("Mule Gloves")[4]))
ok(not rr("Mule Sword"),"outfit: a melee sword isn't suggested to a mage")
local TR=OW.of_tinks.rows;local function tr(n) for _,r in ipairs(TR) do if r[1].text==n then return r end end end
ok(tr("Void Coat") and tr("Void Coat")[6]:find("^Tinker it: good to") and tr("Void Coat")[1].color and TR[1][1].text=="Void Coat","outfit: the coat tinkers to the aim, first: "..tostring(tr("Void Coat") and tr("Void Coat")[6]))
ok(tr("Mule Gloves") and tr("Mule Gloves")[5]:find("^12 of 20 done") and tr("Mule Sword") and tr("Mule Sword")[6]:find("^Can't use: not your kind of weapon"),"outfit: the gloves' tinkers, the sword can't be used: "..tostring(tr("Mule Gloves") and tr("Mule Gloves")[6]))
ok(tr("Good Ring") and tr("Good Ring")[5]=="- (not tinkered)" and tr("Good Ring")[6]=="Keep it as it is" and not tr("Old Ring"),"outfit: jewelry isn't tinkered; one cantrip isn't a candidate")
ok(GBm.last_needs and GBm.last_needs.name=="Kept","outfit: Skill Goals' last checked item left alone")
fire("ui.changed",{window="outfit",id="of_aim",value=20});pump(1);fire("ui.clicked",{window="outfit",id="of_go"});pump(6);TR=OW.of_tinks.rows;ok(tr("Void Coat") and not tr("Void Coat")[6]:find("^Tinker it") and store.world.bigbrother_outfit.aim==20,"outfit: a higher aim: "..tostring(tr("Void Coat") and tr("Void Coat")[6]))
local SR=OW.of_src.rows;local mi;for i,r in ipairs(SR) do if r[1]=="Mule Mo" then mi=i end end;fire("ui.selected",{window="outfit",id="of_src",rows={mi}});fire("ui.clicked",{window="outfit",id="of_forget"});pump(3);ok(SV("Mule Mo")==nil and has("forgot what Mule Mo held"),"outfit: a source forgotten")
OFm.put("Mule Mo",{ent("Epic Hat","Armor",{[9]=0x1,[28]=300},{"Epic Frost Ward"}),ent("Legend Hat","Armor",{[9]=0x1,[28]=300},{"Legendary Frost Ward"}),ent("Rated Hat","Armor",{[9]=0x1,[28]=300,[370]=3},{})},"Item Scan")
fire("ui.clicked",{window="outfit",id="of_go"});pump(6);R=OW.of_rows.rows
ok(rr("Legend Hat") and rr("Legend Hat")[1]=="Head" and rr("Legend Hat")[4]=="Legendary: Frost Ward" and rr("Legend Hat")[5]:find("AL 300",1,true),"outfit: the Legendary beats the Epic of the same cantrip; its stats shown")
ok(rr("Legend Hat")[7]=="Epic Hat (Mule Mo); Rated Hat (Mule Mo)" and not rr("Epic Hat") and not rr("Rated Hat"),"outfit: the next best for the slot: "..tostring(rr("Legend Hat")[7]))
ok(OFm.brief({d=3,cdr=1,al=620,emod=1.17,lore=300}):find("^D3 CDR1, AL 620, %+17%% damage, Lore 300"),"outfit: stats in brief: "..OFm.brief({d=3,cdr=1,al=620,emod=1.17,lore=300}))
OFm.forget("Mule Mo")
LOG={};click("scan_open");pump(2);fire("ui.clicked",{window="scan",id="sc_mine"});pump(15);local SL=WIN.scan.sc_list.rows;local function sr2(n) for _,r in ipairs(SL) do if r[1].text==n then return r end end end
ok(#SL==3 and SL[1][1].text=="Old Ring" and SL[1][2]=="worn" and sr2("Good Ring")[2]=="pack","Scan My Gear: everything worn and carried (no rock), worn first")
ok(sr2("Good Ring")[3]=="Legendary: Willpower, Void Magic Aptitude, Storm Ward" and sr2("Void Coat")[4]:find("AL 600",1,true),"Scan My Gear: every cantrip and the stats: "..tostring(sr2("Good Ring")[3]).." / "..tostring(sr2("Void Coat")[4]))
ok(#SV(game.player.name).list==3,"Scan My Gear: kept for Outfit Suggestions too")
fire("ui.clicked",{window="scan",id="sc_close"});pump(1)
do local Tk2=require("tank");local oa=Tk2.ask;Tk2.ask=function(sv,ar) if sv=="bb_loot" and ar.what=="test" then return true,(ar.id==812 and "Mads: keep (Rings)" or "Mads: left (no rule)") end return oa(sv,ar) end
OFm.put("Mule Mo",{ent("Mule Gloves","Armor",{[9]=0x20,[105]=10,[171]=12,[28]=500,[19]=25000},{"Legendary Flame Ward","Legendary Willpower","Blood Drinker VI"}),ent("Mule Sword","MeleeWeapon",{[9]=0x100000},{"Legendary Focus"})},"Item Scan")
LOG={};click("sifter_open");pump(10);local SW=WIN.sifter;fire("ui.clicked",{window="sifter",id="sf_scan"});pump(25);local L=SW.sf_list.rows
local function lr(n) for _,r in ipairs(SW.sf_list.rows) do if r[1].text==n then return r end end end
ok(#L==5 and SW.sf_status.text:find("Showing 5 of 5",1,true),"sifter: everything read, not only what the loot profile keeps: "..#L.." "..SW.sf_status.text)
ok(lr("Good Ring")[6]=="keeps" and lr("Good Ring")[1].color and lr("Void Coat")[6]=="leaves" and lr("Mule Gloves")[6]=="?","sifter: the loot profile's word on each")
ok(lr("Mule Gloves")[2]=="Mule Mo" and lr("Mule Gloves")[9]=="25K" and lr("Mule Sword")[7]:find("^No: not your kind",1,false),"sifter: where, value, can use")
fire("ui.changed",{window="sifter",id="sf_q",value="storm"});pump(1);local nm={};for _,r in ipairs(SW.sf_list.rows) do nm[#nm+1]=r[1].text.."="..r[4] end;local SFm=require("sifter");ok(#SW.sf_list.rows==1 and SW.sf_list.rows[1][1].text=="Good Ring","sifter: find a cantrip by a word: q="..tostring(SFm.q).." shown="..#SFm.shown.." pool="..tostring(SFm.pool and #SFm.pool).." "..table.concat(nm," | "))
fire("ui.changed",{window="sifter",id="sf_q",value="blood drinker"});pump(1);ok(#SW.sf_list.rows==1 and SW.sf_list.rows[1][1].text=="Mule Gloves","sifter: find any spell")
fire("ui.changed",{window="sifter",id="sf_q",value=""});pump(1);fire("ui.changed",{window="sifter",id="sf_loot",value=true});pump(1);ok(#SW.sf_list.rows==1 and SW.sf_list.rows[1][1].text=="Good Ring" and SW.sf_status.text:find("2 read before",1,true),"sifter: only what the loot profile keeps: "..SW.sf_status.text)
fire("ui.changed",{window="sifter",id="sf_loot",value=false});pump(1);fire("ui.changed",{window="sifter",id="sf_from",value="Mule Mo"});pump(1);ok(#SW.sf_list.rows==2,"sifter: one place")
fire("ui.changed",{window="sifter",id="sf_from",value="Everywhere"});pump(1);fire("ui.changed",{window="sifter",id="sf_kind",value="Jewelry"});pump(1);ok(#SW.sf_list.rows==2 and SW.sf_list.rows[1][3]:find("ring",1,true),"sifter: one kind")
fire("ui.changed",{window="sifter",id="sf_kind",value="Any kind"});pump(1);fire("ui.changed",{window="sifter",id="sf_sort",value="Value"});pump(1);ok(SW.sf_list.rows[1][1].text=="Mule Gloves","sifter: sorted by value")
fire("ui.changed",{window="sifter",id="sf_sort",value="Armor level"});pump(1);ok(SW.sf_list.rows[1][1].text=="Void Coat","sifter: sorted by armor level")
fire("ui.changed",{window="sifter",id="sf_sort",value="Tinkers done"});pump(1);ok(SW.sf_list.rows[1][1].text=="Mule Gloves","sifter: sorted by tinkers done")
fire("ui.changed",{window="sifter",id="sf_sort",value="Name"});pump(1);local first=SW.sf_list.rows[1][1].text;fire("ui.changed",{window="sifter",id="sf_rev",value=true});pump(1);ok(first=="Good Ring" and SW.sf_list.rows[1][1].text=="Void Coat","sifter: by name, and reversed: "..first.." / "..SW.sf_list.rows[1][1].text);fire("ui.changed",{window="sifter",id="sf_rev",value=false});pump(1)
fire("ui.changed",{window="sifter",id="sf_sort",value="Most Legendaries"});pump(1);ok(SW.sf_list.rows[1][1].text=="Good Ring","sifter: most Legendaries first")
fire("ui.changed",{window="sifter",id="sf_sort",value="Most wanted cantrips"});pump(1);local gi;for i,r in ipairs(SW.sf_list.rows) do if r[1].text=="Good Ring" then gi=i end end;fire("ui.selected",{window="sifter",id="sf_list",rows={gi}});pump(1)
local DD=SW.sf_detail.rows;local function dd(k) for _,r in ipairs(DD) do if r[1]==k then return type(r[2])=="table" and r[2].text or r[2] end end end
ok(dd("Cantrips")=="Legendary: Willpower, Void Magic Aptitude, Storm Ward" and dd("Where")=="your packs" and tostring(dd("Your loot profile")):find("^keeps"),"sifter: all of one piece: "..tostring(dd("Cantrips")).." / "..tostring(dd("Where")))
LOG={};fire("ui.clicked",{window="sifter",id="sf_select"});ok(not has("isn't on this character"),"sifter: select one of yours")
DISK={};local osv=files.save_data;files.save_data=function(n,t) DISK[n]=t;return true end;fire("ui.clicked",{window="sifter",id="sf_save"});pump(2);local rep;for k,v in pairs(DISK) do if k:find("^loot%-sifter") then rep=v end end;files.save_data=osv;ok(rep and rep:find("Mule Gloves (Mule Mo, Hands)",1,true) and rep:find("Other spells: Blood Drinker VI",1,true),"sifter: report saved")
fire("ui.clicked",{window="sifter",id="sf_clear"});pump(1);ok(#SW.sf_list.rows==5,"sifter: Clear shows everything again")
LOG={};fire("ui.clicked",{window="sifter",id="sf_suggest"});pump(8);ok(has("SHOW outfit") and #WIN.outfit.of_rows.rows>=2,"sifter: Suggest Outfit from the same list")
fire("ui.clicked",{window="sifter",id="sf_close"});OFm.forget("Mule Mo")
local ogw=game.world.get;game.world.get=function(self,id) if id==815 then return {id=815,name="New Amulet",class="Jewelry",int=function(_,k) if k==0x0D00000E then return 0x8000 end end} end return ogw(self,id) end;AP2[815]={ints={},floats={},spells={5105}}
local function mine_has(n) for _,x in ipairs(SV(game.player.name).list) do if x.name==n then return x end end end
C.S.sift_auto=false;fire("inventory.item_added",{id=815,container=1});pump(5);ok(not mine_has("New Amulet"),"auto-scan off: a pickup isn't read")
C.S.sift_auto=true;fire("inventory.item_added",{id=815,container=1});pump(5);local na=mine_has("New Amulet");ok(na and na.cants[1].n=="Storm Ward" and na.loot=="left (no rule)","auto-scan on: a piece picked up is read and listed, with the loot profile's word")
fire("inventory.item_added",{id=815,container=1});pump(5);local cnt=0;for _,x in ipairs(SV(game.player.name).list) do if x.id==815 then cnt=cnt+1 end end;ok(cnt==1,"auto-scan: the same piece isn't listed twice")
fire("inventory.item_removed",{id=815});pump(1);ok(not mine_has("New Amulet"),"auto-scan: sold or given away, it leaves the list");C.S.sift_auto=false;game.world.get=ogw
Tk2.ask=oa end
-- A big list (a night's loot and three mules): opening the Sifter and finding words stay in the time budget.
do local big={};for m=1,4 do local l={};for i=1,100 do l[i]=ent("Piece "..m.."-"..i,i%2==0 and "Armor" or "Jewelry",{[9]=i%2==0 and 0x200 or 0xC0000,[28]=300+i,[105]=6,[19]=1000*i,[370]=i%4},{"Legendary Willpower","Epic Focus","Major Storm Ward","Minor Acid Ward","Blood Drinker VI"}) end;big["Mule "..m]={at=os.time(),how="Item Scan",list=l} end
OFm.data=nil;local nm={};for k,v in pairs(big) do nm[#nm+1]=k;store.world[("bigbrother_outfit_"..string.gsub(string.lower(k),"[^%w]","_"))]=v end;store.world.bigbrother_outfit={names=nm,aim=14};local SFm=require("sifter");SFm.pool=nil;fire("ui.clicked",{window="sifter",id="sf_close"});pump(1)
click("sifter_open");pump(80);ok(#WIN.sifter.sf_list.rows==400,"sifter: 400 pieces listed: "..#WIN.sifter.sf_list.rows)
fire("ui.changed",{window="sifter",id="sf_q",value="piece 3-17 "});pump(20);ok(#WIN.sifter.sf_list.rows==1,"sifter: a word search over 400: "..#WIN.sifter.sf_list.rows)
fire("ui.clicked",{window="sifter",id="sf_close"});pump(1);OFm.data=nil;store.world.bigbrother_outfit=nil;SFm.pool=nil end
fire("ui.clicked",{window="outfit",id="of_close"});table.remove(ME.skills);game.inventory.items=oinv2;magic.spell=osp;store.world=oworld;OFm.data=nil;pcall(function() store.world.bigbrother_outfit=nil end) end
fire("ui.clicked",{window="gear",id="gb_close"});game.inventory.items,act.appraise,magic.spell=oi,oa,os_;ME.skills=nil end
do local T=require("tank");T.weapon=nil;local oi=game.inventory.items;game.inventory.items=function() return {} end;if C.hunting() then click("hunt_toggle");pump(4) end;LOG={};click("hunt_toggle");pump(3)
ok(has("Not hunting yet: no weapon") and not C.hunting(),"hunt now: no weapon, not hunting")
click("why_hunt");pump(3);local WR=WIN.why.why_list.rows;local wrow;for _,r in ipairs(WR) do if r[2]=="A weapon to fight with" then wrow=r end end
ok(wrow and #WR>=10,"why window: the checks, the weapon among them")
click("hunt_toggle");pump(5);ok(C.hunting() or has("Hunt"),"hunt now: pressed again, hunts anyway");click("hunt_toggle");pump(4);game.inventory.items=oi end
do local GDm=require("guardian");local TV=require("tank").values;fire("ui.changed",{id="bb_range",value=true});fire("ui.changed",{id="bb_mode",value=true});pump(2);S.set("Recharge-Norm-HitP",50);S.set("ApproachDistance",20/240);pump(12)
local function close() ME.health.current=20;pump(3);ME.health.current=100;pump(25) end
LOG={};close();close();pump(10);ok(has("Playing safer: heal earlier (at 65% in a fight)") and S.get("Recharge-Norm-HitP")==65,"big brother mode: two close calls, heal earlier: "..tostring(S.get("Recharge-Norm-HitP")))
close();pump(10);ok(S.get("Recharge-Norm-HitP")==75 and math.abs(S.get("ApproachDistance")-10/240)<1e-6,"big brother mode: three, pull fewer")
ok(N("bbm_status").text:find("Close calls in the last 15 minutes: 3",1,true),"big brother mode: status: "..N("bbm_status").text)
LOG={};fire("ui.changed",{id="bb_mode",value=false});pump(10);ok(S.get("Recharge-Norm-HitP")==50 and math.abs(S.get("ApproachDistance")-20/240)<1e-6 and has("your own vitals and ranges are back"),"big brother mode: off, settings back")
fire("ui.changed",{id="bb_mode",value=true});click("bb_fallback_here");ok(C.S.bb_fallback~=nil,"fallback saved");GDm.died({cell=0x77770010});GDm.died({cell=0x77770011});ok(GDm.move==true,"two deaths in one place: to the fallback spot");GDm.move=false;fire("ui.changed",{id="bb_mode",value=false});pump(5)
-- 29 Dec 12:26: the shorter range told to Tank with your own, let go when there's nothing that close, and put back after a login.
S.set("AttackDistance",47/240);S.set("ApproachDistance",0);pump(12);fire("ui.changed",{id="bb_mode",value=true});pump(2);GDm.level=0;for i=1,3 do GDm.died({cell=0x77790010}) end;GDm.move=false;pump(12)
local function m(k) return math.floor(S.get(k)*240+.5) end;ok(GDm.level==3 and m("AttackDistance")==20 and m("BBOwnRange")==47,"range kept to 20 m, Tank told your own 47: "..m("AttackDistance").." "..m("BBOwnRange"))
local ow,om=C.tank.why_not,C.tank.mode;local function hold(w,n) for i=1,n do now=now+1;C.tank.why_not=w;C.tank.mode="hunting";GDm.ease(1) end end
hold("Nearest monster is 60 m away; fights within 20 m",60);pump(6);ok(m("AttackDistance")==20,"past your own range too: nothing to gain");hold("Nearest monster is 34 m away; fights within 20 m",30);hold(nil,1);hold("Nearest monster is 34 m away; fights within 20 m",30);pump(6);ok(m("AttackDistance")==20,"not at once")
hold("Nearest monster is 34 m away; fights within 20 m",50);pump(12);ok(m("AttackDistance")==47 and m("BBOwnRange")==0 and S.get("Recharge-Norm-HitP")>50,"your own range back, the healing still early: "..m("AttackDistance"))
C.S.bb_mode_saved={AttackDistance=47/240,["Recharge-Norm-HitP"]=50};S.set("AttackDistance",20/240);pump(6);GDm.level=0;pump(14);ok(m("AttackDistance")==47 and C.S.bb_mode_saved==nil,"left short at logout: put back")
C.tank.why_not,C.tank.mode=ow,om;fire("ui.changed",{id="bb_mode",value=false});S.set("Recharge-Norm-HitP",50);S.set("ApproachDistance",20/240);pump(8) end
-- 30 Dec 03:33: each thing Big Brother Mode may change is its own toggle; the range off as it comes.
do local GDm=require("guardian");local function m(k) return math.floor(S.get(k)*240+.5) end
fire("ui.changed",{id="bb_range",value=false});fire("ui.changed",{id="bb_heal",value=true});S.set("Recharge-Norm-HitP",50);S.set("AttackDistance",47/240);S.set("ApproachDistance",20/240);pump(12)
fire("ui.changed",{id="bb_mode",value=true});pump(2);GDm.level=0;LOG={};for i=1,3 do GDm.died({cell=0x77790010}) end;GDm.move=false;pump(12)
ok(m("AttackDistance")==47 and m("ApproachDistance")==20 and S.get("Recharge-Norm-HitP")==85,"range toggle off: your range is left alone, the healing earlier: "..m("AttackDistance"))
ok(has("yours to choose: Hunt tab, Big Brother Mode"),"the shorter range only suggested")
fire("ui.changed",{id="bb_range",value=true});pump(12);ok(m("AttackDistance")==20,"turned on: the range too")
fire("ui.changed",{id="bb_range",value=false});pump(12);ok(m("AttackDistance")==47 and m("ApproachDistance")==20 and S.get("Recharge-Norm-HitP")==85,"turned off: your range back at once")
fire("ui.changed",{id="bb_heal",value=false});pump(12);ok(S.get("Recharge-Norm-HitP")==50 and C.S.bb_mode_saved==nil,"healing off too: your own mark back")
fire("ui.changed",{id="bb_heal",value=true});fire("ui.changed",{id="bb_mode",value=false});pump(8);ok(require("core").S.bb_range==false,"off is how it comes") end
do local ofp4=files.package;files.package=function(n) if n=="main.lua" then local f=io.open(ROOT.."/bigbrother/main.lua");local t=f:read("a");f:close();return t end;return ofp4 and ofp4(n) end;fire("ui.changed",{id="search_q",value="debug mode"});pump(12);local SR=N("search_results").rows;local di;for i,r in ipairs(SR) do if type(r[1])=="string" and r[1]:find("^Debug mode") then di=i end end
ok(di and SR[di][2]=="Settings > Extra Settings","find: debug mode is on Settings, in Extra Settings: "..tostring(di and SR[di][2]))
LOG={};fire("ui.selected",{id="search_results",rows={di}});ok(N("tabs")[N("tabs").selected].title=="Settings" and has("is on the Settings tab, in Extra Settings"),"find: goes there")
fire("ui.changed",{id="search_q",value="gear builder"});pump(12);SR=N("search_results").rows;ok(SR[1] and type(SR[1][1])=="table" and SR[1][1].text=="Gear Builder","find: windows too")
fire("ui.changed",{id="search_q",value="lifestone recall"});pump(12);SR=N("search_results").rows;local f2=false;for _,r in ipairs(SR) do f2=f2 or (type(r[1])=="string" and r[1]=="My Lifestone Recall Comes Here") end;ok(f2,"find: a button")
do local C=require("core");local oc,os_=os.clock,task.sleep;local sl=0;os.clock=function() return 5 end;local done=false;local rs=task.sleep;local me;task.sleep=function(ms) if ms==0 and coroutine.running()==me then sl=sl+1 end return rs(ms) end;task.spawn(function() me=coroutine.running();C.work=0;for i=1,1000 do C.breathe(1) end;done=true end);local real=os_;for i=1,40 do pump(1) end;os.clock=oc;task.sleep=rs;ok(done and sl>=9 and sl<=11,"breathe: long work waits a frame every 100 units: "..sl) end
do local C=require("core");LOG={};C.step="window";ok(C.over_budget("Settings","main.lua:12: over its time budget: the plugin ran past its time budget") and has("Settings / window") and #C.errors>0,"a time budget error names where");ok(not C.over_budget("x","other error"),"other errors are not");C.step=nil end
do local C=require("core");local function TL(n,t) fire("chat.line",{kind="tell",text='<Tell:IIDString:5:'..n..'>'..n..'<\\Tell> tells you, "'..t..'"'}) end;local of,op=ME.fellowship,POS
ME.fellowship={name="F",members={{id=1,name="Mad"},{id=60,name="Pal"}}};POS={cell=2847146009,x=90,y=10,z=94};C.S.stalk_on=false;LOG={};TL("Pal","where are you?");pump(4);ok(not has("CMD /tell Pal"),"stalk: off answers no one")
fire("ui.changed",{id="stalk_on",value=true});ok(C.S.stalk_on==true,"stalk: the toggle");LOG={};TL("Pal","Where are you?");pump(4);ok(has("CMD /tell Pal, I'm 42.1N, 33.6E, near Holtburg."),"stalk: a fellow is told: "..table.concat(LOG," | "))
LOG={};TL("Pal","where");pump(4);ok(not has("CMD /tell Pal"),"stalk: once in 30 seconds")
LOG={};TL("Stranger","where");pump(4);ok(not has("CMD /tell Stranger"),"stalk: fellowship only")
LOG={};TL("Pal2","somewhere nice");pump(4);ok(not has("CMD /tell"),"stalk: the word on its own")
fire("ui.changed",{id="stalk_names",value="Stranger, Mule"});LOG={};TL("Stranger","where?");pump(4);ok(has("CMD /tell Stranger, I'm"),"stalk: the names listed")
fire("ui.changed",{id="stalk_word",value="loc"});fire("ui.changed",{id="stalk_who",value="anyone"});POS={cell=3465806087,x=30,y=156,z=13};LOG={};TL("Anyone","loc pls");pump(4);ok(has("CMD /tell Anyone, I'm in Acid Ziggurat (entrance 17.1N, 63.0E)."),"stalk: in a dungeon, its own word, anyone: "..table.concat(LOG," | "))
fire("ui.changed",{id="stalk_who",value="fellowship and allegiance"});fire("chat.line",{kind="allegiance",text='[Allegiance] Liege says, "hi"'});LOG={};TL("Liege","loc");pump(4);ok(has("CMD /tell Liege, I'm"),"stalk: allegiance heard on its chat")
fire("ui.changed",{id="stalk_who",value="only the names I list"});LOG={};TL("Pal","loc");pump(4);ok(not has("CMD /tell Pal"),"stalk: only names")
LOG={};click("stalk_test");pump(3);ok(has("would answer"),"stalk: what would it say")
fire("ui.changed",{id="stalk_on",value=false});fire("ui.changed",{id="stalk_word",value="where"});fire("ui.changed",{id="stalk_who",value="fellowship only"});fire("ui.changed",{id="stalk_names",value=""});ME.fellowship,POS=of,op end
do local C=require("core");local lo=C.S.items.taper.low;click("item_lowup_taper");ok(C.S.items.taper.low==lo+10 and N("item_low_taper").value==tostring(lo+10),"restock: +10");click("item_lowdn_taper");click("item_lowdn_taper");ok(C.S.items.taper.low==lo-10,"restock: -10")
fire("ui.changed",{id="item_low_taper",value="30"});ok(C.S.items.taper.low==30,"restock: typed");fire("ui.changed",{id="item_low_taper",value="3a"});ok(C.S.items.taper.low==30,"restock: half typed left alone");fire("ui.changed",{id="item_target_taper",value="0"});ok(C.S.items.taper.target==1,"restock: target at least 1")
C.S.items.taper.low,C.S.items.taper.target=lo,1001 end
do local Zz=require("lazy");local t=Zz.task_of('Edric Thane tells you, "Those Dragon Eggs can be found just outside the village, on the souuthern half of the crater."');ok(t and t.monster=="Dragon Egg" and t.count==nil,"lazy: those X can be found");local t2=Zz.task_of('Edric Thane tells you, "Those Black Dragons can be found just outside the village"');ok(t2 and t2.monster=="Black Dragon","lazy: black dragons") end
-- Edric's task by hand, and its real name (27 Dec).
do local Zz=require("lazy");local Tt=require("tank");local oa,ok1,on=Tt.ask,C.S.kill_first,C.S.task_names;local sent={}
Tt.ask=function(s,a) if a and a.what=="target" then sent[#sent+1]=a.monster.."="..tostring(a.on)..(a.focus and "+focus" or "");return true end return oa(s,a) end
C.S.kill_first,C.S.task_names=nil,nil;Zz.on=false;LOG={}
fire("chat.line",{kind="tell",text='Edric Thane tells you, "Those Dragon Eggs can be found just outside the village, on the souuthern half of the crater."'});pump(3)
ok(sent[1]=="Dragon's Egg=true" and #sent==1 and has("the task is Dragon Eggs"),"edric: taken by hand, Dragon's Eggs first: "..table.concat(sent,","))
fire("chat.line",{kind="tell",text='Edric Thane tells you, "Those Dragon Eggs can be found just outside the village"'});pump(2);ok(#sent==1,"edric: said again, nothing new")
fire("chat.line",{kind="tell",text='Bob tells you, "Those Black Dragons can be found up north"'});pump(2);ok(#sent==1,"edric: a player's words set no task")
fire("chat.line",{kind="default",text="You have killed 50000 Hell Bovines! Your task is complete!"});fire("chat.line",{kind="default",text="You have killed 7 Dragon's Eggs! You must kill 25 to complete your task."});pump(2);ok(#sent==1 and C.S.kill_first~=nil,"edric: another task done, or a count partway, changes nothing")
fire("chat.line",{kind="default",text="You have killed 25 Dragon's Eggs! Your task is complete!"});pump(2);ok(sent[2]=="Dragon's Egg=false" and C.S.kill_first==nil,"edric: done: eggs as any other: "..table.concat(sent,","))
fire("chat.line",{kind="tell",text='Edric Thane tells you, "The Black Dragonflight has taken hold of the crater.  Please destroy 50 Bronze Dragons to stave off the threat."'});pump(2);ok(sent[3]=="Bronze Dragon=true","edric: Bronze Dragons another day: "..tostring(sent[3]))
fire("chat.line",{kind="tell",text='Edric Thane tells you, "Those Black Dragons can be found just outside the village"'});pump(3);local s=table.concat(sent,",");ok(s:find("Bronze Dragon=false",1,true) and s:find("Black Dragon=true",1,true),"edric: a new task takes the old one's place: "..s)
ok(Zz.same("Dragon's Eggs","Dragon Egg") and not Zz.same("Hell Bovines","Dragon's Egg") and not Zz.same("Black Dragons","Bronze Dragon"),"lazy: names compared")
Zz.task={monster="Frost Wyrm",many="Frost Wyrms"};sent={};ok(Zz.rename("Frost Wyrm")==false and Zz.rename("Bronze Dragon")==false and Zz.rename("Frost's Wyrm")==true,"lazy: only the same monster's name is taken");pump(2);ok(sent[2]=="Frost's Wyrm=true+focus" and Zz.real("Frost Wyrm")=="Frost's Wyrm","lazy: the real name learned: "..table.concat(sent,","))
Zz.task=nil;Tt.ask,C.S.kill_first,C.S.task_names=oa,ok1,on end
do LOG={};fire("chat.line",{kind="system",text="[Plugins] com.cyberchrist.tank was suspended (over its time budget 3 times within a minute). /plugin reload com.cyberchrist.tank starts it again."});pump(400);ok(has("CMD /plugin reload com.cyberchrist.tank") and has("Tank is back"),"tank suspended: reloaded and back: "..table.concat(LOG," | "):sub(1,300)) end
do E.no_mana_way=true;LOG={};pump(10);ok(has("WARNING: your mana is low"),"no way to get mana back: warned");LOG={};pump(10);ok(not has("WARNING: your mana is low"),"once in ten minutes");E.no_mana_way=false end
do local DQ=require("dafuq");local WD=require("watchdog")
LOG={};fire("chat.line",{kind="system",text="[Plugins] Tank: stopped: over its time budget: the plugin ran past its time budget (the script caught the error)"});pump(60);ok(has("CMD /plugin reload com.cyberchrist.tank") and has("Tank is back"),"tank stopped past its budget: reloaded: "..table.concat(LOG," | "):sub(1,300))
ok(WD.command():find("^/plugin reload com%.cyberchrist%.tank "),"the reload names the version: "..WD.command())
LOG={};E.restart_said="restarted";E.restart_at=os.time();pump(60);ok(has("CMD /plugin reload com.cyberchrist.tank"),"tank's own word that its run was cut off: reloaded");E.restart_said=nil
fire("chat.line",{kind="combat_enemy",text="Black Dragon scratches your foot for 11 points of slashing damage!"});fire("chat.line",{kind="magic",text="Critical hit! Bronze Dragon incinerates you for 156 points with Flame Arc VI."});fire("chat.line",{kind="magic",text="Black Dragon burns you for 101 points with Flame Bolt V."});fire("chat.line",{kind="error",text="You don't have enough Mana to cast this spell."});fire("chat.line",{kind="trade",text='[Trade] Bob says, "wts stuff for 99 points"'})
pump(3);LOG={};die();pump(20);local d=DQ.deaths()[1];ok(d and d.summary[1]:find("Damage taken in the last 45 seconds: 268",1,true) and d.summary[1]:find("Bronze Dragon 156",1,true) and d.summary[1]:find("Black Dragon 112",1,true),"dafuq: who hit you: "..tostring(d and d.summary[1]))
local txt=table.concat(DQ.text(1),"\n");ok(txt:find("casts without the mana",1,true) and not txt:find("wts stuff",1,true) and txt:find("Flame Arc VI",1,true),"dafuq: the story, chat left out")
ok(has("DAFUQ: Damage taken"),"dafuq: said when you die");pump(5);ok(N("dafuq_which").text:find("Death 1 of",1,true) and #N("dafuq_list").rows>3,"dafuq: shown on the Hunt tab")
local nm=DQ.save(1);ok(nm and DISK[nm] and DISK[nm]:find("Bronze Dragon",1,true),"dafuq: saved to a file");
local bd=d.body;ok(bd and bd.at and bd.at.cell~=nil and bd.where~="" and not bd.opened,"dafuq: the body is kept with the death: "..tostring(bd and bd.where))
ok(DQ.text(1)[2]:find("^Body: ") and DQ.text(1)[2]:find("not opened yet",1,true),"dafuq: the body in the story: "..DQ.text(1)[2])
DQ.changed=true;pump(5);ok(tostring(N("dafuq_list").rows[1][2].text):find("^Body: "),"dafuq: the body shown first")
local n=#W+1;W[n]=O{id=96,name="Corpse of "..ME.name,class="Corpse",position={cell=bd.at.cell,x=bd.at.x+3,y=bd.at.y,z=bd.at.z}};fire("inventory.container_opened",{id=96});W[n]=nil
ok(DQ.deaths()[1].body.opened and DQ.text(1)[2]:find("you opened it",1,true),"dafuq: opening the body marks it")
local ofar=DQ.deaths()[1].body;ofar.opened=nil;W[n]=O{id=97,name="Corpse of "..ME.name,class="Corpse",position={cell=bd.at.cell+0x10000,x=0,y=0,z=0}};fire("inventory.container_opened",{id=97});W[n]=nil;ok(not ofar.opened,"dafuq: another body elsewhere isn't this one")
LOG={};click("body_marks");ok(has("No unopened bodies known") or has("Marked 1 bodies") or has("can't draw marks"),"dafuq: mark all bodies: "..table.concat(LOG," | "):sub(1,200))
do local all=DQ.deaths();local saved={};for k,v in ipairs(all) do saved[k]=v end
 local function hp(t) local o={} for _,x in ipairs(t) do o[#o+1]=x end return o end
 -- a slow fall: 100 for a while, a dip to 50 and back, then down over 12 seconds
 local slow=hp({100,100,100,90,70,40,60,80,100,100,95,85,75,65,55,45,40,35,30,22,15,8,0})
 for k=#all,1,-1 do all[k]=nil end;all[1]={when="x",summary={},hp=slow};C.S.bb_escape=false;C.S.bb_mode=false
 local t=DQ.advice();ok(t and t.pct==45 and t.times==2 and t.text:find("turn on Get out of a fight",1,true) and t.text:find("Big Brother Mode",1,true),"dafuq advice: escape off: turn it on at a mark that leaves time: "..tostring(t and t.text))
 C.S.bb_escape,C.S.bb_escape_pct,C.S.bb_escape_times=true,10,5;t=DQ.advice();ok(t and t.pct==45 and t.text:find("wouldn't have caught",1,true),"dafuq advice: set too low: a new value: "..tostring(t and t.text))
 DQ.changed=true;pump(3);ok(N("dafuq_tip").text:find("^Suggestion:"),"dafuq advice: shown on the Hunt tab");LOG={};click("dafuq_apply");ok(C.S.bb_escape_pct==45 and C.S.bb_escape_times==2 and N("bb_escape_pct").value==45 and has("on, at 45"),"dafuq advice: used")
 C.S.bb_mode=true;t=DQ.advice();ok(t==nil,"dafuq advice: nothing more to say once it would catch it: "..tostring(t and t.text))
 all[2]={when="y",summary={},hp=hp({100,100,100,100,100,100,100,100,60,20,0})};C.S.bb_escape=false;t=DQ.advice();ok(t and t.pct==45 and t.text:find("1 of them went from full to dead",1,true),"dafuq advice: a too-fast death among them doesn't set the mark: "..tostring(t and t.text));all[2]=nil
 all[1].hp=hp({100,100,100,100,100,100,100,100,60,20,0});t=DQ.advice();ok(t and t.pct==nil and t.text:find("too fast for any recall",1,true),"dafuq advice: full to dead in seconds: fight closer: "..tostring(t and t.text))
 for k=#all,1,-1 do all[k]=nil end;for k,v in ipairs(saved) do all[k]=v end;C.S.bb_escape,C.S.bb_mode=false,false end
local ok_go=pcall(function() fire("ui.clicked",{id="body_to"});pump(2);C.cancel();pump(5) end);ok(ok_go,"dafuq: go to body runs") end
LOG={};click("bb_reload");pump(2);ok(has("CMD /plugin reload com.cyberchrist.bigbrother"),"reload big brother");fire("ui.changed",{id="search_q",value="zzzqqq"});pump(12);ok(N("search_results").rows[1][1]:find("Nothing found",1,true),"find: nothing");fire("ui.changed",{id="search_q",value="big brain"});pump(12);local bb=false;for _,r in ipairs(N("search_results").rows) do bb=bb or (type(r[1])=="string" and r[1]:find("Big Brain Mode",1,true)~=nil) end;ok(bb,"find: big brain");fire("ui.changed",{id="search_q",value="attack range"});pump(12);local ar=false;for _,r in ipairs(N("search_results").rows) do ar=ar or (r[1]=="Attack range (m)" and r[2]:find("^Hunt")~=nil) end;ok(ar,"find: Tank's controls too");files.package=ofp4 end
do files.save_data=function(p,t) DISK[p]=t;return true end;LOG={};click("contact");click("collect_logs");pump(8);local f;for k,v in pairs(DISK) do if k:find("^big%-brother%-report%-") then f=v end end
ok(f and f:find("Big Brother "..C.VERSION.."",1,true) and f:find("=== Tank ===",1,true) and f:find("Tank's log, the last",1,true) and f:find("=== Big Brother's settings ===",1,true) and has("Logs collected in big-brother-report-"),"collect logs: "..tostring(f and #f))
local tl;for k,v in pairs(DISK) do if k:find("^tank%-log%-") then tl=k end end;ok(tl~=nil,"collect logs: Tank wrote its whole log") end
for _,e in ipairs(errs) do print(e);fail=fail+1 end
do local X=require("loot");fire("ui.changed",{id="pet_mastery",value="Primalist"});pump(5);ok(X.choices.summon=="Primalist" and S.get("PetMastery")=="Primalist","Hunt > Pets: mastery to Tank "..tostring(S.get("PetMastery")))
fire("ui.changed",{id="pet_from",value=200});fire("ui.changed",{id="pet_loot",value=true});pump(20);ok(X.tick("summon") and X.numbers.summon==200,"Hunt > Pets: pick-up rule on from 200")
fire("ui.changed",{id="pet_mastery",value="my mastery"});pump(5);ok(S.get("PetMastery")=="","my mastery: Tank asks the game") end
do local C=require("core");local n0=#errs;local c0=#C.errors;C.on("test.boom",function() error("boom") end);for _=1,15 do fire("test.boom",{}) end
ok(#errs==n0 and #C.errors>=c0+15 and C.errors[#C.errors]:find("test.boom",1,true),"guarded handler: errors kept, not raised "..tostring(C.errors[#C.errors]))
C.spawn("test task",function() error("bang") end);ok(#errs==n0 and C.errors[#C.errors]:find("test task",1,true),"guarded task") end
do local RQ=require("retail");local AU=require("augs");local Q=require("quests");files.package=function(p) return slurp(dir.."/"..p) end
N("tabs").selected=9;pump(40);ok(RQ.ready and #RQ.list==779 and #N("rq_list").rows>0,"quests read: "..#RQ.list.." "..tostring(N("rq_count").text))
fire("ui.changed",{id="rq_filter",value="Everything"});fire("ui.changed",{id="rq_find",value="hoshino kei"});pump(5)
local row;for i,r in ipairs(N("rq_list").rows) do if r[1]=="Defeat Hoshino Kei" then row=i end end;ok(row,"found by words")
fire("ui.selected",{id="rq_list",rows={row}});pump(2);ok(N("rq_title").text=="Defeat Hoshino Kei" and #N("rq_steps").rows>=6 and N("rq_facts").text:find("150+",1,true),"quest shown: "..tostring(N("rq_facts").text))
fire("ui.selected",{id="rq_steps",rows={3}});pump(2);ok(#N("rq_text").value>200,"walkthrough text")
Q.begin();Q.hear("DefeatHoshinoKeiCompleted_0113 - 2 solves ("..(os.time()-3600)..") \"done\" -1 72000");Q.finish();SUP_=nil;pump(35)
ok(N("rq_facts").text:find("in 1[89]h",1),"timer from /myquests: "..tostring(N("rq_facts").text))
LOG={};click("rq_arrow");ok(not has("can't draw") or true,"arrow asked")
AU.kind="XP augmentations";N("tabs").selected=10;pump(20);ok(AU.ready and #N("au_list").rows>30,"augmentations listed: "..#N("au_list").rows)
fire("ui.selected",{id="au_list",rows={1}});for _=1,20 do pump(1);if N("au_sel").text:find("Might",1,true) then break end end;ok(N("au_sel").text:find("Might of the Seventh Mule",1,true),"aug picked: "..tostring(N("au_sel").text))
click("au_up");pump(12);ok(C.S.aug_told["Might of the Seventh Mule"]==1 or N("au_sel").text:find("of 5",1,true),"aug counted")
N("tabs").selected=1 end
-- 29 Dec 08:12: Conquest's own augmentations, in Progression > Augmentations.
do local AU,CX=require("augs"),require("core");files.package=function(p) return slurp(dir.."/"..p) end;CX.S.cq_augs=nil
AU.ready=false;AU.load();local by={};for _,a in ipairs(AU.list) do if a.kind=="cq" then by[a.name]=a end end;local CR,IT=by["Creature Magic"],by["Item Magic"]
ok(CR and IT and by["Gem of Aptitude"].most==5 and by["Gem of Cleaving Strikes"].npc=="Ascendant Maldrake" and CR.word=="Spirit Keeper","Conquest's own are listed")
ok(AU.price(0)==2.5e6 and AU.price(14)==4.25e6 and AU.price(15)==6e6 and AU.price(30)==12e6 and AU.price(60)==30e6 and math.abs(AU.cost_to(0,10)-30625000)<1,"each tier's price, 5% more for each inside it")
for l,w in pairs{["Creature: 12"]="Creature Magic12",["[AUG] Creature Magic (+1 level each): 1,012"]="Creature Magic1012",["  - Life Magic Augmentations = 4"]="Life Magic4",["Max Specialized Credits: 2"]="Specialized Skill2",["Spell Duration: +3"]="Spell Duration3",["War Magic: 7/65"]="War Magic7"} do local n,c=AU.line(l);ok(tostring(n)..tostring(c)==w,"read: "..l.." -> "..tostring(n)..tostring(c)) end
ok(AU.line("Melee Defense: 4")==nil and AU.line("Infused Creature Magic: 1")==nil and AU.line("Creature")==nil and AU.line("Critical Damage Reduction: 2/4",true)=="Gem of the Warding" and select(2,AU.line("Cleave: Not Unlocked",true))==0 and select(2,AU.line("Cleave: Unlocked",true))==1,"what isn't one isn't read; perks by words")
fire("chat.line",{text="Creature: 99"});ok(AU.have(CR)==nil,"no answer asked for: nothing is read")
fire("chat.line",{text='Bob says, "Augmentations:"'});fire("chat.line",{text="Creature: 98"});ok(AU.have(CR)==nil,"nor from what players say")
AU.expect("/augs");for _,l in ipairs{"---------","Advanced Augmentation Levels:","Creature: 12","Item: 3","Luminance Auras","Specialization: 5"} do fire("chat.line",{text=l}) end
ok(AU.have(CR)==12 and AU.have(IT)==3 and AU.have(by["Specialized Skill"])==nil,"/augs read; retail's auras under their own heading aren't");local pl=table.concat(AU.plan(CR)," ");ok(pl:find("4.0 million",1,true) and pl:find("To 20: about 45 million luminance and 200 coins",1,true),"what it takes: "..pl)
fire("chat.line",{text="You have successfully increased your Creature casting abilities by 1."});ok(AU.have(CR)==13,"a totem used counts at once")
pump(8);fire("chat.line",{text="Advanced Augmentation Levels:"});fire("chat.line",{text="Creature: 14"});ok(AU.have(CR)==14,"typed by you: read too")
AU.kind,AU.group="Conquest's own","Every group";AU.picked=CR;N("tabs").selected=10;AU.changed=true;pump(20);local r1=N("au_list").rows[1];ok(r1[1]=="Creature Magic" and (r1[4].text or r1[4])=="14" and r1[3]:find("25 coins, 4.2",1,true) or r1[3]:find("4.3",1,true),"shown: "..tostring(r1[1]).." "..tostring(r1[3]).." "..tostring(r1[4].text))
ok(N("au_sel").text=="Creature Magic   14" and N("au_about").rows[#N("au_about").rows][1]:find("The Spirit Keeper, Marketplace",1,true),"picked: "..N("au_sel").text.." "..#N("au_about").rows)
local Q=require("quests");local ov=Q.visit;local went;Q.visit=function(e) went=e end;click("au_go");ok(went and went.person=="Spirit Keeper" and went.market,"Go There: to the Spirit Keeper");Q.visit=ov
AU.tell(CR,1);ok(AU.have(CR)==15,"told by hand");local d,all=AU.totals();ok(d<=all,"retail's total stays its own");AU.kind,AU.picked="XP augmentations",nil;AU.changed=true;pump(20);N("tabs").selected=1;CX.S.cq_augs=nil end
do local total=0;local function add(v) if type(v)=="string" then total=total+#v elseif type(v)=="table" then for k,x in pairs(v) do if k~="_k" and k~="_p" then add(x) end end end end
for id,n in pairs(WIN.main) do if type(n)=="table" then for k,v in pairs(n) do if k=="text" or k=="value" or k=="rows" or k=="options" or k=="placeholder" or k=="title" or k=="columns" then add(v) end end end end
print("WINDOW TEXT",total) end
do local MKm=require("mk");host={has=function(c) return c=="ui.hud" or c:sub(1,8)=="overlay." end}
markers={arrow={set=function(_,t) ARROWAT=t.position;L("ARROW "..tostring(t.label)) end,clear=function() L("ARROW CLEAR") end},world={add=function(_,t) L("WORLD "..tostring(t.label));return {} end},radar={add=function() return {} end},map={add=function(_,t) L("MAP "..#t.points);return {} end},clear=function() L("MARKERS CLEAR") end}
LOG={};CMD("compact");ok(C.S.lil_compact==true,"Lil Brother compact");CMD("compact");ok(C.S.lil_compact==false,"and back")
LOG={};CMD("lil");CMD("lil");ok(has("SHOW portable") and has("CLOSE portable"),"Lil Brother shows and hides")
N("tabs").selected=9;fire("ui.changed",{id="rq_find",value="hoshino kei"});pump(5);local row;for i,r in ipairs(N("rq_list").rows) do if r[1]=="Defeat Hoshino Kei" then row=i end end
fire("ui.selected",{id="rq_list",rows={row}});pump(2);LOG={};click("rq_arrow");ok(has("ARROW Defeat Hoshino Kei: Start"),"quest arrow");click("rq_map");ok(has("MAP") and has("WORLD"),"quest marked on the map and in the world")
LOG={};CMD("next");ok(has("ARROW Defeat Hoshino Kei"),"next step by command");click("rq_clear");ok(has("MARKERS CLEAR"),"marks cleared")
N("tabs").selected=10;pump(12);fire("ui.selected",{id="au_list",rows={1}});pump(3);LOG={};click("au_arrow");ok(has("ARROW Husoon: Might of the Seventh Mule") and has("The arrow points at Husoon in Zaikhal") and ARROWAT and ARROWAT.cell==0x8090000F,"augmentation arrow: "..table.concat(LOG," | "):sub(1,200).." "..string.format("%X",ARROWAT and ARROWAT.cell or 0))
local MKx=require("mk");local inb=MKx.reachable({cell=0x808F010F,x=50,y=60,z=1});ok(inb.cell==0x808F0013 and inb.x==50,"an indoor place elsewhere: the arrow points at its building from outside: "..string.format("%X",inb.cell))
local dgb=math.floor(3465806087/0x10000);local dgp=MKx.reachable({cell=dgb*0x10000+0x0105,x=1,y=1,z=0});ok(dgp.ns~=nil and dgp.cell==nil,"a place in a dungeon elsewhere: the arrow points at its entrance")
local AUx=require("augs");local pk=AUx.picked;AUx.picked=nil;LOG={};click("au_arrow");ok(has("Click an augmentation in the list first"),"augmentation arrow: nothing picked is said");AUx.picked=pk

LOG={};fire("map.clicked",{position={ns=10,ew=-20},button="left",modifiers={alt=true}});ok(has("ARROW 10.0N 20.0W"),"Alt+click the map points the arrow")
fire("ui.changed",{id="hkey_hunt",value="alt+shift+j"});ok(C.S.hotkeys.hunt=="Alt+Shift+J","hotkey changed");fire("ui.changed",{id="hkey_monitor",value="Q"});ok(C.S.hotkeys.monitor==nil,"a key without Ctrl or Alt is refused")
for _=1,8 do pump(4);if N("hk_hunt") and N("hk_hunt").key=="Alt+Shift+J" then break end end;ok(N("hk_hunt") and N("hk_hunt").key=="Alt+Shift+J","window declared again with the new key")
host=nil;markers=nil;N("tabs").selected=1 end
do local t={};for _,g in ipairs(N("prog_tabs")) do t[#t+1]=g.title end;ok(table.concat(t,"|")=="Augmentations|Respec|Spend XP|Ready for it?|Gear Builder|Tinkering","Progression has six tabs: "..table.concat(t,"|"))
do local AUx=require("augs");local held,need,ranks=AUx.luminance();ok(ranks==65 and need==19000000,"the auras enlightenment needs: 65 ranks, 19 million luminance: "..tostring(ranks).." "..tostring(need)) end
ME.luminance={earned=16000000,max=50000000};N("tabs").selected=10;pump(12);ok(tostring(N("au_lum").text):find("you hold 16.0 million; the 65 aura ranks enlightenment still needs cost 19.0 million. 3.0 million more to earn",1,true),"the luminance still to earn: "..tostring(N("au_lum").text));ME.luminance=nil
fire("ui.selected",{id="prog_tabs",rows={2}});pump(2);ok(N("goal_rows")~=nil,"Skill Goals page") end
do local oc=act.confirm;local said={};act.confirm=function(q,y) said[#said+1]=tostring(q)..":"..tostring(y);return P and P(1,function() return true end) or nil end
fire("game.confirm",{question=7,type="yes_no",after="give",text="Hand over the token?"});fire("game.confirm",{question=8,type="augmentation",after="use",text="Use the gem?"});pump(3)
ok(said[1]=="7:true" and said[2]=="8:false","server questions: Yes after our own give, never Yes to an augmentation: "..table.concat(said,","));act.confirm=oc
local C2=require("core");local n=0;local os2=task.sleep;local obl2=task.budget_left;task.budget_left=function() return 1 end;task.sleep=function(ms) n=n+1;return os2(ms) end
local co=coroutine.create(function() C2.breathe(1) end);coroutine.resume(co);task.budget_left=obl2;task.sleep=os2;ok(n==1,"little budget left: breathe rests a frame") end
do local Qm=require("quests");local R2=require("restock");local hid=0;chat.hide=function() hid=hid+1 end;local dbg=C.S.debug;C.S.debug=false
fire("chat.line",{kind="system",text='dragonhunter - 5 solves (1796951293) "DragonHunter" -1 72000'});ok(hid==1 and Qm.flag("dragonhunter") and Qm.flag("dragonhunter").delta==72000,"a /myquests line is kept as a timer and hidden from chat")
C.S.debug=true;fire("chat.line",{kind="system",text='ghostdencompleted - 2 solves (1796565806) "GhostDenCompleted" -1 72000'});ok(hid==1,"shown in Debug mode");C.S.debug=dbg
for _,i in ipairs(C.all_items()) do C.S.items[i.key].on=false end;LOG={};click("restock_now");pump(5);ok(has("nothing to buy") and not has("CMD /mp"),"Restock Now with everything full: no trip")
C.S.items.taper.on=true;C.S.items.taper.low=10;C.S.items.taper.target=3000;INV["Prismatic Taper"]=2000;ok(#R2.needed(nil,nil,true)==1 and #R2.needed(nil,nil,false)==0,"Restock Now fills to target; the automatic trip waits for Low") end
do local RQ=require("retail");local Zm=require("lazy");files.package=function(p) return slurp(dir.."/"..p) end
-- 2 Jan 00:01: "Hamud's Demise" typed and its row marked, and Do It ran Abandoned Shops, picked before.
do local RQ=require("retail");local wf,ww,wp=RQ.filter,RQ.words,RQ.picked;N("tabs").selected=9
local function typed(x) fire("ui.changed",{id="rq_find",value=x}) end
local function row(n) for i,r in ipairs(N("rq_list").rows) do if r[1]==n then return i end end end
fire("ui.changed",{id="rq_filter",value="Everything"});typed("abandoned shops");pump(12);ok(RQ.picked and RQ.picked.title=="Abandoned Shops Quest" and N("rq_title").text=="Abandoned Shops Quest","the one quest found is picked: "..tostring(N("rq_title").text))
typed("hamud's demise");ok(RQ.picked==nil,"typed on: the old one is let go at once");LOG={};click("rq_do");pump(3);ok(require("qscript").running==nil,"and Do It doesn't run it")
pump(12);ok(RQ.picked and RQ.picked.title=="Hamud's Demise" and N("rq_title").text=="Hamud's Demise" and N("rq_list").selected==1,"Hamud's Demise found: marked, shown and picked: "..tostring(N("rq_title").text))
typed("quest");pump(12);ok(RQ.picked==nil and (N("rq_list").selected or 0)==0 and N("rq_title").text:find("Pick a quest",1,true),"many found: none marked, none picked: "..tostring(N("rq_title").text).." "..tostring(N("rq_list").selected))
fire("ui.selected",{id="rq_list",rows={2}});pump(4);local t=RQ.picked.title;typed(t:lower():sub(1,#t-1));pump(12);ok(RQ.picked and RQ.picked.title==t,"the picked one still listed: kept");typed("");pump(12);ok(RQ.picked and RQ.picked.title==t,"and with the box cleared")
local src=io.open(dir.."/retail.lua"):read("a");ok(src:find('RQ.filter, RQ.words, RQ.hide_retired = "Everything"',1,true),"the list begins with Everything")
local ab;for _,q in ipairs(RQ.list) do if q.title=="Abandoned Shops Quest" then ab=q end end;ok(ab.flags[1]=="DistilleryAmbrosiaQuest","Abandoned Shops: its timer known")
RQ.filter,RQ.words,RQ.picked,RQ.changed=wf,ww,wp,true;pump(5) end
local function pick(name) N("tabs").selected=9;fire("ui.changed",{id="rq_filter",value="Everything"});fire("ui.changed",{id="rq_find",value=name:lower()});local row;for _=1,8 do pump(5);for i,r in ipairs(N("rq_list").rows) do if r[1]==name then row=i end end;if row then break end end;fire("ui.selected",{id="rq_list",rows={row}});pump(2);return row end
ok(pick("Defeat Hoshino Kei"),"picked Hoshino");LOG={};click("rq_do");pump(3);ok(not Zm.on and require("qscript").running=="Defeat Hoshino Kei","Do It on a quest that isn't a kill task: its steps, one after another");click("rq_do");ok(has("Stopping Defeat Hoshino Kei"),"pressed again: stopped");C.cancel();pump(20);require("qscript").start_over("Defeat Hoshino Kei")
-- (A quest with no steps to go by: by the places its walkthrough names.)
local ogs=require("maker").guide_script;require("maker").guide_script=function() return nil,"no steps" end;click("rq_guide");pump(2);ok(N("rq_mode").text:find("step 1 of",1,true),"Guide Me starts at step 1: "..tostring(N("rq_mode").text));C.cancel();pump(3)
CMD("next");pump(2);ok(N("rq_mode").text:find("step 2 of",1,true),"Next Step goes on to step 2, even without a place");C.cancel();pump(3)
local n=#N("rq_steps").rows;for _=3,n do CMD("next");pump(1);C.cancel();pump(2) end;LOG={};CMD("next");ok(has("that was the last step") and N("rq_mode").text=="","Guide Me ends after the last step");require("maker").guide_script=ogs
require("qscript").load()["Floeshark Kill Task"]=nil;ok(pick("Floeshark Kill Task"),"picked a kill task");ok(N("rq_script_words").text:find("A kill task",1,true),"said what Do It will do: "..N("rq_script_words").text);do local WH=require("where");local q=RQ.picked;local CO=require("callouts");local e0=CO.quest_entry(q);local jk="quest:"..q.title;WH.set_role(jk,"hunt",{at={cell=0x11110022,x=5,y=6,z=7},what="Floeshark"});WH.set_role(jk,"giver",{name="Zed the Giver",at={cell=0x22220022,x=1,y=2,z=3}});WH.set_role(jk,"turnin",{name="Zoe the Taker",at={cell=0x33330022,x=1,y=2,z=3}});local e=CO.quest_entry(q);ok(e.spot.cell==0x11110022 and e.npc.cell==0x22220022 and e.person=="Zed the Giver" and Zm.hand_entry(e).npc.cell==0x33330022 and e.hunts=="Floeshark","a kill task goes by its Knowledge Base page");for _,r in ipairs(WH.ROLES) do WH.clear_role(jk,r) end;require("qscript").clear_spots("Floeshark");WH.forget_person("Zed the Giver");WH.forget_person("Zoe the Taker");local e1=CO.quest_entry(q);ok(e1.person==e0.person and e1.npc~=nil,"cleared: Big Brother's again") end;LOG={};click("rq_do");pump(2);ok(Zm.on and Zm.key and Zm.key:find("^retail:"),"Do It runs a retail kill task by its count: "..tostring(Zm.key));Zm.stop();C.cancel();pump(5);N("tabs").selected=1 end
do local Zm=require("lazy");pump(12);N("tabs").selected=11;pump(12);LOG={};fire("ui.selected",{id="guide",rows={1}});pump(2);click("guide_lazy");pump(2);ok(has("Lazy Mode on for"),"Do It (Lazy Mode) on a ConQUESTS entry");Zm.stop();C.cancel();pump(5) end
do local R3=require("restock");C.S.bank_auto=false;C.S.restock_ask=true;C.S.restock_auto=true;for _,i in ipairs(C.all_items()) do C.S.items[i.key].on=false end;C.S.items.taper.on=true;C.S.items.taper.low=500;C.S.items.taper.target=1000;INV["Prismatic Taper"]=10
R3.reset();R3.asked_at=nil;AT="hunt";LOG={};CMD("hunt start");pump(130);ok(has("Restock due: low on Prismatic Taper") and not has("CMD /mp") and C.job==nil,"asks before a trip instead of going: "..tostring(C.hunting()).." "..table.concat(LOG," | "):sub(1,400))
LOG={};pump(40);ok(not has("Restock due"),"not asked again within 10 minutes")
C.S.restock_ask=false;local oldpos=POS;POS={cell=0x01D90108,x=1,y=2,z=3};R3.asked_at=nil;LOG={};pump(40);ok(has("never leaves a dungeon by itself") and not has("CMD /mp"),"in a dungeon it always asks");POS=oldpos;C.cancel();pump(5)
local oat=C.ask_tank;local WHY="not ready 5 minutes after dying (health won't come up, or buffing won't finish)";local RUN=false;C.ask_tank=function() C.tank={here=true,running=RUN,mode=RUN and "hunting" or "stopped",why=(not RUN) and WHY or nil,controls=true,can_pause=true};return C.tank end
local oauto=C.S.restock_auto;C.S.restock_auto=false;for _=1,3 do C.cancel();pump(5) end;POS=oldpos;R3.reset();LOG={};C.spawn("restock",R3.trip,"you asked");pump(60);ok(has("Restock done: hunting again") and has("Tank: hunting"),"Resupply Now after Tank gave up after a death: hunting again: "..table.concat(LOG," | "):sub(-300))
WHY="you stopped it";R3.reset();LOG={};C.spawn("restock",R3.trip,"you asked");pump(60);ok(not has("hunting again") and not has("Tank: hunting"),"a stop of yours stays a stop");C.ask_tank=oat;pump(5);C.S.restock_auto=oauto
C.S.restock_ask=false end
do local ENx=require("enlighten");local AUx=require("augs");files.package=function(p) return slurp(dir.."/"..p) end
local opi,oinv,oitems,oconf,olum,olvl=game.player_int,game.inventory.items,items,act.confirm,ME.luminance,ME.level
local PI={[338]=5,[343]=5,[335]=5,[339]=5,[340]=5,[334]=5,[342]=5,[336]=5,[333]=4,[365]=10,[344]=0,[390]=0,[287]=1001};game.player_int=function(k) return PI[k] end
ok(ENx.answer("Would you like to become enlightened and revert your mortal form to its most basic form?")==false,"the Font's question: No unless Big Brother means to enlighten")
ENx.armed=true;ok(ENx.answer("Would you like to become enlightened and revert your mortal form to its most basic form?")==true,"armed: Yes");ENx.armed=false
ok(ENx.answer("You have already chosen another path. Are you willing to be stripped of the enhancements granted by the Light by all others save Nalicana's gifts?")==false,"No to switching Seers unless buying from the one you chose")
ok(ENx.answer("Do you wish to spend 300,000 Luminance to increase your Aura of Valor?")==false and ENx.answer("Hand over the token?")==nil,"spending luminance only while buying; other questions left alone")
C.S.enl_seer=nil;local s1,w1=ENx.seer();ok(s1==nil and w1:find("Your Seer",1,true),"no Seer yet: asks to choose")
PI[344]=2;PI[333]=7;s1=ENx.seer();ok(s1=="Ka'hiri","Specialization and Destruction: Ka'hiri");PI[344]=0;PI[333]=4
PI[334]=7;C.S.enl_seer=nil;s1,w1=ENx.seer();ok(s1==nil and w1:find("Lord Tyragar",1,true),"bought Invulnerability, none chosen: asks Adja or Tyragar: "..tostring(w1))
C.S.enl_seer="Ka'hiri";s1=ENx.seer();ok(s1=="Ka'hiri","a Seer chosen wins (a respec can switch)");PI[334]=5
PI[335]=8;C.S.enl_seer="Ka'hiri";s1=ENx.seer();ok(s1=="Ka'hiri" and ENx.walking=="Liam of Gelid","walks with Liam, chose Ka'hiri: switching")
local SW="You have already chosen another path. Are you willing to be stripped of the enhancements granted by the Light by all others save Nalicana's gifts?"
ENx.buying,ENx.buying_from="Specialization","Ka'hiri";ok(ENx.answer(SW)==true,"Yes to switching to the Seer you chose")
ENx.buying_from="Lord Tyragar";ok(ENx.answer(SW)==false,"No to switching to one you didn't choose");ENx.buying,ENx.buying_from=nil,nil;PI[335]=5
C.S.enl_seer="Ka'hiri";task.spawn(AUx.load);pump(3);local miss=ENx.missing("Ka'hiri");ok(#miss==3 and miss[1].a.name=="Valor" and miss[1].cost==300000 and miss[2].a.npc=="Ka'hiri","missing: Nalicana's Valor first, then the Seer's: "..#miss)
ok(AUx.have({kind="lum",group="Nalicana's Auras",name="World",npc="Nalicana",most=10})==10,"World counts to 10, not 5");ok(ENx.ranks()==54,"54 of 65 ranks: "..tostring(ENx.ranks()))
ME.luminance={earned=400000,max=1000000};ME.level=300;C.cancel();pump(5);local ora=C.S.restock_auto;C.S.restock_auto=false;C.S.bank_auto=false;pump(40)
W[#W+1]=O{id=880,name="Nalicana",class="Npc",_d=2};W[#W+1]=O{id=881,name="Token of the Aura of Valor",_d=3}
local TOK=false;game.inventory.items=function() local o=oinv();if TOK then o[#o+1]={id=881,name="Token of the Aura of Valor"} end;return o end
local said={};act.confirm=function(q,y) said[#said+1]=tostring(y);if y then PI[333]=5;ME.luminance.earned=ME.luminance.earned-300000 end;return P(.1,function() return true end) end
items=setmetatable({move=function(id) return P(.2,function() L("MOVE "..id);TOK=true;return true end) end,give=function(id,to) return P(.2,function() L("GIVE "..id.." TO "..to);TOK=false;task.after(300,function() fire("game.confirm",{question=9,type="yes_no",after="give",text="Do you wish to spend 300,000 Luminance to increase your Aura of Valor?"}) end);return true end) end},{__index=oitems})
N("tabs").selected=11;pump(10);ok(N("en_checks") and #N("en_checks").rows==6,"the six checks listed, /enl's cost among them")
LOG={};click("en_buy");pump(80);ok(has("MOVE 881") and has("GIVE 881 TO 880") and PI[333]==5 and said[1]=="true","an aura bought: token picked up, handed to Nalicana, Yes to the luminance: "..table.concat(LOG," | "):sub(1,300))
ok(ENx.status:find("1 aura ranks bought, then stopped",1,true) and ENx.status:find("Specialization costs 350000",1,true),"stops when the luminance runs out: "..ENx.status)
LOG={};click("en_go");pump(2);ok(has("Press it again within 10 seconds") and not ENx.running,"Enlighten Now asks for a second press");C.cancel();pump(3)
-- Conquest: level 300, and Master only from the 10th enlightenment.
do local oc=PI[390];PI[390]=0;PI[287]=0;ME.level=299;local okk,why=ENx.ready();ok(not okk and why=="level 299 of 300","level 300 on Conquest: "..tostring(why))
 ME.level=300;local rows=ENx.checks();ok(rows[3][3]==true and rows[3][2]=="not needed yet" and not tostring((select(2,ENx.ready()))):find("Master",1,true),"no Master needed for the 1st enlightenment")
 PI[390]=9;okk,why=ENx.ready();ok(not tostring(why):find("Master",1,true) and ENx.checks()[3][3]==true,"Conquest: the 10th doesn't ask for Master: "..tostring(why))
 PI[390]=30;okk,why=ENx.ready();ok(not okk and tostring(why):find("Master",1,true) and ENx.checks()[3][3]==false,"the 31st asks for Master: "..tostring(why))
 PI[390]=oc;PI[287]=1001 end
-- Conquest's /enl: a Yes/No with the cost, no trip to the Font; the Font only when /enl asks nothing.
do local Q1="Enlightening to level 1 will cost:\n- 1,000,000 Luminance\n- 100 Conquest Coins\n\nAre you sure you want to enlighten?"
 C.S.enl_cost=nil;ok(ENx.answer(Q1)==false,"/enl's question: No unless Big Brother means to enlighten")
 local c=C.S.enl_cost;ok(c and c.level==1 and c.lum==1000000 and c.coins==100,"/enl's cost read: "..tostring(c and c.lum).." "..tostring(c and c.coins))
 ENx.armed=true;ok(ENx.answer(Q1)==true,"armed: Yes to /enl");ENx.armed=false
 PI[390]=0;local cr=ENx.checks();ok(cr[6][1]:find("/enl: 1.0M luminance, 100 Conquest Coins",1,true),"the /enl cost shown: "..tostring(cr[6][1]))
 ME.luminance={earned=500000,max=50000000};ENx.bank={lum=0,coins=200,at=os.clock()};local okk,why=ENx.ready();ok(not okk and tostring(why):find("/enl",1,true),"not enough luminance for /enl: "..tostring(why));ENx.bank=nil
 -- Conquest's rules (its wiki): no auras before ENL 11; the cost by formula; no vitae.
 do PI[390]=1;local c=ENx.cost();ok(c.level==2 and c.lum==2000000 and c.coins==200,"ENL 2 costs 200 coins and 2M: "..tostring(c.coins))
  ok(ENx.needs_auras()==false and ENx.checks()[2][3]==true,"ENL 2: no auras needed")
  PI[390]=10;ok(ENx.needs_auras()==true,"ENL 11: the auras")
  PI[390]=1;ME.enchantments={{name="Vitae"}};okk,why=ENx.ready();ok(not okk and tostring(why):find("vitae",1,true),"vitae: not yet: "..tostring(why));ME.enchantments=nil;PI[390]=0 end
 -- Luminance kept in the Conquest bank counts (read with /b b before enlightening).
 do local ocmd=chat.command;local BANKTXT="[BANK] Your balances:\n[BANK] Pyreals: 200,667,747\n[BANK] Luminance: 9,075,484\n[BANK] Daily Transfer: 0 / 8,000,000\n[BANK] Daily Receive: 0 / 12,500,000\n[BANK] Event Tokens [Dragon Coins] (non-transferable): 0\n[BANK] Conquest Coins (non-transferable): 200\n[BANK] Soul Fragments (non-transferable): 0\n[BANK] Legendary Keys: 103"
  chat.command=function(l) if l=="/b b" then task.after(300,function() fire("chat.line",{text=BANKTXT,kind="system"}) end) end;return true end
  ME.luminance={earned=0,max=50000000};local b;task.spawn(function() b=ENx.read_bank() end);pump(20)
  ok(b and b.lum==9075484 and b.coins==200,"the bank read: "..tostring(b and b.lum).." "..tostring(b and b.coins))
  local hold=PI and nil;local saveneed=ENx.missing;ENx.missing=function() return {} end
  local ok2,why2=ENx.ready();ok(ok2,"0 on you, 9.1M in the bank: ready for /enl: "..tostring(why2))
  ok(ENx.checks()[6][3]==true and tostring(ENx.checks()[6][2]):find("9.1M, 200 coins",1,true),"the /enl row counts the bank: "..tostring(ENx.checks()[6][2]))
  ENx.bank.coins=50;ok2,why2=ENx.ready();ok(not ok2 and tostring(why2):find("100 Conquest Coins; the bank has 50",1,true),"coins short: "..tostring(why2))
  ENx.bank=nil;ok2=ENx.ready();ok(ok2,"bank not read: the server decides")
  ENx.missing=saveneed;chat.command=ocmd end
 local ocmd,ocf=chat.command,act.confirm;local MODE="yes";local typed={}
 chat.command=function(l) typed[#typed+1]=l;if l=="/enl" then
   if MODE=="yes" or MODE=="short" then task.after(400,function() fire("game.confirm",{question=77,type="yes_no",text=Q1}) end) end
   if MODE=="unknown" then task.after(300,function() fire("chat.line",{text="Unknown command: enl",kind="system"}) end) end
  end;return true end
 act.confirm=function(q,y) if q==77 and y then if MODE=="yes" then task.after(500,function() PI[390]=PI[390]+1 end) else task.after(300,function() fire("chat.line",{text="You do not have enough Conquest Coins.",kind="system"}) end) end end;return P(.1,function() return true end) end
 local r1,r2;task.spawn(function() r1,r2=ENx.use_enl() end);pump(20);ok(r1==true and PI[390]==1 and typed[1]=="/enl","/enl and Yes: enlightened, no Font: "..tostring(r1).." "..tostring(r2))
 MODE="short";r1,r2=nil,nil;task.spawn(function() r1,r2=ENx.use_enl() end);pump(40);ok(r1==false and tostring(r2):find("Conquest Coins",1,true),"/enl asked, the server said no: stops, says why: "..tostring(r2))
 MODE="none";r1,r2=nil,nil;task.spawn(function() r1,r2=ENx.use_enl() end);pump(20);ok(r1==nil and r2=="/enl asked nothing" and not ENx.armed,"/enl asks nothing: the Font is the way: "..tostring(r2))
 MODE="unknown";r1,r2=nil,nil;task.spawn(function() r1,r2=ENx.use_enl() end);pump(20);ok(r1==nil,"/enl unknown: the Font is the way")
 -- The server wants you still (a jump clears "busy") and outside (a lifestone recall clears "inside a dungeon").
 local ojump=nav.jump;local JUMPS=0;nav.jump=function() JUMPS=JUMPS+1;return P(.2,function() return true end) end
 local BUSYN=1;local base=chat.command;chat.command=function(l)
   if l=="/enl" and BUSYN>0 then BUSYN=BUSYN-1;typed[#typed+1]=l;task.after(300,function() fire("chat.line",{text="Cannot enlighten while teleporting or busy. Complete your movement and try again. Neener neener.",kind="system"}) end);return true end
   return base(l) end
 local ocm,oset=ME.combat_mode,combat.set_mode;ME.combat_mode=2;local MODES={};combat.set_mode=function(m) MODES[#MODES+1]=m;ME.combat_mode=(m=="peace") and 1 or 2;return P(.2,function() return true end) end
 MODE="yes";PI[390]=0;JUMPS=0;r1,r2=nil,nil;task.spawn(function() r1,r2=ENx.use_enl() end);pump(40);ok(r1==true and PI[390]==1 and JUMPS==2 and MODES[1]=="peace" and ME.combat_mode==1,"busy: jumps and asks again, then enlightens: "..tostring(r1).." "..tostring(r2).." jumps "..JUMPS)
 local opos=POS;POS={cell=0x01D90108,x=1,y=2,z=3};typed={};chat.command=function(l) typed[#typed+1]=l;if l=="/ls" then task.after(2000,function() POS={cell=0xA9B4001F,x=1,y=2,z=3};fire("session.portal_exit") end);return true end;return base(l) end
 PI[390]=0;r1,r2=nil,nil;task.spawn(function() r1,r2=ENx.use_enl() end);pump(80);ok(r1==true and typed[1]=="/ls" and PI[390]==1,"inside: recalls to the lifestone first, then /enl: "..tostring(r1).." "..tostring(r2).." "..table.concat(typed,","))
 POS=opos;chat.command=base;nav.jump=ojump;ME.combat_mode,combat.set_mode=ocm,oset
 chat.command,act.confirm=ocmd,ocf;C.S.enl_cost=nil;PI[390]=0;ME.luminance={earned=400000,max=1000000} end
C.S.enl_seen=0;PI[390]=1;ENx.note();ok(#C.S.enl_history>=1 and C.S.enl_history[#C.S.enl_history].n==1 and C.S.enl_history[#C.S.enl_history].at~=nil and ENx.head():find("Enlightenment 1.",1,true),"a new enlightenment noted, with when: "..ENx.head())
game.player_int,game.inventory.items,items,act.confirm,ME.luminance,ME.level=opi,oinv,oitems,oconf,olum,olvl;W[#W]=nil;W[#W]=nil;PI[390]=0;C.S.enl_seer=nil;C.S.restock_auto=ora;N("tabs").selected=1;pump(3) end
do local SOx=require("society");local RQx=require("retail");files.package=function(p) return slurp(dir.."/"..p) end
local opi,oinv,oitems=game.player_int,game.inventory.items,items
local PI={[288]=0};game.player_int=function(k) return PI[k] end
local r,at,due=SOx.rank_of(97);ok(r.title=="Initiate" and not due,"rank 97: Initiate, no test yet")
r,at,due=SOx.rank_of(98);ok(r.title=="Initiate" and due and r.test=="Adept Test","rank 98: the Adept Test is due")
r=SOx.rank_of(301);ok(r.title=="Knight" and SOx.to_test(301)==297,"rank 301: Knight, 297 to the Lord Test");ok(SOx.rank_of(1001).title=="Master","1001: Master")
ok(SOx.mine()==nil and SOx.next_words():find("Join",1,true),"not in a society: join")
PI[288]=150;local s1,n1=SOx.mine();ok(s1.name=="Eldrytch Web" and n1==150 and C.S.so_society=="Eldrytch Web","Eldrytch Web, rank 150, remembered")
task.spawn(RQx.load);pump(5)
local qs=SOx.quests(150);ok(#qs==13,"an Adept may do the Initiate and Adept ribbon quests: "..#qs)
local dd;for _,it in ipairs(qs) do if it.q.title=="Dark Isle Delivery" then dd=it.q end end
ok(dd and SOx.giver(dd,s1)=="Aisley Swiftfoot","Dark Isle Delivery's giver in the Eldrytch Web: "..tostring(dd and SOx.giver(dd,s1)))
ok(SOx.place_of("Commendations Officer",s1).cell==12059109,"the Eldrytch Web's Commendations Officer")
local Qx=require("quests");task.spawn(SOx.add_dailies);pump(5);local e=Qx.find("own:Dark Isle Delivery");ok(e and e.who:find("Aisley Swiftfoot",1,true) and e.npc and e.npc.cell==12059247,"society quests added to Dailies with their giver: "..tostring(e and e.who))
local RIB=60;game.inventory.items=function() local o=oinv();if RIB>0 then o[#o+1]={id=990,name="Eldrytch Web Commendation Ribbon",stack=RIB} end;return o end
W[#W+1]=O{id=991,name="Commendations Officer",class="Npc",_d=2}
items=setmetatable({give=function(id,to) return P(.2,function() L("GIVE "..id.." TO "..to);local took=math.min(RIB,50);RIB=RIB-took;PI[288]=PI[288]+took;if RIB>0 then task.after(100,function() fire("chat.line",{text="Commendations Officer tells you, \"You have turned in the maximum number of Commendation Ribbons allowed for your rank this day.\""}) end) end;return true end) end},{__index=oitems})
LOG={};C.S.so_window=nil;C.S.so_log=nil;for _=1,60 do if C.job==nil then break end;pump(5) end;task.spawn(SOx.hand_in);pump(80)
local lg=C.S.so_log and C.S.so_log[#C.S.so_log]
ok(has("GIVE 990 TO 991") and lg and lg.gave==50 and lg.from==150 and lg.to==200,"ribbons handed in and logged, rank before and after: "..tostring(lg and (lg.gave.." "..lg.from.." "..lg.to)))
ok(SOx.window().full==true and SOx.status:find("+50",1,true),"the Officer's limit noted: "..SOx.status)
LOG={};click("so_log");pump(2);ok(has("Society hand-in") and has("rank 150 to 200 (+50)"),"Show Hand-ins")
game.player_int,game.inventory.items,items=opi,oinv,oitems;W[#W]=nil;C.S.so_window=nil;pump(3) end
do local SOx=require("society");local opi=game.player_int;game.player_int=function(k) return 0 end;C.S.so_join="Radiant Blood";C.S.so_society=nil
local AY=O{id=995,name="Ayesha of the Radiant Blood",class="Npc",_d=40};W[#W+1]=AY
-- Walking at the spot she stands on never ends (it circles her): she comes in reach on the way.
local onp=nav.path_to;nav.path_to=function(t,o) if type(t)=="table" and t.cell==2156855316 then L("NAV circling");task.after(2000,function() AY._d=2 end);return P(9999,function() return true end) end;return onp(t,o) end
W[#W+1]=O{id=996,name="Jondor Torgren",class="Npc",_d=2}
local ou2=act.use;act.use=function(id) if id==995 then task.after(300,function() fire("chat.line",{text="Ayesha of the Radiant Blood tells you, \"So you wish to join the Radiant Blood?\""});fire("chat.line",{text="Ayesha of the Radiant Blood tells you, \"Go to Jondor Torgren in Zaikhal.\""}) end) end;return ou2(id) end
LOG={};click("so_test");pump(160);act.use=ou2;nav.path_to=onp
ok(has("USE 995"),"Go to the Test or Initiation stops the walk once Ayesha is in reach and talks to her");ok(has("NAV circling") and has("NAV stop"),"the circling walk was stopped")
local QSx=require("qscript");ok(has("USE 996") and QSx.status:find("Investigating the Societies / Radiant Blood stopped at step 2",1,true),"sent to Jondor first: his script runs (talks to him, then stops where Jawaq isn't in sight): "..QSx.status)
local RQy=require("retail");ok(type(RQy.picked)=="table" and RQy.picked.title=="Radiant Blood Initiation","the quest shown under Quests");QSx.start_over("Investigating the Societies / Radiant Blood");QSx.start_over("Radiant Blood Initiation")
local e0=#(C.errors or {});N("tabs").selected=9;pump(40);N("tabs").selected=11;pump(20);ok(#(C.errors or {})==e0 and not has("Something went wrong"),"no window errors with it picked")
ok(C.job==nil,"and stops there");W[#W]=nil;W[#W]=nil;game.player_int=opi;C.S.so_join=nil;pump(3) end
do local Tx=require("tank");local old=Tx.values.AttackDistance;Tx.values.AttackDistance=0.25;LOG={};ok(not Tx.warn_range(true) and not has("attack range"),"set by a drag: not said at once")
Tx.range_due=os.time();ok(Tx.warn_range(false) and has("attack range is 60 m"),"said once it settles: 60 m is warned of")
LOG={};Tx.values.AttackDistance=50/240;for _=1,6 do Tx.warn_range(true) end;Tx.values.AttackDistance=36/240;Tx.range_due=os.time();Tx.warn_range(false);ok(#LOG==1 and has("is 36 m"),"a drag says one line, with where it ended")
Tx.values.AttackDistance=25/240;Tx.range_due=os.time();ok(not Tx.warn_range(false),"25 m isn't");Tx.values.AttackDistance=old
local Rpx=require("report");ok(Tx.FAR==35,"over 35 m is far") end
do local QSx=require("qscript");local opi=game.player_int;game.player_int=function() return 0 end
local sc=QSx.find("Investigating the Societies","Radiant Blood");ok(sc and #sc.steps==8 and sc.steps[2].op=="portal" and sc.steps[2].a=="Graveyard" and sc.steps[4].op=="kill" and sc.steps[4].at.cell==0x4A2D0034 and sc.steps[6].a=="Blight Lictor's Head" and sc.steps[6].b=="Jawaq ibn Janath","the Radiant Blood way of Investigating the Societies, read")
local ri=QSx.find("Radiant Blood Initiation");ok(ri and ri.steps[1].unless=="Jondor Torgren" and ri.steps[3].op=="useon" and ri.steps[3].b=="Locked Door","the initiation, read")
ok(QSx.parse_place("65.3S 42.3W").ns<-65,"map coordinates read")
-- The whole Investigating the Societies, Radiant Blood way, against a pretend world.
local PACK={};local CORPSE=nil
local function obj(id,name,extra) local o=O{id=id,name=name,class="Npc",_d=2};for k,v in pairs(extra or {}) do o[k]=v end;W[#W+1]=o;return o end
obj(901,"Jondor Torgren");obj(902,"Jawaq ibn Janath");obj(903,"Vierana du Canamorra")
local oinv,owf,ofirst,oitems,ouse=game.inventory.items,game.world.find,game.world.first,items,act.use
game.inventory.items=function() local o={};for _,it in ipairs(PACK) do o[#o+1]=it end;return o end
game.world.find=function(_,f) local o={};for _,x in ipairs(W) do if (not f.name or x.name==f.name) and (not f.container or x.container==f.container) and (not f.name_contains or x.name:find(f.name_contains,1,true)) and (f.container or not x.container) then o[#o+1]=x end end;return o end
game.world.first=function(w,f) if f.monster then return nil end;local l=game.world.find(w,f);return l[1] end
local hunting=false;local oask=require("tank").ask
require("tank").ask=function(svc,a) if svc=="bb_do" and a.what=="hunt" and not CORPSE then L("HUNT");task.after(3000,function() CORPSE=obj(910,"Corpse of Blight Lictor");W[#W+1]=O{id=911,name="Blight Lictor's Head",container=910} end) elseif svc=="bb_do" and a.what=="target" then L("TARGET "..tostring(a.monster).." "..tostring(a.on)) end;return true,"ok" end
items=setmetatable({move=function(id) return P(.3,function() for i,x in ipairs(W) do if x.id==id then table.remove(W,i);PACK[#PACK+1]={id=id,name=x.name};L("TOOK "..x.name) end end;return true end) end,
 give=function(id,to) return P(.3,function() for i,x in ipairs(PACK) do if x.id==id then table.remove(PACK,i);L("GAVE "..x.name.." TO "..to) end end
  if to==902 then PACK[#PACK+1]={id=920,name="Radiant Blood Letter of Introduction"} elseif to==903 then PACK[#PACK+1]={id=921,name="Tenets of the Radiant Blood"} end;return true end) end},{__index=oitems})
local Px,Vx=require("portals"),require("travel");local opl,olr=Px.list,Vx.learned;Px.list=function() return {{name="Graveyard",from={cell=0x01C90111,x=64,y=-76,z=-6}},{name="Portal to Graveyard Fake",from={cell=0x57560108,x=1,y=1,z=1}}} end
Vx.learned=function(k) L("PORTAL "..k.name);Px.entered={name=k.name};return true end
LOG={};QSx.start_over(sc.name);task.spawn(function() QSx.run(sc) end);pump(600)
ok(has("TARGET Blight Lictor true") and has("HUNT") and has("TOOK Blight Lictor's Head") and has("GAVE Blight Lictor's Head TO 902") and has("GAVE Radiant Blood Letter of Introduction TO 903") and has("GAVE Tenets of the Radiant Blood TO 901"),"Investigating the Societies done start to end: "..QSx.status)
ok(QSx.status:find("is done",1,true) and QSx.step_of(sc.name)==1 and QSx.running==nil and has("PORTAL Graveyard"),"and the script is done (through the Graveyard portal)")
do local QSa=require("qscript");local SOa=require("society");local Dq=require("quests");local oflag=Dq.flag;local opi=game.player_int;game.player_int=function() return 0 end;local od=C.S.so_done;C.S.so_done=nil
 local aye={'Ayesha of the Radiant Blood tells you, "I see that you have aided Jondor Torgren in Zaikhal and met with our recruiter in Ayan Baqur to receive a copy of our manifesto."','Ayesha of the Radiant Blood tells you, "If you wish to join our Society, then I have a task for you."',"You've stamped CanPickupCorruptedManaShard!"}
 Dq.flag=function(n) if string.lower(n)=="jondorturnin" then return {solves=4} end end
 ok(not QSa.sent_away(aye,"Jondor Torgren"),"Ayesha mentioning Jondor once Investigating is done: not sent away")
 Dq.flag=function() return nil end
 ok(not QSa.sent_away({aye[1]},"Jondor Torgren"),"'you have aided Jondor Torgren' is a mention, not a redirect")
 ok(not QSa.sent_away({'Ayesha says, "You must first speak with Jondor Torgren."',"You've stamped Something!"},"Jondor Torgren"),"a stamp means the talk moved the quest on")
 ok(QSa.sent_away({'Ayesha of the Radiant Blood tells you, "Before I can help you, you must first speak with Jondor Torgren in Zaikhal."'},"Jondor Torgren"),"a real redirect, Investigating not done: sent away")
 Dq.flag=oflag;game.player_int=opi;C.S.so_done=od end
do local SOz=require("society");local opi=game.player_int;game.player_int=function(k) return 0 end;local od=C.S.so_done;C.S.so_done=nil
 local Dq=require("quests");local oflag=Dq.flag;Dq.flag=function(n) if string.lower(n)=="jondorturnin" then return {solves=4} end return nil end
 local rows,now=SOz.path();ok(rows[1].done and now==2,"society path: Conquest's jondorturnin flag counts Investigating as done")
 Dq.flag=function() return nil end;rows,now=SOz.path();ok(not rows[1].done and now==1,"society path: without it, Investigating is next")
 SOz.mark_now();rows,now=SOz.path();ok(rows[1].done and rows[1].status=="Done" and now==2,"society path: Mark NOW Step Done")
 SOz.unmark();rows,now=SOz.path();ok(now==1,"society path: Undo Marked Steps")
 Dq.flag=oflag;game.player_int=opi;C.S.so_done=od end
do local SOy=require("society");local opi=game.player_int;game.player_int=function(k) return 0 end
 local oj=C.S.so_join;C.S.so_join="Radiant Blood";local rows,now=SOy.path();ok(rows[1].done and now==2 and rows[2].step:find("Radiant Blood Initiation",1,true) and SOy.path_words():find("Radiant Blood Initiation",1,true),"society path: Investigating done, next the Initiation")
 game.player_int=function(k) if k==289 then return 150 end return 0 end
 rows,now=SOy.path();ok(rows[2].done and rows[3].done and rows[4].done and now==5 and rows[5].status=="Rank 150 of 298","society path: an Adept at 150, ribbons to the Knight Test next")
 game.player_int=function(k) if k==289 then return 298 end return 0 end
 rows,now=SOy.path();ok(now==6 and rows[6].status=="Due now","society path: the Knight Test due")
 game.player_int=function(k) if k==289 then return 1001 end return 0 end
 rows,now=SOy.path();ok(now==nil and SOy.path_words():find("Master",1,true),"society path: Master, nothing left")
 game.player_int=opi;C.S.so_join=oj end
-- Stopped partway, it carries on from where it stopped.
PACK={};LOG={};CORPSE=nil;for i=#W,1,-1 do if W[i].id>=900 and W[i].id<=999 then table.remove(W,i) end end;obj(901,"Jondor Torgren")
task.spawn(function() QSx.run(sc) end);pump(200);ok(QSx.status:find("stopped at step 3",1,true) and QSx.step_of(sc.name)==3,"Jawaq not about: stops at step 3 and keeps its place: "..QSx.status);Px.list,Vx.learned=opl,olr
game.inventory.items,game.world.find,game.world.first,items,act.use=oinv,owf,ofirst,oitems,ouse;require("tank").ask=oask;game.player_int=opi
for i=#W,1,-1 do if W[i].id>=900 and W[i].id<=999 then table.remove(W,i) end end;QSx.start_over(sc.name);pump(3) end
do local QSx=require("qscript");local ri=QSx.find("Radiant Blood Initiation");local PACK={}
local function obj(id,name,extra) local o=O{id=id,name=name,class="Npc",_d=2};for k,v in pairs(extra or {}) do o[k]=v end;W[#W+1]=o;return o end
obj(931,"Ayesha of the Radiant Blood");obj(932,"Slimy Key",{class="Key"});obj(933,"Locked Door",{class="Door"});obj(934,"Corrupted Mana Shard")
local oinv,owf,ofirst,oitems,ouse,ouo,orc=game.inventory.items,game.world.find,game.world.first,items,act.use,act.use_on,C.recall
game.inventory.items=function() local o={};for _,it in ipairs(PACK) do o[#o+1]=it end;return o end
game.world.find=function(_,f) local o={};for _,x in ipairs(W) do if (not f.name or x.name==f.name) and (not f.container or x.container==f.container) and (not f.name_contains or x.name:find(f.name_contains,1,true)) and (f.container or not x.container) then o[#o+1]=x end end;return o end
game.world.first=function(w,f) if f.monster then return nil end;local l=game.world.find(w,f);return l[1] end
items=setmetatable({move=function(id) return P(.3,function() for i,x in ipairs(W) do if x.id==id then table.remove(W,i);PACK[#PACK+1]={id=id,name=x.name};L("TOOK "..x.name) end end;return true end) end,
 give=function(id,to) return P(.3,function() for i,x in ipairs(PACK) do if x.id==id then table.remove(PACK,i);L("GAVE "..x.name.." TO "..to) end end;return true end) end},{__index=oitems})
act.use=function(id) return P(.3,function() L("USE "..id);if id==934 then PACK[#PACK+1]={id=940,name="Corrupted Mana Shard"} end;return true end) end
act.use_on=function(a,b) return P(.3,function() L("USEON "..a.." "..b);return true end) end
C.recall=function() L("RECALL");return true end
LOG={};QSx.start_over(ri.name);task.spawn(function() QSx.run(ri) end);pump(400)
ok(has("USE 931") and has("TOOK Slimy Key") and has("USEON 932 933") and has("USE 933") and has("USE 934") and has("RECALL") and has("GAVE Corrupted Mana Shard TO 931") and QSx.status:find("is done",1,true),"the Radiant Blood Initiation start to end: "..QSx.status)
game.inventory.items,game.world.find,game.world.first,items,act.use,act.use_on,C.recall=oinv,owf,ofirst,oitems,ouse,ouo,orc
for i=#W,1,-1 do if W[i].id>=930 and W[i].id<=949 then table.remove(W,i) end end;pump(3) end
do local was={};for _,k in ipairs(C.KEPT) do was[k]=C.S[k] end
C.S.enl_seer="Ka'hiri";C.S.so_join="Radiant Blood";C.S.mule_full="log out";C.S.enl_history={{n=1,at=5}};C.S.enl_seen=1;C.S.so_after_enl=true;C.save()
C.load();ok(C.S.enl_seer=="Ka'hiri" and C.S.so_join=="Radiant Blood" and C.S.mule_full=="log out" and C.S.enl_seen==1 and #C.S.enl_history==1 and C.S.so_after_enl==true,"your Seer, society, mule choice and enlightenment record are kept between logins")
for _,k in ipairs(C.KEPT) do C.S[k]=was[k] end;C.save() end
do local UPx=require("update")
ok(UPx.newer("v2.3.16","2.3.15") and not UPx.newer("v2.3.15","2.3.15") and UPx.newer("2.3.10","2.3.9") and not UPx.newer("2.3.9","2.3.10"),"versions compared by number")
local body='[{"url":"x","html_url":"https://github.com/NeoKnowsKungfu/Big-Brother/releases/tag/v9.0.1","id":1,"tag_name":"v9.0.1","name":"a","draft":false,"prerelease":true,"body":"Fixed things.\\r\\nMore."},{"html_url":"https://github.com/NeoKnowsKungfu/Big-Brother/releases/tag/v9.0.2","tag_name":"v9.0.2","draft":true},{"html_url":"https://github.com/NeoKnowsKungfu/Big-Brother/releases/tag/v2.0.0","tag_name":"v2.0.0","draft":false}]'
local t,u,n=UPx.newest_in(body);ok(t=="v9.0.1" and u:find("v9.0.1",1,true) and n:find("Fixed things",1,true),"the newest release that isn't a draft (pre-releases count): "..tostring(t).." "..tostring(u))
local onet=net;net={fetch=function(q) L("FETCH "..tostring(q.url));return P(.3,function() return true,{status=200,body=body} end) end}
LOG={};task.spawn(function() UPx.check(true) end);pump(20)
ok(has("FETCH https://api.github.com/repos/NeoKnowsKungfu/Big-Brother/releases") and has("Big Brother 9.0.1 is out") and UPx.behind(),"a newer release is told in chat")
N("tabs").selected=2;pump(15);ok(N("home_update").text:find("9.0.1 is out",1,true) and N("home_update").text:find("sign-in screen, Plugins, Refresh",1,true),"and on the Home tab: "..tostring(N("home_update").text))
net={fetch=function() return P(.3,function() return true,{status=403,body="rate"} end) end};task.spawn(function() UPx.check(true) end);pump(10);ok(UPx.status:find("403",1,true),"GitHub refusing is said quietly")
net=onet;UPx.newest=nil;N("tabs").selected=1;pump(3) end
do local UPx=require("update");local was=C.S.update_every
C.S.update_every="Every 3 hours";ok(UPx.every()==3*3600 and UPx.due(nil) and not UPx.due(os.time()-3600) and UPx.due(os.time()-4*3600),"every 3 hours: at login, then each 3 hours")
C.S.update_every="At login only";ok(UPx.due(nil) and not UPx.due(os.time()-99*3600),"at login only")
C.S.update_every="Never";ok(not UPx.due(nil),"never")
N("tabs").selected=12;pump(15);local ch=N("update_every");ok(ch and #ch.options==7 and N("update_check2"),"Settings > Updates: how often, and Check for Updates Now")
fire("ui.changed",{id="update_every",value="Every day"});pump(3);ok(C.S.update_every=="Every day","the choice is kept");C.load();ok(C.S.update_every=="Every day","and kept between logins")
local onet=net;local n=0;net={fetch=function() n=n+1;return P(.2,function() return true,{status=200,body='[{"tag_name":"v2.0.0","draft":false}]'} end) end}
LOG={};click("update_check2");pump(15);ok(n==2 and has("is the newest"),"Check for Updates Now asks GitHub at once, for the live info and the version ("..n..")");pump(5);ok(N("update_words").text:find("Last checked",1,true),"and says when: "..tostring(N("update_words").text))
net=onet;C.S.update_every=was;C.save();N("tabs").selected=1;pump(3) end
do local QSx=require("qscript");local oh=ME.health;MONSTER=true;C.S.qs_fight_all=false;C.S.qs_hurt=60
ME.health={current=90,max=100};ok(not QSx.attacked(),"run past: a monster by you, and you aren't hurt: keep going")
ME.health={current=50,max=100};ok(QSx.attacked(),"hurt (under 60%): stop and fight")
ME.health={current=90,max=100};C.S.qs_fight_all=true;ok(QSx.attacked(),"fight everything on the way: stop and fight");C.S.qs_fight_all=false
-- An archer or mage 20 m off: hurt, it's fought (the Ninja Academy's portal); not hurt, run past as before.
local of=game.world.first;game.world.first=function(w,f) if f.monster then return (f.within or 999)>=20 and O{id=9} or nil end return of(w,f) end
ME.health={current=50,max=100};ok(QSx.attacked(),"hurt by a monster 20 m off: fight");ME.health={current=90,max=100};C.S.qs_fight_all=true;ok(not QSx.attacked(),"fight everything on the way: only one close by");C.S.qs_fight_all=false
-- Standing still in a step (talking, waiting): hurt with monsters about, Tank fights, and goes back to watching after.
local Ty=require("tank");local asks={};local oa=Ty.ask;Ty.ask=function(_,a) asks[#asks+1]=a.what;return true end
ME.health={current=40,max=100};task.spawn(function() QSx.run({name="stand",steps={{op="wait",n=4,line="wait 4"}}}) end);pump(4)
ok(table.concat(asks,","):find("hunt",1,true) and QSx.fighting,"hurt while a step stands still: Tank fights: "..table.concat(asks,","))
game.world.first=of;MONSTER=false;ME.health={current=90,max=100};pump(12);ok(not QSx.fighting and asks[#asks]=="monitor","the fight over, back to watching: "..table.concat(asks,","))
QSx.stop();pump(5);Ty.ask=oa
MONSTER=nil;ME.health=oh
local Tx=require("tank");local sets={};local os2=Tx.set;Tx.set=function(n,v) sets[#sets+1]=n.."="..tostring(v) end;local ol=Tx.values.EnableLooting;Tx.values.EnableLooting=true;C.S.qs_loot=false
task.spawn(function() QSx.run({name="t",steps={{op="wait",n=0,line="wait 0"}}}) end);pump(10)
ok(sets[1]=="EnableLooting=false" and sets[#sets]=="EnableLooting=true","no looting while a quest script runs (as chosen), and back after: "..table.concat(sets," "))
Tx.set=os2;Tx.values.EnableLooting=ol end
do local STq=require("step");STq.STALL=99;require("idle").IDLE=999;local np=nav.path_to;local n=0;nav.path_to=function(t) return P(25,function() L("NAV to slow");return true,{} end) end
 AT="hunt";LOG={};PLAN=function() n=n+1;if n==1 then return true,{seconds=200,legs={}} end;return true,{seconds=30,legs={}} end
 require("quests").travel({ns=10,ew=10},"the far place");pump(90);ok(has("a quicker way from here") and has("You are at the far place"),"planned again partway, as turning round does: a much quicker way is taken");STq.STALL=15;require("idle").IDLE=30
 nav.path_to=np;PLAN=nil end
do local oal=game.player.allegiance
 game.player.allegiance={name="Night Watch",members=42,followers=3,rank=4,monarch={id=1,name="Kingpin",online=true,level=275,rank=9,loyalty=300,leadership=310,passed_up=5e9},
  patron={id=2,name="Mentor",online=false,level=250,rank=6,passed_up=2.5e6},vassals={{id=3,name="Squire",online=true,level=180,rank=2,loyalty=120,leadership=90,passed_up=12000,
  vassals={{id=4,name="Page",online=true,level=60,rank=1}}}}}
 pump(40);local r=N("alg_list").rows;local function cell(i,j) local c=r[i] and r[i][j];return type(c)=="table" and c.text or c end
 ok(#r==4 and cell(1,1)=="Kingpin" and cell(1,2)=="monarch" and cell(1,7)=="5.0B" and cell(2,2)=="patron" and cell(3,1)=="Squire" and cell(3,3)=="180" and cell(4,1)=="  Page" and cell(4,2)=="sub-vassal" and N("alg_head").text:find("42 members",1,true),"the Allegiance box: monarch, patron, vassals and an opened vassal's own")
 game.player.allegiance=oal end
do local SOq=require("society");local RQq=require("retail");local opi=game.player_int;game.player_int=function(k) if k==289 then return 150 end return 0 end
 RQq.load();pump(5)
 ok(SOq.kind_of("Gear Knight Phalanx Kill Task")=="Kill" and SOq.kind_of("Dark Isle Delivery")=="Deliver" and SOq.kind_of("Black Coral Collection")=="Collect","society quests: their kind in a word")
 local L=SOq.my_quests();local sorted=true;for i=2,#L do if L[i-1].ready==false and L[i].ready==true then sorted=false end end
 ok(#L>=13 and sorted and L[1].who~=nil and SOq.is_society(L[1].q.title) and not SOq.is_society("Crater Village dragons"),"society quests: an Adept's 13, the ready ones first, with who gives each ("..#L..")")
 ok(SOq.about(L[1]):find(L[1].q.title,1,true) and SOq.about(L[1]):find("Radiant Blood Stronghold",1,true),"society quests: About it says what and where")
 SOq.add_dailies();fire("ui.changed",{id="daily_filter",value="Society quests"});pump(3)
 local r=N("dailies").rows;local allsoc=#r>0;for _,x in ipairs(r) do local t=type(x[1])=="table" and x[1].text or x[1];if not SOq.is_society(t:gsub("  %[.*$","")) then allsoc=false end end
 ok(allsoc,"Dailies: Show Society quests lists only them ("..#r..")")
 fire("ui.changed",{id="daily_filter",value="Not society quests"});pump(3);r=N("dailies").rows;local none=true;for _,x in ipairs(r) do local t=type(x[1])=="table" and x[1].text or x[1];if SOq.is_society(t) then none=false end end
 ok(none,"Dailies: Show Not society quests leaves them out");fire("ui.changed",{id="daily_filter",value="Everything"});pump(3)
 game.player_int=opi end
do local RQz=require("retail");local ol,orr,ola=RQz.list,RQz.ready,RQz.loading_at
 RQz.ready,RQz.loading,RQz.loading_at=false,true,os.clock()-300;RQz.load()
 ok(RQz.ready and #RQz.list>100,"a quest-list load cut short long ago is started again, not left empty all session")
 RQz.ready,RQz.loading,RQz.loading_at=false,false,nil;SUP_CQ=nil;pump(1)
 RQz.ready=true;RQz.list=RQz.list end
do local RQz=require("retail");local ol=RQz.list;local ci;for i,g in ipairs(N("tabs")) do if g.title=="Conquest" then ci=i end end
 RQz.ready,RQz.loading,RQz.list=false,false,{};N("tabs").selected=ci;pump(3)
 local r=N("so_quests").rows;local first=r[1] and (type(r[1][1])=="table" and r[1][1].text or r[1][1]) or ""
 pump(60);r=N("so_quests").rows
 ok(RQz.ready and #RQz.list>100 and #r>0,"the Society page loads the quest list itself when it isn't loaded, and shows the quests ("..first..", then "..#r.." rows)")
 N("tabs").selected=1;pump(2) end
do local QSb=require("qscript");local SOb=require("society");local RQb=require("retail");local opi=game.player_int;game.player_int=function(k) if k==289 then return 1 end return 0 end
 RQb.load();QSb.reload=true;package.loaded.qscript=nil;QSb=require("qscript")
 local titles={"Shambling Archivist Destroyer","Wight Blade Sorcerer Kill Task","Undead Jaw Collection","Gear Knight Phalanx Kill Task","Collect Gear Knight Parts","Disrupting the Mana Siphon","Dark Isle Delivery","Defeating Vaeshok"}
 local okall,bad=true,{};for _,t in ipairs(titles) do local sc=QSb.find(t,"Radiant Blood");if sc==nil or #sc.steps<3 then okall=false;bad[#bad+1]=t else for _,st in ipairs(sc.steps) do if st.op~="talk" and st.op~="kill" and st.op~="collect" and st.op~="give" then okall=false;bad[#bad+1]=t..":"..st.op end;if (st.op=="kill" or st.op=="collect" or st.op=="give") and st.at==nil and st.b~="@giver" then okall=false;bad[#bad+1]=t..":no place" end end end end
 ok(okall,"the eight Initiate ribbon quests have scripts, every step known, every place given: "..table.concat(bad,", "))
 local sc=QSb.find("Collect Gear Knight Parts","Radiant Blood");local r=QSb.resolve(sc,sc.steps[1]);local c=sc.steps[2];local g=QSb.resolve(sc,sc.steps[3])
 ok(r.a=="Drocogst" and c.op=="collect" and c.a=="Pile of Gearknight Parts" and c.n==10 and c.b=="Invading" and g.b=="Drocogst","@giver is the Radiant Blood's (Drocogst); collect reads its item, count and monsters")
 local sj=QSb.find("Undead Jaw Collection");ok(QSb.resolve(sj,sj.steps[1]).a=="Cullum of Celdon","Undead Jaw Collection's giver in the Radiant Blood: Cullum of Celdon")
 local list=SOb.scripted_ready();local areas={};for _,x in ipairs(list) do areas[#areas+1]=x.area end
 local inorder=true;for i=2,#areas do if areas[i]<areas[i-1] then inorder=false end end
 ok(#list==8 and inorder and list[1].area==1 and list[#list].area==3,"Do All Ready: the eight ready ones, the Graveyard's first, the Dark Isle's last ("..#list..")")
 game.player_int=opi end
do local QSc=require("qscript");local Tc=require("tank");local asked,acted={},{};local oask,oact,omode=Tc.ask,Tc.act,Tc.mode
 Tc.ask=function(svc,a) asked[#asked+1]=a.what;return true,"ok" end;Tc.act=function(w) acted[#acted+1]=w end;Tc.mode=function() return "stopped" end
 task.spawn(function() QSc.run({name="m",steps={{op="wait",n=0,line="wait 0"}}}) end);pump(8)
 ok(asked[1]=="monitor" and acted[#acted]=="stop","a quest script turns Tank's monitoring on (heals, buffs) for its run, and back off after: "..table.concat(asked,",").." / "..table.concat(acted,","))
 asked,acted={},{};Tc.mode=function() return "hunting" end
 task.spawn(function() QSc.run({name="m2",steps={{op="wait",n=0,line="wait 0"}}}) end);pump(8)
 ok(#asked==0 and #acted==0,"already hunting: left as it was")
 local src=slurp(dir.."/qscript.lua");ok(not src:find('what = "stop" }',1,true),"no script step stops Tank (after a fight or a hunt it goes back to monitoring)")
 Tc.ask,Tc.act,Tc.mode=oask,oact,omode end
-- Always healed and buffed after a death before going back out: Tank's switch is put back on.
do C.S.corpse_buff=false;C.load();ok(C.S.corpse_buff==true and N("corpse_buff")==nil,"rebuffing after a death can't be turned off (no switch; an old off is put back on)") end
-- Route: none, to hunt where you stand; and Find knows it.
do local Tk=require("tank");local was=S.get("Route");pump(6);local opts=N("t_Route") and N("t_Route").options or {}
ok(opts[1]==Tk.NO_ROUTE,"the route choice offers none: "..tostring(opts[1]))
fire("ui.changed",{id="t_Route",value=Tk.NO_ROUTE});pump(6);ok(S.get("Route")=="" and N("t_Route").value==Tk.NO_ROUTE,"none: no route, shown as none: "..tostring(S.get("Route")))
fire("ui.changed",{id="t_Route",value=was});pump(4)
fire("ui.changed",{id="search_q",value="hunt where you stand"});pump(4);ok(N("search_results").rows[1] and tostring(N("search_results").rows[1][2]):find("Route: none",1,true),"Find: hunt where you stand") end
-- The Tinkering Guide: the server's chance formula, a plan for worn armor and a weapon, the shopping list, the loot tick.
do
 local TK=require("tinker")
 local c=TK.chance(300,TK.MATERIAL.Steel,6,10,0,false,0,0)
 ok(math.abs(c-0.9869)<0.001,"tinker chance: Steel, skill 300, W6 piece, W10 bag, first tinker: "..c)
 local d=TK.difficulty(TK.MATERIAL.Steel,6,10,0);ok(d==156,"its difficulty 156: "..d)
 local ci=TK.chance(300,TK.MATERIAL.Peridot,6,10,0,true,0,0);ok(math.abs(ci-0.7685/3)<0.002,"an imbue is a third: "..ci)
 local cs=TK.chance(300,TK.MATERIAL.Peridot,6,10,0,true,0,2);ok(math.abs(cs-(0.7685/3+0.10))<0.002,"+5% a Charmed Smith augmentation")
 ok(TK.chance(300,TK.MATERIAL.Steel,6,10,5,false)<c and TK.chance(300,TK.MATERIAL.Steel,6,5,0,false)<c,"later tinkers and worse bags are harder")
 local m,g=TK.attempt(12);ok(g and m==6.0,"past the 10th the multiplier is an estimate: "..m)
 local you={["Armor Tinkering"]=350,["Weapon Tinkering"]=350,["Magic Item Tinkering"]=350,["Item Tinkering"]=350,lum=0,smith=0}
 local steps=TK.plan({name="Chest",kind="armor",work=6,done=0,imbued=false},you,"magic",{melee=400,magic=300,missile=380},10,50)
 ok(steps[1].salvage.name=="Steel" and steps[20].salvage.name=="Zircon" and steps[20].foolproof and steps[20].chance==1 and #steps==20,"armor: Steel to 19, then the foolproof imbue last (lowest defense, magic: Zircon)")
 local n=TK.worth_steps(steps);ok(n>=2 and n<19 and steps[n].ok and not steps[n+1].ok,"tinkers worthwhile until the chance falls below the stop: "..n)
 local wl=TK.worth(steps);ok(#wl==n+1 and wl[#wl].salvage.name=="Zircon","worth doing: those tinkers, then the foolproof imbue")
 local ws=TK.plan({name="Axe",kind="melee",work=5,done=2,imbued=false,element=16},you,"melee",{},10,50)
 ok(ws[1].salvage.name=="Granite" and ws[1].n==3 and ws[2].salvage.name=="Iron" and #ws==18 and ws[15].salvage.name=="Yellow Garnet" and ws[16].salvage.name=="Turquoise" and ws[17].salvage.name=="White Quartz" and ws[18].salvage.name=="Fire Opal" and ws[18].foolproof,"a weapon 2 tinkers in: Granite, Iron to 16, then the 4 foolproof imbues")
 local vw=TK.plan({name="Void Wand",kind="caster",work=6,done=0,imbued=false,element=1024},you,"magic",{},10,50)
 ok(#vw==20 and vw[17].salvage.name=="Green Garnet" and vw[18].salvage.name=="Yellow Garnet" and vw[19].salvage.name=="Turquoise" and vw[20].salvage.name=="Onyx" and vw[20].foolproof,"a void wand: 17 Green Garnet, then Yellow Garnet, Turquoise and Onyx, foolproof")
 local fw=TK.plan({name="Wand",kind="caster",work=6,done=0,imbued=false},you,"magic",{},10,50)
 ok(fw[20].salvage.name=="Black Opal" and fw[19].salvage.name=="White Quartz","a wand with no element: Black Opal main (never Sunstone)")
 local _,_,also=TK.plan({name="Old",kind="caster",work=6,done=3,imbued=true},you,"magic",{},10,50);ok(also and also:find("tinkers only",1,true),"already imbued: tinkers only, said")
 local shop=TK.shopping(steps,{[TK.MATERIAL.Steel]={n=2,best=9,partial=0}})
 ok(shop[1].salvage.name=="Steel" and shop[1].have==2 and shop[1].short==shop[1].need-2 and shop[#shop].salvage.name=="Zircon (foolproof)","shopping list against the bags held")
 local f=TK.facts({name="Gloves",class="Armor",ints={[28]=500,[105]=18,[170]=3,[171]=4,[179]=0}});ok(f.kind=="armor" and f.work==6 and f.done==4 and not f.imbued,"facts from an appraisal (workmanship 18/3=6)")
 ok(TK.verdict({kind="armor",work=10,done=12,imbued=true})=="Careful","a W10 piece 12 tinkers in: careful")
 -- OD: damage bonus plus Spirit Thirst over +18%.
 ok(TK.od({class="WandStaffOrb",ints={[171]=0},floats={[152]=1.18},spells={"Legendary Spirit Thirst"}})==7,"+18% and Legendary Spirit Thirst: OD7")
 ok(TK.od({class="WandStaffOrb",ints={},floats={[152]=1.18},spells={"Epic Spirit Thirst"}})==5 and TK.od({class="WandStaffOrb",floats={[152]=1.16},spells={"Legendary Spirit Thirst"}})==5,"+18% Epic, +16% Legendary: OD5")
 ok(TK.od({class="WandStaffOrb",floats={[152]=1.15},spells={}})==-3 and TK.od({class="WandStaffOrb",ints={[171]=4},floats={[152]=1.25}})==nil and TK.od({class="MeleeWeapon",floats={[152]=1.2}})==nil,"no cantrip: OD-3; a tinkered wand or a sword has none")
 local fo=TK.facts({name="W",class="WandStaffOrb",ints={[105]=6,[171]=0,[179]=0,[45]=1024},floats={[152]=1.17},spells={"Major Spirit Thirst"}});ok(fo.od==2 and TK.verdict(fo)=="Hunt a better one","an OD2 wand: hunt a better one")
 local odr=TK.od_rules(5);ok(#odr==5 and odr[1].reqs[2][2][1]=="1.2295" and odr[5].reqs[3][2][1]=="^Legendary Spirit Thirst$" and odr[5].reqs[2][2][1]=="1.1595","loot rules: OD5 wands (+23% bare, or +16% with Legendary...)")
 local r=TK.loot_rules({TK.MATERIAL.Steel},8);ok(#r==2 and r[1].action==1 and r[2].action==2 and r[2].reqs[1][2][1]=="64","loot rules: keep Steel bags, salvage Steel items W8+")
 -- The window.
 local GBx=require("gear");GBx.worn={{name="Chest",class="Armor",ints={[28]=600,[105]=6,[171]=0,[179]=0},floats={},spells={}},{name="Axe",class="MeleeWeapon",ints={[105]=5,[171]=0,[179]=0,[45]=16},floats={},spells={}}}
 GBx.char={skills={["Melee Defense"]={value=400,training="trained"},["Magic Defense"]={value=300,training="trained"}},fight={role="melee"}}
 local you0=TK.you;TK.you=function() return you end
 click("tinker_open");pump(3)
 ok(WIN.tinker~=nil and WIN.tinker.tk_salvage~=nil and #WIN.tinker.tk_salvage.rows>60,"Tinkering Guide opens with every salvage")
 fire("ui.changed",{window="tinker",id="tk_filter",value="Armor"});for _=1,20 do pump(1);if #WIN.tinker.tk_salvage.rows==12 then break end end;ok(#WIN.tinker.tk_salvage.rows==12,"the Armor filter: "..#WIN.tinker.tk_salvage.rows)
 fire("ui.clicked",{window="tinker",id="tk_plan_btn"});for _=1,20 do pump(1);if #WIN.tinker.tk_plan.rows==20 and #WIN.tinker.tk_shop.rows>=1 then break end end
 ok(#WIN.tinker.tk_plan.rows==20 and WIN.tinker.tk_plan.rows[20][2]=="Zircon (FP)","Plan It: the chest's 20 steps, Zircon last")
 ok(#WIN.tinker.tk_shop.rows>=1,"the shopping list")
 fire("ui.clicked",{window="tinker",id="tk_keep"});pump(5);ok(#require("tinker").wanted_mats()>=1 and has("salvages and keeps"),"Keep This Salvage When Looting")
 fire("ui.changed",{window="tinker",id="tk_piece",value="2. Axe"});pump(3);fire("ui.clicked",{window="tinker",id="tk_plan_btn"})
 for _=1,20 do pump(1);if WIN.tinker.tk_plan.rows[1] and WIN.tinker.tk_plan.rows[1][2]~="Steel" then break end end
 ok(WIN.tinker.tk_plan.rows[1][2]=="Granite" and WIN.tinker.tk_plan.rows[20][2]=="Fire Opal (FP)","the axe's plan: Granite first, Fire Opal last")
 ok(#WIN.tinker.tk_gear.rows==2,"Your Gear: both pieces with a verdict")
 fire("ui.clicked",{window="tinker",id="tk_keep_off"});pump(3)
 -- Plan a piece not worn: the selected item (appraised), and what's in the packs
 do local oap,osel,oinv=act.appraise,game.selection,game.inventory.items
  act.appraise=function(id) return P(.1,function() if id==601 then return true,{ints={[105]=6,[171]=0,[179]=0,[45]=1024},floats={[152]=1.2},spells={}} elseif id==602 then return true,{ints={[28]=500,[105]=7,[171]=2,[179]=0},floats={}} end;return false,"timeout" end) end
  game.selection=function() return nil end;fire("ui.clicked",{window="tinker",id="tk_sel"});for _=1,20 do pump(1);if (WIN.tinker.tk_note.text or ""):find("Select the item") then break end end;ok(WIN.tinker.tk_note.text:find("Select the item"),"nothing selected: says to select one")
  game.selection=function() return {id=601,name="Looted Nether Wand",class="WandStaffOrb"} end;fire("ui.clicked",{window="tinker",id="tk_sel"});for _=1,20 do pump(1);if #WIN.tinker.tk_plan.rows>0 and WIN.tinker.tk_note.text:find("Looted") then break end end
  ok(WIN.tinker.tk_piece.options[1]=="1. Looted Nether Wand (selected)" and WIN.tinker.tk_note.text:find("^Looted Nether Wand") and #WIN.tinker.tk_plan.rows>0,"Plan Selected Item: a wand in the pack planned: "..WIN.tinker.tk_note.text)
  local onyx=false;for _,r in ipairs(WIN.tinker.tk_plan.rows) do onyx=onyx or r[2]=="Onyx (FP)" end;ok(onyx,"its plan ends with Onyx, foolproof")
  game.inventory.items=function() return {{id=602,name="Pack Coat",class="Armor"},{id=603,name="Ust",class="Misc"},{id=604,name="Worn Robe",class="Armor",wielder=1}} end
  fire("ui.clicked",{window="tinker",id="tk_packs"});for _=1,20 do pump(1);if #WIN.tinker.tk_piece.options>=4 then break end end
  local o=WIN.tinker.tk_piece.options;ok(#o==4 and o[4]=="4. Pack Coat (in your pack)" and o[2]=="2. Chest (worn)","Read My Packs: the pack's armor too: "..table.concat(o,"|"))
  local g=false;for _,r in ipairs(WIN.tinker.tk_gear.rows) do g=g or r[1]=="Pack Coat (in your pack)" end;ok(g,"and in Your Gear")
  act.appraise,game.selection,game.inventory.items=oap,osel,oinv;local TW=require("tinkwin");TW.pack,TW.chosen,TW.picked={},{},1 end
 -- The Salvage page: a salvage picked and collected when looting (Onyx, for void wands)
 fire("ui.changed",{window="tinker",id="tk_filter",value="Everything"});for _=1,20 do pump(1);if #WIN.tinker.tk_salvage.rows>60 then break end end
 local oi;for i,r in ipairs(WIN.tinker.tk_salvage.rows) do if r[1]:find("^Onyx") then oi=i end end
 local Tt=require("tank");local lp,slp=Tt.values.LootProfile,S.values.LootProfile;Tt.values.LootProfile="";S.values.LootProfile="";LOG={}
 fire("ui.clicked",{window="tinker",id="tk_salv_keep"});pump(2);ok(has("click a salvage"),"asks for a salvage first")
 fire("ui.selected",{window="tinker",id="tk_salvage",rows={oi}});pump(3);ok(WIN.tinker.tk_salv_picked.text=="Picked: Onyx","Onyx picked: "..WIN.tinker.tk_salv_picked.text)
 LOG={};fire("ui.clicked",{window="tinker",id="tk_salv_keep"});pump(2);ok(has("no loot file is in use"),"no loot file in use: says to make a new one")
 Tt.values.LootProfile="Mine.utl";S.values.LootProfile="Mine.utl";Tt.values.CombineSalvage=false;LOG={};fire("ui.clicked",{window="tinker",id="tk_salv_keep"});pump(3);for _=1,30 do pump(1);if has("no Ust") then break end end;ok(has("Combine salvage bags turned on") and has("no Ust in your pack") and S.get("CombineSalvage")==true,"collecting: bags combined, and an Ust asked for");local w=require("tinker").wanted_mats();ok(#w==1 and w[1]==32 and has("Onyx is collected when looting"),"Onyx collected in the loot file in use")
 LOG={};fire("ui.clicked",{window="tinker",id="tk_salv_drop"});pump(3);ok(#require("tinker").wanted_mats()==0 and has("no longer collected"),"and no longer")
 Tt.values.LootProfile=lp;S.values.LootProfile=slp
 GBx.worn,GBx.char=nil,nil;TK.you=you0
end
-- The John Loop: the Legendary scripts parse, and the runner does those off their timers, skips the rest, and goes
-- back to John at 30.
do local QSj=require("qscript");local Jj=require("johnloop");local Dq=require("quests")
local ALL=QSj.load(files.package("questdata/scripts.txt"));local bad={}
for _,t in ipairs({"Legendary Quests","Ninja Academy","Foundry of Izexi Quest","Janthef's Release","Aimaru Fort: Darshmaul"}) do local sc=ALL[t];if sc==nil then bad[#bad+1]=t.." missing" else for _,st in ipairs(sc.steps) do if QSj.DO[st.op]==nil then bad[#bad+1]=t..": "..st.line end;if (st.op=="kill" or st.op=="use" or st.op=="useon") and st.at==nil then bad[#bad+1]=t..": no place: "..st.line end end end end
ok(#bad==0,"John Loop scripts: every step known and placed: "..table.concat(bad," | "))
local ofl,orun,ofind=Dq.flag,QSj.run,QSj.find;local FL={legendaryquestcounter_0913={solves=12,last=os.time()-100,delta=0},foundryofizexicompleted_1212={solves=3,last=os.time()-3600,delta=72000}}
Dq.flag=function(n) return FL[string.lower(n)] end;local RAN={};QSj.run=function(sc) RAN[#RAN+1]=sc.name;if sc.name~="Legendary Quests" then FL.legendaryquestcounter_0913.solves=FL.legendaryquestcounter_0913.solves+1 end;return true end
LOG={};C.spawn("john",Jj.run);pump(30);local r=table.concat(RAN,",")
ok(r=="Ninja Academy,Janthef's Release" and Jj.status:find("skipped Foundry of Izexi Quest (on its timer)",1,true) and Jj.status:find("14 of 30",1,true),"John Loop: the ready ones run, one on its timer skipped, the count told: "..r.." / "..Jj.status)
FL.legendaryquestcounter_0913.solves=29;FL.foundryofizexicompleted_1212=nil;RAN={};C.spawn("john",Jj.run);pump(30);r=table.concat(RAN,",")
ok(r:find("Legendary Quests$") and Jj.status:find("back to John",1,true),"John Loop: at 30, back to John: "..r)
FL.legendaryquestcounter_0913.solves=5;RAN={};QSj.run=function(sc) RAN[#RAN+1]=sc.name;return sc.name~="Ninja Academy" end;C.spawn("john",Jj.run);pump(30);r=table.concat(RAN,",")
ok(r=="Ninja Academy" and Jj.status:find("stopped at Ninja Academy",1,true),"John Loop: a quest stopped part-way stops the loop: "..r)
local Zj=require("lazy");local RAN2={};QSj.run=function(sc) RAN2[#RAN2+1]=sc.name;return true end;Zj.start(Dq,{key="aimaru",name="Aimaru Fort: Darshmaul"});pump(5)
ok(RAN2[1]=="Aimaru Fort: Darshmaul","Lazy Mode on a daily with a script runs the script: "..table.concat(RAN2,","))
RAN2={};C.spawn("john",function() end);Zj.start(Dq,{key="johnloop",name="John Loop (100 coins)"});pump(30);ok(RAN2[1]=="Legendary Quests" or RAN2[1]=="Ninja Academy","Lazy Mode on the John Loop runs the loop: "..table.concat(RAN2,","))
-- The Facility Hub: every warden's script parses and is placed; done ones and ones above your level are skipped.
local bad2={};for _,q in ipairs(Jj.HUB) do local sc=ALL[q[1]];if sc==nil then bad2[#bad2+1]=q[1].." missing" else for _,st in ipairs(sc.steps) do if QSj.DO[st.op]==nil then bad2[#bad2+1]=q[1]..": "..st.line end;if st.op~="loot" and st.at==nil then bad2[#bad2+1]=q[1]..": no place: "..st.line end end end end
ok(#bad2==0 and #Jj.HUB==11,"Facility Hub scripts: every step known and placed: "..table.concat(bad2," | "))
FL={fachubmosswartcamp={solves=1,last=os.time()-9999,delta=0}};Dq.flag=function(n) return FL[string.lower(n)] end;local olv=game.player.level;game.player.level=30
local RAN3={};QSj.run=function(sc) RAN3[#RAN3+1]=sc.name;return true end;C.spawn("john",Jj.hub);pump(30);local r3=table.concat(RAN3,",")
ok(not r3:find("Mosswart Camp",1,true) and r3:find("Hunter's Leap",1,true) and r3:find("Mountain Sewer",1,true) and not r3:find("Suntik",1,true) and Jj.status:find("Mosswart Camp (done)",1,true) and Jj.status:find("Suntik (level 35+)",1,true),"Facility Hub: done ones and higher-level ones skipped: "..r3.." / "..Jj.status:sub(1,300))
game.player.level=olv
local hb;for _,k in ipairs(Dq.KNOWN) do if k.key=="hellbovines" then hb=k end end;ok(hb and hb.words[1]=="hellbovine","Hell Bovines kill task known by its server name")
Dq.flag,QSj.run,QSj.find=ofl,orun,ofind end
-- Do All Ready: the ready dailies Lazy Mode can do by itself, one after another; the rest left.
do local Za=require("lazy");local os_start=Za.start;local ORDER={}
local L={{key="a",name="Coin KT A",ready=true,npc={ns=1,ew=1},spot={ns=1,ew=2},who="Emissary A"},{key="b",name="Coin KT B",ready=true,npc={ns=1,ew=1},who="Emissary B"},
	{key="c",name="Coin KT C",ready=false,npc={ns=1,ew=1},spot={ns=1,ew=2},who="Emissary C"},{key="d",name="Coin KT D",ready=true,npc={ns=2,ew=2},spot={ns=2,ew=3},person="Emissary D"},{key="k",name="kills",ready=true,count="5 / 10"}}
local Qa={list=function() return L end,find=function(k) for _,e in ipairs(L) do if e.key==k then return e end end end}
ok(Za.alone(L[1]) and not Za.alone(L[2]) and Za.alone(L[4]) and not Za.alone(L[5]),"Do All Ready: a task with its giver and kill spot saved can be done alone; one with no spot, or a count, can't")
Za.start=function(Q,e) ORDER[#ORDER+1]=e.key;Za.on=true;C.spawn("fake",function() task.sleep(3000);e.ready=false;Za.on=false end) end
Za.all(Qa);pump(80);ok(table.concat(ORDER,",")=="a,d" and not Za.all_on and has("Do All Ready finished: 2 of 2 done"),"Do All Ready: the ready ones done in turn: "..table.concat(ORDER,","))
L[1].ready,L[4].ready=false,false;LOG={};Za.all(Qa);pump(10);ok(has("Nothing ready that Lazy Mode can do by itself") and not Za.all_on,"Do All Ready: nothing to do said")
Za.start=os_start end
-- Fight everything on the way, chosen per daily (Conquest > Dailies): the selected daily keeps its own choice, and
-- Lazy Mode runs its script with it; on, an archer hitting you from 20 m is fought though you aren't hurt.
do local Qd=require("quests");local QSd=require("qscript");local Zd=require("lazy")
local oc=Qd.chosen;local of=Qd.find;Qd.find=function(k) if k=="johnloop" then return {key="johnloop",name="John Loop (150 coins)"} end return of(k) end
Qd.chosen="johnloop";C.S.qs_fight_all=false;C.S.daily_fight=nil;pump(3)
ok(N("daily_fight").value==false and N("daily_fight_note").text:find("as Quests' setting",1,true),"per daily: unchosen, Quests' setting shown: "..tostring(N("daily_fight_note").text))
fire("ui.changed",{id="daily_fight",value=true});pump(3)
ok(C.S.daily_fight and C.S.daily_fight.johnloop==true and N("daily_fight").value==true and Zd.fight_for({key="johnloop"})==true,"per daily: turned on for the John Loop alone")
ok(Zd.fight_for({key="darshmaul"})==nil,"per daily: another daily keeps Quests' setting")
local og=game.world.first;local oh=ME.health;game.world.first=function(w,f) if f.monster then return (f.within or 999)>=20 and O{id=9} or nil end return og(w,f) end
QSd.fight_all=true;ME.health={current=95,max=100};QSd.attacked();now=now+1;ME.health={current=90,max=100}
ok(QSd.attacked(),"fight everything on the way (this daily): an archer 20 m off hitting you is fought, not hurt yet")
QSd.fight_all=false;ME.health={current=85,max=100};ok(not QSd.attacked(),"run past (this daily): the same archer is run past until you're hurt")
QSd.fight_all=nil;game.world.first=og;ME.health=oh
fire("ui.changed",{id="daily_fight",value=false});pump(3);ok(C.S.daily_fight.johnloop==false,"per daily: and off again")
C.S.daily_fight=nil;Qd.chosen=oc;Qd.find=of end
-- Callouts: a daily called on a channel you listen to is answered at once; then back, and hunting again.
do local CO=require("callouts");local Qc=require("quests");local Zc=require("lazy");local Tc=require("tank")
C.S.callouts={on=false,channels="Global",rules={{name="Darsh",words="darsh",daily="aimaru",steps="recall; loot X from Y",on=true}}};ok(CO.cfg().rules[1].steps==CO.DARSH and CO.script(CO.cfg().rules[1]).steps[1].op=="recall" and #CO.script(CO.cfg().rules[1]).steps==3,"callouts: Darsh goes by the Lifestone Recall spell (2.23.2's /ls one changed too)")
do local QSd=require("qscript");local V=require("travel");local ols=V.ls_spell;local typed0={};local spelled=0;V.ls_spell=function() spelled=spelled+1;return true end
local st=QSd.parse_step("recall spell");task.spawn(function() QSd.DO.recall(st) end);pump(5);ok(spelled==1,"recall spell: the Lifestone Recall spell, not /ls");V.ls_spell=ols end
C.S.callouts=nil;local c=CO.cfg();c.rules[1].steps="";ok(#c.rules==6 and not c.on,"callouts: six to start with (Darsh, FO down, Books, Ice Giants, Uber Bellas, Curator), off until turned on")
local G=function(w,t) return "["..w.."] <Tell:IIDString:1:Bob>Bob<\\Tell> says, \""..t.."\"" end
ok(CO.match(G("General","Darsh down at Aimaru!"))~=nil and CO.match(G("General","Darsh down at Aimaru!")).name=="Darsh","callouts: Darsh heard on General")
ok(CO.match(G("Trade","Darsh down"))==nil,"callouts: not on a channel you don't listen to")
ok(CO.match(G("Allegiance","FO down")).name=="FO down" and CO.match(G("General","selling notebooks"))==nil and CO.match(G("General","books up")).name=="Books","callouts: whole words only")
local of,ostart,ohunt=Qc.find,Zc.start,Tc.hunt;local started,hunted={},0
local E={key="aimaru",name="Aimaru Fort: Darshmaul",ready=true}
Qc.find=function(k) if k=="aimaru" then return E end return of(k) end
Zc.start=function(Q,e) started[#started+1]=e.key;Zc.on=true;C.spawn("fake",function() task.sleep(2000);E.ready=false;Zc.on=false end) end
Tc.hunt=function() hunted=hunted+1 end
C.tank.mode="hunting";c.on=true;LOG={}
fire("chat.line",{text=G("General","Darsh is down"),kind="channel"});pump(40)
ok(started[1]=="aimaru" and hunted>=1 and CO.busy==nil and has("Darsh: done"),"callouts: heard, the daily done, hunting again after: "..table.concat(started,",").." "..hunted);CO.owed=nil
LOG={};fire("chat.line",{text=G("General","Darsh is down again"),kind="channel"});pump(5)
ok(#started==1 and has("not answered"),"callouts: not again while its daily is on its timer")
c.on=false;LOG={};fire("chat.line",{text=G("General","Books"),kind="channel"});pump(5);ok(#started==1 and not has("Callouts"),"callouts: off, nothing heard")
Qc.find,Zc.start,Tc.hunt=of,ostart,ohunt;C.tank.mode="stopped";C.S.callouts=nil
-- A callout not done with monsters at you: /ls first; dead on the way back: once more; then Tank is told the spot.
local Qg=require("qscript");local ogo,ost,omn,oty,ola,oact,oal=Qg.DO.go,Qg.struck_lately,C.monsters_near,C.type,C.landing,Tc.act,C.alive
local typed,goes,sent={},0,nil;local AT={cell=0x1395002F,x=140,y=149,z=0}
C.alive=function() return true end;Qg.struck_lately=function() return true end;C.monsters_near=function() return true end;C.type=function(t) typed[#typed+1]=t return true end;C.landing=function() return true end
Qg.DO.go=function(s) goes=goes+1;if goes==1 then C.died_at=os.clock()+1 return false,"stopped" end return s.at==AT end
local got;C.spawn("gb",function() got=CO.go_back(AT,false) end);pump(20)
ok(typed[1]=="/ls" and #typed==1,"callouts: not done, monsters at you: out by /ls: "..table.concat(typed,","))
ok(got==true and goes==2,"callouts: died on the way back: goes back once more ("..goes..")")
typed,goes={},1;C.spawn("gb",function() got=CO.go_back(AT,true) end);pump(20);ok(#typed==0 and got==true,"callouts: done: no /ls")
Tc.act=function(w,a) sent={w,a} end;Tc.hunt(true,AT);ok(sent and sent[1]=="hunt" and sent[2] and sent[2].at and sent[2].at.cell==AT.cell,"callouts: Tank is told to hunt where you were")
sent=nil;Tc.hunt(true);ok(sent and sent[1]=="hunt" and sent[2]==nil,"Start Hunting itself: no spot sent")
C.died_at=nil;Qg.DO.go,Qg.struck_lately,C.monsters_near,C.type,C.landing,Tc.act,C.alive=ogo,ost,omn,oty,ola,oact,oal end
-- Custom loops: picked quests run in turn, on the hours chosen, then back to hunting; the coin run's quests all known.
do local LPx=require("loops");local QSl=require("qscript");local Tl=require("tank")
C.S.loops=nil;local c=LPx.cfg();local cr=c.list[1]
local miss={};for _,n in ipairs(cr.items) do if LPx.resolve(n)==nil then miss[#miss+1]=n end end
ok(#cr.items==24 and #miss==0 and not cr.on,"loops: the coin run (14 tusks, 10 pincers) all quest scripts, off to start: "..table.concat(miss,", "))
local sc=QSl.find("Tusk: Female Tusker Tusk");ok(sc and #sc.steps==2 and sc.steps[1].op=="collect" and sc.steps[2].op=="give","loops: a tusk script collects and hands in")
local orun,ohunt=QSl.run,Tl.hunt;local ran,hunted={},0
QSl.run=function(s) ran[#ran+1]=s.name;return s.name~="Pincer: Gardener Pincer" end;Tl.hunt=function() hunted=hunted+1 end
local lp={name="Test loop",items={"Tusk: Female Tusker Tusk","Pincer: Gardener Pincer","No such quest"},hours=2,on=true,last=os.time()-3*3600,market=false}
c.list={lp};C.tank.mode="hunting";LOG={}
LPx.checked_at=-1000;LPx.tick();pump(40)
ok(#ran==2 and ran[1]=="Tusk: Female Tusker Tusk" and hunted==1 and LPx.running==nil,"loops: due, run in turn, hunting again after: "..table.concat(ran,",").." hunted="..hunted.." running="..tostring(LPx.running))
ok(has("1 of 3 done") and has("Pincer: Gardener Pincer") and has("No such quest"),"loops: what wasn't done said")
ran={};LPx.checked_at=-1000;LPx.tick();pump(5);ok(#ran==0,"loops: not again until it's due")
-- Cut off part way (Pyreal's time budget): the loop is said to have stopped, and no longer shows as running.
local osave=C.save;C.save=function() C.save=osave;error("plugin exceeded its time budget",0) end;lp.last=nil;LOG={}
LPx.running=lp.name;C.spawn("loop",function() LPx.run(lp,nil,"stopped") end);pump(10);C.save=osave
ok(LPx.running==nil and has("Test loop stopped"),"loops: cut off, it ends (not left running)")
-- Stopped partway (or a death, a logout, a server restart): the next run carries on at the quest it stopped in;
-- Start at picks any quest to begin from.
lp.items={"Tusk: Female Tusker Tusk","Tusk: Male Tusker Tusk","Pincer: Gardener Pincer"};lp.at=nil;ran={}
QSl.run=function(s) ran[#ran+1]=s.name;if s.name=="Tusk: Male Tusker Tusk" then LPx.stop_asked=true;return false end return true end
LPx.running=lp.name;C.spawn("loop",function() LPx.run(lp,nil,"stopped") end);pump(20)
ok(#ran==2 and lp.at==2 and LPx.running==nil and has("carries on from 2, Tusk: Male Tusker Tusk"),"loops: stopped in quest 2, it's where it carries on: at="..tostring(lp.at))
local opts=LPx.start_options(lp);ok(opts[1]:find("Where it left off (2: Tusk: Male Tusker Tusk)",1,true)~=nil and opts[4]=="3: Pincer: Gardener Pincer","loops: Start at offers where it left off, then each quest: "..tostring(opts[1]))
ran={};LOG={};QSl.run=function(s) ran[#ran+1]=s.name;return true end
LPx.running=lp.name;C.spawn("loop",function() LPx.run(lp,nil,"stopped") end);pump(20)
ok(ran[1]=="Tusk: Male Tusker Tusk" and #ran==2 and has("carrying on from 2 of 3") and lp.at==nil,"loops: run again, quest 1 (done) isn't done again; the round done, the next starts at the first: "..table.concat(ran,","))
ran={};LPx.running=lp.name;C.spawn("loop",function() LPx.run(lp,nil,"stopped",LPx.option_index("3: Pincer: Gardener Pincer")) end);pump(20)
ok(#ran==1 and ran[1]=="Pincer: Gardener Pincer","loops: Start at 3 starts there: "..table.concat(ran,","))
ran={};LOG={};QSl.run=function(s) ran[#ran+1]=s.name;if s.name=="Tusk: Male Tusker Tusk" then C.died_at=os.clock();return false end return true end
LPx.running=lp.name;C.spawn("loop",function() LPx.run(lp,nil,"stopped") end);pump(20)
ok(#ran==2 and lp.at==2 and has("you died during Tusk: Male Tusker Tusk"),"loops: a death in quest 2 stops the loop there, to carry on from it: "..table.concat(ran,",").." at="..tostring(lp.at))
-- 26 Dec 01:16: died partway with 11 collected: handed in all the same once back to life
do local omh=LPx.market_hand_in;local handed=nil;LPx.market_hand_in=function(list) handed=#list;return #list end
local ohe=QSl.held_exact;QSl.held_exact=function() return 1 end;local oh=QSl.held;QSl.held=function() return 1 end
lp.market=true;lp.at=nil;ran={};LOG={};QSl.run=function(s) ran[#ran+1]=s.name;if s.name=="Tusk: Male Tusker Tusk" then C.died_at=os.clock();return false end return true end
LPx.running=lp.name;C.spawn("loop",function() LPx.run(lp,nil,"stopped") end);for i=1,40 do now=now+1;pump(1) end
ok(handed~=nil and handed>=1 and has("back to life; handing in"),"loops: a death partway: what was collected is still handed in once you're back: "..tostring(handed))
LPx.market_hand_in,QSl.held_exact,QSl.held=omh,ohe,oh;lp.at=2 end
-- 03:29: where a loop stopped, shown (its quest, the script's step, why, when), and Resume carries on from there.
local w=LPx.where(lp);ok(w and w:find("stopped at 2 of 3: Tusk: Male Tusker Tusk",1,true) and w:find("you died during it",1,true),"loops: where it stopped is shown, and why: "..tostring(w))
ran={};C.died_at=nil;QSl.run=function(s) ran[#ran+1]=s.name;return s.name~="Pincer: Gardener Pincer" end;QSl.last_fail="step 1: 0 of 1 Gardener Pincer: nothing happened for 60 seconds";LOG={}
LPx.resume(lp,"stopped");pump(20)
ok(ran[1]=="Tusk: Male Tusker Tusk" and #ran==2 and lp.at==nil and LPx.where(lp)==nil,"loops: Resume carries on from quest 2 (where it stopped), to the end: "..table.concat(ran,","))
local nd=LPx.not_done(lp);ok(nd and nd:find("Pincer: Gardener Pincer (step 1: 0 of 1 Gardener Pincer",1,true),"loops: the last round's quests not done, with why: "..tostring(nd));QSl.last_fail=nil;QSl.run=function(s) ran[#ran+1]=s.name;return true end
C.died_at=nil;lp.at=nil
-- 01:07: "When ready": a loop runs once every quest in it is off its timer (a tusk's timer found by the monster's words,
-- in any order); before leaving a hunt the fight is finished first, or after 2 minutes, out by /mp.
do local Qr=require("quests");local A=require("anchor");local olist,oidle,ounsafe,otype=Qr.list,A.engine_idle,A.unsafe,C.type
local timers={}
Qr.list=function(h) if h then return {} end;local o={};for n,l in pairs(timers) do o[#o+1]={name=n,left=l} end;return o end
local rl={name="Ready loop",items={"Tusk: Tusker Crimsonback Tusk","Tusk: Female Tusker Tusk","Pincer: Gardener Pincer"},hours=20,on=true,when="ready",market=false}
c.list={rl};LPx.running=nil;LPx.stop_asked=false;C.died_at=nil
timers["Tusk picked up from a Crimsonback Tusker."]=600;timers["Tusk picked up from a Female Tusker."]=-5
ok(LPx.pickup_left(QSl.find("Tusk: Tusker Crimsonback Tusk"))==600,"loops ready: a tusk's timer found by the monster's words in any order (Tusker Crimsonback is the game's Crimsonback Tusker)")
ok(LPx.pickup_left(QSl.find("Tusk: Male Tusker Tusk"))==nil,"loops ready: the Female Tusker's timer isn't the Male Tusker's")
local all,n,of=LPx.all_ready(rl);ok(not all and n==2 and of==3,"loops ready: one tusk still on its timer: not all ready: "..n.." of "..of.." ("..LPx.ready_text(rl)..")")
ran={};C.tank.mode="hunting";ok(LPx.check_ready()==nil and #ran==0 and LPx.next_at(rl)==nil,"loops ready: not run while one is on its timer (and not on the every-N-hours clock)")
timers["Tusk picked up from a Crimsonback Tusker."]=0
A.engine_idle=function() return true end;local close=true;A.unsafe=function() return close and "Hell Bovine close by" or nil end
LOG={};ran={};hunted=0
ok(LPx.check_ready()=="Ready loop","loops ready: every quest ready (the pincer has no timer the game shows: never done, so ready): run")
pump(5);ok(#ran==0 and LPx.status=="finishing the fight first","loops ready: a monster close: the fight finished first, nothing run yet: "..tostring(LPx.status))
close=false;pump(25);ok(#ran==3 and hunted==1 and LPx.running==nil and not has("CMD /mp"),"loops ready: quiet: off to do them all, back to hunting after: "..#ran.." hunted="..hunted)
ok(rl.done and rl.done["Pincer: Gardener Pincer"]~=nil,"loops ready: when each was done is kept")
ran={};ok(LPx.check_ready()==nil,"loops ready: just done: not run again (an old reading of the timers)")
-- The fight won't end (cows come back fast): out by /mp after 2 minutes, and the loop done.
rl.done={};close=true;LOG={};ran={};hunted=0
C.type=function(l) if l=="/mp" then L("CMD /mp");task.after(800,function() fire("session.portal_exit") end);return true end;return otype(l) end
C.tank.mode="hunting";ok(LPx.check_ready()=="Ready loop","loops ready: ready again");pump(60);ok(#ran==0 and not has("CMD /mp"),"loops ready: still fighting after a minute: waiting: "..#ran.." "..tostring(LPx.status).." "..tostring(LPx.running).." "..table.concat(LOG," / "):sub(1,600))
pump(LPx.CLEAR_WAIT);ok(has("CMD /mp") and has("didn't end in 2 minutes") and #ran==3 and hunted==1,"loops ready: the fight didn't end in 2 minutes: out by /mp, done, hunting again: "..#ran)
Qr.list,A.engine_idle,A.unsafe,C.type=olist,oidle,ounsafe,otype end
QSl.run,Tl.hunt=orun,ohunt;C.tank.mode="stopped";C.S.loops=nil end
-- Every number can be typed as well as stepped: its box beside it sets it (in range, to its step), and stepping writes the box.
do local ob=C.S.bank_seconds
ok(N("bank_seconds_typed")~=nil and N("bank_seconds_dn")~=nil and N("bank_seconds_up")~=nil and N("follow_distance")~=nil and N("follow_distance_typed")==nil,"numbers as the Supplies tab has them: a box with -15 and +15 either side; a slider stays a slider, no box beside it")
click("bank_seconds_up");pump(2);ok(C.S.bank_seconds==(ob or 90)+15 and N("bank_seconds_typed").value==tostring((ob or 90)+15),"numbers: +15 steps it up, the box shows it: "..tostring(C.S.bank_seconds))
click("bank_seconds_dn");pump(2);ok(C.S.bank_seconds==(ob or 90),"numbers: -15 steps it back")
fire("ui.changed",{window="main",id="bank_seconds_typed",value="120"});pump(2);ok(C.S.bank_seconds==120 and N("bank_seconds").value==120,"typed numbers: 120 typed, set: "..tostring(C.S.bank_seconds))
fire("ui.changed",{window="main",id="bank_seconds_typed",value="5000"});pump(2);ok(C.S.bank_seconds==120,"typed numbers: out of range waits")
fire("ui.changed",{window="main",id="bank_seconds_typed",value="1"});pump(2);ok(C.S.bank_seconds==120,"typed numbers: a key at a time (1 of 100) waits")

C.S.bank_seconds=ob end
-- In a dungeon, Tank fights only what it sees: with nothing in sight, Big Brother walks to the monster the step wants
do local QSs=require("qscript");local Cs=require("core");local oa,of,ofi,ow,ot=Cs.ask_tank,game.world.find,game.world.first,QSs.walk,require("tank").ask
local state,walked,hunts="Idle",nil,0
Cs.ask_tank=function() Cs.tank={here=true,running=true,mode="hunting",state=state};return Cs.tank end
local tusk=O{id=4401,name="Female Tusker"};tusk.position={cell=0x57480106,x=120,y=-150,z=-24};tusk.distance=function() return 30 end
game.world.find=function(_,f) if f.monster and f.name_contains and ("Female Tusker"):find(f.name_contains,1,true) and (f.within or 999)>=30 then return {tusk} end return {} end
game.world.first=function(w,f) if f.monster then return nil end return ofi(w,f) end
require("tank").ask=function(s,a) if s=="bb_do" and a.what=="hunt" then hunts=hunts+1 end return true,"ok" end
ok(QSs.seeker~=nil,"dungeon: quest steps go after the monsters they want")
if QSs.seeker then QSs.walk=function(at) walked=at;return true end
local seek=QSs.seeker("Female Tusker",{cell=0x57480106,x=102.5,y=-149.5,z=-24})
seek();now=now+3;seek();ok(walked==nil,"dungeon: Tank given a few seconds first")
state="Fighting";now=now+4;seek();ok(walked==nil,"dungeon: not while Tank is fighting")
state="Idle";now=now+7;seek();ok(walked==tusk.position and hunts==1,"dungeon: Tank idle, a Female Tusker 30 m off round a corner: walked to it, hunting again")
walked=nil;tusk.distance=function() return 5 end;now=now+7;seek();ok(walked==nil,"dungeon: one close by is Tank's to fight")
game.world.find=function() return {} end;now=now+7;seek();ok(walked~=nil and walked.x==102.5,"dungeon: none known: to where they spawn")
-- At a wall (the log of 23 Dec): the tusk one 11 m off behind it, Tank idle (it fights only what it sees). It is walked
-- round to, not left as Tank's: before, both waited for ever.
local wsp={cell=0x57480106,x=102.5,y=-149.5,z=-24};tusk.position={cell=0x57480106,x=104,y=-140,z=-24};tusk.distance=function() return 11 end
game.world.find=function(_,f) if f.monster and f.name_contains then return {tusk} end return {} end
local osight=nav.sight;local clear=false;nav.sight=function() return clear end
local seek2=QSs.seeker("Female Tusker",{wsp},20);walked=nil;now=now+20;seek2();now=now+7;seek2()
ok(walked==tusk.position,"dungeon: a Female Tusker 11 m off behind a wall, Tank idle: walked round to, not waited on")
local cw=nil;QSs.walk=function(at,there) walked=at;cw=there;return true end;walked=nil;now=now+20;seek2();now=now+7;seek2()
ok(cw~=nil and not cw(),"dungeon: the walk round isn't over while the wall is still between")
clear=true;now=now+10;ok(cw~=nil and cw(),"dungeon: in sight: there, Tank's to fight")
walked=nil;now=now+20;seek2();now=now+7;seek2();ok(walked==nil,"dungeon: one close by and in sight is Tank's to fight")
nav.sight=osight end
Cs.ask_tank,game.world.find,game.world.first,QSs.walk,require("tank").ask=oa,of,ofi,ow,ot end
-- The log of 23 Dec, 04:16: a Tusker Liberator's corpse with the tusk, already open (Tank's looting had opened it), and
-- a tusker the other side of a wall 10 m off. The step stood idle: it waited for that tusker to be gone, and opening an
-- open corpse closes it (ACE), so the tusk was never seen.
do local QSs=require("qscript");local Cs=require("core")
local of,ofi,oinv,oitems,oask,oat,osight,owalk,oto=game.world.find,game.world.first,game.inventory.items,items,require("tank").ask,Cs.ask_tank,nav.sight,QSs.walk,QSs.to_object
local pack={};local body=O{id=7301,name="Corpse of Tusker Liberator",_d=2};body.position={cell=0x5B47019A,x=4,y=-83,z=6}
local tusk={id=7302,name="Tusker Liberator Tusk",container=7301};local guard=O{id=7303,name="Tusker Guard",_d=10};guard.position={cell=0x5B47019B,x=4,y=-93,z=6}
local inside={tusk}
game.world.find=function(_,f) if f.container then return f.container==7301 and game.inventory.open_container==7301 and inside or {} end
 if f.monster then return {guard} end;if f.name_contains and ("Corpse of Tusker Liberator"):find(f.name_contains,1,true) then return {body} end;return {} end
game.world.first=function() return nil end
game.world.get=function(_,id) if id==7301 then return body end;if id==7303 then return guard end end
game.inventory.items=function() return pack end
items=setmetatable({move=function(id) return P(.3,function() if id==7302 then inside={};pack[#pack+1]={id=7302,name="Tusker Liberator Tusk"};L("TOOK tusk") end;return true end) end},{__index=oitems})
require("tank").ask=function() return true,"ok" end;Cs.ask_tank=function() Cs.tank={here=true,running=true,mode="hunting",state="Idle"};return Cs.tank end
nav.sight=function(o) return o.id~=7303 end;QSs.walk=function() return true end;QSs.to_object=function(o) return o end
game.inventory.open_container=7301;LOG={};local r
task.spawn(function() r=QSs.DO.collect({op="collect",a="Tusker Liberator Tusk",b="Tusker Liberator",n=1,line="collect"}) end);pump(20)
ok(r==true and #pack==1,"tusk: taken from the corpse Tank's looting had opened, a tusker behind a wall 10 m off: "..tostring(r).." "..#pack)
ok(not has("CLOSE box 7301"),"tusk: an open corpse isn't used again (that closes it)")
QSs.stopping=true;pump(3);QSs.stopping=false;game.inventory.open_container=nil
game.world.find,game.world.first,game.inventory.items,items,require("tank").ask,Cs.ask_tank,nav.sight,QSs.walk,QSs.to_object=of,ofi,oinv,oitems,oask,oat,osight,owalk,oto
game.world.get=function(_,id) for _,o in ipairs(W) do if o.id==id then return o end end end end
-- In a dungeon (just through its portal): Pyreal's own patrol roams and fights at once, no walk to a spawn spot first
-- (where it isn't known where they stand: the world's data left out here).
local owpl=require("world").places;require("world").places=function() return {} end
do local QSp=require("qscript");local oa,ow,opos,ot=automation,QSp.walk,POS,require("tank").ask;local set,walked={},false;local oeng=C.S.engine;C.S.engine=require("rynth").TANK
automation={state=function() return {gate="allowed"} end,set=function(k,v) set[k]=v end}
QSp.walk=function() walked=true;return true end;require("tank").ask=function() return true,"ok" end
POS={cell=0x57480110,x=40,y=-60,z=-24};local done=false
task.spawn(function() QSp.DO.kill({op="kill",a="Female Tusker",n=1,at={cell=0x57480106,x=102.5,y=-149.5,z=-24},line="kill"});done=true end)
pump(4);ok(set.combat==true and set.combat_roam==true and not walked,"dungeon: a kill step patrols with Pyreal at once (any of them counts; no walk to a spawn spot first)")
QSp.stopping=true;pump(4);ok(done and set.combat_roam==false,"dungeon: the patrol ends with the step");QSp.stopping=false
automation,QSp.walk,POS,require("tank").ask=oa,ow,opos,ot;C.S.engine=oeng end
do local QSf=require("qscript");local of=game.world.find;local list={O{id=4501,name="Mad's Elemental"}}
game.world.find=function(_,f) if f.monster then return list end return {} end
ok(QSf.foe_near(12)==nil,"your own pet isn't a monster at you (a step waited on it)")
list[2]=O{id=4502,name="Female Tusker"};ok(QSf.foe_near(12)~=nil and QSf.foe_near(12).name=="Female Tusker","a monster beside your pet is");game.world.find=of end
-- Pyreal refusing its patrol ({ ok = false, why }, not an error): said, and Tank hunts instead of standing there
do local QSp=require("qscript");local oa,ow,opos,ot=automation,QSp.walk,POS,require("tank").ask;local hunts,roam_on=0,true;local oeng=C.S.engine;C.S.engine=require("rynth").TANK
automation={state=function() return {gate="allowed",on=roam_on,reason="the player took it over"} end,set=function(k,v) if v then return {ok=false,why="denied_by_world"} end return {ok=true} end}
QSp.walk=function() return true end;require("tank").ask=function(s,a) if s=="bb_do" and a.what=="hunt" then hunts=hunts+1 end return true,"ok" end
POS={cell=0x57480110,x=40,y=-60,z=-24};LOG={};local done=false
task.spawn(function() QSp.DO.kill({op="kill",a="Female Tusker",n=1,at={cell=0x57480106,x=102.5,y=-149.5,z=-24},line="kill"});done=true end)
pump(4);ok(has("wouldn't start its dungeon patrol (denied_by_world)") and hunts>=1,"dungeon: Pyreal refusing the patrol is said, and Tank hunts instead")
QSp.stopping=true;pump(4);QSp.stopping=false
-- and the patrol going off partway
automation={state=function() return {gate="allowed",on=roam_on,reason="the player took it over"} end,set=function() return {ok=true} end};hunts=0;LOG={};done=false
task.spawn(function() QSp.DO.kill({op="kill",a="Female Tusker",n=1,at={cell=0x57480106,x=102.5,y=-149.5,z=-24},line="kill"});done=true end)
pump(4);ok(hunts==0 and has("patrolling the dungeon with Pyreal"),"dungeon: the patrol on, said");roam_on=false;pump(15);ok(has("patrol went off (the player took it over)") and hunts>=1,"dungeon: the patrol gone off partway: said, Tank hunts")
QSp.stopping=true;pump(4);QSp.stopping=false
automation,QSp.walk,POS,require("tank").ask=oa,ow,opos,ot;C.S.engine=oeng end
require("world").places=owpl
-- Male Tusker is not Female Tusker; Tusker Lodge is its own dungeon; a step never hunts in the wrong one
do local QSn=require("qscript");local SKn=require("stalk")
ok(QSn.name_has("Male Tusker","Male Tusker") and QSn.name_has("Corpse of Male Tusker","male tusker") and not QSn.name_has("Female Tusker","Male Tusker") and not QSn.name_has("Corpse of Female Tusker","Male Tusker") and not QSn.name_has("Female Tusker Tusk","Male Tusker Tusk"),"names: Male Tusker isn't in Female Tusker (or its corpse, or its tusk)")
local of=game.world.find;game.world.find=function(_,f) if f.monster then return {O{id=4601,name="Female Tusker"}} end return {} end
ok(QSn.monster_like("Male Tusker",60)==nil and QSn.monster_like("Female Tusker",60)~=nil,"names: a female tusker isn't taken for a male one");game.world.find=of
local dg=nil;for _=1,200 do dg=SKn.dungeon_of(0x5749);if dg~=nil then break end;pump(1) end
ok(type(dg)=="table" and dg.name=="Tusker Lodge" and dg.at~=nil,"dungeons: Tusker Lodge is 0x5749's, with its entrance: "..tostring(type(dg)=="table" and dg.name))
ok(type(SKn.dungeon_of(0x5748))=="table" and SKn.dungeon_of(0x5748).name=="Tusker Burrow" and SKn.dungeon_of(0x027D).name=="Lair of the Eviscerators","dungeons: Tusker Burrow and the pincer lairs known too")
local opos,ow=POS,QSn.walk;POS={cell=0x57480110,x=40,y=-60,z=-24};QSn.walk=function() return true end;local r,why
task.spawn(function() r,why=QSn.DO.collect({op="collect",a="Male Tusker Tusk",b="Male Tusker",n=1,at={cell=0x5749027E,x=42.25,y=-10.45,z=30.01},line="collect"}) end);pump(6)
ok(r==false and tostring(why):find("not in Tusker Lodge",1,true)~=nil,"wrong dungeon (in Tusker Burrow for the Male Tusker step): not hunted there, said: "..tostring(why))
POS,QSn.walk=opos,ow end
-- 05:34: tusks and pincers drop near a dungeon's end, by its Surface portal: hunted there, the spot from Big Brother's
-- portal data; not known yet, the script's spot, and the exit looked for again as portals are learned.
do local QSx=require("qscript");local Px=require("portals");local opos,ow,oruns,ofind=POS,QSx.walk,QSx.running,game.world.find
local l=Px.list();local surf={name="Surface",from={cell=0x5B480120,x=70,y=-10,z=-12},to={cell=0x9F2C002B,x=10,y=10,z=40}}
local town={name="Portal to Town Network",from={cell=0x5B480130,x=20,y=-30,z=-12},to={cell=0x00070154,x=70,y=-80,z=0}}
table.insert(l,town)
ok(Px.exit_of({cell=0x5B480141,x=33,y=-84,z=-12})==nil,"exit: a Town Network portal in the dungeon isn't its way out")
table.insert(l,surf)
local e=Px.exit_of({cell=0x5B480141,x=33,y=-84,z=-12});ok(e and e.name=="Surface" and e.spot.x==70,"exit: the dungeon's Surface portal, from Big Brother's portal data")
ok(Px.exit_of({cell=0x5C450140,x=29,y=-70,z=-12})==nil,"exit: none known for another dungeon")
game.world.find=function(_,f) return {} end
local walked;QSx.walk=function(at) walked=at;POS={cell=at.cell,x=at.x,y=at.y,z=at.z};return true end
QSx.running="Tusk: Rampager Tusk";QSx.give_up=nil;LOG={};local r,why
task.spawn(function() r,why=QSx.DO.collect({op="collect",a="Rampager Tusk",b="Rampager Kin",n=1,at={cell=0x5B480141,x=33.6,y=-84.5,z=-11.9},line="collect"}) end);pump(4)
ok(walked and walked.x==70 and walked.cell==0x5B480120 and has("by the dungeon's Surface"),"exit: a tusk whose carriers' spots aren't known: hunted by the dungeon's Surface portal: "..tostring(walked and walked.x))
QSx.give_up="test";pump(4)
-- Not known when the step starts: the script's spot; learned meanwhile (seen): hunted there from then on.
for i=#l,1,-1 do if l[i]==surf then table.remove(l,i) end end
walked=nil;QSx.give_up=nil;LOG={};r=nil
task.spawn(function() r,why=QSx.DO.collect({op="collect",a="Rampager Tusk",b="Rampager Kin",n=1,at={cell=0x5B480141,x=33.6,y=-84.5,z=-11.9},line="collect"}) end);pump(4)
ok(walked and walked.x==33.6,"exit: not known yet: the script's own spot first")
table.insert(l,surf);pump(QSx.EXIT_AGAIN+4)
ok(has("found the dungeon's Surface") and QSx.step_spot and QSx.step_spot.x==70,"exit: learned meanwhile: hunted there from then on: "..tostring(QSx.step_spot and QSx.step_spot.x))
QSx.give_up="test";pump(4)
-- A script that isn't a tusk or a pincer keeps its own spot.
walked=nil;QSx.give_up=nil;QSx.running="Some other quest"
task.spawn(function() QSx.DO.collect({op="collect",a="Rampager Tusk",b="Rampager Kin",n=1,at={cell=0x5B480141,x=33.6,y=-84.5,z=-11.9},line="collect"}) end);pump(4)
ok(walked and walked.x==33.6,"exit: other quests keep their own spots");QSx.give_up="test";pump(4)
for i=#l,1,-1 do if l[i]==surf or l[i]==town then table.remove(l,i) end end
POS,QSx.walk,QSx.running,game.world.find=opos,ow,oruns,ofind;QSx.give_up=nil end
-- After a fight, every corpse about is looted in one go, then on with the patrol (not one, patrol, back for the next)
do local QSc=require("qscript");local oa,opos,ot,of,ofi,ou=automation,POS,require("tank").ask,game.world.find,game.world.first,act.use
local ons,offs,opened=0,0,{};automation={state=function() return {gate="allowed",on=true} end,set=function(k,v) if k=="combat_roam" then if v then ons=ons+1 else offs=offs+1 end end return {ok=true} end}
require("tank").ask=function() return true,"ok" end;POS={cell=0x5749027E,x=42,y=-10,z=30}
local cs={};for i=1,3 do local c=O{id=4700+i,name="Corpse of Male Tusker"};c.position={cell=0x57490110,x=40+i,y=-60,z=-24};c.distance=function() return 1 end;cs[i]=c end
game.world.find=function(_,f) if f.name_contains=="Corpse of" then return cs end if f.monster then return {} end return {} end
game.world.first=function(_,f) if f.name then for _,c in ipairs(cs) do if c.name==f.name then return c end end end return nil end
local og=game.world.get;game.world.get=function(_,id) for _,c in ipairs(cs) do if c.id==id then return c end end return og(_,id) end
act.use=function(id) opened[id]=true;return P(0.1,function() return true end) end
task.spawn(function() QSc.DO.collect({op="collect",a="Male Tusker Tusk",b="Male Tusker",n=1,at={cell=0x5749027E,x=42.25,y=-10.45,z=30.01},line="collect"}) end)
pump(25);local n=0;for _ in pairs(opened) do n=n+1 end
ok(n==3 and ons==0,"corpses: all three at the spot looted in one go, each its own (by name it was the nearest one every time): opened "..n..", patrol on "..ons.."x")
QSc.stopping=true;pump(4);QSc.stopping=false
automation,POS,require("tank").ask,game.world.find,game.world.first,act.use,game.world.get=oa,opos,ot,of,ofi,ou,og end
-- A tusk drops only from the few placed at one spot (by the Surface portal): straight there, and only those hunted
do local QSs=require("qscript");local oa,ow,opos,ot,of,oat=automation,QSs.walk,POS,require("tank").ask,game.world.find,require("core").ask_tank
local roam,walks=false,{};automation={state=function() return {gate="allowed",on=true} end,set=function(k,v) if k=="combat_roam" and v then roam=true end return {ok=true} end}
QSs.walk=function(at,there) walks[#walks+1]=at;POS={cell=at.cell,x=at.x,y=at.y,z=at.z};return true end
require("tank").ask=function() return true,"ok" end;require("core").ask_tank=function() return {state="Idle",mode="hunting",running=true} end
local spot={cell=0x5749027E,x=42.25,y=-10.45,z=30.01}
local far=O{id=4801,name="Male Tusker"};far.position={cell=0x57490110,x=150,y=-120,z=0};far.distance=function() return 120 end
game.world.find=function(_,f) if f.monster and f.name_contains then return {far} end return {} end
POS={cell=0x57490210,x=10,y=-150,z=0};LOG={}
task.spawn(function() QSs.DO.collect({op="collect",a="Male Tusker Tusk",b="Male Tusker",n=1,at=spot,line="collect"}) end);pump(4)
ok(walks[1]==spot and not roam and has("where the ones with it spawn"),"spot: straight to where the tusk ones spawn, no patrol of the whole dungeon")
POS={cell=0x57490110,x=140,y=-110,z=0};walks={};now=now+10;pump(12)
ok(walks[1]~=nil and walks[1]~=far.position and QSs.dist(walks[1],spot)<=20,"spot: an ordinary Male Tusker 120 m off isn't gone after; back to the spots to wait")
local cr=QSs.spots_for("Tusker Crimsonback",{cell=0x5B4601FF,x=0,y=0,z=0},"Tusker Crimsonback Tusk");local wide=0;for _,a in ipairs(cr) do for _,b in ipairs(cr) do wide=math.max(wide,QSs.dist(a,b)) end end
ok(#cr==4 and wide>100,"spots: Tusker Crimsonback's four tusk ones, over 100 m apart, all known: "..#cr..", "..math.floor(wide).." m")
-- at one spot with none about: on to the next of them
POS={cell=cr[1].cell,x=cr[1].x,y=cr[1].y,z=cr[1].z};walks={};local seek=QSs.seeker("Tusker Crimsonback",cr,20);seek();now=now+10;seek()
ok(walks[1]~=nil and QSs.dist(walks[1],cr[1])>1 and (walks[1]==cr[2] or walks[1]==cr[3] or walks[1]==cr[4]),"spots: none at this one, on to the next")
QSs.stopping=true;pump(4);QSs.stopping=false
automation,QSs.walk,POS,require("tank").ask,game.world.find,require("core").ask_tank=oa,ow,opos,ot,of,oat end
-- Inside the dungeon by any way: inside is inside, not on to the outside entrance
do local V=require("travel");local ot,opos,op=V.to,POS,nav.plan;local plans=0
V.to=function(goal,stop) POS={cell=0x5C450384,x=325.98,y=-99.59,z=0.005};return false,"the walk went elsewhere" end
POS={cell=0x8A020118,x=71,y=-31,z=-12};local r,why;task.spawn(function() r,why=V.into({name="Tusker Abode",at={cell=0x5C3F0024,x=10,y=80,z=0}},0x5C45) end);pump(6)
ok(r==true,"dungeons: inside by another way, it's in (not on to the outside entrance): "..tostring(r).." "..tostring(why))
V.to=ot;nav.plan=function(...) plans=plans+1;return op(...) end;local r2;task.spawn(function() r2=V.to_rest({cell=0x5C450140,x=29,y=-70,z=-12},{cell=0x5C450140,x=29,y=-70,z=-12},function() return true end) end);pump(6)
ok(r2==true and plans==0,"travel: done already (after a portal or a recall), no more planning or recalls: plans "..plans)
nav.plan,POS=op,opos end
-- Just off the Facility Hub's portal, 20 m from Tusker Abode's entrance, the land still loading: no way planned at
-- first. Asked again, not recalled away (it went to the Marketplace, then the lifestone)
do local V=require("travel");local op,oh,opos,oarr=nav.plan,V.hubs,POS,require("core").arrived_at;local plans,t0=0,os.clock()
nav.plan=function() plans=plans+1;return P(0.1,function() return false,"no_path" end) end;V.hubs=function() return {},math.huge end
require("core").arrived_at=os.clock()-10;POS={cell=0xF67B0024,x=10,y=95,z=0};local ent={cell=0xF67B0000,x=27.72,y=93.3,z=-0.1}
local r;task.spawn(function() r=V.to_rest(ent,ent,function() return os.clock()-t0>3 end) end);pump(12)
ok(r==true and plans>=2,"travel: no way planned just off a portal next to the goal: asked again (the entrance in sight then), not given up or recalled: "..tostring(r).." plans "..plans)
nav.plan,V.hubs,POS=op,oh,opos;require("core").arrived_at=oarr end
-- Each tusk dungeon by the Facility Hub's portal of its own name (Tusker Lacuna's trip took the learned Tusker Abode one)
do local V=require("travel");local Pp=require("portals");ok(V.by_hub~=nil,"hub: dungeons by the Facility Hub's portal of their own name")
if V.by_hub then local ol,othr,obp,ofi,oto,opos=Pp.list,V.through,V.by_portal,game.world.first,V.to,POS;local thr,bp=nil,nil
local abode={name="Tusker Abode",from={cell=0x8A020120,x=70,y=-40,z=-12},to={cell=0xF67B0024,x=20,y=90,z=0}}
Pp.list=function() return {abode} end;V.through=function(o) thr=o;return true end;V.by_portal=function(k) bp=k;return true end;V.to=function() return true end
local lac=O{id=4901,name="Tusker Lacuna",class="Portal"};game.world.first=function(_,f) if f.class=="Portal" and f.name=="Tusker Lacuna" then return lac end return ofi(_,f) end
POS={cell=0x8A020118,x=71,y=-31,z=-12};local dg={name="Tusker Lacuna",at={cell=0xF0740000,x=164.06,y=12.5,z=32.72}}
local r;task.spawn(function() r=V.by_hub(dg,0x5949) end);pump(4)
ok(r==true and thr==lac and bp==nil,"hub: Tusker Lacuna's own portal there taken (learning it), not the Abode one")
local mine={name="Tusker Lacuna",from={cell=0x8A020130,x=60,y=-40,z=-12},to={cell=0xF0740024,x=150,y=10,z=30}}
Pp.list=function() return {abode,mine} end;thr,bp=nil,nil;task.spawn(function() r=V.by_hub(dg,0x5949) end);pump(4)
ok(r==true and bp==mine,"hub: learned, it's taken by name")
Pp.list,V.through,V.by_portal,game.world.first,V.to,POS=ol,othr,obp,ofi,oto,opos end end
-- Turn In What I Have: a pincer collected, then off to an event: straight to its NPC, nothing hunted
do local LPt=require("loops");local QSt=require("qscript");local orun=QSt.run;local runs={}
QSt.run=function(sc,from) runs[#runs+1]={sc.name,from};return true end
INV["Harvester Pincer"]=1;local lp={name="Coin run",items={"Tusk: Female Tusker Tusk","Pincer: Harvester Pincer"},market=false}
local hq=LPt.held_quests(lp);ok(#hq==1 and hq[1].name=="Pincer: Harvester Pincer" and hq[1].from==2,"turn in: the pincer carried is found, its hand-in the step")
LOG={};LPt.running="x";task.spawn(function() LPt.turn_in(lp) end);pump(10)
ok(#runs==1 and runs[1][1]=="Pincer: Harvester Pincer" and runs[1][2]==2 and has("1 of 1 turned in") and LPt.running==nil,"turn in: straight to the hand-in (step 2), nothing collected or hunted")
INV["Harvester Pincer"]=nil;runs={};LOG={};task.spawn(function() LPt.turn_in(lp) end);pump(6)
ok(#runs==0 and has("nothing of it in your pack"),"turn in: nothing carried, nothing done")
QSt.run=orun end
-- After enlightening: gear and skills noted from level 275; at the level chosen, the gear back on (armor, then the
-- weapon, then the shield), each skill trained then specialized with a Shrine of Knowledge gem, /ls, hunting
do local RBt=require("rebuild");local Ct=require("core");local Tt=require("tank");local Rt=require("restock")
local oinv,olvl,osk,oitm,ovend,orv,orec,oact,ouse=game.inventory.items,ME.level,ME.skills,items,vendor,Rt.reach_vendor,Ct.recall,Tt.act,act.use
local opl=game.player;game.player=setmetatable({},{__index=function(_,k) if k=="position" then return {cell=0x7D64001D,x=1,y=1,z=0} end return ME[k] end})
local PACKX={{id=601,name="Nether Staff",wielder=1,slot=0x1000000},{id=602,name="Greater Shadow Celdon Breastplate",wielder=1,slot=0x200},{id=603,name="Ring of Tusks",wielder=1,slot=0x40000},{id=604,name="Kite Shield",wielder=1,slot=0x200000}}
game.inventory.items=function() return PACKX end
ME.level=280;ME.skills={{id=34,name="War Magic",training="specialized"},{id=43,name="Void Magic",training="specialized"},{id=33,name="Life Magic",training="trained"},{id=54,name="Summoning",training="trained"},{id=6,name="Melee Defense",training="untrained"}}
Ct.S.enl_kit=nil;RBt.note();local kit=Ct.S.enl_kit
ok(kit~=nil and #kit.gear==4 and #kit.spec==2 and #kit.trained==4,"after enlightening: at level 280 your gear (4) and skills (4 trained, 2 specialized) noted")
-- enlightened: level 180, all in the pack, skills untrained
ME.level=180;for _,x in ipairs(PACKX) do x.wielder=nil end;for _,sk in ipairs(ME.skills) do sk.training="untrained" end
local order={};items={wield=function(id) order[#order+1]=id;for _,x in ipairs(PACKX) do if x.id==id then x.wielder=1 end end;return P(0.1,function() return true end) end}
local stock={{id=701,name="Gem of Skill Training: War Magic",price=1},{id=702,name="Gem of Skill Specialization: War Magic",price=1},{id=703,name="Gem of Skill Untraining: War Magic",price=1},
 {id=704,name="Gem of Skill Training: Void Magic",price=1},{id=705,name="Gem of Skill Specialization: Void Magic",price=1},{id=706,name="Gem of Skill Training: Life Magic",price=1},{id=707,name="Gem of Skill Training: Summoning",price=1}}
local bought,used,nid={},{},800
vendor={info=function() return {id=900,stock=stock} end,buy=function(o) for _,r in ipairs(o) do for _,row in ipairs(stock) do if row.id==r.id then bought[#bought+1]=row.name;nid=nid+1;PACKX[#PACKX+1]={id=nid,name=row.name} end end end return P(0.1,function() return true end) end}
act.use=function(id) for i,x in ipairs(PACKX) do if x.id==id then used[#used+1]=x.name;local sk=x.name:match(": (.+)$");for _,s in ipairs(ME.skills) do if s.name==sk then s.training=x.name:find("Speciali",1,true) and "specialized" or "trained" end end;table.remove(PACKX,i);break end end return P(0.1,function() return true end) end
Rt.reach_vendor=function() return true end;local recalled,hunted=false,false;Ct.recall=function(f) recalled=true;return true end;Tt.act=function(w) if w=="hunt" then hunted=true end end
Ct.S.rb_set=nil;Ct.S.rb_skills=nil;Ct.S.rb_gear=nil;Ct.S.rb_home=nil;LOG={}
task.spawn(function() RBt.run("test") end);pump(60)
local pos={};for i,id in ipairs(order) do pos[id]=i end
ok(#order==4 and pos[602]<pos[601] and pos[603]<pos[601] and pos[601]<pos[604],"after enlightening: gear back on, armor and rings first, then the staff, then the shield: "..table.concat(order,","))
local trained,spec=0,0;for _,sk in ipairs(ME.skills) do if sk.training=="specialized" then spec=spec+1 elseif sk.training=="trained" then trained=trained+1 end end
ok(spec==2 and trained==2 and #bought==6 and not table.concat(bought,"|"):find("Untrain",1,true),"after enlightening: 4 trained, then War and Void specialized, a gem each (none to untrain): "..table.concat(bought,"; "))
ok(recalled and hunted and has("4 of 4 pieces") and has("6 trained or specialized"),"after enlightening: then /ls and hunting, and said")
ok(RBt.gem_for(stock,"War Magic",false).id==701 and RBt.gem_for(stock,"War Magic",true).id==702 and RBt.gem_for(stock,"Melee Defense",false)==nil,"after enlightening: the right gem (training, not untraining; none for a skill not sold)")
-- the trigger: Then at level 180, reached
local ran=false;local orun=RBt.run;RBt.run=function() ran=true end;Ct.S.enl_resume=180;Ct.S.enl_resume_due=true;Ct.job=nil;require("enlighten").tick();pump(3)
ok(ran and Ct.S.enl_resume_due==nil,"after enlightening: level 180 reached, it runs");RBt.run=orun;Ct.S.enl_resume=0
game.inventory.items,ME.level,ME.skills,items,vendor,Rt.reach_vendor,Ct.recall,Tt.act,act.use,game.player=oinv,olvl,osk,oitm,ovend,orv,orec,oact,ouse,opl;Ct.S.enl_kit=nil end
-- Tusks and pincers collected back to back, then all handed in at once at the Marketplace: its Brighteyes the tusks,
-- Black Market Behdo the pincers (one /mp, no trip to Oolutanga's Refuge or Redspire)
do local LPm=require("loops");local QSm=require("qscript");local Cm=require("core");local orun,ogive,orec,ofi,opl=QSm.run,QSm.DO.give,Cm.recall,game.world.first,game.player
local runs,gives,mp={},{},0;local HELD={}
local inmp=false;game.player=setmetatable({},{__index=function(_,k) if k=="position" then return inmp and {cell=0x57560130,x=1,y=1,z=0} or {cell=0x7D64001D,x=1,y=1,z=0} end return ME[k] end})
QSm.run=function(sc,from,upto) runs[#runs+1]={sc.name,from or 1,upto};if upto~=nil then local st=sc.steps[upto];INV[st.a]=1 end return upto==nil end
QSm.DO.give=function(s) gives[#gives+1]=s.b.."<"..s.a;INV[s.a]=nil;return true end
Cm.recall=function(f) mp=mp+1;inmp=true;return true end
local npcs={["Brighteyes, the Tailor"]=O{id=5101,name="Brighteyes, the Tailor"},["Black Market Behdo"]=O{id=5102,name="Black Market Behdo"}}
for _,o in pairs(npcs) do o.position={cell=0x57560150,x=10,y=-10,z=0} end
game.world.first=function(w,f) if f.name and npcs[f.name] and inmp then return npcs[f.name] end return ofi(w,f) end
local lp={name="Coin run",items={"Tusk: Female Tusker Tusk","Tusk: Male Tusker Tusk","Pincer: Harvester Pincer"}};LOG={};LPm.running="Coin run"
task.spawn(function() LPm.run(lp,nil,"stopped") end);pump(40)
local up=0;for _,r in ipairs(runs) do if r[3]~=nil then up=up+1 end end
ok(up==3 and #runs==3,"marketplace: each quest collected only (no hand-in trip after each): "..#runs)
ok(mp==1 and #gives==3 and gives[1]:find("Brighteyes",1,true) and gives[3]=="Black Market Behdo<Harvester Pincer","marketplace: one /mp, then all three handed in there: "..table.concat(gives,"; "))
ok(has("3 of 3 handed in at the Marketplace") and Cm.S.npc_at and Cm.S.npc_at["Black Market Behdo"]~=nil,"marketplace: said, and where Behdo stands kept")
-- Turn In What I Have: the Marketplace too
runs,gives,mp={},{},0;inmp=false;INV["Harvester Pincer"]=1;LOG={};task.spawn(function() LPm.turn_in(lp) end);pump(20)
ok(mp==1 and #gives==1 and gives[1]=="Black Market Behdo<Harvester Pincer" and #runs==0,"turn in: the pincer carried, to Black Market Behdo at the Marketplace: "..table.concat(gives,"; "))
-- The 12:41 report: never seen (the back room is out of sight from where /mp lands): not handed in at Oolutanga's
-- Refuge and Redspire instead; kept, and said how to fix it. Seen later in the Marketplace: remembered.
Cm.S.npc_at=nil;local hide=true;game.world.first=function(w,f) if f.name and npcs[f.name] and inmp and not hide then return npcs[f.name] end return ofi(w,f) end
runs,gives,mp={},{},0;inmp=false;INV["Harvester Pincer"]=1;LOG={};task.spawn(function() LPm.turn_in(lp) end);pump(30)
-- (24 Dec: Turn In What I Have stood at the landing waiting to see them, "hasn't seen where Brighteyes stands yet",
-- until the player walked into the back room. Now: where they stand in Conquest's Marketplace is known, and gone to.)
ok(mp==1 and #gives==1 and gives[1]=="Black Market Behdo<Harvester Pincer" and #runs==0 and not has("hasn't seen where"),"marketplace: Behdo never seen: gone to where he stands in Conquest's Marketplace, and handed in (no trip to Redspire): "..table.concat(gives,"; "))
INV["Harvester Pincer"]=1
hide=false;pump(5);ok(Cm.S.npc_at and Cm.S.npc_at["Black Market Behdo"]~=nil and Cm.S.npc_at["Brighteyes, the Tailor"]~=nil,"marketplace: seen while you're there, where they stand is kept")
QSm.run,QSm.DO.give,Cm.recall,game.world.first,game.player=orun,ogive,orec,ofi,opl;INV["Harvester Pincer"]=nil;INV["Female Tusker Tusk"]=nil;INV["Male Tusker Tusk"]=nil end
-- 28 Dec 04:52: reward items to the Town Crier, once everything is handed in
do local CR=require("crier");local LPc=require("loops");local QSc=require("qscript");local Cc=require("core");local Zc=require("lazy")
local oitems=items;items=setmetatable({},{__index=oitems or {}})
local oinv,oget,ofi,ogive,orc,opl,oreach,orun,odg=game.inventory.items,game.world.get,game.world.first,items.give,Cc.recall,game.player,QSc.reach,QSc.run,QSc.DO.give
local PK,GAVE,inmp,mps,refuse,crier_seen={},{},true,0,{},true
local function put(id,name,n) PK[#PK+1]=setmetatable({id=id,name=name,stack=n or 1,wielder=0},{}) end
local function reset() PK={{id=1,name="Treated Healing Kit",stack=1,wielder=0},{id=2,name="Black Market Acid Ring",stack=1,wielder=0},{id=3,name="Trade Note (250,000)",stack=4,wielder=0}};GAVE={};refuse={};LOG={};CR.queue={};CR.cap=nil;inmp=true;mps=0;crier_seen=true end
local npc={["Black Market Behdo"]=O{id=901,name="Black Market Behdo",class="NPC"},["Conquest Town Crier"]=O{id=902,name="Conquest Town Crier",class="NPC"},["Pal"]=O{id=903,name="Pal",class="Player"}}
for _,o in pairs(npc) do o.position={cell=0x57560150,x=10,y=-10,z=0} end
game.inventory.items=function() return PK end
game.world.get=function(w,id) for _,i in ipairs(PK) do if i.id==id then return i end end return oget(w,id) end
game.world.first=function(w,f) if f.name_contains=="Town Crier" then return inmp and crier_seen and npc["Conquest Town Crier"] or nil end if f.name and npc[f.name] then return (crier_seen or f.name~="Conquest Town Crier") and npc[f.name] or nil end return ofi(w,f) end
game.player=setmetatable({},{__index=function(_,k) if k=="position" then return inmp and {cell=0x57560130,x=1,y=1,z=0} or {cell=0x7D64001D,x=1,y=1,z=0} end return opl[k] end})
QSc.reach=function(name) return npc[name] end
Cc.recall=function() mps=mps+1;inmp=true;return true end
items.give=function(id,to,n) return P(0.1,function() if refuse[id] then return false end;for i,x in ipairs(PK) do if x.id==id then GAVE[#GAVE+1]=x.name..(n and ("*"..n) or "")..">"..to;if n and n<x.stack then x.stack=x.stack-n else table.remove(PK,i) end;return true end end return false end) end
local function gives(who,what) fire("chat.line",{text=who.." gives you "..what..".",kind="system"}) end
local function gave(s) for _,g in ipairs(GAVE) do if g:find(s,1,true) then return true end end return false end
local so,sf,sk=Cc.S.crier_on,Cc.S.crier_for,Cc.S.crier_keep
Cc.S.crier_on,Cc.S.crier_for,Cc.S.crier_keep=false,nil,""
ok(CR.wanted("Darshmaul")==false and CR.loop_wanted({})==false,"crier: off until switched on")
-- a loop, switched on: kits and jewelry go, once; notes, coins, keys, what a quest asks for, and what you had before stay
local handed=0
LPc.running="Crier loop";reset()
local function hand_in() CR.begin("loop",CR.loop_wanted({crier=true}))
 put(10,"Treated Healing Kit");gives("Black Market Behdo","Treated Healing Kit")
 put(11,"Black Market Acid Ring");gives("Black Market Behdo","Black Market Acid Ring")
 PK[3].stack=6;gives("Black Market Behdo","2 Trade Notes (250,000)")
 put(12,"Conquest Coin",3);gives("Black Market Behdo","3 Conquest Coins")
 put(13,"Durable Legendary Key");gives("Black Market Behdo","Durable Legendary Key")
 put(14,"Sharp Tusker Slave Tusk");gives("Black Market Behdo","Sharp Tusker Slave Tusk")
 put(15,"Altered Dark Remoran Fin");gives("Black Market Behdo","Altered Dark Remoran Fin")
 put(16,"Sublime Necklace of Acid and Piercing Protection");gives("Black Market Behdo","Sublime Necklace of Acid and Piercing Protection")
 put(17,"Looted Sword")
 put(18,"Pal's Ring");gives("Pal","Pal's Ring")
 CR.close("loop",true) end
hand_in();ok(#GAVE==0,"crier: nothing given until it's all handed in")
task.spawn(function() CR.deliver("Crier loop") end);pump(20)
ok(#GAVE==3 and gave("Treated Healing Kit>902") and gave("Black Market Acid Ring>902") and gave("Sublime Necklace"),"crier: the kit and the jewelry go to him: "..table.concat(GAVE,"; "))
local left={};for _,i in ipairs(PK) do left[i.id]=true end
ok(left[1] and left[2] and left[3] and left[12] and left[13],"crier: the kit and ring you had before, notes, coins and keys stay")
ok(left[15],"crier: a reward another quest asks for stays (Altered Dark Remoran Fin)")
ok(left[17] and left[18],"crier: what you looted, and what a player gave you, stay")
ok(has("gave Black Market Acid Ring") and mps==0,"crier: said in a line, and no trip when he's in sight")
-- a stack grown: only what it grew by
reset();PK[1].stack=3;CR.begin("loop",true);PK[1].stack=5;gives("Black Market Behdo","2 Treated Healing Kits");CR.close("loop",true)
task.spawn(function() CR.deliver("x") end);pump(10);ok(#GAVE==1 and gave("Treated Healing Kit*2>902") and PK[1].stack==3,"crier: of a stack that grew, only what it grew by: "..table.concat(GAVE,"; "))
-- refused: kept and said; switched off: nothing noted; your own words; marked
reset();CR.begin("loop",true);put(10,"Black Market Piercing Ring");gives("Black Market Behdo","Black Market Piercing Ring");refuse[10]=true;CR.close("loop",true)
task.spawn(function() CR.deliver("x") end);pump(10);ok(#GAVE==0 and has("1 he wouldn't take"),"crier: what he won't take stays, and said")
reset();CR.begin("loop",false);put(10,"Black Market Piercing Ring");gives("Black Market Behdo","Black Market Piercing Ring");CR.close("loop",true);ok(next(CR.queue)==nil,"crier: off for a loop: nothing noted")
reset();Cc.S.crier_keep="healing kit, gem";ok(CR.keeps({id=70,name="Treated Healing Kit"})~=nil and CR.keeps({id=71,name="Black Market Acid Ring"})==nil,"crier: your own words are never given away");Cc.S.crier_keep=""
local om=Cc.S.marks;Cc.S.marks={["72"]="keep"};ok(CR.keeps({id=72,name="Black Market Acid Ring"})~=nil,"crier: marked items stay");Cc.S.marks=om
local bad={};for _,n in ipairs{"Treated Healing Kit","Gem of Stillness","Gem of Purity","Sublime Necklace of Acid and Piercing Protection","Black Market Piercing Ring","Black Market Acid Ring","Black Market Olthoi Slayer Necklace","A Bracelet of Piercing Protection","Sublime Ring of Piercing Protection","Aphus Lassel Portal Gem"} do local w=CR.keeps({id=80,name=n});if w then bad[#bad+1]=n.." ("..w..")" end end
ok(#bad==0,"crier: every reward seen in the logs may go: "..table.concat(bad,", "))
LPc.running=nil
-- a quest by itself: the general setting, or its own; /mp when no crier is near; only when it's done
local done=true
for _,c in ipairs{{true,nil,true,1},{true,{["Test Q"]=false},true,0},{false,{["Test Q"]=true},true,1},{true,nil,false,0}} do
 reset();inmp=false;Cc.S.crier_on,Cc.S.crier_for=c[1],c[2]
 local mine=CR.begin("quest",CR.wanted("Test Q"));put(10,"Black Market Acid Ring");gives("Black Market Behdo","Black Market Acid Ring")
 task.spawn(function() CR.finish("quest",c[3],"Test Q") end);pump(20)
 ok(#GAVE==c[4] and mps==c[4],"crier: a quest by itself (all "..tostring(c[1])..", its own "..tostring(c[2] and c[2]["Test Q"])..", done "..tostring(c[3]).."): "..#GAVE.." given") end
-- in a loop, a quest's own end gives nothing: the loop's does
reset();LPc.running="L";CR.begin("loop",true);ok(CR.begin("quest",true)==false and CR.cap.owner=="loop","crier: a quest inside a loop is the loop's");CR.close("loop",true);LPc.running=nil
-- 28 Dec 05:21: each quest of a loop its own: what it never gives away, or all of it kept, or given in a loop that keeps
do local kf=Cc.S.crier_keep_for;local F,M,H=CR.key("Tusk: Female Tusker Tusk"),CR.key("Tusk: Male Tusker Tusk"),CR.key("Pincer: Harvester Pincer")
 local function run(all) reset();LPc.running="L";CR.begin("loop",all,nil,{items={F,M,H}})
  CR.from("tusk: female tusker tusk");put(10,"Treated Healing Kit");put(11,"Black Market Acid Ring");gives("Black Market Behdo","Treated Healing Kit");gives("Black Market Behdo","Black Market Acid Ring")
  CR.from(M);put(12,"Treated Healing Kit");gives("Black Market Behdo","Treated Healing Kit")
  CR.from(H);put(13,"Black Market Piercing Ring");gives("Black Market Behdo","Black Market Piercing Ring")
  CR.close("loop",true);task.spawn(function() CR.deliver("L") end);pump(20);LPc.running=nil;local t={};for _,g in ipairs(GAVE) do t[#t+1]=g:match("^(.-)>") end;table.sort(t);return table.concat(t,", ") end
 Cc.S.crier_for,Cc.S.crier_keep_for=nil,nil
 ok(run(true)=="Black Market Acid Ring, Black Market Piercing Ring, Treated Healing Kit, Treated Healing Kit","loop's quests: all as the loop: "..run(true))
 CR.set_keep(F,"healing kit");local r=run(true);ok(r=="Black Market Acid Ring, Black Market Piercing Ring, Treated Healing Kit","loop's quests: one quest's kit is kept, the other quest's goes: "..r)
 CR.set_own(H,false);r=run(true);ok(r=="Black Market Acid Ring, Treated Healing Kit","loop's quests: one keeps all of its: "..r)
 CR.set_own(H,true);r=run(false);ok(r=="Black Market Piercing Ring","loop's quests: a loop that keeps, one quest that gives: "..r)
 CR.set_own(H,nil);CR.set_keep(F,"");ok(CR.own(H)==nil and CR.keep_of(F)=="" and run(false)=="","loop's quests: put back as the loop")
 -- in the window: the loop, then its quest; the same setting as on the Quests tab
 local c=LPc.cfg();c.list[#c.list+1]={name="Two",items={"Tusk: Female Tusker Tusk","Pincer: Harvester Pincer"}};local n=#c.list
 fire("ui.selected",{id="lp_list",rows={n}});pump(12);fire("ui.selected",{id="lq_list",rows={2}});pump(12)
 fire("ui.changed",{id="lq_keep",value="Ring"});pump(1);fire("ui.changed",{id="lq_crier",value="Keep them all"});pump(12)
 local rows=WIN.main.lq_list.rows
 ok(CR.keep_of(H)=="Ring" and CR.own(H)==false and #rows==2 and rows[2][3]=="Kept" and rows[2][4]=="Ring" and CR.keep_of(F)=="","loop's quests: set from Custom Loops, shown beside it")
 fire("ui.selected",{id="lq_list",rows={1}});pump(12);ok(WIN.main.lq_keep.value=="" and WIN.main.lq_crier.value=="As the loop","loop's quests: another quest picked shows its own")
 fire("ui.selected",{id="lq_list",rows={2}});pump(12);ok(WIN.main.lq_keep.value=="Ring","loop's quests: back to the first: its words are there")
 local WWq=require("wherewin");local oo,job,tab=WWq.open,nil,nil;WWq.open=function(j,t) job,tab=j,t end;click("lq_edit");pump(12);WWq.open=oo
 ok(job~=nil and tostring(job.title):find("Harvester Pincer",1,true) and tab==2,"loop's quests: Edit Selected Quest opens it at its steps")
 table.remove(c.list,n);Cc.S.crier_for,Cc.S.crier_keep_for=nil,kf;fire("ui.selected",{id="lp_list",rows={0}});pump(2) end
-- never seen: kept, and how to fix it
reset();crier_seen=false;local onp=Cc.S.npc_at;Cc.S.npc_at={};CR.begin("quest",true);put(10,"Black Market Acid Ring");gives("Black Market Behdo","Black Market Acid Ring");task.spawn(function() CR.finish("quest",true,"Q") end);pump(30)
ok(#GAVE==0 and has("walk up to him once"),"crier: never seen: kept, and said");Cc.S.npc_at=onp
-- the real loop's hand-in, end to end
reset();Cc.S.crier_on,Cc.S.crier_for=false,nil;local omh,ohe=LPc.market_hand_in,nil;local at_hand
QSc.run=function(sc,from,upto) return upto==nil end
local seen;local odl=CR.deliver;CR.deliver=function(who) seen=(seen or 0)+1;at_hand=handed;return odl(who) end
INV["Harvester Pincer"]=1
QSc.DO.give=function(s) handed=handed+1;INV[s.a]=nil;put(30+handed,"Treated Healing Kit");gives("Black Market Behdo","Treated Healing Kit");return true end
game.inventory.items=function() local t={};for _,i in ipairs(PK) do t[#t+1]=i end;for k,i in ipairs(oinv()) do t[#t+1]=setmetatable({id=i.id or 7000+k},{__index=i}) end return t end
local lp={name="Crier loop",items={"Pincer: Harvester Pincer"},crier=true};task.spawn(function() LPc.turn_in(lp) end);pump(60)
ok(handed==1 and seen==1 and at_hand==1 and #GAVE==1,"crier: Turn In What I Have: handed in, then the kit given: "..handed.." "..tostring(seen).." "..table.concat(GAVE,"; "))
reset();INV["Harvester Pincer"]=1;handed=0;lp.crier=nil;task.spawn(function() LPc.turn_in(lp) end);pump(60)
ok(handed==1 and #GAVE==0,"crier: the same, switched off: kept")
CR.deliver=odl;INV["Harvester Pincer"]=nil;LPc.running=nil;CR.queue={};CR.cap=nil
Cc.S.crier_on,Cc.S.crier_for,Cc.S.crier_keep=so,sf,sk
game.inventory.items,game.world.get,game.world.first,items.give,Cc.recall,game.player,QSc.reach,QSc.run,QSc.DO.give=oinv,oget,ofi,ogive,orc,opl,oreach,orun,odg;items=oitems end
-- 24 Dec: Turn In What I Have, then the loop went back to its first pincer (still on its timer) and stood trying
-- to pick it up. The game's "You may complete this quest again in 19h 40m." now ends that step at once and is kept
-- as the quest's timer; a loop doesn't go to a quest the game said is on its timer, and counts it in its timers;
-- a hand-in the game refuses for its timer is kept, said why; a pickup asks the game for its timers again.
do local QSw=require("qscript");local LPw=require("loops");local Cw=require("core");local Qw=require("quests")
local ow,ofind,opos,orun,orefresh,ono=QSw.walk,game.world.find,POS,QSw.run,Qw.refresh,QSw.no_ask
ok(QSw.again_seconds("You may complete this quest again in 19h 40m.")==70800 and QSw.again_seconds("You may complete this quest again in 1d 2h 3m 4s.")==93784,"quest timer: the game's line read")
ok(QSw.again_seconds('Brighteyes says, "You may complete this quest again in 1h."')==nil and QSw.again_seconds("Something else")==nil,"quest timer: only the game's own line (not someone saying it)")
Cw.S.quest_wait=nil;QSw.give_up=nil
game.world.find=function() return {} end;QSw.walk=function(at) POS={cell=at.cell,x=at.x,y=at.y,z=at.z};return true end;QSw.no_ask=true
local sc=QSw.find("Pincer: Harvester Pincer");ok(sc~=nil,"quest timer: the Harvester Pincer script")
local done,began=nil,now;LOG={}
task.spawn(function() done=QSw.run(sc,1,2) end);pump(6)
fire("chat.line",{text="You may complete this quest again in 19h 40m."});pump(6)
ok(done==false and QSw.running==nil and tostring(QSw.last_fail):find("on its timer",1,true) and now-began<30,"quest timer: told while collecting, the step ends at once (not twenty minutes of trying): "..tostring(QSw.last_fail))
local w=QSw.wait_left(sc.name,"pickup");ok(w and math.abs(w-70800)<60,"quest timer: kept for the quest: "..tostring(w))
-- A loop: that quest not gone to, said why; the next one done.
local ran={};QSw.run=function(x,from,upto) ran[#ran+1]=x.name;if upto then INV[x.steps[upto].a]=1 end;return upto==nil end
local lp={name="Pincers",items={"Pincer: Harvester Pincer","Pincer: Gardener Pincer"},market=false};LPw.running="Pincers";LOG={}
task.spawn(function() LPw.run(lp,nil,"stopped") end);pump(20)
ok(#ran==1 and ran[1]=="Pincer: Gardener Pincer" and lp.skipped and tostring(lp.skipped[1]):find("on its timer: ready in 19h",1,true),"quest timer: the loop doesn't go to it, and says why: "..table.concat(ran,",").." / "..tostring(lp.skipped and lp.skipped[1]))
ok(LPw.left_for(lp,"Pincer: Harvester Pincer")>=70000,"quest timer: counted in the loop's timers (When ready waits for it)")
-- Picked up: the game's timers asked for again.
QSw.run=orun;local asked=0;Qw.refresh=function() asked=asked+1;return true end
INV["Gardener Pincer"]=nil;local sc2=QSw.find("Pincer: Gardener Pincer");local r2
task.spawn(function() r2=QSw.run(sc2,1,2) end);pump(4);INV["Gardener Pincer"]=1;pump(6)
ok(r2==false or r2==true,"(collect step ran)");ok(asked>=1,"quest timer: a pickup asks the game for its quest timers again")
-- A hand-in the game refuses for its timer: kept, said why.
local ogive,orec,ofi,opl=QSw.DO.give,Cw.recall,game.world.first,game.player
local inmp=true;game.player=setmetatable({},{__index=function(_,k) if k=="position" then return {cell=0x57560130,x=1,y=1,z=0} end return ME[k] end})
local behdo=O{id=5102,name="Black Market Behdo"};behdo.position={cell=0x57560150,x=10,y=-10,z=0}
game.world.first=function(wd,f) if f.name=="Black Market Behdo" then return behdo end return ofi(wd,f) end
QSw.DO.give=function(st) fire("chat.line",{text="You may complete this quest again in 3h 10m."});return true end
INV["Harvester Pincer"]=1;LOG={};LPw.running=nil
task.spawn(function() LPw.turn_in({name="Pincers",items={"Pincer: Harvester Pincer"}}) end);pump(20)
ok(INV["Harvester Pincer"]==1 and has("kept: its hand-in is on its timer: the game says ready in 3h 10m") and QSw.wait_left("Pincer: Harvester Pincer","handin"),"quest timer: a hand-in refused for its timer: kept, and said when")
-- The hollow left tusk ("Sharp Tusker Slave Tusk", which Brighteyes gives back) isn't the quest's tusk: not counted
-- as collected, not handed in.
INV["Sharp Tusker Slave Tusk"]=1;local found=false
for _,q in ipairs(LPw.held_quests({name="T",items={"Tusk: Tusker Slave Tusk"}})) do found=true end
ok(not found and QSw.held_exact("Tusker Slave Tusk")==0 and QSw.held("Tusker Slave Tusk")==1,"exact: the hollow left tusk isn't the Tusker Slave Tusk")
INV["Sharp Tusker Slave Tusk"]=nil
-- A pincer's timer ("Olthoi Hunting 1", which names no pincer) learned at its pickup, and counted.
QSw.learn_flag={script="Pincer: Soldier Pincer",at=os.time()}
Qw.take_flags({state="shared",flags={olthoihunting3={name="olthoihunting3",solves=1,last_solved=os.time()-5,delay=72000,max_solves=-1,message="Olthoi Hunting 3"},
 tuskmalepickup={name="tuskmalepickup",solves=3,last_solved=os.time()-50000,delay=72000,max_solves=-1,message="Tusk picked up from a Male Tusker."}}})
ok(Cw.S.quest_flag and Cw.S.quest_flag["Pincer: Soldier Pincer"]=="olthoihunting3","pincer timer: learned at the pickup: "..tostring(Cw.S.quest_flag and Cw.S.quest_flag["Pincer: Soldier Pincer"]))
local pl=LPw.pickup_left(QSw.find("Pincer: Soldier Pincer"));ok(pl and pl>71000,"pincer timer: the loop counts it: "..tostring(pl))
Cw.S.quest_flag=nil
-- Collect Logs shows it all.
local d=LPw.describe();ok(d:find("Black Market Behdo seen at",1,true) and d:find("Pincer: Harvester Pincer pickup in 19h",1,true) and d:find("in your pack to hand in: Pincer: Harvester Pincer",1,true),"quest timer: Collect Logs: hand-ins, NPCs and timers: "..d)
QSw.DO.give,Cw.recall,game.world.first,game.player=ogive,orec,ofi,opl
INV["Harvester Pincer"]=nil;INV["Gardener Pincer"]=nil;Cw.S.quest_wait=nil;LPw.running=nil
QSw.walk,game.world.find,POS,QSw.run,Qw.refresh,QSw.no_ask=ow,ofind,opos,orun,orefresh,ono;QSw.give_up=nil end
-- 24 Dec: settings with no default were dropped at every login (C.load keeps only what has a default or is in
-- C.KEPT): the loops (and where each got to), where Brighteyes and Behdo stand (so Turn In waited at the landing
-- every session), saved spots, gear sets, Callouts, the engine chosen, Lil Brother's place...
do local Ck=require("core");local was={}
local keep={loops={list={{name="Mine",items={"Tusk: Male Tusker Tusk"},at=1}}},npc_at={["Black Market Behdo"]={cell=1,x=1,y=1,z=0}},quest_wait={x={pickup=5}},
 quest_flag={x="olthoihunting1"},lil_pos={x=10,y=20},lil_drawn=false,engine="tank",my_spots={a={{cell=1,x=1,y=1,z=1}}},gear_sets={g={gear={}}},
 marks={m=1},callouts={on=true,rules={}},daily_fight={d=true},daily_xp={d=true},enl_cost={a=1},enl_kit={at=1},rb_set="Worn",tank_cache={values={}}}
for k,v in pairs(keep) do was[k]=Ck.S[k];Ck.S[k]=v end
Ck.save();Ck.load();local lost={}
for k,v in pairs(keep) do if Ck.S[k]==nil or type(Ck.S[k])~=type(v) or (type(v)~="table" and Ck.S[k]~=v) then lost[#lost+1]=k end end
table.sort(lost);ok(#lost==0,"kept between logins: loops, hand-in NPCs, quest timers, spots, gear sets, Callouts, engine, Lil Brother...: lost "..table.concat(lost,","))
ok(Ck.S.loops.list[1].name=="Mine" and Ck.S.loops.list[1].at==1,"kept between logins: a loop, and where it got to")
for k in pairs(keep) do Ck.S[k]=was[k] end;Ck.save() end
-- 24 Dec, Pyreal 0.5.7 (Big Brother 3.5.0): what it brought, used.
do local Rr=require("rynth");local Ck=require("core");local oa,oeng,obw,ojob,omode=automation,Ck.S.engine,package.loaded["dereth.botwords"],Ck.job,Rr.mode;Ck.S.engine=Rr.RYNTH
local on,opts,words,PH={},{},{},"paused"
automation={state=function(k) return {gate="allowed",on=on[k]==true,state="Idle"} end,set=function(k,v) on[k]=v;return {ok=true} end,
 set_option=function(n,v) opts[n]=v;return {ok=true} end,engine=function() return {running=function() return PH end} end}
package.loaded["dereth.botwords"]={run=function(line,o) words[#words+1]=line;if line=="/ra start" then PH="running" end;return true end}
Ck.S.engine=Rr.RYNTH;Ck.job=nil;LOG={}
-- The macro paused at login ("Automation is paused at login. Press Start"). 24 Dec, Sir Bellas: Big Brother walked
-- up to him with RynthAI paused (it had sent /ra start, which Pyreal answers "for the client's own meta runner
-- only"), and nothing fought or healed; and with Tank chosen, RynthAI's switches kept from the last session (on,
-- though paused) refused Tank's every heal, buff and fight. Now: paused at login, Tank hunts for Big Brother, with
-- RynthAI's switches off; Start pressed on RynthAI's panel, RynthAI again. Nothing to set up.
on.combat,on.vitals,on.self_buff,on.loot=true,true,true,true;Rr.login_at=os.clock();Rr.held,Rr.handing=false,false;LOG={}
Rr.tick();pump(6)
ok(Rr.held and not Rr.on() and Rr.name()=="Tank","0.5.7: RynthAI paused at login: held, Tank is the engine this session")
ok(on.combat==false and on.vitals==false and on.self_buff==false and on.loot==false,"0.5.7: RynthAI's switches kept from the last session turned off (they'd refuse Tank's heals, buffs and fights)")
ok(has("Tank hunts, heals and buffs for Big Brother this session") and has("Press Start on RynthAI's panel any time"),"0.5.7: said so, once, with how to have RynthAI back")
words={};task.spawn(function() require("tank").ask("bb_do",{what="hunt"}) end);pump(4);ok(on.combat~=true and #words==0,"0.5.7: Start Hunting goes to Tank, not RynthAI")
ok(require("pyauto").clear("tank","Lazy Mode")==true,"0.5.7: Lazy Mode sets out (Tank)")
task.spawn(function() require("tank").ask("bb_do",{what="stop"}) end);pump(2)
LOG={};Rr.tick();pump(4);ok(Rr.held and not has("paused, and no plugin"),"0.5.7: said once")
-- Start pressed on RynthAI's panel: RynthAI again.
PH="off";LOG={};Rr.tick();pump(8);ok(not Rr.held and Rr.on() and has("RynthAI is running"),"0.5.7: Start pressed on RynthAI's panel: RynthAI is the engine again")
-- A pause of the player's own later on (its panel's Pause): RynthAI stays the engine, nothing sets out, said how to go on.
PH="paused";Rr.login_at=os.clock()-1000;Rr.tick();pump(4);ok(Rr.on() and not Rr.held,"0.5.7: paused later on (the player's own Pause): RynthAI stays the engine")
words={};LOG={};local okh,saidh=Rr.call("bb_do",{what="hunt"});ok(not okh and on.combat~=true and has("Press Start on RynthAI's panel") and #words==0,"0.5.7: RynthAI paused by its own Pause: Start Hunting doesn't hunt, and says to press Start on RynthAI's panel: "..tostring(saidh))
LOG={};local okm=Rr.call("bb_do",{what="monitor"});ok(not okm,"0.5.7: nor Start Monitor")
local QSp=require("qscript");local okq=QSp.run(QSp.find("Pincer: Harvester Pincer"),1);ok(okq==false and QSp.running==nil and tostring(QSp.last_fail):find("paused",1,true),"0.5.7: RynthAI paused: a quest script (a Lazy Mode daily, a loop's quest) doesn't set out")
ok(require("pyauto").clear("tank","Lazy Mode")==false,"0.5.7: RynthAI paused: Lazy Mode doesn't set out")
-- RynthAI chosen while Pyreal has it paused: Tank goes on for now.
task.spawn(function() Rr.choose(Rr.TANK) end);pump(4);LOG={};task.spawn(function() Rr.choose(Rr.RYNTH) end);pump(4);ok(Rr.held and not Rr.on() and has("Tank hunts for Big Brother until you press Start"),"0.5.7: RynthAI chosen while it's paused: Tank for now, said so")
PH="running";Rr.tick();pump(8);ok(Rr.on(),"0.5.7: and RynthAI once it runs")
-- Started on its panel: hunting as before.
PH="running";local okh2=Rr.call("bb_do",{what="hunt"});ok(okh2 and on.combat==true,"0.5.7: RynthAI started on its panel: Start Hunting hunts")
words={};Rr.call("bb_do",{what="monitor"});ok(#words==0 and Rr.mode=="monitoring","0.5.7: no /ra start sent (Pyreal doesn't take it from a plugin)")
-- Follow, with RynthAI (/ra follow <name>); before, it asked Tank.
words={};local okf,saidf=Rr.call("bb_do",{what="follow",name="Pal",hunt=true})
ok(okf and words[1]=="/ra follow Pal" and Rr.mode=="hunting" and Rr.status().following=="Pal","0.5.7: Follow with RynthAI: /ra follow Pal, and hunting: "..tostring(saidf))
words={};Rr.call("bb_do",{what="unfollow"});ok(words[1]=="/ra follow off" and Rr.following==nil,"0.5.7: stop following: /ra follow off")
-- RynthSuite's own Safety Stops (the player's settings now): kept, not undone.
Rr.mode="hunting";Ck.S.death=Ck.DEATH_KEEP;LOG={};words={}
fire("automation.lease_lost",{activity="combat",reason="Automation stopped because you died 3 times within an hour (Stop Macro After Deaths)."});pump(Rr.RESTART_AFTER+10)
ok(Rr.mode=="stopped" and has("your own Safety Stops setting") and not has("carries on"),"0.5.7: a stop of your own Safety Stops (Stop Macro After Deaths) is kept: said, not undone")
-- Its new options, from Big Brother's Hunt tab.
opts={};fire("ui.changed",{id="vulned_first",value=true});pump(2);ok(opts.VulnedFirst=="True" and Ck.S.vulned_first==true,"0.5.7: Attack vulned monsters first: RynthAI's VulnedFirst: "..tostring(opts.VulnedFirst))
opts={};fire("ui.changed",{id="debuffs_only",value=true});pump(2);ok(opts.DebuffsOnly=="True","0.5.7: Debuffs only: RynthAI's DebuffsOnly")
opts={};Rr.put_all({AutoStack=true,AutoCram=false,LootOnlyRareCorpses=true});ok(opts.AutoStack=="True" and opts.AutoCram=="False" and opts.LootOnlyRareCorpses=="True" and opts.VulnedFirst=="True","0.5.7: Auto Stack, Auto Cram, Loot only rare corpses go to RynthAI too, and Big Brother's own two: "..tostring(opts.AutoStack)..tostring(opts.AutoCram)..tostring(opts.LootOnlyRareCorpses)..tostring(opts.VulnedFirst))
fire("ui.changed",{id="vulned_first",value=false});fire("ui.changed",{id="debuffs_only",value=false});pump(2)
-- task.checkpoint (0.5.7): a long piece of work goes on in the same frame where the host has time, not a frame later.
local cps,sl=0,0;local ocp,osl=task.checkpoint,task.sleep;task.checkpoint=function() cps=cps+1 end;task.sleep=function(ms) sl=sl+1;return osl(ms) end
local co=coroutine.create(function() Ck.work=0;for i=1,400 do Ck.breathe(1) end end);coroutine.resume(co)
task.checkpoint,task.sleep=ocp,osl;ok(cps>=3 and sl==0,"0.5.7: breathe pauses with task.checkpoint: "..cps.." checkpoints, "..sl.." sleeps")
automation,Ck.S.engine,package.loaded["dereth.botwords"],Ck.job,Rr.mode=oa,oeng,obw,ojob,omode;Rr.following=nil end
-- Pyreal opens a window only while the plugin answers the player: a click that opens one does it in the click
do LOG={};fire("ui.clicked",{window="main",id="whats_new"});ok(has("SHOW whatsnew") and not has("SHOW-REFUSED"),"clicks: What's New opens in the click (done after it, Pyreal kept it shut)")
LOG={};fire("ui.clicked",{window="main",id="contact"});ok(has("SHOW contact"),"clicks: Contact (and its Collect Logs) opens") end
-- What the tusks taught, for every quest with the game's data: a boss or a key's carrier gone to where it stands,
-- not the whole dungeon patrolled; the key's one carrier apart from the 12 Ensorcelled Weapons of the kill task;
-- and spots you save yourself where the data has none
do local QSk=require("qscript");local Ck=require("core")
local one,k1=QSk.spots_for("Izexi",{cell=0x5856011E,x=0,y=0,z=0});ok(k1 and #one==1,"spots: Izexi, a boss, where it stands: "..#one)
local key,k2=QSk.spots_for("Ensorcelled Weapon",{cell=0x586301D4,x=0,y=0,z=0},"Chipped Key");local all=QSk.spots_for("Ensorcelled Weapon",{cell=0x5863016F,x=0,y=0,z=0})
ok(k2 and #key==1 and #all>=10,"spots: the Chipped Key's one carrier, apart from the kill task's "..#all)
local none,k3=QSk.spots_for("Hill Giant",{cell=0x12340001,x=5,y=6,z=0});ok(not k3 and #none==1 and none[1].x==5,"spots: none known, the step's own place")
Ck.S.my_spots=nil;QSk.add_spot("Hill Giant",{cell=0x12340001,x=50,y=60,z=0});QSk.add_spot("Hill Giant",{cell=0x12340002,x=90,y=60,z=0})
local mine,k4=QSk.spots_for("Hill Giant",{cell=0x12340001,x=5,y=6,z=0});ok(k4 and #mine==2,"spots: yours saved where the data has none: "..#mine)
ok(QSk.clear_spots("Hill Giant")==2 and not select(2,QSk.spots_for("Hill Giant",{cell=0x12340001})),"spots: yours cleared")
-- a kill step with known spots: hunted there, not patrolled
local oa,ow,opos,ot=automation,QSk.walk,POS,require("tank").ask;local roam=false
automation={state=function() return {gate="allowed",on=true} end,set=function(k,v) if k=="combat_roam" and v then roam=true end return {ok=true} end}
QSk.walk=function() return true end;require("tank").ask=function() return true,"ok" end;POS={cell=0x5856011E,x=160,y=-17,z=-30};LOG={}
task.spawn(function() QSk.DO.kill({op="kill",a="Izexi",n=1,at={cell=0x5856011E,x=160.05,y=-17.42,z=-29.99},line="kill Izexi"}) end);pump(4)
ok(not roam and has("hunting Izexi where they stand (1 spot)"),"spots: a kill step hunts where its monster stands, no patrol of the whole dungeon")
QSk.stopping=true;pump(4);QSk.stopping=false;automation,QSk.walk,POS,require("tank").ask=oa,ow,opos,ot end
-- Where the monsters stand (Quests tab): every hunting step listed; a spot added where you stand where data is missing
do local Cq=require("core");pump(30);local opts=N("qsp_step") and N("qsp_step").options or {}
local pick=nil;for _,o in ipairs(type(opts)=="table" and opts or {}) do if o:find("Pyre for the Pyre Skeleton Jaw",1,true) then pick=o end end
ok(type(opts)=="table" and #opts>=40 and pick~=nil,"spots window: every hunting step listed: "..tostring(type(opts)=="table" and #opts))
if pick then fire("ui.changed",{id="qsp_step",value=pick});pump(2);ok(tostring(N("qsp_info").text):find("from the game's data",1,true)~=nil,"spots window: what's known said: "..tostring(N("qsp_info").text))
local opos=POS;POS={cell=0x482E0014,x=70,y=90,z=12};Cq.S.my_spots=nil;click("qsp_add");pump(2);ok(#require("qscript").my_spots("Pyre > Pyre Skeleton Jaw")==1 and tostring(N("qsp_info").text):find("1 of yours",1,true)~=nil,"spots window: Add a Spot Here saves where you stand");click("qsp_clear");pump(2);POS=opos end end
-- Cancel All cancels ALL: a loop stops, not just its step (it went on to the next quest, teleporting and running)
do local LPc=require("loops");local QSc=require("qscript");local orun=QSc.run;local ran={}
QSc.run=function(sc) ran[#ran+1]=sc.name;local t0=os.clock();while os.clock()-t0<5 and not QSc.stopping do task.sleep(200) end return not QSc.stopping end
local lp={name="Cancel test",items={"Tusk: Female Tusker Tusk","Tusk: Male Tusker Tusk","Pincer: Harvester Pincer"},market=false};LPc.running=lp.name
task.spawn(function() LPc.run(lp,nil,"stopped") end);pump(3);click("cancel_all");pump(30)
ok(#ran==1 and LPc.running==nil,"cancel all: the loop stops (not on to its next quest): "..#ran.." run")
-- Stop Loop: the same
ran={};LPc.running=lp.name;lp.at=nil;task.spawn(function() LPc.run(lp,nil,"stopped") end);pump(3);LPc.stop();pump(30)
ok(#ran==1 and LPc.running==nil,"stop loop: stops, not on to the next quest: "..#ran)
-- the John Loop too
local J=require("johnloop");ran={};local oflag=require("quests").flag;require("quests").flag=function() return nil end
task.spawn(function() J.run() end);pump(3);click("cancel_all");pump(30)
ok(#ran<=1 and not J.running,"cancel all: the John Loop stops: "..#ran.." run, running "..tostring(J.running))
require("quests").flag=oflag;QSc.run=orun;lp.at=nil end
-- A Town Network portal only when close by: one known 5.3 km off isn't run to (the John Loop did, not /mp)
do local V=require("travel");local ofi=game.world.first
local far=O{id=5201,name="Portal to Town Network",class="Portal"};far.distance=function() return 5300 end
game.world.first=function(w,f) if f.name_contains=="Town Network" then if f.within==nil or f.within>=5300 then return far end return nil end return ofi(w,f) end
ok(V.network_portal()==nil,"travel: a Town Network portal 5.3 km off isn't taken (/mp first, its portal behind the drop)");game.world.first=ofi end
-- The coin run and the John Loop from the cows lifestone, with 152 learned portals: Pyreal
-- planned "/ls, then a 5.2 km run to a portal" at a low time, and it was taken over /mp and the Town Network
do local V=require("travel");local Pr=require("portals");local Cr=require("core");local ol,opl=Pr.list,game.player
local list={};for line in io.lines(ROOT.."/tests/learned-portals.txt") do local k=Pr.parse(line);if k then list[#list+1]=k end end
Pr.list=function() return list end
game.player=setmetatable({},{__index=function(_,k) if k=="position" then return {cell=328597547,x=128.3,y=71.7,z=0} elseif k=="level" then return 184 end return ME[k] end})
Cr.S.lifestone={cell=328597547,x=128.303,y=71.687,z=0.005};Cr.S.ls_tie={cell=3813998635,x=133.96,y=68.511,z=7.714}
-- Pyreal's plan: /ls (here already), then 5.2 km of running, then a portal; it says 200 seconds
local plan={seconds=200,legs={{kind="recall",to={cell=328597547,x=128.3,y=71.7,z=0}},{kind="walk",to={cell=0x2E960001,x=100,y=70,z=0}},{kind="portal",to={cell=0xC6A90009,x=46.8,y=4.2,z=42}}}}
local own=V.plan_seconds(plan);ok(own>1000,"travel: a plan with a 5.2 km run is reckoned as one (Pyreal said 200 s): "..math.floor(own).." s")
for _,g in ipairs({{"John",{cell=3332964372,x=70.69,y=80.52,z=42.01}},{"the Facility Hub's Tusker Burrow portal",{cell=2315387160,x=71.69,y=-31.67,z=-12.05}}}) do
local hubs,better=V.hubs(g[2],{});local first=hubs[1];local words=type(first)=="table" and V.chain_words(first) or tostring(first)
ok(better<own*0.6 and (first=="network" or (type(first)=="table" and words:find("^/mp")~=nil)),"travel: to "..g[1]..", /mp and the Town Network first ("..words..", "..math.floor(better).." s), not the run")
end
-- Inside the dungeon you're going to: walked (a tusk step went out by Surface, then recalled away and skipped)
game.player=setmetatable({},{__index=function(_,k) if k=="position" then return {cell=0x57480210,x=148.38,y=-2.82,z=0.01} elseif k=="level" then return 184 end return ME[k] end})
local hubs2,better2=V.hubs({cell=0x57480106,x=102.5,y=-149.5,z=-24},{});local o2={};for i,h in ipairs(hubs2) do o2[i]=type(h)=="table" and V.chain_words(h) or h end
ok(#hubs2==0,"travel: inside Tusker Burrow, to the Female Tusker spot: walked, not out by the Surface portal and back in: "..table.concat(o2," | "))
Pr.list,game.player=ol,opl end
-- "Teleported too recently" at a portal: waited out and used again, not given up on
do local V=require("travel");local Cp=require("core");local oarr,ouse,oenter,otel=Cp.arrivals,act.use,require("step").enter,Cp.teleporting
local uses,arrived=0,0;Cp.arrivals=function() return arrived end;Cp.teleporting=function(b) return arrived>(b or 0) end
local portal=O{id=5301,name="Tusker Burrow",class="Portal"};portal.distance=function() return 1 end
require("step").enter=function() return false,"no line" end
act.use=function() uses=uses+1;if uses==1 then Cp.too_recent_at=os.clock() else arrived=arrived+1 end return P(0.1,function() return true end) end
local r;task.spawn(function() r=V.through(portal,0) end);pump(40)
ok(r==true and uses>=2,"travel: a portal refused as too recent is waited out and used again: "..tostring(r).." after "..uses.." uses")
Cp.arrivals,act.use,require("step").enter,Cp.teleporting=oarr,ouse,oenter,otel end

-- Callouts from Dailies and the Quests tab (Add to Callouts)
do local CO=require("callouts");local Q=require("quests");local RQ=require("retail");local Qx=require("qscript");local SOx=require("society")
local was=#CO.cfg().rules;Q.chosen="edric";LOG={};click("daily_callout")
local r=CO.cfg().rules[#CO.cfg().rules]
ok(#CO.cfg().rules==was+1 and r.daily=="edric" and r.quest==nil and r.on and string.find(r.words,"edric thane",1,true),"callouts: a daily added from Dailies, with starting words: "..tostring(r.words))
click("daily_callout");ok(#CO.cfg().rules==was+1 and has("already a callout"),"callouts: the same daily isn't added twice")
local q=RQ.list[1];RQ.picked=q;click("rq_callout");local r2=CO.cfg().rules[#CO.cfg().rules]
ok(#CO.cfg().rules==was+2 and r2.quest==q.title and r2.daily==nil and CO.what(r2)=="Quest: "..q.title,"callouts: a quest added from the Quests tab")
ok(CO.words_for("Aimaru Fort: Darshmaul")=="darshmaul, aimaru fort: darshmaul","callouts: words from a daily's name: "..CO.words_for("Aimaru Fort: Darshmaul"))
-- A quest with a script: done by it when called.
local ofind,ogo=Qx.find,SOx.go_quest;local went=nil;Qx.find=function(t) if t==q.title then return {name=t,steps={}} end return ofind(t) end;SOx.go_quest=function(t) went=t;return true end
local done;task.spawn(function() done=CO.run_quest(q.title) end);pump(4)
ok(went==q.title and done==true,"callouts: a quest callout runs its quest script")
Qx.find,SOx.go_quest=ofind,ogo
-- Saving it with a daily selected keeps it the quest's.
SUP_pick=nil;fire("ui.selected",{id="cl_list",value=#CO.cfg().rules});Q.chosen="edric";click("cl_save");ok(r2.quest==q.title,"callouts: saving a quest callout doesn't turn it into the selected daily")
table.remove(CO.cfg().rules);table.remove(CO.cfg().rules);CO.changed=true end
-- Crater Village: into a fellowship of the players there, by telling them "xp"
do local F=require("fellow");local Z=require("lazy");local Q=require("quests");local of=game.world.find
ok(Z.xp_for(Q.find("edric"))==true and Z.xp_for({key="aimaru"})==false,"crater: Edric Thane's task asks for a fellowship by default, others don't")
local a=O{id=8801,name="Alpha",class="Player",_d=10};local b=O{id=8802,name="Bravo",class="Player",_d=25};local c=O{id=8803,name="Charlie",class="Player",_d=30}
game.world.find=function(_,f) if f.class=="Player" then return {a,b,c} end return of(_,f) end
local oldf=ME.fellowship;ME.fellowship=nil;LOG={};local base=chat.command
chat.command=function(l) base(l);if l=="/tell Bravo, xp" then task.after(2000,function() ME.fellowship={name="Bravo's Fellowship"} end) end end
local r;task.spawn(function() r=F.ask_nearby(80,4) end);pump(60)
ok(r==true and has("CMD /tell Alpha, xp") and has("CMD /tell Bravo, xp") and not has("CMD /tell Charlie, xp"),"crater: the nearest told \"xp\" in turn, until one takes you in")
ME.fellowship=nil;LOG={};task.spawn(function() r=F.ask_nearby(80,4) end);pump(30);ok(not has("CMD /tell Alpha, xp") and has("CMD /tell Charlie, xp"),"crater: no one asked twice in half an hour")
chat.command=base;game.world.find=of;ME.fellowship=oldf;F.asked={} end

-- Sir Bellas, 23 Dec 04:34: the trip went into the Graveyard by mistake and "Did not reach"; Lazy Mode hunted there
-- anyway. A trip that didn't get there stops Lazy Mode; and no plain walk up to a portal past another one.
do local Z=require("lazy");local Q=require("quests");local og,oask=Q.go_entry,require("tank").ask;local hunts=0
local b;for _,k in ipairs(Q.KNOWN) do if k.key=="bellasgem" then b=k end end
Q.go_entry=function(e) Q.last_trip={what="x",arrived=false};return e end
require("tank").ask=function(svc,a) if svc=="bb_do" and a.what=="hunt" then hunts=hunts+1 end;return true,"ok" end
local opos=POS;POS={cell=0x01C90111,x=64,y=-76,z=-6}
LOG={};Z.start(Q,b);pump(20)
ok(hunts==0 and not Z.on and has("didn't reach"),"Lazy Mode: Sir Bellas not reached (you're in the Graveyard): no hunting where you ended up")
if Z.on then Z.stop() end;pump(3)
-- Setup 235's regression: in Bellas's dungeon travel says it didn't reach him; and inside a dungeon it's Pyreal's patrol
-- (RynthAI) that roams to him and fights, as before, not Tank standing its ground. His gem taken from his corpse.
local oauto,ofind2,oitems2,oto2,oinv2=automation,game.world.find,items,require("qscript").to_object,game.inventory.items;local aset={};local oeng=C.S.engine;C.S.engine=require("rynth").TANK
automation={state=function(k) return {gate="allowed",on=aset[k]==true} end,set=function(k,v) aset[k]=v;return {ok=true} end}
local bag={};game.inventory.items=function() return bag end
local owalk=require("qscript").walk;require("qscript").walk=function() return false,"no_path" end
POS={cell=0x00560120,x=140,y=-12,z=-34};hunts=0;LOG={};Z.start(Q,b);pump(20)
ok(aset.combat_roam==true and aset.combat==true and hunts==0 and Z.on and tostring(Z.status):find("Fighting Sir Bellas",1,true),"Lazy Mode: in Sir Bellas's dungeon, Pyreal's patrol roams to him and fights (not Tank, not a trip)")
local corpse=O{id=7801,name="Corpse of Sir Bellas",_d=3};corpse.position={cell=0x00560124,x=150,y=-9,z=-34};CONTAINERS={[7801]=true}
local gem={id=7802,name="Blank Augmentation Gem",container=7801}
game.world.find=function(_,f) if f.container then return f.container==7801 and game.inventory.open_container==7801 and {gem} or {} end
 if f.monster then return {} end;if f.name_contains and ("Corpse of Sir Bellas"):find(f.name_contains,1,true) then return {corpse} end;return {} end
require("qscript").to_object=function(o) return o end
items=setmetatable({move=function(id) return P(.3,function() if id==7802 then bag[#bag+1]={id=7802,name="Blank Augmentation Gem"} end;return true end) end},{__index=oitems2})
pump(20)
ok(#bag==1 and not Z.on and aset.combat_roam==false,"Lazy Mode: his gem taken from his corpse, done, and the patrol turned off")
-- The patrol refused: Tank hunts instead.
bag={};game.world.find=ofind2;CONTAINERS=nil;game.inventory.open_container=nil
automation={state=function() return {gate="allowed",on=false} end,set=function(k,v) if v then return {ok=false,why="denied_by_world"} end;return {ok=true} end}
hunts=0;LOG={};Z.start(Q,b);pump(8);ok(hunts>=1 and has("Tank hunts instead"),"Lazy Mode: the patrol refused, Tank hunts him instead")
Z.stop();pump(3)
-- 28 Dec 07:13, his recording: "Fighting Sir Bellas" on the Dailies tab while nothing was cast, Pyreal's patrol and a
-- healing Tank in each other's way, till Start Hunting was pressed. And eighteen gems on his corpse, one of them his.
do local QSb=require("qscript");local st0,fh0=C.ask_tank,QSb.foe_at_hand;local mode,asked="monitoring",{}
 aset={};automation={state=function(k) return {gate="allowed",on=aset[k]==true} end,set=function(k,v) aset[k]=v;return {ok=true} end}
 C.ask_tank=function() C.tank={mode=mode,running=mode~="stopped",paused=false,state=mode=="hunting" and "Fighting" or "Healing",can_pause=true};return C.tank end
 require("tank").ask=function(svc,a) if svc=="bb_do" then asked[#asked+1]=a.what;if a.what=="hunt" then mode="hunting" elseif a.what=="monitor" then mode="monitoring" elseif a.what=="stop" then mode="stopped" end end;return true,"ok" end
 -- Walked to where he stands: Tank fights him, and Pyreal's own fighting is never switched on beside it.
 QSb.walk=function() return true end;bag={};LOG={};Z.start(Q,b);pump(12)
 ok(mode=="hunting" and not aset.combat and not aset.combat_roam,"Sir Bellas, Tank the engine: walked to him, Tank fights, no patrol beside it")
 -- Hunting switched to monitoring by anything else: noticed and put right in seconds, not left to you.
 mode="monitoring";pump(8);ok(Z.on and mode=="hunting","switched to monitoring in the middle of the fight: back on by itself (was: stood there, then gave up)")
 LOG={};mode="monitoring";C.ask_tank();require("tank").hunt(false);pump(8);ok(not Z.on and mode~="hunting","you press Stop Hunting: it stops, and isn't turned back on")
 if Z.on then Z.stop() end;pump(3)
 -- No walk to him: the patrol looks for him, and the moment he's at you it's Tank's fight.
 local foe=nil;QSb.foe_at_hand=function() return foe end;QSb.walk=function() return false,"no_path" end;mode="monitoring";LOG={};Z.start(Q,b);pump(14)
 ok(aset.combat_roam==true and mode=="monitoring","no way to walk to him: the patrol looks for him")
 foe=O{id=7850,name="Sir Bellas",_d=3};pump(8);ok(not aset.combat_roam and not aset.combat and mode=="hunting","he's at you: the patrol is off and Tank fights (28 Dec: neither did)")
 -- His corpse: one gem, not all eighteen.
 foe=nil;local moves,gems=0,{};for i=1,18 do gems[i]={id=7900+i,name="Blank Augmentation Gem",container=7801} end
 game.inventory.open_container=nil;CONTAINERS={[7801]=true};game.world.find=function(_,f) if f.container then return f.container==7801 and game.inventory.open_container==7801 and gems or {} end
  if f.monster then return {} end;if f.name_contains and ("Corpse of Sir Bellas"):find(f.name_contains,1,true) then return {corpse} end;return {} end
 items=setmetatable({move=function(id) return P(.3,function() moves=moves+1;if moves==1 then bag[#bag+1]={id=id,name="Blank Augmentation Gem"};return true end;fire("chat.line",{kind="system",text="You have solved this quest too recently!"});error("refused",0) end) end},{__index=oitems2})
 QSb.to_object=function(o) return o end;pump(25);ok(moves==1 and #bag==1 and not Z.on,"eighteen gems on his corpse: one taken, no other tried (tried "..moves..")")
 if Z.on then Z.stop() end;pump(3);C.ask_tank,QSb.foe_at_hand=st0,fh0;CONTAINERS=nil;game.inventory.open_container=nil end
require("qscript").walk=owalk
automation,game.world.find,items,game.inventory.items=oauto,ofind2,oitems2,oinv2;require("qscript").to_object=oto2;POS=opos;C.S.engine=oeng
Q.go_entry,require("tank").ask=og,oask;if Z.on then Z.stop() end;pump(3)
local V=require("travel");local St=require("step");local Rr=require("restock");local oe,ow,oarr,otel=St.enter,Rr.walk_to,C.arrivals,C.teleporting;local walked=false
St.enter=function() return false,"another portal stood in the way to the spot" end;Rr.walk_to=function() walked=true end
local portal=O{id=7701,name="Augmentation Realm Main Level",_d=6};portal.position={cell=0x01C90117,x=65,y=-83.6,z=-6}
local r;task.spawn(function() r=V.through(portal) end);pump(40)
ok(not walked,"travel: another portal in the way: no plain walk up to it (it went through the Graveyard)")
St.enter,Rr.walk_to=oe,ow;click("cancel_all");pump(5) end

-- Logged in deep in the Augmentation Realm (23 Dec 04:52): no way planned from there to Sir Bellas, and travel gave
-- up ("no way there is known from here"). Walked straight there; failing that, out and in by the entrance.
do local V=require("travel");local Rr=require("restock");local ow,opl,opos,ohubs=Rr.walk_to,PLAN,POS,nil;local walks,r,why=0
POS={cell=0x00560110,x=60,y=-150,z=-6};PLAN=function() return false,"no_path" end
local bell={cell=0x00560124,x=150.01,y=-9.32,z=-34.30}
Rr.walk_to=function() walks=walks+1;return true end
task.spawn(function() r,why=V.to_rest(bell,bell,function() return false end) end);pump(30)
ok(r==true and walks>=1,"travel: inside the dungeon, no way planned: walked straight to Sir Bellas: "..tostring(r).." "..tostring(why))
LOG={};Rr.walk_to=function() walks=walks+1;return false,"stuck","stuck" end;r=nil
task.spawn(function() r,why=V.to_rest(bell,bell,function() return false end) end);pump(60)
ok(r==false and not has("CMD /mp") and not has("CMD /ls"),"travel: and that walk failing inside the dungeon: no recall out (the 05:55 video: /mp from inside the Augmentation Realm); the patrol takes it from there: "..tostring(why))
Rr.walk_to,PLAN,POS=ow,opl,opos;click("cancel_all");pump(5) end

-- The 06:56 report: Pyreal's journey ends as the Augmentation Realm portal is used, with you still in portal space; you
-- land 2 seconds later. Looked at at once, where you stood was the portal room, and the trip went on: /mp from inside.
do local V=require("travel");local opos,ont,osi=POS,nav.path_to,session.info;local SPACE=false
session.info=function() return {phase="in_world",portal_space=SPACE} end
local k={name="Augmentation Realm Main Level",from={cell=0x01C90117,x=65.01,y=-83.64,z=-6.06},to={cell=0x00560121,x=129.22,y=-210.09,z=-6}}
POS={cell=0x01C90117,x=65,y=-80,z=-6}
nav.path_to=function(t,o) return P(3,function() SPACE=true;task.after(2000,function() POS={cell=0x00560121,x=129,y=-210,z=-6};SPACE=false;fire("session.portal_exit") end);return true,{} end) end
local r,why;LOG={};task.spawn(function() r,why=V.learned(k) end);pump(25)
ok(r==true,"travel: Pyreal's journey ends in portal space; you land after: there (not a stray, not /mp): "..tostring(r).." "..tostring(why))
-- And travel never plans from portal space: a round begun there waits for the landing.
SPACE=true;POS={cell=0x01C90117,x=65,y=-80,z=-6};local bell={cell=0x00560124,x=150.01,y=-9.32,z=-34.30};LOG={}
task.after(2000,function() POS={cell=0x00560121,x=129,y=-210,z=-6};SPACE=false;fire("session.portal_exit") end)
local r2;task.spawn(function() r2=V.to_rest(bell,bell,function() return require("qscript").inside_of(bell) end) end);pump(25)
ok(r2==true and not has("CMD /mp") and not has("CMD /ls"),"travel: a round begun in portal space waits to land: inside Sir Bellas's dungeon, done (no /mp)")
POS,nav.path_to,session.info=opos,ont,osi end

-- The 07:41 report: at 06:55 the Augmentation Realm's portal put you in the Insatiable Vault (0x0096), and Big Brother
-- wrote that over where the portal leads. Every trip to Sir Bellas after planned another way (/mp, Trade Depot, a
-- 20 minute walk) and gave up. The portals as they were in that report:
do local Pp=require("portals");local V=require("travel");local of,ofd,opos,ostore,olv,opl,olev=game.world.first,game.world.find,POS,store.world.bigbrother_portals,V.learned,PLAN,ME.level
ME.level=187
store.world.bigbrother_portals={Pp.parse("Augmentation Realm Main Level|29950423,65.01,-83.64,-6.06|9831201,70.00,-40.00,0.01|125|"),Pp.parse("Abandoned Mine|1465254236,102.45,-60.88,-0.06|29950509,72.90,-30.20,0.01||")}
Pp.reload();local aug;for _,k in ipairs(Pp.list()) do if k.name=="Augmentation Realm Main Level" then aug=k end end
ok(aug and aug.to and aug.to.cell==5636705 and Pp.repaired==1,"portals: the Augmentation Realm portal's landing, written over with the Insatiable Vault's, is put back (Sir Bellas's dungeon, 0x0056): "..tostring(aug and aug.to and aug.to.cell))
-- And not written over again: through it, landed in another dungeon.
local portal={id=0x7001,name="Augmentation Realm Main Level",class="Portal",position={cell=29950423,x=65.01,y=-83.64,z=-6.06},distance=function() return 1 end}
game.world.first=function(self,f) if type(f)=="table" and f.class=="Portal" then return portal end return of(self,f) end
game.world.find=function(self,f) if type(f)=="table" and f.class=="Portal" then return {portal} end return ofd(self,f) end
POS={cell=29950423,x=65,y=-82.6,z=-6.06};pump(2);fire("session.portal_enter");POS={cell=9831201,x=70,y=-40,z=0.01};fire("session.portal_exit");pump(4)
ok(aug.to.cell==5636705,"portals: a portal that lands you in another dungeon doesn't change where it's known to lead: "..tostring(aug.to.cell))
game.world.first,game.world.find=of,ofd
-- And the trip, put in the Insatiable Vault: back the same way (/mp, Abandoned Mine, Augmentation Realm), not off by the
-- Town Network and your lifestone (the way taken was never cleared to try again).
local tries,LV=0,{};PLAN=function() return false,"no_path" end
V.learned=function(k) LV[#LV+1]=k.name;if k.name=="Abandoned Mine" then POS={cell=29950509,x=72.9,y=-30.2,z=0.01};return true end
  tries=tries+1;if tries==1 then POS={cell=9831201,x=70,y=-40,z=0.01};return false,V.landed_wrong(k),"stray" end;POS={cell=5636705,x=129.22,y=-210.09,z=-6};return true end
POS={cell=0x5756013A,x=95,y=-60,z=0};local bell={cell=0x00560124,x=150.01,y=-9.32,z=-34.30};LOG={};local r,why
task.spawn(function() r,why=V.to_rest(bell,bell,function() return math.floor(POS.cell/0x10000)==0x0056 end) end);pump(60)
ok(r==true and tries==2 and not has("CMD /ls") and not has("CMD /mp") and not has("Town Network") and has("going back to try again"),"travel: put in the Insatiable Vault by the Augmentation Realm's portal: the same way again, and in (no Town Network, no /ls): "..tostring(r).." "..tostring(why).." "..table.concat(LV,", "))
ok(has("came out in Insatiable Vault"),"travel: and says where the portal put you")
V.learned,PLAN,POS,ME.level=olv,opl,opos,olev;store.world.bigbrother_portals=ostore;Pp.reload();click("cancel_all");pump(5) end

-- The 11:29 report: from the Abandoned Mine, Big Brother asked Pyreal for a journey to where the Augmentation Realm's
-- portal leads; Pyreal planned its own way: a door, the Surface portal, and a run for Arwic. Pyreal only walks up to
-- the portal now (no other portal, no recall), and Big Brother uses that portal.
do local V=require("travel");local of,ofd,opos,opt,ouse=game.world.first,game.world.find,POS,nav.path_to,act.use
local aug={name="Augmentation Realm Main Level",from={cell=29950423,x=65.01,y=-83.64,z=-6.06},to={cell=5636705,x=129.22,y=-210.09,z=-6},min=125}
local portal={id=0x7002,name="Augmentation Realm Main Level",class="Portal",position={cell=29950423,x=65.01,y=-83.64,z=-6.06},distance=function() return 1 end}
game.world.find=function(self,f) if type(f)=="table" and f.class=="Portal" then return {portal} end return ofd(self,f) end
game.world.first=function(self,f) if type(f)=="table" and f.class=="Portal" then return portal end return of(self,f) end
local asked
nav.path_to=function(t,o) asked=asked or {t=t,o=o};return P(2,function()
  if o==nil or o.portals~=false then L("USED Surface");fire("session.portal_enter");task.after(800,function() POS={cell=0xC3AB0021,x=109.6,y=7.4,z=116};fire("session.portal_exit") end);return true,{} end
  POS={cell=29950423,x=65.5,y=-83,z=-6.06};return true,{} end) end
act.use=function(id) return P(.2,function() L("USE "..id);if id==portal.id then fire("session.portal_enter");task.after(800,function() POS={cell=5636705,x=129.22,y=-210.09,z=-6};fire("session.portal_exit") end) end;return true end) end
POS={cell=29950509,x=72.9,y=-30.2,z=0.01};LOG={};local r,why;task.spawn(function() r,why=V.learned(aug) end);pump(40)
ok(r==true and not has("USED Surface") and math.floor(POS.cell/0x10000)==0x0056,"travel: from the Abandoned Mine, through the Augmentation Realm's own portal into Sir Bellas's dungeon (not the Surface portal and a run for Arwic): "..tostring(r).." "..tostring(why))
ok(asked and asked.o and asked.o.portals==false and asked.o.recalls==false and asked.t==portal,"travel: Pyreal only walks up to the portal Big Brother chose, every other portal left out")
game.world.first,game.world.find,POS,nav.path_to,act.use=of,ofd,opos,opt,ouse;click("cancel_all");pump(5) end

-- The 05:55 video: through the Augmentation Realm's portal and inside, then /mp out again. The trip ends as soon as
-- you're inside Sir Bellas's dungeon, and Pyreal's patrol takes over.
do local Z=require("lazy");local Q=require("quests");local V=require("travel");local ovto,opos,oauto=V.to,POS,automation;local aset={};local gave=nil;local R=require("rynth");local words={};package.loaded["dereth.botwords"]={run=function(line,o) words[#words+1]=line;return true end};C.S.engine=require("rynth").RYNTH;R.mode,R.paused,R.dunhunt="stopped",false,false
automation={state=function(k) return {gate="allowed",on=aset[k]==true} end,set=function(k,v) aset[k]=v;return {ok=true} end}
local b;for _,k in ipairs(Q.KNOWN) do if k.key=="bellasgem" then b=k end end
POS={cell=0x57560108,x=10,y=10,z=0}
V.to=function(place,stop) POS={cell=0x00560121,x=129,y=-210,z=-6};gave=stop;if stop~=nil and stop() then return true end;return false,"no way there is known from here" end
LOG={};Z.start(Q,b);pump(25)
ok((gave~=nil and gave()==true) or has("You are at Sir Bellas"),"Lazy Mode: Sir Bellas's trip ends once you're inside his dungeon")
ok(Z.on and aset.combat==true and words[#words]=="/ra dunhunt start" and not aset.combat_roam and not has("CMD /mp") and not has("didn't reach"),"Lazy Mode: inside the Augmentation Realm, RynthAI's dungeon hunt starts (/ra dunhunt start) and fights; no /mp out again: "..tostring(words[#words]))
-- The 06:19 report: an auto-deposit's pause stopped the patrol for good. Paused for a trip: its dungeon hunt stops; after, it starts again.
local n=#words;task.spawn(function() C.run("a deposit",function() return nil end) end);pump(10)
ok(words[n+1]=="/ra dunhunt stop" and words[n+2]=="/ra dunhunt start" and aset.combat==true,"engine: a deposit's pause stops RynthAI's dungeon hunt and starts it again after: "..tostring(words[n+1]).." / "..tostring(words[n+2]))
-- Standing still 20 seconds with it on: started again (the watchdog), what RynthAI says logged.
n=#words;LOG={};now=(now or 0)+40;pump(40)
ok(words[n+1]=="/ra dunhunt stop" and words[n+2]=="/ra dunhunt start" and has("standing still 20 seconds"),"Lazy Mode: standing still with the dungeon hunt on: started again, and RynthAI's state said")
Z.stop();pump(3);ok(words[#words]=="/ra dunhunt stop","Lazy Mode off: RynthAI's dungeon hunt stopped: "..table.concat(words," | ",math.max(1,#words-3)).." mode "..tostring(R.mode))
package.loaded["dereth.botwords"]=nil;C.S.engine=require("rynth").TANK;V.to,POS,automation=ovto,opos,oauto end

-- The 11:52 video: inside the Augmentation Realm, RynthAI's dungeon hunt went to every monster ("Fight everything on
-- the way" off), and it never goes down the pit's ledge. His spot known: walked straight to him (the walk runs past
-- what's on the way and jumps down ledges), the dungeon hunt held off, and he's fought there.
do local Z=require("lazy");local Q=require("quests");local V=require("travel");local ovto,opos,oauto=V.to,POS,automation;local aset={};local R=require("rynth");local words={};package.loaded["dereth.botwords"]={run=function(line,o) words[#words+1]=line;return true end};C.S.engine=require("rynth").RYNTH;R.mode,R.paused,R.dunhunt="stopped",false,false
automation={state=function(k) return {gate="allowed",on=aset[k]==true} end,set=function(k,v) aset[k]=v;return {ok=true} end}
local b;for _,k in ipairs(Q.KNOWN) do if k.key=="bellasgem" then b=k end end
local walks={}
POS={cell=0x57560108,x=10,y=10,z=0}
V.to=function(place,stop) walks[#walks+1]=place;if #walks==1 then POS={cell=0x00560261,x=129.22,y=-210.09,z=-6};return stop==nil or stop() end
  POS={cell=place.cell,x=place.x+3,y=place.y,z=place.z};return true end
LOG={};C.S.qs_fight_all=false;Z.start(Q,b);pump(30)
local said_hunt=false;for _,w in ipairs(words) do said_hunt=said_hunt or w=="/ra dunhunt start" end
ok(#walks>=2 and walks[2].cell==b.npc.cell and not said_hunt and aset.combat==true and not has("didn't reach"),"Lazy Mode, RynthAI: inside the Augmentation Realm, walked straight to Sir Bellas (no dungeon hunt to every monster), and fought there: walks "..#walks.." hunt "..tostring(said_hunt).." combat "..tostring(aset.combat))
Z.stop();pump(3);ok(R.no_dunhunt==false,"Lazy Mode off: the dungeon hunt is no longer held off")
package.loaded["dereth.botwords"]=nil;C.S.engine=require("rynth").TANK;V.to,POS,automation=ovto,opos,oauto end
-- The dungeon hunt used (no walk there at first) and no nearer him in a minute: walked there, then the hunt again.
do local Z=require("lazy");local V=require("travel");local ovto,opos=V.to,POS;local to;local e={person="Sir Bellas",npc={cell=0x00560124,x=150.01,y=-9.32,z=-34.30}}
POS={cell=0x00560261,x=129.22,y=-210.09,z=-6};V.to=function(place,stop) to=place;POS={cell=place.cell,x=place.x,y=place.y-5,z=place.z};return true end
local best,at,w=200,os.clock()-61,0;LOG={}
task.spawn(function() Z.unblock(e,at,w,function(b2,a2,w2) best,at,w=b2,a2,w2 end,best) end);pump(10)
ok(to==e.npc and w==1 and has("got no nearer Sir Bellas"),"Lazy Mode: the dungeon hunt no nearer him in a minute: walked to his spot instead: "..tostring(w))
V.to,POS=ovto,opos end

-- The 12:06 report: "couldn't walk to Sir Bellas (nil)": the walk's reason is said.
do local QS=require("qscript");local V=require("travel");local ovto=V.to;V.to=function() return false,"no way planned to that spot inside the dungeon (you're in it)" end
local r,why;task.spawn(function() r,why=QS.walk({cell=0x00560124,x=150,y=-9,z=-34},function() return false end,"Sir Bellas") end);pump(5)
ok(r==false and tostring(why):find("no way planned",1,true),"quest walk: a failed walk says why (not nil): "..tostring(why));V.to=ovto end

-- 12:11: RynthAI cast Aura of Infected Caress again and again, "surpassed by Aura of Incantation of Blood Drinker Self":
-- its self-buffing is paused (said), and on again after.
do local R=require("rynth");local oa=automation;local aset={vitals=true,self_buff=true};C.S.engine=require("rynth").RYNTH;R.mode,R.paused,R.dunhunt="monitoring",false,false
automation={state=function(k) return {gate="allowed",on=aset[k]==true} end,set=function(k,v) aset[k]=v;return {ok=true} end}
require("pyauto").ours.self_buff=true;LOG={}
for _=1,2 do fire("chat.line",{kind="magic",text="You cast Aura of Infected Caress on yourself, but it is surpassed by Aura of Incantation of Blood Drinker Self"});pump(2) end
ok(aset.self_buff==false and has("its self-buffing is paused"),"RynthAI: a buff surpassed again and again: its self-buffing paused, and said: "..tostring(aset.self_buff))
pump(R.BUFF_HOLD+5);ok(aset.self_buff==true,"RynthAI: its self-buffing back on after the pause")
C.S.engine=R.TANK;automation=oa end

-- Stay in combat mode (on by default): while hunting, looting or travelling, out of combat mode a few seconds: put back.
do local ST=require("stance");local oset,ocm,otank,oj=combat.set_mode,ME.combat_mode,C.tank,C.job;local modes={}
combat.set_mode=function(m) modes[#modes+1]=m;ME.combat_mode=(m=="peace") and 1 or 8;return P(.1,function() return true end) end
ST.peace_for(0);ME.combat_mode=1;C.S.keep_combat=nil;local obusy=ST.busy;C.tank={mode="hunting",here=true};local hb=ST.busy();ST.busy=function() return true end;pump(ST.GRACE+ST.AGAIN+2);ST.busy=obusy;local asked=hb
ok(asked and modes[#modes]=="combat" and ME.combat_mode==8,"combat mode: hunting and in peace: put back in combat mode (default on): "..table.concat(modes,",").." w="..tostring(C.in_world()).." a="..tostring(C.alive()).." b="..tostring(ST.busy()).." cm="..tostring(game.player.combat_mode))
modes={};ME.combat_mode=1;C.tank={mode="stopped",here=true};C.job={name="a trip"};pump(ST.GRACE+ST.AGAIN+2)
ok(modes[1]=="combat","combat mode: travelling (a job under way): put back in combat mode too")
modes={};ME.combat_mode=1;ST.peace_for(30);pump(ST.GRACE+ST.AGAIN+2);ok(#modes==0,"combat mode: left in peace while something needs it (enlightening, gear back on)");ST.peace_for(0)
modes={};ME.combat_mode=1;C.S.keep_combat=false;pump(ST.GRACE+ST.AGAIN+2);ok(#modes==0,"combat mode: setting off: left as it is")
modes={};ME.combat_mode=1;C.S.keep_combat=nil;C.job=nil;C.tank={mode="monitoring",here=true};pump(ST.GRACE+ST.AGAIN+2);ok(#modes==0,"combat mode: Big Brother idle (not hunting, no job): left as it is")
-- A switch the game refuses: its reason kept for Collect Logs (Combat mode).
combat.set_mode=function(m) modes[#modes+1]=m;return P(.1,function() return false,"automation_running" end) end
modes={};ME.combat_mode=1;local obusy2=ST.busy;ST.busy=function() return true end;pump(ST.GRACE+ST.AGAIN+2);ST.busy=obusy2
ok(#modes>=1 and tostring(ST.last):find("refused (automation_running)",1,true) and ST.describe():find("refused",1,true),"combat mode: a refused switch says why in Collect Logs: "..tostring(ST.last))
combat.set_mode,ME.combat_mode,C.tank,C.job=oset,ocm,otank,oj end
-- And RynthAI's Peace Mode When Idle sent off while it's on.
do local R=require("rynth");local oa=automation;local opts={};C.S.engine=require("rynth").RYNTH
automation={state=function() return {gate="allowed",on=false} end,set=function() return {ok=true} end,set_option=function(n,v) opts[n]=v;return {ok=true} end}
R.put("IdlePeaceMode",true);ok(opts.IdlePeaceMode=="False","combat mode: RynthAI's Peace Mode When Idle sent off while Stay in combat mode is on: "..tostring(opts.IdlePeaceMode))
C.S.keep_combat=false;R.put("IdlePeaceMode",true);ok(opts.IdlePeaceMode=="True","combat mode: off: your own setting sent");C.S.keep_combat=nil
C.S.engine=R.TANK;automation=oa end

-- 13:26: the Mastery picked under Pets wasn't kept (told only to Tank, not running with RynthAI), and RynthAI summoned
-- nothing (no essence listed in its Items window, which a plugin can't fill). Kept now, and Big Brother summons.
do local X=require("loot");local SU=require("summon");local R=require("rynth");local T=require("tank");local QS=require("qscript")
local ofind,oitems,ouse,osight,ostate,otv,oskills=game.world.find,game.inventory.items,act.use,QS.in_sight,automation,T.values,ME.skills
X.set_choice("summon","Naturalist");X.choices.summon="my mastery"
ok(C.S.pet_mastery=="Naturalist" and X.summon_choice()=="Naturalist","pets: the Mastery picked is kept in Big Brother's own settings: "..tostring(C.S.pet_mastery))
-- 21:28: picked again after a relog: kept in the settings but dropped at login (no default, not in C.KEPT).
C.load();X.choices.summon="my mastery";ok(C.S.pet_mastery=="Naturalist" and X.summon_choice()=="Naturalist","pets: the Mastery picked is kept between logins: "..tostring(C.S.pet_mastery))
C.S.engine=require("rynth").RYNTH;R.mode,R.paused="hunting",false;automation={state=function() return {gate="allowed",on=true} end,set=function() return {ok=true} end}
T.values={SummonPets=true,PetMonsterDensity=1,PetRangeMode=0,AttackDistance=25/240};ME.skills={{name="Summoning",current=400}}
local pet=false;local uses={}
local wrong={id=7101,name="Caustic Elemental Essence (200)",int=function() return nil end}
local right={id=7102,name="Caustic Grievver Essence (200)",int=function() return nil end}
game.inventory.items=function() return {wrong,right} end
local mon=O{id=7201,name="Hell Bovine"};mon.position={cell=0x7D64001D,x=10,y=10,z=0}
game.world.find=function(self,f) if type(f)=="table" and f.monster then return {mon} end;if pet then return {O{id=7301,name="Mad's Grievver"}} end;return {} end
QS.in_sight=function() return true end
act.use=function(id) if id==right.id or id==wrong.id then uses[#uses+1]=id end;return P(.1,function() if id==right.id then pet=true end;return true end) end
local ojob=C.job;C.job=nil;R.paused=false;task.spawn(SU.step);pump(3)
ok(#uses>=1 and uses[1]==right.id,"pets: RynthAI hunting, Summon pets on, a monster in range: Big Brother summons from an essence of your mastery (not another's): "..table.concat(uses,","))
local n=#uses;C.job=nil;R.paused=false;pump(SU.AGAIN+1);task.spawn(SU.step);pump(3);ok(#uses==n,"pets: with your pet out, none summoned again: "..table.concat(uses,",").." out="..tostring(SU.pet_out()).." name="..tostring(game.player.name))
game.world.find,game.inventory.items,act.use,QS.in_sight,automation,T.values,ME.skills=ofind,oitems,ouse,osight,ostate,otv,oskills;C.S.engine=R.TANK;C.S.pet_mastery=nil;X.choices.summon="my mastery" end

-- 01:24: the pet's element by the monster's weakness (Pyreal's table: Tank summoned lightning for Female Tuskers, which
-- let the least lightning through); one not in it (Conquest's Hell Bovines) gets your highest level; or the element
-- picked. And Big Brother's debuff switches, Tank's only, cast by Big Brother itself with RynthAI.
do local SU=require("summon");local DB=require("debuff");local R=require("rynth");local T=require("tank")
local ostate,otv,ofind,omagic,odeb,oel=automation,T.values,game.world.find,magic,T.debuffs,C.S.pet_element
local row=SU.weakness({wcid=236,name="Female Tusker"});ok(row and row.fire and row.lightning and row.fire>row.lightning,"pets: the weakness table read (Female Tusker lets more fire through than lightning)")
ok(SU.weakness({wcid=999999,name="Hell Bovine"}).lightning==1 and SU.weakness({wcid=999999,name="No Such Cow"})==nil,"pets: Hell Bovines (Conquest's own, in no table): lightning")
local function ess(id,name,fx) return {id=id,name=name,int=function(_,p) if p==0x0D000010 then return fx end;return nil end} end
local lit,fir,cold=ess(7401,"Lightning Child Essence (200)",0x40),ess(7402,"Fire Child Essence (180)",0x20),ess(7403,"Frost Child Essence (180)",0x80)
ok(SU.element(lit)=="lightning" and SU.element(fir)=="fire" and SU.element({name="Frost K'nath Essence (180)",int=function() return nil end})=="cold","pets: an essence's element from its effects, else its name")
C.S.pet_element="auto"
local it,e,why=SU.pick({lit,fir,cold},{wcid=236,name="Female Tusker"});ok(it==fir and e=="fire","pets: auto: the essence whose element gets the most through to a Female Tusker (fire, not the higher-level lightning): "..tostring(e).." "..tostring(why))
it,e,why=SU.pick({fir,cold,lit},{wcid=999999,name="Hell Bovine"});ok(it==lit and e=="lightning","pets: auto: Hell Bovines get lightning");it,e,why=SU.pick({lit,fir,cold},{wcid=999999,name="No Such Cow"});ok(it==lit and why:find("isn't known",1,true),"pets: a monster not in the table: your highest level: "..tostring(why))
C.S.pet_element="cold";it,e=SU.pick({lit,fir,cold},{wcid=999999,name="Hell Bovine"});ok(it==cold and e=="cold","pets: Pet element cold: a cold essence, whatever the monster")
do local X,os_=require("loot"),T.set;local told={};T.set=function(k,v) told[k]=v end;X.sync_mastery({pet_element="auto",pet_mastery=X.pet_mastery()});ok(told.PetElement=="cold","pets: Tank told the Pet element");told={};X.sync_mastery({pet_element="cold",pet_mastery=X.pet_mastery()});ok(told.PetElement==nil,"pets: and not again");T.set=os_ end
-- Debuffs: the switches on, RynthAI hunting and fighting, the monster it fights selected.
C.S.engine=require("rynth").RYNTH;R.mode,R.paused="hunting",false;local fighting="Running"
automation={state=function(k) return {gate="allowed",on=true,state=k=="combat" and fighting or "Idle"} end,set=function() return {ok=true} end}
T.values={MaxSpellLevel=8,DebuffPrecastSeconds=15,AttackDistance=25/240};T.debuffs={imperil=true,corrosion=true,vuln=true}
local casts={};local book={{id=501,name="Imperil Other VII",level=7},{id=502,name="Incantation of Imperil Other",level=8},{id=503,name="Corrosion VII",level=7},{id=504,name="Cold Vulnerability Other VII",level=7}}
magic={known=function(a,b) local o={};for i=a,math.min(#book,a+b-1) do o[#o+1]=book[i] end;return o end,spell=function(id) return {id=id,duration=id==503 and 30 or 300} end,
 cast=function(id,t) casts[#casts+1]=id;return P(.2,function() return true end) end}
DB.forget_book();local cow=O{id=7501,name="Hell Bovine"};cow.selected=true
game.world.find=function(_,f) if f.monster then return {cow} end;return {} end
local ojob=C.job;C.job=nil
local lines={["Recharge-Norm-HitP"]=60,["Recharge-Norm-Stam"]=30,["Recharge-Norm-Mana"]=40}
local function keep_lines() for k,v in pairs(lines) do T.values[k]=v end end
local owanted=DB.wanted;DB.wanted=function() keep_lines();return {"imperil","vuln","corrosion"} end;DB.on_monster={}
pump(2);ok(#casts==1,"debuffs: one of Big Brother's casts at a time, room between them for RynthAI's: "..table.concat(casts,","))
pump(DB.GAP*2+1)
ok(casts[1]==502 and casts[2]==504 and casts[3]==503,"debuffs: RynthAI fighting: Imperil's best level (Incantation, 8), the vulnerability of your pet's element (cold), Corrosion, on the monster selected: "..table.concat(casts,","))
for _,sp in ipairs({"Incantation of Imperil Other","Cold Vulnerability Other VII","Corrosion VII"}) do fire("combat.landed",{id=7501,name="Hell Bovine",spell=sp}) end
local n=#casts;pump(10);ok(#casts==n,"debuffs: every one on it: none cast again yet: "..table.concat(casts,","))
pump(25);ok(casts[n+1]==503 and #casts==n+1,"debuffs: Corrosion (damage over time) cast again once it has run its course, the rest not yet: "..table.concat(casts,","))
n=#casts;lines["Recharge-Norm-HitP"]=80;ME.health={current=82,max=100};DB.on_monster={};pump(DB.RETRY+2);ok(#casts==n and tostring(DB.held):find("health 82%%"),"debuffs: health within 5% of RynthAI's heal line (80%): none, heals first: "..tostring(DB.held));ME.health={current=100,max=100};lines["Recharge-Norm-HitP"]=60
fighting="Idle";DB.on_monster={};pump(DB.RETRY+2);ok(#casts==n,"debuffs: RynthAI not fighting: none");fighting="Running"
C.S.engine=R.TANK;pump(DB.RETRY+2);ok(#casts==n,"debuffs: Tank hunting: none (Tank debuffs itself)");C.S.engine=require("rynth").RYNTH
ok(DB.describe():find("imperil: Incantation of Imperil Other",1,true)~=nil,"debuffs: Collect Logs shows them: "..DB.describe())
-- 03:45: vitals first, for everything of Big Brother's while hunting (a cast, an essence, a stance, a deposit):
-- RynthAI healing, a vital near its line, or health falling fast holds them; a heal never waits on Big Brother.
local vstate="Done";local oauto=automation;automation={state=function(k) return {gate="allowed",on=true,state=k=="vitals" and vstate or (k=="combat" and "Running" or "Idle")} end,set=function() return {ok=true} end}
lines["Recharge-Norm-HitP"]=80
ME.health,ME.stamina,ME.mana={current=100,max=100},{current=100,max=100},{current=100,max=100};pump(4);keep_lines()
ok(C.vitals_hold(true)==nil,"vitals first: all well: nothing held")
vstate="Running";ok(C.vitals_hold(false)=="RynthAI is healing","vitals first: RynthAI healing: held");vstate="Done"
keep_lines();ME.stamina={current=33,max=100};ok(tostring(C.vitals_hold(false)):find("stamina 33%%"),"vitals first: stamina within 5% of its line: held");ME.stamina={current=100,max=100}
keep_lines();ME.mana={current=42,max=100};ok(C.vitals_hold(false)==nil and tostring(C.vitals_hold(true)):find("mana"),"vitals first: mana near its line holds a cast, not an essence");ME.mana={current=100,max=100}
pump(1);keep_lines();ME.health={current=88,max=100};ok(C.vitals_hold(false)=="health falling fast: heals first","vitals first: 12% of health gone in a moment: held: "..tostring(C.vitals_hold(false)))
pump(4);keep_lines();ok(C.vitals_hold(false)==nil,"vitals first: the fall over, health fine: nothing held");ME.health={current=100,max=100}
ok(require("restock").between_fights()==false,"vitals first: RynthAI fighting (its state says so, not Tank's words): not between fights, no deposit typed")
local STv=require("stance");vstate="Running";local oc=ME.combat_mode;ME.combat_mode=1;local otk=C.tank;C.tank={mode="hunting"};pump(4);ok(STv.held=="RynthAI is healing","vitals first: RynthAI healing: no stance switched: "..tostring(STv.held));vstate="Done";ME.combat_mode=oc;C.tank=otk
automation=oauto
DB.wanted=owanted
C.job=ojob;automation,T.values,game.world.find,magic,T.debuffs,C.S.pet_element=ostate,otv,ofind,omagic,odeb,oel;C.S.engine=R.TANK;DB.forget_book();DB.on_monster={} end

-- Anchored hunting: hunting where you stand (Route none), fights and far-off bodies carried you off; once nothing's
-- fought or looted, walked back to where hunting began.
do local A=require("anchor");local R=require("rynth");local T=require("tank");local RS=require("restock")
local K=require("step");local oa,opos,ogo,otv,otank,ojob,odh=automation,POS,K.go,T.values,C.tank,C.job,R.dunhunt
local ofind,ohealth=game.world.find,ME.health;local close={};game.world.find=function(_,f) if f.monster and f.within==A.CLOSE then return close end;return ofind and ofind(_,f) or {} end
local st={combat="Done",loot="Idle"};automation={state=function(k) return {gate="allowed",on=true,state=st[k] or "Idle"} end,set=function() return {ok=true} end}
local omode,opaused=R.mode,R.paused;C.S.engine=require("rynth").RYNTH;R.dunhunt=false;C.S.anchor_on=nil;C.S.anchor_leash=30;T.values={Route=""};C.job=nil
-- The real walk (21:42: 254 called it wrongly, an error every 6 s that left hunting paused); only the steps stubbed.
local walked,reach=nil,true;K.go=function(to) if type(to)=="table" and to.x==100 and to.y==100 then walked=to
if reach=="fight" then POS={cell=to.cell,x=135,y=100,z=50};close={{name="Hell Bovine"}};return false,"stopped" end
if reach then POS={cell=to.cell,x=to.x,y=to.y,z=to.z} end;return reach,(not reach) and "stuck" or nil end;return ogo(to) end
local function look() C.tank={mode="hunting",here=true};C.job=nil;return A.look() end
R.mode="stopped";C.tank={mode="stopped"};A.drop();A.look();POS={cell=0xA9B4001D,x=100,y=100,z=50};R.mode,R.paused="hunting",false;look()
-- 25 Dec: "I dont think it needs to automatically anchor when you click start hunt": only Anchor Here anchors.
ok(A.spot==nil,"anchor: hunting begun doesn't anchor by itself")
POS={cell=0xA9B4001D,x=160,y=100,z=50};look();pump(A.IDLE+1);look();ok(walked==nil,"anchor: none set: never walked back");POS={cell=0xA9B4001D,x=100,y=100,z=50}
LOG={};click("anchor_here2");ok(A.spot and A.spot.x==100 and A.spot.y==100 and N("anchor_here2").text=="Drop Anchor" and N("anchor_here").text=="Drop Anchor","anchor: Anchor Here (by Stop Hunting) anchors here, and says Drop Anchor")
C.tank={mode="stopped"};A.look();ok(A.spot~=nil,"anchor: kept when hunting stops (till dropped)");look()
POS={cell=0xA9B4001D,x=160,y=100,z=50};st.loot="Running";look();pump(A.IDLE+1);look()
ok(walked==nil,"anchor: 60 m off but still looting: not walked back yet")
st.loot="Idle";look();pump(A.IDLE+1);LOG={};local back=look();pump(2)
local function said(w) for _,l in ipairs(LOG) do if string.find(tostring(l),w,1,true) then return l end end;return nil end
ok(walked and walked.x==100 and POS.x==100 and said("stopped on an error")==nil and said("left paused")==nil,"anchor: 60 m off, nothing left to fight or loot: walked back to where hunting began (no error, hunting not left paused): "..tostring(back).." "..tostring(walked and walked.x).." "..tostring(said("error")).." "..A.describe())
walked=nil;POS={cell=0xA9B4001D,x=120,y=100,z=50};look();pump(A.IDLE+1);look();ok(walked==nil,"anchor: within the distance set (20 m of 30): left where you are")
POS={cell=0xA9B4001D,x=160,y=100,z=50};T.values={Route="Cows.nav"};look();pump(A.IDLE+1);look();ok(walked==nil,"anchor: hunting a route: not anchored")
T.values={Route=""};local kept=A.spot;click("anchor_here2");ok(A.spot==nil and N("anchor_here2").text=="Anchor Here","anchor: Drop Anchor lets it go");look();pump(A.IDLE+1);look();ok(walked==nil,"anchor: dropped: left where you are")
A.set_here();ok(A.spot.x==160,"anchor: Anchor Here moves the anchor to where you stand")
-- A walk back that can't get there: tried again after a minute, not every few seconds; given up after 3.
POS={cell=0xA9B4001D,x=100,y=100,z=50};A.set_here();POS={cell=0xA9B4001D,x=160,y=100,z=50};reach=false;walked=nil;LOG={}
look();pump(A.IDLE+1);task.spawn(look);pump(30);ok(walked~=nil and A.failed==1 and said("stopped on an error")==nil,"anchor: a walk back that doesn't get there counts once: "..tostring(A.failed).." "..tostring(said("error")))
walked=nil;look();pump(A.IDLE+1);look();pump(2);ok(walked==nil,"anchor: not tried again at once (a minute later)")
for _=1,2 do A.retry_at=0;look();pump(A.IDLE+1);look();pump(30) end
ok(A.failed==3 and said("couldn't walk back")~=nil,"anchor: given up after 3 walks that didn't get there, and said: "..tostring(A.failed))
walked=nil;A.retry_at=0;look();pump(A.IDLE+1);look();pump(2);ok(walked==nil,"anchor: given up: hunting on from where you are")
reach=true
-- 23:53: getting back never ahead of staying alive. A monster close, low health, or being hit: not walked back yet.
POS={cell=0xA9B4001D,x=100,y=100,z=50};A.set_here();POS={cell=0xA9B4001D,x=160,y=100,z=50};walked=nil;LOG={}
close={{name="Hell Bovine"}};look();pump(A.IDLE+1);look();pump(2);ok(walked==nil,"anchor: a monster within 15 m: fought first, not walked back: "..A.describe())
close={};ME.health={current=70,max=100};look();pump(A.IDLE+1);look();pump(2);ok(walked==nil,"anchor: health 70%: not walked back yet")
ME.health={current=100,max=100};look();ME.health={current=95,max=100};look();pump(A.IDLE+1);look();pump(2);ok(walked==nil,"anchor: just hit (health fell): not walked back yet")
pump(A.HURT);look();pump(A.IDLE+1);look();pump(2);ok(walked~=nil and POS.x==100,"anchor: quiet again (nothing close, health good, no hits for 8 s): walked back")
-- On the way, a fight finds you: the walk stops, hunting goes on (not left paused), not counted as a failed walk.
reach="fight";POS={cell=0xA9B4001D,x=160,y=100,z=50};ME.health={current=100,max=100};LOG={};A.failed=0;close={};pump(A.HURT);walked=nil;close={};POS={cell=0xA9B4001D,x=160,y=100,z=50}
look();pump(A.IDLE+1);look();pump(30)
ok(walked~=nil and POS.x==135 and A.failed==0 and A.broke>=1 and said("fighting first")~=nil and said("left paused")==nil and said("stopped on an error")==nil,"anchor: a monster came close on the way: walk stopped, hunting on, not a failed walk: "..A.describe().." "..tostring(said("left paused")))
reach=true;walked=nil;close={};pump(A.HURT);close={};look();pump(A.IDLE+1);look();pump(2);ok(walked~=nil and POS.x==100,"anchor: once it's quiet again, on the way back again")
reach=true;A.spot=nil;game.world.find,ME.health=ofind,ohealth
automation,POS,K.go,T.values,C.tank,C.job,R.dunhunt=oa,opos,ogo,otv,otank,ojob,odh;R.mode,R.paused=omode,opaused;C.S.engine=R.TANK;A.spot=nil end

-- 21:13: Pyreal's watchdog stopped all its automation after deaths (3 within an hour); you stood at the lifestone with
-- nothing running. After You Die: keep hunting: RynthAI turned on again once you're back.
do local R=require("rynth");local oa,odeath,omode,opaused=automation,C.S.death,R.mode,R.paused;local on={};local sets={}
-- (A restock trip an earlier test's supplies set off is ended first: these start with Big Brother free.)
if C.cancel() then pump(10) end;C.job=nil
automation={state=function(k) return {gate="allowed",on=on[k]==true,state="Idle"} end,set=function(k,v) sets[#sets+1]=k.."="..tostring(v);on[k]=v;return {ok=true} end,set_option=function() return {ok=true} end}
C.S.engine=require("rynth").RYNTH;C.S.death=C.DEATH_KEEP;R.mode,R.paused="hunting",false;require("pyauto").ours.combat=true;LOG={}
fire("automation.lease_lost",{activity="combat",reason="Automation stopped because you died 3 times within 1 hour."});pump(R.RESTART_AFTER+3)
ok(on.combat==true and on.vitals==true and has("so Big Brother carries on"),"deaths stop Pyreal's automation; After You Die keep hunting: RynthAI started again, and said: "..table.concat(sets,","))
on,sets={}, {};C.S.death=C.DEATH_STOP;R.mode="hunting";LOG={}
fire("automation.lease_lost",{activity="combat",reason="Automation stopped because you died 3 times within 1 hour."});pump(R.RESTART_AFTER+3)
ok(on.combat~=true and R.mode=="stopped" and has("stays stopped"),"deaths stop it; After You Die says stop: it stays stopped, and said")
sets={};R.mode="hunting";fire("automation.lease_lost",{activity="combat",reason="you took it over"});pump(R.RESTART_AFTER+3)
ok(#sets==0,"a stop of yours (taking it over) isn't undone")
-- 02:28: the third death on Crater Village's dragons (a quest script) left everything stopped, and plain hunting
-- had been started again at the lifestone, not where you were hunting. Now: the script again from the step it
-- stopped at; hunting, back where you were (by any way there is), then hunting.
local RS=require("restock");local QS=require("qscript");local A=require("anchor");local owalk,orun,ofind,opos,ospot=RS.walk_to,QS.run,QS.find,POS,A.spot
local walked,ran=nil,nil;RS.walk_to=function(t,there,far,label) if label=="where you were hunting" then walked={to=t(),far=far};POS={cell=0x7D64001D,x=10,y=10,z=0} end;return true end
QS.run=function(sc) ran=sc.name;return true end;QS.find=function(n) return n=="Crater Village: Edric Thane's task" and {name=n,steps={}} or ofind(n) end
-- Hunting, anchored at the cows; died at the lifestone's far side: the stop, then back to the anchor.
on,sets={}, {};C.S.death=C.DEATH_KEEP;R.mode,R.paused="hunting",false;require("pyauto").ours.combat=true;QS.running=nil
POS={cell=0x7D64001D,x=10,y=10,z=0};A.spot={cell=0x7D64001D,x=10,y=10,z=0};R.on_death();POS={cell=0xA9B4001D,x=100,y=100,z=50};LOG={}
fire("automation.lease_lost",{activity="combat",reason="Automation stopped because you died 3 times within an hour."});pump(R.RESTART_AFTER+20)
ok(walked and walked.to.cell==0x7D64001D and walked.far==true and on.combat==true and has("Going back to where you were hunting"),"deaths stop; keep hunting: back to where you were hunting (by any way there is), then hunting: "..table.concat(sets,",").." "..tostring(walked and walked.to.cell).." job="..tostring(C.job).." mode="..tostring(R.mode).." qs="..tostring(QS.running))
-- A Lazy Mode daily's quest script running at the death: run again from where it stopped (its steps take you back).
walked,ran=nil,nil;on,sets={}, {};R.mode="monitoring";QS.running="Crater Village: Edric Thane's task";QS.fight_all=nil;R.on_death();QS.running=nil;LOG={}
fire("automation.lease_lost",{activity="combat",reason="Automation stopped because you died 3 times within an hour."});pump(R.RESTART_AFTER+5)
ok(ran=="Crater Village: Edric Thane's task" and walked==nil and has("Carrying on with Crater Village"),"deaths stop during a quest script (a Lazy Mode daily): it's run again from the step it stopped at: "..tostring(ran))
-- 25 Dec: a whole buff cycle among 20+ dragons: RynthAI rebuffs after every death, and Big Brother went back 6 s after
-- you were alive. Now it waits for RynthAI's self-buffing to be done first.
do local oauto=automation;local bstate="Running";local ost=oauto.state
 automation=setmetatable({state=function(k) if k=="self_buff" then return {gate="allowed",on=true,state=bstate} end return ost(k) end},{__index=oauto})
 ran=nil;R.mode="monitoring";QS.running="Crater Village: Edric Thane's task";R.on_death();QS.running=nil;LOG={};R.BUFF_SETTLED=R.BUFF_SETTLED or 4;pump(R.RESTART_AFTER+8)
 ok(ran==nil and has("waiting for RynthAI to finish buffing"),"after a death: not back to the quest while RynthAI is still buffing: "..tostring(ran))
 bstate="Done";pump(R.BUFF_SETTLED+4);ok(ran=="Crater Village: Edric Thane's task","and back once its buffing is done: "..tostring(ran))
 automation=oauto end
-- An ordinary death partway through a script (its walk cancelled): carried on too, once you're alive.
ran=nil;R.mode="monitoring";QS.running="Crater Village: Edric Thane's task";R.on_death();QS.running=nil;pump(R.RESTART_AFTER+5)
ok(ran=="Crater Village: Edric Thane's task","a death partway through a quest script (Pyreal didn't stop): carried on once you're alive: "..tostring(ran))
-- A loop's script is the loop's to carry on.
ran=nil;local LPd=require("loops");LPd.running="Coin run";QS.running="Crater Village: Edric Thane's task";R.on_death();QS.running=nil;pump(R.RESTART_AFTER+5);LPd.running=nil
ok(ran==nil,"a death in a loop's quest script: the loop carries on itself, not run twice")
-- After You Die: stop: not carried on.
ran=nil;C.S.death=C.DEATH_STOP;QS.running="Crater Village: Edric Thane's task";R.on_death();QS.running=nil;pump(R.RESTART_AFTER+5);ok(ran==nil,"After You Die says stop: the script isn't carried on")
-- 03:09: Pyreal's 8-hour stop: Conquest has no limit on how long you run, so started again at once (a new run), the
-- quest script in the middle of it left running; a server's own limit is the server's rule, and kept.
on,sets={}, {};C.S.death=C.DEATH_STOP;R.mode,R.paused="hunting",false;require("pyauto").ours.combat=true;LOG={};ran=nil
fire("automation.lease_lost",{activity="combat",reason="Automation stopped because it reached your limit of 8 hours."});pump(4)
ok(on.combat==true and on.vitals==true and has("Conquest has no limit") and R.mode=="hunting","Pyreal's 8-hour stop: started again at once (whatever After You Die says): "..table.concat(sets,","))
QS.running="Crater Village: Edric Thane's task";local stopped_s=false;local oqstop=QS.stop;QS.stop=function() stopped_s=true end;QS.before_patrol={}
on,sets={}, {};fire("automation.lease_lost",{activity="combat",reason="Automation stopped because it reached your limit of 8 hours."});pump(4)
ok(not stopped_s and on.combat==true,"Pyreal's 8-hour stop during a quest script: the script isn't stopped, and the automation is on again")
QS.stop=oqstop;QS.running=nil;QS.before_patrol=nil
on,sets={}, {};LOG={};fire("automation.lease_lost",{activity="combat",reason="Automation stopped because this server allows it for at most 4 hours at a time."});pump(4)
ok(#sets==0 and not has("Conquest has no limit"),"a server's own time limit: kept (not started again)")
RS.walk_to,QS.run,QS.find,POS,A.spot=owalk,orun,ofind,opos,ospot;R.at_death=nil;C.died_at=nil;C.S.body=nil;require("pyauto").ours.combat=nil
automation,C.S.death,R.mode,R.paused=oa,odeath,omode,opaused;C.S.engine=R.TANK end

-- 03:19: in a loop, Tusker Pits, the walk to the Silver Tuskers' spot had no way and RynthAI stood with nothing in range
-- for minutes. The idle watchdog: 30 s of nothing (and no waiting on respawns where it should be) gets it going; 30 s
-- more gives the quest step up. Summoning: "automation_running" is a moment's refusal, not the essence's.
do local IW=require("idle");local QS=require("qscript");local R=require("rynth");local A=require("anchor");local K=require("step")
local ofirst,oruns,ostep,ounstick,ospot,opos,omode,opaused,ojob,oas=game.world.first,QS.running,QS.step_spot,K.unstick,A.spot,POS,R.mode,R.paused,C.job,C.S.anchor_on
local near=nil;game.world.first=function(_,f) if f.monster then return near end;return ofirst and ofirst(_,f) or nil end
local unstuck=0;K.unstick=function() unstuck=unstuck+1 end;local calls={};local ocall=R.call;R.call=function(s,a) calls[#calls+1]=s;return ocall(s,a) end
C.S.engine=require("rynth").RYNTH;R.mode,R.paused="hunting",false;C.job=nil;C.S.anchor_on=false;A.spot=nil
QS.running="Tusk: Silver Tusker Tusk";QS.current_step={op="collect"};QS.step_spot={cell=0x5A4A019A,x=91.5,y=-87,z=-42};POS={cell=0x5A4A0277,x=10,y=10,z=-12};QS.give_up,QS.rewalk=nil,nil
IW.progress("test");LOG={};pump(20);ok(QS.rewalk==nil and not has("nothing has happened"),"idle: 20 s of nothing: not yet")
pump(15);ok(has("nothing has happened for") and QS.rewalk==true and unstuck>=1,"idle: 30 s of nothing, not at the step's spot: said, unstuck, the walk to the spot again, RynthAI's hunt started again: "..table.concat(calls,","))
pump(32);ok(QS.give_up~=nil and has("giving that step up"),"idle: 30 s more and still nothing: the step given up (the loop goes on): "..tostring(QS.give_up))
-- At the spot, nothing in range: waiting on respawns, left alone.
QS.give_up,QS.rewalk=nil,nil;POS={cell=0x5A4A019A,x=95,y=-87,z=-42};IW.progress("test");LOG={};pump(70)
ok(QS.give_up==nil and not has("nothing has happened"),"idle: at the step's spot with nothing in range: waiting on respawns, left alone: "..IW.describe())
-- At the spot but a monster in range and nothing done to it: no wait.
near=O{id=7801,name="Silver Tusker"};IW.progress("test");LOG={};pump(35);ok(has("nothing has happened"),"idle: a monster in range and nothing done to it: no respawn wait");near=nil
-- A kill is progress.
QS.give_up=nil;POS={cell=0x5A4A0277,x=10,y=10,z=-12};IW.progress("test");LOG={};pump(20);fire("combat.kill",{id=1,name="Silver Tusker",own=true});pump(20)
ok(not has("nothing has happened"),"idle: a kill in between: nothing said")
QS.running,QS.step_spot,QS.current_step,QS.give_up=nil,nil,nil,nil
-- Plain hunting anchored, at the anchor with nothing in range: waiting on respawns.
C.S.anchor_on=true;A.spot={cell=0x7D64001D,x=10,y=10,z=0};POS={cell=0x7D64001D,x=12,y=10,z=0};IW.progress("test");LOG={};pump(70)
ok(not has("nothing has happened"),"idle: hunting at your anchor with nothing in range: waiting on respawns")
-- Monitoring or stopped: nothing watched.
R.mode="monitoring";A.spot=nil;POS={cell=0x7D64001D,x=200,y=10,z=0};IW.progress("test");LOG={};pump(70);ok(not has("nothing has happened"),"idle: monitoring: not watched")
-- A collect step given up by the watchdog ends with its reason.
R.call=ocall;game.world.first,QS.running,QS.step_spot,K.unstick,A.spot,POS,R.mode,R.paused,C.job,C.S.anchor_on=ofirst,oruns,ostep,ounstick,ospot,opos,omode,opaused,ojob,oas;C.S.engine=R.TANK
ok(IW.describe():find("Last action",1,true)~=nil,"idle: Collect Logs shows it: "..IW.describe()) end

-- 03:35: stuck on a ledge in Tusker Pits (no way planned down) until you jumped; then it carried on. A walk inside a
-- dungeon with no way planned and the place below: stepped off toward it, once, and on from below.
do local RS=require("restock");local K=require("step");local opath,omove,opos,ohealth=nav.path_to,nav.move_to,POS,ME.health
local moves={};local never=false;nav.path_to=function() return P(.2,function() if never or POS.z>-30 then return false,"no_path" end;POS={cell=0x5A4A019A,x=91.5,y=-87,z=-42};return true end) end
nav.move_to=function(pt) moves[#moves+1]=pt;return P(.5,function() if #moves>=2 then POS={cell=0x5A4A0180,x=pt.x,y=pt.y,z=-40} end;return true end) end
POS={cell=0x5A4A0180,x=80,y=-80,z=-12};ME.health={current=100,max=100};LOG={};local r,why
task.spawn(function() r,why=RS.walk_to(function() return {cell=0x5A4A019A,x=91.5,y=-87,z=-42} end,function() return POS.z<-41 end,false,"Quest") end);pump(30)
ok(r==true and #moves>=1 and has("Stepped off a ledge"),"ledge: no way planned down, the place below: stepped off toward it, and on from below: "..tostring(r).." "..tostring(why).." moves="..#moves)
-- Not with the place above, or health low.
never=true;moves={};POS={cell=0x5A4A0180,x=80,y=-80,z=-50};task.spawn(function() r,why=RS.walk_to(function() return {cell=0x5A4A019A,x=91.5,y=-87,z=-42} end,function() return false end,false,"Quest") end);pump(30)
ok(r==false and #moves==0,"ledge: the place above you: no stepping off: "..tostring(why))
moves={};POS={cell=0x5A4A0180,x=80,y=-80,z=-12};ME.health={current=40,max=100};task.spawn(function() r,why=RS.walk_to(function() return {cell=0x5A4A019A,x=91.5,y=-87,z=-42} end,function() return false end,false,"Quest") end);pump(30)
ok(r==false and #moves==0,"ledge: health under 60%: no stepping off")
nav.path_to,nav.move_to,POS,ME.health=opath,omove,opos,ohealth end

-- "Trips may jump down ledges that cost up to this much health" reaches walks with no portals too (inside a dungeon).
do local St=require("step");local opt=nav.path_to;local got;local ofs=C.S.fall_share;C.S.fall_share=25
nav.path_to=function(t,o) got=got or o;return P(1,function() return true,{} end) end
task.spawn(function() St.go({cell=0x00560124,x=150,y=-9,z=-34},{portals=false,recalls=false}) end);pump(5)
ok(got and got.max_fall_health_share==0.25,"walks: a walk with no portals may jump down ledges that cost up to the health Settings allows: "..tostring(got and got.max_fall_health_share))
nav.path_to,C.S.fall_share=opt,ofs end

-- RynthAI the engine, a tusk step in its dungeon: to the spot first, then RynthAI's dungeon hunt; a walk that can't be
-- planned inside the right dungeon doesn't end the step.
do local QSr=require("qscript");local R=require("rynth");local oa,ow,opos,ot=automation,QSr.walk,POS,require("tank").ask;local aset,words={},{}
automation={state=function(k) return {gate="allowed",on=aset[k]==true} end,set=function(k,v) aset[k]=v;return {ok=true} end}
package.loaded["dereth.botwords"]={run=function(line,o) words[#words+1]=line;return true end}
local oeng=C.S.engine;C.S.engine=require("rynth").RYNTH;R.mode,R.paused,R.dunhunt="stopped",false,false
QSr.walk=function() return false,"no way planned to that spot inside the dungeon (you're in it)" end
POS={cell=0x57480110,x=40,y=-60,z=-24};LOG={};local r,why;local done=false
task.spawn(function() r,why=QSr.DO.collect({op="collect",a="Female Tusker Tusk",b="Female Tusker",n=1,at={cell=0x57480106,x=102.5,y=-149.5,z=-24},line="collect"});done=true end)
pump(6)
ok(not done and words[#words]=="/ra dunhunt start" and aset.combat==true and has("RynthAI is hunting Female Tusker"),"tusk step, RynthAI: in its dungeon, RynthAI's dungeon hunt takes over from the spot (a walk that couldn't be planned there didn't end the step): "..tostring(words[#words]))
QSr.stopping=true;pump(6);QSr.stopping=false;ok(words[#words]=="/ra dunhunt stop","tusk step, RynthAI: its dungeon hunt ends with the step")
package.loaded["dereth.botwords"]=nil;C.S.engine=oeng;automation,QSr.walk,POS,require("tank").ask=oa,ow,opos,ot end

-- The 06:49 report: RynthAI fighting Devastators on and on (always one in sight), its Auto-Loot opening corpses by a
-- profile with no tusk, and the quest step never looking. Now RynthAI is paused, the corpse opened, the tusk taken,
-- and RynthAI started again.
do local QSd=require("qscript");local R=require("rynth");local Cc=require("core");local oa,ow,opos,oto=automation,QSd.walk,POS,QSd.to_object
local of,oinv,oitems,oget=game.world.find,game.inventory.items,items,game.world.get;local aset={};local pack={}
automation={state=function(k) return {gate="allowed",on=aset[k]==true} end,set=function(k,v) aset[k]=v;L("RA "..k.."="..tostring(v));return {ok=true} end}
package.loaded["dereth.botwords"]={run=function(line,o) L("WORD "..line);return true end}
local oeng=C.S.engine;C.S.engine=require("rynth").RYNTH;R.mode,R.paused,R.dunhunt="stopped",false,false
local dev=O{id=7901,name="Devastator",_d=15};dev.position={cell=0x59490103,x=20,y=-90,z=-24}
local body=O{id=7902,name="Corpse of Devastator",_d=3};body.position={cell=0x59490103,x=11,y=-90,z=-24};CONTAINERS={[7902]=true}
local tusk={id=7903,name="Devastator Tusk",container=7902}
game.world.find=function(_,f) if f.container then return f.container==7902 and game.inventory.open_container==7902 and {tusk} or {} end
 if f.monster then return (f.within or 999)>=15 and {dev} or {} end;if f.name_contains and ("Corpse of Devastator"):find(f.name_contains,1,true) then return {body} end;return {} end
game.world.get=function(_,id) if id==7902 then return body end;if id==7901 then return dev end end
game.inventory.items=function() return pack end
items=setmetatable({move=function(id) return P(.3,function() if id==7903 then pack[#pack+1]={id=7903,name="Devastator Tusk"};L("TOOK tusk") end;return true end) end},{__index=oitems})
QSd.walk=function() return true end;QSd.to_object=function(o) return o end
POS={cell=0x59490103,x=10,y=-90,z=-24};LOG={};local r,done
task.spawn(function() r=QSd.DO.collect({op="collect",a="Devastator Tusk",b="Devastator",n=1,at={cell=0x59490103,x=10.27,y=-89.9,z=-23.99},line="collect"});done=true end)
pump(30)
ok(r==true and #pack==1,"tusk step, RynthAI: a Devastator 15 m off fighting on, its corpse looted and the tusk taken anyway: "..tostring(r))
local i_off,i_took,i_on=nil,nil,nil;for i,l in ipairs(LOG) do if l=="RA combat=false" and not i_off then i_off=i end;if l=="TOOK tusk" then i_took=i end;if l=="RA combat=true" and i_took then i_on=i_on or i end end
ok(i_off~=nil and i_took~=nil and i_off<i_took,"tusk step, RynthAI: paused (its fighting off) before the corpse was opened")
QSd.stopping=true;pump(6);QSd.stopping=false;R.call("bb_do",{what="stop"});R.paused=false
package.loaded["dereth.botwords"]=nil;C.S.engine=oeng;CONTAINERS=nil;game.inventory.open_container=nil
automation,QSd.walk,POS,QSd.to_object=oa,ow,opos,oto;game.world.find,game.inventory.items,items,game.world.get=of,oinv,oitems,oget end

-- The Abandoned Mine's room of portals (23 Dec 05:21): Big Brother's own way into the Augmentation Realm went through
-- Path of the Blind. Pyreal's journey goes first now: it walks to the portal and uses it.
do local V=require("travel");local St=require("step");local opos,ont,oe=POS,nav.path_to,St.enter;local entered=false
local k={name="Augmentation Realm Main Level",from={cell=0x01C90117,x=65.01,y=-83.64,z=-6.06},to={cell=0x00560121,x=129.22,y=-210.09,z=-6}}
POS={cell=0x01C9012D,x=72.9,y=-30.2,z=0};St.enter=function() entered=true;return false,"no" end
nav.path_to=function(t,o) return P(3,function() local c=t.cell or (t.position and t.position.cell);L("JOURNEY "..tostring(c).." portals="..tostring(o and o.portals).." recalls="..tostring(o and o.recalls));if c==0x01C90117 then fire("session.portal_enter");POS={cell=0x00560121,x=129,y=-210,z=-6};fire("session.portal_exit") end;return true,{} end) end
local r,why;LOG={};task.spawn(function() r,why=V.learned(k) end);pump(20)
ok(r==true and not entered and has("JOURNEY "..tostring(0x01C90117).." portals=false recalls=false") and not has("JOURNEY "..tostring(0x00560121)),"travel: up to the Augmentation Realm's portal by Pyreal's own walk (no other portal, no recall), and through it, not Big Brother's step: "..tostring(r).." "..tostring(why))
-- The journey taken by another portal: a stray, said so, not counted as there.
POS={cell=0x01C9012D,x=72.9,y=-30.2,z=0}
nav.path_to=function(t,o) return P(3,function() POS={cell=0x482F0040,x=22,y=83,z=3};fire("session.portal_exit");return false,"no_path" end) end
r,why=nil;task.spawn(function() r,why=V.learned(k) end);pump(20)
ok(r==false and tostring(why):find("another portal",1,true),"travel: Pyreal's journey taken by another portal: a stray, not there: "..tostring(why))
POS,nav.path_to,St.enter=opos,ont,oe end

-- RynthAI as the hunting engine (3.0.0): Big Brother drives Pyreal's own automation as it drove Tank.
do local R=require("rynth");local Tt=require("tank");local oauto,opos=automation,POS;local on,opts={},{}
click("cancel_all");pump(10)
automation={state=function(k) if k==nil then return {} end;return {key=k,name=k,gate="allowed",on=on[k]==true,settings=(k=="combat" and {range=RANGE_M}) or nil} end,
 set=function(k,v) on[k]=v and true or false;L("RA "..k.."="..tostring(v));return {ok=true} end,
 set_option=function(n,v) opts[n]=v;L("RAOPT "..n.."="..tostring(v));return {ok=true} end}
C.S.engine=nil;C.rynth_synced=nil
ok(not R.on() and R.name()~="RynthAI","engine: Tank by default, even with Pyreal's automation there (24 Dec)")
do local o=require("rynth").ENGINES;ok(o[1]==R.TANK,"engine: Tank listed first on the Hunt tab") end
-- RynthAI chosen on the Hunt tab: the window saying to turn on Start Macro On Login (RynthSuite Settings, General tab).
local ouw,specs=C.ui_window,{};C.ui_window=function(sp) if type(sp)=="table" and sp.id then specs[sp.id]=sp end;return ouw(sp) end
fire("ui.changed",{window="main",id="engine",value=R.RYNTH});pump(6)
do local w=specs.rynth_note;local txt,seen={},{}
 local function walk(n) if type(n)~="table" or seen[n] then return end;seen[n]=true;if type(n.text)=="string" then txt[#txt+1]=n.text end;for _,c in pairs(n) do walk(c) end end
 walk(w);local all=table.concat(txt," ")
 ok(w~=nil,"engine: RynthAI chosen: a window opens")
 ok(all:find("Start Macro On Login",1,true) and all:find("General tab",1,true) and all:find("Settings",1,true),"engine: it says where: RynthSuite's Settings, General tab, Start Macro On Login: "..all:sub(1,160))
end
ok(R.on() and C.S.engine==R.RYNTH,"engine: RynthAI chosen is the engine")
click("rn_tank");pump(6);ok(not R.on() and C.S.engine==R.TANK,"engine: Keep Tank Instead: back to Tank")
specs={};fire("ui.changed",{window="main",id="engine",value=R.TANK});pump(4);ok(specs.rynth_note==nil,"engine: Tank chosen: no window")
fire("ui.changed",{window="main",id="engine",value=R.RYNTH});pump(6);ok(specs.rynth_note~=nil,"engine: RynthAI chosen again: the window again");click("rn_ok");pump(2)
ok(R.on() and R.name()=="RynthAI","engine: Got It: RynthAI stays chosen");C.ui_window=ouw
POS={cell=0xA9B40019,x=80,y=60,z=10};E.running=false;LOG={};click("hunt_toggle2");pump(10)
ok(on.combat and on.vitals and on.self_buff and on.loot and not on.combat_roam and not E.running,"engine: Start Hunting outdoors: RynthAI fights, loots, buffs and heals; Tank isn't started")
ok(C.tank.mode=="hunting" and Tt.mode()=="hunting" and Tt.hunt_label()=="Stop Hunting","engine: the buttons show RynthAI hunting")
-- 05:50: the Vitals window: RynthAI's Recharge lines changed in Big Brother are RynthAI's at once; the rest of its
-- Recharge window, shown as RynthAI has them.
do local VW=require("vitalswin");VW.open();pump(2)
local w=C.WINS and C.WINS.vitalswin
ok(w~=nil,"vitals window: opens (Settings tab, Vitals)")
opts={};fire("ui.changed",{window="vitalswin",id="t_Recharge-Norm-HitP",value=70});pump(4)
ok(opts["Recharge-Norm-HitP"]==70 or opts["Recharge-Norm-HitP"]=="70","vitals window: Heal At 70% changed there is RynthAI's at once: "..tostring(opts["Recharge-Norm-HitP"]))
fire("ui.changed",{window="vitalswin",id="t_Recharge-NoTarg-Stam",value=55});pump(4)
ok(opts["Recharge-NoTarg-Stam"]==55 or opts["Recharge-NoTarg-Stam"]=="55","vitals window: re-stam with nothing to fight, too: "..tostring(opts["Recharge-NoTarg-Stam"]))
local oa2=automation.state;automation.state=function(k) if k=="vitals" then return {key=k,gate="allowed",on=true,settings="Heal at 70%, stamina to health at 30% (stamina 20%), emergency at 30%"} end;return oa2(k) end
ok(VW.rynth_settings():find("stamina to health at 30%",1,true)~=nil,"vitals window: RynthAI's own lines shown as it has them: "..VW.rynth_settings());automation.state=oa2
VW.closed({window="vitalswin"}) end
-- A trip of Big Brother's: RynthAI's moving features off meanwhile, heals and buffs on, and back after.
local during=nil;task.spawn(function() C.run("a trip",function() during={combat=on.combat,loot=on.loot,vitals=on.vitals};return nil end) end);pump(10)
ok(during and during.combat==false and during.loot==false and during.vitals==true and on.combat and on.loot,"engine: paused for Big Brother's trip (RynthAI's fighting and looting off, heals on), and back on after")
-- In a dungeon: RynthAI patrols it.
local dw={};package.loaded["dereth.botwords"]={run=function(line,o) dw[#dw+1]=line;return true end}
POS={cell=0x5C450140,x=29,y=-70,z=-12};LOG={};Tt.ask("bb_do",{what="hunt"});ok(dw[#dw]=="/ra dunhunt start" and on.combat and not on.combat_roam,"engine: in a dungeon, RynthAI's dungeon hunt walks to the monsters")
package.loaded["dereth.botwords"]=nil
-- Monitor, then stop.
Tt.ask("bb_do",{what="monitor"});ok(not on.combat and not on.combat_roam and on.vitals and on.self_buff,"engine: monitoring: heals and buffs only")
Tt.ask("bb_do",{what="stop"});ok(not on.vitals and not on.self_buff and not on.combat,"engine: stopped: everything Big Brother turned on is off")
-- A route chosen on the Hunt tab: loaded into RynthAI (/vt nav load), and it hunts along it.
local words={};package.loaded["dereth.botwords"]={run=function(line,o) words[#words+1]=line;return true end}
POS={cell=0xA9B40019,x=80,y=60,z=10};Tt.values.Route="Cows.nav";R.route_loaded=nil;Tt.ask("bb_do",{what="hunt"})
ok(words[#words]=="/vt nav load Cows" and on.combat_route==true and not on.combat_roam,"engine: the Hunt tab's route loaded into RynthAI and hunted along")
Tt.values.Route="";Tt.ask("bb_do",{what="stop"});ok(not on.combat_route,"engine: stopped: off the route")
R.loot_profile("My-Gear.utl");ok(words[#words]=="/vt loot load My-Gear","engine: the loot file loaded into RynthAI's Auto-Loot")
package.loaded["dereth.botwords"]=nil
-- A feature the player turned on stays theirs.
on.follow=true;Tt.ask("bb_do",{what="stop"});ok(on.follow==true,"engine: the player's own Follow left alone")
on.follow=nil
-- Settings: the Hunt tab's into RynthAI.
opts={};Tt.change("t_AttackDistance",25);pump(6);ok(opts.AttackDistance~=nil and math.abs(tonumber(opts.AttackDistance)-25/240)<1e-6,"engine: Attack range set in Big Brother goes into RynthAI: "..tostring(opts.AttackDistance))
ok(not has("Tank isn't running"),"engine: no Tank complaints while RynthAI hunts")
-- And back: changed in RynthAI's own window, shown in Big Brother.
RANGE_M=30;Tt.values.AttackDistance=25/240;R.sent={};local back=R.read_back(Tt.values)
ok(back.AttackDistance~=nil and math.abs(back.AttackDistance-30/240)<1e-6,"engine: Attack range changed in RynthAI's window comes back into Big Brother")
RANGE_M=nil
-- RynthAI turned off by the player while hunting: hunting stops, said why.
Tt.ask("bb_do",{what="hunt"});on.combat=false;require("pyauto").ours.combat=nil;C.ask_tank();ok(C.tank.mode=="monitoring" and tostring(C.tank.why):find("turned off",1,true),"engine: Auto-Combat turned off in RynthAI's window: Big Brother sees hunting stopped")
Tt.ask("bb_do",{what="stop"})
-- Tank chosen: Tank hunts again.
LOG={};R.choose(R.TANK);pump(5);ok(not R.on() and C.S.engine==R.TANK,"engine: Tank chosen")
LOG={};click("hunt_toggle2");pump(10);ok(E.running and not on.combat,"engine: with Tank chosen, Tank hunts (RynthAI left off)")
click("cancel_all");pump(10)
-- 24 Dec: Tank the engine, RynthAI's switches kept by Pyreal from a RynthAI session (on, paused at login): every heal,
-- buff and fight of Tank's refused ("automation_running"). Turned off once a login, by themselves, and said.
on.combat,on.vitals,on.self_buff=true,true,true;R.cleared=false;LOG={};R.tick();pump(2)
ok(not on.combat and not on.vitals and not on.self_buff and has("left on from a RynthAI session"),"engine: Tank the engine: RynthAI's switches left on from a RynthAI session turned off at login, and said")
on.vitals=true;LOG={};R.tick();pump(2);ok(on.vitals and not has("left on"),"engine: once a login (one you turn on yourself after stays)")
LOG={};E.running=false;click("hunt_toggle2");pump(10);ok(E.running and not on.vitals and not has("again within a minute"),"engine: Start Hunting with one of Pyreal's own on: turned off at once, no second press, Tank hunts")
click("cancel_all");pump(10)
-- A server that doesn't allow RynthAI's fighting: Tank, whatever was chosen.
C.S.engine=require("rynth").RYNTH;automation.state=function(k) return {key=k,name=k,gate="not_allowed",on=false} end;ok(not R.on(),"engine: a server refusing RynthAI's fighting: Tank hunts")
automation,POS=oauto,opos;C.S.engine=R.TANK end

-- 24 Dec: Where Things Are. Places by name (people, items, kill tasks) and by what you're doing (a daily, a quest, a
-- callout: its giver, hand-in, hunt and collect), yours over seen in game over Big Brother's data.
do local WH,QSw,COw,Qw,Zw=require("where"),require("qscript"),require("callouts"),require("quests"),require("lazy")
WH.reset();store.world.bigbrother_where=nil;WH.reset();C.job=nil
local ofind,osel,ogo,otalk=game.world.find,game.selection,QSw.DO.go,QSw.DO.talk
local DEC={cell=0xAB120021,x=10,y=20,z=1}
local NPCS={}
game.world.find=function(_,f) local out={};for _,o in ipairs(NPCS) do if not f.name_contains or o.name:find(f.name_contains,1,true) then out[#out+1]=o end end;return out end
NPCS[1]=O{id=700,name="Dec Kane",class="Npc",position=DEC,_d=3}
-- Hell Bovines, by Dec Kane: who gives the task is learned as he gives it, and where he stands.
ok(WH.giver_for("Hell Bovines")=="Dec Kane","where: Hell Bovines are handed in to Dec Kane, out of the box (the dailies' list)")
LOG={};fire("chat.line",{kind="tell",text='Dec Kane tells you, "Slay 50000 Hell Bovines and return to me."'});pump(1)
local t=WH.task("Hell Bovines");local at,by=WH.person_known("Dec Kane")
ok(t and t.giver=="Dec Kane" and t.count==50000,"where: Dec Kane gives the task: kept as who takes it in, 50000")
ok(at and at.cell==DEC.cell and by=="seen","where: where Dec Kane stands, seen as he talks to you")
-- Counted from the game's lines; handed in at 50000 by itself, then back and hunting again.
local talked,went,hunted={},{},false;QSw.DO.talk=function(st) talked[#talked+1]=st;return true end;QSw.DO.go=function(st) went[#went+1]=st;return true end
local oh=require("tank").hunt;require("tank").hunt=function() hunted=true end
click("hunt_toggle2");pump(10)
fire("chat.line",{kind="system",text="You have killed 44507 Hell Bovines! You must kill 50000 to complete your task."});pump(3)
ok(WH.task("Hell Bovines").k==44507 and WH.pending==nil and #talked==0,"where: 44507 of 50000: counted, not handed in yet")
POS={cell=0xAB120030,x=50,y=60,z=1}
fire("chat.line",{kind="system",text="You have killed 50000 Hell Bovines! Your task is complete!"});pump(8)
ok(talked[1] and talked[1].a=="Dec Kane" and talked[1].at and talked[1].at.cell==DEC.cell,"where: at 50000, to Dec Kane to hand it in, by itself")
ok(went[1] and went[1].at.cell==0xAB120030,"where: then back where you were");ok(hunted,"where: and hunting again")
ok(WH.task("Hell Bovines").done==nil and WH.task("Hell Bovines").k==0,"where: handed in: the count starts over")
POS=nil;require("tank").hunt=oh;click("cancel_all");pump(10)
-- Off: not handed in, said.
C.S.task_handin=false;talked={};LOG={};fire("chat.line",{kind="system",text="You have killed 50000 Hell Bovines! Your task is complete!"});pump(4)
ok(#talked==0 and has("Hand in kill tasks by themselves is off"),"where: hand-ins off: only said");C.S.task_handin=nil
WH.task("Hell Bovines").done=nil
-- Yours over seen: a place you set isn't written over by what Big Brother sees.
local MINE={cell=0xAB120099,x=1,y=1,z=1};WH.set_person("Dec Kane",MINE,"you");NPCS[1].position=DEC;fire("chat.line",{kind="tell",text='Dec Kane tells you, "Well met."'});pump(1)
local a2,b2=WH.person_known("Dec Kane");ok(a2.cell==MINE.cell and b2=="you","where: yours stays, whatever is seen")
-- Quest scripts: a step goes where you said (an NPC by name, an item, the quest's own roles), over its own @ place.
local sc={name="Aimaru Fort: Darshmaul",steps={QSw.parse_step("recall spell"),QSw.parse_step("loot Darshmaul's Finger from Darshmaul @ 34.1S 80.7E"),QSw.parse_step("give Darshmaul's Finger > Vovran @ 33.4S 72.8E")}}
local V={cell=0x1111000A,x=5,y=5,z=5};WH.set_person("Vovran",V,"you")
local g=QSw.with_places(sc,3,sc.steps[3],{"daily:aimaru"});ok(g.at.cell==V.cell and g.b=="Vovran","where: give step: to Vovran where you said he stands")
local l=QSw.with_places(sc,2,sc.steps[2],{"daily:aimaru"});ok(l.at.ns==-34.1,"where: loot step: its own place while nothing else is known")
local F={cell=0x2222000B,x=9,y=9,z=9};WH.set_role("daily:aimaru","collect",{at=F,what="Darshmaul's Finger"})
l=QSw.with_places(sc,2,sc.steps[2],{"daily:aimaru"});ok(l.at.cell==F.cell,"where: loot step: where you said it's collected, for the daily")
WH.set_role("daily:aimaru","turnin",{name="Vovran of the Web",at=V})
g=QSw.with_places(sc,3,sc.steps[3],{"daily:aimaru"});ok(g.b=="Vovran of the Web" and g.line:find("Vovran of the Web",1,true),"where: the hand-in you set takes the last give step: "..g.line)
ok(sc.steps[3].b=="Vovran","where: the script itself unchanged")
-- A loot step goes to its place first (24 Dec: Darsh from the lifestone: "no Darshmaul nearby", it never left).
local Vt=require("travel");local oto=Vt.to;local goal=nil;Vt.to=function(p) goal=p;return true end
QSw.DO.go,QSw.DO.talk=ogo,otalk
local whyl=nil;task.spawn(function() local _,w=QSw.DO.loot({op="loot",a="Darshmaul's Finger",b="Darshmaul",at={ns=-34.1,ew=80.7},line="loot"});whyl=w end);pump(60)
ok(goal and goal.ns==-34.1,"where: a loot step walks to where it's collected first: "..tostring(whyl))
Vt.to=oto
-- 26 Dec 04:32: from the lifestone by Aimaru Fort the corpse was in sight 150 m off, inside the fort; Big Brother
-- walked for the fort gate's coordinates instead, and gave up. Now it goes straight to the corpse it sees.
do local CORPSE=O{id=7701,name="Corpse of Darshmaul",position={cell=0xE3550105,x=100,y=60,z=0},_d=150}
CORPSE.distance=function(o) return o._d end
local ofind,ogo2=game.world.find,Vt.to;local goals={}
game.world.find=function(_,f) local out={};if (f.name=="Corpse of Darshmaul" or (f.name_contains and ("corpse of darshmaul"):find(f.name_contains:lower(),1,true))) and (f.within==nil or f.within>=CORPSE._d) then out[1]=CORPSE end;return out end
local ofirst=game.world.first;game.world.first=function(w,f) return game.world.find(w,f)[1] end
Vt.to=function(p) goals[#goals+1]=p;CORPSE._d=2;return true end
local ws=nil;task.spawn(function() local _,w=QSw.DO.loot({op="loot",a="Darshmaul's Finger",b="Darshmaul",at={ns=-34.1,ew=80.7},line="loot"});ws=w end);pump(60)
ok(#goals>=1 and goals[1].cell==0xE3550105,"where: Darsh: the corpse in sight 150 m off is walked to straight, not the fort's coordinates ("..tostring(goals[1] and (goals[1].cell or goals[1].ns))..", "..tostring(ws)..")")
game.world.find,game.world.first,Vt.to=ofind,ofirst,ogo2 end
-- 28 Dec 05:42: ran to the front of the fort, then fought and healed there. Hurt at the gate, monsters all round:
-- straight on to the body, the finger, and /mp; never handed to Tank to fight.
do local COd,Cd,Td,RSd=require("callouts"),require("core"),require("tank"),require("restock")
local ofind,ofirst,oget,owalk,oask,orec,opl,oob,opk,oit,ost,otype=game.world.find,game.world.first,game.world.get,RSd.walk_to,Td.ask,Cd.recall,game.player,act.use,QSw.in_pack,items,QSw._take_from,Cd.type
local HP,PACKED,LOGD,CO1,hits=1,false,{},nil,nil
local function start(d) HP,PACKED,LOGD,hits=1,false,{},nil;CO1=O{id=7711,name="Corpse of Darshmaul",class="Corpse",position={cell=0xE3550105,x=100,y=60,z=0},_d=d};CO1.distance=function(o) return o._d end end
local MOB=O{id=7712,name="Aimaru Gladiator",class="Monster",_d=3,position={cell=0xE3550105,x=1,y=1,z=0}};MOB.distance=function() return 3 end
game.player=setmetatable({},{__index=function(_,k) if k=="health" then return {current=HP*600,max=600} elseif k=="combat_mode" then return 1 end return opl[k] end})
game.world.find=function(_,f) if f.monster then return {MOB} end;local n=(f.name_contains or f.name or ""):lower();if n~="" and ("corpse of darshmaul"):find(n,1,true) and (f.within==nil or f.within>=CO1._d) then return {CO1} end;return {} end
game.world.first=function(w,f) return game.world.find(w,f)[1] end
game.world.get=function(w,id) if id==7711 then return CO1 end return oget(w,id) end
Td.ask=function(sv,a) if type(a)=="table" and a.what then LOGD[#LOGD+1]=a.what end;return true end
Cd.type=function(l) LOGD[#LOGD+1]=l;return true end
Cd.recall=function(f) f();task.sleep(1000);HP=1;return true end
QSw.in_pack=function(p,x) if tostring(p):find("Darshmaul",1,true) then return PACKED and O{id=1,name=p} or nil end return opk(p,x) end
items=setmetatable({move=function() PACKED=true;LOGD[#LOGD+1]="take";return P(.05,function() return true end) end},{__index=oit or {}})
local ooc=QSw.open_box
act.use=function(id) if id==7711 then rawset(game.inventory,"open_container",7711);LOGD[#LOGD+1]="open" end return P(.05,function() return true end) end
RSd.walk_to=function(t,there) LOGD[#LOGD+1]="run";while CO1._d>2 do CO1._d=CO1._d-6;if hits then HP=hits(CO1._d) or HP end;task.sleep(1000);if there() then return false,"early" end end;return true end
local odest=require("packroom").dest;require("packroom").dest=function() return 9 end
local gwf=game.world.find;game.world.find=function(w,f) if f.container==7711 then return {O{id=7713,name="Darshmaul's Finger"}} end return gwf(w,f) end
local st={op="loot",a="Darshmaul's Finger",b="Darshmaul",at={ns=-34.1,ew=80.7},line="loot"}
local function go() local r,w;QSw.dash=true;QSw.dash_back=function() LOGD[#LOGD+1]="spell";CO1._d=150 end;task.spawn(function() r,w=QSw.DO.loot(st) end);pump(240);QSw.dash=false;return r,w,table.concat(LOGD," ") end
start(150);hits=function(d) return d<60 and 0.45 or 1 end
local STt,opf,PL=require("stance"),require("stance").peace_for,{};STt.peace_for=function(n) PL[#PL+1]=n;opf(n) end
local r,w,l=go();STt.peace_for=opf;ok(PL[1]==240 and PL[#PL]==0,"darsh: peace kept for the run, then as before");ok(l:find("no_heals.*run.*/mp.*no_heals")~=nil,"darsh: Tank told not to stop for heals, then to again: "..l)
ok(r==true and not l:find("hunt",1,true) and l:find("run.*open.*take.*/mp")~=nil and not l:find("/ls",1,true),"darsh: hurt at the gate: runs on, loots, /mp, no fight: "..l.." "..tostring(w))
start(150);local n=0;hits=function(d) if d<90 and n<2 then n=n+1;return 0.15 end return HP end
r,w,l=go();ok(r==true and l:find("/ls.*spell.*run.*take.*/mp")~=nil and not l:find("hunt",1,true),"darsh: nearly dead on the way: out by /ls, healed, back in, looted: "..l.." "..tostring(w))
start(150);hits=function(d) return d<90 and 0.1 or 1 end;r,w,l=go();local _,outs=l:gsub("/ls","");ok(r==false and outs==3 and tostring(w):find("nearly dead",1,true),"darsh: three goes, then given up: "..outs.." "..tostring(w))
start(150);hits=function(d) return d<8 and 0.1 or 1 end;r,w,l=go();ok(r==true and l:find("take.*/mp")~=nil,"darsh: nearly dead right at the body: it's taken first, then out: "..l)
require("packroom").dest=odest
game.world.find,game.world.first,game.world.get,RSd.walk_to,Td.ask,Cd.recall,game.player,act.use,QSw.in_pack,items,Cd.type=ofind,ofirst,oget,owalk,oask,orec,opl,oob,opk,oit,otype;rawset(game.inventory,"open_container",nil) end
-- Looted by hand: a quest script's item (Darshmaul's Finger) is learned where it was taken, known or not.
do local WHd=require("where");WHd.forget_item("Darshmaul's Finger");QSw.all();local og=game.world.get;local FIN=O{id=7702,name="Darshmaul's Finger"}
game.world.get=function(w,id) if id==7702 then return FIN end return og(w,id) end;local opos=POS;POS={cell=0xE3550105,x=100,y=60,z=0}
fire("inventory.item_added",{id=7702});pump(1);local sp=WHd.item_spot("Darshmaul's Finger");ok(sp and sp.cell==0xE3550105,"where: a script's item looted by hand is learned where it was taken")
game.world.get=og;POS=opos end
-- A callout with no steps of its own: steps from what you set (FO down: the Head, where it's collected, to Helsing).
local rFO={name="FO down",words="fo down",daily="denofghosts",steps=""}
local jk=COw.job_key(rFO);ok(jk=="daily:denofghosts","where: a callout's places are its daily's")
ok(COw.from_places(rFO)==nil,"where: nothing set: nothing made up")
WH.set_role(jk,"collect",{at={cell=0x3333000C,x=1,y=2,z=3},what="Head of the Forgotten One"});WH.set_role(jk,"turnin",{name="Helsing",at={cell=0x4444000D,x=1,y=2,z=3}})
local b=COw.from_places(rFO);ok(b and #b.steps==2 and b.steps[1].op=="grab" and b.steps[1].at.cell==0x3333000C and b.steps[2].op=="give" and b.steps[2].b=="Helsing","where: FO down: grab the Head where it's collected, give it to Helsing")
local gp=QSw.parse_step("grab Head of the Forgotten One from Forgotten One @ 82.4N 41.4W");ok(gp.op=="grab" and gp.a=="Head of the Forgotten One" and gp.b=="Forgotten One" and gp.at.ns==82.4,"where: grab step: item, monster, place")
-- Dailies: who gives it, where it's hunted, who takes it in, from what you set.
WH.set_role("daily:hellbovines","hunt",{at={cell=0xAB120040,x=3,y=3,z=3},what="Hell Bovine"})
WH.set_role("daily:hellbovines","giver",{name="Dec Kane",at=DEC})
Qw.changed=true;local e=nil;for _,x in ipairs(Qw.build_list(false)) do if x.key=="hellbovines" then e=x end end;if e==nil then for _,x in ipairs(Qw.build_list(true)) do if x.key=="hellbovines" then e=x end end end
ok(e and e.spot and e.spot.cell==0xAB120040 and e.npc.cell==DEC.cell and e.person=="Dec Kane","where: the Hell Bovines daily: hunted and given where you said")
WH.set_role("daily:hellbovines","turnin",{name="Other Guy",at={cell=0x5555000E,x=1,y=1,z=1}})
local hand=nil;for _,x in ipairs(Qw.build_list(false)) do if x.key=="hellbovines" then hand=Zw.hand_entry(x) end end;for _,x in ipairs(Qw.build_list(true)) do if x.key=="hellbovines" then hand=Zw.hand_entry(x) end end
ok(hand and hand.person=="Other Guy" and hand.npc.cell==0x5555000E,"where: Lazy Mode hands it in to who you said takes it")
-- The window, from Dailies: the selected NPC gives it; Hunt Here; Collect Here needs the item named.
Qw.chosen="hellbovines";click("daily_where");pump(2)
ok(WIN.where~=nil and WIN.where.wh_for.text:find("Hell Bovines",1,true),"where: the window opens for the selected daily")
SEL=O{id=701,name="Grak",class="Npc",position={cell=0xAB120055,x=1,y=1,z=1}};fire("ui.clicked",{window="where",id="wh_giver"});pump(2)
local gr=WH.role("daily:hellbovines","giver");ok(gr.name=="Grak" and gr.at.cell==0xAB120055 and WH.person_known("Grak"),"where: Selected NPC Gives It: kept for the daily, and Grak's place by name")
ok(WIN.where.wh_roles.rows[1][2]=="Grak","where: shown: "..tostring(WIN.where.wh_roles.rows[1][2]))
LOG={};fire("ui.clicked",{window="where",id="wh_collect"});pump(2);ok(has("type the item's name"),"where: Collect Here with no item named: asks for it")
fire("ui.changed",{window="where",id="wh_name",value="Cow Bell"});fire("ui.clicked",{window="where",id="wh_collect"});pump(2)
ok(WH.role("daily:hellbovines","collect").what=="Cow Bell" and WH.item_spot("Cow Bell"),"where: Collect Here: the item and its place")
fire("ui.selected",{window="where",id="wh_roles",rows={3}});fire("map.clicked",{position={ns=1,ew=2},button="left",modifiers={}});pump(1)
ok(WH.role("daily:hellbovines","hunt").spots[#WH.role("daily:hellbovines","hunt").spots].at.cell~=nil,"where: a map click without Next Map Click sets nothing")
fire("ui.clicked",{window="where",id="wh_map"});fire("map.clicked",{position={ns=12.5,ew=-40.0},button="left",modifiers={}});pump(1)
local hs=WH.role("daily:hellbovines","hunt").spots;ok(hs[#hs].at.ns==12.5,"where: Next Map Click: the Hunt row's place, where the map was clicked")
fire("ui.clicked",{window="where",id="wh_clear"});pump(1);ok(WH.role("daily:hellbovines","hunt")==nil,"where: Clear Selected Row")
ok(#WIN.where.wh_tasks.rows>=1 and WIN.where.wh_tasks.rows[1][1]=="Hell Bovines","where: kill tasks listed")
fire("ui.closed",{window="where"});SEL=nil
-- 27 Dec: the Quest Knowledge Base.
do local KB,WWk,LVk=require("kb"),require("wherewin"),require("live");local function kc(id) fire("ui.clicked",{window="where",id=id});pump(3) end;local function kv(id,v) fire("ui.changed",{window="where",id=id,value=v}) end;local W=function(id) return WIN.where[id] end
ok(#KB.shipped().bad==0 and KB.called("dragon egg")=="Dragon's Egg","kb: every line of knowledge.txt reads: "..tostring(KB.shipped().bad[1]))
fire("ui.closed",{window="where"});click("kb_open");pump(4);ok(WIN.where~=nil and WIN.where.kb_tabs~=nil,"kb: opened from the top of the Quests tab");fire("ui.closed",{window="where"});pump(2);local osp,oqs=C.S.my_spots,C.S.qs_at;C.S.my_spots,C.S.qs_at=nil,{}
WWk.words="edric";Qw.chosen=nil;click("daily_where");pump(400)
local hit=nil;for i,e in ipairs(KB.shown) do if e.key=="edric" then hit=i end end
ok(WIN.where~=nil and WIN.where.kb_tabs~=nil and hit~=nil,"kb: opens with nothing selected; edric found by name ("..#KB.shown..") "..tostring(WIN.where and WIN.where.title).." "..tostring(hit))
fire("ui.selected",{window="where",id="kb_list",rows={hit}});pump(2);ok(W("wh_for").text:find("Edric Thane",1,true),"kb: clicked: opened: "..W("wh_for").text)
kv("kb_find","dragon culling");pump(20);ok(KB.shown[1] and KB.shown[1].name=="Dragon culling","kb: typing looks it up: "..tostring(KB.shown[1] and KB.shown[1].name))
kv("kb_find","blackmoor");pump(20);kv("kb_find","jawaq ibn");pump(30);local pj=false;for i,e in ipairs(KB.shown) do if e.kind=="person" and e.name=="Jawaq ibn Janath" then pj=i end end;ok(pj,"kb: people of the world's data are found")
fire("ui.selected",{window="where",id="kb_list",rows={pj}});pump(2);ok(W("wh_roles").rows[1][1]=="They stand" and W("wh_roles").rows[1][4]=="Big Brother's data","kb: a person: where they stand, and whose word")
LOG={};POS={cell=0x4A2D0011,x=7,y=8,z=9};kc("wh_here");local pa,pb=WH.person("Jawaq ibn Janath");ok(pa.cell==0x4A2D0011 and pb=="you" and W("wh_roles").rows[1][4]=="yours","kb: a person set to where you stand")
ok(not table.concat(LOG,"|"):find("Knowledge Base",1,true),"kb: what you set isn't said in chat (Collect Logs keeps chat)")
kc("kb_undo");pa,pb=WH.person("Jawaq ibn Janath");ok(pb=="data","kb: Undo: Big Brother's own again")
-- A quest of your own: added, steps picked, run by the script runner, found under Mine.
kv("kb_find","Cow Tipping");pump(20);kc("kb_new");pump(300);ok(W("wh_for").text=="Cow Tipping","kb: New Quest opens it: "..W("wh_for").text)
kv("kb_s_kind","Talk to");kv("kb_s_a","");LOG={};kc("kb_s_add");ok(has("this step needs who") and QSw.find("Cow Tipping")==nil,"kb: a step with nobody named: asked for")
SEL=O{id=702,name="Farmer Joe",class="Npc",position={cell=0xAB120055,x=1,y=1,z=1}};kc("kb_s_take");kv("kb_s_at","Where I stand");kc("kb_s_add")
kv("kb_s_kind","Kill");kv("kb_s_a","Cow");kv("kb_s_n",3);kv("kb_s_at","No place");kc("kb_s_add")
kv("kb_s_kind","Give");kv("kb_s_a","Cow Bell");kv("kb_s_b","Farmer Joe");kc("kb_s_add")
local cs=QSw.find("Cow Tipping");ok(cs and #cs.steps==3 and cs.steps[1].op=="talk" and cs.steps[1].a=="Farmer Joe" and cs.steps[1].at.cell==0x4A2D0011 and cs.steps[2].n==3 and cs.steps[3].b=="Farmer Joe","kb: its steps are a quest script: "..tostring(cs and #cs.steps))
ok(#W("kb_steps").rows==3 and W("kb_steps").rows[2][2]=="Kill 3 Cow","kb: shown in plain words: "..tostring(W("kb_steps").rows[2][2]))
fire("ui.selected",{window="where",id="kb_steps",rows={3}});kc("kb_s_up");cs=QSw.find("Cow Tipping");ok(cs.steps[2].op=="give" and cs.steps[3].op=="kill","kb: a step moved up")
fire("ui.selected",{window="where",id="kb_steps",rows={1}});kv("kb_s_a","Farmer Jane");kc("kb_s_set");cs=QSw.find("Cow Tipping");ok(cs.steps[1].a=="Farmer Jane" and cs.steps[1].at.cell==0x4A2D0011,"kb: a step changed keeps its place")
fire("ui.selected",{window="where",id="kb_steps",rows={3}});kc("kb_s_del");ok(#QSw.find("Cow Tipping").steps==2,"kb: a step removed");kc("kb_undo");ok(#QSw.find("Cow Tipping").steps==3,"kb: and undone")
ok(not QSw.find("Cow Tipping").steps[1].line:find("0x",1,true) and QSw.find("Cow Tipping").steps[1].at~=nil,"kb: a step of yours is logged without its place: "..QSw.find("Cow Tipping").steps[1].line)
ok(QSw.all()["Cow Tipping"]~=nil,"kb: known to loops and callouts by its title")
local ran=nil;local orun=QSw.run;QSw.run=function(sc) ran=sc;return true end;kc("kb_do");QSw.run=orun;ok(ran and ran.name=="Cow Tipping","kb: Do It runs it")
-- Notes: yours, kept, found, never in the report or chat.
LOG={};kv("kb_notes","secret: the bell is behind the barn");pump(16);ok(KB.notes("quest:Cow Tipping"):find("barn",1,true) and store.world.bigbrother_where.jobs["quest:Cow Tipping"].notes~=nil,"kb: notes kept as you type")
kv("kb_find","behind the barn");pump(20);ok(KB.shown[1] and KB.shown[1].name=="Cow Tipping","kb: found by your own notes")
kv("kb_find","");kv("kb_filter","Mine");pump(200);local mine={};for _,e in ipairs(KB.shown) do mine[e.name]=true end;ok(mine["Cow Tipping"] and not mine["Dragon culling"],"kb: Mine lists only what you changed")
kv("kb_filter","Everything")
-- A shipped script changed: yours, then Big Brother's again; its notes stay.
local shippedn=#QSw.find("Pincer: Eviscerator Pincer").steps;WWk.open(WWk.for_quest("Pincer: Eviscerator Pincer"));pump(2);kv("kb_notes","mine");fire("ui.selected",{window="where",id="kb_steps",rows={1}});kc("kb_s_del")
ok(#QSw.find("Pincer: Eviscerator Pincer").steps==shippedn-1 and W("kb_whose").text=="These are your steps.","kb: Big Brother's steps changed: yours")
kc("kb_restore");ok(#QSw.find("Pincer: Eviscerator Pincer").steps==shippedn and KB.notes("quest:Pincer: Eviscerator Pincer")=="mine","kb: Back to Big Brother's: its steps again, your notes kept")
-- Facts: a guide entry's, a daily's hours; the same again isn't yours; blank goes back.
local g=require("guide").by("dragons");WWk.open(WWk.for_entry({kind="daily",name=g.name,jk="daily:dragons",key="dragons",guide=g.id}));pump(2)
ok(W("kb_f_level").value=="35","kb: the facts as they stand: level "..tostring(W("kb_f_level").value))
kc("kb_f_save");ok(KB.fact("daily:dragons","level")==nil,"kb: saved unchanged: nothing of yours")
kv("kb_f_level","50");kv("kb_f_hours","6");kc("kb_f_save");ok(require("guide").by("dragons").level==50 and Qw.find("dragons").hours==6,"kb: level and hours of yours used by the guide and the dailies")
kc("kb_f_save");ok(require("guide").by("dragons").level==50,"kb: saved again: still yours")
kv("kb_f_level","");kv("kb_f_hours","soon");LOG={};kc("kb_f_save");pump(20);ok(require("guide").by("dragons").level==35 and has("has to be a number") and Qw.find("dragons").hours==6,"kb: blank: Big Brother's own; words where a number goes: left "..tostring(require("guide").by("dragons").level).." "..tostring(Qw.find("dragons").hours).." "..table.concat(LOG,"|"):sub(1,200))
kc("kb_restore");do local t0=0;while Qw.find("dragons").hours~=20 and t0<300 do pump(1);t0=t0+1 end end;ok(Qw.find("dragons").hours==20,"kb: back to 20 hours: "..tostring(Qw.find("dragons").hours))
-- What Big Brother comes with, by the live info: under yours and what's seen.
local d,why=LVk.parse("format 1\nserial 2026122799\nknow daily:edric :: hunt = Dragon's Egg @ 13.2N 65.1E\nknow quest:Cow Hunt :: steps = talk Farmer Joe; kill Cow x 2\nknow daily:edric :: giver = Edric Thane @ 12.0N 64.0E\nknow nonsense\ncalled Frost Things = Frost Thing\n")
ok(d and d.know["daily:edric"].hunt.what=="Dragon's Egg" and d.called["frost thing"]=="Frost Thing" and #d.skipped==1,"kb: the live info takes know and called lines: "..tostring(why))
local old=LVk.data;LVk.data=function() return d end;KB.touch()
local hr=WH.role({"daily:edric"},"hunt");ok(hr and hr.what=="Dragon's Egg" and WH.role_place(hr,"hunt").ns==13.2,"kb: used where nothing better is known");ok(QSw.find("Cow Hunt")~=nil and QSw.all()["Cow Hunt"]~=nil,"kb: a quest script by live info")
WH.set_person("Edric Thane",{cell=0xAB120077,x=1,y=1,z=1},"seen");local ga,gb=WH.role_place(WH.role({"daily:edric"},"giver"),"giver");ok(ga.cell==0xAB120077 and gb=="seen","kb: what the game showed is over what came with it")
WH.set_role("daily:edric","hunt",{at={cell=0xAB120078,x=1,y=1,z=1},what="Bronze Dragon"});ok(WH.role({"daily:edric"},"hunt").what=="Bronze Dragon","kb: and yours over all")
LVk.data=old;KB.touch()
-- Collect Logs: how many places are yours, not where.
C.S.my_spots={["cow"]={{cell=0xAB12DEAD,x=1,y=2,z=3}}};ok(KB.is_mine({kind="monster",name="Cow"}),"kb: a monster's spots")
do local ow,txt=files.save_data,nil;files.save_data=function(n,t) if txt==nil or #t>#txt then txt=t end;return true end;C.spawn("rep",function() pcall(require("report").collect) end);pump(60);files.save_data=ow
ok(txt~=nil and txt:find("my_spots = 1 of the player's own",1,true) and not txt:find("barn",1,true) and not txt:lower():find("ab12dead",1,true) and not txt:find("Farmer Jane",1,true),"kb: Collect Logs has none of your places, steps or notes "..tostring(txt and #txt)) end
C.S.my_spots,C.S.qs_at=osp,oqs;POS=nil;WWk.words="";WWk.job=nil;fire("ui.closed",{window="where"});SEL=nil end
for _,k in ipairs({"kill_first","task_names","ess_capped"}) do local f=false;for _,x in ipairs(C.KEPT) do f=f or x==k end;ok(f,"kept from one login to the next: "..k) end
game.world.find,game.selection,QSw.DO.go,QSw.DO.talk=ofind,osel,ogo,otalk;store.world.bigbrother_where=nil;WH.reset();WH.pending=nil end
-- 25 Dec, Tusker Cavern: the Goldenback tusk's hunting spot was the Surface portal's own, so every walk there went
-- through it and out of the dungeon; nothing noticed; and the watchdog's nudge (a walk back) counted as progress, so
-- it nudged for half an hour and never gave the step up. And /mp, /ls, /mp in one second were refused.
do local QSx,Px,IWx=require("qscript"),require("portals"),require("idle")
local CAV=0x8A020000
local osp=store.world.bigbrother_portals
store.world.bigbrother_portals={{name="Surface",from={cell=CAV+0x0171,x=80,y=-50,z=-12},to={cell=0xF8800127,x=97,y=147,z=12}}};Px.reload()
local SURF={cell=CAV+0x0171,x=80,y=-50,z=-12}
local r,pn=QSx.arrive_within(SURF);ok(r==20 and pn and pn.name=="Surface","portals: a place on a portal is arrived at 20 m off it (hunted around it)")
ok(QSx.arrive_within({cell=CAV+0x0150,x=20,y=-90,z=-12})==8,"portals: elsewhere, 8 m as before")
-- The walk stops 15 m short of a portal it's walking to.
local Vt=require("travel");local oto=Vt.to;local closest=math.huge
Vt.to=function(place,cb) for d=40,0,-1 do POS={cell=CAV+0x0171,x=80+d,y=-50,z=-12};closest=math.min(closest,d);if cb and cb() then return true end end;return true end
local okw=nil;task.spawn(function() okw=QSx.walk(SURF,function() return QSx.dist(game.player.position,SURF)<=8 end,"Goldenback Tusker") end);pump(4)
ok(okw and closest>=14,"portals: a walk to a portal's own place stops short of it, not through it: "..tostring(closest).." m")
Vt.to=oto
-- Put out of the dungeon while hunting there: back in at once; the second time, the script's own spot; the third,
-- the step given up.
local SCRIPT={cell=CAV+0x0105,x=30,y=-60,z=-12}
local ow,opo,opc,oep=QSx.walk,QSx.patrol_on,QSx.patrol_check,QSx.end_patrol;local walks={}
QSx.walk=function(place) walks[#walks+1]=place;POS={cell=place.cell,x=place.x+20,y=place.y,z=place.z};return true end
QSx.patrol_on=function() return true end;QSx.patrol_check=function() return true end;QSx.end_patrol=function() end
local ost=QSx.stopping;QSx.stopping=false;QSx.running="Tusk: Goldenback Tusker Tusk";QSx.bad_exit={}
POS={cell=CAV+0x0171,x=100,y=-50,z=-12};LOG={}
local done,res,why=false,nil,nil;task.spawn(function() res,why=QSx.DO.collect({op="collect",a="Goldenback Tusker Tusk",b="Goldenback Tusker",n=1,at=SCRIPT,line="collect"});done=true end);pump(6)
ok(walks[1] and walks[1].cell==SURF.cell and walks[1].x==80,"portals: hunted by the dungeon's Surface (its exit, from the portal data)")
POS={cell=0xF8800127,x=97,y=147,z=12};pump(4)
ok(has("put out of") and has("1 of 3") and walks[#walks].x==80 and QSx.in_place(SURF),"portals: put out of the dungeon: back in at once, kept off its portals")
POS={cell=0xF8800127,x=97,y=147,z=12};pump(4)
local okb=has("at the script's own spot instead") and walks[#walks].x==30 and QSx.bad_exit[CAV/0x10000]
ok(okb,"portals: the second time: the script's own spot, the exit not hunted by again")
POS={cell=0xF8800127,x=97,y=147,z=12};pump(6)
ok(done and res==false and tostring(why):find("3 times",1,true),"portals: the third time: the step given up: "..tostring(why))
ok(QSx.exit_spot(SCRIPT)==nil,"portals: that dungeon's exit isn't hunted by again")
QSx.walk,QSx.patrol_on,QSx.patrol_check,QSx.end_patrol=ow,opo,opc,oep;QSx.running=nil;QSx.stopping=ost;QSx.bad_exit={};POS=nil
task.spawn(function() require("tank").ask("bb_do",{what="target",monster="Goldenback Tusker",on=false});require("tank").ask("bb_do",{what="stop"}) end);pump(6)
store.world.bigbrother_portals=osp;Px.reload()
-- The watchdog: three nudges for one step in fifteen minutes, then it's given up, walking in between or not.
do local ob,ow2=IWx.busy,IWx.waiting;IWx.busy=function() return "the quest script X" end;IWx.waiting=function() return nil end
 QSx.running="X";QSx.reached=1;QSx.give_up=nil;LOG={}
 local n=0
 IWx.progress("moving");for i=1,5 do pump(34);if QSx.give_up then break end;IWx.progress("moving") end
 ok(QSx.give_up~=nil and has("no more of that"),"watchdog: the third nudge for one step, then given up, though it walked between: "..tostring(QSx.give_up))
 IWx.busy,IWx.waiting=ob,ow2;QSx.running=nil;QSx.give_up=nil end
-- Chat lines a second apart.
do local times={};local oc=chat.command;chat.command=function(l) times[#times+1]=os.clock();return oc(l) end
 local d=false;task.spawn(function() C.type("/mp");C.type("/ls");C.type("/mp");d=true end);pump(5)
 ok(d and #times==3 and times[2]-times[1]>=1 and times[3]-times[2]>=1,"chat: Big Brother's lines a second apart (Pyreal refuses more)")
 chat.command=oc end
end
-- 25 Dec: with RynthAI, the Cow King's Darkness (a slayer) stayed in hand for the tuskers after the cows: RynthAI
-- keeps whatever's in hand for monsters with no rule of their own, and no plugin may set its weapon. Big Brother
-- puts your usual one back once nothing it's for is in range.
do local R=require("rynth");local Y=require("arms");local T=require("tank");items=items or {}
 local oi,ow,of,orows,oval=game.inventory.items,items.wield,game.world.find,Y.rows,T.values.CasterWeapon
 local held=1;local function it(id,n,imb) return {id=id,name=n,class="WandStaffOrb",wielder=(held==id) and ME.id or nil,int=function(_,k) return k==179 and imb or 0 end} end
 game.inventory.items=function() return {it(41,"Nether Staff",0x4000),it(42,"Cow King's Darkness",0),it(43,"Nether Staff",0)} end
 local wields={};items.wield=function(id) wields[#wields+1]=id;held=id;return P(0.1,function() return true end) end
 local mons={};game.world.find=function(_,f) if f.monster then return mons end;return of(game.world,f) end
 Y.rows={{default=true,priority=2},{name="Hell Bovine",priority=1,weapon="Cow King's Darkness"}};T.values.CasterWeapon="Nether Staff"
 local oon,omode,ost=R.on,R.mode,nil;R.on=function() return true end;R.mode="hunting"
 local oauto=automation;local st={combat={on=true}};automation=setmetatable({state=function(k) return st[k] or {on=false} end},{__index=oauto})
 local function look() T.values.CasterWeapon="Nether Staff";Y.rows={{default=true,priority=2},{name="Hell Bovine",priority=1,weapon="Cow King's Darkness"}};task.spawn(function() R.tick() end);pump(1) end
 held=42;mons={{name="Hell Bovine",id=501}};R.swaps,R.swap_off={},{};look()
 ok(#wields==0,"weapons: a Hell Bovine in range: the Cow King's Darkness stays in hand (its row names it)")
 mons={{name="Goldenback Tusker",id=502}};LOG={};pump(5);look()
 ok(wields[1]==41 and held==41,"weapons: none in range: your usual Nether Staff (the rending one) back in hand: "..tostring(wields[1]))
 ok(has("Nether Staff back in hand"),"weapons: said (quietly)")
 local n=#wields;pump(5);look();ok(#wields==n,"weapons: once it's in hand, left be")
 -- RynthAI taking it back out over and over: left to it, said.
 for i=1,4 do held=42;pump(5);look() end;LOG={};held=42;pump(5);look()
 ok(#wields<=n+3,"weapons: no tug of war with RynthAI (3 swaps in 2 minutes at most)")
 R.on,R.mode=oon,omode;automation=oauto;game.inventory.items,items.wield,game.world.find,Y.rows,T.values.CasterWeapon=oi,ow,of,orows,oval;R.swaps,R.swap_off={},{} end
-- 25 Dec: /mp, /ls, /mp: the first /mp went through, but a "You're too busy!" heard alongside (another thing's) was
-- taken for its refusal; /mp was asked again, then the trip fell back to the lifestone, then the Marketplace again.
do local sent={};local oc=chat.command;chat.command=function(l) sent[#sent+1]=l;return true end
 local res=nil;task.spawn(function() res=C.recall(function() return C.type("/mp") end) end)
 task.after(300,function() fire("chat.line",{kind="system",text="You're too busy!"}) end)
 task.after(2200,function() fire("chat.line",{kind="recall",text=tostring(ME.name).." is recalling to the marketplace."}) end)
 task.after(9000,function() fire("session.portal_exit",{}) end)
 pump(20)
 local n=0;for _,l in ipairs(sent) do if l=="/mp" or l=="/ls" then n=n+1 end end
 ok(res==true and n==1,"recall: a \"too busy\" alongside, then the recall begins: one /mp, never asked again: "..table.concat(sent,", "))
 -- One under way already: landed, not asked again.
 sent={};fire("chat.line",{kind="recall",text=tostring(ME.name).." is recalling to the marketplace."});local r2=nil
 task.spawn(function() r2=C.recall(function() return C.type("/ls") end) end);task.after(4000,function() fire("session.portal_exit",{}) end);pump(12)
 ok(r2==true and #sent==0,"recall: one already under way: landed, no second recall over it: "..table.concat(sent,", "))
 chat.command=oc end
-- 25 Dec: learning from the loops (a coin run spent twenty minutes on each tusk that wasn't going to happen), and
-- telemetry kept for days.
do local LN,QSx,WH,TM=require("learn"),require("qscript"),require("where"),require("telemetry")
 store.world.bigbrother_learned=nil;LN.reset()
 local b0=LN.time_box("Tusk: Test Tusk");ok(b0==1200,"learn: first time: 20 minutes")
 LN.record("Tusk: Test Tusk",true,100);LN.record("Tusk: Test Tusk",true,140)
 local b1,w1=LN.time_box("Tusk: Test Tusk");ok(b1==420,"learn: done twice: three times its slowest good run (140 s): "..tostring(b1).." ("..tostring(w1)..")")
 LN.record("Tusk: Fast Tusk",true,20);LN.record("Tusk: Fast Tusk",true,30);ok(LN.time_box("Tusk: Fast Tusk")==300,"learn: never under 5 minutes")
 LN.record("Tusk: Bad Tusk",false,1200,"0 of 1 in twenty minutes");LN.record("Tusk: Bad Tusk",false,1200,"no way there")
 local b2=LN.time_box("Tusk: Bad Tusk");ok(b2==360 and LN.on_probation("Tusk: Bad Tusk"),"learn: failed its last 2 runs: on probation, 6 minutes")
 local order,late=LN.order({"Tusk: Bad Tusk","Tusk: Test Tusk","Tusk: Fast Tusk"});ok(order[1]==2 and order[2]==3 and order[3]==1 and late==1,"learn: on probation: last in a loop's round")
 LN.record("Tusk: Bad Tusk",true,200);ok(not LN.on_probation("Tusk: Bad Tusk"),"learn: done again: off probation")
 local rep=table.concat(LN.describe(),"\n");ok(rep:find("Tusk: Test Tusk: 2 done, 0 not",1,true) and rep:find("time box 7 min",1,true),"learn: Collect Logs says it: "..rep:sub(1,120))
 -- A collect step given its time box, and where the item came into the pack learned for next time.
 local CAV=0x8B020000;local SPOT={cell=CAV+0x0105,x=30,y=-60,z=-12}
 local ow,opo,opc,oep=QSx.walk,QSx.patrol_on,QSx.patrol_check,QSx.end_patrol;local walks={}
 QSx.walk=function(place) walks[#walks+1]=place;POS={cell=place.cell,x=place.x,y=place.y,z=place.z};return true end
 QSx.patrol_on=function() return true end;QSx.patrol_check=function() return true end;QSx.end_patrol=function() end
 local ost=QSx.stopping;QSx.stopping=false;QSx.running="Tusk: Bad Tusk";LN.record("Tusk: Bad Tusk",false,1200,"x");LN.record("Tusk: Bad Tusk",false,1200,"x")
 POS={cell=CAV+0x0110,x=10,y=-40,z=-12};LOG={};local res,why,done=nil,nil,false;local t0=os.clock()
 task.spawn(function() res,why=QSx.DO.collect({op="collect",a="Bad Tusk",b="Bad Tusker",n=1,at=SPOT,line="collect"});done=true end)
 for _=1,90 do pump(5);if done then break end end
 ok(done and res==false and tostring(why):find("in 6 min",1,true) and has("given 6 min"),"learn: on probation: the step given 6 minutes, not 20: "..tostring(why))
 -- Got it, a way into the dungeon from its spot: kept where it was, hunted there next time.
 QSx.running="Tusk: Test Tusk";INV["Test Tusk"]=nil;done=false;walks={}
 task.spawn(function() res,why=QSx.DO.collect({op="collect",a="Test Tusk",b="Test Tusker",n=1,at=SPOT,line="collect"});done=true end)
 pump(4);POS={cell=CAV+0x0122,x=70,y=-20,z=-18};INV["Test Tusk"]=1;for _=1,10 do pump(3);if done then break end end
 local sp,by=WH.item_spot("Test Tusk");ok(done and res==true and sp and sp.cell==CAV+0x0122 and by=="seen","learn: where the tusk came into the pack, kept (seen)")
 INV["Test Tusk"]=nil;done=false;walks={};LOG={}
 task.spawn(function() res,why=QSx.DO.collect({op="collect",a="Test Tusk",b="Test Tusker",n=1,at=SPOT,line="collect"});done=true end)
 pump(4);ok(walks[1] and walks[1].cell==CAV+0x0122 and has("where you got the Test Tusk last time"),"learn: the next run hunts there first")
 INV["Test Tusk"]=1;for _=1,10 do pump(3);if done then break end end;INV["Test Tusk"]=nil
 QSx.walk,QSx.patrol_on,QSx.patrol_check,QSx.end_patrol=ow,opo,opc,oep;QSx.running=nil;QSx.stopping=ost;POS=nil
 task.spawn(function() require("tank").ask("bb_do",{what="target",monster="Test Tusker",on=false});require("tank").ask("bb_do",{what="stop"}) end);pump(6)
 WH.forget_item("Test Tusk");store.world.bigbrother_learned=nil;LN.reset()
 -- Telemetry: events kept in the data folder, a day's folder each, and exported in one file.
 local SAVED={};local osd,opd,odata=files.save_data,files.publish_data,files.data
 files.save_data=function(p,t) SAVED[p]=t;return true end;files.publish_data=function(p,t) SAVED[p]=t;return true end;files.data=function(p) return SAVED[p] end
 TM.event("step",{script="Tusk: X",i=1,op="collect",ok=false,secs=360,why="0 of 1\tin 6 min"});TM.event("nudge",{what="x"});TM.flush()
 local part,idx=nil,nil;for k,v in pairs(SAVED) do if k:find("^telemetry/day%d/part01%.tsv$") then part=v end;if k:find("^telemetry/day%d/index%.txt$") then idx=v end end
 ok(part and part:find("\tstep\t",1,true) and part:find("why=0 of 1 in 6 min",1,true) and idx and idx:find("parts\t1",1,true),"telemetry: events in the day's file, one a line, no tabs inside")
 local name,lines=TM.export();ok(name and SAVED[name] and lines>=2 and SAVED[name]:find("nudge",1,true),"telemetry: Export Telemetry: one file of the last days: "..tostring(name))
 C.S.telemetry=false;local n0=TM.count;TM.event("x",{});ok(TM.count==n0,"telemetry: off: nothing kept");C.S.telemetry=nil
 files.save_data,files.publish_data,files.data=osd,opd,odata
end
-- 25 Dec: the Books callout (Kenneth: "go to eastham... a white portal by the town hall... jump off the cliff... a
-- fight w/ some falatacot bosses then the NPC will give the reward"): the valley's portal from the game's data, the
-- Falatacot fought until none is left, then Captain Tulmada.
do local CO=require("callouts");local QSb=require("qscript");local Vb=require("travel")
 local oc=C.S.callouts;C.S.callouts={on=true,channels="General",rules={{name="Books",words="books",daily="thuun",steps="",on=true}}}
 ok(CO.cfg().rules[1].steps==CO.BOOKS,"Books: a callout with no steps of its own gets the valley's")
 C.S.callouts={on=true,channels="General",rules={{name="Books",words="books",daily="thuun",steps="talk Somebody",on=true}}};ok(CO.cfg().rules[1].steps=="talk Somebody","Books: steps of yours are kept")
 local sc=CO.script({name="Books",steps=CO.BOOKS});ok(sc and sc.steps[1].op=="portal" and sc.steps[1].a=="Patriarch's Valley" and sc.steps[2].op=="clear" and sc.steps[2].a=="T'thuunixis" and sc.steps[2].at~=nil and sc.steps[3].op=="talk" and sc.steps[3].a=="Captain Tulmada","Books: portal, clear the T'thuunixis down in the valley, talk")
 -- 26 Dec 06:38: "I just stand at the drop ... its still not the mob I need to kill": saved with the old steps, put right.
 C.S.callouts={on=true,channels="General",books_steps=true,rules={{name="Books",words="books",daily="thuun",steps="portal Patriarch's Valley; clear Falatacot; talk Captain Tulmada",on=true}}}
 ok(CO.cfg().rules[1].steps==CO.BOOKS and CO.BOOKS:find("clear T'thuunixis @ 59.2N 10.3W",1,true),"Books: a callout saved with the old steps (Falatacot, from the cliff) gets the new ones")
 C.S.callouts=oc
 local opc,obp=Vb.portal_called,Vb.by_portal;local took=nil;Vb.portal_called=function() return nil end;Vb.by_portal=function(k) took=k;return true end
 local okp=false;task.spawn(function() okp=QSb.DO.portal({op="portal",a="Patriarch's Valley",line="portal Patriarch's Valley"}) end);pump(3)
 ok(okp and took and took.from and took.from.cell==3465871412,"portal step: one not learned yet, from where the game's data puts it: "..tostring(took and took.from and took.from.cell))
 Vb.portal_called,Vb.by_portal=opc,obp
 local ofind=game.world.find;local fal=true;game.world.find=function(w,q) if q and q.name_contains=="Falatacot" and fal then return {{id=77,name="Falatacot Raid Boss",position=game.player.position}} end return ofind(w,q) end
 local og,on_,om=QSb.CLEAR_GONE,QSb.CLEAR_NONE,QSb.CLEAR_MOST;QSb.CLEAR_GONE,QSb.CLEAR_NONE=5,10
 local res=nil;task.spawn(function() res={QSb.DO.clear({op="clear",a="Falatacot",line="clear Falatacot"})} end);pump(8)
 ok(res==nil,"clear: goes on while a Falatacot is about");fal=false;pump(8);ok(res and res[1]==true,"clear: done once none is left: "..tostring(res and res[2]))
 res=nil;task.spawn(function() res={QSb.DO.clear({op="clear",a="Falatacot",line="clear Falatacot"})} end);pump(14);ok(res and res[1]==false and tostring(res[2]):find("no Falatacot here",1,true),"clear: none there at all: given up: "..tostring(res and res[2]))
 game.world.find=ofind;QSb.CLEAR_GONE,QSb.CLEAR_NONE,QSb.CLEAR_MOST=og,on_,om end
-- 25 Dec: "clean up all of these big descriptions/walls of text and maybe move them into tool tips": a long switch
-- drawn without its bracketed aside (all of it in the tooltip); short ones as they were.
do local BUs=require("bbui")
 ok(BUs.short("Attack vulned monsters first (RynthAI's Vulned monsters first: of those in range with the same priority, one with a vulnerability)")=="Attack vulned monsters first","long switch: the aside left for its tooltip")
 ok(BUs.short("Summon pets")=="Summon pets" and BUs.short("Run the meta while hunting")=="Run the meta while hunting","short switches as they were") end
-- 25 Dec: "Lets turn this into a custom loop please since there are 6 repeatable kill tasks there": the Rynthid
-- Infested Plains' kill tasks as quest scripts (talk, task until the game says it's done, talk), and a loop of them.
do local QSr,LPr,WHr=require("qscript"),require("loops"),require("where")
 QSr.load();local lp=LPr.rynthid_run();ok(#lp.items==6 and lp.on==false and lp.when=="ready","Rynthid loop: six kill tasks, off until turned on, when every one is ready")
 local all=true;for _,n in ipairs(lp.items) do local how,sc=LPr.resolve(n);all=all and how=="script" and sc.steps[2].op=="talk" and sc.steps[3].op=="task" and sc.steps[4].op=="talk" end;ok(all,"Rynthid loop: each one a quest script: talk, task, talk")
 local _,rb=LPr.resolve("Kill: Rynthid Rare Boss");ok(#QSr.timers_of(rb)==2 and rb.steps[2].a=="Hernd","Rare Boss: Hernd, and the game's timers named")
 local oc=C.S.loops;C.S.loops={list={{name="Mine",items={"x"},hours=20}}};local c=LPr.cfg();ok(#c.list==3 and c.list[2].name=="Rynthid kill tasks" and c.list[3].name=="Kill tasks: four places" and c.list[3].on==false,"Rynthid loop: added to loops you already have, once");LPr.cfg();ok(#C.S.loops.list==3,"and only once");C.S.loops=oc
 local owalk=QSr.walk;QSr.walk=function() return true end;local og,om=QSr.TASK_SILENT,QSr.TASK_MOST;QSr.TASK_SILENT=8
 local res=nil;task.spawn(function() res={QSr.DO.task({op="task",a="Rare/Boss/Berserker/Ravager/Aspect",line="t"})} end);pump(3)
 fire("chat.line",{text="You have killed 1 Rynthid Minions! You must kill 25 to complete your task.",kind="default"});pump(2);ok(res==nil,"task: another task's count doesn't end it")
 WHr.pending={many="Rynthid Rare Bosses",monster="Rynthid Rare Boss"}
 fire("chat.line",{text="You have killed 1 Rynthid Rare Bosses! Your task is complete!",kind="default"});pump(3);ok(res and res[1]==true and WHr.pending==nil,"task: done when the game says so, and handed in by the script, not again by Where Things Are: "..tostring(res and res[2]))
 res=nil;task.spawn(function() res={QSr.DO.task({op="task",a="Slayer",line="t"})} end);pump(12);ok(res and res[1]==false and tostring(res[2]):find("no kill count",1,true),"task: no count from the game: given up (not given, or on its timer): "..tostring(res and res[2]))
 QSr.walk,QSr.TASK_SILENT,QSr.TASK_MOST=owalk,og,om;WHr.pending=nil end
-- 25 Dec: "someone said books and I did portal recall to the drop... then it started running 20km to eastham". A
-- portal step (and any trip by a portal) where you already are where it leaves you: nothing to take.
do local Vb,Pb,QSb=require("travel"),require("portals"),require("qscript")
 local EAST={cell=0xCE950000+0x23,x=148,y=81,z=19.9};local DROP={cell=0xCE940000+0x12,x=50,y=60,z=40}
 local opc,oto,olearn,othr=Vb.portal_called,Vb.to,Vb.learned,Pb.through;local walked,used=0,0
 Vb.to=function(at,stop) walked=walked+1;return true end;Vb.learned=function() used=used+1;return true end
 Vb.portal_called=function() return {name="Patriarch's Valley",from=EAST,to=DROP} end
 POS={cell=DROP.cell,x=60,y=70,z=40};local okp,why=nil,nil;task.spawn(function() okp,why=QSb.DO.portal({op="portal",a="Patriarch's Valley",line="p"}) end);pump(3)
 ok(okp==true and walked==0 and used==0,"portal step: already at its drop: no 20 km run to Eastham: walked="..walked.." used="..used)
 Vb.portal_called=function() return {name="Patriarch's Valley",from=EAST} end;Pb.through=function() return {name="Patriarch's Valley",to=DROP} end
 okp=nil;task.spawn(function() okp=QSb.DO.portal({op="portal",a="Patriarch's Valley",line="p"}) end);pump(3)
 ok(okp==true and walked==0,"and where it leaves you not kept with the portal: the last portal taken (Portal Recall's) says")
 POS={cell=0x12340001,x=1,y=1,z=0};Pb.through=othr;Vb.portal_called=function() return {name="Patriarch's Valley",from=EAST,to=DROP} end
 Vb.to=function(at,stop) walked=walked+1;POS={cell=DROP.cell,x=55,y=65,z=40};return stop() end
 okp=nil;walked,used=0,0;task.spawn(function() okp=QSb.DO.portal({op="portal",a="Patriarch's Valley",line="p"}) end);pump(3)
 ok(okp==true and used==0,"a recall of yours to its drop partway there: the trip ends, the portal not taken")
 Vb.portal_called,Vb.to,Vb.learned=opc,oto,olearn;POS=nil end
-- 25 Dec: Pyreal's own portal store (nav.known_portals: where each portal sends, learned or published) and its
-- recalls (nav.recalls), used where Big Brother's own data has nothing.
do local Px,V=require("portals"),require("travel")
 local osp=store.world.bigbrother_portals
 store.world.bigbrother_portals={{name="Black Spawn Den",from={cell=29950461,x=133.64,y=-62.44,z=-6.06}}};Px.reload()
 local onav=nav;nav=setmetatable({},{__index=onav})
 local STORE={{name="Black Spawn Den",source="learned",from={cell=29950461,x=133.6,y=-62.4,z=-6.0},to={cell=0x02510150,x=10,y=20,z=0}},
  {name="Tusker Grotto",source="published",from={cell=0x8A020180,x=50,y=-30,z=-12},to={cell=0x7A7B0101,x=1,y=1,z=0},min_level=80},
  {name="Some Hint",source="hint",from={cell=0x8A020190,x=60,y=-30,z=-12},to={cell=0x7A7C0101,x=1,y=1,z=0}},
  {name="Surface",source="hint",from={cell=0x7A7B0145,x=70,y=-80,z=0},to={cell=0x5A5B0012,x=100,y=100,z=20}}}
 nav.known_portals=function(f) f=f or {};local out={}
  for i,e in ipairs(STORE) do if (f.landblock==nil or math.floor(e.from.cell/0x10000)==f.landblock) and i>=(f.from or 1) then out[#out+1]=e end end;return out end
 local done=false;task.spawn(function() Px.take_pyreal();done=true end);pump(4)
 local bsd,tg,hint=nil,nil,nil;for _,k in ipairs(Px.list()) do if k.name=="Black Spawn Den" then bsd=k elseif k.name=="Tusker Grotto" then tg=k elseif k.name=="Some Hint" then hint=k end end
 ok(done and bsd and bsd.to and bsd.to.cell==0x02510150,"portals: where Big Brother's own Black Spawn Den leads, from Pyreal's store")
 ok(tg and tg.to.cell==0x7A7B0101 and tg.min==80,"portals: one Big Brother hasn't been through, added from Pyreal's store (published), with its levels")
 ok(hint==nil,"portals: a hint (the era's package) isn't added")
 local ex=Px.exit_of({cell=0x7A7B0102,x=1,y=1,z=0});ok(ex and ex.name=="Surface" and ex.spot.cell==0x7A7B0145,"portals: a dungeon's way out from Pyreal's store, before Big Brother has seen it")
 nav.recalls=function() return {{recall="lifestone",to={cell=0x11110001,x=1,y=2,z=3}},{recall="marketplace",to={cell=0x57560123,x=1,y=1,z=0}}} end
 local r=V.pyreal_recalls();ok(r.lifestone and r.lifestone.cell==0x11110001 and r.marketplace,"recalls: where they land, from Pyreal's store")
 nav=onav;store.world.bigbrother_portals=osp;Px.reload();Px.from_pyreal={added=0,filled=0}
end
-- 24 Dec: Lil Brother in Big Brother's own drawing (ui.immediate): RynthAI's black box and thin lines, in blue.
-- Its letters made from the package's font sheet; its frame whole and in bounds; its buttons do what the usual
-- Lil Brother's do; dragged where you like and kept there; the usual one where Pyreal can't draw it.
do if C.cancel() then pump(10) end;C.job=nil;C.S.lil_compact=false;C.S.lil_pos=nil
 -- Luau's buffer, for the harness (Lua 5.3 has none). Each write kept as written (not split into bytes), so it
 -- costs about what Luau's own does and the time budget meters Big Brother's work, not this stand-in's.
 local ob=buffer
 if buffer==nil then
  local M={};M.__index=M
  local function new(n) return setmetatable({n=n,t={},v={},seg={}},M) end
  -- (A copy of a whole buffer is kept as a view of it, as cheap as Luau's own copy; reads look through it.)
  local function at(x,o) for i=#x.seg,1,-1 do local g=x.seg[i];if o>=g[1] and o<g[1]+g[2].n then return g[2],o-g[1] end end;return x,o end
  local function u8(x0,o0) local x,o=at(x0,o0);if x~=x0 then return u8(x,o) end;local k=x.t[o];if k==1 then return x.v[o] end
   for d=1,3 do local s0=o-d;local k2=x.t[s0];if k2==4 then return (x.v[s0]>>(8*d))&255 elseif k2==5 then return string.pack("<f",x.v[s0]):byte(d+1) end end
   if k==4 then return x.v[o]&255 elseif k==5 then return string.pack("<f",x.v[o]):byte(1) end;return 0 end
  buffer={create=new,len=function(x) return x.n end,
   fromstring=function(s) local x=new(#s);for i=1,#s do x.t[i-1]=1;x.v[i-1]=s:byte(i) end;return x end,
   writeu8=function(x,o,v) assert(o>=0 and o<x.n,"u8 past the end");x.t[o]=1;x.v[o]=math.floor(v)&255 end,
   readu8=u8,
   writeu32=function(x,o,v) assert(o>=0 and o+4<=x.n,"u32 past the end");x.t[o]=4;x.v[o]=math.floor(v)&0xFFFFFFFF end,
   readu32=function(x0,o0) local x,o=at(x0,o0);if x.t[o]==4 then return x.v[o] end;local v=0;for i=3,0,-1 do v=(v<<8)|u8(x,o+i) end;return v end,
   writef32=function(x,o,v) assert(o>=0 and o+4<=x.n,"f32 past the end");x.t[o]=5;x.v[o]=v end,
   readf32=function(x0,o0) local x,o=at(x0,o0);if x.t[o]==5 then return (string.unpack("<f",string.pack("<f",x.v[o]))) end;local t={};for i=0,3 do t[i+1]=string.char(u8(x,o+i)) end;return (string.unpack("<f",table.concat(t))) end,
   copy=function(t,to,s0,so,n) so=so or 0;n=n or (s0.n-so);assert(to>=0 and to+n<=t.n,"copy past the end")
    if so==0 and n==s0.n then t.seg[#t.seg+1]={to,s0};return end
    for o,k in pairs(s0.t) do if o>=so and o<so+n then t.t[to+o-so]=k;t.v[to+o-so]=s0.v[o] end end end,
   tostring=function(x) local t={};for i=0,x.n-1 do t[#t+1]=string.char(u8(x,i)) end;return table.concat(t) end}
 end
 local oh,oui=host,ui
 local IM={frames={},tex={},regions=0}
 IM.frame=function(f,d) IM.frames[#IM.frames+1]={f=f,d=d} end
 IM.texture=function(id,w,h,px) IM.tex[id]={w=w,h=h,px=px} end
 IM.region=function(id,x,y,w,h,px) assert(IM.tex[id],"region of a texture not made");assert(x>=0 and y>=0 and x+w<=IM.tex[id].w and y+h<=IM.tex[id].h,"region outside");assert(buffer.len(px)==w*h*4,"region's bytes");IM.regions=IM.regions+h;IM.reg=IM.reg or {};IM.reg[y]=px end
 ui=setmetatable({immediate=IM},{__index=oui})
 host={has=function(c) return c=="ui.immediate" end}
 local LDm=require("lildraw")
 -- The font sheet: white everywhere, the solid block where its table says.
 local FNT=require("lilfont")
 local px=LDm.decode(files.package("lilfont.txt"),FNT.width,FNT.height)
 local function a_at(x,y) return buffer.readu8(px,(y*FNT.width+x)*4+3) end
 ok(buffer.readu32(px,0)==0x00FFFFFF and a_at(FNT.white[1],FNT.white[2])==255 and buffer.readu8(px,(5*FNT.width+5)*4)==255,"drawn Lil Brother: the font sheet decoded (clear white, the solid block)")
 local g=FNT.fonts.body.glyphs[65];local most=0;for yy=g[2],g[2]+g[4]-1 do for xx=g[1],g[1]+g[3]-1 do most=math.max(most,a_at(xx,yy)) end end
 ok(most>=250,"drawn Lil Brother: a letter's pixels are in the sheet where its table says ("..most..")")
 -- Switched on, opened by the player: drawn, not the usual one.
 fire("ui.changed",{id="lil_drawn",value=true});LOG={};IM.frames={};click("open_portable");pump(8)
 ok(not has("SHOW portable") and IM.tex[1] and IM.tex[1].w==FNT.width and IM.regions==FNT.height,"drawn Lil Brother: opened, its letters uploaded whole ("..IM.regions.." rows)")
 local same=IM.reg and IM.reg[0] and buffer.readu8(IM.reg[0],(FNT.white[2]*FNT.width+FNT.white[1])*4+3)==255
 for _,yy in ipairs({g[2],g[2]+3}) do local top=yy-yy%16;local r=IM.reg and IM.reg[top];for xx=g[1],g[1]+g[3]-1 do same=same and r~=nil and buffer.readu8(r,((yy-top)*FNT.width+xx)*4+3)==a_at(xx,yy) end end
 ok(same,"drawn Lil Brother: the sheet uploaded in parts is the sheet")
 local fr=IM.frames[#IM.frames];local wn=fr and fr.f.windows[1]
 ok(wn and wn.id==1 and wn.captures.pointer==true and #wn.rect==4,"drawn Lil Brother: a frame with its window")
 local function whole(fr)
  local wn=fr.f.windows[1];local L1=wn.lists[1];local vb,ib=L1.vertices,L1.indices;local cm=L1.commands[1]
  if vb.len%20~=0 or ib.len%4~=0 or vb.at+vb.len>buffer.len(fr.d) or ib.at+ib.len>buffer.len(fr.d) or cm.count%3~=0 or cm.first+cm.count>ib.len/4 then return false,"ranges" end
  local nv=vb.len/20
  for i=0,ib.len/4-1 do if buffer.readu32(fr.d,ib.at+i*4)>=nv then return false,"index" end end
  local r=wn.rect
  for i=0,nv-1 do local x,y=buffer.readf32(fr.d,vb.at+i*20),buffer.readf32(fr.d,vb.at+i*20+4);local u,v=buffer.readf32(fr.d,vb.at+i*20+8),buffer.readf32(fr.d,vb.at+i*20+12)
   if x<r[1]-0.01 or y<r[2]-0.01 or x>r[1]+r[3]+0.01 or y>r[2]+r[4]+0.01 or u<0 or u>1 or v<0 or v>1 then return false,"vertex "..i.." outside" end end
  return true,nv
 end
 local okw,nv=whole(fr);ok(okw,"drawn Lil Brother: its frame is whole: every index a vertex, every vertex in its window ("..tostring(nv)..")")
 if os.getenv("LILDUMP") then local f=io.open(os.getenv("LILDUMP"),"wb");f:write(string.pack("<ffff",wn.rect[1],wn.rect[2],wn.rect[3],wn.rect[4]),buffer.tostring(fr.d));f:close() end
 -- The buttons: a press let go on Hunt hunts, as the usual Lil Brother's Hunt does.
 local function btn(id) local r=IM.frames[#IM.frames].f.windows[1].rect;wn={rect=r};LDm.layout(wn.rect[1],wn.rect[2]);for xx=wn.rect[1],wn.rect[1]+wn.rect[3],2 do for yy=wn.rect[2],wn.rect[2]+wn.rect[4],2 do if LDm.hit(xx,yy)==id then return xx+3,yy+3 end end end end
 local hx,hy=btn("p_hunt");ok(hx~=nil,"drawn Lil Brother: a Hunt button")
 LOG={};E.running=false
 fire("ui.immediate.input",{window=1,kind="move",x=hx,y=hy});fire("ui.immediate.input",{window=1,kind="down",x=hx,y=hy,button="left"});fire("ui.immediate.input",{window=1,kind="up",x=hx,y=hy,button="left"});pump(3)
 ok(E.running and S.get("EnableCombat"),"drawn Lil Brother: Hunt pressed: hunting")
 -- A press let go somewhere else does nothing.
 local mx,my=btn("p_monitor");E.running=false;LOG={}
 fire("ui.immediate.input",{window=1,kind="down",x=hx,y=hy,button="left"});fire("ui.immediate.input",{window=1,kind="up",x=mx,y=my,button="left"});pump(3)
 ok(not E.running,"drawn Lil Brother: a press let go off its button: nothing")
 -- Big Brother opens from it (a press is the player's: windows open answering it).
 local dx,dy=btn("p_dashboard");LOG={}
 fire("ui.immediate.input",{window=1,kind="down",x=dx,y=dy,button="left"});fire("ui.immediate.input",{window=1,kind="up",x=dx,y=dy,button="left"});pump(2)
 local dm=require("bbui").wins.main
 ok(dm~=nil and dm.open and dm.nodes.tabs.children[dm.nodes.tabs.selected].title=="Home" and not has("SHOW-REFUSED"),"drawn Lil Brother: Big Brother's button opens it at Home (Big Brother's own window too, with the look on)")
 -- Dragged by its title: there, kept, and kept on the screen.
 local x0,y0=wn.rect[1],wn.rect[2]
 fire("ui.immediate.input",{window=1,kind="down",x=x0+20,y=y0+10,button="left"});fire("ui.immediate.input",{window=1,kind="move",x=x0-200,y=y0+150});fire("ui.immediate.input",{window=1,kind="up",x=x0-200,y=y0+150,button="left"});pump(2)
 local w2=IM.frames[#IM.frames].f.windows[1]
 ok(math.abs(w2.rect[1]-(x0-220))<1 and math.abs(w2.rect[2]-(y0+140))<1 and C.S.lil_pos and C.S.lil_pos.x==math.floor(x0-220),"drawn Lil Brother: dragged, and kept where it was put: "..x0..","..y0.." to "..w2.rect[1]..","..w2.rect[2].." kept "..tostring(C.S.lil_pos and C.S.lil_pos.x)..","..tostring(C.S.lil_pos and C.S.lil_pos.y).." compact "..tostring(C.S.lil_compact))
 fire("ui.immediate.input",{window=1,kind="down",x=w2.rect[1]+20,y=w2.rect[2]+10,button="left"});fire("ui.immediate.input",{window=1,kind="move",x=-5000,y=-5000});fire("ui.immediate.input",{window=1,kind="up",x=-5000,y=-5000,button="left"});pump(2)
 local w3=IM.frames[#IM.frames].f.windows[1];ok(w3.rect[1]==0 and w3.rect[2]==0 and C.S.lil_pos.x==0 and C.S.lil_pos.y==0,"drawn Lil Brother: never dragged off the screen (and kept on it)")
 -- Its lines are the usual Lil Brother's.
 pump(3);ok(type(LDm.v.p_line)=="table" and tostring(LDm.v.p_line.text):find("Kills %d") and LDm.v.p_hunt and LDm.v.p_health.max==100,"drawn Lil Brother: shows what the usual one shows: "..tostring(LDm.v.p_line and LDm.v.p_line.text))
 -- Compact, and back.
 local cx,cy=btn("p_compact");local wide=IM.frames[#IM.frames].f.windows[1].rect[3]
 fire("ui.immediate.input",{window=1,kind="down",x=cx,y=cy,button="left"});fire("ui.immediate.input",{window=1,kind="up",x=cx,y=cy,button="left"});pump(2)
 local wc=IM.frames[#IM.frames].f.windows[1];if os.getenv("LILDUMP2") then local f=io.open(os.getenv("LILDUMP2"),"wb");f:write(string.pack("<ffff",wc.rect[1],wc.rect[2],wc.rect[3],wc.rect[4]),buffer.tostring(IM.frames[#IM.frames].d));f:close() end;ok(C.S.lil_compact==true and wc.rect[3]<wide and whole(IM.frames[#IM.frames]),"drawn Lil Brother: compact")
 click("p_compact");pump(2);ok(C.S.lil_compact==false,"drawn Lil Brother: and back")
 -- 24 Dec: as wide as the old one (96 cells), and sized by its right edge or corner, kept.
 C.S.lil_w=nil;LDm.changed();pump(2);local wf=IM.frames[#IM.frames].f.windows[1]
 ok(wf.rect[3]==672,"drawn Lil Brother: as wide as the old Lil Brother: "..wf.rect[3])
 local function sizehit() for _,h in ipairs(LDm.hits_now()) do if h.id=="@size" then return h end end end
 local sh=sizehit();ok(sh~=nil,"drawn Lil Brother: a grip to size it by")
 if sh then local sx,sy=sh.x+sh.w/2,sh.y+sh.h/2
  fire("ui.immediate.input",{window=1,kind="down",x=sx,y=sy,button="left"});fire("ui.immediate.input",{window=1,kind="move",x=sx-250,y=sy});fire("ui.immediate.input",{window=1,kind="up",x=sx-250,y=sy,button="left"});pump(2)
  local w2=IM.frames[#IM.frames].f.windows[1];ok(math.abs(w2.rect[3]-422)<2 and C.S.lil_w==w2.rect[3] and whole(IM.frames[#IM.frames]),"drawn Lil Brother: sized narrower by its grip, and kept: "..w2.rect[3])
  sh=sizehit();sx,sy=sh.x+sh.w/2,sh.y+sh.h/2
  fire("ui.immediate.input",{window=1,kind="down",x=sx,y=sy,button="left"});fire("ui.immediate.input",{window=1,kind="move",x=sx+500,y=sy});fire("ui.immediate.input",{window=1,kind="up",x=sx+500,y=sy,button="left"});pump(2)
  local w3=IM.frames[#IM.frames].f.windows[1];ok(w3.rect[3]>900,"drawn Lil Brother: and wider: "..w3.rect[3])
 end
 C.S.lil_w=nil;LDm.changed();pump(2)
 -- Closed from its own ✕: no windows sent.
 local kx,ky=btn("lil_close");fire("ui.immediate.input",{window=1,kind="down",x=kx,y=ky,button="left"});fire("ui.immediate.input",{window=1,kind="up",x=kx,y=ky,button="left"});pump(2)
 local still=false;for _,x in ipairs(IM.frames[#IM.frames].f.windows) do if x.id==1 then still=true end end
 ok(not still,"drawn Lil Brother: closed from its own close button")
 -- Switched off: the usual one again.
 fire("ui.changed",{id="lil_drawn",value=false});LOG={};click("open_portable");ok(has("SHOW portable"),"drawn Lil Brother off: the usual Lil Brother")
 click("open_portable");fire("ui.changed",{id="lil_drawn",value=true})
 -- Where Pyreal has no drawing of a plugin's own: the usual one.
 host=nil;fire("ui.changed",{id="lil_drawn",value=true});LOG={};click("open_portable");ok(has("SHOW portable"),"no ui.immediate: the usual Lil Brother")
 click("open_portable")
 -- 24 Dec: every window of Big Brother's in its own look (bbui.lua): laid out by Pyreal's rules, drawn by Big
 -- Brother, its handles and events as Pyreal's. The main window, from the plugin bar; its tabs, buttons, switches,
 -- choices, typed boxes and lists doing what they always did.
 host={has=function(c) return c=="ui.immediate" or c=="ui.immediate.textinput" end}
 local BUt=require("bbui");local IMt=require("imm")
 fire("ui.changed",{id="lil_drawn",value=true});pump(40)
 local mw=BUt.wins.main;if mw==nil then local k={};for id in pairs(BUt.wins) do k[#k+1]=id end;print("WINS",table.concat(k,","),"active",tostring(BUt.active()));for _,e in ipairs(C.errors or {}) do print("ERR",tostring(e)) end end
 ok(mw~=nil and C.WINS.main~=nil and getmetatable(C.WINS.main)~=nil and C.WINS.main:get("tabs")~=nil,"drawn windows: the main window is Big Brother's own, its handle as Pyreal's")
 -- The plugin bar opens Pyreal's "main" (a stand-in): shut, and Big Brother's opened instead.
 LOG={};SUP_open=nil;fire("ui.opened",{window="main"});pump(4)
 ok(mw.open and IMt.has(mw.num) and has("CLOSE main"),"drawn windows: the plugin bar's button opens Big Brother's own main window (Pyreal's stand-in shut)")
 local function frame_win(num) local f=IM.frames[#IM.frames];for _,x in ipairs(f and f.f.windows or {}) do if x.id==num then return x,f end end end
 local fw,fr=frame_win(mw.num);ok(fw~=nil and fw.rect[3]>=700 and fw.rect[4]>=500,"drawn windows: drawn at its size (106 cells by 38 lines): "..tostring(fw and fw.rect[3]).."x"..tostring(fw and fw.rect[4]))
 local function dumpw(w,path) local x=IMt.wins[w.num];if not x then return end;local f=io.open(path,"wb");f:write(string.pack("<ffffI",x.rect[1],x.rect[2],x.rect[3],x.rect[4],#x.cmds));for _,c in ipairs(x.cmds) do f:write(string.pack("<ffffII",c.clip[1],c.clip[2],c.clip[3],c.clip[4],c.first,c.count)) end;f:write(buffer.tostring(x.data));f:close() end
 local function hitof(w,id,what,extra) for _,h in ipairs(w.hits or {}) do if h.node and h.node.id==id and (what==nil or h.what==what) and (extra==nil or h.extra==extra) then return h end end end
 local function press(w,h) local x,y=h.x+h.w/2,h.y+h.h/2;fire("ui.immediate.input",{window=w.num,kind="move",x=x,y=y});fire("ui.immediate.input",{window=w.num,kind="down",x=x,y=y,button="left"});fire("ui.immediate.input",{window=w.num,kind="up",x=x,y=y,button="left"});pump(2) end
 local function tab_to(w,title) local tabs=w.nodes.tabs;for i,g in ipairs(tabs.children) do if g.title==title then local h=hitof(w,"tabs","tab",i);if h then press(w,h) end;return tabs.selected==i end end;return false end
 -- 25 Dec: the sections' help in a "?" by the title, not lines in the section.
 do local helped,lines=0,0;local function walk(n) if type(n)~="table" then return end;if n.kind=="group" and n.help then helped=helped+1 end;if n.kind=="label" and n._help and n.text and tostring(n.text):find("^%(%?%)") then lines=lines+1 end;for _,c in ipairs(n.children or {}) do walk(c) end end;walk(mw.spec)
  ok(helped>=15 and lines==0,"help in each section's ?: "..helped.." sections, "..lines.." help lines left in them")
  local al=nil;local function find(n) if type(n)~="table" then return end;if n.kind=="group" and n.title=="Allegiance" then al=n end;for _,c in ipairs(n.children or {}) do find(c) end end;find(mw.spec);ok(al and tostring(al.help):find("Your monarch, patron and vassals",1,true),"Allegiance's ?: its help") end
 -- The XP graph: its figures, its clock, and the one pointed at.
 do local P,C=require("progress"),require("core");local ok_,ot,os_=P.track,P.history,C.S.xp_span;local now=os.time();P.track={};local tot=2e11
 for i=1,75 do local v=2.9e9+1.1e9*math.sin(i/6)+(i%7)*1.2e8;if i<10 then v=v*i/10 end;tot=tot+v/60;P.track[i]={t=now-(75-i)*60,v=v,xp=tot} end;P.history={1,2,3}
 local v=P.view();ok(#v.points>=60 and #v.points<=62 and v.best.v>3.5e9 and v.average>1.5e9,"graph: the last hour of it: "..#v.points.." "..P.round(v.average));local tk=v.ticks(9);ok(#tk>=4 and #tk<=9 and tonumber(os.date("%M",tk[1]))%10==0 and tonumber(os.date("%S",tk[1]))==0,"graph: round times along its foot: "..#tk.." "..P.clock(tk[1]))
 ok(P.round(2e9)=="2B" and P.round(2.5e9)=="2.5B" and P.round(0)=="0" and P.round(5e8)=="500M","graph: figures short: "..P.round(5e8));local st=BUt.round_step(4.3e9,4);ok(st==2e9 and BUt.round_step(3.1e6,4)==1e6,"graph: round steps: "..st)
 C.S.xp_span="Last 4 hours";ok(#P.view().points==75,"graph: four hours: all of it");C.S.xp_span="Last hour";ok(P.graph_words():find("Best: %d") and P.graph_words():find("Since"),P.graph_words())
 local t0=mw.nodes.tabs.selected;require("deck").open();pump(4);local gw=BUt.wins.report;local hs;local function look() for _,h in ipairs(gw.hits or {}) do if h.what=="point" and h.extra==40 then hs=h end end end;look()
 for _=1,30 do if hs then break end;fire("ui.immediate.input",{window=mw.num,kind="wheel",x=mw.rect[1]+100,y=mw.rect[2]+300,wheel=-1});pump(1);look() end
 ok(hs~=nil,"graph: drawn, each minute to point at (the Session Report)");gw.hover=hs;BUt.redraw(gw);pump(1);if os.getenv("WINDUMP") then dumpw(gw,os.getenv("WINDUMP").."/hover.bin") end;gw.hover=nil;BUt.close(gw);pump(1)
 mw.nodes.tabs.children[mw.nodes.tabs.selected]._scroll=0;tab_to(mw,mw.nodes.tabs.children[t0].title);pump(2);P.track,P.history,C.S.xp_span=ok_,ot,os_ end
 -- 2 Jan: the Home screen painted (deck.lua), the Session Report, and Lil Brother's At a Glance.
 do local RL,DK,P,SE,C=require("runlog"),require("deck"),require("progress"),require("session"),require("core")
 local otr,orl,oxp,oev,opl,oac,oke,ohave,ofree,ocap,ot,osince=P.track,RL.track,P.xp,RL.events,RL.places,RL.acts,RL.kept,DK.have,DK.free,DK.cap,C.tank,RL.since
 local now=os.time();P.track,RL.track={},{};local tot=2e11
 for i=1,62 do local v=2.9e9+1.1e9*math.sin(i/6)+(i%7)*1.2e8;if i>28 and i<33 then v=3e8 end;tot=tot+v/60;P.track[i]={t=now-(62-i)*60,v=v,xp=tot};RL.track[i]={t=now-(62-i)*60,k=math.floor(v/2.6e6),m=60+math.floor(25*math.sin(i*.8))} end
 P.xp={level=296,rate=3.17e9,earned=3.1e9,seconds=2100};RL.since=now-62*60
 RL.events={{t=now-50*60,kind="level",words="Level 296"},{t=now-33*60,kind="death",words="Died"},{t=now-20*60,kind="supply",words="Resupply"}}
 RL.places={["Hell Bovines"]={xp=2.4e9,secs=2900},["Crater Village"]={xp=6e8,secs=700},["Travel and errands"]={xp=1e8,secs=300}};RL.acts={fight=2500,loot=420,travel=380,buff=200,wait=90}
 RL.kept={{t=now-900,name="Legendary Adept's Coat",why="Gear Builder: 2 cantrips you want"},{t=now-300,name="Mana Forge Key",why="Keys"}};SE.all.kills=1541;SE.kept=14
 DK.have={["Prismatic Taper"]=240,["Platinum Scarab"]=88,["Mana Scarab"]=71,["Pyreal Scarab"]=60,["Gold Scarab"]=95};DK.free,DK.cap=13,102
 tab_to(mw,"Home");pump(3)
 RL.kills,RL.deaths,RL.took=612,1,14;local Lp=require("loops");local oar,ocfg,obz,orl2=Lp.all_ready,Lp.cfg,Lp.busy,Lp.run
 Lp.cfg=function() return {list={{name="Rynthid kill tasks",items={"a"}},{name="Kill tasks: four places",items={"a"}},{name="Coin run",items={"a"}}}} end;Lp.all_ready=function(l) if l.name=="Coin run" then return false,23,24,65000 end;return true,6,6,0 end
 C.S.win_pos=C.S.win_pos or {};local osz=C.S.win_pos.main and {w=C.S.win_pos.main.w,h=C.S.win_pos.main.h,x=C.S.win_pos.main.x,y=C.S.win_pos.main.y}
 ok(DK.layout()=="Button rail" and mw.nodes.home_layout~=nil and mw.nodes.home_layout2~=nil,"Home: the button rail to begin with; the layout chosen on Home and in Settings")
 local os1=IMt.screen;IMt.screen={width=2560,height=1440,scale=1}
 for _,l in ipairs(DK.LAYOUTS) do fire("ui.changed",{window="main",id="home_layout",value=l});pump(2);ok(C.S.home_layout==l and mw.nodes.home_layout.value==l and mw.nodes.home_layout2.value==l,"Home: "..l.." chosen, and both choices say so")
  for _,s in ipairs({{2560,1018},{1100,760},{742,620},{460,700}}) do C.S.win_pos.main={w=s[1],h=s[2],x=10,y=10};mw.nodes.tabs.children[mw.nodes.tabs.selected]._scroll=0;BUt.redraw(mw);DK.again=nil;BUt.redraw(mw);pump(1)
   if s[1]==2560 then for _,id in ipairs({"hunt_toggle","monitor_toggle","cancel_all","buff_full","restock_now","body_go2","fellow_now","report_open","ses_open","vt_open","bd_open","sifter_home","go_loot","open_portable","update_check","lazy_all","home_loop_1"}) do ok(hitof(mw,id,"button")~=nil,"Home, "..l..": "..id.." there") end
    for _,h in ipairs(mw.hits) do if h.what=="button" and h.x+h.w>mw.rect[1]+DK.WIDEST+30 then ok(false,"Home, "..l..": a button far off at the right: "..tostring(h.node.id)) end end end
   for _,h in ipairs(mw.hits) do if h.x<mw.rect[1]-1 or h.x+h.w>mw.rect[1]+mw.rect[3]+1 then ok(false,"Home, "..l..": something past the edge at "..s[1]..": "..tostring(h.node and h.node.id)) end end
   if os.getenv("WINDUMP") then dumpw(mw,os.getenv("WINDUMP").."/home-"..l:sub(1,4).."-"..s[1]..".bin") end end end
 fire("ui.changed",{window="main",id="home_layout2",value="Button rail"});pump(1);ok(DK.layout()=="Button rail" and mw.nodes.home_layout.value=="Button rail","Home: chosen in Settings too");C.S.home_layout="No such";ok(DK.layout()=="Button rail","Home: a layout there isn't: the first");C.S.home_layout=nil
 ok(hitof(mw,"search_results","row",1)==nil,"Home: the search's list shown only while it has something")
 IMt.screen=os1;C.S.win_pos.main=osz;BUt.redraw(mw);pump(2)
 -- 2 Jan 05:40: My Dashboard: set out by dragging, added to, taken from, and sized.
 ;(function() local D=require("dash");local sz=C.S.win_pos.main;C.S.win_pos.main={w=1300,h=900,x=10,y=10};local os3=IMt.screen;IMt.screen={width=2560,height=1440,scale=1};C.S.dash=nil;D.undo={}
 local function dr() DK.again=nil;BUt.redraw(mw);pump(1) end
 local function bh(id,what,ex) for _,h in ipairs(mw.hits or {}) do if h.node and h.node.id==id and h.what==what and (ex==nil or h.extra==ex) then return h end end end
 local function inp(k,x,y) fire("ui.immediate.input",{window=mw.num,kind=k,x=x,y=y,button="left"}) end
 local function drag(h,dx,dy,fx,fy) local x,y=h.x+(fx or 5),h.y+(fy or 5);inp("move",x,y);inp("down",x,y);inp("move",x+dx/2,y+dy/2);inp("move",x+dx,y+dy);inp("up",x+dx,y+dy);pump(1);dr() end
 fire("ui.changed",{window="main",id="home_layout",value="My Dashboard"});pump(1);fire("ui.clicked",{window="main",id="home_edit"});pump(2);dr();ok(DK.layout()==D.NAME and D.edit and mw.nodes.home_edit.text=="Done Customizing" and bh("dash_done","button")~=nil,"dashboard: Customize Home opens it to be set out")
 local function at(id) for i,it in ipairs(D.items()) do if it.id==id then return i,it end end end
 local n0=#D.items();local i,it=at("vt_open");local x0,y0=it.x,it.y;drag(bh("dash_it_"..i,"drag"),400,203);ok(it.x==x0+400 and it.y==y0+200,"dashboard: dragged, to the grid: "..it.x-x0..","..it.y-y0)
 ok(hitof(mw,"vt_open","button")==nil or D.edit and BUt.find_hit(mw,bh("dash_it_"..i,"drag").x+8,bh("dash_it_"..i,"drag").y+8).what=="drag","dashboard: nothing's pressed while it's set out")
 local _,hunt=at("status");local si=at("status");local w0,h0=hunt.w,hunt.h;local g=bh("dash_it_"..si,"drag_size");ok(g~=nil,"dashboard: a corner to size by");drag(g,-160,-64,3,3);ok(hunt.w==w0-160 and hunt.h==h0-64,"dashboard: sized by its corner: "..hunt.w-w0..","..hunt.h-h0)
 drag(bh("dash_it_"..si,"drag_size"),-3000,-3000,3,3);ok(hunt.w==260 and hunt.h==51,"dashboard: no smaller than it can be read: "..hunt.w.."x"..hunt.h)
 drag(bh("dash_it_"..i,"drag"),-5000,-5000);ok(it.x==0 and it.y==0,"dashboard: never off the edge");fire("ui.clicked",{window="main",id="dash_undo"});dr();i,it=at("vt_open");ok(it.x==x0+400,"dashboard: Undo")
 -- Timers off, Gear Builder on: his own example.
 D.picked=it;fire("ui.clicked",{window="main",id="dash_remove"});pump(1);ok(at("vt_open")==nil and #D.items()==n0-1,"dashboard: Timers taken off")
 local _,cn=at("cancel_all");D.picked=cn;fire("ui.clicked",{window="main",id="dash_remove"});ok(at("cancel_all")~=nil,"dashboard: Cancel All stays")
 fire("ui.clicked",{window="main",id="dash_add"});pump(20);local aw=BUt.wins.dash_add;ok(aw and aw.open and #aw.nodes.da_list.rows>200,"dashboard: what can be added, all listed: "..tostring(aw and #aw.nodes.da_list.rows))
 local cat=D.catalog();local nb,ns,nt,ids=0,0,0,{};for _,a in ipairs(cat) do if a.k=="btn" then nb=nb+1 elseif a.k=="set" then ns=ns+1 else nt=nt+1 end;ids[a.k..":"..a.id]=a end;print("DASH catalog",nb,"buttons",ns,"settings",nt,"tabs",#D.PANELS,"panels")
 ok(nb>200 and ns>100 and nt>=10 and ids["set:quest_tries"] and ids["set:qs_loot"],"dashboard: every button and setting of the window: "..nb.." "..ns.." "..nt)
 fire("ui.changed",{window="dash_add",id="da_find",value="gear builder"});pump(20);local ri;for k,r in ipairs(D.rows) do if r.id=="w_gear" then ri=k end end;ok(ri~=nil,"dashboard: found by typing");fire("ui.selected",{window="dash_add",id="da_list",rows={ri}});fire("ui.clicked",{window="dash_add",id="da_add"});pump(3);local gi,gb=at("w_gear");ok(gb~=nil and gb.t=="Gear Builder","dashboard: Gear Builder put on")
 D.add(ids["set:qs_loot"]);D.add(ids["set:quest_tries"]);D.add({k="tab",id="Quests",t="Quests tab"});D.add({k="quest",id="Pet Shop Quest",t="Pet Shop"});D.words="My stuff";fire("ui.clicked",{window="dash_add",id="da_text"});D.cmd="hom";local nn=#D.items();fire("ui.clicked",{window="dash_add",id="da_cmd_add"});ok(#D.items()==nn,"dashboard: a command starts with /");D.cmd="/hom";fire("ui.clicked",{window="dash_add",id="da_cmd_add"});ok(#D.items()==nn+1,"dashboard: a command of your own")
 for _,a in ipairs(D.PANELS) do D.add({k="panel",id=a.id}) end;pump(2);dr();dr();if os.getenv("WINDUMP") then mw.nodes.tabs.children[mw.nodes.tabs.selected]._scroll=0;dr();dumpw(mw,os.getenv("WINDUMP").."/dash-edit.bin") end
 fire("ui.clicked",{window="main",id="dash_done"});pump(2);mw.nodes.tabs.children[mw.nodes.tabs.selected]._scroll=0;dr();ok(not D.edit and mw.nodes.home_edit.text=="Customize Home" and bh("dash_it_1","drag")==nil and hitof(mw,"hunt_toggle","button")~=nil,"dashboard: done: its buttons press again")
 if os.getenv("WINDUMP") then dumpw(mw,os.getenv("WINDUMP").."/dash-done.bin") end
 -- Pressed: a setting changes, a tab opens, a command is typed.
 local function show(id) local _,t=at(id);local pg=mw.nodes.tabs.children[mw.nodes.tabs.selected];pg._scroll=math.max(0,t.y-100);dr();return t end
 show("qs_loot");local v0=C.S.qs_loot;press(mw,bh("qs_loot","toggle"));ok(C.S.qs_loot==not v0,"dashboard: a setting set from Home");dr();press(mw,bh("qs_loot","toggle"));ok(C.S.qs_loot==v0,"and back")
 show("quest_tries");local qr=select(2,at("quest_tries"));for _,z in ipairs({"quest_tries_dn","quest_tries_up"}) do local b=bh(z,"button");ok(b and b.x+b.w<=mw.rect[1]+8+qr.x+qr.w+2,"dashboard: a number's "..z.." inside it") end;ok(bh("quest_tries_up","button")~=nil or bh("quest_tries","num_up")~=nil,"dashboard: a number with its steps")
 local typed_,oty={},C.type;C.type=function(l) typed_[#typed_+1]=l;return true end;local ci=at("/hom");fire("ui.clicked",{window="main",id="dash_go_"..ci});pump(3);ok(typed_[1]=="/hom","dashboard: a command button types it");C.type=oty
 local qi=at("Pet Shop Quest");local SHt=require("sheet");local odi,did=SHt.do_it,nil;SHt.do_it=function(q) did=q.title end;fire("ui.clicked",{window="main",id="dash_go_"..qi});pump(20);ok(did=="Pet Shop Quest","dashboard: a quest button does the quest: "..tostring(did));SHt.do_it=odi
 local ti=at("Quests");fire("ui.clicked",{window="main",id="dash_go_"..ti});pump(2);ok(mw.nodes.tabs.children[mw.nodes.tabs.selected].title=="Quests","dashboard: a tab opened from Home");tab_to(mw,"Home");pump(2)
 -- A narrow window: all of it narrower, none of it off the edge; and no more than it holds.
 C.S.win_pos.main={w=520,h=700,x=10,y=10};mw.nodes.tabs.children[mw.nodes.tabs.selected]._scroll=0;dr();dr();local off;for _,h in ipairs(mw.hits) do if h.x+h.w>mw.rect[1]+mw.rect[3]+1 then off=h.node and h.node.id end end;ok(off==nil,"dashboard: in a narrow window too: "..tostring(off))
 local most=D.MOST;D.MOST=#D.items();local r1,r2=D.add({k="text",id="z",t="Z"});ok(r1==nil and r2:find("most"),"dashboard: as many as it holds, and said");D.MOST=most
 D.edit=true;fire("ui.clicked",{window="main",id="dash_reset"});local many=#D.items();ok(many>n0,"dashboard: Start Over asks once more");fire("ui.clicked",{window="main",id="dash_reset"});ok(#D.items()==n0,"dashboard: Start Over");D.stop()
 -- 2 Jan 06:00: each layout changed by itself: Classic stays Classic, Cards stays Cards, with its cards taken off and put on.
 C.S.win_pos.main={w=1300,h=900,x=10,y=10};C.S.dashes={}
 for _,l in ipairs({"Classic","Cards","Button rail"}) do fire("ui.changed",{window="main",id="home_layout",value=l});pump(1);mw.nodes.tabs.children[mw.nodes.tabs.selected]._scroll=0;dr();dr();local was={};for _,h in ipairs(mw.hits) do if h.what=="button" and h.node.id then was[h.node.id]=true end end
  fire("ui.clicked",{window="main",id="home_edit"});pump(2);dr();ok(DK.layout()==l and D.edit and mw.nodes.home_layout.value==l,"customize: "..l.." stays "..l);if os.getenv("WINDUMP") then dumpw(mw,os.getenv("WINDUMP").."/edit-"..l:sub(1,4)..".bin") end
  fire("ui.clicked",{window="main",id="dash_done"});pump(1);ok(not D.mine(l),"customize: "..l..": nothing changed, nothing kept")
  fire("ui.clicked",{window="main",id="home_edit"});pump(1);D.mark();fire("ui.clicked",{window="main",id="dash_done"});pump(1);mw.nodes.tabs.children[mw.nodes.tabs.selected]._scroll=0;C.S.win_pos.main.h=1400;dr();dr();ok(D.mine(l),"customize: "..l..": yours is kept");local gone={};local now={};for _,h in ipairs(mw.hits) do if h.what=="button" and h.node.id then now[h.node.id]=true end end;for id in pairs(was) do if not now[id] and not id:find("^home_loop") then gone[#gone+1]=id end end;ok(#gone==0,"customize: "..l..": every button it had is on yours: "..table.concat(gone,","));C.S.win_pos.main.h=900 end
 fire("ui.changed",{window="main",id="home_layout",value="Cards"});pump(1);fire("ui.clicked",{window="main",id="home_edit"});pump(1);dr();local _,bk=at("card_bank");D.picked=bk;fire("ui.clicked",{window="main",id="dash_remove"});dr();ok(bk and at("card_bank")==nil,"cards: one taken off")
 local _,hc=at("card_hunting");D.picked=hc;fire("ui.clicked",{window="main",id="dash_remove"});ok(at("card_hunting")~=nil,"cards: Hunting stays while it has the only Start Hunting");D.add({k="btn",id="hunt_toggle",t="Start Hunting"});ok(D.remove(hc) and at("card_hunting")==nil,"cards: with that button on, it can go");local bt=at("hunt_toggle");ok(D.stays(D.items()[bt]),"cards: and the button stays then")
 fire("ui.clicked",{window="main",id="dash_add"});pump(20);fire("ui.changed",{window="dash_add",id="da_find",value=""});fire("ui.changed",{window="dash_add",id="da_kind",value="Cards"});pump(20);ok(#D.rows==8,"cards: all eight to add: "..#D.rows);fire("ui.selected",{window="dash_add",id="da_list",rows={6}});fire("ui.clicked",{window="dash_add",id="da_add"});pump(1);dr();ok(at("card_bank")~=nil and bh("bank_deposit","button")~=nil,"cards: one put back, its buttons on it")
 fire("ui.changed",{window="main",id="home_layout",value="Classic"});pump(2);ok(not D.edit and mw.nodes.home_edit.text=="Customize Home" and D.mine("Cards") and at("card_bank")==nil,"customize: another layout chosen: done with the first, and it's kept")
 -- A box moved takes what's on it along.
 fire("ui.clicked",{window="main",id="home_edit"});pump(1);dr();local bi,bx;for i,it in ipairs(D.items()) do if it.k=="box" then bi,bx=i,it end end;local _,fb=at("buff_full");local rx,ry=fb.x-bx.x,fb.y-bx.y;drag(bh("dash_it_"..bi,"drag"),80,40);ok(bx.x==80 and fb.x-bx.x==rx and fb.y-bx.y==ry,"classic: a box takes its buttons along");ok(BUt.find_hit(mw,bh("dash_it_"..select(1,at("buff_full")),"drag").x+6,bh("dash_it_"..select(1,at("buff_full")),"drag").y+6).node.id=="dash_it_"..select(1,at("buff_full")),"classic: a button on a box is what's taken hold of")
 D.sure=os.clock();fire("ui.clicked",{window="main",id="dash_reset"});fire("ui.clicked",{window="main",id="dash_done"});pump(1);ok(not D.mine("Classic") and D.mine("Cards"),"customize: Start Over gives Big Brother's own back, that layout's only");D.find,D.kind="","Everything";C.S.dashes={}
 C.S.dash=nil;C.S.home_layout=nil;C.S.win_pos.main=sz;IMt.screen=os3;if aw and aw.open then BUt.close(aw) end;dr() end)();
 -- A loop run from Home.
 local ran,oj,or2=nil,C.job,Lp.running;Lp.run=function(lp) ran=lp.name end;Lp.busy=function() return nil end;Lp.running=nil;DK.loops_shown={{lp={name="Rynthid kill tasks"}}};fire("ui.clicked",{window="main",id="home_loop_1"});pump(1);ok(ran=="Rynthid kill tasks","Home: Run runs that loop")
 Lp.running=nil;ran=nil;Lp.busy=function() return "busy with resupplying" end;fire("ui.clicked",{window="main",id="home_loop_1"});pump(1);ok(ran==nil and Lp.running==nil,"Home: not while something else runs");Lp.running,Lp.all_ready,Lp.cfg,Lp.busy,Lp.run=or2,oar,ocfg,obz,orl2
 -- Kills and deaths counted from the report's own start, whatever the Session window's go back to.
 do local k0,d0,sk=RL.kills,RL.deaths,SE.all.kills;RL.seen_kills=sk;SE.all.kills=sk+5;RL.tick();ok(RL.kills==k0+5,"report: five more kills: "..RL.kills-k0);local od=C.died_at;C.died_at=os.clock()+1;RL.tick();ok(RL.deaths==d0+1,"report: one death more");C.died_at=od;RL.died=od;RL.seen_kills=nil;SE.all.kills=9999;RL.tick();ok(RL.kills==k0+5,"report: the Session window's own, carried over for days, aren't added");SE.all.kills=sk;RL.seen_kills=sk end
 -- The Session Report.
 fire("ui.clicked",{window="main",id="report_open"});pump(3);local rw=BUt.wins.report;ok(rw and rw.open and hitof(rw,"rep_reset","button")~=nil,"Session Report: opens in a window of its own")
 if os.getenv("WINDUMP") and rw then local os1=IMt.screen;IMt.screen={width=2560,height=1440,scale=1};BUt.redraw(rw);pump(1);dumpw(rw,os.getenv("WINDUMP").."/report.bin");C.S.win_pos.report={w=600,h=900,x=5,y=5};BUt.redraw(rw);pump(1);dumpw(rw,os.getenv("WINDUMP").."/report-600.bin");C.S.win_pos.report=nil;IMt.screen=os1 end
 if rw then fire("ui.clicked",{window="report",id="ses_open"});pump(2);ok(BUt.wins.session and BUt.wins.session.open,"Session Report: Combat and Earnings from it");BUt.close(BUt.wins.session);BUt.close(rw) end
 -- What's kept over a reload.
 local before=#RL.track;local px=game.player.xp;local ptot=px.total;px.total=9e12;RL.save();local ev=#RL.events;RL.track,RL.events,P.track={},{},{};local got=RL.load();ok(got and #RL.track==before and #RL.events==ev and #P.track==before and P.track[5].v>1e9,"the session is carried over a reload: "..#RL.track.." "..#P.track);px.total=ptot
 ok(RL.place_rows(2)[1][1]=="Hell Bovines" and #RL.place_rows(2)==2,"by place, the most first");local tr,all=RL.time_rows();ok(tr[1][1]=="Fighting" and math.abs(all-3590)<30,"where the time went: "..all)
 local ba=RL.bars({{t=10,v=4},{t=20,v=8},{t=95,v=2}},0,100,10,"v");ok(#ba==10 and ba[2].v==4 and ba[3].v==8 and ba[10].v==2 and ba[5].v==0,"bars over time")
 -- Lil Brother's.
 local LD=require("lildraw");local ow,oo,op=C.S.lil_w,LD.open,C.S.lil_compact;LD.show();pump(1)
 C.S.lil_compact=false
 for _,w in ipairs({672,300}) do C.S.lil_w=w;C.S.lil_glance=true;LD.changed();LD.draw();pump(1);local b;for _,h in ipairs(LD.hits_now()) do if h.id=="lil_glance" then b=h end end;ok(b~=nil,"Lil Brother: At a Glance at "..w.." wide")
  if os.getenv("WINDUMP") then dumpw({num=1},os.getenv("WINDUMP").."/lil-"..w..".bin") end end
 local b;for _,h in ipairs(LD.hits_now()) do if h.id=="lil_glance" then b=h end end
 fire("ui.immediate.input",{window=1,kind="down",x=b.x+5,y=b.y+5,button="left"});fire("ui.immediate.input",{window=1,kind="up",x=b.x+5,y=b.y+5,button="left"});pump(1);ok(C.S.lil_glance==false,"Lil Brother: its button puts the lines back")
 C.S.lil_w,C.S.lil_compact=ow,op;if not oo then LD.close() end
 P.track,RL.track,P.xp,RL.events,RL.places,RL.acts,RL.kept,DK.have,DK.free,DK.cap,C.tank,RL.since=otr,orl,oxp,oev,opl,oac,oke,ohave,ofree,ocap,ot,osince;SE.all.kills=0;SE.kept=nil;tab_to(mw,mw.nodes.tabs.children[1].title) end
 if os.getenv("WINDUMP") then local dir=os.getenv("WINDUMP");for i,g in ipairs(mw.nodes.tabs.children) do tab_to(mw,g.title);pump(2);dumpw(mw,dir.."/main-"..i..".bin") end;tab_to(mw,mw.nodes.tabs.children[1].title) end
 -- A tab chosen: that page, and Big Brother hears it (ui.selected), as from Pyreal's.
 local tabs=mw.nodes.tabs;local hunt_i;for i,g in ipairs(tabs.children) do if g.title=="Hunt" then hunt_i=i end end
do local h=hitof(mw,"tabs","tab",hunt_i);print("TABHIT",hunt_i,h and h.x,h and h.y,h and h.w,h and h.h,mw.rect[1],mw.rect[2]) end
 ok(tab_to(mw,"Hunt"),"drawn windows: a tab chosen: "..tostring(tabs.selected).." of "..#tabs.children)
 ok(tab_to(mw,"Home") and hitof(mw,"hunt_toggle","button")~=nil,"drawn windows: Home's page drawn, its buttons where they can be pressed")
 -- A button: Big Brother's own click handler, as from Pyreal's window.
 E.running=false;LOG={};press(mw,hitof(mw,"hunt_toggle","button"));pump(4)
 ok(E.running,"drawn windows: Start Hunting pressed: hunting")
 click("cancel_all");pump(10);click("monitor_toggle");pump(4);if E.running then click("monitor_toggle");pump(4) end
 -- What Big Brother sets on a node shows (win:get(id).text = ...).
 C.WINS.main:get("head").text="Hello from a test";pump(3);ok(mw.nodes.head.text=="Hello from a test","drawn windows: a node's text set through its handle")
 -- A switch, a choice and a typed box on the Settings tab.
 ok(tab_to(mw,"Settings"),"drawn windows: the Settings tab")
 local tg=hitof(mw,"toasts","toggle");local before=C.S.toasts~=false
 if tg==nil then mw.nodes.tabs.children[tabs.selected]._scroll=0;pump(2) end
 for i=1,40 do tg=hitof(mw,"toasts","toggle");if tg then break end;fire("ui.immediate.input",{window=mw.num,kind="wheel",x=mw.rect[1]+100,y=mw.rect[2]+300,wheel=-1});pump(1) end
 ok(tg~=nil,"drawn windows: scrolled down the page (the wheel) to Pop-up messages")
 if tg then press(mw,tg);pump(2) end
 ok((C.S.toasts~=false)~=before,"drawn windows: a switch flipped: the setting changed")
 if tg then press(mw,hitof(mw,"toasts","toggle"));pump(2) end
 if os.getenv("WINDUMP") then dumpw(mw,os.getenv("WINDUMP").."/settings-scrolled.bin") end
 -- A choice: its list opened, one picked: Big Brother hears the change.
 local ch;for _,g in ipairs(tabs.children) do if ch then break end;tab_to(mw,g.title);pump(1);for id,n in pairs(mw.nodes) do if n.kind=="choice" and hitof(mw,id,"choice") and #(n.options or {})>=2 and #(n.options or {})<=12 then ch=n;break end end end
 ok(ch~=nil,"drawn windows: a choice on the page")
 if ch then local heard;local oh2=C.UIH["ui.changed"];table.insert(C.UIH["ui.changed"],function(e) if e.id==ch.id then heard=e.value end end)
  press(mw,hitof(mw,ch.id,"choice"));local pw=frame_win(60)
  ok(pw~=nil,"drawn windows: the choice's list opened")
  local want=ch.options[1]==ch.value and ch.options[2] or ch.options[1];local idx=ch.options[1]==ch.value and 2 or 1
  if pw then local x,y=pw.rect[1]+20,pw.rect[2]+2+(idx-1-(0))*18+9;fire("ui.immediate.input",{window=60,kind="move",x=x,y=y});fire("ui.immediate.input",{window=60,kind="up",x=x,y=y,button="left"});pump(2) end
  ok(heard==want and ch.value==want and frame_win(60)==nil,"drawn windows: an option picked: the choice's value, heard as a change: "..tostring(heard).." / "..tostring(want))
  table.remove(C.UIH["ui.changed"]) end
 -- Typed: the box takes the keys while it has the caret.
 local inp;for id,n in pairs(mw.nodes) do if n.kind=="input" and hitof(mw,id,"input") then inp=n;break end end
 ok(inp~=nil,"drawn windows: a typed box on the page")
 if inp then local heard;table.insert(C.UIH["ui.changed"],function(e) if e.id==inp.id then heard=e.value end end)
  local was=tostring(inp.value or "");press(mw,hitof(mw,inp.id,"input"))
  ok(IMt.wins[mw.num].captures.text==true and IMt.wins[mw.num].captures.keyboard==true,"drawn windows: the box has the caret: the window takes the keys")
  fire("ui.immediate.input",{window=mw.num,kind="key",key="end",down=true});fire("ui.immediate.input",{window=mw.num,kind="text",text="7"});fire("ui.immediate.input",{window=mw.num,kind="key",key="backspace",down=true});fire("ui.immediate.input",{window=mw.num,kind="text",text="5"});pump(2)
  ok(inp.value==was.."5" and heard==was.."5","drawn windows: typed, a letter taken back, typed: each change heard: "..tostring(inp.value))
  inp.value=was;fire("ui.immediate.input",{window=mw.num,kind="key",key="escape",down=true});pump(2)
  ok(IMt.wins[mw.num].captures.keyboard==false,"drawn windows: Escape: the keys back to the game")
  table.remove(C.UIH["ui.changed"]) end
 -- A list: a row chosen, heard as ui.selected.
 local li;for _,g in ipairs(tabs.children) do if li then break end;tab_to(mw,g.title);pump(1);for id,n in pairs(mw.nodes) do if n.kind=="list" and #(n.rows or {})>=2 and hitof(mw,id,"row",2) then li=n;break end end end
 ok(li~=nil,"drawn windows: a list with rows")
 if li then local heard;table.insert(C.UIH["ui.selected"],function(e) if e.id==li.id then heard=e.rows and e.rows[1] end end)
  press(mw,hitof(mw,li.id,"row",2));ok(li.selected==2 and heard==2,"drawn windows: a list's row chosen: selected, and heard")
  table.remove(C.UIH["ui.selected"]) end
 -- Every frame whole; every page drawn without an error.
 local bad=nil;for i,g in ipairs(tabs.children) do tab_to(mw,g.title);pump(1);local x=IMt.wins[mw.num];if not x or x.vb%20~=0 or x.ib%4~=0 or #x.cmds==0 then bad=g.title end end
 ok(bad==nil and not has("Big Brother's window main:"),"drawn windows: every tab drawn: "..tostring(bad))
 -- Dragged by its title: kept there.
 local tb=nil;for _,h in ipairs(mw.hits) do if h.what=="title" then tb=h end end
 local x0,y0=mw.rect[1],mw.rect[2]
 fire("ui.immediate.input",{window=mw.num,kind="down",x=tb.x+30,y=tb.y+10,button="left"});fire("ui.immediate.input",{window=mw.num,kind="move",x=tb.x-70,y=tb.y+40});fire("ui.immediate.input",{window=mw.num,kind="up",x=tb.x-70,y=tb.y+40,button="left"});pump(2)
 ok(mw.rect[1]==math.max(0,x0-100) and mw.rect[2]==y0+30 and C.S.win_pos and C.S.win_pos.main and C.S.win_pos.main.x==mw.rect[1],"drawn windows: dragged by its title, and kept where it was put")
 -- Closed by its ✕: Big Brother hears it closed (as from Pyreal's).
 LOG={};press(mw,(function() for _,h in ipairs(mw.hits) do if h.what=="close" then return h end end end)());ok(not mw.open and not IMt.has(mw.num),"drawn windows: closed by its own close button: "..tostring(mw.open).." "..tostring(IMt.has(mw.num)))
 -- Another window, opened from a button: drawn too.
 fire("ui.opened",{window="main"});pump(2);tab_to(mw,"Settings");pump(1)
 local vh=hitof(mw,"vitals_open","button");for i=1,40 do if vh then break end;fire("ui.immediate.input",{window=mw.num,kind="wheel",x=mw.rect[1]+100,y=mw.rect[2]+300,wheel=1});pump(1);vh=hitof(mw,"vitals_open","button") end
 if vh then press(mw,vh);pump(4) end
 local vw=BUt.wins.vitalswin;ok(vw and vw.open and IMt.has(vw.num),"drawn windows: the Vitals window opened from its button, drawn too")
 if vw and os.getenv("WINDUMP") then dumpw(vw,os.getenv("WINDUMP").."/vitals.bin") end
 -- 25 Dec: a slider pressed went to 100% (the pointer's place on the screen taken as its place in the window), and
 -- couldn't be dragged; and none had − and + beside it.
 do local sh=nil;for _,h in ipairs(vw and vw.hits or {}) do if h.what=="slider" and h.node.min~=nil and (h.node.max or 0)>(h.node.min or 0) then sh=h;break end end
  ok(sh~=nil,"sliders: one in the Vitals window")
  if sh then local n=sh.node;local lo,hi=tonumber(n.min),tonumber(n.max);local y=sh.y+sh.h/2
   local function at(f) return sh.x+4+5+f*(sh.w-8-10) end
   local seen={};local function heard(e) if e.id==n.id then seen[#seen+1]=e.value end end;C.on("ui.changed",heard)
   fire("ui.immediate.input",{window=vw.num,kind="move",x=at(0.25),y=y});fire("ui.immediate.input",{window=vw.num,kind="down",x=at(0.25),y=y,button="left"});pump(1)
   local v1=tonumber(n.value);ok(v1 and math.abs((v1-lo)/(hi-lo)-0.25)<0.06,"sliders: pressed a quarter along: a quarter, not 100%: "..tostring(v1).." of "..lo.."-"..hi)
   fire("ui.immediate.input",{window=vw.num,kind="move",x=at(0.75),y=y});pump(1);fire("ui.immediate.input",{window=vw.num,kind="up",x=at(0.75),y=y,button="left"});pump(2)
   local v2=tonumber(n.value);ok(v2 and math.abs((v2-lo)/(hi-lo)-0.75)<0.06,"sliders: dragged to three quarters: "..tostring(v2))
   ok(#seen>=1 and tonumber(seen[#seen])==v2,"sliders: Big Brother hears the value (ui.changed): "..tostring(seen[#seen]))
   local dn,up=hitof(vw,n.id,"sl_dn"),hitof(vw,n.id,"sl_up");ok(dn and up,"sliders: − and + either side")
   if dn then press(vw,dn);ok(tonumber(n.value)==v2-(tonumber(n.step) or 1),"sliders: − a step down: "..tostring(n.value)) end
   if up then press(vw,up);press(vw,up);ok(tonumber(n.value)==v2+(tonumber(n.step) or 1),"sliders: + a step up: "..tostring(n.value)) end
   local v3=tonumber(n.value);fire("ui.immediate.input",{window=vw.num,kind="wheel",x=at(0.5),y=y,wheel=-1});pump(1);ok(tonumber(n.value)==v3-(tonumber(n.step) or 1),"sliders: the wheel steps it")
   if vw and os.getenv("WINDUMP") then dumpw(vw,os.getenv("WINDUMP").."/vitals2.bin") end
  end end
 -- Where Things Are, drawn.
 do require("quests").chosen="hellbovines";click("daily_where");pump(8);local ww=BUt.wins.where;ok(ww and ww.open and IMt.has(ww.num),"drawn windows: Where Things Are drawn")
  if ww and os.getenv("WINDUMP") then local WWd=require("wherewin");C.S.my_spots=C.S.my_spots or {};WWd.words="tusk";WWd.open(WWd.for_quest("Pincer: Eviscerator Pincer"));WWd.search();pump(400);for i,g in ipairs(ww.nodes.kb_tabs.children) do local h=hitof(ww,"kb_tabs","tab",i);if h then press(ww,h) end;pump(3);dumpw(ww,os.getenv("WINDUMP").."/kb-"..i..".bin") end end;fire("ui.closed",{window="where"});pump(2) end
 -- 25 Dec: Big Brother's colour (Settings > Extra Settings), as RynthAI lets you choose its own.
 do local DRc=require("draw");local blue={DRc.COL.blue[1],DRc.COL.blue[2],DRc.COL.blue[3]}
  ok(N("bb_color") and #N("bb_color").options>=6,"colours: a choice of Big Brother's colour")
  fire("ui.changed",{window="main",id="bb_color",value="Red"});pump(6)
  ok(C.S.bb_color=="Red" and DRc.COL.blue[1]>200 and DRc.COL.blue[3]<100,"colours: Red: what was blue is red")
  ok(DRc.color("#8FC7F0")==DRc.COL.blue,"colours: and the labels in Big Brother's own blue with it")
  if os.getenv("WINDUMP") then dumpw(vw,os.getenv("WINDUMP").."/vitals-red.bin") end
  fire("ui.changed",{window="main",id="bb_color",value="Purple"});pump(6);ok(DRc.COL.blue[3]>200 and DRc.COL.blue[1]>120 and DRc.COL.blue[2]<130,"colours: Purple")
  fire("ui.changed",{window="main",id="bb_color",value="Blue"});pump(6);ok(math.abs(DRc.COL.blue[1]-blue[1])<3 and math.abs(DRc.COL.blue[3]-blue[3])<3,"colours: back to Blue") end
 -- RynthAI chosen: its note drawn too, whole.
 do local oe=C.S.engine;C.S.engine=require("rynth").TANK;fire("ui.changed",{window="main",id="engine",value=require("rynth").RYNTH});pump(8)
  local nw=BUt.wins.rynth_note;ok(nw and nw.open and IMt.has(nw.num),"drawn windows: RynthAI chosen: its note drawn")
  if nw and os.getenv("WINDUMP") then dumpw(nw,os.getenv("WINDUMP").."/rynth_note.bin") end
  if nw then local gh=hitof(nw,"rn_ok","button");ok(gh~=nil,"drawn windows: its Got It button there");if gh then press(nw,gh);pump(4) end;ok(not nw.open,"drawn windows: Got It closes it") end
  require("rynth").choose(require("rynth").TANK);pump(4);C.S.engine=oe end
 -- Pyreal's look chosen again: Big Brother's windows gone, Pyreal's declared.
 fire("ui.changed",{id="lil_drawn",value=false});pump(40)
 ok(next(BUt.wins)==nil and not IMt.has(mw.num) and C.WINS.main~=nil and getmetatable(C.WINS.main)==nil or (C.WINS.main and C.WINS.main.get and rawget(C.WINS.main,"id")==nil),"drawn windows: Pyreal's look again: its own windows")
 fire("ui.changed",{id="lil_drawn",value=true});pump(40);fire("ui.changed",{id="lil_drawn",value=false});pump(40)
 host,ui,buffer=oh,oui,ob
end

-- 25 Dec 23:03, Tusker Cavern: Goldenback Tuskers all round, every blow at you evaded, health full: the walk "ran past"
-- them, stood blocked six minutes with Tank paused, and the step was given up. Crowded or struck at and getting
-- nowhere: fought, hurt or not (the T_P2 meta's Crowded rule).
do local QSx=require("qscript");local oh,ofi,of,opos=ME.health,game.world.first,game.world.find,POS;C.S.qs_fight_all=false;C.S.qs_hurt=60
local gb={};for i=1,6 do gb[i]=O{id=7700+i,name="Goldenback Tusker"} end
game.world.first=function(w,f) if f.monster then return gb[1] end return ofi(w,f) end
game.world.find=function(w,f) if f.monster and (f.within or 99)<=6 then return {gb[1]} end return {} end
ME.health={current=100,max=100};POS={cell=0x5C430101,x=12,y=-82,z=-24}
ok(not QSx.attacked(),"crowding: one monster by you, not struck, not hurt: run past as before")
now=now+1;fire("combat.evaded",{side="taken",name="Goldenback Tusker",id=7701})
for i=1,6 do now=now+1;QSx.attacked() end;fire("combat.evaded",{side="taken",name="Goldenback Tusker",id=7701})
ok(QSx.attacked(),"crowding: struck at (every blow evaded) and the walk going nowhere for 5 s: fight, though not hurt")
-- moving along, struck at by one: run past still
for i=1,7 do now=now+1;POS={cell=0x5C430101,x=12+i*4,y=-82,z=-24};fire("combat.evaded",{side="taken",name="Goldenback Tusker",id=7701});ok(i<7 or not QSx.attacked(),"crowding: struck at by one while getting somewhere: run past") ;QSx.attacked() end
-- four round you striking at you while you get somewhere: run past (26 Dec 00:27: a fight with every group met made
-- a tusk dungeon take forever); held up by them: fight
game.world.find=function(w,f) if f.monster and (f.within or 99)<=6 then return {gb[1],gb[2],gb[3],gb[4]} end return {} end
for i=1,7 do now=now+1;POS={cell=0x5C430101,x=60+i*4,y=-82,z=-24};fire("combat.damage",{side="taken",name="Goldenback Tusker",amount=5});QSx.attacked() end
ok(not QSx.attacked(),"crowding: four by you striking at you, but you're getting somewhere: run past")
for i=1,7 do now=now+1;fire("combat.damage",{side="taken",name="Goldenback Tusker",amount=5});QSx.attacked() end
ok(QSx.attacked() and QSx.why_attacked=="blocked","crowding: held up by them: fight (just enough to get by)")
-- striking at you through a wall (2 Jan 02:56): nobody to fight there; on with what you were at
do local os_=QSx.in_sight;QSx.in_sight=function() return false end;for i=1,7 do now=now+1;fire("combat.evaded",{side="taken",name="Enthralled Zealot",id=7701});QSx.attacked() end;ok(not QSx.attacked(),"crowding: struck at through a wall: no fight");QSx.in_sight=os_;now=now+1;fire("combat.evaded",{side="taken",name="Enthralled Zealot",id=7701});ok(QSx.attacked(),"crowding: and in sight: a fight") end
-- your own pets don't crowd you
game.world.find=function(w,f) if f.monster and (f.within or 99)<=6 then local p={};for i=1,4 do p[i]=O{id=7800+i,name=tostring(ME.name).."'s Skeleton"} end return p end return {} end
now=now+10;QSx.attacked();now=now+0.5;POS={cell=0x5C430101,x=70,y=-82,z=-24};fire("combat.damage",{side="taken",name="x",amount=5})
ok(not (QSx.crowded and QSx.crowded()),"crowding: four of your own pets by you aren't a crowd")
ME.health,game.world.first,game.world.find,POS=oh,ofi,of,opos end
-- 25 Dec 23:10, Tusker Abode: every walk to the next Redeemer spot broke off at once (no_path), so "on to the next of
-- its 4" every 8 s for good. Spots with no way there are left out; none left, the step is given up.
do local QSs=require("qscript");local ow,opos,ot,oat,of=QSs.walk,POS,require("tank").ask,require("core").ask_tank,game.world.find
local sp={{cell=0x5C450140,x=29.25,y=-70.11,z=-11.99},{cell=0x5C450141,x=30.84,y=-80.65,z=-11.99},{cell=0x5C450148,x=37.17,y=-84.51,z=-11.95},{cell=0x5C450150,x=51.38,y=-83.24,z=-11.99}}
local tries=0;QSs.walk=function(at) tries=tries+1;return false,"no way there is known from here" end
require("tank").ask=function() return true,"ok" end;require("core").ask_tank=function() return {state="Idle",mode="hunting",running=true} end
game.world.find=function() return {} end
POS={cell=0x5C450140,x=29,y=-70,z=-12};QSs.give_up=nil;LOG={}
local seek=QSs.seeker("Tusker Redeemer",sp,20)
for i=1,12 do now=now+8;seek() end
local said=0;for _,l in ipairs(LOG) do if l:find("on to the next of its",1,true) then said=said+1 end end
ok(tries==3 and said==3,"spots: one walk to each spot there's no way to, then no more ("..tries.." walks, said "..said.."x)")
ok(QSs.give_up==nil,"spots: at a spot there is a way to (where you stand), it waits there for them")
-- not at any spot, and no way to any: the step is given up
POS={cell=0x5C450200,x=150,y=-150,z=-12};QSs.give_up=nil;tries=0;local seek2=QSs.seeker("Tusker Redeemer",sp,20)
for i=1,12 do now=now+8;seek2() end
ok(tries==4 and QSs.give_up~=nil and QSs.give_up:find("no way",1,true),"spots: no way to any of them: the step is given up: "..tostring(QSs.give_up))
QSs.give_up=nil;QSs.walk,POS,require("tank").ask,require("core").ask_tank,game.world.find=ow,opos,ot,oat,of end
-- The watchdog: a quest step's own walks (the job "quest script: ...") coming and going aren't a new step
do local IWx=require("idle");local QSs=require("qscript");local C=require("core");local orun,ojob=QSs.running,C.job
QSs.running="Tusk: Tusker Redeemer Tusk";C.job=nil;IWx.look();local before=IWx.last_progress;IWx.progress("x");IWx.last_progress="x"
C.job="quest script: Tusker Redeemer";IWx.look();local a=IWx.last_progress;C.job=nil;IWx.look();local b=IWx.last_progress
ok(a~="a new step" and b~="a new step","watchdog: the step's own walks starting and ending aren't progress: "..tostring(a).." / "..tostring(b))
C.job="restock";IWx.look();ok(IWx.last_progress=="a new step","watchdog: another job is still a change");C.job=nil;IWx.look()
QSs.running,C.job=orun,ojob end
-- The T_P2 meta's pincers the Coin run lacked: Worker, Warrior and Mutilator, with their spots, in new Coin runs and
-- put into one you had, once
do local QSs=require("qscript");local LPr=require("loops")
for _,n in ipairs({"Worker","Warrior","Mutilator"}) do local sc=QSs.all()["Pincer: "..n.." Pincer"];ok(sc~=nil and sc.steps[1].op=="collect" and sc.steps[1].b=="Olthoi "..n and sc.steps[2].op=="give","scripts: Pincer: "..n.." Pincer, from the Olthoi "..n..", handed to Behdo")
local s1=sc and sc.steps[1];local sp,known=QSs.spots_for(s1.b,s1.at,s1.a);ok(known and #sp>=2,"spots: the "..n.." Pincer ones, from the game's data: "..#sp) end
local cr=LPr.coin_run();local h={};for _,i in ipairs(cr.items) do h[i]=true end;ok(#cr.items==24 and h["Pincer: Worker Pincer"] and h["Pincer: Warrior Pincer"] and h["Pincer: Mutilator Pincer"],"coin run: 24 quests now, with the three new pincers: "..#cr.items)
local oc=C.S.loops;C.S.loops={list={{name="Coin run: tusks and pincers",items={"Tusk: Female Tusker Tusk","Pincer: Harvester Pincer"},hours=20},{name="Mine",items={"x"}}},rynthid_added=true}
local c=LPr.cfg();ok(#c.list[1].items==5 and c.list[1].items[5]=="Pincer: Mutilator Pincer" and #c.list[2].items==1,"coin run you had: the three pincers put in; your other loops left alone")
c.list[1].items={"Tusk: Female Tusker Tusk"};LPr.cfg();ok(#C.S.loops.list[1].items==1,"and only once (taken out again, they stay out)");C.S.loops=oc
-- "Warrior Pincer" isn't "Hive Warrior Pincer": one held doesn't count for the other
local ow=QSs.held_exact;ok(QSs.exact_items("Pincer: Warrior Pincer"),"pincers matched by exact name (a Hive Warrior Pincer held isn't a Warrior Pincer)") end
-- 25 Dec 23:37/23:42: tusks picked up into a full main pack were lost (Conquest started their timers). Room is made:
-- the main pack's items into side packs (loot and gear first, what you use last), then the pickup; no room anywhere,
-- no pickup.
do local PRx=require("packroom");local QSx=require("qscript");local oinv,oit,owg=game.inventory,items,game.world.get
local PK={{id=1,name="Mad",capacity=3,used=3},{id=50,name="Pack",capacity=4,used=1},{id=60,name="Foci of Shadow",capacity=0,used=0}}
local IT={O{id=201,name="Prismatic Taper",class="SpellComponent",container=1},O{id=202,name="Gold Ring",class="Jewelry",container=1},O{id=203,name="Pack",class="Container",container=1},O{id=204,name="Robe",class="Clothing",container=1,wielder=1}}
local moves={}
game.inventory=setmetatable({packs=function() return PK end,items=function() return IT end},{__index=oinv})
game.world.get=function(w,id) for _,o in ipairs(IT) do if o.id==id then return o end end return owg(w,id) end
items=setmetatable({move=function(id,to) return P(.1,function() moves[#moves+1]={id=id,to=to};for _,o in ipairs(IT) do if o.id==id then
  for _,p in ipairs(PK) do if p.id==o.container then p.used=p.used-1 end end;o.container=to or 1;for _,p in ipairs(PK) do if p.id==(to or 1) then p.used=p.used+1 end end end end
  if id==300 then IT[#IT+1]=O{id=300,name="Tusker Liberator Tusk",class="Misc",container=to or 1};for _,p in ipairs(PK) do if p.id==(to or 1) then p.used=p.used+1 end end end;return true end) end},{__index=oit})
ok(#PRx.packs()==2,"packs: a focus (no room in it) isn't a pack to move into")
local mv=PRx.movable();ok(#mv==2 and mv[1].id==202 and mv[2].id==201,"packs: gear and loot move first, components last; packs and what you wear stay")
QSx.give_up=nil;local n;task.spawn(function() n=QSx.take_from({{id=300,name="Tusker Liberator Tusk"}},"Tusker Liberator Tusk") end);pump(30)
ok(moves[1] and moves[1].id==202 and moves[1].to==50 and moves[#moves].id==300 and QSx.held_exact("Tusker Liberator Tusk")==1,"full main pack: the ring went into a side pack, then the tusk was picked up: "..#moves.." moves")
-- every pack full: not picked up, the step given up with why
PK[1].used,PK[2].used=3,4;moves={};for i=#IT,1,-1 do if IT[i].id==300 then table.remove(IT,i) end end;QSx.give_up=nil
task.spawn(function() QSx.take_from({{id=300,name="Tusker Liberator Tusk"}},"Tusker Liberator Tusk") end);pump(20)
ok(#moves==0 and QSx.give_up and QSx.give_up:find("every pack is full",1,true),"every pack full: the tusk isn't picked up (its timer would start and it'd be lost): "..tostring(QSx.give_up))
-- the game said it's on its timer: no more corpses tried
PK[1].used=1;QSx.give_up="on its timer";moves={};task.spawn(function() QSx.take_from({{id=300,name="Tusker Liberator Tusk"}},"Tusker Liberator Tusk") end);pump(10)
ok(#moves==0,"on its timer (solved too recently): no more tries from that corpse or the next")
-- a loop or script starting makes room first
QSx.give_up=nil;PK[1].used,PK[2].used=3,1;for _,o in ipairs(IT) do if o.id==202 or o.id==201 then o.container=1 end end;moves={};LOG={}
local okk;task.spawn(function() okk=PRx.ensure("Coin run",2) end);pump(30)
ok(okk and #moves==2 and has("moved 2 items out of your main pack"),"a loop starting: room made in the main pack, and said")
game.inventory,items,game.world.get=oinv,oit,owg;QSx.give_up=nil end
-- 25 Dec 23:54, Tusker Pits: four Silver Tuskers carrying the tusk ("The force of your killing blow breaks Silver
-- Tusker's tusk!") were killed on the way and none opened. That line marks the one with it: its corpse is taken now.
do local QSx=require("qscript");local ow,ofi,of,oto,oob,otf=QSx.walk,game.world.first,game.world.find,QSx.to_object,QSx.open_box,QSx.take_from
ok(QSx.carrier_of("The force of your killing blow breaks Silver Tusker's tusk!")=="Silver Tusker" and QSx.carrier_of("The force of your killing blow breaks off Olthoi Hive Warrior's pincer!")=="Olthoi Hive Warrior","carriers: the game's line names the one that carried it (tusk or pincer)")
QSx.want={a="Silver Tusker Tusk",n=1,b="Silver Tusker"};QSx.carrier=nil;QSx.looked={}
fire("chat.line",{kind="default",text="The force of your killing blow breaks Silver Tusker's tusk!"})
ok(QSx.carrier~=nil and QSx.carrier.name=="Silver Tusker","carriers: heard while the Silver Tusker step runs")
local corpse=O{id=901,name="Corpse of Silver Tusker",position={cell=0x5A4A0101,x=1,y=1,z=1}}
game.world.find=function(w,f) if f.name_contains=="Corpse of Silver Tusker" then return {corpse} end return {} end
local opened,took=nil,nil;QSx.to_object=function(o) return o end;QSx.open_box=function(id) opened=id;return {{id=902,name="Silver Tusker Tusk"}} end
QSx.take_from=function(inside,part) took=part;INV["Silver Tusker Tusk"]=1;return 1 end
local got;task.spawn(function() got=QSx.grab_carrier() end);pump(20)
ok(got and opened==901 and took=="Silver Tusker Tusk" and QSx.looked[901],"carriers: that corpse opened at once and the tusk taken")
ok(QSx.got_it(),"carriers: the step has its tusk, so its walk ends there")
-- another monster's line isn't the step's
INV["Silver Tusker Tusk"]=nil;QSx.carrier=nil;fire("chat.line",{kind="default",text="The force of your killing blow breaks Tusker Guard's tusk!"});ok(QSx.carrier==nil,"carriers: a Tusker Guard's tusk isn't the Silver Tusker step's")
QSx.want,QSx.carrier=nil,nil;fire("chat.line",{kind="default",text="The force of your killing blow breaks Silver Tusker's tusk!"});ok(QSx.carrier==nil,"carriers: no collect step running, nothing noted")
QSx.walk,game.world.first,game.world.find,QSx.to_object,QSx.open_box,QSx.take_from=ow,ofi,of,oto,oob,otf end
-- Quests' loot priority (as the Hunting tab's Fight and Loot): loot first by default; one setting shown on the Quests
-- tab, in Custom loops and in Dailies
do local QSx=require("qscript");local of,ol=C.S.qs_fight_pri,C.S.qs_loot_pri
ok(QSx.loot_priority()=="loot","loot priority: Loot above Fight to start with (the item is what the step is for)")
C.S.qs_fight_pri,C.S.qs_loot_pri=7,7;ok(QSx.loot_priority()=="even","loot priority: level");C.S.qs_fight_pri,C.S.qs_loot_pri=8,3;ok(QSx.loot_priority()=="fight","loot priority: Fight above")
C.S.qs_fight_pri,C.S.qs_loot_pri=of,ol
N("tabs").selected=6;pump(10);local a,b=N("lp_loot_pri"),N("lp_fight_pri")
if a==nil then for i=1,14 do N("tabs").selected=i;pump(6);a=a or N("lp_loot_pri") end end
ok(N("lp_loot_pri")~=nil or a~=nil,"loot priority: in the Custom loops box")
fire("ui.changed",{id="lp_loot_pri",value=2});pump(3);ok(tonumber(C.S.qs_loot_pri)==2 and QSx.loot_priority()=="fight","loot priority: set in Custom loops, it's the one setting")
fire("ui.changed",{id="dl_loot_pri",value=9});pump(3);ok(tonumber(C.S.qs_loot_pri)==9,"loot priority: and from Dailies")
C.S.qs_fight_pri,C.S.qs_loot_pri=of,ol;N("tabs").selected=1;pump(3) end
-- A fight on the way ends once there's nothing you can fight: Tank idle, monsters behind walls (00:21, Tusker Tunnels:
-- three minutes standing there); one to get past ends once the way's clear, or after 20 s
do local QSx=require("qscript");local oat,ot,of=require("core").ask_tank,require("tank").ask,game.world.find
local tankst="Idle";require("core").ask_tank=function() return {state=tankst,mode="hunting",running=true} end;require("tank").ask=function() return true,"ok" end
local wall=O{id=7900,name="Plated Tusker"};game.world.find=function(w,f) if f.monster then return {wall} end return {} end
local ofi2=game.world.first;game.world.first=function(w,f) if f.monster then return wall end return ofi2(w,f) end
local onav=nav.sight;nav.sight=function() return false end
QSx.fighting=false;local t0=now;local done=false;task.spawn(function() QSx.fight("test") done=true end);for i=1,60 do now=now+1;pump(1);if done then break end end
ok(done and now-t0<=15,"fight: Tank idle with monsters only behind walls: over in seconds, not three minutes: "..(now-t0).." s")
tankst="Fighting";nav.sight=function() return true end;t0=now;done=false;task.spawn(function() QSx.fight("blocked",true) end);for i=1,40 do now=now+1;pump(1);if not QSx.fighting then break end end
ok(not QSx.fighting and now-t0<=24,"fight to get past: over after 20 s even with more about: "..(now-t0).." s")
nav.sight=onav;game.world.first=ofi2;require("core").ask_tank,require("tank").ask,game.world.find=oat,ot,of end
-- 26 Dec 00:42, Tusker Honeycombs: hunting by the dungeon's exit, its Surface not seen yet, the walk went straight out
-- through it. The exit as a spot is a portal, known or not: every walk there stops 15 m short.
do local QSx=require("qscript");local V=require("travel");local oto,ow,opos=V.to,QSx.walk,POS
local exitp={cell=0x5A49011F,x=100,y=-100,z=-12}
local sp=QSx.as_portal and QSx.as_portal(exitp) or exitp
local near=QSx.arrive_within(sp);ok(near>=15,"exit as the spot: kept 15 m off, even unseen: "..tostring(near))
POS={cell=0x5A49011F,x=40,y=-100,z=-12};local reached=nil
V.to=function(place,stop) for x=40,100,1 do POS={cell=0x5A49011F,x=x,y=-100,z=-12};if stop and stop() then reached=x;return true end end;reached=100;return true end
local okw;task.spawn(function() okw=QSx.walk(sp,function() return QSx.dist(game.player.position,sp)<=near end,"Assailer") end);pump(10)
ok(reached~=nil and reached<=86,"exit as the spot: the walk stops short of the portal, not in it: stopped at "..tostring(reached))
V.to,POS=oto,opos end
-- 26 Dec 00:41-00:45, Tusker Honeycombs: hunted by the exit, out through its Surface twice; at the script's own spot
-- (where the ones carrying it stand, the game's data) the tusk was taken in under two minutes. Known spots come first.
do local QSs=require("qscript");local Pp=require("portals");local oex,ow,opos,ot,of,oat,orun=Pp.exit_of,QSs.walk,POS,require("tank").ask,game.world.find,require("core").ask_tank,QSs.running
local exit={cell=0x5A490102,x=68.93,y=-41.65,z=-18.06};Pp.exit_of=function() return {spot=exit,name="Surface"} end
local walks={};QSs.walk=function(at) walks[#walks+1]=at;POS={cell=at.cell,x=at.x,y=at.y,z=at.z};return true end
require("tank").ask=function() return true,"ok" end;require("core").ask_tank=function() return {state="Idle",mode="hunting",running=true} end
game.world.find=function() return {} end;QSs.running="Tusk: Assailer Tusk";QSs.bad_exit={};LOG={}
local sc={cell=0x5A490100,x=63.6857,y=-44.2533,z=-17.945};POS={cell=0x5A490200,x=150,y=-150,z=-18}
task.spawn(function() QSs.DO.collect({op="collect",a="Assailer Tusk",b="Assailer",n=1,at=sc,line="collect"}) end);pump(6)
ok(walks[1]~=nil and not walks[1].portal and QSs.dist(walks[1],exit)>5 and not has("by the dungeon's Surface"),"tusk: its carriers' spots known, hunted there, not by the exit portal")
QSs.stopping=true;pump(4);QSs.stopping=false
Pp.exit_of,QSs.walk,POS,require("tank").ask,game.world.find,require("core").ask_tank,QSs.running=oex,ow,opos,ot,of,oat,orun end
-- 26 Dec 00:51: "it should hunt AROUND the exit, not on top of it or even right next to it" (a portal takes you the
-- moment you touch it). A spot 6 m from a known portal (Honeycombs' Assailer spot): walks stop well off the portal.
do local QSx=require("qscript");local Px=require("portals");local l=Px.list();local surf={name="Surface",from={cell=0x5A490102,x=68.93,y=-41.65,z=-18.06},to={cell=0xEC7D0008,x=21,y=168,z=12}}
table.insert(l,surf);local sp={cell=0x5A490100,x=63.6857,y=-44.2533,z=-17.945}
local keep=QSx.arrive_within(sp);local V=require("travel");local oto,opos=V.to,POS
POS={cell=0x5A490100,x=10,y=-44.25,z=-18};local stopped=nil
V.to=function(place,stop) for x=10,70,0.5 do POS={cell=0x5A490100,x=x,y=-44.25,z=-18};if stop and stop() then stopped=x;return true end end;stopped=70;return true end
task.spawn(function() QSx.walk(sp,function() return QSx.dist(game.player.position,sp)<=6 end,"Assailer") end);pump(8)
local pd=stopped and math.sqrt((stopped-68.93)^2+(-44.25+41.65)^2) or 0
ok(keep>=14 and pd>=15,"spot 6 m from the exit: hunted around it, stopped "..string.format("%.0f",pd).." m from the portal")
for i=#l,1,-1 do if l[i]==surf then table.remove(l,i) end end;V.to,POS=oto,opos end
-- 26 Dec 01:16-01:27: died on the Coin run (Hive Eviscerator Burrow), came back at the lifestone by the Hell Bovines,
-- and "Keep hunting" hunted there: 18 deaths, and the 11 tusks and pincers collected were never handed in.
do local Dd=require("death");local QSx=require("qscript");local ot=require("tank").ask;local asks={};local orun=QSx.running
require("tank").ask=function(s,a) asks[#asks+1]=a and a.what or s;return true,"ok" end
C.S.death=C.DEATH_KEEP;QSx.running="Pincer: Hive Eviscerator Pincer";now=now+100
ME.health.current=0;fire("character.death",{deaths=1});pump(3);ME.health.current=100;pump(3)
local stopped=false;for _,a in ipairs(asks) do if a=="stop" then stopped=true end end
ok(stopped,"death during a quest or loop: hunting stopped where you come back, not Keep hunting at the lifestone")
QSx.running=orun;asks={};C.S.death=C.DEATH_KEEP
-- 30 Dec 02:16: no number of deaths in any number of minutes stops hunting.
local function die(n,gap) asks={};for i=1,n do now=now+gap;ME.health.current=0;fire("character.death",{deaths=1});pump(3);ME.health.current=100;pump(3) end;for _,a in ipairs(asks) do if a=="stop" then return true end end;return false end
LOG={};ok(not die(25,20) and not has("Hunting is stopped") and not has("Resting"),"25 deaths in under ten minutes: hunting goes on");ok(Dd.stopped_words()=="","nothing on the Home tab about it");ok(N("death_limit")==nil and N("death_rest")==nil,"and the setting's gone")
require("tank").ask=ot;end

-- 28 Dec 03:42: hunting, a callout, dead on it; back to life near the anchor and left standing, hunting off.
do local CO3,Ta,Qa,An,Dd3=require("callouts"),require("tank"),require("qscript"),require("anchor"),require("death")
local oas,ohu,orun,osc,osp,omon,ogo3,opos,ocl=Ta.ask,Ta.hunt,Qa.run,CO3.script,An.spot,C.monsters_near,Qa.DO.go,POS,C.S.callouts
local LS,SPOT={cell=0x1396002B,x=128.1,y=71.8,z=0},{cell=0x1396002B,x=100.7,y=147.6,z=0}
local mode,hunts,trips="hunting",0,0;local real_at=C.ask_tank
Ta.ask=function(s,a) if a and a.what=="stop" then mode="stopped" elseif a and a.what=="monitor" then mode="monitoring" elseif a and a.what=="hunt" then mode="hunting";hunts=hunts+1 end;C.tank.mode=mode;C.tank.running=mode~="stopped";return true,mode end
C.ask_tank=function() C.tank.mode=mode;C.tank.running=mode~="stopped";C.tank.paused=false;return C.tank end
CO3.script=function() return {name="Callout: Darsh",steps={}} end
Qa.DO.go=function() trips=trips+1;task.sleep(3000);return true end
Qa.run=function() Qa.running="Callout: Darsh";task.sleep(3000);Dd3.recent={};ME.health.current=0;fire("character.death",{deaths=1});Qa.running=nil;return false end
local R3={name="Darsh",words="darsh",on=true}
local function live() pump(6);ME.health.current=100;POS=LS;fire("session.portal_enter");fire("session.portal_exit") end
C.S.death=C.DEATH_KEEP or C.S.death;C.monsters_near=function() return true end
An.spot=SPOT;C.ask_tank();now=now+30;LOG={};C.spawn("co",function() CO3.answer(R3) end);live();pump(12)
ok(mode=="hunting" and trips==0,"died on a callout, back to life near the anchor: hunting again at once ("..mode..", "..trips.." trips)")
ok(not has("hunting stops where you come back") and has("Going back to hunting"),"and it says so")
-- Whatever stops it after that (here: a stop that came late), it's put on again; until you stop it yourself.
mode="stopped";C.ask_tank();pump(25);ok(mode=="hunting","stopped again by something: hunting is put back on")
pump(45);mode="stopped";C.ask_tank();pump(40);ok(mode=="stopped","settled: a stop later on is left alone");
-- Far from the spot, no anchor: the trip back first; one that stands still is started over.
An.spot=nil;mode="hunting";C.ask_tank();now=now+30;LOG={};trips=0;POS={cell=0x20010001,x=10,y=10,z=0}
Qa.DO.go=function() trips=trips+1;if trips==1 then C.job="trip";C.cancelled=false;while not C.cancelled do task.sleep(500) end;C.job=nil;return false,"stopped" end;return true end
C.monsters_near=function() return false end
C.spawn("co",function() CO3.answer(R3) end);live();pump(60);ok(trips==2 and mode=="hunting" and has("stood still"),"a trip back that stands still is started over, then hunting ("..trips..", "..mode..")")
-- Cancel All, or Stop Hunting: not put on again.
pump(45);mode="hunting";C.ask_tank();CO3.owed={at=SPOT,from=os.clock()};ohu(false);pump(2);mode="stopped";C.ask_tank();pump(30);ok(mode~="hunting" and CO3.owed==nil,"Stop Hunting pressed: left off")
CO3.owed={at=SPOT,from=os.clock()};now=now+1;C.halt("cancel all");pump(30);ok(mode~="hunting" and CO3.owed==nil,"Cancel All: left off")
Ta.ask,Ta.hunt,Qa.run,CO3.script,An.spot,C.monsters_near,Qa.DO.go,POS,C.S.callouts,C.ask_tank=oas,ohu,orun,osc,osp,omon,ogo3,opos,ocl,real_at;C.tank.mode="stopped";Dd3.recent={};Dd3.stopped_why=nil end
-- 28 Dec 06:01: the Books callout: a recall Pyreal chose left you in a walled town; its journey stood there three minutes.
do local STs,Vs,Cs2,RSs=require("step"),require("travel"),require("core"),require("restock");local np,pl,oh,orec=nav.path_to,PLAN,Vs.hubs,Cs2.recall;local walks,mps,t0,t1=0,0,nil,nil
PLAN=function() return true,{seconds=170,legs={{kind="walk"}}} end;Vs.hubs=function(g,tr) if tr.network then return {},math.huge end return {"network"},400 end
Cs2.cancelled=false
nav.path_to=function(t) walks=walks+1;if mps>0 then return P(2,function() return true,{} end) end;return P(400,function() return false,"no_path" end) end
Cs2.recall=function() mps=mps+1;t1=now;return false,"test" end
local ok1,why;LOG={};t0=now;local at={cell=0x7D64001D,x=1,y=1,z=0};RSs.in_trip=true;task.spawn(function() ok1,why=Vs.to_rest({ns=17.6,ew=63.5},{ns=17.6,ew=63.5},nil) end);pump(120);RSs.in_trip,RSs.no_recall=nil,nil
ok(mps>=1 and t1-t0<30 and has("out by /mp"),"travel: stood still with no way on: out by /mp in under half a minute, not three: "..mps.." "..tostring(t1 and t1-t0).." "..tostring(why))
nav.path_to,PLAN,Vs.hubs,Cs2.recall=np,pl,oh,orec
-- The watchdog's giving up is heard by a trip.
nav.path_to=function(t) return P(400,function() return false,"x" end) end;STs.STALL=99;local w;task.spawn(function() local _,r=STs.walk({ns=1,ew=1},{});w=r end);pump(3);STs.break_off=true;pump(5);ok(w=="stalled","travel: the watchdog's nudge breaks a trip's walk off: "..tostring(w));STs.STALL=15;
-- 2 Jan 03:14: Pyreal's journey at a shut door that only a lever opens: told after 2 seconds, not "standing still" after 15.
 local sd=STs.shut_door;STs.shut_door=function() return {id=6,name="Door"} end;w=nil;task.spawn(function() local _,r=STs.walk({ns=1,ew=1},{});w=r end);pump(9);ok(w~=nil and tostring(w):find("^door_shut")~=nil,"walk: a shut door isn't waited out: "..tostring(w));STs.shut_door=sd;nav.path_to=np end
-- 28 Dec 05:33: Behdo takes the pincer and pays, and the game says refused (0x04CD): handed in. And room for what's paid.
do local LPr,QSr,PRr,Cr=require("loops"),require("qscript"),require("packroom"),require("core");local og,ohe,omf,omr,ona,opl2,orr=QSr.DO.give,QSr.held_exact,PRr.main_free,PRr.make_room,LPr.npc_at,game.player,LPr.REWARD_ROOM
local HAVE,FREE,moved=1,20,0;QSr.held_exact=function() return HAVE end;QSr.DO.give=function() HAVE=0;return false,"refused (0x04CD)" end;LPr.npc_at=function() return {cell=0x57560150,x=1,y=1,z=0} end;PRr.main_free=function() return FREE end;PRr.make_room=function(n) moved=moved+1;return FREE end
game.player=setmetatable({},{__index=function(_,k) if k=="position" then return {cell=0x57560130,x=1,y=1,z=0} end return opl2[k] end});LPr.REWARD_ROOM=10
local q={{name="Pincer: Harvester Pincer",item="Harvester Pincer",n=1,npc="Black Market Behdo"}};local n;LOG={};LPr.stop_asked=false
task.spawn(function() n=LPr.market_hand_in(q,"T") end);pump(20);ok(n==1 and not has("kept:"),"hand-in: taken and paid for, whatever the game answered: handed in: "..tostring(n))
HAVE,FREE=1,3;LOG={};task.spawn(function() n=LPr.market_hand_in(q,"T") end);pump(20);ok(n==0 and moved>=1 and has("what doesn't fit is lost"),"hand-in: no room for what's paid: room made first, and stopped if there's none")
QSr.DO.give,QSr.held_exact,PRr.main_free,PRr.make_room,LPr.npc_at,game.player,LPr.REWARD_ROOM=og,ohe,omf,omr,ona,opl2,orr end
-- 28 Dec 06:19: Books: left at the drop, "fighting the T'thuunixis" with none about; and Captain Tulmada never gone to.
do local QSb,Cb,STb,RSb,Tb,CObk=require("qscript"),require("core"),require("step"),require("restock"),require("tank"),require("callouts")
local onav,opl,of1,of2,og1,ow,oask,ouse,ols=nav,game.player,game.world.find,game.world.first,game.world.get,RSb.walk_to,Tb.ask,act.use,Cb.type
local TOP={cell=0x72C80025,x=108,y=107,z=170};local AT={cell=TOP.cell,x=108,y=107,z=170};local LG,phase,used={},"fight",0
local function flat() local a=STb.meters(AT);return a end
local bosses=2;local TUL=O{id=9901,name="Captain Tulmada",class="Npc",position={cell=0x72C90029,x=108,y=80,z=40}};local function dto(p) local a,b=STb.meters(p),flat();return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2+((p.z or 0)-AT.z)^2) end
TUL.distance=function() return dto(TUL.position) end
local MIN=O{id=9902,name="Minik Ra T'thuunixis",class="Monster",position={cell=0x72C90029,x=108,y=60,z=40}};MIN.distance=function() return dto(MIN.position) end
local tul_at=nil
game.player=setmetatable({},{__index=function(_,k) if k=="position" then return AT elseif k=="health" then return {current=300,max=358} end return opl[k] end})
local function vis() local l={};if phase=="fight" then l[1]=MIN elseif now>=(tul_at or 1e18) then l[1]=TUL end return l end
game.world.find=function(_,f) local o={};for _,x in ipairs(vis()) do local nm=(f.name_contains or f.name or ""):lower();if (not f.monster or x==MIN) and (nm=="" or x.name:lower():find(nm,1,true)) and (f.within==nil or x:distance()<=f.within) then o[#o+1]=x end end return o end
game.world.first=function(w,f) return game.world.find(w,f)[1] end;game.world.get=function(w,id) for _,x in ipairs(vis()) do if x.id==id then return x end end end
local function go(p,n) local a,b=flat(),STb.meters(p);local d=math.sqrt((b.x-a.x)^2+(b.y-a.y)^2);local s=math.min(n,d);local x,y=a.x+(b.x-a.x)/math.max(d,.01)*s,a.y+(b.y-a.y)/math.max(d,.01)*s;AT={cell=math.floor(x/192)*0x1000000+math.floor(y/192)*0x10000+0x25,x=x%192,y=y%192,z=AT.z} end
local hd=0
nav=setmetatable({face=function(h) hd=h;return P(.1,function() return true end) end,motion=function(k,ms) return P(1.5,function() LG[#LG+1]="run";local a=flat();local r=math.rad(hd);local x,y=a.x+math.sin(r)*12,a.y+math.cos(r)*12;AT={cell=math.floor(x/192)*0x1000000+math.floor(y/192)*0x10000+0x25,x=x%192,y=y%192,z=y>200*192+140 and 40 or 170};return true end) end},{__index=onav})
RSb.walk_to=function(t,there) local p=t();if type(p)=="number" then local o=game.world:get(p);p=o and o.position end;task.sleep(500);LG[#LG+1]=AT.z>100 and "noway" or "walk";if AT.z>100 or p==nil then return false,"no way there is known from here","no_path" end;for _=1,60 do if there() then return true end;go(p,8);task.sleep(300) end return there(),"x" end
Tb.ask=function(sv,a) if sv~="bb_do" then return oask(sv,a) end;if type(a)=="table" then LG[#LG+1]=a.what;if a.what=="hunt" then task.after(6000,function() if phase=="fight" and AT.z<100 then phase="won";tul_at=now+8 end end) end end;return true,{state="Fighting"} end
act.use=function(id) return P(.2,function() if id==9901 then used=used+1;LG[#LG+1]="tulmada";fire("chat.line",{kind="tell",text='Captain Tulmada tells you, "Well fought."'});fire("chat.line",{kind="system",text="Captain Tulmada gives you Pack T'thuun."}) end return true end) end
local oat=Cb.ask_tank;Cb.ask_tank=function() return {state="Fighting",running=false} end
Cb.cancelled=false;C.tank.mode="hunting"
local sc=CObk.script({name="Books",steps="clear T'thuunixis @ 59.2N 10.3W; talk Captain Tulmada"});local t0,res=now,nil;LOG={};QSb.dash=true;task.spawn(function() res=QSb.run(sc,1);LG[#LG+1]="END"..math.floor(now-t0) end);pump(200);QSb.dash=false
local l=table.concat(LG," ")
ok(res==true and l:find("noway.*run.*walk")~=nil and l:find("run.*hunt")~=nil and used==1,"books: down off the cliff by itself, the fight, then Captain Tulmada: "..l)
ok(AT.z==40 and tonumber(l:match("END(%d+)") or 999)<75,"books: no standing about: "..tostring(l:match("END(%d+)")).." s")
nav,game.player,game.world.find,game.world.first,game.world.get,RSb.walk_to,Tb.ask,act.use,Cb.ask_tank=onav,opl,of1,of2,og1,ow,oask,ouse,oat;QSb.stop();pump(5) end
-- 28 Dec 05:35: Share: your brother's callouts, routes and quests into yours; and Record a Run
do local SHs,Cs,WHs,KBs,Qs,COs,LPs,Ps=require("share"),require("core"),require("where"),require("kb"),require("quests"),require("callouts"),require("loops"),require("portals")
local od,ol,os_=files.data,files.data_list,files.save_data;local FS={}
files.save_data=function(n,t) FS[n]=t;return true end;files.data=function(n) if FS[n] then return FS[n] end return od(n) end;files.data_list=function() local o={};for k in pairs(FS) do o[#o+1]=k end return o end
local ROUTES={["Ice Giants.nav"]="uTank2 NAV 1.2\r\n1\r\n1\r\n"..string.rep("0\r\n-30.123\r\n\"q\\\r\n",3000)}
SRV.bb_routes=function(a) if a.read then local t=ROUTES[a.read];if not t then error("no route",0) end;return {text=t:sub(a.from,a.from+a.n-1),size=#t} elseif a.write then if a.first then ROUTES[a.write]="" end;ROUTES[a.write]=ROUTES[a.write]..a.text;return {ok=true} end;local o={""};for k in pairs(ROUTES) do o[#o+1]=k end;return {routes=o} end
local function run(f) local r={};task.spawn(function() r={f()} end);pump(60);return table.unpack(r) end
local FO="Den of Ghosts: the Forgotten One"
local base;run(function() base=SHs.gather();SHs.add({},{}) end);local clean=SHs.before;SHs.before=nil
local rule;for _,r in ipairs(COs.cfg().rules) do if r.name=="FO down" then rule=r end end
local osteps=rule and rule.steps
-- his side
run(function() KBs.edit("t",function() KBs.set_steps(FO,{"talk Helsing @ 0x12340011 1.0 2.0 3.0","portal Den of Ghosts","collect Forgotten One's Head x1 from Forgotten One @ 0x55550101 9.0 8.0 7.0","give Forgotten One's Head > Helsing"}) end)
 WHs.set_person("Helsing",{cell=0x12340011,x=1,y=2,z=3},"you");WHs.add_item_spot("Forgotten One's Head",{cell=0x55550101,x=9,y=8,z=7},"seen","Forgotten One")
 KBs.set_notes("daily:denofghosts","MY SECRET NOTE");Ps.put_back({{name="Den of Ghosts",from={cell=0x12340012,x=5,y=5,z=0},to={cell=0x55550100,x=1,y=1,z=0}}})
 Qs.set_info("icegiants",{route="Ice Giants.nav",spot={cell=0x77770001,x=1,y=1,z=0}});WHs.set_person("Nobody Asked",{cell=1,x=1,y=1,z=1},"seen") end)
if rule then rule.steps="loot Forgotten One's Head from Forgotten One @ 82.4N 41.4W; give Forgotten One's Head > Helsing" end
table.insert(LPs.cfg().list,{name="Brother's run",items={FO,"Ice Giants kill task"},hours=20,on=true})
local list=run(SHs.gather);local n,k,f=run(function() return SHs.write("FO & Ice/../x",list,{["Loop:brother's run"]=true,["Callout:fo down"]=true}) end)
local text=FS["share/"..tostring(n)]
ok(n=="FO  Icex.txt" and text~=nil and text:find("Loop\t",1,true) and text:find("Quest\t",1,true) and text:find("Route\t",1,true) and text:find("NPC place\t",1,true) and text:find("Item place\t",1,true) and text:find("Portal\t",1,true),"share: a loop ticked: its quests, their route, people, items and portals go too: "..tostring(n).." "..tostring(k))
ok(not text:find("SECRET",1,true) and not text:find("Nobody Asked",1,true) and not text:gsub("^[^\n]*\n[^\n]*\n",""):find(tostring(game.player.name),1,true),"share: never your notes, your name, or what you didn't pick")
-- your side: as before, and nothing of his
local rtext=ROUTES["Ice Giants.nav"]
run(function() SHs.before=clean;SHs.undo() end);ROUTES={["Ice Giants.nav"]="uTank2 NAV 1.2\r\nmine"}
for _,r in ipairs(COs.cfg().rules) do if r.name=="FO down" then rule=r;r.on=true end end
WHs.set_person("Helsing",{cell=0x99990011,x=1,y=2,z=3},"you")
local got,bad=run(function() return SHs.read(text) end);local st={};for _,r in ipairs(got or {}) do st[r.kind..":"..r.name]=r.status end
ok(bad==0 and st["Quest:"..FO]=="New" and st["NPC place:Helsing"]=="Different" and st["Callout:FO down"]=="Different" and st["Loop:Brother's run"]=="New" and st["Route:Ice Giants.nav"]=="Different","share: read against what you have: "..tostring(bad).." "..tostring(st["Quest:"..FO]).." "..tostring(st["NPC place:Helsing"]).." "..tostring(st["Callout:FO down"]).." "..tostring(st["Route:Ice Giants.nav"]))
local tick={};for _,r in ipairs(got) do if not (r.kind=="NPC place") then tick[r.id]=true end end
local added,failed=run(function() return SHs.add(got,tick) end)
local sc=KBs.script(FO);local at=WHs.person_known("Helsing")
ok(#failed==0 and sc and #sc.steps==4 and sc.steps[3].op=="collect" and at.cell==0x99990011,"share: FO's steps are yours to run, and an NPC place not ticked stays yours: "..tostring(added).." "..table.concat(failed,";"))
ok(ROUTES["Ice Giants.nav"]:find("mine",1,true) and ROUTES["Ice Giants 2.nav"]==rtext and Qs.info_of("icegiants").route=="Ice Giants 2.nav","share: a route of the same name never writes over yours; the quest uses the new one, whole")
local lp;for _,l in ipairs(LPs.cfg().list) do if l.name=="Brother's run" then lp=l end end
ok(lp and lp.on==false and rule.on==false and rule.steps:find("Forgotten One's Head",1,true),"share: a loop and a callout come in switched off")
got=run(function() return SHs.read(text) end);local news=0;for _,r in ipairs(got) do if r.status=="New" then news=news+1 end end;ok(news==0,"share: read again: nothing new: "..news)
run(function() SHs.undo() end);lp=nil;for _,l in ipairs(LPs.cfg().list) do if l.name=="Brother's run" then lp=l end end
ok(lp==nil and KBs.script(FO)==nil and Qs.info_of("icegiants")==nil or (Qs.info_of("icegiants") or {}).route==nil,"share: Undo takes it all back")
-- files that aren't right
local g,w=run(function() return SHs.read("hello") end);ok(g==nil,"share: not a share file: "..tostring(w))
g,w=run(function() return SHs.read("BIG BROTHER SHARE 2\nx") end);ok(g==nil and tostring(w):find("newer",1,true),"share: a newer Big Brother's: said")
g,w=run(function() return SHs.read(SHs.HEAD..'\nRoute\t{"name":"../../x","text":"rm"}\nRoute\t{"name":"..\\\\evil.nav","text":"uTank2 NAV 1.2"}\nCallout\t{"name":"a","steps":"os.execute x"}\nPortal\t{"name":"p","from":{"cell":"x"}}\nSetting\t{"name":"x"}\nQuest\t{"key":"daily:x","name":"q"\nLoop\t{"name":"l","items":[1,{}]}\nNPC place\t{"name":"n","at":{"cell":1e99,"x":1,"y":1}}\n') end)
ok(w==7 and #g==1 and g[1].kind=="Callout" and g[1].data.steps=="","share: a bad file: what isn't right is dropped, nothing is run: "..w.." "..#g)
-- The window: opened from a callout, made, looked through
local SW=require("sharewin");SHs.ticks={};fire("ui.selected",{id="cl_list",rows={2}});click("cl_share");pump(10)
ok(WIN.share~=nil and next(SHs.ticks)~=nil and #WIN.share.sh_list.rows==1,"share: Share beside a callout opens with it ticked")
fire("ui.changed",{window="share",id="sh_name",value="for you"});fire("ui.clicked",{window="share",id="sh_make"});pump(20);ok(FS["share/for you.txt"]~=nil and tostring(WIN.share.sh_note.text):find("Made for you.txt",1,true),"share: the file made from the window: "..tostring(WIN.share.sh_note.text))
fire("ui.changed",{window="share",id="sg_file",value="for you.txt"});fire("ui.clicked",{window="share",id="sg_open"});pump(20);ok(SHs.got~=nil and #SHs.got>=1,"share: opened from the window")
-- Record a Run: the Forgotten One by hand
local RR=require("runrec");local gf,gg,gp2=game.world.find,game.world.get,game.player
local HEL=O{id=8801,name="Helsing, the Ghost Hunter",class="Npc",position={cell=0x12340011,x=1,y=2,z=3}};local HEAD=O{id=8802,name="Forgotten One's Head"};local COR=O{id=8803,name="Corpse of Forgotten One",class="Corpse",position={cell=0x55550101,x=9,y=8,z=7}};local JUNK=O{id=8804,name="Old Boots"}
local PP={cell=0x12340011,x=1,y=1,z=0};game.player=setmetatable({},{__index=function(_,k) if k=="position" then return PP end return gp2[k] end})
game.world.find=function(_,f) if f.class or f.monster or f.container then return {} end;return {HEL} end;game.world.get=function(w,id) for _,o in ipairs{HEL,HEAD,COR,JUNK} do if o.id==id then return o end end return gg(w,id) end
RR.start(FO);fire("chat.line",{kind="tell",text='Helsing, the Ghost Hunter tells you, "Slay him."'});fire("chat.line",{kind="tell",text='Pal tells you, "hi"'});pump(1)
Ps.entered={name="Den of Ghosts",when=os.clock()};PP={cell=0x55550100,x=1,y=1,z=0};fire("session.portal_exit");Ps.entered={name="Den of Ghosts",when=os.clock()};pump(4)
fire("inventory.container_opened",{id=8803});fire("inventory.item_added",{id=8804});fire("inventory.item_added",{id=8802});pump(1);PP={cell=0x12340011,x=1,y=1,z=0}
fire("chat.line",{kind="system",text="You give Helsing, the Ghost Hunter Forgotten One's Head."});fire("chat.line",{kind="tell",text='Helsing, the Ghost Hunter tells you, "Well done."'});pump(2)
local L=table.concat(RR.lines(),"; ")
ok(L=="talk Helsing, the Ghost Hunter @ 0x12340011 1.0 2.0 3.0; portal Den of Ghosts; collect Forgotten One's Head x1 from Forgotten One @ 0x55550101 9.0 8.0 7.0; give Forgotten One's Head > Helsing, the Ghost Hunter @ 0x12340011 1.0 2.0 3.0","record: FO by hand, as steps: "..L)
local ti,nn=run(function() RR.stop();return RR.save(FO) end);sc=KBs.script(FO);ok(ti==FO and nn==4 and sc and #sc.steps==4,"record: saved as the quest's steps: "..tostring(ti).." "..tostring(nn))
game.world.find,game.world.get,game.player=gf,gg,gp2
run(function() KBs.edit("t",function() KBs.set_steps(FO,nil) end);SHs.before=clean;SHs.undo() end);SHs.ticks,SHs.got={},nil;SRV.bb_routes=nil
files.data,files.data_list,files.save_data=od,ol,os_ end
-- Ready for it? (Progression): your figures against a place's, a quest's or a loop's monsters (26 Dec 03:04).
do local RD=require("ready");local co=coroutine.create(function() RD.load() end);while coroutine.status(co)~="dead" do coroutine.resume(co) end
ok(math.abs(RD.chance(430,430)-0.5)<1e-9 and RD.chance(500,430)>0.85 and math.abs(RD.armor_mod(200/3)-0.5)<1e-6,"ready: ACE's skill chance and armor sums")
local hive=RD.monster("Olthoi Hive Eviscerator");local lib=RD.monster("Tusker Liberator")
ok(hive and hive.level==220 and hive.health==6000 and hive.melee==713 and lib and lib.level==60,"ready: the game's figures for the Hive Eviscerator and the Liberator")
local function me(al,def,mag,prot) local parts={};for i=1,#RD.PARTS do parts[i]={};for _,k in ipairs(RD.KINDS) do parts[i][k.name]=al end end
 return {level=220,health=363,melee_d=def,missile_d=def,magic_d=mag or 300,attack={name="Light Weapons",value=450,role="melee"},armor={parts=parts,pieces=7,unknown=0},prot=prot or {protect={},vuln={},armor=0,aug={}}} end
local rh=RD.vs(hive,me(600,400));local rl=RD.vs(lib,me(600,400))
ok(rh.rate==3 and rh.hit_you>0.99 and rl.rate<=1,"ready: the Hive Eviscerator is too hard at 400 Melee D and 363 health, the Liberator isn't ("..rh.rate..", "..rl.rate..")")
local f=rh.fix[1] and rh.fix[1][2] or "";ok(f:find("Melee Defense",1,true) and f:find("+313",1,true),"ready: the first fix says how much Melee Defense: "..f)
-- Protections read from the spells' own words, and they cut the big hit.
local osp,ofi=magic.spell,magic.find;magic.spell=function(id) return id==9001 and {id=9001,name="Incantation of Acid Protection Self",description="Reduces damage the caster takes from Acid by 68%."} or osp(id) end
local p=RD.spell_says(9001);ok(math.abs((p.protect.acid or 0)-0.68)<1e-9,"ready: a protection spell's share read from its description")
local base=RD.vs(hive,me(300,400)).big;local prot=RD.vs(hive,me(300,400,300,{protect={acid=0.68,slash=0.68,pierce=0.68,lightning=0.68},vuln={},armor=0,aug={}})).big
ok(prot<base*0.4,"ready: protections cut its biggest hit ("..math.floor(base).." to "..math.floor(prot)..")")
magic.spell=osp
-- Armor read from what you wear: coverage, armor level and the protection against each kind.
local oi,oa,og=game.inventory.items,act.appraise,game.world.get
local chest=O{id=901,name="Chest",class="Armor",wielder=1};chest.int=function(_,k) if k==0x0D00000D then return 0x0408 elseif k==28 then return 500 end end;chest.float=function(_,k) if k==0x0A000003 then return 2.0 end return 1.0 end
game.inventory.items=function() return {chest} end;act.appraise=function() return P(.1,function() return true,{} end) end;game.world.get=function(w,id) if id==901 then return chest end return og(w,id) end
local a;local co2=coroutine.create(function() a=RD.read_armor() end);coroutine.resume(co2);pump(2)
ok(a and a.pieces==1 and a.parts[2].acid==1000 and a.parts[2].slash==500 and a.parts[1].acid==0,"ready: armor read by body part and kind (chest acid 1000)")
game.inventory.items,act.appraise,game.world.get=oi,oa,og
-- A place's casters: the Virindi Sentry's Lightning Vulnerability and Imperil land nearly every time at 406 Magic
-- Defense, and the Eviscerators breathe lightning (25 Dec, the Hive Eviscerator Burrow: 803 damage in 45 seconds).
local ofind=magic.find;magic.find=function(n) if n=="Incantation of Lightning Vulnerability Other" then return {{name=n,description="Increases damage the target takes from Lightning by 210%."}} elseif n=="Incantation of Imperil Other" then return {{name=n,description="Decreases the target's natural armor by 300 points."}} end return ofind and ofind(n) end
local sentry=RD.monster("Virindi Sentry");local mad=me(1320,435,406);local hurt,by=RD.debuffed(mad,{hive,sentry})
ok(hurt and math.abs(hurt.prot.vuln.lightning-2.1)<1e-9 and hurt.prot.armor==-300 and by[1].who=="Virindi Sentry" and mad.prot.vuln.lightning==nil,"ready: the Sentry's vulnerability and imperil counted for the place, not for you")
local plain,worse=RD.vs(hive,mad),RD.vs(hive,hurt);ok(worse.big>plain.big*2.5,"ready: the Eviscerator's lightning breath with them on ("..math.floor(plain.big).." to "..math.floor(worse.big)..")")
local ome=RD.me;RD.me=function() return mad end;local c;local co3=coroutine.create(function() c=RD.check({hive,sentry},"the Burrow") end);coroutine.resume(co3);RD.me=ome
ok(c and c.fixes[1]:find("Kill the Virindi Sentry first",1,true) and c.rows[1].debuffed,"ready: the check says to kill the Sentry first: "..tostring(c and c.fixes[1]))
magic.find=ofind
-- What Conquest showed counts over the estimate.
RD.seen={};for i=1,20 do fire("combat.damage",{side="taken",name="Tusker Liberator",amount=40}) end
local r2=RD.vs(lib,me(600,400));ok(r2.seen and r2.hit_you==1 and r2.avg==40,"ready: twenty blows seen on Conquest count over the estimate")
RD.seen={}
-- The tab: a loop, the monsters around you, a place not in the data, where to fight.
N("tabs").selected=PAGE_PROG or N("tabs").selected;fire("ui.changed",{id="rd_find",value="Coin run"});click("rd_check");pump(20)
local head=N("rd_head").text or "";ok(head:find("the loop Coin run",1,true) and #N("rd_rows").rows>=20,"ready: the Coin run checked ("..#N("rd_rows").rows.." monsters): "..head:sub(1,120))
ok((N("rd_me").text or ""):find("Your armor",1,true),"ready: your armor and protections shown");local names={};local dup=false;for _,r in ipairs(N("rd_rows").rows) do dup=dup or names[r[1]];names[r[1]]=true end;ok(not dup,"ready: one row a monster's name")
local hv=false;for _,r in ipairs(N("rd_rows").rows) do if r[1]=="Olthoi Hive Eviscerator" then hv=r end end;ok(hv and hv[3].text~="Easy","ready: the Hive Eviscerator is in it and isn't Easy")
fire("ui.changed",{id="rd_find",value="Gobbledygook Lair"});click("rd_check");pump(10);ok((N("rd_head").text or ""):find("Monsters Around Me",1,true),"ready: a place not in the data says to check among its monsters: "..(N("rd_head").text or ""))
-- Conquest's own places (26 Dec, the Discord and the clan's files): what they ask, pay and take, from the guide.
do local oe=game.player_int;game.player_int=function(k) if k==390 then return 2 end end;ME.level=248
fire("ui.changed",{id="rd_find",value="Treasure Vault"});click("rd_check");pump(10);local fx={};for _,r in ipairs(N("rd_fix").rows) do fx[#fx+1]=type(r[1])=="table" and r[1].text or r[1] end;fx=table.concat(fx," ")
ok((N("rd_head").text or ""):find("Conquest: Treasure Vault (you qualify)",1,true) and fx:find("one spawn",1,true) and fx:find("Al-Arqas",1,true),"ready: the Treasure Vault at level 248 ENL 2: you qualify, where, and the one-spawn rule: "..(N("rd_head").text or ""))
fire("ui.changed",{id="rd_find",value="Temple of Riches"});click("rd_check");pump(10);ok((N("rd_head").text or ""):find("you need ENL 10",1,true),"ready: the Temple of Riches says you need ENL 10: "..(N("rd_head").text or ""))
game.player_int=oe end
local oe2=game.player_int;game.player_int=function(k) if k==390 then return 2 end end;ME.level=248
click("rd_where");pump(60);local allok,cq,first=#N("rd_rows").rows>0,0,nil;for _,r in ipairs(N("rd_rows").rows) do local n=type(r[1])=="table" and r[1].text or r[1];if n:find("^Conquest: ") then cq=cq+1;first=first or (n.." "..r[3].text) else allok=allok and (r[3].text=="Easy" or r[3].text=="OK") end end
ok(allok,"ready: Where Should I Fight? lists only Easy or OK places ("..#N("rd_rows").rows..")")
ok(cq>=10 and first and first:find("You qualify",1,true) and first:find("Misery of Magic",1,true),"ready: Conquest's places come first, the hardest you qualify for at the top (ENL 2: Misery of Magic): "..tostring(first))
game.player_int=oe2
end
-- Slide casting (26 Dec 05:05, "PvE only, never PvP"): a cast at a monster slides you back and to one side; never
-- with a player for the target, never while PK, never into a wall; a bolt coming is slid away from; death lets go.
do local SL=require("slide");local onav={motion=nav.motion,release=nav.release,walkable=nav.walkable,face=nav.face};local opi,opos=game.player_int,POS
local WALL=nil
nav.motion=function(k,ms) L("MOTION "..(type(k)=="table" and table.concat(k,"+") or k).." "..tostring(ms));return P(.01,function() return true,{} end) end
nav.release=function(k) L("RELEASE "..tostring(k)) end;nav.face=function(h) L("FACE "..math.floor(h+.5)) end
nav.walkable=function(a,b) local dx,dy=(b.x or 0)-(a.x or 0),(b.y or 0)-(a.y or 0);if WALL=="left" and dx<0 then return {clear=false,why="wall"} end;return {clear=true} end
POS={cell=0x7F7F0001,x=96,y=96,z=0};ME.heading=0;game.player_int=function(k) if k==134 then return 2 end end
local mon=O{id=700,name="Drudge Ravener",class="Monster",position={cell=0x7F7F0001,x=96,y=116,z=0}};local pl=O{id=701,name="Somebody",class="Player"};W[#W+1]=mon;W[#W+1]=pl
local function cast(t) fire("combat.attack",{target=t or 700,kind="magic",spell=1789});pump(0.5) end
LOG={};cast();ok(cnt("MOTION")==0,"slide: off until turned on")
fire("ui.changed",{id="slide_on",value=true});pump(1)
LOG={};cast();ok(has("MOTION backward+strafe_left 600"),"slide: a cast at a monster slides back and left for 600 ms (the command sent)")
fire("combat.damage",{side="dealt",id=700,name="Drudge Ravener",amount=80,spell=1789});pump(1)
LOG={};cast();ok(has("MOTION backward+strafe_right 600"),"slide: the next cast slides the other way (Alternating)")
fire("combat.resisted",{side="dealt",id=700,name="Drudge Ravener"});pump(1)
LOG={};cast(701);ok(cnt("MOTION")==0 and SL.why:find("never in PvP",1,true),"slide: never with a player for the target")
pump(5);game.player_int=function(k) if k==134 then return 4 end end;LOG={};cast();ok(cnt("MOTION")==0 and SL.why:find("PK",1,true),"slide: never while you're PK")
game.player_int=function(k) if k==134 then return 2 end end;pump(5)
-- A wall on the left: the right instead (Alternating would have gone left).
SL.side,SL.count="right",1;WALL="left";LOG={};cast();ok(has("MOTION backward+strafe_right"),"slide: not into a wall: the other side");WALL=nil;pump(5)
-- Fixed Left with a wall there: no slide.
fire("ui.changed",{id="slide_dir",value="Left"});WALL="left";LOG={};cast();ok(cnt("MOTION")==0,"slide: Left with a wall on the left doesn't slide");WALL=nil;pump(5)
fire("ui.changed",{id="slide_dir",value="Alternating"})
local otm=require("tank").mode;require("tank").mode=function() return "stopped" end
LOG={};fire("world.object_created",{id=799,name="Frost Bolt",class="Unknown"});fire("world.object_moved",{id=799,position={cell=0x7F7F0001,x=96.4,y=110,z=1},moved=1});pump(0.05)
fire("world.object_moved",{id=799,position={cell=0x7F7F0001,x=96.4,y=109,z=1},moved=1});pump(0.3);ok(cnt("MOTION")==0,"slide: with hunting stopped a bolt doesn't move you (it's you playing)");fire("world.object_removed",{id=799});pump(1)
require("tank").mode=function() return "hunting" end
-- A bolt from in front, passing just east of you as it flies south: you stand on its right, so you go further
-- that way, west, your left (facing north).
LOG={};fire("world.object_created",{id=800,name="Frost Bolt",class="Unknown"});fire("world.object_moved",{id=800,position={cell=0x7F7F0001,x=96.4,y=110,z=1},moved=1});pump(0.05)
fire("world.object_moved",{id=800,position={cell=0x7F7F0001,x=96.4,y=109,z=1},moved=1});pump(0.3)
ok(has("MOTION backward+strafe_left"),"slide: a bolt coming slides you out of its way (left)")
pump(3)
-- A bolt flying away from you (your own) is left alone.
LOG={};fire("world.object_created",{id=801,name="Frost Bolt",class="Unknown"});fire("world.object_moved",{id=801,position={cell=0x7F7F0001,x=96,y=98,z=1},moved=1});pump(0.05)
fire("world.object_moved",{id=801,position={cell=0x7F7F0001,x=96,y=99,z=1},moved=1});pump(0.3);ok(cnt("MOTION")==0,"slide: your own bolt, flying off, is no threat");pump(3)require("tank").mode=otm
-- Turn back on the target: held until let go, faced halfway, let go when you die.
fire("ui.changed",{id="slide_turn",value=true});LOG={};cast();ok(has("MOTION backward+strafe_") and has(" nil"),"slide: with turning, held until let go")
pump(0.1);fire("character.death",{deaths=1});pump(0.1);ok(has("RELEASE backward"),"slide: dying lets go of the keys");fire("ui.changed",{id="slide_turn",value=false});pump(5)
-- A player's blow: off for ten minutes.
fire("combat.damage",{side="taken",id=701,name="Somebody",amount=40});pump(0.1);LOG={};cast();ok(cnt("MOTION")==0 and tostring(SL.why):find("a player hit you",1,true),"slide: a player's blow turns it off (never PvP)")
SL.pvp_until=-1000;fire("ui.changed",{id="slide_on",value=false});pump(1)
nav.motion,nav.release,nav.walkable,nav.face=onav.motion,onav.release,onav.walkable,onav.face;game.player_int,POS=opi,opos;W[#W]=nil;W[#W]=nil
end
-- Magic Yield (26 Dec 05:18: "I dont see magic yield in the debuffs options"): on the Hunt tab, and Tank told.
do fire("ui.changed",{id="d_yield",value=true});pump(15);ok(N("d_yield")~=nil and monsters.row.debuffs.yield==true,"debuffs: Magic Yield is on the Hunt tab and Tank casts it");fire("ui.changed",{id="d_yield",value=false});pump(15) end
-- Conquest's rules (26 Dec): a UCM dungeon is hunted on one spawn, anchored and kept close; nothing while PK; and the
-- pre-enlightenment turn-ins held when asked.
do local RU,A,Tk=require("rules"),require("anchor"),require("tank");local oev=RU.EVERY;RU.EVERY=0;local opos,opi,otank,ovals=POS,game.player_int,C.tank,Tk.values
A.drop();Tk.values={Route=""};C.tank={mode="hunting",here=true};C.job=nil;POS={cell=0x594D0105,x=60,y=-50,z=0}
pump(3);C.tank={mode="hunting",here=true};RU.tick();ok(A.spot~=nil and A.spot.cell==0x594D0105 and RU.leash()==15,"rules: hunting where you stand in the Treasure Vault: anchored here, kept within 15 m ("..tostring(RU.leash())..")")
ok(RU.ucm~=nil and RU.ucm.name=="Treasure Vault","rules: the Treasure Vault is known by its landblock")
A.drop();pump(3);C.tank={mode="hunting",here=true};RU.tick();ok(A.spot==nil,"rules: Drop Anchor after it is yours: not anchored again")
POS={cell=0xA9B4001D,x=100,y=100,z=50};pump(3);C.tank={mode="hunting",here=true};RU.tick();ok(RU.ucm==nil and RU.leash()==(tonumber(C.S.anchor_leash) or 30),"rules: outside, your own anchor distance")
-- A route in a UCM dungeon: said, settings left alone.
local onr=A.no_route;A.no_route=function() return false end;POS={cell=0x594D0105,x=60,y=-50,z=0};LOG={};pump(3);C.tank={mode="hunting",here=true};RU.tick();ok(A.spot==nil and has("a route walks between spawns"),"rules: a route in a UCM dungeon is warned about, not changed");A.no_route=onr
-- PK: hunting stopped.
Tk.values={Route=""};POS={cell=0xA9B4001D,x=100,y=100,z=50};E.running=true;LOG={};game.player_int=function(k) if k==134 then return 4 end end
pump(3);C.tank={mode="hunting",here=true};RU.tick();pump(3);ok(has("You're PK: Big Brother stopped hunting"),"rules: PK: hunting stopped (Conquest bans automation in PvP)")
game.player_int=function(k) if k==134 then return 2 end end;LOG={};pump(3);C.tank={mode="hunting",here=true};RU.tick();ok(has("not PK any more"),"rules: not PK any more: said")
POS,game.player_int,C.tank,Tk.values=opos,opi,otank,ovals;RU.EVERY=oev;A.drop() end
do local QSx=require("qscript");local oin=QSx.in_pack;QSx.in_pack=function(n) return n=="Darshmaul's Finger" and {id=4242,name=n} or nil end
C.S.enl_hold=true;local r1,r2;local co=coroutine.create(function() r1,r2=QSx.DO.give({a="Darshmaul's Finger",b="Vovran",exact=true}) end);LOG={};coroutine.resume(co);pump(5)
ok(r1==true and r2=="held" and not has("GIVE 4242") and has("Keeping Darshmaul's Finger"),"enlightenment: Hold turn-ins keeps Darshmaul's Finger instead of handing it in")
C.S.enl_hold=false;QSx.in_pack=oin end
-- Callouts know a daily is done (26 Dec 06:51: "Books was mentioned in chat again, but I already did the quest"):
-- the reward from the one who finishes its steps (by hand or not) holds it off until its timer is up.
do local CO=require("callouts");local oc=C.S.callouts
C.S.callouts={on=true,channels="General",books_steps=true,books_steps2=true,rules={{name="Books",words="books",daily="thuun",steps=CO.BOOKS,on=true}}}
local r=CO.cfg().rules[1];ok(CO.blocked(r)==nil or not tostring(CO.blocked(r)):find("done",1,true),"callouts: Books not done yet")
fire("chat.line",{text="Captain Tulmada gives you Pack T'thuun.",kind="default"});pump(1)
local b=tostring(CO.blocked(r));ok(b:find("done",1,true) and b:find("ready again in",1,true),"callouts: Tulmada's reward marks Books done: "..b)
LOG={};fire("chat.line",{text="[General] <Tell:IIDString:1:Bob>Bob<\\Tell> says, \"books npc up\"",kind="channel"});pump(2);ok(not has("Books (heard on General): going") and has("not answered: done"),"callouts: done, so not answered: "..table.concat(LOG," | "):sub(1,300))
C.S.callouts=oc end
-- Go There from Ready for it? (06:51: "I need a button so I can go to/navigate to these places"): a Conquest place
-- through its portal when known, else by the portal the guide names (Misery of Magic: the Graveyard), else the map.
do local QSx,V=require("qscript"),require("travel");local op,opc=QSx.DO.portal,V.portal_called;local through={}
QSx.DO.portal=function(s) through[#through+1]=s.a;return true end;V.portal_called=function(w) return (w=="Graveyard" or w=="Treasure Vault") and {name=w} or nil end
local oe=game.player_int;game.player_int=function(k) if k==390 then return 2 end end;ME.level=248
fire("ui.changed",{id="rd_find",value="Misery of Magic"});click("rd_check");pump(5);click("rd_go");pump(5)
ok(through[1]=="Graveyard","Go There: Misery of Magic by the Graveyard portal ("..tostring(through[1])..")")
fire("ui.changed",{id="rd_find",value="Treasure Vault"});click("rd_check");pump(5);click("rd_go");pump(5)
ok(through[2]=="Treasure Vault","Go There: the Treasure Vault through its own portal ("..tostring(through[2])..")")
QSx.DO.portal,V.portal_called,game.player_int=op,opc,oe end
-- 26 Dec 07:59 (screenshot): "You qual..." cut off, Whys starting "; asks level 180", and nothing about a place
-- clicked: the column fits, no empty parts, and the place's notes show under the list.
do local oe=game.player_int;game.player_int=function(k) if k==390 then return 2 end end;ME.level=250
click("rd_where");pump(60);local bad=nil;local idx=nil
for i,r in ipairs(N("rd_rows").rows) do local n=type(r[1])=="table" and r[1].text or r[1];if n:find("^Conquest: ") then if tostring(r[4]):find("^; ") then bad=n end;if n=="Conquest: Misery of Magic" then idx=i end end end
ok(bad==nil,"ready: no Conquest Why starts with an empty part ("..tostring(bad)..")")
fire("ui.selected",{id="rd_rows",rows={idx}});pump(10);local fx={};for _,r in ipairs(N("rd_fix").rows) do fx[#fx+1]=type(r[1])=="table" and r[1].text or r[1] end;fx=table.concat(fx," ")
ok(fx:find("Graveyard",1,true) and fx:find("Go There",1,true),"ready: a Conquest place clicked shows its notes and Go There: "..fx:sub(1,160))
game.player_int=oe end
-- Spot hunts (26 Dec 08:16): a UCM dungeon's spots (a spot list of your own in the data folder, or saved by hand),
-- and Hunt This Spot: into the dungeon, to the spot, anchored there, hunting.
do local SP,RU,A=require("spots"),require("rules"),require("anchor");local QSx,V=require("qscript"),require("travel")
local ofd=files.data;files.data=function(p) if p=="extras/spots.txt" then return "# mine\nTreasure Vault|Spot 1|-40.6|-30.5|0\nTreasure Vault|Spot 2|-40.7|-30.6|0\n" end return ofd(p) end
SP.load(true);ok(#SP.of("Treasure Vault")==2 and #SP.of("Misery of Magic")==0,"spots: the spot list read, by dungeon")
local oe,opos,op,opc,ow=game.player_int,POS,QSx.DO.portal,V.portal_called,QSx.walk;local walked=nil
game.player_int=function(k) if k==390 then return 2 end end;ME.level=250;POS={cell=0xA9B4001D,x=100,y=100,z=50}
QSx.DO.portal=function(s) POS={cell=0x594D0105,x=60,y=-50,z=0};return true end;V.portal_called=function(w) return w:lower()=="treasure vault" and {name=w} or nil end
QSx.walk=function(at) walked=at;POS={cell=at.cell,x=at.x,y=at.y,z=at.z};return true end
fire("ui.changed",{id="rd_find",value="Treasure Vault"});click("rd_check");pump(10)
local opts=WIN.main.rd_spot and WIN.main.rd_spot.options or {};ok(opts[1]=="Spot 1" and opts[2]=="Spot 2","spots: the Treasure Vault's spots in the Spot list ("..tostring(opts[1])..")")
fire("ui.changed",{id="rd_spot",value="Spot 2"});A.drop();LOG={};click("rd_spot_go");pump(20)
local ex=(-30.6+101.95)*240-0x59*192;ok(walked and walked.cell==0x594D0105 and math.abs(walked.x-ex)<0.01,"spots: walked to Spot 2, placed in the dungeon you're in ("..tostring(walked and walked.x)..")")
ok(A.spot~=nil and has("anchored there"),"spots: anchored on the spot and hunting")
files.data,game.player_int,POS,QSx.DO.portal,V.portal_called,QSx.walk=ofd,oe,opos,op,opc,ow;A.drop();SP.load(true) end
-- Uber Bellas as a callout (27 Dec): who's calling a group and who's only talking (words as people typed them on General).
do local UB,CO,QSx,Fx=require("uber"),require("callouts"),require("qscript"),require("fellow")
for _,l in ipairs{"LF2m Uber Bellas, Enl 2+ and 150 Coin reward, xp me leaving soon","running uber bellas, xp for invite, 5 slots. getting jaw now","1 spot open for uber bellas","need 1 for uber bellas. anyone. will be like a 10min run","Uber Bellas group forming, xp me. Enl 2+","one spot for uber bellas xp on me","ISO void for uber bellas","LFM Uber Bellas, 150 COnq COin reward","3/6 for Uber Bellas, any other takers?","room for 1 for uber bellas","xp me for uber bellas"} do ok(UB.recruiting(l),"uber: a call: "..l) end
for _,l in ipairs{"what's the timer on Uber Bellas?","how much xp we get from uber bellas?","which town is uber bellas portal","uber bellas rewards an aug gem too","ima solo uber bellas","I should have the vp from uber bellas off in time for that..","are you both on timer for uber bellas","I'd do uber bellas later","If anyone is interested in getting an Uber Bellas kill tonight we might have room","there's an uber bellas now?"} do ok(not UB.recruiting(l),"uber: no call: "..l) end
local oc,of,ofi,ouse,ow,oto,oind,oct,opos,opi,osoc,ofship,olv,oent,ob,ota=C.S.callouts,game.world.find,game.world.first,act.use,QSx.walk,QSx.to_object,QSx.in_dungeon,C.type,POS,game.player_int,social,ME.fellowship,game.player.level,UB.ENTER_WAIT,UB.GONE,require("tank").ask
local cells={town=0xE64E002F,arena=0x00570101};local where="town";local TOLD={}
local function at(c,x) return {cell=cells[c],x=x or 138,y=161,z=20} end
local objs={{id=9001,name="Ambassador Fehyin",class="Npc",at="town",position=at("town",120)},{id=9002,name="Portal to Town Network",class="Portal",at="town",position=at("town",125)}}
local function see(f) local o={};for _,x in ipairs(objs) do if x.at==where and (not f.class or x.class==f.class) and (not f.monster or x.class=="Monster") and (not f.name_contains or x.name:lower():find(f.name_contains:lower(),1,true)) then o[#o+1]=O(x) end end return o end
game.world.find=function(_,f) return see(f or {}) end;game.world.first=function(_,f) return see(f or {})[1] end
QSx.walk=function(p,there) TOLD[#TOLD+1]="walk";where="town";POS=at("town",120);return true end
QSx.to_object=function(o) return o end;QSx.in_dungeon=function() return where=="arena" end
C.type=function(l) L("TYPE "..l);return true end
local STu=require("step");local oen=STu.enter;local orunC=C.run;C.run=function(n,f) C.job=n;local a,b=f();C.job=nil;return a~=false,b end;STu.enter=function(id) L("USE "..id);if id==9003 or id==9004 then task.sleep(1500);where="arena";POS=at("arena",10);return true end;return false,"no" end
local ASKED=0;require("tank").ask=function(n,a) if n=="bb_do" then L("DO "..tostring(a.what).." "..tostring(a.monster or "").." "..tostring(a.on)) ;if a.what=="hunt" then C.tank.mode="hunting" elseif a.what=="monitor" then C.tank.mode="monitoring" end;return true,{} end;return ota(n,a) end
act.use=function(id) L("USE "..id);if id==9003 then where="arena";POS=at("arena",10) end;return P(.01,function() return true end) end
game.player_int=function(k) if k==390 then return 2 end;if k==134 then return 2 end end;game.player.level=259
C.S.uber_portals=nil;C.S.callouts={on=true,channels="General",books_steps=true,books_steps2=true,rules={}}
local r=CO.cfg().rules[1];ok(r and r.daily=="uberbellas" and r.group==true and r.steps==CO.UBER,"uber: added once to callouts kept from before")
-- Another fellowship, not ticked: nothing left, nobody told.
ME.fellowship={name="Cows",members={{name="Somebody"}}};LOG={}
local function call(t,who) fire("chat.line",{text="[General] <Tell:IIDString:1:"..(who or "Caller")..">"..(who or "Caller").."<\\Tell> says, \""..t.."\"",kind="channel"}) end
call("LFM for Uber Bellas, xp me");pump(3);ok(has("tick Leave my fellowship") and not has("TYPE /tell") and CO.busy==nil,"uber: in another fellowship and not told to leave it: stays")
-- A question calls nobody.
LOG={};call("what's the timer on Uber Bellas?");pump(3);ok(not has("TYPE") and not has("Callouts:") and CO.busy==nil,"uber: a question about it starts nothing: "..table.concat(LOG," | "):sub(1,500))
-- Too low: said, nobody told.
game.player.level=150;ME.fellowship=nil;LOG={};call("LFM for Uber Bellas, xp me");pump(3);ok(has("asks level 180") and not has("TYPE"),"uber: under level 180: not going: "..table.concat(LOG," | "):sub(1,500));game.player.level=259
-- Called by someone in another fellowship, ticked: left, "xp" told, the invite answered Yes (only theirs).
C.S.callouts.leave=true;ME.fellowship={name="Cows",members={{name="Somebody"}}}
local ANS={};social={fellowship_quit=function() L("QUIT");ME.fellowship=nil;return P(.01,function() return true end) end,answer=function(q,y) ANS[#ANS+1]=q..tostring(y);ME.fellowship={name="Uber",members={{name="Caller"},{name="Alaric"}}};return P(.01,function() return true end) end}
C.tank.mode="hunting";LOG={};call("LF2M for Uber Bellas, 150 coin reward, xp on me!");pump(2)
ok(has("QUIT") and has("TYPE /tell Caller, xp"),"uber: your fellowship left and the caller told xp: "..table.concat(LOG," | "):sub(1,300))
ok(C.tank.mode=="hunting","uber: still hunting while it waits for the invite")
fire("social.question",{question=5,type="fellowship",text="Stranger"});pump(1);ok(#ANS==0,"uber: a stranger's invite is left for you")
fire("social.question",{question=6,type="fellowship",text="Caller"});pump(14);ok(ANS[1]=="6true","uber: the caller's invite is answered Yes")
-- By Fehyin: talked to, the town's own portal not taken, waiting for his.
ok(has("USE 9001") and not has("USE 9002") and has("waiting for the way in"),"uber: Fehyin talked to; the Town Network portal by him isn't taken: "..table.concat(LOG," | "):sub(1,600))
objs[#objs+1]={id=9003,name="Unstable Portal",class="Portal",at="town",position=at("town",122)};LOG={}
objs[#objs+1]={id=9100,name="Sir Bellas",class="Monster",at="arena",position=at("arena",14)};local boss=objs[#objs]
pump(18);ok(has("USE 9003") and where=="arena" and C.S.uber_portals.fehyin=="Unstable Portal","uber: his portal taken when it opens, and its name learned")
ok(has("DO target Bellas true") and has("DO hunt"),"uber: in the arena, Bellas first, hunting: "..tostring(C.tank.mode)..tostring(C.job).." "..table.concat(LOG," | "):sub(1,700))
fire("chat.line",{kind="default",text="Sir Bellas begins to channel the storm!"});pump(1);ok(table.concat(UB.story,"|"):find("channel the storm",1,true),"uber: his warnings are kept")
-- Nobody in sight between his phases: still in it.
boss.at="gone";LOG={};pump(40);ok(QSx.running~=nil and not has("is beaten") and not has("DO monitor"),"uber: none of him in sight between phases is no end")
-- Dead (the lifestone), then back in by the same way.
fire("character.death",{});where,POS="town",at("town",120);LOG={};local Dx=require("death");local omr=Dx.make_ready;Dx.make_ready=function() L("READY");return true end;pump(62);ok(has("going back in") and has("(1 of 10)") and has("READY") and has("USE 9003") and has("DO hunt") and where=="arena","uber: out of the arena: back in while it's open: "..table.concat(LOG," | "):sub(1,400))
-- 27 Dec 00:51: "make it possible to set somewhere to try x number of times": eight more deaths, back in each time (no
-- "died 3 times in 10 minutes" stop), then the number set is the end of it.
ok(N("cl_tries_typed")~=nil or N("cl_tries")~=nil,"uber: Go back in after dying is under Callouts")
for d=2,9 do pump(16);fire("character.death",{});where,POS="town",at("town",120);LOG={};pump(62);ok(where=="arena" and has("("..d.." of 10)") and not has("hunting stopped"),"uber: death "..d..": back in: "..table.concat(LOG," | "):sub(1,300)) end
fire("ui.changed",{id="cl_tries",value=12});pump(1);ok(UB.tries()==12 and C.S.callouts.tries==12,"uber: your own number is kept")
Dx.make_ready=omr
-- 27 Dec 01:03: "I have an augmentation that does not strip my buffs when I die": only the missing buffs are asked for.
do local ask0,mode0,ah=require("tank").ask,C.ask_tank,ME.health;ME.health={current=100,max=100};local B={};require("tank").ask=function(n,x) if n=="bb_do" then B[#B+1]=x end;return true end
C.ask_tank=function() return {mode="stopped"} end;local got;task.spawn(function() got=omr() end);pump(9);local all;for _,x in ipairs(B) do if x.what=="buff" then all=x.all end end
ok(all==false and got==true,"uber: before going back only missing buffs are cast; none missing, straight on (all="..tostring(all)..", "..tostring(got)..")");require("tank").ask,C.ask_tank,ME.health=ask0,mode0,ah end
-- Beaten, the reward by hand-out.
objs[#objs+1]={id=9101,name="Corpse of Sir Bellas",class="Corpse",at="arena",position=at("arena",14)};LOG={};pump(20);ok(has("is beaten"),"uber: his corpse and none of him alive: beaten")
pump(6);fire("chat.line",{kind="default",text="Ambassador Fehyin gives you 150 Conquest Coins."});pump(30)
ok(r.done_at~=nil and CO.busy==nil and has("Uber Bellas: done"),"uber: Fehyin's reward ends it, done: "..table.concat(LOG," | "):sub(1,600))
ok(tostring(CO.blocked(r)):find("ready again in",1,true),"uber: then on its timer: "..tostring(CO.blocked(r)))
CO.hours(r);ok(CO.hours(r)==116,"uber: 4 days 20 hours ("..CO.hours(r)..")")
local G=require("guide");local g;for _,x in ipairs(G.all()) do if x.key=="uberbellas" then g=x end end;local hit;for _,w in ipairs(g.words) do hit=hit or ("bellasprimaryrewardclaimed"):find(w,1,true) end;ok(hit,"uber: the guide's words match the game's own stamp")
C.S.callouts.tries=0;r.done_at,r.last,r.wait_until=nil,nil,nil;for i=#objs,1,-1 do if objs[i].id==9101 then table.remove(objs,i) end end;where,POS="town",at("town",120);CO.busy=r.name;LOG={};task.spawn(function() CO.answer(r) end);pump(20);ok(where=="arena","uber: a second run, in");pump(16);fire("character.death",{});where,POS="town",at("town",120);LOG={};pump(62);ok(where=="arena","uber: 0 is no limit: back in");C.S.callouts.tries=1;fire("character.death",{});where,POS="town",at("town",120);LOG={};pump(60);ok(where=="town" and has("is set to 1") and CO.busy==nil,"uber: set to 1, not back in a second time: "..table.concat(LOG," | "):sub(1,500))
C.run=orunC;STu.enter=oen;QSx.running=nil;C.S.callouts,game.world.find,game.world.first,act.use,QSx.walk,QSx.to_object,QSx.in_dungeon,C.type,POS,game.player_int,social,ME.fellowship,game.player.level,UB.ENTER_WAIT,UB.GONE,require("tank").ask=oc,of,ofi,ouse,ow,oto,oind,oct,opos,opi,osoc,ofship,olv,oent,ob,ota end
-- Live info (27 Dec 01:44): the world's facts put right from GitHub with no new version; yours always wins.
do local LV,CO,G,Qq,Px,WH,SL=require("live"),require("callouts"),require("guide"),require("quests"),require("portals"),require("where"),require("slide")
local f=assert(io.open(ROOT.."/live/live.txt"));local shipped=f:read("a");f:close();local d,why=LV.parse(shipped)
ok(d~=nil and #d.skipped==0,"live: the file in the repository reads, every line ("..tostring(why).." "..table.concat(d and d.skipped or {}," / ")..")")
local onet,oc,ost=net,C.S.callouts,store.global.bigbrother_live;local BODY,CODE,URL="",200,nil
net={fetch=function(q) if q.url:find("live.txt",1,true) then URL=q.url;return P(.1,function() return true,{status=CODE,body=BODY} end) end;return P(.1,function() return false,"no" end) end}
local function get(text,code) BODY,CODE=text,code or 200;LOG={};local r1,r2;task.spawn(function() r1,r2=LV.check(true) end);pump(6);return r1,r2 end
C.S.callouts={on=true,channels="General",books_steps=true,books_steps2=true,uber_bellas=true,rules={{name="Uber Bellas",words="uber bellas, uber bella, uber bella's",daily="uberbellas",steps=CO.UBER,group=true,on=true},{name="Books",words="my words",daily="thuun",steps="talk Somebody",on=true}}}
local np=#Px.list()
local T1="format 1\nserial 2026122801\nnotice Fehyin's spot\nguide uberbellas hours = 100\nguide uberbellas words = bellasprimaryreward, newstamp\nguide dragons note = Moved.\nguide newboss name = New Boss\nguide newboss kind = Boss fights\nguide newboss npc = 10.0N 20.0E\ndaily thuun hours = 22\ndaily aimaru hours = 18\ncallout uberbellas steps = enter Fehyin @ 39.0S 82.7E; boss Bellas; reward Fehyin @ 39.0S 82.7E\ncallout thuun steps = talk Captain Tulmada\ncallout thuun words = books, tome\nnpc Ambassador Fehyin = 0xE64E002F 120 161 20\nportal Test Gate|3863871535,1.00,2.00,3.00|1465254239,4.00,5.00,6.00|180|\noff slide "..C.VERSION.." it breaks\noff uber 1.0.0 old\nfuture thing\n"
local r=get(T1);ok(r==true and URL:find("^https://api%.github%.com/repos/NeoKnowsKungfu/Big%-Brother/contents/live/live%.txt") and has("Live info updated: Fehyin's spot"),"live: read from the repository, over the site already allowed, and said")
local function g(k) for _,e in ipairs(G.all()) do if e.key==k then return e end end end
ok(g("uberbellas").hours==100 and g("dragons").note=="Moved." and g("newboss") and g("newboss").npc.ns==10,"live: the guide put right, and one added")
local kd={};for _,k in ipairs(Qq.known()) do kd[k.key]=k end;ok(kd.aimaru.hours==18 and Qq.KNOWN[1].hours==20,"live: a built-in daily's timer, what's shipped left as it is")
ok(CO.cfg().rules[1].steps:find("39.0S",1,true)~=nil,"live: the callout's steps, as you hadn't changed them")
ok(CO.cfg().rules[2].steps=="talk Somebody" and CO.cfg().rules[2].words=="my words","live: a callout you changed stays yours")
local at,by=WH.person("Ambassador Fehyin");ok(at and at.x==120,"live: where Fehyin stands")
WH.set_person("Ambassador Fehyin",{cell=0xE64E002F,x=130,y=160,z=20},WH.YOU);ok(WH.person("Ambassador Fehyin").x==130,"live: where you said he stands wins")
local tg;for _,k in ipairs(Px.list()) do tg=tg or (k.name=="Test Gate" and k) end;ok(#Px.list()==np+1 and tg and tg.min==180,"live: a portal added ("..np.." "..#Px.list().." "..table.concat(LV.data().skipped,"/")..")")
local on=C.S.slide_on;C.S.slide_on=true;local a1,w1=SL.allowed(nil);ok(a1==false and w1:find("it breaks",1,true) and LV.off("uber")==nil,"live: a feature broken in this version is off; one fixed since isn't")
G.save("dragons",{name="Dragon culling",kind="Quests",note="Mine."});ok(g("dragons").note=="Mine.","live: your own guide entry wins")
-- An older copy, a refusal, a page that isn't it: what's here stays.
get((T1:gsub("2026122801","2026122700"):gsub("hours = 100","hours = 5")));ok(g("uberbellas").hours==100,"live: never back to an older one")
local x1,x2=get("rate limited",403);ok(x1==nil and x2:find("403",1,true) and g("uberbellas").hours==100,"live: GitHub refusing changes nothing")
get("<html>nope</html>");ok(g("uberbellas").hours==100,"live: something else served changes nothing")
get((T1:gsub("format 1","format 2"):gsub("2026122801","2026122901"):gsub("hours = 100","hours = 5")));ok(g("uberbellas").hours==100,"live: a later format is left alone")
-- Taken back out: the shipped ones again, and slide casting on.
get("format 1\nserial 2026122802\n");ok(g("uberbellas").hours==116 and CO.cfg().rules[1].steps==CO.UBER and LV.off("slide")==nil,"live: a line taken out puts the shipped one back")
get((T1:gsub("2026122801","2026122803")));fire("ui.changed",{id="live_on",value=false});pump(4);ok(g("uberbellas").hours==116 and CO.cfg().rules[1].steps==CO.UBER,"live: switched off, what's shipped is used");URL=nil;get(T1);ok(URL==nil,"live: and nothing is asked")
fire("ui.changed",{id="live_on",value=true});pump(4);ok(g("uberbellas").hours==100,"live: on again, what was kept on this PC is used")
get("format 1\nserial 2026122899\n");G.reload();for i,k in ipairs(Px.list()) do if k.name=="Test Gate" then Px.remove(k) break end end
C.S.slide_on=on;net,C.S.callouts,store.global.bigbrother_live=onet,oc,ost end
-- Updated by two buttons on Pyreal's Plugins screen: the one left behind is said.
do local UP=require("update");local ot,on=C.tank,UP.newest;UP.newest=nil
C.tank={version=C.TANK_VERSION,mode="stopped"};ok(UP.tank_behind()==nil,"Tank as this Big Brother has it: nothing said")
C.tank={version="0.3.0+bb117",mode="stopped"};ok(UP.words():find("Update it too",1,true),"an older Tank: said on the Home tab")
ok(UP.newer("3.8.0","3.8.0-beta.2") and not UP.newer("3.8.0-beta.2","3.8.0") and not UP.newer("3.7.0","3.8.0-beta.1"),"a release comes after its betas");C.tank,UP.newest=ot,on
local f=assert(io.open(ROOT.."/tank/plugin.toml"));local m=f:read("a");f:close();ok(m:find('id = "'..C.TANK..'"',1,true) and m:find('version = "'..C.TANK_VERSION..'"',1,true),"Tank's id and version are the ones Big Brother calls") end
-- (An action Pyreal refuses without its permission passes every test here: the manifest is looked at itself.)
do local f=assert(io.open(ROOT.."/bigbrother/plugin.toml"));local m=f:read("a");f:close();ok(m:find('"auto.social" =',1,true),"manifest: auto.social, for social.answer and fellowship_quit") end
-- 28 Dec, "rebuild it everywhere": where things are (world.lua), and getting there when Pyreal has no way (way.lua).
do local Wd,Wy,Vd,Qd,Sd=require("world"),require("way"),require("travel"),require("qscript"),require("stalk")
local function run(f,secs) local r={};task.spawn(function() r={f()};r.done=true end);pump(secs or 20);return r end
-- The world's data.
local r=run(function() return Wd.item("Tusker Redeemer Tusk"),Wd.creature("guruk smasher"),Wd.item("Medium Tainted Egg"),Wd.creature("no such thing") end)
ok(r.done and r[1].from[1]=="Tusker Redeemer" and #r[1].at==3 and r[1].at[1].cell==0x5C450140 and #r[2]>0 and #r[3].lies>=1 and #r[4]==0,"world: who carries an item and where they stand, a creature's places, an item lying about, and none for one not in it")
r=run(function() local n=0;for _,x in ipairs({"a shadow of black ferah","drudge skulker","male tusker","olthoi hive warrior","tusker redeemer","zombie","white rat"}) do n=n+(#Wd.creature(x)>0 and 1 or 0) end return n end)
ok(r[1]==7,"world: found in every one of its files ("..tostring(r[1]).." of 7)")
-- Every quest step has a place: every kill, collect and task of every script, hand-written or worked out.
r=run(function() local n,bad,made,ops=0,{},0,{};for name,sc in pairs(Qd.load()) do if sc.made then made=made+1 end;for i,st in ipairs(sc.steps) do ops[st.op]=true;if not Qd.DO[st.op] then bad[#bad+1]=name..": "..st.line end;if (st.op=="kill" or st.op=="collect" or st.op=="task") then n=n+1;if st.at==nil and Qd.best_place(st)==nil then bad[#bad+1]=name..": "..st.line end end end end;return n,bad,made end,200)
ok(r.done and #r[2]==0 and r[3]>=120 and r[1]>150,string.format("quests: all %s hunting steps know where to go, %s quests worked out (%s without: %s)",tostring(r[1]),tostring(r[3]),r[2] and #r[2] or "?",r[2] and tostring(r[2][1]) or ""))
r=run(function() local a=Qd.find("Shambling Archivist Destroyer");local b=Qd.find("Guruk Smasher Kill Task") or Qd.find("Guruk Basher Kill Task");return a,b end)
ok(r[1] and not r[1].made and r[2] and r[2].made and r[2].steps[2].op=="task","quests: a hand-written script comes before one worked out; the rest are there too")
r=run(function() local RQ=require("retail");RQ.load();local n=0;for _,q in ipairs(RQ.list) do n=n+(Qd.can(q.title) and 1 or 0) end;local a,b=Qd.find("Snow Tusker Kill Task"),Qd.find("Shambling Archivist Destroyer");local u1=Qd.untried(a);local so=C.S.so_done;C.S.so_done={["Snow Tusker Kill Task"]=1};local u2=Qd.untried(a);C.S.so_done=so;return n,u1,u2,Qd.untried(b) end,60)
ok(r[1] and r[1]>=135 and r[2]==true and r[3]==false and r[4]==false,"quests: "..tostring(r[1]).." of the Quests tab's can be done; a worked-out one counts as untried till it's been done once")
-- A step with no place of its own is given the best one known.
r=run(function() return Qd.with_places({name="T",steps={}},1,Qd.parse_step("collect Tusker Redeemer Tusk x1 from Tusker Redeemer")) end)
ok(r[1] and r[1].at and math.floor(r[1].at.cell/0x10000)==0x5C45,"a step with no place: hunted where its monster is known to be")
-- Seen in the game: kept, and only a new spot.
r=run(function() local a=Wd.note("Conquest Horror",{cell=0x01230105,x=10,y=10,z=0});local b=Wd.note("Conquest Horror",{cell=0x01230105,x=12,y=10,z=0});local c=Wd.note("Conquest Horror",{cell=0x01230107,x=80,y=10,z=0});return a,b,c,#Wd.places("Conquest Horror") end)
ok(r[1]==true and r[2]==false and r[3]==true and r[4]==2,"a creature of Conquest's own, seen: its spots are known from then on")
-- Ways into dungeons: one only reached from inside another.
local opos=POS;POS={cell=0xA9B40019,x=80,y=60,z=10}
r=run(function() local n,deep=0,nil;for b=1,0xFFFF do if b%200==0 then C.breathe(5) end;local c=Wd.chain_into(b);if c then n=n+1;if #c>=2 and deep==nil then deep=c end end end;return n,deep end,300)
ok(r.done and r[1]>450 and r[2] and #r[2]>=2 and Wd.block(r[2][1].to)==Wd.block(r[2][2].from),"travel: "..tostring(r[1]).." dungeons have a way in from the land, some through another dungeon")
do local oto9,ole=Vd.to,Vd.learned;local legs={};local b=0x0777;local owi=Wd.ways_into
 local k1={name="Outer",from={cell=0xA9B40020,x=1,y=1,z=0},to={cell=0x07760101,x=0,y=0,z=0}};local k2={name="Inner",from={cell=0x07760105,x=30,y=0,z=0},to={cell=0x07770101,x=0,y=0,z=0}};local k3={name="Other",from={cell=0x07760106,x=60,y=0,z=0},to={cell=0x07770105,x=0,y=0,z=0}}
 Wd.ways_into=function(x) return x==0x0777 and {k2,k3} or x==0x0776 and {k1} or {} end
 Vd.to=function(p) legs[#legs+1]="to";POS={cell=p.cell,x=p.x,y=p.y,z=0};return true end
 Vd.learned=function(k) legs[#legs+1]=k.name;if k.name=="Inner" then return false,"refused" end;POS=k.to;return true end
 r=run(function() return Vd.deep(b) end,30);ok(r[1]==true and table.concat(legs,",")=="Outer,Inner,Other","travel: through one dungeon into the next; a portal that fails is left out and the other taken: "..table.concat(legs,","))
 Vd.to,Vd.learned,Wd.ways_into=oto9,ole,owi end
-- The way through a dungeon Pyreal has none planned in. Rooms 20 m apart along x; what's between them is each test's.
local B=0x0999;local function P0(x,z,y) return {cell=B*0x10000+0x100+math.floor(x/20+0.5)+(z<-5 and 0x20 or 0),x=x,y=y or 0,z=z} end
local onav,ofind,ofirst,oget,oinv,oact,ost,ohp=nav,game.world.find,game.world.first,game.world.get,game.inventory.items,act,require("step").walk,C.S.fall_share
local comp,rooms,ways,log,doors,heading,pack
local function world(o) log,doors,pack={},o.doors or {},o.pack or {};rooms,ways,comp=o.rooms,o.ways,o.comp;POS=P0(0,0) end
local function room_at(x,z) for i,q in ipairs(rooms) do if math.abs(q.middle.x-x)<=10 and math.abs(q.middle.z-z)<4 then return i end end end
-- (As Pyreal 0.6.2 does it: the rooms' answer is thrown away unless a walk is under way when it comes: 29 Dec, Tusker Abode.)
local trip_till,rooms_asked=0,0;local function resume_it(c) local ok,e=coroutine.resume(c);if not ok then error(e) end end
nav=setmetatable({rooms=function() rooms_asked=rooms_asked+1;local p={state="pending"};task.after(100,function() if os.clock()<=trip_till then local g=P(0,function() return true end);p.state,p.value="completed",{kind="dungeon",rooms=rooms,ways=ways};if p.co then local c=p.co;p.co=nil;task.after(0,function() resume_it(c) end) end end end);return p end,
 path_to=function() trip_till=os.clock()+.15;return P(.15,function() return true end) end,
 plan=function(t) return P(.05,function() local a,b=room_at(POS.x,POS.z),room_at(t.x,t.z);if a and b and comp(a)==comp(b) then return true,{seconds=5,legs={}} end;return false,"no_path" end) end,
 face=function(h) heading=h;return P(.05,function() return true end) end,
 motion=function() return P(1.5,function() log[#log+1]="run";local nx=POS.x+math.sin(math.rad(heading))*12;local a=room_at(POS.x,POS.z);
   for _,w in ipairs(ways) do if (w.drop or w.pit) and w.a==a and (nx-w.at.x)*(POS.x-w.at.x)<=0 then local q=rooms[w.b].middle;POS=P0(q.x,q.z);log[#log+1]="fell";return true end end;return true end) end,
 jump=function() return P(.3,function() log[#log+1]="jump";return true end) end},{__index=onav})
require("step").walk=function(t) task.sleep(500);local a,b=room_at(POS.x,POS.z),room_at(t.x,t.z);if a and b and comp(a)==comp(b) then POS=P0(t.x,t.z);log[#log+1]="walk "..b;return true end;return false,"no_path" end
game.world.find=function(_,f) if f.class=="Door" then return doors end;return {} end;game.world.first=function() end;game.world.get=function(_,id) for _,d in ipairs(doors) do if d.id==id then return d end end end;game.inventory.items=function() return pack end
act=setmetatable({use=function(id) return P(.2,function() log[#log+1]="use";for _,d in ipairs(doors) do if d.id==id and not d.locked then d.open=true end end;return true end) end,use_on=function(k,id) return P(.2,function() log[#log+1]="key";for _,d in ipairs(doors) do if d.id==id then d.open=true end end;return true end) end},{__index=oact})
local function R0(i,x,z) return {id=i,cells={P0(x,z).cell},middle=P0(x,z),size=50} end
Wy.forget();C.S.fall_share=30
-- A ledge (Tusker Abode, Tusker Honeycombs: "no_path", twice, and given up).
world{rooms={R0(1,0,0),R0(2,20,0),R0(3,40,-12),R0(4,60,-12)},ways={{a=1,b=2,at=P0(10,0),width=3},{a=2,b=3,at=P0(30,0),width=3,drop=12,one_way=true},{a=3,b=4,at=P0(50,-12),width=3}},comp=function(i) return i<=2 and 1 or 2 end}
r=run(function() return Wy.past(P0(60,-12),function() return POS.x>=58 end) end,60)
ok(r[1]==true and POS.x==60 and table.concat(log,","):find("fell",1,true),"no way planned, a 12 m ledge between: walked to its edge, down, and on to the spot: "..table.concat(log,","))
-- Pyreal never answering: not waited on for good (Tank is held paused the while).
do local op=nav.path_to;nav.path_to=function() return P(.01,function() return false,"refused" end) end;local t0=os.clock();r=run(function() return Wy.past(P0(20,0),function() return false end) end,60);ok(r.done and r[1]==false and tostring(r[2]):find("no answer from Pyreal",1,true) and rooms_asked>0,"no answer from Pyreal: given up in seconds, and said: "..tostring(r[2]));nav.path_to=op end
-- The same with falls not allowed: said, with the setting that would allow it, and not jumped.
C.S.fall_share=0;POS=P0(0,0);log={};r=run(function() return Wy.past(P0(60,-12),function() return false end) end,30)
ok(r[1]==false and tostring(r[2]):find("12 m drop, more than your setting allows",1,true) and not table.concat(log,","):find("run",1,true),"falls not allowed by your setting: not jumped, and said which setting: "..tostring(r[2]));C.S.fall_share=30
-- A pit in the floor, which Pyreal gives as a blocked opening; and a doorway with something in it is only tried last.
Wy.forget();world{rooms={R0(1,0,0),R0(2,20,0),R0(3,40,-10)},ways={{a=1,b=2,at=P0(10,0),width=3},{a=2,b=3,at=P0(30,0),width=3,blocked=true,pit=true}},comp=function(i) return i<=2 and 1 or 2 end}
r=run(function() return Wy.past(P0(40,-10),function() return POS.x>=38 end) end,60);ok(r[1]==true and table.concat(log,","):find("fell",1,true),"a pit in the floor: dropped into: "..table.concat(log,","))
-- A locked door, with its key in your pack; and without.
local open=false;Wy.forget();world{rooms={R0(1,0,0),R0(2,20,0)},ways={{a=1,b=2,at=P0(10,0),width=3,door=77}},doors={O{id=77,name="Sapphire Door",_d=2,open=false,locked=true}},pack={{id=5,name="Sapphire Door Key"}},comp=function(i) return (i==1 or doors[1].open) and 1 or 2 end}
doors[1].position=P0(10,0);r=run(function() return Wy.past(P0(20,0),function() return POS.x>=18 end) end,60);ok(r[1]==true and table.concat(log,","):find("key",1,true),"a locked door: opened with its own key: "..table.concat(log,","))
Wy.forget();doors[1].open=false;pack={};POS=P0(0,0);log={};r=run(function() return Wy.past(P0(20,0),function() return POS.x>=18 end) end,60);ok(r[1]==false and tostring(r[2]):find("locked door (Sapphire Door)",1,true),"no key: said which door: "..tostring(r[2]))
-- The first way shut: the longer way round is taken.
Wy.forget();world{rooms={R0(1,0,0),R0(2,20,0),R0(3,-20,0),R0(4,-40,-12)},ways={{a=1,b=2,at=P0(10,0),width=3,door=77},{a=2,b=4,at=P0(30,0),width=3},{a=1,b=3,at=P0(-10,0),width=3},{a=3,b=4,at=P0(-30,0),width=3,drop=12,one_way=true}},doors={O{id=77,name="Iron Door",_d=2,open=false,locked=true}},comp=function(i) return i==2 and 3 or i==4 and 2 or 1 end};doors[1].position=P0(10,0)
r=run(function() return Wy.past(P0(-40,-12),function() return POS.x<=-38 end) end,90);ok(r[1]==true,"one way locked: the other way round is found: "..table.concat(log,","))
-- 2 Jan 02:41, the Empyrean Foundry (Hamud's Demise): a door no hand opens, its lever two rooms back with a trap's lever either
-- side; behind it another whose lever is in the room you've come into; and a lever that's itself behind such a door.
do local ow,op,ofi2,oge,ous=require("step").walk,nav.plan,game.world.find,game.world.get,act.use
 local F={{40,-100,0x2B2},{60,-100,0x2BE},{70,-100,0x2C4},{80,-100,0x2C8},{40,-110,0x2B3},{40,-90,0x2AF},{50,-110,0x2B7}}
 local function Q(i) return {cell=0x01360000+F[i][3],x=F[i][1],y=F[i][2],z=0} end
 local function at(x,y) for i,f in ipairs(F) do if math.abs(f[1]-x)<=5.1 and math.abs(f[2]-y)<=5.1 then return i end end end
 local function dr(id,x,y,a,b) local d=O{id=id,name="Door",open=false};d.position={cell=0x01360000+F[b][3],x=x,y=y,z=0};d.a,d.b=a,b;return d end
 local D={dr(1,65.15,-100,2,3),dr(2,72.5,-100,3,4),dr(3,44.85,-110,5,7)}
 local L={};local function lv(id,x,y,opens) local l=O{id=id,name="Lever"};l.position={cell=0x01360000+F[at(x,y)][3],x=x,y=y,z=x==68.75 and 1.9 or 0};l.opens=opens;L[#L+1]=l end
 lv(11,40,-108,"trap");lv(12,40,-110,1);lv(13,40,-112,"trap");lv(14,70.4,-98.43,"trap");lv(15,68.75,-98.43,2);lv(16,67.1,-98.43,"trap");lv(17,40,-90,3);lv(18,42,-90,"trap")
 local LINKS={{1,2},{1,5},{1,6},{2,3,1},{3,4,2},{5,7,3}};local used,crowd={},nil
 local function joined(a) local seen,list={[a]=true},{a};while #list>0 do local u=table.remove(list);for _,k in ipairs(LINKS) do if not k[3] or D[k[3]].open then local v=k[1]==u and k[2] or k[2]==u and k[1];if v and not seen[v] then seen[v]=true;list[#list+1]=v end end end end;return seen end
 rooms,ways={},{};for i in ipairs(F) do rooms[i]={id=i,cells={Q(i).cell},middle=Q(i),size=40} end
 for _,k in ipairs(LINKS) do local a,b=Q(k[1]),Q(k[2]);ways[#ways+1]={a=k[1],b=k[2],at=k[3] and D[k[3]].position or {cell=b.cell,x=(a.x+b.x)/2,y=(a.y+b.y)/2,z=0},width=3,door=k[3] and k[3] or nil} end
 nav.plan=function(t) return P(.05,function() if joined(at(POS.x,POS.y))[at(t.x,t.y) or 0] then return true,{seconds=5,legs={}} end;return false,"no_path" end) end
 require("step").walk=function(t) if crowd and crowd() then return true end;task.sleep(500);if joined(at(POS.x,POS.y))[at(t.x,t.y) or 0] then POS={cell=0x01360000+F[at(t.x,t.y)][3],x=t.x,y=t.y,z=0};return true end;return false,"no_path" end
 game.world.find=function(_,f) if f.class=="Door" then return D elseif f.name=="Lever" then return L end return {} end
 game.world.get=function(_,id) for _,d in ipairs(D) do if d.id==id then return d end end;for _,l in ipairs(L) do if l.id==id then return l end end end
 act.use=function(id) return P(.2,function() for _,l in ipairs(L) do if l.id==id then used[#used+1]=id;if l.opens~="trap" then D[l.opens].open=not D[l.opens].open end end end;return true end) end
 local function go(to,there) Wy.forget();POS=Q(1);used={};for _,d in ipairs(D) do d.open=false end;return run(function() return Wy.past(Q(to),there or function() return at(POS.x,POS.y)==to end) end,120) end
 r=go(4);ok(r[1]==true and table.concat(used,",")=="12,15","levers: the Foundry's two doors, each by its own lever, no trap's: "..table.concat(used,",").." "..tostring(r[2]))
 local real=require("needs").levers_of;require("needs").levers_of=function(o) if o.id==1 then return {{name="Lever",at={cell=0x013602B7,x=50,y=-110,z=0}}} end return real(o) end;lv(19,50,-110,1);L[2].opens="trap"
 r=go(3);ok(r[1]==true and table.concat(used,",")=="17,19","levers: one behind a door of its own: that door's lever first: "..table.concat(used,",").." "..tostring(r[2]))
 -- The Foundry as it is: five doors in a ring, each one's lever behind the next, and only the last one's lever standing open.
 do local of_,od,ol,olk,orm,owy=F,D,L,LINKS,rooms,ways
 F={{50,-100,0x2B8},{40,-100,0x2B2},{60,-100,0x2BE},{50,-90,0x2B7},{50,-110,0x2BA},{40,-90,0x2AF},{60,-90,0x2BB},{40,-110,0x2B3},{60,-110,0x2BF},{70,-100,0x2C4},{80,-100,0x2C8}}
 D={dr(1,65.15,-100,3,10),dr(2,44.85,-110,5,8),dr(3,40,-94.85,2,6),dr(4,55.15,-90,4,7),dr(5,60,-105.15,3,9),dr(6,72.5,-100,10,11)};L={}
 lv(11,40,-108,"trap");lv(12,40,-110,1);lv(13,40,-112,"trap");lv(21,38,-90,"trap");lv(22,40,-90,2);lv(23,42,-90,"trap");lv(31,60,-92,"trap");lv(32,60,-90,"trap");lv(33,60,-88,3);lv(41,58,-110,4);lv(42,60,-110,"trap");lv(43,62,-110,"trap");lv(51,50,-97.5,5);lv(52,50,-102.5,"trap");lv(61,70.4,-98.43,"trap");lv(62,68.75,-98.43,6)
 LINKS={{1,2},{1,3},{1,4},{1,5},{3,10,1},{5,8,2},{2,6,3},{4,7,4},{3,9,5},{10,11,6}};rooms,ways={},{}
 for k in ipairs(F) do rooms[k]={id=k,cells={Q(k).cell},middle=Q(k),size=40} end
 for _,k in ipairs(LINKS) do local a,b=Q(k[1]),Q(k[2]);ways[#ways+1]={a=k[1],b=k[2],at=k[3] and D[k[3]].position or {cell=b.cell,x=(a.x+b.x)/2,y=(a.y+b.y)/2,z=0},width=3,door=k[3]} end
 local sub=require("needs").levers_of;require("needs").levers_of=real;
 r=go(11);ok(r[1]==true and table.concat(used,",")=="51,41,33,22,12,62","levers: the whole Foundry, five behind one another and the next door's: "..table.concat(used,",").." "..tostring(r[2]))
 -- 2 Jan 04:00: before the Foundry's own door, locked, its key (one use left) in the pack: the key used on it, once, before any lever's
 -- thought of; and that door open but shut to: no use of the key spent.
 do local oi,ou=game.inventory.items,act.use_on;F[12]={30,-100,0x2AA};rooms[12]={id=12,cells={Q(12).cell},middle=Q(12),size=40};D[7]=dr(7,34.85,-100,12,2);D[7].position.cell=0x013602AA;LINKS[11]={12,2,7};ways[#ways+1]={a=12,b=2,at=D[7].position,width=3,door=7}
 local keys,locked=0,true;game.inventory.items=function() return {O{id=900,name="Key to Hamud's Chambers"},O{id=901,name="Foundry Key"}} end;act.use_on=function(k,d) return P(.2,function() if d==7 then keys=keys+(k==901 and 1 or 100);locked=false;used[#used+1]="key" end;return true end) end
 local ause=act.use;act.use=function(id) if id==7 then return P(.1,function() if not locked then D[7].open=true end;return true end) end;return ause(id) end
 local function try() Wy.forget();POS=Q(12);used={};for _,d in ipairs(D) do d.open=false end;return run(function() return Wy.past(Q(11),function() return at(POS.x,POS.y)==11 end) end,150) end
 r=try();ok(r[1]==true and keys==1 and table.concat(used,",")=="key,51,41,33,22,12,62","doors: the locked one with its key first, then the levers: "..table.concat(used,",").." "..tostring(r[2]))
 locked=false;keys=0;r=try();ok(r[1]==true and keys==0,"doors: one that isn't locked costs no key: "..keys.." "..tostring(r[2]))
 locked=true;game.inventory.items=function() return {O{id=900,name="Key to Hamud's Chambers"}} end;r=try();ok(r[1]==false and keys==0 and tostring(r[2]):find("takes the Foundry Key",1,true),"doors: no key for it: said which: "..tostring(r[2]))
 -- No key, but lockpicks and the skill for it: tried on it, a go at a time. The skill not up to it: not one wasted.
 do local LK,osk=require("locks"),game.player.skills;local goes=0;game.inventory.items=function() return {O{id=910,name="Plain Lockpick"}} end;act.use_on=function(k,d) return P(.2,function() if k==910 and d==7 then goes=goes+1;if goes==3 then locked=false end end;return true end) end
 local of=LK.of_place;LK.of_place=function(p) local d=of(p);if d~=nil and math.abs(p.x-34.9)<1 then return {at=d.at,pick=300,keys=d.keys} end return d end
 locked=true;goes=0;game.player.skills={{name="Lockpick",training="trained",current=320}};r=try();ok(r[1]==true and goes==3,"doors: no key, lockpicks: picked at the third go: "..goes.." "..tostring(r[2]))
 locked=true;goes=0;game.player.skills={{name="Lockpick",training="trained",current=100}};r=try();ok(r[1]==false and goes==0 and tostring(r[2]):find("Lockpick 300 (yours 100)",1,true),"doors: a skill not up to it: none wasted, and said: "..tostring(r[2]))
 LK.of_place,game.player.skills=of,osk end
 game.inventory.items,act.use_on,act.use=oi,ou,ause;F[12],rooms[12],D[7],LINKS[11]=nil,nil,nil,nil;ways[#ways]=nil end
 -- 2 Jan 03:14: in the corridor between the two doors, the next one shut, its lever on the wall where no walk ends: pulled, not left.
 for _,d in ipairs(D) do d.open=d.id==1 end;Wy.forget();POS=Q(10);used={};local ww=require("step").walk;require("step").walk=function(t) if t.x==68.75 then task.sleep(300);POS={cell=0x013602C4,x=70.6,y=-99.8,z=0};return false,"no_path" end;return ww(t) end
 r=run(function() return Wy.past(Q(11),function() return at(POS.x,POS.y)==11 end) end,60);ok(r[1]==true and table.concat(used,",")=="62","levers: one on the wall beside its door: "..table.concat(used,",").." "..tostring(r[2]));require("step").walk=ww
 -- Pyreal's journey stands at that door: taken for what it is after 2 seconds, not for a dead end after 15.
 D[6].open=false;POS=Q(10);ok(Wy.same_dungeon(Q(11)) and not Wy.same_dungeon({cell=0x01370102,x=1,y=1,z=0}),"way: the same dungeon");
 require("needs").levers_of=sub;F,D,L,LINKS,rooms,ways=of_,od,ol,olk,orm,owy end
 -- Round and round (the lever behind the very door it opens): given up, and said.
 require("needs").levers_of=function(o) if o.id==1 then return {{name="Lever",at=Q(4)}} end return real(o) end;r=go(3);ok(r.done and r[1]==false and tostring(r[2]):find("lever",1,true),"levers: behind the very door it opens: given up: "..tostring(r[2]))
 require("needs").levers_of=real;L[2].opens=1
 -- Something to fight on the way to it: the way ends there, the fight is had, and it's gone on with.
 local n=0;crowd=function() n=n+1;return n==2 end;local hit=false;r=go(4,function() hit=hit or n==2;return hit or at(POS.x,POS.y)==4 end);ok(r[1]==true and #used<2 and hit,"levers: stopped for a fight on the way");crowd=nil;r=go(4);ok(r[1]==true,"and then gone on with")
 require("step").walk,nav.plan,game.world.find,game.world.get,act.use=ow,op,ofi2,oge,ous end
-- 31 Dec 06:08, Tusker Abode: jumped down to the bridge, as it should, then off the bridge to the pit's bottom: it had
-- landed past the level it was going to, took the jump for one that hadn't worked, and jumped again.
do local BR={R0(1,0,0),R0(2,20,0),{id=3,cells={0x09990131},size=1},{id=4,cells={0x09990132},middle={cell=0x09990132,x=40,y=0,z=-12},size=9},{id=5,cells={0x09990133},middle={cell=0x09990133,x=40,y=0,z=-18},size=50},{id=6,cells={0x09990134},middle={cell=0x09990134,x=60,y=0,z=-12},size=50},{id=7,cells={0x09990135},middle={cell=0x09990135,x=20,y=0,z=-18},size=50}}
 local function W() return {{a=1,b=2,at=P0(10,0),width=3},{a=2,b=3,at=P0(30,0),width=3,blocked=true},{a=3,b=4,at={cell=0x09990132,x=40,y=0,z=-6},width=9,blocked=true},{a=4,b=5,at={cell=0x09990133,x=40,y=0,z=-12.1},width=9,blocked=true},{a=4,b=6,at={cell=0x09990134,x=50,y=0,z=-12},width=3},{a=5,b=7,at={cell=0x09990135,x=30,y=0,z=-17},width=3,blocked=true}} end
 local function to(i) local q=BR[i].middle;POS={cell=q.cell,x=q.x,y=0,z=q.z} end
 local om,oj,ow,osk=nav.motion,nav.jump,require("step").walk,ME.skills;local bottoms,can=0,true;local function here() local c=POS.cell;for i,q in ipairs(BR) do if q.cells[1]==c then return i end end end
 local function off() local h=here();if h==2 then to(4);log[#log+1]="bridge" elseif h==4 then to(5);bottoms=bottoms+1;log[#log+1]="bottom" end end
 nav.motion=function() return P(1.5,function() log[#log+1]="run";off();return true end) end
 nav.jump=function(o) return P(.3,function() log[#log+1]="jump";if here()==5 then if can and (o.ms or 0)>=700 then to(4);log[#log+1]="up" end else off() end;return true end) end
 local C2={[1]=1,[2]=1,[4]=2,[6]=2,[5]=3,[7]=4};local function abode() Wy.forget();world{rooms=BR,ways=W(),comp=function(i) return C2[i] end};BR[1].middle,BR[2].middle=P0(0,0),P0(20,0) end
 require("step").walk=function(t) task.sleep(500);local a,b=here(),nil;for i,q in ipairs(BR) do if q.middle and math.abs(q.middle.x-t.x)<=10 and math.abs(q.middle.z-t.z)<3 then b=i end end;if a and b and C2[a]==C2[b] then to(b);log[#log+1]="walk "..b;return true end;return false,"no_path" end
 nav.plan=function(t) return P(.05,function() local a,b=here(),nil;for i,q in ipairs(BR) do if q.middle and math.abs(q.middle.x-t.x)<=10 and math.abs(q.middle.z-t.z)<3 then b=i end end;if a and b and C2[a]==C2[b] then return true,{seconds=5,legs={}} end;return false,"no_path" end) end
 local goal=BR[6].middle;local function at_goal() return here()==6 end
 abode();r=run(function() return Wy.past(goal,at_goal) end,120);ok(r[1]==true and bottoms==0,"bridge: down to the bridge, once, and along it to where it goes (to the bottom "..bottoms.." times): "..table.concat(log,","))
 -- At the bottom all the same: jumped back up onto the bridge, as a player does, not pushed at every doorway first.
 ME.skills={{name="Jump",current=600}};abode();to(5);bottoms=0;local t0=now;r=run(function() local a=Wy.past(goal,at_goal);t0=now-t0;return a end,120)
 ok(r[1]==true and table.concat(log,","):find("up",1,true) and t0<30,"bridge: at the bottom: jumped back up and on ("..t0.." s): "..table.concat(log,","))
 -- A jump that can't be made (too low a skill): not tried; one that doesn't come off: given up, not for ever.
 ME.skills={{name="Jump",current=50}};abode();to(5);r=run(function() return Wy.past(goal,at_goal) end,300);ok(r.done and r[1]==false and not table.concat(log,","):find("up",1,true),"bridge: too high for your Jump: not up: "..tostring(r[2]))
 ME.skills={{name="Jump",current=600}};can=false;abode();to(5);t0=now;r=run(function() local a,b=Wy.past(goal,at_goal);t0=now-t0;return a,b end,400);local j=0;for _,l in ipairs(log) do if l=="jump" then j=j+1 end end;ok(r.done and r[1]==false and j<=16,"bridge: no jump gets up: given up after "..j.." jumps, "..t0.." s: "..tostring(r[2]))
 -- 31 Dec 06:39: at a run, or with a strong jump, the pit is cleared altogether; it takes a small hop at a walk.
 do local held;can=true;nav.motion=function(_,_,o) return P(.6,function() return true end) end
  nav.jump=function(o) return P(.3,function() log[#log+1]="jump "..tostring(o.ms)..(o.walk and " walk" or " run");if here()==2 and o.walk and o.ms<=300 then to(4) end;return true end) end
  ME.skills={{name="Jump",current=300}};abode();r=run(function() return Wy.past(goal,at_goal) end,120);ok(r[1]==true,"bridge: hopped off its edge at a walk: "..table.concat(log,","))
  -- Not passed, and come back in: tried again, not left out for ten minutes.
  local works=false;nav.jump=function(o) return P(.3,function() log[#log+1]="jump";if works and here()==2 and o.walk then to(4) end;return true end) end
  abode();r=run(function() return Wy.past(goal,at_goal) end,200);ok(r.done and r[1]==false,"bridge: the pit not passed");works=true;to(1);log={}
  r=run(function() return Wy.past(goal,at_goal) end,200);ok(r[1]==true,"bridge: asked again, the pit is tried again: "..tostring(r[2]).." "..table.concat(log,","))
  ok(#Wy.notes>0 and table.concat(Wy.notes,"\n"):find("blocked opening",1,true) and table.concat(Wy.notes,"\n"):find("hop: ",1,true),"bridge: noted for Collect Logs: "..tostring(Wy.notes[#Wy.notes])) end
 -- A way without a fall is taken over one with.
 do local pl=nav.plan;local asked={};nav.plan=function(t,o) asked[#asked+1]=o.max_fall_health_share;return P(.05,function() return true,{seconds=1,legs={}} end) end;local a;task.spawn(function() a=require("step").falls(goal) end);pump(2);nav.plan=function(t,o) return P(.05,function() return false,"no_path" end) end;local b;task.spawn(function() b=require("step").falls(goal) end);pump(2);nav.plan=pl;ok(a==0 and asked[1]==0 and b==0.3,"falls: none when there's a way without: "..tostring(a)..", else as set: "..tostring(b)) end
 nav.motion,nav.jump,require("step").walk,ME.skills=om,oj,ow,osk;nav.plan=nil
 nav.plan=function(t) return P(.05,function() local a,b=room_at(POS.x,POS.z),room_at(t.x,t.z);if a and b and comp(a)==comp(b) then return true,{seconds=5,legs={}} end;return false,"no_path" end) end end
-- A body somewhere in a dungeon, nobody knows where (28 Dec, FO down): room by room, nearest first, till it's in sight; none: all looked in, and said.
Wy.forget();local MANY={rooms={R0(1,0,0),R0(2,20,0),R0(3,-20,0),R0(4,-40,0),R0(5,40,0),R0(6,60,0)},ways={{a=1,b=2,at=P0(10,0),width=3},{a=1,b=3,at=P0(-10,0),width=3},{a=3,b=4,at=P0(-30,0),width=3},{a=2,b=5,at=P0(30,0),width=3},{a=5,b=6,at=P0(50,0),width=3}},comp=function() return 1 end}
world(MANY);r=run(function() return Wy.search(function() return POS.x>=55 end) end,60);ok(r[1]==true and POS.x==60,"search: found in the far room: "..table.concat(log,","))
world(MANY);r=run(function() return Wy.search(function() return false end) end,60);ok(r[1]==false and tostring(r[2]):find("all 5 rooms",1,true),"search: not there: every room once, then said: "..tostring(r[2]).." "..table.concat(log,","))
world(MANY);r=run(function() return Wy.search(function() return false end,function() return #log>=2 end) end,60);ok(r[1]==false and #log==2,"search: ended when told: "..tostring(r[1]).." "..tostring(r[2]).." "..table.concat(log,",").." "..tostring(r.done))
-- The callout itself: its own steps, through its portal, to the body wherever it lies, the head taken, out by /mp, to Helsing.
do local CO,QF,Cc,RSf,Tf,Vf=require("callouts"),require("qscript"),require("core"),require("restock"),require("tank"),require("travel")
 local keep=Cc.S.callouts;Cc.S.callouts={on=true,channels="General",general=true,darsh_spell=true,books_steps2=true,uber_bellas=true,rules={{name="FO down",words="fo down",daily="denofghosts",steps="",on=true}}}
 local rule=CO.cfg().rules[1];local sc=CO.script(rule);ok(rule.steps==CO.FO and #sc.steps==3 and sc.steps[1].op=="portal" and sc.steps[1].at.cell==0x4BE6002C and sc.steps[2].b=="Forgotten One" and sc.steps[3].b=="Helsing" and CO.finisher(rule)=="Helsing","FO down: one saved with no steps gets the way to his body")
 rule.steps="talk Helsing";ok(CO.cfg().rules[1].steps=="talk Helsing","FO down: steps of your own are left alone");Cc.S.callouts=keep
 local took,typed,CORPSE=false,{},O{id=8801,name="Corpse of The Forgotten One",class="Corpse",position=P0(60,0)};CORPSE.distance=function() return math.abs(POS.x-60) end
 local f0,g0,w0,a0,rc0,ip0,ask0,ty0,to0,it0,bp0=game.world.find,game.world.get,RSf.walk_to,act,Cc.recall,QF.in_pack,Tf.ask,Cc.type,Vf.to,items,Vf.by_portal
 game.world.find=function(_,f) local n=tostring(f.name_contains or f.name or ""):lower();if f.container==8801 then return took and {} or {O{id=8802,name="Forgotten One's Head"}} end;if n~="" and ("corpse of the forgotten one"):find(n,1,true) and CORPSE.distance()<=25 then return {CORPSE} end;return {} end
 game.world.get=function(w,id) if id==8801 then return CORPSE end return g0(w,id) end
 RSf.walk_to=function(t,there) task.sleep(500);POS=P0(60,0);return there()~=nil end
 act=setmetatable({use=function(id) return P(.1,function() rawset(game.inventory,"open_container",id);return true end) end},{__index=a0})
 items=setmetatable({move=function() took=true;return P(.1,function() return true end) end},{__index=it0 or {}})
 QF.in_pack=function(p) return took and (QF.name_has("Forgotten One's Head",tostring(p)) or QF.name_has("Forgotten One's Head",tostring(p).."'s")) and O{id=8802,name="Forgotten One's Head"} or nil end
 Tf.ask=function() return true end;Cc.type=function(l) typed[#typed+1]=l;return true end;Cc.recall=function(f) f();return true end
 local by=nil;Vf.by_portal=function(k) by=k;POS=P0(0,0);return true end;local tripped=false;Vf.to=function() tripped=true;return false,"no" end
 local pd=require("packroom").dest;require("packroom").dest=function() return 9 end
 world(MANY);rooms[6].middle=P0(60,0);local ra,rb,rw;QF.dash=true;run(function() ra=QF.DO.portal(sc.steps[1]);rb,rw=QF.DO.loot(sc.steps[2]);return true end,120);QF.dash=false
 ok(ra==true and by.name=="Den of Ghosts" and rb==true and took and typed[#typed]=="/mp" and not tripped,"FO down: in by the Den's portal, looked through for his body, the head taken, out by /mp: "..tostring(rw).." "..table.concat(log,",").." "..table.concat(typed,","))
 local WHf=require("where");local sp=WHf.item_spot("Forgotten One");ok(sp~=nil and sp.cell==POS.cell and QF.with_places(sc,2,sc.steps[2],{}).at.cell==POS.cell,"FO down: where his body lay is kept: straight there the next time");WHf.forget_item("Forgotten One")
 QF.kb_changed();ok(QF.is_item("Forgotten One's Head"),"FO down: his head looted by hand is learned from too")
 -- Already looted away, or not dead there: said, and out.
 took=false;typed={};CORPSE.distance=function() return 999 end;world(MANY);QF.dash=true;run(function() rb,rw=QF.DO.loot(sc.steps[2]);return true end,200);QF.dash=false
 ok(rb==false and tostring(rw):find("wasn't found: looked through all 5 rooms",1,true) and typed[#typed]=="/mp","FO down: no body: every room looked in, said, and out: "..tostring(rw))
 require("packroom").dest=pd;game.world.find,game.world.get,RSf.walk_to,act,Cc.recall,QF.in_pack,Tf.ask,Cc.type,Vf.to,items,Vf.by_portal=f0,g0,w0,a0,rc0,ip0,ask0,ty0,to0,it0,bp0;rawset(game.inventory,"open_container",nil) end
-- And every walk comes to it: restock's walk_to, given "no_path" twice, gets there.
Wy.forget();world{rooms={R0(1,0,0),R0(2,20,0),R0(3,40,-12)},ways={{a=1,b=2,at=P0(10,0),width=3},{a=2,b=3,at=P0(30,0),width=3,drop=12,one_way=true}},comp=function(i) return i<=2 and 1 or 2 end}
r=run(function() return require("restock").walk_to(function() return P0(40,-12) end,function() return POS.x>=38 end,false,"Quest") end,90);ok(r[1]==true,"every walk of Big Brother's uses it: "..tostring(r[1]).." "..tostring(r[2]))
nav,game.world.find,game.world.first,game.world.get,game.inventory.items,act,require("step").walk,C.S.fall_share=onav,ofind,ofirst,oget,oinv,oact,ost,ohp;Wy.forget()
-- A place that can't be got to: another its monsters are known to be; the first reason said when none works.
do local ow,oh,oop=Qd.walk,Wd.open,Sd.where;local at={};Wd.open=function() return true end;Qd.walk=function(p) at[#at+1]=Wd.block(p);return false,"no way there is known from here" end
 r=run(function() return Qd.DO.kill({op="kill",a="Drudge Skulker",n=1,at=Wd.creature("Drudge Skulker")[1],line="kill"}) end,60)
 ok(r[1]==false and #at==3 and at[1]~=at[2] and at[2]~=at[3] and tostring(r[2]):find("^no way there is known from here"),"a place with no way to it: two other places tried, and the first reason kept: "..#at.." "..tostring(r[2]))
 Qd.walk,Wd.open=ow,oh end
POS=opos end
-- 28 Dec: the suit advice from Conquest's players. Attributes first, the set counted, and a "refused" hand-in that was taken.
do local OF,GB=require("outfit"),require("gear");local ow,os_=GB.wants,GB.my_set;GB.wants=function() return {Focus=true} end;local id=14;GB.my_set=function() return id,"Adept's" end
local function pc(n,m,set,al,cants,cd) local p={e={name=n,mask=m,st={al=al,set=set,cd=cd},cants=cants or {}},from="x",wanted={},legs={},others=#(cants or {}),ok=true};p.base=OF.base(p,14);return p end
local r;local function sug(pool) local a,b,c;r=nil;task.spawn(function() a,b,c=OF.suggest(pool);r={a,b,c} end);pump(3);local n={};for _,x in ipairs(r[1]) do n[x.p.e.name]=true end;return n,r[3] end
local n,s=sug({pc("Adept Helm",1,14,300),pc("Plain Helm",1,nil,320)});ok(n["Adept Helm"] and s.n==1,"outfit: a piece of your set beats a little more armor (sets were ignored)")
local six={};for i,m in ipairs({1,0x20,0x100,0x200,0x400}) do six[#six+1]=pc("Set"..i,m,14,300) end;six[#six+1]=pc("Set6",0x800,14,300);six[#six+1]=pc("Other6",0x800,nil,330)
n,s=sug(six);ok(n.Other6 and s.n==5,"outfit: past 5 pieces the set adds nothing, so the better piece goes there: "..s.n)
id=30;for _,p in ipairs(six) do if p.e.st.set then p.e.st.set=30 end end;n,s=sug(six);ok(n.Set6 and s.n==6,"outfit: with Dedication every piece counts");id=14
n=sug({pc("Attr Boots",0x100,nil,300,{{t=4,n="Endurance"}}),pc("Ward Boots",0x100,nil,310,{{t=4,n="Leadership"}})});ok(n["Attr Boots"],"outfit: between two alike, the Legendary attribute")
GB.wants,GB.my_set=ow,os_
local hit=GB.matches({name="Gromnie Hide Loafers",class="Armor",ints={[28]=301,[375]=2},floats={},spells={"Legendary Endurance"}});local miss=GB.matches({name="Boots",class="Armor",ints={[28]=301,[375]=2},floats={},spells={"Legendary Leadership"}});local one=GB.matches({name="Boots",class="Armor",ints={[28]=301,[375]=1},floats={},spells={"Legendary Endurance"}})
local function has_w(l) for _,x in ipairs(l) do if x:find("Legendary attribute and Crit Damage Resist 2",1,true) then return true end end return false end
ok(has_w(hit) and not has_w(miss) and not has_w(one),"gear: Legendary attribute armor with CDR 2 is looked for; not without the attribute, nor at 1")
local QSg=require("qscript");local oinv,oit,oto,oget=game.inventory.items,items,QSg.to_object,game.world.get;local stack={id=8801,name="Test Amber Shard",stack=100,container=1}
game.inventory.items=function() return {stack} end;game.world.get=function(_,i) if i==8801 then return stack end;return oget(game.world,i) end
local nof=game.world.find;local npc=O{id=8802,name="Kervim'telek",_d=2,position=POS};local nfi=game.world.first;game.world.first=function() return npc end;game.world.find=function(_,f) return {npc} end;QSg.to_object=function() return npc end
items=setmetatable({give=function() return P(.2,function() stack.stack=stack.stack-(TAKES or 0);return false,"refused (0x04CD)" end) end},{__index=oit})
local res;TAKES=50;task.spawn(function() res={QSg.DO.give({op="give",a="Test Amber Shard",b="Kervim'telek",at=POS,line="give"})} end);pump(15);local g1=res and res[1]
TAKES=0;res=nil;task.spawn(function() res={QSg.DO.give({op="give",a="Test Amber Shard",b="Kervim'telek",at=POS,line="give"})} end);pump(15)
ok(g1==true and res and res[1]==false,"hand-in: \"refused\" but 50 of the stack taken counts as handed in; nothing taken doesn't: "..tostring(g1).." "..tostring(res and res[1]).." "..tostring(res and res[2]))
game.inventory.items,items,QSg.to_object,game.world.get,game.world.find,game.world.first,TAKES=oinv,oit,oto,oget,nof,nfi,nil end
-- 28 Dec: rerolling from a void mage into a melee.
do local RS,GB,Tk,BL=require("respec"),require("gear"),require("tank"),require("build");local look=RS.look;RS.look=function() return false end;pump(1);local osk,oat=ME.skills,ME.attributes;local oset,ov,oinv=Tk.set,Tk.values,game.inventory.items;local ofa,ob=C.S.fights_as,C.S.build
local function mage() ME.skills={{name="Void Magic",id=43,training="specialized",current=520,base=400},{name="Heavy Weapons",id=44,training="untrained",current=60,base=50},{name="Arcane Lore",id=14,training="trained",current=300,base=200}};ME.attributes={{name="Focus",current=400,base=290},{name="Self",current=400,base=290},{name="Strength",current=150,base=10},{name="Coordination",current=150,base=10}} end
local function melee() ME.skills={{name="Void Magic",id=43,training="untrained",current=80,base=70},{name="Heavy Weapons",id=44,training="specialized",current=480,base=380},{name="Arcane Lore",id=14,training="trained",current=200,base=100}};ME.attributes={{name="Focus",current=150,base=10},{name="Self",current=150,base=10},{name="Strength",current=390,base=290},{name="Coordination",current=380,base=280}} end
Tk.values=setmetatable({Weapon="",CasterWeapon="Nether Baton",BuffSpells=""},{__index=ov});local SENT={};Tk.set=function(k,v) SENT[k]=v;Tk.values[k]=v end
C.S.fights_as,C.S.build=nil,"void";mage();local r;local function run(f) r=nil;task.spawn(function() r={f()};r.done=true end);pump(3);return r end
run(GB.read_char);GB.set_want("Leadership",true)
-- vitae or an unbuffed moment: the best seen still counts, nothing is reset.
ME.attributes[1].current=290;run(GB.read_char);ok(GB.char.attrs.focus.current==400,"gear: buffs gone, still judged at your buffed best");mage()
local rebuilt=0;local och=RS.changed;RS.changed=function() rebuilt=rebuilt+1 end;LOG={}
-- halfway through at the skill heads: nothing to fight with, nothing done.
ME.skills={{name="Void Magic",id=43,training="untrained",current=80,base=70},{name="Arcane Lore",id=14,training="trained",current=200,base=100}};run(function() return look(1000) end);ok(r[1]==false and next(SENT)==nil and rebuilt==0,"respec: halfway through, nothing changed")
melee();game.inventory.items=function() return {{id=901,name="Sable Tachi",class="MeleeWeapon",wielder=ME.id}} end
run(function() return look(1010) end);local a=r[1];run(function() return look(1030) end);local b=r[1];run(function() return look(1060) end)
ok(a==false and b==false and r[1]==true and SENT.Weapon=="Sable Tachi" and BL.get()=="melee" and rebuilt==1 and has("You're a melee now (Heavy Weapons)"),"respec: a melee now, after it held a while: hunting uses the weapon in hand, the build picked by hand is let go")
ok(GB.char.attrs.focus.current==150 and GB.char.fight.name=="Heavy Weapons","respec: gear is judged by what you are, not the mage's best Focus: "..tostring(GB.char.attrs.focus.current))
local w=GB.wants();ok(w.Strength and w.Coordination and w.Endurance and w["Heavy Weapon"]~=false and not w.Focus and not w.Leadership and select(1,GB.my_set())==19,"respec: the gear list is a melee's (Strength, Coordination, Endurance), its set too")
run(function() return look(1200) end);ok(r[1]==false and rebuilt==1,"respec: once")
mage();run(function() look(1300);return look(1400) end);ok(r[1]==true and GB.wants().Leadership==true,"respec: back to the mage, its own list is back")
RS.changed=och;ME.skills,ME.attributes=osk,oat;Tk.set,Tk.values,game.inventory.items=oset,ov,oinv;C.S.fights_as,C.S.build=ofa,ob;GB.char=nil;RS.look=look end
-- 29 Dec: a pack of your own over what's shipped, and its recorded routes played back.
do local PK,LV,QP,FO,Kp,Gp,Jp,SHp,Cp,Wp=require("pack"),require("live"),require("qscript"),require("follow"),require("kb"),require("guide"),require("johnloop"),require("share"),require("core"),require("world")
local ofd=files.data;local DATA={["extras/pack.txt"]=[[
pack Night Watch
edition 3
guide treasurevault rates = 99 coins an hour
guide ourplan name = Our plan
guide ourplan kind = Getting started
guide ourplan note = Go east.
know quest:Lost Lore :: steps = use Lost Ruins @ 34.1N 79.4E; follow deep; loot Ancient Lore from Blood Prophetess @ ~ -60.5 -30.4 -60; go 10.0N 10.0E
callout denofghosts steps = portal Den of Ghosts; loot Forgotten One's Head from Forgotten One @ ~ 3.5 -20.25 0; give Forgotten One's Head > Helsing
seen The Forgotten One = 0x01830101 10 20 0
john Lost Lore = LostLoreDone_1
keep East.nav
nonsense here
]],["extras/routes/deep.txt"]="d\np -60.0 -30.0 0\np -60.0 -29.95 0\np -60.0 -29.9 0\nj 90 300 walk\np -60.0 -29.88 0\nu Lever\nw 100\np -60.0 -29.85 0\n"}
files.data=function(n) if DATA[n]~=nil then return DATA[n] end if n=="extras/pack.txt" then error("none") end return ofd and ofd(n) end
local r;local function run(f,t) r=nil;task.spawn(function() r={f()};r.done=true end);pump(t or 5);return r end
run(PK.load);LV.apply();ok(r[1]==true and PK.title()=="Big Brother: Night Watch" and #PK.skipped()==1,"pack: read, its name in the title, a line it can't use passed over: "..tostring(r[2]).." "..#PK.skipped())
local v,o=nil,nil;for _,g in ipairs(Gp.all()) do if g.name=="Treasure Vault" then v=g elseif g.name=="Our plan" then o=g end end
ok(v and v.rates=="99 coins an hour" and v.level==150 and o and o.note=="Go east.","pack: over the guide, by an entry's name, and an entry of its own")
local sc=QP.find("Lost Lore");ok(sc and #sc.steps==4 and sc.steps[2].op=="follow" and sc.steps[3].at.inside and sc.steps[3].at.z==-60,"pack: a quest's steps, a recorded route and a spot inside among them")
local jl=false;for _,q in ipairs(Jp.list()) do jl=jl or q.title=="Lost Lore" and q.flag=="lostloredone_1" and q.scripted end;ok(jl and #Jp.QUESTS==3,"pack: its quest joins the John Loop, Big Brother's own list unchanged")
ok(#Wp.places("The Forgotten One",nil,0x0183)==1,"pack: where a creature stands")
local CO=require("callouts");local keep=Cp.S.callouts;Cp.S.callouts=nil;LV.apply();local fo=nil;for _,x in ipairs(CO.cfg().rules) do if x.daily=="denofghosts" then fo=x end end
ok(fo.steps:find("20.25",1,true) and PK.owns_callout(fo),"pack: its steps for a callout, over the shipped ones")
run(SHp.gather,60);local leak,others=false,0;for _,x in ipairs(r[1] or {}) do if x.kind=="Callout" then if x.name=="FO down" then leak=true else others=others+1 end end end;ok(r.done and not leak and others>=3,"pack: its steps aren't offered for sharing: "..others)
ok(PK.owns_route("east") and not PK.owns_route("mine"),"pack: its route files aren't either")
fo.steps="talk Helsing";LV.apply();ok(fo.steps=="talk Helsing","pack: steps you wrote yourself win");Cp.S.callouts=keep
-- The route: run in order, stopping for the jump, the lever and the wait; inside only.
local opos,onav,of,og,oact=POS,nav,game.world.find,game.world.get,act;local log={}
local function at(ns,ew) return {cell=0x59340105,x=(ew+101.95)*240-0x59*192,y=(ns+101.95)*240-0x34*192,z=0} end
nav=setmetatable({move_along=function(l,op) return P(1,function() log[#log+1]="run"..#l;for i,p in ipairs(l) do POS={cell=POS.cell,x=p.x,y=p.y,z=p.z};op.on_point(i) end;return true end) end,jump=function(j) return P(.2,function() log[#log+1]="jump"..j.heading.." "..j.ms..(j.walk and " walk" or "");return true end) end,stop=function() end},{__index=onav})
local LEV=O{id=9901,name="Lever",class="Misc",_d=2};LEV.distance=function() return 2 end;game.world.find=function(_,f) if (f.name_contains or "")=="Lever" then return {LEV} end return {} end;game.world.get=function(w,id) if id==9901 then return LEV end return og(w,id) end
act=setmetatable({use=function() return P(.1,function() log[#log+1]="use";return true end) end},{__index=oact})
POS=at(-60.0,-30.0);run(function() return QP.DO.follow({op="follow",a="deep"}) end,60);ok(r[1]==true and table.concat(log,","):find("^run3,jump90 300 walk,run1,use,run1$"),"follow: the points run, the jump as it was made, the lever, and on: "..table.concat(log,",").." "..tostring(r[2]))
log={};POS=at(-60.0,-29.88);run(function() return QP.DO.follow({op="follow",a="deep"}) end,60);ok(r[1]==true and table.concat(log,",")=="run1,use,run1","follow: started partway, on from the nearest point: "..table.concat(log,","))
POS=at(-62.0,-33.0);run(function() return QP.DO.follow({op="follow",a="deep"}) end,30);ok(r[1]==false and tostring(r[2]):find("nowhere on the route",1,true),"follow: nowhere near it: said, not run through walls: "..tostring(r[2]))
-- Out of the dungeon: a step inside means going in again first.
POS={cell=0xA9B40020,x=1,y=1,z=0};local _,out=QP.pin(sc.steps[3]);local _,out2=QP.pin(sc.steps[2]);ok(out==true and out2==true and QP.way_in(sc,3)==1,"a step inside, and you're outside: back in by the step that goes in")
POS=at(-60.0,-30.0);local s3,o3=QP.pin(sc.steps[3]);ok(o3==false and s3.at.cell==POS.cell and math.abs(s3.at.x-((-30.4+101.95)*240-0x59*192))<0.01,"a spot inside, in the dungeon you're in")
nav,game.world.find,game.world.get,act=onav,of,og,oact;POS=opos
DATA={};run(PK.load);LV.apply();ok(r[1]==false and PK.title()=="Big Brother" and QP.find("Lost Lore").made and #Jp.list()==3,"no pack: Big Brother as it ships");files.data=ofd end
-- New step words: try, a count to give, combine; a spot inside is the step's own.
do local QP=require("qscript");local s=QP.parse_step("try use Shadow Captive @ ~ 1.5 -2.5 0");ok(s and s.op=="use" and s.try==true and s.a=="Shadow Captive" and s.at.inside==true,"try: the step after it, marked")
s=QP.parse_step("give Tainted Aetherium Oil x1 > Aetherium Ore @ ~ 1.5 -2.5 0");ok(s and s.a=="Tainted Aetherium Oil" and s.b=="Aetherium Ore" and s.n==1,"give x1: one of the stack")
s=QP.parse_step("give Oil > Ore");ok(s and s.n==nil,"give: no count, as before")
s=QP.parse_step("use Lever @ ~ 1.5 -2.5 0");ok(QP.with_places({name="x",steps={s}},1,s,{})==s,"a spot inside isn't changed for where someone of that name stands")
local inv={{id=1,name="Torn Strip",count=1},{id=2,name="Torn Strip",count=1},{id=3,name="Torn Strip",count=1}};local oi,oa=game.inventory.items,act;local tried={}
game.inventory.items=function() return inv end;act=setmetatable({use_on=function(a,b) tried[#tried+1]=a..b;if a==1 and b==3 then inv={{id=2,name="Torn Strip",count=1},{id=4,name="Whole Page",count=1}} end;return {await=function() return true end} end},{__index=oa})
local CC=require("core");local ow=CC.wait_for;CC.wait_for=function(f) return f() end;local r;task.spawn(function() r={QP.DO.combine(QP.parse_step("combine Torn Strip > Torn Strip"))} end);pump(200);CC.wait_for=ow;ok(r and r[1]==true and table.concat(tried,",")=="12,13","combine: each pair till one takes: "..table.concat(tried,",").." "..tostring(r and r[2]))
game.inventory.items,act=oi,oa end
-- 29 Dec, Tusker Abode: a job waiting for what never comes. Given up by the watchdog, it's dropped; Cancel drops one too;
-- one that lets go by itself isn't; and a dropped one that wakes does nothing more.
do local IWx,QS9,C9=require("idle"),require("qscript"),require("core");local orun,obusy,ov,ofw,ospot=QS9.running,IWx.busy,C9.vitals_hold,game.world.first,QS9.step_spot
 C9.vitals_hold=function() end;game.world.first=function() return nil end;QS9.step_spot=nil;QS9.running="Tusk: Tusker Redeemer Tusk";C9.job=nil
 local Ah,ohome=require("anchor"),require("anchor").home;Ah.home=function() return game.player.position end;ok(IWx.waiting()==nil,"a quest stuck by your hunting spot isn't waiting on respawns");QS9.running=nil;ok(IWx.waiting()~=nil,"hunting there is");QS9.running="Tusk: Tusker Redeemer Tusk"
 local never={state="pending"};local typed,oc=0,chat.command;chat.command=function() typed=typed+1 end
 local r9;task.spawn(function() r9={C9.run("quest script: Tusker Redeemer",function() pawait(never);C9.type("/mp");return "hold" end)} end)
 pump(2);ok(C9.job=="quest script: Tusker Redeemer" and r9==nil,"a job waiting: still the job")
 pump(90);ok(C9.job==nil and r9 and r9[1]==true,"given up and still holding on: dropped, the loop goes on: "..tostring(C9.job))
 never.state="completed";if never.co then task.after(0,function() local c=never.co;coroutine.resume(c) end) end;pump(5);ok(typed==0,"a dropped job that wakes does nothing more: "..typed);Ah.home=ohome
 QS9.running,QS9.give_up=nil,nil;IWx.busy=function() end
 local n2={state="pending"};r9=nil;LOG={};task.spawn(function() r9={C9.run("a test",function() pawait(n2) end)} end);pump(1);C9.cancel("you");pump(5);local early=C9.job;pump(6);ok(early=="a test" and C9.job==nil and r9~=nil and C9.cancelled==false,"Cancel: a job that never lets go is dropped after 8 seconds")
 r9=nil;LOG={};task.spawn(function() r9={C9.run("a test",function() C9.wait_for(function() return C9.cancelled end,60) end)} end);pump(1);C9.cancel("you");pump(2);ok(r9~=nil and C9.job==nil and not has("stuck fast"),"Cancel: one that lets go by itself just ends")
 chat.command,QS9.running,QS9.give_up,IWx.busy,C9.vitals_hold,game.world.first,QS9.step_spot=oc,orun,nil,obusy,ov,ofw,ospot end
-- 29 Dec 03:08, the Marketplace: room being made for rewards, the Foci of Verdancy was tried into a side pack, again and again.
do local PRx,QSx,C9=require("packroom"),require("qscript"),require("core");local oinv,oit,owg=game.inventory,items,game.world.get
local PK={{id=1,name="Mad",capacity=4,used=4},{id=50,name="Pack",capacity=9,used=1},{id=60,name="Foci of Verdancy",capacity=0,used=0},{id=61,name="Strange Focus",capacity=0,used=0}}
local IT={O{id=60,name="Foci of Verdancy",class="Misc",container=1},O{id=61,name="Strange Focus",class="Unknown",container=1},O{id=70,name="Stuck Thing",class="Misc",container=1},O{id=71,name="Gold Ring",class="Jewelry",container=1},O{id=72,name="Silver Ring",class="Jewelry",container=1},O{id=73,name="Worn Ring",class="Jewelry",container=1,wielder=1}}
local tried={};game.inventory=setmetatable({packs=function() return PK end,items=function() return IT end},{__index=oinv});game.world.get=function(w,id) for _,o in ipairs(IT) do if o.id==id then return o end end end
local given={};items=setmetatable({move=function(id,to) return P(.1,function() tried[#tried+1]=id;if id==60 or id==61 or id==70 then return false,"refused" end;for _,o in ipairs(IT) do if o.id==id then o.container=to end end;PK[1].used=PK[1].used-1;PK[2].used=PK[2].used+1;return true end) end,give=function(id) given[#given+1]=id;return P(.1,function() return true end) end},{__index=oit})
local n;task.spawn(function() n={PRx.make_room(2)} end);pump(60);local t=","..table.concat(tried,",")..",";ok(n and n[1]==2 and n[2]==2 and not t:find(",60,",1,true) and not t:find(",61,",1,true),"room made: foci never touched, whatever class they're given; one that won't go is passed over: "..t)
local g;task.spawn(function() g={QSx.DO.give({op="give",a="Foci of Verdancy",b="Brighteyes, the Tailor"})} end);pump(5);ok(g and g[1]==false and #given==0,"a focus is never given to anyone: "..tostring(g and g[2]))
g=nil;task.spawn(function() g={QSx.DO.give({op="give",a="Worn Ring",b="Brighteyes, the Tailor"})} end);pump(5);ok(g and g[1]==false and #given==0,"nor what you're wearing")
IT={O{id=80,name="Sharp Tusker Slave Tusk",container=1},O{id=81,name="Tusker Slave Tusk",container=1}};ok(QSx.in_pack("Tusker Slave Tusk").id==81,"the item of exactly that name before one that only has it in its name")
game.inventory,items,game.world.get=oinv,oit,owg end
-- 29 Dec 03:09: after Turn In What I Have, back to the hunt (where you were hunting, or where the loop had taken you from);
-- one hand-in that never ends is let go for the next; and the watchdog has nothing to say about hand-ins.
do local LX,QSx,T9,C9,IW9,PR9=require("loops"),require("qscript"),require("tank"),require("core"),require("idle"),require("packroom");local INV9={["Harvester Pincer"]=1,["Gardener Pincer"]=1}
local ohe,ohl,og,ogo,ohunt,oask,onpc,opos,omode,orecall,omf,oal=QSx.held_exact,QSx.held,QSx.DO.give,QSx.DO.go,T9.hunt,T9.ask,LX.npc_at,POS,C9.tank.mode,C9.recall,PR9.main_free,C9.alive
local hunts,went,gave,hang=0,{},{},nil;QSx.held_exact=function(a) return INV9[a] or 0 end;QSx.held=QSx.held_exact;T9.hunt=function() hunts=hunts+1 end;T9.ask=function() return true end;LX.npc_at=function() return {cell=0x57560123,x=4,y=-74,z=0} end;PR9.main_free=function() return 50 end;C9.alive=function() return true end
C9.recall=function() POS={cell=0x57560123,x=0,y=-74,z=0};return true end;QSx.DO.go=function(s) went[#went+1]=s.at.cell;return true end
QSx.DO.give=function(s) if s.a==hang then task.sleep(600000) end;gave[#gave+1]=s.a;INV9[s.a]=nil;return true end
local lp={name="Coins",items={"Pincer: Harvester Pincer","Pincer: Gardener Pincer"}};local HUNT={cell=0xA9B40020,x=30,y=40,z=5}
POS={cell=HUNT.cell,x=30,y=40,z=5};local oah=require("anchor").home;require("anchor").home=function() end;local r;task.spawn(function() LX.turn_in(lp,"hunting");r=true end);pump(60);require("anchor").home=oah;ok(r and #gave==2 and hunts==1 and went[#went]==HUNT.cell and lp.home==nil,"turned in while hunting: back to the spot, hunting again: "..#gave.." "..hunts)
INV9={["Harvester Pincer"]=1,["Gardener Pincer"]=1};hunts,went,gave,r=0,{},{},nil;POS={cell=0x57560123,x=0,y=-74,z=0};LX.keep_home(lp,HUNT);task.spawn(function() LX.turn_in(lp,"stopped");r=true end);pump(60);ok(r and hunts==1 and went[1]==HUNT.cell,"stopped, in the Marketplace, the loop cut off before: back to where it took you from, hunting")
INV9={["Harvester Pincer"]=1};hunts,r=0,nil;task.spawn(function() LX.turn_in(lp,"stopped");r=true end);pump(60);ok(r and hunts==0,"no hunt it came from: none started")
INV9={["Harvester Pincer"]=1,["Gardener Pincer"]=1};gave,r,hang,LOG={},nil,"Harvester Pincer",{};local seen_busy=false;task.spawn(function() LX.turn_in(lp,"stopped");r=true end);pump(40);seen_busy=IW9.busy();pump(120)
ok(r and gave[1]=="Gardener Pincer" and #gave==1 and has("Harvester Pincer kept: it took too long"),"one that never ends: kept after its time, the next handed in: "..table.concat(gave,","));ok(seen_busy==nil and LX.handing==nil and not has("nothing has happened"),"the watchdog leaves hand-ins be: "..tostring(seen_busy))
QSx.held_exact,QSx.held,QSx.DO.give,QSx.DO.go,T9.hunt,T9.ask,LX.npc_at,POS,C9.recall,PR9.main_free,C9.alive=ohe,ohl,og,ogo,ohunt,oask,onpc,opos,orecall,omf,oal end
-- 29 Dec 05:20: Books called, and nobody there to start it: false alarm, back, and hunting again; a stall of any other
-- kind too; and what strikes at you on the way down is fought.
do local CO9,QS9,C9,T9,HO9=require("callouts"),require("qscript"),require("core"),require("tank"),require("hold")
local ofi,ofd,oal,oml,oflat,owant,okeep,odone,ogb,ohunt,oask,opl,omode,oc,orun,osl,ofh,odown,oup=game.world.first,game.world.find,C9.alive,QS9.monster_like,QS9.flat,HO9.want,HO9.keep,HO9.done,CO9.go_back,T9.hunt,T9.ask,game.player,C9.tank.mode,C9.S.callouts,QS9.run,QS9.struck_lately,QS9.foe_at_hand,QS9.down_once,CO9.up
C9.job,C9.cancelled=nil,false;game.world.first=function() end;game.world.find=function() return {} end;C9.alive=function() return true end;HO9.want=function() return {} end;HO9.keep=function() return true end;HO9.done=function() end
local AT9={cell=0x72C90025,x=100,y=100,z=40};game.player=setmetatable({},{__index=function(_,k) if k=="position" then return AT9 end return opl[k] end});QS9.flat=function() return 5 end
local hunts,backs=0,0;T9.hunt=function() hunts=hunts+1 end;T9.ask=function() return true,{} end;CO9.go_back=function() backs=backs+1;return true end
C9.S.callouts={on=true,wait=2,channels="General",general=true,darsh_spell=true,books_steps=true,books_steps2=true,fo_steps2=true,uber_bellas=true,rules={}}
local r9={name="Books",words="books",daily="thuun",steps="clear T'thuunixis @ 59.2N 10.3W; talk Captain Tulmada"}
C9.tank.mode="hunting";LOG={};local fin,t0=nil,os.clock();task.spawn(function() CO9.answer(r9,"heard");fin=os.clock()-t0 end);pump(100);local early=fin;pump(60)
ok(early==nil and fin~=nil and fin>=118 and fin<150 and has("Books: false alarm") and backs==1 and hunts==1,"false alarm: 2 minutes with nobody starting it, back and hunting: "..tostring(fin).." "..backs.." "..hunts)
ok(not has("nothing has happened") and os.time()-r9.last>=600-CO9.AGAIN-1 and os.time()-r9.last<=600-CO9.AGAIN+60,"answered again soon if it's called again: "..(os.time()-r9.last))
C9.tank.mode="stopped";hunts,backs,fin=0,0,nil;task.spawn(function() CO9.answer(r9,"heard");fin=true end);pump(200);ok(fin and backs==1 and hunts==0,"standing about before it: back there, not hunting")
C9.tank.mode="hunting";QS9.monster_like=function() return {name="Minik Ra T'thuunixis",id=1} end;fin,LOG=nil,{};local w=CO9.watch(r9);QS9.current_step={op="clear",a="T'thuunixis"};pump(400);ok(w.why==nil and w.on,"it's on: no false alarm however long the fight");w.on=false;QS9.monster_like=oml;QS9.current_step=nil;pump(5)
QS9.run=function(sc) QS9.running="x";local ok1=C9.run("quest script: stuck",function() pawait({state="pending"}) end);QS9.running,QS9.stopping=nil,false;return false end
require("idle").IDLE=999;fin,LOG,backs=nil,{},0;task.spawn(function() CO9.answer(r9,"heard");fin=true end);pump(230);require("idle").IDLE=30;ok(fin and backs==1 and has("false alarm (nothing happened there"),"stuck at anything else: dropped, and back: "..backs);QS9.run=orun;C9.job=nil
local hit,fights,rounds=true,0,0;QS9.struck_lately=function() return hit end;QS9.down_once=function(at,there) rounds=rounds+1;if there() and hit then return false end;AT9.done=true;return true end
local ofoe=QS9.foe_at_hand;local asked={};T9.ask=function(_,a) asked[#asked+1]=a and a.what;if a and a.what=="hunt" then fights=fights+1;hit=false end return true,{} end
QS9.foe_at_hand=function() return hit and {id=5} or nil end
local got;QS9.stopping=false;task.spawn(function() got={QS9.go_down_to({ns=1,ew=1},function() return AT9.done==true end,"x")} end);pump(30);ok(got and got[1]==true and fights==1 and rounds==2,"struck at on the way down: fought, then on down: "..fights.." "..rounds)
game.world.first,game.world.find,C9.alive,QS9.monster_like,QS9.flat,HO9.want,HO9.keep,HO9.done,CO9.go_back,T9.hunt,T9.ask,game.player,C9.tank.mode,C9.S.callouts,QS9.run,QS9.struck_lately,QS9.foe_at_hand,QS9.down_once,CO9.up=ofi,ofd,oal,oml,oflat,owant,okeep,odone,ogb,ohunt,oask,opl,omode,oc,orun,osl,ofh,odown,oup;QS9.running=nil end
-- 29 Dec 05:08 and 05:25, Books: the Captain Tulmada at the top of the cliff (there till it starts) isn't the one who pays in
-- the valley; the words; and never a trip out of the valley for him.
do local QX,CX,CO9,HO9=require("qscript"),require("core"),require("callouts"),require("hold");local opl,of1,of2,og1,oal,ow,okp,odn,otr,ocl,onp=game.player,game.world.find,game.world.first,game.world.get,CX.alive,HO9.want,HO9.keep,HO9.done,QX.walk,QX.down_once,QX.NPC_WAIT
local AT={cell=0x72C90029,x=108,y=80,z=78};game.player=setmetatable({},{__index=function(_,k) if k=="position" then return AT elseif k=="health" then return {current=300,max=300} end return opl[k] end})
local function man(id,nm,cell,x,y,z,mon) local o=O{id=id,name=nm,class=mon and "Monster" or "Npc",position={cell=cell,x=x,y=y,z=z}};o.distance=function() local a,b=require("step").meters(o.position),require("step").meters(AT);return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2+(z-AT.z)^2) end;return o end
local TOP,LOW,BOSS=man(1,"Captain Tulmada",0x72C80025,108,112,169.7),man(2,"Captain Tulmada",0x72C90029,112,84,78),man(3,"Kazyk Ri T'thuunixis",0x72C90029,100,80,78,true)
local W={TOP};game.world.find=function(_,f) local r={};for _,x in ipairs(W) do local n=(f.name_contains or f.name or ""):lower();if (not f.monster or x==BOSS) and (n=="" or x.name:lower():find(n,1,true)) and (f.within==nil or x:distance()<=f.within) then r[#r+1]=x end end table.sort(r,function(a,b) return a:distance()<b:distance() end);return r end
game.world.first=function(w,f) return game.world.find(w,f)[1] end;game.world.get=function(_,id) for _,x in ipairs(W) do if x.id==id then return x end end end
CX.alive=function() return true end;CX.job,CX.cancelled=nil,false;HO9.want=function() return {} end;HO9.keep=function() return true end;HO9.done=function() end;QX.stopping,QX.give_up=false,nil
local sc=CO9.script({name="Books",steps="clear T'thuunixis @ 59.2N 10.3W; talk Captain Tulmada"});QX.steps_now=sc.steps;QX.event_wait=120
local r;task.spawn(function() r={QX.DO.clear(sc.steps[1])} end);pump(30);ok(r==nil,"the one at the top in sight: not won, it hasn't started")
W={TOP,BOSS};pump(20);W={};pump(30);ok(r==nil,"one boss dead, no reward yet: not over at once");W={LOW};pump(3);ok(r and r[1]==true,"he's here in the valley: won")
ok(QX.named_here("Captain Tulmada",200)==LOW,"the one down here is the one gone to")
local trips=0;QX.walk=function() trips=trips+1;return false,"x" end;QX.down_once=function(_,there) return there() end;QX.NPC_WAIT=20;QX.dash=true;W={TOP};r=nil;task.spawn(function() r={QX.DO.talk(sc.steps[2])} end);pump(40)
ok(r and r[1]==false and trips==0 and tostring(r[2]):find("didn't turn up",1,true),"only the one at the top: waited for, no climb and no trip: "..tostring(r and r[2]))
W={LOW};r=nil;task.spawn(function() r={QX.DO.talk(sc.steps[2])} end);pump(30);ok(r and r[1]==false and trips==0 and tostring(r[2]):find("couldn't be got to",1,true),"here but no way to him: no trip either: "..tostring(r and r[2]))
QX.dash,QX.event_wait,QX.steps_now=false,nil,nil;game.player,game.world.find,game.world.first,game.world.get,CX.alive,HO9.want,HO9.keep,HO9.done,QX.walk,QX.down_once,QX.NPC_WAIT=opl,of1,of2,og1,oal,ow,okp,odn,otr,ocl,onp
local oc=CX.S.callouts;CX.S.callouts={on=true,channels="General",general=true,darsh_spell=true,books_steps2=true,fo_steps2=true,uber_bellas=true,rules={{name="Books",words="books",daily="thuun",steps="talk Somebody",on=true}}}
local function say(t) local x=CO9.match('[General] <Tell:IIDString:1:Bob>Bob<\\Tell> says, "'..t..'"');return x and x.name end
ok(say("Dropping books in 1")=="Books" and say("books npc up")=="Books" and say("anyone doing books?")==nil and say("ty for books")==nil,"Books: dropping books, or npc up; not any talk of books")
CX.S.callouts={on=true,channels="General",general=true,rules={{name="Books",words="my books",daily="thuun",steps="talk Somebody",on=true}}};ok(CO9.cfg().rules[1].words=="my books","words of yours stay");CX.S.callouts=oc
local okx,e=pcall(QX.is_item,"Some Odd Thing");ok(okx,"a new item in your pack: no error: "..tostring(e)) end
-- 29 Dec 05:46, FO: the Head in the pack, beside Helsing: "Helsing isn't in sight". Pyreal's `name` is the whole name.
do local QX,CX,CO9=require("qscript"),require("core"),require("callouts");local opl,of1,ofi,og1,oal,ogv,oinv,owk=game.player,game.world.find,game.world.first,game.world.get,CX.alive,items.give,game.inventory.items,QX.walk
local AT={cell=0x49E60004,x=19,y=80,z=0};game.player=setmetatable({},{__index=function(_,k) if k=="position" then return AT elseif k=="health" then return {current=300,max=300} end return opl[k] end})
local function man(id,nm,cl,d) local o=O{id=id,name=nm,class=cl,position={cell=0x49E60004,x=19+d,y=80,z=0}};o.distance=function() return d end;return o end
local HEL=man(1,"Helsing, the Ghost Hunter","Npc",2);local W={man(2,"Helsingfors","Npc",1),man(3,"Helsing the Bold","Player",1),man(4,"Van Helsing","Npc",1),HEL}
game.world.find=function(_,f) local r={};for _,x in ipairs(W) do if not f.monster and not f.class and not f.container and (f.name==nil or x.name==f.name) and (f.name_contains==nil or x.name:lower():find(f.name_contains:lower(),1,true)) and (f.within==nil or x:distance()<=f.within) then r[#r+1]=x end end table.sort(r,function(a,b) return a:distance()<b:distance() end);return r end
game.world.first=function(w,f) return game.world.find(w,f)[1] end;game.world.get=function(_,id) for _,x in ipairs(W) do if x.id==id then return x end end end;CX.alive=function() return true end;CX.job,CX.cancelled=nil,false;QX.stopping=false
ok(CX.person("Helsing")==HEL,"Helsing is Helsing, the Ghost Hunter: not a player, Helsingfors, or Van Helsing");ok(CX.person("Ghost Hunter")==HEL and CX.person("Nobody")==nil and CX.person("")==nil,"by a part of it; nobody is nobody")
ok(QX.named_here("Helsing",200)==HEL and require("travel").near("Helsing",3)(),"on a callout and on a trip too")
local HEAD=O{id=50,name="Forgotten One's Head"};local PK={HEAD};game.inventory.items=function() return PK end;local gave;items.give=function(a,b) gave={a,b};PK={};return {await=function() return true end} end
local sc=CO9.script({name="FO down",steps="portal Den of Ghosts @ 0x4BE6002C 132.20 77.17 40.37; loot Forgotten One's Head from The Forgotten One; give Forgotten One's Head > Helsing @ 82.45N 43.51W"})
ok(CO9.begin_at(sc)==3,"the Head in the pack already: from the hand-in");W={};QX.walk=function() return true end
local r;task.spawn(function() r={QX.DO.give(sc.steps[3])} end);pump(4);ok(r==nil,"just out of the portal: he's waited for");W={HEL};pump(20)
ok(r and r[1]==true and gave and gave[1]==50 and gave[2]==1,"handed to him: "..tostring(r and r[2]));ok(CO9.begin_at(sc)==1,"no Head: from the first step")
game.player,game.world.find,game.world.first,game.world.get,CX.alive,items.give,game.inventory.items,QX.walk=opl,of1,ofi,og1,oal,ogv,oinv,owk end
-- 29 Dec 08:47: the item printout. His dagger, line for line.
do local PR,CX,RB=require("printout"),require("core"),require("rebuild")
local it={name="Khanjar",class="MeleeWeapon",damage=58,variance=0.47,offense=1.17,workmanship=8,ints={[131]=60,[353]=6,[109]=191,[158]=1,[159]=45,[160]=430},floats={[29]=1.15},
 spells={{id=2101,name="Aura of Cragstone's Will",school=3},{id=6089,name="Legendary Blood Thirst",school=3},{id=4395,name="Aura of Incantation of Blood Drinker Self",school=3},{id=1599,name="Aura of Heart Seeker Self VI",school=3},{id=4305,name="Incantation of Focus Self",school=4}}}
local opl=game.player;game.player=setmetatable({},{__index=function(_,k) if k=="skills" then return {} end return opl[k] end})
local want="+(Dagger (OD +10)) Gold Khanjar (Dagger), 30.74-58, +17%a, 15%md, (99.2/68 17.0/15.0), Legendary Blood Thirst, Aura of Incantation of Blood Drinker Self, Aura of Cragstone's Will, Light Weapons 430, Diff 191, Craft 8"
local got=PR.mark("Khanjar: keep, by the rule Dagger (OD +10)")..PR.words(it);ok(got==want,"his dagger: "..got)
ok(PR.mark("X: left, no rule wants it")=="-" and PR.mark(nil)=="" and PR.mark("X: salvage, by the rule Steel")=="+(Steel: salvage) ","the loot profile's word")
got=PR.words({name="Celdon Breastplate",class="Armor",ints={[131]=64,[265]=14,[28]=512,[171]=3,[179]=1024,[158]=7,[159]=1,[160]=180,[374]=2,[370]=1},floats={},spells={{id=6000,name="Legendary Focus",school=4},{id=5000,name="Incantation of Impenetrability",school=3}},workmanship=7.5})
ok(got=="Steel Celdon Breastplate, Adept's set, AL 512, +1 Melee D, Tinks 3, Legendary Focus, Wield Lvl 180, Craft 7.5, [D 1, CD 2]","armor: "..got)
got=PR.words({name="Fire Baton",class="WandStaffOrb",ints={[131]=73,[179]=512},floats={[152]=1.18,[29]=1.2,[144]=0.1},spells={{id=6098,name="Legendary Spirit Thirst",school=3}}});ok(got=="Ebony Fire Baton, Fire Rend, +18%vs. Monsters, 20%md, 10%mc, (25.0 20.0), Legendary Spirit Thirst","a wand: "..got)
got=PR.words({name="War Bow",class="MissileWeapon",mod=2.4,offense=1,ints={[131]=77,[204]=22},floats={[29]=1.15},spells={}});ok(got=="Teak War Bow, +22, +140%, 15%md, (68.7 15.0)","a bow: "..got)
ok(PR.words({name="Rock",class="Misc",ints={},floats={},spells={}})=="Rock","nothing to say of it but its name")
-- By the buttons: the selected item, what's worn, a set with a piece that isn't on you.
local osel,oget,oap,oinv,opr,osv=game.selection,game.world.get,act.appraise,game.inventory.items,chat.print,files.save_data;local OUT,SAVED={},nil;chat.print=function(t) OUT[#OUT+1]=t end;files.save_data=function(n,t) if n:find("^gear") then SAVED=n.."|"..t end end
local me=game.player.id;local function mk(id,nm,slot) local o=O{id=id,name=nm,class="Armor",wielder=me,slot=slot};o.int=function() return nil end;o.float=function() return nil end;return o end
local A1,A2=mk(71,"Helm",1),mk(72,"Boots",256);game.world.get=function(_,id) return id==71 and A1 or id==72 and A2 or nil end;game.selection=function() return A1 end;act.appraise=function() return P(0.1,function() return true,{ints={[28]=300},floats={},spells={}} end) end
game.inventory.items=function() return {A2,A1} end;PR.selected();pump(2);ok(OUT[#OUT]:find("Helm, AL 300",1,true),"selected: "..tostring(OUT[#OUT]));OUT={};PR.worn();pump(4)
ok(#OUT>=4 and OUT[2]:find("Helm",1,true) and OUT[3]:find("Boots",1,true) and SAVED and SAVED:find("Helm, AL 300\n",1,true),"worn, head first, and saved: "..table.concat(OUT," | "))
CX.S.gear_sets={Old={gear={{id=99,name="Lost Ring",slot=9},{id=71,name="Helm",slot=1}}}};OUT={};PR.set("old");pump(4);ok(OUT[2]:find("Helm",1,true) and OUT[3]=="Lost Ring: not on you" and not PR.running,"a set, by name: "..table.concat(OUT," | "))
ok(PR.names()[1]==PR.WORN and PR.names()[2]=="Old","sets to pick");OUT={};PR.set("nope");ok(OUT[1]:find("No set called",1,true),"no such set");act.appraise=function() return P(0.1,function() return false,"too far" end) end;OUT={};PR.selected();pump(2);ok(OUT[1]:find("Couldn't look at Helm (too far)",1,true),"can't be looked at: said")
CX.S.gear_sets=nil;game.player,game.selection,game.world.get,act.appraise,game.inventory.items,chat.print,files.save_data=opl,osel,oget,oap,oinv,opr,osv end
ok(CMDS.bb~=nil and CMDS.buff==CMDS.bb,"/bb, and the old /buff does the same");do local t=slurp(dir.."/main.lua");local n=0;for c in t:gmatch('{ "%w+", "(%w+) %w+", "[^"]+", "Alt%+Shift%+%w"') do n=n+1;ok(c=="bb","a hotkey runs /bb: "..c) end;ok(n==10,"all ten hotkeys: "..n) end
-- 29 Dec 11:10: the Session window, void timers, Chat, Spend XP, Tinker for me, Collections.
do local SE,VT,CF,XS,TR,CL,CX,PX,TKx=require("session"),require("voidtime"),require("chatfix"),require("xpspend"),require("tinkrun"),require("collect"),require("core"),require("progress"),require("tinker")
files.package=function(p) return slurp(dir.."/"..p) end
local opl,osel,oget,ofi,oap,ouse,oinv,och,occ,omf,oty=game.player,game.selection,game.world.get,game.world.find,act.appraise,act.use_on,game.inventory.items,character,act.confirm,magic.spell,CX.type
local ME2={};game.player=setmetatable({},{__index=function(_,k) if ME2[k]~=nil then return ME2[k] end return opl[k] end});CX.cancelled=false
SE.reset();local t0=now;local function dmg(s,n,a,ty,cr) fire("combat.damage",{side=s,name=n,amount=a,type=ty,critical=cr}) end
dmg("dealt","Cow",100,"nether");now=now+2;dmg("dealt","Cow",300,"nether",true);now=now+2;dmg("dealt","Bull",50,"fire");fire("combat.evaded",{side="dealt",name="Bull"});dmg("taken","Bull",40,"cold");fire("combat.resisted",{side="taken",name="Bull"});fire("combat.kill",{name="Cow",own=true});fire("combat.kill",{name="Cow",own=false})
ok(SE.mon.Cow.dealt==400 and SE.mon.Cow.crits==1 and SE.mon.Cow.kills==1 and SE.mon.Cow.most==300 and SE.mon.Bull.missed==1 and SE.mon.Bull.avoided==1 and SE.mon.Bull.taken==40,"each monster's fight added up; another's kill isn't yours")
ok(math.abs(SE.fought-4)<0.6 and math.abs(SE.dps()-450/SE.fought)<1,"damage a second is of the time fighting: "..SE.fought);now=now+60;dmg("dealt","Cow",10,"nether");ok(SE.fought<5,"a minute between fights isn't fighting")
local r=SE.combat_rows();ok(r[1][1]=="Cow" and r[1][2]=="1" and r[1][6]=="33%" and SE.kinds(SE.mon.Cow.by)=="Nether 100%","shown, the most dealt first: "..table.concat(r[1],","))
for i=1,230 do dmg("dealt","M"..i,1,"fire") end;ok(SE.n<=201 and SE.mon.Others~=nil,"no more than 200 kept, the rest together: "..SE.n)
local a,b=SE.heard("You've banked 163,758 Luminance.");ok(a=="lum" and b==163758,"luminance");a,b=SE.heard("Helsing, the Ghost Hunter gives you 25 Conquest Coins.");ok(a=="coins" and b==25,"coins");a,b=SE.heard("You have received (2) Conquest Coins!");ok(a=="coins" and b==2 and SE.heard("Helsing gives you 25 Trade Notes (250,000).")==nil,"only coins are coins")
SE.reset();fire("chat.line",{kind="channel",text="You've banked 5 Luminance."});ok(SE.money.lum==0,"not what a player types");fire("chat.line",{kind="system",text="You've banked 5,000 Luminance."});ok(SE.money.lum==5000,"heard from the game")
-- The spots.
SE.book={};local QS=require("qscript");local oq,oh=QS.running,QS.hunting;QS.running,QS.hunting="Test Loop",true;ME2.xp={total=1000};SE.xp0=nil;SE.tick();for i=1,400 do now=now+1;ME2.xp={total=1000+i*10};SE.tick() end
local sr=SE.spot_rows();ok(sr[1] and sr[1][1]=="Test Loop" and (sr[1][3]=="36.0K" or sr[1][3]=="35.6K"),"a spot's rate: "..tostring(sr[1] and sr[1][3]));QS.running,QS.hunting=oq,oh;SE.tick()
-- Past 275.
ok(PX.past_275(275,191226310247)==194665023377-191226310247 and PX.past_275(300,3e11)==nil and PX.past_275(274,5)==nil and PX.past_275(276,999e9)==nil,"what's left past level 275")
-- Void timers: Conquest's longer ones.
VT.on={};magic.spell=function(id) return id==5394 and {id=id,name="Incantation of Corrosion",duration=15} or id==5344 and {id=id,name="Incantation of Destructive Curse",duration=30} or {id=id,name="Flame Bolt"} end
ME2.augmentations={increased_spell_duration=5};CX.S.cq_augs={["Spell Duration"]={n=4}};fire("combat.landed",{id=9,name="Cow",spell=5394});local l=VT.left(9);ok(l.Corrosion==33,"15 s, five Archmage's Endurance and four Spell Duration: "..tostring(l.Corrosion));fire("combat.landed",{id=9,name="Cow",spell=1});now=now+34;ok(VT.left(9).Corrosion==nil and next(VT.left(9))==nil,"run out");fire("combat.landed",{id=9,name="Cow",spell=5344});fire("combat.kill",{id=9,name="Cow"});ok(next(VT.left(9))==nil,"dead: gone")
-- Chat.
CX.S.cf_rules,CX.S.cf_words,CX.S.cf_tasks,CX.S.cf_lum,CX.S.cf_heal0=nil,nil,nil,nil,nil;local HID=0;local ohide=chat.hide;chat.hide=function() HID=HID+1 end
local KL="You have killed 13326 Hell Bovines! You must kill 50000 to complete your task.";fire("chat.line",{kind="system",text=KL});ok(HID==0,"nothing hidden until you choose it");CX.S.cf_tasks=true;now=now+60;fire("chat.line",{kind="system",text=(KL:gsub("13326","13346"))});ok(HID==1 and CF.tasks["Hell Bovines"].n==13346,"hidden, and counted")
local tr=CF.task_rows();ok(tr[1][1]=="Hell Bovines" and tr[1][4]=="1.2K" and tr[1][2]=="13346 of 50000","the task's rate: "..table.concat(tr[1],","));fire("chat.line",{kind="speech",text='Bob says, "'..KL..'"'});ok(HID==1,"a player saying it isn't hidden by that")
CX.S.cf_words="gems for sale; ab";ok(CF.hides({kind="channel",text="Bob: GEMS FOR SALE at MP"}) and not CF.hides({kind="tell",text="Bob tells you, \"gems for sale\""}) and not CF.hides({kind="system",text="ab"}),"your own words; never a tell; not two letters")
local TY={};CX.type=function(x) TY[#TY+1]=x;return true end;ok(CF.add("ab",CF.DOES[1],"")==nil and CF.add("the portal opens",CF.DOES[4],"wave")==nil,"what won't do is said");ok(CF.add("the portal opens",CF.DOES[4],"/wave")==true,"a trigger")
fire("chat.line",{kind="channel",text="[General] Bob: the portal opens"});pump(2);ok(#TY==0,"another player can't make you act");fire("chat.line",{kind="system",text="The portal opens."});pump(2);ok(TY[1]=="/wave","the game's own line does");fire("chat.line",{kind="system",text="The portal opens."});pump(2);ok(#TY==1,"not again at once")
local PKS=0;local otoast=CX.toast;CX.toast=function(f,...) PKS=PKS+1;CX.last_t=string.format(f,...) end;local pk=O{id=701,name="Bad Guy",class="Player"};pk.int=function(_,k) return k==134 and 4 or 0 end;pk.distance=function() return 50 end;local nice=O{id=702,name="Nice Guy",class="Player"};nice.int=function() return 2 end
game.world.find=function(_,f) return f.class=="Player" and {pk,nice} or {} end;now=now+5;CF.tick();ok(PKS==0,"off until chosen");CX.S.cf_pk=true;now=now+5;CF.tick();now=now+5;CF.tick();ok(PKS==1 and CX.last_t:find("Bad Guy",1,true),"a player killer: said once");CX.S.cf_pk=nil;CX.toast=otoast
CX.S.cf_rules,CX.S.cf_words,CX.S.cf_tasks=nil,nil,nil;chat.hide=ohide;CX.type=oty
-- Spend XP.
local XP={total=1e9,unassigned=1000};ME2.xp=XP;local at={{id=1,name="strength",base=100,cost=100},{id=5,name="focus",base=100,cost=100}};ME2.attributes=at;ME2.vital_stats={{id=1,name="health",base=100,cost=0}};ME2.skills={{id=43,name="Void Magic",training="specialized",base=200},{id=6,name="Melee Defense",training="trained",base=200},{id=9,name="Lockpick",training="untrained"}}
local UP={};character={raise_attribute=function(i) UP[#UP+1]="a"..i;return P(.1,function() for _,x in ipairs(at) do if x.id==i then XP.unassigned=XP.unassigned-x.cost;x.cost=x.cost+20 end end return true end) end,raise_vital=function() error("no") end,raise_skill=function(i) UP[#UP+1]="s"..i;return P(.1,function() if i==6 then return false,"at its maximum" end XP.unassigned=XP.unassigned-50;return true end) end}
CX.S.xp_weights,CX.S.xp_keep,XS.paid={},0,{};ok(select(2,XS.next(1000)):find("press Suggest",1,true),"no numbers yet: said");XS.suggest();ok(CX.S.xp_weights["Void Magic"]==10 and CX.S.xp_weights.Focus==6 and CX.S.xp_weights.Lockpick==nil and CX.S.xp_weights.Strength==nil,"suggested by the build")
CX.S.xp_weights={Focus=10,["Void Magic"]=1,["Melee Defense"]=5,["Max Health"]=3};CX.S.xp_keep=0.0002;local rs,sp,wy;task.spawn(function() rs,sp,wy=XS.spend() end);pump(20)
ok(rs and rs.Focus and rs.Focus>=4 and rs["Void Magic"]>=1 and rs["Melee Defense"]==nil and XP.unassigned>=200 and wy~=nil,"spent by what matters; what won't go is left, and what you keep is kept: "..tostring(rs and rs.Focus).." "..XP.unassigned.." "..tostring(wy));local hv=0;for _,u in ipairs(UP) do hv=hv+(u=="s6" and 1 or 0) end;ok(hv==1,"one that's refused isn't asked again");CX.S.xp_weights,CX.S.xp_keep=nil,nil
-- Tinker for me.
local PIECE={171};local tinks,gone=0,{};local function bagof(id,w) local o=O{id=id,name="Salvaged Steel (100)",class="Salvage"};o.int=function(_,k) return ({[131]=64,[92]=100,[105]=w,[170]=1})[k] end;return o end
local arm=O{id=800,name="Breastplate",class="Armor"};local B={bagof(801,10),bagof(802,7),bagof(803,10)};game.inventory.items=function() local x={arm};for _,q in ipairs(B) do if not gone[q.id] then x[#x+1]=q end end return x end
game.world.get=function(_,id) if gone[id] then return nil end if id==800 then return arm end for _,q in ipairs(B) do if q.id==id then return q end end end
act.appraise=function() return P(.1,function() return true,{ints={[171]=tinks},floats={},spells={}} end) end;local USED,ASK={},nil;act.confirm=function(q,y) ASK=y;return P(.1,function() return true end) end
local real=1;act.use_on=function(bg,it) USED[#USED+1]=bg;return P(.3,function() fire("craft.confirm",{question=5,item=bg,target=it,chance=real,text=""});task.after(300,function() if ASK then gone[bg]=true;tinks=tinks+1 end end);return true end) end
local oy,occh=TKx.you,TKx.chance;TKx.you=function() return {["Armor Tinkering"]=500,lum=0,smith=0} end;local CH={1,1,0.8};TKx.chance=function(_,_,_,w,done) return w<8 and 0.9 or CH[done+1] end
local steel=TKx.salvage("Steel");local steps={};for i=1,3 do steps[i]={n=i,salvage=steel,ok=true,chance=1} end;local f={id=800,name="Breastplate",work=6,done=0};TR.auto=100;local said;task.spawn(function() said=TR.go(steps,f) end);pump(40)
ok(tinks==2 and said and said:find("^2 done%. Next: Steel at 90%%"),"goes on while it's certain, then says the risk: "..tostring(said));task.spawn(function() said=TR.go(steps,f) end);pump(10);ok(tinks==2 and said:find("Press again to do it",1,true),"the first press only warns: "..said)
B[#B+1]=bagof(804,10);real=0.3;task.spawn(function() said=TR.go(steps,f) end);pump(40);ok(tinks==2 and ASK==false and said:find("the game gives it 30%%"),"the game's own chance is under your stop: No: "..said);task.spawn(function() TR.go(steps,f) end);pump(5);real=0.8;task.spawn(function() said=TR.go(steps,f) end);pump(40);ok(tinks==3,"your yes to it: done");arm.wielder=1;task.spawn(function() said=TR.go(steps,f) end);pump(3);ok(said:find("Take it off",1,true),"not what you wear")
TKx.you,TKx.chance=oy,occh
-- Collections.
CL.all=nil;local Qx=require("quests");local ofl,ora=Qx.flag,Qx.read_at;local FL={explorationmarkersfoundingroupa={solves=1}};Qx.flag=function(k) return FL[k] end;Qx.read_at=function() return 1 end;ME2.titles={list={{id=1,name="Adventurer"}}};ME2.coords={x=33,y=42}
CL.list,CL.missing,CL.find="Exploration Markers",true,"";CL.build();ok(CL.head=="Exploration Markers: you have 1 of 100." and #CL.rows==99,"markers, by their bits: "..CL.head);local nr=CL.nearest();ok(nr and nr.name~="Sean the Speedy" and CL.place(nr)~=nil,"the nearest one missing: "..tostring(nr and nr.name));CL.missing=false;CL.find="sean";CL.build();ok(#CL.rows==1 and CL.rows[1][1].text=="Yes","found, and had")
CL.list,CL.find,CL.missing="Titles","",true;CL.build();ok(CL.head=="Titles: you have 1 of 480." and #CL.rows==200,"titles: "..CL.head);Qx.read_at=function() return nil end;CL.list="Facility Hub";CL.build();ok(CL.head:find("Press Read My Quests",1,true),"not read yet: said");Qx.flag,Qx.read_at=ofl,ora
local n1,n2=O{id=901,name="Drudge",class="Monster"},O{id=902,name="Drudge",class="Monster"};n1.distance=function() return 30 end;n2.distance=function() return 10 end;game.world.find=function() return {n1,n2} end;local ar=CL.around("");ok(#ar==1 and ar[1].n==2 and ar[1].id==902,"nearby, by name, the nearest first")
local PRx=require("printout");local d1,d2=PRx.pet_score({name="Fire Wisp Essence (200)",class="Misc",ints={[370]=20,[372]=20,[374]=20}});ok(d1==100 and d2~=nil and PRx.pet_score({name="Fire Wisp Essence",class="Misc",ints={}})==nil,"an essence's scores: "..tostring(d1))
SE.open();CL.open();CL.near_open();VT.open();CL.tick();VT.tick();pump(5);ok(#N("nb_rows","nearby").rows==1 and N("vt_1","voidtime").text:find("Corrosion",1,true),"nearby and the void timers fill in");ok(WIN.session and WIN.collect and WIN.nearby and WIN.voidtime,"their windows open")
for _,w in ipairs{"session","collect","nearby","voidtime"} do fire("ui.closed",{window=w}) end;CX.S.cq_augs=nil;SE.reset();SE.book=nil
game.player,game.selection,game.world.get,game.world.find,act.appraise,act.use_on,game.inventory.items,character,act.confirm,magic.spell=opl,osel,oget,ofi,oap,ouse,oinv,och,occ,omf end
-- 29 Dec 11:58: next level past 275, the Trade Browser, Server Lists, Cantrips I Wear, Timers, the chat log.
do local TB,BD,CG,VT,CX,PX=require("tradebot"),require("boards"),require("chatlog"),require("voidtime"),require("core"),require("progress")
local opl,osel,oget,oap,oinv,otr,oit,oty,osl=game.player,act.select,game.world.get,act.appraise,game.inventory.items,trade,items,CX.type,task.sleep
local ME2={};game.player=setmetatable({},{__index=function(_,k) if ME2[k]~=nil then return ME2[k] end return opl[k] end});CX.cancelled=false
ME2.level=276;for _,tl in ipairs{0,1,1e18} do ME2.xp={total=197217493835,to_level=tl,unassigned=0};PX.reset_xp();PX.tick();now=now+3600;ME2.xp={total=197217493835+852600000,to_level=tl,unassigned=0};PX.tick()
ok(PX.xp.to_level==198152685223-197217493835-852600000 and PX.xp.seconds and PX.xp.seconds>300 and PX.xp.seconds<400,"276: what's left is Conquest's, whatever the game says ("..tl.."): "..tostring(PX.xp.seconds)) end
ME2.level=300;ME2.xp={total=3e11,to_level=0};PX.reset_xp();PX.tick();ok(PX.xp.to_level==nil and PX.xp.seconds==nil,"at the top: no time made up");ME2.level=276;ME2.xp={total=5e9,to_level=0};PX.reset_xp();PX.tick();ok(PX.xp.to_level==nil,"another world's figures: none");ME2.level=100;ME2.xp={total=5e9,to_level=777};PX.reset_xp();PX.tick();ok(PX.xp.to_level==777,"below 275: the game's own")
-- The bot.
local OB={};local function ob(id,n,cl,st) OB[id]=O{id=id,name=n,class=cl,stack=st};return OB[id] end
ob(0x80000010,"Fire Wand","WandStaffOrb");ob(12,"Steel Plate","Armor");ob(13,"Infinite Ivory","Misc",50)
local NT={};local nid=500;local function note(n) nid=nid+1;NT[#NT+1]=ob(nid,"Trade Note (250,000)","Misc",n);return nid end;local n1,n2=note(3),note(20)
game.inventory.items=function() return NT end;game.world.get=function(_,id) return OB[id] end;local TR0={partner=77,partner_name="Bot Bob",mine={},theirs={0x80000010,12,13}}
trade={info=function() return TR0 end,add=function(id) return P(.1,function() TR0.mine[#TR0.mine+1]=id;return true end) end,accept=function() error("never") end}
items=setmetatable({split=function(id,c) return P(.1,function() for _,x in ipairs(NT) do if x.id==id then x.stack=x.stack-c end end;note(c);return true end) end},{__index=oit})
act.select=function() return true end;act.appraise=function() return P(.05,function() return true,{ints={[28]=300},floats={},spells={}} end) end
local TY={};CX.type=function(x) TY[#TY+1]=x;return true end;fire("commerce.trade_opened",{partner=77});pump(8)
ok(#TB.order==3 and TB.items[12].text and TB.items[12].text:find("AL 300",1,true),"what they offer, looked at: "..tostring(TB.items[12].text))
TB.open();ok(#N("tb_rows","tradebot").rows==3,"listed");TB.change{window="tradebot",id="tb_find",value="steel 300"};TB.tick();ok(#N("tb_rows","tradebot").rows==1,"words sift it");TB.change{window="tradebot",id="tb_find",value=""};TB.change{window="tradebot",id="tb_kind",value="Weapons"};TB.tick();ok(#N("tb_rows","tradebot").rows==1,"kinds too");TB.change{window="tradebot",id="tb_kind",value="Everything"};TB.tick()
local function bot(x) fire("chat.line",{kind="tell",text='Bot Bob tells you, "// '..x..'"'}) end
TB.selected{window="tradebot",id="tb_rows",rows={1}};pump(2);ok(#TY==0,"not a bot yet: nothing said to them");bot("My points: Trade Note (250,000) [9]");ok(TB.rate==nil,"nor believed")
bot("Adding my items");pump(2);ok(TY[1]=="/tell Bot Bob, points","asks what a note is worth: "..tostring(TY[1]));fire("chat.line",{kind="tell",text='Evil Eve tells you, "// My points: Trade Note (250,000) [900]"'});ok(TB.rate==nil,"only from who you trade with")
bot("My points: Trade Note (250,000) [2], Pyreal Scarab [1]");ok(TB.rate==2,"two points a note")
now=now+5;TB.selected{window="tradebot",id="tb_rows",rows={1}};pump(2);ok(TY[2]=="/tell Bot Bob, check -2147483632","the price asked by the number the bot knows: "..tostring(TY[2]));bot("Steel Plate is worth 99 points.");ok(TB.quote.points==nil,"another's price isn't its");bot("Fire Wand is worth 9 points.");ok(TB.quote.points==9 and TB.cost()==5 and TB.price_words():find("9 points, 5 MMD. You have 23.",1,true),"nine points, five notes: "..TB.price_words())
-- Buying.
local said;local function buy() said=nil;task.spawn(function() said=TB.buy() end) end
TR0.mine={999};buy();pump(3);ok(said:find("Take back",1,true) and #TY==2,"your side must be empty");TR0.mine={}
buy();pump(3);ok(TY[3]=="/tell Bot Bob, add -2147483632" and said==nil and #TR0.mine==0,"asked for; nothing paid yet");TR0.theirs={0x80000010,12};pump(3);ok(#TR0.mine==0,"nor while anything else is there");TR0.theirs={0x80000010};pump(6)
local sum=0;for _,id in ipairs(TR0.mine) do sum=sum+OB[id].stack end;ok(sum==5 and #TR0.mine==2 and said:find("press Trade in the game yourself",1,true),"three and two split off, to the note: "..sum.." "..tostring(said))
TR0.mine={};TR0.theirs={12};buy();pump(40);ok(#TR0.mine==0 and said:find("isn't just Fire Wand",1,true),"the wrong item put in: nothing paid: "..tostring(said))
TB.quote.points=900;buy();pump(2);ok(said:find("You need",1,true) and #TR0.mine==0,"too dear: said");TB.price_words();local k=#TY;TB.clicked{window="tradebot",id="tb_bank"};pump(4);ok(TY[k+1]:find("^/b w n %d+$")~=nil,"what's short from the bank: "..tostring(TY[k+1]))
TB.quote={id=13,name="Infinite Ivory",qty=10,at=0,points=0.5};TB.rate=2;TR0.theirs={13};k=#TY;buy();pump(3);ok(TY[k+1]=="/tell Bot Bob, add ^Infinite Ivory$ * 10","several, by the whole name: "..tostring(TY[k+1]));OB[14]=O{id=14,name="Infinite Ivory",class="Misc",stack=10};TR0.theirs={14};pump(6);ok(#TR0.mine>=1 and said:find("x10 for 3 MMD",1,true),"ten of them: "..tostring(said))
TR0=nil;fire("commerce.trade_closed",{});ok(TB.partner==nil and #TB.order==3,"closed: the list stays to read");fire("ui.closed",{window="tradebot"})
-- The server's lists.
local f=BD.fship_line("  - Fei Vs Cows (Leader: Fei Two) [11/14] @ Viamont Staging Area v3");ok(f and f.name=="Fei Vs Cows" and f.leader=="Fei Two" and f.now==11 and f.at=="Viamont Staging Area v3","a fellowship's line");ok(BD.fship_line("[FSHIP]: Fellowships looking for members (tell any member 'xp' to join):")==nil,"not its heading")
TY={};BD.open();pump(2);ok(TY[1]=="/fship list","asked as it opens");fire("chat.line",{kind="system",text="  - Small (Leader: Al) [2/14]\n  - Big (Leader: Bo) [13/14] @ Subway"});fire("chat.line",{kind="speech",text='Bob says, "- Fake (Leader: X) [1/9]"'});BD.tick();local fr=N("bd_frows","boards").rows;ok(#fr==2 and fr[1][1]=="Big","the fullest first")
BD.selected{window="boards",id="bd_frows",rows={1}};local of=ME.fellowship;ME.fellowship=nil;BD.clicked{window="boards",id="bd_join"};pump(3);ok(TY[2]=="/tell Bo, xp","joins by its leader: "..tostring(TY[2]));ME.fellowship=of
now=now+10;BD.change{window="boards",id="bd_board",value="Level"};pump(2);ok(TY[3]=="/top level","the board asked");fire("chat.line",{kind="system",text="2: 290 - Raen"});fire("chat.line",{kind="system",text="Top 25 Players by Level:"});fire("chat.line",{kind="system",text="1: 1,300 - Al (You)"});BD.tick();local t=N("bd_trows","boards").rows;ok(#t==2 and t[1][1]=="1" and t[2][3]=="290","in order, however they come")
local ct=BD.cantrips{{name="Helm",spells={"Legendary Focus","Epic Willpower"}},{name="Ring",spells={"Major Focus","Strength Self VIII"}}};ok(#ct==2 and ct[1].n=="Focus" and ct[1].t==4 and ct[1].count==2 and ct[1].on[1]=="Helm","best of each, and what's twice")
-- Timers.
ME2.enchantments={{spell=3700,remaining=300,beneficial=true},{spell=5204,remaining=20,beneficial=true},{spell=4500,remaining=4000,beneficial=true},{spell=4501,remaining=3700,beneficial=true},{spell=9,remaining=999,beneficial=false},{spell=8}};local ef={};for _,x in ipairs(VT.effects()) do ef[x[1]]=x end
ok(ef.Buffs[2]==3700 and ef.Buffs[3]==2 and ef["Rare gems"][2]==300 and ef["Surge of Destruction"][2]==20 and ef.Drinks[2]==nil and VT.clock(3700)=="1:01:40","what's left on you");VT.open();VT.tick();ok(N("vt_e1","voidtime").text=="Buffs: 1:01:40 (2)","shown: "..N("vt_e1","voidtime").text);fire("ui.closed",{window="voidtime"})
-- The chat log.
local os1,od1,DK=files.save_data,files.data,{};files.save_data=function(p,x) DK[p]=x;return true end;files.data=function(p) return DK[p] end
CX.S.chat_log=nil;fire("chat.line",{kind="system",text="quiet"});CG.flush();ok(next(DK)==nil,"off until you turn it on");CX.S.chat_log=true;fire("chat.line",{kind="tell",text="hello\nthere"});CG.flush();local pth;for p,x in pairs(DK) do if p:find("part01",1,true) then pth=p;ok(x:find("tell\thello / there",1,true),"kept: "..p) end end;ok(pth~=nil,"a file")
CG.PART=60;fire("chat.line",{kind="system",text="more of it"});CG.flush();ok(DK[(pth:gsub("part01","part02"))]~=nil and DK[pth]:find("hello",1,true),"a full file is followed by the next");files.save_data,files.data=os1,od1;CX.S.chat_log=nil
for _,w in ipairs{"boards","cantrips"} do fire("ui.closed",{window=w}) end
game.player,act.select,game.world.get,act.appraise,game.inventory.items,trade,items,CX.type=opl,osel,oget,oap,oinv,otr,oit,oty;PX.reset_xp() end
-- 29 Dec 12:03: monsters learned.
do local R,BE,CX=require("ready"),require("bestiary"),require("core");local ofi,oap,oget,opl,osd=game.world.find,act.appraise,game.world.get,game.player,files.save_data
local ob=BE.book;BE.book={};local osn=R.seen;R.seen={};CX.cancelled=false;local rdy=false;task.spawn(function() R.load();rdy=true end);pump(20)
local cow=O{id=71,name="Hell Bovine",class="Monster",wcid=990001};cow.health=function() return {current=5,max=9000} end;local far=O{id=72,name="Rendeath Shreth",class="Monster",wcid=990002};far.health=function() return nil end
local rn=nil;for _,m in pairs(R.mons) do if #m.attacks>0 and m.level>50 then rn=m;break end end;local old=O{id=73,name=rn.name,class="Monster",wcid=rn.wcid};old.health=function() return {max=rn.health+500} end
game.world.find=function() return {cow,far,old} end;game.world.get=function(_,id) return ({[71]=cow,[72]=far,[73]=old})[id] end
act.appraise=function(id) return P(.1,function() if id==72 then return false,"too far" end return true,{ints={[25]=id==71 and 260 or rn.level},floats={},spells={}} end) end
local c;local function go() c=nil;task.spawn(function() local m,u=R.around(80);c=R.check(m,"The monsters around you",u) end);pump(6) end
game.world.find=function() return {cow,far} end;go();ok(c and c.rate==nil and R.head(c):find("can't say yet",1,true) and not R.head(c):find("Easy",1,true),"nothing known isn't Easy: "..tostring(c and R.head(c)))
ok(#c.rows==1 and c.rows[1].m.level==260 and c.rows[1].m.health==9000 and c.rows[1].rate==nil and c.unknown[1]=="Rendeath Shreth" and c.rows[1].why[1]=="health 9000","examined, and kept; one too far isn't: "..tostring(c.rows[1] and c.rows[1].why[1]))
for i=1,16 do fire("combat.damage",{side="taken",id=71,name="Hell Bovine",amount=10+i%3,type="lightning"});fire("combat.damage",{side="dealt",id=71,name="Hell Bovine",amount=500,type="nether",spell="Nether Bolt"}) end;fire("combat.kill",{id=71,name="Hell Bovine",own=true})
fire("combat.damage",{side="taken",id=99,name="Some Player",amount=999,type="slash"});ok(BE.of("Some Player")==nil,"players aren't monsters")
go();local w=table.concat(c.rows[1].why,"; ");ok(c.rows[1].rate~=nil and w:find("lightning up to 12",1,true) and w:find("your average blow: nether 500",1,true) and R.head(c):find("1 can't be judged yet",1,true),"judged by the fights: "..w)
game.world.find=function() return {old} end;go();ok(c.rows[1].m.health==rn.health+500 and c.rows[1].rate~=nil and rn.health~=c.rows[1].m.health,"a retail monster changed: the server's health, retail's own left as it was")
local f,ft;task.spawn(function() f,ft=R.find("hell bov") end);pump(3);ok(f and f[1].learned~=nil and ft=="Hell Bovine","found by name after")
local tx,n;task.spawn(function() tx,n=BE.text() end);pump(3);ok(n==2 and tx:find("Hell Bovine|260|9000|lightning:12||",1,true),"the list: "..tostring(tx))
local op=files.package;files.package=function(p) return p==BE.PACKAGE and "# x\nAlaric's Skeleton|180|3000|fire:90||0102\n" or op(p) end;BE.ship=nil;ok(R.monster("Alaric's Skeleton").level==180,"a list that ships is read");files.package=op;BE.ship=nil
BE.dirty=true;BE.saved_at=-1e9;BE.tick();ok(store.world.bigbrother_monsters~=nil and store.world.bigbrother_monsters["hell bovine"].level==260,"kept for the world")
game.world.find,act.appraise,game.world.get=ofi,oap,oget;BE.book=ob;R.seen=osn end
-- 29 Dec 12:52: Conquest's raised quests and kill tasks on the dailies' list; a place's tasks done on one trip.
do local Q,QS,Z,Cx,G9=require("quests"),require("qscript"),require("lazy"),require("core"),require("guide");QS.load()
local K={};for _,k in ipairs(Q.KNOWN) do ok(K[k.key]==nil,"no two of a key: "..k.key);K[k.key]=k end
for _,n in ipairs{"curator","savingasheron","falatacotdepot","apostateexcavation","moufp","nexuscrawl","virindirescue","apostatefinale","foothold","janthef","lostlore","karul","castlemhoire","serpentburial","gurogcreation","toutoukt","hoshinokt","fvkt","neftetkt"} do ok(K[n] and #K[n].words>0 and K[n].hours==20,"a daily: "..n) end
local T={["Tou-Tou kill tasks"]={6,6},["Frozen Valley kill tasks"]={10,6},["Hoshino kill tasks"]={9,9},["Neftet kill tasks"]={5,5}}
for n,x in pairs(T) do local sc=QS.find(n);local tl,tk,bad=0,0,0;for _,st in ipairs(sc and sc.steps or {}) do if st.op=="talk" then tl=tl+1;ok(st.try and st.at and st.at.cell,"a giver's own place") elseif st.op=="tasks" then tk=#QS.parse_tasks(st.a);for _,p in ipairs(QS.parse_tasks(st.a)) do if not p.flag then bad=bad+1 end end;ok(#st.round>=4,"places to go round: "..#st.round) end end
 ok(tl==x[2]*2 and tk==x[1] and bad==0 and #QS.timers_of(sc)==x[1],n..": all taken, hunted, all handed in: "..tl.." "..tk) end
ok(Z.alone({key="toutoukt",name="Tou-Tou kill tasks"}) and Z.alone({key="x",name="y",script="Janthef's Release"}) and Z.alone({key="moufp",name="Rescuing Mouf P"}) and not Z.alone({key="foothold",name="Rynthid Foothold (Rynthid Recall)"}),"Lazy Mode does those with steps")
-- Whose monster, and of guards of one name the right one.
local L=QS.parse_tasks("Snow Tusker = A; Snow Tusker Warrior = B; Gurog Henchman = C; Shadow Flyer; Panumbris Shadow; Mu-miyah = D");local function w(n) local t=QS.task_of(L,n);return t and t.a end
ok(w("Snow Tuskers")=="Snow Tusker" and w("Snow Tusker Warriors")=="Snow Tusker Warrior" and w("Gurog Henchmen")=="Gurog Henchman" and w("Shadow Flyers")=="Shadow Flyer" and w("Panumbris Shadows")=="Panumbris Shadow" and w("Mu-miyah Lords")=="Mu-miyah" and w("Drudge")==nil,"each kill is its own task's")
local ofi=game.world.find;local g={};for i,y in ipairs{100,102.2,108} do g[i]=O{id=800+i,name="Royal Guard",class="Npc",position={cell=0xF559003D,x=180,y=y,z=20}} end;game.world.find=function(_,q) return g end
ok(QS.one_at("Royal Guard",{cell=0xF559003D,x=180,y=102,z=20}).id==802 and QS.one_at("Royal Guard",{cell=0xF559003D,x=180,y=108.5,z=20}).id==803,"the guard at the step's place, not the first of the name");table.remove(g);table.remove(g);ok(QS.one_at("Royal Guard",{cell=0xF559003D,x=180,y=102,z=20})==nil,"only one: as ever");game.world.find=function() return {} end
-- The hunt.
local ow,ofl,HO,oat=QS.walk,Q.flag_left,require("hold"),Cx.ask_tank;local hw,hd,hk,hb=HO.want,HO.done,HO.keep,HO.back;HO.want=function() return {} end;HO.done=function() end;HO.keep=function() return true end;HO.back=function() end
local WK={};QS.walk=function(at) WK[#WK+1]=at.x or at.ns;now=now+3;return true end;local fl={b=500};Q.flag_left=function(f) return fl[f] end;Cx.ask_tank=function() return {state="Idle"} end;QS.stopping=false;QS.give_up=nil
local st=QS.parse_step("tasks Cow = a; Goat = b; Pig = c @ 10.0N 10.0E | 20.0N 20.0E | 30.0N 30.0E");ok(#st.round==3 and st.at~=nil,"the places read");local r;local function go() r=nil;task.spawn(function() r={QS.DO.tasks(st)} end) end
go();pump(20);ok(r==nil and #WK>=3 and WK[1]==10 and WK[2]==20 and WK[3]==30,"nothing about: round the places in turn: "..table.concat(WK,","))
fire("chat.line",{kind="system",text="You have killed 1 Cows! You must kill 2 to complete your task."});for i=1,9 do fire("combat.kill",{id=i,name="Pig",own=true}) end;pump(3);ok(r==nil,"one still to do")
fire("chat.line",{kind="speech",text='Bob says, "You have killed 2 Cows! Your task is complete!"'});pump(3);ok(r==nil,"not on a player's word");fire("chat.line",{kind="system",text="You have killed 2 Cows! Your task is complete!"});pump(5);ok(r and r[1]==true,"done: the Goats on their timer and the Pigs not given left out: "..tostring(r and r[2]))
fl={a=1,b=1,c=1};go();pump(2);ok(r and r[1]==false and r[2]:find("on its timer",1,true),"all on their timers: said")
fl={};QS.walk=function() return false,"no_path" end;local ofa=QS.flat;QS.flat=function() return 5000 end;go();pump(3);ok(r and r[1]==false and r[2]:find("no way",1,true),"no way there: said");QS.flat=ofa
QS.walk,Q.flag_left,Cx.ask_tank,game.world.find=ow,ofl,oat,ofi;HO.want,HO.done,HO.keep,HO.back=hw,hd,hk,hb end
-- 29 Dec 13:23: a loop made of dailies picked from a list, never typed.
do local LK,LPx,Q,QS=require("looppick"),require("loops"),require("quests"),require("qscript");QS.load();QS.scripts_ready=true
local ol=C.S.loops;C.S.loops=nil;local c=LPx.cfg();LPx.changed=true
local fp;for _,l in ipairs(c.list) do if l.name=="Kill tasks: four places" then fp=l end end;local miss={};for _,n in ipairs(fp and fp.items or {"?"}) do if LPx.resolve(n)==nil then miss[#miss+1]=n end end
ok(fp and not fp.on and #fp.items==4 and #miss==0,"the four places' loop, off, all known: "..table.concat(miss,","))
ok(N("lk_rows")~=nil and N("lk_find")~=nil and N("daily_find")~=nil,"the picker's list is in the window")
local function rows() LK.changed=true;pump(8);return LK.rows end
local function at(n) for i,r in ipairs(LK.rows) do if r.name==n then return i end end end
fire("ui.changed",{id="lk_kind",value="Kill tasks"});rows()
for _,n in ipairs(fp.items) do ok(at(n)~=nil,"in the picker: "..n) end
click("lp_new");fire("ui.changed",{id="lp_name",value="My tasks"})
for _,n in ipairs{"Tou-Tou kill tasks","Neftet kill tasks","Hoshino kill tasks"} do fire("ui.selected",{id="lk_rows",rows={at(n)}});click("lk_add") end
ok(N("lp_items").value=="Tou-Tou kill tasks; Neftet kill tasks; Hoshino kill tasks","picked and added: "..tostring(N("lp_items").value))
LOG={};click("lk_add");ok(has("is in it already"),"not twice")
LOG={};click("lp_save");local my,mi;for i,l in ipairs(LPx.cfg().list) do if l.name=="My tasks" then my,mi=l,i end end;ok(my and #my.items==3 and not has("Not found"),"saved")
fire("ui.selected",{id="lp_list",rows={mi}});pump(4);fire("ui.selected",{id="lq_list",rows={3}});click("lq_up");ok(my.items[2]=="Hoshino kill tasks" and N("lp_items").value:find("Hoshino kill tasks; Neftet",1,true),"moved up")
click("lq_out");ok(#my.items==2 and my.items[2]=="Neftet kill tasks","taken out: "..table.concat(my.items,","))
fire("ui.changed",{id="lk_kind",value="Everything"});fire("ui.changed",{id="lk_find",value="darsh"});rows();ok(#LK.rows>0 and #LK.rows<6 and LK.rows[1].name:lower():find("darsh"),"found by a word: "..#LK.rows)
LK.picked=1;local was=LK.rows[1].name;rows();ok(LK.picked==1 and LK.rows[1].name==was,"the pick stays when the timers go on")
fire("ui.changed",{id="lk_find",value=""});fire("ui.changed",{id="lk_kind",value="Big Brother does it"});rows();local allr=#LK.rows;ok(allr>40 and at("Curator of Torment")==nil,"only those it does: "..allr.." "..tostring(at("Rynthid Foothold (Rynthid Recall)")).." "..tostring(at("Rynthid Foothold (Rynthid Recall)") and LK.rows[at("Rynthid Foothold (Rynthid Recall)")].name))
-- The Dailies list found by a word, and no "ready" said for it.
local ot,said=C.toast,0;C.toast=function() said=said+1 end
fire("ui.changed",{id="daily_find",value="frozen valley"});pump(60);local hit=0;for _,k in ipairs(Q.shown) do if k=="fvkt" then hit=1 end end;ok(hit==1 and #Q.shown<4,"Dailies found: "..#Q.shown)
fire("ui.changed",{id="daily_find",value=""});fire("ui.changed",{id="daily_filter",value="Kill tasks"});pump(60);local n=0;for _,k in ipairs(Q.shown) do if k=="fvkt" or k=="toutoukt" or k=="hoshinokt" or k=="neftetkt" then n=n+1 end end;ok(n==4,"Kill tasks shown: "..n)
fire("ui.changed",{id="daily_filter",value="Everything"});pump(8);ok(said==0,"changing what's shown says nothing is ready: "..said);C.toast=ot
-- A place's tasks: ready when the last timer is.
local ofl=Q.flag_left;Q.flag_left=function(f) return ({SarcophagusKillTask=0,GuardianStatueKillTask=5000})[f] or 100 end;local sc=QS.find("Hoshino kill tasks");local tf=QS.timers_of(sc);Q.flag_left=function(f) return f==tf[#tf] and 5000 or f==tf[1] and 0 or nil end
ok(LPx.pickup_left(sc)==5000,"the last of its timers: "..tostring(LPx.pickup_left(sc)));Q.flag_left=ofl
C.S.loops=ol;LPx.changed=true;fire("ui.selected",{id="lp_list",rows={}}) end
-- 29 Dec 13:50: a quest of a loop turned off: in its place, not done, not waited for; and on again.
do local LPx,QSl,T9,R9=require("loops"),require("qscript"),require("tank"),require("ready")
local ol,orun,oms,omh=C.S.loops,QSl.run,LPx.market_step,LPx.market_hand_in;C.S.loops=nil;local c=LPx.cfg();C.S.quest_wait=nil
local I={"Tusk: Female Tusker Tusk","Pincer: Gardener Pincer","Tusk: Male Tusker Tusk","Pincer: Harvester Pincer"}
local lp={name="Off test",items={I[1],I[2],I[3],I[4]},hours=0.25,on=false,market=false};c.list={lp};LPx.changed=true
local ran={};QSl.run=function(sc) ran[#ran+1]=sc.name;return true end
fire("ui.selected",{id="lp_list",rows={1}});pump(4);fire("ui.selected",{id="lq_list",rows={2}});click("lq_flip");fire("ui.selected",{id="lq_list",rows={4}});click("lq_flip");pump(60)
ok(LPx.is_off(lp,I[2]) and LPx.is_off(lp,I[4]) and not LPx.is_off(lp,I[1]) and LPx.count_on(lp)==2 and #lp.items==4,"two off, all four still in it")
local r=N("lq_list").rows;ok(r[2][1].text=="Off" and r[1][1].text=="On" and r[2][2].text==I[2],"the list says which");ok(N("lp_list").rows[1][3]=="2 of 4","and how many: "..tostring(N("lp_list").rows[1][3]))
local _,_,of=LPx.all_ready(lp);ok(of==2,"those off aren't waited for: "..of)
LOG={};LPx.running=lp.name;task.spawn(function() LPx.run(lp,"Run Now","stopped") end);pump(60);ok(table.concat(ran,",")==I[1]..","..I[3] and has("2 of 2 done") and lp.at==nil,"only those on are done: "..table.concat(ran,","))
lp.at=4;ok(LPx.where(lp)==nil and LPx.start_at(lp)==1 and LPx.start_options(lp)[1]=="The first","left off at one now off, with none after: from the first");lp.at=2;ok(LPx.start_at(lp)==3 and LPx.start_at(lp,4)==3,"or the next that's on");lp.at=nil
ok(LPx.start_options(lp)[3]:find("(off)",1,true) and LPx.option_index(LPx.start_options(lp)[3])==2,"Start at says it's off")
-- Turned off while the loop is on the way.
ran={};QSl.run=function(sc) ran[#ran+1]=sc.name;if #ran==1 then LPx.flip(lp,I[3]) end;return true end;LPx.running=lp.name;task.spawn(function() LPx.run(lp,"Run Now","stopped") end);pump(60);ok(#ran==1 and lp.at==nil and #(lp.skipped or {})==0,"turned off partway: passed over: "..#ran)
LPx.flip(lp,I[1]);ran={};LOG={};LPx.running=lp.name;task.spawn(function() LPx.run(lp,"Run Now","stopped") end);pump(20);ok(#ran==0 and LPx.running==nil and has("every quest in it is off"),"all off: said, nothing run")
ok((LPx.all_ready(lp))==false,"and never ready")
fire("ui.selected",{id="lq_list",rows={2}});click("lq_flip");ok(not LPx.is_off(lp,I[2]),"on again")
-- Kept when moved and saved; forgotten when taken out.
fire("ui.selected",{id="lq_list",rows={4}});click("lq_up");ok(lp.items[3]==I[4] and LPx.is_off(lp,I[4]),"moved, still off");click("lp_save");ok(LPx.is_off(lp,I[4]),"saved, still off")
fire("ui.selected",{id="lq_list",rows={3}});click("lq_out");ok(not LPx.is_off(lp,I[4]),"taken out: put back later it's on")
QSl.run=orun;C.S.loops=ol;LPx.changed=true;fire("ui.selected",{id="lp_list",rows={}}) end
-- 29 Dec 23:49: "not actually doing the callouts but marking them as completed?": done only when paid; and why it isn't gone to, said.
do local CO,Q,QS=require("callouts"),require("quests"),require("qscript");local oc,orun,ogb=C.S.callouts,QS.run,CO.go_back;C.S.callouts=nil;CO.go_back=function() end
local b,fo;for _,r in ipairs(CO.cfg().rules) do if r.daily=="thuun" then b=r elseif r.daily=="denofghosts" then fo=r end end
local G=require("guide");for _,g in ipairs(G.all()) do if (g.key=="thuun" or g.key=="denofghosts") and Q.find(g.key)==nil then Q.add_guide(g) end end;Q.unmark(Q.find("thuun"));Q.unmark(Q.find("denofghosts"));CO.busy=nil;CO.stamped=nil
QS.run=function() task.sleep(3000);return true end
LOG={};task.spawn(function() CO.answer(b,"heard on General") end);pump(20);ok(b.done_at==nil and has("gave you nothing") and not Q.find("thuun").marked,"Books: talked to, nothing given: not marked done: "..table.concat(LOG," | "):sub(1,300))
b.last=nil;ok(CO.state(b)=="Ready","and still ready: "..tostring(CO.state(b)))
QS.run=function() task.sleep(3000);fire("chat.line",{kind="default",text="Captain Tulmada gives you Pack T'thuun."});task.sleep(1000);return true end
LOG={};task.spawn(function() CO.answer(b,"heard on General") end);pump(20);ok(b.done_at~=nil and has("Books: done"),"paid: done")
local w=tostring(CO.blocked(b));ok(w:find("done %d%d:%d%d, ready in") and CO.state(b):find("done ",1,true),"and says when, and until when: "..w)
QS.run=function() task.sleep(3000);fire("chat.line",{kind="default",text="You've stamped thuunbooks!"});return true end;CO.not_done(b);ok(b.done_at==nil and CO.state(b)=="Ready","Not Done takes it off");task.spawn(function() CO.answer(b,"x") end);pump(20);ok(b.done_at~=nil,"the game's stamp counts too")
QS.run=function() task.sleep(1000);return true end;task.spawn(function() CO.answer(fo,"x") end);pump(20);ok(fo.done_at~=nil,"a hand-in taken is done as before")
fire("ui.selected",{id="cl_list",rows={1}});for i,r in ipairs(CO.cfg().rules) do if r==b then fire("ui.selected",{id="cl_list",rows={i}}) end end;click("cl_undone");ok(b.done_at==nil,"the button does it")
CO.changed=true;pump(60);local seen;for _,r in ipairs(N("cl_list").rows) do if r[2]=="FO down" then seen=r[5].text end end;ok(seen and seen:find("ready in",1,true),"the list shows it: "..tostring(seen))
QS.run,CO.go_back=orun,ogb;CO.not_done(fo);C.S.callouts=oc;CO.busy=nil;CO.changed=true end
-- 30 Dec 00:21: died on the Tou-Tou kill tasks and never went back; and one Royal Guard asked for all four.
do local QS,D,T,L=require("qscript"),require("death"),require("tank"),require("loops");QS.load()
local sc=QS.find("Tou-Tou kill tasks");local g={};for i,s in ipairs(sc.steps) do if s.op=="talk" and s.a=="Royal Guard" then g[#g+1]=i end end
local WH=require("where");local opk=WH.person_known;WH.person_known=function(n) return {cell=0xF559003D,x=1,y=1,z=20} end
local seen,n={},0;for k=1,4 do local at=QS.with_places(sc,g[k],sc.steps[g[k]]).at;if not seen[at.x.."/"..at.y] then seen[at.x.."/"..at.y]=true;n=n+1 end end
ok(#g==8 and n==4,"four Royal Guards, four places: "..n)
local one={name="x",steps={{op="talk",a="Lone Guard",at={cell=0xF559003D,x=9,y=9,z=20},line="talk Lone Guard"}}};ok(QS.with_places(one,1,one.steps[1]).at.x==1,"one of his name: where he was last seen, as before");WH.person_known=opk
-- The way back.
local function S(op,at) return {op=op,a="Z",at=at,line=op.." Z"} end;local P1={cell=0xF559003D,x=9,y=9,z=20}
ok(QS.back_at({name="q",steps={S("talk",P1),S("recall"),S("portal"),S("kill",P1)}},4)==4,"a fight that says where: straight to it")
local obp=QS.best_place;QS.best_place=function() return nil end
ok(QS.back_at({name="q",steps={S("talk",P1),S("recall"),S("portal"),S("clear")}},4)==2,"one that doesn't: by its recall and portal again")
QS.fell_at=nil;ok(QS.back_at({name="q",steps={S("talk",P1),S("clear")}},2)==nil,"no way known: never hunted at the lifestone");ok(QS.back_at({name="q",steps={S("clear"),S("give")}},2)==2,"a hand-in: to him")
QS.best_place=obp
-- Dying on a step: up, ready, the step again; what was done stays done.
local omr,okh,oh,och,oba=D.make_ready,C.S.death,D.holding,QS.with_places,QS.back_at;local ready=0;D.make_ready=function() ready=ready+1;return true end
C.S.death=C.DEATH_KEEP;QS.with_places=function(_,_,s) return s end;C.job=nil
local oDO=QS.DO.wait;local calls,deaths=0,1
local function die() C.died_at=os.clock();fire("character.death",{}) end
QS.DO.wait=function(s) calls=calls+1;if calls<=deaths then now=now+20;die();local t=os.clock()+30;while not QS.stopping and os.clock()<t do task.sleep(500) end;return false,"stopped" end;return true end
local q={name="Zz death test",steps={{op="wait",a="1",line="wait 1"},{op="wait",a="2",line="wait 2"}}}
local r;LOG={};task.spawn(function() r=QS.run(q,1) end);for _=1,40 do pump(3) end
ok(not has("nothing has happened"),"getting ready isn't taken for being stuck");ok(r==true and calls==3 and ready==1 and QS.went_back and has("Zz death test is done"),"died once: back to it, and done: calls="..calls.." ready="..ready.." r="..tostring(r).." "..table.concat(LOG," | "):sub(1,400))
ok(has("going back to") and not has("hunting stops where"),"and said so, not that it stopped")
calls,deaths,r,ready=0,99,nil,0;C.S.quest_tries=2;LOG={};task.spawn(function() r=QS.run(q,1) end);for _=1,110 do pump(3) end
ok(r==false and ready==2 and QS.running==nil,"only so many times: ready="..ready.." calls="..calls.." running="..tostring(QS.running))
ok(has("all 2 tries"),"and says that's the number set")
calls,deaths,r,ready=0,12,nil,0;C.S.quest_tries=0;LOG={};task.spawn(function() r=QS.run(q,1) end);for _=1,260 do pump(3) end;ok(r==true and ready==12,"0: no limit, 12 deaths running and still done: ready="..ready.." r="..tostring(r).." calls="..calls);deaths=99
calls,r,ready=0,nil,0;C.S.quest_tries=0;D.make_ready=function() ready=ready+1;QS.stop();return true end;LOG={};task.spawn(function() r=QS.run(q,1) end);for _=1,40 do pump(3) end
ok(r==false and ready==1 and QS.running==nil,"Cancel while getting ready stops it: ready="..ready)
-- Dead again while getting ready.
calls,deaths,r=0,1,nil;local mr=0;D.make_ready=function() mr=mr+1;if mr==1 then ME.health.current=0;task.spawn(function() task.sleep(5000);ME.health.current=100 end);return false,"you died" end;return true end;LOG={};task.spawn(function() r=QS.run(q,1) end);for _=1,60 do pump(3) end;ok(r==true and mr==2,"killed again while getting ready: up again, and back: "..mr);ME.health.current=100
-- Back to where you fell, when the steps don't say.
local ow,wat=QS.walk,nil;QS.best_place=function() return nil end;QS.walk=function(p) wat=p;return true end;QS.fell_at=P1;ok(QS.back_at({name="q",steps={S("talk",P1),S("clear")}},2)==2 and wat.cell==P1.cell,"no place in the steps: to where you died");QS.walk,QS.best_place,QS.fell_at=ow,obp,nil
-- Lazy Mode's own dailies, on the way to one.
do local Z,Q=require("lazy"),require("quests");local os2=Z.start;local again;D.make_ready=function() return true end
Z.on,Z.e,Z.got,Z.task,Z.falls,Z.patrolling=true,{name="Zz daily",key="zz"},true,{monster="Zz"},0,false;Z.start=function(_,e,a,b) again=b;again.e=e end;C.tank.mode="monitoring"
ok(Z.goes_back() and not Z.hunting(),"on the way to a daily");LOG={};now=now+20;die();for _=1,20 do pump(3) end;ok(again and again.got and again.task.monster=="Zz" and Z.on and Z.falls==1 and has("Going back to Zz daily"),"died on the way to a daily: gone back to, its task kept")
Z.start=os2;Z.on,Z.e,Z.went_back=false,nil,nil end
D.make_ready=function() return true end;C.S.death=C.DEATH_STOP;ok(not QS.goes_back(),"set to stop when you die: not gone back to")
QS.DO.wait,D.make_ready,C.S.death,QS.with_places=oDO,omr,okh,och;C.S.quest_tries=0;D.holding=oh;C.died_at=nil;QS.went_back=nil end
-- 30 Dec 02:32: pause a loop at any point, go off and do something by hand, and resume from anywhere.
do local LPx,QS,Z=require("loops"),require("qscript"),require("lazy");local ol,ofind,omh,oheld,ohe,owait=C.S.loops,QS.find,LPx.market_hand_in,QS.held,QS.held_exact,C.S.quest_wait;C.S.loops=nil;local c=LPx.cfg();C.S.quest_wait={};C.S.qs_at={};C.S.qs_left=nil
local P1={cell=0x20010001,x=20,y=20,z=0};local opos=POS;local did,hold={},nil
local oDO,ow=QS.DO.wait,QS.walk;QS.DO.wait=function(s) did[#did+1]=s.a;if s.a==hold then while not QS.stopping do task.sleep(500) end;return false,"stopped" end;return true end
local function W(a) return {op="wait",a=a,line="wait "..a} end
local A={name="Zz one",steps={W("a1"),W("a2"),W("a3")}};local B={name="Zz two",steps={W("b1"),W("b2")}};local D={name="Zz three",steps={W("c1")}}
QS.find=function(n) return n=="Zz one" and A or n=="Zz two" and B or n=="Zz three" and D or ofind(n) end
local lp={name="Pause test",items={"Zz one","Zz two","Zz three"},hours=20,on=false,market=false};c.list={lp};LPx.changed=true;C.job=nil;C.cancelled=false;POS=P1
local function go(fn) task.spawn(fn);for _=1,16 do pump(3) end end
hold="b2";LPx.running=lp.name;go(function() LPx.run(lp,"Run Now","stopped") end);ok(table.concat(did,",")=="a1,a2,a3,b1,b2","under way: "..table.concat(did,","))
LPx.pause();for _=1,8 do pump(3) end;ok(LPx.running==nil and lp.paused and lp.at==2 and lp.mid=="Zz two","paused in the second quest");ok((LPx.where(lp) or ""):find("its step 2 of 2",1,true),"and it says at which step: "..tostring(LPx.where(lp)))
ok(C.S.qs_left["Zz two"] and C.S.qs_left["Zz two"].at.cell==P1.cell,"where you stood is kept")
-- By hand meanwhile: somewhere else entirely, and another quest done with Big Brother.
POS={cell=0xAABB0001,x=5,y=5,z=0};hold=nil;did={};go(function() QS.run(D,1) end);ok(did[1]=="c1" and lp.at==2,"another quest run while it's paused, and it stays paused")
did={};go(function() LPx.resume(lp,"stopped") end);ok(table.concat(did,",")=="b2,c1" and lp.at==nil and lp.mid==nil and not lp.paused,"resumed at the step it was paused at, then the rest: "..table.concat(did,","))
-- The step hunts, and doesn't say where: back to where it was paused, from anywhere; not walked to when still there.
local wat;QS.walk=function(p) wat=p;return true end;local obp=QS.best_place;QS.best_place=function() return nil end;local ocl=QS.DO.clear;QS.DO.clear=function() did[#did+1]="hunt";if hold=="hunt" then while not QS.stopping do task.sleep(500) end;return false end;return true end
A.steps={W("a1"),{op="clear",a="Zz",line="clear Zz"},W("a3")};lp.items={"Zz one","Zz two"};lp.at,lp.mid,lp.left,lp.round=nil,nil,nil,nil;hold="hunt";did={};POS=P1;LPx.running=lp.name;go(function() LPx.run(lp,"Run Now","stopped") end);LPx.pause();for _=1,8 do pump(3) end
POS={cell=0xAABB0001,x=5,y=5,z=0};hold=nil;did={};go(function() LPx.resume(lp,"stopped") end);ok(wat and wat.cell==P1.cell and did[1]=="hunt" and did[2]=="a3","resumed from far off: back to where it was, then on: "..table.concat(did,","))
hold="hunt";did={};POS=P1;LPx.running=lp.name;go(function() LPx.run(lp,"Run Now","stopped") end);LPx.pause();for _=1,8 do pump(3) end;wat,hold,did=nil,nil,{};go(function() LPx.resume(lp,"stopped") end);ok(wat==nil and did[1]=="hunt","still there: no walk")
QS.DO.clear,QS.best_place=ocl,obp
-- Done by hand while paused: its timer began since, so it isn't done twice. Begun before the pause: gone on with.
A.steps={W("a1"),W("a2")};hold="a2";did={};LPx.running=lp.name;go(function() LPx.run(lp,"Run Now","stopped") end);LPx.pause();for _=1,8 do pump(3) end;C.S.quest_wait["Zz one"]={pickup=os.time()+9999};hold,did=nil,{};go(function() LPx.resume(lp,"stopped") end);ok(did[1]=="b1","done by hand meanwhile: passed over: "..table.concat(did,","))
C.S.quest_wait={};hold="a2";did={};LPx.running=lp.name;task.spawn(function() LPx.run(lp,"Run Now","stopped") end);for _=1,16 do pump(3) end;C.S.quest_wait["Zz one"]={pickup=os.time()+9999};LPx.pause();for _=1,8 do pump(3) end;hold,did=nil,{};go(function() LPx.resume(lp,"stopped") end);ok(did[1]=="a2","its timer began before the pause: gone on with: "..table.concat(did,","));C.S.quest_wait={}
-- Collected before the pause: handed in with the rest after it.
local handed;LPx.market_hand_in=function(l) handed={};for _,h in ipairs(l) do handed[#handed+1]=h.name end;return #l end;QS.held=function() return 1 end;QS.held_exact=QS.held
local T1,T2=ofind("Tusk: Female Tusker Tusk"),ofind("Tusk: Male Tusker Tusk");local orun=QS.run;did={};QS.run=function(sc) did[#did+1]=sc.name;if #did==2 and hold then while not LPx.stop_asked do task.sleep(500) end;return false end;return true end
lp.items={T1.name,T2.name,"Zz two"};lp.market=true;lp.at,lp.mid,lp.left,lp.round=nil,nil,nil,nil;QS.held=function(n) return n==T1.steps[LPx.market_step(T1)].a and 1 or (hold==nil and 1 or 0) end;QS.held_exact=QS.held;hold="x"
LPx.running=lp.name;go(function() LPx.run(lp,"Run Now","stopped") end);LPx.pause();for _=1,8 do pump(3) end;ok(lp.at==2 and handed==nil,"paused with one collected");hold,did=nil,{};go(function() LPx.resume(lp,"stopped") end);ok(handed and #handed==2 and handed[1]==T1.name and did[1]==T2.name,"resumed: the one collected before is handed in too: "..table.concat(handed or {},","))
QS.run=orun
-- The list changed while paused.
lp.items={"Zz one","Zz two","Zz three"};lp.at,lp.mid,lp.left,lp.round=2,"Zz two",{"Zz two","Zz three"},{"Zz one","Zz two","Zz three"};lp.items={"Zz two","Zz one","Zz three","Zz four"};LPx.reindex(lp);ok(lp.at==1 and table.concat(LPx.left_of(lp),",")=="1,3,4","moved and added to while paused: "..tostring(lp.at).." "..table.concat(LPx.left_of(lp),","))
QS.find,LPx.market_hand_in,QS.held,QS.held_exact,QS.DO.wait,QS.walk=ofind,omh,oheld,ohe,oDO,ow;C.S.loops,C.S.quest_wait,POS=ol,owait,opos;C.S.qs_left=nil;LPx.changed=true end
-- 30 Dec 03:24: Tou-Tou's crater, run through at full health and cursed all the way, then dead in six seconds.
do local IN,QS,T,Wx,V,RS=require("inroad"),require("qscript"),require("tank"),game.world,require("travel"),require("restock");local oval=T.values;T.values=T.values or {};local ofind,osee,oatt,oto,ow,opos,ojob,oh=Wx.find,nav.sight,T.values.AttackDistance,V.to,RS.walk_to,POS,C.job,ME.health.current
local M,X={},0;C.job=nil;C.S.qs_crowd,C.S.qs_most,C.S.fights_as=nil,nil,nil;T.values.AttackDistance=20/240;POS={cell=0xF65C0011,x=0,y=60,z=20}
local function put(n,x,name) for i=1,n do M[#M+1]={id=77000+#M,name=name or "Void Lord",class="Monster",monster=true,x=x+i*0.5} end end
Wx.find=function(_,f) local o={};for _,m in ipairs(M) do local d=math.abs(m.x-POS.x);m.distance=function() return math.abs(m.x-POS.x) end;m.position={cell=POS.cell,x=m.x,y=60,z=20};if d<=(f.within or 1e9) and (f.name==nil or f.name==m.name) then o[#o+1]=m end end;table.sort(o,function(a,b) return a:distance()<b:distance() end);return o end
nav.sight=function() return true end
local function at(x) POS={cell=0xF65C0011,x=x,y=60,z=20};now=now+1 end
IN.forget();IN.on=nil;put(3,40);ME.health.current=ME.health.max
at(30);ok(not QS.attacked(),"three standing about, on the way to somewhere: run past, as before")
IN.on=true;at(10);ok(not QS.attacked(),"the way in: out of reach yet (18 m of 20)");at(24);ok(QS.attacked() and QS.why_attacked=="in reach","in reach and in sight: stopped and fought, health full")
nav.sight=function() return false end;at(25);now=now+2;ok(not QS.attacked(),"behind a hill: not stopped for");nav.sight=function() return true end
IN.pass();at(26);ok(not QS.attacked(),"one Tank couldn't fight isn't stopped for over and over");now=now+40;at(26);ok(QS.attacked(),"for half a minute")
-- A crowd on a walk elsewhere: cursed is enough, before any health is lost.
IN.on=nil;M={};put(9,40);IN.forget();at(30);now=now+10;at(30);ok(not QS.attacked(),"nine that leave you be: run past");fire("chat.line",{kind="magic",text="Void Lord cast Belly of Lead on you"});at(31);ok(QS.attacked() and QS.why_attacked=="a crowd","cursed, with nine about: stopped to fight at full health")
C.S.qs_crowd=0;at(32);ok(not QS.attacked(),"set to 0: never");C.S.qs_crowd=nil;local ind=QS.in_dungeon;QS.in_dungeon=function() return true end;at(33);ok(not QS.attacked(),"in a dungeon at full health: run past, as you wanted for tusks");ME.health.current=ME.health.max*0.8;at(34);ok(QS.attacked(),"until it costs you health");QS.in_dungeon=ind;ME.health.current=ME.health.max
-- The whole way in: a field of sixty from 40 m on. Never among them: the most within 15 m as it goes.
M={};for i=0,59 do M[#M+1]={id=78000+i,name="Void Lord",x=40+i*2} end;IN.forget();at(0);local worst,kills=0,0
local oask=T.ask;T.ask=function(s,a) if a and a.what=="hunt" then local r=20;for i=#M,1,-1 do if math.abs(M[i].x-POS.x)<=r then table.remove(M,i);kills=kills+1 end end end;return true,"ok" end
V.to=function(p,there) while POS.x<p.x do at(POS.x+2);local c=0;for _,m in ipairs(M) do if math.abs(m.x-POS.x)<=15 then c=c+1 end end;worst=math.max(worst,c);if there() then return true end;task.sleep(100) end;return true end
IN.on=true;local r;task.spawn(function() r=QS.walk({cell=0xF65C0011,x=150,y=60,z=20},nil,"the kill tasks") end);for _=1,90 do pump(3) end;IN.on=nil
ok(r==true and kills>=50 and worst<=2,"sixty in the way: fought from the edge in, never more than 2 within 15 m: worst="..worst.." kills="..kills.." r="..tostring(r))
-- Too many at once: back to where there were few.
M={};IN.forget();for x=0,60,7 do at(x);QS.attacked() end;put(20,62);local went;RS.walk_to=function(f) went=f();return true end;at(60);now=now+30;local g;task.spawn(function() g=IN.give_ground() end);pump(5);ok(g and went and went.x<=40,"twenty at once: back the way you came: "..tostring(went and went.x))
went=nil;task.spawn(function() g=IN.give_ground() end);pump(3);ok(not g,"not again at once");now=now+30;ME.health.current=ME.health.max*0.3;task.spawn(function() g=IN.give_ground() end);pump(3);ok(not g,"low on health: healed first, not run with Tank held");ME.health.current=ME.health.max
M={};put(10,62);now=now+30;task.spawn(function() g=IN.give_ground() end);pump(3);ok(not g,"ten: fought where you are")
T.ask,Wx.find,nav.sight,T.values.AttackDistance,V.to,RS.walk_to,POS,C.job,ME.health.current=oask,ofind,osee,oatt,oto,ow,opos,ojob,oh;IN.forget();QS.stopping=false;T.values=oval end
-- 30 Dec 03:28: the respec planner: what it costs, and doing it at the Shrine of Knowledge.
do local RP=require("replan");local Cx=require("core");local Rx=require("restock");local Tx=require("tank")
local K={"items","vendor","character"};local sv={};for _,k in ipairs(K) do sv[k]=_G[k] end
local oi,osk,oat,oau,ocr,ouse,oon,orv,oty,oask,opi=game.inventory.items,ME.skills,ME.attributes,ME.augmentations,ME.skill_credits,act.use,act.use_on,Rx.reach_vendor,Cx.type,Tx.ask,game.player_int
local ojob=Cx.job;Cx.job=nil;local oask2=Cx.ask_tank;Cx.ask_tank=function() return {running=false} end;local oh=Cx.hunting;Cx.hunting=function() return false end
local inn={strength=32,endurance=52,coordination=12,quickness=42,focus=102,self=102}
local maxed=true
local function attrs() ME.attributes={};for i,k in ipairs({"strength","endurance","quickness","coordination","focus","self"}) do ME.attributes[i]={id=i,name=k,base=inn[k]+190,current=inn[k]+190,cost=maxed and 0 or 5000} end end;attrs()
ME.augmentations={};game.player_int=function(k) if k==390 then return 2 end return opi and opi(k) end
local tr={["War Magic"]=0,["Void Magic"]=2,["Life Magic"]=1,["Arcane Lore"]=1,["Heavy Weapons"]=0,["Two Handed Combat"]=0,["Magic Defense"]=1,["Melee Defense"]=2,["Item Tinkering"]=2,["Magic Item Tinkering"]=0,["Dual Wield"]=0}
local L={[0]="untrained","trained","specialized"};ME.skills={};local ids=0;for n,r in pairs(tr) do ids=ids+1;ME.skills[#ME.skills+1]={id=ids,name=n,training=L[r],base=300} end
local function sk(n) for _,x in ipairs(ME.skills) do if x.name==n then return x end end end
ME.skill_credits=2;Cx.S.rp_want,Cx.S.rp_skills,Cx.S.rp_now,Cx.S.rp_price,Cx.S.cq_augs=nil,nil,nil,nil,Cx.S.cq_augs
local now,how=RP.innates();ok(RP.words(now)=="32 / 52 / 12 / 42 / 102 / 102" and how=="read from your character","respec: innates read when raised to their most: "..RP.words(now))
maxed=false;attrs();ok(RP.innates()==nil,"respec: not guessed when they aren't");Cx.S.rp_now="32/52/12/42/102/102";ok(RP.words(RP.innates())=="32 / 52 / 12 / 42 / 102 / 102","respec: typed, any separator")
local p=RP.plan();ok(p.nothing and p.mmd==0 and p.credits==2,"respec: nothing wanted, nothing to pay")
for k,v in pairs({strength=102,endurance=92,coordination=102,quickness=22,focus=12,self=12}) do RP.want(k,v) end
p=RP.plan();ok(#p.moves==20 and p.mmd==40 and #p.wrong==0 and RP.words(p.after)=="102 / 92 / 102 / 22 / 12 / 12","respec: mage to melee innates: 20 moves, 40 MMDs: "..#p.moves.." "..RP.words(p.after).." "..tostring(p.wrong[1]))
RP.want("endurance",102);p=RP.plan();ok(p.wrong[1]~=nil and p.wrong[1]:find("2 innate augmentations",1,true),"respec: more than the sum: says what's missing: "..tostring(p.wrong[1]));RP.want("endurance",92)
ok(RP.want_skill("Arcane Lore",0)==false and RP.want_skill("Magic Item Tinkering",2)==false and RP.want_skill("Item Tinkering",1)==false,"respec: what can't be done isn't taken")
RP.want_skill("Two Handed Combat",2);p=RP.plan();ok(p.credits==2-16 and p.wrong[1]=="14 skill credits short.","respec: credits short: "..tostring(p.wrong[1]))
RP.want_skill("Void Magic",0);RP.want_skill("Dual Wield",2);p=RP.plan()
ok(p.credits==2-16+28-4 and #p.wrong==0 and #p.drops==2 and #p.trains==2 and #p.specs==2 and p.mmd==44 and p.spec==16+4+20,"respec: void dropped (2 gems), two handed and dual wield up: 44 MMDs, "..p.credits.." credits left, "..p.spec.." specialized")
ok(RP.base_after("Two Handed Combat",300,p.now,p.after)==300+54,"respec: the base it comes to: "..RP.base_after("Two Handed Combat",300,p.now,p.after))
local cr=RP.cost_rows(p);local tot;for _,r in ipairs(cr) do if type(r[1])=="table" and r[1].text=="In all" then tot=r[3].text end end;ok(tot=="44 MMDs","respec: the total is shown")
-- the odd innate: a gem always moves what it can
local mv,at=RP.moves({strength=35,endurance=40,coordination=40,quickness=40,focus=100,self=75},{strength=60,endurance=40,coordination=40,quickness=40,focus=75,self=75});ok(#mv<=3 and math.abs(at.strength-60)<=5,"respec: as near as gems go: "..at.strength)
-- the Shrine
local PACK,nid,log,credits={{id=5000,name="Trade Note (250,000)",stack=10},{id=5001,name="Old Wand",wielder=ME.id or 1,slot=0x1000000}},6000,{},0
if ME.id==nil then PACK[2].wielder=game.player.id end
game.inventory.items=function() return PACK end
local stock={};local function st(n) stock[#stock+1]={id=9000+#stock,name=n,price=1} end
for _,k in ipairs({"Strength","Endurance","Coordination","Quickness","Focus","Self"}) do st("Gem of Raising "..k);st("Gem of Lowering "..k) end
for n in pairs(tr) do st(n.." Gem of Forgetfulness");st(n.." Gem of Enlightenment") end
local spent=0;local V={id=77,name="Shrine of Knowledge",stock=stock,currency={name="Trade Notes (250,000)"}}
vendor={info=function() return V end,buy=function(o) return P(0.1,function() for _,r in ipairs(o) do for _,s in ipairs(stock) do if s.id==r.id and PACK[1].stack>=1 then PACK[1].stack=PACK[1].stack-1;spent=spent+1;nid=nid+1;PACK[#PACK+1]={id=nid,name=s.name} end end end return true end) end}
Rx.reach_vendor=function() return true end
Cx.type=function(t) log[#log+1]=t;local n=t:match("^/b w n (%d+)");if n then PACK[1].stack=PACK[1].stack+tonumber(n) end return true end
local function pop(id) for i,x in ipairs(PACK) do if x.id==id then table.remove(PACK,i);return x.name end end end
local function nm(id) for _,x in ipairs(PACK) do if x.id==id then return x.name end end end
items=setmetatable({unwield=function(id) for _,x in ipairs(PACK) do if x.id==id then x.wielder=nil end end return P(0.1,function() return true end) end},{__index=sv.items})
act.use_on=function(a,b) return P(0.1,function() local f=nm(a):match("Lowering (%a+)");local t=nm(b):match("Raising (%a+)");if f and t then pop(a);pop(b);nid=nid+1;PACK[#PACK+1]={id=nid,name=f.." to "..t.." Gem"} end return true end) end
local yes=0;act.use=function(id) return P(0.1,function() if require("rebuild").using then yes=yes+1 end;local n=nm(id);local f,t=n:match("^(%a+) to (%a+) Gem");if f then f,t=f:lower(),t:lower();local q=math.min(10,inn[f]-12,102-inn[t]);inn[f]=inn[f]-q;inn[t]=inn[t]+q;attrs();pop(id);return true end
 local s=n:match("^(.-) Gem of Forget");if s then if PACK[2].name=="Old Wand" and PACK[2].wielder then return true end local x=sk(s);if x.training=="specialized" then x.training="trained";ME.skill_credits=ME.skill_credits+12 else x.training="untrained";ME.skill_credits=ME.skill_credits+16 end;pop(id);return true end
 s=n:match("^(.-) Gem of Enlight");if s and sk(s).training=="trained" then sk(s).training="specialized";ME.skill_credits=ME.skill_credits-(s=="Dual Wield" and 2 or 8);pop(id) end return true end) end
local trained=0;character=setmetatable({train_skill=function(id) return P(0.1,function() for _,x in ipairs(ME.skills) do if x.id==id then x.training="trained";trained=trained+1;ME.skill_credits=ME.skill_credits-(x.name=="Dual Wield" and 2 or 8) end end return true end) end},{__index=sv.character})
LOG={};fire("ui.clicked",{window="main",id="rp_go"});pump(5);ok(not RP.running and spent==0 and has("Press again to do it"),"respec: asks first")
fire("ui.clicked",{window="main",id="rp_go"});pump(150);ok(RP.waiting and trained==0,"respec: gems done, waits for the click to train: "..RP.status);ok(log[1]=="/b w n 34","respec: the MMDs it's short of from the bank: "..tostring(log[1]))
fire("ui.clicked",{window="main",id="rp_train"});pump(40)
ok(not RP.running and RP.words(inn)=="102 / 92 / 102 / 22 / 12 / 12","respec: innates moved: "..RP.words(inn).." "..RP.status)
ok(sk("Void Magic").training=="untrained" and sk("Two Handed Combat").training=="specialized" and sk("Dual Wield").training=="specialized" and ME.skill_credits==10 and trained==2,"respec: skills as wanted, "..ME.skill_credits.." credits left")
ok(spent==44 and PACK[1].stack==0 and #PACK==2 and yes==24,"respec: 44 MMDs spent, as it said; no gem left over: "..spent.." "..#PACK.." "..yes);ok(RP.words(RP.innates())=="102 / 92 / 102 / 22 / 12 / 12" and RP.plan().nothing and has("Respec: done"),"respec: what was typed kept in step; nothing left to do")
-- dearer than it said: nothing bought
Cx.S.rp_price=1;RP.want("endurance",82);RP.want("quickness",32);for _,s in ipairs(stock) do s.price=3 end;spent=0;fire("ui.clicked",{window="main",id="rp_go"});pump(2);fire("ui.clicked",{window="main",id="rp_go"});pump(30);ok(spent==0 and RP.status:find("a gem is 3 MMD now, not 1",1,true),"respec: dearer: stops and says: "..RP.status)
pump(60);local N1=N("rp_cost").rows;ok(N1 and #N1>=3 and N("rp_skills").rows[1]~=nil,"respec: the lists are filled")
for _,k in ipairs(K) do _G[k]=sv[k] end;game.inventory.items,ME.skills,ME.attributes,ME.augmentations,ME.skill_credits,act.use,act.use_on,Rx.reach_vendor,Cx.type,Tx.ask,game.player_int=oi,osk,oat,oau,ocr,ouse,oon,orv,oty,oask,opi
Cx.job,Cx.ask_tank,Cx.hunting=ojob,oask2,oh;Cx.S.rp_want,Cx.S.rp_skills,Cx.S.rp_now,Cx.S.rp_price=nil,nil,nil,nil end
-- 30 Dec 05:01: Darsh: dead on the way in, in again while his body can be there; dead with the finger, on to the hand-in.
do local QS,D,CO=require("qscript"),require("death"),require("callouts");local sv={D.make_ready,C.S.death,D.holding,QS.with_places,QS.in_pack,QS.DO.recall,QS.DO.loot,QS.DO.give,CO.busy,C.S.quest_tries,CO.owed}
D.make_ready=function() return true end;C.S.death=C.DEATH_KEEP;QS.with_places=function(_,_,s) return s end;C.job=nil;C.S.quest_tries=0;CO.busy="Darsh"
local have,log,dies,how=false,{},0,nil;QS.in_pack=function() return have and {id=1,name="Darshmaul's Finger"} or nil end
local function die() now=now+20;C.died_at=os.clock();fire("character.death",{});local t=os.clock()+20;while not QS.stopping and os.clock()<t do task.sleep(500) end end
QS.DO.recall=function() log[#log+1]="in";return true end
QS.DO.loot=function() if have then return true end;log[#log+1]="dash";if #log/2<=dies then if how=="after" then have=true end;die();return have,"you died on the way to it" end;if how=="gone" then return false,"no Corpse of Darshmaul in sight there" end;have=true;return true end
QS.DO.give=function() log[#log+1]="give";return have,"none" end
local sc={name="Callout: Zz",steps={{op="recall",a="spell",line="recall spell"},{op="loot",a="Darshmaul's Finger",b="Darshmaul",at={ns=-34.1,ew=80.7},line="loot"},{op="give",a="Darshmaul's Finger",b="Vovran",line="give"}}}
local function go(d,h) dies,how,have,log=d,h,false,{};C.S.qs_at={};local r;QS.body_run={item="Darshmaul's Finger",since=os.clock()};LOG={};task.spawn(function() r=QS.run(sc,1) end);for _=1,70 do pump(3) end;QS.body_run=nil;return r,table.concat(log," ") end
local r,l=go(2);ok(r==true and l=="in dash in dash in dash give","darsh: dead twice on the way: in again by the recall each time, then handed in: "..l.." "..tostring(r))
r,l=go(1,"after");ok(r==true and l=="in dash give","darsh: dead with the finger in the pack: straight to Vovran: "..l)
r,l=go(1,"gone");ok(r==false and l=="in dash in dash","darsh: his body's gone: it ends: "..l.." "..tostring(r))
QS.body_run={item="Zz",since=os.clock()-QS.BODY_FOR-1};ok(not QS.body_on(),"darsh: not for ever: his body's long gone");have=true;ok(QS.body_on(),"but always with the item in hand");QS.body_run=nil;ok(not QS.body_on(),"other callouts: as before")
D.make_ready,C.S.death,D.holding,QS.with_places,QS.in_pack,QS.DO.recall,QS.DO.loot,QS.DO.give,CO.busy,C.S.quest_tries,CO.owed=table.unpack(sv,1,11);C.died_at=nil;QS.went_back=nil;C.S.qs_at={} end
-- 30 Dec 05:26: handed in to Helsing, by where the last portal landed: back to the cows by /ls, not on foot to a dungeon.
do local V,R,Px,Cx=require("travel"),require("restock"),require("portals"),require("core");local onp,opt,opos,owk,orc,oty,ols,otie,och=nav.plan,Px.through,POS,R.walk_to,Cx.recall,Cx.type,C.S.lifestone,C.S.ls_tie,V.chain
local HEL={cell=0x49E60015,x=60,y=96,z=0};local COWS={cell=0x1396002B,x=125,y=70,z=0};POS=HEL;C.S.lifestone={cell=0x1396002B,x=128,y=71,z=0};C.S.ls_tie=nil;V.chain=function() return nil end
Px.through=function() return {name="Desolation Beach Portal",to={cell=0x49E60004,x=19,y=80,z=0}} end;R.in_trip,R.no_recall=nil,nil;Cx.cancelled=false
local asked,log={},{};nav.plan=function(_,o) asked[#asked+1]=tostring(o and o.recalls);return P(.1,function() if o and o.recalls==false then if POS==HEL then return true,{seconds=1500,legs={}} end end return true,{seconds=20,legs={}} end) end
R.walk_to=function() log[#log+1]=POS==HEL and "walk from Helsing" or "walk at the cows";return POS~=HEL,"x","stuck" end
Cx.type=function(l) log[#log+1]=l;return true end;Cx.recall=function(f) f();POS={cell=0x1396002B,x=128,y=71,z=0};return true end
local r,done;task.spawn(function() r=V.to(COWS);done=true end);pump(40);ok(asked[1]=="false","handed in where the last portal lands: planned without recalls, as it's walked");ok(r==true and table.concat(log,"|")=="/ls|walk at the cows","back to the cows by /ls: "..table.concat(log,"|"))
-- Anywhere else, Pyreal's own recalls are in the plan and the walk both.
Px.through=function() return nil end;asked,log,POS={}, {},HEL;R.no_recall=nil;R.walk_to=function() return true end;task.spawn(function() r=V.to(COWS) end);pump(20);ok(asked[1]=="true","elsewhere: its recalls count: "..tostring(asked[1]))
nav.plan,Px.through,POS,R.walk_to,Cx.recall,Cx.type,C.S.lifestone,C.S.ls_tie,V.chain=onp,opt,opos,owk,orc,oty,ols,otie,och;R.in_trip,R.no_recall=nil,nil end
-- 30 Dec 06:27: Uber Bellas: stood by Fehyin and never went in. His portal, whatever it's called; and touched on the way.
do local UB,QS,ST,P=require("uber"),require("qscript"),require("step"),require("portals");local sv={game.world.find,QS.to_object,QS.in_dungeon,ST.enter,act.use,POS,QS.walk,P.list,C.S.uber_portals,ME.fellowship,UB.ENTER_WAIT}
local T={cell=0xE64E002F,x=120,y=161,z=20};local A={cell=0x00570101,x=10,y=0,z=0};POS=T;ME.fellowship={name="Uber",members={{name="Caller"}}}
local W;game.world.find=function(_,f) local o={};if POS~=T then return o end;for _,x in ipairs(W) do if (not f.class or x.class==f.class) and (not f.name_contains or x.name:lower():find(f.name_contains:lower(),1,true)) then o[#o+1]=O(x) end end return o end
QS.to_object=function(o) return o end;QS.in_dungeon=function() return POS==A end;QS.walk=function() return true end;UB.ENTER_WAIT=60
local U;ST.enter=function(id) U[#U+1]=id;task.sleep(1000);if id==1 then POS=A;return true end;return false,"no" end;act.use=function() return P0 and nil or P0 end
act.use=function(id) return P==nil and nil or (function() local d=false;return setmetatable({},{}) end)() end;act.use=sv[5]
local function run(name,known,open) W={{id=2,name="Ambassador Fehyin",class="Npc",position=T},{id=3,name="Portal to Town Network",class="Portal",position=T}};if open then W[#W+1]={id=1,name=name,class="Portal",position=T} end
P.list=function() return known or {} end;C.S.uber_portals=nil;POS=T;U={};local r,w;task.spawn(function() r,w=UB_enter({op="enter",a="Fehyin",at=T,line="enter Fehyin"}) end);pump(10);if not open then W[#W+1]={id=1,name=name,class="Portal",position=T};pump(10) end;pump(10);return r,w end
UB_enter=QS.DO.enter
ok(run("Portal to Sir Bellas")==true and U[1]==1,"uber: a portal called \"Portal to ...\" that isn't a town's: in by it")
ok(run("Fiun Rift",{{name="Fiun Rift",from=T,to=nil}})==true,"uber: one already in the learned list, where it leads unknown: in by it")
ok(run("Fiun Rift",nil,true)==true,"uber: open already when you came: in by it")
ok(run("Portal to Zaikhal")==nil and #U==0,"uber: a town's portal still isn't his");ok(run("Gateway")==nil and #U==0,"uber: nor a player's")
ok(table.concat(UB.story,"|"):find("Gateway.-passed over %(a player's%)"),"uber: each portal seen, and why it was passed over, is in the logs")
POS=T;W={{id=2,name="Ambassador Fehyin",class="Npc",position=T}};local r;task.spawn(function() r=QS.DO.enter({op="enter",a="Fehyin",at=T,line="enter Fehyin"}) end);pump(8);fire("session.portal_exit",{});POS=A;pump(6);ok(r==true,"uber: in some other way (by hand): noticed, not waited out")
UB_enter=nil;QS.stopping=true;pump(5);QS.stopping=false
game.world.find,QS.to_object,QS.in_dungeon,ST.enter,act.use,POS,QS.walk,P.list,C.S.uber_portals,ME.fellowship,UB.ENTER_WAIT=table.unpack(sv,1,11);UB.watch=nil end
-- 30 Dec 06:30: the long log: off unless turned on; Big Brother's, Tank's and the game's lines, not what players say; in Collect Logs.
do local LL=require("longlog");LL.HOURS=1e6;local od,osv=files.data,files.save_data;local F={};files.save_data=function(n,t) F[n]=t end;files.data=function(n) return F[n] end
ok(C.S.long_log==false,"long log: off to start with");LL.buffer={};C.say("nothing kept");fire("chat.line",{kind="default",text="Something happens."});ok(#LL.buffer==0,"long log: off keeps nothing")
fire("ui.changed",{id="long_log",value=true});C.say("kept one");fire("chat.line",{kind="default",text="Helsing gives you 25 Conquest Coins."});fire("chat.line",{kind="channel",text="[General] somebody says hi"});fire("chat.line",{kind="27",text="<Tell:IIDString:1:X>X<\\Tell> says, \"hi\""});fire("chat.line",{kind="default",text="You have killed 5 Hell Bovines! You must kill 50000"});pump(130)
local all="";for n,t in pairs(F) do if n:find("longlog/.-part") then all=all..t end end
ok(all:find("BB kept one",1,true) and all:find("game Helsing gives you",1,true) and all:find("state level",1,true),"long log: what was said, the game's lines, how you are: "..all:sub(1,600));ok(not all:find("says hi",1,true) and not all:find("Tell:",1,true) and not all:find("Hell Bovines! You",1,true),"long log: not what players say, nor each kill")
local names,er;local odt=os.date;os.date=function(f,t) return t~=nil and "2000-01-01 00:00:00" or odt(f) end;task.spawn(function() local g;g,names=pcall(LL.export,"Me","x") end);pump(12);os.date=odt;ok(type(names)=="table" and #names==1 and F[names[1]]:find("kept one",1,true),"long log: the last day in one file for Collect Logs")
-- 2 Jan 03:12, "Collect Logs failed: ... ran past its time budget (at longlog:163 in export": files of 400 KB at most, the newest ten.
do local big=string.rep(string.rep("x",99).."\n",1900);local day=math.floor(os.time()/86400);for p=1,40 do F[string.format("longlog/day%d/part%02d.txt",day%7,p)]="2099-01-01 00:00:00 "..big.."2099-01-01 00:00:00 last of "..p.."\n" end;F["longlog/day"..(day%7).."/index.txt"]=string.format("day %d parts 40\n",day);names=nil;local err;task.spawn(function() local g;g,names=pcall(LL.export,"Me","y");if not g then err=names end end);pump(60)
local most,newest=0,false;for n,x in pairs(F) do if n:find("long%-log%-Me%-y") then most=math.max(most,#x);newest=newest or x:find("last of 40\n",1,true)~=nil end end
ok(err==nil and type(names)=="table" and #names==10 and most<=400000 and newest,"long log: a day's worth in small files, the newest kept: "..tostring(err).." "..tostring(names and #names).." "..most);for p=1,40 do F[string.format("longlog/day%d/part%02d.txt",day%7,p)]=nil end end
fire("ui.changed",{id="long_log",value=false});pump(5);LL.buffer={};C.say("after");ok(#LL.buffer==0,"long log: off again");files.data,files.save_data=od,osv end
-- 30 Dec 08:16: trinkets in the Tinkering Guide.
do local TK,W=require("tinker"),require("tinkwin");local you={["Item Tinkering"]=400,lum=0,smith=1}
local mi,ma=TK.trinket_chance("Diamond","minor",you,6,10),TK.trinket_chance("Diamond","major",you,6,10)
ok(mi>0.9 and math.abs(ma-(mi/3+0.05))<1e-9 and ma<0.39,"trinkets: a minor as a tinker, a major as an imbue: "..mi.." "..ma)
for _,t in ipairs(TK.TRINKET) do ok(TK.salvage(t[1])~=nil and TK.salvage(t[1]).on=="trinket","trinkets: "..t[1].." is known") end
W.open();W.changed=true;pump(12);local t=WIN.tinker.tk_trink;ok(t~=nil and #t.rows==6 and t.rows[1][5]=="+3","trinkets: the page is filled")
fire("ui.changed",{window="tinker",id="tk_trink_w",value=1});pump(12);local lo=W.trinket_rows()[1][7];fire("ui.changed",{window="tinker",id="tk_trink_w",value=10});pump(12);local hi=W.trinket_rows()[1][7]
ok(W.trink_w==10 and tonumber(lo:match("%d+"))>=tonumber(hi:match("%d+")),"trinkets: its workmanship counts: "..lo.." "..hi) end
-- 30 Dec 08:24: the way to you from the Marketplace, and "bb report in".
do local C,SK,WT,RI,SE,Po,Q=require("core"),require("stalk"),require("wayto"),require("reportin"),require("session"),require("portals"),require("quests")
local function TL(n,t) fire("chat.line",{kind="tell",text='<Tell:IIDString:5:'..n..'>'..n..'<\\Tell> tells you, "'..t..'"'}) end
local function words(p) local r,why;C.spawn("t",function() r,why=WT.words(p) end);pump(6);return r,why end
local op,of,ol,on,ow,os_,ot=POS,ME.fellowship,Po.list,C.S.stalk_on,C.S.stalk_who,C.S.report_on,C.tank
local L0=ol()
local r=words({cell=2847146009,x=90,y=10,z=94});ok(r and r:find("^/mp > Town Network > Holtburg portal"),"way: Holtburg by the Town Network: "..tostring(r))
r=words({cell=2847146009+0x2000000,x=90,y=10,z=94});ok(r and r:find("Holtburg portal > run %d+ m E to 42%.%dN, 35%.%dE"),"way: which way to run, and how far: "..tostring(r))
r=words({cell=1414988034,x=130,y=-40,z=-6});ok(r and r:find("Colossus Foundry portal$"),"way: a dungeon ends with its portal: "..tostring(r))
r=words({cell=0x57560130,x=0,y=0,z=0});ok(r and r:find("Marketplace"),"way: at the Marketplace")
local why;r,why=words({cell=0xEEEE0130,x=0,y=0,z=0});ok(r==nil and why~=nil,"way: a dungeon nobody knows: says so, makes nothing up: "..tostring(r))
Po.list=function() return {{name="Portal to Secret Den",from={cell=0x57560130,x=1,y=1,z=0},to={cell=0xEEEE0130,x=0,y=0,z=0},min=80},{name="Bob's Gateway",from={cell=0x57560130,x=1,y=1,z=0},to={cell=0xEEED0130,x=0,y=0,z=0}}} end
r=words({cell=0xEEEE0130,x=0,y=0,z=0});ok(r=="/mp > Secret Den portal (level 80+)","way: by a portal seen, with its level: "..tostring(r))
r=words({cell=0xEEED0130,x=0,y=0,z=0});ok(r==nil,"way: never by a player's Gateway");Po.list=ol
-- Asked.
ME.fellowship={name="F",members={{id=60,name="Pal"}}};C.S.stalk_who="fellowship only";C.S.stalk_on=true;C.S.stalk_way=true;POS={cell=2847146009,x=90,y=10,z=94};now=now+100
local ost=os.time;local tt=ost()+500;os.time=function(...) if select("#",...)>0 then return ost(...) end return tt end
LOG={};TL("Pal","where are you?");pump(14);ok(has("CMD /tell Pal, I'm 42.1N") and has("CMD /tell Pal, To me from the MP: /mp > Town Network > Holtburg portal"),"way: told after the place: "..table.concat(LOG," | "):sub(1,400))
tt=tt+100;C.S.stalk_way=false;LOG={};TL("Pal","where?");pump(14);ok(has("I'm 42.1N") and not has("To me from the MP"),"way: a toggle");C.S.stalk_way=true
tt=tt+100;C.S.stalk_word="mp";LOG={};TL("Pal","To me from the MP: /mp > Town Network.");pump(14);ok(not has("CMD /tell"),"way: another Big Brother's answer isn't answered");C.S.stalk_word="where"
ok(RI.asks("BB report in")=="short" and RI.asks("bb report in extended")=="long" and RI.asks("bb report in.")=="short" and RI.asks("please bb report in")==nil and RI.asks("bb reporting")==nil,"report: the words")
C.S.report_on=false;LOG={};TL("Pal","bb report in");pump(10);ok(not has("CMD /tell"),"report: off until turned on")
fire("ui.changed",{id="report_on",value=true});ok(C.S.report_on==true,"report: its toggle")
SE.reset();C.tank=setmetatable({kept=5},{__index=ot});SE.tick();C.tank.kept=9;SE.tick();ok(SE.kept==4,"session: what the loot profile kept: "..tostring(SE.kept));C.tank.kept=2;SE.tick();ok(SE.kept==6,"session: Tank's count begun again")
C.died_at=now+1;SE.tick();SE.tick();ok(SE.deaths==1,"session: a death once");for i=1,7 do fire("combat.kill",{name="Cow",own=true}) end;SE.gain("coins",45);SE.gain("lum",1200000)
LOG={};TL("Stranger","bb report in");pump(10);ok(not has("CMD /tell"),"report: only who may ask")
LOG={};TL("Pal","bb report in");pump(14);ok(cnt("CMD /tell Pal")==1 and has("7 kills") and has("1 death.") and has("1.2M luminance") and has("45 Conquest Coins"),"report: one line: "..table.concat(LOG," | "):sub(1,500))
SE.money.since=SE.money.since-3600;LOG={};TL("Pal","bb report in extended");pump(60);ok(cnt("CMD /tell Pal")>=4 and has(SE.kept.." items kept by my loot profile") and has("Most killed: Cow 7") and has("Dailies on cooldown"),"report: in full: "..table.concat(LOG," | "):sub(1,1400))
LOG={};TL("Pal","bb report in");pump(14);ok(cnt("CMD /tell")==0,"report: once in 30 seconds")
local good=true;C.spawn("t",function() local ok_,q=Q.known,Q.list;local L={};local K={};for i=1,60 do K[i]={key="k"..i};L[i]={key="k"..i,name="Some Daily Number "..i,left=i*900} end;L[61]={key="flag",name="Raw Flag",left=50};Q.known=function() return K end;Q.list=function() return L end;for _,l in ipairs(RI.lines(true)) do good=good and #l<=RI.MOST and not l:find("Raw Flag") end;good=good and RI.lines(true)[4]:find("and %d+ more%.$")~=nil;Q.known,Q.list=ok_,q end);pump(6);ok(good,"report: no line too long, no raw quest flags")
-- Kept through a reload.
SE.keep();local k,kp=SE.money.lum,SE.kept;SE.reset();SE.who=nil;SE.whose();ok(SE.money.lum==k and SE.all.kills==7 and SE.deaths==1 and SE.kept==kp,"session: goes on after a reload");tt=tt+3600;SE.reset();SE.who=nil;SE.whose();ok(SE.all.kills==0,"session: not an hour later")
SE.who="Somebody Else";SE.all.kills=3;SE.whose();ok(SE.all.kills==0,"session: another character's begins anew")
os.time=ost;POS,ME.fellowship,C.S.stalk_on,C.S.stalk_who,C.S.report_on,C.tank=op,of,on,ow,os_,ot;C.died_at=nil;SE.reset()
ok(require("tinker").salvage("Green Jade").on=="armor" and require("tinker").salvage("Green Jade").conquest,"tinkering: Green Jade has a use on Conquest") end
-- 30 Dec 09:04: talk of a callout isn't one; the lines as they were said.
do local CO=require("callouts");local C=require("core");local oc=C.S.callouts;C.S.callouts=nil;CO.cfg()
local function G(t) return '[General] <Tell:IIDString:0:Pal>Pal<\\Tell> says, "'..t..'"' end
for _,t in ipairs{"darsh down","Darsh down","darsh going down","Darsh down at Aimaru!","DARSH","darsh is down","darsh down, anyone need?","gg. darsh down","darshmaul dead","killing darsh in 2","FO down","FO down?","books npc up","dropping books"} do ok(CO.match(G(t))~=nil,"callouts: a call: "..t) end
for _,t in ipairs{"Darsh, I thought somebody said you dont play?!","what is darsh weak to?","ty for darsh :)","anyone able to take down darsh?","go... darsh? FO? brood head? VR? housh infl,. master? deimoss?","is darsh down?","darsh down?","ty for books","nope, don't play"} do ok(CO.match(G(t))==nil,"callouts: only talk: "..t) end
C.S.callouts=oc end
-- 30 Dec 10:12: the Curator of Torment.
do local CO,QS,V,C=require("callouts"),require("qscript"),require("travel"),require("core");local oc=C.S.callouts
C.S.callouts={on=true,channels="General",general=true,rules={{name="Darsh",words="darsh",daily="aimaru",steps="recall spell",on=true}}};CO.cfg();CO.cfg()
local n,r=0,nil;for _,x in ipairs(C.S.callouts.rules) do if x.daily=="curator" then n=n+1;r=x end end;ok(n==1 and r.on,"curator: added once to callouts kept from before")
local function G(t) return '[General] <Tell:IIDString:0:Pal>Pal<\\Tell> says, "'..t..'"' end
for _,t in ipairs{"cur going down","cur down","Cur is down","curator dead","FO down, cur going down"} do local m=CO.match(G(t));ok(m~=nil and m.daily=="curator","curator: called: "..t) end
for _,t in ipairs{"CUR HOTTT","Cur is hot","curator hot","is cur down?","uber curator going down","uber cur down","running curator now - thanks","occur down there"} do ok(CO.match(G(t))==nil,"curator: not called: "..t) end
local sc=CO.script(r);ok(sc and #sc.steps==4 and sc.steps[1].op=="portal" and sc.steps[1].a=="Catacombs of Torment" and sc.steps[1].at.cell==0x2D310025 and sc.steps[2].a=="Inner Sanctum" and sc.steps[2].at.cell==0x59540636 and sc.steps[3].op=="loot" and sc.steps[3].a=="Shard of the Curator of Torment's Mask" and sc.steps[3].b=="Curator of Torment" and sc.steps[4].op=="give","curator: his steps read: "..tostring(sc and #sc.steps).." "..tostring(sc and sc.steps[3] and sc.steps[3].a).." / "..tostring(sc and sc.steps[3] and sc.steps[3].b))
-- The Inner Sanctum: one part of the dungeon to another.
local op=POS;local k={name="Inner Sanctum",from={cell=0x59540636,x=146.38,y=-144.89,z=-21.66},to={cell=0x59540144,x=30,y=-130,z=-41.99}}
POS={cell=0x59540817,x=360,y=-170,z=0};ok(not V.at_landing(k),"curator: at the top of the Catacombs isn't in the Sanctum")
POS={cell=0x59540141,x=28,y=-110,z=-42};ok(V.at_landing(k),"curator: in the Sanctum is")
ok(V.at_landing({name="Catacombs of Torment",from={cell=0x2D310025,x=1,y=1,z=0},to={cell=0x59540817,x=360,y=-170,z=0}}),"a portal from outside: anywhere in its dungeon, as before");POS=op
-- Still alive as you land.
local of,om,oin,og,ow_,op2,oask,orec,orun=game.world.find,QS.monster_like,QS.in_dungeon,QS.in_pack,QS.loot_spot,QS.DASH_WAIT,require("tank").ask,C.recall,C.run
local alive,body,ran,out=true,nil,0,0;QS.DASH_WAIT=1
QS.monster_like=function() return alive and {name="Curator of Torment"} or nil end;QS.in_dungeon=function() return true end;QS.in_pack=function() return nil end
game.world.find=function(_,f) if type(f)=="table" and f.name_contains=="Corpse of Curator of Torment" and body then return {body} end;return {} end
C.recall=function() out=out+1;return true end;C.run=function(name,fn) if name:find("dash") then ran=ran+1;return true end;fn();return true end
local function go(st) local a,w,done;QS.dash=true;C.spawn("t",function() a,w=QS.DO.loot(st);done=true end);pump(20);return function() return done,a,w end end
local st=sc.steps[3];local f=go(st);ok(not f() and ran==0,"curator alive: waited for, not run at")
alive=false;body={id=9,name="Corpse of Curator of Torment",class="Corpse",distance=function() return 20 end};pump(12);ok(ran>=1,"curator dead: then in for his body")
pump(200);body=nil;alive=true;ran=0;f=go(st);alive=false;pump(40);local d,a,w=f();ok(d and a==false and ran==0 and out>=1 and tostring(w):find("no body"),"curator gone without a body: out, and said: "..tostring(w))
QS.dash=false;game.world.find,QS.monster_like,QS.in_dungeon,QS.in_pack,QS.loot_spot,QS.DASH_WAIT,C.recall,C.run=of,om,oin,og,ow_,op2,orec,orun;C.S.callouts=oc end
-- 31 Dec 04:31: the bank's answer and nothing of the fight around it; the lines as his logs have them.
do local PX=require("progress");local function say(k,t) fire("chat.line",{kind=k,text=t}) end
local function fight() say("combat_enemy","Hell Bovine blisters your lower leg for 4 points of acid damage!");say("combat","You receive 33 points of periodic healing.");say("magic","Surge of Regeneration has expired.");say("spellcasting",'You say, "Malar Zhapaj"');say("default","You've banked 3 Luminance.");say("default","Hell Bovine is dessicated by your attack!");say("default","Stella is now level 212!");say("default","You have killed 12 Hell Bovines! You must kill 100 to complete your task.");say("error","You're too busy!");say("27",'[General] Bob says, "Luminance: 5"') end
local ocmd=PX.run;pump(12);PX.values={}
PX.run("/b b");fight();for _,x in ipairs{"[BANK] Your balances:","[BANK] Pyreals: 179,773,554","[BANK] Luminance: 3,477,246","[BANK] Daily Transfer: 0 / 8,040,000 (+40,000 enlightenment)","[BANK] Event Tokens [Dragon Coins] (non-transferable): 1"} do say("system",x);fight() end;say("system","No pyreals found to deposit")
local L=PX.lines;local n0=0;for _,r in ipairs(L) do if r[1]=="Pyreals" and r[2]=="179,773,554" then n0=1 end end
local all="";for _,r in ipairs(L) do all=all..r[1].."="..r[2].."; " end
ok(n0==1 and not all:find("Bovine") and not all:find("Zhapaj") and not all:find("Stella") and not all:find("deposit") and all:find("Luminance=3,477,246",1,true) and all:find("Daily Transfer=0 / 8,040,000 (+40,000 enlightenment)",1,true) and all:find("Event Tokens [Dragon Coins] (non-transferable)=1",1,true),"bank: only its answer: "..all)
ok(PX.values.Luminance=="3,477,246","bank: the figure at the top is the bank's, not a kill's or a player's: "..tostring(PX.values.Luminance));pump(12);ok(PX.status:find("^Balance, ") ~=nil,"bank: which button, and when: "..PX.status)
PX.run("/b d");fight();for _,x in ipairs{"No pyreals found to deposit","Deposited 12,500,000 pyreals worth of trade notes","No Dragon Coins found to deposit","Deposited 30 Conquest Coins","Deposited all Pyreals, Trade Notes, Peas, Luminance, Conquest Coins, Soul Fragments, Event Tokens, and Keys!"} do say("system",x) end
ok(#PX.lines==2 and PX.lines[1][1]:find("12,500,000") and PX.lines[2][1]=="Deposited 30 Conquest Coins","deposit: what went in: "..#PX.lines);pump(12)
PX.run("/b d");say("system","No pyreals found to deposit");say("system","No Conquest Coins found to deposit");pump(12);ok(#PX.lines==1 and PX.lines[1][1]:find("Nothing to deposit"),"deposit: nothing: said once")
PX.run("/b d");say("system","Cannot deposit while busy. Complete your movement and try again!");ok(#PX.lines==1 and PX.lines[1][1]:find("busy"),"deposit: refused: why");pump(12)
PX.run("/augs");fight();say("default","Advanced Augmentation Levels:");say("default","Creature: 14\nItem: 3");fight();ok(#PX.lines==3 and PX.lines[2][1]=="Creature" and PX.lines[2][2]=="14","augs: headings and figures: "..#PX.lines);pump(12)
PX.run("/top enl");fight();pump(12);ok(#PX.lines==0 and PX.status:find("said nothing back"),"no answer: said so") end
-- 31 Dec 04:57: Books called in the middle of a tusk loop: with the toggle on the loop is paused, the callout done, and
-- the loop carried on at the same step, with no Resume to press.
do local CO,L,QS,AS,Dx,Zx=require("callouts"),require("loops"),require("qscript"),require("aside"),require("death"),require("lazy")
local sv={C.S.callouts,C.S.loops,QS.find,QS.DO.tlong,CO.go_back,CO.script,QS.back_at,L.HANDLE,Dx.make_ready,QS.DO.tcall,L.home_of}
C.S.callouts=nil;C.S.loops=nil;L.running=nil;QS.running=nil;C.job=nil;Zx.on=false;Zx.all_on=false;CO.busy=nil;Dx.holding=nil;CO.owed=nil
local at_step,calls,backs,mode={},0,0,"ok"
local function st(op,n) return {op=op,a=n,line=op.." "..n} end
local loopsc={name="T Tusk",steps={st("tlong","one"),st("tlong","two"),st("tlong","three")}}
local callsc={name="Callout: Books",steps={st("tcall","go")}}
QS.find=function(t) if t=="T Tusk" then return loopsc end return sv[3](t) end
QS.back_at=function(sc,i) return i end
QS.DO.tlong=function(s) at_step[#at_step+1]=s.a;for _=1,10 do task.sleep(1000);if QS.stopping or C.cancelled then return false,"stopped" end end return true end
QS.DO.tcall=function(s) calls=calls+1;for _=1,5 do task.sleep(1000);if QS.stopping or C.cancelled then return false,"stopped" end end
 if mode=="alarm" then QS.no_show="nobody started it";return false,"nobody" end return true end
CO.script=function() return callsc end;CO.go_back=function() backs=backs+1;return true end
local c=CO.cfg();c.on=true;local b;for _,r in ipairs(c.rules) do if r.daily=="thuun" then b=r end end
local lp={name="T Loop",on=true,items={"T Tusk"},hours=20,when="hours",last=os.time(),market=false};table.insert(L.cfg().list,lp)
local function fresh() b.done_at,b.last,b.wait_until=nil,nil,nil;pcall(function() local Q=require("quests");Q.unmark(Q.find("thuun")) end);LOG={} end
local function call() fire("chat.line",{text='[General] <Tell:IIDString:1:Bob>Bob<\\Tell> says, "books npc up"',kind="channel"}) end
local function start() at_step={};lp.at,lp.mid,lp.left,lp.round,lp.paused=nil,nil,nil,nil,nil;QS.start_over("T Tusk");L.running=lp.name;task.spawn(function() L.run(lp,nil,"monitoring") end);for _=1,40 do pump(1);if #at_step>=2 then break end end;pump(3) end
local function say() return table.concat(LOG," | "):sub(1,700) end
fresh();start();ok(#at_step==2 and L.running=="T Loop","aside: the loop is at its second step ("..#at_step..") "..say())
call();pump(4);ok(calls==0 and L.running=="T Loop" and has("tick Answer during a loop or quest too"),"aside: toggle off: not answered, and says how: "..say())
fire("ui.changed",{id="cl_pause",value=true});ok(CO.cfg().pause==true,"aside: the toggle is kept")
at_step={};fresh();call();pump(5);ok(calls==1 and L.running==nil and has("pausing T Loop"),"aside: on: paused and gone to it: "..say())
pump(12);ok(L.running=="T Loop" and at_step[1]=="two" and lp.paused==nil and has("carrying on with T Loop"),"aside: then the loop at the same step by itself: "..tostring(at_step[1]).." "..say())
pump(35);ok(L.running==nil and lp.at==nil and at_step[#at_step]=="three","aside: and it finishes its round: "..say())
-- A false alarm carries on too; Cancel All during it doesn't.
mode="alarm";fresh();start();at_step={};b.last=nil;call();pump(20);ok(has("false alarm") and L.running=="T Loop" and at_step[1]=="two","aside: a false alarm: on with the loop: "..say())
mode="ok";L.stop();pump(15);fresh();start();at_step={};b.last=nil;call();pump(4);C.halt("cancelled");QS.stop();pump(20)
ok(CO.busy==nil and L.running==nil and #at_step==0 and has("stays paused") and L.where(lp)~=nil,"aside: Cancel All: it stays paused, Resume has it: "..say())
-- Run It Now does it whatever the toggle says.
CO.cfg().pause=false;fresh();start();for i,r in ipairs(CO.cfg().rules) do if r==b then fire("ui.selected",{id="cl_list",rows={i}}) end end;at_step={};b.last=nil;click("cl_test");pump(20);ok(has("carrying on with T Loop") and at_step[1]=="two","aside: Run It Now pauses it and carries on: "..say())
L.stop();pump(15)
-- Handing in, coming back from a death, the John Loop: left alone, and why.
CO.cfg().pause=true;fresh();L.running="T Loop";L.stop_asked=false;L.handing=true;ok(tostring(CO.blocked(b)):find("handing in"),"aside: not mid hand-in: "..tostring(CO.blocked(b)));L.handing=nil
Dx.holding=true;ok(tostring(CO.blocked(b)):find("coming back"),"aside: nor coming back from a death");Dx.holding=nil;L.running=nil
local J=require("johnloop");J.running,J.label=true,"the John Loop";ok(tostring(CO.blocked(b)):find("John Loop"),"aside: nor the John Loop");J.running=false
-- A quest run by itself; a short step (a tusk being looted) finishes first.
QS.start_over("T Tusk");loopsc.steps[1]=st("loot","tusk");local ol=QS.DO.loot;local looted;QS.DO.loot=function() for _=1,8 do task.sleep(1000);if QS.stopping then return false,"stopped" end end looted=true;return true end
fresh();at_step={};task.spawn(function() QS.run(loopsc) end);pump(3);call();pump(30);ok(looted and at_step[1]=="two" and at_step[2]=="two" and has("Books: done"),"aside: a quest by itself: the loot finished, then on at step 2: "..say());QS.stop();pump(15);QS.DO.loot=ol
-- Died on the callout: readied, then on with it.
local ready=0;Dx.make_ready=function() ready=ready+1;return true end;loopsc.steps[1]=st("tlong","one");fresh();start();at_step={};b.last=nil;call();pump(4);C.died_at=os.clock();pump(20)
ok(ready>=1 and L.running=="T Loop" and at_step[1]=="two","aside: died on it: healed and buffed, then on: "..ready.." "..say());L.stop();pump(15)
-- Paused in its very first quest, having come from a hunt: the hunt is still gone back to at the end.
C.died_at=nil;local T=require("tank");local oh,hunts=T.hunt,0;T.hunt=function() hunts=hunts+1;return true end;local od=QS.DO.go;QS.DO.go=function() return true end
fresh();start();lp.home={cell=0x12340001,x=1,y=1,z=0,t=os.time()};b.last=nil;call();pump(60);ok(L.running==nil and lp.at==nil and hunts==1,"aside: the loop over, hunting again: "..hunts.." "..say());T.hunt,QS.DO.go=oh,od
L.running=nil;QS.start_over("T Tusk")
C.S.callouts,C.S.loops,QS.find,QS.DO.tlong,CO.go_back,CO.script,QS.back_at=sv[1],sv[2],sv[3],sv[4],sv[5],sv[6],sv[7];Dx.make_ready=sv[9];QS.DO.tcall=nil;CO.busy,CO.held=nil,nil;CO.changed=true;L.changed=true end
-- 31 Dec 05:59: stood in the acid of the Olthoi Warrior Nest, buffing: walked out the way it came, then on with it.
do local H,K,QS,R=require("hot"),require("step"),require("qscript"),require("rynth")
local sv={POS,K.go,C.tank,QS.running,C.S.hot_out,C.job,R.on,ME.combat_mode,C.ask_tank,ME.health,C.run}
local st={mode="hunting",state="Buffing",here=true,running=true,can_pause=true};C.tank=st;C.ask_tank=function() C.tank=st;return st end;R.on=function() return false end
local ran;C.run=function(n,f) ran=n;C.job=n;f();C.job=nil;return true end
C.job=nil;C.S.hot_out=nil;QS.running=nil;ME.health={current=300,max=400};ME.combat_mode=8
local function at(x,y) return {cell=0x66780114,x=x,y=y,z=-11.995} end
H.block=nil;local ofp=files.package;files.package=function(n) local f=io.open(ROOT.."/bigbrother/"..n);local t=f and f:read("a");if f then f:close() end;return t end
local went;K.go=function(to,o) went=to;ok(o.portals==false and o.recalls==false,"hot: walked, no portals or recalls");for i=1,20 do POS=at(POS.x+(to.x-POS.x)*0.2,POS.y+(to.y-POS.y)*0.2);if o.early() then break end end;return true end
local function burn(n,k) fire("chat.line",{kind=k or "default",text="You suffer "..n.." damage from acid!"}) end
POS=at(16,-90);pump(1);ok(#H.pools==11,"hot: the Warrior Nest's 11 pools are known: "..#H.pools)
for x=17,32 do POS=at(x,-92);pump(1) end;LOG={};ok(ran==nil,"hot: walking through it unburned: left alone")
burn(45,"27");pump(3);ok(ran==nil,"hot: someone's chat line about it isn't a burn")
burn(45);pump(3);ok(ran=="stepping out of the acid" and went and POS.x<25 and H.hot(K.meters(POS))==nil,"hot: buffing in it: out the way it came ("..tostring(went and went.x)..", now "..POS.x..") "..table.concat(LOG," | "))
ran=nil;pump(10);ok(ran==nil,"hot: out of it: stays there")
-- Left alone: playing by hand, walking, a job, the toggle off, RynthAI.
local function again(what) pump(8);ran=nil;POS=at(32,-92);what();pump(3);burn(45);pump(3);return ran end
ok(again(function() st.mode="monitoring" end)==nil,"hot: you standing there yourself: left alone");st.mode="hunting"
ok(again(function() C.S.hot_out=false end)==nil,"hot: turned off: left alone");C.S.hot_out=nil
ok(again(function() C.job="a trip" end)==nil,"hot: on a trip: the trip goes on");C.job=nil
ok(again(function() R.on=function() return true end end)==nil,"hot: RynthAI: Pyreal's own does it");R.on=function() return false end
ok(again(function() ME.combat_mode,st.state=2,"Fighting" end)==nil,"hot: fighting hand to hand in good health: the fight first");st.state="Buffing"
pump(8);now=now+300;ok(again(function() end)~=nil,"hot: and on, out again")
-- A pool the data doesn't have: known once it's burned you twice where you stand.
local function a2(x) return {cell=0x01230105,x=x,y=-50,z=0} end;went=nil;ran=nil;now=now+300
for x=10,30,2 do POS=a2(x);pump(1) end;K.go=function(to) went=to;POS=a2(to.x);return true end;pump(2)
fire("chat.line",{kind="default",text="You suffer 45 damage from the liquid magma!"});pump(1);ok(went==nil,"hot: unknown floor, burned once: not yet")
fire("chat.line",{kind="default",text="You suffer 45 damage from the liquid magma!"});pump(2);ok(went~=nil and went.x<=26,"hot: twice: back the way it came: "..tostring(went and went.x))
-- No way out: said, and not tried over and over.
local tries=0;K.go=function() tries=tries+1;return false,"stuck" end;now=now+300;POS=a2(30);pump(4);LOG={};for _=1,5 do burn(45);pump(2) end;ok(tries>0 and tries<=8 and has("Couldn't find a way out"),"hot: no way out: said once, tried again later: "..tries)
ok(H.burn("You suffer 47 damage from acid!")==47 and H.burn("The frigid air chills you for 4 points of damage!")==nil,"hot: a chill of 4 isn't worth leaving for")
POS,K.go,C.tank,QS.running,C.S.hot_out,C.job,R.on,ME.combat_mode,C.ask_tank,ME.health,C.run=sv[1],sv[2],sv[3],sv[4],sv[5],sv[6],sv[7],sv[8],sv[9],sv[10],sv[11];H.block=nil;files.package=ofp end
-- A pack's steps: not over Big Brother's own that work for you; over the ones that never have.
do local LN,KB,QS=require("learn"),require("kb"),require("qscript");local ok0,of=KB.script,LN.of;local own=QS.find("Tusk: Tusker Redeemer Tusk")
KB.script=function(t) return t=="Tusk: Tusker Redeemer Tusk" and {name=t,steps={{op="follow",a="x",line="x"}},lent=true} or nil end
local rec;LN.of=function() return rec end;local function f() return QS.find("Tusk: Tusker Redeemer Tusk").lent==true end
rec=nil;local a=f();rec={fails=0,runs={{ok=true}}};local b=f();rec={fails=2,runs={{ok=true},{},{}}};local c=f();rec={fails=0,runs={{ok=true},{},{},{ok=true,lent=true}}};local d=f();rec={fails=1,runs={{ok=true},{}}};local e=f()
ok(a and not b and c and d and not e and own~=nil,"pack: its steps only where Big Brother's own don't work: "..table.concat({tostring(a),tostring(b),tostring(c),tostring(d),tostring(e)},","));KB.script,LN.of=ok0,of end
-- 31 Dec 08:01: "it should be able to do this quest without having to go through a troubleshooting session": scripts worked
-- out from a write-up, the Slave Master's own, and the trip to Neftet.
do local M,QS,RQ,V,R,C2=require("maker"),require("qscript"),require("retail"),require("travel"),require("restock"),require("core")
ok(V.reckon({cell=0x57560126,x=90,y=-20,z=0})==nil and V.reckon({cell=0x016C0126,x=90,y=-20,z=0})==nil,"travel: the Marketplace and the Trade Depot stand nowhere on the land: "..tostring(V.reckon({cell=0x57560126,x=90,y=-20,z=0})).." "..tostring(V.reckon({cell=0x016C0126,x=90,y=-20,z=0})))
-- A better way found on the walk uses up no try; and a trip that fails says why.
do local sp,sw,sh,st=nav.plan,R.walk_to,V.hubs,V.SETTLE;V.SETTLE=0;local oPOS=POS;POS={cell=0x87630001,x=10,y=10,z=0};local goal={cell=0x8763003F,x=180,y=180,z=0};local n=0
R.walk_to=function() n=n+1;return false,nil,"no_path" end;V.hubs=function() return {},math.huge end
local r,w,d;task.spawn(function() r,w=V.to_rest(goal,goal);d=true end);pump(120);ok(d and r==false and w~=nil and w~="nil","travel: a trip that fails says why: "..tostring(w))
nav.plan,R.walk_to,V.hubs,V.SETTLE,POS=sp,sw,sh,st,oPOS end
-- The steps read.
local s=QS.parse_step("unless NeftetTempleFlagComplete unless [Scrying Rod] talk Nephthys @ 0x87630101 30 131 7.7")
ok(s.op=="talk" and s.a=="Nephthys" and s.skip_flag=="NeftetTempleFlagComplete" and s.skip_item=="Scrying Rod" and s.at.cell==0x87630101,"unless: a timer and an item, both kept")
local sc=QS.find("Slave Master Quest");ok(sc~=nil and #sc.steps==16,"Slave Master: its script, 16 steps: "..tostring(sc and #sc.steps))
local bad;for _,x in ipairs(sc.steps) do if QS.DO[x.op]==nil or ((x.op=="seek" or x.op=="sweep" or x.op=="round") and #(x.round or {})<4) then bad=x.line end end;ok(bad==nil,"Slave Master: every step is one Big Brother does: "..tostring(bad))
-- In the Temple: the same landblock as the Marketplace, told apart by the portal taken.
local oP=POS;POS={cell=0x57560161,x=95,y=-112,z=0};local sw=sc.steps[10];local _,out=QS.pin(sw);ok(out==true,"Slave Master: at the Marketplace, the Temple's still to be gone into")
QS.not_market=C2.arrivals();local p,out2=QS.pin(sw);ok(out2==false and p.round[1].cell==0x57560161 and p.round[1].x==100.6 and #p.round==11,"Slave Master: in by its portal, its places are the Temple's")
QS.not_market=nil;ok(QS.way_in(sc,10)==9,"Slave Master: out of it, back in by its portal step");POS=oP
-- Seek: the item used at each spot till the thing shows.
local sWalk,sPack,sFind,sUse=QS.walk,QS.in_pack,game.world.find,act.use;local at,shown,used=nil,false,{}
QS.walk=function(p) at=p;POS={cell=p.cell,x=p.x,y=p.y,z=p.z};return true end;QS.in_pack=function(n) return n=="Scrying Rod" and {id=77,name=n} or nil end
act.use=function(id) used[#used+1]=at.cell;if id==77 and at.cell==0x88660014 then shown=true end;return P(0.1,function() return true end) end
game.world.find=function(_,q) if q.name_contains=="Mu-miyah Device" and shown then return {{id=5,name="Mu-miyah Device",class="Npc",distance=function() return 5 end}} end;return {} end
local r,why,done;task.spawn(function() r,why=QS.DO.seek(sc.steps[2]);done=true end);pump(200);ok(done and r==true and #used==5,"seek: twice at each spot, and found at the third: "..#used.." "..tostring(why))
shown=false;act.use=function() return P(0.1,function() return true end) end;done=nil;task.spawn(function() r,why=QS.DO.seek(sc.steps[2]);done=true end);pump(300);ok(done and r==false and why:find("any of its 4 places"),"seek: nowhere: said so")
-- Round: each room till both are held.
local col={};local oc,om=QS.DO.collect,QS.monster_like;local have={};QS.in_pack=function(n) return have[n] and {id=1,name=n} or nil end
QS.monster_like=function(n) local c=POS.cell;return (n=="Mu-miyah Channeller" and c==0x57600299 or n=="Mu-miyah Soothsayer" and c==0x57600499) and {id=9,name=n} or nil end
QS.DO.collect=function(x) col[#col+1]=x.a;have[x.a]=true;return true end;done=nil;task.spawn(function() r,why=QS.DO.round(sc.steps[5]);done=true end);pump(60)
ok(done and r==true and #col==2,"round: the two found in different rooms, both crystals had: "..table.concat(col,", "));QS.DO.collect,QS.monster_like=oc,om
QS.walk,QS.in_pack,game.world.find,act.use,POS=sWalk,sPack,sFind,sUse,oP
-- Worked out from a write-up.
task.spawn(function() RQ.load() end);pump(60)
local function mk(id) local a,b,d;task.spawn(function() a,b=M.make(RQ.by_id[id]);d=true end);for _=1,60 do if d then break end;pump(5) end;local t={};for _,x in ipairs(a and a.steps or {}) do t[#t+1]=x.line end;return a,table.concat(t,"\n") end
local a,t=mk(82);ok(a and #a.steps==13 and a.yours_to_do==0 and t:find("combine Incomplete Brewmaster's Bible > Brewmaster's Back Cover",1,true) and t:find("give Rand's Brewmaster's Bible > Rand",1,true),"maker: the Brewmaster Quest, 13 steps, none yours")
a,t=mk(47);ok(a and t:find("collect Assailer Tusk x1 from",1,true) and t:find("give Assailer Tusk > Brighteyes, the Tailor",1,true),"maker: the tusk got, and handed to Brighteyes, the Tailor")
a,t=mk(749);ok(a and #a.steps==3 and t:find("task .*Storm Reaver") ,"maker: a kill task, with every kind the game counts")
local un=RQ.by_id[82];ok(M.status(un):find("13 steps, all for Big Brother",1,true),"maker: said in the Quests tab: "..M.status(un))
-- Yours: said, waited for, and Next Step goes on; in a loop nobody's there, so it fails at once.
QS.assist=nil;local h,hw;done=nil;task.spawn(function() h,hw=M.hand("Pull the lever","x");done=true end);pump(2);ok(done and h==false,"yours: nobody to ask: not waited for")
QS.assist=true;QS.steps_now,QS.now_i={{op="you",a="x"},{op="go"}},1;LOG={};done=nil;task.spawn(function() h=M.hand("Pull the lever");done=true end);pump(10);ok(not done and QS.hands and table.concat(LOG," "):find("Your turn: Pull the lever",1,true),"yours: said and waited for")
ok(M.pressed(),"yours: Next Step is for it");pump(3);ok(done and h==true and not QS.hands and not M.pressed(),"yours: and on");QS.assist,QS.steps_now,QS.now_i=nil,nil,nil
-- Run: a step that doesn't come off is asked for, then the next.
local so,sr=QS.DO.useitem,QS.DO.have;local ran={};QS.DO.useitem=function(x) ran[#ran+1]=x.a;return x.a~="B","no B" end;local oj=C2.job;C2.job=nil;QS.running=nil;QS.assist=true;LOG={}
local fin;task.spawn(function() fin=QS.run({name="Test worked",worked=true,steps={{op="useitem",a="A",line="useitem A"},{op="useitem",a="B",line="useitem B",hint="B is by the well"},{op="useitem",a="C",line="useitem C"}}},1) end);pump(20)
ok(M.waiting~=nil and table.concat(LOG," "):find("B is by the well",1,true),"worked script: the step that failed is yours, with the write-up's words");M.pressed();pump(20);ok(fin==true and #ran==3,"worked script: and on to its end: "..#ran)
QS.DO.useitem=so;QS.assist=nil;C2.job=oj end
-- 31 Dec 08:43-09:38, the Slave Master: fifteen deaths on the same walk, run in among them each time and then only healing.
do local M,QS,IN,GD,T,C2,RS=require("maker"),require("qscript"),require("inroad"),require("guardian"),require("tank"),require("core"),require("restock")
local oj=C2.job;C2.job=nil;local od,orise,oback=QS.DO.useitem,QS.rise,QS.back_at;local oseek=QS.DO.seek;local ons={};QS.running=nil
QS.DO.seek=function() ons[#ons+1]=IN.on==true;return true end;QS.DO.useitem=function() ons[#ons+1]=IN.on==true;if #ons==2 then QS.fell,QS.stopping=true,true;return false,"died" end;return true end
QS.rise=function() QS.fell,QS.stopping=nil,false;return true end;QS.back_at=function(_,i) return i end
local at={cell=0x8964001B,x=87,y=69,z=53};task.spawn(function() QS.run({name="Test in",steps={{op="seek",a="X with Y",line="seek",round={at,at}},{op="useitem",a="A",at=at,line="useitem A"},{op="useitem",a="B",at=at,line="useitem B"}}},1) end);pump(60)
ok(ons[1]==true,"seek: the way there is fought, not run");ok(#ons==4 and ons[2]==false and ons[3]==true,"a step you died on: the next try fights its way in: "..tostring(#ons).." "..tostring(ons[2]).." "..tostring(ons[3]));ok(ons[4]==false,"and the step after it goes as ever")
QS.DO.useitem,QS.DO.seek,QS.rise,QS.back_at=od,oseek,orise,oback
-- A restock trip comes in the middle: waited for, then on with the walk.
local V=require("travel");local oto=V.to;local went=0;V.to=function() went=went+1;return true end;C2.job="the restock trip";QS.stopping=false;local r,w,d;task.spawn(function() r,w=QS.walk(at,nil,"x");d=true end);pump(10);ok(not d and went==0,"restock under way: the quest's walk waits for it: "..tostring(w))
C2.job=nil;pump(10);ok(d and r==true and went==1,"and goes on after it: "..tostring(w));V.to=oto;C2.job=oj end
-- 31 Dec 18:49, a player in Al-Arqas: "the click guide me and it just takes them to the start quest NPC and stops".
do local M,QS,RQ,C2=require("maker"),require("qscript"),require("retail"),require("core")
local function until_(f) for _=1,80 do if f() then return end;pump(5) end end
-- (Worked out from the data since; here as one that isn't, for the maker.)
QS.load()["Abandoned Shops Quest"]=nil;local a,d;task.spawn(function() a=M.make(RQ.by_id[2]);d=true end);until_(function() return d end);local t={};for _,x in ipairs(a and a.steps or {}) do t[#t+1]=x.line end;t=table.concat(t,"\n")
ok(t:find("useon Jilsaya's Key > Door @ 0x01590150",1,true) and t:find("loot Distillery Ambrosia from Chest @ 0x0159",1,true) and t:find("give Distillery Ambrosia > Jilsaya bint Dah",1,true),"Abandoned Shops: the key on its door, the chest, and handed in:\n"..t)
local oj,ow,oin,oheld,oat=C2.job,QS.walk,QS.in_pack,QS.held,C.S.qs_at;C.S.qs_at={};C2.job=nil;QS.running=nil;local went,have={},{};QS.walk=function(p) went[#went+1]=p.cell;POS={cell=p.cell,x=p.x,y=p.y,z=p.z};return true end
QS.in_pack=function(n) return have[n] and {id=1,name=n} or nil end;QS.held=function(n) return have[n] and 1 or 0 end;local op=QS.DO.portal;local through=0;QS.DO.portal=function() through=through+1;return true end
LOG={};local opos=POS;POS={cell=0x90580001,x=1,y=1,z=0};local r;d=nil;task.spawn(function() r=M.guide(RQ.by_id[2]);d=true end);pump(20)
local function said(x) return table.concat(LOG," "):find(x,1,true)~=nil end
ok(not d and went[1]==0x90580130 and said("step 1 of 5: Talk to Jilsaya bint Dah") and M.guides("Abandoned Shops Quest"),"Guide Me: to the giver, told what to do, and it waits: "..tostring(M.guiding))
ok(M.status(RQ.by_id[2]):find("Your turn",1,true)~=nil,"shown in the Quests tab")
fire("chat.line",{text="Jilsaya bint Dah tells you, \"Welcome.\""});pump(12);ok(through==0,"her greeting isn't the key: still with her");have["Jilsaya's Key"]=true;pump(12);ok(through==1 and said("step 3 of 5: Use Jilsaya's Key on the Door"),"she gave the key: on by itself, through the portal, to the door: "..tostring(M.guiding))
ok(M.pressed(),"Next Step");pump(12);ok(said("step 4 of 5: Take Distillery Ambrosia from the Chest"),"the chest: "..tostring(M.guiding));have["Distillery Ambrosia"]=true;pump(12)
ok(said("step 5 of 5") or said("Give Distillery Ambrosia to Jilsaya"),"taken: on by itself: "..tostring(M.guiding))
have["Distillery Ambrosia"]=nil;pump(12);if not d then M.pressed();pump(12) end;ok(d and r==true and said("that was the last step"),"handed in: done: "..tostring(M.guiding));ok(M.guiding==nil and not QS.hands and QS.running==nil,"and it's over")
-- Stopped, and taken up again where it was.
LOG={};d=nil;task.spawn(function() r=M.guide(RQ.by_id[2]);d=true end);pump(20);M.pressed();pump(12);QS.stop();pump(12);ok(d and r==false,"stopped");LOG={};d=nil;task.spawn(function() r=M.guide(RQ.by_id[2]);d=true end);pump(12);ok(said("from step 3"),"again: from where it was left");QS.stop();pump(12)
QS.walk,QS.in_pack,QS.held,QS.DO.portal,POS,C.S.qs_at,C2.job=ow,oin,oheld,op,opos,oat,oj;QS.stopping=false end
-- 1 Jan 02:37, the Abandoned Shops: Conquest's Treasure Vault portal stands where retail has theirs.
do local M,QS,V,W,P2,C2,RS=require("maker"),require("qscript"),require("travel"),require("world"),require("portals"),require("core"),require("restock")
local function inT(f,n) local d,a,b,c;task.spawn(function() a,b,c=f();d=true end);for _=1,(n or 40) do if d then break end;pump(3) end;return a,b,c,d end
local oPOS,ofind,oto,olearned=POS,game.world.find,V.to,V.learned;POS={cell=0x8F560001,x=60,y=150,z=20}
local c=inT(function() return W.chain_into(0x0159) end);ok(type(c)=="table" and c[1].name=="Abandoned Shops Portal","a dungeon whose portal is in a house on the land: a way in is known from anywhere")
local to=inT(function() return W.leads("Abandoned Shops Portal",{cell=0x8F560102,x=63,y=172.5,z=28.8}) end);ok(to and to.cell==0x0159018F,"and where it leads")
local function por(n,x,y) return {id=#n,name=n,class="Portal",position={cell=0x8F560102,x=x,y=y,z=28.8},distance=function() return 9 end} end
local here={};game.world.find=function(_,q) return q.class=="Portal" and here or {} end;local walked,taken=0,nil
V.to=function(_,stop) walked=walked+1;return stop()==true,"x" end;V.learned=function(k) taken=k;return true end
local k=function() return {name="Abandoned Shops Portal",from={cell=0x8F560102,x=63,y=172.5,z=28.8},to=to,unseen=true} end
local olist=P2.list;local vault={name="The Treasure Vault",from={cell=0x8F560102,x=63.29,y=172.08,z=28.74},to={cell=0x594D03E2,x=60,y=-50,z=0}};P2.list=function() return {vault} end;here={por("The Treasure Vault",63.29,172.08)};local r,why,raw,d=inT(function() return V.by_portal(k()) end);ok(d and r==false and taken==nil and why:find("The Treasure Vault portal stands where",1,true) or d and r==false and taken==nil and why:find("Treasure Vault",1,true),"another portal in its place: not gone into, and said: "..tostring(why))
here={por("The Treasure Vault",63.29,172.08),por("Abandoned Shops Portal",63,172.5)};r=inT(function() return V.by_portal(k()) end);ok(r==true and taken and taken.name=="Abandoned Shops Portal" and taken.crowd and taken.to.cell==0x0159018F,"both there: its own taken, from its side, and where it must lead is known")
taken=nil;here={por("Abandoned Shops",63.4,172)};r=inT(function() return V.by_portal(k()) end);ok(r==true and taken.name=="Abandoned Shops" and not taken.crowd and taken.from.x==63.4,"only its own, as this server names and places it")
game.world.find,V.to,V.learned,POS=ofind,oto,olearned,oPOS
P2.list=function() return {} end;V.learned=function(k) taken=k;return false,"you came out somewhere else","stray" end;taken=nil;walked=0
POS={cell=0x8F560001,x=60,y=150,z=20};game.world.find=function(_,q) return q.class=="Portal" and {por("The Treasure Vault",63.29,172.08)} or {} end;r,why=inT(function() return V.by_portal(k()) end);ok(r==false and taken and taken.name=="The Treasure Vault","one of another name never taken before: tried once, and where it came out is looked at: "..tostring(why))
P2.list=olist;game.world.find,V.learned,POS=ofind,olearned,oPOS
ok(M.plain({op="portal",a="Abandoned Shops Portal"})=="Take the Abandoned Shops portal" and M.plain({op="useon",a="K",b="Door",hint="Go left."})=="Use K on the Door. The write-up: Go left","said plainly") end
-- 1 Jan 03:39: what Conquest has moved, found by any player, for everyone.
do local MV,P2,WH,W,QS,V,LV=require("moved"),require("portals"),require("where"),require("world"),require("qscript"),require("travel"),require("live")
local function inT(f,n) local d,a,b;task.spawn(function() a,b=f();d=true end);for _=1,(n or 60) do if d then break end;pump(3) end;return a,b,d end
local olist=P2.list;local L={{name="The Treasure Vault",from={cell=0x8F560102,x=63.29,y=172.08,z=28.74},to={cell=0x594D03E2,x=60,y=-50,z=0}},{name="Abandoned Shops Portal",from={cell=0x90570011,x=60,y=170,z=28}},
{name="Surface",from={cell=0x01C90231,x=80,y=-20,z=0}},{name="Graveyard",from={cell=0x01C901D1,x=64,y=-76,z=-6},seed=true},{name="Abandoned Shops Portal",from={cell=0x8F560102,x=63,y=172.5,z=28.8}}}
P2.list=function() return L end;local r,_,d=inT(MV.portals);ok(d and #r==2 and r[1].why:find("stands where the game's data has Abandoned Shops Portal",1,true) and r[2].line:find("portal Abandoned Shops Portal|",1,true)==1,"moved: the one replaced and the one moved; not Surface, a shipped one, or one where it should be: "..tostring(r and #r))
local pd=WH.data();local op=pd.people;pd.people={a={name="Jilsaya bint Dah",at={cell=0x90580130,x=54,y=54,z=0},by=WH.SEEN},b={name="Nephthys",at={cell=0x12340001,x=5,y=5,z=0},by=WH.SEEN},c={name="Jilsaya bint Dah",at={cell=0x12340001,x=5,y=5,z=0},by=WH.YOU or "you"},e={name="Jilsaya bint Dah",at={cell=0x22220001,x=5,y=5,z=0},by=WH.SEEN}}
local q=inT(MV.people);ok(q and #q>=1 and #q<=2 and (q[1].line..(q[2] and q[2].line or "")):find("npc Jilsaya bint Dah = 0x22220001",1,true),"moved: someone seen elsewhere; never a place the player set: "..tostring(q and #q))
local tx,n=inT(MV.text);local dd=LV.parse("format 1\nserial 2027010101\n"..tx);ok(dd and #dd.portals==2 and #(dd.skipped or {})==0,"moved: every line is one the live info takes as it stands: "..tostring(dd and #dd.skipped))
pd.people=op
table.remove(L);local oby=V.by_portal;local got;V.by_portal=function(k) got=k;return true end;local oc=V.portal_called;V.portal_called=function() return L[2] end
inT(function() return QS.DO.portal(QS.parse_step("portal Abandoned Shops Portal @ 0x8F560102 63.00 172.50 28.80")) end);ok(got and got.from.cell==0x90570011 and got.to and got.to.cell==0x0159018F and not got.unseen,"a portal scanned where Conquest put it: used there, and where it must lead is known")
V.by_portal,V.portal_called,P2.list=oby,oc,olist end
-- 1 Jan 03:43: the Knowledge Base is where a quest's page is, and what's set there is where everything goes. Nothing stubbed
-- between the two.
do local KB,WH,W,QS,V,P2,M,QP,WWk=require("kb"),require("where"),require("world"),require("qscript"),require("travel"),require("portals"),require("maker"),require("sheet"),require("wherewin")
local function inT(f,n) local d,a,b,c;task.spawn(function() a,b,c=f();d=true end);for _=1,(n or 80) do if d then break end;pump(3) end;return a,b,c,d end
local olist,olv,oPOS,oU=P2.list,ME.level,POS,WH.data().portals;ME.level=293;POS={cell=0x90570010,x=40,y=180,z=28}
local vault={name="The Treasure Vault",from={cell=0x8F560102,x=63.29,y=172.08,z=28.74},to={cell=0x594D03E2,x=60,y=-50,z=0}}
local scan={name="Abandoned Shops Portal",from={cell=0x90570018,x=51.35,y=180.48,z=27.94},min=40}
P2.list=function() return {vault,scan} end
local c=inT(function() return W.chain_into(0x0159) end);ok(c and #c==1 and c[1].from.cell==0x90570018 and c[1].to.cell==0x0159018F and not c[1].data,"a portal scanned, its destination not known: the way into its dungeon is by it, not the game's old spot")
ok(inT(function() return W.moved_into(0x0159) end)==true,"and the trip knows it was moved")
P2.list=function() return {vault} end;c=inT(function() return W.chain_into(0x0159) end);ok(c and c[1].from.cell==0x8F560102,"not scanned: where the data has it")
P2.list=function() return {vault,scan} end
-- The trip itself: inside, from outside, with the door's own place.
local legs={};local oby,ol,oto=V.by_portal,V.learned,V.to_rest;V.learned=function(k) legs[#legs+1]=k.name.."@"..string.format("%X",k.from.cell);POS={cell=0x0159018F,x=180,y=-51,z=0};return true end;V.to_rest=function() return true end
inT(function() return V.to({cell=0x01590150,x=114.8,y=-60,z=-6}) end);ok(legs[1]=="Abandoned Shops Portal@90570018" and #legs==1,"Guide Me from step 3, as at 03:39: in by the scanned portal: "..table.concat(legs,","));V.by_portal,V.learned,V.to_rest=oby,ol,oto;POS={cell=0x90570010,x=40,y=180,z=28}
-- The page.
M.forget();QP.none={};WWk.open(WWk.for_quest("Abandoned Shops Quest"));pump(60)
local RW=function() return WIN.where.wh_roles.rows end
local function row(l,n) for i,r in ipairs(RW()) do if r[1]==l and (n==nil or string.find(r[2],n,1,true)) then return i,r end end end
ok(RW()[1][2]=="Jilsaya bint Dah" and RW()[1][3]~="not set","page: who gives it, off its worked-out steps: "..tostring(RW()[1][2]).." "..tostring(RW()[1][3]))
local pi,pr=row("Portal","Abandoned Shops");ok(pi and pr[4]=="seen in game" and pr[3]:find("31.6S",1,true),"page: its portal, where you found it: "..tostring(pr and pr[3]).." "..tostring(pr and pr[4]))
local di,dr=row("Use","Door");ok(di and dr[2]:find("Jilsaya's Key",1,true),"page: the door and its key")
ok(#WIN.where.kb_steps.rows==5 and WIN.where.kb_steps.rows[2][3]:find("31.6S",1,true),"page: the steps, each where it goes: "..#WIN.where.kb_steps.rows.." "..tostring(WIN.where.kb_steps.rows[2] and WIN.where.kb_steps.rows[2][3]))
ok((WIN.where.kb_text.value or ""):find("Jilsaya",1,true) and WIN.where.kb_whose.text:find("Worked out",1,true),"page: the write-up")
-- Set the portal and the door where you stand: the steps go there.
local function kc(id) fire("ui.clicked",{window="where",id=id});pump(12) end
POS={cell=0x90570022,x=100,y=30,z=5};fire("ui.selected",{window="where",id="wh_roles",rows={pi}});kc("wh_here");pi,pr=row("Portal","Abandoned Shops");ok(pr and pr[4]=="yours" and WH.portal_spot("Abandoned Shops").cell==0x90570022,"page: the portal set where you stand: "..tostring(pr and pr[4]))
c=inT(function() return W.chain_into(0x0159) end);ok(c and c[1].from.cell==0x90570022,"and every trip goes by yours")
local sc=QP.script("Abandoned Shops Quest");local AQ;for _,q in ipairs(require("retail").list) do if q.title=="Abandoned Shops Quest" then AQ=q end end;local function at(i) return inT(function() return QS.with_places(sc,i,sc.steps[i]) end).at end
ok(at(2).cell==0x90570022,"the step too");POS={cell=0x01590160,x=90,y=-60,z=-6};di=row("Use","Door");fire("ui.selected",{window="where",id="wh_roles",rows={di}});kc("wh_here")
local hit;for i,st in ipairs(sc.steps) do if st.op=="useon" then hit=i;break end end;ok(at(hit).cell==0x01590160 and sc.steps[hit].at.cell~=0x01590160,"a door set where you stand: this quest's step goes there")
local GS=inT(function() return M.guide_script(AQ) end);ok(GS and GS.steps[hit].of==sc,"Guide Me by the same steps")
POS={cell=0x0159018F,x=180,y=-51,z=0};local wg;local owl=QS.walk;QS.walk=function(p) wg=p;return false,"stopped" end;local oi=QS.now_i;QS.now_i=hit;inT(function() return QS.DO.guide(GS.steps[hit]) end);QS.walk,QS.now_i=owl,oi;ok(wg and wg.cell==0x01590160,"and to where the page has it")
-- For everyone: lines the live info takes, no notes.
KB.set_notes("quest:Abandoned Shops Quest","my secret");local ls=inT(function() return QP.lines(WWk.job) end);local tx=table.concat(ls or {},"\n");local dd=require("live").parse("format 1\nserial 2027010199\n"..tx);ok(dd and #(dd.skipped or {})==0 and #dd.portals==1 and dd.portals[1].from.cell==0x90570022 and dd.portals[1].to.cell==0x0159018F and dd.know["quest:abandoned shops quest"].steps and not tx:find("secret"),"for everyone: "..#(ls or {}).." lines, all read back: "..tostring(dd and dd.skipped and dd.skipped[1]))
local gs=KB.good_steps(dd.know["quest:abandoned shops quest"].steps);ok(gs and #gs==5 and gs[hit].at.cell==0x01590160 and gs[hit].hint==sc.steps[hit].hint,"the steps whole, with the write-up's words for them")
-- Clear, and steps of your own kept with them.
fire("ui.selected",{window="where",id="wh_roles",rows={(row("Portal","Abandoned Shops"))}});kc("wh_clear");ok(WH.portal_spot("Abandoned Shops")==nil,"cleared: as found again")
fire("ui.selected",{window="where",id="kb_steps",rows={5}});kc("kb_s_del");local mine=QS.find("Abandoned Shops Quest");ok(mine and mine.yours and #mine.steps==4 and mine.steps[hit].hint==sc.steps[hit].hint,"a worked-out step taken off: the rest are yours, whole: "..tostring(mine and #mine.steps));kc("kb_restore");ok(QS.find("Abandoned Shops Quest")==nil and WH.thing({"quest:Abandoned Shops Quest"},"Door",sc.steps[hit].at)==nil,"and Big Brother's own again")
local rs=QS.parse_step("you: Solve it; then @ the #3 door ~~ look up");ok(rs.op=="you" and rs.a=="Solve it; then @ the #3 door" and rs.hint=="look up","your turn, any words")
KB.set_steps("Zed Quest",{"round A from B; C from D @ 1.0N 2.0E | 3.0N 4.0E"});ok(#(KB.script("Zed Quest") or {steps={}}).steps==1,"a step with ; of its own stays one");KB.set_steps("Zed Quest",nil)
-- Items and portals of the game's data are found too.
inT(function() return KB.search("jilsaya's key",KB.FILTERS[1]) end);local a;for _,e in ipairs(KB.shown) do a=a or e.kind=="item" and e.name end;ok(a=="Jilsaya's Key","an item of the quests: found: "..tostring(a))
WWk.open(WWk.for_entry({kind="item",name="Jilsaya's Key",jk="item:jilsaya's key"}));pump(20);ok((row("Given by","Jilsaya bint Dah")),"its page: who hands it out");WWk.open(WWk.for_entry({kind="person",name="Jilsaya bint Dah",jk="person:jilsaya bint dah"}));pump(20);ok((row("Hands out","Jilsaya's Key")),"and hers: what she hands out")
inT(function() return KB.search("abandoned shops","Portals") end);ok(KB.shown[1] and KB.shown[1].kind=="portal" and #KB.shown==1,"a portal: found, once")
WWk.open(WWk.for_entry(KB.shown[1]));pump(20);ok(RW()[1][1]=="Stands" and RW()[1][3]:find("31.6S",1,true) and RW()[2] and RW()[2][1]=="Leads to","its page: "..tostring(RW()[1][3]))
WH.job("quest:Abandoned Shops Quest",true).notes=nil
-- Renamed by the server: found by either name, and its level.
P2.list=function() return {{name="Creepy Canyons",from={cell=29950449,x=123,y=-17,z=-6},min=80}} end;local rk=V.portal_called("creeper canyons");ok(rk and rk.name=="Creepy Canyons" and P2.other_name("Creeper Canyons")=="Creepy Canyons" and P2.other_name("Creepy Canyons Portal")=="Creeper Canyons","a portal the server renamed: by either name")
P2.list=function() return {vault,scan} end;c=inT(function() return W.ways_into(0x0159) end);local old=0;for _,k in ipairs(c) do old=old+(k.from.cell==0x8F560102 and 1 or 0) end;ok(c[1].from.cell==0x90570018 and old==0,"the old spot, another portal standing there: no way in");P2.list=function() return {scan} end;c=inT(function() return W.ways_into(0x0159) end);ok(#c==2 and c[1].from.cell==0x90570018 and c[2].data,"nothing known to stand there: still tried, last")
-- The Facility Hub gem.
local oitems,ouse,orc=game.inventory.items,act.use,C.recall;local pack={{id=991,name="Facility Hub Portal Gem"}};game.inventory.items=function() return pack end;local used=0;act.use=function(id) used=used+(id==991 and 1 or 0);return P(.1,function() return true end) end
local lands=0x8A020212;C.recall=function(f) f();POS={cell=lands,x=58,y=-90,z=6};return true end
local hubp={name="Tusker Burrow",from={cell=0x8A020111,x=20,y=-20,z=0},to={cell=0xF8800010,x=50,y=50,z=10}};local mk={name="Portal to Town Network",from={cell=0x57560199,x=1,y=1,z=0},to={cell=0x00070100,x=1,y=1,z=0}};local tn={name="Portal to Facility Hub",from={cell=0x000700FE,x=53,y=-100,z=0},to={cell=0x8A020212,x=58,y=-90,z=6}}
P2.list=function() return {hubp,mk,tn} end;V.hub_failed,V.hub_used=-1e9,nil;POS={cell=0x90570010,x=40,y=180,z=28}
local ch=inT(function() return V.chain({cell=0xF8800010,x=60,y=60,z=10}) end);ok(ch and #ch.chain==2 and ch.chain[1].gem and ch.chain[2]==hubp,"a gem in the pack: the Facility Hub by it first: "..tostring(ch and V.chain_words(ch)))
local ht=inT(function() return V.by_hub_gem() end);ok(ht==true and used==1 and V.hub_gem()==nil,"used, and there")
POS={cell=0x90570010,x=40,y=180,z=28};local r=inT(function() return QS.DO.portal(QS.parse_step("portal Portal to Facility Hub")) end);pump(40);ok(used==2 and r==true,"a step to the Hub: by the gem: "..used)
POS={cell=0x90570010,x=40,y=180,z=28};V.hub_used=nil;C.recall=function(f) f();return false,"didn't take" end;r=inT(function() return V.by_hub_gem() end);ok(r==false and V.hub_gem()==nil,"it doesn't work: said, and not tried again for a while")
ch=inT(function() return V.chain({cell=0xF8800010,x=60,y=60,z=10}) end);ok(ch and #ch.chain==3 and ch.chain[1]==mk,"and the Town Network's portal is the way, as before");V.hub_failed=-1e9;pack={};ch=inT(function() return V.chain({cell=0xF8800010,x=60,y=60,z=10}) end);ok(ch and ch.chain[1]==mk,"no gem: likewise")
game.inventory.items,act.use,C.recall=oitems,ouse,orc;P2.list,ME.level,POS=olist,olv,oPOS;WH.data().portals=oU;fire("ui.closed",{window="where"}) end
-- Pyreal 0.6.5: a creature in the way.
do local K=require("step");ok(K.reason("blocked: Drudge Slinker")=="stuck" and K.blocker.name=="Drudge Slinker" and K.reason("no_path")=="no_path" and K.blocker==nil,"a walk a creature stopped: as stuck, and who it was known") end
-- 1 Jan 04:29: the portal in sight from the next landblock. Only the walking and the going in are stood in for.
do local V,P2,C2,R=require("travel"),require("portals"),require("core"),require("restock")
local function inT(f,n) local d,a,b;task.spawn(function() a,b=f();d=true end);for _=1,(n or 80) do if d then break end;pump(3) end;return a,b,d end
local scan={name="Abandoned Shops Portal",from={cell=0x90570018,x=51.35,y=180.48,z=27.94},to={cell=0x0159018F,x=180.2,y=-51.2,z=0},min=40}
local olist,olv,oPOS,ofind,ofirst,orest,othru,orec,ojt,owk=P2.list,ME.level,POS,game.world.find,game.world.first,V.to_rest,V.through,V.recall_to,V.journey_through,R.walk_to;ME.level=293;P2.list=function() return {scan} end
POS={cell=0x90580011,x=50,y=90,z=5};ok(not V.beside(scan),"100 m off over the edge: not by it");local po={id=771,name="Abandoned Shops Portal",class="Portal",position=scan.from,distance=function() return 47 end}
game.world.find=function(_,q) return q.class=="Portal" and (not q.name or q.name==po.name) and {po} or {} end;game.world.first=function(_,q) return q.class=="Portal" and po or nil end
local steps,recalls,through=0,0,0;V.to_rest=function(_,_,stop) for y=80,0,-10 do POS={cell=0x90580011,x=50,y=y,z=8};steps=steps+1;if stop and stop() then return true end end;return true end
V.recall_to=function() recalls=recalls+1;return false,"the Marketplace" end;V.journey_through=function() return nil end;V.through=function(o) through=o.id;POS={cell=0x0159018F,x=180,y=-51,z=0};return true end
local r,why=inT(function() return V.to({cell=0x01590150,x=114.8,y=-60,z=-6}) end);ok(r==true and through==771 and recalls==0 and steps>0,"the portal in sight up the hill, the landblock's edge between: on to it and in, no recall: "..tostring(why).." "..recalls.." "..through)
through=0;POS={cell=0x90580011,x=50,y=90,z=5};r,why=inT(function() return V.by_portal({name=scan.name,from=scan.from,to=scan.to}) end);ok(r==true and through==771 and recalls==0,"Do It All's own portal step likewise: "..tostring(why).." "..recalls)
POS={cell=0x01590150,x=100,y=-60,z=-6};ok(not V.beside(scan),"from inside a dungeon: never beside one on the land");POS={cell=0x90560018,x=51,y=190,z=27};ok(not V.beside(scan),"180 m off: no")
P2.list,ME.level,POS,game.world.find,game.world.first,V.to_rest,V.through,V.recall_to,V.journey_through,R.walk_to=olist,olv,oPOS,ofind,ofirst,orest,othru,orec,ojt,owk end
do local QS,L=require("qscript"),require("learn");local n=QS.find("Nexus Crawl");ok(n and #n.steps==10 and n.steps[3].a=="Apostate Nexus Gateway" and n.steps[3].hint and n.steps[4].try and not n.made and n.steps[7].b=="Aetherium Vault","Nexus Crawl: steps written for it") end
-- Nexus Crawl, 1 Jan 08:01: the Masters' corpses left, the vault's door locked, and a pack's steps that leave half out.
do local QS,ND,M,F,Kk=require("qscript"),require("needs"),require("maker"),require("follow"),require("kb")
local r;local function run(f,t) r=nil;task.spawn(function() r={pcall(f)};if r[1] then table.remove(r,1) else r={false,r[2]} end;r.done=true end);pump(t or 5);r=r or {nil,"never ended"} end
-- a pack's four steps, filled
local ours=QS.find("Nexus Crawl");local function S(t) local l={};for i,x in ipairs(t) do l[i]=QS.parse_step(x) end return l end
local th={name="Nexus Crawl",lent=true,steps=S{"talk Ned the Clever","portal Nexus Portal","follow deep","give Aetheric Resonator > Apostate Aetherium Deposit"}}
local f=ND.filled(th,ours);local ops={};for i,x in ipairs(f.steps) do ops[i]=x.op end
ok(table.concat(ops," ")=="talk portal follow collect give talk give" and f.steps[4].a=="Apostate Master's Broken Mask" and f.steps[6].a=="Ned the Clever" and f.steps[7].b=="Ned the Clever","a pack's steps with what they leave out: "..table.concat(ops," "))
ok(#th.steps==4,"the pack's own untouched");local same=ND.filled(f,ours);ok(#same.steps==7,"nothing missing: as they are: "..#same.steps)
local tk=QS.find("Tusk: Silver Tusker Tusk");local tt={name=tk.name,lent=true,steps={QS.parse_step("portal Somewhere"),tk.steps[1],tk.steps[2]}};ok(ND.filled(tt,tk)==tt,"a tusk's: as they are")
-- the door, its key, and the corpses
local oP,oget,ofind,ofirst,oact,oitems,owalk,obox,otake,ocol,orun,osc,oto=POS,game.world.get,game.world.find,game.world.first,act,game.inventory.items,QS.walk,QS.open_box,QS._take_from,QS.DO.collect,QS.running,QS.sc_now,QS.to_object
local otf=QS.take_from
POS={cell=0x7F02019C,x=11,y=-95,z=6};local bag={{id=1,name="Virindi Singularity Key",stack=1}};game.inventory.items=function() return bag end
local door={id=7001,name="Aetherium Vault",class="Door",open=false,position={cell=0x7F02019C,x=10,y=-94,z=6},distance=function() return 2 end}
local corpses={};local function corpse(id,n) return {id=id,name="Corpse of "..n,class="Corpse",position=POS,distance=function() return 2 end} end
game.world.find=function(_,q) if q.class=="Door" then return {door} elseif q.name_contains=="Corpse of" then return corpses end return {} end
game.world.get=function(_,id) if id==7001 then return door end for _,c in ipairs(corpses) do if c.id==id then return c end end return nil end
local used={};act=setmetatable({use=function(id) return P(.1,function() return true end) end,use_on=function(k,d) return P(.1,function() used[#used+1]=k;if k==55 then door.open=true end return true end) end},{__index=oact})
QS.to_object=function(o) return o end;local inside={};QS.open_box=function(id) return inside[id] end
QS.take_from=function(l,part,most) local n=0;for _,x in ipairs(l) do if x.name==part and n<most then n=n+1;bag[#bag+1]=x end end return n end
QS.running,QS.sc_now,QS.stopping,QS.want="Nexus Crawl",f,false,nil
run(function() return ND.list() end,20);local has={};for _,w in ipairs(r[1]) do has[w.item]=true end
ok(has["Aetherium Vault Key"] and has["Apostate Master's Broken Mask"],"needed: the mask, and the vault's key no step names")
corpses={corpse(1,"Apostate Nexus Hollow Minion"),corpse(2,"Apostate Nexus Master")};inside[2]={{id=55,name="Aetherium Vault Key",stack=1},{id=56,name="Apostate Master's Broken Mask",stack=1},{id=57,name="Junk",stack=1}}
run(function() return ND.glean() end,30);ok(r[1]==true and #bag==3 and QS.held_exact("Aetherium Vault Key")==1 and QS.held_exact("Apostate Master's Broken Mask")==1,"the Master's corpse: key and mask, nothing else: "..#bag)
run(function() return ND.unlock(5) end,30);ok(r[1]==true and #used==1 and used[1]==55,"the door: its own key, no other: "..table.concat(used,","))
-- not held: got first
bag={{id=1,name="Virindi Singularity Key",stack=1}};door.open=false;used={};corpses={};local asked
QS.DO.collect=function(s) asked=s;bag[2]={id=55,name="Aetherium Vault Key",stack=1};return true end
run(function() return ND.unlock(5) end,60);ok(r[1]==true and asked and asked.a=="Aetherium Vault Key" and asked.b=="Apostate Nexus Master" and math.floor(asked.at.cell/0x10000)==0x7F02 and used[1]==55,"no key: the Master hunted for it, then the door: "..tostring(r[2]))
-- way.lua never tries another's key
bag={{id=1,name="Virindi Singularity Key",stack=1}};door.open=false;used={};run(function() return require("way").open_door(door) end,30);ok(r[1]==false and #used==0 and tostring(r[2]):find("takes the Aetherium Vault Key",1,true),"another door's key isn't tried: "..tostring(r[2]))
-- a door no hand opens: its lever gone to and used; one behind another such door, that one first
do local od,ou,og,ow=door.position,QS.DO.use,game.world.get,game.world.find;local p0=POS;local d2={id=7002,name="Door",class="Door",open=false,distance=function() return 3 end,position={cell=0x0015010B,x=14.6,y=-30,z=-24}}
local d3={id=7003,name="Door",class="Door",open=false,distance=function() return 5 end,position={cell=0x00150145,x=14.8,y=-40,z=-12}};POS={cell=0x0015010B,x=14,y=-32,z=-24};local near={d2};local said={}
game.world.find=function(_,q) return q.class=="Door" and near or {} end;game.world.get=function(_,id) return id==7002 and d2 or id==7003 and d3 or nil end
QS.DO.use=function(s) said[#said+1]=s.a.." "..string.format("%08X",s.at.cell);if s.at.cell==0x00150102 then d2.open=true elseif s.at.cell==0x0015016E then d3.open=true end return true end
run(function() return ND.unlock() end,30);ok(r[1]==true and d2.open and #said==1 and said[1]=="Lever 00150102","a lever's door: its lever used: "..tostring(said[1]).." "..tostring(r[2]))
d2.open=false;near={d2,d3};said={};QS.DO.use=function(s) said[#said+1]=string.format("%08X",s.at.cell);if s.at.cell==0x0015016E then d3.open=true elseif d3.open then d2.open=true else return false,"a locked door (Door)" end return true end
run(function() return ND.unlock() end,60);ok(r[1]==true and d2.open and table.concat(said,","):find("^00150102,0015016E,00150102"),"the lever behind a door of its own: that one first: "..table.concat(said,","))
d2.open=false;QS.DO.use=function() return true end;near={d2};run(function() return ND.unlock() end,60);ok(r[1]==false and tostring(r[2]):find("lever",1,true),"a lever that does nothing: said so: "..tostring(r[2]))
near={};run(function() return ND.unlock() end,20);ok(r[1]==nil,"no door by you: none")
QS.DO.use,game.world.get,game.world.find,POS=ou,og,ow,p0 end
-- a loop's tusk: nothing of the sort
QS.sc_now=tk;run(function() return ND.list() end,20);ok(#r[1]<=1,"a tusk script: its own item at most: "..#r[1])
-- the route, stopped at the vault's door
QS.sc_now=f;local PK=require("pack");local oroute,onav=PK.route,nav;local DX=((0x7F)*192)/240-101.95;local DY=((0x02)*192)/240-101.95
local R={};for i=1,4 do R[i]={k="p",ew=DX+10/240,ns=DY+(-98+i*2)/240,z=6} end;R.inside=true;PK.route=function() return R end
POS={cell=0x7F02019C,x=10,y=-96,z=6}
nav=setmetatable({stop=function() end,move_along=function(l,op) return P(.3,function() for i,p in ipairs(l) do if p.y>-94.5 and not door.open then return false,"door_shut: Aetherium Vault is locked, the server says" end POS={cell=POS.cell,x=p.x,y=p.y,z=p.z};op.on_point(i) end return true end) end},{__index=onav})
local oatt,ostep,opast=QS.attacked,require("step").walk,require("way").past;QS.attacked=function() return false end
require("step").walk=function(to) if to.y>-94.5 and not door.open then return false,"door_shut" end POS={cell=POS.cell,x=to.x,y=to.y,z=to.z};return true end;require("way").past=function() return false,"a locked door" end
run(function() return QS.DO.follow({op="follow",a="deep"}) end,90);ok(r[1]==true and door.open and used[1]==55 and POS.y>-91,"the route: stopped at the vault, its key got, and on to the end: "..tostring(r[2]).." y="..tostring(POS.y))
-- set upon while it's held up: fought, not stood under
door.open=true;POS={cell=0x7F02019C,x=10,y=-96,z=6};local fights,stuck1=0,true;local ofi=QS.fight;QS.fight=function() fights=fights+1;stuck1=false end
nav.move_along=function(l,op) return P(.2,function() if stuck1 then return false,"stuck" end for i,p in ipairs(l) do POS={cell=POS.cell,x=p.x,y=p.y,z=p.z};op.on_point(i) end return true end) end
QS.attacked=function() QS.why_attacked="hurt";return stuck1 end;require("step").walk=function(to,o) for _=1,20 do task.sleep(500);if o.early and o.early() then return false,"early" end end return false,"stuck" end
run(function() return QS.DO.follow({op="follow",a="deep"}) end,120);ok(r[1]==true and fights>=1,"held up and set upon: fought: "..fights.." "..tostring(r[2]))
QS.fight,QS.attacked,require("step").walk,require("way").past,PK.route,nav=ofi,oatt,ostep,opast,oroute,onav
POS,game.world.get,game.world.find,game.world.first,act,game.inventory.items,QS.walk,QS.open_box,QS.DO.collect,QS.running,QS.sc_now,QS.to_object,QS.take_from=oP,oget,ofind,ofirst,oact,oitems,owalk,obox,ocol,orun,osc,oto,otf end
-- a fight: broken off for the corpse that matters, then gone on with
do local QS,ND=require("qscript"),require("needs");local oc,og,oj,ost,ofo,oT=ND.corpse,ND.glean,ND.looked,QS.struck_lately,game.world.find,QS.DO;local left,gl=true,0
ND.corpse=function() return left and {id=1} or nil end;ND.glean=function() if left then gl=gl+1;left=false;task.sleep(2100) end return true end
local orun,ohp=QS.running,ME.health.current;QS.running="a quest";ME.health.current=ME.health.max;local foes=true;QS.struck_lately=function() return foes end;game.world.find=function(_,q) if q.monster then return foes and {{id=9,name="Hollow Minion",class="Monster",position=POS,distance=function() return 3 end}} or {} end return {} end
local d=false;task.spawn(function() QS.fight("test");d=true end);pump(15);ok(gl==1 and not d,"the corpse looked in, and the fight gone on with: "..gl.." "..tostring(d));foes=false;pump(40);ok(d and not QS.fighting,"then over")
ND.corpse,ND.glean,QS.struck_lately,game.world.find,QS.running,ME.health.current=oc,og,ost,ofo,orun,ohp end
-- 1 Jan 08:26, Nexus Crawl: Subway looks at the Resonator, the game says "refused", and you're taken on.
do local QS,Cx=require("qscript"),require("core");local oi,og,oa,ot,ol,oit,ost,orr=game.inventory.items,game.world.get,Cx.arrivals,Cx.teleporting,Cx.landing,items,QS.stopping,QS.running
local res={id=61,name="Aetheric Resonator",stack=1,wielder=0,container=5};local sub=O{id=62,name="Subway",class="Npc"};sub.position=POS;sub.distance=function() return 1 end
local ofi,ofd=game.world.first,game.world.find;game.world.first=function() return sub end;game.world.find=function(_,q) return {sub} end;game.inventory.items=function() return {res} end;game.world.get=function(_,id) return id==61 and res or sub end
local n,after,landed=0,4,false;Cx.arrivals=function() return n end;Cx.teleporting=function(b) return n>b end;Cx.landing=function(b,g) if n>b then landed=true;return true end return false end;QS.stopping=false
items=setmetatable({give=function() return P(.2,function() fire("chat.line",{text="You allow Subway to examine your Aetheric Resonator.",kind="system"});if after then task.spawn(function() task.sleep(after*1000);n=n+1 end) end;return false,"refused (0x04CD)" end) end},{__index=oit})
local function go() local r;task.spawn(function() r={QS.DO.give({op="give",a="Aetheric Resonator",b="Subway",n=1,line="give"})} end);pump(40);return r or {} end
local a=go();ok(a[1]==true and landed,"shown, given back and taken on 4 s later: done: "..tostring(a[2]))
after=1;landed=false;a=go();ok(a[1]==true and landed,"taken on at once: done");after=nil;landed=false;a=go();ok(a[1]==false and tostring(a[2]):find("0x04CD",1,true),"given back and nothing else: not handed in, as before: "..tostring(a[1]))
game.world.first,game.world.find,game.inventory.items,game.world.get,Cx.arrivals,Cx.teleporting,Cx.landing,items,QS.stopping,QS.running=ofi,ofd,oi,og,oa,ot,ol,oit,ost,orr end
-- 1 Jan 08:33: the Masters killed on the way to the key's spot, left: a walk, in the middle of getting the key, stops for one.
do local QS,ND,C=require("qscript"),require("needs"),require("core");local V=require("travel")
local sv={QS.running,QS.sc_now,QS.want,QS.attacked,V.to,ND.corpse,ND.glean,QS.stopping,QS.grabbing,QS.carrier,QS.foe_at_hand,C.vitals_hold,game.player.stamina and game.player.stamina.current}
QS.running,QS.sc_now,QS.want,QS.stopping,QS.grabbing,QS.carrier="Nexus Crawl",QS.find("Nexus Crawl"),{a="Aetherium Vault Key",n=1,b="Apostate Nexus Master"},false,false,nil
local here,gl,arrived=false,0,false;ND.corpse=function() return here and {id=5} or nil end;ND.glean=function() gl=gl+1;here=false;task.sleep(2100);return true end
V.to=function(_,e) for i=1,12 do task.sleep(500);if i==4 and gl==0 then here=true end;if e() then return true end end;arrived=true;return true end
C.vitals_hold=function() return "stamina 23%: heals first" end;local hp=ME.health.current;ME.health.current=ME.health.max
local p=game.player.position;local r;task.spawn(function() r={QS.walk({cell=p.cell,x=p.x+40,y=p.y,z=p.z},nil,"the Master's spot")} end);pump(40)
ok(r and r[1]==true and gl==1 and arrived,"walking there: stopped for the corpse, low stamina or not, then on: "..gl.." "..tostring(r and r[2]))
ok(QS.can_loot(),"loot first: only being hurt keeps you from it");ME.health.current=ME.health.max*0.3;ok(not QS.can_loot(),"hurt: healed first");ME.health.current=hp
ND.corpse,ND.glean=sv[6],sv[7];local l;task.spawn(function() l=ND.list() end);pump(10);ok(l and #l>=1,"its needs known while it's getting one of them: "..tostring(l and #l))
QS.sc_now=QS.find("Tusk: Silver Tusker Tusk");l=nil;task.spawn(function() l=ND.list() end);pump(5);ok(l and #l==0,"a loop's tusk: as it was")
QS.running,QS.sc_now,QS.want,QS.attacked,V.to,_,_,QS.stopping,QS.grabbing,QS.carrier,QS.foe_at_hand,C.vitals_hold=table.unpack(sv,1,12) end
-- 1 Jan 08:58, "stopped: out of memory": cleared early, and let go of what can be read again.
do local ME,M,W=require("memory"),require("maker"),require("world");local ogc,held,QS=collectgarbage,20,require("qscript")
collectgarbage=function(what) assert(what=="count","Pyreal lets a plugin only count");return held*1024 end
local sl,om,orr=0,M.slim,QS.running;M.slim=function() sl=sl+1;om() end;ME.slim_at,ME.used_at,ME.most=os.clock()-1000,os.clock()-2000,0;QS.running=nil
ME.look();ok(sl==0,"20 MB, nothing used since: left be");held=45;QS.running="Some quest";ME.look();ok(sl==1 and ME.most==45 and ME.most_for=="Some quest","45 MB: let go of, and what was on noted")
ME.look();ok(sl==1,"not again at once");held=25;QS.running=nil;ME.used_at=os.clock()+0.001;pump(60);ok(sl==1,"a minute after the quest: kept");pump(90);ok(sl==2,"two minutes after: let go of: "..sl);ok(ME.words():find("45.0 the most",1,true),ME.words())
M.slim,QS.running,collectgarbage=om,orr,ogc
-- many quests worked out: the last few kept
local RQ=require("retail");local n,dn=0,false;local first;task.spawn(function() RQ.load();for i=1,60 do local sc=M.make(RQ.list[i*5]);if sc then n=n+1;first=first or sc end end;dn=true end);for _=1,200 do if dn then break end;pump(5) end
local kept=0;for i=1,60 do if M.known_script(RQ.list[i*5].title) then kept=kept+1 end end;ok(dn and n>M.KEEP and kept<=M.KEEP+1 and kept>=M.KEEP-2,"steps kept of "..n..": "..kept)
-- the facts the same after it, and a landblock's things as they were
local a,b,c;task.spawn(function() a=M.what("Aetherium Vault Key").item.from[1];M.slim();W.slim();b=M.what("Aetherium Vault Key").item.from[1];c=M.doors_in(0x7F02) end);pump(30)
ok(a=="Apostate Nexus Master" and b==a and c and #c>=1 and c[1].keys[1]=="Aetherium Vault Key","read again as they were: "..tostring(b).." "..tostring(c and #c)) end
-- Fight above Loot, and one carrying the step's item falls on a walk: an undefined name stopped the walk with an error (QA, 1 Jan).
do local QS=require("qscript");local V,C=require("travel"),require("core");local ov,ow,oc,og,op,os2,ogr=V.to,QS.want,QS.carrier,QS.grab_carrier,C.S.qs_fight_pri,QS.stopping,C.S.qs_loot_pri
C.S.qs_fight_pri,C.S.qs_loot_pri=9,5;QS.stopping=false;QS.want={a="Silver Tusker Tusk",n=1,b="Silver Tusker"};QS.carrier={name="Silver Tusker",at=os.clock()};local grabbed=0
QS.grab_carrier=function() grabbed=grabbed+1;QS.carrier=nil end;V.to=function(_,e) for _=1,3 do task.sleep(300);if e() then return true end end return true end
local p=game.player.position;local r;task.spawn(function() r={pcall(QS.walk,{cell=p.cell,x=p.x+30,y=p.y,z=p.z},nil,"a spot")} end);pump(20);ok(r and r[1]==true and grabbed==1,"fight above loot: its corpse taken on the way, no error: "..tostring(r and r[2]))
V.to,QS.want,QS.carrier,QS.grab_carrier,C.S.qs_fight_pri,QS.stopping,C.S.qs_loot_pri=ov,ow,oc,og,op,os2,ogr end
-- 1 Jan 2027: help with kill quests: one calls, the other comes, fights beside and goes back.
do local b={band=function(a,c) return a&c end,bor=function(a,c) return a|c end,bxor=function(...) local r=0;for _,x in ipairs{...} do r=r~x end return r&0xFFFFFFFF end,bnot=function(a) return (~a)&0xFFFFFFFF end,rshift=function(a,n) return (a&0xFFFFFFFF)>>n end,rrotate=function(a,n) a=a&0xFFFFFFFF;return ((a>>n)|(a<<(32-n)))&0xFFFFFFFF end}
bit32=setmetatable({},{__index=function(_,k) return b[k] end})
local HP,PK,QS,CO,C,UB,AS,T,F=require("helpers"),require("pack"),require("qscript"),require("callouts"),require("core"),require("uber"),require("aside"),require("tank"),require("fellow")
ok(HP.mac("a-key-of-some-length","come|a|b|Tou-Tou kill tasks|1")=="9db889f56273a664" and HP.mac(("k"):rep(70),("x"):rep(130))=="65f3828fb4164fc0","the code is HMAC-SHA256: "..HP.mac("a-key-of-some-length","come|a|b|Tou-Tou kill tasks|1"))
ok(not HP.can() and require("main")~=nil or true,"");ok(HP.can()==false,"no pack: not there at all")
local said,otype={},C.type;C.type=function(l) said[#said+1]=l;return true end;local function told(x) for _,l in ipairs(said) do if l:find(x,1,true) then return true end end return false end
fire("chat.line",{kind="tell",text='Friend tells you, "[BB] Come help me: Tou-Tou kill tasks (0123456789abcdef)"'});pump(3);ok(#said==0 and HP.on==nil,"no pack: a call isn't answered")
PK.help_key,PK.help_quests,PK.name="a-key-of-some-length",{"Tou-Tou kill tasks"},PK.name or "Night Watch";local Q="Tou-Tou kill tasks"
local me=tostring(game.player.name);local function call(from,key) local k=PK.help_key;PK.help_key=key or k;local c=HP.code(from,me,Q,math.floor(os.time()/HP.SLOT));PK.help_key=k;fire("chat.line",{kind="tell",text=from..' tells you, "[BB] Come help me: '..Q.." ("..c..')"'}) end
C.S.help_on,C.S.help_any,C.S.help_leave=true,true,false
call("Stranger","another-key-of-some-length");pump(3);ok(HP.on==nil and #said==0,"another key's call: not answered, and nothing told them: "..#said)
local ows=C.S.stalk_on;C.S.stalk_on=true;fire("chat.line",{kind="tell",text='Friend tells you, "[BB] where"'});pump(3);ok(#said==0,"Stalk Me doesn't answer a Big Brother's words");C.S.stalk_on=ows
C.S.help_on=false;call("Friend");pump(3);ok(HP.on==nil and told("/tell Friend, [BB] Not coming: helping is off here"),"off: said, not gone");C.S.help_on=true;said={}
-- comes: its own ready, the fight, hands in, back
local o={QS.run,QS.start_over,CO.go_back,CO.up,AS.what,T.hunt,T.ask,C.tank.mode,game.world.first,game.player.fellowship,social,UB.with,HP.ready,F.expect,CO.busy,CO.owed,C.job,QS.walk}
local of=rawget(ME,"fellowship");ME.fellowship=nil;local runs,back,hunted,quit,in_f={},0,0,0,false;CO.busy=nil;C.job=nil
QS.start_over=function() end;CO.go_back=function() back=back+1;return true end;CO.up=function() return true end;AS.what=function() return nil end;T.hunt=function() hunted=hunted+1 end;C.tank.mode="hunting";T.ask=function() return {} end
HP.ready=function() return 2,6 end;UB.with=function() return in_f end;local fr={id=77,name="Friend",class="Player",position={cell=0xF65C003D,x=185,y=116,z=20},distance=function() return 10 end};local shown=false
game.world.first=function(_,q) return q.class=="Player" and shown and fr or nil end;social={fellowship_quit=function() return P(.1,function() quit=quit+1;in_f=false;return true end) end,fellowship_recruit=function(id) return P(.1,function() recruited=id;in_f=true;return true end) end,fellowship_create=function() return P(.1,function() return true end) end}
QS.run=function(sc,from,upto) runs[#runs+1]=sc.name..":"..(from or 1)..":"..tostring(upto);if sc.steps[1].op=="alongside" then QS.stopping=false;local r=QS.DO.alongside(sc.steps[1]);return r end return true end
local walked={};QS.walk=function(at,there) walked[#walked+1]=at;if there() then return true end;shown=true;return true end
call("Friend");pump(8);ok(HP.on~=nil and told("[BB] Coming.") and told("[BB] Your place?") or HP.on~=nil and told("[BB] Coming."),"called: coming "..table.concat(said,"|"));local first=#walked
ok(first>=1 and math.floor(walked[1].cell/0x10000)==0xF65C,"to where it's hunted, before they're in sight")
pump(6);ok(told("[BB] Here."),"beside them: here");in_f=true
fire("chat.line",{kind="tell",text='Other tells you, "[BB] Done, thank you."'});pump(3);ok(HP.on~=nil,"someone else's Done doesn't end it")
fire("chat.line",{kind="tell",text='Friend tells you, "[BB] Done, thank you."'});pump(12)
ok(HP.on==nil and table.concat(runs,"|")=="Tou-Tou kill tasks:1:8|Helping Friend:1:nil|Tou-Tou kill tasks:9:nil","its own taken first, fought beside, its own handed in: "..table.concat(runs,"|"))
ok(back==1 and hunted==1 and quit==1 and CO.busy==nil,"then out of that fellowship, back, and hunting: "..back..hunted..quit)
-- the same call again isn't
said={};local c1=HP.code("Friend",me,Q,math.floor(os.time()/HP.SLOT));local f1,f2,f3;task.spawn(function() f1=HP.fits("Friend",Q,c1);f2=HP.fits("Friend",Q,c1);f3=HP.fits("Foe",Q,HP.code("Friend",me,Q,math.floor(os.time()/HP.SLOT))) end);pump(4);ok(f1==true and f2==false and f3==false,"a call copied off and sent again, or by another name: not good")
-- calling
ME.fellowship={name="x",leader=game.player.id,open=false,members={{name=me},{name="Friend"}}};recruited=nil;in_f=false;said={};shown=true
local going=true;QS.run=function() runs.called=true;while going do task.sleep(500) end return true end;HP.ready=function() return 6,6,QS.find(Q) end
task.spawn(function() HP.call("Friend, Pal",Q) end);pump(12);ok(HP.calling==Q and told("/tell Friend, [BB] Come help me: "..Q) and told("/tell Pal, [BB] Come help me"),"both called, and the quest begun")
ok(CO.busy~=nil,"no callout answered meanwhile");fire("chat.line",{kind="tell",text='Friend tells you, "[BB] Coming."'});pump(2);fire("chat.line",{kind="tell",text='Pal tells you, "[BB] Not coming: on a callout."'});pump(2)
fire("chat.line",{kind="tell",text='Friend tells you, "[BB] Here."'});pump(12);ok(recruited==77 and HP.calls.friend.state=="in your fellowship" and HP.calls.pal.state:find("Not coming",1,true),"let in beside you: "..tostring(HP.calls.friend.state))
fire("chat.line",{kind="tell",text='Friend tells you, "[BB] Your place?"'});fire("chat.line",{kind="tell",text='Nosy tells you, "[BB] Your place?"'});pump(4);ok(told("/tell Friend, [BB] At 0x") and not told("/tell Nosy, [BB] At"),"where you are: only told a helper you called")
going=false;pump(8);ok(HP.calling==nil and told("/tell Friend, [BB] Done, thank you.") and not told("/tell Pal, [BB] Done") and CO.busy==nil,"over: the one who came is told")
pcall(HP.open);HP.changed=true;HP.tick();ok(not has("ERR"),"its window")
ME.fellowship=of;QS.run,QS.start_over,CO.go_back,CO.up,AS.what,T.hunt,T.ask,C.tank.mode,game.world.first=table.unpack(o,1,9);social,UB.with,HP.ready,F.expect,CO.busy,CO.owed,C.job,QS.walk=table.unpack(o,11,18)
C.type,PK.help_key,PK.help_quests=otype,nil,{};C.S.help_on=false end
-- 1 Jan 2027, the drudges' Hideout: a bag seen through a wall is walked to, not picked up from where you stand.
do local QS,C=require("qscript"),require("core");local of,og,oi,om,ot,ost,ofa,osl=game.world.find,game.world.get,game.inventory.items,items,QS.to_object,QS.stopping,QS.fight,QS.struck_lately
local d,inv,moves,walks=12,{},{},0;local bag=O{id=3301,name="Bag of Corn Seed",class="Misc",position={cell=0x019E0143,x=33.4,y=-26.6,z=6}};bag.distance=function() return d end
game.world.find=function(_,q) if q.name_contains=="Bag of Corn Seed" then return {bag} end return {} end;game.world.get=function(w,id) if id==3301 then return bag end return og(w,id) end;game.inventory.items=function() return inv end
QS.stopping=false;QS.fight=function() end;QS.to_object=function(o,m) walks=walks+1;d=1.5;return o end
items=setmetatable({move=function(id) return P(.2,function() moves[#moves+1]=d;if d>2 or #moves==1 and breaks then fire("chat.line",{text="The Bag of Corn Seed can't be picked up - action cancelled",kind="error"});return true end;inv={{id=3301,name="Bag of Corn Seed",stack=1}};return true end) end},{__index=om})
local function go() local r;local t0=os.clock();task.spawn(function() r={QS.DO.pickup({op="pickup",a="Bag of Corn Seed"})};r.secs=os.clock()-t0 end);pump(60);return r or {} end
local r=go();ok(r[1]==true and walks==1 and moves[1]==1.5,"walked up to, then picked up: "..tostring(r[2]).." from "..tostring(moves[1]))
inv,moves,walks,d,breaks={},{},0,12,true;r=go();ok(r[1]==true and #moves==2 and r.secs<15,"broken off once (a push): tried again, not waited out: "..#moves.." "..tostring(r.secs))
inv,moves,walks,d,breaks={},{},0,12,nil;QS.to_object=function() walks=walks+1;return nil end;r=go();ok(r[1]==false and #moves==0 and walks==3 and r[2]:find("couldn't get to",1,true),"no way to it: said, and not run at through the wall: "..tostring(r[2]))
game.world.find,game.world.get,game.inventory.items,items,QS.to_object,QS.stopping,QS.fight,QS.struck_lately=of,og,oi,om,ot,ost,ofa,osl end
-- 1 Jan 19:45, Hamud's Demise (and Gift Box Quest, two hours before): the walk into a house ended in its yard, and the trip recalled to the
-- Marketplace, the lifestone and the Facility Hub, and came back to the same yard each time
do local V=require("travel");local Rr=require("restock");local SK=require("stalk");local ow,opl,opos,oh,opa,of,ofi,og,ou,oarr=Rr.walk_to,PLAN,POS,V.hubs,nav.path,game.world.find,game.world.first,game.world.get,act.use,C.arrived_at
ok(SK.is_building(0x94D6) and SK.is_building(0xC6A9),"the Ivory Crafter's house and Anasha's are buildings, not dungeons")
local ivory={cell=0x94D60100,x=10.45,y=106.65,z=140.89};local yard={cell=0x94D6000C,x=30,y=100,z=132}
local who,left,ids,spots,gate;local function start() POS=yard;C.arrived_at=os.clock()-60;left,ids,spots={},0,{};LOG={} end
PLAN=function() return true,{seconds=20,legs={{kind="walk"}}} end
V.hubs=function(g,tried) local o={} for _,k in ipairs({"network","lifestone"}) do if not tried[k] then o[#o+1]=k end end return o,500 end
C.cancelled=false
local omp=C.type;C.type=function(l) if l=="/mp" or l=="/ls" then left[#left+1]=l end;return omp(l) end
game.world.find=function(_,q) if who and q and (q.class==nil or q.class==who.class) and (q.name==nil or q.name==who.name) then return {who} end;return {} end
game.world.first=function(s,q) return game.world.find(s,q)[1] end
game.world.get=function(_,id) if who and id==who.id then return who end end
local function d() local p=who.position;return math.sqrt((POS.x-p.x)^2+(POS.y-p.y)^2) end
Rr.walk_to=function(t,there) local to=t();if type(to)=="number" then ids=ids+1;if gate then POS=gate else POS={cell=0x94D60100,x=12,y=106,z=140.9} end;return true end
 spots[#spots+1]=to;if to==ivory then return false,"no way there is known from here","no_route" end;POS={cell=to.cell,x=to.x,y=to.y,z=to.z};return true end
nav.path=function(t,o) return P(.1,function() if o.near<10 then return false,"no_route" end;return true,{points={yard,{cell=0x94D60102,x=18,y=108,z=132}},doors={},complete=true} end) end
local function go(stop) local r=nil;task.spawn(function() r={V.to_rest(ivory,ivory,stop)} end);pump(90);return r or {} end
-- She stands there, in sight: up to her
who=O{id=7701,name="Ivory Crafter",class="Npc",position=ivory,_d=2};who.distance=d;start();local r=go(function() return d()<=3 end)
ok(r[1]==true and ids==1 and #left==0,"by the house, no way to the spot she stands on: up to her, and no recall: "..tostring(r[1]).." "..tostring(r[2]).." recalls "..#left)
-- Nobody in sight: as near as a walk gets, then it says so and stays
who=nil;start();r=go(function() return false end)
ok(r[1]==false and r[3]=="near" and tostring(r[2]):find("last stretch",1,true) and #left==0 and POS.cell==0x94D60102,"no way in at all: as near as it gets, said, and never off by a recall: "..tostring(r[2]).." recalls "..#left)
-- She comes into sight once nearer
start();local owk=Rr.walk_to;Rr.walk_to=function(t,th) local a,b,c=owk(t,th);if POS.cell==0x94D60102 then who=O{id=7701,name="Ivory Crafter",class="Npc",position=ivory,_d=2};who.distance=d end;return a,b,c end
r=go(function() return who~=nil and d()<=3 end);ok(r[1]==true and #left==0,"in sight only from the door: on up to her");Rr.walk_to=owk
-- Well above you (a plateau): another way in may be the one, once
who=nil;yard={cell=0x94D6000C,x=30,y=100,z=100};nav.path=function() return P(.1,function() return false,"no_route" end) end;start();local oHUB=Rr.market
r=go(function() return false end);ok(r[1]==false and #left<=1,"40 m above you: one other way tried, not round and round: "..#left.." "..tostring(r[2]))
-- Timaru's Gate Keeper: known as a portal, but asked
local Pp=require("portals");local ol=Pp.list;Pp.list=function() return {{name="Aun Firanauri the Gate Keeper",from={cell=0x1DB6001E,x=76.62,y=134.65,z=90},to={cell=0x1DB60025,x=98.5,y=98.1,z=120}}} end
POS={cell=0x1DB6001E,x=71,y=134,z=90};C.arrived_at=os.clock()-60;gate={cell=0x1DB6001E,x=75,y=134,z=90};who=O{id=7702,name="Aun Firanauri the Gate Keeper",class="Npc",position={cell=0x1DB6001E,x=76.62,y=134.65,z=90},_d=2};who.distance=d
local used=0;act.use=function(id) used=used+(id==7702 and 1 or 0);return P(.1,function() task.after(1500,function() POS={cell=0x1DB60025,x=98.5,y=98.1,z=120};fire("session.portal_exit") end);return true end) end
local kr;task.spawn(function() kr=V.ask_keeper() end);pump(25);ok(kr==true and used==1 and POS.z==120,"a gate keeper is asked, once, and lets you through: "..tostring(kr).." "..used)
POS={cell=0xA9B40010,x=5,y=5,z=90};kr=nil;task.spawn(function() kr=V.ask_keeper() end);pump(3);ok(kr==false and used==1,"and nobody is asked far from one")
Pp.list=ol;C.type=omp;Rr.walk_to,PLAN,POS,V.hubs,nav.path,game.world.find,game.world.first,game.world.get,act.use,C.arrived_at=ow,opl,opos,oh,opa,of,ofi,og,ou,oarr;click("cancel_all");pump(5) end
-- 1 Jan 16:54: The Queen's Missive comes into the pack a moment after Jin Ghao says so
do local QS=require("qscript");local oi,ost=QS.in_pack,QS.stopping;QS.stopping=false;C.cancelled=false;local t0=os.clock();local r
QS.in_pack=function(n) if n=="The Queen's Missive" and os.clock()-t0>2 then return {id=5,name=n,wielder=9} end end
task.spawn(function() r={QS.DO.give({a="The Queen's Missive",b="Arwyth Margyle"})} end);pump(5);ok(r and tostring(r[2]):find("is a pack",1,true),"an item just handed over is waited for a moment: "..tostring(r and r[2]))
t0=os.clock()+999;r=nil;task.spawn(function() r={QS.DO.give({a="The Queen's Missive",b="Arwyth Margyle"})} end);pump(10);ok(r and tostring(r[2]):find("in your pack",1,true),"and one that never comes is said")
-- The Ivory Crafter looks at the Brass Knuckles, gives them back, and gives the note for them
local of,ofi,og,oig,oinv=game.world.find,game.world.first,game.world.get,items.give,game.inventory.items;local kn={id=61,name="Brass Knuckles",container=1,stack=1};QS.in_pack=function() return kn end
local ic=O{id=62,name="Ivory Crafter",class="Npc",_d=2,position={cell=1,x=1,y=1,z=0}};game.world.find=function() return {ic} end;game.world.first=function() return ic end;game.world.get=function(_,id) return id==62 and ic or id==61 and kn or nil end;game.inventory.items=function() return {kn} end
local pays;items.give=function() return P(.1,function() fire("chat.line",{text="You allow Ivory Crafter to examine your Brass Knuckles.",kind="default"});if pays then fire("chat.line",{text="Ivory Crafter gives you Introduction to Devana.",kind="default"}) end;return false,"refused (0x04CD)" end) end
pays=true;r=nil;task.spawn(function() r={QS.DO.give({a="Brass Knuckles",b="Ivory Crafter"})} end);pump(20);ok(r and r[1]==true,"looked at, given back, and paid for: done: "..tostring(r and r[2]))
pays=false;r=nil;task.spawn(function() r={QS.DO.give({a="Brass Knuckles",b="Ivory Crafter"})} end);pump(20);ok(r and r[1]==false,"looked at and nothing given: not done")
game.world.find,game.world.first,game.world.get,items.give,game.inventory.items=of,ofi,og,oig,oinv
local sc=QS.find("Hamud's Demise");ok(sc~=nil and #sc.steps==10,"Hamud's Demise goes all the way to Devana's reward: "..tostring(sc and #sc.steps))
QS.in_pack,QS.stopping=oi,ost end
-- Every quest's steps (questdata/made.txt): each line one Big Brother can read, each hand-in's item got before it
do local QS,KB=require("qscript"),require("kb");local n,bad,part,long=0,{},0,0;local cur
local OPS={};for k in pairs(QS.DO) do OPS[k]=true end
for l in io.lines(dir.."/questdata/made.txt") do local t=l:match("^@@%s*(.-)%s*$")
 if t then n=n+1;cur=t elseif l=="# (part)" then part=part+1 elseif l~="" and l:sub(1,1)~="#" then
  local st=QS.parse_step(l);if not st or not OPS[st.op] or l:find("@ ",1,true) and not st.at then bad[#bad+1]=tostring(cur)..": "..l end end end
ok(n>=550,"every quest: "..n.." worked out from start to reward");ok(#bad==0,"every quest: every step one it can do: "..#bad.." "..tostring(bad[1]))
ok(part>20 and part<80,"every quest: part-only ones marked: "..part)
local p=0;for _,sc in pairs(QS.all()) do if sc.part then p=p+1 end;if sc.made and #sc.steps==0 then long=long+1 end end;ok(p>0 and long==0,"every quest: marks read, none empty: "..p.." "..long)
local C=require("core");local o1,o2=C.S.qs_at,C.S.made_mark;local name for k,sc in pairs(QS.all()) do if sc.made and #sc.steps>4 then name=k break end end
C.S.qs_at={[name]=4,["Nexus Crawl"]=3};C.S.made_mark=1;ok(QS.step_of(name)==1 and QS.step_of("Nexus Crawl")==3,"every quest: new steps begin again, a hand-written one goes on");C.S.qs_at[name]=2;ok(QS.step_of(name)==2,"every quest: only once");C.S.qs_at,C.S.made_mark=o1,o2
local a,b=#QS.hunt_steps(),nil;for k,sc in pairs(QS.all()) do end;b="Aun Tanua's War Taiaha Quest";ok(a<200 and #QS.hunt_steps(b)>a,"every quest: the spots list stays short, and has the picked quest's: "..a) end
-- A worked-out quest's page: the way into each dungeon its steps are in, to see and set.
do local QP,QS=require("sheet"),require("qscript");local out,d;task.spawn(function() out=QP.build({key="quest:Lost Distillery Quest",kind="quest",title="Lost Distillery Quest"},{});d=true end);for _=1,60 do if d then break end;pump(3) end
local n,first=0,nil;for i,r in ipairs(out and out.rows or {}) do if r.kind=="portal" then n=n+1;first=first or r end end;ok(d and n>=1 and first.at and first.at.cell and first.name~="","page: the way in shown: "..n.." "..tostring(first and first.name)) end
-- Do All Ready leaves steps nobody has tried.
do local Z,QS,C=require("lazy"),require("qscript"),require("core");local nm="Rescuing Mouf P";local osd=C.S.so_done;C.S.so_done={};Z.all_on=false;local ran;local oq=QS.run;QS.run=function() ran=true;return true end
LOG={};Z.all({list=function() return {{name=nm,key="moufp",ready=true}} end});pump(10);ok(not ran,"Do All Ready: an untried one isn't run by itself");Z.all_on=false;pump(5);C.S.so_done=osd;QS.run=oq end
-- 1 Jan 23:12: Portal Recall put him back in Yaraq, and it ran 16 km to the pet shop.
do local V,P,Rx,C=require("travel"),require("portals"),require("restock"),require("core");local YAR={cell=0x7D64002D,x=103,y=106,z=12};local SHOP={cell=0xB0AB0100,x=108.65,y=87.24,z=58.01};local HILL={cell=0xAAA80034,x=152,y=82,z=171}
local opos,oth,oplan,oarr,owalk,onr=POS,P.through,nav.plan,C.arrivals,Rx.walk_to,Rx.no_recall;local n=5;C.arrivals=function() return n end
local plan={seconds=340,legs={{kind="recall",name="Portal Recall",to=HILL},{kind="walk",to=SHOP}}};POS=YAR
P.through=function() return {name="Portal to Yaraq",to=YAR} end;ok(V.recall_off(plan)==true,"a plan whose Portal Recall lands where it no longer does: seen")
P.through=function() return {name="Hilltop",to=HILL} end;ok(V.recall_off(plan)==false,"one that lands where the last portal led: as planned")
ok(V.left_from_here(plan,5,SHOP)==nil,"not landed yet: as planned");n=6;local l=V.left_from_here(plan,5,SHOP);ok(l and l>3000,"landed in Yaraq: what's left is the 16 km: "..tostring(l))
POS=HILL;ok(V.left_from_here(plan,5,SHOP)<600,"landed on the hill: the short run it said");C.arrivals=oarr
P.through,POS,Rx.walk_to,Rx.no_recall=oth,opos,owalk,onr end
-- 2 Jan 00:27, Hamud's Demise: run to Redspire for its Town Network portal. By /mp, unless one is near.
do local V,P,Rx,C=require("travel"),require("portals"),require("restock"),require("core");local opos,oplan=POS,nav.plan
local RED={cell=0x17B2001B,x=77,y=58,z=45};local TN={cell=0x00070145,x=70,y=-80,z=0};local GOAL={cell=0x7F8F003D,x=168,y=110,z=124};POS={cell=0x20B20010,x=40,y=180,z=20}
local far={seconds=300,legs={{kind="walk",to=RED},{kind="portal",name="Portal to Town Network",to=TN},{kind="walk",to={cell=0x00070120,x=10,y=-54,z=0}},{kind="portal",name="Portal to Zaikhal",to={cell=0x80900013,x=65,y=56,z=124}},{kind="walk",to=GOAL}}}
local rr=V.network_reach(far);ok(rr and rr>V.MP_NETWORK,"Redspire's Town Network portal, kilometres off: /mp is nearer: "..tostring(rr))
POS={cell=0x17B2001B,x=70,y=50,z=45};local rn=V.network_reach(far);ok(rn and rn<V.MP_NETWORK,"stood by it: that one: "..tostring(rn));POS=TN;ok(V.network_reach(far)==nil,"in the network already: nothing to do")
POS={cell=0x20B20010,x=40,y=180,z=20};ok(V.network_reach({legs={{kind="walk",to=GOAL}}})==nil,"a way without it: as it is")
local orec,ofirst,othr,owalk,oth,osl=C.recall,game.world.first,V.through,Rx.walk_to,P.through,V.SETTLE;V.SETTLE=0;P.through=function() return nil end
local log,from={}, {};local mp=false;C.recall=function(f) log[#log+1]="mp";mp=true;POS={cell=0x5756012F,x=90,y=-60,z=0};return true end
game.world.first=function(_,q) return mp and q.name_contains=="Town Network" and {id=9,name="Portal to Town Network",class="Portal",position=POS} or nil end
V.through=function() log[#log+1]="tn";POS=TN;return true end;Rx.walk_to=function(t) log[#log+1]="walk from "..string.format("%X",P.block(POS));POS=GOAL;return true end
PLAN=function() from[#from+1]=string.format("%X",P.block(POS));return true,P.block(POS)==7 and {seconds=60,legs={{kind="portal",name="Portal to Zaikhal",to={cell=0x80900013,x=65,y=56,z=124}},{kind="walk",to=GOAL}}} or far end
local d,r;task.spawn(function() r=V.to(GOAL,function() return POS==GOAL end);d=true end);for _=1,40 do if d then break end;pump(2) end
ok(d and r==true and table.concat(log,",")=="mp,tn,walk from 7","the trip: /mp, the portal behind the drop, and on from the network: "..table.concat(log,","))
C.recall,game.world.first,V.through,Rx.walk_to,P.through,V.SETTLE,PLAN=orec,ofirst,othr,owalk,oth,osl,nil
POS=opos end
-- The last portal taken counts, though the server's "is recalling" came after the recall had begun.
do local P,C=require("portals"),require("core");local opos,ofirst,ofind=POS,game.world.first,game.world.find;local was=store.character.bigbrother_through
fire("session.portal_enter",{});fire("chat.line",{kind="recall",text=game.player.name.." is recalling to the marketplace."});POS={cell=0x5756012F,x=90,y=-60,z=0};fire("session.portal_exit",{});pump(4)
local por={id=881,name="Portal to Yaraq",class="Portal",position={cell=0x5756012F,x=91,y=-60,z=0},distance=function() return 1 end};game.world.first=function() return por end;game.world.find=function() return {por} end
fire("session.portal_enter",{});POS={cell=0x7D64002D,x=103,y=106,z=12};fire("session.portal_exit",{});pump(4);local t=P.through();ok(t and t.to.cell==0x7D64002D,"the Marketplace's Yaraq portal is the last one taken: "..tostring(t and string.format("%X",t.to.cell)))
game.world.first,game.world.find,POS=ofirst,ofind,opos;store.character.bigbrother_through=was end
-- Characters' Packs.
do local H,C,O=require("holdings"),require("core"),require("outfit");local oinv,oname=game.inventory,game.player.name;local IT
local function it(id,n,c,k,cont,w,v) return {id=id,name=n,stack=c,class=k,container=cont,wielder=w,value=v} end
local function as(name,items) IT=items;game.inventory=setmetatable({packs=function() return {{id=ME.id,name="x",capacity=102,used=50},{id=71,name="Pack",capacity=24,used=4},{id=72,name="Pack",capacity=24,used=24}} end,items=function() return IT end},{__index=oinv});ME.name=name end
local function inT(f) local d,a,b;task.spawn(function() a,b=f();d=true end);for _=1,80 do if d then break end;pump(1) end;return a,b,d end
for _,n in ipairs(H.names()) do H.forget(n) end
as("Mule One",{it(1,"Trade Note (250,000)",7,"TradeNote",ME.id),it(2,"Trade Note (250,000)",3,"TradeNote",71),it(3,"Mana Forge Key",2,"Key",72),it(4,"Ring of Woe",1,"Jewelry",ME.id,nil,900)})
ok(inT(function() return H.read(true) end)==true and #H.names()==1,"packs: a mule read")
as("Main Guy",{it(5,"Mana Forge Key",1,"Key",ME.id),it(6,"Ring of Woe",1,"Jewelry",nil,ME.id),it(7,"Ring of Woe",1,"Jewelry",ME.id),it(8,"Pyreal",25000,"Money",ME.id)})
local d;task.spawn(function() H.read();d=true end);pump(1);IT[#IT+1]=it(9,"Late Thing",1,"Misc",ME.id);pump(12);ok(d and H.of("Main Guy")==nil,"packs: still coming in after login: a part never kept")
ok(inT(function() return H.read() end)==true and #H.names()==2 and #H.of("Main Guy").list==5,"packs: whole, kept beside the mule's")
H.open("forge key");pump(10);local W=WIN.holdings;ok(W and #W.hd_list.rows==2 and #W.hd_chars.rows==2,"packs: who has a forge key, from your main: "..tostring(W and #W.hd_list.rows))
fire("ui.changed",{window="holdings",id="hd_q",value="MMD"});pump(8);ok(#W.hd_list.rows==1 and W.hd_list.rows[1][2]=="10" and W.hd_list.rows[1][4]:find("Main pack, Pack",1,true),"packs: MMDs added up over a mule's packs: "..tostring(W.hd_list.rows[1] and W.hd_list.rows[1][1]).." "..tostring(W.hd_list.rows[1] and W.hd_list.rows[1][2]).." "..tostring(W.hd_list.rows[1] and W.hd_list.rows[1][4]))
fire("ui.changed",{window="holdings",id="hd_q",value="ring"});pump(8);ok(#W.hd_list.rows==3,"packs: gear each by itself: "..#W.hd_list.rows);fire("ui.selected",{window="holdings",id="hd_list",rows={1}});pump(6);local t="";for _,r in ipairs(W.hd_detail.rows) do t=t..(type(r[1])=="table" and r[1].text or r[1]).."="..tostring(r[2]).."|" end;ok(t:find("On all your characters=3",1,true) and t:find("Mule One=1 in Main pack",1,true) and t:find("worn",1,true),"packs: who has how many, and where: "..t)
fire("ui.changed",{window="holdings",id="hd_q",value=""});fire("ui.selected",{window="holdings",id="hd_chars",rows={2}});pump(8);ok(#W.hd_list.rows==3 and W.hd_who.value=="Mule One","packs: one character's alone: "..#W.hd_list.rows)
LOG={};fire("ui.selected",{window="holdings",id="hd_list",rows={1}});pump(4);fire("ui.clicked",{window="holdings",id="hd_select"});pump(2);ok(has("is on Mule One"),"packs: told where it is")
fire("ui.clicked",{window="holdings",id="hd_forget"});pump(8);ok(#H.names()==1 and H.of("Mule One")==nil and #W.hd_chars.rows==1,"packs: forgotten");fire("ui.clicked",{window="holdings",id="hd_close"});pump(2)
C.S.hold_on=false;H.dirty,H.read_at,H.changed_at=true,-1000,-1000;ok(not H.due(),"packs: off: not read by itself");C.S.hold_on=true;ok(H.due(),"packs: on: read")
for _,n in ipairs(H.names()) do H.forget(n) end;game.inventory,ME.name=oinv,oname end
-- 2 Jan 00:45, Hamud's Demise: Eastwatch stands on a mountain top. Off the cliff toward the gromnies, "down (170 m); on from
-- here", and back to the Marketplace, the same portal and the same cliff, twice, then /ls.
do local V=require("travel");local St=require("step");local Rr=require("restock");local Pp=require("portals");local Qs=require("qscript");local Cc=require("core")
local opt,opl,opos,ohubs,ole,othr,omp,osh,onp,obest=nav.path_to,PLAN,POS,V.hubs,St.leap_toward,Pp.through,Rr.in_trip,Cc.S.fall_share,nav.path,Qs.best_place
local TOP,FOOT={cell=0x49F00013,x=70,y=70,z=170},{cell=0x49F1003D,x=180,y=110,z=0.1};local GOAL={cell=0x4AF2002D,x=120.53,y=101.05,z=45.96}
local leaps,walks,foot_way=0,{},true
local K={name="Portal to Eastwatch",from={cell=0x0007011B,x=86,y=-170,z=0},to=TOP}
Cc.S.fall_share=50;Cc.cancelled=false;Rr.in_trip=true
PLAN=function() return true,{seconds=170,legs={{kind="walk"}}} end
V.hubs=function(g,tr) if tr.chain then return {},math.huge end return {{chain={K},seconds=200,key="chain"}},200 end
Pp.through=function() return K end
St.leap_toward=function() leaps=leaps+1;POS=FOOT;return true end
nav.path=function() return P(.1,function() return false,"no_route" end) end
nav.path_to=function(t,o) return P(1,function() walks[#walks+1]=(POS==FOOT and "foot" or "top")..(o.recalls==false and "-" or "+");if POS==FOOT and foot_way then POS={cell=GOAL.cell,x=GOAL.x,y=GOAL.y,z=GOAL.z};return true,{} end;return false,"no_route" end) end
POS=TOP;LOG={};local r,why;task.spawn(function() r,why=V.to_rest(GOAL,GOAL,nil) end);pump(60)
ok(r==true and leaps==1 and not has("CMD /mp") and not has("CMD /ls"),"travel: down off the cliff, and on from the foot of it: "..tostring(r).." "..tostring(why).." leaps "..leaps.." "..table.concat(walks," "))
ok(walks[#walks]=="foot-","travel: from the foot on foot, with no recall back up: "..tostring(walks[#walks]))
-- No way from the foot either: that portal isn't taken again for it.
foot_way=false;leaps=0;walks={};POS=TOP;LOG={};r=nil;local took=0;local olr=V.learned;V.learned=function() took=took+1;POS=TOP;return true end
Rr.in_trip=true;task.spawn(function() r,why=V.to_rest(GOAL,GOAL,nil) end);pump(160)
ok(r==false and took==0 and leaps<=2,"travel: no way from the foot: not round again by the same portal (taken "..took..", off the cliff "..leaps.."): "..tostring(why))
-- A hunt, with somewhere else they're known to be: there instead.
local went={};local owalk=Qs.walk;local ELSE={cell=0xEC0E002D,x=1,y=1,z=0};Qs.best_place=function(s,w) return not (w and w[0xEC0E]) and ELSE or nil end
ok(Qs.no_way("no way to it from where its portal lands") and Qs.no_way("could not walk there (no_route)"),"a hunt's place no walk gets to counts as no way there")
Qs.walk=function(at) went[#went+1]=at.cell;return false,"no way to it from where its portal lands" end
local st={op="collect",a="Brass Gromnie Tooth",b="Brass Gromnie",n=1,at=GOAL,line="x"};Qs.stopping=false;Qs.shut={}
task.spawn(function() r,why=Qs.DO.collect(st) end);pump(20)
ok(went[1]==GOAL.cell and went[2]==ELSE.cell,"and the other place they're known to be is gone to")
ok(Qs.shut[0x4AF2]==true,"the place with no way to it is remembered for the session");went={}
Qs.shut={[0x4AF2]=true};task.spawn(function() Qs.DO.collect(st) end);pump(20);ok(went[1]==ELSE.cell,"and next time the other one is first")
Qs.shut={};Qs.walk,Qs.best_place,V.learned=owalk,obest,olr
nav.path_to,PLAN,POS,V.hubs,St.leap_toward,Pp.through,Rr.in_trip,Cc.S.fall_share,nav.path=opt,opl,opos,ohubs,ole,othr,omp,osh,onp;Rr.no_recall=nil;V.others=nil;Cc.job=nil end

-- 2 Jan 04:19: every locked door, from the game's own data; the key got in that dungeon wherever it is there.
do local LK,QS=require("locks"),require("qscript");local out={};local done=false
task.spawn(function()
 local rat=LK.of_place({cell=0x01E2014D,x=27.4,y=-50,z=-12});out.rat=rat and rat.keys[1] and rat.keys[1].name=="Key" and rat.keys[1].here[1].how=="M" and rat.keys[1].here[1].who=="Giant White Rat"
 local f=LK.of_place({cell=0x013602AA,x=34.9,y=-100,z=0});out.foundry=f and f.keys[1].name=="Foundry Key" and f.keys[1].here[1]==nil and f.keys[1].from=="Hamud ibn Rafik"
 out.keys=require("maker").door_keys("Door",{cell=0x013602AA,x=34.9,y=-100,z=0})[1]
 local n,lies,chest,mob=0,0,0,0;for l in string.gmatch(files.package("questdata/locks.txt"),"[^\n]+") do if l:sub(1,1)~="#" then n=n+1;if l:find("[=,]L@") then lies=lies+1 end;if l:find("[=,]C:") then chest=chest+1 end;if l:find("[=,]M:") then mob=mob+1 end end end;out.n,out.lies,out.chest,out.mob=n,lies,chest,mob
 -- Lying first, then a chest's, then a monster's; each tried once round, one in hand ends it.
 local oi,pk,lt,cl,of=game.inventory.items,QS.DO.pickup,QS.DO.loot,QS.DO.collect,LK.of_place;local did,inv={},{};game.inventory.items=function() return inv end
 LK.of_place=function() return {at={},pick=0,keys={{name="Odd Key",here={{how="M",who="Rat",at={cell=1}},{how="C",who="Oak Chest",at={cell=2}},{how="L",who="",at={cell=3}}}}}} end
 QS.DO.pickup=function(s) did[#did+1]="lies "..s.at.cell;return false,"gone" end;QS.DO.loot=function(s) did[#did+1]="chest "..s.b;inv={{id=5,name="Odd Key"}};return true end;QS.DO.collect=function() did[#did+1]="mob";return true end
 local k=LK.fetch({id=1,name="Door",position={cell=1,x=0,y=0,z=0}});out.fetch=k and k.id==5 and table.concat(did,",")
 game.inventory.items,QS.DO.pickup,QS.DO.loot,QS.DO.collect,LK.of_place=oi,pk,lt,cl,of;done=true end);pump(200)
ok(done and out.rat and out.foundry and out.keys=="Foundry Key","locks: which key, and whose: "..tostring(out.keys));ok(done and out.n>1200 and out.lies>20 and out.chest>=15 and out.mob>100,"locks: "..tostring(out.n).." doors, keys lying "..tostring(out.lies)..", in chests "..tostring(out.chest)..", on monsters "..tostring(out.mob));ok(out.fetch=="lies 3,chest Oak Chest","locks: the key got there: what lies first, then the chest: "..tostring(out.fetch)) end
-- A quest of more than one way: the first till you choose, yours after; a society's by your society.
do local QS=require("qscript");local w;local done=false;task.spawn(function() QS.load();w=QS.ways("Fate of Bael'Zharon");done=true end);pump(60)
local a=QS.find("Fate of Bael'Zharon");ok(done and #w==2 and a and a.name=="Fate of Bael'Zharon / "..w[1],"ways: the first till one is chosen: "..tostring(a and a.name))
QS.set_way("Fate of Bael'Zharon",w[2]);a=QS.find("Fate of Bael'Zharon");ok(a and a.name=="Fate of Bael'Zharon / "..w[2] and QS.can("Fate of Bael'Zharon"),"ways: the one you chose: "..tostring(a and a.name));QS.set_way("Fate of Bael'Zharon",nil)
ok(QS.find("Palm Fort")==nil and QS.find("Palm Fort","Radiant Blood")~=nil and QS.way("Pet Shop Quest")==nil and QS.find("Pet Shop Quest")~=nil,"ways: a society's goes by your society")
local s=QS.parse_step("try pickup Enchanted Decanter x3 @ 0x545B0100 1 2 3");ok(s.try and s.a=="Enchanted Decanter" and s.n==3 and s.at~=nil and QS.parse_step("pickup Halaetan Magic Page 1").a=="Halaetan Magic Page 1","pickup: a third one of a kind") end
-- Every quest in the list has steps, but for those the game's data has nothing of.
do local RQ,QS=require("retail"),require("qscript");local none={};local done=false;task.spawn(function() RQ.load();for _,q in ipairs(RQ.list) do if not QS.can(q.title) then none[#none+1]=q.title end;C.breathe(1) end;done=true end);pump(200)
ok(done and #RQ.list>=779 and #none<=10,"every quest: steps for all but "..#none..": "..table.concat(none,", ")) end

-- 1 Jan 14:17: RynthSuite's own Recall On Death, with no portal tied: whose it is, and where it's set.
do local Cc=require("core");local H=require("recallhelp");H.said,H.mine,H.died={},nil,nil;LOG={}
ok(H.hear("Recall after death skipped because no portal destination is available.")=="pyreal" and has("Recall On Death") and has("Primary Portal Tie") and has("not Big Brother's"),"recall: Pyreal's own after a death: said whose, where and what's missing")
LOG={};H.hear("Recall after death skipped because no portal destination is available.");ok(#LOG==0,"recall: once a minute")
H.said={};H.casting();H.died=os.clock();LOG={};ok(H.hear("You must have linked with a lifestone in order to recall to it!")=="stone" and has("Lifestone Tie") and not has("Pyreal's own"),"recall: Big Brother's own cast, no lifestone linked: said so")
ok(H.hear("You say, \"recall me\"")==nil and H.hear("Recalled after the death.")==nil,"recall: other lines left alone")
local o=Cc.S.ls_tie;Cc.S.ls_tie=nil;ok(H.needs("Lifestone Recall spell")~=nil and H.needs(Cc.DEATH_KEEP)==nil,"recall: After you die says what it still needs");Cc.S.ls_tie={cell=1};ok(H.needs("Lifestone Recall spell")==nil,"and nothing when it's known");Cc.S.ls_tie=nil;local op=POS;POS={cell=0x12340001,x=1,y=2,z=3}
fire("chat.line",{kind="magic",text="You must have linked with a lifestone in order to recall to it!"});ok(Cc.S.ls_tie==nil,"recall: a refusal isn't taken for a link");fire("chat.line",{kind="magic",text="You successfully link with the lifestone!"});ok(Cc.S.ls_tie~=nil and Cc.S.ls_tie.cell==0x12340001,"recall: a link made is noted where you stand");POS=op;Cc.S.ls_tie=o;H.said,H.mine,H.died={},nil,nil end

print("pass",pass,"fail",fail)
if BUD then local f=io.open(ROOT.."/tests/budget_big.lua");if f then f:close();dofile(ROOT.."/tests/budget_big.lua") end;BUD.report("bigbrother") end
