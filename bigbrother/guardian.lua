-- Big Brother Mode (Hunt tab): watches how close to death the hunting comes, and plays safer the more often it
-- does: heals earlier, pulls fewer monsters, sticks with a nearby fellow, and, after dying twice in one place,
-- goes to the fallback hunting spot instead. Tank's own settings are kept and put back when it is turned off,
-- or after a long calm.

local C = require("core")
local T = require("tank")
local GD = { status = "Off", level = 0, changed = {} }

local CLOSE = 0.30 -- a close call: health under this
local WINDOW = 15 * 60 -- close calls counted over this, seconds
local CALM = 45 * 60 -- with no close call for this long, the settings go back
local DEATH_WINDOW = 60 * 60
-- Each level: what it asks of Tank. Fractions of the range as Tank keeps them (meters / 240).
local LEVELS = {
	{ calls = 2, set = { ["Recharge-Norm-HitP"] = 65, ["Recharge-NoTarg-HitP"] = 90 }, words = "heal earlier (at 65% in a fight)" },
	{ calls = 3, set = { ["Recharge-Norm-HitP"] = 75, ["Recharge-NoTarg-HitP"] = 95, ApproachDistance = 10 / 240, AttackDistance = 30 / 240 },
		words = "heal at 75%, run at monsters only within 10 m and attack only within 30 m, so fewer come at once" },
	{ calls = 5, set = { ["Recharge-Norm-HitP"] = 85, ["Recharge-NoTarg-HitP"] = 100, ApproachDistance = 5 / 240, AttackDistance = 20 / 240 },
		words = "heal at 85%, pull only what's within 5 m, and go for nothing past 20 m unless it hits you" },
}

local calls, deaths = {}, {}
-- Getting out of a fight going badly: how, the dips under the mark (seconds), and whether one is under way.
GD.ESCAPES = { "/ls", "Lifestone Recall spell", "Portal Recall spell" }
local ESCAPE_WINDOW = 120
local dips, dipped, escaping = {}, false, false
local last_call, below = -1e9, false

local function now()
	return os.clock()
end
local function recent(list, span)
	local out = {}
	for _, t in ipairs(list) do
		if now() - (type(t) == "table" and t.at or t) <= span then
			out[#out + 1] = t
		end
	end
	return out
end

-- Tank's settings as they were before Big Brother Mode touched them, kept to be put back.
local function remember(name)
	C.S.bb_mode_saved = C.S.bb_mode_saved or {}
	if C.S.bb_mode_saved[name] == nil then
		C.S.bb_mode_saved[name] = T.values[name]
	end
end
-- Tank told your own range while it's kept shorter, so what hits you from further off is still answered.
local function own_range()
	if T.values.BBOwnRange ~= nil then
		local own = tonumber((C.S.bb_mode_saved or {}).AttackDistance) or 0
		if tonumber(T.values.BBOwnRange) ~= own then
			T.set("BBOwnRange", own)
		end
	end
end
local function apply(level)
	local l = LEVELS[level]
	for name, v in pairs(l.set) do
		local cur = tonumber(T.values[name])
		-- Only ever safer than what the player set: higher heal marks, shorter pulls.
		local safer = cur == nil or (string.find(name, "HitP") and v > cur) or (not string.find(name, "HitP") and v < cur)
		if safer then
			remember(name)
			T.set(name, v)
		end
	end
	GD.level = level
	own_range()
	C.save()
	C.say("Big Brother Mode: %d close calls lately. Playing safer: %s.", #recent(calls, WINDOW), l.words)
end
function GD.restore(quiet)
	for name, v in pairs(C.S.bb_mode_saved or {}) do
		T.set(name, v)
	end
	C.S.bb_mode_saved = nil
	GD.level = 0
	own_range()
	C.save()
	if not quiet then
		C.say("Big Brother Mode: your own vitals and ranges are back.")
	end
end

-- Kept close with nothing that close to fight: your own ranges come back (the healing stays early), until the next close call.
-- (29 Dec 12:25: idle for a minute and a half with cows 34 m off, "fights within 20 m", and 45 calm minutes to go.)
GD.IDLE = 45
local bored = nil
function GD.ease(frac)
	local kept = C.S.bb_mode_saved
	local own = kept and tonumber(kept.AttackDistance)
	local near = C.tank.mode == "hunting" and tonumber(string.match(tostring(C.tank.why_not or ""), "^Nearest monster is (%d+) m away; fights within")) or nil
	if own == nil or near == nil or near > own * 240 or frac < 0.9 or C.job ~= nil then
		bored = nil
		return
	end
	bored = bored or now()
	if now() - bored < GD.IDLE then
		return
	end
	bored = nil
	for _, name in ipairs({ "AttackDistance", "ApproachDistance" }) do
		if kept[name] ~= nil then
			T.set(name, kept[name])
			kept[name] = nil
		end
	end
	GD.level = math.min(GD.level, 1)
	own_range()
	C.save()
	C.info("Big Brother Mode: nothing to fight that close, and you're healthy: your own range (%d m) is back until the next close call.", math.floor(own * 240 + 0.5))
end

-- The nearest fellow, within 60 m: their name, or nil.
local function nearest_fellow()
	local f = game.player.fellowship
	local best, bd = nil, 60
	for _, m in ipairs(f and f.members or {}) do
		if m.id ~= game.player.id then
			local o = game.world:get(m.id)
			local d = o and o:distance()
			if d ~= nil and d < bd then
				best, bd = m.name, d
			end
		end
	end
	return best
end

-- A death, where it happened.
function GD.died(p)
	if not C.S.bb_mode then
		return
	end
	local block = p and p.cell and math.floor(p.cell / 0x10000) or nil
	deaths[#deaths + 1] = { at = now(), block = block }
	local same = 0
	for _, d in ipairs(recent(deaths, DEATH_WINDOW)) do
		if d.block ~= nil and d.block == block then
			same = same + 1
		end
	end
	if GD.level < #LEVELS then
		apply(math.min(#LEVELS, GD.level + 1))
	end
	if same >= 2 and C.S.bb_move and C.S.bb_fallback ~= nil then
		GD.move = true
		C.say("Big Brother Mode: died %d times here within the hour. Once you're back on your feet, it goes to your fallback spot instead.", same)
	end
end

-- Out of a fight going badly: recalled, then Tank heals, buffs and goes back as after a death.
local function escape()
	escaping = true
	local where = game.player.position
	local how = C.S.bb_escape_how or GD.ESCAPES[1]
	C.say("Big Brother Mode: this fight is going badly (health under %d%% %d times in 2 minutes). Getting out by %s.",
		C.S.bb_escape_pct or 35, #dips, how)
	C.spawn("guardian", function()
		local ran, busy = C.run("getting out of a losing fight", function()
			local R = require("restock")
			local ok, why
			if how == "Lifestone Recall spell" then
				ok, why = R.cast_recall(R.LIFESTONE_RECALL, 8)
			elseif how == "Portal Recall spell" then
				ok, why = R.cast_recall(R.PORTAL_RECALL, 8)
			else
				-- Begun within 8 s or given up: Tank is paused meanwhile, and a recall that won't begin mustn't leave
				-- you standing in the fight unhealed (in a log it waited 25 s until Cancel was pressed).
				ok, why = C.recall(function() return C.type("/ls") end, 8)
			end
			if not ok then
				-- (27 Dec 01:56: "Hunting on." seven seconds after three deaths had stopped the hunt.)
				local on = C.ask_tank().mode == "hunting"
				C.say("Big Brother Mode: couldn't get out (%s).%s", C.cancel_why == "death" and "you died first" or tostring(why), on and " Hunting on." or " Hunting is stopped.")
				return
			end
			local told, said = T.ask("bb_escaped", { at = where and { cell = where.cell, x = where.x, y = where.y, z = where.z } or nil })
			if told then
				C.info("Big Brother Mode: out. Healing and rebuffing, then back to it.")
			else
				C.say("Big Brother Mode: out, but Tank didn't answer (%s).", tostring(said))
			end
		end)
		if not ran then
			C.info("Big Brother Mode: couldn't get out now: %s.", tostring(busy))
		end
		dips, dipped, escaping = {}, false, false
	end)
end
-- Health dipping under the mark while hunting, counted; enough of them in two minutes, out.
local function watch_escape(frac)
	if not C.S.bb_escape or escaping or not C.alive() or C.tank.mode ~= "hunting" then
		dipped = false
		return
	end
	local mark = (C.S.bb_escape_pct or 35) / 100
	if frac < mark and not dipped then
		dipped = true
		dips = recent(dips, ESCAPE_WINDOW)
		dips[#dips + 1] = now()
		if #dips >= (C.S.bb_escape_times or 2) and C.job == nil then
			escape()
		end
	elseif frac >= mark + 0.15 then
		dipped = false
	end
end
GD.watch_escape = watch_escape

-- Every second or so.
function GD.tick()
	do
		local h = game.player.health
		watch_escape(h and h.max and h.max > 0 and (h.current or 0) / h.max or 1)
	end
	if not C.S.bb_mode then
		GD.status = "Off"
		return
	end
	local h = game.player.health
	local frac = h and h.max and h.max > 0 and (h.current or 0) / h.max or 1
	if C.alive() and frac < CLOSE and not below then
		below = true
		if now() - last_call > 20 then
			last_call = now()
			calls[#calls + 1] = now()
			local n = #recent(calls, WINDOW)
			for i = #LEVELS, 1, -1 do
				if n >= LEVELS[i].calls and GD.level < i then
					apply(i)
					break
				end
			end
			if C.S.bb_stick and n >= 2 and C.tank.following == nil then
				local who = nearest_fellow()
				if who ~= nil then
					T.act("follow", { name = who, hunt = true })
					C.info("Big Brother Mode: sticking with %s, the nearest fellow, and hunting with them.", who)
				end
			end
		end
	elseif frac >= CLOSE + 0.1 then
		below = false
	end
	-- (Left over from before you logged out: it was never put back.)
	if GD.level == 0 and C.S.bb_mode_saved ~= nil and next(C.S.bb_mode_saved) ~= nil and C.tank.controls and T.values.AttackDistance ~= nil then
		GD.restore()
	end
	GD.ease(frac)
	if GD.level > 0 and now() - last_call > CALM then
		C.info("Big Brother Mode: calm for %d minutes.", math.floor(CALM / 60))
		GD.restore()
	end
	if GD.move and C.job == nil and C.alive() and C.in_world() then
		GD.move = false
		C.spawn("guardian", function()
			C.run("going to your fallback spot", function()
				local ok, why = require("travel").to(C.S.bb_fallback)
				if ok then
					T.hunt(true)
					C.info("Big Brother Mode: at your fallback spot, hunting.")
				else
					C.say("Big Brother Mode: couldn't get to your fallback spot (%s).", tostring(why))
				end
			end)
		end)
	end
	local n, d = #recent(calls, WINDOW), #recent(deaths, DEATH_WINDOW)
	GD.status = string.format("Watching. Close calls in the last 15 minutes: %d. Deaths in the last hour: %d. %s", n, d,
		GD.level == 0 and "Your own settings." or ("Playing safer: " .. LEVELS[GD.level].words .. "."))
end

-- Turned on or off.
function GD.set(on)
	C.S.bb_mode = on
	if not on and C.S.bb_mode_saved ~= nil then
		GD.restore()
	end
	C.save()
end

return GD
