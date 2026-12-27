-- Died on Big Brother's errand (27 Dec 08:19: the Darsh callout): back to the cows, never to Darsh's fort; and the
-- Subway's Training Crystal is no target. Runs Tank's own code.
local src = io.open("tank/engine.lua"):read("a"); local msrc = io.open("tank/main.lua"):read("a")
local function cut(s, a, b) local i = assert(s:find(a, 1, true), a); return s:sub(i, assert(s:find(b, i + 1, true), b) - 1) end
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
local COWS, FORT, STONE = { cell = 0x1395002F, x = 140, y = 149, z = 0 }, { cell = 0xE4540017, x = 60, y = 155, z = 5 }, { cell = 0x1396002B, x = 128, y = 71, z = 0 }
local V, GOING = { EnableCombat = true, EnableNav = false, RecoverCorpse = false }, nil
local function glob(p) return bit32.rshift(p.cell, 24) * 192 + p.x, bit32.band(bit32.rshift(p.cell, 16), 0xFF) * 192 + p.y end
local env
local E = { tally = { deaths = 0 }, note = function() end, running = true, can = function() return true end, global_of = glob,
	pause = function() env.E.paused = true end, set_corpse = function() end, stand_spot = STONE, whole = true, stop = function() end }
E.metres_to = function(p) local ax, ay = glob(env.game.player.position); local bx, by = glob(p); return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end
E.resume = function() E.paused, E.bb_paused = false, false end
local DO, SV = {}, {}
env = setmetatable({ E = E, DO = DO, BIGBROTHER = {}, S = { get = function(k) return V[k] end, set = function(k, v) V[k] = v end, metres = function() return 45 end, load = function() end },
	game = { player = { position = COWS, name = "Me" } }, services = { offer = function(n, f) SV[n] = f end }, combat = { stop = function() end }, nav = { stop = function() end },
	bb = { died = function() end }, metas = { stop = function() end, start = function() end }, mode = function() end, release = function() V.EnableCombat = true end, hold = function() V.EnableCombat = false end,
	whole_run = function() end, start = function() E.running = true end, set_state = function() end, interrupt_nav = function() return false end,
	travel = function(p) GOING = p; return true end, walk = function(p) GOING = p; return true end, fight_step = function() end, dead_at = nil }, { __index = _G })
assert(load(cut(src, "E.SEEK, E.NEAR_FELL", "\nlocal stuck_at, stuck_count"), "carry", "t", env))()
assert(load(cut(src, "function E.died()", "\nend\n") .. "\nend", "died", "t", env))()
local took = msrc:find("function E.bb_took", 1, true)
if took then assert(load(cut(msrc, "function E.bb_took", "services.offer(\"bb_pause\""), "took", "t", env))() end
assert(load(cut(msrc, 'services.offer("bb_pause"', "\n-- Big Brother got the character"), "pause", "t", env))()
assert(load(cut(msrc, "function DO.hunt(", "-- Back for the body at"), "do", "t", env))()
local function back() E.after_death = nil; E.carry_on = { since = os.clock() }; GOING = nil; env.carry_on_step(); return GOING end
-- The callout as it went: hunting the cows, monitor, off to the fort, a fight there, paused for the walk back, dead.
DO.monitor(); SV.bb_pause(); env.game.player.position = FORT; E.resume(); DO.hunt({ errand = true }); DO.monitor(); SV.bb_pause()
E.died(); env.game.player.position = STONE; E.resume()
local g = back(); ok(g ~= nil and g.cell == COWS.cell, "died on the callout: back to the cows, not the fort: " .. string.format("%08X", g and g.cell or 0))
-- Big Brother walked back to the cows and hunts: right there, going nowhere.
env.game.player.position = COWS; E.after_death = {}; DO.hunt({ at = COWS }); ok(back() == nil, "back at the cows: stays there")
-- The walk back didn't make it: Tank goes to the cows itself.
env.game.player.position = STONE; E.after_death = nil; DO.hunt({ at = COWS }); GOING = nil; env.carry_on_step(); ok(GOING ~= nil and GOING.cell == COWS.cell, "left at the lifestone: walks to the cows")
-- An ordinary death while hunting: back to where it fell, as before.
E.stand_spot = STONE; V.EnableCombat = true; E.errand, E.paused, E.bb_paused = false, false, false; env.game.player.position = COWS; E.died(); env.game.player.position = STONE
g = back(); ok(g ~= nil and g.cell == COWS.cell, "died hunting: back to where it fell")
-- The Training Crystal.
if E.never == nil and src:find("function E.never", 1, true) then env.monsters = { DEFAULT = "Default" }; assert(load(cut(src, "E.NEVER = {", "function E.choose_target"), "never", "t", env))() end
ok(E.never and E.never({ name = "Training Crystal" }, { name = "Default" }), "the Training Crystal is left alone")
ok(E.never and not E.never({ name = "Training Crystal" }, { name = "Training Crystal" }), "unless the monster list has a row for it")
ok(E.never and not E.never({ name = "Hell Bovine" }, { name = "Default" }), "cows aren't")
print("errand_death", "pass", pass, "fail", fail)
