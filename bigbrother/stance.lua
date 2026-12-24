-- Combat mode kept on (Settings, "Stay in combat mode"; on unless switched off): while Big Brother is hunting, looting,
-- travelling or doing a job, a character found out of combat mode for a few seconds is put back in it, so a weapon's
-- or wand's defenses (melee defense, missile defense and the like) stay up. Pyreal's automation goes to peace when it
-- has nothing to fight, and outside a fight (a trip, a quest's walk, Lazy Mode between kills) nothing kept it.
-- What needs peace says so (ST.peace_for): enlightening, putting gear back on, buffing another player.

local C = require("core")
local ST = {}

-- How long out of combat mode before it's put back, seconds (a weapon swap goes by way of peace for a moment); how
-- often it's looked at; and how long after asking before asking again.
ST.GRACE, ST.EVERY, ST.AGAIN = 2, 1, 4
local peace_until = 0
local out_since = nil
local asked_at = -100

-- Peace wanted for `seconds` (or until ST.peace_for(0)): not put back in combat mode meanwhile.
function ST.peace_for(seconds)
	peace_until = seconds > 0 and os.clock() + seconds or 0
end

-- Whether Big Brother is busy so combat mode is wanted: hunting (Tank or RynthAI), a job (a trip, a quest step, a
-- loop, looting), or Lazy Mode.
function ST.busy()
	if C.tank ~= nil and C.tank.mode == "hunting" then
		return true
	end
	if C.job ~= nil then
		return true
	end
	local ok, Z = pcall(require, "lazy")
	return ok and type(Z) == "table" and Z.on == true
end

local function in_peace()
	return (tonumber(game.player.combat_mode) or 1) == 1
end

-- One look: answers true when combat mode was asked for.
function ST.look()
	if C.S.keep_combat == false or os.clock() < peace_until or not C.in_world() or not C.alive() or not ST.busy() then
		out_since = nil
		return false
	end
	if not in_peace() then
		out_since = nil
		return false
	end
	out_since = out_since or os.clock()
	if os.clock() - out_since < ST.GRACE or os.clock() - asked_at < ST.AGAIN then
		return false
	end
	-- Vitals first: a stance switch makes you busy for a moment, as a heal may be due (the engine takes the stance
	-- it needs to heal itself).
	local hold = C.vitals_hold(false)
	if hold ~= nil then
		ST.held = hold
		return false
	end
	ST.held = nil
	asked_at = os.clock()
	ST.asks = (ST.asks or 0) + 1
	-- Waited for, and the game's answer kept for the report (Collect Logs, "Combat mode").
	local good, ok, why = pcall(function() return pawait(combat.set_mode("combat")) end)
	local mode = tonumber(game.player.combat_mode) or 1
	if good and ok and mode ~= 1 then
		ST.last = string.format("%s: back in combat mode (%d)", os.date("%H:%M:%S"), mode)
		C.info("Combat mode: back in it (your weapon's defenses stay up; Settings, Stay in combat mode).")
	else
		local reason = tostring(good and (why or (ok and "still in peace after the switch" or "refused")) or ok)
		ST.last = string.format("%s: refused (%s)", os.date("%H:%M:%S"), reason)
		if ST.last_reason ~= reason then
			ST.last_reason = reason
			C.info("Combat mode: couldn't switch to it (%s).", reason)
		end
	end
	return good and ok == true
end

-- In words, for the report.
function ST.describe()
	return string.format("Stay in combat mode %s; Big Brother busy (hunting, a job, Lazy Mode): %s; mode now: %s; asked %d times; last: %s",
		C.S.keep_combat == false and "off" or "on", ST.busy() and "yes" or "no", tostring(game.player.combat_mode),
		ST.asks or 0, tostring(ST.last or "never asked"))
end

C.spawn("stance", function()
	while true do
		task.sleep(ST.EVERY * 1000)
		C.breathe(1)
		pcall(ST.look)
	end
end)

return ST
