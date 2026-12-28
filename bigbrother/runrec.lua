-- Record a Run: you do a quest by hand (the Forgotten One, the Ice Giants), and Big Brother writes down its steps: who you
-- talk to, the portals into dungeons, what you hand in and where that came from, and a kill task's count. Then they're
-- saved as that quest's steps, yours to change in the Quest Knowledge Base, to run, and to share.
-- It only watches; it does nothing in the game.
local C = require("core")
local WH = require("where")
local RR = { on = false, steps = {}, changed = true, name = "" }

RR.MOST = 80
local low = string.lower
local items, box, given = {}, nil, {}

local function here()
	return WH.place(game.player.position)
end
-- A place as a step writes it.
function RR.place_text(p)
	if p == nil then
		return nil
	elseif p.cell ~= nil then
		return string.format("0x%08X %.1f %.1f %.1f", p.cell, p.x or 0, p.y or 0, p.z or 0)
	end
	return string.format("%.2f%s %.2f%s", math.abs(p.ns), p.ns < 0 and "S" or "N", math.abs(p.ew), p.ew < 0 and "W" or "E")
end
-- (A name goes in a step as it is but for what a step's own marks are.)
local function clean(s)
	return (string.gsub(string.gsub(tostring(s or ""), "[;@>#!]", " "), "%s+", " "))
end
local function put(st, i)
	if #RR.steps >= RR.MOST then
		return
	end
	table.insert(RR.steps, i or #RR.steps + 1, st)
	RR.changed = true
end
function RR.line(st)
	local at = RR.place_text(st.at)
	local w = st.op .. (st.a and (" " .. clean(st.a)) or "")
	if st.op == "go" then
		return at ~= nil and "go " .. at or nil
	elseif st.op == "give" then
		w = w .. " > " .. clean(st.b)
	elseif st.op == "collect" then
		w = string.format("collect %s x%d from %s", clean(st.a), st.n or 1, clean(st.b))
	elseif st.op == "kill" then
		w = string.format("kill %s x%d", clean(st.a), st.n or 1)
	end
	return w .. (at ~= nil and st.op ~= "portal" and st.op ~= "recall" and (" @ " .. at) or "")
end
function RR.lines()
	local out = {}
	for _, st in ipairs(RR.steps) do
		out[#out + 1] = RR.line(st)
	end
	return out
end

local function npc(name, within)
	local ok, list = pcall(function() return game.world:find({ name_contains = name, sort = "distance", within = within or 15, limit = 10 }) end)
	for _, o in ipairs(ok and type(list) == "table" and list or {}) do
		if tostring(o.name) == name and o.class ~= "Player" and o.class ~= "Monster" and o.class ~= "Corpse" and o.class ~= "Portal" then
			return o
		end
	end
	return nil
end
-- "You give Helsing, the Ghost Hunter Forgotten One's Head.": whose name it begins with, and the rest.
local function given_to(rest)
	local ok, list = pcall(function() return game.world:find({ sort = "distance", within = 15, limit = 60 }) end)
	local best = nil
	for _, o in ipairs(ok and type(list) == "table" and list or {}) do
		local n = tostring(o.name or "")
		if n ~= "" and o.class ~= "Player" and o.class ~= "Monster" and o.class ~= "Corpse" and string.sub(rest, 1, #n + 1) == n .. " " and (best == nil or #n > #best.name) then
			best = o
		end
	end
	if best == nil then
		return nil
	end
	local what = string.sub(rest, #best.name + 2)
	local n, plain = string.match(what, "^(%d+) (.+)$")
	return best, plain or what, tonumber(n) or 1
end

local function gave(rest)
	local o, item, n = given_to(rest)
	if o == nil then
		return
	end
	-- Where it came from: collected from its monster (or picked up), put in where you did.
	local k = low(item)
	local got = items[k] or items[string.gsub(k, "s$", "")]
	if got ~= nil then
		item = got.name
		if got.step == nil then
			got.step = got.from ~= nil and { op = "collect", a = got.name, b = got.from, n = n, at = got.at } or { op = "pickup", a = got.name, at = got.at }
			put(got.step, math.min(got.i, #RR.steps + 1))
		elseif got.step.op == "collect" then
			got.step.n = (got.step.n or 1) + n
		end
	end
	local last = RR.steps[#RR.steps]
	if last ~= nil and last.op == "give" and last.a == item and last.b == o.name then
		return
	end
	put({ op = "give", a = item, b = o.name, at = WH.place(o.position) })
	given[k] = true
end

function RR.hear(e)
	if not RR.on or e == nil or e.kind == "tell_sent" or e.kind == "channel" or e.kind == "fellowship" or e.kind == "allegiance" then
		return
	end
	local text = string.gsub(tostring(e.text or ""), "%s+$", "")
	local rest = string.match(text, "^You give (.-)%.?$")
	if rest ~= nil then
		gave(rest)
		return
	end
	local who = string.match(text, '^(.-) tells you, "')
	if who ~= nil then
		local o = npc(who, 12)
		local last = RR.steps[#RR.steps]
		if o ~= nil and not (last ~= nil and (last.op == "talk" and last.a == who or last.op == "give" and last.b == who)) then
			put({ op = "talk", a = who, at = WH.place(o.position) })
		end
		return
	end
	local who2, what = string.match(text, "^(.-) gives you (.-)%.?$")
	if who2 ~= nil then
		-- (Handed to you: not something to be collected.)
		items[low(what)] = nil
		RR.handed = { name = low(what), at = os.clock() }
		return
	end
	-- A kill task's count: hunted where it was first heard of.
	local ok, k, name = pcall(function() return require("lazy").progress(text) end)
	if ok and k ~= nil and name ~= nil then
		local Z = require("lazy")
		name = Z.one ~= nil and Z.one(name) or name
		for _, st in ipairs(RR.steps) do
			if st.op == "task" and low(st.a) == low(name) then
				return
			end
		end
		put({ op = "task", a = name, at = here() })
	end
end
C.on("chat.line", function(e) RR.hear(e) end)

C.on("inventory.container_opened", function(e)
	if RR.on then
		local ok, o = pcall(function() return game.world:get(e.id) end)
		local from = ok and o ~= nil and string.match(tostring(o.name or ""), "^Corpse of (.+)$") or nil
		box = from ~= nil and { from = from, at = WH.place(o.position), t = os.clock() } or nil
	end
end)
C.on("inventory.item_added", function(e)
	if not RR.on then
		return
	end
	local ok, o = pcall(function() return game.world:get(e.id) end)
	if not ok or o == nil or (o.name or "") == "" then
		return
	end
	local k = low(o.name)
	if items[k] ~= nil or (RR.handed ~= nil and RR.handed.name == k and os.clock() - RR.handed.at < 5) then
		return
	end
	local b = box ~= nil and os.clock() - box.t < 30 and box or nil
	items[k] = { name = o.name, from = b and b.from, at = b and b.at or here(), i = #RR.steps + 1 }
end)

-- Into a dungeon by a portal: that one is a step. (Towns, the Marketplace and the hubs are travel's own business.)
local HUBS = { "marketplace", "town network", "facility hub", "surface", "exit", "gateway" }
C.on("session.portal_exit", function()
	if not RR.on then
		return
	end
	local p = require("portals").entered
	C.spawn("runrec", function()
		task.sleep(1500)
		local at = here()
		if not RR.on or p == nil or p.name == nil or p.unsure or os.clock() - (p.when or 0) > 60 or at == nil or at.cell == nil or at.cell % 0x10000 < 0x100 then
			return
		end
		for _, h in ipairs(HUBS) do
			if string.find(low(p.name), h, 1, true) then
				return
			end
		end
		local last = RR.steps[#RR.steps]
		if last == nil or last.op ~= "portal" or last.a ~= p.name then
			put({ op = "portal", a = p.name })
		end
	end)
end)

function RR.start(name)
	RR.on, RR.steps, RR.name, items, box, given, RR.handed = true, {}, name or "", {}, nil, {}, nil
	RR.changed = true
end
function RR.stop()
	RR.on, RR.changed = false, true
end
-- The buttons for what can't be seen from here: this spot, a monster that must die, something used.
function RR.mark(what)
	if not RR.on then
		return false, "press Start Recording first"
	elseif what == "spot" then
		put({ op = "go", at = here() })
		return true
	end
	local ok, o = pcall(game.selection)
	if not ok or o == nil or o.name == nil then
		return false, "select it in the game first"
	elseif what == "kill" then
		if o.class ~= "Monster" then
			return false, "select a monster first"
		end
		put({ op = "kill", a = o.name, n = 1, at = WH.place(o.position) })
	else
		if o.class == "Monster" or o.class == "Player" or o.position == nil then
			return false, "select a door, a lever or the like first"
		end
		put({ op = "use", a = o.name, at = WH.place(o.position) })
	end
	return true
end
function RR.drop(i)
	i = i or #RR.steps
	if RR.steps[i] ~= nil then
		for _, it in pairs(items) do
			if it.step == RR.steps[i] then
				it.step = nil
			end
		end
		table.remove(RR.steps, i)
		RR.changed = true
	end
end
-- Saved as the quest's steps. Answers its title, or nil and why.
function RR.save(name)
	local KB = require("kb")
	name = string.match(clean(name), "^%s*(.-)%s*$")
	if #name < 3 then
		return nil, "type the quest's name first"
	elseif #RR.steps == 0 then
		return nil, "nothing recorded yet"
	end
	local lines = RR.lines()
	if KB.good_steps(table.concat(lines, "; ")) == nil then
		return nil, "a step can't be read back"
	end
	KB.ready()
	local e = KB.find_name(name)
	local title = e ~= nil and (e.script_name or e.name) or name
	if e == nil then
		KB.new(name)
	end
	KB.edit("the recorded steps of " .. title, function() KB.set_steps(title, lines) end)
	return title, #lines
end

return RR
