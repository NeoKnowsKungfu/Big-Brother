-- The server's lists, as tables: its leaderboards (/top) and the fellowships looking for members (/fship list), with Join.
-- And Cantrips I Wear. (29 Dec 11:58: Oracle of Dereth's Top, Fship and Cantrips pages for Decal; how the lists read is from it.)

local C = require("core")
local BD = { board = "Quest Bonus", top = {}, fships = {}, changed = true, said = "" }
BD.BOARDS = { { "Quest Bonus", "qb" }, { "Level", "level" }, { "Enlightenment", "enl" }, { "Augmentations", "augs" }, { "Luminance", "lum" }, { "Pyreals", "bank" }, { "Titles", "titles" }, { "Deaths", "deaths" } }
BD.HEAR = 6
local DIM, ACCENT, GOOD = "#A8A29A", "#8FC7F0", "#9BD49B"

local hearing = nil -- { what = "top" | "fship", till }
local function from_players(e)
	return e.kind == "tell" or e.kind == "speech" or e.kind == "channel" or string.find(tostring(e.text or ""), "says, \"", 1, true) ~= nil
end
-- A line of /top: its rank, figure and name (the lines come in any order).
function BD.top_line(line)
	local r, v, name = string.match(line, "^%s*(%d+):%s+([%d,]+)%s+%-%s+(.-)%s*$")
	if r == nil then
		r, v, name = string.match(line, "^%s*%[[^%]]*%][%s:]*(%d+):%s+([%d,]+)%s+%-%s+(.-)%s*$")
	end
	return tonumber(r), v, name
end
function BD.fship_line(line)
	local name, leader, now, most, rest = string.match(line, "^%s*%-%s+(.-)%s+%(Leader:%s+(.-)%)%s+%[(%d+)/(%d+)%](.*)$")
	if name == nil then
		return nil
	end
	return { name = name, leader = leader, now = tonumber(now), most = tonumber(most), at = string.match(rest, "@%s+(.-)%s*$") or "" }
end
C.on("chat.line", function(e)
	if hearing == nil or os.clock() > hearing.till or from_players(e) then
		return
	end
	for line in string.gmatch(tostring(e.text or ""), "[^\r\n]+") do
		if hearing.what == "top" then
			local r, v, name = BD.top_line(line)
			if r ~= nil then
				BD.top[r .. name] = { r, v, name }
				BD.changed = true
			end
		else
			local f = BD.fship_line(line)
			if f ~= nil then
				BD.fships[#BD.fships + 1] = f
				BD.changed = true
			end
		end
	end
end)
local function ask(what, command)
	if hearing ~= nil and os.clock() < hearing.till then
		C.say("One list at a time: a moment.")
		return
	end
	hearing = { what = what, till = os.clock() + BD.HEAR }
	if what == "top" then
		BD.top = {}
	else
		BD.fships = {}
	end
	BD.changed = true
	C.spawn("boards", function()
		local ok, why = C.type(command)
		BD.said = ok and (command .. " at " .. os.date("%H:%M:%S")) or tostring(why)
		BD.changed = true
	end)
end
function BD.ask_top()
	for _, b in ipairs(BD.BOARDS) do
		if b[1] == BD.board then
			ask("top", "/top " .. b[2])
		end
	end
end
function BD.top_rows()
	local l = {}
	for _, x in pairs(BD.top) do
		l[#l + 1] = x
	end
	C.sort(l, function(a, b) return a[1] < b[1] end)
	local rows, me = {}, string.lower(tostring(game.player.name or "?"))
	for i, x in ipairs(l) do
		local mine = string.find(x[3], "(You)", 1, true) ~= nil or string.lower(x[3]) == me
		rows[i] = { tostring(x[1]), { text = x[3], color = mine and GOOD or nil }, x[2] }
	end
	return rows
end
function BD.fship_rows()
	C.sort(BD.fships, function(a, b) return a.now > b.now end)
	local rows = {}
	for i, f in ipairs(BD.fships) do
		rows[i] = { f.name, f.leader, { text = f.now .. " of " .. f.most, color = f.now >= f.most and DIM or GOOD }, f.at }
	end
	return rows
end
function BD.join()
	local f = BD.fships[BD.picked or 0]
	if f == nil then
		C.say("Click a fellowship in the list first.")
	elseif game.player.fellowship ~= nil then
		C.say("You're in a fellowship already. Leave it first.")
	elseif f.now >= f.most then
		C.say("%s is full.", f.name)
	else
		C.spawn("boards", function()
			require("fellow").expect(f.leader, 25)
			C.type("/tell " .. f.leader .. ", xp")
			C.say("Asked %s to let you into %s.", f.leader, f.name)
		end)
	end
end

-- Cantrips I Wear: the best of each kind, and what's worn twice (only the best counts).
local TIER = { "Minor", "Major", "Epic", "Legendary" }
function BD.cantrips(worn)
	local by = {}
	for _, it in ipairs(worn or {}) do
		for _, c in ipairs(require("outfit").cantrips(it.spells)) do
			local x = by[c.n]
			if x == nil then
				x = { n = c.n, t = 0, on = {}, count = 0 }
				by[c.n] = x
			end
			x.count = x.count + 1
			if c.t > x.t then
				x.t = c.t
				table.insert(x.on, 1, it.name)
			else
				x.on[#x.on + 1] = it.name
			end
		end
	end
	local l = {}
	for _, x in pairs(by) do
		l[#l + 1] = x
	end
	C.sort(l, function(a, b)
		if a.t ~= b.t then
			return a.t > b.t
		end
		return a.n < b.n
	end)
	return l
end
function BD.cantrip_rows()
	local rows = {}
	for i, x in ipairs(BD.cantrips(BD.worn)) do
		rows[i] = { { text = TIER[x.t] or "?", color = x.t == 4 and GOOD or nil }, x.n, x.on[1], x.count > 1 and string.format("%d more: %s", x.count - 1, table.concat(x.on, ", ", 2)) or "" }
	end
	return rows
end
function BD.read_worn()
	C.spawn("cantrips", function()
		BD.worn = require("gear").read_worn()
		BD.changed = true
	end)
end

local win, cwin = nil, nil
local function put(w, id, key, value)
	local ok, n = pcall(w.get, w, id)
	if ok and n ~= nil then
		n[key] = value
	end
end
function BD.open()
	if win == nil then
		local names = {}
		for i, b in ipairs(BD.BOARDS) do
			names[i] = b[1]
		end
		win = C.ui_window{ id = "boards", title = "Server Lists", width = 96, height = 36, resizable = true,
			ui.tabs{ id = "bd_tabs", selected = 1, grow = 1,
				ui.group{ title = "Fellowships",
					ui.row{ ui.button{ id = "bd_fships", text = "Refresh" }, ui.button{ id = "bd_join", text = "Ask to Join" }, ui.label{ text = "Those looking for members, the fullest first.", color = DIM, grow = 1 } },
					ui.list{ id = "bd_frows", columns = { { title = "Fellowship", grow = 2 }, { title = "Leader", grow = 1 }, { title = "Members", width = 10 }, { title = "Where", grow = 2 } }, rows = {}, height = 20 } },
				ui.group{ title = "Leaderboards",
					ui.row{ ui.choice{ id = "bd_board", text = "", options = names, value = BD.board }, ui.button{ id = "bd_top", text = "Refresh" } },
					ui.list{ id = "bd_trows", columns = { { title = "Rank", width = 6 }, { title = "Player", grow = 1 }, { title = "Figure", width = 20 } }, rows = {}, height = 20 } } },
			ui.label{ id = "bd_said", text = "", color = ACCENT } }
	end
	win:show()
	BD.changed = true
	if #BD.fships == 0 then
		ask("fship", "/fship list")
	end
end
function BD.cant_open()
	if cwin == nil then
		cwin = C.ui_window{ id = "cantrips", title = "Cantrips I Wear", width = 96, height = 34, resizable = true,
			ui.row{ ui.button{ id = "bd_worn", text = "Read What I Wear" }, ui.label{ text = "Only the best of each kind counts; the same one twice is wasted.", color = DIM, grow = 1 } },
			ui.list{ id = "bd_crows", columns = { { title = "Best", width = 11 }, { title = "Cantrip", grow = 1 }, { title = "On", grow = 1 }, { title = "Also on (wasted)", grow = 1 } }, rows = {}, height = 24 } }
	end
	cwin:show()
	BD.read_worn()
end
function BD.tick()
	if not BD.changed or win == nil and cwin == nil then
		return
	end
	BD.changed = false
	if win ~= nil then
		put(win, "bd_frows", "rows", BD.fship_rows())
		put(win, "bd_trows", "rows", BD.top_rows())
		put(win, "bd_said", "text", BD.said)
	end
	if cwin ~= nil then
		put(cwin, "bd_crows", "rows", BD.cantrip_rows())
	end
end
function BD.clicked(e)
	if e.window ~= "boards" and e.window ~= "cantrips" then
		return false
	end
	if e.id == "bd_fships" then
		ask("fship", "/fship list")
	elseif e.id == "bd_top" then
		BD.ask_top()
	elseif e.id == "bd_join" then
		BD.join()
	elseif e.id == "bd_worn" then
		BD.read_worn()
	end
	return true
end
function BD.selected(e)
	if e.window ~= "boards" and e.window ~= "cantrips" then
		return false
	end
	if e.id == "bd_frows" then
		BD.picked = e.rows and e.rows[1]
	end
	return true
end
function BD.change(e)
	if e.window ~= "boards" then
		return false
	end
	if e.id == "bd_board" then
		BD.board = e.value
		BD.ask_top()
	end
	return true
end
function BD.closed(e)
	if e.window == "boards" then
		win = nil
	elseif e.window == "cantrips" then
		cwin = nil
	end
end
return BD
