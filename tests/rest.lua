local D,V,T,log=2,{stamina=.9,mana=.3},0,{}
local S={get=function(k) return true end,share=function() return .6 end,metres=function() return 1.5 end}
E={running=true,route={kind="follow",target="Pal"},can=function() return true end,follow_target=function() return D and {distance=function() return D end} end,tally={rests=0},note=function() end,vitals_text=function() return "" end}
local function share(v) return V[v] end;local function set_state(s) log[#log+1]=s end;local MON=false;local function monster_near() return MON end
nav={stop=function() end};combat={};game={player={combat_mode=1}};os={clock=function() return T end}
__acx={sleep=function(ms) T=T+ms/1000;if WHEN then WHEN() end end}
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

-- With no monster near: stamina or mana under the top-off marks, to be waited back up.
local function needs_rest()
	if not S.get("RestWhenIdle") or E.left_behind() then
		return false
	end
	local s, m = share("stamina"), share("mana")
	return (s ~= nil and s < S.share("Recharge-NoTarg-Stam")) or (m ~= nil and m < S.share("Recharge-NoTarg-Mana"))
end

-- Rest in peace mode until stamina and mana are back, or a monster comes.
local function rest_step()
	set_state("Resting")
	E.tally.rests = E.tally.rests + 1
	E.note("resting at %s", E.vitals_text())
	nav.stop()
	if (game.player.combat_mode or 1) > 1 and E.can("combat") then
		__acx.pawait(combat.set_mode("peace"))
	end
	local started = os.clock()
	while E.running and not monster_near() and not E.left_behind() and os.clock() - started < 120 do
		local s, m = share("stamina") or 1, share("mana") or 1
		if s >= S.share("Recharge-NoTarg-Stam") and m >= S.share("Recharge-NoTarg-Mana") then
			break
		end
		__acx.sleep(1000)
	end
	E.note("rested to %s", E.vitals_text())
end


assert(needs_rest());D=20;assert(not needs_rest(),"leader away: no rest");D=nil;assert(needs_rest(),"leader gone: rest");D=2
WHEN=function() if T>=5 then D=15 end end;rest_step();assert(T<7,"rest broken off: "..T);WHEN=nil;D=15;E.route={kind="circular"};assert(needs_rest(),"on a route, rests");E.route={kind="follow"};E.follow_reach=14;assert(needs_rest());MON=true;local t=T;rest_step();assert(T==t)
print("rest ok")
