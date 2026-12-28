-- 28 Dec 05:02: 10 to 15 legendary cantrips missing: worn items ran out of mana (the server ends their spells), a charge
-- filled them, and only taking them off and putting them on brought the spells back. The server here is ACE's own rules.
package.path = "tank/?.lua;" .. package.path
local now = 1000
os.clock = function() return now end
local V = { RefillWornMana = true, RewearDryItems = true, ["RefillWornMana-Item-ManaPercent"] = 25, ManaStoneLootCount = 3 }
package.preload.settings = function() return { get = function(n) return V[n] end, share = function(n) return (V[n] or 0) / 100 end, listed = function() return true end, list = function() return {} end } end
package.preload.spells = function() return { want = function() end } end
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL " .. m) end end
local ME, SP = 9, { [1] = { school = "Creature Enchantment", category = 101, beneficial = true }, [2] = { school = "Life Magic", category = 102, beneficial = true }, [3] = { school = "Item Enchantment", category = 103, beneficial = true }, [4] = { school = "Creature Enchantment", category = 104, beneficial = true } }
local inv, free, uses, offs, wield_fails, req = {}, 5, 0, 0, 0, {}
magic = { spell = function(id) return SP[id] end }
local on = {}
local function add(id, name, class, cur, spells, worn) inv[#inv + 1] = { id = id, name = name, class = class, cur = cur, max = 1000, spells = spells, wielder = worn and ME or nil, on = worn and cur > 0 } end
local function get(id) for _, i in ipairs(inv) do if i.id == id then return i end end end
game = { player = setmetatable({ id = ME }, { __index = function(_, k) if k == "enchantments" then local t = { { spell = 50, category = 200, remaining = 900 } } for _, i in ipairs(inv) do if i.on then for _, s in ipairs(i.spells) do if SP[s].school ~= "Item Enchantment" then t[#t + 1] = { spell = s, category = SP[s].category, caster = i.id } end end end end return t end end }),
	inventory = setmetatable({}, { __index = function(_, k) if k == "free_slots" then return free end end }) }
act = { appraise = function(id) local i = get(id); return true, { ints = { [107] = i.cur, [108] = i.max }, spells = i.spells } end,
	use_on = function(id) uses = uses + 1; get(id).cur = 0; for _, i in ipairs(inv) do if i.wielder == ME then i.cur = 1000 end end return true end }
items = { unwield = function(id) if free < 1 then return false, "full" end offs = offs + 1; local i = get(id); i.wielder, i.on = nil, false; return true end,
	wield = function(id) if wield_fails > 0 then wield_fails = wield_fails - 1; return false end local i = get(id); i.wielder = ME; i.on = i.cur > 1 and not req[id]; return true end }
__acx = { ipairs = ipairs, items = function() return inv end, pawait = function(...) return ... end, sleep = function(ms) now = now + (ms or 0) / 1000 end }
local R = dofile("tank/recharge.lua")
local function charge() add(100 + #inv, "Massive Mana Charge", "ManaStone", 9000, {}, false) end
local function step() now = now + 31; local a, l = R.refill_worn(); if V.RewearDryItems then R.find_off() end; local d, w = R.rewear(); return a, l, d, w end
local function all_on() for _, i in ipairs(inv) do if i.wielder == ME and i.class ~= "WandStaffOrb" and i.spells[1] and SP[i.spells[1]].school ~= "Item Enchantment" and not i.on then return false end end return true end
local function none_bare() for _, i in ipairs(inv) do if i.class ~= "ManaStone" and i.wielder ~= ME then return false end end return true end
-- Five dry, one fine: one charge for them all, and each dry one off and on, none of the others touched.
add(1, "Breastplate", "Armor", 0, { 1, 3 }, true); add(2, "Lace Shirt", "Clothing", 0, { 2 }, true); add(3, "Ring", "Jewelry", 0, { 4 }, true); add(4, "Bracelet", "Jewelry", 900, {}, true)
add(5, "Boots", "Armor", 900, { 3 }, true); charge(); charge(); charge()
for _ = 1, 8 do step() end
ok(uses == 1, "one charge fills them all, not one each: " .. uses)
ok(all_on() and none_bare(), "every dry item's spells are back, and everything is worn")
ok(offs == 3, "only the three that ran dry came off: " .. offs)
for _ = 1, 8 do step() end
ok(offs == 3 and uses == 1, "nothing more done once they're right")
-- The warning, two minutes before: filled at once, and nothing ever came off.
get(1).cur = 300
for _ = 1, 3 do step() end
get(1).cur = 90; R.heard("Your Breastplate is low on Mana.")
ok(R.pressing() == "mana", "low on mana: can't wait, even in a fight")
local a = R.refill_worn(); ok(a and get(1).cur == 1000 and offs == 3 and R.pressing() == nil, "filled in time: its spells never ended")
ok((function() R.heard('Pal says, "Your Breastplate is low on Mana."'); return R.pressing() == nil end)(), "somebody saying it isn't the server's")
-- Off since an earlier session (mana in it, spells off): found, and put right.
get(2).on = false; step(); step(); ok(get(2).on and offs == 4, "off since before: found by its missing spells")
-- It doesn't go back on at first: tried until it does, with nothing else taken off meanwhile.
get(1).on, get(3).on = false, false; wield_fails = 6; now = now + 200
local seen_bare = 0
for _ = 1, 12 do step(); local b = 0; for _, i in ipairs(inv) do if i.class ~= "ManaStone" and i.wielder ~= ME then b = b + 1 end end; if b > seen_bare then seen_bare = b end end
ok(all_on() and none_bare() and seen_bare == 1, "a piece that wouldn't go back on is tried until it does, one at a time: " .. seen_bare)
-- No room: left on, and said.
offs = 0; get(1).on = false; free = 0; local _, _, d, w = step(); ok(offs == 0 and none_bare() and tostring(w):find("free slot"), "no free slot: nothing taken off, and said: " .. tostring(w)); free = 5
step(); ok(get(1).on, "room again: put right")
-- A requirement not met: tried once, not for ever.
offs = 0; get(3).on = false; req[3] = true; for _ = 1, 10 do step() end; ok(offs == 1 and none_bare(), "spells that won't come back: off and on once, not over and over: " .. offs)
-- No charge: said, once in a while; switched off: nothing done.
req = {}; for i = #inv, 1, -1 do if inv[i].class == "ManaStone" then table.remove(inv, i) end end
get(1).cur, get(1).on = 0, false; R.heard("Your Breastplate is out of Mana."); local _, l = step(); ok(tostring(l):find("no charged mana stone"), "no charge left: said: " .. tostring(l))
_, l = step(); ok(l == nil, "said once, not every half minute")
charge(); V.RewearDryItems = false; offs = 0; for _ = 1, 4 do step() end; ok(offs == 0 and get(1).cur == 1000, "switched off: filled, not taken off")
print(string.format("worn mana: %d pass, %d fail", pass, fail)); if fail > 0 then os.exit(1) end
