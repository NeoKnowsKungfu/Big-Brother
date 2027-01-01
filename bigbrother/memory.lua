-- Big Brother's memory, kept well under what Pyreal gives a plugin (64 MB).
-- (1 Jan 08:58: "[Plugins] Big Brother: stopped: out of memory: not enough memory", now and then. Lua lets what's no longer used
-- pile up to about as much again as what is, before it clears it, and Pyreal lets a plugin see how much it holds but not clear it:
-- so what's in use has to stay small. What can be read again is let go of when nothing needs it, and at once when a lot is held.)
local C = require("core")
local ME = { now = 0, most = 0, most_at = nil, most_for = "", least = nil, slims = 0, slim_at = -1e9, used_at = 0 }

ME.LIMIT = 64       -- MB, Pyreal's own
ME.HIGH = 38        -- MB held: what can be read again goes now
ME.AGAIN = 30       -- seconds between two of those
ME.IDLE = 120       -- seconds after the last quest script: gone too
ME.EVERY = 2000     -- ms between looks

-- MB held now, or nil when this Pyreal doesn't say.
function ME.read()
	local ok, kb = pcall(collectgarbage, "count")
	if not ok or type(kb) ~= "number" then
		return nil
	end
	ME.now = kb / 1024
	if ME.now > ME.most then
		ME.most, ME.most_at = ME.now, os.time()
		ME.most_for = tostring(C.job or require("qscript").running or "nothing under way")
	end
	ME.least = math.min(ME.least or math.huge, ME.now)
	return ME.now
end
function ME.slim()
	ME.slims, ME.slim_at = ME.slims + 1, os.clock()
	pcall(function() require("maker").slim() end)
	pcall(function() require("world").slim() end)
end
-- Every ME.EVERY ms.
function ME.look()
	local mb, now = ME.read(), os.clock()
	if require("qscript").running ~= nil then
		ME.used_at = now
	end
	if mb ~= nil and mb >= ME.HIGH and now - ME.slim_at >= ME.AGAIN then
		ME.slim()
		pcall(function() require("telemetry").event("memory", { mb = math.floor(mb), most = math.floor(ME.most), on = C.job or require("qscript").running or "" }) end)
	elseif ME.used_at > ME.slim_at and now - ME.used_at >= ME.IDLE then
		ME.slim()
	end
end
-- For Collect Logs.
function ME.words()
	if ME.read() == nil then
		return "Memory: this Pyreal doesn't say."
	end
	return string.format("Memory: %.1f MB now, %.1f the least, %.1f the most (%s, during: %s), of Pyreal's %d; let go of %d times", ME.now, ME.least, ME.most,
		ME.most_at ~= nil and os.date("%H:%M:%S", ME.most_at) or "-", ME.most_for, ME.LIMIT, ME.slims)
end

C.spawn("memory", function()
	while true do
		task.sleep(ME.EVERY)
		ME.look()
	end
end)
return ME
