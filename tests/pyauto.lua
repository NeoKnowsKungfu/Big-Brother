-- Pyreal's own automation in the way (preview.7 on): found, said, turned off, and put back after a patrol.
local ROOT = arg[1] or "bigbrother"
package.path = ROOT .. "/?.lua;" .. package.path
local pass, fail = 0, 0
local function check(name, ok) if ok then pass = pass + 1 print("pass", name) else fail = fail + 1 print("FAIL", name) end end
local SAID = {}
package.loaded.core = { S = {}, say = function(f, ...) SAID[#SAID + 1] = string.format(f, ...) end }
local C = package.loaded.core
ui = { toast = function() end }
local ON, HOLD = {}, {}
automation = {
	state = function(k) return { key = k, on = ON[k] == true, holder = HOLD[k] } end,
	set = function(k, v)
		ON[k] = v
		-- As preview.8 does: Auto-Combat (and Auto-Buff, Auto-Loot) turn Auto-Heal on, and it stays on.
		if v and (k == "combat" or k == "self_buff" or k == "loot") then ON.vitals = true end
		return { ok = true }
	end,
}
local PA = require("pyauto")
check("nothing on: nothing in the way", #PA.in_the_way("tank") == 0 and PA.clear("tank", "Start Hunt"))
ON.vitals = true
local w = PA.in_the_way("tank")
check("Auto-Heal on: in Tank's way, said in words", #w == 1 and w[1].name == "Auto-Heal" and PA.words(w):find("heals", 1, true))
check("Auto-Heal doesn't stop a trip", #PA.in_the_way("travel") == 0)
C.S.pyauto_mode = PA.OFF; SAID = {}
check("\"Turn it off\": turned off and on we go", PA.clear("tank", "Start Hunt") and ON.vitals == false and SAID[1]:find("Turned off", 1, true))
C.S.pyauto_mode = nil; ON.follow = true; SAID = {}
check("\"Tell me\" (the default): the first press tells and holds off", PA.clear("travel", "the trip") == false and ON.follow == true and SAID[1]:find("again", 1, true))
check("\"Tell me\": the second press turns it off", PA.clear("travel", "the trip") == true and ON.follow == false)
C.S.pyauto_mode = PA.OFF
ON.vitals = true; HOLD.vitals = { plugin = "com.cyberchrist.tank" }
check("held by Tank: not in the way", #PA.in_the_way("tank") == 0)
HOLD.vitals = nil; ON = {}
local snap = PA.snapshot(); automation.set("combat", true); automation.set("combat_roam", true)
automation.set("combat", false); automation.set("combat_roam", false)
check("Auto-Combat left Auto-Heal on (as preview.8 does)", ON.vitals == true)
PA.restore(snap)
check("after the patrol, Auto-Heal is off again: what was off goes back off", ON.vitals == false)
ON.self_buff = true; snap = PA.snapshot(); automation.set("combat", true); automation.set("combat", false); PA.restore(snap)
check("what the player had on stays on", ON.self_buff == true and ON.vitals == false)
ON = { follow = true }
check("automation_running in words names the feature", (PA.refusal("automation_running") or ""):find("Follow and Assist", 1, true) ~= nil)
check("automation_paused in words", PA.refusal("automation_paused") == "Pyreal's automation is paused" and PA.refusal("stuck") == nil)
ON = { vitals = true }; SAID = {}; PA.watch(true)
check("Auto-Heal turned on while Tank runs (\"Turn it off\"): turned off, and said", ON.vitals == false and #SAID == 1)
C.S.pyauto_mode = nil; ON = { vitals = true }; SAID = {}; PA.watch(true); PA.watch(true)
check("the same while asking first: said once, left on", ON.vitals == true and #SAID == 1)
C.S.pyauto_mode = nil; ON = { vitals = true, self_buff = true }; SAID = {}; PA.watch(false, true)
check("while Big Brother runs a script (busy), Auto-Heal and Auto-Buff are turned off whatever the setting, and said", ON.vitals == false and ON.self_buff == false and #SAID == 1)
print("pass", pass, "fail", fail)
os.exit(fail == 0 and 0 or 1)
