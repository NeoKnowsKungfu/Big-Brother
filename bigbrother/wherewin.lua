-- The Where Things Are window: what Big Brother knows of where to go for a daily, a quest or a callout, and where
-- you tell it (where.lua keeps it all). Opened from Dailies, the Quests tab and Callouts with what's selected there.

local C = require("core")
local WH = require("where")
local WW = { job = nil, row = nil, task_row = nil, person_row = nil, typed = "", picking = nil }

local DIM, ACCENT, GOOD, WARN = "#A8A29A", "#8FC7F0", "#9BD49B", "#E8B04A"
local win = nil
local function node(id)
	return win ~= nil and win:get(id) or nil
end
local function put(id, k, v)
	local n = node(id)
	if n ~= nil and n[k] ~= v then
		n[k] = v
	end
end

local function trim(s)
	return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end
local function by_words(by)
	return WH.BY_WORDS[by or ""] or "-"
end
-- The items and monsters a quest script names (for Collect Here and Hunt Here, when none is typed).
local function named_in(sc)
	local items, monsters, seen = {}, {}, {}
	for _, st in ipairs(sc and sc.steps or {}) do
		if (st.op == "loot" or st.op == "pickup" or st.op == "grab" or st.op == "collect") and st.a ~= nil and not seen[st.a] then
			seen[st.a] = true
			items[#items + 1] = st.a
		end
		local m = (st.op == "kill" and st.a) or ((st.op == "collect" or st.op == "loot" or st.op == "grab") and st.b) or nil
		if m ~= nil and m ~= "" and not seen[m] then
			seen[m] = true
			monsters[#monsters + 1] = m
		end
	end
	return items, monsters
end
WW.named_in = named_in

-- What the window is for: { key, label, items, monsters }.
function WW.for_daily(e)
	local QS = require("qscript")
	local items, monsters = named_in(QS.find(e.name or ""))
	local t = nil
	-- A kill task's monsters (Hell Bovines) from its name.
	local m = string.match(e.name or "", "^(.-) kill task")
	if m ~= nil and #monsters == 0 then
		monsters[1] = m
	end
	return { key = WH.job_key("daily", e.key), label = e.name, items = items, monsters = monsters, entry = e }
end
function WW.for_quest(title)
	local items, monsters = named_in(require("qscript").find(title))
	return { key = WH.job_key("quest", title), label = title, items = items, monsters = monsters }
end
function WW.for_callout(r)
	local CO = require("callouts")
	local sc = CO.script(r)
	if sc == nil then
		if r.quest ~= nil then
			sc = require("qscript").find(r.quest)
		else
			local e = require("quests").find(r.daily or "")
			sc = e and require("qscript").find(e.name) or nil
		end
	end
	local items, monsters = named_in(sc)
	return { key = CO.job_key(r), label = "Callout: " .. tostring(r.name) .. " (" .. CO.what(r) .. ")", items = items, monsters = monsters }
end

-- The rows ------------------------------------------------------------------------------------------------

local function role_rows()
	local j = WW.job
	if j == nil then
		return { { "", "Open this from Dailies, the Quests tab or Callouts, with one selected there.", "", "" } }
	end
	local rows = {}
	for _, role in ipairs(WH.ROLES) do
		local r = WH.role({ j.key }, role)
		local at, by = WH.role_place(r, role)
		local what = "-"
		if role == "giver" or role == "turnin" then
			what = r and r.name or "-"
			if r == nil and role == "giver" and j.entry ~= nil and (j.entry.person or j.entry.who or "") ~= "" then
				what = (j.entry.person or j.entry.who) .. "  (the list's)"
				at = j.entry.npc
				by = WH.DATA
			end
		else
			local n = r and r.spots and #r.spots or 0
			what = (r and r.what or (role == "hunt" and j.monsters[1]) or (role == "collect" and j.items[1]) or "-")
				.. (n > 1 and string.format("  (%d spots)", n) or "")
		end
		rows[#rows + 1] = { WH.ROLE_WORDS[role], what, at and WH.words(at) or "not set", at and by_words(by) or "-" }
	end
	return rows
end
local function task_rows()
	local rows = {}
	WW.task_list = WH.tasks()
	for _, t in ipairs(WW.task_list) do
		local who, wby = WH.giver_for(t.many or t.monster)
		local at, by = nil, nil
		if who ~= nil then
			at, by = WH.person(who)
		end
		rows[#rows + 1] = { tostring(t.many or t.monster), t.count and string.format("%s / %s", tostring(t.k or 0), tostring(t.count)) or tostring(t.k or "?"),
			who and (who .. " (" .. by_words(wby) .. ")") or "not known", at and (WH.words(at) .. " (" .. by_words(by) .. ")") or "not known" }
	end
	if #rows == 0 then
		rows[1] = { "None yet", "", "The game's \"You have killed...\" lines start one.", "" }
	end
	return rows
end
local function people_rows()
	local rows = {}
	WW.people_list = {}
	for _, p in ipairs(WH.people()) do
		WW.people_list[#WW.people_list + 1] = { kind = "person", name = p.name, at = p.at }
		rows[#rows + 1] = { p.name, WH.words(p.at), by_words(p.by) .. (p.seen_at and "  (seen elsewhere too)" or "") }
	end
	for _, it in ipairs(WH.items()) do
		local at, by = WH.item_spot(it.name)
		WW.people_list[#WW.people_list + 1] = { kind = "item", name = it.name, at = at }
		rows[#rows + 1] = { "Item: " .. it.name, at and WH.words(at) or "not known", by_words(by) }
	end
	if #rows == 0 then
		rows[1] = { "Nothing yet: whoever talks to you, and what you collect, is kept here.", "", "" }
	end
	return rows
end

function WW.refresh()
	if win == nil then
		return
	end
	put("wh_for", "text", WW.job and ("For: " .. tostring(WW.job.label)) or "For: nothing selected")
	put("wh_roles", "rows", role_rows())
	put("wh_tasks", "rows", task_rows())
	put("wh_people", "rows", people_rows())
	put("wh_note", "text", WW.note or "Select a row, then set it. Yours is used first, then what Big Brother saw in the game, then its own data.")
	WH.changed = false
end

function WW.open(job)
	if job ~= nil then
		WW.job, WW.row = job, nil
	end
	WW.note = nil
	if win ~= nil then
		WW.refresh()
		win:show()
		return
	end
	local function buttons(...)
		local r = {}
		for _, b in ipairs({ ... }) do
			r[#r + 1] = ui.button{ id = b[1], text = b[2] }
		end
		return ui.row(r)
	end
	win = C.ui_window{ id = "where", title = "Where Things Are", width = 118, height = 52, resizable = true,
		ui.label{ id = "wh_for", text = "", color = ACCENT },
		ui.list{ id = "wh_roles", columns = { { title = "", width = 12 }, { title = "Who or what", grow = 1 }, { title = "Where", width = 22 }, { title = "From", width = 18 } },
			rows = {}, height = 4 },
		ui.row{ ui.input{ id = "wh_name", text = "Name (an NPC, an item or a monster), when none is selected in the game", value = "", grow = 1,
			placeholder = "Darshmaul's Finger" } },
		buttons({ "wh_giver", "Selected NPC Gives It" }, { "wh_turnin", "Selected NPC Takes It In" }, { "wh_hunt", "Hunt Here" }, { "wh_collect", "Collect Here" }),
		buttons({ "wh_here", "Selected Row: Where I Stand" }, { "wh_map", "Selected Row: Next Map Click" }, { "wh_go", "Go There" }, { "wh_clear", "Clear Selected Row" }),
		ui.label{ id = "wh_note", text = "", color = DIM },
		ui.label{ text = "Kill tasks", color = ACCENT },
		ui.toggle{ id = "wh_handin", text = "Hand in a kill task by itself when the game says it's done, then back to where I was (hunting again if I was)",
			value = WH.handing_in() },
		ui.list{ id = "wh_tasks", columns = { { title = "Kill task", width = 24 }, { title = "Killed", width = 16 }, { title = "Hand in to", grow = 1 }, { title = "They stand", width = 30 } },
			rows = {}, height = 4 },
		buttons({ "wh_task_npc", "Selected NPC Takes This Task" }, { "wh_task_now", "Hand In Now" }, { "wh_task_forget", "Forget Task" }),
		ui.label{ text = "Everyone and everything Big Brother knows the place of", color = ACCENT },
		ui.list{ id = "wh_people", columns = { { title = "Who or what", grow = 1 }, { title = "Where", width = 22 }, { title = "From", width = 30 } },
			rows = {}, height = 9 },
		buttons({ "wh_save_npc", "Save Selected NPC" }, { "wh_pgo", "Go There" }, { "wh_pforget", "Forget" }),
		ui.label{ text = "Big Brother learns as it goes: an NPC that talks to you is kept where they stand, an item you collect where you", color = DIM },
		ui.label{ text = "picked it up, and a task's giver as they give it. What you set here comes first, and is never written over.", color = DIM },
	}
	WW.refresh()
	win:show()
end

-- The buttons ---------------------------------------------------------------------------------------------

local function say(fmt, ...)
	WW.note = string.format(fmt, ...)
	C.say("Where Things Are: " .. WW.note)
	WH.changed = true
end
-- The NPC selected in the game, or nil.
local function selected_npc()
	local ok, o = pcall(game.selection)
	if not ok or o == nil or o.id == game.player.id or o.position == nil then
		return nil
	end
	if o.class == "Player" or o.class == "Monster" or o.class == "Corpse" then
		return nil
	end
	return o
end
local function here()
	return WH.place(game.player.position)
end
local function need_job()
	if WW.job == nil then
		say("open this from Dailies, the Quests tab or Callouts, with one selected there.")
		return false
	end
	return true
end
local ROW_ROLE = { "giver", "turnin", "hunt", "collect" }

local function person_role(role)
	if not need_job() then
		return
	end
	local o = selected_npc()
	local name, at = nil, nil
	if o ~= nil then
		name, at = tostring(o.name), o.position
	elseif trim(WW.typed) ~= "" then
		name, at = trim(WW.typed), here()
	else
		say("click the NPC in the game first (or type their name, standing by them).")
		return
	end
	WH.set_role(WW.job.key, role, { name = name, at = at, label = WW.job.label })
	say("%s: %s %s, at %s.", WW.job.label, role == "giver" and "the quest is given by" or "it's handed in to", name, WH.words(WH.place(at)))
end
local function spot_role(role)
	if not need_job() then
		return
	end
	local r = WH.role({ WW.job.key }, role)
	local what = trim(WW.typed) ~= "" and trim(WW.typed) or (r and r.what) or (role == "hunt" and WW.job.monsters[1]) or (role == "collect" and #WW.job.items == 1 and WW.job.items[1]) or nil
	if role == "collect" and what == nil then
		say("type the item's name in the box first (%s).", #WW.job.items > 1 and ("this one names " .. table.concat(WW.job.items, ", ")) or "the one to collect")
		return
	end
	local at = here()
	if at == nil then
		return
	end
	WH.set_role(WW.job.key, role, { at = at, what = what, label = WW.job.label })
	say("%s: %s %s here (%s).", WW.job.label, role == "hunt" and "hunt" or "collect", what or "its monsters", WH.words(at))
end
-- Sets the selected row's place.
local function set_row(at, how)
	if not need_job() then
		return
	end
	local role = ROW_ROLE[WW.row or 0]
	if role == nil then
		say("select a row first (Quest giver, Hand in to, Hunt or Collect).")
		return
	end
	local r = WH.role({ WW.job.key }, role)
	if role == "giver" or role == "turnin" then
		local name = r and r.name or (trim(WW.typed) ~= "" and trim(WW.typed)) or (role == "giver" and WW.job.entry and WW.job.entry.person) or nil
		if name == nil then
			say("type who it is in the box first, or select them in the game and use Selected NPC.")
			return
		end
		WH.set_role(WW.job.key, role, { name = name, at = at, label = WW.job.label })
	else
		local what = trim(WW.typed) ~= "" and trim(WW.typed) or (r and r.what) or (role == "hunt" and WW.job.monsters[1]) or (role == "collect" and WW.job.items[1]) or nil
		WH.set_role(WW.job.key, role, { at = at, what = what, label = WW.job.label })
	end
	say("%s: %s set %s (%s).", WW.job.label, WH.ROLE_WORDS[role], how, WH.words(at))
end
local function travel(at, what, who)
	if at == nil then
		say("where %s is isn't known.", what)
		return
	end
	require("quests").travel(at, what, who)
end

local CLICKS = {}
CLICKS.wh_giver = function() person_role("giver") end
CLICKS.wh_turnin = function() person_role("turnin") end
CLICKS.wh_hunt = function() spot_role("hunt") end
CLICKS.wh_collect = function() spot_role("collect") end
CLICKS.wh_here = function()
	local at = here()
	if at ~= nil then
		set_row(at, "to where you stand")
	end
end
CLICKS.wh_map = function()
	if not need_job() then
		return
	end
	if ROW_ROLE[WW.row or 0] == nil then
		say("select a row first (Quest giver, Hand in to, Hunt or Collect).")
		return
	end
	WW.picking = WW.row
	say("click the place on the game's map (a plain click, no Ctrl or Alt).")
end
CLICKS.wh_go = function()
	if not need_job() then
		return
	end
	local role = ROW_ROLE[WW.row or 0]
	local r = role and WH.role({ WW.job.key }, role)
	local at = WH.role_place(r, role)
	if at == nil and role == "giver" and WW.job.entry ~= nil then
		require("quests").go_entry(WW.job.entry, "npc")
		return
	end
	travel(at, (r and (r.name or r.what)) or WW.job.label, r and r.name or nil)
end
CLICKS.wh_clear = function()
	if not need_job() then
		return
	end
	local role = ROW_ROLE[WW.row or 0]
	if role == nil then
		say("select a row first.")
		return
	end
	WH.clear_role(WW.job.key, role)
	say("%s: %s cleared (Big Brother's own data and what it saw are used again).", WW.job.label, WH.ROLE_WORDS[role])
end
CLICKS.wh_task_npc = function()
	local t = WW.task_list and WW.task_list[WW.task_row or 0]
	if t == nil then
		say("select a kill task first.")
		return
	end
	local o = selected_npc()
	if o == nil then
		say("click the NPC it's handed in to in the game first.")
		return
	end
	WH.set_task_giver(t.many or t.monster, tostring(o.name), WH.YOU)
	WH.set_person(tostring(o.name), o.position, WH.YOU)
	say("%s: handed in to %s, at %s.", tostring(t.many), tostring(o.name), WH.words(WH.place(o.position)))
end
CLICKS.wh_task_now = function()
	local t = WW.task_list and WW.task_list[WW.task_row or 0]
	if t == nil then
		say("select a kill task first.")
		return
	end
	WH.hand_in_now(t.many or t.monster)
end
CLICKS.wh_task_forget = function()
	local t = WW.task_list and WW.task_list[WW.task_row or 0]
	if t ~= nil then
		WH.forget_task(t.many or t.monster)
		WW.task_row = nil
		say("%s forgotten.", tostring(t.many))
	end
end
CLICKS.wh_save_npc = function()
	local o = selected_npc()
	if o == nil then
		say("click the NPC in the game first.")
		return
	end
	WH.set_person(tostring(o.name), o.position, WH.YOU)
	say("%s is at %s (yours: every quest, daily and callout that names them goes there).", tostring(o.name), WH.words(WH.place(o.position)))
end
CLICKS.wh_pgo = function()
	local p = WW.people_list and WW.people_list[WW.person_row or 0]
	if p == nil then
		say("select someone first.")
		return
	end
	travel(p.at, p.name, p.kind == "person" and p.name or nil)
end
CLICKS.wh_pforget = function()
	local p = WW.people_list and WW.people_list[WW.person_row or 0]
	if p == nil then
		say("select someone first.")
		return
	end
	if p.kind == "person" then
		WH.forget_person(p.name)
	else
		WH.forget_item(p.name)
	end
	WW.person_row = nil
	say("%s forgotten.", p.name)
end

function WW.clicked(e)
	if e.window ~= "where" then
		return false
	end
	local fn = CLICKS[e.id]
	if fn ~= nil then
		fn()
		WW.refresh()
	end
	return true
end
function WW.selected(e)
	if e.window ~= "where" then
		return false
	end
	local row = e.rows and e.rows[1]
	if e.id == "wh_roles" then
		WW.row = row
	elseif e.id == "wh_tasks" then
		WW.task_row = row
	elseif e.id == "wh_people" then
		WW.person_row = row
	end
	return true
end
function WW.change(e)
	if e.window ~= "where" then
		return false
	end
	if e.id == "wh_name" then
		WW.typed = tostring(e.value or "")
	elseif e.id == "wh_handin" then
		C.S.task_handin = e.value == true
		C.save()
		C.say("Kill tasks are %s.", e.value and "handed in by themselves when the game says they're done" or "no longer handed in by themselves")
	end
	return true
end
function WW.closed(e)
	if e.window == "where" then
		win, WW.picking = nil, nil
	end
end
function WW.tick()
	if win ~= nil and WH.changed then
		WW.refresh()
	end
end

-- Next Map Click: the selected row's place, where the map was clicked.
C.on("map.clicked", function(e)
	if WW.picking == nil or type(e.position) ~= "table" then
		return
	end
	local m = e.modifiers or {}
	if m.ctrl or m.alt then
		return
	end
	local row = WW.picking
	WW.picking = nil
	local keep = WW.row
	WW.row = row
	set_row({ ns = e.position.ns, ew = e.position.ew }, "to where you clicked on the map")
	WW.row = keep
	WW.refresh()
end)

return WW
