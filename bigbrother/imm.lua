-- Every window Big Brother draws itself, sent to Pyreal together (a frame of ui.immediate is the whole set of a
-- plugin's windows: one window sent alone would take the others away). Each window is packed once when it
-- changes; a frame is the packed windows, back to front. Input goes to the window's owner.

local C = require("core")
local IM = {}

IM.wins = {}  -- by number: { id, rect, captures, cursor, data, vb, ib, cmds, z, owner }
IM.screen = { width = 1920, height = 1080, scale = 1 }
local zs = 0
local pending = false
IM.sent = 0

function IM.available()
	local ok, has = pcall(function() return host.has("ui.immediate") end)
	return ok and has == true and type(ui.immediate) == "table"
end

-- Window `id`'s drawing (a packed canvas) and where it stands; `owner` hears its input (owner.input(e)).
function IM.set(id, w)
	local was = IM.wins[id]
	w.id = id
	w.z = w.z or (was and was.z) or (function()
		zs = zs + 1
		return zs
	end)()
	IM.wins[id] = w
	pending = true
end
function IM.remove(id)
	if IM.wins[id] ~= nil then
		IM.wins[id] = nil
		pending = true
	end
end
function IM.has(id)
	return IM.wins[id] ~= nil
end
-- To the front of Big Brother's windows.
function IM.front(id)
	local w = IM.wins[id]
	if w ~= nil then
		zs = zs + 1
		if w.z ~= zs - 1 or true then
			w.z = zs
			pending = true
		end
	end
end
function IM.topmost()
	local best
	for _, w in pairs(IM.wins) do
		if best == nil or w.z > best.z then
			best = w
		end
	end
	return best and best.id
end

-- The frame: every window, back to front, in one buffer.
function IM.send()
	if not pending then
		return
	end
	pending = false
	local list = {}
	local total = 0
	for _, w in pairs(IM.wins) do
		list[#list + 1] = w
		total = total + w.vb + w.ib
	end
	table.sort(list, function(a, b) return a.z < b.z end)
	local data = buffer.create(math.max(1, total))
	local o = 0
	local windows = {}
	for _, w in ipairs(list) do
		if w.vb + w.ib > 0 then
			buffer.copy(data, o, w.data, 0, w.vb + w.ib)
		end
		local commands = {}
		for _, c in ipairs(w.cmds) do
			commands[#commands + 1] = { clip = c.clip, texture = c.texture, first = c.first, count = c.count }
		end
		windows[#windows + 1] = {
			id = w.id, rect = w.rect, captures = w.captures or { pointer = true, keyboard = false, text = false },
			cursor = w.cursor or "arrow",
			lists = { { vertices = { at = o, len = w.vb }, indices = { at = o + w.vb, len = w.ib }, commands = commands } },
		}
		o = o + w.vb + w.ib
		C.breathe(1)
	end
	local ok, err = pcall(function() ui.immediate.frame({ windows = windows }, data) end)
	IM.sent = IM.sent + 1
	if not ok then
		C.info("Big Brother's windows: a frame refused: %s", tostring(err))
	end
	return ok
end
function IM.flush()
	if pending then
		IM.send()
	end
end

-- Input, to the window's owner; the frame sent after, with whatever it changed.
C.on("ui.immediate.input", function(e)
	local w = type(e) == "table" and IM.wins[e.window] or nil
	if w ~= nil and w.owner ~= nil and w.owner.input ~= nil then
		local ok, err = pcall(w.owner.input, e, w)
		if not ok then
			C.info("Big Brother's windows: %s", tostring(err))
		end
	end
	IM.flush()
end)
IM.on_screen = {}
C.on("ui.immediate.screen", function(e)
	if type(e) == "table" then
		IM.screen = { width = tonumber(e.width) or 1920, height = tonumber(e.height) or 1080, scale = tonumber(e.scale) or 1 }
		for _, f in ipairs(IM.on_screen) do
			pcall(f, IM.screen)
		end
		IM.flush()
	end
end)

return IM
