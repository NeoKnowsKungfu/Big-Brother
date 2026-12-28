-- Two casters by one name (27 Dec 00:09: "it still used another random nether staff in my inventory and not the one
-- that has been tinked"): the very one picked with Use Selected Wand is wielded, whichever comes first in the packs.
-- Runs the shipped code itself: the functions are cut out of tank/engine.lua, tank/recharge.lua and bigbrother/rynth.lua.
local function read(p) local f = assert(io.open(p)); local s = f:read("a"); f:close(); return s end
local function cut(src, from, to) local a = assert(src:find(from, 1, true), from); local b = assert(src:find(to, a, true), to); return src:sub(a, b - 1) end
local pass, fail = 0, 0
local function ok(v, what) if v then pass = pass + 1 else fail = fail + 1; print("FAIL " .. what) end end

local inv, wielded = {}, {}
local V = { Weapon = "", CasterWeapon = "Nether Staff", BBCasterId = 2 }
game = { player = { id = 1, combat_mode = 1 }, inventory = { items = function() return inv end } }
local function held() for _, x in ipairs(inv) do if x.wielder == 1 then return x end end end
local function wield(id) for _, x in ipairs(inv) do x.wielder = x.id == id and 1 or nil end; wielded[#wielded + 1] = id; return true end
items = { wield = wield, unwield = function() local h = held(); if h then h.wielder = nil end; return true end }
combat = { stop = function() end, set_mode = function(m) game.player.combat_mode = m == "peace" and 1 or 8; return true end }
pawait = function(v) return v end
-- Pyreal's own dereth.combat (prelude.lua), as it chooses: a name takes the last one of that name.
local fight = {}
function fight.take_up(it)
	if type(it) == "string" then local w = it:lower(); it = nil; for _, x in ipairs(inv) do if x.name:lower() == w then it = x end end end
	if it == nil then return false, "not_held" end
	if it.wielder == 1 then return true end
	combat.set_mode("peace"); items.unwield(); return items.wield(it.id)
end
function fight.ready_magic(o)
	if game.player.combat_mode == 8 then return true end
	local h, c, want = held(), nil, o.caster and o.caster:lower()
	if h and h.class == "WandStaffOrb" and (want == nil or h.name:lower() == want) then c = h end
	for _, x in ipairs(inv) do if c == nil and x.class == "WandStaffOrb" and (want == nil or x.name:lower() == want) then c = x end end
	if c == nil then return false, "no_caster" end
	local put; if c.wielder ~= 1 then fight.take_up(c); put = h end
	combat.set_mode("combat"); return true, put
end
local env = setmetatable({ E = { note = function() end, swap_room = function() return true end }, fight = fight, S = { get = function(k) return V[k] end, list = function() return {} end },
	spells = { trained = function() return true end }, __acx = { ipairs = ipairs, items = function() return inv end, pawait = pawait, alone = function() end },
	recharge = {}, is_ammo = function() return false end, is_grenade = function() return false end, wielded_weapon = held }, { __index = _G })
local eng = read("tank/engine.lua")
local part = cut(eng, "local caster_kept, caster_at", "-- Ammunition readied for a missile weapon") .. "\n" .. cut(eng, "local magic_blocked_until = 0", "recharge.ready = E.ready_magic")
assert(load(part, "engine", "t", env))()
local rec = assert(load(cut(read("tank/recharge.lua"), "local function stance_caster()", "-- A caster's magic works") .. "\nreturn stance_caster", "recharge", "t", env))()
local E = env.E

local function pack(order, in_hand)
	inv = {}
	for _, id in ipairs(order) do inv[#inv + 1] = ({ { id = 1, name = "Wand", class = "WandStaffOrb" }, { id = 2, name = "Nether Staff", class = "WandStaffOrb" }, { id = 3, name = "Nether Staff", class = "WandStaffOrb" }, { id = 4, name = "Axe", class = "MeleeWeapon" } })[id] end
	for _, x in ipairs(inv) do x.wielder = x.id == in_hand and 1 or nil end
	wielded = {}; game.player.combat_mode = 1
	if E.forget_caster then E.forget_caster() end
	local c = os.clock(); os.clock = function() return c + 100 end
end
local real = os.clock
for _, order in ipairs({ { 1, 2, 3 }, { 3, 1, 2 } }) do
	local w = table.concat(order, ",")
	for _, hand in ipairs({ 0, 1, 3 }) do
		pack(order, hand); E.arm(); ok(held() and held().id == 2, "arming, pack " .. w .. ", held " .. hand)
		pack(order, hand); E.ready_magic(); ok(held() and held().id == 2 and game.player.combat_mode == 8, "magic stance, pack " .. w .. ", held " .. hand)
		pack(order, hand); ok(rec().id == 2, "the stance's caster, pack " .. w .. ", held " .. hand)
	end
end
-- Already in hand: nothing is swapped. A weapon put away for a spell is still remembered.
pack({ 3, 2 }, 2); E.arm(); E.ready_magic(); ok(#wielded == 0, "the picked one already held: no swap")
V.Weapon = "Axe"; pack({ 3, 4, 2 }, 4); E.put_away = nil; E.ready_magic(); ok(held().id == 2 and E.put_away == "Axe", "a fighter's axe is remembered"); V.Weapon = ""
-- The picked one gone (sold, on a mule): another by that name still serves; and with none picked, as before.
pack({ 1, 3 }, 0); E.arm(); ok(held() and held().id == 3, "the picked one gone: one by its name")
V.BBCasterId = 0; pack({ 2, 3 }, 2); E.ready_magic(); ok(held().id == 2 and #wielded == 0, "none picked: the one held stays"); V.BBCasterId = 2
-- Under RynthAI: the usual weapon is the very one too, before any with a rend.
local renv = setmetatable({ R = {}, int_of = function(o) return o.rend or 0 end, require = function(n) return n == "tank" and { values = V } or { weapon_setting = function() return "CasterWeapon" end, weapon_classes = function() return { WandStaffOrb = true } end } end }, { __index = _G })
assert(load(cut(read("bigbrother/rynth.lua"), "function R.usual_weapon()", "-- The Hunt tab row's weapon"), "rynth", "t", renv))()
pack({ 3, 2 }, 0); inv[1].rend = 1; ok(renv.R.usual_weapon().id == 2, "RynthAI: the picked one, not the one with a rend")
os.clock = real
print("two_staffs", "pass", pass, "fail", fail)
