-- BigBrother: one window for everything. Hunting, looting, healing and your own buffs are Tank's work,
-- asked of it from here; restocking, the bank, your fellowship, buffing others, dailies, deaths and
-- experience are BigBrother's own.

local C = require("core")
local R = require("restock")
local B = require("buffs")
local F = require("fellow")
local P = require("progress")
local T = require("tank")
local Q = require("quests")
local V = require("travel")
local L = require("find")
local M = require("mybuffs")
local D = require("death")
local A = require("audit")
local W = require("portals")
local G = require("guide")
-- The guide's kinds an entry can be, and the editor's fields by their controls.
local GUIDE_KINDS = {}
for i = 2, #G.KINDS do
	GUIDE_KINDS[#GUIDE_KINDS + 1] = G.KINDS[i]
end
local GE_FIELDS = { ge_name = "name", ge_kind = "kind", ge_npc = "npc_words", ge_place = "place_words", ge_portal = "portal", ge_level = "level", ge_enl = "enl",
	ge_reward = "reward", ge_note = "note" }
local refresh_guide_later = false
local K = require("metas")
local Z = require("lazy")
local Y = require("arms")
local X = require("loot")
local GB = require("gear")
local TW = require("tinkwin")
local GL = require("goals")
local SC = require("scan")
local OF = require("outfit")
local SF = require("sifter")
local WY = require("why")
local TMORE = require("tankmore")
local VW = require("vitalswin")
local SK = require("stalk")
local WD = require("watchdog")
local DQ = require("dafuq")
local RQ = require("retail")
local AU = require("augs")
local MK = require("mk")
local MU = require("mule")
local EN = require("enlighten")
local RB = require("rebuild")
local SO = require("society")
local QS = require("qscript")
local CO = require("callouts")
require("maker") -- (its steps: seek, sweep, round, you)
require("uber") -- (its steps: enter, boss, reward)
local LP = require("loops")
local UP = require("update")
local ST = require("stance")
local SU = require("summon")
local AN = require("anchor")
local DB = require("debuff")
local IW = require("idle")
require("hot")
local LDR = require("lildraw")
local BUI = require("bbui")
C.on_tank = function(st)
	WD.seen(st)
	X.sync_mastery(st)
end
local GD = require("guardian")
require("report")
require("world") -- (looks about for creatures from the start)
require("respec")
require("pack")
require("follow")
require("memory")

-- The window ---------------------------------------------------------------------------------------

local GOOD, WARN, BAD, DIM, ACCENT = "#7CD992", "#F0C955", "#F0736A", "#A8A29A", "#8FC7F0"
local VITALS = { { "health", "Health" }, { "stamina", "Stamina" }, { "mana", "Mana" } }

local win, portable
-- Which tab each page is on, set as the window is built.
local PAGE = {}
-- What the player has typed or picked and not yet used.
-- Pets: element's choices (Hunt tab), and the one chosen as shown.
local PET_ELEMENTS = { "auto (the monster's weakness)", "slash", "pierce", "bludgeon", "fire", "cold", "acid", "lightning", "nether" }
local function pet_element_text()
	local v = tostring(C.S and C.S.pet_element or "auto")
	return v == "auto" and PET_ELEMENTS[1] or v
end
local typed = { pr_name = "", lp_name = "", lp_items = "", lp_hours = "20", cl_name = "", cl_words = "", cl_steps = "", mule_name = "", new_item = "", bank_amount = "", new_spell = "", daily_name = "", place_name = "", route_name = "", meta_name = "", loot_name = "", coords = "", set_name = "", add_buff = "", rb_set_name = "" }
local currency, route_kind = R.CURRENCIES[1][1], "circular"
local picked_spell, picked_place, member = nil, nil, nil
-- The Supplies tab: the vendor row picked.
local SUP = { vendor = nil, ticks = nil, tp = "lt0.", goals_at = -100 }
SUP.LQ = { "As the loop", "Keep them all", "Give to the Town Crier" }
-- The quest selected under Custom loops, by the name its settings are kept by, or nil.
function SUP.lq_name()
	local lp = LP.cfg().list[SUP.lp_pick or 0]
	local name = lp ~= nil and (lp.items or {})[SUP.lq_pick or 0] or nil
	return name ~= nil and require("crier").key(name) or nil, name
end

-- Nodes: those given, and those of any list among them, in one box.
-- A section. Its help (hint lines, n._help) goes in the "?" at the right of its title, not in the section itself.
local function box(title, ...)
	local g = { title = title }
	local helps = {}
	local function add(n)
		if type(n) == "table" and n._help ~= nil then
			helps[#helps + 1] = n._help
		else
			table.insert(g, n)
		end
	end
	for _, n in ipairs({ ... }) do
		if n.list ~= nil then
			for _, m in ipairs(n.list) do
				add(m)
			end
		else
			add(n)
		end
	end
	local node = ui.group(g)
	if #helps > 0 then
		pcall(function() node.help = table.concat(helps, "\n\n") end)
	end
	return node
end
local function tank(page)
	return { list = T.nodes(page) }
end
-- Tank's controls of a page side by side.
local function tank_row(page)
	return ui.row(T.nodes(page))
end
local function buttons(...)
	local row = {}
	for _, b in ipairs({ ... }) do
		table.insert(row, ui.button{ id = b[1], text = b[2] })
	end
	return ui.row(row)
end
local function label(id, color)
	return ui.label{ id = id, text = "", color = color }
end
-- Grey help text, in lines of at most HINT_WIDTH characters: a label never wraps by itself, and the longest one
-- sets how narrow the window can be made.
local HINT_WIDTH = 90
local function wrapped(text, color)
	local lines = require("guide").wrap(text, HINT_WIDTH)
	if #lines <= 1 then
		return ui.label{ text = text, color = color }
	end
	local out = {}
	for _, l in ipairs(lines) do
		out[#out + 1] = ui.label{ text = l, color = color }
	end
	return { list = out }
end
-- A tab's help: short ones as they are; a long one as one line (its first sentence, asides left out) with "(?)" in
-- front, all of it in the tooltip when you rest the pointer on it. (25 Dec: "clean up all of these big
-- descriptions/walls of text and maybe move them into tool tips".)
SUP.HINT_LONG, SUP.HINT_LEAD = 110, 96
function SUP.hint_lead(text)
	local t = string.gsub(text, "%s*%b()", "")
	t = string.gsub(t, "%s+", " ")
	local from = 1
	while true do
		local i = string.find(t, "[%.!?] %u", from)
		if i == nil then
			break
		end
		if i >= 20 then
			t = string.sub(t, 1, i)
			break
		end
		from = i + 1
	end
	if #t > SUP.HINT_LEAD then
		local cut = string.sub(t, 1, SUP.HINT_LEAD)
		cut = string.gsub(cut, "%s+%S*$", "")
		t = cut .. "..."
	end
	return t
end
-- Quests' loot priority, as the Hunting tab's Fight and Loot: one setting (qs_fight_pri, qs_loot_pri) shown on the
-- Quests tab ("qs"), in Custom loops ("lp") and in Dailies ("dl").
SUP.PRI = {}
SUP.PRI_TIP = "For quest scripts, loops and dailies (one setting, the same here, on the Quests tab, in Custom loops and in Dailies). "
	.. "Loot above Fight: the quest's item is taken from its corpse at once, fight or no fight (only being hurt stops the walk to it). "
	.. "Level: once nothing is right on you. Fight above Loot: once the fight around you is over."
function SUP.pri_row(p)
	SUP.PRI[p .. "_fight_pri"], SUP.PRI[p .. "_loot_pri"] = "qs_fight_pri", "qs_loot_pri"
	local QS = require("qscript")
	return ui.row{ ui.label{ text = "Quest loot priority:", color = DIM, tooltip = SUP.PRI_TIP },
		C.ui_slider{ id = p .. "_fight_pri", text = "Fight", value = tonumber(C.S.qs_fight_pri) or QS.FIGHT_PRI, min = 0, max = 10, step = 1, tooltip = SUP.PRI_TIP },
		C.ui_slider{ id = p .. "_loot_pri", text = "Loot", value = tonumber(C.S.qs_loot_pri) or QS.LOOT_PRI, min = 0, max = 10, step = 1, tooltip = SUP.PRI_TIP } }
end
-- The Fighting box's weapon row, by build (build.lua): a mage's wand; a melee character's weapon and shield; an
-- archer's bow and ammo. Each "Use Selected" takes what's selected in your pack.
function SUP.weapon_row(kind)
	local row = { ui.label{ id = "hunt_weapon", text = "Usual weapon: ?", grow = 1 } }
	if kind == "melee" then
		row[#row + 1] = ui.button{ id = "weapon_take", text = "Use Selected Weapon" }
		row[#row + 1] = ui.button{ id = "offhand_take", text = "Use Selected Shield" }
	elseif kind == "missile" then
		row[#row + 1] = ui.button{ id = "weapon_take", text = "Use Selected Bow" }
		row[#row + 1] = ui.button{ id = "ammo_take", text = "Use Selected Ammo" }
	else
		row[#row + 1] = ui.button{ id = "wand", text = "Use Selected Wand" }
	end
	return ui.row(row)
end
SUP.BUILD_HELP = {
	magic = "Your build picks what this box shows. A mage fights with its wand (Use Selected Wand takes the one selected in your pack); Tank (or RynthAI) picks bolts, streaks, arcs and rings by your War or Void Magic. Arcs instead of bolts hits from farther round corners; Ring at is how many monsters close by before a ring is cast, Ring range how close they must be.",
	melee = "Your build picks what this box shows. Use Selected Weapon takes the melee weapon selected in your pack, Use Selected Shield a shield or offhand weapon for a one-handed one. Aim at is the height of each swing: high, medium or low (a monster's weak spot, or one too short or tall for the other heights). Power is how far the bar fills before each swing (more damage, slower); Power by damage type has a weapon that both thrusts and slashes swing at the power its best type wants. Power when tired is used once stamina is under the Recharge line. Recklessness keeps the power in its band, when you have it trained.",
	missile = "Your build picks what this box shows. Use Selected Bow takes the bow, crossbow or atlatl selected in your pack; Use Selected Ammo the arrows, bolts, quarrels or darts it shoots. Aim at is the height of each shot: high, medium or low. Power is how far the bar fills before each shot (farther and harder, slower); Power when tired is used once stamina is under the Recharge line.",
}
SUP.BUILD_HELP.void, SUP.BUILD_HELP.war = SUP.BUILD_HELP.magic, SUP.BUILD_HELP.magic
local function hint(text)
	text = tostring(text or "")
	-- (In a section, box() takes it for the "?" by the section's title; elsewhere it's this one line.)
	local n = ui.label{ text = #text <= SUP.HINT_LONG and text or ("(?) " .. SUP.hint_lead(text)), color = DIM, tooltip = text }
	pcall(function() n._help = text end)
	return n
end

-- A tick for each element.
local function elements(title, which)
	local row = { ui.label{ text = title, width = 12 } }
	for _, e in ipairs(M.ELEMENTS) do
		table.insert(row, ui.toggle{ id = "el_" .. which .. "_" .. e[1], text = e[2], value = false })
	end
	return ui.row(row)
end

local function audit_columns()
	local out = { { title = "Missing", grow = 1 } }
	for l = 1, 8 do
		out[#out + 1] = { title = "L" .. l, width = 6 }
	end
	out[#out + 1] = { title = "All", width = 6 }
	return out
end

local function spell_rows()
	local out = {}
	for _, n in ipairs(C.S.buffs[C.S.buff_profile] or {}) do
		table.insert(out, { n })
	end
	return out
end
local function place_rows()
	local out = {}
	for _, p in ipairs(C.S.places) do
		table.insert(out, { p.name })
	end
	return out
end

-- The pages, in the order of their tabs: each what it is called here, its title and its nodes.
-- The hotkeys: each runs a /bb command. { key in C.S.hotkeys, command, what it does, the default key }.
local HOTKEYS = {
	{ "hunt", "bb hunt", "Start or stop hunting", "Alt+Shift+H" },
	{ "monitor", "bb monitor", "Start or stop monitoring", "Alt+Shift+M" },
	{ "lil", "bb lil", "Show or hide Lil Brother", "Alt+Shift+L" },
	{ "compact", "bb compact", "Lil Brother: smaller or bigger", "Alt+Shift+K" },
	{ "window", "bb window", "Open or close Big Brother", "Alt+Shift+B" },
	{ "restock", "bb restock", "Resupply now", "Alt+Shift+R" },
	{ "cancel", "bb cancel", "Cancel All: everything stops", "Alt+Shift+X" },
	{ "next", "bb next", "Next step of the picked quest (points the arrow)", "Alt+Shift+N" },
	{ "quest", "bb quest", "Go to the picked quest's step", "Alt+Shift+G" },
	{ "print", "bb print", "Print the selected item in chat", "Alt+Shift+I" },
}
local function hotkey_of(h)
	local k = C.S.hotkeys and C.S.hotkeys[h[1]]
	return type(k) == "string" and k ~= "" and k or h[4]
end
-- Whether a key is one Pyreal takes: Ctrl or Alt, then a letter, a number or F1 to F24.
local function key_ok(k)
	if type(k) ~= "string" or not (string.find(k, "Ctrl+", 1, true) or string.find(k, "Alt+", 1, true)) then
		return false
	end
	local last = string.match(k, "([^+]+)$")
	return last ~= nil and (string.match(last, "^[A-Z0-9]$") ~= nil or string.match(last, "^F%d%d?$") ~= nil)
end
local function hotkey_rows()
	local out = { list = {} }
	for _, h in ipairs(HOTKEYS) do
		table.insert(out.list, ui.row{ ui.hotkey{ id = "hk_" .. h[1], command = h[2], text = h[3], key = hotkey_of(h) },
			ui.input{ id = "hkey_" .. h[1], text = "", value = hotkey_of(h), width = 16 } })
	end
	return out
end

local PAGES = {
	{ "welcome", "Welcome", function() return {
		wrapped("Welcome to Big Brother. This one window runs your character: Tank's hunting and healing, plus restocking, banking, quests, loops and more. There's a lot here, so set it up in this order and you'll be hunting in a few minutes.", ACCENT),
		box("Set it up: green is done, yellow is next",
			ui.list{ id = "welcome_list", columns = { { title = "Step", width = 30 }, { title = "Where you are, and what to do", grow = 1 } }, rows = {}, height = 12 },
			buttons({ "w_hunt", "Hunt" }, { "w_loot", "Loot" }, { "w_gear", "Gear Builder" }, { "w_supplies", "Supplies" }, { "w_nav", "Nav" },
				{ "w_conquest", "Conquest" }, { "w_fellow", "Fellow" }, { "w_settings", "Settings" })),
		box("Then try it out, one step at a time",
			ui.label{ text = "1.  Press Start Monitor (Home). Big Brother only heals and buffs you. Make sure both happen." },
			ui.label{ text = "2.  Press Resupply (Home) and watch one restock trip, there and back." },
			ui.label{ text = "3.  Press Start Hunting and stay close for the first few fights. Lil Brother (Home) is a small window to keep open meanwhile." },
			ui.label{ text = "4.  Something not right? Cancel All (Home) stops everything, Tank too. Start Monitor keeps you healed while you look." }),
		box("New lately, and how to use it",
			ui.list{ id = "welcome_new", columns = { { title = "What", width = 24 }, { title = "How", grow = 1 } }, height = 11, rows = {
				{ { text = "Stay anchored", color = ACCENT }, "Hunt tab, Anchor Here (by Stop Hunting): hunting where you stand, you're walked back there once fights and looting carry you away and nothing's left to do." },
				{ { text = "Combat mode kept", color = ACCENT }, "Settings > Extra Settings, Stay in combat mode (on). While Big Brother hunts, loots or travels you stay in combat mode, so your weapon's defenses stay up." },
				{ { text = "Hunting engine", color = ACCENT }, "Hunt tab, Hunting engine. Tank hunts by default, with nothing to set up. RynthAI (Pyreal's own automation) can instead: choose it there. Whenever Pyreal logs you in with RynthAI paused, Tank takes over until you press Start on RynthAI's panel." },
				{ { text = "Coin run", color = ACCENT }, "Conquest > Custom loops. Select \"Coin run: tusks and pincers\" and press Run Now. It goes through the Facility Hub's portal for each dungeon, goes straight to where the tusk or pincer drops, collects them all, then hands them all in at once in the Marketplace's back room." },
				{ { text = "Where monsters stand", color = ACCENT }, "Quests tab. Quest steps go straight to where their monsters are placed, from the game's data. Pick a step that has none and press Add a Spot Here where they spawn." },
				{ { text = "Picking up a loop", color = ACCENT }, "A loop remembers where it got to, through a death, a logout or a server restart. Start at picks any quest in it; Turn In What I Have hands in what you're carrying." },
				{ { text = "After enlightening", color = ACCENT }, "Conquest > Enlightenment. Set Then at level (say 180). Big Brother puts your gear back on, trains and specializes your skills at the Shrine of Knowledge, then goes back to your lifestone and hunts." },
				{ { text = "Callouts", color = ACCENT }, "Conquest > Callouts. When someone calls out Darsh, Books, FO down or Ice Giants in chat, Big Brother goes, gets the item, hands it in and comes back to hunting. Add to Callouts (Dailies, or the Quests tab) makes any daily or quest one." },
				{ { text = "Quest Knowledge Base", color = ACCENT }, "Dailies, Quests, Callouts and ConQUESTS each have a Knowledge Base button. Look up any quest, NPC, item or monster, and change who gives it, where to go, its steps, its facts, or keep notes. Your changes are yours alone and are always used first." },
				{ { text = "Hunting together", color = ACCENT }, "Conquest > Dailies. Edric Thane's task asks the players at the kill spot to let you into their fellowship (\"xp\"), so the kills come quicker. Tick it for any other daily." },
				{ { text = "Dailies", color = ACCENT }, "Conquest > Dailies. Do All Ready runs every daily that's off its timer, the coin kill tasks included." },
				{ { text = "Numbers", color = ACCENT }, "Type a number in its box, or use the buttons either side of it, as on the Supplies tab. Sliders are for shares and distances." },
			} }),
		box("What each tab is for",
			ui.list{ id = "welcome_tabs", columns = { { title = "Tab", width = 12 }, { title = "What you'll find there", grow = 1 } }, height = 12, rows = {
				{ { text = "Home", color = ACCENT }, "Your health, stamina and mana; the main buttons (Cancel All among them); this session's XP; what Big Brother is doing right now" },
				{ { text = "Buffs", color = ACCENT }, "Your own buffs and buff profiles; buffing other players who ask" },
				{ { text = "Supplies", color = ACCENT }, "What to restock, how much, and from which vendor; how to get back afterwards" },
				{ { text = "Loot", color = ACCENT }, "Your loot profile; Always Loot and Never Loot; mules, to take your keeps and salvage your junk" },
				{ { text = "Fellow", color = ACCENT }, "Joining fellowships (LFG) and getting back in; following someone; healing your fellows" },
				{ { text = "Hunt", color = ACCENT }, "Your weapon; how each monster is fought; pets; metas; Bitch Slap Mode; what to do when you die (DAFUQ)" },
				{ { text = "Nav", color = ACCENT }, "Routes, places, and the portals Big Brother knows; Ctrl+click the game's map to travel there" },
				{ { text = "Quests", color = ACCENT }, "Every quest: walkthroughs, your timers, Go There; Do It runs kill tasks for you" },
				{ { text = "Progression", color = ACCENT }, "Augmentations and auras; Respec and skill goals; the Gear Builder; the Loot Sifter and Outfit Suggestions; the Tinkering Guide" },
				{ { text = "Conquest", color = ACCENT }, "Your society; enlightenment, and putting things back after it; dailies and Do All Ready; Custom loops (the coin run); Callouts; ConQUESTS; the bank" },
				{ { text = "Settings", color = ACCENT }, "Vitals and resting; Every Other Tank Setting; hotkeys; Extra Settings (pop-ups, Debug mode, this tab); What's New; Bugs? Contact Me!" },
			} }),
		wrapped("You can hide this tab under Settings > Extra Settings. The User Guide on GitHub (NeoKnowsKungfu/Big-Brother) explains every feature. Questions or bugs: CyberChrist on Discord.", DIM),
	} end },
	{ "home", "Home", function() if require("bbui").active() then
		-- (Painted by Big Brother, deck.lua; what follows is for Pyreal's own look.)
		require("deck")
		return {
			ui.row{ ui.input{ id = "search_q", text = "Find a setting", value = "", placeholder = "debug, vendor, lifestone...", width = 32 },
				ui.choice{ id = "home_layout", text = "Layout", options = require("deck").LAYOUTS, value = require("deck").layout() },
				ui.button{ id = "home_edit", text = require("dash").edit and "Done Customizing" or "Customize Home" } },
			ui.label{ id = "home_update", text = "", color = WARN },
			ui.list{ id = "search_results", columns = { { title = "Setting or button (click one to go there)", grow = 3 }, { title = "Where", grow = 2 } }, rows = {}, height = 6 },
			ui.chart{ id = "home_deck", width = 620, height = 170, style = "line", min = 0, series = { { values = { 0, 0 }, color = GOOD, label = "XP" } } } }
	end return {
		label("home_update", WARN),
		ui.row{ ui.meter{ id = "m_health", style = "health", value = 0, max = 1, text = "", grow = 1 },
			ui.meter{ id = "m_stamina", style = "stamina", value = 0, max = 1, text = "", grow = 1 },
			ui.meter{ id = "m_mana", style = "mana", value = 0, max = 1, text = "", grow = 1 } },
		box("Find a setting",
			ui.row{ ui.input{ id = "search_q", text = "Find", value = "", placeholder = "type a word: debug, vendor, lifestone, big brain, wand...", grow = 1 } },
			ui.list{ id = "search_results", columns = { { title = "Setting or button", grow = 3 }, { title = "Where", grow = 2 } }, rows = {}, height = 4 },
			hint("Click a result to go there.")),
		box("Quick actions",
			buttons({ "buff_refresh", "Refresh" }, { "buff_full", "Full Buff" }, { "hunt_toggle", "Start Hunting" }, { "monitor_toggle", "Start Monitor" }),
			buttons({ "cancel_all", "Cancel All" }, { "restock_now", "Resupply" }, { "sifter_home", "Loot Sifter" }, { "go_loot", "Profiles" },
				{ "fellow_now", "LFG" }, { "body_go2", "Recover Body" }, { "open_portable", "Lil Brother" }),
			buttons({ "update_check", "Check for Updates" })),
		box("This session", label("home_xp"), label("home_run"),
			buttons({ "ses_open", "Combat and Earnings" }, { "vt_open", "Timers" }, { "bd_open", "Server Lists" })),
		box("Supplies", label("home_stock"), label("home_marks", DIM)),
		box("What Big Brother is doing", label("home_restock"), label("home_bank"), label("home_fellow"), label("home_buffs"), label("home_daily")),
		box("Progress",
			ui.row{ ui.label{ id = "xp_line", text = "", grow = 1 }, ui.choice{ id = "xp_span", text = "", options = P.SPANS, value = P.SPAN_MIN[C.S.xp_span] and C.S.xp_span or P.SPANS[1] }, ui.button{ id = "xp_reset", text = "Reset XP" } },
			label("xp_words", DIM),
			ui.chart{ id = "xp_chart", width = 620, height = 170, style = "line", min = 0,
				series = { { values = { 0, 0 }, color = GOOD, label = "Million XP an hour, the last hour" } } }),
	} end },
	{ "buffs", "Buffs", function()
		local names, listed = B.profiles(), false
		for _, n in ipairs(names) do
			listed = listed or n == C.S.buff_profile
		end
		if not listed then
			table.insert(names, C.S.buff_profile)
		end
		return {
			box("Your buffs",
				ui.row{ ui.label{ id = "my_status", text = "", color = ACCENT, grow = 1 }, ui.button{ id = "buff_refresh2", text = "Refresh" },
					ui.button{ id = "buff_full2", text = "Full Buff" }, ui.button{ id = "cancel4", text = "Cancel" } },
				tank_row("buffs"),
				ui.list{ id = "my_buffs", columns = { { title = "Buff", grow = 1 }, { title = "Casts", width = 16 }, { title = "Now", width = 18 }, { title = "Why", width = 11 } },
					rows = {}, height = 10 },
				ui.row{ ui.button{ id = "my_never", text = "Never Cast" }, ui.button{ id = "my_cast", text = "Cast It" }, ui.button{ id = "my_remove", text = "Take Off" },
					ui.input{ id = "add_buff", text = "Also cast", value = "", placeholder = "Leadership Mastery Self, or a spell's name", grow = 1 }, ui.button{ id = "my_add", text = "Add" } },
				hint("Pick a buff, then Never Cast or Cast It. Add takes a family or any spell's name (Electric Bane, say). Protections and armor banes are cast by element: adding one ticks its element under Protections and armor, and Take Off unticks it.")),
			box("Profile: what you change on this page is saved to it",
				ui.row{ ui.choice{ id = "buff_set", text = "Using", options = M.profiles(), value = C.S.buff_set },
					ui.input{ id = "set_name", text = "", value = "", placeholder = "New profile's name", grow = 1 }, ui.button{ id = "set_new", text = "New" },
					ui.button{ id = "set_delete", text = "Delete" } }),
			box("Spell level",
				tank("level"),
				ui.toggle{ id = "buff_trust", text = "Always try the highest level you know, even if your skill is low for it", value = C.S.buff_trust },
				ui.row{ ui.toggle{ id = "buff_wheels", text = "Training wheels: drop a level when a buff keeps failing", value = C.S.buff_wheels },
					C.ui_number{ id = "buff_tries", text = "after (fails)", value = C.S.buff_tries, min = 1, max = 15, step = 1 } }),
			box("Protections and armor",
				elements("Protections", "Prots"), elements("Armor banes", "Banes"),
				tank_row("gear"),
				ui.row{ T.nodes("nobuff")[1], ui.button{ id = "no_buff", text = "Add Selected Item" } }),
			box("Timing", tank_row("idle"), tank_row("together")),
			box("Help from others",
				tank_row("helper"),
				tank_row("bot"), tank_row("bot_times"),
				buttons({ "bot_set", "Use Selected as Buffbot" }, { "bot_go", "Go to Buffbot" })),
			box("Buff other players",
				label("buff_status", DIM),
				buttons({ "buff_selected", "Buff Selected Player" }, { "cancel2", "Cancel" }),
				ui.toggle{ id = "buff_answer", text = "Answer tells that ask for buffs", value = C.S.buff_answer },
				ui.row{ ui.input{ id = "buff_keyword", text = "The word", value = C.S.buff_keyword, grow = 1 },
					ui.choice{ id = "buff_access", text = "Who may ask", options = { "fellowship", "anyone" }, value = C.S.buff_access } },
				ui.choice{ id = "buff_profile", text = "Spells for others", options = names, value = C.S.buff_profile },
				ui.list{ id = "buff_spells", columns = { "Spells" }, rows = spell_rows(), height = 8 },
				ui.row{ ui.input{ id = "new_spell", text = "Spell", value = "", grow = 1 }, ui.button{ id = "spell_add", text = "Add" },
					ui.button{ id = "spell_remove", text = "Remove" } }),
		}
	end },
	{ "restock", "Supplies", function()
		local items = {}
		local froms = { C.DEFAULT_FROM }
		local vendors = {}
		for _, v in ipairs(R.vendors()) do
			froms[#froms + 1] = v.name
			vendors[#vendors + 1] = v.name
		end
		for _, i in ipairs(C.all_items()) do
			local row = C.S.items[i.key]
			-- A row's children are given as it is made: a row made is not a table.
			local r = {
				ui.toggle{ id = "item_on_" .. i.key, text = i.name, value = row.on, grow = 1 },
				ui.label{ id = "item_have_" .. i.key, text = "", width = 8 },
				ui.button{ id = "item_lowdn_" .. i.key, text = "-10" },
				ui.input{ id = "item_low_" .. i.key, text = "Low", value = tostring(row.low), width = 7 },
				ui.button{ id = "item_lowup_" .. i.key, text = "+10" },
				ui.button{ id = "item_targetdn_" .. i.key, text = "-10" },
				ui.input{ id = "item_target_" .. i.key, text = "Target", value = tostring(row.target), width = 7 },
				ui.button{ id = "item_targetup_" .. i.key, text = "+10" },
			}
			if i.extra then
				local from = row.from
				if from == nil or R.vendor(from) == nil then
					from = C.DEFAULT_FROM
				end
				table.insert(r, ui.choice{ id = "item_from_" .. i.key, text = "From", options = froms, value = from })
				table.insert(r, ui.button{ id = "item_del_" .. i.key, text = "Remove" })
			end
			table.insert(items, ui.row(r))
		end
		local vrows = {}
		for _, v in ipairs(R.vendors()) do
			vrows[#vrows + 1] = { v.name .. (v.name == C.S.vendor and "  (default)" or ""), R.where(v), v.builtin and "built in" or "yours" }
		end
		return {
			box("Restock",
				label("restock_status", DIM),
				buttons({ "restock_now2", "Resupply Now" }, { "cancel3", "Cancel" }),
				ui.toggle{ id = "restock_auto", text = "Restock by itself while hunting", value = C.S.restock_auto },
				ui.toggle{ id = "restock_ask", text = "Ask me first: say when a trip is due, and go when I press Resupply Now (always asks in a dungeon)", value = C.S.restock_ask ~= false },
				ui.toggle{ id = "vendor_bank", text = "Pay from the bank (/autobank)", value = C.S.vendor_bank }),
			box("What to restock: bought at or under Low, up to Target", { list = items },
				ui.row{ ui.input{ id = "new_item", text = "Add an item", value = "", placeholder = "its exact name, like Mana Stone", grow = 1 },
					ui.button{ id = "item_pick", text = "Use Selected Item" }, ui.button{ id = "item_add", text = "Add Item" } },
				ui.label{ text = "Added items show From: which vendor sells them. Remove takes one off the list.", color = DIM }),
			box("Vendors",
				ui.choice{ id = "vendor", text = "Default vendor", options = vendors, value = C.S.vendor },
				ui.list{ id = "vendors", columns = { { title = "Vendor", grow = 2 }, { title = "Where", grow = 1 }, { title = "", grow = 1 } }, rows = vrows, height = 4 },
				buttons({ "vendor_take", "Add or Update Selected NPC" }, { "vendor_default", "Make Default" }, { "vendor_remove", "Remove" }),
				hint("Select a vendor in the game, standing by them, and press Add. Big Brother goes to where you stood (by /mp, or by travel).")),
			box("Coming back",
				ui.choice{ id = "return_by", text = "Come back by", options = C.RETURNS, value = C.S.return_by },
				ui.toggle{ id = "walk_back", text = "Then travel to where the trip began", value = C.S.walk_back },
				ui.toggle{ id = "big_brain", text = "Enable Big Brain Mode", value = C.S.big_brain },
				hint("Big Brain: works out the way back to where the trip began. Portal Recall when the last portal you took lands near it, otherwise your scanned portals, lifestone or Town Network. Come back by is then not used.")),
		}
	end },
	{ "loot", "Loot", function()
		local page = {
			box("What to loot", tank("loot"), ui.button{ id = "loot_now", text = "Loot Open Corpse" }),
			box("Your loot file", label("loot_file", ACCENT),
				buttons({ "loot_edit", "Edit Rules" }, { "loot_test", "Test Selected Item" }, { "loot_print", "Print Selected Item" }, { "loot_undo", "Undo Last Save" }),
				ui.row{ ui.input{ id = "loot_name", text = "Save a copy as", value = "", grow = 1 }, ui.button{ id = "loot_as", text = "Save Copy and Use It" } }),
			box("Always and never loot (both override your loot file)",
				ui.row{ ui.button{ id = "lq_open", text = "Open Always Loot" }, label("lq_summary", DIM) },
				ui.row{ ui.button{ id = "nv_open", text = "Open Never Loot" }, label("nv_summary", DIM) }),
		}
		table.insert(page, box("Trading", ui.row{ ui.button{ id = "trade_open", text = "Trade Browser" },
			ui.label{ text = "All a trade bot offers, to search; its price for one, and your notes put in.", color = DIM, grow = 1 } }))
		table.insert(page, box("Your pack", tank("pack")))
		table.insert(page, box("Mules: what you keep to a mule, your junk salvaged",
			ui.row{ ui.input{ id = "mule_name", text = "Mule's name", value = "", grow = 1 }, ui.button{ id = "mule_add", text = "Add" },
				ui.button{ id = "mule_add_sel", text = "Add Selected" } },
			ui.list{ id = "mules", columns = { { title = "Mule", width = 22 }, { title = "Takes", width = 26 }, { title = "Last seen in the Marketplace", grow = 1 } }, rows = {}, height = 4 },
			-- (Mule Now up here by the list, where it's seen, and its status with it.)
			ui.row{ ui.button{ id = "mule_run", text = "Mule Now" }, ui.button{ id = "cancel12", text = "Cancel" },
				ui.button{ id = "mule_here", text = "Mule Is Here" }, ui.button{ id = "mule_up", text = "Try First" }, ui.button{ id = "mule_remove", text = "Remove" } },
			ui.label{ id = "mule_status", text = MU.status, color = DIM },
			ui.row{ label("mule_picked", ACCENT), ui.button{ id = "mule_everything", text = "Take Everything (untick all)" } },
			(function()
				-- A switch for each kind, for the mule picked: tick as many as it should take.
				local rows, row = {}, {}
				for i, k in ipairs(MU.KIND_NAMES) do
					row[#row + 1] = ui.toggle{ id = "mule_k" .. i, text = k, value = false }
					if #row == 5 or i == #MU.KIND_NAMES then
						rows[#rows + 1] = ui.row(row)
						row = {}
					end
				end
				return ui.group{ title = "What the picked mule takes: tick each kind (none ticked: everything)", table.unpack(rows) }
			end)(),
			ui.choice{ id = "mule_decide", text = "What goes, and what's junk, by", options = MU.DECIDE, value = C.S.mule_decide or MU.DECIDE[1] },
			ui.choice{ id = "mule_full", text = "When your pack is full and every mule is full too", options = MU.WHEN_FULL, value = C.S.mule_full or MU.WHEN_FULL[1] },
			ui.row{ ui.button{ id = "mule_keep", text = "Mark Selected Keep" }, ui.button{ id = "mule_junk", text = "Mark Selected Junk" },
				ui.button{ id = "mule_mine", text = "Mark Selected Mine" }, ui.button{ id = "mule_unmark", text = "Clear Mark" }, label("mule_marks", DIM) },
			hint("Mule Now, or a full pack (Hunt tab: When your pack is full, mule): your junk is salvaged where you stand, then you go by /mp to the first mule logged in, give it what you keep, and come back."),
			hint("Your loot profile decides what goes (its Keep rules) and what's junk (its Salvage rules); your marks beat it. Never given: what you wear, what you fight with, anything marked Mine, and supplies."),
			hint("A mule can take only some kinds: click it, tick the kinds. Those go first; a mule that takes everything gets the rest. A full mule is skipped. Mule Is Here notes where one stands in the Marketplace.")))
		return page
	end },
	{ "fellow", "Fellow", function()
		local marks = {}
		for _, v in ipairs(VITALS) do
			table.insert(marks, ui.row{
				ui.toggle{ id = "support_" .. v[1], text = v[2], value = C.S.support[v[1]] },
				C.ui_slider{ id = "mark_" .. v[1], text = "below %", value = 0, min = 0, max = 100, step = 1, grow = 1 } })
		end
		return {
			box("LFG",
				label("fellow_status", DIM),
				ui.row{ ui.input{ id = "fellow_keyword", text = "Fellowship name has", value = C.S.fellow_keyword, grow = 1 },
					ui.button{ id = "fellow_now2", text = "Find and Join" }, ui.button{ id = "fellow_list", text = "List Groups" }, ui.button{ id = "bd_open2", text = "Pick One" } },
				ui.list{ id = "fellow_lines", columns = { { title = "What the server said", grow = 1 } }, rows = {}, height = 6 },
				ui.toggle{ id = "fellow_auto", text = "Rejoin by itself", value = C.S.fellow_auto },
				hint("Needs Character Options > Automatically Accept Fellowship Requests.")),
			box("Allegiance",
				label("alg_head", ACCENT),
				ui.list{ id = "alg_list", columns = { { title = "Name", grow = 1 }, { title = "Who", width = 9 }, { title = "Level", width = 6 },
					{ title = "Rank", width = 5 }, { title = "Loyalty", width = 7 }, { title = "Leadership", width = 10 }, { title = "Passed up", width = 10 } }, rows = {}, height = 6 },
				hint("Your monarch, patron and vassals, with what Pyreal shows of each. A vassal's own vassals appear under them once you open their branch in the game's Allegiance window (the plus sign beside them).")),
			box("Members: click one to follow or set up",
				ui.list{ id = "members", columns = { { title = "Name", grow = 1 }, "Health", "Stamina", "Mana", "Away" }, rows = {}, height = 7 }),
			box("Follow",
				ui.row{ ui.label{ id = "follow_who", text = "Click a member above", grow = 1 },
					ui.button{ id = "follow_start", text = "Start Following" }, ui.button{ id = "unfollow", text = "Stop Following" } },
				ui.row{ ui.label{ id = "follow_now", text = "", color = WARN, grow = 1 }, ui.button{ id = "follow_hunt", text = "Follow and Hunt" } },
				C.ui_slider{ id = "follow_distance", text = "Keep within (m)", value = C.S.follow_distance, min = 2, max = 15, step = 1 }),
			box("Support",
				tank("fellow"),
				ui.row{ ui.label{ id = "mark_who", text = "Thresholds for everyone", color = ACCENT, grow = 1 },
					ui.button{ id = "mark_everyone", text = "Everyone" }, ui.button{ id = "mark_clear", text = "Same as Everyone" } },
				{ list = marks },
				hint("The ticks are for the whole fellowship; the sliders can differ by member.")),
		}
	end },
	{ "hunt", "Hunt", function()
		local d1, d2 = {}, {}
		for i, d in ipairs(T.DEBUFFS) do
			table.insert(i <= 4 and d1 or d2, ui.toggle{ id = "d_" .. d[1], text = d[2], value = false })
		end
		return {
			box("Now", ui.row{ ui.choice{ id = "engine", text = "Hunting engine", options = require("rynth").ENGINES,
					value = C.S.engine == require("rynth").RYNTH and require("rynth").RYNTH or require("rynth").TANK },
					ui.label{ id = "engine_note", text = "", color = DIM, grow = 1 } },
				label("hunt_status"), ui.row{ ui.label{ id = "hunt_why", text = "", color = WARN, grow = 1 }, ui.button{ id = "why_hunt", text = "Why Isn't It Hunting?" } }, label("hunt_tally", DIM),
				buttons({ "hunt_toggle2", "Start Hunting" }, { "monitor_toggle2", "Start Monitor" }, { "anchor_here2", "Anchor Here" }),
				hint("Anchor Here: hunting where you stand (Route: none), fights and looting far-off bodies can carry you away; anchored, you're walked back here once nothing is left to fight or loot and you're farther than the distance set on the Nav tab (Hunting route). Hunting doesn't anchor by itself: press it where you want to stay, Drop Anchor to let it go.")),
			box("Fighting",
				ui.row{ ui.choice{ id = "build", text = "Your build", options = require("build").options(), value = require("build").choice_words() },
					ui.label{ id = "build_note", text = require("build").describe(), color = DIM, grow = 1 } },
				SUP.weapon_row(require("build").kind()),
				tank("hunt"),
				tank("hunt_" .. require("build").kind()),
				hint(SUP.BUILD_HELP[require("build").kind()]),
				ui.row{ ui.button{ id = "slap", text = "Bitch Slap Mode: Off" }, ui.label{ text = "Hit from out of range? Run it down, kill it, run back.", color = DIM, grow = 1 } },
				ui.row{ ui.button{ id = "tank_more", text = "Every Other Tank Setting" }, ui.label{ text = "Rings, power, targeting, ghosts, doors, kits, stopping... all of Tank's, so you never need its window.", color = DIM, grow = 1 } }),
			box("Monsters: how each one is fought",
				ui.list{ id = "arms", columns = { { title = "Monster", grow = 2 }, { title = "Priority", width = 12 }, { title = "Does", width = 20 },
					{ title = "Damage", width = 9 }, { title = "Weapon", grow = 2 }, { title = "Debuffs", grow = 2 } }, rows = {}, height = 6 },
				ui.row{ ui.input{ id = "arm_monster", text = "Monster", value = "", placeholder = "Hell Bovine", grow = 1 }, ui.button{ id = "arm_take", text = "From Selected" } },
				ui.row{ ui.choice{ id = "mon_priority", text = "Priority", options = Y.priority_labels(), value = "1" },
					ui.choice{ id = "mon_damage", text = "Damage", options = Y.DAMAGE, value = "auto" },
					ui.choice{ id = "mon_exvuln", text = "Extra vuln", options = Y.EXVULN, value = "none" },
					ui.choice{ id = "mon_petdmg", text = "Pet", options = Y.PETDMG, value = "pauto" } },
				ui.row{ ui.toggle{ id = "mon_attack", text = "Attack it (off: debuff only)", value = true },
					ui.toggle{ id = "mon_ring", text = "Rings when several are close", value = false },
					ui.toggle{ id = "mon_streak", text = "Streaks instead of bolts", value = false } },
				ui.row{ ui.choice{ id = "arm_weapon", text = "Weapon", options = { Y.USUAL }, value = Y.USUAL, grow = 1 } },
				{ list = (function()
					local r1, r2 = { ui.label{ text = "Debuffs:", width = 9 } }, { ui.label{ text = "", width = 9 } }
					for i, d in ipairs(Y.DEBUFFS) do
						table.insert(i <= 4 and r1 or r2, ui.toggle{ id = "md_" .. d[1], text = d[2], value = false })
					end
					return { ui.row(r1), ui.row(r2) }
				end)() },
				buttons({ "arm_save", "Save" }, { "arm_remove", "Remove" }),
				hint("Click a monster in the list to change it, or type a name (part of one works: Bovine covers every kind) and Save. Everything else is how every monster without a row is fought. Priority: higher is fought first; Leave it alone never fights it. Rings: when enough are close. Streaks: in place of bolts. Damage: auto picks the best element. Pet: auto lets Tank pick; none means no pet for it.")),
			box("What comes first (the higher slider wins)", tank("first"), label("first_words", ACCENT),
				hint("Follow matters only while you follow someone: high, you go after them before fighting or looting.")),
			box("Cast on every monster first", ui.row(d1), ui.row(d2),
				hint("With RynthAI hunting, Big Brother casts these itself on the monster RynthAI is fighting (RynthAI takes its debuffs only from its own monster rules), your best known level of each, again before it runs out. Vuln is the vulnerability of your pet's element. Not while your health is under half or your mana under a fifth."),
				ui.toggle{ id = "vulned_first", text = "Attack vulned monsters first (RynthAI's Vulned monsters first: of those in range with the same priority, one with a vulnerability or Imperil on it, whoever cast it)", value = C.S.vulned_first == true },
				ui.toggle{ id = "debuffs_only", text = "Debuffs only, no attack spells (RynthAI's Debuffs only: with a wand, for a character that debuffs for a group; melee and missile fight as before)", value = C.S.debuffs_only == true }),
			box("Pets", tank("pets"),
				ui.row{ ui.choice{ id = "pet_mastery", text = "Mastery", options = X.TICKS.summon.choice, value = X.summon_choice() },
					ui.choice{ id = "pet_element", text = "Pet element", options = PET_ELEMENTS, value = pet_element_text() } },
				ui.row{ ui.toggle{ id = "pet_loot", text = "Pick up only essences of my mastery", value = X.tick("summon") },
					C.ui_number{ id = "pet_from", text = "from level", value = math.max(15, math.min(600, X.numbers.summon or 150)), min = 15, max = 600, step = 5 } },
				C.ui_number{ id = "pet_max", text = "Carry at most this many essences (0: no limit)", value = X.tick("essmax") and X.numbers.essmax or 0, min = 0, max = 200, step = 1 },
				label("pet_held", DIM),
				ui.toggle{ id = "ess_drop_used", text = "Drop used-up essences on the ground while hunting", value = C.S.ess_drop_used ~= false },
				ui.toggle{ id = "ess_drop_extra", text = "Drop extras too: those past the most of each element (gone for good)", value = C.S.ess_drop_extra == true },
				ui.row{ ui.label{ id = "ess_spare", text = "", color = DIM, grow = 1 }, ui.button{ id = "ess_drop", text = "Drop Them Now" } },
				hint("Pets are summoned only from essences of this mastery. Pet element auto picks the essence that gets the most through to the monster (your highest level where its weakness isn't known, as Conquest's own creatures); or always summons the element you pick. Pick your mastery here if Big Brother can't read it. The pick-up switch is the same rule as Always Loot > Summoning.")),
			box("Metas",
				label("meta_status", ACCENT),
				ui.list{ id = "metas", columns = { { title = "Meta", grow = 1 }, { title = "From", width = 12 }, { title = "Now", width = 12 } }, rows = {}, height = 6 },
				buttons({ "meta_use", "Use" }, { "meta_none", "Stop Using" }, { "meta_edit", "Edit Rules" }, { "meta_delete", "Delete" }, { "meta_restore", "Bring Back" }),
				ui.row{ ui.input{ id = "meta_name", text = "Name", value = "", grow = 1 }, ui.button{ id = "meta_new", text = "New" }, ui.button{ id = "meta_copy", text = "Copy Selected" } },
				ui.row{ T.nodes("meta")[1], ui.choice{ id = "meta_state", text = "State", options = { "-" }, value = "-", grow = 1 }, ui.button{ id = "meta_go", text = "Go to State" } }),
			box("Big Brother Mode: play it safe",
				ui.toggle{ id = "bb_mode", text = "Big Brother Mode: watch how close to death you get, and play safer when it's often", value = C.S.bb_mode == true },
				ui.toggle{ id = "bb_heal", text = "It may heal me earlier after close calls", value = C.S.bb_heal ~= false },
				ui.toggle{ id = "bb_range", text = "It may shorten my attack range after close calls (off: only suggests it)", value = C.S.bb_range == true },
				ui.toggle{ id = "bb_stick", text = "When it gets rough, stick with the nearest fellow and hunt with them", value = C.S.bb_stick ~= false },
				ui.toggle{ id = "bb_move", text = "After dying twice in one place within the hour, go to my fallback spot instead", value = C.S.bb_move ~= false },
				ui.toggle{ id = "bb_escape", text = "Get out of a fight I'm losing: recall to safety, heal and rebuff, then go back as after a death", value = C.S.bb_escape == true },
				ui.row{ C.ui_slider{ id = "bb_escape_pct", text = "When health drops below %", value = C.S.bb_escape_pct or 35, min = 10, max = 80, step = 5, grow = 1 },
					C.ui_number{ id = "bb_escape_times", text = "this many times in 2 minutes", value = C.S.bb_escape_times or 2, min = 1, max = 10, step = 1 } },
				ui.choice{ id = "bb_escape_how", text = "Get out by", options = GD.ESCAPES, value = C.S.bb_escape_how or GD.ESCAPES[1] },
				ui.row{ ui.label{ id = "bbm_fallback", text = "", color = DIM, grow = 1 }, ui.button{ id = "bb_fallback_here", text = "Save Fallback Spot Here" } },
				label("bbm_status", DIM),
				hint("It changes only what you tick here, and your own settings come back when you turn it off or after 45 calm minutes. Getting out works with Big Brother Mode on or off: it recalls, heals, casts every buff, then goes back as after a death.")),
			box("Slide casting (PvE only, never PvP)",
				ui.toggle{ id = "slide_on", text = "Slide casting: while casting at a monster, slide back and to one side, and step out of the way of its bolts", value = C.S.slide_on == true },
				ui.row{ ui.choice{ id = "slide_dir", text = "Slide", options = SUP.SL.DIRS, value = C.S.slide_dir or "Alternating", grow = 1 },
					C.ui_number{ id = "slide_every", text = "Change sides every (casts)", value = tonumber(C.S.slide_every) or 1, min = 1, max = 10, step = 1 } },
				ui.row{ C.ui_number{ id = "slide_ms", text = "Slide for (ms)", value = tonumber(C.S.slide_ms) or 600, min = 100, max = 3000, step = 50 },
					C.ui_number{ id = "slide_delay", text = "Start after the cast by (ms)", value = tonumber(C.S.slide_delay) or 250, min = 0, max = 2000, step = 50 },
					C.ui_number{ id = "slide_pause", text = "Pause when changing sides (ms)", value = tonumber(C.S.slide_pause) or 0, min = 0, max = 2000, step = 50 } },
				ui.toggle{ id = "slide_turn", text = "Turn back toward the target halfway through each slide", value = C.S.slide_turn == true },
				ui.toggle{ id = "slide_defend", text = "Watch for a monster's bolts and slide out of their way", value = C.S.slide_defend ~= false },
				ui.toggle{ id = "slide_debug", text = "Debug logging: each cast and slide in chat, and a summary every 10 casts", value = C.S.slide_debug == true },
				label("slide_status", DIM),
				hint("Never in PvP: it does nothing while you're PK or PK Lite, when the target isn't a monster, or for ten minutes after a player hits you. Tank or RynthAI still cast the spells; Big Brother only moves you during the cast, never into a wall or off a drop. Adaptive slides away from the last bolt it saw, else alternates.")),
			box("When you die",
				ui.choice{ id = "death", text = "After you die", options = C.DEATHS, value = C.S.death },
				ui.label{ id = "death_needs", text = "", color = WARN },
				hint("After a death Big Brother always heals you and casts every buff before going back out. Keep hunting: back to your route, whoever you follow, or where you were hunting. Get my body: back to your body first; skipped if nothing was left on it. The recalls and Log out stop hunting. /ls takes you to the lifestone you last used; the Lifestone Recall spell to the one it's tied to, which can be a different one. With RynthAI hunting, RynthSuite has a Recall On Death of its own (its Settings, General tab): leave that Off and use this one."),
				ui.row{ ui.label{ id = "ls_where", text = "", color = DIM, grow = 1 }, ui.button{ id = "ls_tie_here", text = "My Lifestone Recall Comes Here" } },
				ui.row{ ui.label{ id = "death_status", text = "", color = DIM, grow = 1 }, ui.button{ id = "body_go", text = "Recover Body" }, ui.button{ id = "cancel8", text = "Cancel" } }),
			box("DAFUQ: what just killed me",
				ui.row{ ui.label{ id = "dafuq_which", text = "No deaths kept yet.", grow = 1 },
					ui.button{ id = "dafuq_newer", text = "< Newer" }, ui.button{ id = "dafuq_older", text = "Older >" } },
				ui.list{ id = "dafuq_list", columns = { { title = "Time", width = 9 }, { title = "What happened", grow = 1 } }, rows = {}, height = 14 },
				ui.row{ ui.button{ id = "body_to", text = "Go to Body" }, ui.button{ id = "body_arrow", text = "Point the Arrow" }, ui.button{ id = "body_marks", text = "Mark All Bodies" },
					ui.button{ id = "dafuq_print", text = "Print to Chat" }, ui.button{ id = "dafuq_save", text = "Save to File" } },
				ui.row{ ui.label{ id = "dafuq_tip", text = "", color = WARN, grow = 1 }, ui.button{ id = "dafuq_apply", text = "Use the Suggestion" } },
				hint("Each death also shows where its body is, indoors too, and whether you've opened it yet. When you die, Big Brother keeps the last 45 seconds of combat and game text with your health, stamina and mana, and sums up who hit you and how hard. The last five deaths are kept (the whole story for the last two), and Collect Logs includes them.")),
		}
	end },
	{ "nav", "Nav", function() return {
		box("Find a place",
			ui.row{ ui.input{ id = "coords", text = "Name or coordinates", value = "", placeholder = "Shoushi, or 34.1S 80.7E", grow = 1 },
				ui.button{ id = "coords_go", text = "Go" }, ui.button{ id = "found_save", text = "Save" }, ui.button{ id = "nb_open", text = "Nearby" } },
			ui.list{ id = "found", columns = { { title = "Place", grow = 1 }, { title = "What", width = 10 }, { title = "Where", width = 30 } }, rows = {}, height = 7 },
			label("found_status", DIM)),
		box("Hunting route", label("nav_route", ACCENT), tank("nav"),
			ui.row{ C.ui_number{ id = "anchor_leash", text = "Anchored: walk back when farther than (m)", value = tonumber(C.S.anchor_leash) or 30, min = 5, max = 200, step = 5 },
				ui.button{ id = "anchor_here", text = "Anchor Here" } },
			hint("Hunting where you stand (Route: none), fights and looting far-off bodies can carry you away. Press Anchor Here (here, or by Stop Hunting on the Hunt tab) where you want to stay: once nothing is left to fight or loot you're walked back there. Hunting doesn't anchor by itself; Drop Anchor lets it go. Lazy Mode keeps to its own kill spot instead.")),
		box("Make a route (stop hunting first)",
			ui.row{ ui.choice{ id = "route_kind", text = "Kind", options = { "circular", "linear", "once" }, value = route_kind },
				ui.button{ id = "route_new", text = "New" }, ui.button{ id = "nav_record", text = "Record" }, ui.button{ id = "nav_share", text = "Share" },
				ui.button{ id = "route_add", text = "Add Point" }, ui.button{ id = "route_undo", text = "Undo" },
				ui.button{ id = "route_reverse", text = "Reverse" } },
			ui.row{ ui.input{ id = "route_name", text = "Name", value = "", grow = 1 }, ui.button{ id = "route_save", text = "Save and Use" } },
			hint("Record adds points as you walk. Add Point adds where you stand, or the NPC or portal you have selected.")),
		box("Waypoint",
			ui.toggle{ id = "auto_waypoint", text = "Attempt to route to a set waypoint automatically", value = C.S.auto_waypoint },
			ui.toggle{ id = "map_click", text = "On the game's map: Ctrl+click travels there, Alt+click points the arrow there", value = C.S.map_click ~= false },
			C.ui_slider{ id = "fall_share", text = "Trips may jump down ledges that cost up to this much health (%)", value = C.S.fall_share or 0, min = 0, max = 50, step = 5 },
			ui.row{ ui.label{ id = "way_set", text = "", grow = 1 }, ui.button{ id = "way_go", text = "Go to Waypoint" } },
			ui.row{ ui.label{ id = "way_told", text = "", grow = 1 }, ui.button{ id = "way_told_go", text = "Go There" } },
			buttons({ "cancel7", "Cancel Travel" })),
		box("Places",
			ui.list{ id = "places", columns = { "Saved places" }, rows = place_rows(), height = 6 },
			ui.row{ ui.input{ id = "place_name", text = "Name", value = "", grow = 1 }, ui.button{ id = "place_save", text = "Save Here" },
				ui.button{ id = "place_go", text = "Go" }, ui.button{ id = "place_remove", text = "Remove" } },
			buttons({ "say_ls", "Lifestone" }, { "say_mp", "Marketplace" }, { "say_house", "House" }, { "say_hometown", "Hometown" },
				{ "cancel5", "Cancel" })),
		box("Portals",
			ui.row{ ui.label{ id = "scan_status", text = "", grow = 1 }, ui.button{ id = "portal_scan", text = "Scan Portals" },
				ui.button{ id = "portal_export", text = "Export Portals" }, ui.button{ id = "moved_export", text = "Export What's Moved", tooltip = "Portals and people Big Brother has seen somewhere else than the original game has them, in a small file. Nothing is sent: pass it to CyberChrist if you like, and it can be put right for everyone." } },
			ui.toggle{ id = "learn_portals", text = "Learn each portal I go through", value = C.S.learn_portals },
			ui.list{ id = "portals", columns = { { title = "Portal", grow = 1 }, { title = "Where it is", width = 18 }, { title = "Leads to", width = 18 } }, rows = {}, height = 6 },
			ui.row{ ui.button{ id = "portal_go", text = "Go There" }, ui.button{ id = "portal_remove", text = "Forget" } }),
	} end },
	{ "quests", "Quests", function()
		return {
			box("Quest Knowledge Base",
				ui.row{ ui.button{ id = "kb_open", text = "Open Quest Knowledge Base" }, ui.button{ id = "share_open", text = "Share" }, ui.button{ id = "rec_open", text = "Record a Run" }, ui.button{ id = "cl_open", text = "Collections" },
					ui.label{ text = "Look up any quest, NPC, item or monster, change it, keep notes.", color = DIM, grow = 1 } }),
			box("Retail quests",
				ui.row{ ui.input{ id = "rq_find", text = "Find", value = RQ.words, placeholder = "a quest, NPC, item or reward", grow = 1 },
					ui.choice{ id = "rq_filter", text = "", options = RQ.FILTERS, value = RQ.filter },
					ui.toggle{ id = "rq_retired", text = "Hide retired", value = RQ.hide_retired } },
				ui.list{ id = "rq_list", columns = { { title = "Quest", grow = 1 }, { title = "Level", width = 9 }, { title = "Timer", width = 7 }, { title = "You", width = 12 } },
					rows = {}, height = 10 },
				ui.row{ label("rq_count", DIM), ui.button{ id = "daily_read2", text = "Read Timers" } }),
			box("The quest",
				label("rq_title", ACCENT),
				label("rq_facts"),
				label("rq_reward", DIM),
				ui.separator{},
				ui.list{ id = "rq_steps", columns = { { title = "Step", grow = 1 }, { title = "Where", width = 16 } }, rows = {}, height = 6 },
				ui.textbox{ id = "rq_text", value = "", editable = false, height = 9 },
				buttons({ "rq_go", "Go There" }, { "rq_arrow", "Point the Arrow" }, { "rq_map", "Mark on Map" }, { "rq_next", "Next Step" },
					{ "rq_save", "Save This Spot" }, { "rq_clear", "Clear Marks" }, { "cancel10", "Cancel" }),
				ui.choice{ id = "rq_way", text = "Done this way", options = { "The one way" }, value = "The one way" },
				buttons({ "rq_do", "Do It" }, { "rq_guide", "Guide Me" }, { "rq_restart", "Start Script Over" }, { "rq_callout", "Add to Callouts" }, { "rq_where", "Knowledge Base" }),
				label("rq_script_words", DIM),
				C.ui_number{ id = "quest_tries", text = "Go back to a quest after dying on it, at most (times; 0: no limit)", value = QS.back_tries(), min = 0, max = 999, step = 1 },
				ui.row{ C.ui_number{ id = "qs_crowd", text = "Running past: stop and fight once this many are on me (0: never)", value = require("inroad").crowd(), min = 0, max = 60, step = 1 },
					C.ui_number{ id = "qs_most", text = "Fighting: fall back from more than (0: never)", value = require("inroad").most(), min = 0, max = 100, step = 1 } },
				ui.row{ ui.toggle{ id = "qs_loot", text = "Loot while doing quest scripts", value = C.S.qs_loot == true },
					ui.toggle{ id = "qs_fight_all", text = "Fight everything on the way (off: run past, fighting only when hurt; a daily can choose its own under Conquest > Dailies)", value = C.S.qs_fight_all == true },
					C.ui_slider{ id = "qs_hurt", text = "Hurt below (%)", value = tonumber(C.S.qs_hurt) or 60, min = 20, max = 95, step = 5 } },
				ui.toggle{ id = "crier_on", text = "Give the items I'm rewarded with to the Town Crier (every quest, daily, callout and loop; a daily or a loop can choose its own under Conquest)", value = C.S.crier_on == true },
				ui.row{ ui.toggle{ id = "crier_quest", text = "Just for the selected quest", value = false }, ui.input{ id = "crier_quest_keep", text = "Never give away from it", value = "", placeholder = "Healing Kit, Ring", grow = 1 } },
				ui.row{ ui.input{ id = "crier_keep", text = "Never give away from any quest (names with)", value = C.S.crier_keep or "", placeholder = "Healing Kit, Portal Gem", grow = 1 } },
				SUP.pri_row("qs"),
				label("rq_mode", ACCENT),
				hint("Go There and the arrow use the selected step: the quest giver, coordinates the walkthrough gives, or a spot you saved. Guide Me takes you to each step in turn, points the arrow and shows its walkthrough; do what the step asks, then press Next Step (Alt+Shift+N). Do It does the whole quest: goes there, talks, fights, loots and hands it in; press it again to stop. Read Timers asks the server (/myquests) which quests you've done and when they're ready again."),
				label("rq_credit", DIM)),
			box("Where the monsters stand",
				ui.choice{ id = "qsp_step", text = "Step", options = SUP.qsp_names or { "(loading)" }, value = SUP.qsp_pick or "(loading)", grow = 1 },
				label("qsp_info", DIM),
				buttons({ "qsp_add", "Add a Spot Here" }, { "qsp_clear", "Clear My Spots" }),
				hint("A quest's item often drops only from a few monsters placed for it, and a boss stands in one place. Big Brother goes straight to those spots (from the game's own data) instead of searching. For a step it has none for, stand where they spawn and press Add a Spot Here; add more for monsters spread about. Your spots are used with the game's.")),
		}
	end },
	{ "progression", "Progression", function()
		-- Three pages of their own: tabs inside the tab.
		return {
			ui.tabs{ id = "prog_tabs", selected = SUP.prog_tab or 1, grow = 1,
			box("Augmentations",
				ui.row{ ui.choice{ id = "au_kind", text = "", options = AU.KINDS, value = AU.kind },
					ui.choice{ id = "au_group", text = "", options = AU.groups(), value = AU.group },
					ui.toggle{ id = "au_hide", text = "Hide the ones I've finished", value = AU.hide_done } },
				ui.list{ id = "au_list", columns = { { title = "Augmentation", width = 28 }, { title = "What it does", grow = 1 }, { title = "Cost", width = 16 },
					{ title = "You", width = 8 }, { title = "From", width = 24 } }, rows = {}, height = 10 },
				label("au_sel", ACCENT),
				ui.list{ id = "au_about", columns = { { title = "About it", grow = 1 } }, rows = {}, height = 5 },
				buttons({ "au_go", "Go There" }, { "au_arrow", "Point the Arrow" }, { "au_read", "Read My Augs" }, { "au_up", "I Have One More" }, { "au_down", "One Less" }, { "cancel11", "Cancel" }),
				hint("Your counts are read from your character where the game says them; for the rest, tell Big Brother with I Have One More. Conquest's own come from its /augs and /enl augs (Read My Augs asks for both). Their luminance is worked out from Conquest's patch notes; the game says the real price before you pay, and takes it from your bank. Rows from the Asheron's Call Community Wiki and the AC Conquest Wiki (CC BY-SA)."),
				label("au_total", DIM), label("au_lum", ACCENT)),
			box("Respec",
				table.unpack(require("replan").nodes{
				ui.label{ text = "Skill goals: what it takes to reach a number in a skill.", color = ACCENT },
				ui.row{ ui.choice{ id = "goal_skill", text = "Skill", options = GL.names(), value = GL.skill },
					ui.input{ id = "goal_target", text = "Reach", value = GL.target and tostring(GL.target) or "", placeholder = "type a number, like 408", width = 12 },
					ui.toggle{ id = "goal_base", text = "Base", value = GL.base } },
				ui.row{ ui.button{ id = "goal_check", text = "Check Selected Item" }, ui.button{ id = "goal_last", text = "Use Last Checked Item" },
					ui.label{ text = "Select an item, then Check: its skill numbers come here.", color = DIM, grow = 1 } },
				label("goal_head", ACCENT),
				ui.list{ id = "goal_rows", columns = { { title = "Way", grow = 3 }, { title = "Gives", grow = 4 }, { title = "You", grow = 2 } }, rows = {}, height = 7 } })),
			box("Spend XP", require("extras").spend_nodes()),
			box("Ready for it?",
				ui.label{ text = "Your defenses, health, armor and protections against a place's, a quest's or a loop's monsters; and where you could fight.", color = DIM },
				ui.row{ ui.input{ id = "rd_find", text = "Check", value = SUP.rd_find or "", placeholder = "a place, quest, loop or monster: Coin run, Tusker Honeycombs", grow = 1 },
					ui.button{ id = "rd_check", text = "Check" } },
				buttons({ "rd_around", "Monsters Around Me" }, { "rd_where", "Where Should I Fight?" }, { "rd_armor", "Read My Armor" }, { "rd_go", "Go There" }, { "rd_book", "Save Monster List" }),
				ui.row{ ui.choice{ id = "rd_spot", text = "Spot", options = { "-" }, value = "-", grow = 1 },
					ui.button{ id = "rd_spot_go", text = "Hunt This Spot" }, ui.button{ id = "rd_spot_save", text = "Save Spot Here" } },
				label("rd_head", ACCENT),
				label("rd_me", DIM),
				ui.list{ id = "rd_rows", columns = { { title = "Monster or place", grow = 2 }, { title = "Level", width = 6 }, { title = "For you", width = 13 },
					{ title = "Why", grow = 5 } }, rows = {}, height = 10 },
				ui.list{ id = "rd_fix", columns = { { title = "What would help most", grow = 1 } }, rows = {}, height = 4 },
				hint("The monsters' figures are retail's; Conquest's own places and creatures aren't in them, so stand among those and press Monsters Around Me. What a monster really does to you is kept as you fight it, and counts over the estimate. Read My Armor appraises what you wear; protection spells and augmentations are read as they are now, so buff first. Damage ratings can't be read and are left out.")),
			box("Gear Builder",
				ui.row{ ui.button{ id = "pr_item", text = "Print Selected Item" }, ui.choice{ id = "pr_set", text = "or a set", options = require("printout").names(), value = SUP.pr_set or require("printout").WORN, grow = 1 },
					ui.button{ id = "pr_go", text = "Print It" } },
				ui.row{ ui.input{ id = "pr_name", text = "Save what I wear as a set called", value = "", grow = 1 }, ui.button{ id = "pr_keep", text = "Save Set" },
					ui.toggle{ id = "pr_save", text = "Sets to a file too", value = C.S.pr_save ~= false } },
				ui.row{ ui.button{ id = "gear_open", text = "Open Gear Builder" },
					ui.label{ text = "Reads your character, shows what to build towards and what you wear, and makes a loot profile of it.", color = DIM, grow = 1 } },
				ui.row{ ui.button{ id = "cant_open", text = "Cantrips I Wear" },
					ui.label{ text = "The best you wear of each, and what's worn twice for nothing.", color = DIM, grow = 1 } },
				ui.row{ ui.button{ id = "scan_open", text = "Item Scan (trade bots)" },
					ui.label{ text = "Looks through a trade bot's, a chest's or a vendor's items for what your build wants.", color = DIM, grow = 1 } },
				ui.row{ ui.button{ id = "sifter_open", text = "Loot Sifter" },
					ui.label{ text = "Every piece you wear and carry (and your mules') in one list: find words, only what your loot profile keeps, by place and kind. The Gear Builder's outfits build from it.", color = DIM, grow = 1 } }),
			box("Tinkering",
				ui.row{ ui.button{ id = "tinker_open", text = "Open Tinkering Guide" },
					ui.label{ text = "Every salvage and what it does, your chance at each tinker, a plan for a piece you wear.", color = DIM, grow = 1 } },
				hint("It works out the plan, the salvage it needs (and loot rules to keep it) and which of your gear is worth tinkering. Tinker Next Step (Plan a Piece) puts the bags on for you; a failed tinker destroys the piece, so it stops and asks at any risk.")) },
		}
	end },
	{ "conquest", "Conquest", function()
		local bank, character = {}, {}
		for _, c in ipairs(P.BANK) do
			table.insert(bank, ui.button{ id = "prog_" .. c[1], text = c[2] })
		end
		for _, c in ipairs(P.CHARACTER) do
			table.insert(character, ui.button{ id = "prog_" .. c[1], text = c[2] })
		end
		local more = {}
		for _, c in ipairs(P.MORE) do
			table.insert(more, ui.button{ id = "prog_" .. c[1], text = c[2] })
		end
		local names = {}
		for _, c in ipairs(R.CURRENCIES) do
			table.insert(names, c[1])
		end
		-- Pages of their own: tabs inside the tab.
		return {
			ui.tabs{ id = "cq_tabs", selected = SUP.cq_tab or 1, grow = 1,
			box("Society",
				label("so_next_words", ACCENT),
				ui.list{ id = "so_path", columns = { { title = "Your way to Master", grow = 1 }, { title = "Status", width = 16 } }, rows = {}, height = 5 },
				buttons({ "so_next", "Do Next Step" }, { "so_mark", "Mark NOW Step Done" }, { "so_unmark", "Undo Marked Steps" }),
				label("so_head", DIM),
				ui.label{ text = "Your society quests, ready ones first. Do All Ready does every scripted one; or click one, then Do It.", color = ACCENT },
				ui.list{ id = "so_quests", columns = { { title = "Quest", grow = 1 }, { title = "Kind", width = 8 }, { title = "Rank", width = 9 },
					{ title = "Ribbons", width = 8 }, { title = "Status", width = 12 } }, rows = {}, height = 9 },
				ui.list{ id = "so_about", columns = { { title = "About it", grow = 1 } }, rows = {}, height = 4 },
				buttons({ "so_all", "Do All Ready" }, { "so_q_do", "Do It" }, { "so_q_guide", "Walkthrough (Quests tab)" }, { "so_q_spot", "Save Kill Spot Here" }, { "cancel14", "Cancel" }),
				ui.toggle{ id = "so_mode", text = "Society Mode: hand in ribbons, run the kill tasks Lazy Mode can do, see the Promotions Officer", value = SO.on },
				buttons({ "so_hand", "Hand In Ribbons" }, { "so_promote", "See the Promotions Officer" }, { "so_test", "Go to the Test or Initiation" }),
				buttons({ "so_add", "Add My Society Quests to Dailies" }, { "so_log", "Show Hand-ins" }),
				ui.row{ ui.choice{ id = "so_join", text = "Society to join", options = SO.NAMES, value = C.S.so_join or C.S.so_society or SO.NAMES[1] },
					ui.toggle{ id = "so_after_enl", text = "Turn Society Mode on after enlightening", value = C.S.so_after_enl == true } },
				label("so_status", DIM),
				hint("Do It runs a quest's script where there is one, a kill task with its kill spot saved by Lazy Mode, and otherwise takes you to who gives it and talks to them; its walkthrough is then under Quests (Guide Me). Save Kill Spot Here, standing where a kill task's monsters are, lets Do It and Society Mode do it by themselves. Ranks: Adept's test comes due at rank 98, Knight's at 298, Lord's at 598, Master's at 998 (retail's numbers); each hand-in is logged (Show Hand-ins) so they can be checked against Conquest's.")),
			box("Enlightenment",
				label("en_head", ACCENT),
				ui.list{ id = "en_checks", columns = { { title = "Enlightenment asks", grow = 1 }, { title = "You", width = 16 }, { title = "", width = 6 } }, rows = {}, height = 6 },
				label("en_lum", DIM),
				ui.row{ ui.choice{ id = "enl_seer", text = "Your Seer", options = EN.SEERS, value = C.S.enl_seer or EN.SEERS[1] },
					ui.choice{ id = "enl_after", text = "After enlightening", options = EN.AFTER, value = C.S.enl_after or EN.AFTER[1] } },
				ui.row{ C.ui_number{ id = "enl_resume", text = "Then at level (0: don't)", value = tonumber(C.S.enl_resume) or 0, min = 0, max = 300, step = 5 } },
				ui.toggle{ id = "rb_on", text = "At that level, put things back: gear on, skills trained and specialized at the Shrine of Knowledge (1 MMD a gem), then /ls and hunt", value = C.S.rb_on ~= false },
				ui.row{ ui.toggle{ id = "rb_gear", text = "Put this gear on:", value = C.S.rb_gear ~= false },
					ui.choice{ id = "rb_set", text = "", options = RB.set_names(), value = C.S.rb_set or RB.WORN, grow = 1 } },
				ui.row{ ui.input{ id = "rb_set_name", text = "Set name", value = "", width = 20 }, ui.button{ id = "rb_save", text = "Save What I Wear as a Set" },
					ui.button{ id = "rb_drop", text = "Remove Set" } },
				ui.row{ ui.choice{ id = "rb_skills", text = "Skills", options = RB.SKILLS, value = C.S.rb_skills or RB.SKILLS[1] },
					ui.toggle{ id = "rb_home", text = "Then /ls and hunt", value = C.S.rb_home ~= false } },
				ui.row{ ui.input{ id = "rb_train", text = "Train", value = C.S.rb_train or "", grow = 1 } },
				ui.row{ ui.input{ id = "rb_spec", text = "Specialize", value = C.S.rb_spec or "", grow = 1 } },
				ui.row{ ui.label{ id = "rb_status", text = "", color = DIM, grow = 1 }, ui.button{ id = "rb_go", text = "Put Things Back Now" } },
				ui.toggle{ id = "enl_auto", text = "Enlighten automatically at " .. EN.LEVEL .. " when everything is in hand: buy auras, then /enl (or the Font) (can't be undone)", value = C.S.enl_auto == true },
				ui.toggle{ id = "enl_hold", text = "Hold quest turn-ins for after I enlighten (Darshmaul's Finger is kept, then handed in at level 1 for far more XP)", value = C.S.enl_hold == true },
				buttons({ "en_buy", "Buy Missing Auras" }, { "en_go", "Enlighten Now" }, { "en_arrow", "Point the Arrow" }, { "cancel13", "Cancel" }),
				label("en_status", DIM),
				hint("After enlightening: Big Brother notes your gear and skills from level 275. At the level under Then at level, it puts your gear back on, trains and specializes your skills at the Shrine of Knowledge (1 MMD a gem), then /ls and hunts, by itself. " .. "Big Brother picks up each aura's token where it lies by the Seer, hands it over and says Yes to spending the luminance. It buys from the Seer you choose under Your Seer (or the one you already walk with). Choosing a different one (say, after respecing from magic to melee) switches you on the next purchase, and the ranks bought from the old one are lost; without that choice, Big Brother always says No to switching. Enlighten Now types /enl and answers Yes to its cost (luminance and Conquest Coins), as Conquest does it; only when /enl asks nothing does it go to the Font, which needs Access to the Viridian Rise done (ConQUESTS lists it).")),
			box("Dailies",
				ui.row{ ui.label{ id = "daily_status", text = "", color = DIM, grow = 1 },
					ui.choice{ id = "daily_filter", text = "Show", options = { "Everything", "Big Brother does it", "Kill tasks", "Society quests", "Not society quests" }, value = SUP.daily_filter or "Everything" },
					ui.input{ id = "daily_find", text = "Find", value = SUP.daily_find or "", placeholder = "tou, valley", width = 16 },
					ui.button{ id = "daily_read", text = "Read Timers" } },
				ui.list{ id = "dailies", columns = { { title = "Daily", grow = 1 }, { title = "When", width = 13 }, { title = "Who", width = 34 } },
					rows = {}, height = 14 },
				buttons({ "daily_npc", "Go to NPC" }, { "daily_spot", "Go Hunt" }, { "daily_done", "Mark Done" }, { "daily_hide", "Hide" },
					{ "daily_unhide", "Show Hidden" }, { "cancel6", "Cancel" }),
				buttons({ "daily_set_npc", "Save Selected NPC" }, { "daily_set_here", "Save Where I Stand" }, { "daily_set_spot", "Save Kill Spot Here" }, { "daily_set_route", "Save Route" }, { "daily_callout", "Add to Callouts" }, { "daily_where", "Knowledge Base" }),
				ui.row{ ui.button{ id = "lazy", text = "Lazy Mode: Off" }, ui.button{ id = "lazy_all", text = "Do All Ready" }, ui.label{ id = "lazy_status", text = "Talks to the NPC, hunts until the task is done, hands it in.", color = DIM, grow = 1 },
					C.ui_number{ id = "lazy_leash", text = "Stay within (m) of the kill spot", value = C.S.lazy_leash, min = 20, max = 300, step = 10 } },
				ui.input{ id = "lazy_words", text = "Also done when chat says", value = C.S.lazy_words, placeholder = "you have slain 50, enough dragons" },
				ui.row{ ui.toggle{ id = "daily_fight", text = "Fight everything on the way (the selected daily)", value = false },
					ui.label{ id = "daily_fight_note", text = "", color = DIM, grow = 1 } },
				ui.row{ ui.toggle{ id = "daily_crier", text = "Give its reward items to the Town Crier (the selected daily)", value = false },
					ui.label{ id = "daily_crier_note", text = "", color = DIM, grow = 1 } },
				ui.toggle{ id = "daily_xp", text = "At the kill spot, ask the players there to let me into their fellowship (tells them \"xp\") (the selected daily)", value = false },
				SUP.pri_row("dl"),
				ui.row{ ui.input{ id = "daily_name", text = "New daily", value = "", grow = 1 }, ui.button{ id = "daily_add", text = "Add" } }),
			box("Custom loops",
				ui.list{ id = "lp_list", columns = { { title = "On", width = 7 }, { title = "Loop", width = 23 }, { title = "Quests", width = 9 }, { title = "Every", width = 8 }, { title = "Next", grow = 1 } }, rows = {}, height = 4 },
				ui.row{ ui.input{ id = "lp_name", text = "Name", value = "", width = 24 }, ui.input{ id = "lp_hours", text = "Every (hours)", value = "20", width = 8 } },
				require("looppick").nodes(),
				require("looppick").list_node(),
				ui.input{ id = "lp_items", text = "Quests and dailies, in order (; between)", value = "", placeholder = "Tusk: Female Tusker Tusk; Pincer: Harvester Pincer; Aimaru Fort: Darshmaul" },
				ui.list{ id = "lq_list", columns = { { title = "On", width = 5 }, { title = "The selected loop's quests", grow = 1 }, { title = "Its reward items", width = 22 }, { title = "Never given away", width = 26 } }, rows = {}, height = 5 },
				buttons({ "lq_flip", "Quest On/Off" }, { "lq_up", "Move Up" }, { "lq_down", "Move Down" }, { "lq_out", "Take Out" }),
				ui.row{ ui.button{ id = "lq_edit", text = "Edit Selected Quest" }, ui.choice{ id = "lq_crier", text = "Its reward items", options = SUP.LQ, value = SUP.LQ[1] },
					ui.input{ id = "lq_keep", text = "Never give away", value = "", placeholder = "Healing Kit, Ring", grow = 1 } },
				ui.choice{ id = "lp_from", text = "Start at", options = { "The first" }, value = "The first" },
				ui.toggle{ id = "lp_ready", text = "Run when every quest in it is ready (not every so many hours): finishes the fight first (or /mp after 2 minutes), then back to hunting", value = false },
				ui.toggle{ id = "lp_market", text = "Collect every tusk and pincer first, then hand them all in at the Marketplace (Brighteyes and Black Market Behdo, in the back room)", value = true },
				ui.toggle{ id = "lp_crier", text = "Then give the items they reward me with to the Town Crier (never notes, coins, keys or the like)", value = false },
				SUP.pri_row("lp"),
				buttons({ "lp_new", "New Loop" }, { "lp_save", "Save" }, { "lp_add_daily", "Add Selected Daily" }, { "lp_flip", "On/Off" }, { "lp_remove", "Remove" }, { "lp_run", "Run Now" }, { "lp_resume", "Resume" }),
				buttons({ "lp_turnin", "Turn In What I Have" }, { "lp_share", "Share" }),
				ui.label{ id = "lp_status", text = "", color = DIM },
				hint("A loop runs its quests and dailies one after another. Add them from the picker above, or type a quest script's title or a daily's name. For a tusk or pincer, Big Brother takes the Facility Hub's portal and goes straight to where its monsters stand; with the Marketplace switch on, it collects them all first and hands them in together. What can't be done right now is skipped. Turned on, a loop runs every so many hours, even mid-hunt, or when every quest in it is ready, then brings you back and hunts again. The ready-made loops stay off until you turn them on. Stopped partway, the next run carries on where it stopped. Turn In What I Have hands in what you're carrying. Save makes a new loop when the name is new.")),
			box("Callouts",
				ui.row{ ui.toggle{ id = "cl_on", text = "Answer callouts in chat: go at once, then back to where I was (hunting again if I was)", value = CO.cfg().on == true, grow = 1 } },
				ui.toggle{ id = "cl_pause", text = "Answer during a loop or quest too: it's paused, then goes on where it was", value = CO.cfg().pause == true },
				ui.toggle{ id = "cl_leave", text = "Leave my fellowship for a group boss (Uber Bellas) called by someone in another", value = CO.cfg().leave == true },
				C.ui_number{ id = "cl_wait", text = "False alarm: not started this long after getting there, go back (minutes)", value = CO.wait() / 60, min = 1, max = 30, step = 1 },
				C.ui_number{ id = "cl_tries", text = "Group boss: go back in after dying, at most (times; 0: no limit)", value = require("uber").tries(), min = 0, max = 50, step = 1 },
				ui.input{ id = "cl_channels", text = "Channels to listen to", value = CO.cfg().channels or "", placeholder = "General, Allegiance, Fellowship" },
				ui.list{ id = "cl_list", columns = { { title = "On", width = 4 }, { title = "Callout", width = 14 }, { title = "Words", grow = 1 }, { title = "Daily or quest", width = 26 }, { title = "Ready?", width = 34 } }, rows = {}, height = 6 },
				ui.row{ ui.input{ id = "cl_name", text = "Name", value = "", width = 16 }, ui.input{ id = "cl_words", text = "Words (comma between)", value = "", grow = 1, placeholder = "darsh, darshmaul" } },
				ui.input{ id = "cl_steps", text = "Its own steps (optional, ; between)", value = "", placeholder = "go 82.4N 41.4W; loot Head from Forgotten One; give Head > Helsing" },
				buttons({ "cl_save", "Save (Daily: the one selected above)" }, { "cl_flip", "On/Off" }, { "cl_remove", "Remove" }, { "cl_here", "Add Where I Stand" }, { "cl_test", "Run It Now" }, { "cl_undone", "Not Done" }, { "cl_where", "Knowledge Base" }, { "cl_share", "Share" }),
				ui.list{ id = "cl_log", columns = { { title = "Heard and done", grow = 1 } }, rows = {}, height = 5 },
				hint("When a word of a callout is said on a channel you listen to and its daily is ready, Big Brother goes: by the callout's own steps if it has some, else as Lazy Mode does it. Then it takes you back and hunts again if you were hunting. It doesn't answer while dead or busy, or within 10 minutes of the last time. Add to Callouts (on a daily above, or a quest on the Quests tab) makes one. Select a callout to edit it; Save makes a new one when the name is new.")),
			box("ConQUESTS",
				ui.row{ ui.choice{ id = "guide_kind", text = "", options = G.KINDS, value = G.kind },
					ui.toggle{ id = "guide_can", text = "Only what I qualify for", value = G.can } },
				ui.list{ id = "guide", columns = { { title = "What", grow = 1 }, { title = "Needs", width = 14 }, { title = "Pays", width = 28 } }, rows = {}, height = 14 },
				ui.list{ id = "guide_note", columns = { { title = "About it", grow = 1 } }, rows = {}, height = 5 },
				buttons({ "guide_go", "Go There" }, { "guide_lazy", "Do It" }, { "guide_add", "Add to Dailies" }, { "guide_kb", "Knowledge Base" }, { "guide_edit", "Edit Entry" }, { "cancel9", "Cancel" })),
			box("Bank and Characters",
				ui.row{ ui.input{ id = "hd_find", text = "Who has", value = "", placeholder = "mana forge key, legendary, MMD", grow = 1 }, ui.button{ id = "hd_open", text = "Characters' Packs" }, ui.button{ id = "hd_read_now", text = "Read This One Now" } },
				label("hd_words", DIM),
				label("prog_figures", ACCENT),
				ui.row(bank),
				ui.row{ ui.choice{ id = "currency", text = "", options = names, value = currency }, ui.input{ id = "bank_amount", text = "How many", value = "", grow = 1 },
					ui.button{ id = "bank_deposit", text = "Deposit" }, ui.button{ id = "bank_withdraw", text = "Withdraw" } },
				ui.row{ ui.toggle{ id = "bank_auto", text = "Deposit by itself while hunting", value = C.S.bank_auto },
					C.ui_number{ id = "bank_seconds", text = "every (seconds)", value = C.S.bank_seconds, min = 30, max = 900, step = 15 } },
				ui.row{ ui.toggle{ id = "bank_stack", text = "And stack items of the same name (peas, tapers, scarabs...)", value = C.S.bank_stack },
					ui.button{ id = "bank_stack_now", text = "Stack Now" } },
				ui.label{ text = "Character", color = ACCENT }, ui.row(character), ui.row(more),
				ui.label{ text = "What the server said", color = ACCENT }, label("prog_status", DIM),
				ui.list{ id = "prog_lines", columns = { { title = "What", grow = 1 }, { title = "", grow = 1 } }, rows = {}, height = 9 }),
			},
		}
	end },
	{ "settings", "Settings", function() return {
		box("Vitals", ui.row{ ui.button{ id = "vitals_open", text = "Vitals" }, ui.label{ text = "When to heal, re-stam and get mana: RynthAI's Recharge window, from Big Brother (and Tank's own).", color = DIM, grow = 1 } }),
		box("Tank", ui.row{ ui.button{ id = "tank_more2", text = "Every Other Tank Setting" }, ui.label{ text = "Everything Tank's own window has, here in Big Brother.", color = DIM, grow = 1 } }),
		box("Fellowship", C.ui_number{ id = "fellow_delay", text = "Wait before rejoining (seconds)", value = C.S.fellow_delay, min = 10, max = 300, step = 10 }),
		box("Chat", table.unpack(require("extras").chat_nodes())),
		box("Hotkeys", hotkey_rows(),
			hint("Each key runs a Big Brother command, as if you typed it after /bb, even while its windows are closed. Type a different key in its box (Ctrl or Alt with a letter, number or F1 to F24, like Alt+Shift+H or Ctrl+F5); Lil Brother's More and Less buttons, and Alt+Shift+K, switch its size.")),
		box("Extra Settings",
			ui.toggle{ id = "show_welcome", text = "Show the Welcome tab", value = C.S.show_welcome },
			ui.toggle{ id = "lil_drawn", text = "Big Brother's own look for every window and Lil Brother (black and blue, drawn by Big Brother); off for Pyreal's usual windows", value = C.S.lil_drawn ~= false },
			ui.row{ ui.choice{ id = "home_layout2", text = "Home screen layout", options = require("deck").LAYOUTS, value = require("deck").layout() },
				ui.label{ text = "How the Home tab is set out, in Big Brother's own look: the same buttons and figures in each. Home has this choice at its top too.", color = DIM, grow = 1 } },
			ui.row{ ui.choice{ id = "bb_color", text = "Big Brother's colour", options = require("draw").THEME_NAMES, value = C.S.bb_color or "Blue" },
				ui.label{ text = "What's live, selected and outlined in Big Brother's own look (with it off, Pyreal's windows use Pyreal's colours)", color = DIM, grow = 1 } },
			ui.row{ ui.toggle{ id = "telemetry", text = "Keep telemetry: what Big Brother does and how it goes, the last 8 days, in its data folder (nothing said in chat)", value = C.S.telemetry ~= false, grow = 1 },
				ui.button{ id = "telemetry_export", text = "Export Telemetry" } },
			ui.toggle{ id = "long_log", text = "Keep a long log for overnight runs (7 days, on this PC; Collect Logs then adds the last 24 hours)", value = C.S.long_log == true },
			ui.toggle{ id = "toasts", text = "Pop-up messages at the top of the screen (restocks, dailies ready, deaths, Tank reloads)", value = C.S.toasts ~= false },
			ui.toggle{ id = "keep_combat", text = "Stay in combat mode while hunting, looting and travelling (keeps your weapon's defenses up, like melee and missile defense)", value = C.S.keep_combat ~= false },
			ui.toggle{ id = "sift_auto", text = "Scan gear as it's picked up, for the Loot Sifter (armor, clothing, jewelry and weapons; dropped from the list when sold or given away)", value = C.S.sift_auto == true },
			ui.toggle{ id = "gentle", text = "Gentle Mode: smaller steps for slower PCs (on by default; turns itself on after a time budget error)", value = C.gentle_now },
			ui.row{ ui.toggle{ id = "debug", text = "Debug mode: print everything Big Brother and Tank do to chat", value = C.S.debug == true, grow = 1 },
				ui.button{ id = "why_open", text = "Why? (what's in the way)" } },
			hint("Off: Big Brother speaks only to answer you or when something goes wrong. Turn it on (and restart Pyreal) if something misbehaves, to see what happened."),
			ui.row{ ui.button{ id = "bb_reload", text = "Reload Big Brother" },
				ui.toggle{ id = "bb_watchdog", text = "If Pyreal suspends Big Brother or Tank, reload it", value = C.S.bb_watchdog ~= false, grow = 1 } },
			ui.toggle{ id = "hot_out", text = "Step out of acid, magma and poisoned air", value = C.S.hot_out ~= false },
			hint("Pyreal suspends a plugin that runs past its time budget 3 times in a minute. Reload Big Brother types /plugin reload com.cyberchrist.bigbrother; while Big Brother is suspended its buttons can't work, so Tank watches for it and reloads it; and Big Brother does the same for Tank, then sets it back to hunting or monitoring (each at most 3 times in 10 minutes).")),
		box("Stalk Me Mode",
			ui.toggle{ id = "stalk_on", text = "Tell players where I am when they send me the word", value = C.S.stalk_on == true },
			ui.row{ ui.input{ id = "stalk_word", text = "The word", value = C.S.stalk_word or "where", grow = 1 },
				ui.choice{ id = "stalk_who", text = "Who may ask", options = SK.WHO, value = C.S.stalk_who } },
			ui.row{ ui.input{ id = "stalk_names", text = "Also these names", value = C.S.stalk_names or "", placeholder = "Friend One, My Mule", grow = 1 },
				ui.button{ id = "stalk_test", text = "What Would It Say?" }, require("helpers").can() and ui.button{ id = "help_open", text = "Help with Kill Quests" } or nil },
			ui.toggle{ id = "stalk_way", text = "And the way to me from the Marketplace", value = C.S.stalk_way ~= false },
			ui.toggle{ id = "report_on", text = "Answer \"bb report in\" and \"bb report in extended\" with how my session goes", value = C.S.report_on == true },
			hint("A tell from someone allowed is answered, each player at most every 30 seconds, and you're told. Names you list may always ask. /bb report in (extended) shows your own.")),
		box("Missing spells",
			ui.row{ ui.label{ id = "audit_status", text = "", color = ACCENT, grow = 1 }, ui.button{ id = "audit", text = "Audit Spells" }, ui.button{ id = "audit_save", text = "Export to Text" } },
			ui.list{ id = "audit_schools", columns = audit_columns(), rows = {}, height = 5 },
			ui.row{ ui.choice{ id = "audit_school", text = "", options = A.SCHOOL_CHOICES, value = A.school },
				ui.choice{ id = "audit_level", text = "", options = A.LEVEL_CHOICES, value = A.level },
				ui.choice{ id = "audit_target", text = "", options = A.TARGETS, value = A.target },
				ui.choice{ id = "audit_order", text = "Sort by", options = A.ORDERS, value = A.order },
				},
			ui.toggle{ id = "audit_trained", text = "Only schools you've trained", value = A.trained },
			ui.list{ id = "audit_list", columns = { { title = "Level", width = 7 }, { title = "School", width = 10 }, { title = "On", width = 8 }, { title = "Spell", grow = 1 } }, rows = {}, height = 12 },
			label("audit_count", DIM)),
		box("Start over",
			ui.row{ ui.button{ id = "setup_again", text = "Set Up Tank Again" }, ui.button{ id = "reset", text = "Reset Big Brother" } },
			hint("Everything saves by itself. A reset keeps your saved places, spell lists and dailies.")),
		ui.row{ ui.button{ id = "whats_new", text = "What's New" }, ui.button{ id = "contact", text = "Bugs? Contact Me!" },
			ui.label{ text = "Big Brother " .. C.VERSION, color = DIM, grow = 1 } },
		box("Updates",
			ui.row{ ui.choice{ id = "update_every", text = "Check GitHub for a newer Big Brother", options = UP.EVERY_NAMES, value = UP.every_name() },
				ui.button{ id = "update_check2", text = "Check for Updates Now" } },
			label("update_words", DIM),
			ui.toggle{ id = "live_on", text = "Live info: get corrected places, timers, callouts and portals from GitHub without a new version", value = C.S.live_on ~= false,
				tooltip = "Checked when Big Brother looks for a newer version, and with Check for Updates Now. Information only, never code, and it never turns anything on. What you changed yourself always wins: your guide entries, your callouts' words and steps, where you said someone stands." },
			label("live_words", DIM),
			hint("A newer release shows at the top of the Home tab and in the chat, with what to do. Big Brother can't install itself: Pyreal's Plugins screen does (log out to the sign-in screen, Plugins, Refresh, Update by Big Brother and by Tank), or Update Big Brother on your desktop.")),
	} end },
}

-- Builds the window, a page a frame where it may wait, so no entry runs long.
local building = false
local function build()
	local function rest()
		if coroutine.isyieldable() then
			task.sleep(0)
		end
	end
	local tabs, at = { id = "tabs", selected = 1, grow = 1 }, {}
	for _, p in ipairs(PAGES) do
		if p[1] ~= "welcome" or C.S.show_welcome then
			local g0 = p[3]()
			-- Wrapped hints (and Tank's controls) come as a list: flattened in.
			local g = {}
			for _, n in ipairs(g0) do
				if type(n) == "table" and n.list ~= nil then
					for _, m in ipairs(n.list) do
						g[#g + 1] = m
					end
				else
					g[#g + 1] = n
				end
			end
			g.title = p[2]
			table.insert(tabs, ui.group(g))
			at[p[1]] = #tabs
			rest()
		end
	end

	-- The page that was open stays so.
	local open = nil
	if win ~= nil then
		local n = win:get("tabs").selected
		for name, i in pairs(PAGE) do
			if i == n then
				open = name
			end
		end
	end
	tabs.selected = open ~= nil and at[open] or (C.S.tank_set_up and at.home or 1)
	local w = { id = "main", title = require("pack").title(), width = 106, height = 38, resizable = true, minimize = true,
		ui.label{ id = "head", text = "", color = DIM }, ui.tabs(tabs) }
	rest()
	win = C.ui_window(w)
	PAGE = at
	rest()
	SUP.declare_lil()
end

-- Lil Brother: an on-screen panel (a HUD, where Pyreal has them: no frame, dragged where you like with
-- /plugin huds unlock), or a small window elsewhere. Full or compact (C.S.lil_compact); declared again to switch.
function SUP.declare_lil()
	-- Drawn by Big Brother itself where Pyreal allows it (lildraw.lua); this one where it doesn't.
	if LDR.available() and LDR.failed == nil then
		if portable ~= nil and not SUP.lil_drawn then
			pcall(function() portable:close() end)
		end
		portable = nil
		SUP.lil_drawn = true
		LDR.changed()
		return
	end
	if SUP.lil_drawn then
		LDR.close()
	end
	SUP.lil_drawn = false
	local hud = false
	pcall(function() hud = host.has("ui.hud") == true end)
	local compact = C.S.lil_compact == true
	local nodes = {
		compact and ui.row{ ui.label{ id = "p_head", text = "", color = DIM, grow = 1 } }
			or ui.row{ ui.label{ id = "p_head", text = "", color = DIM, grow = 2 }, ui.label{ id = "p_badges", text = "", color = ACCENT, grow = 1 } },
		ui.row{ ui.meter{ id = "p_health", style = "health", value = 0, max = 1, text = "", grow = 1 },
			ui.meter{ id = "p_stamina", style = "stamina", value = 0, max = 1, text = "", grow = 1 },
			ui.meter{ id = "p_mana", style = "mana", value = 0, max = 1, text = "", grow = 1 } },
	}
	if compact then
		nodes[#nodes + 1] = ui.row{ ui.button{ id = "p_hunt", text = "Start Hunt" }, ui.button{ id = "p_monitor", text = "Start Mon" },
			ui.button{ id = "p_cancel", text = "Cancel" }, ui.button{ id = "p_compact", text = "More" } }
	else
		nodes[#nodes + 1] = ui.label{ id = "p_line", text = "" }
		nodes[#nodes + 1] = ui.label{ id = "p_line2", text = "", color = DIM }
		nodes[#nodes + 1] = ui.label{ id = "p_doing", text = "", color = ACCENT }
		nodes[#nodes + 1] = ui.label{ id = "p_arrow", text = "", color = DIM }
		nodes[#nodes + 1] = ui.row{ ui.button{ id = "p_hunt", text = "Start Hunt" }, ui.button{ id = "p_monitor", text = "Start Mon" },
			ui.button{ id = "p_buff", text = "Buff" }, ui.button{ id = "p_restock", text = "Resupply" },
			ui.button{ id = "p_rejoin", text = "LFG" }, ui.button{ id = "p_cancel", text = "Cancel" } }
		nodes[#nodes + 1] = ui.row{ ui.button{ id = "p_dashboard", text = "Big Brother" }, ui.button{ id = "p_next", text = "Next Quest Step" },
			ui.button{ id = "p_compact", text = "Less" } }
	end
	if hud then
		local t = { id = "portable", anchor = "top_right", width = compact and 60 or 96 }
		for _, n in ipairs(nodes) do
			t[#t + 1] = n
		end
		portable = ui.hud(t)
	else
		local t = { id = "portable", title = "Lil Brother", width = compact and 70 or 120, minimize = true }
		for _, n in ipairs(nodes) do
			t[#t + 1] = n
		end
		portable = C.ui_window(t)
	end
	SUP.lil_hud = hud
	-- What was shown in the old one is set again.
	for k in pairs(SUP.shown_ref or {}) do
		if string.sub(k, 1, 2) == "p." then
			SUP.shown_ref[k] = nil
		end
	end
end
function SUP.show_lil()
	if SUP.lil_drawn then
		LDR.show()
	else
		portable:show()
	end
	SUP.lil_open = true
end
function SUP.toggle_lil()
	if SUP.lil_drawn then
		SUP.lil_open = LDR.toggle()
	elseif SUP.lil_open then
		pcall(function() portable:close() end)
		SUP.lil_open = false
	else
		portable:show()
		SUP.lil_open = true
	end
end
function SUP.toggle_compact()
	C.S.lil_compact = not C.S.lil_compact
	C.save()
	local was = SUP.lil_open
	SUP.declare_lil()
	if was and not SUP.lil_drawn then
		portable:show()
	end
end
-- The drawn one: its buttons do what this one's do; closed from its own ✕; and this one again where it can't be drawn.
LDR.on_click = function(id)
	local fn = SUP.clicks[id]
	if fn ~= nil then
		fn()
	end
end
LDR.on_closed = function()
	SUP.lil_open = false
end
LDR.on_failed = function()
	local was = SUP.lil_open
	SUP.declare_lil()
	if was then
		SUP.lil_open = false
		C.say("Lil Brother couldn't be drawn here; press Lil Brother on the Home tab for the usual one.")
	end
end

-- A node's property set when it differs from what was last set (`mark` stands for a table).
local shown = {}
SUP.shown_ref = shown
-- A label is as wide as its text and never wraps, and the window can't be made narrower than its widest
-- label: text set while running (a weapon list, a status line) is cut to TEXT_MOST characters, so the window
-- can always be resized.
local TEXT_MOST = 140
local function clip(v)
	if type(v) ~= "string" or #v <= TEXT_MOST or string.find(v, "\n", 1, true) then
		return v
	end
	local cut = string.sub(v, 1, TEXT_MOST - 4)
	cut = string.match(cut, "^(.*)[%s,;|]") or cut
	return (string.gsub(cut, "[%s,;|]+$", "")) .. " ..."
end
SUP.clip = clip
local function put(w, name, id, key, value, mark)
	if name == "p." then
		LDR.put(id, key, value)
	end
	local full = nil
	if key == "text" then
		local cut = clip(value)
		if cut ~= value then
			full, value = value, cut
		end
	end
	local k = name .. id .. "." .. key
	if mark == nil then
		mark = value
	end
	if shown[k] ~= mark then
		-- A number (C.ui_number) is shown in its typed box.
		if key == "value" and C.NUM[id] ~= nil then
			C.NUM[id].value = tonumber(value)
			if w ~= nil then
				pcall(function() w:get(id .. "_typed").value = C.num_text(value) end)
			end
			shown[k] = mark
			return
		end
		-- (A node the window doesn't have now, as in compact Lil Brother, is left alone.)
		local got, n = false, nil
		if w ~= nil then
			got, n = pcall(w.get, w, id)
		end
		if not got or n == nil then
			return
		end
		-- (A handle to a node no longer in the window errors when set: left alone too.)
		if not pcall(function() n[key] = value end) then
			return
		end
		shown[k] = mark
		-- (What was cut is still there, in the line's tooltip.)
		if full ~= nil then
			pcall(function() n.tooltip = full end)
		end
		-- Each change goes to Pyreal: a pause before the time budget runs out (where a pause can be taken).
		C.breathe(5)
	end
end
local function set(id, key, value, mark)
	put(win, "main.", id, key, value, mark)
end
-- Rows set when any of their text differs.
local function set_rows(id, rows)
	local marks = {}
	for i, r in ipairs(rows) do
		C.breathe(1)
		local cells = {}
		for j, c in ipairs(r) do
			cells[j] = type(c) == "table" and (c.text .. (c.color or "")) or tostring(c)
		end
		marks[i] = table.concat(cells, "\t")
	end
	set(id, "rows", rows, table.concat(marks, "\n"))
end

local function pct(v)
	return v and v.max and v.max > 0 and v.current and string.format("%d%%", math.floor(v.current * 100 / v.max)) or "?"
end

-- The line at the window's top, and its colour.
local function headline()
	local t = C.tank
	local text = T.status() .. (C.job and ("     Busy with " .. C.job) or "")
	if not t.here then
		return text, BAD
	elseif C.job ~= nil or t.running and t.paused or t.mode == "buffing" then
		return text, WARN
	end
	return text, t.mode == "hunting" and GOOD or t.mode == "monitoring" and ACCENT or DIM
end

-- The loot profile Tank is using, without its folder or ending.
local function loot_name()
	local v = T.known and T.values.LootProfile or nil
	if v == nil or v == "" then
		return T.known and "none" or "?"
	end
	v = string.match(tostring(v), "([^/\\]+)$") or tostring(v)
	return (string.gsub(v, "%.utl$", ""))
end
-- A short line of what BigBrother itself is busy with, the Home tab's "What BigBrother is doing" in brief.
local function doing()
	local busy = {}
	local function add(label, s)
		if s ~= nil and s ~= "" and s ~= "Ready" and s ~= "Off" then
			busy[#busy + 1] = label .. s
		end
	end
	add("Restock: ", (string.gsub(R.status or "", "^Restock: ", "")))
	add("Bank: ", R.bank_status)
	add("Buffing: ", B.status)
	if Z.on then
		add("Lazy: ", Z.status)
	end
	local f = F.status or ""
	if f ~= "Ready" and f ~= "" then
		busy[#busy + 1] = string.find(f, "^In ") and f or ("Fellow: " .. f)
	end
	local s = #busy > 0 and table.concat(busy, "  |  ") or "Big Brother: nothing to do"
	return #s > 90 and (string.sub(s, 1, 87) .. "...") or s
end
local counts_at = 0
local stock = ""
-- Lil Brother: the HUD. Vitals as bars; then levelling and the hunt; then loot, pack, supplies and the next
-- daily; then what Big Brother is busy with right now. Warnings in red.
SUP.kills0, SUP.kills_at = nil, nil
local function lil(t, x)
	for _, v in ipairs(VITALS) do
		local n = game.player[v[1]]
		if n ~= nil and (n.max or 0) > 0 then
			put(portable, "p.", "p_" .. v[1], "max", n.max)
			put(portable, "p.", "p_" .. v[1], "value", math.min(n.current or 0, n.max))
			put(portable, "p.", "p_" .. v[1], "text", string.format("%s %d%%", v[2], math.floor((n.current or 0) * 100 / n.max)))
		end
	end
	-- Kills an hour, from when Big Brother first saw Tank's count.
	local kills = t.kills or 0
	if SUP.kills0 == nil or kills < SUP.kills0 then
		SUP.kills0, SUP.kills_at = kills, os.clock()
	end
	local hours = (os.clock() - SUP.kills_at) / 3600
	local per = hours > 0.05 and string.format(" (%d/h)", math.floor((kills - SUP.kills0) / hours)) or ""
	put(portable, "p.", "p_line", "text", string.format("Level %s, next in %s   |   XP/h %s   |   Session %s   |   Kills %d%s   |   Deaths %d",
		tostring(x.level or game.player.level or "?"), P.time(x.seconds), P.short(x.rate), P.short(x.earned), kills, per, t.deaths or 0))
	-- Loot, pack, supplies, the next daily.
	local free = game.inventory.free_slots
	local parts = { "Loot " .. loot_name() }
	parts[#parts + 1] = free and ("Pack " .. free .. " free") or nil
	local low = {}
	for _, n in ipairs(R.needed()) do
		low[#low + 1] = n.name
	end
	local list = Q.list()
	local ready, all = Q.count(list)
	local next_e = nil
	for _, e in ipairs(list) do
		if e.left ~= nil and e.left > 0 and (next_e == nil or e.left < next_e.left) then
			next_e = e
		end
	end
	if all > 0 then
		parts[#parts + 1] = string.format("Dailies %d ready", ready) .. (next_e and string.format(", next %s %s", next_e.name, string.lower(next_e.status)) or "")
	end
	local warn = {}
	if #low > 0 then
		warn[#warn + 1] = "LOW: " .. table.concat(low, ", ")
	end
	if t.loot_off then
		warn[#warn + 1] = "PACK FULL: LOOTING OFF"
	elseif free ~= nil and free <= 3 then
		warn[#warn + 1] = "PACK NEARLY FULL"
	end
	local line2 = table.concat(parts, "   |   ") .. (#warn > 0 and ("   |   " .. table.concat(warn, "   ")) or "")
	put(portable, "p.", "p_line2", "text", #line2 > 170 and (string.sub(line2, 1, 167) .. "...") or line2)
	put(portable, "p.", "p_line2", "color", #warn > 0 and BAD or DIM)
	-- Right now: only what is going on.
	local now = {}
	if C.job ~= nil then
		now[#now + 1] = "Busy: " .. tostring(C.job) .. (R.status and string.find(R.status, "^Restock: ") and C.job == "resupplying" and (" (" .. string.gsub(R.status, "^Restock: ", "") .. ")") or "")
	end
	if Z.on then
		now[#now + 1] = "Lazy: " .. tostring(Z.status)
	end
	if t.following ~= nil then
		now[#now + 1] = "Following " .. tostring(t.following)
	end
	local fs = game.player.fellowship
	if fs ~= nil then
		now[#now + 1] = string.format("Fellowship %s (%d)", tostring(fs.name), #(fs.members or {}))
	end
	if #(B.queue or {}) > 0 then
		now[#now + 1] = "Buffing: " .. tostring(B.status)
	end
	put(portable, "p.", "p_doing", "text", #now > 0 and table.concat(now, "   |   ") or "Big Brother: nothing else going on")
	-- Where the arrow points, and how far.
	local arrow = ""
	if MK.target ~= nil then
		local n1, e1 = V.coords(MK.target.place)
		local here = game.player.position
		local n2, e2 = here and V.coords(here)
		local far = (n1 and e1 and n2 and e2) and string.format(", %.0f m", math.sqrt((n1 - n2) ^ 2 + (e1 - e2) ^ 2) * 240) or ""
		arrow = "Arrow: " .. string.sub(tostring(MK.target.label), 1, 80) .. far
	end
	put(portable, "p.", "p_arrow", "text", arrow)
	-- Badges: the modes that change how it plays.
	local badges = {}
	if C.S.bb_mode then
		local GDm = require("guardian")
		badges[#badges + 1] = GDm.level > 0 and ("BB Mode: safer x" .. GDm.level) or "BB Mode on"
	end
	if C.S.big_brain then
		badges[#badges + 1] = "Big Brain"
	end
	if T.values.BBSlap then
		badges[#badges + 1] = "Slap"
	end
	if C.S.debug then
		badges[#badges + 1] = "Debug"
	end
	put(portable, "p.", "p_badges", "text", table.concat(badges, "  |  "))
end
-- The Hunt and Monitor buttons, wherever they are.
function SUP.labels()
	for _, id in ipairs({ "hunt_toggle", "hunt_toggle2" }) do
		set(id, "text", T.hunt_label())
	end
	for _, id in ipairs({ "monitor_toggle", "monitor_toggle2" }) do
		set(id, "text", T.monitor_label())
	end
	for _, id in ipairs({ "anchor_here", "anchor_here2" }) do
		set(id, "text", AN.spot ~= nil and "Drop Anchor" or "Anchor Here")
	end
	put(portable, "p.", "p_hunt", "text", T.hunt_label(true))
	put(portable, "p.", "p_monitor", "text", T.monitor_label(true))
end
-- Anchor Here / Drop Anchor (Hunt tab, by Stop Hunting; Nav tab, Hunting route).
function SUP.click_anchor()
	if AN.toggle() then
		C.say("Hunting: anchored here. Hunting where you stand, you're walked back here after fights and looting carry you more than %d m off. Drop Anchor lets it go.", tonumber(C.S.anchor_leash) or 30)
	else
		C.say("Hunting: anchor dropped. You hunt on from wherever fights and looting take you.")
	end
	SUP.labels()
end
local function refresh_home()
	local t, x = C.tank, P.xp
	local text, color = headline()
	for _, w in ipairs({ { win, "main.", "head" }, { portable, "p.", "p_head" } }) do
		put(w[1], w[2], w[3], "text", text)
		put(w[1], w[2], w[3], "color", color)
	end
	for _, v in ipairs(VITALS) do
		local n = game.player[v[1]]
		if n ~= nil and (n.max or 0) > 0 then
			set("m_" .. v[1], "max", n.max)
			set("m_" .. v[1], "value", math.min(n.current or 0, n.max))
			set("m_" .. v[1], "text", string.format("%s %d/%d", v[2], n.current or 0, n.max))
		end
	end
	local m = T.values
	set("home_marks", "text", T.known and string.format("Heals below: health %.0f%%   stamina %.0f%%   mana %.0f%%", m["Recharge-Norm-HitP"] or 0,
		m["Recharge-Norm-Stam"] or 0, m["Recharge-Norm-Mana"] or 0) or "Waiting for Tank")
	set("home_stock", "text", stock)
	local xp = x.rate and string.format("Level %s     %s XP an hour     next level in %s", tostring(x.level), P.short(x.rate),
		(tonumber(x.level) or 0) >= 275 and x.seconds == nil and "?" or P.time(x.seconds)) or "Waiting for experience"
	set("home_xp", "text", xp)
	set("xp_line", "text", xp)
	local tally = string.format("Kills %d     Corpses %d     Kept %d     Deaths %d", t.kills or 0, t.looted or 0, t.kept or 0, t.deaths or 0)
	set("home_run", "text", tally)
	set("hunt_tally", "text", tally)
	do
		local v = require("deck").v
		v.head, v.color, v.loot = text, require("draw").color(color), loot_name()
	end
	set("hunt_status", "text", text)
	set("hunt_why", "text", t.why_not and ("Not fighting: " .. t.why_not) or "")
	set("follow_now", "text", t.following == nil and "" or t.mode == "monitoring" and "Following and healing, not fighting. Press Follow and Hunt to fight."
		or t.mode == "hunting" and (t.why_not and ("Hunting. " .. t.why_not) or "Following and hunting") or "")
	set("hunt_status", "color", color)
	do
		local R = require("rynth")
		set("engine_note", "text", R.on() and "RynthAI hunts, loots, buffs and heals; Big Brother sets it up from these tabs (its own window is there if you want it)."
			or C.S.engine == R.RYNTH and "RynthAI isn't available here (the server doesn't allow its fighting), so Tank hunts."
			or "Tank hunts, loots, buffs and heals, as Big Brother sets it up.")
	end
	SUP.labels()
	if portable ~= nil or SUP.lil_drawn then
		lil(t, x)
	end
end

-- RynthAI chosen as the hunting engine: what to set in RynthAI once (24 Dec: Pyreal 0.5.7 logged in with RynthAI
-- paused, Lazy Mode walked up to Sir Bellas and nothing fought or healed; no plugin may press RynthAI's Start).
function SUP.show_rynth_note()
	local w = C.ui_window{ id = "rynth_note", title = "RynthAI as your hunting engine", width = 92, height = 11,
		ui.label{ text = "For RynthAI to hunt for Big Brother from the moment you log in, set one thing in RynthAI, once:", color = ACCENT },
		ui.label{ text = "1.  Open RynthSuite's Settings window and go to its General tab." },
		ui.label{ text = "2.  Under Starting Up, turn on Start Macro On Login." },
		ui.label{ text = "Why: Pyreal 0.5.7 can log you in with RynthAI paused (\"Automation is paused at login\"),", color = DIM },
		ui.label{ text = "and no plugin may press RynthAI's Start. (After a stop of its own, it's paused even with that on.)", color = DIM },
		ui.label{ text = "Whenever it's paused at login, Tank hunts, heals and buffs for Big Brother instead, by itself.", color = DIM },
		ui.label{ text = "Press Start on RynthAI's panel any time and Big Brother goes back to RynthAI.", color = DIM },
		ui.row{ ui.button{ id = "rn_ok", text = "Got It" }, ui.button{ id = "rn_tank", text = "Keep Tank Instead" } } }
	SUP.rynth_note = w
	w:show()
end

-- DAFUQ: the death shown (1 = the newest).
SUP.dq_i, SUP.dq_shown = 1, nil
function SUP.show_dafuq()
	local all = DQ.deaths()
	if #all == 0 then
		return
	end
	SUP.dq_i = math.max(1, math.min(#all, SUP.dq_i))
	local d = all[SUP.dq_i]
	-- (The suggestion follows your settings as you change them: a few dozen numbers a death, cheap.)
	local tip = DQ.advice()
	set("dafuq_tip", "text", tip and ("Suggestion: " .. tip.text) or "")
	local key = tostring(#all) .. d.when .. SUP.dq_i
	if key == SUP.dq_shown and not DQ.changed then
		return
	end
	SUP.dq_shown, DQ.changed = key, false
	local rows = { { "", { text = DQ.body_words(d), color = ACCENT } } }
	for _, l in ipairs(d.summary or {}) do
		rows[#rows + 1] = { { text = "", color = ACCENT }, { text = l, color = ACCENT } }
	end
	for _, l in ipairs(d.lines or {}) do
		local you = string.sub(l[2], 1, 6) == "-- you"
		rows[#rows + 1] = { l[1], you and { text = l[2], color = DIM } or l[2] }
	end
	set_rows("dafuq_list", rows)
	set("dafuq_which", "text", string.format("Death %d of %d: %s", SUP.dq_i, #all, d.when))
end

-- The body of the death shown in DAFUQ.
local function picked_body()
	local d = DQ.deaths()[SUP.dq_i]
	local b = d and d.body
	if b == nil then
		C.say(d and "Big Brother doesn't know where this death's body is." or "No deaths kept yet.")
		return nil
	end
	return b, "Your body (" .. d.when .. ")"
end

-- Mules on the Loot tab.
SUP.mule_i = nil
local mule_counted = -100
function SUP.show_mules()
	if MU.changed or os.clock() - mule_counted > 5 then
		MU.changed, mule_counted = false, os.clock()
		local rows = {}
		for _, m in ipairs(MU.list()) do
			local where = "not seen yet: looked for in the Marketplace, where /mp lands"
			if m.at ~= nil then
				local okw, w = pcall(function() return require("stalk").where(m.at) end)
				where = okw and tostring(w) or "known"
			end
			rows[#rows + 1] = { m.name, MU.takes_words(m), where }
		end
		if #rows == 0 then
			rows[1] = { "", "", { text = "No mules yet: type a name and press Add, or select your mule and press Add Selected.", color = DIM } }
		end
		set_rows("mules", rows)
		-- The mule picked stays picked when the list is written again (where each was seen changes).
		local m = MU.list()[SUP.mule_i or 0]
		if m ~= nil then
			set("mules", "selected", SUP.mule_i)
		end
		set("mule_picked", "text", m and string.format("Picked: %s, which takes %s. Changes are saved as you tick.", m.name, MU.takes_words(m)) or "Click a mule in the list to pick it, then tick what it takes.")
		for i, k in ipairs(MU.KIND_NAMES) do
			set("mule_k" .. i, "value", m ~= nil and MU.takes(m, k) or false)
		end
		local keep, junk, mine = MU.marked()
		set("mule_marks", "text", string.format("Marked: %d Keep, %d Junk, %d Mine", keep, junk, mine))
	end
	set("mule_status", "text", MU.status)
end

local lines_shown = nil
local function refresh()
	pcall(SUP.show_dafuq)
	pcall(SUP.show_mules)
	local dead_why, up_words = require("death").stopped_words(), UP.words()
	set("home_update", "text", dead_why .. ((dead_why ~= "" and up_words ~= "") and " " or "") .. up_words)
	set("update_words", "text", UP.last_words())
	set("live_words", "text", require("live").words() .. (require("pack").words() ~= nil and " Your pack: " .. require("pack").words() or ""))
	set("home_restock", "text", "Restock: " .. R.status)
	set("home_bank", "text", "Bank: " .. R.bank_status)
	set("home_fellow", "text", "Fellowship: " .. F.status)
	set("home_buffs", "text", "Buffing others: " .. B.status)
	local waiting = (C.job == nil or C.job ~= "resupplying") and R.waiting() or nil
	set("restock_status", "text", waiting ~= nil and ("Waiting: " .. waiting) or R.status)
	set("fellow_status", "text", F.status)
	set("buff_status", "text", B.status)
	set("prog_status", "text", P.status)
	if F.changed then
		F.changed = false
		win:get("fellow_lines").rows = #F.lines > 0 and F.lines or { { F.lines_at and "Nothing yet..." or "Press List Groups to see the open fellowships." } }
	end
	set("lazy", "text", Z.on and "Lazy Mode: On" or "Lazy Mode: Off")
	set("lazy_all", "text", Z.all_on and "Do All Ready: On" or "Do All Ready")
	set("lazy_status", "text", (Z.all_on and Z.all_status and ("Do All Ready, " .. Z.all_status .. (Z.on and (": " .. Z.status) or ""))) or (Z.on and Z.status)
		or "Talks to the NPC, hunts until the task is done, hands it in. Do All Ready does every ready one it can by itself.")
	do
		local ce = Q.chosen ~= nil and Q.find(Q.chosen) or nil
		local v = ce ~= nil and Z.fight_for(ce) or nil
		set("daily_fight", "value", ce ~= nil and (v == true or (v == nil and C.S.qs_fight_all == true)))
		set("daily_fight_note", "text", ce == nil and "Select a daily to choose for it." or v == nil
			and ("For " .. ce.name .. ": as Quests' setting (" .. (C.S.qs_fight_all == true and "on" or "off") .. ") until you choose.")
			or ("For " .. ce.name .. ": " .. (v and "fights what comes at it on the way." or "runs past, fighting only when hurt.")))
		set("daily_xp", "value", ce ~= nil and Z.xp_for(ce))
		local cf = nil
		if ce ~= nil then
			cf = require("crier").own(ce.name)
		end
		set("daily_crier", "value", ce ~= nil and require("crier").wanted(ce.name))
		set("daily_crier_note", "text", ce == nil and "Select a daily to choose for it." or cf == nil and "As the Quests tab's setting until you choose." or "")
	end
	if LP.changed or (SUP.lp_at or 0) + 10 < os.clock() then
		LP.changed = false
		SUP.lp_at = os.clock()
		local rows = {}
		for _, lp in ipairs(LP.cfg().list) do
			local at = LP.next_at(lp)
			rows[#rows + 1] = { lp.paused and "Paused" or lp.on and "On" or "Off", lp.name or "", LP.count_on(lp) < #(lp.items or {}) and string.format("%d of %d", LP.count_on(lp), #lp.items) or tostring(#(lp.items or {})), lp.when == "ready" and "ready" or (tostring(lp.hours or 20) .. " h"),
				LP.running == lp.name and "running" or (lp.at ~= nil and tonumber(lp.at) and tonumber(lp.at) > 1) and string.format("stopped at %d of %d", lp.at, #(lp.items or {})) or lp.when == "ready" and (lp.on and (LP.ready_note[lp.name] or "checks once a minute") or "") or at == nil and (lp.last and ("last " .. os.date("%m/%d %H:%M", lp.last)) or "")
					or at <= os.time() and "due" or os.date("%m/%d %H:%M", at) }
		end
		set_rows("lp_list", #rows > 0 and rows or { { "", "No loops yet", "", "", "" } })
		-- Start at: where the selected loop left off, kept up to date as it runs.
		local picked = LP.cfg().list[SUP.lp_pick or 0]
		if picked ~= nil then
			local opts = LP.start_options(picked)
			set("lp_from", "options", opts, table.concat(opts, "\n"))
			if SUP.lp_from == nil then
				set("lp_from", "value", opts[1])
			end
		end
		do
			local CR, qrows = require("crier"), {}
			for i, n in ipairs(picked ~= nil and picked.items or {}) do
				C.breathe(1)
				local k = CR.key(n)
				local own, keep = CR.own(k), CR.keep_of(k)
				local off = LP.is_off(picked, n)
				qrows[i] = { { text = off and "Off" or "On", color = off and DIM or GOOD }, { text = n, color = off and DIM or nil }, own == nil and (CR.loop_wanted(picked) and "Given (the loop)" or "Kept (the loop)") or own and "Given" or "Kept", keep }
			end
			set_rows("lq_list", #qrows > 0 and qrows or { { "", "Select a loop above.", "", "" } })
			local k = SUP.lq_name()
			local own = nil
			if k ~= nil then
				own = CR.own(k)
			end
			set("lq_crier", "value", SUP.LQ[own == nil and 1 or own and 3 or 2])
			if k ~= SUP.lq_shown then
				SUP.lq_shown = k
				set("lq_keep", "value", k ~= nil and CR.keep_of(k) or "")
			end
		end
		set("lp_run", "text", LP.running ~= nil and "Stop Loop" or "Run Now")
		local sel = LP.cfg().list[SUP.lp_pick or 0]
		local where = sel and LP.where(sel) or nil
		local undone = sel and LP.not_done(sel) or nil
		set("lp_status", "text", LP.running ~= nil and ("Running " .. LP.running .. (LP.status and (": " .. LP.status) or ""))
			or where or undone or "")
		set("lp_resume", "text", LP.running ~= nil and "Pause" or "Resume")
		set("lp_resume", "enabled", LP.running ~= nil or where ~= nil or (sel ~= nil and sel.paused == true))
	end
	if CO.changed or (SUP.cl_at or -100) + 30 < os.clock() then
		CO.changed, SUP.cl_at = false, os.clock()
		local rows = {}
		for _, r in ipairs(CO.cfg().rules) do
			C.breathe(1)
			local state, ready = CO.state(r)
			rows[#rows + 1] = { r.on ~= false and "On" or "Off", r.name or "", r.words or "", CO.what(r), { text = state, color = ready and GOOD or DIM } }
		end
		set_rows("cl_list", #rows > 0 and rows or { { "", "No callouts yet", "", "", "" } })
		local lines = {}
		for _, l in ipairs(CO.log) do
			lines[#lines + 1] = { l }
		end
		set_rows("cl_log", #lines > 0 and lines or { { CO.cfg().on and "Listening." or "Off: tick Answer callouts in chat to listen." } })
	end
	set("death_status", "text", D.status ~= "" and D.status or C.S.body ~= nil and "Your last body's place is known" or "Recover Body asks the game where you last died")
	local function at(p)
		if p == nil then
			return "not known yet"
		end
		local n, e = V.coords(p)
		return n and string.format("%.1f%s %.1f%s", math.abs(n), n < 0 and "S" or "N", math.abs(e), e < 0 and "W" or "E") or "indoors"
	end
	set("bbm_fallback", "text", "Fallback spot: " .. at(C.S.bb_fallback))
	set("death_needs", "text", require("recallhelp").needs(C.S.death) or "")
	set("ls_where", "text", "You come back to life at: " .. at(C.S.respawn) .. ".   Lifestone Recall spell: " .. at(C.S.ls_tie) .. ".")
	set("way_set", "text", V.waypoint and ("Your waypoint: " .. V.waypoint.words) or "No waypoint set yet")
	set("way_told", "text", V.told and string.format("Last told to you: %s (%s)", V.told.words, V.told.who) or "No coordinates told to you yet")
	local fig = {}
	for _, f in ipairs(P.FIGURES) do
		if P.values[f] ~= nil then
			table.insert(fig, f .. " " .. P.values[f])
		end
	end
	set("prog_figures", "text", #fig > 0 and table.concat(fig, "     ") or "Press Balance to see what you have banked")
	-- Enlightenment: what the Font asks, against you.
	if AU.ready then
		local rows = {}
		for _, r in ipairs(EN.checks()) do
			rows[#rows + 1] = { r[1], r[2], r[3] and { text = "Yes", color = GOOD } or { text = "No", color = WARN } }
		end
		set_rows("en_checks", rows)
		local seer, why = EN.seer()
		local need = 0
		for _, m in ipairs(EN.missing(seer)) do
			need = need + m.left
		end
		local held = EN.luminance()
		local switching = (seer ~= nil and EN.walking ~= nil and EN.walking ~= seer) and string.format(" Switching from %s: those ranks will be lost.", EN.walking) or ""
		set("en_lum", "text", string.format("Seer: %s.%s  Auras left cost %s; you hold %s luminance.", seer or ("not known (" .. tostring(why) .. ")"), switching,
			EN.millions(need), held and EN.millions(held) or "?"))
	else
		EN.load()
	end
	set("en_head", "text", EN.head())
	set("so_head", "text", SO.next_words())
	set("so_next_words", "text", SO.path_words())
	do
		local rows, now = SO.path()
		local out = {}
		for i, r in ipairs(rows) do
			out[#out + 1] = { (i == now and "> " or (r.done and "+ " or "  ")) .. r.step, i == now and ("NOW: " .. r.status) or r.status }
		end
		set_rows("so_path", out)
	end
	set("so_status", "text", SO.status)
	set("so_mode", "value", SO.on)
	do
		local rows, at = {}, nil
		local society_shown = PAGE.conquest ~= nil and win:get("tabs").selected == PAGE.conquest and (SUP.cq_tab or 1) == 1
		if not RQ.ready and society_shown and os.clock() - (SUP.rq_kick or -100) > 5 then
			-- The quest list loads in the background; this page starts it, rather than waiting for another to.
			SUP.rq_kick = os.clock()
			C.spawn("retail", RQ.load)
		end
		SUP.so_shown = SO.my_quests()
		if not RQ.ready then
			rows[1] = { { text = "Loading the quest list...", color = DIM }, "", "", "", "" }
		end
		for i, it in ipairs(SUP.so_shown) do
			if SUP.so_pick ~= nil and it.q.title == SUP.so_pick then
				at = i
			end
			local spot = it.entry ~= nil and it.entry.spot ~= nil and it.kind == "Kill"
			rows[#rows + 1] = { { text = it.q.title .. (spot and "  [spot]" or ""), color = it.ready and GOOD or DIM }, it.kind,
				SO.RANKS[it.tier].title, it.ribbons, it.status }
		end
		set_rows("so_quests", rows)
		if at ~= nil then
			set("so_quests", "selected", at)
		end
		local it = at and SUP.so_shown[at] or nil
		local about = SO.about(it)
		set_rows("so_about", { { about } })
	end
	set("en_status", "text", EN.status)
	set("rb_status", "text", RB.running and RB.status or RB.summary())
	local mark = tostring(P.lines) .. #P.lines
	if mark ~= lines_shown then
		lines_shown = mark
		win:get("prog_lines").rows = P.lines
	end
	require("bbui").CHARTS.xp_chart = P.view
	set("xp_words", "text", P.graph_words())
	if #P.history >= 2 or #P.track == 0 then
		set("xp_chart", "series", { { values = #P.history >= 2 and P.history or { 0, 0 }, color = GOOD, label = "Million XP an hour, the last hour" } },
			tostring(P.history) .. #P.track .. "/" .. tostring(P.history[#P.history]) .. "/" .. tostring(P.history[1]) .. tostring(C.S.xp_span))
	end
end

-- The fellowship's page.
local roster = {}
local function marks_of(name)
	local own = name ~= nil and C.S.member_marks[name] or nil
	local out = {}
	for _, v in ipairs(VITALS) do
		out[v[1]] = own ~= nil and own[v[1]] or T.values[T.HELP[v[1]]] or 0
	end
	return out, own ~= nil
end
-- The Allegiance box: monarch, patron and vassals (and a vassal's own, where the game's window opened them).
local function big(n)
	n = tonumber(n)
	if n == nil then
		return "-"
	elseif n >= 1e9 then
		return string.format("%.1fB", n / 1e9)
	elseif n >= 1e6 then
		return string.format("%.1fM", n / 1e6)
	elseif n >= 1e3 then
		return string.format("%.0fK", n / 1e3)
	end
	return tostring(n)
end
local function refresh_allegiance()
	local ok, al = pcall(function() return game.player.allegiance end)
	al = ok and type(al) == "table" and al or nil
	if al == nil then
		set("alg_head", "text", "Not in an allegiance.")
		set_rows("alg_list", {})
		return
	end
	set("alg_head", "text", string.format("%s: %s members, %s following you, your rank %s.", tostring(al.name or "Allegiance"),
		tostring(al.members or "?"), tostring(al.followers or 0), tostring(al.rank or "?")))
	local rows = {}
	local function add(p, who, depth)
		if type(p) ~= "table" or p.name == nil then
			return
		end
		rows[#rows + 1] = { { text = string.rep("  ", depth or 0) .. tostring(p.name), color = p.online == false and DIM or nil }, who,
			p.level and tostring(p.level) or "-", p.rank and tostring(p.rank) or "-", p.loyalty and tostring(p.loyalty) or "-",
			p.leadership and tostring(p.leadership) or "-", big(p.passed_up) }
		for _, v in ipairs(type(p.vassals) == "table" and p.vassals or {}) do
			C.breathe(1)
			add(v, "sub-vassal", (depth or 0) + 1)
		end
	end
	if type(al.monarch) == "table" and (type(al.patron) ~= "table" or al.monarch.id ~= al.patron.id) then
		add({ name = al.monarch.name, online = al.monarch.online, level = al.monarch.level, rank = al.monarch.rank,
			loyalty = al.monarch.loyalty, leadership = al.monarch.leadership, passed_up = al.monarch.passed_up }, "monarch")
	end
	if type(al.patron) == "table" then
		add({ name = al.patron.name, online = al.patron.online, level = al.patron.level, rank = al.patron.rank,
			loyalty = al.patron.loyalty, leadership = al.patron.leadership, passed_up = al.patron.passed_up }, "patron")
	end
	for _, v in ipairs(type(al.vassals) == "table" and al.vassals or {}) do
		add(v, "vassal", 0)
	end
	set_rows("alg_list", rows)
end

local function refresh_fellow()
	local f = game.player.fellowship
	local rows = {}
	roster = {}
	local at = nil
	for _, m in ipairs(f and f.members or {}) do
		if m.id ~= game.player.id then
			table.insert(roster, m.name)
			if m.name == member then
				at = #roster
			end
			local o = game.world:get(m.id)
			local d = o and o:distance()
			table.insert(rows, { { text = m.name .. (C.S.member_marks[m.name] and " *" or ""), color = d == nil and DIM or nil }, pct(m.health), pct(m.stamina),
				pct(m.mana), d and string.format("%.0f m", d) or "-" })
		end
	end
	set_rows("members", rows)
	if at ~= nil then
		set("members", "selected", at)
	end
	set("follow_who", "text", member and ("Follow " .. member) or "Click a member above, or a player in the game")
	local marks, own = marks_of(member)
	set("mark_who", "text", member == nil and "Thresholds for everyone" or "Thresholds for " .. member .. (own and "" or " (same as everyone)"))
	for _, v in ipairs(VITALS) do
		set("mark_" .. v[1], "value", math.floor(marks[v[1]]))
	end
end

-- The picked quest of the picked loop moved by `by`, or taken out (0). Saved at once.
function SUP.lq_move(by)
	local lp = LP.cfg().list[SUP.lp_pick or 0]
	local i = SUP.lq_pick
	if lp == nil or i == nil or lp.items == nil or lp.items[i] == nil then
		C.say("Loops: click a loop, then one of its quests.")
		return
	elseif LP.running == lp.name then
		C.say("Loops: %s is running. Stop it first.", lp.name)
		return
	end
	if by == 0 then
		if #lp.items == 1 then
			C.say("Loops: that's its last one. Remove the loop instead.")
			return
		end
		table.remove(lp.items, i)
		LP.tidy_off(lp)
		SUP.lq_pick = nil
	else
		local j = i + by
		if lp.items[j] == nil then
			return
		end
		lp.items[i], lp.items[j] = lp.items[j], lp.items[i]
		SUP.lq_pick = j
	end
	-- (Where it left off was counted by the old order.)
	LP.reindex(lp)
	typed.lp_items = table.concat(lp.items, "; ")
	set("lp_items", "value", typed.lp_items)
	set("lq_list", "selected", SUP.lq_pick or 0)
	C.save()
	LP.changed = true
end
local function refresh_dailies()
	local rows, at = {}, nil
	Q.shown = {}
	local all = Q.list()
	local list = {}
	local filter = SUP.daily_filter or "Everything"
	for _, e in ipairs(all) do
		local soc = SO.is_society(string.match(e.key or "", "^own:(.*)$") or e.name or "")
		local fits = filter == "Everything" or filter == "Society quests" and soc or filter == "Not society quests" and not soc
			or filter == "Kill tasks" and string.find(string.lower(e.name), "kill task", 1, true) ~= nil or filter == "Big Brother does it" and Z.alone(e)
		for w in string.gmatch(string.lower(SUP.daily_find or ""), "%S+") do
			fits = fits and string.find(string.lower(e.name .. " " .. (e.who or "")), w, 1, true) ~= nil
		end
		if fits then
			list[#list + 1] = e
		end
	end
	for i, e in ipairs(list) do
		C.breathe(1)
		Q.shown[i] = e.key
		if e.key == Q.chosen then
			at = i
		end
		local have = (e.npc and "N" or "") .. (e.spot and "S" or "") .. (e.route and "R" or "")
		rows[i] = { { text = e.name, color = e.status == "READY" and GOOD or not e.ready and DIM or nil }, e.status,
			(e.who ~= "" and e.who or "-") .. (have ~= "" and ("  [" .. have .. "]") or "") }
	end
	set_rows("dailies", rows)
	-- A daily that has just become ready pops up (not at login, when they all would).
	local now_ready = {}
	-- (Of them all, not just those shown: changing what is shown makes nothing ready.)
	for _, e in ipairs(all) do
		if e.status == "READY" then
			now_ready[e.key] = true
			if SUP.ready_seen ~= nil and not SUP.ready_seen[e.key] then
				C.toast("Daily ready: %s.", e.name)
			end
		end
	end
	SUP.ready_seen = now_ready
	if at ~= nil then
		set("dailies", "selected", at)
	end
	local worth = Q.worth(list)
	set("daily_status", "text", Q.status .. (worth and ("     Ready now pays " .. worth) or "") .. "     [N] NPC, [S] spot and [R] route saved")
	local ready, all = Q.count(list)
	set("home_daily", "text", all > 0 and string.format("Dailies: %d of %d ready%s", ready, all, worth and (", " .. worth) or "") or "Dailies: press Read Timers on the Conquest tab")
end


-- The Quests tab (retail): the list, read in the background, searched when the words or the filter change.
SUP.rq_dirty, SUP.rq_at, SUP.rq_shown, SUP.rq_step = true, -100, {}, 1
local function where_words(p)
	if p == nil then
		return "-"
	end
	local n, e = V.coords(p)
	if n == nil then
		return "indoors"
	end
	return string.format("%.1f%s %.1f%s", math.abs(n), n < 0 and "S" or "N", math.abs(e), e < 0 and "W" or "E")
end
local function rq_show_step()
	local q = RQ.picked
	if q == nil then
		return
	end
	local steps = SUP.rq_steps or {}
	SUP.rq_step = math.max(1, math.min(#steps, SUP.rq_step))
	set("rq_steps", "selected", SUP.rq_step)
	set("rq_text", "value", RQ.text_of(steps[SUP.rq_step]))
end
function SUP.rq_name()
	if RQ.picked == nil then
		return nil
	end
	local s = SO.mine()
	local sc = QS.find(RQ.picked.title, s and s.name or C.S.so_join or C.S.so_society)
	return sc and sc.name or RQ.picked.title
end
local function rq_show_quest()
	local q = RQ.picked
	if q == nil then
		set("rq_title", "text", "Pick a quest above.")
		set("rq_facts", "text", "")
		set("rq_reward", "text", "")
		set_rows("rq_steps", {})
		set("rq_text", "value", "")
		return
	end
	local status = RQ.status(q)
	do
		local s = SO.mine()
		local sc = QS.find(q.title, s and s.name or C.S.so_join or C.S.so_society)
		set("rq_script_words", "text", sc and string.format("%s: %d steps, at step %d. %s", QS.untried(sc) and (sc.part and "Part of it, worked out from the wiki and the game's data (read the write-up too), not tried yet" or "Quest script, worked out from the wiki and the game's data, not tried yet") or "Quest script", #sc.steps, QS.step_of(sc.name), QS.running and QS.status or "")
			or require("sheet").counts(q) and "A kill task: Do It gets it, hunts till the game says it's done, and hands it in." or require("maker").status(q))
		local ways = QS.way(q.title) ~= nil and QS.ways(q.title) or { "The one way" }
		set("rq_way", "options", ways, table.concat(ways, "\n"))
		set("rq_way", "value", QS.way(q.title) or ways[1])
		if SUP.guiding == nil then
			set("rq_mode", "text", require("maker").guiding or "")
		end
		set("crier_quest", "value", require("crier").wanted(sc and sc.name or q.title))
		set("crier_quest_keep", "value", require("crier").keep_of(sc and sc.name or q.title))
	end
	set("rq_title", "text", q.title)
	set("rq_facts", "text", string.format("%s   Level %s%s   Timer %s   You: %s", q.kind ~= "" and q.kind or "Quest",
		q.level > 0 and (q.level .. "+") or "any", q.rec > q.level and (" (" .. q.rec .. "+ suggested)") or "", RQ.timer_words(q),
		status == "?" and "press Read Timers" or status))
	set("rq_reward", "text", "Rewards: " .. (q.reward ~= "" and string.sub(q.reward, 1, 300) or "not listed"))
	SUP.rq_steps = RQ.steps(q)
	local rows = {}
	for i, st in ipairs(SUP.rq_steps) do
		rows[i] = { string.sub(st.title, 1, 90), { text = where_words(st.place), color = st.place and GOOD or DIM } }
	end
	set_rows("rq_steps", rows)
	rq_show_step()
end
local function refresh_quests()
	if PAGE.quests == nil or win:get("tabs").selected ~= PAGE.quests then
		return
	end
	if not RQ.ready then
		if not RQ.loading then
			set("rq_count", "text", "Reading the quest list...")
			C.spawn("retail", RQ.load)
		end
		return
	end
	if not (SUP.rq_dirty or RQ.changed or Q.changed or os.clock() - SUP.rq_at > 30) then
		return
	end
	SUP.rq_dirty, RQ.changed, SUP.rq_at = false, false, os.clock()
	local list, n = RQ.search()
	SUP.rq_shown = list
	local rows, at = {}, nil
	local now = os.time()
	for i, q in ipairs(list) do
		local st, can = RQ.status(q, now)
		rows[i] = { q.title, q.level > 0 and (q.level .. "+") or "any", RQ.timer_words(q),
			{ text = st, color = st == "Ready" and GOOD or st == "Done" and DIM or (not can and WARN) or nil } }
		if q == RQ.picked then
			at = i
		end
	end
	-- (Typed, or another list chosen, and the quest picked before isn't in it: let go of, or the one quest found is picked.
	-- What's marked, what's shown below and what Do It does are always the same quest.)
	if SUP.rq_typed then
		SUP.rq_typed = false
		if at == nil then
			at = #list == 1 and 1 or nil
			RQ.picked, SUP.rq_step = list[at or 0], 1
			rq_show_quest()
		end
	end
	set_rows("rq_list", rows)
	shown["main.rq_list.selected"] = nil
	set("rq_list", "selected", at or 0)
	set("rq_count", "text", n > #list and string.format("%d quests match; the first %d are shown. Type to narrow it.", n, #list)
		or string.format("%d quests match.", n))
	set("rq_credit", "text", "Quest text: Asheron's Call Community Wiki (asheron.fandom.com), CC BY-SA. Places and quest names: ACE world data.")
	rq_show_quest()
end
-- The step's place and what to call it.
local function rq_target()
	local q = RQ.picked
	local st = q and SUP.rq_steps and SUP.rq_steps[SUP.rq_step]
	if st == nil or st.place == nil then
		return nil
	end
	return st.place, q.title .. ": " .. st.title, st.who or (SUP.rq_step == 1 and string.match(q.who, "^([^,]+)") or nil)
end

-- A retail kill task as Lazy Mode takes a daily: its giver (and where they stand), and where to hunt: a spot
-- the player saved, else the first coordinates the walkthrough gives after the giver.
local function rq_lazy_entry(q)
	local steps = RQ.steps(q)
	local spot = nil
	local mine = RQ.spots(q)
	if #mine > 0 then
		spot = mine[#mine].place
	else
		for i = 2, #steps do
			if steps[i].place ~= nil then
				spot = steps[i].place
				break
			end
		end
	end
	local who = string.match(q.who or "", "^([^,]+)") or q.who
	-- (Who gives it, who takes it in and where it's hunted, as its page of the Quest Knowledge Base has them.)
	return require("sheet").dress({ key = "retail:" .. q.id, name = q.title, who = who or "", person = who, npc = q.place, spot = spot, retail = true }, q.title)
end
CO.quest_entry = rq_lazy_entry
-- A ConQUESTS entry as Lazy Mode takes it: its daily, where it is one, else the entry itself.
local function guide_lazy_entry(g)
	local e = g.key ~= nil and Q.find(g.key) or nil
	if e ~= nil then
		return e
	end
	return { key = g.key or ("guide:" .. tostring(g.id or g.name)), name = g.name, who = g.who or "", person = g.person, npc = g.npc,
		portal = g.portal, market = g.market, spot = g.spot }
end

-- Guide Me: each step of the picked quest in turn, travelled to, the arrow on it and its walkthrough shown.
SUP.guiding = nil
local function guide_step()
	local g = SUP.guiding
	if g == nil or RQ.picked ~= g.q then
		SUP.guiding = nil
		set("rq_mode", "text", "")
		return
	end
	rq_show_step()
	local st = SUP.rq_steps and SUP.rq_steps[SUP.rq_step]
	local n = #(SUP.rq_steps or {})
	set("rq_mode", "text", string.format("Guide Me: step %d of %d. Do what it says, then press Next Step.", SUP.rq_step, n))
	if st ~= nil and st.place ~= nil then
		local what = g.q.title .. ": " .. st.title
		MK.arrow(st.place, what)
		Q.travel(st.place, what, st.who or (SUP.rq_step == 1 and (string.match(g.q.who, "^([^,]+)")) or nil))
	elseif st ~= nil then
		C.say("Guide Me, step %d of %d (%s): no place is known for it. Read its walkthrough, do it, then press Next Step. Save This Spot keeps where it was for next time.", SUP.rq_step, n, string.sub(st.title, 1, 60))
	end
end

-- Ready for it? (Progression): a check, the monsters around you, where to fight, your armor read. In a task.
SUP.rd_busy = false
SUP.RD = require("ready")
SUP.SL = require("slide")
function SUP.rd_run(what)
	if SUP.rd_busy then
		C.say("Ready for it?: still working on the last one.")
		return
	end
	SUP.rd_busy = true
	SUP.RD.status = "Working on it..."
	SUP.RD.changed = true
	C.spawn("ready", function()
		local ok, err = pcall(function()
			SUP.RD.load()
			if what == "armor" or SUP.RD.armor_now() == nil then
				SUP.RD.status = "Reading your armor (appraising what you wear)..."
				SUP.RD.changed = true
				local a = SUP.RD.read_armor()
				if what == "armor" then
					SUP.RD.status = string.format("Armor read: %d piece%s%s. Now Check a place, or Where Should I Fight?", a.pieces, a.pieces == 1 and "" or "s",
						a.unknown > 0 and string.format(" (%d without their protections told)", a.unknown) or "")
					SUP.RD.mode = nil
					SUP.RD.changed = true
					return
				end
			end
			if what == "where" then
				local list = SUP.RD.where()
				SUP.RD.mode = "where"
				SUP.RD.status = #list > 0 and string.format("%d places where every monster is Easy or OK for you, the toughest first.", #list)
					or "No place in Big Brother's data is Easy or OK for you everywhere yet."
			elseif what == "around" then
				local mons, unknown = SUP.RD.around(80)
				if #mons == 0 and #unknown == 0 then
					SUP.RD.status = "No monsters around you."
					SUP.RD.mode = nil
				else
					SUP.RD.check(mons, "The monsters around you", unknown)
					SUP.RD.mode = "check"
					SUP.RD.status = nil
				end
			else
				local mons, title = SUP.RD.find(SUP.rd_find)
				local cq = mons == nil and SUP.RD.conquest_find(SUP.rd_find) or nil
				if cq ~= nil then
					-- One of Conquest's own places: what it asks of you, pays and takes (its monsters aren't in the game's data).
					SUP.RD.cq_pick, SUP.RD.mode, SUP.RD.status = cq, "conquest", nil
				elseif mons == nil then
					SUP.RD.status = title
					SUP.RD.mode = nil
				elseif #mons == 0 then
					SUP.RD.status = "No monsters known for " .. title .. "."
					SUP.RD.mode = nil
				else
					SUP.RD.check(mons, title)
					SUP.RD.mode = "check"
					SUP.RD.status = nil
				end
			end
			SUP.RD.changed = true
		end)
		if not ok then
			SUP.RD.status = "Couldn't check: " .. tostring(err)
			SUP.RD.changed = true
		end
		SUP.rd_busy = false
	end)
end
-- Spot hunts: the spots of the Conquest place picked (a UCM dungeon), in the Spot list; Hunt This Spot goes there.
SUP.rd_spots, SUP.rd_spot = {}, nil
function SUP.rd_spot_list()
	local g = SUP.rd_target()
	local list = g ~= nil and g.ucm and require("spots").of(g.name) or {}
	SUP.rd_spots = list
	local names = {}
	for _, s in ipairs(list) do
		names[#names + 1] = s.name
	end
	if #names == 0 then
		names[1] = g ~= nil and g.ucm and "No spots known: stand on a spawn there and Save Spot Here" or "-"
	end
	set("rd_spot", "options", names, table.concat(names, "\n"))
	if SUP.rd_spot == nil or not string.find("\n" .. table.concat(names, "\n") .. "\n", "\n" .. SUP.rd_spot .. "\n", 1, true) then
		SUP.rd_spot = names[1]
	end
	set("rd_spot", "value", SUP.rd_spot)
end
function SUP.rd_spot_go()
	local g = SUP.rd_target()
	local s = nil
	for _, x in ipairs(SUP.rd_spots or {}) do
		if x.name == SUP.rd_spot then
			s = x
		end
	end
	if g == nil or not g.ucm or s == nil then
		C.say("Spot hunts: click a UCM dungeon in Where Should I Fight? (or Check one) and pick a spot first.")
		return
	end
	C.spawn("spot hunt", function()
		local ok, why = require("spots").hunt(g, s)
		if not ok then
			C.say("Spot hunt: %s.", tostring(why))
		end
	end)
end
-- A Conquest place's Why: what it pays, its UCM rule, what it asks, with nothing empty between them.
function SUP.rd_why(g, needs)
	local parts = {}
	if g.rates ~= nil and g.rates ~= "" then
		parts[#parts + 1] = g.rates
	end
	if g.ucm then
		parts[#parts + 1] = "UCM: one spawn"
	end
	if needs ~= nil and #needs > 0 then
		parts[#parts + 1] = "asks " .. table.concat(needs, ", ")
	end
	if #parts == 0 then
		parts[1] = (G.wrap(g.note or "", 90)[1] or "")
	end
	return table.concat(parts, "; ")
end
-- Go There (Ready for it?): to the place picked in the list (Where Should I Fight?, or a Conquest place Checked).
-- Through its portal when Big Brother knows it (learned, or the game's own data), else by the portal the guide says
-- leads there, else to where the guide puts it.
function SUP.rd_target()
	local RD = SUP.RD
	if RD.mode == "conquest" and RD.cq_pick ~= nil then
		return RD.cq_pick.g, nil
	end
	if RD.mode ~= "where" then
		return nil, nil
	end
	local i = tonumber(SUP.rd_pick) or 0
	local cq = RD.conquest or {}
	if i >= 1 and i <= #cq then
		return cq[i].g, nil
	end
	local p = RD.places and RD.places[i - #cq]
	return nil, p
end
function SUP.rd_go()
	local g, p = SUP.rd_target()
	if g == nil and p == nil then
		C.say("Ready for it?: press Where Should I Fight? (or Check a Conquest place) and click a place first.")
		return
	end
	local name = g and (string.match(g.name, "^(.-)%s*%(") or g.name) or p.area.name
	if name == "" then
		name = g and g.name or ""
	end
	C.spawn("ready go", function()
		local QSx, V = require("qscript"), require("travel")
		local known = V.portal_called(name) ~= nil or require("places").place(name, "\tPortal\t") ~= nil
		if known then
			C.say("Going to %s, through its portal.", name)
			local ok, why = QSx.DO.portal({ a = name })
			if ok then
				if g ~= nil and g.ucm then
					C.say("%s is a UCM dungeon: one character on one spawn. Stand on one and press Start Hunting: Big Brother anchors you there.", name)
				end
				return
			end
			C.say("Couldn't go through the %s portal (%s); going by the map instead.", name, tostring(why))
		end
		if g ~= nil and g.via ~= nil and V.portal_called(g.via) ~= nil then
			C.say("Going to %s by the %s portal. %s", name, g.via, g.via_note or "")
			local ok, why = QSx.DO.portal({ a = g.via })
			if ok then
				return
			end
			C.say("Couldn't go through the %s portal (%s).", g.via, tostring(why))
		end
		if g ~= nil then
			Q.visit_guide(g)
			if g.via_note ~= nil then
				C.say("%s", g.via_note)
			end
			return
		end
		local at = QSx.parse_place(p.at or "")
		if at == nil then
			C.say("No place known for %s.", name)
			return
		end
		Q.travel(at, name)
	end)
end
function SUP.rd_refresh()
	SUP.RD.tick()
	if not SUP.RD.changed then
		return
	end
	SUP.RD.changed = false
	local COL = { [0] = GOOD, [1] = GOOD, [2] = WARN, [3] = BAD }
	local rows, fix = {}, {}
	local head = SUP.RD.status
	if SUP.RD.mode == "check" and SUP.RD.last ~= nil then
		local c = SUP.RD.last
		head = head or SUP.RD.head(c)
		for _, r in ipairs(c.rows) do
			rows[#rows + 1] = { r.m.name, (r.m.level or 0) > 0 and tostring(r.m.level) or "?", { text = r.rate and SUP.RD.VERDICTS[r.rate] or "Not known yet", color = COL[r.rate or -1] }, table.concat(r.why, "; ") }
		end
		for _, n in ipairs(c.unknown) do
			rows[#rows + 1] = { n, "?", "?", "couldn't be examined: get closer and press Monsters Around Me again" }
		end
		for _, f in ipairs(c.fixes) do
			fix[#fix + 1] = { f }
		end
		if #fix == 0 then
			fix[1] = { c.rate == nil and "Fight a few of them, then press Monsters Around Me again: Big Brother judges them by how it goes." or c.rate <= 1 and "Nothing stands out: you're ready for it." or "See each monster's Why." }
		end
	elseif SUP.RD.mode == "where" and SUP.RD.places ~= nil then
		for i, p in ipairs(SUP.RD.places) do
			if i > 40 then
				break
			end
			local at = p.at or ""
			local xp = tostring(p.xp):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
			rows[#rows + 1] = { p.area.name, tostring(p.level), { text = SUP.RD.VERDICTS[p.rate], color = COL[p.rate] },
				(at ~= "" and at or "") .. (p.xp > 0 and ((at ~= "" and "; " or "") .. "up to " .. xp .. " xp a kill") or "") }
		end
		-- A Conquest place clicked: about it, as Check says, under the list.
		local cg = SUP.rd_target()
		if cg ~= nil then
			for _, l in ipairs(G.wrap(cg.note or "", 110)) do
				fix[#fix + 1] = { l }
			end
			if cg.weapon ~= nil then
				fix[#fix + 1] = { "Fight with: " .. cg.weapon }
			end
			fix[#fix + 1] = { { text = "Go There takes you there.", color = ACCENT } }
		else
			fix[1] = { "Click a place, then Go There. Type one into Check to see its monsters one by one (a Conquest place: what it asks and pays)." }
		end
		-- Conquest's own places first: the game's data doesn't have them.
		local cqrows = {}
		for _, p in ipairs(SUP.RD.conquest or {}) do
			local g = p.g
			local needs = {}
			if p.level > 0 then
				needs[#needs + 1] = "level " .. p.level
			end
			if p.enl > 0 then
				needs[#needs + 1] = "ENL " .. p.enl
			end
			cqrows[#cqrows + 1] = { "Conquest: " .. g.name, p.level > 0 and tostring(p.level) or "-",
				p.lacks == nil and { text = "You qualify", color = GOOD } or { text = "Needs " .. p.lacks, color = DIM },
				SUP.rd_why(g, needs) }
		end
		for i = #cqrows, 1, -1 do
			table.insert(rows, 1, cqrows[i])
		end
	elseif SUP.RD.mode == "conquest" and SUP.RD.cq_pick ~= nil then
		local p, g = SUP.RD.cq_pick, SUP.RD.cq_pick.g
		head = "Conquest: " .. g.name .. (p.lacks == nil and " (you qualify)" or (" (you need " .. p.lacks .. ")"))
		rows[#rows + 1] = { g.name, p.level > 0 and tostring(p.level) or "-", p.lacks == nil and { text = "You qualify", color = GOOD } or { text = "Needs " .. p.lacks, color = BAD },
			g.rates or "" }
		for _, l in ipairs(G.wrap(g.note or "", 110)) do
			fix[#fix + 1] = { l }
		end
		if g.weapon ~= nil then
			fix[#fix + 1] = { "Fight with: " .. g.weapon }
		end
		if g.ucm then
			fix[#fix + 1] = { "UCM: Conquest allows one character on one spawn there, standing still; Big Brother anchors you where you start and keeps you close." }
		end
		fix[#fix + 1] = { "Its monsters aren't in the game's data: stand among them and press Monsters Around Me to check them against you." }
	end
	pcall(SUP.rd_spot_list)
	set("rd_head", "text", head or "Type a place, quest, loop or monster and press Check, or Where Should I Fight?")
	set("rd_me", "text", SUP.RD.mode == "check" and SUP.RD.last and SUP.RD.me_words(SUP.RD.last.me) or "")
	set_rows("rd_rows", rows)
	set_rows("rd_fix", fix)
end

-- The Progression tab's augmentations.
SUP.au_dirty, SUP.au_at, SUP.au_shown = true, -100, {}
local function refresh_progression()
	if PAGE.progression == nil or win:get("tabs").selected ~= PAGE.progression then
		return
	end
	if not AU.ready then
		C.spawn("augs", AU.load)
		return
	end
	if not (SUP.au_dirty or AU.changed or os.clock() - SUP.au_at > 10) then
		return
	end
	SUP.au_dirty, AU.changed, SUP.au_at = false, false, os.clock()
	local groups = AU.groups()
	local known = false
	for _, g in ipairs(groups) do
		known = known or g == AU.group
	end
	if not known then
		AU.group = groups[1]
	end
	set("au_group", "options", groups, table.concat(groups, "\n"))
	set("au_group", "value", AU.group)
	local rows, at = {}, nil
	SUP.au_shown = AU.rows()
	for i, r in ipairs(SUP.au_shown) do
		local a = r.a
		local you = r.have == nil and (a.kind == "cq" and a.how ~= "item" and "?" or "-") or a.most <= 0 and tostring(r.have) or string.format("%d/%d", r.have, a.most)
		rows[i] = { a.name, string.sub(a.effect, 1, 120), string.sub(AU.cost_of(a), 1, 40),
			{ text = you, color = r.have ~= nil and a.most > 0 and r.have >= a.most and GOOD or r.have ~= nil and r.have > 0 and WARN or nil },
			a.npc .. (a.where ~= "" and (", " .. a.where) or "") }
		if a == AU.picked then
			at = i
		end
	end
	set_rows("au_list", rows)
	if at ~= nil then
		set("au_list", "selected", at)
	end
	local a = AU.picked
	if a ~= nil then
		local n, read = AU.have(a)
		set("au_sel", "text", a.name .. (n ~= nil and string.format(a.most > 0 and "   %d of %d%s" or "   %d%s%s", n, a.most > 0 and a.most or "", read and "" or " (as you told Big Brother)") or ""))
		local facts = { { a.effect ~= "" and a.effect or a.name } }
		for _, l in ipairs(a.how == "tier" and AU.plan(a) or { "Cost: " .. a.cost .. "." }) do
			facts[#facts + 1] = { l }
		end
		facts[#facts + 1] = { string.format("From %s%s.%s", a.npc ~= "" and a.npc or "?", a.where ~= "" and (", " .. a.where) or "",
			a.shared and " The most is shared across the whole group." or "") }
		set_rows("au_about", facts)
	else
		set("au_sel", "text", "Pick an augmentation above.")
		set_rows("au_about", {})
	end
	local done, all = AU.totals()
	set("au_total", "text", string.format("Done: %d of %d steps across every retail augmentation and aura.", done, all))
	-- What the auras enlightenment needs still cost, against the luminance you hold.
	local held, need, ranks = AU.luminance()
	local function m(v)
		return v >= 1000000 and string.format("%.1f million", v / 1000000) or string.format("%d,%03d", math.floor(v / 1000), math.floor(v % 1000))
	end
	local lum
	if ranks == 0 then
		lum = "Luminance: every aura enlightenment needs is bought."
	elseif held == nil then
		lum = string.format("Luminance: the %d aura ranks enlightenment still needs cost %s.", ranks, m(need))
	elseif held >= need then
		lum = string.format("Luminance: you hold %s; the %d aura ranks enlightenment still needs cost %s. You can buy them all now.", m(held), ranks, m(need))
	else
		lum = string.format("Luminance: you hold %s; the %d aura ranks enlightenment still needs cost %s. %s more to earn.", m(held), ranks, m(need), m(need - held))
	end
	set("au_lum", "text", lum)
end

-- The loot file, read while the Loot tab is open.
local loot_at = -100
local function refresh_loot()
	local sel = win:get("tabs").selected
	-- The Hunt tab's Pets switch shows a Loot file tick: read once there too, or it showed off after every login.
	local unread = X.info == nil or X.info.ticks == nil
	if (sel == PAGE.loot or sel == PAGE.hunt and unread) and C.tank.controls and os.clock() - loot_at >= 3 then
		loot_at = os.clock()
		X.read()
	end
	if not X.changed then
		return
	end
	X.changed = false
	set("loot_file", "text", X.status())
	local on = {}
	for _, g in ipairs(X.GROUPS) do
		for _, t in ipairs(g[2]) do
			if X.tick(t[1]) then
				on[#on + 1] = t[2] .. (t.number ~= nil and (" " .. tostring(X.numbers[t[1]])) or "")
					.. (t.words ~= nil and (" (" .. tostring(X.words[t[1]]) .. ")") or "")
					.. (t.choice ~= nil and (" (" .. tostring(X.choices[t[1]]) .. ")") or "")
			end
		end
	end
	local said = #on == 0 and "Nothing ticked: only your loot file decides." or (#on .. " ticked: " .. table.concat(on, ", "))
	set("lq_summary", "text", #said > 150 and (string.sub(said, 1, 147) .. "...") or said)
	do
		local nv = X.never_summary()
		if SUP.ticks ~= nil then
			put(SUP.ticks, SUP.tp, "lq_own", "rows", X.own_rows(false), "own" .. tostring(X.own_name) .. tostring(X.own_rev))
		end
		set("nv_summary", "text", #nv > 150 and (string.sub(nv, 1, 147) .. "...") or nv)
		if SUP.never ~= nil then
			for i, e in ipairs(X.never_catalog()) do
				put(SUP.never, SUP.np, "nvc_" .. i, "value", X.never.cantrips[e[1]] == true)
			end
			for _, k in ipairs(X.NEVER_WEAPONS) do
				put(SUP.never, SUP.np, "nvw_" .. k[1], "value", X.never.weapons[k[1]] == true)
			end
			put(SUP.never, SUP.np, "nv_names", "value", X.never.names or "")
			put(SUP.never, SUP.np, "nv_own", "rows", X.own_rows(true), "own" .. tostring(X.own_name) .. tostring(X.own_rev))
		end
	end
	set("pet_mastery", "value", X.summon_choice())
	set("pet_loot", "value", X.tick("summon"))
	set("pet_max", "value", X.tick("essmax") and X.numbers.essmax or 0)
	set("pet_held", "text", require("summon").held_words())
	set("ess_spare", "text", require("summon").spare_words())
	set("pet_from", "value", math.max(15, math.min(600, X.numbers.summon or 150)))
	if SUP.ticks ~= nil then
		for id, t in pairs(X.TICKS) do
			put(SUP.ticks, SUP.tp, "lq_" .. id, "value", X.tick(id))
			if t.number ~= nil then
				put(SUP.ticks, SUP.tp, "lqn_" .. id, "value", math.max(t.number[2], math.min(t.number[3], X.numbers[id])))
			end
			if t.words ~= nil then
				put(SUP.ticks, SUP.tp, "lqw_" .. id, "value", X.words[id] or "")
			end
			if t.choice ~= nil then
				put(SUP.ticks, SUP.tp, "lqc_" .. id, "value", X.choices[id] or t.choice[1])
			end
		end
	end
end

-- The weapons for some monsters, read while the Hunt tab is open.
local arms_at, arm_label = -100, "-"
local function refresh_arms()
	if win:get("tabs").selected == PAGE.hunt and C.tank.controls and os.clock() - arms_at >= 5 then
		arms_at = os.clock()
		Y.read()
	end
	if not Y.changed then
		return
	end
	Y.changed = false
	set_rows("arms", Y.table(BAD))
	if Y.monster ~= shown.arm_monster then
		shown.arm_monster = Y.monster
		win:get("arm_monster").value = Y.monster
	end
	-- The editor: the picked row's ways (or as changed since).
	local e = Y.edit
	local function put(id, v)
		if shown["main." .. id .. ".value"] ~= v then
			shown["main." .. id .. ".value"] = v
			win:get(id).value = v
		end
	end
	put("mon_priority", Y.priority_words(e.priority))
	put("mon_damage", e.damage or "auto")
	put("mon_exvuln", e.exvuln or "none")
	put("mon_petdmg", e.petdmg or "pauto")
	put("mon_attack", e.attack ~= false)
	put("mon_ring", e.ring == true)
	put("mon_streak", e.streak == true)
	for _, d in ipairs(Y.DEBUFFS) do
		put("md_" .. d[1], (e.debuffs or {})[d[1]] == true)
	end
	local options, label = Y.labels(), Y.label()
	local mark = table.concat(options, "\n")
	local node = win:get("arm_weapon")
	if shown["main.arm_weapon.options"] ~= mark then
		-- The value is always one of the options.
		local all, had = {}, false
		for i, o in ipairs(options) do
			all[i] = o
			had = had or o == arm_label
		end
		if not had then
			all[#all + 1] = arm_label
		end
		node.options = all
		node.value = label
		node.options = options
		shown["main.arm_weapon.options"] = mark
	elseif label ~= arm_label then
		node.value = label
	end
	arm_label = label
end

-- The metas, read while the Hunt tab is open.
local metas_at, meta_state = -100, "-"
local function refresh_metas()
	if win:get("tabs").selected == PAGE.hunt and C.tank.controls and (K.stale or os.clock() - metas_at >= 3) then
		metas_at, K.stale = os.clock(), false
		K.read()
	end
	if not K.changed then
		return
	end
	K.changed = false
	local rows, at = K.rows(GOOD, DIM)
	set_rows("metas", rows)
	if at ~= nil then
		set("metas", "selected", at)
	end
	set("meta_status", "text", K.status())
	local states, now = K.info and K.info.states or {}, K.info and K.info.state
	local options, mark = {}, table.concat(states, "\n")
	for i, s in ipairs(states) do
		options[i] = s
	end
	if #options == 0 then
		options[1], mark = "-", "-"
	end
	if shown["main.meta_state.options"] ~= mark then
		-- The value is always one of the options: the old one goes once the new one is chosen.
		local node = win:get("meta_state")
		local all, has_old = {}, false
		for i, o in ipairs(options) do
			all[i] = o
			has_old = has_old or o == meta_state
		end
		if not has_old then
			table.insert(all, meta_state)
		end
		node.options = all
		meta_state = now ~= nil and K.info.loaded and now or options[1]
		local has = false
		for _, o in ipairs(options) do
			has = has or o == meta_state
		end
		meta_state = has and meta_state or options[1]
		node.value = meta_state
		node.options = options
		shown["main.meta_state.options"] = mark
	end
end

-- The wiki's guide, and the player's changes to it.
local picked_guide, guide_list = nil, {}
-- What the editor's fields hold.
local draft = {}
local function place_words(p)
	if p == nil then
		return ""
	end
	local n, e = V.coords(p)
	if n ~= nil then
		return string.format("%.1f%s %.1f%s", math.abs(n), n < 0 and "S" or "N", math.abs(e), e < 0 and "W" or "E")
	end
	return "where you saved them (indoors)"
end
local editor = nil
-- What Go There does with the editor's portal word, in plain words.
local function portal_hint()
	local word = string.lower(string.match(draft.portal or "", "^%s*(.-)%s*$"))
	local who = string.match(draft.npc_words or "", "^%s*(.-)%s*$")
	who = who ~= "" and who or "the NPC"
	if word == "" then
		return "Blank: Go There walks to Where. Type a word to go by /mp and a Marketplace portal instead."
	end
	local k = W.called(word, R.MARKET)
	if k == nil then
		return string.format("No scanned Marketplace portal has \"%s\" in its name. Scan Portals (Nav tab) in the Marketplace first.", word)
	end
	return string.format("Go There: /mp, through %s, then to %s.", tostring(k.name), who)
end
local function hint_editor()
	if editor ~= nil then
		local n = editor:get("ge_portal_hint")
		if n ~= nil then
			n.text = portal_hint()
		end
	end
end
-- The Always Loot ticks, in their own window: open only when wanted.
local function open_ticks()
	if SUP.ticks ~= nil then
		SUP.ticks:show()
		return
	end
	local w = { id = "loot_ticks", title = "Always Loot: rules put on top of your loot file", width = 100, height = 40, resizable = true }
	for _, l in ipairs(require("guide").wrap("Tick what to always loot. Each tick adds a rule to the top of your loot file and saves it; untick to take it off.", HINT_WIDTH)) do
		table.insert(w, ui.label{ text = l, color = ACCENT })
	end
	for _, g in ipairs(X.GROUPS) do
		local b, row = { title = g[1] }, {}
		for _, t in ipairs(g[2]) do
			local tick = ui.toggle{ id = "lq_" .. t[1], text = t[2], value = X.tick(t[1]) }
			if t.number ~= nil and t.choice == nil then
				table.insert(b, ui.row{ tick, C.ui_number{ id = "lqn_" .. t[1], text = t.says or "at least", value = math.max(t.number[2], math.min(t.number[3], X.numbers[t[1]])),
					min = t.number[2], max = t.number[3], step = t.number[4] } })
			elseif t.choice ~= nil then
				local row2 = { tick, ui.choice{ id = "lqc_" .. t[1], text = t[1] == "summon" and "Mastery" or "", options = t.choice, value = X.choices[t[1]] or t.choice[1] } }
				if t.number ~= nil then
					row2[#row2 + 1] = C.ui_number{ id = "lqn_" .. t[1], text = t.says or "at least", value = math.max(t.number[2], math.min(t.number[3], X.numbers[t[1]])),
						min = t.number[2], max = t.number[3], step = t.number[4] }
				end
				table.insert(b, ui.row(row2))
			elseif t.words ~= nil then
				table.insert(b, ui.row{ tick, ui.input{ id = "lqw_" .. t[1], text = "", value = X.words[t[1]] or "", placeholder = t.words, grow = 1 } })
			else
				row[#row + 1] = tick
				if #row == 4 then
					table.insert(b, ui.row(row))
					row = {}
				end
			end
		end
		if #row > 0 then
			table.insert(b, ui.row(row))
		end
		table.insert(w, ui.group(b))
	end
	for _, l in ipairs(require("guide").wrap("Only these Legendaries: type the cantrips, split by commas (Void Magic, Focus, Arcane Prowess, Acid Ward). To stop the others being picked up, also tick Leave every other Legendary and untick Any Legendary, 2+ and 3+. Summoning: Only essences I can use keeps those of your mastery (Big Brother reads it, or pick one) from the level you set, and leaves every other essence; At most this many stops picking them up once you hold that many.", HINT_WIDTH)) do
		table.insert(w, ui.label{ text = l, color = DIM })
	end
	table.insert(w, ui.group{ title = "Your loot file's own rules: what it keeps and salvages",
		ui.list{ id = "lq_own", columns = { { title = "Rule", grow = 2 }, { title = "Does", width = 12 }, { title = "When", grow = 5 } }, rows = {}, height = 6 },
		ui.label{ text = "Change these with Edit Rules (Loot tab).", color = DIM } })
	table.insert(w, ui.button{ id = "lq_close", text = "Close" })
	-- Shown afresh: what was set in an earlier one is forgotten.
	SUP.tp = "lt" .. tostring(os.clock()) .. "."
	SUP.ticks = C.ui_window(w)
	SUP.ticks:show()
	X.changed = true
end
-- The Never Loot ticks, in their own window.
function SUP.open_never()
	if SUP.never ~= nil then
		SUP.never:show()
		return
	end
	local w = { id = "loot_never", title = "Never Loot: never picked up, whatever else says", width = 100, height = 40, resizable = true }
	for _, l in ipairs(require("guide").wrap("Tick what you never want picked up. These go on top of your loot file, above Always Loot.", HINT_WIDTH)) do
		table.insert(w, ui.label{ text = l, color = ACCENT })
	end
	local function grid(title, items)
		local b, row = { title = title }, {}
		for _, it in ipairs(items) do
			row[#row + 1] = ui.toggle{ id = it[1], text = it[2], value = it[3] }
			if #row == 4 then
				table.insert(b, ui.row(row))
				row = {}
			end
		end
		if #row > 0 then
			table.insert(b, ui.row(row))
		end
		table.insert(w, ui.group(b))
	end
	local c = {}
	for i, e in ipairs(X.never_catalog()) do
		c[#c + 1] = { "nvc_" .. i, e[1], X.never.cantrips[e[1]] == true }
	end
	grid("Legendary cantrips of no use to you", c)
	local wp = {}
	for _, k in ipairs(X.NEVER_WEAPONS) do
		wp[#wp + 1] = { "nvw_" .. k[1], k[2], X.never.weapons[k[1]] == true }
	end
	grid("Weapons of these kinds", wp)
	table.insert(w, ui.group{ title = "Names with these words",
		ui.input{ id = "nv_names", text = "", value = X.never.names or "", placeholder = "Lorica, Gauntlets, Cloak", grow = 1 } })
	for _, l in ipairs(require("guide").wrap("A cantrip ticked: an item with it is left. With the number below, one that also has that many Legendaries you didn't tick is kept anyway; at 0 it never is.", HINT_WIDTH)) do
		table.insert(w, ui.label{ text = l, color = DIM })
	end
	table.insert(w, C.ui_number{ id = "nv_need", text = "Keep it anyway with this many other Legendaries (0: never)", value = X.never_need(), min = 0, max = 5, step = 1 })
	table.insert(w, ui.group{ title = "Your loot file's own rules: what it leaves",
		ui.list{ id = "nv_own", columns = { { title = "Rule", grow = 2 }, { title = "Does", width = 12 }, { title = "When", grow = 5 } }, rows = {}, height = 6 },
		ui.label{ text = "Change these with Edit Rules (Loot tab).", color = DIM } })
	table.insert(w, ui.button{ id = "nv_close", text = "Close" })
	SUP.np = "nv" .. tostring(os.clock()) .. "."
	SUP.never = C.ui_window(w)
	SUP.never:show()
	X.changed = true
end
local function open_editor()
	local w = { id = "guide_edit", title = picked_guide and ("Edit: " .. picked_guide.name) or "New ConQUESTS entry", width = 80, height = 22,
		ui.row{ ui.input{ id = "ge_name", text = "Name", value = draft.name or "", grow = 1 }, ui.choice{ id = "ge_kind", text = "", options = GUIDE_KINDS, value = draft.kind or GUIDE_KINDS[1] } },
		ui.row{ ui.input{ id = "ge_npc", text = "NPC", value = draft.npc_words or "", placeholder = "Edric Thane", grow = 1 }, ui.button{ id = "ge_take", text = "Use Selected NPC" } },
		ui.row{ ui.input{ id = "ge_place", text = "Where", value = draft.place_words or "", placeholder = "34.0N 56.5E, or Marketplace", grow = 1 },
			ui.input{ id = "ge_portal", text = "Portal from the Marketplace", value = draft.portal or "", placeholder = "a word from its name, like crater", grow = 1 } },
		ui.label{ id = "ge_portal_hint", text = portal_hint(), color = DIM },
		ui.row{ C.ui_number{ id = "ge_level", text = "Level", value = math.max(0, math.min(999, tonumber(draft.level) or 0)), min = 0, max = 999, step = 5 },
			C.ui_number{ id = "ge_enl", text = "ENL", value = math.max(0, math.min(100, tonumber(draft.enl) or 0)), min = 0, max = 100, step = 1 },
			ui.input{ id = "ge_reward", text = "Pays", value = draft.reward or "", grow = 1 } },
		ui.input{ id = "ge_note", text = "About it", value = draft.note or "" },
		buttons({ "ge_save", "Save Entry" }, { "ge_new", "Save as New" }, { "ge_delete", "Delete" }, { "ge_reset", "Back to the Wiki's" }, { "ge_back", "Bring Back Deleted" }, { "ge_close", "Close" }) }
	editor = C.ui_window(w)
	editor:show()
end
local function editor_set(id, v)
	if editor ~= nil and C.NUM[id] ~= nil then
		C.NUM[id].value = tonumber(v)
		pcall(function() editor:get(id .. "_typed").value = C.num_text(v) end)
		return
	end
	if editor ~= nil then
		local n = editor:get(id)
		if n ~= nil then
			n.value = v
		end
	end
end
local function fill_editor(g)
	draft = {}
	for _, k in ipairs(G.FIELDS) do
		draft[k] = g and g[k] or nil
	end
	draft.name = draft.name or ""
	draft.kind = g and g.kind or GUIDE_KINDS[1]
	draft.npc_words = (g and (g.who and string.match(g.who, "^([^,]+)") or g.person)) or ""
	draft.place_words = g and (g.market and not g.npc and "Marketplace" or place_words(g.npc)) or ""
	local values = { ge_name = draft.name, ge_kind = draft.kind, ge_npc = draft.npc_words, ge_place = draft.place_words, ge_portal = draft.portal or "",
		ge_level = draft.level or 0, ge_enl = draft.enl or 0, ge_reward = draft.reward or "", ge_note = draft.note or "" }
	for id, v in pairs(values) do
		editor_set(id, v)
	end
	hint_editor()
end
-- The entry as the editor's fields say; or nil and why not.
local function from_editor()
	local f = {}
	for _, k in ipairs(G.FIELDS) do
		f[k] = draft[k]
	end
	f.name = string.match(draft.name or "", "^%s*(.-)%s*$")
	if f.name == "" then
		return nil, "Give it a name first."
	end
	local who = string.match(draft.npc_words or "", "^%s*(.-)%s*$")
	if who == "" then
		f.person, f.who = nil, nil
	elseif who ~= string.match(f.who or "", "^([^,]+)") then
		f.person, f.who = who, who
	end
	local where = string.match(draft.place_words or "", "^%s*(.-)%s*$")
	if where ~= draft.shown_place then
		if where == "" then
			f.npc, f.market = nil, nil
		elseif string.lower(where) == "marketplace" or string.lower(where) == "mp" then
			f.npc, f.market = nil, true
		else
			local p = V.read(where)
			if p == nil then
				return nil, "Where: type coordinates like 34.0N 56.5E, or Marketplace."
			end
			f.npc, f.market = { ns = p.ns, ew = p.ew }, nil
		end
	end
	local portal = string.match(draft.portal or "", "^%s*(.-)%s*$")
	f.portal = portal ~= "" and string.lower(portal) or nil
	f.level = (tonumber(draft.level) or 0) > 0 and tonumber(draft.level) or nil
	f.enl = (tonumber(draft.enl) or 0) > 0 and tonumber(draft.enl) or nil
	f.kind = draft.kind
	return f
end
local function save_guide(as_new)
	local f, why = from_editor()
	if f == nil then
		C.say(why)
		return
	end
	local id = G.save(not as_new and picked_guide and picked_guide.id or nil, f)
	local g = G.by(id)
	if g ~= nil then
		Q.forget_place(g.key)
	end
	picked_guide = g
	C.say("Saved %s.", f.name)
	if editor ~= nil then
		editor:close()
		editor = nil
	end
	Q.changed = true
	refresh_guide_later = true
end
local function refresh_guide()
	local rows, at = {}, nil
	guide_list = G.shown()
	for i, g in ipairs(guide_list) do
		rows[i] = { { text = g.name .. (g.mine and "  (yours)" or g.edited and "  (edited)" or ""), color = G.lacks(g) ~= nil and DIM or nil }, G.needs(g), g.reward or g.rates or "-" }
		at = picked_guide ~= nil and g.id == picked_guide.id and i or at
	end
	set_rows("guide", rows)
	if at ~= nil then
		set("guide", "selected", at)
	end
	local about = {}
	local g = picked_guide
	if g == nil then
		about[1] = { "Click one to read about it." }
	else
		local lacks = G.lacks(g)
		if lacks ~= nil then
			about[1] = { "You need " .. lacks .. " for this." }
		end
		for _, l in ipairs(G.wrap(g.note or "The wiki only gives what it pays.", 84)) do
			about[#about + 1] = { l }
		end
		if g.rates ~= nil then
			about[#about + 1] = { "Pays: " .. g.rates }
		end
		if g.weapon ~= nil then
			about[#about + 1] = { "Fight with: " .. g.weapon }
		end
		if g.ucm then
			about[#about + 1] = { { text = "UCM dungeon: one character on one spawn, standing still. Big Brother anchors you where you start and keeps you close.", color = WARN } }
		end
		local how = {}
		if g.portal ~= nil then
			how[#how + 1] = "through the Marketplace portal \"" .. g.portal .. "\""
		end
		if g.npc ~= nil then
			how[#how + 1] = "to " .. place_words(g.npc)
		elseif g.market then
			how[#how + 1] = "to the Marketplace"
		end
		if g.person ~= nil then
			how[#how + 1] = "to " .. (g.who and string.match(g.who, "^([^,]+)") or g.person)
		end
		about[#about + 1] = { { text = #how > 0 and "Go There: " .. table.concat(how, ", then ") or "Go There: no place known yet", color = ACCENT } }
	end
	set_rows("guide_note", about)
end

-- The buffs page: read only while it is open.
local my_at = -100
local picked_buff = nil
local function refresh_buffs_page()
	if M.shown_set ~= C.S.buff_set then
		M.shown_set = C.S.buff_set
		local names = M.profiles()
		set("buff_set", "options", names, table.concat(names, "\n"))
		set("buff_set", "value", C.S.buff_set)
	end
	if not C.tank.controls or os.clock() - my_at < 3 or win:get("tabs").selected ~= PAGE.buffs then
		return
	end
	my_at = os.clock()
	local rows = M.read(GOOD, WARN, DIM)
	task.sleep(1)
	if rows ~= nil then
		set_rows("my_buffs", rows)
		if picked_buff ~= nil then
			for i, b in ipairs(M.rows) do
				if b.family == picked_buff then
					set("my_buffs", "selected", i)
				end
			end
		end
	end
	set("my_status", "text", M.status)
end

-- The spells missing.
local function refresh_audit()
	set("audit_status", "text", A.status)
	set_rows("audit_schools", A.overview(DIM))
	task.sleep(1)
	local rows, words = A.rows()
	task.sleep(1)
	win:get("audit_list").rows = rows
	set("audit_count", "text", words)
end

-- The welcome page: what is ready, and what is not.
local function refresh_welcome()
	if PAGE.welcome == nil then
		return
	end
	local t, v = C.tank, T.values
	local function row(step, ok, yes, no)
		return { { text = step, color = ok and GOOD or WARN }, ok and yes or no }
	end
	local items = 0
	for _, i in pairs(C.S.items) do
		items = items + (i.on and 1 or 0)
	end
	local portals = #W.list()
	set_rows("welcome_list", {
		row("1. Tank is running", t.here, "Yes", "No: tick Tank on Pyreal's Plugins screen, then come back"),
		row("2. Tank matches Big Brother", t.controls and T.route ~= nil, "Yes", "No: run the installer again; it puts in the Tank that goes with this Big Brother"),
		row("3. Your weapon (Hunt)", (T.weapon or "what you hold") ~= "what you hold", tostring(T.weapon), "Click your wand or weapon in your pack, then Use Selected Wand (or Weapon, or Bow) on Hunt"),
		row("4. Your character (Gear Builder)", GB.char ~= nil, "Read: " .. (GB.char and GB.char.fight and GB.char.fight.name or "no fighting skill"),
			"Open the Gear Builder (Progression) and press Read Character and Gear"),
		row("5. A loot profile (Loot)", (v.LootProfile or "") ~= "", tostring(v.LootProfile), "Choose one on Loot, or Make Profile and Use It in the Gear Builder"),
		row("6. Supplies", C.S.restock_auto and items > 0, items .. " items kept stocked" .. (C.S.big_brain and ", Big Brain Mode on" or ""),
			"Tick what to restock on Supplies; turn on Big Brain Mode to come back by itself"),
		row("7. When you die (Hunt)", C.S.death ~= C.DEATH_STOP and C.S.ls_tie ~= nil,
			C.S.death .. ", Lifestone Recall spot known",
			C.S.death ~= C.DEATH_STOP and "Cast Lifestone Recall once (or press My Lifestone Recall Comes Here on Hunt) so the way back can use it"
				or "Nothing set: choose on Hunt"),
		row("8. Portals (Nav)", portals >= 20, portals .. " portals known" .. (portals < 20 and ": scan more" or ""),
			"Big Brother comes knowing the Marketplace's and the Subway's portals. For others, Scan Portals (Nav) where they stand, or take each once: Go There and Big Brain Mode use them"),
		row("9. Dailies (Conquest)", select(2, Q.count()) > 0, "Timers read", "Press Read Timers on Conquest: stipends, kill tasks and Ubers, and when each is ready"),
		row("10. Fellowship (Fellow)", C.S.fellow_keyword ~= "", "Looks for " .. C.S.fellow_keyword, "Optional: type a fellowship name on Fellow for LFG and rejoining"),
		row("11. Debug mode (Settings)", not C.S.debug, "Off: chat stays quiet", "On: everything is printed to chat. Turn it off once all is well"),
	})
end

-- Tank's settings on the pages, read again now and then in case they were changed in Tank's window.
local settings_at = 0
T.want({ "RebuffAfterDeath", "StopMacroOnDeath", "RecoverCorpse" })
local function refresh_tank()
	-- Tank gets ready after a death as Big Brother's corpse recovery does, by the same tick.
	-- Always ready (healed and buffed) after a death before going back out.
	if T.values.RebuffAfterDeath == false then
		T.set("RebuffAfterDeath", true)
	end
	-- The old "off" left it to Tank's own two switches: the choice they amount to, read once.
	if C.S.death_from_tank and T.values.StopMacroOnDeath ~= nil and T.values.RecoverCorpse ~= nil then
		C.S.death_from_tank = nil
		if T.values.StopMacroOnDeath == false then
			C.S.death = T.values.RecoverCorpse and C.DEATH_BODY_KEEP or C.DEATH_KEEP
		end
		C.save()
		pcall(set, "death", "value", C.S.death)
	end
	-- Tank's two switches follow the one choice: once a login, and again when it's changed. (Not while monitoring:
	-- Tank's hunting settings are put by then.)
	if not C.S.death_from_tank and not C.death_synced and C.tank.mode ~= "monitoring" then
		C.death_synced = true
		local stop = not C.death_keeps_hunting(C.S.death)
		local body = C.S.death == C.DEATH_BODY_KEEP
		if T.values.StopMacroOnDeath ~= nil and T.values.StopMacroOnDeath ~= stop then
			T.set("StopMacroOnDeath", stop)
		end
		if T.values.RecoverCorpse ~= nil and T.values.RecoverCorpse ~= body then
			T.set("RecoverCorpse", body)
		end
	end
	if not C.tank.controls or not (T.changed or os.clock() >= settings_at) then
		return
	end
	T.changed = false
	settings_at = os.clock() + 10
	if T.read() then
		-- RynthAI as the engine: Big Brother's settings into it once a login; then anything changed in RynthAI's own
		-- window shown here (and kept in step with Tank).
		local R = require("rynth")
		if R.on() then
			if not C.rynth_synced then
				C.rynth_synced = true
				R.put_all(T.values)
				if T.values.LootProfile ~= nil and T.values.LootProfile ~= "" then
					R.loot_profile(T.values.LootProfile)
				end
			else
				local back = R.read_back(T.values)
				local said = {}
				for name, v in pairs(back) do
					T.set(name, v)
					said[#said + 1] = name
				end
				if #said > 0 then
					table.sort(said)
					C.info("Picked up from RynthAI's window: %s.", table.concat(said, ", "))
				end
			end
		end
		task.sleep(1)
		T.show(set)
		T.send_fellows()
		M.send_opts()
		for _, w in ipairs({ "Prots", "Banes" }) do
			local letters = M.letters(w)
			for _, e in ipairs(M.ELEMENTS) do
				set("el_" .. w .. "_" .. e[1], "value", string.find(letters, e[1], 1, true) ~= nil)
			end
		end
		M.keep()
	end
end

-- A restock item's Low or Target, kept between 0 and 5000 (Target at least 1), and shown when `show`.
function SUP.set_item_number(key, field, n, show)
	n = math.floor(math.max(field == "target" and 1 or 0, math.min(5000, n)))
	C.S.items[key][field] = n
	C.save()
	if show and win ~= nil then
		local node = win:get("item_" .. field .. "_" .. key)
		if node ~= nil then
			node.value = tostring(n)
		end
	end
end

local function refresh_counts()
	local have = R.counts()
	for _, i in ipairs(C.all_items()) do
		local row = C.S.items[i.key]
		set("item_have_" .. i.key, "text", tostring(have[i.name]))
		set("item_have_" .. i.key, "color", not row.on and DIM or have[i.name] <= row.low and BAD or GOOD)
	end
	local free, cap = 0, 0
	for _, p in ipairs(game.inventory.packs()) do
		free, cap = free + math.max(0, (p.capacity or 0) - (p.used or 0)), cap + (p.capacity or 0)
	end
	require("deck").have, require("deck").free, require("deck").cap = have, free, cap
	stock = string.format("Tapers %d     Platinum Scarabs %d     Mana Scarabs %d     Pack space %d", have["Prismatic Taper"],
		have["Platinum Scarab"], have["Mana Scarab"], free)
end

local function show_spells()
	picked_spell = nil
	win:get("buff_spells").rows = spell_rows()
end
local function show_places()
	picked_place = nil
	win:get("places").rows = place_rows()
end

-- Built afresh, every figure in it shown again.
local function rebuild()
	if building then
		return
	end
	building = true
	local ok, err = pcall(build)
	building = false
	shown, lines_shown, counts_at, settings_at = {}, nil, 0, 0
	SUP.shown_ref = shown
	Q.changed = true
	typed.coords, L.rows = "", {}
	for k in pairs(typed) do
		typed[k] = ""
	end
	F.changed = true
	M.shown_set, my_at, A.changed, W.changed, K.changed, meta_state, Y.changed, arm_label, X.changed = nil, -100, true, true, true, "-", true, "-", true
	if not ok then
		error(err, 0)
	end
end
require("respec").changed = function() C.spawn("main", rebuild) end
require("pack").on_load = rebuild

-- Find a Setting -----------------------------------------------------------------------------------

-- Every control's words, its tab and its box, read from Big Brother's own source (the tabs' text = "...",
-- hints and box titles) and from Tank's controls shown on them: { text, page, tab, box }.
function SUP.make_index()
	local src = files.package("main.lua") or ""
	local out, page, tab, box = {}, nil, nil, nil
	local seen = {}
	local function add(text)
		if page ~= nil and text ~= "" and #text < 170 and not seen[page .. text] then
			seen[page .. text] = true
			out[#out + 1] = { text = text, page = page, tab = tab, box = box }
		end
	end
	for line in string.gmatch(src, "[^\n]+") do
		C.breathe(2)
		local pid, ptitle = string.match(line, '^%s*{ "(%w+)", "([^"]+)", function%(')
		if pid ~= nil then
			page, tab, box = pid, ptitle, nil
		elseif string.match(line, "^local function") or string.match(line, "^function") then
			page = nil
		end
		if page ~= nil then
			local b = string.match(line, 'box%("([^"]+)"')
			if b ~= nil then
				box = b
			end
			for t in string.gmatch(line, 'text = "([^"]+)"') do
				add(t)
			end
			for t in string.gmatch(line, 'hint%("([^"]+)"%)') do
				add(t)
			end
			for t in string.gmatch(line, '{ "[%w_]+", "([^"]+)" }') do
				add(t)
			end
			for name in string.gmatch(line, 'tank_?r?o?w?%("([%w_]+)"%)') do
				for _, c in ipairs(T.PAGES[name] or {}) do
					add(c[2])
				end
			end
		end
	end
	return out
end

-- Places not on a tab, found too: { words, where, what to do }.
local ELSEWHERE = {
	{ "Gear Builder: what to build towards, Make Profile, Check Selected Item, can I use it", "Progression > Gear Builder", function() GB.open() end },
	{ "Tinkering Guide: salvage, imbues, tinker chance, plan a piece, shopping list, keep salvage", "Progression > Tinkering", function() TW.open() end },
	{ "Item Scan: trade bots, chests, vendors, examine an item's properties", "Progression > Gear Builder", function() SC.open() end },
	{ "Trade Browser: search a trade bot's items, prices, points, pay with MMDs", "Loot > Trading", function() require("tradebot").open() end },
	{ "Server Lists: fellowships looking for members, leaderboards, top", "Home > This session", function() require("boards").open() end },
	{ "Cantrips I Wear: best of each, duplicates", "Progression > Gear Builder", function() require("boards").cant_open() end },
	{ "Timers: void spells, rares, drinks, surges, buffs left", "Home > This session", function() require("voidtime").open() end },
	{ "Loot Sifter: all your gear and your mules' in one list to search and filter", "Progression > Gear Builder", function() SF.open() end },
	{ "Characters' Packs: which of your characters has an item, mules, inventory, search every pack", "Conquest > Bank and Characters", function() require("holdings").open() end },
	{ "Outfit Suggestions: best gear from worn, packs and mules; pieces worth tinkering", "Progression > Gear Builder", function() OF.open() end },
	{ "Never Loot: cantrips, weapon types, names never picked up", "Loot > Never Loot", function() SUP.open_never() end },
	{ "Hunt where you stand: Route none, no route, stand still, don't walk", "Nav > Hunting route (Route: none)", function() SUP.page("nav"); C.say("Find: on the Nav tab, Hunting route: set Route to \"none (hunt where you stand)\", or untick Walk the route while hunting.") end },
	{ "Always Loot ticks: legendary, sets, rules on top of your loot file", "Loot > Always Loot", function() open_ticks() end },
	{ "Lil Brother: the on-screen panel", "Home > Lil Brother", function() SUP.show_lil() end },
	{ "Why? Why isn't it hunting? Debug", "Settings > Extra Settings", function() WY.open() end },
	{ "What's New, version", "Settings", function() SUP.clicks.whats_new() end },
	{ "Bugs? Contact Me! Collect Logs, CyberChrist", "Settings", function() SUP.clicks.contact() end },
}
SUP.found = {}
-- The list, made once, a little each frame (reading all of main.lua at once is more than one frame may take).
SUP.index_state = nil
function SUP.ready_index()
	if SUP.index_state ~= nil then
		return
	end
	SUP.index_state = "making"
	C.spawn("main", function()
		-- Begun in a frame of its own.
		task.sleep(0)
		local okx, idx = pcall(SUP.make_index)
		SUP.index = okx and idx or {}
		-- An empty list is tried again at the next search.
		SUP.index_state = #SUP.index > 0 and "ready" or nil
		if SUP.index_state == nil then
			SUP.search_wanted = nil
			set_rows("search_results", { { "Couldn't read the list of settings. Try again, or tell CyberChrist.", "" } })
		end
		if SUP.search_wanted ~= nil and SUP.index_state == "ready" then
			local q = SUP.search_wanted
			SUP.search_wanted = nil
			SUP.find(q)
		end
	end)
end
local find_now
-- What is typed is looked for in a task, once the list is ready; a newer word replaces an older one.
function SUP.find(q)
	if SUP.index_state ~= "ready" then
		SUP.search_wanted = q
		SUP.ready_index()
		set_rows("search_results", { { "Getting the list ready...", "" } })
		return
	end
	SUP.search_n = (SUP.search_n or 0) + 1
	local n = SUP.search_n
	C.spawn("main", function()
		task.sleep(150)
		if n == SUP.search_n then
			find_now(q)
		end
	end)
end
local function find_setting(q)
	SUP.find(q)
end
find_now = function(q)
	local words = {}
	for w in string.gmatch(string.lower(q or ""), "%S+") do
		words[#words + 1] = w
	end
	local rows, found = {}, {}
	if #words == 0 then
		SUP.found = found
		set_rows("search_results", rows)
		return
	end
	-- How many of the words it has (all of them first; then the most).
	local function score(text)
		text = string.lower(text)
		local n = 0
		for _, w in ipairs(words) do
			if string.find(text, w, 1, true) then
				n = n + 1
			end
		end
		return n
	end
	local function hit(text)
		return score(text) == #words
	end
	for _, e in ipairs(ELSEWHERE) do
		if hit(e[1] .. " " .. e[2]) then
			rows[#rows + 1] = { { text = (string.gsub(e[1], ":.*", "")), color = ACCENT }, e[2] }
			found[#found + 1] = { go = e[3] }
		end
	end
	for _, e in ipairs(SUP.index or {}) do
		C.breathe(0.5)
		if #rows >= 40 then
			break
		end
		if hit(e.text .. " " .. (e.box or "") .. " " .. e.tab) then
			rows[#rows + 1] = { e.text, e.tab .. (e.box and (" > " .. e.box) or "") }
			found[#found + 1] = { page = e.page, box = e.box, text = e.text }
		end
	end
	if #rows == 0 and #words > 1 then
		-- None has every word: those with the most of them.
		local best = {}
		for _, e in ipairs(SUP.index or {}) do
			C.breathe(0.5)
			local n = score(e.text .. " " .. (e.box or "") .. " " .. e.tab)
			if n > 0 then
				best[#best + 1] = { n = n, e = e }
			end
		end
		table.sort(best, function(a, b) return a.n > b.n end)
		for i = 1, math.min(20, #best) do
			local e = best[i].e
			rows[#rows + 1] = { e.text, e.tab .. (e.box and (" > " .. e.box) or "") }
			found[#found + 1] = { page = e.page, box = e.box, text = e.text }
		end
	end
	if #rows == 0 then
		rows[1] = { "Nothing found. Try another word.", "" }
	end
	SUP.found = found
	set_rows("search_results", rows)
end

-- What the window does -----------------------------------------------------------------------------

-- Cancel (each tab's): that tab's own thing. Cancel All (Home tab), Lil Brother's Cancel, Alt+Shift+X and /bb
-- cancel: everything.
local cancel_all
-- A tab's Cancel where nothing more particular is meant (Travel, Resupply, Mule, the body, Enlighten...): Big
-- Brother's own job under way (only one runs at a time), else a buff run.
local function cancel()
	B.queue = {}
	if QS.running ~= nil then
		QS.stop()
		pcall(SO.stop_all, "cancelled")
		C.cancel()
		C.say("Stopping the quest script.")
		return
	end
	if C.cancel() then
		C.say("Cancelling.")
		return
	end
	T.act("cancel_buff", nil, function(was)
		C.say(was and "Buffing cancelled." or "Nothing to cancel. To stop hunting, press Stop Hunting.")
	end)
end
-- The Buffs tab's Cancels: buffing, and only buffing (your own buff run, and buffing other players); a quest, a
-- trip or the hunting goes on.
function SUP.cancel_buffs()
	local queued = #B.queue > 0
	B.queue = {}
	local mine = C.job ~= nil and string.find(C.job, "buffing ", 1, true) == 1
	if mine then
		C.cancel("buffing cancelled")
	end
	T.act("cancel_buff", nil, function(was)
		C.say((was or mine or queued) and "Buffing cancelled." or "No buffing to cancel.")
	end)
end
-- The Dailies, Quests and Guide Me Cancels: the quest (its script, Lazy Mode's daily, the trip to it); the hunting and
-- buffing go on.
function SUP.cancel_quest()
	local any = false
	if QS.running ~= nil then
		pcall(QS.stop)
		pcall(SO.stop_all, "cancelled")
		any = true
	end
	if Z.on then
		pcall(Z.stop)
		any = true
	end
	if SUP.guiding ~= nil then
		SUP.guiding = nil
		pcall(MK.clear_arrow)
		any = true
	end
	if C.job ~= nil and not string.find(C.job, "buffing ", 1, true) then
		C.cancel("quest cancelled")
		any = true
	end
	C.say(any and "Stopping the quest." or "No quest to cancel.")
end
-- Cancel All (Home tab): everything stops. Big Brother's job, buffing, Lazy Mode, Guide Me, the arrow, and Tank:
-- following, hunting and monitoring.
local cancel_all_at = -100
function cancel_all()
	B.queue = {}
	-- Pressed again and again: one round of asking Tank is enough (Pyreal allows 20 service calls a second).
	local again = os.clock() - cancel_all_at < 3
	cancel_all_at = os.clock()
	SUP.guiding = nil
	-- Everything that runs for a while, stopped (C.halt): loops, the John Loop, After enlightening, callouts.
	C.halt("cancel all")
	require("hold").let_go("you pressed Cancel")
	pcall(function() LP.stop() end)
	pcall(function() require("johnloop").stop() end)
	pcall(function() Z.stop() end)
	pcall(QS.stop)
	pcall(SO.stop_all, "cancelled")
	C.cancel()
	MK.clear_arrow()
	pcall(function() nav.stop() end)
	-- RynthAI: stopped at once (Big Brother's summoning and debuffing with it), and with Tank covering for it too.
	pcall(function()
		local R = require("rynth")
		R.mode, R.paused, R.dunhunt = "stopped", false, false
	end)
	T.expect = { mode = "stopped", till = os.clock() + 20 }
	pcall(SUP.labels)
	if again then
		return
	end
	C.spawn("main", function()
		C.wait_for(function() return C.job == nil end, 8)
		T.ask("bb_do", { what = "cancel_buff" })
		T.ask("bb_do", { what = "unfollow" })
		local ok, why = T.ask("bb_do", { what = "stop" })
		-- And every one of Pyreal's own features (RynthAI's fighting, buffing, healing, looting, following), the ones
		-- you turned on in its window too: Cancel is everything.
		local off = {}
		pcall(function() off = require("pyauto").clear_all() end)
		if #off > 0 then
			C.say("Turned off RynthAI's %s.", table.concat(off, ", "))
		end
		C.ask_tank()
		T.changed = true
		if ok then
			C.toast("Cancelled everything: Tank stopped (no hunting, monitoring or following) and Big Brother idle.")
		else
			C.toast("Cancelled Big Brother's work. Tank didn't answer: %s.", why)
		end
	end)
end

local function page(name)
	if PAGE[name] ~= nil then
		win:get("tabs").selected = PAGE[name]
	end
	win:show()
	SUP.main_open = true
end
SUP.page = page
local function go(name)
	return function() page(name) end
end
local function restock()
	R.reset()
	C.spawn("main", R.trip, "you asked")
end
-- Hunt Now, unless something would leave the character standing there to die: then why, and how to fix it.
-- Pressed again within 10 seconds, it hunts anyway.
local function hunt()
	if T.hunt_label() ~= "Stop Hunting" then
		local why = WY.preflight()
		if why ~= nil and os.clock() - (SUP.warned_hunt or -100) > 10 then
			SUP.warned_hunt = os.clock()
			C.say("Not hunting yet: %s. (Press Hunt Now again within 10 seconds to hunt anyway. Settings > Extra Settings > Why? shows everything.)", why)
			return
		end
	end
	T.hunt()
	pcall(SUP.labels)
end
local function monitor()
	T.monitor()
	pcall(SUP.labels)
end
local function refresh_buffs() T.act("buff") end
local function full_buff() T.act("buff", { all = true }) end
local function rejoin() F.join("you asked") end
local function recover_body()
	if C.job ~= nil then
		C.say("Busy with %s. Press Cancel first.", C.job)
		return
	end
	C.S.body_deaths = 0
	C.spawn("main", D.recover, true)
end
local function bank(way)
	return function()
		local line = R.bank_command(way, currency, typed.bank_amount)
		if line ~= nil then
			P.run(line)
		end
	end
end
local function say(line)
	return function()
		local ok, why = C.type(line)
		if not ok then
			C.say("%s.", tostring(why))
		end
	end
end
local function route(verb, word)
	return function()
		T.act("route", { verb = verb, word = type(word) == "function" and word() or word })
	end
end
local function follow(name, hunt)
	if name == nil and game.selection() == nil then
		C.say("Click a member in the list, or a player in the game, first.")
		return
	end
	T.act("follow", { name = name, hunt = hunt })
end
-- The portals learned.
local picked_portal = nil
local function where(p)
	local n, e = V.coords(p)
	if n ~= nil then
		return string.format("%.1f%s %.1f%s", math.abs(n), n < 0 and "S" or "N", math.abs(e), e < 0 and "W" or "E")
	end
	return W.block(p) == R.MARKET and "Marketplace" or "indoors"
end
local function refresh_portals()
	local rows = {}
	for i, k in ipairs(W.list()) do
		-- (A window's text is limited: the rest are found by name.)
		if i > 200 then
			break
		end
		rows[i] = { k.name, where(k.from), k.to and where(k.to) or "not known yet" }
	end
	set("scan_status", "text", W.scan_words())
	set("portal_scan", "text", W.scan ~= nil and "Stop Scan" or "Scan Portals")
	set_rows("portals", rows)
end

local go_found
-- Travels to a waypoint: { place, words }; `missing` is said when there is none.
local function go_to(w, missing)
	if w == nil then
		C.say(missing)
		return
	end
	Q.travel(w.place, w.words)
end
-- What the name typed on the Nav tab found, and the row picked.
local found_row, searching = nil, 0
local function search(text)
	local extra = {}
	for _, p in ipairs(C.S.places) do
		table.insert(extra, { name = p.name, kind = "Saved", where = "", place = p.place })
	end
	for _, k in ipairs(W.list()) do
		table.insert(extra, { name = W.short(k.name), kind = "Portal", learned = true, where = "portal, " .. where(k.from), place = k.to or { portal = k } })
	end
	for _, e in ipairs(Q.list()) do
		local place = e.npc or e.spot
		if place ~= nil then
			table.insert(extra, { name = e.name, kind = "Daily", where = e.who, place = place })
			if e.npc ~= nil and e.who ~= "" then
				table.insert(extra, { name = string.match(e.who, "^([^,]+)"), kind = "Daily", where = e.name, place = e.npc, who = true })
			end
		end
	end
	return L.search(text, extra)
end
local function show_found()
	local rows = {}
	for i, p in ipairs(L.rows) do
		rows[i] = { p.name, p.kind, p.where }
	end
	win:get("found").rows = rows
	win:get("found").selected = #rows > 0 and (found_row or 1) or nil
end
-- Looked for once the player stops typing.
local function look()
	searching = searching + 1
	local mine = searching
	C.spawn("main", function()
		task.sleep(350)
		if mine ~= searching then
			return
		end
		found_row = nil
		local text = typed.coords
		local place, words = V.read(text)
		L.rows = place == nil and search(text) or {}
		show_found()
		set("found_status", "text", place ~= nil and ("Press Go to travel to " .. words)
			or #string.gsub(text, "%s", "") < 2 and "Type a town, dungeon, shop or person"
			or #L.rows == 0 and "Nothing by that name. Places made for Conquest show once you have seen or saved them."
			or string.format("%d found. Click one, then Go.", #L.rows))
	end)
end
go_found = function(i)
	local p = L.rows[i]
	if p == nil then
		C.say("Nothing found by that name.")
		return
	end
	local g = p.place
	local person = p.kind == "NPC" or p.kind == "Shop" or p.kind == "In sight" or p.who
	Q.travel({ cell = g.cell, x = g.x, y = g.y, z = g.z, ns = g.ns, ew = g.ew, at = p.at, portal = g.portal }, p.name .. (p.kind == "Dungeon" and " (the entrance)" or ""),
		person and p.name or nil)
end
V.on_waypoint = function(w)
	if not C.loaded or not C.S.auto_waypoint then
		return
	elseif C.job ~= nil then
		C.say("Waypoint %s: busy with %s. Press Cancel, then Go to Waypoint on the Nav tab.", w.words, C.job)
		return
	end
	go_to(w)
end
local function edit_buff(how)
	return function()
		if picked_buff == nil then
			C.say("Click a buff in the list first.")
			return
		end
		T.act("buff_edit", { how = how, family = picked_buff }, function(said)
			C.info("Tank: %s.", tostring(said))
			my_at = -100
		end)
	end
end
local reset_asked = -100

-- Skill Goals from the item last checked: the first skill number it asks that you don't reach (or the first).
local function goal_from_item()
	local l = GB.last_needs
	if l == nil and GB.last_lore ~= nil then
		l = { name = GB.last_lore.name, list = { { skill = "Arcane Lore", need = GB.last_lore.lore, base = false, what = "activate", ok = false } } }
	end
	if l == nil then
		C.say("Select an item and press Check Selected Item (here, or in the Gear Builder).")
		return
	end
	if #l.list == 0 then
		C.say("Skill Goals: %s asks no skill number.", tostring(l.name))
		return
	end
	local pick = l.list[1]
	for _, n in ipairs(l.list) do
		if not n.ok then
			pick = n
			break
		end
	end
	GL.skill, GL.target, GL.base, GL.item = pick.skill, pick.need, pick.base, { name = tostring(l.name), what = pick.what }
	set("goal_skill", "options", GL.names())
	set("goal_skill", "value", GL.skill)
	set("goal_target", "value", tostring(GL.target))
	set("goal_base", "value", GL.base)
	SUP.goals_at = -100
	local others = {}
	for _, n in ipairs(l.list) do
		if n ~= pick then
			others[#others + 1] = string.format("%s%s %d%s", n.base and "base " or "", n.skill, n.need, n.ok and " (you have it)" or "")
		end
	end
	C.say("Skill Goals: %s%s %d, to %s %s.%s", GL.base and "base " or "", GL.skill, GL.target, pick.what, tostring(l.name),
		#others > 0 and (" It also asks " .. table.concat(others, ", ") .. ".") or "")
end

-- A callout just made (or found) from Dailies or the Quests tab: selected in Callouts, its name and words in the boxes
-- to change, and said.
local function callout_added(r, i, new)
	SUP.cl_pick = i
	shown["main.cl_list.selected"] = i
	CO.changed = true
	typed.cl_name, typed.cl_words, typed.cl_steps = r.name or "", r.words or "", r.steps or ""
	set("cl_name", "value", typed.cl_name)
	set("cl_words", "value", typed.cl_words)
	set("cl_steps", "value", typed.cl_steps)
	pcall(function() win:get("cl_list").selected = i end)
	if new then
		C.say("Callouts: %s added, answering to \"%s\". Change the words under Conquest > Callouts and Save; tick Answer callouts in chat to listen.", r.name, r.words)
	else
		C.say("Callouts: %s is already a callout (answering to \"%s\"): selected under Conquest > Callouts.", r.name, r.words or "")
	end
end

local CLICKS = {
	hunt_toggle = hunt, hunt_toggle2 = hunt, p_hunt = hunt,
	monitor_toggle = monitor, monitor_toggle2 = monitor, p_monitor = monitor,
	buff_refresh = refresh_buffs, buff_refresh2 = refresh_buffs,
	buff_full = full_buff, buff_full2 = full_buff, p_buff = full_buff,
	restock_now = restock, restock_now2 = restock, p_restock = restock,
	cancel_all = cancel_all, cancel = cancel, cancel2 = SUP.cancel_buffs, cancel3 = cancel, cancel4 = SUP.cancel_buffs, cancel5 = cancel, cancel6 = SUP.cancel_quest, cancel7 = cancel, cancel8 = cancel, cancel9 = SUP.cancel_quest, cancel10 = SUP.cancel_quest, cancel11 = cancel, p_cancel = cancel_all,
	go_restock = go("restock"), go_restock_w = go("restock"), go_loot = go("loot"), go_loot_w = go("loot"),
	go_hunt = go("hunt"), go_fellow = go("fellow"), go_settings = go("settings"), p_dashboard = go("home"),
	w_hunt = go("hunt"), w_loot = go("loot"), w_supplies = go("restock"), w_nav = go("nav"), w_conquest = go("conquest"), w_fellow = go("fellow"), w_settings = go("settings"),
	w_gear = function() GB.open() end,
	open_portable = function() SUP.toggle_lil() end,
	rn_ok = function()
		pcall(function() SUP.rynth_note:close() end)
	end,
	rn_tank = function()
		pcall(function() SUP.rynth_note:close() end)
		local R = require("rynth")
		set("engine", "value", R.TANK)
		C.spawn("engine", function() R.choose(R.TANK) end)
	end,
	p_compact = function() SUP.toggle_compact() end,
	p_next = function() SUP.quest_next() end,
	why_open = function() WY.open() end,
	tank_more = function() TMORE.open() end, tank_more2 = function() TMORE.open() end, vitals_open = function() VW.open() end,
	mule_add = function()
		local ok, said = MU.add(typed.mule_name)
		C.say("Mules: %s.", said)
		if ok then
			typed.mule_name = ""
			set("mule_name", "value", "", "")
			-- The mule just added is the one picked: its ticks below are its own.
			SUP.mule_i, MU.changed = MU.last_added, true
		end
	end,
	mule_add_sel = function()
		local ok, said = MU.add_selected()
		C.say("Mules: %s.", said)
		if ok then
			SUP.mule_i, MU.changed = MU.last_added, true
		end
	end,
	mule_here = function() C.say("Mules: %s.", select(2, MU.here(SUP.mule_i or 0))) end,
	mule_remove = function()
		C.say("Mules: %s.", select(2, MU.remove(SUP.mule_i or 0)))
		SUP.mule_i = nil
	end,
	mule_up = function()
		local m = MU.list()
		local i = SUP.mule_i or 0
		if m[i] == nil then
			C.say("Mules: pick a mule in the list first.")
		elseif i > 1 then
			table.insert(m, 1, table.remove(m, i))
			pcall(function() store.world.bigbrother_mules = m end)
			MU.changed, SUP.mule_i = true, 1
			C.say("Mules: %s is tried first now.", m[1].name)
		end
	end,
	mule_keep = function() C.say("%s.", select(2, MU.mark_selected("keep"))) end,
	mule_junk = function() C.say("%s.", select(2, MU.mark_selected("junk"))) end,
	mule_mine = function() C.say("%s.", select(2, MU.mark_selected("mine"))) end,
	mule_unmark = function() C.say("%s.", select(2, MU.mark_selected(nil))) end,
	mule_run = function() C.spawn("mule", MU.run, "you asked") end,
	mule_everything = function() C.say("Mules: %s.", select(2, MU.set_takes(SUP.mule_i or 0, nil))) end,
	update_check2 = function()
		SUP.clicks.update_check()
	end,
	update_check = function()
		C.spawn("update", function()
			local fresh, no_live = require("live").check(true)
			if fresh == false then
				C.say("Live info is up to date.")
			elseif fresh == nil and C.S.live_on ~= false then
				C.say("%s", no_live)
			end
			local tag, why = UP.check(true)
			if why ~= nil then
				C.say("%s", why)
			elseif not UP.behind() then
				C.say("%s", UP.status)
			end
		end)
	end,
	cancel12 = cancel, cancel13 = cancel, cancel14 = function()
		SO.set(false)
		pcall(SO.stop_all, "cancelled")
		pcall(function() require("qscript").stop() end)
		cancel()
	end,
	so_add = function()
		C.spawn("society", function()
			require("retail").load()
			SO.add_dailies()
		end)
	end,
	so_hand = function()
		C.spawn("society", SO.hand_in)
	end,
	so_promote = function()
		C.spawn("society", SO.promote)
	end,
	so_next = function()
		C.spawn("society", SO.do_next)
	end,
	so_all = function()
		C.spawn("society", SO.do_all)
	end,
	so_q_do = function()
		local it = SO.picked_quest(SUP.so_shown, SUP.so_pick)
		C.spawn("society", function() SO.do_quest(it) end)
	end,
	so_q_guide = function()
		local it = SO.picked_quest(SUP.so_shown, SUP.so_pick)
		if it == nil then
			C.say("Society: pick a quest in the list first.")
			return
		end
		RQ.picked, SUP.rq_step, RQ.changed = it.q, 1, true
		page("quests")
		pcall(rq_show_quest)
	end,
	so_q_spot = function()
		local it = SO.picked_quest(SUP.so_shown, SUP.so_pick)
		if it == nil then
			C.say("Society: pick a quest in the list first.")
			return
		end
		if Q.find(it.key) == nil then
			pcall(SO.add_dailies)
		end
		Q.chosen = it.key
		Q.set_spot()
		SO.changed = true
	end,
	so_mark = function()
		SO.mark_now()
	end,
	so_unmark = function()
		SO.unmark()
	end,
	so_test = function()
		C.spawn("society", function()
			require("retail").load()
			local s, n = SO.mine()
			if s == nil then
				SO.go_quest((C.S.so_join or C.S.so_society or SO.NAMES[1]) .. " Initiation")
			else
				local r = SO.rank_of(n)
				if r.test ~= nil then
					SO.go_quest(r.test)
				else
					C.say("Society: you're a Master; there's no test left.")
				end
			end
		end)
	end,
	so_log = function()
		local log = C.S.so_log or {}
		if #log == 0 then
			C.say("Society: no hand-ins logged yet.")
			return
		end
		for i = math.max(1, #log - 9), #log do
			local h = log[i]
			C.say("Society hand-in %s: %d ribbons, rank %d to %d (+%d)%s", os.date("%b %d %H:%M", h.at), h.gave or 0, h.from or 0, h.to or 0,
				(h.to or 0) - (h.from or 0), h.said and (". " .. h.said) or "")
		end
	end,
	rb_save = function()
		local ok, n = RB.save_set(typed.rb_set_name)
		if ok then
			C.say("After enlightening: \"%s\" saved, %d pieces. Choose it under Put this gear on.", typed.rb_set_name, n)
			local prs = require("printout").names()
			set("pr_set", "options", prs, table.concat(prs, "\n"))
			local opts = RB.set_names()
			set("rb_set", "options", opts, table.concat(opts, "\n"))
		else
			C.say("After enlightening: %s.", tostring(n))
		end
	end,
	rb_drop = function()
		local pick = C.S.rb_set
		if pick == nil or pick == RB.WORN or not RB.remove_set(pick) then
			C.say("After enlightening: choose a saved set under Put this gear on first.")
			return
		end
		C.S.rb_set = RB.WORN
		C.save()
		local opts = RB.set_names()
		set("rb_set", "options", opts, table.concat(opts, "\n"))
		set("rb_set", "value", RB.WORN)
		C.say("After enlightening: \"%s\" removed.", pick)
	end,
	rb_go = function()
		if RB.running then
			C.say("After enlightening is running already.")
			return
		end
		C.spawn("after enlightening", function() RB.run("you asked") end)
	end,
	en_buy = function()
		C.spawn("enlighten", function()
			AU.load()
			EN.buy("you asked")
		end)
	end,
	en_go = function()
		-- Can't be undone: the first press asks, a second within 10 seconds goes.
		if SUP.en_armed == nil or os.clock() - SUP.en_armed > 10 then
			SUP.en_armed = os.clock()
			C.toast("Enlighten Now takes you back to level 1, without your luminance and auras. Press it again within 10 seconds to go.")
			EN.status = "Enlightenment: press Enlighten Now again within 10 seconds to go."
			EN.changed = true
			return
		end
		SUP.en_armed = nil
		C.spawn("enlighten", function()
			AU.load()
			EN.run("you asked")
		end)
	end,
	en_arrow = function()
		if MK.arrow(EN.PORTAL, "Temple of the Font portal (Deru Tree, Viridian Rise)") then
			C.say("The arrow points at the Temple of the Font portal by the Deru Tree on the Viridian Rise.")
		else
			C.say("Pyreal can't draw the arrow here.")
		end
	end,
	body_to = function()
		local b, label = picked_body()
		if b ~= nil then
			MK.arrow(b.at, label)
			Q.travel(b.at, label)
		end
	end,
	body_arrow = function()
		local b, label = picked_body()
		if b ~= nil and not MK.arrow(b.at, label) then
			C.say("Pyreal can't draw the arrow here.")
		end
	end,
	body_marks = function()
		local n, any = 0, false
		for _, d in ipairs(DQ.deaths()) do
			if d.body ~= nil and not d.body.opened then
				n = n + 1
				any = MK.mark(d.body.at, "Your body (" .. d.when .. ")", "#D9534F") or any
				any = MK.map({ d.body.at }, "Your body (" .. d.when .. ")") or any
			end
		end
		if n == 0 then
			C.say("No unopened bodies known.")
		else
			C.say(any and "Marked %d bodies (on the map, only those outdoors). Clear Marks on the Quests tab takes them down." or "Pyreal can't draw marks here.", n)
		end
	end,
	dafuq_apply = function()
		local tip = DQ.advice()
		if tip == nil or tip.pct == nil then
			C.say("DAFUQ: nothing to set from your last deaths%s", tip and (": " .. tip.text) or ".")
			return
		end
		C.S.bb_escape, C.S.bb_escape_pct, C.S.bb_escape_times = true, tip.pct, tip.times
		C.save()
		set("bb_escape", "value", true)
		set("bb_escape_pct", "value", tip.pct)
		set("bb_escape_times", "value", tip.times)
		DQ.changed = true
		pcall(SUP.show_dafuq)
		C.say("Get out of a fight I'm losing: on, at %d%%, %d time%s in 2 minutes (%s).", tip.pct, tip.times, tip.times == 1 and "" or "s", C.S.bb_escape_how or "/ls")
	end,
	dafuq_newer = function() SUP.dq_i = SUP.dq_i - 1; pcall(SUP.show_dafuq) end,
	dafuq_older = function() SUP.dq_i = SUP.dq_i + 1; pcall(SUP.show_dafuq) end,
	dafuq_print = function()
		for _, l in ipairs(DQ.text(SUP.dq_i)) do
			if l ~= "" then
				chat.print(l)
			end
		end
	end,
	dafuq_save = function()
		local name, why = DQ.save(SUP.dq_i)
		C.say(name and ("DAFUQ saved as %s in %%APPDATA%%\\Pyreal\\plugin-data\\com.cyberchrist.bigbrother.") or "Couldn't save it: %s.", name or why)
	end,
	stalk_test = function()
		C.spawn("main", function()
			local ok, where = pcall(SK.where)
			C.say("Stalk Me Mode would answer: \"I'm %s.\"", ok and where or tostring(where))
			if C.S.stalk_way ~= false then
				C.say("And: \"%s\"", SK.way_line())
			end
		end)
	end,
	bb_reload = function()
		C.say("Reloading Big Brother...")
		local ok, why = C.type(C.RELOAD)
		if not ok then
			C.say("Pyreal didn't take it (%s). Type %s in chat.", tostring(why), C.RELOAD)
		end
	end,
	bb_fallback_here = function()
		local p = game.player.position
		if p == nil or p.cell == nil then
			C.say("Stand where you want to hunt instead first.")
			return
		end
		C.S.bb_fallback = { cell = p.cell, x = p.x, y = p.y, z = p.z }
		C.save()
		C.say("Big Brother Mode: your fallback spot is here. Somewhere easier than your usual spot, like the Crater Village dragons.")
	end,
	moved_export = function()
		C.spawn("moved", function()
			local ok, name, n = pcall(require("moved").export)
			if not ok then
				C.say("Export failed: %s", tostring(name))
			elseif n == 0 then
				C.say("Nothing seen yet that Conquest has moved.")
			else
				C.say("%d things Conquest has moved are in %s, in Big Brother's data folder. Send it to CyberChrist to have them put right for everyone.", n, name)
			end
		end)
	end,
	portal_export = function()
		local ok, name, n = pcall(W.export)
		C.say(ok and "Exported %d portals to %s in Big Brother's data folder. Send it to CyberChrist to share them with everyone." or "Export failed: %s",
			ok and n or tostring(name), name)
	end,
	why_hunt = function() WY.open() end,
	ls_tie_here = function()
		require("travel").learn_tie()
		C.say("Noted: your Lifestone Recall spell comes here. This only tells Big Brother where the spell goes; it ties nothing. To change where it goes, cast Lifestone Tie by another lifestone. Portal recalls go by the portal you tied, not by this.")
	end,
	ess_drop = function() C.spawn("essences", function() require("summon").drop_now() end) end,
	lq_open = open_ticks,
	nv_open = function() SUP.open_never() end,
	nv_close = function()
		if SUP.never ~= nil then
			SUP.never:close()
			SUP.never = nil
		end
	end,
	pr_item = function() require("printout").selected() end,
	loot_print = function() require("printout").selected() end,
	pr_go = function() require("printout").set(SUP.pr_set) end,
	pr_keep = function()
		local ok, n = RB.save_set(typed.pr_name)
		if not ok then
			C.say("Not saved: %s.", tostring(n))
			return
		end
		C.say("Set \"%s\" saved, %d pieces.", typed.pr_name, n)
		SUP.pr_set = string.gsub(string.gsub(typed.pr_name, "^%s+", ""), "%s+$", "")
		local opts = require("printout").names()
		set("pr_set", "options", opts, table.concat(opts, "\n"))
		set("pr_set", "value", SUP.pr_set)
		opts = RB.set_names()
		set("rb_set", "options", opts, table.concat(opts, "\n"))
	end,
	gear_open = function() GB.open() end,
	rd_check = function() SUP.rd_run("check") end,
	rd_around = function() SUP.rd_run("around") end,
	rd_where = function() SUP.rd_run("where") end,
	rd_armor = function() SUP.rd_run("armor") end,
	rd_go = function() SUP.rd_go() end,
	rd_book = function() require("bestiary").save_list() end,
	rd_spot_go = function() SUP.rd_spot_go() end,
	rd_spot_save = function()
		local ok, why = require("spots").save_here()
		C.say("Spot hunts: %s.", why)
		SUP.RD.changed = true
	end,
	tinker_open = function() TW.open() end,
	scan_open = function() SC.open() end,
	outfit_open = function() OF.open() end,
	sifter_open = function() SF.open() end,
	sifter_home = function() SF.open() end,
	goal_last = function()
		goal_from_item()
	end,
	goal_check = function()
		C.spawn("goals", function()
			GB.check_selected()
			if GB.last_needs == nil or game.selection() == nil or GB.last_needs.name ~= game.selection().name then
				C.say("Skill Goals: %s", GB.status or "select an item first")
				return
			end
			goal_from_item()
		end)
	end,
	lq_close = function()
		if SUP.ticks ~= nil then
			SUP.ticks:close()
			SUP.ticks = nil
		end
	end,
	item_pick = function()
		local o = game.selection()
		if o == nil or (o.name or "") == "" then
			C.say("Select the item first: click it in your pack or in the vendor's window.")
			return
		end
		typed.new_item = o.name
		set("new_item", "value", o.name)
	end,
	item_add = function()
		local name = string.match(typed.new_item or "", "^%s*(.-)%s*$")
		if name == "" then
			C.say("Type the item's name first, exactly as the vendor sells it.")
			return
		end
		for _, i in ipairs(C.all_items()) do
			if string.lower(i.name) == string.lower(name) then
				C.say("%s is on the list already.", i.name)
				return
			end
		end
		-- A key of letters only: x, then the count in letters.
		local n, key = (C.S.item_count or 0) + 1, ""
		C.S.item_count = n
		repeat
			key = string.char(97 + (n - 1) % 26) .. key
			n = math.floor((n - 1) / 26)
		until n == 0
		key = "x" .. key
		table.insert(C.S.extra_items, { key = key, name = name })
		C.S.items[key] = { on = true, low = 10, target = 50, from = C.DEFAULT_FROM }
		C.save()
		typed.new_item = ""
		C.say("Added %s: bought at 10 or under, up to 50, from your default vendor. Change those on Supplies.", name)
		C.spawn("main", rebuild)
	end,
	vendor_take = function()
		local o = game.selection()
		local p = o and o.position
		if o == nil or (o.name or "") == "" or p == nil then
			C.say("Select the vendor in the game first, standing by them.")
			return
		end
		local v = { name = o.name, place = { cell = p.cell, x = p.x, y = p.y, z = p.z } }
		for i, w in ipairs(C.S.vendors) do
			if w.name == o.name then
				C.S.vendors[i] = v
				C.save()
				C.say("%s: where they stand is updated.", o.name)
				C.spawn("main", rebuild)
				return
			end
		end
		table.insert(C.S.vendors, v)
		C.save()
		C.say("Added %s as a vendor. Pick them as an item's From, or press Make Default.", o.name)
		C.spawn("main", rebuild)
	end,
	vendor_default = function()
		local v = R.vendors()[SUP.vendor or 0]
		if v == nil then
			C.say("Click a vendor in the list first.")
			return
		end
		C.S.vendor = v.name
		C.save()
		C.say("%s is now the default vendor.", v.name)
		C.spawn("main", rebuild)
	end,
	vendor_remove = function()
		local v = R.vendors()[SUP.vendor or 0]
		if v == nil then
			C.say("Click a vendor in the list first.")
			return
		elseif v.builtin or v.name == C.DEFAULT_VENDOR and not v.place then
			C.say("%s comes with Big Brother and stays.", v.name)
			return
		end
		for i, w in ipairs(C.S.vendors) do
			if w.name == v.name then
				table.remove(C.S.vendors, i)
				break
			end
		end
		if C.S.vendor == v.name then
			C.S.vendor = C.DEFAULT_VENDOR
		end
		C.save()
		SUP.vendor = nil
		C.say(v.name == C.DEFAULT_VENDOR and "%s: back to where Big Brother knows them." or "%s removed. Items bought from them now come from the default vendor.", v.name)
		C.spawn("main", rebuild)
	end,
	follow_start = function() follow(member) end,
	follow_hunt = function() follow(member or C.tank.following, true) end,
	unfollow = function() T.act("unfollow") end,
	wand = function() T.act("wand") end,
	weapon_take = function() T.act("weapon_take") end,
	ammo_take = function() T.act("ammo_take") end,
	offhand_take = function() T.act("offhand_take") end,
	slap = function()
		local on = not T.values.BBSlap
		T.set("BBSlap", on)
		set("slap", "text", on and "Bitch Slap Mode: On" or "Bitch Slap Mode: Off")
	end,
	body_go = recover_body, body_go2 = recover_body,
	audit = A.start, audit_save = A.export,
	loot_now = function() T.act("loot") end,
	my_never = edit_buff("never"), my_cast = edit_buff("cast"), my_remove = edit_buff("remove"),
	my_add = function()
		T.act("buff_edit", { how = "add", family = typed.add_buff }, function(said)
			C.say("Tank: %s.", tostring(said))
			my_at = -100
		end)
	end,
	no_buff = function() T.act("no_buff") end,
	bot_set = function() T.act("buffbot_set") end,
	bot_go = function() T.act("buffbot_go") end,
	set_new = function() M.new(typed.set_name) end,
	set_delete = M.delete,
	bank_deposit = bank("d"), bank_withdraw = bank("w"),
	bank_stack_now = function()
		C.spawn("main", function()
			local ok, said = R.stack()
			C.say(ok and "Stacking items of the same name." or ("Could not stack: %s."), tostring(said))
		end)
	end,
	fellow_now = rejoin, fellow_now2 = rejoin, p_rejoin = rejoin, fellow_list = F.list,
	buff_selected = B.selected,
	xp_reset = P.reset_xp,
	whats_new = function()
		local ok, text = pcall(files.package, "whatsnew.txt")
		if not ok or text == nil then
			C.say("The list of releases is missing.")
			return
		end
		local rows, size = {}, 0
		for line in string.gmatch(text, "[^\r\n]+") do
			local head = string.match(line, "^#%s*(.+)$")
			-- A window holds 64 KB of text: the newest releases, as many as fit with room to spare.
			-- (Cut inside a release too: one long one went past it.)
			size = size + #line + 8
			if head ~= nil and size > 40000 or size > 48000 then
				rows[#rows + 1] = { "" }
				rows[#rows + 1] = { { text = "Older releases: on the GitHub releases page, and in whatsnew.txt in Big Brother's folder.", color = DIM } }
				break
			end
			if head ~= nil then
				if #rows > 0 then
					rows[#rows + 1] = { "" }
				end
				rows[#rows + 1] = { { text = head, color = ACCENT } }
			else
				rows[#rows + 1] = { (string.gsub(line, "^%- ", "   • ")) }
			end
		end
		C.ui_window{ id = "whatsnew", title = "What's New in Big Brother " .. C.VERSION, width = 100, height = 40, resizable = true,
			ui.list{ id = "wn_list", columns = { { title = "The major releases, newest first (with Tank " .. C.TANK_VERSION .. ")", grow = 1 } }, rows = rows, grow = 1 } }:show()
	end,
	contact = function()
		C.ui_window{ id = "contact", title = "Bugs? Contact Me!", width = 80, height = 20, resizable = true,
			ui.label{ text = "Big Brother " .. C.VERSION .. ", with Tank " .. C.TANK_VERSION .. ". Made by CyberChrist.", color = ACCENT },
			ui.label{ text = "Found a bug, or have an idea? Message CyberChrist on Discord." },
			ui.label{ text = "1.  Turn on Debug mode (Settings > Extra Settings), then make it happen again if you can.", color = DIM },
			ui.label{ text = "2.  Press Collect Logs. It writes one file with everything needed to find the problem.", color = DIM },
			ui.label{ text = "3.  Send that file to CyberChrist, and say what you were doing when it went wrong.", color = DIM },
			ui.button{ id = "collect_logs", text = "Collect Logs" } }:show()
	end,
	collect_logs = function()
		C.spawn("main", function()
			local ok, said = pcall(require("report").collect)
			C.say("%s", ok and said or ("Collect Logs failed: " .. tostring(said)))
		end)
	end,
	say_ls = say("/ls"), say_mp = say("/mp"), say_house = say("/house recall"), say_hometown = say("/allegiance hometown"),
	anchor_here = function() SUP.click_anchor() end,
	anchor_here2 = function() SUP.click_anchor() end,
	route_new = route("new", function() return route_kind end), route_add = route("add"), route_undo = route("undo"), route_reverse = route("reverse"),
	share_open = function() require("sharewin").open(nil, 1) end,
	rec_open = function() require("sharewin").open(nil, 3) end,
	nav_share = function()
		local r = T.values and T.values.Route or ""
		require("sharewin").open(r ~= "" and { { "Route", r } } or nil, 1)
		if r == "" then
			require("sharewin").filter = "Routes"
		end
	end,
	lp_share = function()
		local lp = LP.cfg().list[SUP.lp_pick or 0]
		require("sharewin").open(lp ~= nil and { { "Loop", lp.name } } or nil, 1)
	end,
	cl_share = function()
		local r = CO.cfg().rules[SUP.cl_pick or 0]
		require("sharewin").open(r ~= nil and { { "Callout", r.name or "?" } } or nil, 1)
	end,
	nav_record = function() T.act("route", { verb = "record", on = not T.recording }) end,
	route_save = function()
		local name = string.gsub(string.match(typed.route_name, "^%s*(.-)%s*$"), "[^%w _%-%.]", "")
		if name == "" then
			C.say("Type a name for the route first.")
			return
		end
		T.act("route", { verb = "save", word = name })
	end,
	portal_go = function()
		local k = picked_portal
		if k == nil then
			C.say("Click a portal in the list first.")
			return
		end
		Q.travel(k.to or { portal = k }, W.short(k.name))
	end,
	loot_edit = X.edit, loot_test = X.test, loot_undo = X.undo,
	loot_as = function()
		X.name = typed.loot_name
		X.save_as()
	end,
	arm_take = Y.from_selected, arm_save = Y.save, arm_remove = Y.remove,
	meta_use = K.use, meta_none = K.none, meta_edit = K.edit, meta_delete = K.delete, meta_restore = K.restore,
	meta_new = function()
		K.name = typed.meta_name
		K.new()
	end,
	meta_copy = function()
		K.name = typed.meta_name
		K.copy()
	end,
	meta_go = function() K.go(meta_state) end,
	portal_scan = W.toggle_scan,
	portal_remove = function()
		if picked_portal ~= nil then
			W.remove(picked_portal)
			picked_portal = nil
		end
	end,
	way_go = function() go_to(V.waypoint, "Set a waypoint in the game first: click the coordinates in chat, then Create Waypoint.") end,
	way_told_go = function() go_to(V.told, "Nobody has told you any coordinates yet.") end,
	coords_go = function()
		local place, words = V.read(typed.coords)
		if place ~= nil then
			go_to({ place = place, words = words })
		else
			go_found(found_row or 1)
		end
	end,
	found_save = function()
		local p = L.rows[found_row or 1]
		local place, words = V.read(typed.coords)
		if place == nil and p == nil then
			C.say("Find a place first.")
			return
		end
		local g = place or p.place
		if g.portal ~= nil then
			C.say("Where that portal leads isn't known yet. Go through it once first.")
			return
		end
		table.insert(C.S.places, { name = place and words or p.name, place = { cell = g.cell, x = g.x, y = g.y, z = g.z, ns = g.ns, ew = g.ew } })
		C.save()
		show_places()
		C.say("Saved %s.", place and words or p.name)
	end,
	place_save = function()
		local name = string.match(typed.place_name, "^%s*(.-)%s*$")
		local p = Q.place(game.player.position)
		if name == "" or p == nil then
			C.say("Type a name for this place first.")
			return
		end
		table.insert(C.S.places, { name = name, place = p })
		C.save()
		show_places()
	end,
	place_go = function()
		local p = C.S.places[picked_place or 0]
		if p == nil then
			C.say("Click a place in the list first.")
			return
		end
		Q.travel(p.place, p.name)
	end,
	place_remove = function()
		if C.S.places[picked_place or 0] ~= nil then
			table.remove(C.S.places, picked_place)
			C.save()
			show_places()
		end
	end,
	mark_everyone = function() member = nil end,
	mark_clear = function()
		if member ~= nil then
			C.S.member_marks[member] = nil
			C.save()
			T.changed = true
		end
	end,
	daily_read = function() P.run("/myquests") end,
	daily_read2 = function() P.run("/myquests") end,
	rq_go = function()
		local place, what, who = rq_target()
		if place == nil then
			C.say("This step has no known place. Pick a step with a place under Where, or go there yourself and press Save This Spot.")
			return
		end
		MK.arrow(place, what)
		Q.travel(place, what, who)
		local q, st = RQ.picked, SUP.rq_steps and SUP.rq_steps[SUP.rq_step]
		local ok, sc = pcall(function() return require("qscript").find(q.title, st and st.title or nil) end)
		if ok and sc ~= nil then
			C.say("Do It does every step of this quest, there and back. Go There only takes you to this one.")
		end
	end,
	rq_arrow = function()
		local place, what = rq_target()
		if place == nil then
			C.say("This step has no known place.")
		elseif not MK.arrow(place, what) then
			C.say("Pyreal can't draw the arrow here.")
		end
	end,
	rq_map = function()
		local q = RQ.picked
		if q == nil then
			return
		end
		local pts = {}
		for _, st in ipairs(SUP.rq_steps or {}) do
			if st.place ~= nil then
				pts[#pts + 1] = st.place
				MK.mark(st.place, string.sub(st.title, 1, 40))
			end
		end
		if #pts == 0 then
			C.say("No step of %s has a known place yet.", q.title)
		elseif not MK.map(pts, q.title) then
			C.say("Marked %d places in the world and on the radar.", #pts)
		else
			C.say("%s: %d places marked on the map, the radar and in the world.", q.title, #pts)
		end
	end,
	rq_next = function()
		if require("maker").pressed() then
			return
		end
		if RQ.picked == nil then
			return
		end
		local steps, from = SUP.rq_steps or {}, SUP.rq_step
		-- Guide Me goes through every step in order, those without a place too.
		if SUP.guiding ~= nil then
			if from >= #steps then
				SUP.guiding = nil
				set("rq_mode", "text", "")
				C.say("Guide Me: that was the last step of %s.", RQ.picked.title)
				return
			end
			SUP.rq_step = from + 1
			guide_step()
			return
		end
		-- The next step with a place (round to the first), else simply the next.
		local pick = nil
		for k = 1, #steps do
			local i = (from + k - 1) % #steps + 1
			if steps[i].place ~= nil then
				pick = i
				break
			end
		end
		SUP.rq_step = pick or (from % math.max(1, #steps) + 1)
		rq_show_step()
		local place, what = rq_target()
		if place ~= nil then
			MK.arrow(place, what)
		end
	end,
	rq_save = function()
		local q, p = RQ.picked, game.player.position
		if q == nil or p == nil or p.cell == nil then
			return
		end
		RQ.save_spot(q, { cell = p.cell, x = p.x, y = p.y, z = p.z }, os.date("%b %d %H:%M"))
		C.say("Saved this spot as a step of %s.", q.title)
		rq_show_quest()
	end,
	rq_clear = function() MK.clear() end,
	rq_guide = function()
		local q = RQ.picked
		if q == nil then
			C.say("Pick a quest first.")
			return
		end
		if SUP.guiding ~= nil and SUP.guiding.q == q then
			SUP.guiding = nil
			set("rq_mode", "text", "")
			C.say("Guide Me off.")
			return
		end
		-- By the quest's steps; without any, the places its walkthrough names, as before.
		if require("maker").guides() then
			QS.stop()
			C.say("Guide Me off.")
			return
		elseif QS.running ~= nil then
			C.say("A quest script is running (%s). Cancel stops it; then Guide Me.", tostring(QS.running))
			return
		end
		C.spawn("guide", function()
			local s = SO.mine()
			local done, why = require("maker").guide(q, s and s.name or C.S.so_join or C.S.so_society)
			if done == nil then
				SUP.guiding = { q = q }
				SUP.rq_step = 1
				C.say("Guide Me: %s, by the places its walkthrough names (%s). Press Guide Me again to stop.", q.title, tostring(why))
				guide_step()
			end
		end)
	end,
	qsp_add = function()
		local h = SUP.qsp_by and SUP.qsp_by[SUP.qsp_pick or ""]
		if h == nil then
			C.say("Pick a step under Where the monsters stand first.")
			return
		end
		local n = QS.add_spot(h.key, game.player.position)
		if n then
			C.say("A spot for %s saved here (%d of yours).", h.key, n)
		end
		set("qsp_info", "text", QS.spot_words(h))
	end,
	qsp_clear = function()
		local h = SUP.qsp_by and SUP.qsp_by[SUP.qsp_pick or ""]
		if h == nil then
			return
		end
		C.say("%d of your spots for %s cleared.", QS.clear_spots(h.key), h.key)
		set("qsp_info", "text", QS.spot_words(h))
	end,
	rq_restart = function()
		local q = RQ.picked
		local s = SO.mine()
		local sc = q and QS.find(q.title, s and s.name or C.S.so_join or C.S.so_society)
		if q ~= nil then
			QS.start_over(sc ~= nil and sc.name or q.title)
			QS.start_over(require("maker").GUIDE .. q.title)
			C.say("%s will start from its first step.", q.title)
		end
	end,
	-- The whole quest, whichever way suits it: its steps, or hunting its kill count (sheet.lua).
	rq_do = function()
		if RQ.picked == nil then
			C.say("Pick a quest first.")
			return
		end
		require("sheet").do_it(RQ.picked)
	end,
	guide_lazy = function()
		if picked_guide == nil then
			C.say("Click something in the guide first.")
			return
		end
		if Z.on then
			Z.stop()
			return
		end
		Z.start(Q, guide_lazy_entry(picked_guide))
	end,
	au_read = function()
		C.spawn("augs", function()
			C.toast("Asking the server for your augmentations...")
			local n, perks = AU.read()
			if n == nil then
				return
			end
			C.say("Your augmentations: %s; enlightenment perks: %s.%s", n > 0 and n .. " kinds read" or "none read", perks > 0 and perks .. " read" or "none read",
				(n == 0 or perks == 0) and " If the server did answer, send Collect Logs: its words are in it." or "")
		end)
	end,
	au_go = function()
		local a = AU.picked
		if a ~= nil and a.how == "enl" then
			MK.arrow(EN.PORTAL, "Temple of the Font portal")
			C.say("The Enlightenment box (Conquest) does it for you. The arrow points at the Temple of the Font portal.")
			return
		end
		if a ~= nil and a.kind == "cq" and a.word ~= nil then
			local at = a.place or require("where").person_known(a.word)
			if a.where == "Marketplace" then
				Q.visit({ name = a.npc, person = a.word, market = true })
			elseif at ~= nil then
				Q.travel(at, a.npc, a.word)
			else
				C.say("%s: %s. Where exactly isn't known yet: go once, and Big Brother keeps the spot.", a.npc, a.where)
			end
			return
		end
		if a == nil or a.place == nil then
			C.say("Where %s stands isn't known.", a and a.npc or "they")
			return
		end
		MK.arrow(a.place, a.npc)
		Q.travel(a.place, a.npc, string.match(a.npc, "^(%S+)"))
	end,
	au_arrow = function()
		local a = AU.picked
		if a ~= nil and a.word ~= nil and a.place == nil then
			local at = require("where").person_known(a.word)
			if at == nil or not MK.arrow(at, a.npc .. ": " .. a.name) then
				C.say("%s: %s. The exact spot isn't known yet; Go There finds them.", a.npc, a.where)
			end
		elseif a == nil then
			C.say("Click an augmentation in the list first.")
		elseif a.place == nil then
			C.say("Where %s stands isn't known, so there's nothing to point at.", a.npc or "they")
		elseif MK.arrow(a.place, a.npc .. ": " .. a.name) then
			C.say("The arrow points at %s%s.", a.npc, (a.where or "") ~= "" and (" in " .. a.where) or "")
		else
			C.say("Pyreal can't draw the arrow here.")
		end
	end,
	au_up = function() if AU.picked ~= nil then AU.tell(AU.picked, 1) end end,
	au_down = function() if AU.picked ~= nil then AU.tell(AU.picked, -1) end end,
	daily_npc = function() Q.go("npc") end,
	daily_spot = function()
		local e = Q.go("spot", true)
		if e ~= nil and e.route ~= nil then
			T.set("Route", e.route)
			C.say("Tank's route is now %s.", e.route)
		end
	end,
	daily_done = Q.mark_done, daily_hide = Q.hide, daily_unhide = Q.unhide_all,
	daily_set_npc = Q.set_npc, daily_set_spot = Q.set_spot, daily_set_here = Q.set_here,
	daily_set_route = function() Q.set_route(T.values.Route or "") end,
	guide_go = function()
		if picked_guide == nil then
			C.say("Click something in the guide first.")
		else
			Q.visit_guide(picked_guide)
		end
	end,
	ge_save = function()
		if picked_guide == nil then
			save_guide(true)
		else
			save_guide(false)
		end
	end,
	ge_new = function() save_guide(true) end,
	ge_close = function()
		if editor ~= nil then
			editor:close()
			editor = nil
		end
	end,
	guide_kb = function()
		local g = picked_guide
		require("wherewin").open(g ~= nil and require("wherewin").for_entry({ kind = "guide", name = g.name, jk = "daily:" .. g.key, key = g.key, guide = g.id }) or nil)
	end,
	guide_edit = function()
		fill_editor(picked_guide)
		draft.shown_place = draft.place_words
		open_editor()
	end,
	lp_save = function()
		local name = (string.gsub(typed.lp_name or "", "^%s*(.-)%s*$", "%1"))
		if name == "" then
			C.say("Loops: give it a name first.")
			return
		end
		local items = LP.parse(typed.lp_items)
		if #items == 0 then
			C.say("Loops: put at least one quest or daily in it (; between).")
			return
		end
		local bad = {}
		for _, it in ipairs(items) do
			if LP.resolve(it) == nil then
				bad[#bad + 1] = it
			end
		end
		local c = LP.cfg()
		local lp = nil
		for _, x in ipairs(c.list) do
			if string.lower(x.name or "") == string.lower(name) then
				lp = x
			end
		end
		local made = lp == nil
		lp = lp or { on = false }
		lp.name, lp.items = name, items
		LP.tidy_off(lp)
		if not made and LP.running ~= lp.name then
			LP.reindex(lp)
		end
		lp.hours = math.max(0.25, tonumber(typed.lp_hours) or lp.hours or 20)
		if made then
			c.list[#c.list + 1] = lp
		end
		C.save()
		LP.changed = true
		C.say("Loops: %s %s: %d quests, every %s hours (%s).%s", name, made and "added" or "saved", #items, tostring(lp.hours),
			lp.on and "on" or "off: press On/Off to run it on its own",
			#bad > 0 and (" Not found (no quest script or daily by that name): " .. table.concat(bad, ", ")) or "")
	end,
	-- A loop begun afresh; the one picked in the list below added; the picked loop's quests put in order.
	lp_new = function()
		SUP.lp_pick, SUP.lq_pick, SUP.lp_from = nil, nil, nil
		typed.lp_name, typed.lp_items, typed.lp_hours = "", "", "20"
		set("lp_name", "value", "")
		set("lp_items", "value", "")
		set("lp_hours", "value", "20")
		set("lp_list", "selected", 0)
		LP.changed = true
		C.say("Loops: a new one. Type its name, add quests from the list, and press Save.")
	end,
	lk_add = function()
		local items, r = require("looppick").add(LP.parse(typed.lp_items or ""))
		if items == nil then
			C.say("Loops: %s.", r)
			return
		end
		typed.lp_items = table.concat(items, "; ")
		set("lp_items", "value", typed.lp_items)
		C.say("Loops: %s added (%d in it). Press Save when it's done.%s", r.name, #items, r.auto and "" or " Big Brother has no steps for it: the loop will pass it over.")
	end,
	lq_flip = function()
		local lp = LP.cfg().list[SUP.lp_pick or 0]
		local name = lp ~= nil and (lp.items or {})[SUP.lq_pick or 0] or nil
		if name == nil then
			C.say("Loops: click a loop, then one of its quests.")
			return
		end
		local off = LP.flip(lp, name)
		C.save()
		LP.changed = true
		C.say("Loops: %s is %s in %s.%s", name, off and "off" or "on", lp.name, off and LP.count_on(lp) == 0 and " Every quest in it is off now." or "")
	end,
	lq_up = function() SUP.lq_move(-1) end,
	lq_down = function() SUP.lq_move(1) end,
	lq_out = function() SUP.lq_move(0) end,
	lp_add_daily = function()
		local d = Q.chosen ~= nil and Q.find(Q.chosen) or nil
		if d == nil then
			C.say("Loops: select a daily in Dailies above first.")
			return
		end
		local cur = typed.lp_items or ""
		typed.lp_items = cur == "" and d.name or (cur .. "; " .. d.name)
		set("lp_items", "value", typed.lp_items)
	end,
	lp_flip = function()
		local lp = LP.cfg().list[SUP.lp_pick or 0]
		if lp == nil then
			C.say("Loops: select one first.")
			return
		end
		lp.on = not lp.on
		C.save()
		LP.changed = true
		if lp.on and lp.when == "ready" then
			C.say("Loops: %s is on: it runs once every quest in it is ready (checked once a minute).", lp.name)
			C.spawn("loops_ready_note", function()
				LP.ready_note[lp.name] = LP.ready_text(lp)
				LP.changed = true
				C.say("Loops: %s: %s.", lp.name, LP.ready_note[lp.name])
			end)
			return
		end
		C.say("Loops: %s is %s.", lp.name, lp.on and string.format("on: every %s hours%s", tostring(lp.hours or 20),
			LP.next_at(lp) <= os.time() and ", due now" or ", next " .. os.date("%m/%d %H:%M", LP.next_at(lp))) or "off")
	end,
	lp_remove = function()
		local c = LP.cfg()
		local lp = c.list[SUP.lp_pick or 0]
		if lp == nil then
			C.say("Loops: select one first.")
			return
		end
		table.remove(c.list, SUP.lp_pick)
		SUP.lp_pick = nil
		C.save()
		LP.changed = true
		C.say("Loops: %s removed.", lp.name or "?")
	end,
	lp_turnin = function()
		if LP.running ~= nil then
			C.say("Loops: %s is running; stop it first.", LP.running)
			return
		end
		local lp = LP.cfg().list[SUP.lp_pick or 0]
		if lp == nil then
			C.say("Loops: select one first.")
			return
		end
		local no = LP.busy()
		if no ~= nil then
			C.say("Loops: can't turn in now: %s.", no)
			return
		end
		LP.running = lp.name .. " (turning in)"
		local was = T.mode()
		C.spawn("loop", function() LP.turn_in(lp, was) end)
	end,
	-- Pause/Resume: the loop running paused where it is (not run again by its schedule until Resume); Resume carries
	-- the selected one on from there.
	lp_resume = function()
		if LP.running ~= nil then
			local name = LP.pause()
			C.say("Loops: %s paused. It won't run again by itself until you press Resume (or Run Now).", tostring(name))
			return
		end
		local lp = LP.cfg().list[SUP.lp_pick or 0]
		if lp == nil then
			C.say("Loops: select one first.")
			return
		end
		if LP.where(lp) == nil then
			if lp.paused then
				lp.paused = nil
				C.save()
				LP.changed = true
				C.say("Loops: %s isn't paused any more; it runs when it's due (Run Now starts it now).", lp.name)
				return
			end
			C.say("Loops: %s isn't partway: Run Now starts it.", lp.name)
			return
		end
		local no = LP.busy()
		if no ~= nil then
			C.say("Loops: %s can't run now: %s.", lp.name, no)
			return
		end
		local at = LP.resume(lp, C.tank.mode)
		C.say("Loops: %s carries on from %d, %s.", lp.name, at, tostring(lp.items[at]))
	end,
	lp_run = function()
		if LP.running ~= nil then
			LP.stop()
			return
		end
		local lp = LP.cfg().list[SUP.lp_pick or 0]
		if lp == nil then
			C.say("Loops: select one first.")
			return
		end
		local no = LP.busy()
		if no ~= nil then
			C.say("Loops: %s can't run now: %s.", lp.name, no)
			return
		end
		lp.paused = nil
		LP.running = lp.name
		local was = C.tank.mode
		local from = LP.option_index(SUP.lp_from)
		SUP.lp_from = nil
		C.spawn("loop", function() LP.run(lp, nil, was, from) end)
	end,
	cl_save = function()
		local name = (string.gsub(typed.cl_name or "", "^%s*(.-)%s*$", "%1"))
		if name == "" then
			C.say("Callouts: give it a name first.")
			return
		end
		local c = CO.cfg()
		local r = nil
		for _, x in ipairs(c.rules) do
			if string.lower(x.name or "") == string.lower(name) then
				r = x
			end
		end
		local made = r == nil
		r = r or { on = true }
		r.name, r.words, r.steps = name, typed.cl_words or "", typed.cl_steps or ""
		if Q.chosen ~= nil and r.quest == nil then
			r.daily = Q.chosen
		end
		if made then
			c.rules[#c.rules + 1] = r
		end
		C.save()
		CO.changed = true
		local d = Q.find(r.daily or "")
		C.say("Callouts: %s %s (%s).", name, made and "added" or "saved", r.quest ~= nil and ("quest: " .. r.quest) or d and ("daily: " .. d.name)
			or "daily: none: select one in Dailies and Save again, or use Add to Callouts in Dailies or the Quests tab")
	end,
	telemetry_export = function()
		C.spawn("telemetry", function()
			local name, lines = require("telemetry").export()
			if name == nil then
				C.say("Telemetry: couldn't write the export (%s).", tostring(lines))
			else
				C.say("Telemetry: %d lines in %s, in Big Brother's data folder (plugin-data, com.cyberchrist.bigbrother). Send that file.", lines, name)
			end
		end)
	end,
	lq_edit = function()
		local name = SUP.lq_name()
		if name == nil then
			C.say("Loops: select a loop, then one of its quests.")
			return
		end
		local WW, d = require("wherewin"), nil
		if QS.find(name) == nil then
			for _, x in ipairs(Q.list(false)) do
				if string.lower(x.name or "") == string.lower(name) or string.lower(tostring(x.key)) == string.lower(name) then
					d = x
				end
			end
		end
		WW.open(d ~= nil and WW.for_daily(d) or WW.for_quest(name), 2)
	end,
	daily_where = function()
		-- (With none selected: the whole of it, to look one up.)
		local d = Q.find(Q.chosen or "")
		require("wherewin").open(d ~= nil and require("wherewin").for_daily(d) or nil)
	end,
	-- (At the top of the Quests tab: on the quest picked below it, or the whole of it.)
	kb_open = function()
		local q = RQ.picked
		require("wherewin").open(q ~= nil and require("wherewin").for_quest(q.title) or nil)
	end,
	rq_where = function()
		local q = RQ.picked
		require("wherewin").open(q ~= nil and require("wherewin").for_quest(q.title) or nil)
	end,
	cl_where = function()
		local r = CO.cfg().rules[SUP.cl_pick or 0]
		require("wherewin").open(r ~= nil and require("wherewin").for_callout(r) or nil)
	end,
	daily_callout = function()
		local d = Q.find(Q.chosen or "")
		if d == nil then
			C.say("Click a daily in the list first.")
			return
		end
		callout_added(CO.add("daily", d.key, d.name))
	end,
	rq_callout = function()
		local q = RQ.picked
		if q == nil then
			C.say("Pick a quest first.")
			return
		end
		callout_added(CO.add("quest", q.title, q.title))
	end,
	cl_flip = function()
		local r = CO.cfg().rules[SUP.cl_pick or 0]
		if r == nil then
			C.say("Callouts: select one first.")
			return
		end
		r.on = r.on == false
		C.save()
		CO.changed = true
	end,
	cl_remove = function()
		local c = CO.cfg()
		local r = c.rules[SUP.cl_pick or 0]
		if r == nil then
			C.say("Callouts: select one first.")
			return
		end
		table.remove(c.rules, SUP.cl_pick)
		SUP.cl_pick = nil
		C.save()
		CO.changed = true
		C.say("Callouts: %s removed.", r.name or "?")
	end,
	cl_undone = function()
		local r = CO.cfg().rules[SUP.cl_pick or 0]
		if r == nil then
			C.say("Callouts: select one first.")
			return
		end
		CO.not_done(r)
	end,
	cl_here = function()
		local p = game.player.position
		if p == nil or p.cell == nil then
			return
		end
		local step = string.format("go 0x%08X %.2f %.2f %.2f", p.cell, p.x or 0, p.y or 0, p.z or 0)
		local cur = typed.cl_steps or ""
		typed.cl_steps = cur == "" and step or (cur .. "; " .. step)
		set("cl_steps", "value", typed.cl_steps)
	end,
	cl_test = function()
		local r = CO.cfg().rules[SUP.cl_pick or 0]
		if r == nil then
			C.say("Callouts: select one first.")
			return
		end
		local no = CO.blocked(r, true)
		if no ~= nil and not string.find(no, "minutes ago", 1, true) and not string.find(no, "timer", 1, true) then
			C.say("Callouts: %s can't go now: %s.", r.name, no)
			return
		end
		CO.busy = r.name
		C.spawn("callout", function() CO.answer(r) end)
	end,
	lazy_all = function()
		Z.all(Q)
	end,
	lazy = function()
		if Z.on then
			Z.stop()
		else
			Z.start(Q, Q.chosen_entry())
		end
	end,
	ge_take = function()
		local o = game.selection()
		if o == nil or o.position == nil or o.class == "Player" or o.class == "Monster" then
			C.say("Select the NPC in the game first, standing by them.")
			return
		end
		draft.npc = Q.place(o.position)
		draft.npc_words, draft.who, draft.person = o.name, o.name, o.name
		draft.market = nil
		draft.place_words = place_words(draft.npc)
		draft.shown_place = draft.place_words
		editor_set("ge_npc", o.name)
		editor_set("ge_place", draft.place_words)
		hint_editor()
		C.say("%s: press Save Entry to keep it.", o.name)
	end,
	ge_delete = function()
		if picked_guide == nil then
			C.say("Click an entry first.")
			return
		end
		G.remove(picked_guide.id)
		C.say("Deleted %s. Bring Back Deleted undoes it for the wiki's entries.", picked_guide.name)
		picked_guide = nil
		fill_editor(nil)
		if editor ~= nil then
			editor:close()
			editor = nil
		end
		refresh_guide_later = true
	end,
	ge_reset = function()
		if picked_guide == nil or not picked_guide.edited then
			C.say("Click an entry you've edited first.")
			return
		end
		G.reset(picked_guide.id)
		Q.forget_place(picked_guide.key)
		picked_guide = G.by(picked_guide.id)
		fill_editor(picked_guide)
		draft.shown_place = draft.place_words
		refresh_guide_later = true
	end,
	ge_back = function()
		C.say("Brought back %d of the wiki's entries.", G.bring_back())
		refresh_guide_later = true
	end,
	guide_add = function()
		if picked_guide == nil then
			C.say("Click something in the guide first.")
		else
			Q.add_guide(picked_guide)
		end
	end,
	daily_add = function() Q.add(typed.daily_name) end,
	setup_again = function()
		C.S.tank_set_up = false
		C.save()
	end,
	reset = function()
		if os.clock() - reset_asked > 8 then
			reset_asked = os.clock()
			C.say("Press Reset Big Brother again within 8 seconds to reset its settings.")
			return
		end
		reset_asked = -100
		C.reset_settings()
		C.spawn("main", rebuild)
		C.say("Big Brother's settings were reset.")
	end,
	spell_add = function()
		local sp = B.known(typed.new_spell)
		if sp == nil then
			C.say("You don't know a spell called '%s'.", typed.new_spell)
			return
		end
		local p = C.S.buff_profile
		C.S.buffs[p] = C.S.buffs[p] or {}
		table.insert(C.S.buffs[p], sp.name)
		C.save()
		show_spells()
	end,
	spell_remove = function()
		local list = C.S.buffs[C.S.buff_profile]
		if list ~= nil and picked_spell ~= nil and list[picked_spell] ~= nil then
			table.remove(list, picked_spell)
			C.save()
			show_spells()
		end
	end,
}
SUP.quest_next = function() CLICKS.rq_next() end
SUP.quest_go = function() CLICKS.rq_go() end
SUP.clicks = CLICKS

-- (Below: what a change in a window does. Declared here: a number's steps hand their change to it.)
local on_changed
local function clicked(e)
	-- A number's step down or up: handled as the number changing (C.ui_number).
	if C.num_step(e, on_changed) then
		return
	end
	if K.clicked(e) or X.clicked(e) or GB.clicked(e) or SC.clicked(e) or OF.clicked(e) or SF.clicked(e) or require("holdings").clicked(e) or TW.clicked(e) or require("wherewin").clicked(e) or require("sharewin").clicked(e) or require("dash").clicked(e) or require("extras").clicked(e) then
		return
	end
	local fn = CLICKS[e.id]
	if fn ~= nil then
		fn()
	else
		local id = string.match(e.id or "", "^prog_(.+)$")
		local gone = string.match(e.id or "", "^item_del_(%a+)$")
		local field, way, key = string.match(e.id or "", "^item_(%a-)(dn)_(%a+)$")
		if field == nil then
			field, way, key = string.match(e.id or "", "^item_(%a-)(up)_(%a+)$")
		end
		if field ~= nil and (field == "low" or field == "target") and C.S.items[key] ~= nil then
			SUP.set_item_number(key, field, (tonumber(C.S.items[key][field]) or 0) + (way == "up" and 10 or -10), true)
		elseif id ~= nil then
			P.ask(id)
		elseif gone ~= nil then
			for i, x in ipairs(C.S.extra_items) do
				if x.key == gone then
					table.remove(C.S.extra_items, i)
					C.S.items[gone] = nil
					C.save()
					C.say("%s is off the list.", x.name)
					C.spawn("main", rebuild)
					break
				end
			end
		end
	end
end
-- A click's work is done in the click itself: Pyreal opens a window only while the plugin answers the player, and
-- done just after it (3.0.0 for a while), What's New, Contact, Lil Brother and every other window stayed shut.
C.on("ui.clicked", clicked)

C.on("ui.selected", function(e)
	if K.selected(e) or X.selected(e) or GB.selected(e) or SC.selected(e) or OF.selected(e) or SF.selected(e) or require("holdings").selected(e) or TW.selected(e) or require("wherewin").selected(e) or require("sharewin").selected(e) or require("dash").selected(e) or require("extras").selected(e) then
		return
	end
	local row = e.rows and e.rows[1]
	if e.id == "buff_spells" then
		picked_spell = row
	elseif e.id == "my_buffs" then
		picked_buff = M.rows[row or 0] and M.rows[row].family
		shown["main.my_buffs.selected"] = row
	elseif e.id == "audit_schools" then
		local name = A.shown_schools and A.shown_schools[row or 0]
		if name ~= nil then
			A.school, A.changed = name, true
			set("audit_school", "value", name)
		end
	elseif e.id == "portals" then
		picked_portal = W.list()[row or 0]
	elseif e.id == "found" then
		found_row = row
	elseif e.id == "search_results" then
		local f = SUP.found[row or 0]
		if f ~= nil and f.go ~= nil then
			f.go()
		elseif f ~= nil then
			page(f.page)
			C.say("Find: \"%s\" is on the %s tab%s.", f.text, f.page == "restock" and "Supplies" or (f.page:gsub("^%l", string.upper)), f.box and (", in " .. f.box) or "")
		end
	elseif e.id == "mules" then
		-- (A list written again can clear its selection: that isn't you un-picking the mule.)
		if row ~= nil then
			SUP.mule_i = row
			MU.changed = true
		end
	elseif e.id == "vendors" then
		SUP.vendor = row
	elseif e.id == "places" then
		picked_place = row
	elseif e.id == "members" then
		member = roster[row or 0]
		shown["main.members.selected"] = row
	elseif e.id == "rd_rows" then
		SUP.rd_pick = row
		shown["main.rd_rows.selected"] = row
		SUP.RD.changed = true
	elseif e.id == "guide" then
		picked_guide = guide_list[row or 0]
		shown["main.guide.selected"] = row
		fill_editor(picked_guide)
		draft.shown_place = draft.place_words
		refresh_guide()
	elseif e.id == "arms" then
		Y.pick(row)
	elseif e.id == "metas" then
		K.pick(row)
		shown["main.metas.selected"] = row
	elseif e.id == "lq_list" then
		SUP.lq_pick = row
		shown["main.lq_list.selected"] = row
		LP.changed = true
	elseif e.id == "lp_list" then
		if SUP.lp_pick ~= row then
			SUP.lq_pick = nil
			set("lq_list", "selected", 0)
		end
		SUP.lp_pick, LP.changed = row, true
		shown["main.lp_list.selected"] = row
		local lp = LP.cfg().list[row or 0]
		if lp ~= nil then
			typed.lp_name, typed.lp_items, typed.lp_hours = lp.name or "", table.concat(lp.items or {}, "; "), tostring(lp.hours or 20)
			set("lp_name", "value", typed.lp_name)
			set("lp_items", "value", typed.lp_items)
			set("lp_hours", "value", typed.lp_hours)
			set("lp_market", "value", lp.market ~= false)
			set("lp_crier", "value", require("crier").loop_wanted(lp))
			set("lp_ready", "value", lp.when == "ready")
		end
		local opts = LP.start_options(lp)
		SUP.lp_from = nil
		set("lp_from", "options", opts, table.concat(opts, "\n"))
		set("lp_from", "value", opts[1])
	elseif e.id == "cl_list" then
		SUP.cl_pick = row
		shown["main.cl_list.selected"] = row
		local r = CO.cfg().rules[row or 0]
		if r ~= nil then
			typed.cl_name, typed.cl_words, typed.cl_steps = r.name or "", r.words or "", r.steps or ""
			set("cl_name", "value", typed.cl_name)
			set("cl_words", "value", typed.cl_words)
			set("cl_steps", "value", typed.cl_steps)
		end
	elseif e.id == "dailies" then
		Q.chosen = Q.shown and Q.shown[row or 0]
		shown["main.dailies.selected"] = row
	elseif e.id == "so_quests" then
		local it = SUP.so_shown and SUP.so_shown[row or 0]
		SUP.so_pick = it and it.q.title or nil
		shown["main.so_quests.selected"] = row
		set_rows("so_about", { { SO.about(it) } })
	elseif e.id == "cq_tabs" then
		SUP.cq_tab = row
		shown["main.cq_tabs.selected"] = row

	elseif e.id == "rq_list" then
		RQ.picked, SUP.rq_step = SUP.rq_shown[row or 0], 1
		shown["main.rq_list.selected"] = row
		rq_show_quest()
	elseif e.id == "rq_steps" then
		SUP.rq_step = row or 1
		shown["main.rq_steps.selected"] = row
		rq_show_step()
	elseif e.id == "prog_tabs" then
		SUP.prog_tab = row
		shown["main.prog_tabs.selected"] = row
		SUP.au_dirty = true
	elseif e.id == "au_list" then
		AU.picked = SUP.au_shown[row or 0] and SUP.au_shown[row].a or nil
		shown["main.au_list.selected"] = row
		SUP.au_dirty = true
	end
end)

-- Controls whose id is the setting they change.
local SETTINGS = { xp_span = true, quest_tries = true, qs_crowd = true, qs_most = true, crier_on = true, crier_keep = true, ess_drop_used = true, ess_drop_extra = true, live_on = true, telemetry = true, long_log = true, bb_color = true, vulned_first = true, debuffs_only = true, lil_drawn = true, anchor_on = true, anchor_leash = true, keep_combat = true, pyauto_mode = true, qs_loot = true, qs_fight_all = true, qs_hurt = true, update_every = true, so_join = true, so_after_enl = true, enl_auto = true, enl_hold = true, enl_seer = true, enl_after = true, enl_resume = true, rb_on = true, rb_gear = true, rb_set = true, rb_skills = true, rb_train = true, rb_spec = true, rb_home = true, mule_decide = true, mule_full = true, restock_ask = true, toasts = true, map_click = true, fall_share = true, stalk_on = true, stalk_way = true, report_on = true, stalk_word = true, stalk_who = true, stalk_names = true, restock_auto = true, vendor_bank = true, return_by = true, walk_back = true, big_brain = true, bank_auto = true, bank_stack = true, bb_watchdog = true, hot_out = true,
	bank_seconds = true, fellow_auto = true, fellow_keyword = true, fellow_delay = true, buff_answer = true, buff_keyword = true,
	buff_access = true, buff_profile = true, death = true, vendor = true, bb_mode = true, bb_heal = true, bb_range = true, bb_stick = true, bb_move = true, bb_escape = true, bb_escape_pct = true, bb_escape_times = true, bb_escape_how = true, slide_on = true, slide_dir = true, slide_ms = true, slide_delay = true, slide_every = true, slide_pause = true, slide_turn = true, slide_defend = true, slide_debug = true, corpse_recovery = true, corpse_buff = true, show_welcome = true, auto_waypoint = true, learn_portals = true, quiet = true, debug = true, follow_distance = true }

-- Saved, and Tank told, once a slider stops moving.
local settling = 0
local function settle()
	settling = settling + 1
	C.soon("settings save", 500, function()
		C.save()
		T.changed = true
	end)
end

-- Tank stopped for a full pack, and BigBrother is to take the character to the Marketplace (and log out).
local was_running = false
local function full_pack()
	local t = C.tank
	local now = t.running == true
	local stopped = was_running and not now
	was_running = now
	local why = tostring(t.why or "")
	if stopped and string.find(why, "the pack is full: to the mule", 1, true) then
		C.toast("Your pack is full: Big Brother is taking your keeps to your mule.")
		C.spawn("mule", function()
			if MU.run("your pack is full", true) or MU.resume then
				T.act("hunt")
			else
				C.toast("Mule run didn't finish (%s). Hunting is stopped; empty your pack, then press Start Hunting.", MU.status)
			end
		end)
		return
	end
	if not stopped or not string.find(why, "the pack is full: to the Marketplace", 1, true) then
		return
	end
	local out = string.find(why, "log out", 1, true) ~= nil
	C.say("Your pack is full: going to the Marketplace%s.", out and " to log out" or "")
	C.spawn("main", function()
		local ran, busy = C.run("Full pack", function()
			local ok, err = C.recall(function() return C.type("/mp") end)
			if not ok then
				C.say("Could not get to the Marketplace (%s).%s", tostring(err), out and " Logging out here." or "")
			end
			if out then
				task.sleep(2000)
				require("death").logout("Your packs filled up: logged out")
			else
				C.say("At the Marketplace with a full pack. Empty it, then press Start Hunting.")
			end
			return "stay"
		end)
		if not ran then
			C.say("Pack full, but Big Brother is %s.", tostring(busy))
		end
	end)
end

-- One of Tank's controls changed, and what shows the same thing beside it.
local function changed_tank(id, value)
	local ours, also, as = T.change(id, value)
	if also ~= nil then
		set(also, "value", as)
	end
	return ours
end

-- A click on the game's map: Ctrl+click travels there, Alt+click points the arrow there (Nav tab setting).
C.on("map.clicked", function(e)
	if not C.loaded or C.S.map_click == false or type(e.position) ~= "table" then
		return
	end
	local m = e.modifiers or {}
	local place = { ns = e.position.ns, ew = e.position.ew }
	local words = string.format("%.1f%s %.1f%s", math.abs(place.ns), place.ns < 0 and "S" or "N", math.abs(place.ew), place.ew < 0 and "W" or "E")
	if m.ctrl then
		MK.arrow(place, words)
		go_to({ place = place, words = words })
	elseif m.alt then
		MK.arrow(place, words)
		C.say("The arrow points at %s. Ctrl+click the map to travel there.", words)
	end
end)
-- The server's Yes or No after one of Big Brother's own gives or uses (a quest giver, a portal): Pyreal asks
-- Big Brother, not you, so Big Brother answers Yes (that is why it gave or used) and says what was asked. An
-- augmentation question is never answered Yes on your behalf.
C.on("game.confirm", function(e)
	local text = tostring(e.text or "")
	local yes = e.type ~= "augmentation"
	-- Enlightenment's own: Yes to the Font only when Big Brother means to enlighten, never to switching Seers.
	local said = EN.answer(text)
	if said ~= nil then
		yes = said
	end
	-- A Shrine of Knowledge gem Big Brother is using for you (After enlightening): Yes.
	if require("rebuild").using then
		yes = true
	end
	C.spawn("main", function()
		pawait(act.confirm(e.question, yes))
	end)
	C.info("The server asked: %s Big Brother answered %s.", string.sub(text, 1, 200), yes and "Yes" or "No")
end)
C.on("ui.opened", function(e)
	if e.window == "main" then
		SUP.main_open = true
	elseif e.window == "portable" then
		SUP.lil_open = true
	end
end)
C.on("ui.closed", function(e)
	if e.window == "main" then
		SUP.main_open = false
	elseif e.window == "portable" then
		SUP.lil_open = false
	end
	if e.window == "guide_edit" then
		editor = nil
	elseif e.window == "loot_ticks" then
		SUP.ticks = nil
	elseif e.window == "loot_never" then
		SUP.never = nil
	end
	K.closed(e)
	X.closed(e)
	GB.closed(e)
	TW.closed(e)
	require("wherewin").closed(e)
	require("sharewin").closed(e)
	require("dash").closed(e)
	require("extras").closed(e)
	SC.closed(e)
	OF.closed(e)
	SF.closed(e)
	require("holdings").closed(e)
	WY.closed(e)
	TMORE.closed(e)
	VW.closed(e)
end)
on_changed = function(e)
	if C.typed_number(e, on_changed) then
		return
	end
	if K.change(e) or X.change(e) or GB.change(e) or OF.change(e) or SF.change(e) or require("holdings").change(e) or TW.change(e) or require("wherewin").change(e) or require("sharewin").change(e) or require("dash").change(e) or require("extras").change(e) then
		return
	end
	local id = e.id or ""
	local hk = string.match(id, "^hkey_(%a+)$")
	if hk ~= nil then
		shown["main." .. id .. ".value"] = e.value
		local k = string.gsub(tostring(e.value or ""), "%s", "")
		-- Letters as the keys are named: alt+shift+h is Alt+Shift+H.
		k = string.gsub(k, "(%a+)", function(w) return #w == 1 and string.upper(w) or (string.upper(string.sub(w, 1, 1)) .. string.lower(string.sub(w, 2))) end)
		if key_ok(k) then
			C.S.hotkeys = C.S.hotkeys or {}
			C.S.hotkeys[hk] = k
			C.save()
			SUP.hotkeys_changed = os.clock()
		end
		return
	end
	if id == "rq_way" then
		-- (Both sides of a quest, or one of several: which Do It and Guide Me go by.)
		if RQ.picked ~= nil and QS.way(RQ.picked.title) ~= nil and e.value ~= QS.way(RQ.picked.title) then
			QS.set_way(RQ.picked.title, e.value)
			SUP.rq_dirty = true
			C.say("%s: done by %s.", RQ.picked.title, tostring(e.value))
		end
		return
	end
	if id == "rq_find" or id == "rq_filter" or id == "rq_retired" then
		shown["main." .. id .. ".value"] = e.value
		SUP.rq_typed = true
		if id == "rq_find" then
			RQ.words = tostring(e.value or "")
		elseif id == "rq_filter" then
			RQ.filter = e.value
		else
			RQ.hide_retired = e.value == true
		end
		-- (At once, before the list is made again: Do It never runs a quest that's no longer in it.)
		if RQ.picked ~= nil and not RQ.fits(RQ.picked) then
			RQ.picked = nil
		end
		SUP.rq_dirty = true
		return
	elseif id == "pr_set" then
		shown["main.pr_set.value"] = e.value
		SUP.pr_set = e.value
		return
	elseif id == "pr_save" then
		shown["main.pr_save.value"] = e.value
		C.S.pr_save = e.value == true
		C.save()
		return
	elseif id == "au_kind" or id == "au_group" or id == "au_hide" then
		shown["main." .. id .. ".value"] = e.value
		if id == "au_kind" then
			AU.kind = e.value
		elseif id == "au_group" then
			AU.group = e.value
		else
			AU.hide_done = e.value == true
		end
		SUP.au_dirty = true
		return
	end
	local vital = string.match(id, "^mark_(%a+)$")
	local helped = string.match(id, "^support_(%a+)$")
	if GE_FIELDS[id] ~= nil then
		draft[GE_FIELDS[id]] = e.value
		if id == "ge_portal" or id == "ge_npc" then
			hint_editor()
		end
		if editor ~= nil and e.window ~= "guide_edit" then
			return
		end
	elseif id == "search_q" then
		shown["main.search_q.value"] = e.value
		find_setting(e.value)
	elseif string.match(id, "^mule_k%d+$") then
		local kind = MU.KIND_NAMES[tonumber(string.match(id, "%d+"))]
		local ok, said = MU.set_kind(SUP.mule_i or 0, kind, e.value == true)
		shown["main." .. id .. ".value"] = e.value
		C.say("Mules: %s.", said)
		if not ok then
			set(id, "value", false)
		end
	elseif id == "goal_skill" then
		GL.skill = e.value
		shown["main.goal_skill.value"] = e.value
		SUP.goals_at = -100
	elseif id == "goal_target" then
		-- Typed: the number in it, whatever else is typed round it.
		local n = tonumber(string.match(tostring(e.value or ""), "%d+") or "")
		GL.target = n ~= nil and n > 0 and n or nil
		GL.item = nil
		shown["main.goal_target.value"] = e.value
		SUP.goals_at = -100
	elseif id == "rd_spot" then
		SUP.rd_spot = tostring(e.value or "")
		shown["main.rd_spot.value"] = e.value
	elseif id == "rd_find" then
		SUP.rd_find = tostring(e.value or "")
		shown["main.rd_find.value"] = e.value
	elseif id == "goal_base" then
		GL.base = e.value == true
		shown["main.goal_base.value"] = e.value
		SUP.goals_at = -100
	elseif id == "lazy_leash" then
		C.S.lazy_leash = e.value
		C.save()
	elseif id == "cl_on" then
		CO.cfg().on = e.value == true
		C.save()
		CO.changed = true
		C.say("Callouts: %s.", e.value == true and "listening to " .. tostring(CO.cfg().channels) or "off")
	elseif id == "cl_wait" then
		CO.cfg().wait = tonumber(e.value)
		C.save()
	elseif id == "cl_tries" then
		CO.cfg().tries = math.max(0, math.min(50, math.floor(tonumber(e.value) or 10)))
		C.save()
	elseif id == "cl_pause" then
		CO.cfg().pause = e.value == true
		C.save()
	elseif id == "cl_leave" then
		CO.cfg().leave = e.value == true
		C.save()
	elseif id == "cl_channels" then
		CO.cfg().channels = e.value or ""
		C.save()
	elseif id == "lp_name" or id == "lp_items" or id == "lp_hours" then
		typed[id] = e.value or ""
		shown["main." .. id .. ".value"] = e.value
	elseif id == "cl_name" or id == "cl_words" or id == "cl_steps" then
		typed[id] = e.value or ""
		shown["main." .. id .. ".value"] = e.value
	elseif id == "daily_fight" then
		local ce = Q.chosen ~= nil and Q.find(Q.chosen) or nil
		if ce == nil then
			C.say("Select a daily first; Fight everything on the way is chosen for each one.")
		else
			C.S.daily_fight = type(C.S.daily_fight) == "table" and C.S.daily_fight or {}
			C.S.daily_fight[ce.key] = e.value == true
			C.save()
			C.say("%s: %s", ce.name, e.value == true and "fights everything on the way." or "runs past monsters, fighting only when hurt.")
		end
		shown["main.daily_fight.value"] = nil
	elseif id == "daily_xp" then
		local ce = Q.chosen ~= nil and Q.find(Q.chosen) or nil
		if ce == nil then
			C.say("Select a daily first; asking for a fellowship is chosen for each one.")
		else
			C.S.daily_xp = type(C.S.daily_xp) == "table" and C.S.daily_xp or {}
			C.S.daily_xp[ce.key] = e.value == true
			C.save()
			C.say("%s: %s", ce.name, e.value == true and "at the kill spot, asks the players there to let you into their fellowship (\"xp\")." or "hunts alone.")
		end
		shown["main.daily_xp.value"] = nil
	elseif id == "lazy_words" then
		C.S.lazy_words = e.value or ""
		C.save()
	elseif id == "daily_find" then
		SUP.daily_find = e.value or ""
		shown["main.daily_find.value"] = e.value
		Q.changed = true
	elseif id == "daily_filter" then
		SUP.daily_filter = e.value
		pcall(refresh_dailies)
	elseif id == "guide_kind" or id == "guide_can" then
		G[string.sub(id, 7)] = e.value
		refresh_guide()
	elseif typed[id] ~= nil then
		typed[id] = e.value
		if id == "coords" then
			look()
		end
	elseif id == "qsp_step" then
		SUP.qsp_pick = e.value
		set("qsp_info", "text", QS.spot_words(SUP.qsp_by and SUP.qsp_by[e.value]))
	elseif id == "lp_from" then
		SUP.lp_from = e.value
	elseif id == "lp_ready" then
		local lp = LP.cfg().list[SUP.lp_pick or 0]
		if lp == nil then
			C.say("Loops: select a loop first.")
			set("lp_ready", "value", false)
		else
			lp.when = e.value == true and "ready" or nil
			C.save()
			LP.changed = true
			C.say("Loops: %s runs %s.", lp.name, lp.when == "ready" and "once every quest in it is ready" or string.format("every %s hours", tostring(lp.hours or 20)))
		end
	elseif id == "lq_crier" or id == "lq_keep" or id == "crier_quest_keep" then
		local CR, name = require("crier"), nil
		if id == "crier_quest_keep" then
			name = SUP.rq_name()
		else
			name = SUP.lq_name()
		end
		shown["main." .. id .. ".value"] = e.value
		if name == nil then
			C.say(id == "crier_quest_keep" and "Pick a quest first." or "Loops: select a loop, then one of its quests.")
			set(id, "value", id == "lq_crier" and SUP.LQ[1] or "")
		elseif id == "lq_crier" then
			if e.value == SUP.LQ[2] then
				CR.set_own(name, false)
			elseif e.value == SUP.LQ[3] then
				CR.set_own(name, true)
			else
				CR.set_own(name, nil)
			end
			C.say("%s: %s", name, e.value == SUP.LQ[2] and "you keep all its rewards." or e.value == SUP.LQ[3] and "its reward items go to the Town Crier (never notes, coins or keys)." or "its rewards go by the loop's setting.")
		else
			CR.set_keep(name, e.value)
			SUP.lq_shown = id == "crier_quest_keep" and "" or SUP.lq_shown
		end
		LP.changed = true
	elseif id == "lp_crier" then
		local lp = LP.cfg().list[SUP.lp_pick or 0]
		if lp ~= nil then
			lp.crier = e.value == true
			LP.changed = true
			C.save()
			C.say("Loops: %s: %s", lp.name, lp.crier and "the items you're rewarded with go to the Town Crier once it has handed everything in. Notes, coins and keys stay, and so does anything you had before." or "you keep what you're rewarded with.")
		else
			C.say("Select a loop first.")
			shown["main.lp_crier.value"] = nil
		end
	elseif id == "daily_crier" or id == "crier_quest" then
		local name = nil
		if id == "daily_crier" then
			local ce = Q.chosen ~= nil and Q.find(Q.chosen) or nil
			name = ce and ce.name
		else
			name = SUP.rq_name()
		end
		if name == nil then
			C.say(id == "daily_crier" and "Select a daily first." or "Pick a quest first.")
		else
			require("crier").set_own(name, e.value == true)
			LP.changed = true
			C.say("%s: %s", name, e.value == true and "its reward items go to the Town Crier when Big Brother does it (never notes, coins or keys)." or "you keep its rewards.")
		end
		shown["main." .. id .. ".value"] = nil
	elseif id == "lp_market" then
		local lp = LP.cfg().list[SUP.lp_pick or 0]
		if lp ~= nil then
			lp.market = e.value == true
			C.save()
		end
	elseif id == "buff_set" then
		M.load(e.value)
		M.shown_set = nil
		shown["main.buff_set.value"] = e.value
	elseif id == "buff_trust" or id == "buff_wheels" or id == "buff_tries" then
		C.S[id] = e.value
		settle()
	elseif string.find(id, "^el_") then
		local which, letter = string.match(id, "^el_(%a+)_(%a)$")
		shown["main." .. id .. ".value"] = e.value
		M.set_element(which, letter, e.value)
	elseif id == "audit_school" or id == "audit_level" or id == "audit_order" or id == "audit_target" or id == "audit_trained" then
		A[string.sub(id, 7)] = e.value
		shown["main." .. id .. ".value"] = e.value
		A.changed = true
	elseif id == "currency" then
		currency = e.value
	elseif id == "pet_element" then
		shown["main.pet_element.value"] = e.value
		C.S.pet_element = string.match(tostring(e.value or ""), "^(%a+)") or "auto"
		C.save()
		T.set("PetElement", C.S.pet_element)
		local none = SU.none_of(C.S.pet_element)
		if none ~= nil then
			C.say("Pets: %s", none)
		end
		C.say("Pets: element %s.", C.S.pet_element == "auto" and "auto: the one that gets the most through to the monster, where it's known" or C.S.pet_element)
	elseif id == "pet_mastery" then
		shown["main.pet_mastery.value"] = e.value
		X.set_choice("summon", e.value)
	elseif id == "pet_loot" then
		shown["main.pet_loot.value"] = e.value
		X.set_tick("summon", e.value == true)
	elseif id == "pet_max" then
		shown["main.pet_max.value"] = e.value
		local most = math.max(0, math.min(200, math.floor(tonumber(e.value) or 0)))
		if most > 0 then
			X.numbers.essmax = most
		end
		X.set_tick("essmax", most > 0)
	elseif id == "pet_from" then
		shown["main.pet_from.value"] = e.value
		X.set_number("summon", e.value)
	elseif string.find(id, "^nvc_") then
		shown[SUP.np .. id .. ".value"] = e.value
		local e2 = X.never_catalog()[tonumber(string.sub(id, 5))]
		if e2 ~= nil then
			X.set_never("cantrip", e2[1], e.value == true)
		end
	elseif string.find(id, "^nvw_") then
		shown[SUP.np .. id .. ".value"] = e.value
		X.set_never("weapon", tonumber(string.sub(id, 5)), e.value == true)
	elseif id == "nv_need" then
		X.set_never_need(e.value)
	elseif id == "nv_names" then
		shown[SUP.np .. id .. ".value"] = e.value
		X.set_never("names", nil, e.value or "")
	elseif string.find(id, "^lqc_") then
		shown[SUP.tp .. id .. ".value"] = e.value
		X.set_choice(string.sub(id, 5), e.value)
	elseif string.find(id, "^lqw_") then
		shown[SUP.tp .. id .. ".value"] = e.value
		X.set_words(string.sub(id, 5), e.value or "")
	elseif string.find(id, "^lqn_") then
		shown[SUP.tp .. id .. ".value"] = e.value
		X.set_number(string.sub(id, 5), e.value)
	elseif string.find(id, "^lq_") then
		shown[SUP.tp .. id .. ".value"] = e.value
		X.set_tick(string.sub(id, 4), e.value == true)
	elseif id == "arm_monster" then
		Y.typed(e.value or "")
		shown.arm_monster = Y.monster
	elseif id == "arm_weapon" then
		Y.choose(e.value)
		arm_label = e.value
	elseif id == "mon_priority" or id == "mon_damage" or id == "mon_exvuln" or id == "mon_petdmg" or id == "mon_attack" or id == "mon_ring" or id == "mon_streak" then
		shown["main." .. id .. ".value"] = e.value
		local k = string.sub(id, 5)
		Y.changed_field(k, k == "priority" and Y.priority_of(e.value) or e.value)
	elseif string.find(id, "^md_") then
		shown["main." .. id .. ".value"] = e.value
		Y.changed_field("debuffs", { string.sub(id, 4), e.value == true })
	elseif id == "meta_state" then
		meta_state = e.value
	elseif id == "route_kind" then
		route_kind = e.value
	elseif vital ~= nil and T.HELP[vital] ~= nil then
		shown["main." .. id .. ".value"] = e.value
		if member == nil then
			T.set(T.HELP[vital], e.value)
		else
			local own = marks_of(member)
			own[vital] = e.value
			C.S.member_marks[member] = own
			settle()
		end
	elseif helped ~= nil and C.S.support[helped] ~= nil then
		C.S.support[helped] = e.value
		settle()
	elseif changed_tank(id, e.value) then
		shown["main." .. id .. ".value"] = e.value
		if e.window == "vitalswin" then
			VW.mark(id, e.value)
		elseif e.window == "tankmore" then
			TMORE.mark(id, e.value)
		end
		set("first_words", "text", T.first_words())
		if id == "t_LootPriorityBoost" or id == "t_BBLoot" or id == "t_BBFight" then
			task.after(1000, function() T.changed = true end)
		end
	elseif id == "gentle" then
		shown["main.gentle.value"] = e.value
		C.set_gentle(e.value == true)
		C.say("Gentle Mode is %s.", e.value and "on: Big Brother takes smaller steps on this PC" or "off")
	elseif id == "follow_distance" then
		C.S.follow_distance = e.value
		settle()
	elseif id == "build" then
		-- Your build: the Fighting box shown again with that build's options.
		local BL = require("build")
		local k = BL.from_words(e.value)
		local was = BL.kind()
		if k ~= nil and BL.pick(k) then
			C.say("Build: %s. The Hunt tab's Fighting box shows its options now.", BL.describe())
			if BL.kind() ~= was then
				C.spawn("main", rebuild)
			else
				set("build_note", "text", BL.describe())
			end
		end
	elseif id == "engine" then
		-- RynthAI chosen: first, how to keep Pyreal from logging you in with it paused (shown in the change itself:
		-- Pyreal opens a window only while the plugin answers the player).
		if e.value == require("rynth").RYNTH and C.S.engine ~= require("rynth").RYNTH then
			SUP.show_rynth_note()
		end
		C.spawn("engine", function() require("rynth").choose(e.value) end)
		T.changed = true
	elseif SUP.PRI[id] ~= nil then
		-- Quests' loot priority (one setting, shown on the Quests tab, in Custom loops and in Dailies).
		local key = SUP.PRI[id]
		C.S[key] = tonumber(e.value)
		for other, k in pairs(SUP.PRI) do
			if k == key and other ~= id then
				set(other, "value", C.S[key])
			end
		end
		settle()
	elseif SETTINGS[id] then
		C.S[id] = e.value
		C.save()
		if id == "live_on" then
			C.spawn("live", function() require("live").apply() end)
		end
		if id == "slide_on" then
			C.say(e.value and "Slide casting is on: while Tank or RynthAI casts at a monster you slide back and to one side. Never in PvP: it does nothing while you're PK, or when the target isn't a monster." or "Slide casting is off.")
			if not e.value then
				SUP.SL.release("turned off")
			end
		elseif id == "keep_combat" then
			-- RynthAI's Peace Mode When Idle follows: off while this is on, else your Tank setting.
			local tv = T.values or {}
			pcall(function() require("rynth").put("IdlePeaceMode", tv.IdlePeaceMode == true) end)
			C.say(e.value and "Stay in combat mode is on: while Big Brother hunts, loots or travels, you're kept in combat mode." or "Stay in combat mode is off.")
		elseif id == "vulned_first" or id == "debuffs_only" then
			local R = require("rynth")
			local name = id == "vulned_first" and "VulnedFirst" or "DebuffsOnly"
			local okp, why = R.put(name, e.value == true)
			if not okp and R.on() then
				C.say("RynthAI didn't take %s: %s.", name, tostring(why))
			elseif not R.on() then
				C.say("%s is RynthAI's: it takes effect when RynthAI is your hunting engine.", name)
			end
		elseif id == "bb_color" then
			-- Every window and Lil Brother drawn again in the colour chosen.
			C.S.bb_color = tostring(e.value or "Blue")
			C.save()
			require("draw").theme(C.S.bb_color)
			pcall(BUI.repaint_all)
			pcall(LDR.changed)
			C.say("Big Brother's colour: %s.", C.S.bb_color)
		elseif id == "lil_drawn" then
			-- Every window in Big Brother's own look, or in Pyreal's: declared again the other way.
			local was, main_was = SUP.lil_open, SUP.main_open
			if e.value == false then
				BUI.forget()
				SUP.main_open = false
			else
				pcall(function() win:close() end)
			end
			SUP.declare_lil()
			if was then
				SUP.show_lil()
			end
			C.spawn("main", function()
				-- (One being built already: this one after it, the other way.)
				while building do
					task.sleep(100)
				end
				rebuild()
				if main_was and e.value ~= false then
					win:show()
					SUP.main_open = true
				end
			end)
			C.say(e.value ~= false and "Big Brother's own look is on: every window of Big Brother's is drawn in it (open any others again)."
				or "Pyreal's usual windows: open Big Brother from the plugin bar.")
		elseif id == "corpse_buff" then
			T.set("RebuffAfterDeath", e.value == true)
		elseif id == "death" then
			C.death_synced = false
			local need = require("recallhelp").needs(tostring(e.value))
			if need ~= nil then
				C.say("After you die, %s: %s", tostring(e.value), need)
			end
		elseif id == "so_mode" then
			SO.set(e.value == true)
		elseif id == "enl_auto" then
			C.say(e.value and "Enlighten automatically is on: at level " .. EN.LEVEL .. " while hunting, with everything in hand, Big Brother buys the auras left and enlightens you. This can't be undone." or "Enlighten automatically is off.")
		elseif id == "enl_seer" or id == "enl_resume" or id == "enl_after" then
			EN.changed = true
			if id == "enl_seer" then
				EN.seer()
				if EN.walking ~= nil and e.value ~= EN.walking and e.value ~= EN.SEERS[1] then
					C.say("Your Seer is now %s. You walk with %s: the next aura Big Brother buys from %s switches you, and every rank bought from %s is lost.", tostring(e.value), EN.walking, tostring(e.value), EN.walking)
				end
			end
		elseif id == "buff_profile" then
			show_spells()
		elseif id == "fellow_auto" or id == "fellow_keyword" then
			F.reset()
		elseif id == "bb_mode" then
			GD.set(e.value == true)
			C.say(e.value and "Big Brother Mode is on: Big Brother is watching your health." or "Big Brother Mode is off.")
		elseif id == "bb_heal" or id == "bb_range" then
			GD.allow(id, e.value == true)
		elseif id == "show_welcome" or id == "vendor" then
			C.spawn("main", rebuild)
		elseif id == "debug" then
			SUP.debug_sent = nil
			if e.value then
				WY.open()
			end
			C.say("Debug mode is %s.", e.value and "on: everything Big Brother and Tank do is printed here" or "off")
		end
	else
		local field, item = string.match(id, "^item_(%a+)_(%a+)$")
		if item ~= nil and C.S.items[item] ~= nil then
			if field == "low" or field == "target" then
				-- Typed: kept once it is a number (a half-typed box is left alone).
				local n = tonumber((string.gsub(tostring(e.value or ""), "[,%s]", "")))
				if n ~= nil then
					SUP.set_item_number(item, field, n, false)
				end
			else
				C.S.items[item][field] = e.value
				C.save()
			end
			counts_at = 0
		end
	end
end
C.on("ui.changed", on_changed)

-- /bb --------------------------------------------------------------------------------------------

function SUP.typed(args, words)
	local w = string.lower((words and words[1]) or "")
	if w == "" then
		win:show()
	elseif w == "restock" or w == "resupply" then
		restock()
	elseif w == "cancel" then
		cancel_all()
	elseif w == "mule" then
		C.spawn("mule", MU.run, "you asked")
	elseif w == "deposit" then
		R.deposit()
	elseif w == "withdraw" then
		local line = R.bank_command("w", "Pyreals", words[2])
		if line ~= nil then
			P.run(line)
		end
	elseif w == "call" and require("helpers").can() then
		C.spawn("help", require("helpers").call, words[2] and table.concat(words, " ", 2) or C.S.help_names, require("helpers").quest)
	elseif w == "rejoin" or w == "fellow" then
		F.join("you asked")
	elseif w == "player" then
		B.selected()
	elseif w == "portable" or w == "lil" or w == "xp" then
		SUP.toggle_lil()
	elseif w == "compact" or w == "small" then
		SUP.toggle_compact()
	elseif w == "window" or w == "dashboard" then
		if SUP.main_open then
			pcall(function() win:close() end)
			SUP.main_open = false
		else
			win:show()
			SUP.main_open = true
		end
	elseif w == "next" then
		SUP.quest_next()
	elseif w == "quest" then
		SUP.quest_go()
	elseif w == "hunt" then
		local on = string.lower(words[2] or "")
		if on == "why" then
			C.say(T.status())
		else
			T.hunt(({ start = true, on = true, stop = false, off = false })[on])
		end
	elseif w == "monitor" then
		T.monitor(({ start = true, on = true, stop = false, off = false })[string.lower(words[2] or "")])
	elseif w == "start" then
		T.monitor(true)
	elseif w == "stop" then
		T.monitor(false)
	elseif w == "now" then
		refresh_buffs()
	elseif w == "full" then
		full_buff()
	elseif w == "loot" then
		T.act("loot")
	elseif w == "follow" then
		follow(words[2] and table.concat(words, " ", 2) or nil)
	elseif w == "go" then
		local text = table.concat(words, " ", 2)
		local place, at = V.read(text)
		if place ~= nil or text == "" then
			go_to(place and { place = place, words = at } or V.waypoint, "Type /bb go and a name or coordinates, or set a waypoint first.")
		else
			L.rows = search(text)
			local one = #L.rows == 1 or #L.rows > 1 and L.rows[1].score == 0 and L.rows[1].rank < L.rows[2].rank
			if one or #L.rows == 0 then
				go_found(1)
			else
				C.say("%d places: choose one on the Nav tab.", #L.rows)
				typed.coords, found_row = text, nil
				win:get("coords").value = text
				show_found()
				page("nav")
			end
		end
	elseif w == "spells" then
		page("settings")
		A.start()
	elseif w == "body" then
		recover_body()
	elseif w == "dailies" or w == "conquest" then
		page("conquest")
	elseif w == "bank" then
		P.run("/b b")
	elseif w == "print" then
		-- (/bb print: what's selected; /bb print worn; /bb print <a set's name>.)
		local what = table.concat(words, " ", 2)
		if what == "" then
			require("printout").selected()
		elseif string.lower(what) == "worn" or string.lower(what) == "gear" then
			require("printout").worn()
		else
			require("printout").set(what)
		end
	elseif w == "trade" then
		require("tradebot").open()
	elseif w == "lists" or w == "top" then
		require("boards").open()
	elseif w == "timers" then
		require("voidtime").open()
	elseif w == "cantrips" then
		require("boards").cant_open()
	elseif w == "session" then
		require("session").open()
	elseif w == "nearby" then
		require("collect").near_open()
	elseif w == "collections" then
		require("collect").open()
	elseif w == "gear" then
		GB.open()
	elseif w == "tinker" or w == "tinkering" then
		TW.open()
	elseif w == "scan" then
		SC.open()
	elseif w == "outfit" then
		OF.open()
	elseif w == "packs" or w == "whohas" then
		require("holdings").open(words[2] and table.concat(words, " ", 2) or nil)
	elseif w == "sifter" then
		SF.open()
	elseif w == "unfollow" then
		T.act("unfollow")
	elseif w == "report" then
		require("reportin").show(string.match(string.lower(table.concat(words, " ")), "ext") ~= nil)
	elseif w == "status" or w == "components" then
		for _, i in ipairs(C.all_items()) do
			local row = C.S.items[i.key]
			if row.on then
				C.say("%s: %d (low %d, target %d)", i.name, R.counts()[i.name], row.low, row.target)
			end
		end
		C.say("%s.", T.status())
		C.say("Restock: %s. Bank: %s. Fellowship: %s.", R.status, R.bank_status, F.status)
	else
		C.say("/bb hunt | monitor | stop | now | full | loot | follow | unfollow | lil | session | nearby | collections | print [worn | a set's name] | gear | tinker | scan | body | spells | dailies | bank | go <name or coordinates>")
		C.say("/bb restock | cancel | mule | deposit | withdraw <pyreals> | rejoin | player | status")
	end
end
commands.add("bb", "opens Big Brother; /bb help lists its commands", SUP.typed)
-- (/buff, its name from its BuffBuddy days: kept working for command buttons and macros that have it.)
pcall(commands.add, "buff", "the old name of /bb", SUP.typed)

-- Running ------------------------------------------------------------------------------------------

build()

local function arrive()
	C.rest("settings")
	if C.load() then
		-- Your colour scheme for Big Brother's own look, before anything is drawn.
		require("draw").theme(C.S.bb_color or "Blue")
		T.known = false
		member, picked_place, Q.chosen, picked_buff = nil, nil, nil, nil
		M.loading, M.shown_set = false, nil
		C.rest("dailies")
		Q.load()
		C.rest("deaths")
		D.arrive()
		C.rest("spell audit")
		A.reset()
		C.rest("places")
		W.reload()
		C.rest("guide")
		G.reload()
		C.rest("window")
		rebuild()
		C.rest("restock")
		R.reset()
		F.reset()
		P.reset_xp()
		C.rest(nil)
		C.spawn("main", function()
			task.sleep(5000)
			B.learn()
		end)
		SUP.debug_sent = nil
		C.info("Initialization complete... Big Brother is watching.")
		SUP.ready_index()
		return true
	end
	return false
end

C.on("session.login", function()
	C.loaded = false
end)
C.on("session.logout", function()
	C.cancel()
	SUP.main_open, SUP.lil_open = false, false
	pcall(LDR.close)
	pcall(BUI.close_all, true)
	pcall(MK.clear)
	K.closed({ window = "metas" })
	X.closed({ window = "loot" })
	C.loaded = false
end)

-- Tank set up for this character, once: a loot profile, the Void debuffs it knows, its pets.
local setup_at = 0
local function set_up_tank()
	if C.S.tank_set_up or not C.tank.can_pause or not B.ready or os.clock() < setup_at then
		return
	end
	setup_at = os.clock() + 60
	local debuffs = {}
	for _, w in ipairs({ "corrosion", "corruption", "destructive" }) do
		if B.knows(w) then
			table.insert(debuffs, w)
		end
	end
	local pets = false
	for _, it in ipairs(game.inventory.items()) do
		local n = it.name or ""
		pets = pets or (string.find(n, "Essence", 1, true) ~= nil and string.find(n, "(", 1, true) ~= nil)
	end
	-- LootSnob when this Tank has it (the installer's does), else Tank's own basic profile.
	local profile = "basic.utl"
	for _, f in ipairs(T.profiles or {}) do
		if f == "LootSnobV4-Pyreal041.utl" then
			profile = f
		end
	end
	if T.profiles == nil then
		profile = "LootSnobV4-Pyreal041.utl"
	end
	local ok, did = pawait(services.call(C.TANK, "bb_setup", { profile = profile, debuffs = debuffs, pets = pets }))
	if ok and type(did) == "table" then
		T.changed = true
		C.S.tank_set_up = true
		C.save()
		C.say("Tank is set up" .. (#did > 0 and (": " .. table.concat(did, "; ")) or "") .. ". Press Start Hunting when you are ready.")
	end
end

-- Each part once every second or so, one a frame, so no entry runs long.
C.spawn("main", function()
	local warned = {}
	local turn = 3
	local function try(name, fn)
		if C.gentle_now then
			-- Gentle Mode: each part in an entry of its own.
			C.rest(name)
		end
		C.step = nil
		C.time_begin(name)
		local ok, err = pcall(fn)
		C.time_end()
		if not ok and C.over_budget(name, err) then
			ok = true
			if name == "Settings" then
				-- Startup cut short: started again, from the top, next time round.
				C.loaded = false
			end
		end
		C.step = nil
		if not ok and not warned[name] then
			warned[name] = true
			C.error(name, err)
			if C.S.debug then
				C.say("%s: %s", name, tostring(err))
			else
				C.say("Something went wrong (%s). Turn on Debug mode (Settings > Extra Settings) and restart Pyreal to see what, and tell CyberChrist.", name)
			end
		end
		task.sleep(1)
	end
	while true do
		if C.in_world() and not building then
			if not C.loaded then
				try("Settings", arrive)
			else
				-- (First: RynthAI paused at login hands over to Tank before anything sets out.)
				try("Engine", require("rynth").tick)
				try("Tank", C.ask_tank)
				try("Mules", MU.watch_full)
				if C.tank.here and SUP.debug_sent ~= (C.S.debug == true) then
					-- Tank prints its log to chat only in Debug mode.
					SUP.debug_sent = C.S.debug == true
					T.set("BBDebug", SUP.debug_sent)
				end
				if C.tank.here and SUP.watch_sent ~= (C.S.bb_watchdog ~= false) then
					SUP.watch_sent = C.S.bb_watchdog ~= false
					T.set("BBWatchdog", SUP.watch_sent)
				end
				try("Full pack", full_pack)
				try("Tank setup", set_up_tank)
				try("Death", D.tick)
				try("Experience", P.tick)
				try("Fellowship", F.tick)
				try("Restock", R.tick)
				try("Enlightenment", EN.tick)
				try("After enlightening", RB.tick)
				if SUP.qsp_names == nil or SUP.qsp_for ~= (RQ.picked and RQ.picked.title) then
					try("Spots list", function()
						SUP.qsp_for = RQ.picked and RQ.picked.title
						local list = QS.hunt_steps(SUP.qsp_for)
						local names, by = {}, {}
						for _, h in ipairs(list) do
							names[#names + 1] = h.label
							by[h.label] = h
						end
						SUP.qsp_by, SUP.qsp_names = by, names
						SUP.qsp_pick = by[SUP.qsp_pick or ""] and SUP.qsp_pick or names[1]
						set("qsp_step", "options", names, table.concat(names, "\n"))
						set("qsp_step", "value", SUP.qsp_pick)
						set("qsp_info", "text", QS.spot_words(by[SUP.qsp_pick or ""]))
					end)
				end
				try("Society", SO.tick)
				try("Live info", require("live").tick)
				if os.clock() - (SUP.pa_at or -100) >= 3 then
					SUP.pa_at = os.clock()
					try("Pyreal's automation", function()
						local QS, Z = require("qscript"), require("lazy")
						require("pyauto").watch(C.tank.running and (C.tank.mode == "hunting" or C.tank.mode == "monitoring"),
							QS.running ~= nil or SO.all_running or Z.on)
					end)
				end
				if not SUP.update_asking and UP.due(SUP.update_at) then
					SUP.update_asking, SUP.update_at = true, os.time()
					C.spawn("update", function()
						pcall(UP.check)
						pcall(require("live").check)
						SUP.update_asking = false
					end)
				end
				try("Attack range", function()
					if C.tank.controls and T.values.AttackDistance ~= nil then
						T.warn_range(false)
					end
				end)
				try("Window", refresh_home)
				-- The window's pages, while it's open (and now and then while it's closed, so they're right when it opens).
				local seen = SUP.main_open or turn % 10 == 0
				if seen then
					try("Window", refresh)
				end
				try("Tank's settings", refresh_tank)
				if seen then
					try("Fellowship page", refresh_fellow)
					if turn % 5 == 0 then
						try("Allegiance", refresh_allegiance)
					end
					try("Buffs page", refresh_buffs_page)
					try("Metas", refresh_metas)
					try("Weapons", refresh_arms)
					try("Loot file", refresh_loot)
					try("Quests", refresh_quests)
				end
				if SUP.hotkeys_changed ~= nil and os.clock() - SUP.hotkeys_changed > 3 then
					-- A changed key takes once the window is declared again (after the typing stops).
					SUP.hotkeys_changed = nil
					C.spawn("main", rebuild)
				end
				-- What Pyreal's plugin bar shows for Big Brother.
				local bar = (C.job ~= nil or C.tank.running and (C.tank.mode == "hunting" or C.tank.mode == "monitoring")) and
					(C.tank.paused and C.job == nil and "paused" or "running") or "idle"
				if bar ~= SUP.bar then
					SUP.bar = bar
					pcall(function() ui.status(bar) end)
				end
				try("Progression", refresh_progression)
				try("Ready for it?", SUP.rd_refresh)
				try("Gear Builder", GB.tick)
				try("Tinkering Guide", TW.tick)
				try("Quest Knowledge Base", require("wherewin").tick)
				try("Share", require("sharewin").tick)
				try("Dashboard", require("dash").tick)
				try("Session", require("extras").tick)
				try("Kill task hand-ins", require("where").tick)
				try("Telemetry", require("telemetry").tick)
				try("Item Scan", SC.tick)
				try("Outfit Suggestions", OF.tick)
				try("Loot Sifter", SF.tick)
				try("Characters' packs", require("holdings").tick)
				try("Loops", LP.tick)
				try("Why window", WY.tick)
				try("Every other Tank setting", TMORE.tick)
				try("Vitals window", VW.tick)
				try("Lil Brother", LDR.tick)
				try("Windows", BUI.tick)
				try("Big Brother Mode", GD.tick)
				try("Conquest's rules", require("rules").tick)
				set("bbm_status", "text", GD.status)
				set("slide_status", "text", SUP.SL.status())
				if os.clock() - SUP.goals_at > 3 then
					SUP.goals_at = os.clock()
					try("Skill goals", function()
						local head, rows = GL.rows()
						set("goal_head", "text", head)
						set_rows("goal_rows", rows)
					end)
				end
				if W.changed then
					W.changed = false
					try("Portals", refresh_portals)
				end
				if A.changed then
					A.changed = false
					try("Missing spells", refresh_audit)
				end
				turn = turn + 1
				if Q.changed or turn % 10 == 0 then
					Q.changed = false
					try("Dailies", refresh_dailies)
					try("Guide", refresh_guide)
				elseif refresh_guide_later or G.changed then
					refresh_guide_later, G.changed = false, false
					try("Guide", refresh_guide)
				elseif turn % 10 == 5 then
					try("Welcome", refresh_welcome)
				end
				if os.clock() - counts_at > 10 then
					counts_at = os.clock()
					try("Counts", refresh_counts)
				end
			end
		end
		task.sleep(1000)
	end
end)

-- The portals walked by, for those learned.
C.spawn("main", function()
	while true do
		pcall(W.watch)
		task.sleep(500)
	end
end)
