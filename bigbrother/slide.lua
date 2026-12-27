-- Slide casting (Hunt tab, "Slide casting (PvE only)"; 26 Dec): while Tank or RynthAI casts at a monster, the
-- character slides back and to one side, as mages did in retail, and steps out of the way of a monster's bolt.
--
-- PvE only, never PvP. Conquest bans any plugin that takes actions for the player in PvP (PvP rule addendum, 4 May),
-- so it does nothing while you are PK or PK Lite, nothing when the target isn't a monster, and nothing for ten
-- minutes after a player's blow lands on you.
--
-- How the server takes it (ACE, Player_Magic.cs): a cast is turned toward its target, then the gesture plays, and
-- the spell goes when the gesture ends, if you face the target within the server's angle (it turns you again if
-- not). Moving during the gesture ends it early. Only a PK's cast fizzles after moving more than 6 m ("Your movement
-- disrupted spell casting!"); a non-PK's doesn't. Strafing and backing up don't change where you face, so the spell
-- still goes. Moving while the server still turns you spoils the turn, so the slide waits a moment (Casting delay)
-- after the cast is sent.
--
-- None of the timings are the retail ones: what works on Conquest is found by trying it. With Debug logging on, each
-- cast says when it was sent, when the slide started and stopped, and how it ended (landed, resisted, disrupted,
-- fizzled, nothing heard), and every 10 casts a sum compares slid casts with standing ones.
--
-- Pyreal: nav.motion holds a control (two at once from API 0.15: backward and a strafe, a diagonal) and lets go by
-- itself after `ms`, and whatever is held is let go when the plugin stops or unloads. nav.walkable says whether the
-- way is clear (a wall, a door or a drop). world.object_moved says where a moving object is, a metre at a time.

local C = require("core")
local SL = { lines = {} }

SL.DIRS = { "Alternating", "Left", "Right", "Adaptive" }
SL.LOOK = 3 -- metres of ground checked before sliding
SL.BOLT_SPEED = 6 -- metres a second: slower is a walking thing, not a bolt
SL.BOLT_MISS = 2.5 -- a bolt passing nearer than this is coming at you
SL.BOLT_SOON = 1.6 -- seconds: a bolt reaching you later than this is left for now
SL.CAST_TIMEOUT = 4 -- seconds after a cast with nothing heard: over
SL.PVP_HOLD = 600 -- seconds off after a player hits you
SL.PK_BITS = 0x04 + 0x40 -- PlayerKillerStatus (property 134): PK, PK Lite

-- The state: "idle", "armed" (a cast sent, waiting the delay), "sliding" (a control held).
SL.state = "idle"
SL.cast = nil -- { at, target, spell, slid, from, ended }
SL.held = nil -- { keys, till, turn }
SL.side = "left"
SL.count = 0 -- casts the side has been kept for
SL.stats = { slid = { n = 0, ms = 0, landed = 0, missed = 0, disrupted = 0, fizzled = 0, quiet = 0 },
	stood = { n = 0, ms = 0, landed = 0, missed = 0, disrupted = 0, fizzled = 0, quiet = 0 } }
SL.pvp_until = -1000
SL.why = nil -- why the last cast wasn't slid (shown on the Hunt tab)
SL.bolts = {} -- id -> { at, p, v }
SL.bolt_seen = -1000 -- when a bolt was last tracked (Adaptive falls back to alternating without)
SL.dodged = {} -- the last sides dodged to
local looping = false

local function S()
	return C.S
end

local function log(fmt, ...)
	local ok, text = pcall(string.format, fmt, ...)
	text = "Slide casting: " .. (ok and text or tostring(fmt))
	if S().slide_debug then
		C.say("%s", text)
	else
		-- (Kept apart, in a section of their own in Collect Logs: 400 lines of what Big Brother said were nearly all
		-- slides, 27 Dec, and the evening's trips and deaths had scrolled away.)
		SL.lines[#SL.lines + 1] = os.date("%H:%M:%S ") .. (ok and string.sub(text, 16) or text)
		while #SL.lines > 60 do
			table.remove(SL.lines, 1)
		end
	end
end
SL.log = log

-- Metres east (x) and north (y), in the one frame every place on the land shares.
local function meters(p)
	return require("step").meters(p)
end
-- And back: a place `x`, `y` (that frame) on the same ground as `like`.
local function place(x, y, like)
	if like.cell ~= nil then
		local block = math.floor(like.cell / 0x10000)
		return { cell = like.cell, x = x - math.floor(block / 0x100) * 192, y = y - block % 0x100 * 192, z = like.z }
	end
	return { ns = y / 240 - 101.95, ew = x / 240 - 101.95 }
end
SL.place = place

-- The world direction (east, north) of a heading (degrees clockwise from north).
local function dir(h)
	local r = math.rad(h)
	return math.sin(r), math.cos(r)
end
-- The heading from a to b (metres), degrees clockwise from north.
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local function heading_to(a, b)
	local h = math.deg(atan2(b.x - a.x, b.y - a.y))
	return (h + 360) % 360
end
SL.heading_to = heading_to

-- The headings of a slide to `side` ("left" or "right"): back and to that side, the diagonal between the two keys.
function SL.slide_heading(facing, side)
	return (facing + (side == "left" and 225 or 135)) % 360
end

-- Whether you're PK (or PK Lite): nil when the game doesn't say.
function SL.pk()
	local ok, n = pcall(game.player_int, 134)
	if not ok or type(n) ~= "number" then
		return nil
	end
	return bit32.band(n, SL.PK_BITS) ~= 0
end

local function class_of(id)
	local ok, o = pcall(function() return game.world:get(id) end)
	return ok and o ~= nil and o.class or nil
end

-- Whether slide casting may move you now: answers false and why not.
function SL.allowed(target)
	if S().slide_on ~= true then
		return false, "off"
	end
	local held_off = require("live").off("slide")
	if held_off ~= nil then
		return false, "off for this version: " .. held_off
	end
	if SL.pk() == true then
		return false, "you're PK: never in PvP"
	end
	if os.clock() < SL.pvp_until then
		return false, "a player hit you: off for ten minutes (never in PvP)"
	end
	if target ~= nil and class_of(target) ~= "Monster" then
		return false, "the target isn't a monster: never in PvP"
	end
	if not C.in_world() or not C.alive() then
		return false, "not in the world"
	end
	if C.job ~= nil then
		return false, "Big Brother is busy (" .. tostring(C.job) .. ")"
	end
	return true
end

-- Whether the ground `meters` (default SL.LOOK) along heading `h` is clear: true, false, or nil when unknown.
function SL.clear(h, meters_far)
	local p = game.player.position
	local m = meters(p)
	if p == nil or m == nil then
		return nil
	end
	local dx, dy = dir(h)
	local far = meters_far or SL.LOOK
	local ok, r = pcall(nav.walkable, p, place(m.x + dx * far, m.y + dy * far, p))
	if not ok or type(r) ~= "table" then
		return nil
	end
	return r.clear == true
end

-- The side to slide to for this cast.
function SL.pick_side()
	local how = tostring(S().slide_dir or "Alternating")
	local facing = tonumber(game.player.heading) or 0
	local want
	if how == "Left" or how == "Right" then
		want = string.lower(how)
	else
		local every = math.max(1, math.floor(tonumber(S().slide_every) or 1))
		-- Adaptive: away from the last bolt while one was seen lately, else as Alternating.
		if how == "Adaptive" and SL.threat_side ~= nil and os.clock() - SL.bolt_seen < 10 then
			want = SL.threat_side
		else
			SL.count = SL.count + 1
			-- Kept for `every` casts, now and then one more: no beat to read.
			if SL.count > every and not (every > 1 and math.random() < 0.25) then
				SL.side = SL.side == "left" and "right" or "left"
				SL.count = 1
				SL.changed_at = os.clock()
			end
			want = SL.side
		end
	end
	-- Not into a wall or off a drop: the other side, else none.
	local other = want == "left" and "right" or "left"
	if SL.clear(SL.slide_heading(facing, want)) == false then
		if how ~= "Left" and how ~= "Right" and SL.clear(SL.slide_heading(facing, other)) ~= false then
			return other
		end
		return nil, "a wall or a drop that way"
	end
	return want
end

local function keys_for(side)
	return { "backward", side == "left" and "strafe_left" or "strafe_right" }
end

-- Let go of whatever is held.
function SL.release(why)
	local h = SL.held
	SL.held = nil
	if h ~= nil then
		pcall(nav.release, h.keys[1])
		pcall(nav.release, h.keys[2])
		log("let go (%s).", why or "done")
	end
	if SL.state == "sliding" then
		SL.state = SL.cast ~= nil and not SL.cast.ended and "armed" or "idle"
	end
end

-- Hold a slide to `side` for `ms`; `aim` keeps facing that target (Rotation adjustment).
function SL.hold(side, ms, aim)
	local keys = keys_for(side)
	local turn = S().slide_turn == true and aim ~= nil
	local ok, err
	if turn then
		-- Held until let go, so a turn can be made beside it (nav.face keeps a held control on).
		ok, err = pcall(nav.motion, keys)
	else
		-- Pyreal lets go by itself after ms, whatever happens to Big Brother meanwhile.
		ok, err = pcall(nav.motion, keys, ms)
	end
	if not ok then
		log("Pyreal refused the slide: %s.", tostring(err))
		return false
	end
	SL.held = { keys = keys, till = os.clock() + ms / 1000, turn = turn, aim = aim, side = side, faced = false }
	SL.state = "sliding"
	SL.dodged[#SL.dodged + 1] = side
	if #SL.dodged > 4 then
		table.remove(SL.dodged, 1)
	end
	return true
end

local function outcome_bucket(c)
	return c.slid and SL.stats.slid or SL.stats.stood
end

-- A cast ended: how, and the sums.
function SL.ended(how)
	local c = SL.cast
	if c == nil or c.ended then
		return
	end
	c.ended = true
	local ms = math.floor((os.clock() - c.at) * 1000)
	local b = outcome_bucket(c)
	b.n, b.ms = b.n + 1, b.ms + ms
	b[how] = (b[how] or 0) + 1
	log("cast %s %s after %d ms%s.", tostring(c.spell or "?"), how, ms, c.slid and (" (slid " .. c.slid .. ")") or " (standing)")
	if SL.held ~= nil and SL.held.cast == c then
		SL.release("the cast " .. how)
	end
	if SL.state == "armed" then
		SL.state = "idle"
	end
	SL.cast = nil
	if (SL.stats.slid.n + SL.stats.stood.n) % 10 == 0 then
		log("%s", SL.summary())
	end
end

local function avg(b)
	return b.n > 0 and math.floor(b.ms / b.n) or 0
end
function SL.summary()
	local s, t = SL.stats.slid, SL.stats.stood
	return string.format("%d slid casts (%d landed, %d resisted or missed, %d disrupted, %d fizzled, %d heard nothing; %d ms each)," ..
		" %d standing (%d landed; %d ms each).", s.n, s.landed, s.missed, s.disrupted, s.fizzled, s.quiet, avg(s), t.n, t.landed, avg(t))
end

-- What the Hunt tab shows.
function SL.status()
	if S().slide_on ~= true then
		return "Off."
	end
	local s = SL.stats.slid
	local line = s.n > 0 and string.format("%d casts slid, %d landed, %d disrupted.", s.n, s.landed, s.disrupted) or "On: slides while casting at monsters."
	if SL.why ~= nil then
		line = line .. " Last one not slid: " .. SL.why .. "."
	end
	return line
end

-- The fast loop, only while something is going on.
local function step()
	local now = os.clock()
	local c = SL.cast
	if SL.held ~= nil then
		local h = SL.held
		if not SL.allowed(nil) then
			SL.release("not allowed now")
		elseif now >= h.till then
			SL.release("the slide's time is up")
		elseif h.turn and not h.faced and h.aim ~= nil and now >= h.till - (h.ms or 0) / 2000 then
			-- Halfway: turned back on the target, as the slide has carried you off its line.
			local me, o = meters(game.player.position), nil
			pcall(function() o = game.world:get(h.aim) end)
			local tm = o and o.position and meters(o.position)
			if me ~= nil and tm ~= nil then
				pcall(nav.face, heading_to(me, tm))
			end
			h.faced = true
		end
	end
	if c ~= nil and not c.ended then
		if now - c.at > SL.CAST_TIMEOUT then
			SL.ended("quiet")
		elseif SL.state == "armed" and not c.slid and not c.skipped and now - c.at >= (tonumber(S().slide_delay) or 0) / 1000 then
			local ok, why = SL.allowed(c.target)
			-- Something else moving you (a route, the player's keys): left alone.
			local m = meters(game.player.position)
			if ok and c.from ~= nil and m ~= nil and math.sqrt((m.x - c.from.x) ^ 2 + (m.y - c.from.y) ^ 2) > 0.7 then
				ok, why = false, "you were already moving"
			end
			local side = c.side
			if ok and side == nil then
				side, why = SL.pick_side()
				c.side = side
				ok = side ~= nil
			end
			-- A pause after changing sides (Alternating), when asked for: the slide starts that much later.
			local pause = (tonumber(S().slide_pause) or 0) / 1000
			if ok and pause > 0 and SL.changed_at ~= nil and now - SL.changed_at < pause then
				return true
			end
			if ok then
				local ms = math.max(100, math.floor(tonumber(S().slide_ms) or 600))
				if SL.hold(side, ms, c.target) then
					SL.held.cast, SL.held.ms = c, ms
					c.slid = side
					log("sliding %s for %d ms, %d ms into the cast.", side, ms, math.floor((now - c.at) * 1000))
				end
			else
				c.skipped = true
				SL.why = why
				log("not sliding: %s.", tostring(why))
			end
		end
	end
	-- Bolts tracked: forgotten after a few seconds.
	for id, b in pairs(SL.bolts) do
		if now - b.at > 3 then
			SL.bolts[id] = nil
		end
	end
	return SL.held ~= nil or (SL.cast ~= nil and not SL.cast.ended) or next(SL.bolts) ~= nil
end
SL.step = step

function SL.wake()
	if looping then
		return
	end
	looping = true
	C.spawn("Slide casting", function()
		while true do
			local ok, more = pcall(step)
			if not ok then
				C.error("Slide casting", more)
				SL.release("an error")
				more = false
			end
			if not more then
				break
			end
			task.sleep(30)
		end
		looping = false
	end)
end

-- A cast sent at a creature (by Tank, RynthAI or you).
function SL.on_attack(e)
	if e == nil or e.kind ~= "magic" or S().slide_on ~= true then
		return
	end
	if SL.cast ~= nil and not SL.cast.ended then
		SL.ended("quiet")
	end
	SL.cast = { at = os.clock(), target = e.target, spell = e.spell, from = meters(game.player.position) }
	local ok, why = SL.allowed(e.target)
	if not ok then
		SL.cast.skipped, SL.why = true, why
		if why ~= "off" then
			log("not sliding: %s.", why)
		end
	end
	SL.state = SL.held ~= nil and "sliding" or "armed"
	log("cast %s sent at %s.", tostring(e.spell or "?"), tostring(e.target))
	SL.wake()
end

-- How a cast ended, from what the game says.
function SL.on_damage(e)
	if e == nil then
		return
	end
	if e.side == "taken" then
		-- A player's blow: off, never PvP.
		if e.id ~= nil and class_of(e.id) == "Player" then
			SL.pvp_until = os.clock() + SL.PVP_HOLD
			SL.release("a player hit you")
			if S().slide_on then
				C.say("Slide casting is off for ten minutes: a player hit you, and it's never used in PvP.")
			end
		end
		return
	end
	if e.side == "dealt" and e.spell ~= nil and SL.cast ~= nil then
		SL.ended("landed")
	end
end
function SL.on_resisted(e)
	if e ~= nil and e.side == "dealt" and SL.cast ~= nil then
		SL.ended("missed")
	end
end
function SL.on_landed(e)
	if SL.cast ~= nil then
		SL.ended("landed")
	end
end
function SL.on_line(e)
	if SL.cast == nil or e == nil then
		return
	end
	local t = tostring(e.text or "")
	if string.find(t, "movement disrupted spell casting", 1, true) then
		SL.ended("disrupted")
	elseif string.find(t, "Your spell fizzled", 1, true) then
		SL.ended("fizzled")
	end
end

-- Bolts: a thing that isn't a creature, flying at bolt speed, toward you.
-- (A spell's bolt is no item and no creature: Unknown or Misc; a monster's arrow or dart is ammunition.)
local FLYING = { Unknown = true, Misc = true, MissileWeapon = true }
local made = 0
function SL.on_created(e)
	if e == nil or S().slide_on ~= true or S().slide_defend ~= true or (e.class ~= nil and not FLYING[e.class]) then
		return
	end
	local now = os.clock()
	SL.bolts[e.id] = { at = now }
	-- Things made that never moved: forgotten now and then, the fast loop or not.
	made = made + 1
	if made % 50 == 0 then
		for id, b in pairs(SL.bolts) do
			if now - b.at > 3 then
				SL.bolts[id] = nil
			end
		end
	end
end
function SL.on_moved(e)
	local b = e and SL.bolts[e.id]
	if b == nil then
		return
	end
	local m, now = meters(e.position), os.clock()
	if m == nil then
		return
	end
	if b.p ~= nil and now > b.t then
		local dt = now - b.t
		b.v = { x = (m.x - b.p.x) / dt, y = (m.y - b.p.y) / dt }
	end
	b.p, b.t, b.at = m, now, now
	if b.v ~= nil and not b.dodged then
		SL.threat(e.id, b)
	end
	SL.wake()
end
function SL.on_removed(e)
	if e ~= nil then
		SL.bolts[e.id] = nil
	end
end

-- Whether a bolt (place `p`, velocity `v`, metres) comes at `me`: the seconds until it passes nearest, how near it
-- passes, and which side of you it passes on ("left" or "right" of where it flies; nil when not coming at you).
function SL.closing(p, v, me)
	local speed2 = v.x * v.x + v.y * v.y
	if speed2 < SL.BOLT_SPEED * SL.BOLT_SPEED then
		return nil
	end
	local rx, ry = me.x - p.x, me.y - p.y
	local t = (rx * v.x + ry * v.y) / speed2
	if t <= 0 or t > SL.BOLT_SOON then
		return nil
	end
	local cx, cy = p.x + v.x * t - me.x, p.y + v.y * t - me.y
	local miss = math.sqrt(cx * cx + cy * cy)
	if miss > SL.BOLT_MISS then
		return nil
	end
	-- Where you stand relative to its flight: the cross product's sign.
	local cross = v.x * ry - v.y * rx
	return t, miss, cross >= 0 and "left" or "right"
end

-- A bolt coming: slide out of its way, to the side it passes away from.
function SL.threat(id, b)
	local me = meters(game.player.position)
	if me == nil then
		return
	end
	local t, miss, of_flight = SL.closing(b.p, b.v, me)
	if t == nil then
		return
	end
	b.dodged = true
	SL.bolt_seen = os.clock()
	-- Away from the line: you stand on `of_flight` of it, so further that way. Turned into your own left or right.
	local facing = tonumber(game.player.heading) or 0
	local fx, fy = dir(facing)
	local rx, ry = fy, -fx -- your right
	-- The flight's own right is (v.y, -v.x); you are on its left when of_flight is "left".
	local ax, ay = b.v.y, -b.v.x
	if of_flight == "left" then
		ax, ay = -ax, -ay
	end
	local side = (ax * rx + ay * ry) >= 0 and "right" or "left"
	-- Head-on (it passes within half a metre): not the same side three times running.
	if miss < 0.5 and #SL.dodged >= 2 and SL.dodged[#SL.dodged] == side and SL.dodged[#SL.dodged - 1] == side then
		side = side == "left" and "right" or "left"
	end
	SL.threat_side = side
	local ok, why = SL.allowed(nil)
	if not ok then
		return
	end
	-- (Hunting or monitoring only: stopped, the character is yours to move. 26 Dec 23:00 to 23:37 it stepped you out of
	-- the way of the cows' bolts with hunting stopped after three deaths.)
	if require("tank").mode() == "stopped" then
		return
	end
	if SL.clear(SL.slide_heading(facing, side)) == false then
		local other = side == "left" and "right" or "left"
		if SL.clear(SL.slide_heading(facing, other)) == false then
			log("a bolt is coming, but walls or drops both ways.")
			return
		end
		side = other
	end
	if SL.held ~= nil then
		if SL.held.side == side then
			return
		end
		SL.release("a bolt the other way")
	end
	local ms = math.max(100, math.floor(tonumber(S().slide_ms) or 600))
	if SL.hold(side, ms, SL.cast and SL.cast.target) then
		SL.held.cast, SL.held.ms = SL.cast, ms
		if SL.cast ~= nil then
			SL.cast.slid = SL.cast.slid or side
		end
		log("a bolt %.1f s off, passing %.1f m from you: sliding %s.", t, miss, side)
	end
end

function SL.on_death()
	SL.release("you died")
	SL.cast, SL.state, SL.bolts = nil, "idle", {}
end

C.on("combat.attack", SL.on_attack)
C.on("combat.damage", SL.on_damage)
C.on("combat.resisted", SL.on_resisted)
C.on("combat.landed", SL.on_landed)
C.on("chat.line", SL.on_line)
C.on("world.object_created", SL.on_created)
C.on("world.object_moved", SL.on_moved)
C.on("world.object_removed", SL.on_removed)
C.on("character.death", SL.on_death)
C.on("session.logout", SL.on_death)

return SL
