-- Loot Sifter: every piece of gear Big Brother has read (what you wear, your packs, each mule's, a trade's) in
-- one list to sift through: words to find, only what your loot profile keeps, where it is, what kind; sorted
-- as you like; click one for all of it. The Gear Builder's Suggest My Outfit builds from this same list.

local C = require("core")
local O = require("outfit")
local F = { q = "", only_loot = false, from = "Everywhere", kind = "Any kind", sort = "Most wanted cantrips", pool = nil, shown = {},
	detail = {}, changed = true, status = "Press Scan My Gear (and once on each mule). Everything read is listed; sift it with the boxes above." }
F.KINDS = { "Any kind", "Armor", "Clothing", "Jewelry", "Weapons" }
F.SORTS = { "Most wanted cantrips", "Most cantrips", "Most Legendaries", "Slot", "Name", "Where", "Tinkers left", "Tinkers done", "Armor level",
	"Ratings", "Lowest needs", "Value", "Loot profile keeps first", "Can use first" }
local KIND_OF = { Armor = "Armor", Clothing = "Clothing", Jewelry = "Jewelry", MeleeWeapon = "Weapons", MissileWeapon = "Weapons", WandStaffOrb = "Weapons" }
local GOOD, BAD, HEAD, DIM = "#7CD992", "#F0736A", "#8FC7F0", "#A8A29A"

-- How much of what the Gear Builder wants a piece has: each wanted cantrip's tier added up.
local function wanted_sum(p)
	local n = 0
	for _, t in pairs(p.wanted) do
		n = n + t
	end
	return n
end
local function wanted_words(p)
	local l = {}
	for n, t in pairs(p.wanted) do
		l[#l + 1] = { t = t, n = n }
	end
	return #l > 0 and O.cant_words(l) or "-"
end
local function value_words(v)
	v = tonumber(v)
	if v == nil then
		return "-"
	end
	return v >= 1000000 and string.format("%.1fM", v / 1000000) or v >= 1000 and string.format("%.0fK", v / 1000) or tostring(v)
end
local function loot_words(e)
	local k = O.kept(e)
	if k == nil then
		return "not known (scan again)"
	end
	return k and ("keeps: " .. e.loot) or "leaves it"
end

-- What each sort orders by: a number (most first) or words (A to Z).
local function count_tier(p, t)
	local n = 0
	for _, c in ipairs(p.e.cants or {}) do
		n = n + ((t == nil or c.t == t) and 1 or 0)
	end
	return n
end
F.KEYS = {
	["Most wanted cantrips"] = function(p) return wanted_sum(p) * 100 + count_tier(p) end,
	["Most cantrips"] = function(p) local n = 0; for _, c in ipairs(p.e.cants or {}) do n = n + c.t end; return count_tier(p) * 100 + n end,
	["Most Legendaries"] = function(p) return count_tier(p, 4) * 100 + count_tier(p) end,
	["Slot"] = function(p) return string.format("%010d", p.e.mask or 0) end,
	["Name"] = function(p) return string.lower(p.e.name) end,
	["Where"] = function(p) return string.lower(p.from) end,
	["Tinkers left"] = function(p) return p.reach and (p.reach - (p.e.done or 0)) or -1 end,
	["Tinkers done"] = function(p) return p.e.done or 0 end,
	["Armor level"] = function(p) return (p.e.st or {}).al or 0 end,
	["Ratings"] = function(p) local st, n = p.e.st or {}, 0; for _, k in ipairs({ "d", "dr", "c", "cr", "cd", "cdr", "heal", "hp" }) do n = n + (st[k] or 0) end; return n end,
	["Lowest needs"] = function(p) local st = p.e.st or {}; return -math.max(st.lore or 0, st.wield or 0) end,
	["Value"] = function(p) return (p.e.st or {}).value or 0 end,
	["Loot profile keeps first"] = function(p) local k = O.kept(p.e); return (k == true and 2 or k == nil and 1 or 0) * 1000 + wanted_sum(p) end,
	["Can use first"] = function(p) return (p.ok and 1000 or 0) + wanted_sum(p) end,
}

-- Everything read, worked out once (each piece's wanted cantrips, whether you can use it, its tinkers); in a task.
function F.rebuild()
	F.status = "Sorting through everything read..."
	F.changed = true
	local ok, pool = pcall(O.pool)
	F.pool = ok and pool or {}
	F.refresh_from()
	for _, p in ipairs(F.pool) do
		local e = p.e
		-- Every word a search can find, in lower case.
		p.text = string.lower(table.concat({ e.name, p.from, O.slot_words(e.mask), O.cant_words(e.cants), table.concat(e.spells or {}, " "),
			O.brief(e.st), e.loot or "", e.class or "" }, " "))
		C.breathe(1)
	end
	F.sift()
end

-- The list shown: the read pieces through the boxes' filters, in the chosen order.
function F.sift()
	local words = {}
	for w in string.gmatch(string.lower(F.q or ""), "%S+") do
		words[#words + 1] = w
	end
	local out, unknown = {}, 0
	for _, p in ipairs(F.pool or {}) do
		C.breathe(1)
		local okp = true
		if F.only_loot then
			local k = O.kept(p.e)
			if k == nil then
				unknown = unknown + 1
			end
			okp = k == true
		end
		if okp and F.from ~= "Everywhere" then
			okp = (F.from == "Worn" and p.from == "worn") or (p.from ~= "worn" and p.from == F.from) or (F.from == game.player.name and p.mine)
		end
		if okp and F.kind ~= "Any kind" then
			okp = KIND_OF[p.e.class or ""] == F.kind
		end
		if okp then
			for _, w in ipairs(words) do
				if not string.find(p.text or "", w, 1, true) then
					okp = false
					break
				end
			end
		end
		if okp then
			out[#out + 1] = p
		end
	end
	local key = F.KEYS[F.sort] or F.KEYS[F.SORTS[1]]
	for _, p in ipairs(out) do
		p.sk = key(p)
	end
	local rev = F.reverse == true
	C.sort(out, function(a, b)
		if a.sk ~= b.sk then
			-- Numbers: most first; words: A to Z. Reverse turns either round.
			local first = type(a.sk) == "number" and a.sk > b.sk or type(a.sk) ~= "number" and tostring(a.sk) < tostring(b.sk)
			return first ~= rev
		end
		return a.e.name < b.e.name
	end)
	F.shown = out
	F.picked = nil
	F.detail = {}
	F.built = F.rows()
	local total = #(F.pool or {})
	F.status = string.format("Showing %d of %d pieces read.%s", #out, total,
		(F.only_loot and unknown > 0) and string.format(" %d read before the loot profile was asked: Scan My Gear again for them.", unknown) or "")
	F.changed = true
	F.tick()
end

function F.rows()
	local out = {}
	for i, p in ipairs(F.shown) do
		C.breathe(2)
		local e, k = p.e, O.kept(p.e)
		out[i] = { { text = e.name, color = k and GOOD or nil }, p.from, O.slot_words(e.mask), O.cant_words(e.cants), O.brief(e.st),
			k == nil and "?" or (k and "keeps" or "leaves"), p.ok and "Yes" or ("No: " .. p.why), O.tink_words(p), value_words((e.st or {}).value) }
	end
	return out
end

-- All of one piece, from what was read.
function F.describe(p)
	local e, rows = p.e, {}
	local function head(t)
		rows[#rows + 1] = { { text = t, color = HEAD }, "" }
	end
	local function row(k, v, color)
		rows[#rows + 1] = { k, color and { text = tostring(v), color = color } or tostring(v) }
	end
	head(e.name)
	row("Where", p.from == "worn" and "worn now" or (p.mine and "your packs" or p.from))
	row("Slot", O.slot_words(e.mask))
	row("Cantrips", O.cant_words(e.cants))
	row("The Gear Builder wants", wanted_words(p))
	row("Other spells", #(e.spells or {}) > 0 and table.concat(e.spells, ", ") or "-")
	row("Stats", O.brief(e.st))
	row("Value", value_words((e.st or {}).value))
	row("Your loot profile", loot_words(e), O.kept(e) and GOOD or nil)
	row("You can use it", p.ok and "Yes" or ("No: " .. p.why), p.ok and GOOD or BAD)
	row("Tinkers", O.tink_words(p))
	local G = require("gear")
	local ints = {}
	for k, v in pairs(e.req or {}) do
		ints[tonumber(k)] = v
	end
	local last_needs, last_lore = G.last_needs, G.last_lore
	local okc, lines = pcall(G.check, { ints = ints }, e.name)
	G.last_needs, G.last_lore = last_needs, last_lore
	if okc and #lines > 0 then
		head("Requirements")
		for _, l in ipairs(lines) do
			row(l[1], string.format("needs %s, you %s%s", l[2], l[3], (l[5] or "") ~= "" and (": " .. l[5]) or ""), l[4] and GOOD or BAD)
		end
	end
	return rows
end

-- The shown list as text, for a file.
function F.text()
	local out = { "Loot Sifter, " .. os.date("%Y-%m-%d %H:%M") .. string.format(" (%d pieces; search \"%s\"%s, %s, %s)", #F.shown, F.q or "",
		F.only_loot and ", only what my loot profile keeps" or "", F.from, F.kind), "" }
	for _, p in ipairs(F.shown) do
		local e = p.e
		out[#out + 1] = string.format("%s (%s, %s)\n   Cantrips: %s\n   Other spells: %s\n   Stats: %s\n   Value: %s\n   Loot profile: %s\n   Can use: %s\n   Tinkers: %s",
			e.name, p.from, O.slot_words(e.mask), O.cant_words(e.cants), #(e.spells or {}) > 0 and table.concat(e.spells, ", ") or "-", O.brief(e.st),
			value_words((e.st or {}).value), loot_words(e), p.ok and "Yes" or ("No: " .. p.why), O.tink_words(p))
	end
	return table.concat(out, "\n")
end

-- The window ------------------------------------------------------------------------------------------------
local win = nil
F.tick = function() end
-- (The places come from the saved list, read in a task: the window opens without it.)
local function from_options()
	local out = { "Everywhere", "Worn" }
	if O.data ~= nil then
		for _, s in ipairs(O.sources()) do
			out[#out + 1] = s.name
		end
	end
	return out
end
function F.open()
	if win ~= nil then
		win:show()
		return
	end
	win = C.ui_window{ id = "sifter", title = "Loot Sifter", width = 190, height = 76, resizable = true,
		ui.label{ text = "Every piece read: what you wear, your packs, each mule's (log in on it and Scan My Gear once) and a trade's (Item Scan). Sift it below; click one for all of it. Suggest Outfit builds from this list.", color = DIM },
		ui.row{ ui.button{ id = "sf_scan", text = "Scan My Gear" }, ui.button{ id = "sf_suggest", text = "Suggest Outfit" }, ui.button{ id = "sf_select", text = "Select in Game" },
			ui.button{ id = "sf_save", text = "Save Report" }, ui.button{ id = "sf_forget", text = "Forget This Place" }, ui.button{ id = "sf_close", text = "Close" },
			ui.label{ id = "sf_status", text = F.status, grow = 1 } },
		ui.row{ ui.input{ id = "sf_q", text = "Find", value = F.q, placeholder = "words: Legendary Void, D2, Soldier, ring, Mule Mo...", grow = 3 },
			ui.toggle{ id = "sf_loot", text = "Only what my loot profile keeps", value = F.only_loot },
			ui.choice{ id = "sf_from", text = "Where", options = from_options(), value = F.from },
			ui.choice{ id = "sf_kind", text = "Kind", options = F.KINDS, value = F.kind },
			ui.choice{ id = "sf_sort", text = "Sort", options = F.SORTS, value = F.sort }, ui.toggle{ id = "sf_rev", text = "Reverse", value = F.reverse == true },
			ui.button{ id = "sf_clear", text = "Clear" } },
		ui.list{ id = "sf_list", columns = { { title = "Piece", grow = 3 }, { title = "Where", grow = 1 }, { title = "Slot", grow = 2 }, { title = "Cantrips", grow = 5 },
			{ title = "Stats", grow = 4 }, { title = "Loot profile", grow = 1 }, { title = "You can use it", grow = 2 }, { title = "Tinkers", grow = 3 }, { title = "Value", grow = 1 } },
			rows = F.built or {}, height = 22 },
		ui.list{ id = "sf_detail", columns = { { title = "Examine", width = 30 }, { title = "", grow = 1 } }, rows = F.detail, height = 14 },
	}
	win:show()
	if F.pool == nil then
		C.spawn("sifter", F.rebuild)
	end
	F.changed = true
end
function F.refresh_from()
	if win ~= nil then
		pcall(function() win:get("sf_from").options = from_options() end)
	end
end
local refresh_from = F.refresh_from
function F.clicked(e)
	if e.window ~= "sifter" then
		return false
	end
	if e.id == "sf_scan" then
		C.spawn("sifter", function()
			F.status = "Reading everything you wear and carry..."
			F.changed = true
			O.read_mine()
			refresh_from()
			F.rebuild()
		end)
	elseif e.id == "sf_suggest" then
		O.open()
		C.spawn("outfit", O.work)
	elseif e.id == "sf_select" then
		local p = F.shown[F.picked or 0]
		if p == nil then
			C.say("Loot Sifter: click a piece in the list first.")
		elseif not p.mine or p.e.id == nil then
			C.say("Loot Sifter: %s isn't on this character (%s).", p.e.name, p.from)
		else
			pcall(act.select, p.e.id)
		end
	elseif e.id == "sf_save" then
		if #F.shown == 0 then
			C.say("Loot Sifter: nothing shown to save.")
		else
			local name = "loot-sifter-" .. os.date("%Y%m%d-%H%M") .. ".txt"
			local ok, err = pcall(files.save_data, name, F.text())
			C.say(ok and "Loot Sifter: saved %s in Big Brother's data folder." or "Loot Sifter: could not save %s (%s).", name, tostring(err))
		end
	elseif e.id == "sf_forget" then
		if F.from == "Everywhere" or F.from == "Worn" then
			C.say("Loot Sifter: pick a place in Where first (a mule, a trade), then Forget This Place.")
		elseif O.forget(F.from) then
			C.say("Loot Sifter: forgot what %s held.", F.from)
			F.from = "Everywhere"
			refresh_from()
			pcall(function() win:get("sf_from").value = F.from end)
			C.spawn("sifter", F.rebuild)
		end
	elseif e.id == "sf_clear" then
		F.q, F.only_loot, F.from, F.kind = "", false, "Everywhere", "Any kind"
		pcall(function()
			win:get("sf_q").value = ""
			win:get("sf_loot").value = false
			win:get("sf_from").value = F.from
			win:get("sf_kind").value = F.kind
		end)
		C.spawn("sifter", F.sift)
	elseif e.id == "sf_close" then
		win:close()
		win = nil
	end
	return true
end
function F.selected(e)
	if e.window ~= "sifter" then
		return false
	end
	if e.id == "sf_list" then
		F.picked = e.rows and e.rows[1]
		local p = F.shown[F.picked or 0]
		if p ~= nil then
			F.detail = F.describe(p)
			F.changed = true
			F.tick()
		end
	end
	return true
end
function F.change(e)
	if e.window ~= "sifter" then
		return false
	end
	if e.id == "sf_q" then
		F.q = tostring(e.value or "")
	elseif e.id == "sf_loot" then
		F.only_loot = e.value == true
	elseif e.id == "sf_from" then
		F.from = tostring(e.value or "Everywhere")
	elseif e.id == "sf_kind" then
		F.kind = tostring(e.value or "Any kind")
	elseif e.id == "sf_sort" then
		F.sort = tostring(e.value or F.SORTS[1])
	elseif e.id == "sf_rev" then
		F.reverse = e.value == true
	else
		return true
	end
	if F.pool ~= nil then
		C.spawn("sifter", F.sift)
	end
	return true
end
function F.closed(e)
	if e.window == "sifter" then
		win = nil
	end
end
function F.tick()
	if win ~= nil and F.changed then
		F.changed = false
		win:get("sf_status").text = F.status
		win:get("sf_list").rows = F.built or {}
		win:get("sf_list").selected = F.picked or 0
		win:get("sf_detail").rows = F.detail
	end
end
-- A read elsewhere (Item Scan, the Gear Builder) shows here next time it's opened.
function F.stale()
	F.pool = nil
	if win ~= nil then
		C.spawn("sifter", F.rebuild)
	end
end

return F
