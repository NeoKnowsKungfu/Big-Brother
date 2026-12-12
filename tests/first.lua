local V={EnableNav=true,EnableLooting=true,EnableCombat=true,LootPriorityBoost=false,NavPriorityBoost=true,BBFight=8,BBLoot=5,BBFollow=2}
local D,FAR,NEAR,CORPSE,did=20,false,false,false
local S={get=function(k) return V[k] end,metres=function() return 1.5 end}
E={route={kind="follow"},can=function() return true end,profile={},follow_target=function() return {distance=function() return D end} end,choose_target=function(r) return (NEAR or (FAR and not r)) and {} or nil end}
local pack={waiting=function() return {} end};local pets={step=function() return false end}
local function ask_corpses() end;local function pack_full() return false end;local function next_corpse() return CORPSE and {} or nil end;local function loot_step() did="loot" end;local function fight_step() did="fight" end;local function nav_step() did="follow" end;local function attack_distance() return 8 end;local function salvage_step() return false end;local damage_of
-- (BigBrother: whether the character it follows is getting away. A rest waits for that.)
function E.left_behind()
	local r = E.route
	if r == nil or r.kind ~= "follow" or not S.get("EnableNav") or not E.can("nav") then
		return false
	end
	local reach = (E.follow_reach or math.max(S.metres("NavCloseStopRange"), 2)) + 3
	local o = E.follow_target(r)
	local d
	if o ~= nil then
		d = o:distance()
	else
		local heard = E.heard_place ~= nil and E.heard_place(r.target) or nil
		d = heard and E.metres_to(heard)
	end
	return d ~= nil and d > reach
end

-- (BigBrother: whether going after the character followed, who is getting away, comes before `what`.)
function E.follow_first(what)
	return S.get("BBFollow") > S.get(what) and E.left_behind()
end

local function tick()
	ask_corpses()
	-- What the loot profile's Salvage rules took is salvaged before the next corpse is looted, as
	-- VTank does.
	local salvage_due = S.get("EnableLooting") and #pack.waiting() > 0 and E.can("craft")
	if salvage_due and S.get("LootPriorityBoost") and salvage_step() then
		return
	end
	local corpse = S.get("EnableLooting") and E.profile ~= nil and not pack_full() and next_corpse() or nil
	if corpse ~= nil and not E.can("loot") then
		corpse = nil
	end
	-- (BigBrother: a leader getting away comes before what its slider stands above.)
	local after_fight, after_loot = E.follow_first("BBFight"), E.follow_first("BBLoot")
	if after_fight and after_loot then
		nav_step()
		return
	elseif after_loot then
		corpse = nil
	end
	if corpse ~= nil and S.get("LootPriorityBoost") then
		loot_step(corpse)
		return
	end
	if S.get("EnableNav") and E.route ~= nil and not E.route_done and S.get("NavPriorityBoost") and E.route.kind ~= "follow" and E.can("nav") then
		nav_step()
		return
	end
	-- A pet is summoned against the monsters about (SummonPets) before they are fought.
	if not after_fight and S.get("EnableCombat") and E.can("nav") and pets.step(E.meta_state, damage_of) then
		return
	end
	-- A monster close by is fought first, then the kills are looted, then monsters further off
	-- (within the approach distance) are run at.
	if not after_fight and S.get("EnableCombat") and E.can("combat") then
		local target = E.choose_target(attack_distance())
		if target ~= nil then
			fight_step(target)
			return
		end
	end
	if salvage_due and salvage_step() then
		return
	end
	if corpse ~= nil then
		loot_step(corpse)
		return
	end
	if not after_fight and S.get("EnableCombat") and E.can("combat") then
		local target = E.choose_target()
		if target ~= nil then
			fight_step(target)
			return
		end
	end
	if after_fight or after_loot then
		nav_step()
		return
	end
end
local function go(f,l,w,want,n) V.BBFight,V.BBLoot,V.BBFollow=f,l,w;V.LootPriorityBoost=l>f;did="idle";tick();assert(did==want,n..": "..did) end
NEAR,CORPSE=true,true;go(8,5,2,"fight","as before");go(8,2,5,"fight","fight>follow>loot");go(2,5,8,"follow","follow first");go(5,8,2,"loot","loot first");go(2,8,5,"loot","loot>follow>fight")
NEAR=false;go(8,5,2,"loot","loot then");go(8,2,5,"follow","fight>follow>loot, nothing to fight");CORPSE=false;NEAR=true;go(2,8,5,"follow","loot>follow>fight, nothing to loot");D=3;CORPSE=true;go(2,5,8,"loot","caught up: then loot (above fight)");go(5,2,8,"fight","caught up: then fight");NEAR=false;FAR=true;CORPSE=false;go(8,5,2,"fight","a far one, though walking is set first");D=20;go(8,5,2,"fight","and with the leader away")
E.route={kind="circular"};go(2,5,8,"follow","a route: walking set first still walks");V.NavPriorityBoost=false;go(2,5,8,"fight","a route: the follow slider is nothing to it");print("first ok")
