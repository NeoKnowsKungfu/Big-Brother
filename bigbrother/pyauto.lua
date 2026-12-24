-- Pyreal's own automation (the RynthAi windows: Auto-Heal, Auto-Buff, Auto-Loot, Auto-Combat, Follow, the hunts).
-- Since Pyreal 0.5.0-preview.7 it comes first: while one of its features is on, a plugin's actions in that
-- feature's work are refused ("automation_running"), and every plugin movement is refused while it moves the
-- character or while Follow or a hunt is on. Tank's heals, buffs, looting and fights, and Big Brother's trips,
-- then do nothing. And from preview.8 turning on Auto-Buff, Auto-Loot or Auto-Combat turns on Auto-Heal too,
-- which stays on after.
--
-- This finds the features in the way, says which in words, and turns them off: at once, or on the second press
-- (the setting "Pyreal's own automation in the way"; asking first by default).

local C = require("core")
local PA = {}

-- Each feature: its key, its name in the RynthAi window, and what of ours it stops.
PA.FEATURES = {
	{ key = "vitals", name = "Auto-Heal", stops = "tank", says = "Tank's heals and buffs" },
	{ key = "self_buff", name = "Auto-Buff", stops = "tank", says = "Tank's buffs" },
	{ key = "loot", name = "Auto-Loot", stops = "tank", says = "Tank's looting" },
	{ key = "vendor_trip", name = "Auto-Sell", stops = "tank", says = "Tank's selling" },
	{ key = "combat", name = "Auto-Combat", stops = "both", says = "Tank's fighting, and Big Brother's walking while it moves you" },
	{ key = "combat_route", name = "Hunting a route", stops = "both", says = "Tank and every walk of Big Brother's" },
	{ key = "combat_roam", name = "Hunting an area", stops = "both", says = "Tank and every walk of Big Brother's" },
	{ key = "follow", name = "Follow and Assist", stops = "both", says = "Tank and every walk of Big Brother's" },
}
PA.ASK, PA.OFF = "Tell me, and turn it off if I press again", "Turn it off"
PA.MODES = { PA.ASK, PA.OFF }

local function state_of(key)
	local ok, st = pcall(function() return automation.state(key) end)
	return ok and type(st) == "table" and st or nil
end
-- Ours: a feature Big Brother itself turned on (a quest script's patrol) or holds.
PA.ours = {}
local function held_by_us(st)
	local h = st and st.holder
	return type(h) == "table" and (h.plugin == "com.cyberchrist.bigbrother" or h.plugin == "network.dereth.tank")
end

-- The features on now that stop `what` ("tank" or "travel"), not ours: { feature, ... }.
function PA.in_the_way(what)
	local out = {}
	for _, f in ipairs(PA.FEATURES) do
		if f.stops == "both" or f.stops == what then
			local st = state_of(f.key)
			if st ~= nil and st.on == true and not held_by_us(st) and not PA.ours[f.key] then
				out[#out + 1] = f
			end
		end
	end
	return out
end

-- Them in words: "Auto-Heal (it stops Tank's heals and buffs)".
function PA.words(list)
	local parts = {}
	for _, f in ipairs(list) do
		parts[#parts + 1] = string.format("%s (it stops %s)", f.name, f.says)
	end
	return table.concat(parts, ", ")
end

-- Turns them off: answers those it couldn't.
function PA.turn_off(list)
	local left = {}
	for _, f in ipairs(list) do
		local ok, r = pcall(function() return automation.set(f.key, false) end)
		if not ok or type(r) == "table" and r.ok == false then
			left[#left + 1] = f
		end
	end
	return left
end

-- Before starting something ("Start Hunt", "the trip"): clears the way. Answers true to go on, or false (and
-- says why) to hold off. With "Tell me", the first press tells; the same press within a minute turns them off.
local asked = {}
function PA.clear(what, doing)
	-- RynthAI is the engine: its features are how Big Brother hunts, not in the way of Tank.
	if what == "tank" and require("rynth").on() then
		-- (RynthAI paused, as Pyreal 0.5.7 can log you in: no quest, trip or daily sets out with nothing to fight
		-- or heal; said how to go on.)
		local R = require("rynth")
		if R.engine_paused() then
			R.tell_paused(true)
			return false
		end
		return true
	end
	local list = PA.in_the_way(what)
	if #list == 0 then
		return true
	end
	local mode = C.S.pyauto_mode or PA.ASK
	local key = what .. ":" .. tostring(doing)
	if mode == PA.ASK and os.clock() - (asked[key] or -1000) > 60 then
		asked[key] = os.clock()
		C.say("%s: Pyreal's own %s is on. %s again within a minute to turn it off and go on, or turn it off on the RynthAi dashboard (Settings > Pyreal's own automation can turn it off by itself).",
			doing == "the trip" and "Travel" or doing, PA.words(list), doing == "the trip" and "Start the trip" or ("Press " .. doing))
		pcall(function() ui.toast("Pyreal's own automation is in the way: press again to turn it off.", 8) end)
		return false
	end
	asked[key] = nil
	local left = PA.turn_off(list)
	if #left > 0 then
		C.say("%s: couldn't turn off Pyreal's own %s. Turn it off on the RynthAi dashboard.", doing, PA.words(left))
		return false
	end
	local names = {}
	for _, f in ipairs(list) do
		names[#names + 1] = f.name
	end
	C.say("Turned off Pyreal's own %s: %s would stop %s.", table.concat(names, ", "), #names == 1 and "it" or "they",
		doing == "the trip" and "the trip" or "Tank")
	return true
end

-- Every feature's on or off now, to put back after something that switches them (a patrol).
function PA.snapshot()
	local s = {}
	for _, f in ipairs(PA.FEATURES) do
		local st = state_of(f.key)
		s[f.key] = st ~= nil and st.on == true
	end
	return s
end
-- Puts them back: off whatever is on now that wasn't (Auto-Heal, turned on by Auto-Combat and left on).
function PA.restore(s)
	for _, f in ipairs(PA.FEATURES) do
		local st = state_of(f.key)
		if st ~= nil and st.on == true and s[f.key] == false then
			pcall(function() automation.set(f.key, false) end)
		end
	end
end

-- While Tank runs: a feature turned on partway (the dashboard's Run starts Auto-Heal) is said once, and with
-- "Turn it off" turned off.
local said_at = {}
-- `busy`: Big Brother itself is running something you started (a quest script, Do All Ready, Lazy Mode): then the
-- ones that would leave you unhealed and unbuffed are turned off at once, whatever the setting, and said.
function PA.watch(tank_running, busy)
	if not tank_running and not busy then
		return
	end
	if require("rynth").on() then
		return
	end
	local list = PA.in_the_way("tank")
	if #list == 0 then
		return
	end
	if busy or (C.S.pyauto_mode or PA.ASK) == PA.OFF then
		local left = PA.turn_off(list)
		if #left < #list then
			local names = {}
			for _, f in ipairs(list) do
				names[#names + 1] = f.name
			end
			C.say("Pyreal's own %s was on while Big Brother is running; turned it off (it stops Tank's heals, buffs and fights).", table.concat(names, ", "))
		end
		return
	end
	for _, f in ipairs(list) do
		if os.clock() - (said_at[f.key] or -1000) > 600 then
			said_at[f.key] = os.clock()
			C.say("Pyreal's own %s is on: it stops %s. Turn it off on the RynthAi dashboard.", f.name, f.says)
		end
	end
end

-- The new refusals in words (preview.7 on): nil for any other.
function PA.refusal(why)
	why = tostring(why)
	if string.find(why, "automation_running", 1, true) then
		local list = PA.in_the_way("travel")
		return "Pyreal's own automation is moving you" .. (#list > 0 and (" (" .. PA.words(list) .. ")") or "")
	elseif string.find(why, "automation_paused", 1, true) then
		return "Pyreal's automation is paused"
	end
	return nil
end

return PA
