-- Characters' packs: what each of your characters on this world carries and wears, read while you're on it and kept, so the
-- others' can be looked through from any of them. (1 Jan 23:12: "look through the packs and inventory of all the other
-- characters you have on your account, provided you've logged into them to allow BB to scan them".)
--   * Nothing is asked of the server: names, counts and places are what the game already told. What a piece of gear has on it
--     is the Loot Sifter's, where that has read it.
--   * Kept in store.world, a value of its own for each character, on this PC only: never said, never sent, not in Collect Logs.
local C = require("core")
local H = { q = "", who = "Everyone", kind = "Anything", sort = "Name", add = true, chars = {}, shown = {}, built = nil, detail = {}, changed = true, status = "", MOST = 300 }
local GOOD, HEAD, DIM = "#7CD992", "#8FC7F0", "#A8A29A"
local GEAR = { Armor = true, Clothing = true, Jewelry = true, MeleeWeapon = true, MissileWeapon = true, WandStaffOrb = true }
H.KINDS = { "Anything", "Armor and clothing", "Jewelry", "Weapons", "Components", "Keys", "Trade notes and pyreals", "Salvage", "Gems and essences", "Healing and mana", "Books and scrolls", "Everything else" }
local KIND = { Armor = 2, Clothing = 2, Jewelry = 3, MeleeWeapon = 4, MissileWeapon = 4, WandStaffOrb = 4, SpellComponent = 5, Foci = 5, Key = 6, Money = 7, TradeNote = 7, Salvage = 8, Ust = 8,
	Gem = 9, HealingKit = 10, ManaStone = 10, Food = 10, Book = 11, Scroll = 11, Journal = 11 }
H.SORTS = { "Name", "Most of it", "Character", "Kind", "Value" }

local function low(s)
	return string.lower(tostring(s or ""))
end
local function key_of(name)
	return "bigbrother_packs_" .. string.gsub(low(name), "[^%w]", "_")
end
local function commas(n)
	local s = tostring(math.floor(tonumber(n) or 0))
	while true do
		local t, k = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2")
		s = t
		if k == 0 then
			return s
		end
	end
end
function H.names()
	local ok, l = pcall(function() return store.world.bigbrother_packs end)
	return ok and type(l) == "table" and l or {}
end
-- One character's, as read last; or nil.
function H.of(name)
	local ok, v = pcall(function() return store.world[key_of(name)] end)
	return ok and type(v) == "table" and type(v.list) == "table" and v or nil
end

-- Reading the character you're on ----------------------------------------------------------------------
-- { list, mark }: every item, worn or in which pack. In a task.
function H.look()
	local me, packs, list, mark = game.player.id, {}, {}, 0
	local ok, ps = pcall(function() return game.inventory.packs() end)
	local nth, free, slots = {}, 0, 0
	for i, p in ipairs(ok and type(ps) == "table" and ps or {}) do
		local cap = tonumber(p.capacity) or 0
		slots, free = slots + cap, free + math.max(0, cap - (tonumber(p.used) or 0))
		if p.id ~= nil then
			local n = i == 1 and "Main pack" or tostring(p.name or "Pack")
			nth[n] = (nth[n] or 0) + 1
			packs[p.id] = nth[n] > 1 and n .. " " .. nth[n] or n
		end
	end
	for _, it in ipairs(game.inventory.items()) do
		C.breathe(1)
		local class = tostring(it.class or "")
		local worn = it.wielder ~= nil and it.wielder ~= 0 and it.wielder == me
		local e = { n = tostring(it.name or "?"), c = math.max(1, tonumber(it.stack) or 1), k = class, p = worn and "Worn" or packs[it.container or 0] or "Main pack", v = tonumber(it.value) or nil }
		if GEAR[class] then
			e.id = it.id
		end
		list[#list + 1] = e
		for i = 1, #e.n do
			mark = (mark * 31 + string.byte(e.n, i)) % 2147483647
		end
		mark = (mark * 31 + e.c + #e.p) % 2147483647
	end
	return { name = game.player.name, level = game.player.level, free = free, slots = slots, list = list, mark = mark }
end
-- Read and kept. Answers whether it was, and why not.
function H.read(by_hand)
	if H.reading or not C.loaded or not C.in_world() or game.player.name == nil then
		return false, "not now"
	end
	H.reading = true
	local done, why = false, nil
	local ok, err = pcall(function()
		local a = H.look()
		-- (Just logged in, the packs still coming: a part of them never replaces the whole.)
		task.sleep(by_hand and 1000 or 4000)
		local b = H.look()
		if not C.in_world() or a.name ~= b.name or #b.list == 0 or a.mark ~= b.mark and not by_hand then
			why = "your packs are still changing"
			return
		end
		local was = H.of(b.name)
		b.at = os.time()
		if was == nil or was.mark ~= b.mark or was.free ~= b.free or by_hand or b.at - (was.at or 0) > 600 then
			C.breathe(math.huge)
			store.world[key_of(b.name)] = b
			local names, have = H.names(), false
			for _, n in ipairs(names) do
				have = have or n == b.name
			end
			if not have then
				names[#names + 1] = b.name
				table.sort(names)
				store.world.bigbrother_packs = names
			end
			H.stale()
		end
		done = true
	end)
	H.reading = false
	if not ok then
		error(err, 0)
	end
	return done, why
end
function H.forget(name)
	local names = {}
	for _, n in ipairs(H.names()) do
		if n ~= name then
			names[#names + 1] = n
		end
	end
	store.world[key_of(name)] = nil
	store.world.bigbrother_packs = names
	H.stale()
end
-- Read a while after login, and after your packs change: between fights, at most once a minute.
H.dirty, H.read_at, H.changed_at = true, -1000, -1000
local function touched()
	H.dirty, H.changed_at = true, os.clock()
end
for _, name in ipairs({ "inventory.item_added", "inventory.item_removed", "inventory.item_moved" }) do
	C.on(name, touched)
end
C.on("session.login", function()
	H.dirty, H.read_at, H.changed_at = true, os.clock() - 35, os.clock()
end)
function H.due()
	return C.S ~= nil and C.S.hold_on ~= false and H.dirty and not H.reading and os.clock() - H.read_at >= 60 and os.clock() - H.changed_at >= 15
end

-- The list ---------------------------------------------------------------------------------------------
-- What a search can find an item by, besides its name.
local ALSO = { ["trade note (250,000)"] = "mmd", ["trade note (100,000)"] = "c note" }
-- Everything kept, once: { n, c, k, p, v, who, text, gear }. In a task.
local function pool()
	if H.pool ~= nil then
		return H.pool
	end
	local out, chars = {}, {}
	local read = {}
	pcall(function()
		for who, src in pairs((require("outfit").book() or { from = {} }).from) do
			for _, e in ipairs(src.list or {}) do
				C.breathe(0.3)
				if e.id ~= nil then
					read[who .. ":" .. tostring(e.id)] = e
				end
			end
		end
	end)
	for _, who in ipairs(H.names()) do
		C.breathe(math.huge)
		local v = H.of(who)
		if v ~= nil then
			local notes, money = 0, 0
			for _, e in ipairs(v.list) do
				C.breathe(1)
				local g = e.id ~= nil and read[who .. ":" .. tostring(e.id)] or nil
				local cants = g ~= nil and require("outfit").cant_words(g.cants) or ""
				if string.find(e.n, "^Trade Note %(250,000%)") then
					notes = notes + e.c
				elseif e.n == "Pyreal" or e.n == "Pyreals" then
					money = money + e.c
				end
				out[#out + 1] = { n = e.n, c = e.c, k = e.k, p = e.p, v = e.v, who = who, gear = g, cants = cants, id = e.id,
					text = table.concat({ low(e.n), low(who), low(e.p), low(cants), ALSO[low(e.n)] or "", low(H.KINDS[KIND[e.k] or 12]) }, " ") }
			end
			chars[#chars + 1] = { name = who, level = v.level, items = #v.list, free = v.free, slots = v.slots, at = v.at, notes = notes, money = money }
		end
	end
	H.pool, H.chars = out, chars
	return out
end
local function ago(t)
	local s = os.time() - (tonumber(t) or 0)
	return s < 120 and "just now" or s < 7200 and string.format("%d min ago", math.floor(s / 60)) or s < 172800 and string.format("%d h ago", math.floor(s / 3600)) or string.format("%d days ago", math.floor(s / 86400))
end
-- The pool through the boxes. In a task.
function H.sift()
	if H.sifting then
		H.again = true
		return
	end
	H.sifting = true
	local ok, err = pcall(function()
		repeat
			H.again = false
			local words, out, by, count = {}, {}, {}, 0
			for w in string.gmatch(low(H.q), "%S+") do
				words[#words + 1] = w
			end
			for _, e in ipairs(pool()) do
				C.breathe(0.4)
				local fits = (H.who == "Everyone" or e.who == H.who) and (H.kind == H.KINDS[1] or H.KINDS[KIND[e.k] or 12] == H.kind)
				for _, w in ipairs(words) do
					fits = fits and string.find(e.text, w, 1, true) ~= nil
				end
				if fits then
					count = count + e.c
					-- (Gear is each its own: two rings of one name are two rings.)
					local k = H.add and e.id == nil and e.who .. "\1" .. e.n or nil
					local have = k ~= nil and by[k] or nil
					if have ~= nil then
						have.c = have.c + e.c
						if not have.at[e.p] then
							have.at[e.p] = true
							have.p = have.p .. ", " .. e.p
						end
					else
						local r = { n = e.n, c = e.c, k = e.k, p = e.p, v = e.v, who = e.who, gear = e.gear, cants = e.cants, id = e.id, at = { [e.p] = true } }
						out[#out + 1] = r
						if k ~= nil then
							by[k] = r
						end
					end
				end
			end
			local first = ({ ["Most of it"] = function(a) return -a.c end, ["Character"] = function(a) return low(a.who) end, ["Kind"] = function(a) return KIND[a.k] or 12 end, ["Value"] = function(a) return -(a.v or 0) end })[H.sort]
			for _, r in ipairs(out) do
				r.s1, r.s2 = first ~= nil and first(r) or low(r.n), low(r.n)
			end
			C.sort(out, function(a, b)
				if a.s1 ~= b.s1 then
					return a.s1 < b.s1
				elseif a.s2 ~= b.s2 then
					return a.s2 < b.s2
				end
				return low(a.who) < low(b.who)
			end)
			local rows = {}
			for i = 1, math.min(#out, H.MOST) do
				C.breathe(1)
				local r = out[i]
				rows[i] = { r.n, commas(r.c), { text = r.who, color = r.who == game.player.name and GOOD or nil }, r.p, H.KINDS[KIND[r.k] or 12], r.v ~= nil and commas(r.v) or "-", r.cants or "" }
			end
			local who = {}
			for i, c in ipairs(H.chars) do
				who[i] = { { text = c.name, color = c.name == game.player.name and GOOD or nil }, tostring(c.level or "?"), tostring(c.items), string.format("%d of %d", c.free or 0, c.slots or 0), commas(c.notes), commas(c.money), ago(c.at) }
			end
			H.shown, H.built, H.who_rows, H.detail, H.picked = out, rows, who, {}, nil
			H.status = #H.chars == 0 and "No character read yet: this one is, about half a minute after login." or string.format("%s item%s in %d row%s%s, from %d character%s.", commas(count), count == 1 and "" or "s",
				#out, #out == 1 and "" or "s", #out > H.MOST and string.format(" (the first %d shown: type to narrow it)", H.MOST) or "", #H.chars, #H.chars == 1 and "" or "s")
			H.changed = true
			H.show()
		until not H.again
	end)
	H.sifting = false
	if not ok then
		error(err, 0)
	end
end
-- Who has one like it, and how many; for gear, what's on it.
function H.describe(r)
	local rows = { { { text = r.n, color = HEAD }, "" } }
	if r.gear ~= nil then
		local O = require("outfit")
		rows[#rows + 1] = { "Cantrips", O.cant_words(r.gear.cants) }
		rows[#rows + 1] = { "Stats", O.brief(r.gear.st) }
	elseif r.id ~= nil then
		rows[#rows + 1] = { "What's on it", "not read: on " .. r.who .. ", press Scan My Gear in the Loot Sifter" }
	end
	local by, all, order = {}, 0, {}
	for _, e in ipairs(H.pool or {}) do
		if e.n == r.n then
			if by[e.who] == nil then
				by[e.who] = {}
				order[#order + 1] = e.who
			end
			local at = by[e.who]
			at[e.p] = (at[e.p] or 0) + e.c
			all = all + e.c
		end
	end
	rows[#rows + 1] = { "On all your characters", commas(all) }
	for _, who in ipairs(order) do
		local l = {}
		for p, n in pairs(by[who]) do
			l[#l + 1] = string.format("%s in %s", commas(n), p == "Worn" and "what's worn" or p)
		end
		table.sort(l)
		rows[#rows + 1] = { who, table.concat(l, ", ") }
	end
	return rows
end

-- The window -------------------------------------------------------------------------------------------
local win = nil
local function people()
	local out = { "Everyone" }
	for _, n in ipairs(H.names()) do
		out[#out + 1] = n
	end
	return out
end
local function again()
	C.spawn("characters' packs", H.sift)
end
function H.show()
	if win ~= nil and H.changed then
		H.changed = false
		win:get("hd_status").text = H.status
		win:get("hd_chars").rows = H.who_rows or {}
		win:get("hd_list").rows = H.built or {}
		win:get("hd_list").selected = H.picked or 0
		win:get("hd_detail").rows = H.detail
	end
end
-- What's kept has changed: read afresh when it's next looked at.
function H.stale()
	H.pool = nil
	H.changed = true
	if win ~= nil then
		pcall(function() win:get("hd_who").options = people() end)
		again()
	end
end
function H.open(words)
	if words ~= nil then
		H.q, H.who, H.kind = words, "Everyone", H.KINDS[1]
	end
	if win ~= nil then
		pcall(function()
			win:get("hd_q").value, win:get("hd_who").value, win:get("hd_kind").value = H.q, H.who, H.kind
		end)
		win:show()
		again()
		return
	end
	local names = people()
	local have = false
	for _, n in ipairs(names) do
		have = have or n == H.who
	end
	H.who = have and H.who or "Everyone"
	win = C.ui_window{ id = "holdings", title = "Characters' Packs", width = 170, height = 72, resizable = true,
		ui.label{ text = "What each of your characters on this server wears and carries, as of when you were last on it. Log in on one and it's read by itself, about half a minute after. Kept on this PC only.", color = DIM },
		ui.row{ ui.button{ id = "hd_now", text = "Read This Character Now" }, ui.button{ id = "hd_sifter", text = "Loot Sifter" }, ui.button{ id = "hd_select", text = "Select in Game" },
			ui.button{ id = "hd_save", text = "Save This List" }, ui.button{ id = "hd_forget", text = "Forget This Character" }, ui.button{ id = "hd_close", text = "Close" },
			ui.toggle{ id = "hd_on", text = "Keep each character's packs", value = C.S.hold_on ~= false } },
		ui.list{ id = "hd_chars", columns = { { title = "Character", grow = 2 }, { title = "Level", width = 8 }, { title = "Items", width = 8 }, { title = "Free slots", width = 14 }, { title = "MMDs", width = 10 }, { title = "Pyreals", width = 14 }, { title = "Read", width = 16 } },
			rows = H.who_rows or {}, height = 8 },
		ui.row{ ui.input{ id = "hd_q", text = "Find", value = H.q, placeholder = "words: mana forge key, legendary void, MMD, taper", grow = 3 },
			ui.choice{ id = "hd_who", text = "On", options = names, value = H.who }, ui.choice{ id = "hd_kind", text = "Kind", options = H.KINDS, value = H.kind },
			ui.choice{ id = "hd_sort", text = "Sort", options = H.SORTS, value = H.sort }, ui.toggle{ id = "hd_add", text = "Add up each item", value = H.add }, ui.button{ id = "hd_clear", text = "Clear" } },
		ui.label{ id = "hd_status", text = H.status },
		ui.list{ id = "hd_list", columns = { { title = "Item", grow = 3 }, { title = "How many", width = 12 }, { title = "Character", grow = 1 }, { title = "Where", grow = 2 }, { title = "Kind", width = 24 }, { title = "Value", width = 12 }, { title = "Cantrips (gear the Loot Sifter has read)", grow = 3 } },
			rows = H.built or {}, height = 22 },
		ui.list{ id = "hd_detail", columns = { { title = "The one you clicked", width = 34 }, { title = "", grow = 1 } }, rows = H.detail, height = 8 },
	}
	win:show()
	H.changed = true
	again()
end
function H.text()
	local out = { "Characters' packs, " .. os.date("%Y-%m-%d %H:%M"), H.status, "" }
	for _, r in ipairs(H.shown) do
		C.breathe(0.5)
		out[#out + 1] = string.format("%s\t%s\t%s\t%s\t%s", r.n, tostring(r.c), r.who, r.p, r.cants or "")
	end
	return table.concat(out, "\n") .. "\n"
end
function H.clicked(e)
	if e.id == "hd_open" then
		H.open(H.typed ~= "" and H.typed or nil)
		return true
	elseif e.id == "hd_read_now" or e.window == "holdings" and e.id == "hd_now" then
		C.spawn("characters' packs", function()
			local ok, why = H.read(true)
			C.say(ok and "Characters' Packs: %s read." or "Characters' Packs: %s not read (%s).", tostring(game.player.name), tostring(why))
		end)
		return true
	elseif e.window ~= "holdings" then
		return false
	end
	if e.id == "hd_sifter" then
		require("sifter").open()
	elseif e.id == "hd_select" then
		local r = H.shown[H.picked or 0]
		if r == nil then
			C.say("Characters' Packs: click an item in the list first.")
		elseif r.who ~= game.player.name then
			C.say("Characters' Packs: %s is on %s, in %s.", r.n, r.who, r.p)
		else
			for _, it in ipairs(game.inventory.items()) do
				if r.id ~= nil and it.id == r.id or r.id == nil and it.name == r.n then
					pcall(act.select, it.id)
					break
				end
			end
		end
	elseif e.id == "hd_save" then
		C.spawn("characters' packs", function()
			local name = "characters-packs-" .. os.date("%Y%m%d-%H%M") .. ".txt"
			local ok, err = pcall(files.save_data, name, H.text())
			C.say(ok and "Characters' Packs: saved %s in Big Brother's data folder." or "Characters' Packs: could not save %s (%s).", name, tostring(err))
		end)
	elseif e.id == "hd_forget" then
		if H.who == "Everyone" then
			C.say("Characters' Packs: choose a character first (click one in the top list), then Forget This Character.")
		else
			local who = H.who
			H.who = "Everyone"
			H.forget(who)
			pcall(function() win:get("hd_who").value = "Everyone" end)
			C.say("Characters' Packs: %s forgotten. It's read again the next time you're on it.", who)
		end
	elseif e.id == "hd_clear" then
		H.q, H.who, H.kind = "", "Everyone", H.KINDS[1]
		pcall(function()
			win:get("hd_q").value, win:get("hd_who").value, win:get("hd_kind").value = "", H.who, H.kind
		end)
		again()
	elseif e.id == "hd_close" then
		win:close()
		win = nil
	end
	return true
end
function H.selected(e)
	if e.window ~= "holdings" then
		return false
	end
	local i = e.rows and e.rows[1]
	if e.id == "hd_chars" then
		local c = H.chars[i or 0]
		if c ~= nil then
			H.who = c.name
			pcall(function() win:get("hd_who").value = c.name end)
			again()
		end
	elseif e.id == "hd_list" then
		H.picked = i
		local r = H.shown[i or 0]
		if r ~= nil then
			C.spawn("characters' packs", function()
				H.detail = H.describe(r)
				H.changed = true
				H.show()
			end)
		end
	end
	return true
end
H.typed = ""
function H.change(e)
	if e.id == "hd_find" then
		H.typed = tostring(e.value or "")
		return true
	elseif e.window ~= "holdings" then
		return false
	end
	if e.id == "hd_q" then
		H.q = tostring(e.value or "")
	elseif e.id == "hd_who" then
		H.who = tostring(e.value or "Everyone")
	elseif e.id == "hd_kind" then
		H.kind = tostring(e.value or H.KINDS[1])
	elseif e.id == "hd_sort" then
		H.sort = tostring(e.value or "Name")
	elseif e.id == "hd_add" then
		H.add = e.value == true
	elseif e.id == "hd_on" then
		C.S.hold_on = e.value == true
		C.save()
		return true
	else
		return true
	end
	again()
	return true
end
function H.closed(e)
	if e.window == "holdings" then
		win = nil
		-- (Nobody looking: the memory back.)
		H.pool, H.shown, H.built, H.detail = nil, {}, nil, {}
	end
end
local said_at = -100
function H.tick()
	if H.due() and C.loaded and not C.recalling and not C.in_portal_space() then
		H.dirty, H.read_at = false, os.clock()
		C.spawn("characters' packs", function()
			if not H.read() then
				H.dirty = true
			end
		end)
	end
	H.show()
	local main = C.WINS and C.WINS.main
	if main ~= nil and os.clock() - said_at > 20 then
		said_at = os.clock()
		local n = H.names()
		pcall(function()
			main:get("hd_words").text = #n == 0 and "Your characters' packs: none read yet. Each is read by itself while you're on it." or string.format("Kept: %s. Log in on any other once to add it.", #n > 12 and #n .. " characters" or table.concat(n, ", "))
		end)
	end
end

return H
