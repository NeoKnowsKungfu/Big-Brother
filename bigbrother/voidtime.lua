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

-- What else is running on you: { what, soonest to end (s), how many }. (The rares', drinks', pages' and mansion's spell numbers
-- are Oracle of Dereth's.)
VT.RARES = { { 3679, 3744 }, { 4131, 4142 }, { 4208, 4208 }, { 4221, 4221 }, { 5023, 5023 }, { 5025, 5026 }, { 5435, 5436 }, { 5903, 5912 } }
local function set(...)
	local out = {}
	for _, x in ipairs({ ... }) do
		out[x] = true
	end
	return out
end
VT.GROUPS = {
	{ "Rare gems", function(id) for _, r in ipairs(VT.RARES) do if id >= r[1] and id <= r[2] then return true end end return false end },
	{ "Drinks", set(3531, 3533, 3862, 3864, 3530, 3863) }, { "Pages of Salt and Ash", set(3869) },
	{ "Mansion blessings", set(3896, 3894, 3897, 3895, 6146, 4099, 4025, 3323, 3324, 3325, 3237, 3831, 3830, 2995, 2993, 2997, 3829, 3977, 3978, 3979) },
	{ "Surge of Destruction", set(5204) }, { "Surge of Regeneration", set(5208) }, { "Surge of Protection", set(5206) }, { "Cloaked in Skill", set(5753) } }
function VT.effects()
	local out, buffs = {}, { "Buffs", nil, 0 }
	for i, g in ipairs(VT.GROUPS) do
		out[i] = { g[1], nil, 0 }
	end
	for _, e in ipairs(game.player.enchantments or {}) do
		local id, left = tonumber(e.spell) or 0, tonumber(e.remaining)
		if left ~= nil and left > 0 then
			local hit = nil
			for i, g in ipairs(VT.GROUPS) do
				if type(g[2]) == "function" and g[2](id) or type(g[2]) == "table" and g[2][id] then
					hit = out[i]
					break
				end
			end
			-- (A buff: one that helps and was given for long.)
			if hit == nil and e.beneficial == true and left > 60 then
				hit = buffs
			end
			if hit ~= nil then
				hit[2], hit[3] = math.min(hit[2] or left, left), hit[3] + 1
			end
		end
	end
	table.insert(out, 1, buffs)
	return out
end
function VT.clock(s)
	s = math.floor(s)
	return s >= 3600 and string.format("%d:%02d:%02d", math.floor(s / 3600), math.floor(s / 60) % 60, s % 60) or string.format("%d:%02d", math.floor(s / 60), s % 60)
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
		local kids = { id = "voidtime", title = "Timers", width = 40, height = 18, resizable = true, ui.label{ id = "vt_who", text = "Select a monster", color = "#8FC7F0" } }
		for i = 1, 3 do
			kids[#kids + 1] = ui.label{ id = "vt_" .. i, text = "" }
		end
		kids[#kids + 1] = ui.label{ text = "On you", color = "#8FC7F0" }
		for i = 1, #VT.GROUPS + 1 do
			kids[#kids + 1] = ui.label{ id = "vt_e" .. i, text = "" }
		end
		win = C.ui_window(kids)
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
	for i, x in ipairs(VT.effects()) do
		put("vt_e" .. i, x[1] .. ": " .. (x[2] and (VT.clock(x[2]) .. (x[3] > 1 and string.format(" (%d)", x[3]) or "")) or "-"),
			x[2] == nil and "#A8A29A" or x[2] < 60 and "#E08A7A" or "#9BD49B")
	end
end
return VT
