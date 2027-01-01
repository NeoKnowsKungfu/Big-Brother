-- The Quest Knowledge Base window: look anything up (a quest, a daily, a person, an item, a monster), see what Big
-- Brother knows of it, and change any of it for yourself (kb.lua and where.lua keep it all). Opened from Dailies, the
-- Quests tab, the ConQUESTS guide and Callouts with what's selected there, or by itself.
-- What you set is said in this window only, never in chat: Collect Logs keeps the chat's words, and places are yours.

local C = require("core")
local WH = require("where")
local KB = require("kb")
local QP = require("sheet")
local WW = { job = nil, row = nil, task_row = nil, typed = "", picking = nil, words = "", filter = KB.FILTERS[1], tab = 1,
	step = nil, sk = KB.STEPS[1][1], sa = "", sb = "", sn = 1, sat = "No place", facts = {} }
WW.PLACES = { "No place", "Where I stand", "Keep its place" }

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
	local items, monsters = named_in(QS.find(e.script or e.name or ""))
	local t = nil
	-- A kill task's monsters (Hell Bovines) from its name.
	local m = string.match(e.name or "", "^(.-) kill task")
	if m ~= nil and #monsters == 0 then
		monsters[1] = m
	end
	return { key = WH.job_key("daily", e.key), label = e.name, items = items, monsters = monsters, entry = e, kind = "daily", title = e.name }
end
function WW.for_quest(title)
	local items, monsters = named_in(QP.script(title))
	return { key = WH.job_key("quest", (string.match(title, "^(.-) / ") or title)), label = title, items = items, monsters = monsters, kind = "quest", title = title }
end
-- One of the list's (kb.lua's entries).
function WW.for_entry(e)
	if e == nil then
		return nil
	end
	local j = nil
	if e.kind == "daily" or e.kind == "guide" then
		local d = require("quests").find(e.key)
		local g = d == nil and e.guide ~= nil and require("guide").by(e.guide) or nil
		j = WW.for_daily(d or { key = e.key, name = e.name, person = g and g.person, who = g and g.who, npc = g and g.npc })
	elseif e.kind == "quest" then
		j = WW.for_quest(e.script_name or e.name)
	else
		j = { key = e.jk, label = e.name, items = {}, monsters = {}, title = e.name }
	end
	j.kind, j.of = e.kind, e
	return j
end
function WW.for_callout(r)
	local CO = require("callouts")
	local sc = CO.script(r)
	if sc == nil then
		if r.quest ~= nil then
			sc = require("qscript").find(r.quest)
		else
			local e = require("quests").find(r.daily or "")
			sc = e and require("qscript").find(e.script or e.name) or nil
		end
	end
	local items, monsters = named_in(sc)
	return { key = CO.job_key(r), label = "Callout: " .. tostring(r.name) .. " (" .. CO.what(r) .. ")", items = items, monsters = monsters, kind = "callout",
		title = sc and sc.name or nil }
end

-- The rows ------------------------------------------------------------------------------------------------

local ONE = { person = "They stand", item = "Collected", monster = "Hunted", portal = "Stands" }
-- A person's, an item's or a monster's own place: where, whose word, and how many (a monster's spots).
local function own_place()
	local j = WW.job
	if j.kind == "person" then
		local at, by = WH.person(j.title)
		return at, by, 1
	elseif j.kind == "item" then
		local at, by = WH.item_spot(j.title)
		return at, by, 1
	elseif j.kind == "portal" then
		local at = WH.portal_spot(j.title)
		local p = WW.sheet ~= nil and WW.sheet.portal or nil
		return at or p and p.at, at ~= nil and WH.YOU or p and p.by, 1
	end
	local list = require("qscript").my_spots(j.title)
	return list[#list], #list > 0 and WH.YOU or nil, #list
end
-- A role as it stands: who or what, where, whose word, how many places. Set, or else as the quest's own steps say it.
local function role_now(role)
	local j = WW.job
	local r = WH.role({ j.key }, role)
	local at, by = WH.role_place(r, role)
	local what = r and (r.name or r.what) or nil
	local n = r and r.spots and #r.spots or 0
	if r == nil and role == "giver" and j.entry ~= nil and (j.entry.person or j.entry.who or "") ~= "" then
		return j.entry.person or j.entry.who, j.entry.npc, WH.DATA, 0
	end
	local QS = require("qscript")
	local sc = QP.script(j.title)
	local step = nil
	for _, st in ipairs(sc and sc.steps or {}) do
		if role == "giver" and st.op == "talk" and step == nil or role == "turnin" and st.op == "give"
			or role == "hunt" and (st.op == "kill" or st.op == "collect") and step == nil
			or role == "collect" and (st.op == "loot" or st.op == "pickup" or st.op == "grab" or st.op == "collect") and step == nil then
			step = st
		end
	end
	if step ~= nil then
		local name = (role == "turnin" and step.b) or (role == "hunt" and step.op == "collect" and step.b) or step.a
		what = what or name
		if at == nil then
			local whose = sc.yours and WH.YOU or WH.DATA
			if role == "giver" or role == "turnin" then
				at, by = WH.person_known(name or "")
				if at == nil then
					at, by = step.at, step.at and whose or nil
				end
				if at == nil then
					at, by = WH.person(name or "")
				end
			elseif role == "hunt" then
				local spots, known = QS.spots_for(name or "", step.at, step.op == "collect" and step.a or nil)
				if known or step.at ~= nil then
					at, by, n = known and spots[1] or step.at, whose, known and #spots or 0
				end
			elseif step.op ~= "collect" then
				at, by = WH.item_spot(name or "")
				if at == nil then
					at, by = step.at, step.at and whose or nil
				end
			end
		end
	end
	return what or (role == "hunt" and j.monsters[1]) or (role == "collect" and j.items[1]) or nil, at, by, n
end
local function role_rows()
	local j = WW.job
	if j == nil then
		return { { "", "Find something above and click it.", "", "" } }
	end
	-- (What the quest's page has after them: everyone and everything else its steps go to.)
	local function more(rows)
		for _, r in ipairs(WW.sheet and WW.sheet.rows or {}) do
			rows[#rows + 1] = { r.label, r.name .. (r.more or ""), r.place ~= "" and r.place or r.kind == "info" and "" or "not set", r.by and by_words(r.by) or "-" }
		end
		return rows
	end
	if ONE[j.kind] ~= nil then
		local at, by, n = own_place()
		return more{ { ONE[j.kind], j.title .. (n > 1 and string.format("  (%d spots)", n) or ""), at and WH.words(at) or "not set", at and by_words(by) or "-" } }
	end
	local rows = {}
	for _, role in ipairs(WH.ROLES) do
		local what, at, by, n = role_now(role)
		rows[#rows + 1] = { WH.ROLE_WORDS[role], (what or "-") .. ((n or 0) > 1 and string.format("  (%d spots)", n) or ""),
			at and WH.words(at) or (role == "collect" and what ~= nil and "off what's hunted") or "not set", at and by_words(by) or "-" }
	end
	return more(rows)
end
-- The row of the quest's page selected, past the first ones; or nil.
local function page_row()
	local j = WW.job
	local first = j ~= nil and ONE[j.kind] ~= nil and 1 or #WH.ROLES
	return WW.row ~= nil and WW.row > first and WW.sheet ~= nil and WW.sheet.rows[WW.row - first] or nil
end
-- The page, put together in a task (its steps worked out first, where nobody wrote any): the last asked for wins.
function WW.make_sheet()
	local j = WW.job
	WW.sheet_n, WW.sheet_rev, WW.sheet_at = (WW.sheet_n or 0) + 1, KB.rev, os.clock()
	local mine = WW.sheet_n
	if j == nil then
		WW.sheet = nil
		return
	end
	C.spawn("knowledge", function()
		if ONE[j.kind] == nil and j.title ~= nil and QP.script(j.title) == nil then
			WW.working = j.title
			QP.work(j.title)
			WW.working = nil
			if mine ~= WW.sheet_n then
				return
			end
			if QP.script(j.title) ~= nil and #j.items == 0 and #j.monsters == 0 then
				j.items, j.monsters = named_in(QP.script(j.title))
			end
		end
		local have = {}
		if ONE[j.kind] == nil then
			for _, role in ipairs(WH.ROLES) do
				C.breathe(8)
				if mine ~= WW.sheet_n then
					return
				end
				local what, at = role_now(role)
				if what ~= nil then
					have[string.lower(what)] = WH.words(at)
				end
			end
		end
		local page = QP.build(j, have)
		if mine == WW.sheet_n then
			WW.sheet = page
			if WW.text_for ~= page.text then
				WW.text_for = page.text
				put("kb_text", "value", page.text ~= "" and page.text or "No write-up for this one.")
			end
			WW.refresh()
		end
	end)
end
local function found_rows()
	local rows = {}
	for _, e in ipairs(KB.shown) do
		rows[#rows + 1] = { e.name, KB.KIND_WORDS[e.kind] or "", KB.is_mine(e) and "changed by you" or "" }
	end
	if #rows == 0 then
		rows[1] = { WW.searching and "Looking..." or "Nothing by that name. New Quest adds it.", "", "" }
	end
	return rows
end
-- The steps of what's open: the script (yours, or Big Brother's), or nil.
local function script()
	local j = WW.job
	return j ~= nil and j.title ~= nil and ONE[j.kind] == nil and QP.script(j.title) or nil
end
local function step_rows()
	local sc = script()
	local rows = {}
	for i, st in ipairs(sc and sc.steps or {}) do
		local w, at = KB.step_words(st)
		-- (Where it goes, not where the steps were written for.)
		at = WW.sheet ~= nil and WW.sheet.at[i] or at
		rows[#rows + 1] = { tostring(i), w, at }
	end
	if #rows == 0 then
		rows[1] = { "", WW.job == nil and "Find something above and click it." or ONE[WW.job.kind] and "Only quests, dailies and guide entries have steps." or WW.working ~= nil and "Working its steps out from its write-up..." or "No steps yet: Lazy Mode does it from the places alone. Add the first below.", "" }
	end
	return rows
end
-- A fact as it stands; `plain`: without yours.
local function stock(field, plain)
	local j = WW.job
	local v = nil
	if plain then
		v = KB.base_role(j.key, field)
	else
		v = KB.fact(j.key, field)
	end
	if v ~= nil then
		return v
	end
	local e = j.of
	local q = e and e.retail
	local g = e and e.guide and require("guide").by(e.guide) or nil
	if plain and g ~= nil and g.own ~= nil and g.own[field] ~= nil then
		return g.own[field] or nil
	elseif g ~= nil and g[field] ~= nil then
		return g[field]
	elseif j.entry ~= nil and field == "hours" then
		for _, k in ipairs(require("quests").KNOWN) do
			if k.key == j.entry.key then
				return k.hours or 20
			end
		end
		return 20
	elseif q ~= nil then
		return field == "level" and q.level > 0 and q.level or field == "hours" and q.timer > 0 and q.timer or field == "reward" and q.reward or nil
	end
	return nil
end
local FACT_ROWS = { { "level", "Level" }, { "enl", "ENL" }, { "hours", "Every (hours)" }, { "reward", "Pays" }, { "note", "About it" } }
local function about()
	local j = WW.job
	if j == nil then
		return ""
	end
	local parts = {}
	for i = 1, 4 do
		local v = stock(FACT_ROWS[i][1])
		if v ~= nil and v ~= "" then
			parts[#parts + 1] = (i == 3 and "every " .. tostring(v) .. " hours") or (FACT_ROWS[i][2] .. " " .. (type(v) == "number" and string.format("%g", v) or tostring(v)))
		end
	end
	return table.concat(parts, "   ")
end
local function fill_facts()
	local j = WW.job
	WW.facts = {}
	for _, f in ipairs(FACT_ROWS) do
		local v = j ~= nil and ONE[j.kind] == nil and stock(f[1]) or nil
		WW.facts[f[1]] = v ~= nil and (type(v) == "number" and string.format("%g", v) or tostring(v)) or ""
		put("kb_f_" .. f[1], "value", WW.facts[f[1]])
	end
	put("kb_notes", "value", j ~= nil and KB.notes(j.key) or "")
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
function WW.refresh()
	if win == nil then
		return
	end
	local last = KB.last()
	put("wh_for", "text", WW.job and tostring(WW.job.label) or "Nothing selected")
	put("kb_about", "text", about())
	put("kb_list", "rows", found_rows())
	put("kb_more", "text", KB.more > 0 and string.format("%d more: type more of the name.", KB.more) or "")
	put("wh_roles", "rows", role_rows())
	put("kb_steps", "rows", step_rows())
	put("kb_whose", "text", (function()
		local sc = script()
		return sc == nil and "" or sc.yours and "These are your steps." or sc.worked and "Worked out from its write-up; Do It and Guide Me go by them. Change any and they become yours."
			or "Big Brother's steps. Change any and they become yours."
	end)())
	put("wh_tasks", "rows", task_rows())
	put("wh_note", "text", WW.note or "What you change here is yours alone: it stays on this PC and is always used first.")
	put("kb_undo", "text", last and ("Undo: " .. (#last > 40 and string.sub(last, 1, 40) .. "..." or last)) or "Undo")
	WH.changed, KB.changed = false, false
	-- (Something set or taken back: its page again.)
	if WW.job ~= nil and WW.sheet ~= nil and KB.rev ~= WW.sheet_rev then
		WW.make_sheet()
	end
end

local function save_notes()
	if WW.notes_at ~= nil then
		WW.notes_at = nil
		WH.save()
	end
end
local function open_job(job)
	save_notes()
	WW.job, WW.row, WW.step, WW.note, WW.typed = job, nil, nil, nil, ""
	WW.sheet = nil
	put("wh_name", "value", "")
	-- (A person's or an item's one row needs no picking.)
	if job ~= nil and ONE[job.kind] ~= nil then
		WW.row = 1
	end
	fill_facts()
	WW.refresh()
	WW.make_sheet()
end
-- Looks for what's typed, in a task; the last asked for wins.
local function search()
	WW.search_at = nil
	WW.asked = (WW.asked or 0) + 1
	local mine = WW.asked
	WW.searching = true
	C.spawn("knowledge", function()
		KB.search(WW.words, WW.filter)
		if mine == WW.asked then
			WW.searching = false
			WW.refresh()
		end
	end)
end
WW.search = search

-- `tab`: the page to open on ("Steps" is 2).
function WW.open(job, tab)
	WW.tab = tab or WW.tab
	if win ~= nil and tab ~= nil then
		pcall(function() win:get("kb_tabs").selected = tab end)
	end
	if win ~= nil then
		if job ~= nil then
			open_job(job)
		end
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
	local kinds = {}
	for i, s in ipairs(KB.STEPS) do
		kinds[i] = s[1]
	end
	win = C.ui_window{ id = "where", title = "Quest Knowledge Base", width = 118, height = 46, resizable = true,
		ui.row{ ui.input{ id = "kb_find", text = "Find", value = WW.words, grow = 1, placeholder = "a quest, a daily, an NPC, an item, a monster" },
			ui.choice{ id = "kb_filter", text = "", options = KB.FILTERS, value = WW.filter }, ui.button{ id = "kb_new", text = "New Quest" } },
		ui.list{ id = "kb_list", columns = { { title = "Name", grow = 1 }, { title = "What", width = 18 }, { title = "", width = 16 } }, rows = {}, height = 8, grow = 1 },
		ui.label{ id = "kb_more", text = "", color = DIM },
		ui.label{ id = "wh_for", text = "", color = ACCENT },
		ui.label{ id = "kb_about", text = "", color = DIM },
		ui.tabs{ id = "kb_tabs", selected = WW.tab, grow = 1,
			ui.group{ title = "Who and where",
				ui.list{ id = "wh_roles", columns = { { title = "", width = 13 }, { title = "Who or what", grow = 1 }, { title = "Where", width = 22 }, { title = "From", width = 20 } }, rows = {}, height = 4 },
				ui.input{ id = "wh_name", text = "Name", value = WW.typed, grow = 1, placeholder = "when it isn't selected in the game" },
				buttons({ "wh_giver", "Selected NPC Gives It" }, { "wh_turnin", "Selected NPC Takes It In" }, { "wh_hunt", "Hunt Here" }, { "wh_collect", "Collect Here" }),
				buttons({ "wh_here", "Selected Row: Where I Stand" }, { "wh_map", "Selected Row: Next Map Click" }, { "wh_go", "Go There" }, { "wh_clear", "Clear Selected Row" }) },
			ui.group{ title = "Steps",
				ui.list{ id = "kb_steps", columns = { { title = "", width = 4 }, { title = "Step", grow = 1 }, { title = "Where", width = 26 } }, rows = {}, height = 6 },
				ui.label{ id = "kb_whose", text = "", color = DIM },
				ui.row{ ui.choice{ id = "kb_s_kind", text = "Step", options = kinds, value = WW.sk },
					ui.input{ id = "kb_s_a", text = "Who or what", value = WW.sa, grow = 1 }, ui.button{ id = "kb_s_take", text = "Use Selected" } },
				ui.row{ ui.input{ id = "kb_s_b", text = "From, to or on", value = WW.sb, grow = 1 }, C.ui_number{ id = "kb_s_n", text = "How many", value = WW.sn, min = 1, max = 9999, step = 1 },
					ui.choice{ id = "kb_s_at", text = "Place", options = WW.PLACES, value = WW.sat } },
				buttons({ "kb_s_add", "Add Step" }, { "kb_s_set", "Change Selected Step" }, { "kb_s_up", "Up" }, { "kb_s_down", "Down" }, { "kb_s_del", "Remove Step" }) },
			ui.group{ title = "Facts",
				ui.row{ ui.input{ id = "kb_f_level", text = "Level", value = "", width = 10 }, ui.input{ id = "kb_f_enl", text = "ENL", value = "", width = 10 },
					ui.input{ id = "kb_f_hours", text = "Every (hours)", value = "", width = 10 }, ui.input{ id = "kb_f_reward", text = "Pays", value = "", grow = 1 } },
				ui.input{ id = "kb_f_note", text = "About it", value = "", grow = 1 },
				buttons({ "kb_f_save", "Save Facts" }) },
			ui.group{ title = "Write-up",
				ui.textbox{ id = "kb_text", value = "", editable = false, height = 12 } },
			ui.group{ title = "My notes",
				ui.textbox{ id = "kb_notes", value = "", editable = true, height = 9 } },
			ui.group{ title = "Kill tasks",
				ui.toggle{ id = "wh_handin", text = "Hand in a kill task by itself when the game says it's done, then back to where I was", value = WH.handing_in() },
				ui.list{ id = "wh_tasks", columns = { { title = "Kill task", width = 24 }, { title = "Killed", width = 16 }, { title = "Hand in to", grow = 1 }, { title = "They stand", width = 30 } }, rows = {}, height = 5 },
				buttons({ "wh_task_npc", "Selected NPC Takes This Task" }, { "wh_task_now", "Hand In Now" }, { "wh_task_forget", "Forget Task" }) } },
		ui.label{ id = "wh_note", text = "", color = DIM },
		buttons({ "kb_do", "Do It" }, { "kb_undo", "Undo" }, { "kb_restore", "Back to Big Brother's" }, { "kb_save_npc", "Save Selected NPC" }, { "kb_share", "Share" }, { "kb_everyone", "Export for Everyone" }, { "kb_cancel", "Cancel" }),
	}
	open_job(job or WW.job)
	win:show()
	search()
end

-- The buttons ---------------------------------------------------------------------------------------------

local function say(fmt, ...)
	WW.note = string.format(fmt, ...)
	C.say("Knowledge Base: " .. WW.note)
	WH.changed = true
end
-- What was set: in the window alone (it's yours, and the chat's words go in Collect Logs).
local function set(fmt, ...)
	WW.note = string.format(fmt, ...)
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
		say("find something in the list and click it first.")
		return false
	end
	return true
end
-- A quest, a daily or a guide entry open (not a person, an item or a monster).
local function need_quest()
	if not need_job() then
		return false
	elseif ONE[WW.job.kind] ~= nil then
		say("that's for a quest. For %s, use Selected Row: Where I Stand.", WW.job.title)
		return false
	end
	return true
end
local ROW_ROLE = { "giver", "turnin", "hunt", "collect" }

local function person_role(role)
	if not need_quest() then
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
	KB.edit(WH.ROLE_WORDS[role] .. " of " .. WW.job.label, function() WH.set_role(WW.job.key, role, { name = name, at = at, label = WW.job.label }) end)
	set("%s: %s %s, at %s.", WW.job.label, role == "giver" and "the quest is given by" or "it's handed in to", name, WH.words(WH.place(at)))
end
local function spot_role(role)
	if not need_quest() then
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
	KB.edit(WH.ROLE_WORDS[role] .. " of " .. WW.job.label, function() WH.set_role(WW.job.key, role, { at = at, what = what, label = WW.job.label }) end)
	set("%s: %s %s here (%s).", WW.job.label, role == "hunt" and "hunt" or "collect", what or "its monsters", WH.words(at))
end
-- Sets the selected row's place.
local function set_row(at, how)
	if not need_job() then
		return
	end
	local j = WW.job
	local r0 = page_row()
	if r0 ~= nil then
		if r0.kind == "info" then
			say("that line is the game's own data. To change where it is, select the first line.")
			return
		elseif at.cell == nil and r0.kind ~= "person" then
			say("stand where it is for that one: a map click isn't exact enough.")
			return
		end
		KB.edit("where " .. r0.name .. " is", function() return QP.set_row(j, r0, at) end)
		set("%s: set %s (%s). Every way of doing the quest goes there now.", r0.name, how, WH.words(at))
		return
	end
	if ONE[j.kind] ~= nil then
		local ok = KB.edit("where " .. j.title .. " is", function()
			if j.kind == "person" then
				return WH.set_person(j.title, at, WH.YOU)
			elseif j.kind == "item" then
				return WH.add_item_spot(j.title, at, WH.YOU)
			elseif j.kind == "portal" then
				return at.cell ~= nil and WH.set_portal(j.title, at)
			end
			return require("qscript").add_spot(j.title, at)
		end)
		if ok then
			set("%s: set %s (%s).", j.title, how, WH.words(at))
		else
			say("stand where it is for that one: a map click isn't exact enough.")
		end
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
		KB.edit(WH.ROLE_WORDS[role] .. " of " .. j.label, function() WH.set_role(j.key, role, { name = name, at = at, label = j.label }) end)
	else
		local what = trim(WW.typed) ~= "" and trim(WW.typed) or (r and r.what) or (role == "hunt" and WW.job.monsters[1]) or (role == "collect" and WW.job.items[1]) or nil
		KB.edit(WH.ROLE_WORDS[role] .. " of " .. j.label, function() WH.set_role(j.key, role, { at = at, what = what, label = j.label }) end)
	end
	set("%s: %s set %s (%s).", WW.job.label, WH.ROLE_WORDS[role], how, WH.words(at))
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
	local j = WW.job
	local r = page_row() or j ~= nil and j.kind == "portal" and { kind = "portal", name = j.title } or nil
	local at = QP.here(r)
	if at ~= nil then
		set_row(at, "to where you stand")
	end
end
CLICKS.wh_map = function()
	if not need_job() then
		return
	end
	if ROW_ROLE[WW.row or 0] == nil and page_row() == nil then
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
	local r0 = page_row()
	if r0 ~= nil then
		travel(r0.at, r0.name, r0.kind == "person" and r0.name or nil)
		return
	end
	if ONE[WW.job.kind] ~= nil then
		local at = own_place()
		travel(at, WW.job.title, WW.job.kind == "person" and WW.job.title or nil)
		return
	end
	-- (With no row selected: the quest giver.)
	local role = ROW_ROLE[WW.row or 1]
	local what, at = role_now(role)
	if at == nil and role == "giver" and WW.job.entry ~= nil then
		require("quests").go_entry(WW.job.entry, "npc")
		return
	end
	travel(at, what or WW.job.label, (role == "giver" or role == "turnin") and what or nil)
end
CLICKS.wh_clear = function()
	if not need_job() then
		return
	end
	local j = WW.job
	local r0 = page_row()
	if r0 ~= nil then
		if r0.kind ~= "info" then
			KB.edit("where " .. r0.name .. " is", function() return QP.set_row(j, r0, nil) end)
			set("%s: cleared (Big Brother's own is used again).", r0.name)
		end
		return
	end
	if ONE[j.kind] ~= nil then
		KB.edit("where " .. j.title .. " is", function()
			if j.kind == "person" then
				WH.forget_person(j.title)
			elseif j.kind == "item" then
				WH.forget_item(j.title)
			elseif j.kind == "portal" then
				WH.set_portal(j.title, nil)
			else
				require("qscript").clear_spots(j.title)
			end
		end)
		set("%s: cleared.", j.title)
		return
	end
	local role = ROW_ROLE[WW.row or 0]
	if role == nil then
		say("select a row first.")
		return
	end
	KB.edit(WH.ROLE_WORDS[role] .. " of " .. j.label, function() WH.clear_role(j.key, role) end)
	set("%s: %s cleared (Big Brother's own is used again).", j.label, WH.ROLE_WORDS[role])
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
	KB.edit("where " .. tostring(o.name) .. " is", function() WH.set_person(tostring(o.name), o.position, WH.YOU) end)
	set("%s: handed in to %s, at %s.", tostring(t.many), tostring(o.name), WH.words(WH.place(o.position)))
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
CLICKS.kb_save_npc = function()
	local o = selected_npc()
	if o == nil then
		say("click the NPC in the game first.")
		return
	end
	KB.edit("where " .. tostring(o.name) .. " is", function() WH.set_person(tostring(o.name), o.position, WH.YOU) end)
	set("%s is at %s: every quest, daily and callout that names them goes there.", tostring(o.name), WH.words(WH.place(o.position)))
	search()
end

-- Steps: any change makes the whole list yours.
local function lines_now()
	local out = {}
	local sc = script()
	for _, st in ipairs(sc and sc.steps or {}) do
		out[#out + 1] = KB.full_line(st)
	end
	return out
end
local function put_lines(lines, what)
	local j = WW.job
	KB.edit("the steps of " .. j.label, function() KB.set_steps(j.title, lines) end)
	set("%s: %s.", j.label, what)
end
local function need_steps()
	if not need_quest() then
		return false
	elseif WW.job.title == nil then
		say("this callout has steps of its own: change them under Callouts.")
		return false
	elseif require("qscript").running == WW.job.title then
		say("it's running now: press Cancel first.")
		return false
	end
	return true
end
-- The step as picked, or nil (said why).
local function picked_step()
	local at = nil
	if WW.sat == WW.PLACES[2] then
		at = here()
	elseif WW.sat == WW.PLACES[3] then
		local sc = script()
		local st = sc and sc.steps[WW.step or 0]
		at = st and st.at or nil
	end
	local line, why = KB.step_line(WW.sk, WW.sa, WW.sb, WW.sn, at)
	if line == nil then
		say("this step needs %s.", why)
	end
	return line
end
CLICKS.kb_s_add = function()
	if not need_steps() then
		return
	end
	local line = picked_step()
	if line ~= nil then
		local lines = lines_now()
		-- (After the selected one; else at the end.)
		local i = WW.step ~= nil and lines[WW.step] ~= nil and WW.step + 1 or #lines + 1
		table.insert(lines, i, line)
		put_lines(lines, "step " .. i .. " added")
		WW.step = i
		put("kb_steps", "selected", i)
	end
end
CLICKS.kb_s_set = function()
	if not need_steps() then
		return
	end
	local lines = lines_now()
	if lines[WW.step or 0] == nil then
		say("click the step in the list first.")
		return
	end
	local line = picked_step()
	if line ~= nil then
		lines[WW.step] = line
		put_lines(lines, "step " .. WW.step .. " changed")
	end
end
local function move(by)
	if not need_steps() then
		return
	end
	local lines, i = lines_now(), WW.step or 0
	if lines[i] == nil then
		say("click the step in the list first.")
	elseif lines[i + by] ~= nil then
		lines[i], lines[i + by] = lines[i + by], lines[i]
		put_lines(lines, "step moved")
		WW.step = i + by
		put("kb_steps", "selected", WW.step)
	end
end
CLICKS.kb_s_up = function() move(-1) end
CLICKS.kb_s_down = function() move(1) end
CLICKS.kb_s_del = function()
	if not need_steps() then
		return
	end
	local lines = lines_now()
	if lines[WW.step or 0] == nil then
		say("click the step in the list first.")
		return
	elseif #lines == 1 then
		say("that's the last step. Back to Big Brother's takes your steps off.")
		return
	end
	table.remove(lines, WW.step)
	put_lines(lines, "step removed")
	WW.step = nil
end
CLICKS.kb_s_take = function()
	local ok, o = pcall(game.selection)
	if not ok or o == nil then
		say("select it in the game first.")
		return
	end
	-- (A corpse: the monster it was.)
	local name = string.gsub(tostring(o.name), "^Corpse of ", "")
	WW.sa = name
	put("kb_s_a", "value", name)
end
CLICKS.kb_f_save = function()
	if not need_quest() then
		return
	end
	local j = WW.job
	local bad = nil
	KB.edit("the facts of " .. j.label, function()
		for _, f in ipairs(FACT_ROWS) do
			local field, text = f[1], trim(WW.facts[f[1]])
			local v = text
			if KB.FACTS[field] then
				v = tonumber(text)
				if text ~= "" and (v == nil or v < 0) then
					bad, v = f[2], KB.fact(j.key, field)
				end
			end
			if v == "" then
				v = nil
			end
			-- (Yours only where it isn't what Big Brother has already.)
			KB.set_fact(j.key, field, nil)
			if v ~= nil and v ~= stock(field, true) then
				KB.set_fact(j.key, field, v)
			end
		end
	end)
	WW.job = j.of ~= nil and WW.for_entry(j.of) or j
	fill_facts()
	if bad ~= nil then
		say("%s has to be a number; left as it was.", bad)
	else
		set("%s: facts saved. An empty box goes back to Big Brother's own.", j.label)
	end
end
CLICKS.kb_new = function()
	local e, why = KB.new(WW.words)
	if e == nil then
		say("%s.", why)
		return
	end
	open_job(WW.for_entry(e))
	set(why ~= nil and "%s is here already." or "%s added. Set who gives it and where, or add its steps.", e.name)
	search()
end
CLICKS.kb_undo = function()
	local was = KB.undo()
	if was == nil then
		say("nothing to undo.")
		return
	end
	fill_facts()
	set("Undone: %s.", was)
	search()
end
CLICKS.kb_share = function()
	local j = WW.job
	require("sharewin").open(j ~= nil and { { "Quest", j.title or j.label } } or nil, 1)
end
-- What you changed of it, as lines CyberChrist can put in the live info: to a file, by your own press, and no notes.
CLICKS.kb_everyone = function()
	if not need_job() then
		return
	end
	local j = WW.job
	C.spawn("knowledge", function()
		local ok, name, n = pcall(QP.export, j)
		if not ok then
			set("Export failed: %s", tostring(name))
		elseif n == 0 then
			set("%s: nothing of it changed by you, or found moved, yet.", j.label)
		else
			set("%s: what you changed is in %s, in Big Brother's data folder (never your notes). Send it to CyberChrist to have it put right for everyone.", j.label, name)
		end
		WW.refresh()
	end)
end
CLICKS.kb_restore = function()
	if not need_job() then
		return
	end
	local j = WW.job
	local e = j.of or { name = j.title or j.label, jk = j.key, kind = j.kind, script_name = j.title }
	local did = KB.restore(e)
	fill_facts()
	set(did and "%s: Big Brother's own again (your notes are kept; Undo brings yours back)." or "%s: nothing of yours to take off.", e.name)
	search()
end
CLICKS.kb_cancel = function()
	WW.picking = nil
	local QS, Z = require("qscript"), require("lazy")
	if QS.running ~= nil then
		QS.stop()
	end
	if Z.on then
		Z.stop()
	end
	C.cancel()
end
CLICKS.kb_do = function()
	if not need_quest() then
		return
	end
	local j, QS = WW.job, require("qscript")
	local d = j.entry ~= nil and require("quests").find(j.entry.key) or nil
	if d ~= nil then
		require("lazy").start(require("quests"), d)
		return
	end
	-- (One of the Quests tab's: as its Do It.)
	if j.kind == "quest" and j.of ~= nil and j.of.retail ~= nil then
		QP.do_it(j.of.retail)
		return
	end
	local sc = script()
	if sc == nil then
		say("%s has no steps yet: add them under Steps%s.", j.label, j.kind == "guide" and ", or add it to your dailies" or "")
		return
	end
	C.spawn("knowledge", function()
		QS.job_keys = { j.key }
		-- (You pressed it, so what's yours to do is asked of you.)
		QS.assist = true
		pcall(QS.run, sc)
		QS.job_keys, QS.assist = nil, nil
	end)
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
	elseif e.id == "kb_list" then
		local en = KB.shown[row or 0]
		if en ~= nil then
			open_job(WW.for_entry(en))
		end
	elseif e.id == "kb_steps" then
		-- (What the step is, into the boxes, to change it from there.)
		WW.step = row
		local sc = script()
		local st = sc and sc.steps[row or 0]
		if st ~= nil then
			local word = st.op == "recall" and string.find(string.lower(st.line or ""), "spell", 1, true) and "recall spell" or st.op
			for _, k in ipairs(KB.STEPS) do
				if k[2] == word then
					WW.sk = k[1]
					put("kb_s_kind", "value", WW.sk)
				end
			end
			WW.sa, WW.sb, WW.sn, WW.sat = st.a or "", st.b or "", st.n or 1, st.at ~= nil and WW.PLACES[3] or WW.PLACES[1]
			put("kb_s_a", "value", WW.sa)
			put("kb_s_b", "value", WW.sb)
			put("kb_s_at", "value", WW.sat)
			C.num_show("where", "kb_s_n", WW.sn)
		end
	end
	return true
end
function WW.change(e)
	if e.window ~= "where" then
		return false
	end
	local fact = string.match(tostring(e.id), "^kb_f_(%a+)$")
	if fact ~= nil then
		WW.facts[fact] = tostring(e.value or "")
	elseif e.id == "kb_find" then
		WW.words, WW.search_at = tostring(e.value or ""), os.clock()
	elseif e.id == "kb_filter" then
		WW.filter = e.value
		search()
	elseif e.id == "kb_notes" then
		if WW.job ~= nil then
			KB.set_notes(WW.job.key, tostring(e.value or ""))
			WW.notes_at = os.clock()
		end
	elseif e.id == "kb_s_kind" then
		WW.sk = e.value
	elseif e.id == "kb_s_a" then
		WW.sa = tostring(e.value or "")
	elseif e.id == "kb_s_b" then
		WW.sb = tostring(e.value or "")
	elseif e.id == "kb_s_n" then
		WW.sn = tonumber(e.value) or 1
	elseif e.id == "kb_s_at" then
		WW.sat = e.value
	elseif e.id == "wh_name" then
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
		save_notes()
		win, WW.picking = nil, nil
	end
end
function WW.tick()
	if WW.notes_at ~= nil and os.clock() - WW.notes_at > 3 then
		save_notes()
	end
	if win == nil then
		return
	end
	-- (Typing: looked for once you pause.)
	if WW.search_at ~= nil and os.clock() - WW.search_at > 0.4 then
		search()
	elseif WH.changed or KB.changed then
		-- (Someone seen passing by isn't worth the whole page again at once.)
		local again = KB.rev ~= WW.sheet_rev or WH.changed and os.clock() - (WW.sheet_at or 0) > 10
		WW.refresh()
		if again then
			WW.make_sheet()
		end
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
