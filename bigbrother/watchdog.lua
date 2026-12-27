-- Tank looked after. Whenever Pyreal stops Tank past its time budget (its "[Plugins] Tank: stopped" line, Tank's
-- own word that its run was cut off, or Tank suspended), Big Brother reloads Tank with /plugin reload and sets it
-- back to what it was doing: hunting, monitoring or nothing. A reload is what reliably gets Tank going again.

local C = require("core")
local WD = {}

local TANK_ID = "com.cyberchrist.tank"
local LIMIT, SPAN, GAP = 6, 600, 20   -- reloads: at most 6 in 10 minutes, and 20 seconds apart
local reloads = {}
-- What Tank was last seen doing while it answered: "hunting", "monitoring" or "stopped".
WD.was = "stopped"
WD.waiting = nil

local function recent()
	local now, kept = os.time(), {}
	for _, t in ipairs(reloads) do
		if now - t < SPAN then
			kept[#kept + 1] = t
		end
	end
	reloads = kept
	return #reloads, reloads[#reloads]
end

-- The command that reloads Tank: its id and the version it says it is (Pyreal's plugin list names both).
function WD.command()
	local v = C.tank and C.tank.version or C.TANK_VERSION
	return "/plugin reload " .. TANK_ID .. (v and (" " .. v) or "")
end

-- Tank reloaded and set back to what it was doing. `why` is said in chat. Answers whether a reload began.
function WD.reload_tank(why)
	if WD.waiting ~= nil then
		return false
	end
	if C.S.bb_watchdog == false then
		if os.time() - (WD.off_said or 0) > 120 then
			WD.off_said = os.time()
			C.say("Tank was stopped (%s). Type %s to start it again (or turn on reloading in Settings > Extra Settings).", why, WD.command())
		end
		return false
	end
	local n, last = recent()
	if last ~= nil and os.time() - last < GAP then
		return false
	end
	if n >= LIMIT then
		if os.time() - (WD.limit_said or 0) > 120 then
			WD.limit_said = os.time()
			C.toast("WARNING: Tank keeps getting stopped (%d reloads in 10 minutes), so Big Brother is leaving it alone for now. Type %s when you're ready, and send CyberChrist the logs (Settings > Bugs? Contact Me!).", n, WD.command())
		end
		return false
	end
	reloads[#reloads + 1] = os.time()
	local back_to = WD.was
	WD.waiting = back_to
	C.spawn("watchdog", function()
		task.sleep(1500)
		C.toast("Tank was stopped (%s): reloading it%s.", why, back_to ~= "stopped" and (", then back to " .. back_to) or "")
		C.type(WD.command())
		-- Back once it answers (up to 30 seconds).
		local T = require("tank")
		for _ = 1, 30 do
			task.sleep(1000)
			local st = C.ask_tank()
			if st ~= nil and st.here then
				task.sleep(2000)
				if back_to == "hunting" then
					T.act("hunt")
				elseif back_to == "monitoring" then
					T.act("monitor")
				end
				WD.waiting = nil
				C.say("Tank is back%s.", back_to ~= "stopped" and (" and " .. back_to) or "")
				return
			end
		end
		WD.waiting = nil
		C.say("Tank didn't come back after the reload. Type %s, and send CyberChrist the logs.", WD.command())
	end)
	return true
end

-- Called with each answer from Tank (C.ask_tank).
function WD.seen(st)
	if st == nil or not st.here then
		return
	end
	-- Tank's own word that Pyreal cut its run off: reloaded, as a reload is what gets it going again.
	if st.restart_said ~= nil and st.restart_said ~= WD.last_said then
		WD.reload_tank("Pyreal cut it off past its time budget")
	end
	WD.last_said = st.restart_said
	-- Low on mana with nothing to get it back: said once in ten minutes.
	if st.no_mana_way and os.time() - (WD.mana_said or 0) > 600 then
		WD.mana_said = os.time()
		C.toast("WARNING: your mana is low and Tank has nothing to get it back: no Stamina to Mana Self spell in your spellbook, and no mana potions or mana kits. Tank keeps fighting with what's left. Learn Stamina to Mana Self (any level), or carry mana potions; for kits, also turn on Use kits in magic mode.")
	end
	if WD.waiting == nil and (st.mode == "hunting" or st.mode == "monitoring" or st.mode == "stopped") then
		WD.was = st.mode
	end
end

-- Pyreal's own lines: "[Plugins] Tank: stopped: over its time budget: ..." and "com.cyberchrist.tank was suspended".
function WD.pyreal_line(t)
	if string.find(t, TANK_ID .. " was suspended", 1, true) then
		return "Pyreal suspended it"
	end
	if string.find(t, "Tank: stopped:", 1, true) and string.find(t, "time budget", 1, true) then
		return "past Pyreal's time budget"
	end
	return nil
end

C.on("chat.line", function(e)
	if not C.loaded then
		return
	end
	local why = WD.pyreal_line(tostring(e.text or ""))
	if why ~= nil then
		WD.reload_tank(why)
	end
end)

return WD
