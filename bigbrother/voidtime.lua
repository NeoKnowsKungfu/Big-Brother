-- Void timers: how long your Corrosion, Corruption and Destructive Curse still have on what's selected. (29 Dec: Oracle of
-- Dereth's Void view. Pyreal 0.6.3 shows them on the target bar too, but by the spell's plain length: on Conquest yours last
-- longer, by Archmage's Endurance (20% each) and its Spell Duration augmentations (5% each).)

local C = require("core")
local VT = { on = {}, KINDS = { "Corrosion", "Corruption", "Destructive Curse" }, SECS = { Corrosion = 15, Corruption = 30, ["Destructive Curse"] = 30 } }

function VT.kind(name)
	name = string.lower(tostring(name or ""))
	for _, k in ipairs(VT.KINDS) do
		if string.find(name, string.lower(k), 1, true) then
			return k
		end
	end
	return nil
end
-- What your augmentations make of a spell's length.
function VT.longer()
	local arch = 0
	for n, v in pairs(game.player.augmentations or {}) do
		if string.find(string.lower(tostring(n)), "duration", 1, true) then
			arch = math.max(arch, tonumber(v) or 0)
		end
	end
	local own = (C.S.cq_augs or {})["Spell Duration"]
	return 1 + 0.2 * arch + 0.05 * (own and tonumber(own.n) or 0)
end
function VT.landed(e)
	if type(e) ~= "table" or e.id == nil then
		return
	end
	local sp = tonumber(e.spell) ~= nil and magic.spell(tonumber(e.spell)) or nil
	local k = VT.kind(sp ~= nil and sp.name or e.spell)
	if k == nil then
		return
	end
	VT.on[e.id] = VT.on[e.id] or {}
	VT.on[e.id][k] = os.clock() + (sp ~= nil and tonumber(sp.duration) or VT.SECS[k]) * VT.longer()
end
C.on("combat.landed", VT.landed)
C.on("combat.kill", function(e)
	if e.id ~= nil then
		VT.on[e.id] = nil
	end
end)
-- Seconds left of each on `id`: { Corrosion = 12, ... }; those run out aren't there.
function VT.left(id)
	local out, now = {}, os.clock()
	for k, till in pairs(VT.on[id] or {}) do
		if till > now then
			out[k] = math.ceil(till - now)
		end
	end
	return out
end

local win, words = nil, {}
local function put(id, text, color)
	if words[id] ~= text then
		words[id] = text
		local ok, n = pcall(win.get, win, id)
		if ok and n ~= nil then
			n.text, n.color = text, color
		end
	end
end
function VT.open()
	if win == nil then
		words = {}
		win = C.ui_window{ id = "voidtime", title = "Void Timers", width = 34, height = 9, resizable = true,
			ui.label{ id = "vt_who", text = "Select a monster", color = "#8FC7F0" },
			ui.label{ id = "vt_1", text = "" }, ui.label{ id = "vt_2", text = "" }, ui.label{ id = "vt_3", text = "" } }
	end
	win:show()
end
function VT.closed(e)
	if e.window == "voidtime" then
		win = nil
	end
end
function VT.tick()
	local now = os.clock()
	for id, l in pairs(VT.on) do
		local any = false
		for _, till in pairs(l) do
			any = any or till > now
		end
		if not any then
			VT.on[id] = nil
		end
	end
	if win == nil then
		return
	end
	local o = game.selection()
	put("vt_who", o ~= nil and tostring(o.name) or "Select a monster", "#8FC7F0")
	local left = o ~= nil and VT.left(o.id) or {}
	for i, k in ipairs(VT.KINDS) do
		put("vt_" .. i, k .. ": " .. (left[k] and (left[k] .. " s") or "not on it"), left[k] == nil and "#A8A29A" or left[k] <= 4 and "#E08A7A" or "#9BD49B")
	end
end
return VT
