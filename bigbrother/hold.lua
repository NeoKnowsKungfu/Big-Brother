-- Keeping a fight going until it's done: the one place that does it, for every quest step, daily, loop, callout and boss.
--
-- (28 Dec 07:13, Sir Bellas: the daily said "Fighting Sir Bellas" while Tank only monitored, until the player pressed
-- Start Hunting himself. Seven fights each had their own copy of "is it still hunting?": one never turned it back on,
-- the others only after 20 seconds, none saw a Tank left paused, and a fight on the way always ended by switching
-- hunting off, whatever it had interrupted.)
--
-- A fight takes a claim: H.want{...}. Each second of its loop asks H.keep(claim), which sees that the engine is really
-- hunting, and turns it back on when anything else switched it off or left it paused. H.done(claim) ends it. A smaller
-- fight inside it (on the way to a corpse, say) ends with H.back(), which hands back to the fight it interrupted.
-- And one fighter at a time. In a dungeon Pyreal's patrol was left to fight beside a Tank that only healed: at Sir
-- Bellas each waited on the other and neither cast a thing for as long as he let it. The patrol roams (where it isn't
-- known where they stand); the moment there's something to fight it's switched off and Tank fights, then it roams on.
-- (With RynthAI as the engine it does both, as before.)
-- What it never overrides: you pressing Stop Hunting, Stop Monitor or Cancel All; Tank stopping for a reason of its own
-- (a full pack, no components, a death it couldn't get ready from); or being somewhere else than the fight.

local C = require("core")
local H = { claims = {} }

H.GRACE = 3        -- seconds not hunting before it's turned back on
H.AWAY = 15        -- seconds somewhere else before the fight is over
H.TRIES = 6        -- times in a row it's turned on without taking
H.FAR = 300        -- metres off that is somewhere else, outdoors
H.MEET = 15        -- a monster in sight this near ends the patrol's turn
H.CALM = 4         -- seconds with nothing to fight before the patrol roams on
H.CLOSE = 14       -- how near one is walked to that stands further off than Tank fights

local function T()
	return require("tank")
end
local function QS()
	return require("qscript")
end

-- Tank's own reasons to stop, which stand.
local ITS_OWN = { "pack is full", "spell components", "not ready", "stopped by you", "died", "left the world" }
local function own_reason(st)
	local why = string.lower(tostring(st.stop_reason or st.why or ""))
	for _, w in ipairs(ITS_OWN) do
		if string.find(why, w, 1, true) then
			return tostring(st.stop_reason or st.why)
		end
	end
	return nil
end

local function top()
	for i = #H.claims, 1, -1 do
		if H.claims[i].off == nil then
			return H.claims[i]
		end
	end
	return nil
end
H.top = top

local function copy(p)
	return p ~= nil and p.cell ~= nil and { cell = p.cell, x = p.x, y = p.y, z = p.z } or nil
end
-- Whether you're about where the fight is: in its dungeon, or within H.FAR m of it.
local function about(at)
	local p = game.player.position
	if at == nil or p == nil or p.cell == nil then
		return true
	end
	if at.cell % 0x10000 >= 0x100 or p.cell % 0x10000 >= 0x100 then
		if math.floor(at.cell / 0x10000) == math.floor(p.cell / 0x10000) then
			return true
		end
	end
	local ok, d = pcall(function() return QS().flat(at) end)
	return ok and d ~= nil and d <= H.FAR
end

local function ask(c)
	c.asked = os.clock()
	return T().ask("bb_do", c.fresh and { what = "hunt", fresh = true, stay = c.stay } or { what = "hunt", quest = true })
end

-- `o`: stay (no route of its own there: yours, far off, isn't gone back to), name (what the fight is, for words), monster (fought first; nil: whatever's about), fresh (a daily's, not a
-- quest step's), patrol (Pyreal's patrol does the fighting: nothing is asked of Tank), quiet (hunting is on already),
-- close (walk up to one it wants that stands further off than Tank fights). In a task. Answers the claim.
function H.want(o)
	local c = { name = o.name or o.monster or "the fight", monster = o.monster, fresh = o.fresh == true, stay = o.stay == true, patrol = o.patrol == true,
		close = o.close == true, tries = 0, at = copy(game.player.position) }
	H.claims[#H.claims + 1] = c
	if c.monster ~= nil then
		T().ask("bb_do", { what = "target", monster = c.monster, on = true })
	end
	if not c.patrol and not o.quiet then
		ask(c)
	end
	return c
end

-- Out of the list, nothing asked of Tank.
function H.drop(c)
	for i = #H.claims, 1, -1 do
		if H.claims[i] == c then
			table.remove(H.claims, i)
		end
	end
end
-- The fight is over: its monster fought as any other again, and back to the fight it was inside of, else monitoring.
function H.done(c)
	if c == nil then
		return
	end
	H.drop(c)
	if c.off == nil then
		H.back()
	end
	if c.monster ~= nil then
		T().ask("bb_do", { what = "target", monster = c.monster, on = false })
	end
end
-- After a smaller fight or a walk: the fight it interrupted goes on; with none, `else_what` ("monitor" when not said).
function H.back(else_what)
	local c = top()
	if c ~= nil and not c.patrol then
		return ask(c)
	end
	return T().ask("bb_do", { what = c ~= nil and "monitor" or else_what or "monitor", quest = else_what == "hunt" or nil })
end
-- You stopped it (Stop Hunting, Stop Monitor, Cancel All): every fight under way ends, none turned back on.
function H.let_go(why)
	for _, c in ipairs(H.claims) do
		c.off = c.off or why or "you stopped hunting"
	end
end
-- A script begins or ends: none of an earlier one's fights left behind by an error.
function H.reset()
	H.claims = {}
end
-- The fight moved on purpose (another spot, back into an arena).
function H.moved(c)
	if c ~= nil then
		c.at, c.away, c.bad = copy(game.player.position), nil, nil
	end
end

-- One of `c`'s monsters in sight, further off than Tank fights from here, and Tank idle: up to it.
local function close_in(c, st)
	if not c.close or c.monster == nil or tostring(st.state) ~= "Idle" then
		c.idle = nil
		return
	end
	local foe = QS().monster_like(c.monster, 120)
	if foe == nil or (foe:distance() or 0) <= H.CLOSE then
		c.idle = nil
		return
	end
	c.idle = c.idle or os.clock()
	if os.clock() - c.idle < 2 or C.vitals_hold(false) ~= nil then
		return
	end
	c.idle = nil
	local id = foe.id
	C.run("closer to " .. tostring(foe.name), function()
		require("restock").walk_to(function() return id end, function()
			local ok, o = pcall(function() return game.world:get(id) end)
			return not ok or o == nil or (o:distance() or 0) <= H.CLOSE
		end, false, "Quest", true)
		return "hold"
	end)
	if c.off == nil then
		ask(c)
	end
end

-- Nothing left to fight here: Pyreal's patrol takes the character on again. (One it wants in sight is walked up to.)
local function roam_on(c, st)
	if tostring(st.state) ~= "Idle" or QS().foe_at_hand(25) ~= nil or not QS().in_dungeon()
		or (c.monster ~= nil and QS().monster_like(c.monster, 60) ~= nil) then
		c.calm = nil
		return false
	end
	c.calm = c.calm or os.clock()
	if os.clock() - c.calm < H.CALM then
		return false
	end
	c.calm = nil
	c.patrol = QS().patrol_on(c.name, true) == true
	if not c.patrol then
		c.roams = false
		ask(c)
	end
	return c.patrol
end

-- Once a second from the fight's loop. Answers true while it's on (or is being put right), or false and why it's over.
function H.keep(c)
	if c.off ~= nil then
		return false, c.off
	end
	-- (Something of Big Brother's has the character, or you're not up yet: its turn comes after.)
	if C.job ~= nil or QS().fighting or not C.alive() or not C.in_world() or C.in_portal_space() or require("death").holding then
		c.bad = nil
		return true
	end
	if c.patrol then
		c.bad = nil
		if not about(c.at) then
			c.away = c.away or os.clock()
			if os.clock() - c.away >= H.AWAY then
				return false, "you're no longer where the fight is"
			end
			return true
		end
		c.away, c.at = nil, copy(game.player.position) or c.at
		if not require("rynth").on() and QS().foe_at_hand(H.MEET) ~= nil then
			c.met = c.met or os.clock()
			if os.clock() - c.met >= 1 then
				c.met, c.patrol, c.roams = nil, false, true
				QS().end_patrol()
				H.moved(c)
				ask(c)
			end
		else
			c.met = nil
		end
		return true
	end
	local st = C.ask_tank()
	if c.off ~= nil then
		return false, c.off
	end
	if st == nil or C.job ~= nil then
		return true
	end
	if st.mode == "buffing" or (st.mode == "hunting" and not st.paused) then
		c.bad, c.away = nil, nil
		if c.asked ~= nil and os.clock() - c.asked > 10 then
			c.tries = 0
		end
		-- (Where the fight is, as it wanders; not a place far off all at once, a lifestone after a death say.)
		if about(c.at) then
			c.at = copy(game.player.position) or c.at
		end
		if c.roams and roam_on(c, st) then
			return true
		end
		close_in(c, st)
		return true
	end
	c.bad = c.bad or os.clock()
	if not about(c.at) then
		c.away = c.away or os.clock()
		if os.clock() - c.away >= H.AWAY then
			return false, "hunting stopped, and you're no longer where the fight is"
		end
		return true
	end
	c.away = nil
	if os.clock() - c.bad < H.GRACE then
		return true
	end
	local why = st.mode == "stopped" and own_reason(st) or nil
	if why ~= nil then
		return false, "hunting stopped (" .. why .. ")"
	end
	if c.tries >= H.TRIES then
		return false, "Tank wouldn't go back to hunting (" .. tostring(st.stop_reason or st.why or st.mode) .. ")"
	end
	c.tries, c.bad = c.tries + 1, nil
	if c.tries == 1 then
		C.info("%s isn't done and hunting was %s: turning it back on.", c.name, st.paused and "paused" or st.mode == "monitoring" and "off (monitoring only)" or "off")
	end
	pcall(function() require("telemetry").event("hunt_back_on", { fight = c.name, was = st.paused and "paused" or st.mode, n = c.tries }) end)
	ask(c)
	return true
end

return H
