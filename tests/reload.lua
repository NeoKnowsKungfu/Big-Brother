-- Two faults from a Conquest log (December 2026):
-- 1. "error in the world.object_created handler: engine:2363: attempt to concatenate string with nil": a monster
--    fought before its name came keeps no name in the fight record, and every corpse that appeared then failed.
-- 2. "Big Brother's monitor: ... ran past its time budget (... in data < read_file < load_files < monitor)": a
--    request from Big Brother can't pause, and it read the route and loot profile again in one go.
local src = io.open(arg[1] or "tank/engine.lua"):read("a")
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end

-- 1 -----------------------------------------------------------------------------------------------------------
do
	local a = src:find("function E.object_removed%(id%)")
	local b = src:find("%-%- Whether a corpse is done with")
	local env = setmetatable({}, { __index = _G })
	env.E = { tally = { kills = 0 }, note = function() end }
	env.ghosts, env.attacked, env.pending_kills, env.ignored, env.dead_ids = {}, {}, {}, {}, {}
	env.__acx = { ipairs = ipairs }
	local W = {}
	env.game = { world = { get = function(_, id) return W[id] end } }
	assert(load(src:sub(a, b - 1), "chunk", "t", env))()
	local E = env.E
	-- Fought with no name, still alive: a corpse of another's kill appears.
	env.attacked[7] = { name = nil, at = os.clock(), place = { cell = 1, x = 0, y = 0, z = 0 } }
	W[50] = { id = 50, class = "Corpse", name = "Corpse of Hell Bovine", position = { cell = 1, x = 0, y = 0, z = 0 } }
	ok(pcall(E.object_created, 50), "a corpse appears while a nameless monster is in the fight record: no error")
	-- It goes (killed by a fellow): its kill waits for a corpse.
	E.object_removed(7)
	W[51] = { id = 51, class = "Corpse", name = "Corpse of Skeletal Hero", position = { cell = 1, x = 0, y = 0, z = 0 } }
	ok(pcall(E.object_created, 51), "a corpse appears while a nameless kill waits: no error")
	-- The name a target is given now: never nil.
	ok(src:find("attacked%[target.id%] = { name = E.target.name", 1, false) ~= nil, "the fight record keeps the target's name (\"a monster\" until the real one comes)")
end

-- 2 -----------------------------------------------------------------------------------------------------------
do
	local a = src:find("function E.read_file%(dir, name%)")
	local b = src:find("\nreturn E", a, true)
	local env = setmetatable({}, { __index = _G })
	local V = { Route = "", LootProfile = "Madoshi-Gear.utl", Meta = "" }
	local reads, spawned, metas = 0, {}, 0
	env.S = { get = function(k) return V[k] end }
	env.E = { note = function() end, on_load_meta = function() metas = metas + 1 end }
	env.files = { data = function(p) reads = reads + 1; if p == "profiles/Madoshi-Gear.utl" or p == "profiles/Other.utl" then return "rules" end end,
		package = function() return nil end }
	local made = 0
	env.lootfile = { load = function(text) made = made + 1; return { count = 36, n = made } end }
	env.navlib = { load = function() return {} end }
	env.walkable = function(r) return r end
	env.route_words = function() return "" end
	env.task = { spawn = function(f) spawned[#spawned + 1] = f end }
	env.__acx = { sleep = function() end, breathe = function() end }
	assert(load(src:sub(a, b), "chunk", "t", env))()
	local E = env.E
	E.load_files()
	ok(reads == 1 and E.profile ~= nil and #spawned == 0, "the first time: read there and then: " .. reads)
	local first = E.profile
	reads = 0
	E.load_files()
	ok(reads == 0 and E.profile == first and #spawned == 1, "again with nothing changed (Big Brother's monitor): no reading in the request, kept, read in a task: " .. reads .. " " .. #spawned)
	E.load_files()
	ok(#spawned == 1, "asked again meanwhile: one re-read, not two")
	spawned[1]()
	ok(reads == 1 and E.profile ~= nil and E.profile ~= first and not E.reloading, "the task reads it again and puts it in use")
	ok(metas == 3, "the meta is still read each time (once a call): " .. metas)
	V.LootProfile = "Other.utl"
	reads, spawned = 0, {}
	E.load_files()
	ok(reads == 1 and #spawned == 0 and E.loaded_profile == "Other.utl", "another loot profile chosen: read there and then")
	V.LootProfile = ""
	E.load_files()
	ok(E.profile == nil, "no loot profile: none in use")
end
print("reload", "pass", pass, "fail", fail)
