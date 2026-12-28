-- The Share window (share.lua, runrec.lua): Give, Bring In, Record a Run.
local C = require("core")
local SH = require("share")
local RR = require("runrec")
local SW = { changed = true, tab = 1, filter = "Everything", find = "", file_name = "", busy = nil, picked = nil, got_filter = "Everything" }

local DIM, ACCENT, GOOD = "#A8A29A", "#8FC7F0", "#9BD49B"
local low = string.lower
local win = nil
local FILTERS = { "Everything", "Ticked", "Quests", "Callouts", "Loops", "Routes", "NPC places", "Item places", "Monster places", "Kill tasks", "Portals" }
local FILTER_OF = { Quests = "Quest", Callouts = "Callout", Loops = "Loop", Routes = "Route", ["NPC places"] = "NPC place", ["Item places"] = "Item place",
	["Monster places"] = "Monster place", ["Kill tasks"] = "Kill task", Portals = "Portal" }
local GOT_FILTERS = { "Everything", "Ticked", "New", "Different", "You have it" }
local NO_FILE = "(no file in the share folder yet)"
SW.MOST = 300 -- rows shown; the rest are found by typing
local FOLDER = "%APPDATA%\\Pyreal\\plugin-data\\com.cyberchrist.bigbrother\\share"

local function node(id)
	return win ~= nil and win:get(id) or nil
end
local function set(id, prop, v)
	local n = node(id)
	if n ~= nil then
		n[prop] = v
	end
end
local function say(fmt, ...)
	SW.note = string.format(fmt, ...)
	SW.changed = true
end
-- One thing at a time, each in a task of its own.
local function work(words, fn)
	if SW.busy ~= nil then
		return
	end
	SW.busy, SW.changed = words, true
	C.spawn("share", function()
		local ok, err = pcall(fn)
		SW.busy, SW.changed = nil, true
		if not ok then
			say("That didn't work: %s", tostring(err))
		end
	end)
end

local function gather()
	work("Looking at what you have...", function() SW.list = SH.gather() end)
end
local function files_now()
	SW.files = SH.files()
	SW.changed = true
end

local function shown(list, ticks, ok)
	local out, words = {}, low(SW.find or "")
	local more = 0
	for _, r in ipairs(list or {}) do
		C.breathe(0.5)
		if ok(r, ticks) and (words == "" or string.find(low(r.name), words, 1, true) or string.find(low(r.note or ""), words, 1, true)) then
			if #out < SW.MOST then
				out[#out + 1] = r
			else
				more = more + 1
			end
		end
	end
	return out, more
end
local function count(t)
	local n = 0
	for _, v in pairs(t) do
		n = n + (v and 1 or 0)
	end
	return n
end

function SW.refresh()
	if win == nil then
		return
	end
	SW.changed, RR.changed = false, false
	local ticks = SH.ticks
	local more
	SW.rows, more = shown(SW.list, ticks, function(r, t)
		return SW.filter == "Everything" or SW.filter == "Ticked" and t[r.id] or r.kind == FILTER_OF[SW.filter]
	end)
	local rows = {}
	for i, r in ipairs(SW.rows) do
		C.breathe(0.5)
		rows[i] = { ticks[r.id] and "X" or "", r.kind, ticks[r.id] and { text = r.name, color = GOOD } or r.name, r.note or "" }
	end
	set("sh_list", "rows", #rows > 0 and rows or { { "", "", SW.list == nil and "Looking..." or "Nothing here.", "" } })
	set("sh_count", "text", string.format("%d ticked%s", count(ticks), more > 0 and string.format(". %d more: type in Find to see them", more) or ""))
	set("sh_needs", "value", SH.needs)
	-- Bring In.
	local names = SW.files or {}
	set("sg_file", "options", #names > 0 and names or { NO_FILE })
	if SW.picked == nil or #names == 0 then
		SW.picked = names[#names]
	end
	set("sg_file", "value", SW.picked or NO_FILE)
	SW.got_rows, more = shown(SH.got, SH.got_ticks, function(r, t)
		return SW.got_filter == "Everything" or SW.got_filter == "Ticked" and t[r.id] or r.status == SW.got_filter
	end)
	rows = {}
	for i, r in ipairs(SW.got_rows) do
		C.breathe(0.5)
		local on = SH.got_ticks[r.id]
		rows[i] = { on and "X" or "", r.kind, on and { text = r.name, color = GOOD } or r.name, r.status or "", r.note or "" }
	end
	set("sg_list", "rows", #rows > 0 and rows or { { "", "", SH.got == nil and "Pick a file and press Open." or "Nothing here.", "", "" } })
	set("sg_count", "text", SH.got ~= nil and string.format("%d in it, %d ticked%s", #SH.got, count(SH.got_ticks), more > 0 and string.format(". %d more: type in Find", more) or "") or "")
	set("sg_undo", "enabled", SH.before ~= nil)
	-- Record a Run.
	rows = {}
	for i, l in ipairs(RR.lines()) do
		rows[i] = { tostring(i), l }
	end
	set("rr_list", "rows", #rows > 0 and rows or { { "", RR.on and "Recording. Do the quest; its steps appear here." or "Nothing recorded yet." } })
	set("rr_go", "text", RR.on and "Stop Recording" or "Start Recording")
	set("rr_state", "text", RR.on and "RECORDING" or "")
	set("sh_note", "text", SW.busy or SW.note or "")
end

-- `ticks`: { { kind, name } } to tick to begin with (Share pressed beside something). `tab`: 1 Give, 2 Bring In, 3 Record.
function SW.open(want, tab)
	SW.tab = tab or SW.tab
	if want ~= nil then
		SH.ticks = {}
		for _, w in ipairs(want) do
			SH.ticks[w[1] .. ":" .. low(w[2])] = true
		end
		SW.filter, SW.find = "Ticked", ""
	end
	SW.note = nil
	if win ~= nil then
		pcall(function()
			win:get("sh_tabs").selected = SW.tab
			win:get("sh_filter").value = SW.filter
			win:get("sh_find").value = SW.find
		end)
		win:show()
	else
		local function buttons(...)
			local r = {}
			for _, b in ipairs({ ... }) do
				r[#r + 1] = ui.button{ id = b[1], text = b[2] }
			end
			return ui.row(r)
		end
		win = C.ui_window{ id = "share", title = "Share", width = 112, height = 40, resizable = true,
			ui.input{ id = "sh_find", text = "Find", value = SW.find, grow = 1 },
			ui.tabs{ id = "sh_tabs", selected = SW.tab, grow = 1,
				ui.group{ title = "Give",
					ui.label{ text = "Click what to share, then Make the File and send it to a friend.", color = DIM },
					ui.row{ ui.choice{ id = "sh_filter", text = "Show", options = FILTERS, value = SW.filter }, ui.button{ id = "sh_all", text = "Tick All Shown" }, ui.button{ id = "sh_none", text = "Untick All" },
						ui.label{ id = "sh_count", text = "", color = DIM, grow = 1 } },
					ui.list{ id = "sh_list", columns = { { title = "", width = 3 }, { title = "Kind", width = 14 }, { title = "Name", grow = 1 }, { title = "What's in it", width = 40 } }, rows = {}, height = 14, grow = 1 },
					ui.toggle{ id = "sh_needs", text = "Add what they use too (a loop's quests; a quest's route, people, items and portals)", value = SH.needs },
					ui.row{ ui.input{ id = "sh_name", text = "File name", value = SW.file_name, placeholder = "FO and Ice Giants", grow = 1 }, ui.button{ id = "sh_make", text = "Make the File" } } },
				ui.group{ title = "Bring In",
					ui.label{ text = "Put the file you were given in this folder, then Look Again:", color = DIM },
					ui.label{ text = FOLDER, color = ACCENT },
					ui.row{ ui.choice{ id = "sg_file", text = "File", options = { NO_FILE }, value = NO_FILE, grow = 1 }, ui.button{ id = "sg_look", text = "Look Again" }, ui.button{ id = "sg_open", text = "Open" } },
					ui.row{ ui.choice{ id = "sg_filter", text = "Show", options = GOT_FILTERS, value = SW.got_filter }, ui.button{ id = "sg_all", text = "Tick All Shown" }, ui.button{ id = "sg_none", text = "Untick All" },
						ui.label{ id = "sg_count", text = "", color = DIM, grow = 1 } },
					ui.list{ id = "sg_list", columns = { { title = "", width = 3 }, { title = "Kind", width = 14 }, { title = "Name", grow = 1 }, { title = "For you", width = 12 }, { title = "What's in it", width = 34 } }, rows = {}, height = 12, grow = 1 },
					buttons({ "sg_add", "Add Ticked" }, { "sg_undo", "Undo Last Add" }) },
				ui.group{ title = "Record a Run",
					ui.label{ text = "Start, do the quest by hand, stop, then save. Big Brother writes down the steps.", color = DIM },
					ui.row{ ui.input{ id = "rr_name", text = "Quest", value = RR.name, placeholder = "Den of Ghosts: the Forgotten One", grow = 1 }, ui.button{ id = "rr_go", text = "Start Recording" }, ui.label{ id = "rr_state", text = "", color = GOOD } },
					ui.list{ id = "rr_list", columns = { { title = "", width = 4 }, { title = "Step", grow = 1 } }, rows = {}, height = 12, grow = 1 },
					buttons({ "rr_spot", "Go Here" }, { "rr_kill", "Kill Selected Monster" }, { "rr_use", "Use Selected Thing" }, { "rr_drop", "Remove Step" }),
					buttons({ "rr_save", "Save as the Quest's Steps" }, { "rr_share", "Share It" }) } },
			ui.label{ id = "sh_note", text = "", color = ACCENT },
		}
		win:show()
	end
	files_now()
	gather()
end

local CLICKS = {}
local function tick_all(rows, ticks)
	for _, r in ipairs(rows or {}) do
		ticks[r.id] = true
	end
	SW.changed = true
end
CLICKS.sh_all = function() tick_all(SW.rows, SH.ticks) end
CLICKS.sh_none = function() SH.ticks, SW.changed = {}, true end
CLICKS.sg_all = function() tick_all(SW.got_rows, SH.got_ticks) end
CLICKS.sg_none = function() SH.got_ticks, SW.changed = {}, true end
CLICKS.sh_make = function()
	if count(SH.ticks) == 0 then
		say("Click something in the list first.")
		return
	end
	work("Making the file...", function()
		SW.list = SH.gather()
		local name, n, failed = SH.write(SW.file_name, SW.list, SH.ticks)
		if name == nil then
			say("No file made: %s.", tostring(n))
			return
		end
		files_now()
		say("Made %s with %d in it%s. It's in %s: send it to your friend.", name, n, #failed > 0 and (" (not: " .. table.concat(failed, ", ") .. ")") or "", FOLDER)
	end)
end
CLICKS.sg_look = function()
	SW.picked = nil
	files_now()
	say(#SW.files > 0 and "%d in the folder." or "Nothing in the folder yet.", #SW.files)
end
CLICKS.sg_open = function()
	local name = SW.picked
	if name == nil then
		say("No file in the share folder yet.")
		return
	end
	work("Reading " .. name .. "...", function()
		local got, bad = SH.read(files.data(SH.DIR .. name))
		if got == nil then
			SH.got = nil
			say("%s: %s.", name, tostring(bad))
			return
		end
		SH.got, SH.got_ticks = got, {}
		local new, other = 0, 0
		for _, r in ipairs(got) do
			-- (New ones ticked to begin with; one that types in chat, or differs from yours, is yours to tick.)
			if r.status == "New" then
				new = new + 1
				SH.got_ticks[r.id] = not (r.kind == "Route" and string.find(r.note, "chat command", 1, true)) or nil
			elseif r.status == "Different" then
				other = other + 1
			end
		end
		say("%s: %d new to you, %d different from yours%s. Look them over, then Add Ticked.", name, new, other, bad > 0 and string.format(", %d not understood", bad) or "")
	end)
end
CLICKS.sg_add = function()
	if SH.got == nil or count(SH.got_ticks) == 0 then
		say("Open a file and tick something first.")
		return
	end
	work("Adding...", function()
		local n, failed = SH.add(SH.got, SH.got_ticks)
		SH.got_ticks = {}
		local again = SH.read(files.data(SH.DIR .. (SW.picked or "")))
		SH.got = again or SH.got
		SW.list = SH.gather()
		say("%d added%s. Callouts and loops come in switched off: look them over, then turn them on.", n, #failed > 0 and (" (not: " .. table.concat(failed, ", ") .. ")") or "")
	end)
end
CLICKS.sg_undo = function()
	work("Undoing...", function()
		say(SH.undo() and "Taken back: everything's as it was before Add Ticked (nav routes added stay in Tank's folder)." or "Nothing to undo.")
		SW.list = SH.gather()
	end)
end
CLICKS.rr_go = function()
	if RR.on then
		RR.stop()
		say("Stopped, %d steps. Look them over, then save them.", #RR.steps)
	else
		RR.start(RR.name)
		say("Recording. Talk to the giver, do the quest, hand it in, then Stop.")
	end
end
local function mark(what)
	local ok, why = RR.mark(what)
	if not ok then
		say("Record a Run: %s.", tostring(why))
	end
end
CLICKS.rr_spot = function() mark("spot") end
CLICKS.rr_kill = function() mark("kill") end
CLICKS.rr_use = function() mark("use") end
CLICKS.rr_drop = function() RR.drop(SW.rr_row) SW.rr_row = nil end
CLICKS.rr_save = function()
	work("Saving...", function()
		RR.stop()
		local title, n = RR.save(RR.name)
		if title == nil then
			say("Not saved: %s.", tostring(n))
			return
		end
		SW.saved = title
		SW.list = SH.gather()
		say("Saved: %s now has these %d steps. Do It in the Quest Knowledge Base runs them.", title, n)
	end)
end
CLICKS.rr_share = function()
	if SW.saved == nil then
		say("Save it first.")
		return
	end
	SW.open({ { "Quest", SW.saved } }, 1)
end

function SW.clicked(e)
	if e.window ~= "share" then
		return false
	end
	local fn = CLICKS[e.id]
	if fn ~= nil then
		fn()
		SW.changed = true
	end
	return true
end
function SW.selected(e)
	if e.window ~= "share" then
		return false
	end
	local i = e.rows and e.rows[1] or 0
	local function flip(rows, ticks)
		local r = rows and rows[i]
		if r ~= nil then
			ticks[r.id] = not ticks[r.id] or nil
		end
	end
	if e.id == "sh_list" then
		flip(SW.rows, SH.ticks)
	elseif e.id == "sg_list" then
		flip(SW.got_rows, SH.got_ticks)
	elseif e.id == "rr_list" then
		SW.rr_row = i
	elseif e.id == "sh_tabs" then
		SW.tab = i
	end
	-- (Unselected again, so the same row can be clicked again.)
	if e.id == "sh_list" or e.id == "sg_list" then
		pcall(function() win:get(e.id).selected = 0 end)
	end
	SW.changed = true
	return true
end
function SW.change(e)
	if e.window ~= "share" then
		return false
	end
	if e.id == "sh_find" then
		SW.find, SW.find_at = tostring(e.value or ""), os.clock()
		return true
	elseif e.id == "sh_filter" then
		SW.filter = e.value
	elseif e.id == "sg_filter" then
		SW.got_filter = e.value
	elseif e.id == "sg_file" then
		SW.picked = e.value ~= NO_FILE and e.value or nil
	elseif e.id == "sh_needs" then
		SH.needs = e.value == true
	elseif e.id == "sh_name" then
		SW.file_name = tostring(e.value or "")
		return true
	elseif e.id == "rr_name" then
		RR.name = tostring(e.value or "")
		return true
	end
	SW.changed = true
	return true
end
function SW.closed(e)
	if e.window == "share" then
		win = nil
	end
end
function SW.tick()
	if win == nil then
		return
	end
	if SW.find_at ~= nil and os.clock() - SW.find_at > 0.4 then
		SW.find_at, SW.changed = nil, true
	end
	if SW.changed or RR.changed then
		SW.refresh()
	end
end

return SW
