local now=100;os.clock=function() return now end
local V={BBSlap=true,EnableCombat=true,EnableLooting=true,EnableNav=true};local S={get=function(k) return V[k] end,share=function() return .5 end}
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
-- BigBrother's Bitch Slap Mode: a monster that attacks from beyond the fighting range (an archer, a mage) is
-- run at until it is in range and killed, and then the character runs back to where it stood.

-- Meters: how far off one is gone after, how far from where it stood the character goes, what at hand is fought
-- first, and how near back is back. And how long one is gone after, in seconds.
E.SLAP = { far = 100, leash = 110, hand = 5, back = 3, seconds = 90 }

-- Who attacked, by a line of the game's own combat text; or nil.
function E.slap_name(text)
	local s = string.gsub(tostring(text or ""), "%s+$", "")
	while true do
		local rest = string.match(s, "^Critical hit!%s+(.*)$") or string.match(s, "^Overpower!%s+(.*)$") or string.match(s, "^Sneak Attack!%s+(.*)$")
			or string.match(s, "^Reckless!%s+(.*)$")
		if rest == nil then
			break
		end
		s = rest
	end
	return string.match(s, "^You evaded (.-)!") or string.match(s, "^You resist the spell cast by (.-)[%.!]*$")
		or string.match(s, "^(.-) %a+ your .- for [%d,]+ points? of ") or string.match(s, "^(.-) %a+ you for [%d,]+ points? ")
end

function E.slap_heard(text, kind)
	if not S.get("BBSlap") or (kind ~= "combat_enemy" and kind ~= "magic" and kind ~= "combat") or not E.running or E.paused or E.buff_only
		or not S.get("EnableCombat") or E.slap ~= nil or os.clock() - (E.slap_at or -100) < 0.5 or in_portal_space() then
		return
	end
	local name = E.slap_name(text)
	if name == nil or name == "" then
		return
	end
	E.slap_at = os.clock()
	local range, best, best_d = engage_distance(), nil, nil
	for _, o in __acx.ipairs(__acx.find({ monster = true, within = E.SLAP.far })) do
		local d = o:distance()
		if d ~= nil and o.name == name and not is_ignored(o.id) and not ghosts[o.id] and dead_ids[o.id] == nil
			and (monsters.match(o, E.meta_state).priority or 1) >= 0 then
			if d <= range then
				-- One of that name is in range: it did it, or is fought first.
				return
			elseif best_d == nil or d < best_d then
				best, best_d = o, d
			end
		end
	end
	if best ~= nil then
		local p = game.player.position
		E.slap = { id = best.id, name = name, at = os.clock() }
		E.slap_home = E.slap_home or (p ~= nil and { place = { cell = p.cell, x = p.x, y = p.y, z = p.z }, tries = 0 }) or nil
		E.note("%s hit from %.0f m away: going after it", name, best_d)
	end
end

-- What stops a run at one, or back: being hurt, or something at hand.
function E.slap_stop()
	local h = share("health")
	if not E.running or E.paused or (h ~= nil and h < S.share("Recharge-Norm-HitP") and can_heal()) then
		return true
	end
	local near = E.choose_target(E.SLAP.hand)
	return near ~= nil and (E.slap == nil or near.id ~= E.slap.id)
end

-- One step of it. Answers whether there was one.
function E.slap_step()
	local home = E.slap_home
	if home == nil then
		return false
	elseif not S.get("BBSlap") or not S.get("EnableCombat") or not E.can("combat") or not E.can("nav") or E.follow_first("BBFight") then
		E.slap, E.slap_home = nil, nil
		return false
	end
	local near = E.choose_target(E.SLAP.hand)
	if near ~= nil and (E.slap == nil or near.id ~= E.slap.id) then
		fight_step(near)
		return true
	end
	local away = E.acx_gap(home.place, game.player.position)
	if E.slap ~= nil then
		local o = game.world:get(E.slap.id)
		local d = o ~= nil and o:distance() or nil
		if d == nil or is_ignored(E.slap.id) or ghosts[E.slap.id] or dead_ids[E.slap.id] ~= nil or d > E.SLAP.far + 20
			or os.clock() - E.slap.at > E.SLAP.seconds or (away or 0) > E.SLAP.leash then
			E.slap, home.since = nil, os.clock()
			E.target = nil
		else
			fight_step(o)
			return true
		end
	end
	-- Done with it. Someone being followed is gone back to as ever.
	local follow = E.route ~= nil and E.route.kind == "follow" and S.get("EnableNav")
	if follow or away == nil or away <= E.SLAP.back or away > 250 or home.tries >= 5 then
		E.slap_home = nil
		return false
	end
	-- What it left first, a moment for it to appear.
	if S.get("EnableLooting") and E.profile ~= nil and not pack_full() and E.can("loot") then
		local corpse = next_corpse()
		local d = corpse ~= nil and corpse:distance() or nil
		if d ~= nil and d <= 10 then
			loot_step(corpse)
			return true
		elseif os.clock() - (home.since or 0) < 2 then
			__acx.sleep(250)
			return true
		end
	end
	set_state("Running back")
	local ok, why = route_walk(home.place, function()
		return (E.acx_gap(home.place, game.player.position) or 0) <= E.SLAP.back
	end, E.slap_stop)
	if not ok and why ~= "stopped" then
		home.tries = home.tries + 1
		__acx.sleep(500)
	end
	return true
end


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
