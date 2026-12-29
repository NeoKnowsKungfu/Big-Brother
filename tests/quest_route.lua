-- 29 Dec 05:25, Books: the first boss dead, "travelling back to the route", Lifestone Recall to the cows. Tank's own code.
local src = io.open("tank/engine.lua"):read("a")
local function cut(a, b) local i = assert(src:find(a, 1, true), a); return src:sub(i, assert(src:find(b, i + 1, true), b) - 1) end
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
local V, WENT, D = { EnableNav = true, JourneyToRouteMetres = 500 }, nil, 9000
local E = { can = function() return true end, nearest_point = function() return 1 end, route = { points = { { position = { cell = 1 } } } }, stop = function() end }
local env = setmetatable({ E = E, S = { get = function(k) return V[k] end }, route_distance = function() return D end, interrupt_nav = function() return false end,
	set_state = function() end, travel = function(p, why) WENT = why; return true end }, { __index = _G })
if src:find("function E.walks_route", 1, true) then assert(load(cut("function E.walks_route", "\nend\n") .. "\nend", "w", "t", env))() end
assert(load(cut("local far_fails, hunt_tried", "-- How long a corpse is gone back for"), "far", "t", env))()
local function go() WENT = nil; env.far_step(); return WENT end
E.quest = true; ok(go() == nil, "on a quest or a callout: never off to your route")
E.quest, E.errand = false, true; ok(go() == nil, "nor on a trip's fight")
E.errand, E.stay = false, true; ok(go() == nil, "at a daily's spot: not to a route far off")
D = 100; ok(E.walks_route and E.walks_route(), "at a daily's spot: a route right there is walked")
D, E.stay = 9000, false; ok(go() == "back to the route", "hunting for yourself: back to the route as before")
local n = 0; for _ in src:gmatch('S%.get%("EnableNav"%) and E%.route ~= nil and not E%.route_done') do n = n + 1 end
ok(n == 0, "every place that walks the route asks the same: " .. n)
print("quest_route", "pass", pass, "fail", fail)
