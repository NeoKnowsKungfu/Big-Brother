-- Custom loops' picker: every daily and every quest with steps, to find by a word and add to the loop being made, and the
-- loop's own list put in order. (29 Dec 13:23: "I am not finding any of those dailies... I wanted to create another custom
-- loop using those": the loop's box took names typed exactly, and a daily never done yet sat far down the list.)
local C = require("core")
local LK = { find = "", kind = nil, rows = {}, changed = true, at = -100 }
LK.KINDS = { "Big Brother does it", "Kill tasks", "Dailies", "Tusks and pincers", "Everything" }
LK.kind = LK.KINDS[1]
LK.MOST = 200
local GOOD, DIM = "#9BD49B", "#A8A29A"

local function low(s)
	return string.lower(tostring(s or ""))
end
-- Everything a loop can hold: { name, auto (Big Brother does it by itself), daily, status }, by name.
function LK.all()
	local QS, Q, Z = require("qscript"), require("quests"), require("lazy")
	local out, have = {}, {}
	for _, e in ipairs(Q.list(false)) do
		C.breathe(1)
		local k = low(e.name)
		if e.count == nil and not have[k] and not string.find(k, "^quest timer") then
			have[k] = true
			if e.script ~= nil then
				have[low(e.script)] = true
			end
			out[#out + 1] = { name = e.name, auto = Z.alone(e) == true, daily = true, status = e.status }
		end
	end
	for name in pairs(QS.all()) do
		C.breathe(1)
		-- (One of several ways of a quest is chosen on the Quests tab, not here.)
		if not have[low(name)] and not string.find(name, " / ", 1, true) and not string.find(name, "^Callout: ") then
			have[low(name)] = true
			out[#out + 1] = { name = name, auto = true, status = "" }
		end
	end
	C.sort(out, function(a, b)
		if a.daily ~= b.daily then
			return a.daily == true
		end
		return low(a.name) < low(b.name)
	end)
	return out
end
function LK.fits(r)
	local n = low(r.name)
	if LK.kind == LK.KINDS[1] and not r.auto or LK.kind == LK.KINDS[3] and not r.daily
		or LK.kind == LK.KINDS[2] and not (string.find(n, "kill task", 1, true) or string.find(n, "^kill: "))
		or LK.kind == LK.KINDS[4] and not (string.find(n, "^tusk: ") or string.find(n, "^pincer: ")) then
		return false
	end
	for w in string.gmatch(low(LK.find), "%S+") do
		if not string.find(n, w, 1, true) then
			return false
		end
	end
	return true
end
local shown = nil
function LK.nodes()
	shown, LK.changed = nil, true
	return ui.row{ ui.input{ id = "lk_find", text = "Find", value = LK.find, placeholder = "tou, valley, darsh", grow = 1 }, ui.choice{ id = "lk_kind", text = "", options = LK.KINDS, value = LK.kind },
			ui.button{ id = "lk_add", text = "Add to Loop" } }
end
function LK.list_node()
	return ui.list{ id = "lk_rows", columns = { { title = "Quests and dailies to add", grow = 1 }, { title = "When", width = 13 }, { title = "", width = 20 } }, rows = {}, height = 8 }
end
function LK.tick()
	local w = C.WINS and C.WINS.main
	if w == nil then
		return
	end
	-- (Made afresh when asked for, else now and then: the timers go on.)
	if not LK.changed and os.clock() - LK.at < 30 or LK.working or not require("qscript").scripts_ready then
		return
	end
	LK.changed, LK.at, LK.working = false, os.clock(), true
	C.spawn("loop picker", function()
		pcall(function()
			local rows, list, marks, at = {}, {}, {}, nil
			local was = LK.rows[LK.picked or 0]
			for _, r in ipairs(LK.all()) do
				C.breathe(1)
				if #list < LK.MOST and LK.fits(r) then
					list[#list + 1] = r
					if was ~= nil and was.name == r.name then
						at = #list
					end
					rows[#rows + 1] = { r.name, { text = r.status or "", color = r.status == "READY" and GOOD or DIM }, { text = r.auto and "" or "you do it yourself", color = DIM } }
					marks[#marks + 1] = r.name .. (r.status or "")
				end
			end
			LK.rows, LK.picked = list, at
			local mark = table.concat(marks, "|")
			if mark ~= shown then
				shown = mark
				w:get("lk_rows").rows = #rows > 0 and rows or { { "Nothing by that name", "", "" } }
				w:get("lk_rows").selected = at or 0
			end
		end)
		LK.working = false
	end)
end
function LK.reset()
	shown, LK.changed = nil, true
end
-- `items` with the picked one put on its end; or nil and why.
function LK.add(items)
	local r = LK.rows[LK.picked or 0]
	if r == nil then
		return nil, "click one in the list first"
	end
	for _, n in ipairs(items) do
		if low(n) == low(r.name) then
			return nil, r.name .. " is in it already"
		end
	end
	items[#items + 1] = r.name
	return items, r
end
function LK.selected(e)
	if e.id ~= "lk_rows" then
		return false
	end
	LK.picked = e.rows and e.rows[1]
	return true
end
function LK.change(e)
	if e.id == "lk_find" then
		LK.find = tostring(e.value or "")
	elseif e.id == "lk_kind" then
		LK.kind = e.value
	else
		return false
	end
	LK.changed = true
	return true
end
return LK
