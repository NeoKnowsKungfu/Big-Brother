-- Back from a death: heal with a spell and rebuff, no resting for stamina or mana; rest only for health without a heal.
-- texlua tests/after_death.lua
local src = io.open((arg[1] or "tank/engine.lua")):read("a")
local a = src:find("-- Back from death: ready before anything else", 1, true)
local b = src:find("E.note(\"ready: going back\")", a, true)
local body = src:sub(a, b + #"E.note(\"ready: going back\")") .. "\n\tend\n"
local T, V, log, heals, forced, HEAL, stopped = 0, {}, {}, 0, false, true, nil
local NEAR, FOUGHT = nil, nil
local env = setmetatable({
	E = { after_death = { since = 0, buffed = false }, can = function() return true end, choose_target = function() return NEAR end, note = function(f, ...) log[#log + 1] = string.format(f, ...) end,
		stop = function(w) stopped = w end },
	os = { clock = function() return T end },
	monster_near = function() return NEAR ~= nil end,
	fight_step = function(t) FOUGHT = t end,
	share = function(v) return V[v] end,
	can_heal = function() return HEAL end,
	heal_step = function() heals = heals + 1; V.health = 1 end,
	set_state = function(s) log[#log + 1] = "STATE " .. s end,
	nav = { stop = function() end }, recharge_step = function() return false end,
	game = { player = { combat_mode = 1 } }, combat = {},
	__acx = { sleep = function(ms) T = T + ms / 1000 end, pawait = function() end },
	buffs = { forcing = function() return forced end, forget_levels = function() end, start_force = function(m) forced = true; FORCE_MARGIN = m end },
	S = { get = function() return true end },
}, { __index = _G })
local step = assert(load("return function() " .. body .. " end", "after_death", "t", env))()
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
V = { health = 0.3, stamina = 0.1, mana = 0.1 }
step(); ok(heals == 1, "low health: a heal spell at once")
step(); ok(forced, "healed: buffing at once, stamina and mana 10%")
for _, l in ipairs(log) do ok(l ~= "STATE Getting ready" and l ~= "STATE Resting for health", "no resting: " .. l) end
forced = false; step(); ok(env.E.after_death == nil and log[#log] == "ready: going back", "buffs done: going back")
-- No heal to cast: rest for health only.
env.E.after_death = { since = T, buffed = false }; HEAL = false; V = { health = 0.5, stamina = 1, mana = 1 }; log = {}
step(); ok(log[1] == "STATE Resting for health", "no heal: rests for health")
ok(FORCE_MARGIN ~= nil and FORCE_MARGIN >= 60, "after a death: only buffs missing or nearly out are cast (a buff kept through death by an augmentation isn't): " .. tostring(FORCE_MARGIN))
T = T + 400; step(); ok(stopped ~= nil and stopped:find("health", 1, true), "gives up after 5 minutes")
-- Out of components (every heal failing 0x0400): said as that, not as health that won't come up.
env.E.after_death = { since = T, buffed = false }; env.E.no_comps_at = T + 390; stopped = nil
T = T + 400; step(); ok(stopped ~= nil and stopped:find("out of spell components", 1, true), "out of components: said so: " .. tostring(stopped)); env.E.no_comps_at = nil
-- A Hell Bovine at hand while unbuffed: fought where you stand, and nothing past this step runs (the loot,
-- the way back): the step returns, and the readying goes on once it is dead.
env.E.after_death = { since = T, buffed = false }; HEAL = true; V = { health = 1, stamina = 1, mana = 1 }; forced = false; log = {}
NEAR = { id = 9, name = "Hell Bovine" }; local done = false
local step3 = assert(load("return function() " .. body .. " DONE() end", "after_death3", "t", env))()
env.DONE = function() done = true end
step3(); ok(FOUGHT == NEAR and not done and not forced and env.E.after_death ~= nil, "a monster at hand: fought there, nothing else (no loot, no going back), still not ready")
NEAR = nil; FOUGHT = nil; step3(); ok(forced and FOUGHT == nil, "it's dead: buffing next")
print("after_death", "pass", pass, "fail", fail)

-- Carrying on: the one followed, monsters by the lifestone, or back to where it fell.
do
	local a2 = src:find("E.SEEK, E.NEAR_FELL", 1, true)
	local b2 = src:find("\nlocal stuck_at, stuck_count", a2, true)
	local chunk = src:sub(a2, b2)
	local notes, went, fought = {}, nil, nil
	local SEEN, HEARD, MON, D = nil, nil, nil, 500
	local E2 = { can = function() return true end, note = function(f, ...) notes[#notes + 1] = string.format(f, ...) end,
		follow_target = function() return SEEN end, heard_place = function() return HEARD end,
		metres_to = function(p) LAST_TO = p; return D end, global_of = function(p) return p.x, p.y end, choose_target = function(r) return r == 120 and MON or nil end }
	local NAV = true
	MON_ON_WAY = false
	local env2 = setmetatable({ E = E2, S = { get = function(k) if k == "EnableNav" then return NAV end return true end, metres = function() return 36 end }, os = { clock = function() return T end },
		set_state = function() end, fight_step = function(t) fought = t end,
		travel = function(w, why) went = "travel"; return true end, walk = function() went = "walk"; return true end,
		interrupt_nav = function() return MON_ON_WAY end }, { __index = _G })
	assert(load(chunk, "carry_on", "t", env2))()
	local step2 = env2.carry_on_step
	local function reset(route) E2.route = route; E2.fell = { cell = 1, x = 0, y = 0, z = 0 }; E2.carry_on = { since = T }; notes, went, fought = {}, nil, nil end
	-- A route: left to far_step.
	reset({ kind = "route", points = {} }); ok(step2() == false and E2.carry_on == nil, "a route: far_step takes it back")
	-- Following, the leader in sight: following again.
	reset({ kind = "follow", target = "Pal" }); SEEN = {}; ok(step2() == false and E2.carry_on == nil, "the leader in sight: follows")
	-- Following, the leader nowhere: back to where it fell.
	reset({ kind = "follow", target = "Pal" }); SEEN = nil; HEARD = nil; ok(step2() == true and went == "travel" and notes[1]:find("can't be seen", 1, true), "the leader not to be found: back to where it fell: " .. tostring(notes[1]))
	D = 20; ok(step2() == false and E2.carry_on == nil, "there: waits for the leader")
	-- No route, monsters by the lifestone: hunted there.
	D = 500; reset(nil); MON = { name = "Mosswart" }; ok(step2() == true and fought == MON and E2.carry_on == nil, "no route: monsters by the lifestone are hunted")
	-- No route, none: back to where it fell, on foot when near.
	reset(nil); MON = nil; D = 100; ok(step2() == true and went == "walk", "no route, no monsters here: walks back to where it fell")
	-- A stale one expires.
	reset(nil); E2.carry_on.since = T - 700; ok(step2() == false and E2.carry_on == nil, "ten minutes on: forgotten")
	-- Hunting standing still (navigation off), a route chosen or not: back to the spot.
	NAV = false; reset({ kind = "route", points = {} }); E2.stand_spot = { cell = 2, x = 0, y = 0, z = 0 }; D = 100
	ok(step2() == true and went == "walk" and notes[1]:find("back to the spot you were hunting at, 100 m",1,true), "standing still: walks back to the spot")
	D = 300; went = nil; ok(step2() == true and went == "walk", "far: a journey, then the last steps on foot")
	D = 2; ok(step2() == false and E2.carry_on == nil, "there: stands and hunts")
	-- Started hunting at the lifestone, fought 100 m off, died there: back to where it fell, not the lifestone.
	reset(nil); E2.stand_spot = { cell = 2, x = 0, y = 0, z = 0 }; E2.fell = { cell = 1, x = 100, y = 0, z = 0 }; D = 100
	ok(step2() == true and went == "walk" and LAST_TO == E2.fell, "drawn far from the start: back to where it fell")
	reset(nil); E2.stand_spot = { cell = 2, x = 0, y = 0, z = 0 }; E2.fell = { cell = 1, x = 20, y = 0, z = 0 }; D = 100
	ok(step2() == true and LAST_TO == E2.stand_spot, "fell near the start: back to the start")
	-- A monster on the way back: left to the fight (no walking on), and the way back kept for after.
	reset(nil); D = 100; MON_ON_WAY = true; ok(step2() == false and went == nil and E2.carry_on ~= nil, "standing still: a monster on the way is fought first, the way back kept")
	NAV = true; reset(nil); ok(step2() == false and went == nil and E2.carry_on ~= nil, "back to where it fell: a monster on the way is fought first")
	MON_ON_WAY = false; ok(step2() == true and went == "walk", "the monster dead: on back")
	print("carry_on", "pass", pass, "fail", fail)
end
