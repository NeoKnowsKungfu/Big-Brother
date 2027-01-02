-- The Session window, void timers, Chat, Spend XP, Tinker for me, Collections and Nearby: their buttons in the main window,
-- and the window events handed on to each.

local C = require("core")
local SE, VT, CF, XS, TR, CL = require("session"), require("voidtime"), require("chatfix"), require("xpspend"), require("tinkrun"), require("collect")
local TB, BD, CG = require("tradebot"), require("boards"), require("chatlog")
local LK, RP = require("looppick"), require("replan")
local EX = { rule = nil, new = { when = "", does = CF.DOES[1], what = "" }, thing = nil, weight = 5 }
local DIM, ACCENT = "#A8A29A", "#8FC7F0"

local shown = {}
local function put(id, key, value, mark)
	mark = mark == nil and value or mark
	local w = C.WINS and C.WINS.main
	if w == nil or shown[id .. key] == mark then
		return
	end
	local ok, n = pcall(w.get, w, id)
	if ok and n ~= nil then
		shown[id .. key] = mark
		n[key] = value
	end
end
local function rows_mark(rows)
	local l = {}
	for i, r in ipairs(rows) do
		l[i] = table.concat(r, "|")
	end
	return table.concat(l, "\n")
end

-- The boxes' insides, for main.lua's pages. (Built anew with the window: what's shown is set again.)
function EX.spend_nodes()
	shown = {}
	local names = XS.names()
	local there = false
	for _, n in ipairs(names) do
		there = there or n == EX.thing
	end
	EX.thing = there and EX.thing or names[1]
	return ui.label{ text = "Give what you want raised a number from 1 to 10; 10 matters most. The cheapest for what it's worth to you goes first.", color = DIM },
		ui.list{ id = "xs_rows", columns = { { title = "Raise", grow = 1 }, { title = "Number", width = 8 }, { title = "Base", width = 8 }, { title = "Next costs", width = 18 } }, rows = {}, height = 8 },
		ui.row{ ui.choice{ id = "xs_thing", text = "", options = names, value = EX.thing, grow = 1 }, C.ui_number{ id = "xs_weight", text = "Number (0: don't)", value = EX.weight, min = 0, max = 10, step = 1 },
			ui.button{ id = "xs_set", text = "Set" }, ui.button{ id = "xs_suggest", text = "Suggest for My Build" } },
		ui.row{ ui.input{ id = "xs_keep", text = "Keep back (million XP)", value = tostring(C.S.xp_keep or 0), width = 12 }, ui.button{ id = "xs_go", text = "Spend XP" },
			ui.label{ id = "xs_status", text = "", color = ACCENT, grow = 1 } }
end
function EX.chat_nodes()
	shown = {}
	local out = {}
	for _, r in ipairs(CF.OURS) do
		out[#out + 1] = ui.toggle{ id = r[1], text = "Hide " .. r[2], value = C.S[r[1]] == true }
	end
	out[#out + 1] = ui.row{ ui.input{ id = "cf_words", text = "Also hide lines with", value = C.S.cf_words or "", placeholder = "words; more words", grow = 1 } }
	out[#out + 1] = ui.toggle{ id = "cf_pk", text = "Warn me when a player killer comes near", value = C.S.cf_pk == true }
	out[#out + 1] = ui.toggle{ id = "chat_log", text = "Keep a log of my chat on this PC (14 days)", value = C.S.chat_log == true }
	out[#out + 1] = ui.label{ text = "When a line has these words, do something:", color = ACCENT }
	out[#out + 1] = ui.list{ id = "cf_rules", columns = { { title = "", width = 4 }, { title = "When a line has", grow = 2 }, { title = "Do", width = 24 }, { title = "With", grow = 2 } }, rows = {}, height = 5 }
	out[#out + 1] = ui.row{ ui.input{ id = "cf_when", text = "Words", value = EX.new.when, grow = 1 }, ui.choice{ id = "cf_does", text = "", options = CF.DOES, value = EX.new.does },
		ui.input{ id = "cf_what", text = "Message or command", value = EX.new.what, grow = 1 } }
	out[#out + 1] = ui.row{ ui.button{ id = "cf_add", text = "Add" }, ui.button{ id = "cf_onoff", text = "Turn On/Off" }, ui.button{ id = "cf_drop", text = "Remove" } }
	return out
end

EX.CLICKS = {
	help_open = function() require("helpers").open() end, ses_open = SE.open, vt_open = VT.open, cl_open = CL.open, nb_open = CL.near_open,
	trade_open = TB.open, bd_open = BD.open, bd_open2 = BD.open, cant_open = BD.cant_open,
	xs_go = function() XS.go() end,
	xs_suggest = function() XS.suggest() end,
	xs_set = function() if EX.thing ~= nil then XS.set(EX.thing, EX.weight) end end,
	cf_add = function()
		local ok, why = CF.add(EX.new.when, EX.new.does, EX.new.what)
		C.say(ok and "Trigger added." or "Not added: %s.", why)
	end,
	cf_onoff = function()
		local r = CF.rules()[EX.rule or 0]
		if r == nil then
			C.say("Click a trigger in the list first.")
		else
			r.on = r.on == false
			C.save()
		end
	end,
	cf_drop = function()
		if CF.rules()[EX.rule or 0] == nil then
			C.say("Click a trigger in the list first.")
		else
			table.remove(CF.rules(), EX.rule)
			EX.rule = nil
			C.save()
		end
	end,
}
function EX.clicked(e)
	if (e.window == nil or e.window == "main") and RP.clicked_on(e) or SE.clicked(e) or require("deck").clicked(e) or CL.clicked(e) or TB.clicked(e) or BD.clicked(e) or require("helpers").clicked(e) then
		return true
	end
	local fn = (e.window == nil or e.window == "main") and EX.CLICKS[e.id] or nil
	if fn ~= nil then
		fn()
		return true
	end
	return false
end
function EX.selected(e)
	if (e.window == nil or e.window == "main") and (LK.selected(e) or RP.selected(e)) or SE.selected(e) or CL.selected(e) or TB.selected(e) or BD.selected(e) then
		return true
	elseif e.id == "cf_rules" then
		EX.rule = e.rows and e.rows[1]
		return true
	elseif e.id == "xs_rows" then
		return true
	end
	return false
end
function EX.change(e)
	if (e.window == nil or e.window == "main") and (LK.change(e) or RP.change(e)) or SE.change(e) or require("deck").change(e) or CL.change(e) or TB.change(e) or BD.change(e) or require("helpers").change(e) then
		return true
	end
	local id = e.id
	if id == "cf_tasks" or id == "cf_lum" or id == "cf_heal0" or id == "cf_pk" or id == "chat_log" then
		C.S[id] = e.value == true
		C.save()
	elseif id == "cf_words" then
		C.S.cf_words = tostring(e.value or "")
		C.save()
	elseif id == "cf_when" then
		EX.new.when = tostring(e.value or "")
	elseif id == "cf_does" then
		EX.new.does = e.value
	elseif id == "cf_what" then
		EX.new.what = tostring(e.value or "")
	elseif id == "xs_thing" then
		EX.thing = e.value
	elseif id == "xs_weight" then
		EX.weight = tonumber(e.value) or 0
	elseif id == "xs_keep" then
		C.S.xp_keep = math.max(0, tonumber((string.gsub(tostring(e.value or ""), "[,%s]", ""))) or 0)
		C.save()
	else
		return false
	end
	return true
end
function EX.closed(e)
	SE.closed(e)
	require("deck").closed(e)
	CL.closed(e)
	VT.closed(e)
	TB.closed(e)
	BD.closed(e)
	require("helpers").closed(e)
end
local slow = -100
function EX.tick()
	SE.tick()
	require("runlog").tick()
	require("deck").tick()
	VT.tick()
	CF.tick()
	CL.tick()
	TB.tick()
	BD.tick()
	require("helpers").tick()
	CG.tick()
	LK.tick()
	RP.tick()
	require("longlog").tick()
	if os.clock() - slow >= 2 then
		slow = os.clock()
		local r = CF.rule_rows()
		put("cf_rules", "rows", r, rows_mark(r))
		r = XS.rows()
		put("xs_rows", "rows", r, rows_mark(r))
		local x = game.player.xp
		put("xs_go", "text", XS.running and "Stop" or "Spend XP")
		put("xs_status", "text", XS.status ~= "" and XS.status or string.format("%s unassigned", require("progress").short(x and x.unassigned or nil)))
	end
end
return EX
