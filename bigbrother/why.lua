-- Debug: why Big Brother and Tank are doing what they are, and, when hunting was asked for and nothing is
-- being fought, what is in the way and what to do about it. Its own window; opened by Debug mode, by the
-- "Why?" buttons, and kept up to date while open.

local C = require("core")
local T = require("tank")
local Y = { rows = {}, head = "" }

-- What fights with: Tank's weapon setting, else what is in hand.
local WEAPONS = { WandStaffOrb = true, MeleeWeapon = true, MissileWeapon = true }
function Y.weapon()
	local w = T.weapon
	if w ~= nil and w ~= "" and w ~= "what you hold" and w ~= "?" then
		return w, "set"
	end
	local me = game.player.id
	for _, it in ipairs(game.inventory.items()) do
		if it.wielder == me and WEAPONS[it.class or ""] then
			return it.name, "held"
		end
	end
	return nil
end

-- Before Hunt Now: what would make it stand and die. Answers nil when it may go, else why.
function Y.preflight()
	local t = C.tank
	-- (Tank missing or old is said by Hunt Now itself.)
	if not t.here or not t.controls then
		return nil
	elseif Y.weapon() == nil then
		return "no weapon: nothing is set as your weapon and nothing is in your hands. Click your wand or weapon in your pack, then Use Selected Wand on the Hunt tab"
	elseif T.values.EnableCombat == false then
		return "fighting is turned off on the Hunt tab"
	end
	return nil
end

-- What to do about Tank's own reason for not fighting.
local function fix_for(why)
	why = tostring(why or "")
	local near, range = string.match(why, "Nearest monster is (%d+) m away; fights within (%d+) m")
	if near ~= nil then
		return string.format("Raise Attack range on Hunt above %s m, or Run at Monsters within, or move closer", near)
	elseif string.find(why, "No monsters within", 1, true) then
		return "Go where monsters are, or load a route on Nav so Tank walks to them"
	elseif string.find(why, "left alone", 1, true) then
		return "Tank couldn't reach or hurt them (stuck, out of sight, or immune). Move, or check Hunt > metas"
	elseif string.find(why, "another level", 1, true) then
		return "They're above or below you: go to their floor"
	elseif string.find(why, "set to leave alone", 1, true) then
		return "Your monster list or meta tells Tank to leave these alone: check Hunt > metas, or Lazy Mode's target"
	elseif string.find(why, "leader", 1, true) then
		return "Following comes first: lower Follow below Fight on Hunt, or stop following on Fellow"
	end
	return ""
end

-- The rows: { ok, check, now, what to do }.
function Y.check()
	local t, v = C.tank, T.values
	local rows = {}
	local function row(ok, check, now, fix)
		rows[#rows + 1] = { ok, check, tostring(now or ""), ok and "" or (fix or "") }
	end
	local hunting = t.mode == "hunting"
	Y.head = string.format("Big Brother: %s.   Tank: %s%s%s.", C.job and ("busy with " .. tostring(C.job)) or "idle",
		tostring(t.mode or "?"), t.state and (", " .. tostring(t.state)) or "", t.why and (" (" .. tostring(t.why) .. ")") or "")
	row(t.here == true, "Tank is running", t.here and "yes" or "no", "Tick Tank on Pyreal's Plugins screen")
	row(t.controls == true and T.route ~= nil, "Tank goes with this Big Brother", t.controls and "yes" or "no", "Run the installer again")
	row(hunting, "Hunt Now is on", t.mode or "?", "Press Hunt Now (Home or Hunt)")
	local w, how = Y.weapon()
	row(w ~= nil, "A weapon to fight with", w and (w .. (how == "held" and " (in your hands; none set)" or "")) or "none",
		"Click your wand or weapon in your pack, then Use Selected Wand on the Hunt tab")
	row(v.EnableCombat ~= false, "Fighting is turned on", v.EnableCombat == false and "off" or "on", "Turn on Fight on the Hunt tab")
	row(not t.paused, "Tank isn't paused", t.paused and ("paused" .. (C.job and (" by Big Brother: " .. tostring(C.job)) or "")) or "no",
		C.job and "Big Brother gives Tank back when it's done; press Cancel to stop it now" or "Press Hunt Now again")
	local dead = not C.alive()
	row(not dead, "You're alive", dead and "dead" or "yes", "Corpse recovery (Hunt) brings you back if it's on")
	local h = game.player.health
	local frac = h and h.max and h.max > 0 and h.current / h.max or 1
	row(frac >= 0.35, "Health", string.format("%d%%", math.floor(frac * 100)), "Tank heals first. If this is often low, turn on Big Brother Mode (Hunt)")
	local resting = tostring(t.state) == "Resting"
	row(not resting, "Not resting", resting and "resting for stamina or mana" or "no", "Tank waits until stamina and mana reach the marks on Settings (vitals)")
	local full = string.find(tostring(t.why or ""), "pack", 1, true) ~= nil
	row(not full, "Room in your pack", full and tostring(t.why) or t.loot_off and "full: still hunting, not looting" or "yes",
		"Empty your pack, or set what to do when it's full on Loot")
	if t.loot_off then
		row(false, "Looting", "off until there's room in your pack", "Sell or bank loot, or Resupply; looting comes back on by itself")
	end
	if t.no_mana_way then
		row(false, "Mana", "low, and nothing gets it back", "Learn Stamina to Mana Self, or carry mana potions (or mana kits, with Use kits in magic mode on)")
	end
	local R = require("restock")
	local short = {}
	for _, n in ipairs(R.needed()) do
		short[#short + 1] = n.name
	end
	row(#short == 0, "Supplies", #short == 0 and "enough" or ("low: " .. table.concat(short, ", ")), "Press Resupply (Home), or let restocking run by itself (Supplies)")
	if hunting and t.why_not ~= nil then
		row(false, "Something to fight", t.why_not, fix_for(t.why_not))
	elseif hunting then
		row(true, "Something to fight", tostring(t.state) == "Fighting" and "fighting" or "yes")
	end
	local Z = require("lazy")
	if Z.on then
		row(true, "Lazy Mode", tostring(Z.status))
	end
	local F = require("fellow")
	if F.following ~= nil or t.following ~= nil then
		row(true, "Following", tostring(F.following or t.following), "")
	end
	Y.rows = rows
	return rows
end

-- The window -------------------------------------------------------------------------------------------

local win, at = nil, -100
local GOOD, BAD = "#7CD992", "#F0B45A"
local function shown()
	local out = {}
	for i, r in ipairs(Y.rows) do
		out[i] = { { text = r[1] and "OK" or "!", color = r[1] and GOOD or BAD }, r[2], r[3], { text = r[4], color = BAD } }
	end
	return out
end
function Y.open()
	if win ~= nil then
		win:show()
		return
	end
	Y.check()
	win = C.ui_window{ id = "why", title = "Debug: why is Big Brother doing this?", width = 130, height = 30, resizable = true,
		ui.label{ id = "why_head", text = Y.head, color = "#8FC7F0" },
		ui.list{ id = "why_list", columns = { { title = "", width = 4 }, { title = "Check", width = 28 }, { title = "Now", grow = 2 }, { title = "What to do", grow = 3 } },
			rows = shown(), height = 20 },
		ui.label{ text = "Kept up to date every two seconds while open. Orange rows are what's in the way.", color = "#A8A29A" },
	}
	win:show()
end
function Y.closed(e)
	if e.window == "why" then
		win = nil
	end
end
function Y.tick()
	if win == nil or os.clock() - at < 2 then
		return
	end
	at = os.clock()
	Y.check()
	win:get("why_head").text = Y.head
	win:get("why_list").rows = shown()
end

return Y
