local inv={};local log={};E={note=function() end};game={player={id=1,combat_mode=8}};combat={stop=function() end,set_mode=function(m) log[#log+1]=m end};items={unwield=function(i) log[#log+1]="un"..i;for _,x in ipairs(inv) do if x.id==i then x.wielder=nil end end;return true end,wield=function(i) log[#log+1]="w"..i;for _,x in ipairs(inv) do if x.id==i then x.wielder=1 end end;return true end}
__acx={ipairs=ipairs,items=function() return inv end,pawait=function(v) return v~=false end};local function wielded_weapon() for _,x in ipairs(inv) do if x.wielder==1 then return x end end end;local function is_grenade() return false end
-- (BigBrother: `id`, the very one of that name, when it is carried.)
local function take_up(name, id)
	if name == nil or name == "" then
		return true
	end
	local now = wielded_weapon()
	local want, very = nil, nil
	for _, it in __acx.ipairs(__acx.items()) do
		if string.lower(it.name or "") == string.lower(name) then
			if it.id == id then
				very = it
			end
			if it.wielder ~= game.player.id then
				want = it
			end
		end
	end
	if now ~= nil and string.lower(now.name or "") == string.lower(name) and (very == nil or very.id == now.id) then
		return true
	end
	want = very or want
	if want == nil then
		return false
	end
	-- Weapons are changed in peace mode, as a player changes them.
	if (game.player.combat_mode or 1) > 1 then
		combat.stop()
		__acx.pawait(combat.set_mode("peace"))
	end
	if now ~= nil then
		__acx.pawait(items.unwield(now.id))
	end
	local ok, why = __acx.pawait(items.wield(want.id))
	E.note(ok and "taking up %s" or "could not take up %s: %s", want.name, tostring(why))
	E.missile = ok and want.class == "MissileWeapon" or false
	-- A thrown weapon is its own ammunition.
	if E.missile and not is_grenade(want) then
		E.ready_ammo()
	end
	return ok
end

inv={{id=1,name="Baton",wielder=1,class="WandStaffOrb"},{id=2,name="Baton",class="WandStaffOrb"},{id=3,name="Orb",class="WandStaffOrb"}}
local function t(n,id,want) log={};local ok=take_up(n,id);assert(table.concat(log," ")==want,n..": "..table.concat(log," "));return ok end
t("Baton",nil,"");t("Baton",1,"");t("Baton",2,"peace un1 w2");t("Baton",2,"");t("Baton",99,"");t("Orb",3,"peace un2 w3");t("Baton",1,"peace un3 w1");assert(t("Nothing",nil,"")==false);print("take up ok")
