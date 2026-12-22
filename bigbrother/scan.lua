-- Item Scan: every item a trade bot (or anyone) shows you, appraised one by one and put against your loot
-- profile and the Gear Builder: what your profile would keep, what it meets of what you're building towards,
-- and whether you could use it. The items: their side of an open trade, an open chest or pack, or a vendor.

local C = require("core")
local T = require("tank")
local N = require("lootwords")
local S = { rows = {}, status = "Open a trade with a trade bot (or a chest, or a vendor), then press Scan.", changed = true, running = false }

-- The ids to look at, and where they are: with mine, everything you wear and carry that goes in a slot.
local GEAR = { Armor = true, Clothing = true, Jewelry = true, MeleeWeapon = true, MissileWeapon = true, WandStaffOrb = true }
local function sources(mine)
	if mine then
		local ids, objs = {}, {}
		for _, it in ipairs(game.inventory.items()) do
			if GEAR[it.class or ""] then
				ids[#ids + 1] = it.id
				objs[it.id] = it
			end
		end
		return ids, "your gear", objs
	end
	local ids, where = {}, nil
	local ok, t = pcall(trade.info)
	if ok and type(t) == "table" and type(t.theirs) == "table" and #t.theirs > 0 then
		for _, x in ipairs(t.theirs) do
			ids[#ids + 1] = type(x) == "table" and x.id or x
		end
		return ids, "the trade with " .. tostring(t.partner_name or "them")
	end
	local box = game.inventory.open_container
	if box ~= nil then
		for _, o in ipairs(game.world:find({ container = box })) do
			ids[#ids + 1] = o.id
		end
		if #ids > 0 then
			local b = game.world:get(box)
			return ids, tostring(b and b.name or "the open container")
		end
	end
	local v = vendor.info()
	if v ~= nil then
		for _, row in ipairs(v.stock or {}) do
			ids[#ids + 1] = row.id
		end
		local o = game.world:get(v.id)
		return ids, tostring(o and o.name or "the vendor")
	end
	return ids, where
end

-- Each item: { name, loot (what the profile does), wishes, usable, why, keep (true when worth a look) }.
function S.scan(mine)
	if S.running then
		return
	end
	local ids, where, objs = sources(mine)
	objs = objs or {}
	if #ids == 0 and mine then
		S.status = "You have no armor, clothing, jewelry or weapons to scan."
		S.changed = true
		return
	end
	if #ids == 0 then
		S.status = "Nothing to scan: open a trade with a bot (ask it to show its items), a chest, or a vendor first."
		S.changed = true
		return
	end
	S.running, S.rows, S.found, S.where = true, {}, 0, where
	local GB = require("gear")
	GB.read_char()
	-- What you wear, to put each item's Legendary cantrips and slot against.
	if GB.worn == nil then
		S.status = "Reading what you wear first..."
		S.changed = true
		pcall(GB.read_worn)
	end
	for i, id in ipairs(ids) do
		if C.cancelled then
			break
		end
		S.status = string.format("Looking at %d of %d in %s...", i, #ids, where)
		S.changed = true
		local o = objs[id] or game.world:get(id)
		local ok, a = pawait(act.appraise(id))
		if o ~= nil and ok and type(a) == "table" then
			local names = {}
			for _, sid in ipairs(a.spells or {}) do
				local sp = type(sid) == "number" and sid > 0 and sid < 0x80000000 and magic.spell(sid) or nil
				if sp ~= nil and sp.name ~= nil then
					names[#names + 1] = sp.name
				end
			end
			local it = { name = o.name or "?", class = o.class, class_id = o.class_id, ints = C.slots(o, a.ints), floats = a.floats or {}, spells = names }
			local tok, said = T.ask("bb_loot", { what = "test", id = id })
			local loot = tok and tostring(said) or "?"
			loot = string.gsub(loot, "^.-: ", "")
			local kept = tok and not string.find(loot, "^left") and loot ~= "?"
			it.loot, it.id = tok and loot or nil, id
			local wishes = GB.matches(it)
			local lines = GB.check(a, it.name)
			local blocked = {}
			for _, l in ipairs(lines) do
				if not l[4] then
					blocked[#blocked + 1] = l[1] .. " " .. l[2]
				end
			end
			local L = GB.legendaries(it)
			local legs, slot = GB.legend_words(L)
			local OF = require("outfit")
			local worn = o.wielder ~= nil and o.wielder == game.player.id
			local row = { name = it.name, loot = kept and loot or "no", wishes = #wishes > 0 and table.concat(wishes, "; ") or "",
				cants = OF.cant_words(OF.cantrips(names)), stats = OF.brief(OF.stats(it)), place = mine and (worn and "worn" or "pack") or nil, worn = worn,
				legs = legs, slot = slot, n_leg = #L.list, n_new = L.new,
				usable = #blocked == 0 and "Yes" or ("No: " .. table.concat(blocked, ", ")), keep = kept or #wishes > 0 or L.new > 0 or #L.list >= 2, id = id,
				a = a, it = it, lines = lines, wished = wishes, said = loot, icon = o.icon }
			if row.keep then
				S.found = S.found + 1
			end
			S.rows[#S.rows + 1] = row
		end
		task.sleep(150)
	end
	-- The worth a look first.
	C.sort(S.rows, function(x, y)
		-- Your own gear: what you wear first, then by name.
		if mine then
			if x.worn ~= y.worn then
				return x.worn
			end
			return x.name < y.name
		end
		if x.keep ~= y.keep then
			return x.keep
		end
		if x.n_leg ~= y.n_leg then
			return x.n_leg > y.n_leg
		end
		return #x.wishes > #y.wishes
	end)
	-- Kept for Outfit Suggestions (a trade with a mule: under the mule's name).
	local items = {}
	for _, r in ipairs(S.rows) do
		items[#items + 1] = r.it
	end
	local okk, kept = pcall(function()
		if mine then
			-- Your own gear: what Read My Gear and Suggest keeps for Outfit Suggestions.
			local OF, list = require("outfit"), {}
			for _, r in ipairs(S.rows) do
				local e = OF.entry(r.it, r.worn)
				if e ~= nil then
					list[#list + 1] = e
				end
			end
			OF.put(game.player.name or "?", list, "worn and packs")
			return #list
		end
		return require("outfit").from_scan(where, items)
	end)
	S.status = mine and string.format("Your gear: %d pieces, worn first. Click one for all of it; Save Report for a file.%s", #S.rows,
		(okk and (kept or 0) > 0) and " Kept for Outfit Suggestions too." or "") or string.format("%s: %d items, %d worth a look (your loot profile keeps it, or it meets what you're building).%s", where, #S.rows, S.found,
		(okk and (kept or 0) > 0) and string.format(" %d kept for Outfit Suggestions.", kept) or "")
	C.say("Item Scan: %s", S.status)
	S.running = false
	S.changed = true
end

-- An item's every property, as the game's examine window would show it: { what, value } rows.
local EXTRA_INTS = { [44] = "Damage", [49] = "Speed", [105] = "Workmanship", [108] = "Maximum mana", [110] = "Allegiance rank needed",
	[115] = "Activation skill level", [176] = "Activation skill", [188] = "Heritage", [270] = "2nd wield requirement", [271] = "2nd wield skill",
	[272] = "2nd wield level needed", [273] = "3rd wield requirement", [274] = "3rd wield skill", [275] = "3rd wield level needed" }
local EXTRA_FLOATS = { [13] = "Slashing protection", [14] = "Piercing protection", [15] = "Bludgeoning protection", [16] = "Cold protection",
	[17] = "Fire protection", [18] = "Acid protection", [19] = "Lightning protection", [22] = "Damage variance", [62] = "Attack bonus",
	[63] = "Damage bonus", [155] = "Armor cleaving" }
local DAMAGE = { [1] = "Slashing", [2] = "Piercing", [4] = "Bludgeoning", [8] = "Cold", [16] = "Fire", [32] = "Acid", [64] = "Lightning", [1024] = "Nether" }
local IMBUES = { { 1, "Critical Strike" }, { 2, "Crippling Blow" }, { 4, "Armor Rending" }, { 8, "Slash Rending" }, { 16, "Pierce Rending" },
	{ 32, "Bludgeon Rending" }, { 64, "Acid Rending" }, { 128, "Cold Rending" }, { 256, "Lightning Rending" }, { 512, "Fire Rending" },
	{ 1024, "Melee Defense" }, { 2048, "Missile Defense" }, { 4096, "Magic Defense" }, { 16384, "Nether Rending" } }
local function flags_of(v, list)
	local out = {}
	for _, f in ipairs(list) do
		if bit32.band(v, f[1]) ~= 0 then
			out[#out + 1] = f[2]
		end
	end
	return #out > 0 and table.concat(out, ", ") or tostring(v)
end
local function sorted_keys(t)
	local out = {}
	for k in pairs(t or {}) do
		out[#out + 1] = k
	end
	table.sort(out, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0) end)
	return out
end
function S.describe(r)
	local a, rows = r.a or {}, {}
	local GOODC, BADC, HEAD = "#7CD992", "#F0736A", "#8FC7F0"
	local function head(t)
		rows[#rows + 1] = { { text = t, color = HEAD }, "" }
	end
	local function row(k, v, color)
		rows[#rows + 1] = { k, color and { text = tostring(v), color = color } or tostring(v) }
	end
	head(r.name)
	local desc = a.strings and (a.strings[16] or a.strings[15]) or nil
	if desc ~= nil and desc ~= "" then
		row("Description", desc)
	end
	row("Your loot profile", r.said or "?", r.loot ~= "no" and GOODC or nil)
	row("Meets (Gear Builder)", r.wishes ~= "" and r.wishes or "-")
	row("Cantrips", r.cants or "-")
	row("Stats", r.stats or "-")
	row("Legendary cantrips", r.legs or "-")
	row("You wear in that slot now", r.slot or "-")
	row("You can use it", r.usable, r.usable == "Yes" and GOODC or BADC)
	head("Properties")
	local ints, floats = a.ints or {}, a.floats or {}
	for _, k in ipairs(sorted_keys(ints)) do
		local v = ints[k]
		local name = N.of(N.INTS, k) or EXTRA_INTS[k]
		if name ~= nil and v ~= 0 then
			if k == 45 then
				v = DAMAGE[v] or v
			elseif k == 179 then
				v = flags_of(v, IMBUES)
			elseif k == 265 then
				v = (N.SETS[v] or "set") .. " (" .. v .. ")"
			end
			row(name, v)
		end
	end
	for _, k in ipairs(sorted_keys(floats)) do
		local name = N.of(N.FLOATS, k) or EXTRA_FLOATS[k]
		if name ~= nil then
			local v = floats[k]
			row(name, (k == 152 or k == 29 or k == 62 or k == 149 or k == 150 or k == 144 or k == 63) and string.format("%.4g (%+.1f%%)", v, (v - 1) * 100) or string.format("%.4g", v))
		end
	end
	if #(a.spells or {}) > 0 then
		head("Spells")
		for _, sid in ipairs(a.spells) do
			local sp = type(sid) == "number" and sid > 0 and sid < 0x80000000 and magic.spell(sid) or nil
			if sp ~= nil then
				row(sp.name or ("spell " .. sid), sp.description or "")
			end
		end
	end
	if #(r.lines or {}) > 0 then
		head("Requirements")
		for _, l in ipairs(r.lines) do
			row(l[1], string.format("needs %s, you %s%s", l[2], l[3], l[5] ~= "" and (": " .. l[5]) or ""), l[4] and GOODC or BADC)
		end
	end
	head("Every other number the game sent")
	for _, k in ipairs(sorted_keys(ints)) do
		if N.of(N.INTS, k) == nil and EXTRA_INTS[k] == nil then
			row("Whole " .. tostring(k), ints[k])
		end
	end
	for _, k in ipairs(sorted_keys(floats)) do
		if N.of(N.FLOATS, k) == nil and EXTRA_FLOATS[k] == nil then
			row("Decimal " .. tostring(k), string.format("%.6g", floats[k]))
		end
	end
	for _, k in ipairs(sorted_keys(a.strings)) do
		if k ~= 16 and k ~= 15 then
			row("Text " .. tostring(k), a.strings[k])
		end
	end
	for _, k in ipairs(sorted_keys(a.bools)) do
		row("Yes/no " .. tostring(k), a.bools[k])
	end
	return rows
end

-- One item looked at on its own: the selected one in the game. Inside a task.
function S.examine_selected()
	local o = game.selection()
	if o == nil then
		S.status = "Select an item in the game first."
		S.changed = true
		return
	end
	local GB = require("gear")
	GB.read_char()
	local ok, a = pawait(act.appraise(o.id))
	if not ok or type(a) ~= "table" then
		S.status = "Couldn't examine " .. tostring(o.name) .. ": " .. tostring(a)
		S.changed = true
		return
	end
	local names = {}
	for _, sid in ipairs(a.spells or {}) do
		local sp = type(sid) == "number" and sid > 0 and sid < 0x80000000 and magic.spell(sid) or nil
		if sp ~= nil and sp.name ~= nil then
			names[#names + 1] = sp.name
		end
	end
	local it = { name = o.name or "?", class = o.class, class_id = o.class_id, ints = C.slots(o, a.ints), floats = a.floats or {}, spells = names }
	local tok, said = T.ask("bb_loot", { what = "test", id = o.id })
	local loot = string.gsub(tok and tostring(said) or "?", "^.-: ", "")
	local lines = GB.check(a, it.name)
	local wishes = GB.matches(it)
	local blocked = {}
	for _, l in ipairs(lines) do
		if not l[4] then
			blocked[#blocked + 1] = l[1] .. " " .. l[2]
		end
	end
	S.detail = S.describe({ name = it.name, a = a, said = loot, loot = (tok and not string.find(loot, "^left")) and loot or "no",
		wishes = table.concat(wishes, "; "), usable = #blocked == 0 and "Yes" or ("No: " .. table.concat(blocked, ", ")), lines = lines })
	S.status = "Examined " .. it.name .. "."
	S.changed = true
end

-- The report as text, for a file.
function S.text()
	local out = { "Item Scan of " .. tostring(S.where) .. ", " .. os.date("%Y-%m-%d %H:%M"), "" }
	for _, r in ipairs(S.rows) do
		out[#out + 1] = string.format("%s%s%s\n   Cantrips: %s\n   Stats: %s\n   Loot profile: %s\n   Building towards: %s\n   Legendary cantrips: %s\n   You wear in that slot now: %s\n   You can use it: %s",
			r.keep and "* " or "  ", r.name, r.place and (" (" .. r.place .. ")") or "", r.cants or "-", r.stats or "-", r.loot, r.wishes ~= "" and r.wishes or "-",
			r.legs or "-", r.slot or "-", r.usable)
	end
	return table.concat(out, "\n")
end

-- The window -----------------------------------------------------------------------------------------

local win = nil
local GOOD, DIM = "#7CD992", "#A8A29A"
local function rows()
	local out = {}
	for i, r in ipairs(S.rows) do
		out[i] = { { text = r.name, color = r.keep and GOOD or nil, icon = r.icon }, r.place or "", r.cants or "", r.stats or "", r.loot, r.wishes, r.legs or "", r.slot or "", r.usable }
	end
	return out
end
function S.open()
	if win ~= nil then
		win:show()
		return
	end
	win = C.ui_window{ id = "scan", title = "Item Scan: your gear, trade bots, chests, vendors", width = 190, height = 54, resizable = true,
		ui.label{ text = "Scan My Gear: everything you wear and carry. Scan: a trade bot's items (open a trade), a chest or a vendor. Click an item to see all about it below; Save Report writes the list to a file.", color = DIM },
		ui.row{ ui.button{ id = "sc_mine", text = "Scan My Gear" }, ui.button{ id = "sc_go", text = "Scan" }, ui.button{ id = "sc_exam", text = "Examine Selected" }, ui.button{ id = "sc_select", text = "Select in Game" },
			ui.button{ id = "sc_save", text = "Save Report" }, ui.button{ id = "sc_close", text = "Close" }, ui.label{ id = "sc_status", text = S.status, grow = 1 } },
		ui.list{ id = "sc_list", columns = { { title = "Item", grow = 3 }, { title = "Where", grow = 1 }, { title = "Cantrips", grow = 5 }, { title = "Stats", grow = 4 },
			{ title = "Your loot profile", grow = 2 }, { title = "Meets (Gear Builder)", grow = 3 }, { title = "Legendary cantrips", grow = 4 }, { title = "You wear in that slot now", grow = 3 }, { title = "You can use it", grow = 2 } }, rows = rows(), height = 16 },
		ui.list{ id = "sc_detail", columns = { { title = "Examine", width = 34 }, { title = "", grow = 1 } }, rows = S.detail or {}, height = 22 },
	}
	win:show()
end

function S.clicked(e)
	if e.window ~= "scan" then
		return false
	end
	if e.id == "sc_go" then
		C.spawn("scan", S.scan)
	elseif e.id == "sc_mine" then
		C.spawn("scan", S.scan, true)
	elseif e.id == "sc_exam" then
		C.spawn("scan", S.examine_selected)
	elseif e.id == "sc_select" then
		local r = S.rows[S.picked or 0]
		if r == nil then
			C.say("Item Scan: click an item in the list first.")
		else
			pcall(act.select, r.id)
		end
	elseif e.id == "sc_save" then
		if #S.rows == 0 then
			C.say("Item Scan: scan something first.")
		else
			local name = "item-scan-" .. os.date("%Y%m%d-%H%M") .. ".txt"
			local ok, err = pcall(files.save_data, name, S.text())
			C.say(ok and "Item Scan: saved %s in Big Brother's data folder." or "Item Scan: could not save %s (%s).", name, tostring(err))
		end
	elseif e.id == "sc_close" then
		win:close()
		win = nil
	end
	return true
end
function S.selected(e)
	if e.window ~= "scan" then
		return false
	end
	if e.id == "sc_list" then
		S.picked = e.rows and e.rows[1]
		local r = S.rows[S.picked or 0]
		if r ~= nil then
			S.detail = S.describe(r)
			S.changed = true
		end
	end
	return true
end
function S.closed(e)
	if e.window == "scan" then
		win = nil
	end
end
function S.tick()
	if win ~= nil and S.changed then
		S.changed = false
		win:get("sc_status").text = S.status
		-- (The list set again only when it changed: setting it drops the row picked.)
		if S.listed ~= S.rows or S.listed_n ~= #S.rows then
			S.listed, S.listed_n = S.rows, #S.rows
			win:get("sc_list").rows = rows()
		end
		win:get("sc_detail").rows = S.detail or {}
	end
end

return S
