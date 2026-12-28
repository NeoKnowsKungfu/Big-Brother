-- 27 Dec 17:46-22:32: every pack full, the wand in hand not the one wanted. Each fighting step went to peace mode to
-- swap, never could, and a stance that didn't take held every spell (heals, buffs) back for a minute. Tank's own code.
local src = io.open("tank/engine.lua"):read("a")
local function cut(a, b) local i = assert(src:find(a, 1, true), a); return src:sub(i, assert(src:find(b, i + 1, true), b) - 1) end
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
local now, log, free, side, V = 1000, {}, 0, 0, {}
local baton, cow, sword = { id = 1, name = "Nether Baton", class = "WandStaffOrb", wielder = 9 }, { id = 2, name = "Cow King's Darkness", class = "WandStaffOrb" }, { id = 3, name = "Sword", class = "MeleeWeapon" }
local inv = { baton, cow, sword }
local me = { id = 9, combat_mode = 8 }
local stance_fails = 0
local function held() for _, i in ipairs(inv) do if i.wielder == 9 then return i end end end
local items = { unwield = function(id) log[#log + 1] = "un"; if free > 0 then held().wielder = nil; return true end return false, "refused" end,
	move = function(id, to) log[#log + 1] = "move"; if side > 0 then for _, i in ipairs(inv) do if i.id == id then i.wielder = nil end end return true end return false, "refused" end,
	wield = function(id) if held() then return false, "refused" end for _, i in ipairs(inv) do if i.id == id then i.wielder = 9 end end return true end }
local combat = { stop = function() end, set_mode = function(m) if m == "peace" then log[#log + 1] = "peace"; me.combat_mode = 1; return true end
	if stance_fails > 0 then stance_fails = stance_fails - 1; return false, "timeout" end me.combat_mode = held() and held().class == "WandStaffOrb" and 8 or 2; return true end }
local fight = {}
function fight.take_up(it) if it.wielder == 9 then return true end; if me.combat_mode > 1 then combat.set_mode("peace") end; if held() then local o, w = items.unwield(held().id); if not o then return false, w end end; return items.wield(it.id) end
function fight.ready_magic(o)
	if me.combat_mode == 8 then return true end
	local h, c, want = held(), nil, o.caster and o.caster:lower()
	if h and h.class == "WandStaffOrb" and (not want or h.name:lower() == want) then c = h end
	for _, i in ipairs(inv) do if not c and i.class == "WandStaffOrb" and (not want or i.name:lower() == want) then c = i end end
	if not c then return false, "no_caster" end
	local put; if c.wielder ~= 9 then local g, w = fight.take_up(c); if not g then return false, w end; put = h end
	local g, w = combat.set_mode("combat"); if not g then return false, w end; return true, put
end
local E = { note = function() end, mage_caster = function() end, picked_caster = function() for _, i in ipairs(inv) do if i.id == V.pick then return i end end end }
local env = setmetatable({ E = E, S = { get = function(k) return V[k] or "" end }, items = items, combat = combat, fight = fight, recharge = {}, is_ammo = function() return false end, is_grenade = function() return false end,
	os = { clock = function() return now end }, __acx = { ipairs = ipairs, items = function() return inv end, pawait = function(a, b) return a, b end },
	game = { player = me, inventory = setmetatable({ packs = function() return { { id = 9, capacity = 102, used = 102 - free }, { id = 50, capacity = 24, used = 24 - side } } end }, { __index = function(_, k) if k == "free_slots" then return free end end }) } }, { __index = _G })
assert(load(cut("local function wielded_weapon()", "recharge.ready = E.ready_magic"), "swap", "t", env))()
local function reset(f, s, h, mode) free, side, log, now = f, s, {}, now + 100; for _, i in ipairs(inv) do i.wielder = nil end; h.wielder = 9; me.combat_mode = mode end
-- Full: the wand in hand is kept, and it never leaves magic mode to try.
reset(0, 0, baton, 8); ok(E.take_up("Cow King's Darkness") == false and #log == 0 and me.combat_mode == 8, "packs full: no swap tried, still in magic mode: " .. table.concat(log, " "))
-- Heals and buffs: with the monster's wand held and the packs full, cast with that one.
V.CasterWeapon, V.pick = "Nether Baton", 1
reset(0, 0, cow, 1); ok(E.ready_magic() == true and me.combat_mode == 8 and held() == cow, "packs full: heals and buffs are cast with the wand in hand")
V.pick = nil; reset(0, 0, cow, 1); ok(E.ready_magic() == true and held() == cow, "the same with a wand chosen by name only")
-- A stance that didn't take is tried again at once, not in a minute.
V.pick = 1; reset(5, 5, baton, 1); stance_fails = 1; ok(E.ready_magic() == false, "a stance timeout"); now = now + 2; ok(E.ready_magic() == true, "two seconds later spells are cast again, not a minute later")
-- Main pack full, a side pack with room: swapped by way of it.
reset(0, 3, baton, 8); ok(E.take_up("Cow King's Darkness") == true and held() == cow, "room in a side pack: swapped")
reset(0, 3, cow, 1); ok(E.ready_magic() == true and held() == baton, "room in a side pack: the caster picked is taken up")
-- Room: as before.
reset(3, 0, baton, 8); ok(E.take_up("Cow King's Darkness") == true and held() == cow and log[1] == "peace" and log[2] == "un", "room: swapped as ever")
reset(3, 0, sword, 2); ok(E.ready_magic() == true and held() == baton, "room: from a sword to the caster")
reset(0, 0, sword, 2); ok(E.ready_magic() == false and me.combat_mode == 2, "a sword and no room: not dropped to peace")
print(string.format("full packs: %d pass, %d fail", pass, fail)); if fail > 0 then os.exit(1) end
