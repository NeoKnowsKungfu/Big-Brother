-- Portals learned, by going through them or by examining those in sight (a scan); travel uses them after.
-- Each { name, from, to, min, max }: `to` is where the character landed, or the coordinates the portal itself
-- gives, or nil (one that leads indoors and has not been used); min and max are the levels it takes.
-- Kept for the world, so every character on it shares what one has learned.

local C = require("core")
local P = {}

-- How near a portal the character stands as it takes them, meters; how old a sighting may be, seconds; and
-- how long after a recall began a teleport is put down to that.
local NEAR, FRESH, RECALL = 6, 1.5, 30
local MOST = 500

-- A portal as a line of text, and back: name|from|to|min|max, each place cell,x,y,z.
local function place_text(p)
	return p and p.cell and string.format("%d,%.2f,%.2f,%.2f", p.cell, p.x or 0, p.y or 0, p.z or 0) or ""
end
local function text_place(s)
	local c, x, y, z = string.match(s or "", "^(%d+),([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)$")
	return c and { cell = tonumber(c), x = tonumber(x), y = tonumber(y), z = tonumber(z) } or nil
end
function P.line(k)
	return table.concat({ k.name or "", place_text(k.from), place_text(k.to), tostring(k.min or ""), tostring(k.max or "") }, "|")
end
function P.parse(line)
	local name, from, to, mn, mx = string.match(line, "^([^|]+)|([^|]*)|([^|]*)|([^|]*)|([^|]*)$")
	if name == nil or text_place(from) == nil then
		return nil
	end
	return { name = name, from = text_place(from), to = text_place(to), min = tonumber(mn), max = tonumber(mx), seed = true }
end

-- Portals that come with Big Brother (seen by its players: the Marketplace's, the Subway's), added once a
-- world, so a new player's Big Brain Mode and Go There know them from the start.
local SEED = "portals-seed.txt"
local function seeded(l)
	local ok, done = pcall(function() return store.world.bigbrother_portals_seeded end)
	if ok and done == true then
		return 0
	end
	local text = nil
	pcall(function() text = files.package(SEED) end)
	local added = 0
	for line in string.gmatch(text or "", "[^\r\n]+") do
		local k = P.parse(line)
		if k ~= nil then
			local have = false
			for _, o in ipairs(l) do
				have = have or (o.name == k.name and P.block(o.from) == P.block(k.from))
			end
			if not have and #l < MOST then
				l[#l + 1] = k
				added = added + 1
			end
		end
	end
	pcall(function()
		store.world.bigbrother_portals_seeded = true
		if added > 0 then
			store.world.bigbrother_portals = l
		end
	end)
	return added
end

-- Where the portals Big Brother comes with lead, put back over what was learned of them when that says another
-- dungeon: a landing kept from somewhere else (the Augmentation Realm's portal "led" to the Insatiable Vault, and
-- every trip to Sir Bellas after went another way, and nowhere).
local function repaired(l)
	local text = nil
	pcall(function() text = files.package(SEED) end)
	local fixed = 0
	for line in string.gmatch(text or "", "[^\r\n]+") do
		local k = P.parse(line)
		if k ~= nil and k.to ~= nil then
			for _, o in ipairs(l) do
				if o.name == k.name and P.block(o.from) == P.block(k.from)
					and (o.to == nil or o.to.cell == nil or P.block(o.to) ~= P.block(k.to)) then
					o.to = k.to
					fixed = fixed + 1
				end
			end
		end
	end
	if fixed > 0 then
		pcall(function() store.world.bigbrother_portals = l end)
	end
	return fixed
end

local list = nil
local function all()
	if list == nil then
		local ok, saved = pcall(function() return store.world.bigbrother_portals end)
		list = ok and type(saved) == "table" and saved or {}
		P.seeded = seeded(list)
		P.repaired = repaired(list)
	end
	return list
end

-- Every portal learned, written to a file to share (Big Brother can ship them to everyone).
function P.export()
	local out = {}
	for _, k in ipairs(all()) do
		out[#out + 1] = P.line(k)
	end
	local name = "portals-export.txt"
	files.save_data(name, table.concat(out, "\n") .. "\n")
	return name, #out
end
P.rev = 0
local function save()
	pcall(function() store.world.bigbrother_portals = list end)
	P.changed, P.rev = true, P.rev + 1
end
local function sort()
	C.sort(list, function(a, b) return string.lower(a.name) < string.lower(b.name) end)
end
function P.list()
	return all()
end
function P.reload()
	list, P.scan, P.changed = nil, nil, true
end
function P.remove(k)
	for i, o in ipairs(all()) do
		if o == k then
			table.remove(list, i)
			save()
			return
		end
	end
end

local function plain(p)
	return p ~= nil and p.cell ~= nil and { cell = p.cell, x = p.x, y = p.y, z = p.z } or nil
end
function P.block(p)
	return p ~= nil and p.cell ~= nil and math.floor(p.cell / 0x10000) or nil
end

-- Whether two places are one spot.
function P.same(a, b)
	return a ~= nil and b ~= nil and a.cell ~= nil and P.block(a) == P.block(b)
		and (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2 < 16
end

-- A dungeon's way out, from Big Brother's own portal data (every portal it has seen or used, the most up to date
-- there is), and those in view now: one named Surface (or Exit) there first, else one there that leads outdoors.
-- Answers { spot =, name = } or nil. (24 Dec, 05:34: tusks and pincers drop near a dungeon's end, by its Surface
-- portal; the scripts' own spots were short of it.)
local function outdoors(to)
	return to ~= nil and ((to.cell ~= nil and to.cell % 0x10000 < 0x100) or (to.cell == nil and to.ns ~= nil))
end
function P.exit_of(at)
	local b = P.block(at)
	if b == nil then
		return nil
	end
	local best, rank = nil, 9
	local function consider(name, from, to)
		if from == nil or P.block(from) ~= b then
			return
		end
		local n = string.lower(tostring(name or ""))
		local r = (string.find(n, "surface", 1, true) and 1) or (string.find(n, "exit", 1, true) and 2) or (outdoors(to) and 3) or nil
		if r ~= nil and r < rank then
			best, rank = { spot = from, name = name }, r
		end
	end
	for _, k in ipairs(all()) do
		consider(k.name, k.from, k.to)
	end
	pcall(function()
		for _, o in ipairs(game.world:find({ class = "Portal", limit = 50 })) do
			consider(o.name, plain(o.position), nil)
		end
	end)
	-- And Pyreal's store's: the dungeon's portals, its hints too (a dungeon's Surface is where it always was).
	for _, e in ipairs(P.pyreal_page and P.pyreal_page({ landblock = b, limit = 50 }) or {}) do
		if e.retired == nil then
			consider(e.name, plain(e.from), plain(e.to))
		end
	end
	return best
end

-- Whether the character is of a level the portal takes.
function P.lets(k)
	local level = game.player.level or 1
	return level >= (k.min or 0) and ((k.max or 0) <= 0 or level <= k.max)
end

local function known(name, at)
	for _, k in ipairs(all()) do
		if k.name == name and P.same(k.from, at) then
			return k
		end
	end
	return nil
end

function P.has(name, at)
	return known(name, at) ~= nil
end
function P.put_back(l)
	list = l
	save()
end
-- A name the server has given a portal or a dungeon, and its old one, either way round; or nil. (knowledge.txt's `renamed`.)
function P.other_name(name)
	local t = require("kb").shipped().renamed
	return t[string.lower(P.short(name or ""))]
end
-- Portals the live info has and you haven't learned: added, as the shipped ones were. One you know stays as you know it.
function P.add_live(new)
	local n = 0
	for _, k in ipairs(new or {}) do
		local have = known(k.name, k.from)
		if have ~= nil and k.min ~= nil and have.min ~= k.min then
			-- (The level it takes, changed since.)
			have.min = k.min
			n = n + 1
		end
		if have ~= nil and (have.to == nil or have.to.cell == nil) and k.to ~= nil then
			-- (Scanned, never taken: where it leads, now said.)
			have.to, have.min, have.max = k.to, have.min or k.min, have.max or k.max
			n = n + 1
		elseif have == nil then
			list[#list + 1] = { name = k.name, from = k.from, to = k.to, min = k.min, max = k.max, seed = true }
			n = n + 1
		end
	end
	if n > 0 then
		sort()
		save()
	end
	return n
end

-- The learned portal whose name has `word`, one the character can get to and may use; or nil. Of several, the
-- one named just that, then the shortest name.
function P.called(word, market)
	local best, rank = nil, nil
	local here = P.block(game.player.position)
	for _, k in ipairs(all()) do
		local short = string.lower(P.short(k.name))
		local from = P.block(k.from)
		if string.find(short, word, 1, true) and P.lets(k) and (from == market or from == here) then
			local n = short == word and 0 or #short
			if rank == nil or n < rank then
				best, rank = k, n
			end
		end
	end
	return best
end

-- A portal's name without what every one says.
function P.short(name)
	local s = string.gsub(name or "", "^Portal to ", "")
	return (string.gsub(string.gsub(s, " Portal$", ""), "^the ", ""))
end

local function near_portal()
	local o = game.world:first({ class = "Portal", within = NEAR, sort = "distance" })
	local unsure = false
	local ok, about = pcall(function() return game.world:find({ class = "Portal", within = NEAR, sort = "distance", limit = 3 }) end)
	for _, x in ipairs(ok and about or {}) do
		if o ~= nil and x.class == "Portal" and x.id ~= o.id and x.name ~= o.name and (x:distance() or 99) < (o:distance() or 0) + 1 then
			unsure = true
		end
	end
	if o ~= nil and o.position ~= nil and (o.name or "") ~= "" and not string.find(string.lower(o.name), "gateway", 1, true) then
		return { name = o.name, at = plain(o.position), seen = os.clock(), unsure = unsure }
	end
	return nil
end

local last, taken, recalled_at = nil, nil, -100

-- A recall, begun by the character: the teleport that follows is not the portal's it happens to stand by.
C.on("chat.line", function(e)
	if e.kind == "tell" or e.kind == "speech" then
		return
	end
	local low = string.lower(e.text or "")
	local me = string.lower(game.player.name or "\1")
	if string.find(low, me, 1, true) and (string.find(low, "recall", 1, true) or string.find(low, "marketplace", 1, true)) then
		recalled_at = os.clock()
	end
end)

-- The portal the character stood by when it last went into portal space: { name, unsure, when }, or nil.
P.entered = nil
C.on("session.portal_enter", function()
	taken = nil
	P.entered = nil
	if C.loaded and not C.recalling then
		local n = near_portal()
		P.entered = n and { name = n.name, at = n.at, unsure = n.unsure, when = os.clock() } or nil
	end
	if C.loaded and not C.recalling and os.clock() - recalled_at > RECALL then
		local p = near_portal() or (last ~= nil and os.clock() - last.seen <= FRESH and last) or nil
		taken = p
	end
	recalled_at = -100
end)

C.on("session.portal_exit", function()
	local p = taken
	taken, last = nil, nil
	-- (The server's "is recalling" line can come after the recall has begun: kept past it, the next portal taken passed for
	-- the recall. 1 Jan 23:11: /mp, then the Marketplace's Yaraq portal, never counted as the last one taken.)
	recalled_at = -100
	if p == nil or not C.loaded then
		return
	end
	C.spawn("portals", function()
		task.sleep(1500)
		local to = plain(game.player.position)
		if to ~= nil then
			-- Where Portal Recall now takes the character. (Two portals side by side: which it was isn't sure, where it led is.)
			store.character.bigbrother_through = { name = p.name, to = to, when = os.time() }
		end
		if to == nil or not C.in_world() or C.S.learn_portals == false then
			return
		end
		local k = known(p.name, p.at)
		if p.unsure then
			-- Two stood side by side: which it was is not certain.
			return
		elseif k ~= nil and k.to ~= nil and k.to.cell ~= nil and P.block(k.to) ~= P.block(to)
			and (k.to.cell % 0x10000 >= 0x100 or to.cell % 0x10000 >= 0x100) then
			-- Into another dungeon than it leads to: a portal's way doesn't change, so what's known is kept. (Written
			-- over, the Augmentation Realm's portal "led" to the Insatiable Vault, and no trip to Sir Bellas took it again.)
			P.strayed = { name = p.name, to = to, when = os.clock() }
			C.info("Portals: %s put you somewhere it doesn't lead; what's known of it is kept.", p.name)
			return
		elseif k ~= nil then
			-- Where it leads is brought up to date.
			k.to = to
			save()
			return
		elseif #list >= MOST then
			return
		end
		table.insert(list, { name = p.name, from = p.at, to = to })
		sort()
		save()
		C.info("Learned a portal: %s. Travel can use it from now on.", p.name)
	end)
end)

-- Pyreal's own portal store (nav.known_portals): every portal the client has learned by using it (by hand, by a
-- journey, by RynthAI), and those the world's server publishes, with where each sends you. Big Brother's own data
-- stays first (it's what you and it have been through); Pyreal's fills what it lacks: a portal it hasn't been
-- through yet, and where one it knows sends you. (25 Dec: "the game tells it the destination for all portals".)
-- Hints (the era's package, retail's world) are only used for a dungeon's way out, never added.
P.PYREAL_MOST = 1500
local function pyreal_page(filter)
	if nav == nil or nav.known_portals == nil then
		return {}
	end
	local ok, list = pcall(nav.known_portals, filter)
	return ok and type(list) == "table" and list or {}
end
P.pyreal_page = pyreal_page
P.from_pyreal = { added = 0, filled = 0, at = nil }
function P.take_pyreal()
	local l = all()
	local added, filled, from = 0, 0, 1
	repeat
		local page = pyreal_page({ from = from, limit = 100 })
		for _, e in ipairs(page) do
			local f, t = plain(e.from), plain(e.to)
			if e.name ~= nil and f ~= nil and e.retired == nil and (e.source == "learned" or e.source == "published") then
				local k = known(e.name, f)
				if k ~= nil then
					if t ~= nil and (k.to == nil or k.to.cell == nil) then
						k.to, k.by_pyreal = t, e.source
						filled = filled + 1
					end
					if k.min == nil and e.min_level ~= nil then
						k.min = e.min_level
					end
					if k.max == nil and e.max_level ~= nil then
						k.max = e.max_level
					end
				elseif t ~= nil and added < P.PYREAL_MOST and #l < MOST then
					table.insert(l, { name = e.name, from = f, to = t, min = e.min_level, max = e.max_level, by_pyreal = e.source })
					added = added + 1
				end
			end
		end
		from = from + 100
		task.sleep(0)
		C.breathe(1)
	until #page < 100 or from > 3000
	if added > 0 or filled > 0 then
		sort()
		save()
	end
	P.from_pyreal = { added = P.from_pyreal.added + added, filled = P.from_pyreal.filled + filled, at = os.time() }
	if added > 0 or filled > 0 then
		C.info("Portals: %d from Pyreal's own store, and where %d of Big Brother's own lead.", added, filled)
	end
	return added, filled
end
-- Once in the world, and every 20 minutes (Pyreal learns as you go).
C.on("session.login", function()
	C.spawn("portals from Pyreal", function()
		task.sleep(15000)
		while true do
			if C.in_world() then
				pcall(P.take_pyreal)
			end
			task.sleep(20 * 60 * 1000)
		end
	end)
end)

-- The last portal the character took and where it landed them (where Portal Recall goes): { name, to }, or nil.
function P.through()
	local t = store.character.bigbrother_through
	return type(t) == "table" and t.to ~= nil and t or nil
end

-- The scan -----------------------------------------------------------------------------------------

-- AppraisalPortalDestination (the Destination an examined portal shows), and the levels it takes.
local DESTINATION, MIN, MAX = 38, 86, 87
-- Times a portal that gives no answer is asked.
local ASKS = 3

-- nil, or the scan under way: { block, found, hidden, done, asked }.
P.scan = nil

local function note(o, a)
	local V = require("travel")
	local at = plain(o.position)
	if at == nil then
		return false
	end
	local strings, ints = a.strings or {}, a.ints or {}
	local to = V.read(strings[DESTINATION])
	local k = known(o.name, at)
	if k == nil then
		if #list >= MOST then
			return false
		end
		k = { name = o.name, from = at }
		table.insert(list, k)
	end
	k.min, k.max = ints[MIN], ints[MAX]
	-- Where the character itself has landed is surer than what the portal says.
	if to ~= nil and (k.to == nil or k.to.cell == nil) then
		k.to = { ns = to.ns, ew = to.ew }
	end
	return true, k.to ~= nil
end

local function step(scan)
	for _, o in ipairs(game.world:find({ class = "Portal", sort = "distance", limit = 100 })) do
		local name = o.name or ""
		if not scan.done[o.id] and name ~= "" and o.position ~= nil then
			if string.find(string.lower(name), "gateway", 1, true) then
				scan.done[o.id] = true
			else
				local ok, a = pawait(act.appraise(o.id))
				if P.scan ~= scan or P.block(game.player.position) ~= scan.block then
					return
				end
				scan.asked[o.id] = (scan.asked[o.id] or 0) + 1
				if ok and type(a) == "table" and a.success ~= false then
					scan.done[o.id] = true
					local took, leads = note(o, a)
					if took then
						scan.found = scan.found + 1
						scan.hidden = scan.hidden + (leads and 0 or 1)
						scan.dirty = true
					end
				elseif scan.asked[o.id] >= ASKS then
					scan.done[o.id] = true
					scan.silent = scan.silent + 1
				end
				P.changed = true
				task.sleep(250)
			end
		end
	end
end

local function keep(scan)
	if scan.dirty then
		scan.dirty = false
		sort()
		save()
	end
end

function P.scan_words()
	local s = P.scan or P.scanned
	if s == nil then
		return "Press Scan Portals, then walk around. Big Brother reads each portal it sees."
	end
	return string.format("%s: %d portals, %d with coordinates%s", P.scan and "Scanning" or "Last scan", s.found, s.found - s.hidden,
		s.silent > 0 and string.format(", %d gave no answer", s.silent) or "")
end

-- Starts a scan, or ends the one under way. It ends by itself when the character leaves the place.
function P.toggle_scan()
	if P.scan ~= nil then
		P.scan = nil
		P.changed = true
		return
	end
	if not C.in_world() or P.block(game.player.position) == nil then
		C.say("Log in first.")
		return
	end
	local scan = { block = P.block(game.player.position), found = 0, hidden = 0, silent = 0, done = {}, asked = {} }
	local outside = game.player.position.cell % 0x10000 < 0x100
	all()
	P.scan, P.changed = scan, true
	C.say("Scanning portals. Walk past each one without touching it, on every floor; press Stop Scan when done.")
	C.spawn("portals", function()
		while P.scan == scan and C.in_world() do
			local here = P.block(game.player.position)
			if outside and here ~= nil and game.player.position.cell % 0x10000 < 0x100 then
				-- Outdoors a walk crosses landblocks.
				scan.block = here
			elseif here ~= nil and here ~= scan.block then
				break
			end
			local ok, err = pcall(step, scan)
			if not ok then
				C.say("The portal scan stopped: %s.", tostring(err))
				break
			end
			keep(scan)
			task.sleep(700)
		end
		if C.in_world() then
			keep(scan)
		end
		if P.scan == scan then
			P.scan = nil
		end
		P.scanned, P.changed = scan, true
		C.say("Portal scan done: %d portals, %d with coordinates to travel by.", scan.found, scan.found - scan.hidden)
	end)
end

-- Looked for twice a second.
function P.watch()
	if C.loaded and C.in_world() and C.S.learn_portals ~= false then
		last = near_portal() or last
	end
end

return P
