local dir=arg[1];local up=arg[2]
local function slurp(p) local f=io.open(p,"rb");if not f then return nil end;local s=f:read("a");f:close();return s end
local now,c0=1000,1000;local q,errs={},{}
local rd=os.date;os.clock=function()return now-c0 end;os.time=function()return math.floor(1796760000+now)end;os.date=function(f)return rd(f,os.time())end
local function sched(co,at) q[#q+1]={co=co,at=at} end
local function res(co,...) local ok,e=coroutine.resume(co,...);if not ok then errs[#errs+1]=debug.traceback(co,tostring(e)) end end
task={sleep=function(ms) assert(coroutine.isyieldable(),"sleep outside task");sched(coroutine.running(),now+math.max(16,ms)/1000);coroutine.yield() end,
 spawn=function(f,...) res(coroutine.create(f),...) end,after=function(ms,f) sched(coroutine.create(f),now+ms/1000) end,every=function()end}
function pump(s) local stop=now+s;while true do local b;for i,e in ipairs(q) do if not b or e.at<q[b].at then b=i end end
 if not b or q[b].at>stop then now=stop;return end;local e=table.remove(q,b);now=math.max(now,e.at);res(e.co) end end
local function P(dt,f) local p={state="pending"};task.after(dt*1000,function() local ok,v=f();p.state=ok and "completed" or "failed";p.value,p.reason=v,v;if p.co then local c=p.co;p.co=nil;res(c) end end);return p end
function pawait(p) if p.state=="pending" then p.co=coroutine.running();coroutine.yield() end;return p.state=="completed",p.value end
function await(p) local ok,v=pawait(p);if not ok then error(v) end;return v end
H={};function on(n,f) H[n]=H[n] or {};table.insert(H[n],f) end
function fire(n,e) for _,f in ipairs(H[n] or {}) do local co=coroutine.create(f);res(co,e or {}) end end
LOG={};local function L(s) LOG[#LOG+1]=s end
function has(s) for _,l in ipairs(LOG) do if l:find(s,1,true) then return true end end end
function idx(s) for i,l in ipairs(LOG) do if l:find(s,1,true) then return i end end return 0 end
function cnt(s) local n=0 for _,l in ipairs(LOG) do if l:find(s,1,true) then n=n+1 end end return n end
-- tank
TANK={here=true,running=true,paused=false,bb=true}
services={call=function(_,n,a) return P(.03,function() if not TANK.here then return false,"no_plugin" end
 if n=="running" then return true,TANK.running end
 if n=="bb_setup" and TANK.bb then L("SETUP "..a.profile.." "..table.concat(a.debuffs,",").." "..tostring(a.pets));return true,{"x"} end
 if not TANK.bb then return false,"no_service" end
 if n=="bb_state" then return true,{running=TANK.running,paused=TANK.paused,state="Fighting"} end
 if n=="bb_pause" then local d=TANK.running and not TANK.paused;if d then TANK.paused=true;L("TANK pause") end;return true,d end
 if n=="bb_resume" then TANK.paused=false;L("TANK resume");return true,true end end) end,offer=function()end}
-- world
INV={};VENDOR_OPEN=false;AT="hunt";ME={id=1,name="Mad",level=220,health={current=100,max=100},mana={current=100,max=100},stamina={current=100,max=100},combat_mode=1,xp={total=1000,to_level=1000000,unassigned=5}}
W={};MONSTER=false;BROKE=0;MPFAIL=0;NAVFAIL=nil
local om={distance=function(s) return s._d or 2 end}
local function O(t) return setmetatable(t,{__index=om}) end
game={player=setmetatable({},{__index=function(_,k) if k=="position" then return {cell=AT=="hunt" and 77 or 5,x=1,y=2,z=3} end;return ME[k] end}),
 world={get=function(_,id) for _,o in ipairs(W) do if o.id==id then return o end end end,first=function(_,f) if f.monster then return MONSTER and O{id=9} or nil end;for _,o in ipairs(W) do if (not f.name or o.name==f.name) and (not f.class or o.class==f.class) and (not f.name_contains or o.name:find(f.name_contains,1,true)) and (not o.at or o.at==AT) then return o end end end},
 selection=function() return SEL end,inventory={items=function() local o={} for n,c in pairs(INV) do o[#o+1]={name=n,stack=c} end return o end}}
W[1]=O{id=50,name="Master Raiden Stormcaller",class="Vendor",at="mp",_d=30};W[2]=O{id=60,name="Pal",class="Player",_d=5}
chat={print=function(t) L("SAY "..t) end,command=function(l) L("CMD "..l)
 if l=="/mp" then if MPFAIL>0 then MPFAIL=MPFAIL-1 else task.after(5000,function() AT="mp";fire("session.portal_exit") end) end
 elseif l=="/ls" then task.after(5000,function() AT="ls";fire("session.portal_exit") end)
 elseif l=="/autobank" then BM=not BM;task.after(300,function() fire("chat.line",{text="Vendor Bank Mode is now "..(BM and "ENABLED" or "DISABLED"),kind="system"}) end)
 elseif l=="/fship list" then task.after(500,function() fire("chat.line",{text=" - Caulcano (Leader: Bad Magik) [5/9]",kind="system"});fire("chat.line",{text=" - Caulcano Two (Leader: X) [9/9]",kind="system"}) end)
 elseif l=="/tell Bad Magik, xp" and JOIN then task.after(2000,function() ME.fellowship={name="Caulcano",members={{name="Pal"}}} end)
 elseif l:find("/b w p") then BROKE=0
 elseif l=="/bank balance" then task.after(500,function() fire("chat.line",{text="[Bank] Pyreals: 1,234,567",kind="system"}) end) end end}
nav={stop=function() L("NAV stop") end,path_to=function(t) return P(3,function() L("NAV to "..tostring(type(t)=="table" and t.cell or t));if NAVFAIL then return false,NAVFAIL end;if type(t)=="table" and t.cell==77 then AT="hunt" end;if t==50 then W[1]._d=2 end;return true,{} end) end}
act={use=function(id) return P(.5,function() L("USE "..id);if id==50 and AT=="mp" then VENDOR_OPEN=true end;return true end) end}
vendor={info=function() return VENDOR_OPEN and {id=50,stock={{id=500,name="Prismatic Taper",price=10},{id=501,name="Platinum Scarab",price=100},{id=502,name="Mana Scarab",price=50},{id=503,name="Massive Mana Charge",price=1000}}} or nil end,close=function() VENDOR_OPEN=false end,
 buy=function(o) return P(.5,function() L("BUY "..#o);if BROKE>0 then return false,"refused (0x1)" end;local nm={[500]="Prismatic Taper",[501]="Platinum Scarab",[502]="Mana Scarab",[503]="Massive Mana Charge"};for _,x in ipairs(o) do INV[nm[x.id]]=(INV[nm[x.id]] or 0)+x.count end;return true end) end}
CASTFAIL={};magic={known=function(a,b) local all={};for i,n in ipairs{"Calming Gaze","Adja's Boon","Harlune's Boon","Hieromancer's Boon","Celcynd's Boon","Void Magic Mastery Other VII","Meditative Trance","Corrosion VII","Incantation of Corruption"} do all[i]={id=i,name=n} end;local o={};for i=a,math.min(#all,a+b-1) do o[#o+1]=all[i] end;return o end,
 cast=function(id,t) return P(.4,function() local f=table.remove(CASTFAIL,1);if f and f~="" then L("FAIL "..f);return false,f end;L("CAST "..id.." on "..tostring(t));if id==7 then ME.mana.current=90 end;return true end) end}
combat={fighting=function() return ME.combat_mode~=1 end,set_mode=function(m) return P(.1,function() ME.combat_mode=1;L("MODE "..m);return true end) end}
session={info=function() return {phase="in_world",portal_space=false} end,logout=function() return P(.1,function() L("LOGOUT");return true end) end}
store={character={}};files={data=function(p) return p=="buffbuddy-settings.cfg" and slurp(up.."/3cef3bdc-buffbuddy-settings.cfg") or nil end}
commands={add=function(n,h,f) CMD=function(s) local w={};for x in s:gmatch("%S+") do w[#w+1]=x end;f(s,w) end end}
-- ui: the documented kinds and properties, checked
local ok_p={window="title width height",group="title",row="",tabs="selected",separator="",label="text color width",button="text enabled width",toggle="text value enabled",list="columns rows selected height width",number="text value min max step enabled",choice="text options value enabled",input="text value placeholder enabled width"}
local nodes={}
ui=setmetatable({},{__index=function(_,k) assert(ok_p[k],"no ui."..k);return function(t) assert(type(t)=="table") 
 for p,v in pairs(t) do if type(p)=="string" then assert(p=="id" or p=="grow" or (" "..ok_p[k].." "):find(" "..p.." ",1,true),k.." has no "..p) else assert(type(v)=="table" and v._k,"child of "..k) end end
 if k=="choice" then local f;for _,o in ipairs(t.options) do f=f or o==t.value end;assert(f,"choice value "..tostring(t.value)) end
 if k=="tabs" then for _,g in ipairs(t) do assert(g._k=="group") end end
 t._k=k
 if k=="window" then local ids={};local function walk(n) if n.id then assert(not ids[n.id],"dup id "..n.id);ids[n.id]=n end;for _,c in ipairs(n) do walk(c) end end;walk(t);t.ids=ids
  return setmetatable({},{__index={get=function(_,id) return assert(ids[id],"no node "..id) end,show=function() L("SHOW "..t.id) end,close=function()end},__tostring=function()return"w"end}) end
 return t end end})
local mods={["dereth.combat"]={ready_magic=function() ME.combat_mode=8;return true,nil end,take_up=function() return true end}}
function require(n) if not mods[n] then mods[n]=assert(loadfile(dir.."/"..n..".lua"))() end;return mods[n] end
assert(loadfile(dir.."/main.lua"))()
local pass,fail=0,0;local function ok(c,n) if c then pass=pass+1 else fail=fail+1;print("FAIL",n);for _,l in ipairs(LOG) do print("   ",l) end end end
local C=require("core");local R=require("restock");local B=require("buffs");local F=require("fellow");local Pg=require("progress")
INV={["Prismatic Taper"]=2000,["Platinum Scarab"]=200,["Mana Scarab"]=200,["Massive Mana Charge"]=10}
INV["Elite K'nath Essence (200)"]=1;JOIN=true;pump(20);ok(has("SETUP LootSnobV4-Pyreal041.utl corrosion,corruption true") and C.S.tank_set_up,"tank set up")
-- settings import
ok(C.loaded and has("settings were brought over"),"import");ok(C.S.death=="marketplace" and C.S.fellow_keyword=="Caulcano" and C.S.fellow_auto and C.S.return_by=="lifestone","import values")
ok(C.S.items.taper.low==301 and C.S.items.taper.target==1001 and C.S.items.mana.on and C.S.items.charge.on and not C.S.items.lead.on,"import items");ok(#C.S.buffs.magic==5 and C.S.buff_profile=="magic" and not C.S.buff_answer,"import buffs")
pump(60);ok(has("CMD /tell Bad Magik, xp") and ME.fellowship and F.status=="In Caulcano","fellowship");ok(not has("X, xp"),"full one skipped")
pump(100);ok(cnt("CMD /b d")>=1,"auto deposit");ok(not has("CMD /mp"),"no needless trip")
-- restock
LOG={};INV["Prismatic Taper"]=300;INV["Massive Mana Charge"]=5;pump(90)
ok(has("TANK pause") and idx("TANK pause")<idx("CMD /mp") and idx("CMD /mp")<idx("BUY") and idx("BUY")<idx("CMD /ls") and idx("CMD /ls")<idx("NAV to 77") and idx("NAV to 77")<idx("TANK resume"),"trip order");ok(INV["Prismatic Taper"]==1001 and INV["Massive Mana Charge"]==10,"amounts");ok(not VENDOR_OPEN and BM==true,"bank mode on")
LOG={};pump(300);ok(not has("CMD /mp"),"no repeat")
LOG={};INV["Prismatic Taper"]=0;BROKE=1;W[1]._d=30;CMD("restock");pump(90);ok(has("CMD /b w p 10010") and INV["Prismatic Taper"]==1001 and has("TANK resume"),"withdraw and retry");ok(BM==true,"autobank left on")
LOG={};INV["Prismatic Taper"]=0;MPFAIL=2;CMD("restock");pump(200);ok(has("did not go through") and has("NAV to 77") and has("TANK resume") and not has("BUY"),"mp fails")
LOG={};MPFAIL=0;NAVFAIL="no_path";CMD("restock");pump(200);ok(not has("TANK resume") and has("left paused"),"return fails leaves tank paused");NAVFAIL=nil;TANK.paused=false
LOG={};INV["Prismatic Taper"]=0;AT="hunt";CMD("restock");pump(8);CMD("cancel");pump(60);ok(has("NAV stop") and not has("BUY") and not has("TANK resume") and C.job==nil,"cancel");TANK.paused=false
LOG={};TANK.running=false;INV["Prismatic Taper"]=0;pump(700);ok(not has("CMD /mp") and not has("CMD /b d"),"nothing automatic when Tank stopped")
LOG={};TANK.running=true;TANK.bb=false;AT="hunt";CMD("restock");pump(30);ok(has("can't be paused") and not has("CMD /mp"),"stock tank refused")
LOG={};TANK.here=false;CMD("restock");pump(90);ok(has("BUY") and not has("TANK"),"no tank at all still works");TANK.here=true;TANK.bb=true;TANK.paused=false
-- two failures disarm
INV["Prismatic Taper"]=0;MPFAIL=99;AT="hunt";R.reset();LOG={};pump(9000);ok(cnt("Restock: starting")==2 and has("automatic trips are off"),"disarms after two");MPFAIL=0;INV["Prismatic Taper"]=2000;TANK.paused=false;AT="hunt";R.reset()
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
LOG={};fire("character.death",{deaths=1});pump(30);ok(has("TANK pause") and has("CMD /mp") and not has("TANK resume"),"death mp");TANK.paused=false
LOG={};C.S.death="logout";fire("character.death");pump(30);ok(has("LOGOUT"),"death logout");TANK.paused=false;LOG={};C.S.death="off";fire("character.death");pump(10);ok(not has("TANK") and not has("/mp"),"death off")
LOG={};C.S.death="lifestone";AT="hunt";INV["Prismatic Taper"]=0;CMD("restock");pump(12);fire("character.death");pump(60);ok(has("CMD /ls") and not has("TANK resume"),"death mid-trip");INV["Prismatic Taper"]=2000;TANK.paused=false
-- progress, moved, ui
LOG={};fire("ui.clicked",{id="prog_bank"});pump(10);ok(Pg.values.Pyreals=="1,234,567" and #Pg.lines>=1,"bank figures")
ME.xp={total=1000+5000000,to_level=1000000};pump(60);ok(Pg.xp.rate>0 and Pg.time(Pg.xp.seconds)~="?","xp")
for _,w in ipairs{"hunt start","loot","now","full","profile void"} do LOG={};CMD(w);ok(has("moved to Tank"),"moved "..w) end
LOG={};CMD("");CMD("xp");ok(has("SHOW main") and has("SHOW xp"),"windows");CMD("status");CMD("help")
fire("ui.changed",{id="item_low_taper",value=111});fire("ui.changed",{id="death",value="off"});fire("ui.changed",{id="new_spell",value="adja's boon"});fire("ui.clicked",{id="spell_add"});fire("ui.selected",{id="buff_spells",rows={1}});fire("ui.clicked",{id="spell_remove"})
ok(store.character.bigbrother.items.taper.low==111 and C.S.death=="off","settings saved")
fire("session.logout");fire("session.login");LOG={};pump(90);ok(not has("SETUP"),"set up once");ok(C.loaded and C.S.items.taper.low==111,"reload keeps")
for _,e in ipairs(errs) do print(e);fail=fail+1 end
print("pass",pass,"fail",fail)
