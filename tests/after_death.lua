-- Back from a death: heal with a spell and rebuff, no resting for stamina or mana; rest only for health without a heal.
-- texlua tests/after_death.lua
local src = io.open((arg[1] or "tank/engine.lua")):read("a")
local a = src:find("-- Back from death: ready before anything else", 1, true)
local b = src:find("E.note(\"ready: going back\")", a, true)
local body = src:sub(a, b + #"E.note(\"ready: going back\")") .. "\n\tend\n"
local T, V, log, heals, forced, HEAL, stopped = 0, {}, {}, 0, false, true, nil
local env = setmetatable({
	E = { after_death = { since = 0, buffed = false }, can = function() return true end, note = function(f, ...) log[#log + 1] = string.format(f, ...) end,
		stop = function(w) stopped = w end },
	os = { clock = function() return T end },
	monster_near = function() return false end,
	share = function(v) return V[v] end,
	can_heal = function() return HEAL end,
	heal_step = function() heals = heals + 1; V.health = 1 end,
	set_state = function(s) log[#log + 1] = "STATE " .. s end,
	nav = { stop = function() end }, recharge_step = function() return false end,
	game = { player = { combat_mode = 1 } }, combat = {},
	__acx = { sleep = function(ms) T = T + ms / 1000 end, pawait = function() end },
	buffs = { forcing = function() return forced end, forget_levels = function() end, start_force = function() forced = true end },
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
T = T + 400; step(); ok(stopped ~= nil and stopped:find("health", 1, true), "gives up after 5 minutes")
print("after_death", "pass", pass, "fail", fail)
