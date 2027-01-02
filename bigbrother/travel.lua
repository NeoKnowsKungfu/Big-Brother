-- Getting anywhere: Pyreal's own journeys (walking and the portals it knows), and where they find no
-- way, the character's recalls and the Town Network first.

local C = require("core")
local R = require("restock")
local TOWNS = require("towns")
local P = require("portals")
local V = {}

-- Metres to a map unit; seconds a metre of walking takes; a recall and the Town Network's walk, in seconds.
local UNIT, PER_METRE, RECALL, NETWORK = 240, 1.3 / 5, 25, 90
-- A journey this long is worth comparing with the Town Network.
local LONG = 240

-- Map coordinates of an outdoor place, or nil.
function V.coords(p)
	if p == nil then
		return nil
	elseif p.at ~= nil then
		-- A place indoors, whose building stands here.
		return p.at.ns, p.at.ew
	elseif p.ns ~= nil and p.ew ~= nil then
		return p.ns, p.ew
	elseif p.cell == nil or p.cell % 0x10000 >= 0x100 then
		return nil
	end
	local block = math.floor(p.cell / 0x10000)
	return ((block % 0x100) * 192 + p.y) / UNIT - 101.95, (math.floor(block / 0x100) * 192 + p.x) / UNIT - 101.95
end

-- Seconds to walk straight from one place to another, or nil where either is indoors.
local function walk(a, b)
	local n1, e1 = V.coords(a)
	local n2, e2 = V.coords(b)
	if n1 == nil or n2 == nil then
		return nil
	end
	return math.sqrt((n1 - n2) ^ 2 + (e1 - e2) ^ 2) * UNIT * PER_METRE
end

-- Seconds walking from one place to another, or nil when one is indoors.
V.seconds = walk

-- Map coordinates for reckoning a way: outdoors as V.coords; inside a building, the building's spot on the
-- landscape; inside a known dungeon, its entrance. Nil where that can't be told.
local function reckon(p)
	local ns, ew = V.coords(p)
	if ns ~= nil or p == nil or p.cell == nil then
		return ns, ew
	end
	local block = math.floor(p.cell / 0x10000)
	-- (The Marketplace stands nowhere on the land. The Temple at Neftet has its landblock number, and by the place list the
	-- Marketplace stood there: 31 Dec 07:50, a trip to Neftet went round by "/mp, Trade Depot, The Marketplace of Dereth".)
	if block == R.MARKET then
		return nil
	end
	local ok, dg = pcall(function() return require("stalk").dungeon_of(block) end)
	if ok and dg then
		return dg.ns, dg.ew
	elseif ok and dg == false then
		-- (A building stands on the land at its own landblock's spot; a dungeon the list lacks doesn't.)
		local SK, x, y = require("stalk"), p.x or 0, p.y or 0
		if p.cell % 0x10000 >= 0x100 and (x < 0 or x > 192 or y < 0 or y > 192
			or SK.buildings ~= nil and not SK.is_building(block) and not require("world").house(p)) then
			return nil
		end
		return ((block % 0x100) * 192 + (p.y or 0)) / UNIT - 101.95, (math.floor(block / 0x100) * 192 + (p.x or 0)) / UNIT - 101.95
	end
	return nil
end
V.reckon = reckon
-- Seconds walking from one place to another, reckoned (see reckon); nil where either can't be placed.
local function walk_far(a, b)
	local n1, e1 = reckon(a)
	local n2, e2 = reckon(b)
	if n1 == nil or n2 == nil then
		return nil
	end
	return math.sqrt((n1 - n2) ^ 2 + (e1 - e2) ^ 2) * UNIT * PER_METRE
end
-- (How far off a place is, in seconds of walking as reckoned; nil when it can't be told.)
function V.far(a, b)
	return walk_far(a, b)
end
-- The landblock of a place, from its cell or its coordinates.
local function block_of(p)
	if p == nil then
		return nil
	elseif p.cell ~= nil then
		return math.floor(p.cell / 0x10000)
	elseif p.ns ~= nil and p.ew ~= nil then
		local x, y = (p.ew + 101.95) * UNIT, (p.ns + 101.95) * UNIT
		return math.floor(x / 192) * 0x100 + math.floor(y / 192)
	end
	return nil
end

-- Where a learned portal leads, for reckoning: where it took a character, the coordinates it shows, or the
-- town its name names ("Portal to Ayan Baqur").
local function lands(k)
	if k.to ~= nil then
		return k.to
	end
	local ok, town = pcall(function() return require("stalk").town_named(P.short(k.name)) end)
	return ok and town and { ns = town.ns, ew = town.ew } or nil
end

-- Seconds: to walk to a portal in the landblock you're in (any floor), and for a recall with the walk after it.
local TO_PORTAL, MARKET_WALK, HOPS = 25, 45, 3
-- The Facility Hub by the gem its quests' givers hand out (Facility Hub Portal Gem, used from the pack, over and over): first, before the Marketplace, the Town Network and its portal there. (1 Jan:
-- "use the gem first when needing to travel to the facility hub and then fallback to the portal in the town network".)
V.HUB_BLOCK, V.HUB_GEM = 0x8A02, "Facility Hub Portal Gem"
V.HUB_AT = { cell = 0x8A020212, x = 58.64, y = -89.92, z = 6 }
V.hub_failed = -1e9 -- (not tried again for five minutes once it didn't work)
function V.hub_gem()
	if os.clock() - V.hub_failed < 300 or (game.player.level or 1) < 10 or P.block(game.player.position) == V.HUB_BLOCK then
		return nil
	end
	local ok, list = pcall(game.inventory.items)
	for _, it in ipairs(ok and type(list) == "table" and list or {}) do
		if it.name == V.HUB_GEM then
			return it
		end
	end
	return nil
end
-- To the Hub by it. In C.run. True once there; false and why (and the old way is taken).
function V.by_hub_gem()
	local it = V.hub_gem()
	if it == nil then
		return false, "no " .. V.HUB_GEM
	end
	C.info("Travel: using your %s.", V.HUB_GEM)
	-- (Its cooldown is half a minute: used a moment ago, waited out.)
	local wait = 31 - (os.clock() - (V.hub_used or -1e9))
	if wait > 0 then
		C.wait_for(function() return C.cancelled end, wait)
	end
	if C.cancelled then
		return false, "cancelled"
	end
	local ok, why = C.recall(function() return pawait(act.use(it.id)) end, 20)
	if C.cancelled then
		return false, "cancelled"
	elseif ok and P.block(game.player.position) == V.HUB_BLOCK then
		V.hub_used = os.clock()
		return true
	end
	V.hub_failed = os.clock()
	C.say("Travel: the %s didn't take you there (%s); going by the Town Network.", V.HUB_GEM, tostring(ok and "it led elsewhere" or why))
	return false, tostring(why)
end
-- The quickest chain of learned portals to `place`: from here, or from the Marketplace (/mp), and on through the
-- portals where those lead (the Subway's, say), up to HOPS of them. Answers { chain = { portal, ... }, seconds },
-- or nil.
function V.chain(place)
	local here = P.block(game.player.position)
	local goal = block_of(place)
	-- The landblocks you can stand in, and how: { seconds, chain }.
	local reach = {}
	if here ~= nil then
		reach[here] = { s = 0, chain = {} }
	end
	if reach[R.MARKET] == nil then
		reach[R.MARKET] = { s = RECALL + MARKET_WALK - TO_PORTAL, chain = {} }
	end
	local mb = V.mansion_block()
	if mb ~= nil and reach[mb] == nil then
		reach[mb] = { s = RECALL + MARKET_WALK - TO_PORTAL, chain = {} }
	end
	-- (The Facility Hub by its gem, from wherever you are.)
	if reach[V.HUB_BLOCK] == nil and V.hub_gem() ~= nil then
		local p = game.player.position
		local gem = { name = "your " .. V.HUB_GEM, gem = true, from = { cell = p.cell, x = p.x, y = p.y, z = p.z }, to = V.HUB_AT }
		reach[V.HUB_BLOCK] = { s = RECALL + 5, chain = { gem } }
	end
	local ports = {}
	for _, k in ipairs(P.list()) do
		local to = lands(k)
		if to ~= nil and k.from ~= nil and P.lets(k) then
			ports[#ports + 1] = { k = k, to = to, from = P.block(k.from), lands = block_of(to) }
		end
	end
	local best, used = nil, {}
	-- (A round reaches from where the last one got to, a copy: reaching into the same table, a portal checked
	-- before the one that leads to its landblock was marked used without being tried. "Portal to Facility Hub" comes
	-- before "Portal to Town Network" by name, so the Facility Hub was never reached by /mp and the Town Network.)
	local frontier = {}
	for b, r in pairs(reach) do
		frontier[b] = r
	end
	for _ = 1, HOPS do
		local next_reach = {}
		for i, p in ipairs(ports) do
			if i % 50 == 0 then
				C.breathe(0.5)
			end
			local r = frontier[p.from]
			if r ~= nil and not used[p.k] then
				used[p.k] = true
				local s = r.s + TO_PORTAL
				local chain = {}
				for j, c in ipairs(r.chain) do
					chain[j] = c
				end
				chain[#chain + 1] = p.k
				-- From where it lands to the place.
				-- (Landing in the place's own landblock: the walk from where it lands, not a flat half minute; in a
				-- dungeon the drop can be the far end from where you're going.)
				local after = nil
				if goal ~= nil and p.lands == goal then
					if p.to.cell ~= nil and place.cell ~= nil and p.to.x ~= nil and place.x ~= nil then
						after = 10 + math.sqrt((p.to.x - place.x) ^ 2 + (p.to.y - place.y) ^ 2 + ((p.to.z or 0) - (place.z or 0)) ^ 2) * PER_METRE
					else
						after = 30
					end
				else
					after = walk_far(p.to, place)
				end
				if after ~= nil and (best == nil or s + after < best.seconds) then
					best = { chain = chain, seconds = s + after }
				end
				if p.lands ~= nil and (reach[p.lands] == nil or reach[p.lands].s > s + 5) then
					local nr = { s = s + 5, chain = chain }
					reach[p.lands] = nr
					next_reach[p.lands] = nr
				end
			end
		end
		frontier = next_reach
		if next(frontier) == nil then
			break
		end
	end
	return best
end

-- A chain in words: "/mp, Portal to Abandoned Mines, Portal to Ayan Baqur".
function V.chain_words(c)
	local out = {}
	if c.chain[1] ~= nil and P.block(c.chain[1].from) ~= P.block(game.player.position) then
		out[1] = (V.mansion_block() ~= nil and P.block(c.chain[1].from) == V.mansion_block()) and "/hom" or "/mp"
	end
	for _, k in ipairs(c.chain) do
		out[#out + 1] = k.name
	end
	return table.concat(out, ", ")
end

-- The town of the Town Network nearest a place: its portal's name and the seconds there by it, or nil.
function V.town(place)
	local best, name = nil, nil
	for _, t in ipairs(TOWNS) do
		local s = walk_far({ ns = t[2], ew = t[3] }, place)
		if s ~= nil and (best == nil or s < best) then
			best, name = s, t[1]
		end
	end
	return name, best and best + RECALL + NETWORK
end

-- What Pyreal's plan would take, reckoned as Big Brother reckons its own ways: each walk at a walking pace, each
-- recall and portal its usual time; the more of that and Pyreal's own figure. Pyreal plans with your recalls and
-- the portals it knows, and put a low time on "/ls, then a 5.2 km run to a portal": taken on its word, the coin
-- run and the John Loop ran off from your lifestone instead of /mp and the Town Network.
function V.plan_seconds(plan)
	local said = tonumber(plan and plan.seconds)
	if said == nil then
		return nil
	end
	local from, own = game.player.position, 0
	for _, leg in ipairs(plan.legs or {}) do
		local to = leg.to
		if type(to) == "table" and to.position ~= nil then
			to = to.position
		end
		if leg.kind == "walk" or leg.kind == "door" or leg.kind == "drop" then
			local s = (to ~= nil and from ~= nil) and walk_far(from, to) or nil
			if s == nil then
				return said
			end
			own = own + s
		elseif leg.kind == "recall" then
			own = own + RECALL
		else
			own = own + 10
		end
		if to ~= nil then
			from = to
		end
	end
	return math.max(said, own)
end

-- Seconds a plan takes to get into the Town Network, or nil when it doesn't go through it (or you're in it). (2 Jan 00:27:
-- "BB ran to a couple of places including running to redspire only to take a town network portal? It's always going to be
-- faster to do a /mp and take the town network portal directly behind the MP portal drop".)
V.NETWORK_BLOCK, V.MP_NETWORK = 7, RECALL + 25
function V.network_reach(plan)
	local from, own = game.player.position, 0
	local here = P.block(from)
	if here == nil or here == V.NETWORK_BLOCK then
		return nil
	end
	for _, leg in ipairs(plan and plan.legs or {}) do
		local to = type(leg.to) == "table" and (leg.to.position or leg.to) or nil
		if leg.kind == "portal" then
			own = own + 10
			if to ~= nil and P.block(to) == V.NETWORK_BLOCK or string.find(tostring(leg.name or ""), "Town Network", 1, true) then
				return own
			end
		elseif leg.kind == "recall" then
			own = own + RECALL
		else
			-- (Between places that can't be reckoned: as if on foot for a while.)
			own = own + (to ~= nil and from ~= nil and (walk_far(from, to) or (P.block(from) == P.block(to) and 10)) or 30)
		end
		from = to or from
	end
	return nil
end
-- What's left of a walk under way, reckoned from where you stand, once every portal and recall of its plan is behind it:
-- seconds, or nil. (1 Jan 23:12: Portal Recall "to 1.3 km from the pet shop" put him back in Yaraq, 16 km off. By the
-- clock there were five minutes left of it, and every other way looked slower.)
function V.left_from_here(plan, arrivals, place)
	local hops = 0
	for _, leg in ipairs(plan and plan.legs or {}) do
		hops = hops + ((leg.kind == "portal" or leg.kind == "recall" or leg.kind == "hand_back") and 1 or 0)
	end
	local been = C.arrivals() - arrivals
	return been > 0 and been >= hops and walk_far(game.player.position, place) or nil
end
-- Whether a plan counts on Portal Recall landing somewhere other than where the last portal you took left you.
function V.recall_off(plan)
	local last = P.through and P.through() or nil
	if last == nil or last.to == nil then
		return false
	end
	for _, leg in ipairs(plan and plan.legs or {}) do
		local said = string.lower(tostring(leg.name or "") .. " " .. tostring(leg.recall or ""))
		if leg.kind == "recall" and string.find(said, "portal recall", 1, true) and not string.find(said, "primary", 1, true) and not string.find(said, "secondary", 1, true) then
			local to = type(leg.to) == "table" and (leg.to.position or leg.to) or nil
			if to ~= nil and to.cell ~= nil and P.block(to) ~= P.block(last.to) then
				return true
			end
		end
		if leg.kind == "portal" then
			-- (One taken on the way first: the recall goes there by then.)
			return false
		end
	end
	return false
end

-- The ways to a better place to start from, the quickest first: names of HUB's, or portals the player has
-- shown. `tried` holds those already used. Answers them, and the seconds the best is reckoned at.
local GUESS = { network = 500, lifestone = 600 }
-- Whether you're inside the dungeon (not a building) that `place` is in.
function V.inside_goal(place)
	local here = P.block(game.player.position)
	local p0 = game.player.position
	if here ~= nil and place ~= nil and place.cell ~= nil and here == P.block(place) and p0 ~= nil and p0.cell ~= nil and p0.cell % 0x10000 >= 0x100 then
		local okb, building = pcall(function() return require("stalk").is_building(here) end)
		return not (okb and building)
	end
	return false
end
-- Where the character's recalls land, as Pyreal's store knows them (nav.recalls: learned from their uses and from
-- the ties that set them): by "lifestone" (the /ls command), "marketplace", and a recall spell's name ("Lifestone
-- Recall", "Portal Recall"). Used where Big Brother hasn't learned one itself; the Lifestone Recall spell's and
-- /ls's are never taken for each other.
function V.pyreal_recalls()
	if nav == nil or nav.recalls == nil then
		return {}
	end
	local ok, list = pcall(nav.recalls)
	local out = {}
	for _, r in ipairs(ok and type(list) == "table" and list or {}) do
		local key = tostring(r.recall or "")
		local id = tonumber(string.match(key, "^spell (%d+)$"))
		if id ~= nil then
			local okn, sp = pcall(magic.spell, id)
			key = okn and type(sp) == "table" and sp.name or key
		end
		if type(r.to) == "table" and r.to.cell ~= nil then
			out[key] = { cell = r.to.cell, x = r.to.x, y = r.to.y, z = r.to.z }
		end
	end
	return out
end

function V.hubs(place, tried)
	local out, better = {}, math.huge
	-- Inside the dungeon you're going to: walked, nothing else. Out by its Surface portal and back in by the
	-- entrance looked quicker (the drop "30 seconds" from anywhere inside), and a tusk's step ran out of the dungeon.
	-- Never out and back in, even when no walk there can be planned: you're in the dungeon, and Pyreal's patrol (or
	-- the step) takes it from there. (Out and in recalled you to the Marketplace from inside the Augmentation Realm.)
	if V.inside_goal(place) then
		return {}, math.huge
	end
	local function add(key, seconds, guess)
		if not tried[type(key) == "table" and "chain" or key] and (seconds or guess) ~= nil then
			table.insert(out, { key = key, seconds = seconds or guess })
			better = math.min(better, seconds or math.huge)
		end
	end
	local _, by_town = V.town(place)
	-- (What Big Brother hasn't learned itself, from Pyreal's store.)
	local pr = (C.S.lifestone == nil or C.S.ls_tie == nil or not (P.through and P.through())) and V.pyreal_recalls() or {}
	local lifestone = C.S.lifestone or pr["lifestone"]
	local ls = lifestone ~= nil and walk_far(lifestone, place) or nil
	add("network", by_town, GUESS.network)
	add("lifestone", ls and ls + RECALL, GUESS.lifestone)
	-- The Lifestone Recall spell's lifestone (the one tied to), which may not be the one /ls and dying take you to.
	local ls_tie = C.S.ls_tie or pr["Lifestone Recall"]
	if ls_tie ~= nil then
		local tie = walk_far(ls_tie, place) or (place.cell ~= nil and P.block(ls_tie) == P.block(place) and 30) or nil
		add("ls_spell", tie and tie + RECALL + 5)
	end
	-- Portal Recall: back to where the last portal taken landed (the same reckoning as Big Brain Mode's).
	local last = P.through and P.through() or nil
	if last == nil and pr["Portal Recall"] ~= nil then
		last = { name = "Portal Recall", to = pr["Portal Recall"] }
	end
	if last ~= nil and last.to ~= nil then
		local by = walk_far(last.to, place) or (place.cell ~= nil and P.block(last.to) == P.block(place) and 30) or nil
		add("portal_recall", by and by + RECALL + 5)
	end
	-- Learned portals, one after another (the Marketplace's, the Subway's): the quickest chain.
	if not tried.chain then
		local c = V.chain(place)
		if c ~= nil then
			c.key = "chain"
			add(c, c.seconds)
		end
	end
	table.sort(out, function(a, b) return a.seconds < b.seconds end)
	local keys = {}
	for i, h in ipairs(out) do
		keys[i] = h.key
	end
	return keys, better
end

-- Where a portal has put you and no way led on to the place from there (a town on a mountain top, say): a way that ends there
-- again is no way. `dead`: those spots. Of a plan's legs, a chain of portals or the Portal Recall.
V.DEAD_NEAR = 80
function V.dead_end(dead, p)
	if #dead == 0 or p == nil or p.cell == nil then
		return false
	end
	local ST = require("step")
	local a = ST.meters(p)
	for _, q in ipairs(dead) do
		local b = ST.meters(q)
		if P.block(p) == P.block(q) or a ~= nil and b ~= nil and p.cell % 0x10000 < 0x100 and q.cell % 0x10000 < 0x100
			and (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 < V.DEAD_NEAR ^ 2 then
			return true
		end
	end
	return false
end
function V.plan_dead(dead, plan)
	local last = nil
	for _, leg in ipairs(#dead > 0 and plan and plan.legs or {}) do
		if leg.kind == "portal" or leg.kind == "recall" then
			last = type(leg.to) == "table" and (leg.to.position or leg.to) or nil
		end
	end
	return V.dead_end(dead, last)
end
function V.hubs_alive(dead, hubs)
	if #dead == 0 then
		return hubs
	end
	local out = {}
	for _, h in ipairs(hubs) do
		local to = nil
		if type(h) == "table" then
			local k = h.chain ~= nil and h.chain[#h.chain] or h
			to = k.to
		elseif h == "portal_recall" then
			local last = P.through and P.through() or nil
			to = last and last.to
		end
		if not V.dead_end(dead, to) then
			out[#out + 1] = h
		end
	end
	return out
end

local HUB = {}
function HUB.lifestone()
	C.info("Travel: recalling to your lifestone first.")
	local ok, why = C.recall(function() return C.type("/ls") end)
	if ok then
		local p = game.player.position
		C.S.lifestone = p and { cell = p.cell, x = p.x, y = p.y, z = p.z } or C.S.lifestone
		C.save()
	end
	return ok, why
end
-- Where the Lifestone Recall spell has just taken the character, kept.
function V.learn_tie()
	local p = game.player.position
	if p ~= nil and p.cell ~= nil then
		C.S.ls_tie = { cell = p.cell, x = p.x, y = p.y, z = p.z }
		C.save()
	end
end
function HUB.portal_recall()
	C.info("Travel: casting Portal Recall first.")
	return R.cast_recall(R.PORTAL_RECALL)
end
-- Where the Lifestone Recall spell goes, found out by casting it (when it isn't known and the way is long):
-- the character is there afterwards, and it is noted. Answers whether it went.
function V.probe_tie()
	if C.S.ls_tie ~= nil then
		return false
	end
	C.info("Travel: casting Lifestone Recall once, to learn where it goes.")
	local ok = HUB.ls_spell()
	return ok
end
-- The game's own words about lifestones: attuning (where you come back to life) and linking (where the Lifestone
-- Recall spell goes), each noted where the character stands.
C.on("chat.line", function(e)
	local t = string.lower(e.text or "")
	local p = game.player.position
	if p == nil or p.cell == nil or not string.find(t, "life ?stone") then
		return
	end
	local here = { cell = p.cell, x = p.x, y = p.y, z = p.z }
	-- ("You must have linked with a lifestone in order to recall to it!": a refusal, not a link.)
	if string.find(t, "must have", 1, true) then
		return
	elseif string.find(t, "successfully link with", 1, true) or string.find(t, "linked with") or string.find(t, "tied to") or string.find(t, "link your") then
		C.S.ls_tie = here
		C.save()
		C.info("Travel: your Lifestone Recall spot is noted (you linked here).")
	elseif string.find(t, "attune") or string.find(t, "resurrect here") then
		C.S.respawn = here
		C.save()
		C.info("Travel: noted that you come back to life here.")
	end
end)
-- A Lifestone Recall cast by the player: where it lands is kept (the spell's lifestone), so travel and corpse
-- recovery know it without being told.
local tie_cast_at = -100
C.on("chat.line", function(e)
	local text = e.text or ""
	if string.find(text, "Lifestone Recall", 1, true) and (string.find(text, "^You cast") or string.find(text, "^You say,") == nil and e.kind == "magic") then
		tie_cast_at = os.clock()
	end
end)
C.on("session.portal_exit", function()
	if os.clock() - tie_cast_at < 25 then
		tie_cast_at = -100
		C.spawn("travel", function()
			task.sleep(1500)
			V.learn_tie()
			C.info("Travel: your Lifestone Recall spot is noted.")
		end)
	end
end)
function HUB.ls_spell()
	C.info("Travel: casting Lifestone Recall first.")
	local ok, why = R.cast_recall(R.LIFESTONE_RECALL)
	if ok then
		V.learn_tie()
	end
	return ok, why
end
-- (For quest scripts' "recall spell": the Lifestone Recall spell, to where you linked; never /ls.)
V.ls_spell = HUB.ls_spell
-- A Town Network portal close by (in the Marketplace, behind the drop). Within 60 m only: the world can hold one
-- far off, and with no limit the John Loop set off on a 5.3 km run from your lifestone for one, not /mp.
local function network_portal()
	return game.world:first({ name_contains = "Town Network", class = "Portal", sort = "distance", within = 60 })
end
V.network_portal = network_portal
function HUB.network()
	if network_portal() == nil then
		C.info("Travel: recalling to the Marketplace first.")
		local ok, why = C.recall(function() return C.type("/mp") end)
		-- (Said not to have gone but at the Marketplace anyway: on from there.)
		if not ok and not C.wait_for(function() return network_portal() ~= nil or C.cancelled end, 3) then
			return false, why
		end
		C.wait_for(function() return network_portal() ~= nil or C.cancelled end, 6)
	end
	local portal = network_portal()
	if portal == nil then
		return false, "no Town Network portal in sight at the Marketplace"
	end
	C.info("Travel: taking the Town Network portal.")
	return V.through(portal)
end

-- A portal that won't take you ("You must complete a quest to interact with that portal", too low or high a
-- level): heard, so the tries at it stop at once rather than going on while monsters hit you.
V.refused_at, V.refused_why = -100, nil
C.on("chat.line", function(e)
	local t = string.lower(e.text or "")
	if string.find(t, "teleported too recently", 1, true) then
		C.too_recent_at = os.clock()
	elseif string.find(t, "you're too busy", 1, true) or string.find(t, "you can only move or use one item at a time", 1, true) then
		C.busy_at = os.clock()
	elseif game.player.name ~= nil and string.find(t, string.lower(game.player.name) .. " is recalling to", 1, true) == 1 then
		-- (Until 25 Dec this compared one letter short, "is recalling t" with "is recalling to": never heard, so a
		-- recall under way was taken for one refused, and asked again, and another way tried over it.)
		C.recalling_at = os.clock()
	elseif string.find(t, "complete a quest to interact with that portal", 1, true) then
		V.refused_at, V.refused_why = os.clock(), "that portal needs a quest you haven't done"
	elseif string.find(t, "not high enough level", 1, true) or string.find(t, "too high a level", 1, true) or string.find(t, "level is too", 1, true) then
		V.refused_at, V.refused_why = os.clock(), "that portal won't take your level"
	end
end)
function V.refused_since(t)
	return V.refused_at >= t and V.refused_why or nil
end
pcall(function() require("step").refused = V.refused_since end)

-- Whether a way in failed because another portal stood in the way (or too close to it).
function V.other_portal(why)
	why = tostring(why or "")
	return string.find(why, "another portal", 1, true) ~= nil or string.find(why, "other portals", 1, true) ~= nil
end

-- Goes through a portal in sight. A portal takes whoever touches it, so the walk there may be all it
-- needs; and the client refuses to use one while the character is still moving, so that is tried again.
-- Answers true, or false and why.
local USES = 5
function V.through(portal, before)
	before = before or C.arrivals()
	local function gone()
		return C.teleporting(before)
	end
	if not gone() and portal.id ~= 0 then
		-- In by a line that passes no other portal (the Subway's stand in rows).
		local ok, why = require("step").enter(portal.id)
		-- A plain walk up to it passes through whatever portal stands in the way: in the Abandoned Mine's rows it took
		-- the Graveyard on the way to the Augmentation Realm (Sir Bellas). With another portal in the way, the careful
		-- way in is tried again below, never a plain walk.
		if not ok and not gone() and not C.cancelled and not V.other_portal(why) then
			C.info("Travel: %s; walking up to it instead.", tostring(why))
			R.walk_to(function() return portal.id end, function() return gone() or (portal:distance() or 99) <= 3 end, false, "Travel")
		elseif not ok and not gone() and not C.cancelled then
			C.info("Travel: %s; trying the careful way in again.", tostring(why))
		end
	end
	local why = nil
	local began = os.clock()
	for try = 1, USES do
		if V.refused_since(began - 1) then
			return false, V.refused_since(began - 1), "refused"
		end
		-- Touched on the way, or the use just made taking hold.
		C.wait_for(function() return gone() or C.cancelled end, try == 1 and 1.5 or 5)
		if C.cancelled then
			return false, "cancelled"
		elseif gone() then
			break
		end
		-- "You have been teleported too recently": the portal waited out where you stand and used again, not given
		-- up on (given up, the trip recalled to the Marketplace and your lifestone and the quest was skipped).
		if C.too_recent_at >= began - 1 then
			C.info("Travel: teleported too recently; waiting to use %s again.", tostring(portal.name))
			C.wait_for(function() return C.cancelled end, 12)
			C.too_recent_at = -100
			if C.cancelled then
				return false, "cancelled"
			end
		end
		nav.stop()
		local ok, r
		local S = require("step")
		if try % 2 == 1 and ((portal:distance() or 99) <= 2 or S.clear_to(portal.id)) then
			-- (Only from right by it: a use from further off walks there by the client's own way, which can pass
			-- through the portal beside it.)
			ok, r = pawait(act.use(portal.id))
		else
			-- In by a line clear of the others.
			ok, r = S.enter(portal.id)
			r = r or "not in"
		end
		why = ok and why or tostring(r)
		if ok then
			C.wait_for(function() return gone() or C.cancelled end, 4)
		end
	end
	if not gone() then
		return false, "the portal did not take you" .. (why and (" (" .. why .. ")") or "")
	end
	if not C.wait_for(function() return C.arrivals() > before or C.cancelled end, 60) or C.cancelled then
		return false, C.cancelled and "cancelled" or "stuck in portal space"
	end
	-- The land there loads before a way on is asked for.
	task.sleep(3000)
	return true
end

-- Your allegiance mansion: where /hom lands, learned the first time you (or Big Brother) go there. Its portal
-- devices (the Direlands ones) are learned like any portal, and trips use them as they use the Marketplace's.
function V.mansion_block()
	local m = C.S.mansion
	return type(m) == "table" and m.cell ~= nil and P.block(m) or nil
end
function V.recall_to(k)
	if V.mansion_block() ~= nil and P.block(k.from) == V.mansion_block() then
		C.info("Travel: recalling to your allegiance mansion first.")
		return C.recall(function() return C.type("/hom") end), "your allegiance mansion"
	end
	C.info("Travel: recalling to the Marketplace first.")
	return C.recall(function() return C.type("/mp") end), "the Marketplace"
end
C.on("chat.line", function(e)
	local low = string.lower(e.text or "")
	local me = string.lower(game.player.name or "\1")
	if string.find(low, me, 1, true) == 1 and string.find(low, "recalling", 1, true) and string.find(low, "mansion", 1, true) then
		C.spawn("travel", function()
			local before = C.arrivals()
			if C.wait_for(function() return C.arrivals() > before end, 40) then
				task.sleep(2000)
				local p = game.player.position
				if p ~= nil and p.cell ~= nil then
					C.S.mansion = { cell = p.cell, x = p.x, y = p.y, z = p.z }
					C.save()
				end
			end
		end)
	end
end)

-- Goes through a portal the player has shown, from the Marketplace (or your mansion) unless it is right here.
-- Up to learned portal `k` by Pyreal's own walk, every other portal and recall left out: true once through it and
-- there; "stray" and why when it put you elsewhere; nil when not through it yet (Big Brother uses it, next).
-- (Asked for where the portal leads instead, Pyreal planned its own way there over the portals it knows: from the
-- Abandoned Mine it went out by the Surface portal and ran for Arwic, and once into the Insatiable Vault, never by
-- the Augmentation Realm's portal at all.)
function V.journey_through(k, before)
	if k.from == nil or k.from.cell == nil or nav == nil or nav.path_to == nil or k.crowd then
		-- (Another portal right beside it: never walked up to, only used, from its far side.)
		return nil
	end
	local target = k.from
	pcall(function()
		for _, o in ipairs(game.world:find({ class = "Portal", name = k.name, sort = "distance", limit = 20 })) do
			if P.same(o.position, k.from) then
				target = o
				return
			end
		end
	end)
	local done = false
	C.spawn("travel", function()
		while not done do
			task.sleep(200)
			if C.cancelled then
				pcall(function() nav.stop() end)
				return
			end
		end
	end)
	local good, ok, r = pcall(function() return pawait(nav.path_to(target, { portals = false, recalls = false })) end)
	done = true
	if C.cancelled then
		return nil, "cancelled"
	end
	-- Walked up to it, not through it: Big Brother uses it.
	if not C.teleporting(before) and C.arrivals() <= before then
		C.wait_for(function() return C.teleporting(before) or C.cancelled end, 1)
	end
	if not C.teleporting(before) and C.arrivals() <= before then
		if not (good and ok) then
			C.info("Travel: Pyreal's walk up to %s didn't get there (%s); going in Big Brother's way.", k.name, tostring(good and r or ok))
		end
		return nil
	end
	-- Through it as it walked up (a portal is touched): landed first.
	C.landing(before, 3)
	if C.cancelled then
		return nil, "cancelled"
	end
	if k.to == nil or k.to.cell == nil then
		return true
	end
	local at = game.player.position
	local there = at ~= nil and P.block(at) == P.block(k.to)
		and (k.to.cell % 0x10000 >= 0x100 or (walk(at, k.to) or math.huge) < 200 * PER_METRE)
	if there then
		return true
	end
	if C.arrivals() > before then
		return "stray", V.landed_wrong(k)
	end
	return nil
end
-- Why a trip through `k` didn't get where it leads, saying where you are when that's a known dungeon.
function V.landed_wrong(k)
	local b = P.block(game.player.position)
	local ok, d = pcall(function() return require("stalk").dungeon_of(b) end)
	local name = ok and type(d) == "table" and d.name or nil
	return "you came out " .. (name and ("in " .. name) or "somewhere else") .. ", not where " .. k.name .. " leads (another portal took you, or it sent you there)"
end
-- Two portals all but in one place: to a spot on this one's side of the two, clear of both, to use it from there.
function V.far_side(o, k)
	local _, other = V.at_spot(k)
	if other == nil or other.position == nil or o.position == nil then
		return
	end
	local a, b = o.position, other.position
	local dx, dy = a.x - b.x, a.y - b.y
	local d = math.sqrt(dx * dx + dy * dy)
	if d < 0.05 then
		dx, dy, d = 1, 0, 1
	end
	local spot = { cell = a.cell, x = a.x + dx / d * 2.5, y = a.y + dy / d * 2.5, z = a.z }
	local before = C.arrivals()
	R.walk_to(function() return spot end, function() return C.teleporting(before) end, false, "Travel")
end
-- Whether you're by where portal `k` stands, to walk the rest: in its landblock, or within V.BY metres of it over the edge of
-- the next one. (1 Jan 04:29: the Abandoned Shops' portal in sight up the hill, the landblock's edge between: "couldn't get to
-- it", and elsewhere the same check recalled to the Marketplace from right beside a portal.)
V.BY = 90
function V.beside(k)
	local here, at = game.player.position, k and k.from
	if here == nil or here.cell == nil or at == nil or at.cell == nil then
		return false
	elseif P.block(here) == P.block(at) then
		return true
	end
	local W, ST = require("world"), require("stalk")
	local function on_land(p)
		return p.cell % 0x10000 < 0x100 or ST.is_building(P.block(p)) or W.house(p)
	end
	if here.x == nil or at.x == nil or P.block(here) == R.MARKET or P.block(at) == R.MARKET or not on_land(here) or not on_land(at) then
		return false
	end
	local function metres(p)
		local b = P.block(p)
		return math.floor(b / 256) * 192 + p.x, b % 256 * 192 + p.y
	end
	local ax, ay = metres(here)
	local bx, by = metres(at)
	return (ax - bx) ^ 2 + (ay - by) ^ 2 <= V.BY ^ 2
end
function V.learned(k)
	if k.gem then
		return V.by_hub_gem()
	end
	if not V.beside(k) then
		local ok, where = V.recall_to(k)
		-- (Said not to have gone, but landed there anyway, or landing: on from there, not another recall.)
		if not ok then
			C.wait_for(function() return P.block(game.player.position) == P.block(k.from) or C.cancelled end, C.in_portal_space() and 20 or 2)
		end
		if not ok and P.block(game.player.position) ~= P.block(k.from) then
			return false, "the recall to " .. tostring(where) .. " didn't go through"
		elseif P.block(game.player.position) ~= P.block(k.from) then
			return false, where .. " is not where " .. k.name .. " was"
		end
	end
	C.info("Travel: taking %s.", k.name)
	local before = C.arrivals()
	-- Pyreal's own way first: its journey walks to the portal and uses it, round the others (a room of portals
	-- in rows: the Abandoned Mine's, where Big Brother's own way in went through Path of the Blind and Graveyard
	-- on the way to the Augmentation Realm). Big Brother's careful way in is what's left if it doesn't get there.
	local by, bwhy = V.journey_through(k, before)
	if by == true then
		return true, "into it"
	elseif by == "stray" then
		return false, bwhy, "stray"
	end
	before = C.arrivals()
	local function portal()
		for _, o in ipairs(game.world:find({ class = "Portal", name = k.name, sort = "distance", limit = 20 })) do
			if P.same(o.position, k.from) then
				return o
			end
		end
		-- (By the name the server has given it since.)
		local new = P.other_name(k.name)
		for _, o in ipairs(new ~= nil and game.world:find({ class = "Portal", name_contains = new, sort = "distance", limit = 20 }) or {}) do
			if o.position ~= nil and P.same(o.position, k.from) then
				return o
			end
		end
		return nil
	end
	-- To where it stands, until it is in sight: a floor away it is not.
	if portal() == nil then
		local there, why = R.walk_to(function() return k.from end, function()
			return C.teleporting(before) or portal() ~= nil
		end, false, "Travel")
		if C.cancelled then
			return false, "cancelled"
		elseif not there and not C.teleporting(before) and portal() == nil then
			return false, "could not get to " .. k.name .. " (" .. tostring(why) .. ")"
		end
		C.wait_for(function() return C.teleporting(before) or portal() ~= nil or C.cancelled end, 4)
	end
	local o = portal()
	if o == nil and not C.teleporting(before) then
		return false, k.name .. " is not where it was"
	end
	if k.crowd and o ~= nil then
		V.far_side(o, k)
	end
	P.entered = nil
	local took, why = V.through(o or { id = 0, distance = function() return 0 end }, before)
	local e = P.entered
	if took and e ~= nil and not e.unsure and e.name ~= k.name and string.lower(P.short(e.name or "")) ~= string.lower(P.other_name(k.name) or "\1") then
		-- Looked at as it went in: the wrong one. Learned: that portal reaches further than thought, and the way
		-- in that led to it is marked, so the next try keeps clear and comes another way.
		pcall(function()
			local S = require("step")
			S.wrong(S.meters(e.at), e.name)
		end)
		return false, "went through " .. e.name .. ", not " .. k.name, "stray"
	end
	if took and k.to ~= nil then
		-- Where it should lead, or a portal beside it took the character.
		local at = game.player.position
		local s = walk(at, k.to)
		local strayed = k.to.cell ~= nil and k.to.cell % 0x10000 >= 0x100 and P.block(at) ~= P.block(k.to)
			or s == nil and V.coords(k.to) ~= nil and V.coords(at) == nil or s ~= nil and s > 400 * PER_METRE
		if strayed then
			return false, V.landed_wrong(k), "stray"
		end
	end
	return took, why
end

-- Places walled in by mountains, reached only by a portal: { name, ns, ew, r (map units), portal (a learned
-- portal's name) }. The Graveyard's ways in are portals (on Conquest, the Subway's Graveyard portal).
V.WALLED = {
	{ name = "the Graveyard", ns = -65.5, ew = -46.0, r = 7, portal = "Graveyard" },
	-- An island: the Marketplace's Dark Isle portal (level 150) lands at 84.7N 58.2E, by The Deep and Vaeshok's cave.
	{ name = "the Dark Isle", ns = 83.5, ew = 62.0, r = 9, portal = "Dark Isle" },
}
-- The walled-in place `p` lies in, or nil.
function V.walled(p)
	local ns, ew = reckon(p)
	if ns == nil then
		return nil
	end
	for _, w in ipairs(V.WALLED) do
		if (ns - w.ns) ^ 2 + (ew - w.ew) ^ 2 <= w.r * w.r then
			return w
		end
	end
	return nil
end

-- The learned portal best called `word` ("Graveyard"), or nil.
function V.portal_called(word)
	local want, best, rank = string.lower(word), nil, nil
	local other = P.other_name(word)
	for _, k in ipairs(P.list()) do
		local short = string.lower(P.short(k.name))
		local full = string.lower(k.name)
		if other ~= nil and short == string.lower(other) then
			-- (Under its other name.)
			best, rank = k, 0
		elseif string.find(short, want, 1, true) or string.find(full, want, 1, true) then
			local n = (short == want or full == want) and 0 or #short
			if rank == nil or n < rank then
				best, rank = k, n
			end
		end
	end
	return best
end

-- Whether you're already where portal `k` leaves you (k.to): in the same dungeon, or outdoors within V.LANDING_NEAR
-- metres of its drop. (25 Dec: the Books callout, after you'd Portal Recalled to Patriarch's Valley's drop yourself,
-- ran 20 km to Eastham to take the portal there.)
V.LANDING_NEAR = 150
function V.at_landing(k)
	local to, here = k and k.to, game.player.position
	if to == nil or to.cell == nil or here == nil or here.cell == nil then
		return false
	end
	if to.cell % 0x10000 >= 0x100 then
		-- (A portal from one part of a dungeon to another, as the Curator's Inner Sanctum: being in the dungeon isn't being there.)
		if k.from ~= nil and P.block(k.from) == P.block(to) and P.block(here) == P.block(to) and here.x ~= nil and to.x ~= nil then
			return (here.x - to.x) ^ 2 + (here.y - to.y) ^ 2 <= 60 ^ 2 and math.abs((here.z or 0) - (to.z or 0)) <= 8
		end
		return P.block(here) == P.block(to)
	end
	local d = require("anchor").distance(to, here)
	return d ~= nil and d <= V.LANDING_NEAR
end
-- Where portal `k` leaves you when Big Brother's own record of it doesn't say: the last portal you took (where
-- Portal Recall goes) if it's that one, else Pyreal's portal store. Answers a place or nil.
function V.landing_of(k)
	if k == nil then
		return nil
	end
	if k.to ~= nil and k.to.cell ~= nil then
		return k.to
	end
	local last = P.through and P.through() or nil
	if last ~= nil and last.to ~= nil and last.to.cell ~= nil and string.lower(tostring(last.name or "")) == string.lower(tostring(k.name or "")) then
		return last.to
	end
	local fb = k.from and P.block(k.from) or nil
	for _, e in ipairs(P.pyreal_page and P.pyreal_page({ name = k.name, limit = 20 }) or {}) do
		local f, t = e.from, e.to
		if e.retired == nil and t ~= nil and t.cell ~= nil and string.lower(tostring(e.name or "")) == string.lower(tostring(k.name or ""))
			and (fb == nil or (f ~= nil and f.cell ~= nil and P.block(f) == fb)) then
			return { cell = t.cell, x = t.x, y = t.y, z = t.z }
		end
	end
	return nil
end

-- Through a learned portal, going first to where it stands when that isn't the Marketplace (the Subway, say).
-- Inside C.run. Answers true, or false and why.
-- Taken by the wrong portal (one beside it), it goes back and tries again, up to three times.
-- The portals standing where `k` should: the one of its name, and the nearest of another name within 5 m of it.
function V.at_spot(k)
	local named, other = nil, nil
	local ok, list = pcall(function() return game.world:find({ class = "Portal", within = 60, sort = "distance", limit = 20 }) end)
	for _, o in ipairs(ok and type(list) == "table" and list or {}) do
		local p = o.position
		if p ~= nil and P.block(p) == P.block(k.from) and (p.x - k.from.x) ^ 2 + (p.y - k.from.y) ^ 2 < 25 then
			if string.lower(P.short(o.name)) == string.lower(P.short(k.name)) then
				named = named or o
			else
				other = other or o
			end
		end
	end
	return named, other
end
function V.by_portal(k)
	local why = nil
	-- Known only from the game's own data, never seen here: looked at before it's walked into. (1 Jan 02:37: Conquest's
	-- Treasure Vault stands where retail has the Abandoned Shops' portal. Walked onto the spot, it took him there, and then
	-- by /mp and /ls in search of a door that was in the other dungeon.)
	if k.unseen then
		local function look()
			local named, other = V.at_spot(k)
			return V.beside(k) and (named ~= nil or other ~= nil and (other:distance() or 99) <= 12)
		end
		if not look() then
			local went, w = V.to(k.from, look)
			if C.cancelled then
				return false, "cancelled"
			elseif not went and not look() then
				return false, "could not get to " .. k.name .. " (" .. tostring(w) .. ")"
			end
		end
		local named, other = nil, nil
		C.wait_for(function()
			named, other = V.at_spot(k)
			return named ~= nil or C.cancelled
		end, 4)
		-- (One of another name, not yet known to lead elsewhere: this server's name for it, perhaps. Once, and where it comes
		-- out is looked at.)
		local guess = named == nil and other ~= nil and k.to ~= nil and not V.elsewhere(other, P.block(k.to))
		if guess then
			named, other = other, nil
		end
		if named == nil then
			nav.stop()
			if other ~= nil then
				return false, string.format("on this server the %s portal stands where %s should, and no %s is in sight", P.short(other.name), k.name, k.name), "other"
			end
			return false, "no " .. k.name .. " stands where the game's data has it", "other"
		end
		local p = named.position
		k = { name = named.name, from = { cell = p.cell, x = p.x, y = p.y, z = p.z }, to = k.to, crowd = other ~= nil }
		if guess then
			return V.learned(k)
		end
	end
	-- Already where it leaves you, or got there meanwhile (a recall of your own partway): nothing to take.
	local landing = { name = k.name, from = k.from, to = V.landing_of(k) }
	if V.at_landing(landing) then
		C.info("Travel: already where %s leaves you.", tostring(k.name))
		return true, "already there"
	end
	for try = 1, 3 do
		if not V.beside(k) and P.block(k.from) ~= R.MARKET then
			V.to(k.from, function()
				if V.at_landing(landing) then
					return true
				end
				local o = game.world:first({ class = "Portal", name = k.name, sort = "distance", within = 30 })
				return o ~= nil and V.beside(k)
			end)
			if C.cancelled then
				return false, "cancelled"
			end
			if V.at_landing(landing) then
				C.info("Travel: already where %s leaves you.", tostring(k.name))
				return true, "already there"
			end
		end
		local ok, w, raw = V.learned(k)
		if ok or C.cancelled or raw ~= "stray" then
			return ok, w, raw
		end
		why = w
		if try < 3 then
			C.say("Travel: %s; going back for %s (try %d of 3).", tostring(w), k.name, try + 1)
		end
	end
	return false, why, "stray"
end

-- Into the dungeon `dg` ({ name, at = its entrance }) whose inside is the landblock `block`: travels to the
-- entrance, and through the portal standing there. Answers true once inside, or false and why.
function V.elsewhere(o, block)
	for _, l in ipairs(P.list()) do
		if l.name == o.name and l.to ~= nil and l.to.cell ~= nil and l.to.cell % 0x10000 >= 0x100 and P.same(l.from, o.position) then
			return P.block(l.to) ~= block
		end
	end
	return false
end
local function entrance_portal(dg, block)
	local best, best_d = nil, nil
	local ok, list = pcall(function() return game.world:find({ class = "Portal", within = 60, sort = "distance", limit = 20 }) end)
	for _, o in ipairs(ok and list or {}) do
		if o.position ~= nil and P.block(o.position) == P.block(dg.at) then
			local d = math.sqrt((o.position.x - dg.at.x) ^ 2 + (o.position.y - dg.at.y) ^ 2)
			-- (Not one learned to lead into another dungeon: this server's own, where the game's data has the entrance.)
			if d < 6 and (best_d == nil or d < best_d) and not (block ~= nil and V.elsewhere(o, block)) then
				best, best_d = o, d
			end
		end
	end
	return best
end
-- The Facility Hub (its landblock) and the dungeons it has a portal of the dungeon's own name to, each dropping you
-- right outside the entrance. Not yet taken, such a portal wasn't known: Tusker Lacuna's trip took the hub's
-- Tusker Abode portal (learned, its drop the nearest known) and walked on from there.
V.HUB_DUNGEONS = {}
for _, n in ipairs({ "Tusker Abode", "Tusker Armory", "Tusker Barracks", "Tusker Burrow", "Tusker Cave", "Tusker Cavern",
	"Tusker Habitat", "Tusker Holding", "Tusker Honeycombs", "Tusker Lacuna", "Tusker Lodge", "Tusker Pits",
	"Tusker Quarters", "Tusker Tunnels", "Abandoned Tumerok Site", "The Dark Lair", "An Olthoi Soldier Nest",
	"Ancient Empyrean Grotto", "Lair of the Eviscerators" }) do
	V.HUB_DUNGEONS[string.lower(n)] = true
end
-- A learned portal named just as the dungeon is, other than its own entrance: { from, to, name } or nil.
local function named_portal(dg, block)
	for _, k in ipairs(P.list()) do
		-- (Not its own entrance, outside it, nor its way out, inside it.)
		if string.lower(k.name or "") == string.lower(dg.name) and k.from ~= nil and P.block(k.from) ~= P.block(dg.at)
			and P.block(k.from) ~= block then
			return k
		end
	end
	return nil
end
-- Through the Facility Hub's portal named as the dungeon (learned or seen there): true when it was taken.
function V.by_hub(dg, block)
	if not V.HUB_DUNGEONS[string.lower(dg.name)] then
		return false
	end
	local k = named_portal(dg, block)
	if k ~= nil then
		C.say("Travel: by the %s portal.", k.name)
		local ok = V.by_portal(k)
		return ok == true
	end
	-- Not taken yet: to the hub, and the portal of that name there.
	local spot = nil
	for _, l in ipairs(P.list()) do
		if l.from ~= nil and P.block(l.from) == V.HUB_BLOCK then
			spot = l.from
			break
		elseif l.to ~= nil and P.block(l.to) == V.HUB_BLOCK then
			spot = spot or l.to
		end
	end
	local function seen()
		local ok, o = pcall(function() return game.world:first({ class = "Portal", name = dg.name, sort = "distance", within = 150 }) end)
		return ok and o or nil
	end
	if seen() == nil then
		if spot == nil then
			return false
		end
		C.say("Travel: to the Facility Hub for its %s portal.", dg.name)
		V.to(spot, function() return seen() ~= nil end)
		if C.cancelled then
			return false
		end
	end
	local o = seen()
	if o == nil then
		C.say("Travel: no %s portal in sight in the Facility Hub; going the other way.", dg.name)
		return false
	end
	local before = C.arrivals()
	local took = V.through(o, before)
	return took == true
end
-- Into the dungeon whose inside is landblock `b`, by whatever portals lead there: those Big Brother has taken or seen,
-- and the game's own (world.lua), one after another when it's only reached from inside another dungeon. (Before 28 Dec
-- only the 853 with an entrance in the place list were known, and none inside another.) A portal that fails is left out
-- and the next way tried. Inside C.run. Answers true once inside, or false and why.
function V.deep(b)
	local W = require("world")
	local without, last = {}, nil
	for _ = 1, 4 do
		local chain = W.chain_into(b, without)
		if chain == nil then
			return false, last or "no portal into it is known (or none takes your level)"
		end
		local names = {}
		for i, k in ipairs(chain) do
			names[i] = k.name
		end
		C.say("Travel: going in by %s.", table.concat(names, ", then "))
		local failed = nil
		for _, k in ipairs(chain) do
			if P.block(game.player.position) == b then
				return true
			end
			local function seen()
				if not V.beside(k) then
					return false
				end
				local ok, o = pcall(function() return game.world:first({ class = "Portal", name = k.name, sort = "distance", within = 40 }) end)
				if ok and o ~= nil and P.same(o.position, k.from) then
					return true
				end
				local named, other = V.at_spot(k)
				return named ~= nil or k.data and other ~= nil and (other:distance() or 99) <= 12
			end
			if not V.beside(k) then
				local _, why = V.to(k.from, seen)
				if C.cancelled then
					return false, "cancelled"
				elseif not V.beside(k) then
					failed, last = k, string.format("couldn't get to %s (%s)", string.find(string.lower(k.name), "portal", 1, true) and k.name or "the " .. k.name .. " portal",
						tostring(why or "the trip ended short of it"))
					break
				end
			end
			local took, why
			if k.data then
				took, why = V.by_portal({ name = k.name, from = k.from, to = k.to, unseen = true })
			else
				took, why = V.learned(k)
			end
			if C.cancelled then
				return false, "cancelled"
			elseif not took then
				failed, last = k, string.format("%s: %s%s", k.name, tostring(why), k.quest ~= nil and " (it asks for a quest done first)" or "")
				break
			end
		end
		if P.block(game.player.position) == b then
			return true
		end
		failed = failed or chain[#chain]
		without[tostring(failed.name) .. tostring(failed.from.cell)] = true
		last = last or (failed.name .. " didn't lead there")
	end
	return false, last
end
function V.into(dg, block)
	C.say("Travel: that's inside %s; going in by its entrance.", dg.name)
	-- The Facility Hub's portal of the dungeon's name first, where there is one (it drops you at the entrance).
	if P.block(game.player.position) ~= block and entrance_portal(dg, block) == nil then
		pcall(V.by_hub, dg, block)
		if C.cancelled then
			return false, "cancelled"
		end
	end
	-- Inside already, however you got there: inside by any way at all is in.
	local function inside()
		return P.block(game.player.position) == block
	end
	for try = 1, 2 do
		if inside() then
			return true
		end
		if entrance_portal(dg, block) == nil then
			V.to(dg.at, function() return inside() or entrance_portal(dg, block) ~= nil end)
			if C.cancelled then
				return false, "cancelled"
			end
			if inside() then
				return true
			end
		end
		local o = entrance_portal(dg, block)
		if o == nil then
			return false, "couldn't find the portal at " .. dg.name .. "'s entrance"
		end
		local before = C.arrivals()
		P.entered = nil
		local took, why, raw = V.through(o, before)
		if C.cancelled then
			return false, "cancelled"
		elseif took and P.block(game.player.position) == block then
			return true
		elseif raw == "refused" then
			-- (Trying again won't change the game's mind.)
			return false, string.format("%s's entrance: %s", dg.name, tostring(why))
		end
		C.info("Travel: %s; trying %s's entrance again.", tostring(took and "the portal didn't lead inside" or why), dg.name)
	end
	return false, "couldn't get into " .. dg.name
end

-- Travels to `place`; inside C.run. Answers true, or false and why.
-- `stop`, when given, ends the trip early once it answers true (a person in reach, say: the trip aims at where
-- they stand, which can't be stood on).
function V.to(goal, stop)
	if goal.portal ~= nil then
		-- Just through it: where it leads is not known.
		return V.learned(goal.portal)
	end
	-- Pyreal's own Follow or hunt (or a walk of its) would refuse every step of the trip.
	if not R.in_trip and not require("pyauto").clear("travel", "the trip") then
		return false, "Pyreal's own automation is in the way"
	end
	-- Without what only BigBrother reads.
	local place = goal.cell ~= nil and { cell = goal.cell, x = goal.x, y = goal.y, z = goal.z } or { ns = goal.ns, ew = goal.ew }
	-- Walled in (the Graveyard): no walk gets there, so in by its portal first.
	local walled = V.walled(place)
	if walled ~= nil and V.walled(game.player.position) ~= walled then
		local k = V.portal_called(walled.portal)
		if k == nil then
			return false, string.format("%s is walled in and reached by its %s portal, which Big Brother hasn't learned yet (take it once, or Scan for Portals where it stands)", walled.name, walled.portal)
		end
		C.say("Travel: %s is walled in by mountains; going in by the %s portal.", walled.name, k.name)
		local inside, why = false, nil
		for try = 1, 2 do
			local went, w = V.by_portal(k)
			why = w
			if C.cancelled then
				return false, "cancelled"
			end
			local e = P.entered
			if went and (V.walled(game.player.position) == walled or e ~= nil and e.name == k.name) then
				inside = true
				break
			end
			C.say("Travel: %s (try %d of 2).", tostring(why or "not inside yet"), try)
		end
		if not inside then
			-- Never on foot: no walk gets in.
			return false, string.format("couldn't get into %s by the %s portal (%s)", walled.name, k.name, tostring(why))
		end
	end
	-- Inside a dungeon (a stronghold, say) from outside it: to its entrance, through it, then on inside. (Planned
	-- from outside, a spot within it is no place on the map, and the way there was a long walk to nowhere.)
	local inside = place.cell ~= nil and place.cell % 0x10000 >= 0x100 and math.floor(place.cell / 0x10000) or nil
	if inside == V.HUB_BLOCK and P.block(game.player.position) ~= inside and V.hub_gem() ~= nil then
		V.by_hub_gem()
		if C.cancelled then
			return false, "cancelled"
		end
	end
	-- (Never into a dungeon while already on the way into one: an entrance listed inside another dungeon that
	-- led back to the same one sent a trip round and round, "going in by its entrance" each time.)
	if inside ~= nil and inside ~= R.MARKET and P.block(game.player.position) ~= inside and V.entering == nil
		and not require("stalk").is_building(inside) then
		local ok, dg = pcall(function() return require("stalk").dungeon_of(inside) end)
		local known = ok and type(dg) == "table" and dg.at ~= nil
		-- (Its portal found somewhere else on this server than the place list has the entrance: by that one.)
		local moved = known and require("world").moved_into(inside)
		if known or require("world").chain_into(inside) ~= nil then
			V.entering = known and dg.name or "a dungeon"
			local good, went, why = true, false, nil
			if moved then
				good, went, why = pcall(V.deep, inside)
			end
			if good and not went and not C.cancelled and known then
				good, went, why = pcall(V.into, dg, inside)
			end
			if good and not went and not moved and not C.cancelled and not (known and string.find(tostring(why), "refused", 1, true) ~= nil) then
				-- (No entrance in the place list, or it didn't get in by it: the portals known to lead there.)
				local why1 = why
				good, went, why = pcall(V.deep, inside)
				why = went ~= true and why1 or why
			end
			V.entering = nil
			if not good then
				error(went, 0)
			end
			if not went then
				return false, why
			end
		end
	end
	local outer = R.in_trip
	R.in_trip, R.no_recall = true, outer and R.no_recall or nil
	-- Portal Recall lands where the last portal took you; standing there (the Trade Depot, say), it takes you
	-- nowhere: no recalls in Pyreal's own ways this trip (/mp and the lifestone are still tried).
	local last = P.through and P.through() or nil
	if last ~= nil and last.to ~= nil and P.block(last.to) == P.block(game.player.position) then
		R.no_recall = true
	end
	local ok, why = V.to_rest(goal, place, stop)
	R.in_trip = outer
	if not outer then
		R.no_recall = nil
	end
	return ok, why
end
-- Seconds to let the land load after arriving before a way is planned (planned at once, nearby portals and short
-- ways aren't known yet, and the first plan can be a long walk the next one isn't).
V.SETTLE = 4
-- How much longer than the straight line a walk may be before the other ways are tried first; and how much
-- quicker a fresh plan, partway, must be to change to it.
V.DETOUR, V.BETTER = 3, 0.7
-- By the place a trip goes to, on the same land: how far off it stands (flat), and how far above or below; nil when it's
-- further than V.CLOSE, or one of the two is in a dungeon.
V.CLOSE, V.STOREY, V.ABOUT = 150, 15, 600
function V.off_by(place, most)
	local here = game.player.position
	if here == nil or here.x == nil or place == nil or place.cell == nil or place.x == nil then
		return nil
	end
	local ST, W = require("stalk"), require("world")
	local function land(p)
		local b = P.block(p)
		if b == R.MARKET or b == V.HUB_BLOCK then
			return nil
		elseif p.cell % 0x10000 >= 0x100 and not ST.is_building(b) and not W.house(p) then
			return nil
		end
		return math.floor(b / 256) * 192 + p.x, b % 256 * 192 + p.y
	end
	local ax, ay = land(here)
	local bx, by = land(place)
	if ax == nil or bx == nil then
		return nil
	end
	local d = math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
	return d <= (most or V.CLOSE) and d or nil, math.abs((here.z or 0) - (place.z or 0))
end
-- The last stretch, when the walk to the very spot has no way: up to the person standing there (a walk to a person ends
-- beside them, a walk to a spot only on it: someone at a counter, or on a spot nobody else can stand on), else to the nearest
-- place to it a walk does reach. Answers true once there. (1 Jan 19:45, Hamud's Demise: a house's upper floor. The walk ended
-- in the yard, and the trip recalled to the Marketplace and came back to the same yard, round and round.)
function V.close_in(place, stop)
	local function there()
		if stop ~= nil then
			return stop() == true
		end
		local d, up = V.off_by(place)
		return d ~= nil and d <= 3 and up < 3
	end
	local function up_to_them()
		local o = require("step").person_at(place)
		if o == nil then
			return false
		end
		local id = o.id
		local function by()
			local ok, x = pcall(function() return game.world:get(id) end)
			return there() or ok and x ~= nil and V.off(x) <= 3
		end
		if by() then
			return true
		end
		C.info("Travel: %s is in sight; up to them.", tostring(o.name))
		R.walk_to(function() return id end, by, false, "Travel", true)
		return by()
	end
	if there() or up_to_them() then
		return true
	end
	if nav.path == nil then
		return false
	end
	for _, near in ipairs({ 3, 10, 25, 50 }) do
		if C.cancelled then
			return false
		end
		local was = V.off_by(place) or math.huge
		local ok, way = require("way").await(nav.path(place, { near = near }), 10, there)
		if there() then
			return true
		end
		local last = ok == true and type(way) == "table" and type(way.points) == "table" and way.points[#way.points] or nil
		if last ~= nil and last.cell ~= nil then
			R.walk_to(function() return last end, there, false, "Travel", true)
			if there() or not C.cancelled and up_to_them() then
				return true
			end
			-- (As near as a walk gets: a wider look ends no nearer.)
			if (V.off_by(place) or math.huge) >= was - 1 or near >= 10 then
				break
			end
		end
	end
	return false
end
-- One who lets you through (Timaru's Gate Keeper): known as a portal, but a person, and asked. Pyreal's own journey stood
-- before him till it was stopped (28 Dec 06:01; 1 Jan 17:48, three times). Answers true once he has sent you on.
function V.ask_keeper()
	for _, k in ipairs(P.list()) do
		if k.from ~= nil and V.beside(k) then
			local ok, o = pcall(function() return game.world:first({ name = k.name, sort = "distance", within = 60 }) end)
			if ok and o ~= nil and o.class ~= "Portal" and o.class ~= "Player" and o.class ~= "Monster" then
				local id, before = o.id, C.arrivals()
				C.info("Travel: asking %s to let you through.", tostring(k.name))
				if V.off(o) > 3 then
					R.walk_to(function() return id end, function() return V.off(o) <= 3 or C.teleporting(before) end, false, "Travel", true)
				end
				for _ = 1, 2 do
					if C.cancelled or C.teleporting(before) or C.arrivals() > before then
						break
					end
					pawait(act.use(id))
					C.wait_for(function() return C.teleporting(before) or C.arrivals() > before or C.cancelled end, 8)
				end
				if not C.cancelled and (C.teleporting(before) or C.arrivals() > before) then
					C.landing(before)
					return true
				end
				return false
			end
		end
	end
	return false
end
function V.to_rest(goal, place, stop)
	local asked, left_near, walked_out = 0, false, nil
	local cut = false
	local tried, last, strays = {}, "no way there is known", 0
	local stalled, raw_stalled = false, false
	local replans = 0
	local rounds = 0
	local dead = {}
	while rounds < 10 do
		rounds = rounds + 1
		local replanned = false
		walked_out = nil
		if C.cancelled then
			return false, "cancelled"
		end
		-- In portal space (a portal or a recall under way): landed first, never planned from there.
		if C.in_portal_space() then
			C.landing(C.arrivals() - 1)
		end
		-- Each round, done already? (After a portal or a recall it went straight on to plan again.)
		if stop ~= nil and stop() == true then
			return true
		end
		-- Just landed: the land about loads first.
		local since = os.clock() - (C.arrived_at or -100)
		if since < V.SETTLE then
			task.sleep(math.floor((V.SETTLE - since) * 1000))
			-- (And again once it has: the entrance portal in sight only once the land about is loaded.)
			if stop ~= nil and stop() == true then
				return true
			end
		end
		local share = require("step").falls(place) or 0
		-- (Planned as it will be walked: no recalls when the walk may use none. 30 Dec 05:26, the Forgotten One's head handed
		-- in where the Desolation Beach portal lands: the plan was a recall and a minute's walk, the walk was told no
		-- recalls, and it set off for another dungeon's portal.)
		local function how()
			return { max_fall_health_share = share, recalls = not R.no_recall and true or false }
		end
		local ok, plan = pawait(nav.plan(place, how()))
		if ok and type(plan) == "table" and not R.no_recall and V.recall_off(plan) then
			C.info("Travel: that way counts on Portal Recall landing where it no longer does; planned without it.")
			R.no_recall = true
			ok, plan = pawait(nav.plan(place, how()))
		end
		-- By way of the Town Network: into it by /mp and the portal behind its drop, unless one is nearer than that.
		if ok and type(plan) == "table" and not cut and not tried.network and P.block(game.player.position) ~= R.MARKET then
			local reach = V.network_reach(plan)
			if reach ~= nil and reach > V.MP_NETWORK then
				cut = true
				C.info("Travel: the way goes through the Town Network; into it by /mp.")
				local went, why = HUB.network()
				if C.cancelled then
					return false, "cancelled"
				elseif went then
					task.sleep(math.floor(V.SETTLE * 1000))
					if stop ~= nil and stop() == true then
						return true
					end
				else
					C.info("Travel: %s.", tostring(why))
					tried.network = true
				end
				ok, plan = pawait(nav.plan(place, how()))
			end
		end
		-- No way planned to somewhere close by (just off a portal, the land still loading): asked again a few times
		-- before anything else. Taken at once for "no way", it recalled you to the Marketplace from 20 m outside
		-- Tusker Abode's entrance, where the Facility Hub's portal had put you.
		local near = V.seconds(game.player.position, place)
		local tries = 0
		while not (ok and type(plan) == "table" and tonumber(plan.seconds) ~= nil) and near ~= nil and near < 120 and tries < 3
			and not C.cancelled do
			tries = tries + 1
			task.sleep(2000)
			if stop ~= nil and stop() == true then
				return true
			end
			ok, plan = pawait(nav.plan(place, how()))
		end
		if R.no_recall then
			-- A recall on this trip already led nowhere: not another (it lands where the last one did).
			tried.portal_recall, tried.ls_spell = true, true
		end
		if ok and V.plan_dead(dead, plan) then
			ok, plan = false, "no way on from where its portal lands"
		end
		local hubs, better = V.hubs(goal, tried)
		hubs = V.hubs_alive(dead, hubs)
		local seconds = ok and type(plan) == "table" and V.plan_seconds(plan) or nil
		-- (A recall known to land near counts as soon as it is a fifth quicker; other ways must be much quicker.)
		local recall_first = hubs[1] == "ls_spell" or hubs[1] == "portal_recall"
		-- Learned portals known to land there are taken as soon as they're a fifth quicker.
		local chain_first = type(hubs[1]) == "table" and hubs[1].chain ~= nil
		-- A portal right here (in this landblock) that leads there: taken as soon as it's quicker at all.
		local here_chain = chain_first and hubs[1].chain[1] ~= nil and P.block(hubs[1].chain[1].from) == P.block(game.player.position)
		-- A walk far longer than the way as the crow flies (a detour of kilometres): the other ways first.
		local straight = V.seconds(game.player.position, place)
		local detour = seconds ~= nil and straight ~= nil and seconds > 180 and seconds > straight * V.DETOUR
		if detour and #hubs > 0 and better < seconds then
			C.info("Travel: the walk (about %d minutes) is long for the distance; trying the quicker ways first.", math.ceil(seconds / 60))
		end
		-- A walk of more than LONG: the Marketplace (or another recall) as soon as that's quicker at all. With every
		-- way reckoned honestly, /mp is the start of almost any long trip.
		if seconds ~= nil and not stalled and not (#hubs > 0 and ((seconds > LONG and better < seconds) or ((recall_first or chain_first) and seconds > 60 and better < seconds * 0.8)
			or (here_chain and better < seconds * 0.95) or (detour and better < seconds))) then
			local portals = 0
			for _, leg in ipairs(plan.legs or {}) do
				portals = portals + (leg.kind == "portal" and 1 or 0)
			end
			C.info("Travel: about %s%s.", seconds < 90 and "a minute" or string.format("%d minutes", math.ceil(seconds / 60)),
				portals > 0 and string.format(", through %d portal%s", portals, portals == 1 and "" or "s") or "")
			local arrivals = C.arrivals()
			-- Planned again partway, as a player turning round makes it: a few seconds in, and a few seconds after
			-- each landing on the way. A plan much quicker than what's left of this one ends the walk, and that one
			-- is taken.
			local replan, walking, started = false, true, os.clock()
			if replans < 3 then
				C.spawn("travel", function()
					local looked_at, seen = started, C.arrivals()
					while walking and not C.cancelled do
						task.sleep(500)
						if C.arrivals() ~= seen then
							seen, looked_at = C.arrivals(), os.clock() - 6 + V.SETTLE
						end
						if walking and os.clock() - looked_at >= 6 then
							looked_at = os.clock()
							local left = seconds - (os.clock() - started)
							local good, fresh = pawait(nav.plan(place, how()))
							local now_s = good and type(fresh) == "table" and tonumber(fresh.seconds) or nil
							-- (Landed: what's left is what it is from here, not what the plan hoped.)
							local here_s = V.left_from_here(plan, arrivals, place)
							if here_s ~= nil and here_s > math.max(left, 60) * 2 then
								left = here_s
								now_s = now_s ~= nil and V.plan_seconds(fresh) or nil
							end
							local hubs2, better2 = V.hubs(goal, tried)
							if walking and ((now_s ~= nil and left > 30 and now_s < left * V.BETTER and left - now_s > 20)
								or (#hubs2 > 0 and left > 60 and better2 < left * 0.6)) then
								replan = true
								C.info("Travel: a quicker way from here (about %s); changing to it.",
									(now_s or better2) < 90 and "a minute" or string.format("%d minutes", math.ceil(math.min(now_s or math.huge, better2) / 60)))
								nav.stop()
								return
							end
						end
					end
				end)
			end
			local there, err, raw = R.walk_to(function() return place end, function() return replan or stop ~= nil and stop() == true end, true, "Travel", true)
			walking = false
			if stop ~= nil and stop() == true then
				return true
			end
			if replan then
				replans = replans + 1
				replanned = true
				-- (A better way found is no failed try: it doesn't use one up.)
				rounds = rounds - 1
				there, raw = false, "replan"
			elseif there then
				return true
			end
			last = err or last
			raw_stalled = raw == "stalled"
			walked_out = raw ~= "replan" and tostring(raw) or nil
			if C.arrivals() > arrivals and strays < 2 then
				-- A portal on the way took the character: every way is open again.
				strays = strays + 1
				tried = {}
			end
			if raw ~= "no_path" and raw ~= "no_route" and raw ~= "too_many_replans" and raw ~= "stuck" and raw ~= "replan" and raw ~= "stalled" then
				return false, err
			end
		elseif not ok then
			last = plan == "no_path" and "no way there is known from here" or tostring(plan)
		end
		if raw_stalled and asked < 2 then
			asked = asked + 1
			if V.ask_keeper() then
				raw_stalled, replanned = false, true
				rounds = rounds - 1
			elseif C.cancelled then
				return false, "cancelled"
			end
		end
		-- No way on foot from where a portal put you, close by it on the map: looked about from here for the nearest a walk gets
		-- (from the foot of the cliff, when it came down one); else that portal is a dead end for this place, and is never taken
		-- again for it. (2 Jan 00:45: round and round by Eastwatch's.)
		if not replanned and (walked_out == "no_route" or walked_out == "no_path") and V.off_by(place) == nil and V.off_by(place, V.ABOUT) ~= nil then
			C.info("Travel: %d m from it, and no way for the walk; looking about for one.", math.floor(V.off_by(place, V.ABOUT) + 0.5))
			if V.close_in(place, stop) then
				return true
			elseif C.cancelled then
				return false, "cancelled"
			end
			if V.off_by(place) == nil then
				local by = P.through and P.through() or nil
				if by ~= nil and by.to ~= nil and by.to.cell ~= nil then
					dead[#dead + 1] = { cell = by.to.cell, x = by.to.x, y = by.to.y, z = by.to.z }
				end
				C.info("Travel: no way on to it from where %s lands.", by and tostring(by.name) or "the trip")
				if V.others then
					-- (A hunt with other places to go to: one of those, rather than every other way to this one.)
					return false, "no way to it from where its portal lands"
				end
			end
		end
		-- By it already, and the walk found no way: the last stretch another way, and never off by a recall that only comes back
		-- to the same spot. (Once all the same when it's well above or below: up on a plateau, another way in may be the one.)
		if not replanned and V.off_by(place) ~= nil and (walked_out or not ok) then
			C.info("Travel: %d m from it, and no way for the walk (%s).", math.floor(V.off_by(place) + 0.5), tostring(walked_out or plan))
			if V.close_in(place, stop) then
				return true
			elseif C.cancelled then
				return false, "cancelled"
			end
			local off, up = V.off_by(place)
			if off ~= nil then
				if left_near or up < V.STOREY and not raw_stalled then
					return false, string.format("%d m from it, and no way is found for the last stretch: walk up to it yourself first", math.floor(off + 0.5)), "near"
				end
				left_near = true
			end
		end
		local hub = V.hubs_alive(dead, hubs)[1]
		if raw_stalled and V.inside_goal(place) then
			-- (In the dungeon it's going to: never out of it.)
			raw_stalled = false
		end
		if raw_stalled then
			-- Shut in where a recall or a portal left you: out by /mp (else /ls), and no more of Pyreal's recalls this trip.
			raw_stalled, stalled = false, true
			tried.portal_recall, tried.ls_spell, R.no_recall = true, true, true
			hub = not tried.network and "network" or not tried.lifestone and "lifestone" or hub
			C.say("Travel: standing still with no way on from here; out by %s and on from there.", hub == "network" and "/mp" or hub == "lifestone" and "/ls" or "another way")
		end
		if not replanned and hub == nil and not tried.inside_failed and V.inside_goal(place) then
			-- Inside the dungeon and no way planned there (or the walk failed): straight there by the client's own
			-- route; failing that, the other ways next round (out and in by the entrance).
			C.info("Travel: no way planned inside the dungeon from here; walking there directly.")
			local there, not_why = R.walk_to(function() return place end, function() return stop ~= nil and stop() == true end, false, "Travel", true)
			if there or (stop ~= nil and stop() == true) then
				return true
			end
			if C.cancelled then
				return false, "cancelled"
			end
			-- Never out and back in (that recalled you to the Marketplace from inside the Augmentation Realm): you're in
			-- the dungeon; Pyreal's patrol, or the step, takes it from here.
			return false, "no way to that spot inside the dungeon (" .. tostring(not_why or "you're in it") .. ")"
		end
		if replanned then
			-- (Straight to a fresh plan from here.)
			hub = nil
		elseif hub == nil then
			break
		end
		if hub ~= nil then
			tried[type(hub) == "table" and "chain" or hub] = true
			local went, why, raw
			if type(hub) == "table" and hub.chain ~= nil then
				C.info("Travel: %s, then on foot (about %s).", V.chain_words(hub), hub.seconds < 90 and "a minute" or string.format("%d minutes", math.ceil(hub.seconds / 60)))
				went = true
				for i, k in ipairs(hub.chain) do
					if i > 1 and not V.beside(k) then
						went, why, raw = false, "the last portal didn't lead where " .. k.name .. " stands", "stray"
						break
					end
					went, why, raw = V.learned(k)
					if not went or C.cancelled then
						break
					end
				end
			elseif type(hub) == "table" then
				went, why, raw = V.learned(hub)
			else
				went, why = HUB[hub]()
			end
			if went then
				stalled = false
			end
			if C.cancelled then
				return false, "cancelled"
			elseif not went then
				last = tostring(why)
				if type(hub) == "table" and hub.chain ~= nil and hub.chain[1] ~= nil and hub.chain[1].gem and P.block(game.player.position) ~= V.HUB_BLOCK then
					-- (The gem didn't work: the learned portals again, without it.)
					tried.chain = nil
				elseif raw == "stray" and strays < 2 then
					-- The same way again. (Marked by its key, "chain" for a chain of portals: cleared by the hub itself,
					-- it never was, and a trip the Augmentation Realm's portal put in the Insatiable Vault went off by the
					-- Town Network and your lifestone instead.)
					strays = strays + 1
					tried[type(hub) == "table" and "chain" or hub] = nil
					C.say("Travel: %s; going back to try again.", tostring(why))
				else
					C.info("Travel: %s.", tostring(why))
				end
			end
		end
	end
	return false, last
end

-- Waypoints ----------------------------------------------------------------------------------------

-- The first map coordinates in some text, as a place and as words; or nil.
function V.read(text)
	local ns, n, ew, e = string.match(string.upper(text or ""), "(%d+%.?%d*)%s*([NS])%s*,?%s*(%d+%.?%d*)%s*([EW])%f[%W]")
	ns, ew = tonumber(ns), tonumber(ew)
	if ns == nil or ew == nil or ns > 102 or ew > 102 then
		return nil
	end
	return { ns = n == "S" and -ns or ns, ew = e == "W" and -ew or ew }, string.format("%.1f%s %.1f%s", ns, n, ew, e)
end

-- The waypoint last set in the game, and the coordinates last told to the character: { place, words, who }.
V.waypoint, V.told = nil, nil

-- What other characters can say. Only the client's own line sets a waypoint: nobody's chat moves the character.
local SPOKEN = { speech = true, tell = true, tell_sent = true, channel = true, channel_sent = true, social = true, social_sent = true,
	emote = true, allegiance = true, fellowship = true, all_channels = true, world_broadcast = true }
C.on("chat.line", function(e)
	local text = e.text or ""
	if not SPOKEN[e.kind] and string.find(text, "^%s*Waypoint set to ") then
		local place, words = V.read(text)
		if place ~= nil then
			V.waypoint = { place = place, words = words }
			if V.on_waypoint ~= nil then
				V.on_waypoint(V.waypoint)
			end
		end
	elseif e.kind == "tell" or e.kind == "speech" then
		local place, words = V.read(text)
		if place ~= nil then
			local plain = string.gsub(text, "<[^>]*>", "")
			V.told = { place = place, words = words, who = string.match(plain, "^%s*(.-) tells you") or string.match(plain, "^%s*(.-) says") or "someone" }
		end
	end
end)

-- The last few steps to the person of that name, when they are in sight.
-- Answers a test for V.to's `stop`: the person named within reach.
-- Metres to an object: the game's reading, or by where you both stand on one level, whichever is less.
function V.off(o)
	local ok, d = pcall(function() return o:distance() end)
	d = ok and tonumber(d) or 99
	local K = require("step")
	local a, b = K.meters(game.player.position), o ~= nil and o.position ~= nil and K.meters(o.position) or nil
	if a ~= nil and b ~= nil and math.abs((a.z or 0) - (b.z or 0)) < 3 then
		d = math.min(d, math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2))
	end
	return d
end
function V.near(name, most)
	return function()
		local ok, o = pcall(C.person, name)
		return ok and o ~= nil and V.off(o) <= (most or 3)
	end
end
function V.up_to(name)
	local o = C.person(name)
	if o ~= nil and V.off(o) > 3 then
		R.walk_to(function() return o.id end, function() return V.off(o) <= 3 end, false, "Travel")
	end
	return o ~= nil and V.off(o) <= 5
end

return V
