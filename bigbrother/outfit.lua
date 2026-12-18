-- Outfit Suggestions: every piece of gear Big Brother has read (what you wear, your packs, each mule's packs read
-- while logged in on it, and what a trade or a chest showed Item Scan), put together into the outfit with the most
-- of the Legendary cantrips your build wants, and the pieces worth tinkering far (Conquest allows 20 tinkers).
-- Kept in store.world, so a mule's packs read on the mule show when you're back on your main.

local C = require("core")
local O = { status = "Press Read My Gear and Packs (on each mule too), or scan a trade, then Suggest.", rows = {}, tinks = {},
	changed = true, running = false }

-- The wield and activation numbers kept with each item, so it is checked against whoever asks (G.check reads them).
local REQ = { 158, 159, 160, 270, 271, 272, 273, 274, 275, 109, 110, 188, 115, 176, 257, 258, 259, 260 }
-- Equip slots (EquipMask): one weapon at a time, so every weapon bit counts as one.
local WEAPON_BITS = 0x100000 + 0x400000 + 0x1000000 + 0x2000000
local EITHER = { 0x30000, 0xC0000 } -- a bracelet or a ring goes on either side
local SLOT = {
	{ 0x1, "Head" }, { 0x2, "Shirt (chest)" }, { 0x4, "Shirt (abdomen)" }, { 0x8, "Shirt (upper arms)" }, { 0x10, "Shirt (lower arms)" },
	{ 0x20, "Hands" }, { 0x40, "Pants (upper legs)" }, { 0x80, "Pants (lower legs)" }, { 0x100, "Feet" }, { 0x200, "Chest" },
	{ 0x400, "Abdomen" }, { 0x800, "Upper arms" }, { 0x1000, "Lower arms" }, { 0x2000, "Upper legs" }, { 0x4000, "Lower legs" },
	{ 0x8000, "Neck" }, { 0x10000, "Left wrist" }, { 0x20000, "Right wrist" }, { 0x40000, "Left ring" }, { 0x80000, "Right ring" },
	{ 0x100000, "Weapon" }, { 0x200000, "Shield" }, { 0x4000000, "Trinket" }, { 0x8000000, "Cloak" },
	{ 0x10000000, "Sigil" }, { 0x20000000, "Sigil" }, { 0x40000000, "Sigil" },
}
local GEAR = { Armor = true, Clothing = true, Jewelry = true, MeleeWeapon = true, MissileWeapon = true, WandStaffOrb = true }
local ROLE_KIND = { magic = "caster", melee = "melee", missile = "missile" }
O.AIM = 14

local function book()
	local ok, s = pcall(function() return store.world.bigbrother_outfit end)
	if not ok then
		return nil
	end
	if type(s) ~= "table" then
		s = { from = {}, aim = O.AIM }
		store.world.bigbrother_outfit = s
	end
	s.from = s.from or {}
	return s
end
local function keep()
	pcall(function() store.world.bigbrother_outfit = book() end)
end
function O.aim()
	local s = book()
	return math.max(1, math.min(20, tonumber(s and s.aim) or O.AIM))
end
function O.set_aim(n)
	local s = book()
	if s ~= nil then
		s.aim = math.max(1, math.min(20, math.floor(tonumber(n) or O.AIM)))
		keep()
		O.changed = true
	end
end

-- One slot mask as it is used: the weapon bits as one.
function O.mask(m)
	m = tonumber(m) or 0
	if bit32.band(m, WEAPON_BITS) ~= 0 then
		m = bit32.bor(bit32.band(m, bit32.bnot(WEAPON_BITS)), 0x100000)
	end
	return bit32.band(m, bit32.bnot(0x800000)) -- not ammunition
end
function O.slot_words(m)
	local out, seen = {}, {}
	for _, s in ipairs(SLOT) do
		if bit32.band(m, s[1]) ~= 0 and not seen[s[2]] then
			seen[s[2]] = true
			out[#out + 1] = s[2]
		end
	end
	return #out > 0 and table.concat(out, ", ") or "?"
end

-- An item (name, class, ints, floats, spell names) as kept: nil when it isn't gear or has no Legendary cantrip.
function O.entry(it, worn)
	if not GEAR[it.class or ""] then
		return nil
	end
	local legs = {}
	for _, sp in ipairs(it.spells or {}) do
		local rest = string.match(sp, "^Legendary (.+)$")
		if rest ~= nil then
			legs[#legs + 1] = rest
		end
	end
	local mask = O.mask((it.ints or {})[9])
	if #legs == 0 or mask == 0 then
		return nil
	end
	local f = require("tinker").facts(it)
	local req = {}
	for _, k in ipairs(REQ) do
		local v = tonumber((it.ints or {})[k])
		if v ~= nil and v ~= 0 then
			req[tostring(k)] = v
		end
	end
	return { name = it.name or "?", class = it.class, mask = mask, legs = legs, kind = f.kind, done = f.done, work = f.work,
		imbued = f.imbued, element = f.element, od = f.od, req = req, worn = worn and true or nil }
end

-- What one source holds, kept (replacing what it held before).
function O.put(from, list, how)
	local s = book()
	if s == nil then
		return
	end
	s.from[from] = { at = os.time(), how = how, list = list }
	keep()
	O.changed = true
end
function O.sources()
	local s = book()
	local out = {}
	for name, v in pairs(s and s.from or {}) do
		out[#out + 1] = { name = name, n = #(v.list or {}), at = v.at, how = v.how }
	end
	C.sort(out, function(a, b) return a.name < b.name end)
	return out
end
function O.forget(from)
	local s = book()
	if s ~= nil and s.from[from] ~= nil then
		s.from[from] = nil
		keep()
		O.changed = true
		return true
	end
	return false
end

-- The appraised item, as Item Scan and the gear readers build it.
local function appraised(o)
	local ok, a = pawait(act.appraise(o.id))
	if not ok or type(a) ~= "table" then
		return nil
	end
	local names = {}
	for _, sid in ipairs(a.spells or {}) do
		local sp = type(sid) == "number" and sid > 0 and sid < 0x80000000 and magic.spell(sid) or nil
		if sp ~= nil and sp.name ~= nil then
			names[#names + 1] = sp.name
		end
	end
	return { name = o.name or "?", class = o.class, class_id = o.class_id, ints = C.slots(o, a.ints), floats = a.floats or {}, spells = names }
end

-- Everything this character wears and carries, kept under its name; inside a task.
function O.read_mine()
	if O.running then
		return
	end
	O.running = true
	local me, who = game.player.id, game.player.name or "?"
	local gear = {}
	for _, it in ipairs(game.inventory.items()) do
		if GEAR[it.class or ""] then
			gear[#gear + 1] = it
		end
	end
	local list = {}
	for i, it in ipairs(gear) do
		if C.cancelled then
			break
		end
		O.status = string.format("Reading %s's gear: %d of %d...", who, i, #gear)
		O.changed = true
		local item = appraised(it)
		local e = item and O.entry(item, it.wielder ~= nil and it.wielder == me)
		if e ~= nil then
			list[#list + 1] = e
		end
		task.sleep(150)
	end
	O.put(who, list, "worn and packs")
	O.status = string.format("%s: %d pieces with Legendary cantrips kept (of %d pieces of gear).", who, #list, #gear)
	O.running = false
	O.changed = true
	C.say("Outfit: %s", O.status)
end

-- Item Scan's items, kept under where they came from (a mule's name, in a trade with it).
function O.from_scan(where, items)
	local from = string.match(where or "", "^the trade with (.+)$") or where or "Item Scan"
	local list = {}
	for _, it in ipairs(items) do
		local e = O.entry(it)
		if e ~= nil then
			list[#list + 1] = e
		end
	end
	if #list > 0 then
		O.put(from, list, "Item Scan")
	end
	return #list
end

-- The suggestion ---------------------------------------------------------------------------------------

-- The catalog name of a Legendary (the words after "Legendary "), or nil.
local function catalog_name(rest, cat)
	for _, e in ipairs(cat) do
		if string.find("Legendary " .. rest, "^Legendary " .. e[2]) ~= nil then
			return e[1]
		end
	end
	return rest
end

-- How far a piece can be tinkered at your skill: its tinkers done plus those worth trying; nil when not planned.
function O.reach(e, you)
	if e.kind ~= "armor" and e.kind ~= "melee" and e.kind ~= "missile" and e.kind ~= "caster" then
		return nil
	end
	local TK = require("tinker")
	local ok, steps = pcall(TK.plan, { name = e.name, kind = e.kind, work = e.work, done = e.done or 0, imbued = e.imbued, element = e.element, od = e.od },
		you, nil, nil, TK.bag_w, TK.stop)
	if not ok or type(steps) ~= "table" then
		return nil
	end
	return (e.done or 0) + TK.worth_steps(steps)
end

-- Every kept piece with what it gives you: { e, from, wanted (catalog names, no repeats), reach, ok, why }.
function O.pool()
	local G = require("gear")
	if G.char == nil then
		G.read_char()
	end
	local want, cat = G.wants(), G.catalog_all()
	local okyou, you = pcall(function() return require("tinker").you() end)
	you = okyou and you or {}
	local role = G.char and G.char.fight and ROLE_KIND[G.char.fight.role] or nil
	local me = game.player.name
	local out = {}
	local s = book()
	-- (G.check notes the last item checked, for Skill Goals: put back after.)
	local last_needs, last_lore = G.last_needs, G.last_lore
	for from, v in pairs(s and s.from or {}) do
		for _, e in ipairs(v.list or {}) do
			C.breathe(1)
			local wanted, seen = {}, {}
			for _, l in ipairs(e.legs or {}) do
				local n = catalog_name(l, cat)
				if want[n] and not seen[n] then
					seen[n] = true
					wanted[#wanted + 1] = n
				end
			end
			local ints = {}
			for k, val in pairs(e.req or {}) do
				ints[tonumber(k)] = val
			end
			local blocked = {}
			local okc, lines = pcall(G.check, { ints = ints }, e.name)
			for _, l in ipairs(okc and lines or {}) do
				if not l[4] then
					blocked[#blocked + 1] = l[1] .. " " .. l[2]
				end
			end
			local weapon = bit32.band(e.mask, 0x100000) ~= 0
			local wrong = weapon and role ~= nil and e.kind ~= role
			out[#out + 1] = { e = e, from = (from == me and e.worn) and "worn" or from, wanted = wanted, reach = O.reach(e, you),
				ok = #blocked == 0 and not wrong, why = wrong and ("not your kind of weapon (" .. tostring(e.kind) .. ")") or table.concat(blocked, ", "),
				mine = from == me }
		end
	end
	G.last_needs, G.last_lore = last_needs, last_lore
	return out
end

-- The outfit: pieces chosen slot by slot for the most wanted cantrips not yet covered, the further a piece can be
-- tinkered breaking ties. Answers rows { slot, p (pool entry), new (cantrips it adds) } and the wanted ones uncovered.
function O.suggest(pool)
	local G = require("gear")
	local aim = O.aim()
	local taken, covered, rows, used = 0, {}, {}, {}
	local function fits(m)
		for _, pair in ipairs(EITHER) do
			if bit32.band(m, pair) == pair then
				local free = bit32.band(pair, bit32.bnot(taken))
				if free == 0 then
					return nil
				end
				-- Left side first.
				local one = bit32.band(free, -free)
				m = bit32.bor(bit32.band(m, bit32.bnot(pair)), one)
			end
		end
		return bit32.band(m, taken) == 0 and m or nil
	end
	while true do
		local best, best_m, best_new, best_score = nil, nil, nil, -1
		for i, p in ipairs(pool) do
			if p.ok and not used[i] then
				local m = fits(p.e.mask)
				if m ~= nil then
					local new = {}
					for _, w in ipairs(p.wanted) do
						if not covered[w] then
							new[#new + 1] = w
						end
					end
					if #new > 0 then
						local score = #new * 1000 + ((p.reach or 0) >= aim and 300 or 0) + (p.reach or 0) * 10
							+ (p.from == "worn" and 5 or 0) + (p.mine and 2 or 0)
						if score > best_score then
							best, best_m, best_new, best_score = i, m, new, score
						end
					end
				end
			end
			C.breathe(1)
		end
		if best == nil then
			break
		end
		used[best] = true
		taken = bit32.bor(taken, best_m)
		for _, w in ipairs(best_new) do
			covered[w] = true
		end
		rows[#rows + 1] = { slot = best_m, p = pool[best], new = best_new }
	end
	C.sort(rows, function(a, b) return a.slot < b.slot end)
	local missing = {}
	for name, on in pairs(G.wants()) do
		if on and not covered[name] then
			missing[#missing + 1] = name
		end
	end
	table.sort(missing)
	return rows, missing
end

-- The pieces with 2 or more wanted cantrips, best to tinker first.
function O.candidates(pool)
	local aim, out = O.aim(), {}
	for _, p in ipairs(pool) do
		if #p.wanted >= 2 then
			out[#out + 1] = p
		end
	end
	C.sort(out, function(a, b)
		local ga, gb = (a.reach or 0) >= aim, (b.reach or 0) >= aim
		if ga ~= gb then
			return ga
		end
		if #a.wanted ~= #b.wanted then
			return #a.wanted > #b.wanted
		end
		return (a.reach or 0) > (b.reach or 0)
	end)
	return out
end

local function tink_words(p)
	local e = p.e
	if p.reach == nil then
		return "-" .. ((e.kind == "jewelry" or e.kind == "clothing" or e.kind == nil) and " (not tinkered)" or "")
	end
	local w = e.work and string.format(", work %.0f", e.work) or ""
	local od = e.od and string.format(", OD%d", e.od) or ""
	return string.format("%d of 20 done; worth to %d%s%s", e.done or 0, p.reach, w, od)
end
local function verdict(p, aim)
	if not p.ok then
		return "Can't use: " .. p.why
	end
	if #p.wanted < 2 then
		return "Only " .. #p.wanted .. " wanted cantrip"
	end
	if p.reach == nil then
		return "Keep it as it is"
	end
	if p.reach >= aim then
		return "Tinker it: good to " .. p.reach
	end
	return string.format("Tinkers stop paying at %d (aim %d)", p.reach, aim)
end

-- Worked out anew into the two lists; inside a task.
function O.work()
	O.status = "Working out the outfit..."
	O.changed = true
	local G = require("gear")
	G.read_char()
	local pool = O.pool()
	if #pool == 0 then
		O.rows, O.tinks = {}, {}
		O.status = "Nothing read yet: press Read My Gear and Packs here and on each mule, or Item Scan a trade with a mule."
		O.changed = true
		return
	end
	local aim = O.aim()
	local rows, missing = O.suggest(pool)
	O.rows = {}
	for _, r in ipairs(rows) do
		local p = r.p
		O.rows[#O.rows + 1] = { O.slot_words(r.slot), { text = p.e.name, color = p.from == "worn" and nil or "#8FD18F" }, p.from,
			table.concat(r.new, ", ") .. (#p.wanted > #r.new and string.format(" (+%d you'd have twice)", #p.wanted - #r.new) or ""),
			tink_words(p), verdict(p, aim) }
	end
	O.tinks = {}
	for _, p in ipairs(O.candidates(pool)) do
		O.tinks[#O.tinks + 1] = { { text = p.e.name, color = (p.ok and (p.reach or 0) >= aim) and "#8FD18F" or nil }, p.from,
			O.slot_words(p.e.mask), table.concat(p.wanted, ", "), tink_words(p), verdict(p, aim) }
	end
	local swaps = 0
	for _, r in ipairs(rows) do
		swaps = swaps + (r.p.from ~= "worn" and 1 or 0)
	end
	O.status = string.format("%d pieces from %d read; %d not worn now (green). Still missing: %s.", #rows, #pool, swaps,
		#missing == 0 and "nothing" or table.concat(missing, ", "))
	O.missing = missing
	O.changed = true
end

-- The window ------------------------------------------------------------------------------------------------
local win = nil
local DIM = "#A8A29A"
local function src_rows()
	local out = {}
	for _, s in ipairs(O.sources()) do
		out[#out + 1] = { s.name, tostring(s.n), s.how or "", s.at and os.date("%b %d %H:%M", s.at) or "" }
	end
	O.src_names = {}
	for i, s in ipairs(O.sources()) do
		O.src_names[i] = s.name
	end
	return out
end
function O.open()
	if win ~= nil then
		win:show()
		return
	end
	win = ui.window{ id = "outfit", title = "Outfit Suggestions", width = 160, height = 70, resizable = true,
		ui.label{ text = "Your gear, your packs and your mules' put together for the most Legendary cantrips your build wants (the Gear Builder's list). Green: not worn now.", color = DIM },
		ui.row{ ui.button{ id = "of_read", text = "Read My Gear and Packs" }, ui.button{ id = "of_go", text = "Suggest" },
			ui.number{ id = "of_aim", text = "Tinker aim", value = O.aim(), min = 1, max = 20, step = 1 },
			ui.button{ id = "of_close", text = "Close" }, ui.label{ id = "of_status", text = O.status, grow = 1 } },
		ui.label{ text = "The outfit", color = "#8FC7F0" },
		ui.list{ id = "of_rows", columns = { { title = "Slot", grow = 2 }, { title = "Piece", grow = 3 }, { title = "From", grow = 1 },
			{ title = "Wanted cantrips it adds", grow = 4 }, { title = "Tinkers", grow = 3 }, { title = "Advice", grow = 3 } }, rows = O.rows, height = 14 },
		ui.label{ text = "Tinkering candidates: every piece with 2 or more wanted cantrips, those that tinker to your aim first", color = "#8FC7F0" },
		ui.list{ id = "of_tinks", columns = { { title = "Piece", grow = 3 }, { title = "From", grow = 1 }, { title = "Slot", grow = 2 },
			{ title = "Wanted cantrips", grow = 4 }, { title = "Tinkers", grow = 3 }, { title = "Advice", grow = 3 } }, rows = O.tinks, height = 10 },
		ui.label{ text = "Read from (log in on a mule and press Read My Gear and Packs there; or Item Scan a trade with it)", color = "#8FC7F0" },
		ui.row{ ui.list{ id = "of_src", columns = { { title = "Character or place", grow = 3 }, { title = "Pieces", grow = 1 }, { title = "How", grow = 2 },
			{ title = "When", grow = 2 } }, rows = src_rows(), height = 5, grow = 1 }, ui.button{ id = "of_forget", text = "Forget It" } },
		ui.label{ text = "Tinkers: worth to N is how far tinkering keeps above the Tinkering Guide's stop chance at your skill (Conquest allows 20). Each slot gets the piece adding the most wanted cantrips you don't have yet.", color = DIM },
	}
	win:show()
	O.changed = true
end
function O.clicked(e)
	if e.window ~= "outfit" then
		return false
	end
	if e.id == "of_read" then
		C.spawn("outfit", O.read_mine)
	elseif e.id == "of_go" then
		C.spawn("outfit", O.work)
	elseif e.id == "of_forget" then
		local name = O.src_names and O.src_names[O.src_picked or 0]
		if name == nil then
			C.say("Outfit: click a row in Read From first.")
		elseif O.forget(name) then
			C.say("Outfit: forgot what %s held.", name)
		end
		O.src_picked = nil
	elseif e.id == "of_close" then
		win:close()
		win = nil
	end
	return true
end
function O.selected(e)
	if e.window ~= "outfit" then
		return false
	end
	if e.id == "of_src" then
		O.src_picked = e.rows and e.rows[1]
	end
	return true
end
function O.change(e)
	if e.window ~= "outfit" then
		return false
	end
	if e.id == "of_aim" then
		O.set_aim(e.value)
	end
	return true
end
function O.closed(e)
	if e.window == "outfit" then
		win = nil
	end
end
function O.tick()
	if win ~= nil and O.changed then
		O.changed = false
		win:get("of_status").text = O.status
		win:get("of_rows").rows = O.rows
		win:get("of_tinks").rows = O.tinks
		win:get("of_src").rows = src_rows()
	end
end

return O
