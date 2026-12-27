-- How each monster is fought: Tank's monster list (VTank's), all of it, here. A row's priority, whether it's
-- attacked or only debuffed, rings and streaks, its damage type, its weapon (one carried, or the usual one), the
-- extra vulnerability and the debuffs cast on it. Tank keeps the list and does the fighting.

local C = require("core")
local T = require("tank")
local Y = { rows = {}, carried = {}, picked = nil, monster = "", weapon = nil, changed = true }

-- The row every monster without one of its own is fought by.
Y.EVERYTHING = "Everything else"
local DEFAULT = "<DEFAULT>"
Y.USUAL = "Your usual weapon"
Y.PRIORITY = { { -1, "Leave it alone" }, { 0, "0 (last)" }, { 1, "1" }, { 2, "2" }, { 3, "3" }, { 4, "4 (first)" }, { 5, "5 (kill task)" } }
Y.DAMAGE = { "auto", "fire", "lightning", "cold", "acid", "slash", "pierce", "blunt", "nether", "drain", "harm", "fists", "random" }
Y.EXVULN = { "none", "auto", "fire", "lightning", "cold", "acid", "slash", "pierce", "blunt" }
-- The pet summoned for it (VTank's PetDmg): pauto as Tank picks, none for no pet.
Y.PETDMG = { "pauto", "auto", "none", "fire", "lightning", "cold", "acid", "slash", "pierce", "blunt", "nether" }
-- The debuffs a row switches: the vulnerability, then the rest as the Hunt tab names them.
Y.DEBUFFS = { { "vuln", "Elemental vuln" } }
for _, d in ipairs(T.DEBUFFS) do
	if d[1] ~= "vuln" then
		Y.DEBUFFS[#Y.DEBUFFS + 1] = d
	end
end
-- What the editor shows: the picked row's (a new name: everything else's), or what was changed since; and what
-- the player changed (only that is saved: the rest stays as the row, or everything else, has it).
Y.edit = { priority = 1, attack = true, ring = false, streak = false, damage = "auto", exvuln = "none", petdmg = "pauto", debuffs = {} }
Y.dirty = {}
function Y.changed_field(k, v)
	if k == "debuffs" then
		Y.edit.debuffs = Y.edit.debuffs or {}
		Y.edit.debuffs[v[1]] = v[2]
	else
		Y.edit[k] = v
	end
	Y.dirty[k] = true
end

function Y.priority_words(n)
	for _, p in ipairs(Y.PRIORITY) do
		if p[1] == n then
			return p[2]
		end
	end
	return tostring(n)
end
function Y.priority_labels()
	local out = {}
	for i, p in ipairs(Y.PRIORITY) do
		out[i] = p[2]
	end
	return out
end
function Y.priority_of(words)
	for _, p in ipairs(Y.PRIORITY) do
		if p[2] == words then
			return p[1]
		end
	end
	return 1
end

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

Y.words = words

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
	local out = { Y.USUAL }
	for _, w in ipairs(Y.carried) do
		out[#out + 1] = w.label
	end
	return out
end
function Y.label()
	local w = Y.by(Y.weapon)
	return w and w.label or Y.USUAL
end
function Y.choose(label)
	Y.dirty.weapon = true
	Y.weapon = nil
	for _, w in ipairs(Y.carried) do
		if w.label == label then
			Y.weapon = w.id
		end
	end
end

-- Tank's list; inside a task.
function Y.read()
	local ok, v = T.ask("bb_monsters", {})
	if ok and type(v) == "table" then
		Y.rows = v
	end
	Y.look()
	Y.changed = true
end
-- A row's weapon as carried, or nil.
local function carried(r)
	local w = Y.by(r.id)
	for _, c in ipairs(Y.carried) do
		if w == nil and string.lower(c.name) == string.lower(r.weapon or "") then
			w = c
		end
	end
	return w
end
local function debuff_words(d)
	local out = {}
	for _, x in ipairs(Y.DEBUFFS) do
		if d[x[1]] then
			out[#out + 1] = x[1] == "vuln" and "Vuln" or x[2]
		end
	end
	return table.concat(out, ", ")
end
function Y.table(bad)
	local out = {}
	for i, r in ipairs(Y.rows) do
		local w = carried(r)
		local does = r.attack and "attack" or "debuff only"
		if r.ring then
			does = does .. ", rings"
		end
		if r.streak then
			does = does .. ", streaks"
		end
		if (r.petdmg or "pauto") == "none" then
			does = does .. ", no pet"
		elseif (r.petdmg or "pauto") ~= "pauto" then
			does = does .. ", " .. r.petdmg .. " pet"
		end
		local weapon = (r.weapon or "") == "" and "usual" or w and w.label or { text = r.weapon .. " (not carried)", color = bad }
		out[i] = { r.default and Y.EVERYTHING or r.name, Y.priority_words(r.priority), does, r.damage, weapon, debuff_words(r.debuffs or {}) }
	end
	return out
end
function Y.pick(row)
	local r = Y.rows[row or 0]
	Y.picked = r and (r.default and DEFAULT or r.name)
	if r ~= nil then
		Y.monster = r.default and Y.EVERYTHING or r.name
		local w = carried(r)
		Y.weapon = w and w.id or nil
		local d = {}
		for k, on in pairs(r.debuffs or {}) do
			d[k] = on
		end
		Y.edit = { priority = r.priority, attack = r.attack, ring = r.ring, streak = r.streak, damage = r.damage,
			exvuln = r.exvuln or "none", petdmg = r.petdmg or "pauto", debuffs = d }
		Y.dirty = {}
		Y.changed = true
	end
end
-- A name with no row: shown as everything else is fought, the usual weapon.
function Y.as_new()
	for i, r in ipairs(Y.rows) do
		if r.default then
			local name = Y.monster
			Y.pick(i)
			Y.monster = name
		end
	end
	Y.picked, Y.weapon, Y.dirty = nil, nil, {}
	Y.changed = true
end
-- The name typed: its row shown when it has one, else (leaving a row) everything else's ways.
function Y.typed(name)
	Y.monster = name or ""
	local low = string.lower(string.match(Y.monster, "^%s*(.-)%s*$"))
	for i, r in ipairs(Y.rows) do
		if (r.default and low == string.lower(Y.EVERYTHING)) or (not r.default and string.lower(r.name) == low) then
			Y.pick(i)
			Y.monster = name
			return
		end
	end
	if Y.picked ~= nil then
		Y.as_new()
	end
end

local function ask(args)
	C.spawn("tank", function()
		local ok, said = T.ask("bb_monster", args)
		if ok then
			C.say("%s.", (string.gsub(tostring(said), "^%l", string.upper)))
		else
			C.say("%s.", tostring(said))
		end
		Y.read()
		C.ask_tank()
		T.changed = true
	end)
end
local function name_typed()
	local name = string.match(Y.monster or "", "^%s*(.-)%s*$")
	if string.lower(name) == string.lower(Y.EVERYTHING) then
		return DEFAULT
	end
	return name
end
function Y.save()
	local name = name_typed()
	if string.match(name, "%S") == nil then
		C.say("Type the monster's name, or select one in the game and press From Selected.")
		return
	end
	local w = Y.by(Y.weapon)
	local fields = {}
	for k in pairs(Y.dirty) do
		fields[k] = Y.edit[k]
	end
	if Y.dirty.weapon then
		fields.weapon, fields.id = w and w.name or "", w and w.id
	end
	ask({ name = name, fields = fields })
	Y.dirty = {}
end
function Y.remove()
	local name = name_typed()
	if string.match(name, "%S") == nil then
		name = Y.picked
	end
	if name == DEFAULT then
		C.say("Everything else can't be taken out: it's how every monster without a row of its own is fought.")
	elseif string.match(name or "", "%S") == nil then
		C.say("Click one in the list first.")
	else
		ask({ name = name, remove = true })
		Y.picked = nil
	end
end
function Y.from_selected()
	local o = game.selection()
	if o == nil or o.class ~= "Monster" then
		C.say("Select a monster in the game first.")
		return
	end
	Y.typed(o.name)
	Y.changed = true
end

return Y
