local now=0;os.clock=function() return now end
local V={EnableLooting=true,OnFullPack="marketplace"};local S={get=function(k) return V[k] end}
local FREE,MON,SIDE=0,true,3;local did={}
local pack={stack_step=function() return nil end,cram_step=function() if SIDE>0 then SIDE=SIDE-1;FREE=FREE+1;return "crammed X into a side pack" end end}
local function pack_full() return FREE<2 end;local function monster_near() return MON end;local function set_state(s) did[#did+1]=s end;local function give_in(w) did[#did+1]="give in "..w end
E={profile={},logk=function() end,stop=function(w) did[#did+1]="stop "..w end,vendor_trip=function() end}
local function tick()
	local full = pack_full()
	if not full then
		E.full_trip_done, E.full_since = false, nil
	end
	-- (BigBrother: room made first, the main pack's items moved into the side packs; then nothing is done in the
	-- middle of a fight, which is how a stop got the character killed.)
	if full and S.get("EnableLooting") and E.profile ~= nil and S.get("OnFullPack") ~= "keep" and E.trip == nil then
		local line = pack.stack_step() or pack.cram_step()
		if line ~= nil and not string.find(line, ": ", 1, true) then
			set_state("Making room")
			E.logk("Misc", "%s", line)
			return
		end
		E.full_since = E.full_since or os.clock()
		if os.clock() - E.full_since < 60 and monster_near() then
			full = false
		end
	end
	if S.get("EnableLooting") and E.profile ~= nil and full and S.get("OnFullPack") ~= "keep" and E.trip == nil then
		if S.get("OnFullPack") == "vendor" and not E.full_trip_done then
			local line = E.vendor_trip("the pack is full")
			if E.trip == nil then
				give_in("the pack is full, and " .. line)
				return
			end
			E.trip.full = true
		elseif S.get("OnFullPack") == "marketplace" or S.get("OnFullPack") == "marketplace, log out" then
			-- BigBrother takes it from here.
			E.stop(S.get("OnFullPack") == "marketplace" and "the pack is full: to the Marketplace" or "the pack is full: to the Marketplace to log out")
			return
		else
			give_in(E.full_trip_done and "the pack is still full after the vendor" or "the pack is full")
			return
		end
	end
	did[#did+1]="hunt"
end
tick();tick();assert(did[1]=="Making room" and FREE==2,table.concat(did,","));did={};tick();assert(did[1]=="hunt");FREE=0;SIDE=0;did={};tick();assert(did[1]=="hunt","fights on while monsters are near");now=30;tick();assert(did[2]=="hunt");MON=false;did={};tick();assert(did[1]=="stop the pack is full: to the Marketplace",did[1])
MON=true;E.full_since=nil;now=100;tick();now=161;did={};tick();assert(did[1]:find("^stop"),"not for ever");V.OnFullPack="stop";E.full_since=nil;MON=false;did={};tick();assert(did[1]=="give in the pack is full");V.OnFullPack="keep";did={};tick();assert(did[1]=="hunt");print("full ok")
