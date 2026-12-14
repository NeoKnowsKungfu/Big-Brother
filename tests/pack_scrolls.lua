-- Scrolls in the pack you can learn are read, once each; others left. texlua tests/pack_scrolls.lua
local src = io.open(arg[1] or "tank/engine.lua"):read("a")
local a = src:find("E.scroll_seen = {}", 1, true)
local b = src:find("\n-- The pack kept, one step at a time", a, true)
local used, T = {}, 100
local function item(id, name, learn, class) return { id = id, name = name, class = class or "Scroll", container = 5, appraised = true, learn = learn, did = function() return 1 end } end
local ITEMS = { item(1, "Scroll of Known"), item(2, "Scroll of Frost Arc III", true), item(3, "Sword", true, "MeleeWeapon"), item(4, "Scroll of Other", true) }
ITEMS[4].container = 0
local E = { tally = {}, logk = function() end }
local env = setmetatable({ E = E, S = { get = function() return true end }, os = { clock = function() return T end },
	__acx = { ipairs = ipairs, items = function() return ITEMS end, pawait = function(x) return true end },
	act = { use = function(id) used[#used + 1] = id return true end, appraise = function() end },
	learnable = function(it) return it.learn == true end, set_state = function() end, SPELL = 28 }, { __index = _G })
assert(load(src:sub(a, b), "scrolls", "t", env))()
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
ok(E.scroll_step() == true and used[1] == 2 and #used == 1, "reads the one you can learn")
ok(E.scroll_step() == false and #used == 1, "the rest left; each looked at once")
T = T + 10; ok(E.scroll_step() == false, "then not again for 30 s")
print("pack_scrolls", "pass", pass, "fail", fail)
