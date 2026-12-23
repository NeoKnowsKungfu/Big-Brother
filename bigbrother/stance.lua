-- Combat mode kept on (Settings, "Stay in combat mode"; on unless switched off): while Big Brother is hunting, looting,
-- travelling or doing a job, a character found out of combat mode for a few seconds is put back in it, so a weapon's
-- or wand's defenses (melee defense, missile defense and the like) stay up. Pyreal's automation goes to peace when it
-- has nothing to fight, and outside a fight (a trip, a quest's walk, Lazy Mode between kills) nothing kept it.
-- What needs peace says so (ST.peace_for): enlightening, putting gear back on, buffing another player.

local C = require("core")
local ST = {}

-- How long out of combat mode before it's put back, seconds (a weapon swap goes by way of peace for a moment); how
-- often it's looked at; and how long after asking before asking again.
ST.GRACE, ST.EVERY, ST.AGAIN = 3, 1, 5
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
	asked_at = os.clock()
	local ok = pcall(function() return combat.set_mode("combat") end)
	if ok then
		C.info("Combat mode: back in it (your weapon's defenses stay up; Settings, Stay in combat mode).")
	end
	return ok
end

C.spawn("stance", function()
	while true do
		task.sleep(ST.EVERY * 1000)
		C.breathe(1)
		pcall(ST.look)
	end
end)

return ST
