-- Collections (exploration markers, titles, recall spells, the Facility Hub, flagging quests, skill credits: which you have,
-- and the way to those you don't) and Nearby (everything around you, by name). (29 Dec 11:10: Oracle of Dereth's pages for
-- Decal; its lists, MIT licensed, are in questdata/collect.txt.)

local C = require("core")
local CL = { list = "Exploration Markers", missing = true, find = "", changed = true, rows = {} }
CL.LISTS = { "Exploration Markers", "Titles", "Recall Spells", "Facility Hub", "Flagging Quests", "Skill Credits" }
CL.SHOWN = 200
local GOOD, DIM, ACCENT = "#9BD49B", "#A8A29A", "#8FC7F0"

function CL.load()
	if CL.all ~= nil then
		return
	end
	local all = {}
	for line in string.gmatch(files.package("questdata/collect.txt") or "", "[^\n]+") do
		if string.sub(line, 1, 1) ~= "#" then
			local f = {}
			for x in string.gmatch(line .. "\t", "(.-)\t") do
				f[#f + 1] = x
			end
			if f[6] ~= nil then
				all[f[1]] = all[f[1]] or {}
				table.insert(all[f[1]], { name = f[2], what = f[3], key = f[4], n = tonumber(f[5]), how = f[6], low = string.lower(f[2] .. " " .. f[3] .. " " .. f[6]) })
			end
		end
		C.breathe(1)
	end
	CL.all = all
end
-- Whether you have it: true, false, or nil when nothing's been read to tell.
function CL.have(list, x, titles)
	if list == "Titles" then
		return titles ~= nil and titles[tonumber(x.key)] == true
	elseif list == "Recall Spells" then
		local ok, sp = pcall(magic.spell, tonumber(x.key))
		return ok and sp ~= nil and sp.known == true
	end
	local Q = require("quests")
	if Q.read_at() == nil then
		return nil
	end
	for key in string.gmatch(x.key, "[^|]+") do
		local f = Q.flag(key)
		local solves = f and tonumber(f.solves) or 0
		if list == "Exploration Markers" then
			-- (A marker is a bit of its group's count.)
			if bit32.band(solves, x.n or 0) == 0 then
				return false
			end
		elseif solves < (x.n or 1) then
			return false
		end
	end
	return true
end
function CL.titles()
	local out, t = {}, game.player.titles
	for _, x in ipairs(t and t.list or {}) do
		out[x.id] = true
	end
	return out
end
-- The rows shown and the count: inside a task (it can be hundreds).
function CL.build()
	CL.load()
	local have, all, rows, shown, read = 0, 0, {}, {}, true
	local titles, find = CL.titles(), string.lower(CL.find)
	for _, x in ipairs(CL.all[CL.list] or {}) do
		C.breathe(1)
		local h = CL.have(CL.list, x, titles)
		all = all + 1
		have = have + (h and 1 or 0)
		read = read and h ~= nil
		if not (CL.missing and h) and (find == "" or string.find(x.low, find, 1, true)) and #rows < CL.SHOWN then
			shown[#shown + 1] = x
			rows[#rows + 1] = { { text = h and "Yes" or h == nil and "?" or "No", color = h and GOOD or DIM }, x.name, x.what, x.how }
		end
	end
	CL.rows, CL.shown = rows, shown
	CL.head = string.format("%s: you have %s of %d.%s", CL.list, read and tostring(have) or "?", all, read and "" or " Press Read My Quests first.")
	CL.changed, CL.drawn = false, false
end

local win, near = nil, nil
local function put(w, id, key, value)
	local ok, n = pcall(w.get, w, id)
	if ok and n ~= nil then
		n[key] = value
	end
end
local function rebuild()
	if CL.building then
		CL.again = true
		return
	end
	CL.building = true
	C.spawn("collections", function()
		repeat
			CL.again = false
			local ok, err = pcall(CL.build)
			if not ok then
				CL.head = "Couldn't be read: " .. tostring(err)
			end
		until not CL.again
		CL.building = false
		if win ~= nil then
			put(win, "cl_rows", "rows", CL.rows)
			put(win, "cl_head", "text", CL.head)
			put(win, "cl_one", "text", CL.pick and (CL.pick.name .. ": " .. CL.pick.how) or "Click one for the way to it.")
		end
	end)
end
CL.rebuild = rebuild
function CL.open()
	if win == nil then
		win = C.ui_window{ id = "collect", title = "Collections", width = 120, height = 38, resizable = true,
			ui.row{ ui.choice{ id = "cl_list", text = "Show", options = CL.LISTS, value = CL.list }, ui.toggle{ id = "cl_missing", text = "Only what I don't have", value = CL.missing },
				ui.input{ id = "cl_find", text = "Find", value = CL.find, grow = 1 }, ui.button{ id = "cl_read", text = "Read My Quests" } },
			ui.label{ id = "cl_head", text = "", color = ACCENT },
			ui.list{ id = "cl_rows", columns = { { title = "Have", width = 5 }, { title = "Name", grow = 2 }, { title = "What", width = 24 }, { title = "Where and how", grow = 4 } }, rows = {}, height = 22 },
			ui.label{ id = "cl_one", text = "", color = DIM },
			ui.row{ ui.button{ id = "cl_go", text = "Go There" }, ui.button{ id = "cl_next", text = "Nearest One I'm Missing" },
				ui.label{ text = "Lists from Oracle of Dereth by Advis Eveldan (MIT).", color = DIM, grow = 1 } } }
	end
	win:show()
	rebuild()
end
-- The place its directions end at: the last coordinates in them.
function CL.place(x)
	local l = require("retail").coords_in(x.how)
	return l[#l]
end
function CL.go(x)
	local at = x ~= nil and CL.place(x) or nil
	if x == nil then
		C.say("Click one in the list first.")
	elseif at == nil then
		C.say("%s: its directions have no coordinates. %s", x.name, x.how)
	else
		require("quests").travel(at, x.name)
	end
end
-- Of those shown that you lack, the nearest to you by its coordinates.
function CL.nearest()
	local me = game.player.coords
	local best, far = nil, nil
	local titles = CL.titles()
	for _, x in ipairs(CL.all and CL.all[CL.list] or {}) do
		C.breathe(1)
		if CL.have(CL.list, x, titles) == false then
			local at = CL.place(x)
			if at ~= nil and me ~= nil then
				local d = (at.ew - me.x) ^ 2 + (at.ns - me.y) ^ 2
				if far == nil or d < far then
					best, far = x, d
				end
			end
		end
	end
	return best
end

-- Nearby ------------------------------------------------------------------------------------------------------

-- Everything around, one row a name: { name, class, count, nearest (m), id }.
function CL.around(find)
	local by, out, me = {}, {}, game.player.id
	find = string.lower(find or "")
	local ok, list = pcall(function() return game.world:find({ inventory = false }) end)
	for _, o in ipairs(ok and type(list) == "table" and list or {}) do
		C.breathe(1)
		local name = tostring(o.name or "")
		if o.id ~= me and name ~= "" and o.container == nil and o.wielder == nil and (find == "" or string.find(string.lower(name), find, 1, true)) then
			local got, d = pcall(function() return o:distance() end)
			d = got and tonumber(d) or nil
			if d ~= nil then
				local key = name .. "|" .. tostring(o.class)
				local r = by[key]
				if r == nil then
					r = { name = name, class = tostring(o.class or "?"), n = 0, far = d, id = o.id }
					by[key] = r
					out[#out + 1] = r
				end
				r.n = r.n + 1
				if d < r.far then
					r.far, r.id = d, o.id
				end
			end
		end
	end
	C.sort(out, function(a, b) return a.far < b.far end)
	return out
end
function CL.near_open()
	if near == nil then
		near = C.ui_window{ id = "nearby", title = "Nearby", width = 72, height = 30, resizable = true,
			ui.row{ ui.input{ id = "nb_find", text = "Find", value = CL.nb_find or "", grow = 1 } },
			ui.list{ id = "nb_rows", columns = { { title = "Name", grow = 1 }, { title = "What", width = 14 }, { title = "How many", width = 9 }, { title = "Nearest", width = 9 } }, rows = {}, height = 20 },
			ui.row{ ui.button{ id = "nb_go", text = "Walk to It" }, ui.label{ text = "Clicking one selects the nearest.", color = DIM, grow = 1 } } }
	end
	near:show()
	CL.near_at = nil
end
function CL.tick()
	if near == nil or CL.near_busy or CL.near_at ~= nil and os.clock() - CL.near_at < 3 then
		return
	end
	CL.near_at, CL.near_busy = os.clock(), true
	C.spawn("nearby", function()
		local ok, l = pcall(CL.around, CL.nb_find)
		CL.near_busy = false
		if ok and near ~= nil then
			CL.nb = l
			local rows = {}
			for i, r in ipairs(l) do
				if i <= CL.SHOWN then
					rows[i] = { r.name, r.class, tostring(r.n), string.format("%d m", math.floor(r.far + 0.5)) }
				end
			end
			put(near, "nb_rows", "rows", rows)
		end
	end)
end

function CL.clicked(e)
	if e.window == "collect" then
		if e.id == "cl_read" then
			C.say("Reading your quest list...")
			require("progress").run("/myquests")
			C.spawn("collections", function()
				task.sleep(9000)
				rebuild()
			end)
		elseif e.id == "cl_go" then
			CL.go(CL.pick)
		elseif e.id == "cl_next" then
			C.spawn("collections", function()
				local x = CL.nearest()
				if x == nil then
					C.say("%s: none left to go to that its directions place.", CL.list)
				else
					CL.pick = x
					put(win, "cl_one", "text", x.name .. ": " .. x.how)
					CL.go(x)
				end
			end)
		end
		return true
	elseif e.window == "nearby" then
		if e.id == "nb_go" then
			local r = CL.nb_pick
			local o = r ~= nil and game.world:get(r.id) or nil
			if o == nil or o.position == nil then
				C.say("Click one in the list first.")
			else
				require("quests").travel(o.position, r.name)
			end
		end
		return true
	end
	return false
end
function CL.selected(e)
	local i = e.rows and e.rows[1]
	if e.window == "collect" then
		CL.pick = i and (CL.shown or {})[i] or nil
		if CL.pick ~= nil then
			put(win, "cl_one", "text", CL.pick.name .. ": " .. CL.pick.how)
		end
		return true
	elseif e.window == "nearby" then
		CL.nb_pick = i and (CL.nb or {})[i] or nil
		if CL.nb_pick ~= nil then
			pcall(act.select, CL.nb_pick.id)
		end
		return true
	end
	return false
end
function CL.change(e)
	if e.window == "collect" then
		if e.id == "cl_list" then
			CL.list, CL.pick = e.value, nil
		elseif e.id == "cl_missing" then
			CL.missing = e.value == true
		elseif e.id == "cl_find" then
			CL.find = tostring(e.value or "")
		end
		rebuild()
		return true
	elseif e.window == "nearby" then
		if e.id == "nb_find" then
			CL.nb_find = tostring(e.value or "")
			CL.near_at = nil
		end
		return true
	end
	return false
end
function CL.closed(e)
	if e.window == "collect" then
		win = nil
	elseif e.window == "nearby" then
		near = nil
	end
end
return CL
