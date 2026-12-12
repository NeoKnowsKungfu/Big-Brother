ROOT=ROOT or (arg and arg[0] and arg[0]:match("^(.*)/tests/[^/]*$")) or (arg and arg[0] and arg[0]:match("^tests/") and ".") or ".."

local SK,INV={["Void Magic"]=1},{};S={v={Weapon="",CasterWeapon="My Wand"}};S.get=function(k) return S.v[k] end;S.list=function() return {} end
spells={trained=function(n) return SK[n]~=nil end};__acx={ipairs=ipairs,items=function() return INV end,pawait=function() return true end}
game={player={id=1,name="Madoshi"}};E={note=function(f,...) NOTE=string.format(f,...) end};function is_ammo() return false end;function is_grenade() return false end
fight={take_up=function(n) TOOK=n;return true end};items={wield=function(i) TOOK=i;return true end,unwield=function() end}
function E.mage_caster()
	if S.get("Weapon") ~= "" or not (spells.trained("War Magic") or spells.trained("Void Magic")) then
		return nil
	end
	local want = string.lower(S.get("CasterWeapon") or "")
	local named, held, first = nil, nil, nil
	for _, it in __acx.ipairs(__acx.items()) do
		if it.class == "WandStaffOrb" then
			first = first or it
			if it.wielder == game.player.id then
				held = it
			end
			if want ~= "" and string.lower(it.name or "") == want then
				named = named or it
			end
		end
	end
	return named or held or first
end
function E.arm()
	local me = game.player.id
	local weapon = nil
	local caster = E.mage_caster()
	if caster ~= nil then
		E.put_away, E.missile = nil, false
		if caster.wielder ~= me then
			local ok, why = fight.take_up(caster.name)
			E.note(ok and "wielding %s" or "could not wield %s: %s", caster.name, tostring(why))
		end
		return caster
	end
	-- The weapon named in the settings, taken up in place of any other.
	local want = S.get("Weapon")
	if want ~= "" then
		local named, current = nil, nil
		for _, it in __acx.ipairs(__acx.items()) do
			if string.lower(it.name or "") == string.lower(want) and named == nil then
				named = it
			end
			if it.wielder == me and (it.class == "MeleeWeapon" or it.class == "MissileWeapon" or it.class == "WandStaffOrb") and not is_ammo(it) then
				current = it
			end
		end
		if named == nil then
			E.note("no %s in the pack", want)
		elseif named.wielder ~= me then
			if current ~= nil then
				__acx.pawait(items.unwield(current.id))
			end
			local ok, why = __acx.pawait(items.wield(named.id))
			E.note(ok and "wielding %s" or "could not wield %s: %s", named.name, tostring(why))
		end
		if named ~= nil and named.class == "WandStaffOrb" then
			E.missile = false
			return named
		end
	end
	for _, it in __acx.ipairs(__acx.items()) do
		if it.wielder == me and (it.class == "MeleeWeapon" or (it.class == "MissileWeapon" and not is_ammo(it))) then
			weapon = it
		end
	end
	if weapon == nil then
		for _, class in __acx.ipairs({ "MeleeWeapon", "MissileWeapon" }) do
			for _, it in __acx.ipairs(__acx.items()) do
				if weapon == nil and it.class == class and not is_ammo(it) and not is_grenade(it) then
					local ok, why = __acx.pawait(items.wield(it.id))
					if ok then
						weapon = it
						E.note("wielding %s", it.name)
					else
						E.note("could not wield %s: %s", it.name, tostring(why))
					end
				end
			end
		end
	end
	if weapon ~= nil and weapon.class == "MissileWeapon" then
		E.ready_ammo()
	end
	E.missile = weapon ~= nil and weapon.class == "MissileWeapon"
	return weapon
end
function weapon_for(target, row)
	local name = row.weapon
	-- ACX: a row with no weapon of its own chooses among the Items page's weapons when it lists any, as VTank's
	-- default row does. With none listed, the Weapon setting is used, as before.
	if (name == nil or name == "") and #S.list("Weapons") > 0 then
		name = "auto"
	end
	if name ~= nil and string.lower(name) == "auto" then
		local w = E.choose_weapon(target, row)
		name = w and w.name or ""
	end
	if name == nil or name == "" then
		local caster = E.mage_caster()
		name = S.get("Weapon") ~= "" and S.get("Weapon") or (caster and caster.name) or E.put_away
	end
	return name
end

local sh={id=5,name="Treasure Hunter's Shovel",class="MeleeWeapon",wielder=1};local o1={id=6,name="Old Orb",class="WandStaffOrb"};local w={id=7,name="My Wand",class="WandStaffOrb"}
INV={sh,o1,w};E.put_away="Treasure Hunter's Shovel"
assert(weapon_for({}, {})=="My Wand");assert(E.arm()==w and TOOK=="My Wand" and E.put_away==nil)
S.v.CasterWeapon="";sh.wielder=nil;o1.wielder=1;TOOK=nil;assert(E.arm()==o1 and TOOK==nil,"a held wand stays")
S.v.Weapon="Old Orb";assert(E.arm()==o1 and TOOK==nil,"named wand stays");S.v.Weapon=""
SK={};E.put_away=nil;assert(E.mage_caster()==nil);print("a fighter arms as before",E.arm().name)

local A=io.open(ROOT.."/tank/acx.lua"):read("a");local i=A:find("local pet_of",1,true);local j=select(2,A:find("\nend\n",A:find("return out\nend",i,true)-1));local M={}
game.world={first=function(_,f) if f.name=="Bob" then return {class="Player"} end end}
local f=load("local M=...\n"..A:sub(i,j).."\nreturn M");f(M)
local r=M.not_pets{{id=1,name="Madoshi's K'nath"},{id=2,name="Bob's Golem"},{id=3,name="Asheron's Guard"},{id=4,name="Biaka"},{id=5}}
assert(#r==3 and r[1].id==3 and r[2].id==4);print("pets left alone")
