-- A debuff the game refuses as out of range (0x0550) at some distance isn't cast again on monsters that far;
-- it still is on closer ones. From a log: Incantation of Destructive Curse failed on every monster at 17-29 m.
local src = io.open(arg[1] or "tank/engine.lua"):read("a")
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
local a = src:find("E.reach = {}", 1, true)
local b = src:find("-- The first debuff `o`'s row wants", 1, true)
ok(a ~= nil and b ~= nil, "the reach code is there")
if a then
	local notes = {}
	local env = setmetatable({ E = { note = function(f, ...) notes[#notes + 1] = string.format(f, ...) end } }, { __index = _G })
	assert(load(src:sub(a, b - 1), "reach", "t", env))()
	local E = env.E
	local curse = { id = 5395, name = "Incantation of Destructive Curse" }
	local function mon(d) return { distance = function() return d end } end
	ok(E.within_reach(curse, mon(25)), "not learned yet: cast")
	E.learn_reach(curse, mon(17.5), "failed (0x001D)")
	ok(E.within_reach(curse, mon(25)), "a fizzle teaches nothing")
	E.learn_reach(curse, mon(17.5), "failed (0x0550)")
	ok(not E.within_reach(curse, mon(25)) and not E.within_reach(curse, mon(16)), "out of range at 17.5 m: not cast at 16 m or 25 m")
	ok(E.within_reach(curse, mon(12)), "closer: cast")
	ok(#notes == 1 and notes[1]:find("reaches less than 17 m", 1, true), "said once: " .. tostring(notes[1]))
	E.learn_reach(curse, mon(30), "failed (0x0550)")
	ok(E.reach[5395] == 15.5, "a farther failure doesn't widen it")
end
ok(src:find("debuff_due(on[fam]) and not fellows.peer_debuffed(o.id, fam) and E.within_reach(s, o)", 1, true) ~= nil, "the debuff choice skips what's out of reach")
ok(src:find("E.learn_reach(s, o, why)", 1, true) ~= nil, "a failed debuff teaches it")
print("reach", "pass", pass, "fail", fail)
