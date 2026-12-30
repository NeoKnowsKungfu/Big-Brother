-- A run for a body: Tank doesn't stop you to heal while it's paused for it; on any other trip it still does. Tank's own code.
local src, msrc = io.open("tank/engine.lua"):read("a"), io.open("tank/main.lua"):read("a")
local function cut(s, a, b) local i = assert(s:find(a, 1, true), a); return s:sub(i, assert(s:find(b, i + 1, true), b) - 1) end
local pass, fail, T, heals = 0, 0, 100, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
local E, DO = { paused = true, bb_paused = true, can = function() return true end }, {}
local env = setmetatable({ E = E, DO = DO, os = { clock = function() return T end }, recharge = { low = function() return true end }, can_heal = function() return true end,
	in_portal_space = function() return false end, share = function() return 0.5 end, set_state = function() end, S = { share = function() return 0.85 end },
	heal_step = function() heals = heals + 1 end, __acx = { sleep = function() end } }, { __index = _G })
local tick = assert(load("return function() " .. cut(src, "	if E.paused then\n		E.parked = true", "	local dead = dead_at") .. " end", "tick", "t", env))()
assert(load(cut(msrc, "function DO.no_heals", "-- Buffs: `all`"), "do", "t", env))()
tick(); ok(heals == 1, "an ordinary trip: healed when hurt")
DO.no_heals({ on = true, secs = 60 }); tick(); ok(heals == 1, "a run for a body: no stopping to heal")
T = T + 61; tick(); ok(heals == 2, "never for good: healing again by itself")
DO.no_heals({ on = true }); DO.no_heals({ on = false }); tick(); ok(heals == 3, "told it's over: healing again")
print("dash_heal", "pass", pass, "fail", fail)
