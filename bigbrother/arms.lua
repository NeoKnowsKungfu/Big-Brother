-- A weapon for some monsters, another for the rest: the weapons carried, and which monster each is for. Tank
-- keeps the list and does the changing.

local C = require("core")
local T = require("tank")
local Y = { rows = {}, carried = {}, picked = nil, monster = "", weapon = nil, changed = true }

local NONE = "No weapons found"
local MOST = 60
-- An item's imbued effects, and the creature it slays.
local IMBUED, SLAYER = 179, 166
local EFFECTS = { { 0x4000, "Nether Rend" }, { 0x8, "Slash Rend" }, { 0x10, "Pierce Rend" }, { 0x20, "Bludgeon Rend" }, { 0x40, "Acid Rend" },
	{ 0x80, "Cold Rend" }, { 0x100, "Lightning Rend" }, { 0x200, "Fire Rend" }, { 0x4, "Armor Rend" }, { 0x1, "Crit Strike" }, { 0x2, "Crippling Blow" } }
local ORDER = { WandStaffOrb = 1, MeleeWeapon = 2, MissileWeapon = 3 }

local function has(n, bit)
	return math.floor(n / bit) % 2 == 1
end
local function int(it, key)
	local ok, n = pcall(function() return it:int(key) end)
	return ok and tonumber(n) or 0
end

-- What a weapon is called here: its name, and what sets it apart.
local function words(it)
	local out, n = {}, int(it, IMBUED)
	for _, e in ipairs(EFFECTS) do
		if n > 0 and has(n, e[1]) then
			out[#out + 1] = e[2]
		end
	end
	if int(it, SLAYER) > 0 then
		out[#out + 1] = "Slayer"
	end
	return tostring(it.name) .. (#out > 0 and " [" .. table.concat(out, ", ") .. "]" or "")
end

-- The weapons carried, the casters first: each { id, name, label }. One not yet examined is, for its rend.
local asked = {}
function Y.look()
	local list, asks = {}, 0
	for _, it in ipairs(game.inventory.items()) do
		local order, low = ORDER[it.class or ""], string.lower(it.name or "")
		if order == 3 and (string.find(low, "arrow") or string.find(low, "bolt") or string.find(low, "quarrel") or string.find(low, "dart")) then
			order = nil
		end
		if order ~= nil and it.name ~= nil then
			list[#list + 1] = { id = it.id, name = it.name, label = words(it), order = order }
			if order == 1 and not it.appraised and not asked[it.id] and asks < 3 then
				asked[it.id] = true
				asks = asks + 1
				pcall(act.appraise, it.id)
			end
		end
	end
	table.sort(list, function(a, b)
		if a.order ~= b.order then
			return a.order < b.order
		elseif a.label ~= b.label then
			return a.label < b.label
		end
		return a.id < b.id
	end)
	local seen = {}
	for i = #list, MOST + 1, -1 do
		list[i] = nil
	end
	for _, w in ipairs(list) do
		seen[w.label] = (seen[w.label] or 0) + 1
		if seen[w.label] > 1 then
			w.label = w.label .. " #" .. seen[w.label]
		end
	end
	Y.carried = list
	if Y.by(Y.weapon) == nil then
		Y.weapon = list[1] and list[1].id
	end
end

function Y.by(id)
	for _, w in ipairs(Y.carried) do
		if w.id == id then
			return w
		end
	end
	return nil
end
function Y.labels()
	local out = {}
	for i, w in ipairs(Y.carried) do
		out[i] = w.label
	end
	return #out > 0 and out or { NONE }
end
function Y.label()
	local w = Y.by(Y.weapon)
	return w and w.label or Y.labels()[1]
end
function Y.choose(label)
	for _, w in ipairs(Y.carried) do
		if w.label == label then
			Y.weapon = w.id
		end
	end
end

-- Tank's list; inside a task.
function Y.read()
	local ok, v = T.ask("bb_weapons", {})
	if ok and type(v) == "table" then
		Y.rows = v
	end
	Y.look()
	Y.changed = true
end
function Y.table(bad)
	local out = {}
	for i, r in ipairs(Y.rows) do
		local w = Y.by(r.id)
		for _, c in ipairs(Y.carried) do
			if w == nil and string.lower(c.name) == string.lower(r.weapon) then
				w = c
			end
		end
		out[i] = { r.monster, w and w.label or { text = r.weapon .. " (not carried)", color = bad } }
	end
	return out
end
function Y.pick(row)
	local r = Y.rows[row or 0]
	Y.picked = r and r.monster
	if r ~= nil then
		Y.monster = r.monster
		Y.weapon = Y.by(r.id) and r.id or Y.weapon
		Y.changed = true
	end
end

local function act_on(args)
	T.act("weapon", args, function(said)
		C.say("%s.", (string.gsub(tostring(said), "^%l", string.upper)))
		Y.read()
	end)
end
function Y.save()
	local w = Y.by(Y.weapon)
	if string.match(Y.monster, "%S") == nil then
		C.say("Type the monster's name, or select one in the game and press From Selected.")
	elseif w == nil then
		C.say("Choose a weapon you are carrying.")
	else
		act_on({ how = "set", monster = Y.monster, weapon = w.name, id = w.id })
	end
end
function Y.remove()
	if Y.picked == nil then
		C.say("Click one in the list first.")
	else
		act_on({ how = "remove", monster = Y.picked })
	end
end
function Y.from_selected()
	local o = game.selection()
	if o == nil or o.class ~= "Monster" then
		C.say("Select a monster in the game first.")
		return
	end
	Y.monster = o.name
	Y.changed = true
end

return Y
