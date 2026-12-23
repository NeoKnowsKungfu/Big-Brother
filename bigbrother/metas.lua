-- The metas Tank hunts by: the list on the Hunt tab, and the window their rules are edited in. Tank has the
-- metas and the editor's workings; what is done here is sent to it.

local C = require("core")
local T = require("tank")
local K = { info = nil, picked = nil, changed = true, name = "" }

local ALL = "All states"

-- The metas as Tank has them; inside a task.
function K.read()
	local ok, v = T.ask("bb_metas", {})
	K.info = ok and type(v) == "table" and v or nil
	K.why = not ok and tostring(v) or nil
	K.changed = true
end

function K.status()
	local i = K.info
	if i == nil then
		return K.why or "Waiting for Tank"
	elseif (i.chosen or "") == "" then
		return "No meta in use: Tank just hunts"
	elseif i.loaded == nil then
		return i.chosen .. " can't be read"
	end
	return string.format("%s: %s, in state %s (%d rules%s)", i.loaded, i.running and "running" or "runs when you hunt", tostring(i.state), i.rules or 0,
		(i.lacks or 0) > 0 and string.format(", %d things Tank can't do", i.lacks) or "")
end

-- The list's rows; `selected`, the row picked.
function K.rows(good, dim)
	local rows, selected = {}, nil
	for n, m in ipairs(K.info and K.info.list or {}) do
		local used = K.info.chosen == m.name
		rows[n] = { { text = m.name, color = m.deleted and dim or used and good or nil }, m.yours and "Yours" or "Built in",
			m.deleted and "Deleted" or used and (K.info.running and "Running" or "In use") or "" }
		if m.name == K.picked then
			selected = n
		end
	end
	return rows, selected
end
function K.pick(row)
	local m = K.info and K.info.list[row or 0]
	K.picked = m and m.name
end

-- A button's work in Tank, then the list afresh.
local function act(how, args, after)
	args = args or {}
	args.how = how
	T.act("meta", args, function(said)
		C.say("%s.", (string.gsub(tostring(said), "^%l", string.upper)))
		K.read()
		if after ~= nil then
			after()
		end
	end)
end
local function chosen()
	if K.picked == nil then
		C.say("Click a meta in the list first.")
	end
	return K.picked
end

function K.use()
	if chosen() then
		act("use", { name = K.picked })
	end
end
function K.none()
	act("none")
end
function K.new()
	act("new", { to = K.name })
end
function K.copy()
	if chosen() then
		act("copy", { name = K.picked, to = K.name })
	end
end
local asked, asked_of = -100, nil
function K.delete()
	if not chosen() then
		return
	elseif asked_of ~= K.picked or os.clock() - asked > 8 then
		asked, asked_of = os.clock(), K.picked
		C.say("Press Delete again within 8 seconds to delete %s.", K.picked)
		return
	end
	asked_of = nil
	act("delete", { name = K.picked })
end
function K.restore()
	if chosen() then
		act("restore", { name = K.picked })
	end
end
function K.go(state)
	act("state", { state = state })
end

-- The editor ---------------------------------------------------------------------------------------

local win, open = nil, false
local view = { name = nil, nodes = {}, rules = {}, total = 0, states = {}, chosen = nil, note = "" }
local state = ALL

-- A node out of what Tank sent.
local function node(n)
	local t = {}
	for k, v in pairs(n.p or {}) do
		t[k] = v
	end
	for i, c in ipairs(n.c or {}) do
		t[i] = node(c)
	end
	if n.k == "list" then
		t.rows = t.rows or {}
	end
	return ui[n.k](t)
end

local function note_words()
	if view.note ~= "" then
		return view.note
	end
	return view.total > #view.rules and string.format("The first %d of %d rules: choose a state to see its own", #view.rules, view.total)
		or "Click a rule to change it, or fill in the fields for a new one"
end

local function draw()
	local options, have = { ALL }, state == ALL
	for _, s in ipairs(view.states) do
		table.insert(options, s)
		have = have or s == state
	end
	if not have then
		table.insert(options, state)
	end
	local rows, at = {}, nil
	for i, r in ipairs(view.rules) do
		rows[i] = { tostring(r[1]), r[2], r[3], r[4] }
		at = r[1] == view.chosen and i or at
	end
	local w = { id = "metas", title = "Meta: " .. tostring(view.name), width = 100, height = 36, resizable = true,
		ui.row{ ui.choice{ id = "me_state", text = "Show", options = options, value = state }, ui.label{ id = "me_note", text = note_words(), color = "#8FC7F0", grow = 1 } },
		ui.list{ id = "me_rules", columns = { { title = "#", width = 5 }, { title = "State", width = 14 }, { title = "If", grow = 1 }, { title = "Then", grow = 1 } },
			rows = rows, selected = at, height = 11, grow = 1 } }
	local edit = { title = "The rule" }
	for _, n in ipairs(view.nodes) do
		table.insert(edit, node(n))
	end
	table.insert(w, ui.group(edit))
	win = C.ui_window(w)
end

-- What was done in the editor, sent to Tank in order; what is typed, once the typing stops.
local queue, busy = {}, false
local function work()
	if busy then
		return
	end
	busy = true
	C.spawn("metas", function()
		while #queue > 0 do
			if #queue == 1 and queue[1].what == "change" and queue[1].typed then
				local was
				repeat
					was = queue[1].value
					task.sleep(350)
				until #queue > 1 or queue[1].value == was
			end
			local args = table.remove(queue, 1)
			args.typed = nil
			args.name, args.state = args.what ~= "open" and view.name or nil, state ~= ALL and state or ""
			local ok, v = T.ask("bb_meta_edit", args)
			if not ok then
				view.note = tostring(v)
			else
				view.name, view.note = v.name, v.note or ""
				view.chosen = v.chosen
				view.nodes = v.nodes or view.nodes
				if v.rules ~= nil then
					view.rules, view.total, view.states = v.rules, v.total or 0, v.states or {}
				end
			end
			if open and (not ok or v.nodes ~= nil or v.rules ~= nil) then
				local drawn, err = pcall(draw)
				if not drawn then
					C.say("The meta editor: %s", tostring(err))
				elseif args.what == "open" then
					win:show()
				end
			elseif open and win ~= nil then
				win:get("me_note").text = note_words()
			end
		end
		busy = false
		K.stale = true
	end)
end
local function send(args)
	local last = queue[#queue]
	if last ~= nil and args.what == "change" and last.what == "change" and last.id == args.id then
		last.value = args.value
	else
		table.insert(queue, args)
	end
	work()
end

-- The editor opened in the click itself: Pyreal opens a window only while the plugin answers the player, and shown
-- once Tank had answered (after the click), it stayed shut. Filled in as Tank's answer comes.
local function open_now(name)
	if view.name ~= name then
		view.name, view.rules, view.nodes, view.note, view.chosen = name, {}, {}, "Reading the meta from Tank...", nil
	end
	local drawn = pcall(draw)
	if drawn and win ~= nil then
		win:show()
	end
end
function K.edit()
	local i = K.info
	local name = K.picked or i and i.loaded
	if name == nil then
		C.say("Click a meta in the list first.")
	elseif i ~= nil and i.loaded == name then
		state, open = ALL, true
		open_now(name)
		send({ what = "open" })
	elseif C.tank.running then
		C.say("Stop hunting first: a meta is put in use to be edited.")
	else
		state, open = ALL, true
		open_now(name)
		act("use", { name = name }, function()
			if K.info ~= nil and K.info.loaded == name then
				send({ what = "open" })
			end
		end)
	end
end

-- The editor's window's events: each answers whether it was one.
function K.clicked(e)
	if e.window ~= "metas" then
		return false
	end
	send({ what = "click", id = e.id })
	return true
end
function K.change(e)
	if e.window ~= "metas" then
		return false
	end
	if e.id == "me_state" then
		state = e.value
		send({ what = "rules" })
	else
		-- A kind or a route chosen is one change; a field typed is many.
		send({ what = "change", id = e.id, value = e.value, typed = true })
	end
	return true
end
function K.selected(e)
	if e.window ~= "metas" then
		return false
	end
	local row = e.rows and e.rows[1]
	if e.id == "me_rules" then
		local r = view.rules[row or 0]
		if r ~= nil then
			send({ what = "rule", row = r[1] })
		end
	else
		send({ what = "part", id = e.id, row = row })
	end
	return true
end
function K.closed(e)
	if e.window == "metas" then
		open = false
	end
end

return K
