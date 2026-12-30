-- The way in to where a quest hunts, fought, not run. (30 Dec 03:24: "BB is running in the middle of dozens and dozens of
-- mobs when fighting its way to the point would be a better option... I should be able to fight these mobs as long as I am
-- not taking on 50+ at a time". Tou-Tou's crater: run through for 20 seconds at full health, cursed all the way, since
-- only lost health or blows stopped a walk; then all it had gathered struck at once: dead in 6 seconds.)
--   * Going to where a kill task or a clearing is hunted (IN.on): stopped as soon as a monster is in reach and in sight,
--     that fought from there, then on. So the edge first, and inwards.
--   * Any other walk: run past what's there, as ever, unless a crowd is on you (qs_crowd of them in sight, and one has
--     struck or cursed you). In a dungeon, only once that costs health: weak ones there are run past.
--   * More than qs_most about you as you fight: back the way you came, to where there were few, and fought there.
local C = require("core")
local IN = { on = nil, NEAR = 25, crumbs = {} }
IN.CROWD, IN.MOST = 8, 15
local passed, seen = {}, { at = -100 }

local function QS()
	return require("qscript")
end
function IN.crowd()
	return math.max(0, math.floor(tonumber(C.S.qs_crowd) or IN.CROWD))
end
function IN.most()
	return math.max(0, math.floor(tonumber(C.S.qs_most) or IN.MOST))
end
-- How far off a monster is fought from where you stand: Tank's attack range, a little less, so it does reach.
function IN.reach()
	if type(C.S.fights_as) == "table" and C.S.fights_as.kind == "melee" then
		return 6
	end
	if require("rynth").on() then
		return 20
	end
	local v = require("tank").values
	local m = (v ~= nil and tonumber(v.AttackDistance) or 0) * 240
	return math.max(8, math.min(28, (m > 0 and m or 25) * 0.9))
end
-- The monsters within `m`, nearest first: not your own pets, nor those lately found out of reach.
function IN.foes(m)
	local me = string.lower(tostring(game.player.name or "")) .. "'s "
	local ok, list = pcall(function() return game.world:find({ monster = true, sort = "distance", within = m }) end)
	local out, now = {}, os.clock()
	for _, o in ipairs(ok and type(list) == "table" and list or {}) do
		C.breathe(1)
		if string.sub(string.lower(tostring(o.name or "")), 1, #me) ~= me and (passed[o.id] or -100) + 30 < now then
			out[#out + 1] = o
		end
	end
	return out
end
-- How many of them are in sight, counted up to `enough`.
function IN.count(m, enough)
	local n = 0
	for _, o in ipairs(IN.foes(m)) do
		C.breathe(3)
		if QS().in_sight(o) then
			n = n + 1
			if n >= enough then
				break
			end
		end
	end
	return n
end
function IN.near(m)
	for _, o in ipairs(IN.foes(m)) do
		C.breathe(3)
		if QS().in_sight(o) then
			return o
		end
	end
	return nil
end
-- Those still in reach when a fight ended with Tank idle: it can't fight them. Not stopped for again for a while.
function IN.pass()
	for k, at in pairs(passed) do
		if os.clock() - at > 60 then
			passed[k] = nil
		end
	end
	for _, o in ipairs(IN.foes(IN.reach())) do
		passed[o.id] = os.clock()
	end
end

-- Where you walked, and how many monsters were about there: the way back out of a crowd.
local function crumb()
	local p = game.player.position
	if p == nil or p.cell == nil then
		return
	end
	local last = IN.crumbs[#IN.crumbs]
	if last ~= nil and QS().dist(last.at, p) < 6 then
		return
	end
	IN.crumbs[#IN.crumbs + 1] = { at = { cell = p.cell, x = p.x, y = p.y, z = p.z }, n = #IN.foes(30) }
	if #IN.crumbs > 40 then
		table.remove(IN.crumbs, 1)
	end
end
-- Whether a walk stops here to fight, and why. Asked many times a second; looked into twice.
function IN.met()
	if os.clock() - seen.at < 0.5 then
		return seen.why
	end
	seen = { at = os.clock() }
	crumb()
	local Q = QS()
	if IN.on and IN.near(IN.reach()) ~= nil then
		seen.why = "in reach"
		return seen.why
	end
	local crowd = IN.crowd()
	if crowd > 0 and Q.struck_lately() and IN.count(IN.NEAR, crowd) >= crowd then
		local h = game.player.health
		if not Q.in_dungeon() or (h ~= nil and (h.max or 0) > 0 and h.current < h.max * 0.85) then
			seen.why = "a crowd"
		end
	end
	return seen.why
end
function IN.forget()
	seen, IN.crumbs = { at = -100 }, {}
end

-- Too many at once: back the way you came to where few were about, at least 20 m off, and fought there as they come.
-- Healed first, when that's wanted. Answers whether it went.
local backs = {}
function IN.give_ground()
	local most, now = IN.most(), os.clock()
	if most == 0 or C.job ~= nil or not C.alive() then
		return false
	end
	for i = #backs, 1, -1 do
		if now - backs[i] > 120 then
			table.remove(backs, i)
		end
	end
	local h = game.player.health
	if #backs >= 3 or (backs[#backs] ~= nil and now - backs[#backs] < 15) or h == nil or h.current < (h.max or 0) * 0.5
		or IN.count(IN.NEAR, most + 1) <= most then
		return false
	end
	local p, to = game.player.position, nil
	for i = #IN.crumbs, 1, -1 do
		local c = IN.crumbs[i]
		local d = p ~= nil and QS().dist(c.at, p) or nil
		if d == nil or d > 150 then
			break
		elseif d >= 20 and c.n <= most / 3 then
			to = c.at
			break
		end
	end
	if to == nil then
		return false
	end
	backs[#backs + 1] = now
	C.info("More than %d monsters on you: falling back to fight them as they come.", most)
	C.run("falling back", function()
		require("restock").walk_to(function() return to end, function()
			local q = game.player.position
			return QS().stopping or q == nil or QS().dist(q, to) <= 4
		end, true, "Quest", true)
		return "hold"
	end)
	return true
end
return IN
