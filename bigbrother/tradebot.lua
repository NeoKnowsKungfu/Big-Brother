-- Trade Browser: what the other side shows in a trade, one line each, to search and sift; and with a trade bot (CyTrader,
-- SkunkTrader), its price for the one you pick, the trade notes that takes, and the notes put in for you.
-- (29 Dec 11:58: Oracle of Dereth's trade page for Decal; how the bots talk is from it, MIT licensed.)
--
-- It never presses Trade: that's always yours, after you've looked at both sides. Notes go in only after your click on Buy,
-- only once the bot has put in what you asked for and nothing else, and only when your own side was empty.

local C = require("core")
local PR = require("printout")
local TB = { changed = true, status = "Open a trade, and what they offer is listed here.", find = "", kind = "Everything", qty = 1, items = {}, order = {} }
TB.NOTE, TB.NOTE_NAME = 250000, "Trade Note (250,000)"
TB.KINDS = { "Everything", "My loot profile keeps", "Weapons", "Armor", "Clothing", "Jewelry", "Essences", "Salvage", "Other" }
TB.WAIT = 20 -- seconds for the bot to put in what you asked for
local KIND = { MeleeWeapon = "Weapons", MissileWeapon = "Weapons", WandStaffOrb = "Weapons", Armor = "Armor", Clothing = "Clothing", Jewelry = "Jewelry", Salvage = "Salvage" }
local GOOD, DIM, ACCENT = "#9BD49B", "#A8A29A", "#8FC7F0"

local function low(s)
	return string.lower(tostring(s or ""))
end
local function info()
	local ok, t = pcall(trade.info)
	return ok and type(t) == "table" and t or nil
end
local function ids(list)
	local out = {}
	for _, x in ipairs(list or {}) do
		out[#out + 1] = type(x) == "table" and x.id or x
	end
	return out
end
-- An id as the bots know it: Decal's are signed.
function TB.signed(id)
	return id >= 0x80000000 and id - 0x100000000 or id
end
-- "1,234.5" as a number.
local function points(s)
	return tonumber((string.gsub(tostring(s or ""), ",", "")))
end

function TB.begin(partner)
	TB.items, TB.order = {}, {}
	TB.partner, TB.bot, TB.rate, TB.quote, TB.buying, TB.short = partner, false, nil, nil, nil, 0
	TB.changed = true
end
function TB.sync()
	local t = info()
	if t == nil then
		return
	end
	if TB.partner ~= t.partner_name then
		TB.begin(t.partner_name)
		TB.status = "Trading with " .. tostring(t.partner_name) .. "."
	end
	-- (A bot clears its side to put in what you bought: what it showed stays listed.)
	for _, id in ipairs(ids(t.theirs)) do
		if TB.items[id] == nil then
			local o = game.world:get(id)
			TB.items[id] = { id = id, name = tostring(o ~= nil and o.name or "?"), kind = o ~= nil and (string.find(tostring(o.name), "Essence", 1, true) and "Essences" or KIND[o.class or ""]) or "Other",
				stack = o ~= nil and tonumber(o.stack) or 1 }
			TB.order[#TB.order + 1] = id
			TB.changed = true
		end
	end
	TB.read()
end
-- Each looked at in turn, those shown first.
function TB.read()
	if TB.reading then
		return
	end
	TB.reading = true
	C.spawn("trade browser", function()
		pcall(function()
			while info() ~= nil and TB.partner ~= nil do
				local next_one = nil
				for _, r in ipairs(TB.shown_rows()) do
					if r.text == nil and r.failed ~= true then
						next_one = r
						break
					end
				end
				if next_one == nil then
					for _, id in ipairs(TB.order) do
						local r = TB.items[id]
						if r.text == nil and r.failed ~= true then
							next_one = r
							break
						end
					end
				end
				if next_one == nil then
					break
				end
				local o = game.world:get(next_one.id)
				local it, said = nil, nil
				if o ~= nil then
					it, said = PR.read(o)
				end
				if it ~= nil then
					local words = PR.words(it)
					next_one.text, next_one.mark = words, PR.mark(said)
					next_one.keeps = string.sub(next_one.mark, 1, 1) == "+"
				else
					next_one.failed = true
				end
				TB.changed = true
				task.sleep(220)
			end
		end)
		TB.reading = false
	end)
end
function TB.shown_rows()
	local out, words = {}, {}
	for w in string.gmatch(low(TB.find), "%S+") do
		words[#words + 1] = w
	end
	for _, id in ipairs(TB.order) do
		local r = TB.items[id]
		local fits = TB.kind == "Everything" or r.kind == TB.kind or TB.kind == TB.KINDS[2] and r.keeps
		if fits then
			local l = low(r.name .. " " .. (r.text or "") .. " " .. (r.mark or ""))
			for _, w in ipairs(words) do
				fits = fits and string.find(l, w, 1, true) ~= nil
			end
		end
		if fits then
			out[#out + 1] = r
		end
	end
	return out
end

-- The bot's talk ----------------------------------------------------------------------------------------------

local function tell(text)
	return C.type("/tell " .. tostring(TB.partner) .. ", " .. text)
end
-- Notes carried: { { id, n } } smallest stack first, and how many in all.
function TB.notes()
	local out, sum = {}, 0
	for _, it in ipairs(game.inventory.items()) do
		if it.name == TB.NOTE_NAME then
			local n = tonumber(it.stack) or 1
			out[#out + 1] = { id = it.id, n = n }
			sum = sum + n
		end
	end
	C.sort(out, function(a, b) return a.n < b.n end)
	return out, sum
end
function TB.cost()
	local q = TB.quote
	if q == nil or q.points == nil or TB.rate == nil then
		return nil
	end
	return math.ceil(q.points * q.qty / TB.rate - 1e-9)
end
function TB.price_words()
	local q = TB.quote
	if q == nil then
		return TB.status
	elseif q.points == nil then
		return "Asking the price of " .. q.name .. "..."
	end
	local all = string.format("%s%s: %s points", q.name, q.qty > 1 and (" x" .. q.qty) or "", (string.gsub(string.format("%.2f", q.points * q.qty), "%.?0+$", "")))
	local cost = TB.cost()
	if cost == nil then
		return all .. ". It hasn't said what a 250,000 note is worth to it, so work out the notes yourself."
	end
	local _, have = TB.notes()
	TB.short = math.max(0, cost - have)
	return string.format("%s, %d MMD. %s", all, cost, TB.short > 0 and string.format("You have %d: %d short.", have, TB.short) or string.format("You have %d.", have))
end
function TB.heard(text)
	local who, said = string.match(text, "^(.-) tells you, \"// (.*)\"%s*$")
	if who == nil or TB.partner == nil or low(who) ~= low(TB.partner) then
		return false
	end
	-- (Only a bot that opens this way is one whose orders are known.)
	if string.find(said, "^Adding") then
		if not TB.bot then
			TB.bot = true
			TB.status = "A trade bot. Click an item for its price."
			-- (What a note is worth to it.)
			C.spawn("trade browser", function() tell("points") end)
		end
	end
	local list = string.match(said, "^My points: (.*)$") or string.match(said, "^Payment items: (.*)$")
	if list ~= nil and TB.bot then
		local v = string.match(list, "Trade Note %(250,000%)%s*%[([%d%.]+)")
		TB.rate = v ~= nil and tonumber(v) or nil
		if TB.rate ~= nil and TB.rate <= 0 then
			TB.rate = nil
		end
		TB.status = "It takes: " .. list
	end
	local name, n = string.match(said, "^(.-) is worth ([%d%.,]+) points")
	if name == nil then
		name, n = string.match(said, "^(.-) is ([%d%.,]+) points")
	end
	if name ~= nil and TB.bot and TB.quote ~= nil and TB.quote.points == nil then
		-- (Its name for it: with the material before, or without.)
		local a, b = low(name), low(TB.quote.name)
		if string.find(a, b, 1, true) or string.find(b, a, 1, true) then
			TB.quote.points = points((string.gsub(n, "%.$", "")))
		end
	end
	TB.changed = true
	return true
end
C.on("chat.line", function(e)
	if TB.partner ~= nil and e.kind == "tell" then
		TB.heard(tostring(e.text or ""))
	end
end)
function TB.check(r)
	if not TB.bot or r == nil or TB.buying ~= nil then
		return
	end
	local same = TB.quote ~= nil and TB.quote.id == r.id
	if same and os.clock() - TB.quote.at < 2 then
		return
	end
	TB.quote = { id = r.id, name = r.name, qty = r.stack > 1 and math.max(1, TB.qty) or 1, at = os.clock(), points = same and TB.quote.points or nil }
	TB.changed = true
	if TB.quote.points == nil then
		C.spawn("trade browser", function() tell(string.format("check %d", TB.signed(r.id))) end)
	end
end

-- Buying: the bot asked for it; then, once it alone is on their side, the notes on yours. In a task begun by your click.
function TB.buy()
	local q = TB.quote
	if q == nil or q.points == nil then
		return "Click an item and wait for its price first."
	end
	local cost = TB.cost()
	if cost == nil then
		return "It hasn't said what a note is worth to it: put the payment in yourself."
	end
	local _, have = TB.notes()
	if have < cost then
		return string.format("You need %d more MMD. Withdraw them first.", cost - have)
	end
	local t = info()
	if t == nil then
		return "The trade is closed."
	elseif #ids(t.mine) > 0 then
		return "Take back what's on your side of the trade first."
	end
	local before = #ids(t.theirs)
	if q.qty > 1 then
		-- (Several of a stack are asked for by the whole name, as the bot's pattern wants it.)
		tell(string.format("add ^%s$ * %d", string.gsub(q.name, "([%^%$%(%)%%%.%[%]%*%+%-%?{}|\\])", "\\%1"), q.qty))
	else
		tell(string.format("add %d", TB.signed(q.id)))
	end
	TB.status, TB.changed = "Asked the bot for it...", true
	-- Only what you asked for, all of it, and nothing else.
	local function there()
		local n = info()
		if n == nil then
			return true
		end
		local sum, other = 0, false
		for _, id in ipairs(ids(n.theirs)) do
			local o = game.world:get(id)
			if id == q.id and q.qty == 1 or o ~= nil and q.qty > 1 and tostring(o.name) == q.name then
				sum = sum + (q.qty == 1 and 1 or tonumber(o.stack) or 1)
			else
				other = true
			end
		end
		return not other and sum == q.qty
	end
	-- (All it showed was this one: then it's there already, and stays.)
	if not C.wait_for(there, TB.WAIT) or info() == nil then
		return info() == nil and "The trade closed." or string.format("The bot's side isn't just %s after %d s. Look at it, and put the payment in yourself.", q.name, TB.WAIT)
	end
	if before > 1 then
		task.sleep(700) -- (Its side settled.)
	end
	t = info()
	if t == nil or not there() or #ids(t.mine) > 0 then
		return "The trade changed meanwhile: nothing was put in."
	end
	local left = cost
	for _, n in ipairs((TB.notes())) do
		if left <= 0 then
			break
		end
		local id = n.id
		if n.n > left then
			-- A stack too big: the part needed split off, and that one put in.
			local was = {}
			for _, x in ipairs((TB.notes())) do
				was[x.id] = true
			end
			if not pawait(items.split(n.id, left)) then
				return "Couldn't split your notes: put the payment in yourself."
			end
			id = nil
			C.wait_for(function()
				for _, x in ipairs((TB.notes())) do
					if not was[x.id] and x.n == left then
						id = x.id
					end
				end
				return id ~= nil
			end, 5)
			if id == nil then
				return "Couldn't find the split notes: put the payment in yourself."
			end
			n = { id = id, n = left }
		end
		local ok, err = pawait(trade.add(id))
		if not ok then
			return "A note wouldn't go in (" .. tostring(err) .. "): check your side before you trade."
		end
		left = left - n.n
	end
	if left > 0 then
		return "Not all the notes went in: check your side before you trade."
	end
	return string.format("%s for %d MMD: both sides are in. Look them over, then press Trade in the game yourself.", q.name .. (q.qty > 1 and (" x" .. q.qty) or ""), cost)
end

C.on("commerce.trade_opened", function()
	TB.begin(nil)
	TB.sync()
	if C.WINS.tradebot == nil or not TB.is_open() then
		C.toast("Trade open. /bb trade (or Loot > Trade Browser) lists what they offer.")
	end
end)
C.on("commerce.trade_changed", function() TB.sync() end)
C.on("commerce.trade_closed", function()
	TB.partner, TB.bot, TB.quote, TB.buying, TB.short = nil, false, nil, nil, 0
	TB.status, TB.changed = "The trade closed. Its list stays until the next one.", true
end)

-- The window --------------------------------------------------------------------------------------------------

local win = nil
function TB.is_open()
	return win ~= nil
end
local function put(id, key, value)
	local ok, n = pcall(win.get, win, id)
	if ok and n ~= nil then
		n[key] = value
	end
end
function TB.open()
	if win == nil then
		win = C.ui_window{ id = "tradebot", title = "Trade Browser", width = 150, height = 42, resizable = true,
			ui.row{ ui.input{ id = "tb_find", text = "Find", value = TB.find, placeholder = "words: legendary void, AL 5, adept", grow = 1 }, ui.choice{ id = "tb_kind", text = "", options = TB.KINDS, value = TB.kind } },
			ui.label{ id = "tb_head", text = "", color = DIM },
			ui.list{ id = "tb_rows", columns = { { title = "Your loot profile", width = 24 }, { title = "What they offer", grow = 1 } }, rows = {}, height = 26 },
			ui.label{ id = "tb_said", text = "", color = ACCENT },
			ui.row{ C.ui_number{ id = "tb_qty", text = "How many (stacks)", value = TB.qty, min = 1, max = 1000, step = 1 }, ui.button{ id = "tb_buy", text = "Buy: Put It and My Notes In" },
				ui.button{ id = "tb_bank", text = "Withdraw What I'm Short" }, ui.button{ id = "tb_save", text = "Save This List" } },
			ui.label{ text = "Click an item to select it, and with a trade bot to ask its price. You always press Trade yourself.", color = DIM } }
	end
	win:show()
	TB.sync()
	TB.changed = true
	TB.tick()
end
function TB.tick()
	if win == nil or not TB.changed then
		return
	end
	TB.changed = false
	local list, rows, left = TB.shown_rows(), {}, 0
	TB.listed = list
	for i, r in ipairs(list) do
		rows[i] = { { text = r.mark ~= nil and (r.mark == "" and "" or r.mark == "-" and "leaves it" or string.sub(r.mark, 3, -3)) or "", color = r.keeps and GOOD or DIM },
			(r.text or r.name) .. (r.stack > 1 and (" x" .. r.stack) or "") }
	end
	for _, id in ipairs(TB.order) do
		left = left + ((TB.items[id].text == nil and not TB.items[id].failed) and 1 or 0)
	end
	put("tb_rows", "rows", rows)
	put("tb_head", "text", string.format("%s%s%d of %d shown%s.", TB.partner and (TB.partner .. (TB.bot and " (trade bot)" or "") .. ": ") or "", "", #list, #TB.order, left > 0 and (", " .. left .. " still to look at") or ""))
	put("tb_said", "text", TB.buying == nil and TB.quote ~= nil and not TB.done and TB.price_words() or TB.status)
end
function TB.clicked(e)
	if e.window ~= "tradebot" then
		return false
	end
	if e.id == "tb_buy" then
		if TB.buying == nil then
			TB.buying, TB.done = true, nil
			C.spawn("trade browser buy", function()
				local ok, said = pcall(TB.buy)
				TB.buying, TB.done = nil, true
				TB.status, TB.changed = tostring(said), true
				C.say("Trade: %s", TB.status)
			end)
		end
	elseif e.id == "tb_bank" then
		TB.price_words()
		if (TB.short or 0) <= 0 then
			C.say("Trade: you aren't short of notes for the item picked.")
		else
			local n = TB.short
			C.spawn("trade browser", function()
				C.type(string.format("/b w n %d", n))
				task.sleep(2500)
				TB.changed = true
			end)
		end
	elseif e.id == "tb_save" then
		local out = {}
		for i, r in ipairs(TB.listed or {}) do
			out[i] = (r.mark or "") .. (r.text or r.name) .. (r.stack > 1 and (" x" .. r.stack) or "")
		end
		if #out == 0 then
			C.say("Trade: nothing listed to save.")
		else
			local file = "trade-" .. os.date("%Y%m%d-%H%M") .. ".txt"
			local ok, err = pcall(files.save_data, file, table.concat(out, "\n") .. "\n")
			C.say(ok and "Trade: saved %s in Big Brother's data folder." or "Trade: couldn't save %s (%s).", file, tostring(err))
		end
	end
	return true
end
function TB.selected(e)
	if e.window ~= "tradebot" then
		return false
	end
	local r = (TB.listed or {})[e.rows and e.rows[1] or 0]
	if r ~= nil then
		TB.picked, TB.done = r, nil
		pcall(act.select, r.id)
		TB.check(r)
	end
	return true
end
function TB.change(e)
	if e.window ~= "tradebot" then
		return false
	end
	if e.id == "tb_find" then
		TB.find = tostring(e.value or "")
	elseif e.id == "tb_kind" then
		TB.kind = e.value
	elseif e.id == "tb_qty" then
		TB.qty = math.max(1, math.floor(tonumber(e.value) or 1))
		if TB.quote ~= nil and TB.picked ~= nil and TB.picked.stack > 1 then
			TB.quote.qty = TB.qty
		end
	end
	TB.changed = true
	return true
end
function TB.closed(e)
	if e.window == "tradebot" then
		win = nil
	end
end
return TB
