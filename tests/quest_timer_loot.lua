-- A quest item on its timer isn't tried again and again (26 Dec 05:37, Sir Bellas: "You have solved this quest too
-- recently!" every 2 seconds as Tank tried the second gem 20 times). texlua tests/quest_timer_loot.lua [tank/engine.lua]
local src = io.open(arg[1] or "tank/engine.lua"):read("a")
local a = src:find("-- An item that wouldn't come out of a corpse", 1, true)
local _, b = src:find("\nend\n", src:find("function E.corpse_line", a, true), true)
local T = 100
local E = { note = function() end }
local env = setmetatable({ E = E, S = { get = function(k) return k == "CorpseLootItemMaxAttempts" and 20 or nil end }, os = { clock = function() return T end } }, { __index = _G })
assert(load(src:sub(a, b), "quest_timer_loot", "t", env))()
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
local c = { items = {} }
local t1, w1 = E.item_tries(c, 7)
ok(t1 == 1 and w1 == nil, "an item that didn't come: tried again (1 of 20)")
E.corpse_line("You have solved this quest too recently!")
local t2, w2 = E.item_tries(c, 7)
ok(t2 >= 20 and w2 ~= nil, "the game says it's on its quest timer: no more tries (" .. t2 .. ")")
T = T + 30
local t3, w3 = E.item_tries({ items = {} }, 8)
ok(t3 == 1 and w3 == nil, "long after: another item is tried as usual")
E.corpse_line("You may complete this quest again in 1d 19h 59m 58s.")
ok(E.item_tries({ items = {} }, 9) >= 20, "the time-left line counts too")
-- 28 Dec 07:13: eighteen gems on one corpse, each its own id: the one refusal counts for them all, till its time is up.
T = 1000
E.corpse_line("You have solved this quest too recently!"); E.refused("Blank Augmentation Gem", 999)
E.corpse_line("You may complete this quest again in 19h 59m 58s.")
ok(E.on_timer("Blank Augmentation Gem") and not E.on_timer("Pyreal Scarab"), "one gem refused: every gem by that name is left, other loot isn't")
T = T + 19 * 3600; ok(E.on_timer("Blank Augmentation Gem"), "19 hours on: still left"); T = T + 3600; ok(not E.on_timer("Blank Augmentation Gem"), "its time up: taken again")
E.refused("Sturdy Iron Key", T); ok(not E.on_timer("Sturdy Iron Key"), "an item refused for another reason isn't marked")
print("quest_timer_loot", "pass", pass, "fail", fail)
