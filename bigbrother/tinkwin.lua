-- The Tinkering Guide's window (tinker.lua has the knowledge): Salvage, Plan a Piece, Shopping List, Your Gear, Rules.
-- Opened from Progression > Tinkering.

local C = require("core")
local TK = require("tinker")
local GB = require("gear")
local W = { changed = true, filter = "Everything", picked = 1, steps = nil, shop = nil, note = nil }

local DIM, ACCENT, GOOD, BAD = "#A8A29A", "#8FC7F0", "#9BD49B", "#E08A7A"
local FILTERS = { "Everything", "Armor", "Weapons", "Casters", "Jewelry and trinkets", "Any item", "No use" }
local FILTER_ON = { Armor = { armor = true }, Weapons = { weapon = true, melee = true, missile = true }, Casters = { caster = true },
	["Jewelry and trinkets"] = { jewelry = true, trinket = true }, ["Any item"] = { any = true }, ["No use"] = { none = true } }
local ON_WORDS = { armor = "Armor", weapon = "Weapons", melee = "Melee weapons", missile = "Bows", caster = "Casters", jewelry = "Jewelry",
	trinket = "Trinkets", any = "Anything", none = "-" }

local win = nil
-- Where the Salvage page's pick goes: the loot file in use, or a new one (a copy of it, or a new file when none is in use).
W.INTO = { "the loot file in use", "a new loot file (named below)" }
W.into = W.INTO[1]
W.new_name = ""
local function node(id)
	return win ~= nil and win:get(id) or nil
end

local function pct(c)
	return string.format("%d%%", math.floor(c * 100 + 0.5))
end

-- The Salvage page: every salvage, with your chance at a first tinker on a workmanship 6 piece with a workmanship 10 bag.
function W.salvage_rows()
	local you = TK.you()
	local rows = {}
	W.salv_shown = {}
	for _, s in ipairs(TK.SALVAGE) do
		local e = TK.salvage(s[1])
		local want = FILTER_ON[W.filter]
		if want == nil or want[e.on] then
			local chance = "-"
			if e.skill ~= "" and e.on ~= "none" then
				-- (A trinket's: its minor and moderate, which go as a tinker does.)
				chance = pct((TK.chance(you[e.skill] or 0, e.mat, 6, 10, 0, e.imbue ~= nil and e.on ~= "trinket", you.lum, you.smith)))
			end
			rows[#rows + 1] = { e.name .. (e.conquest and " *" or ""), e.skill ~= "" and e.skill or "-", ON_WORDS[e.on] or e.on, e.does, chance }
			W.salv_shown[#rows] = e
		end
	end
	return rows
end

-- The Trinkets page: each material, what it gives at each size, and your chance.
W.trink_w = 6
function W.trinket_rows()
	local you, rows = TK.you(), {}
	for i, t in ipairs(TK.TRINKET) do
		local easy, hard = TK.trinket_chance(t[1], "minor", you, W.trink_w, TK.bag_w), TK.trinket_chance(t[1], "major", you, W.trink_w, TK.bag_w)
		rows[i] = { t[1], t[2], t[3], t[4], t[5], pct(easy), pct(hard) }
	end
	return rows
end

-- What can be planned: the pieces you wear (as the Gear Builder read them), the weapons, wands and armor in your
-- packs (Read My Packs), and items you selected (Plan Selected Item: a trade window's, the ground's, anyone's).
-- Each { facts, where = "worn" | "pack" | "selected" }.
W.pack, W.chosen = {}, {}
local function tinkerable(kind)
	return kind == "armor" or kind == "melee" or kind == "missile" or kind == "caster"
end
local function pieces()
	local out = {}
	local function add(list, where)
		for _, it in ipairs(list or {}) do
			local f = TK.facts(it)
			if tinkerable(f.kind) then
				f.where, f.id = where, it.id
				out[#out + 1] = f
			end
		end
	end
	add(W.chosen, "selected")
	add(GB.worn, "worn")
	add(W.pack, "pack")
	return out
end
local WHERE = { worn = "worn", pack = "in your pack", selected = "selected" }
local function piece_names()
	local names = {}
	for i, f in ipairs(pieces()) do
		names[#names + 1] = string.format("%d. %s (%s)", i, f.name, WHERE[f.where] or f.where)
	end
	if #names == 0 then
		names[1] = "(press Read My Gear, Read My Packs, or select an item and Plan Selected Item)"
	end
	return names
end

-- The character's defenses, for the armor imbue.
local function defenses()
	local c = GB.char
	local function v(n)
		local s = c and c.skills and c.skills[n]
		return s and s.training ~= "untrained" and s.value or nil
	end
	return { melee = v("Melee Defense"), missile = v("Missile Defense"), magic = v("Magic Defense") }
end

function W.plan()
	local f = pieces()[W.picked or 1]
	if f == nil then
		W.steps, W.note = {}, "Read your gear or packs first (Read My Gear, Read My Packs), or select an item in the game and press Plan Selected Item."
		W.changed = true
		return
	end
	local role = GB.char and GB.char.fight and GB.char.fight.role or nil
	local steps, why, also = TK.plan(f, TK.you(), role, defenses(), TK.bag_w, TK.stop)
	W.steps, W.piece = steps, f
	if why ~= nil then
		W.note = why
	else
		local n = TK.worth_steps(steps)
		local guessed = false
		for i = 1, n do
			guessed = guessed or steps[i].guessed
		end
		local fp = 0
		for _, s in ipairs(steps) do
			fp = fp + (s.foolproof and 1 or 0)
		end
		W.note = string.format("%s: workmanship %s, %d of 20 tinkers done%s%s. Worth trying: %d tinker%s (until a chance falls below %d%%)%s.%s%s",
			f.name, f.work and string.format("%.1f", f.work) or "?", f.done, f.imbued and ", imbued" or "", f.od and (", OD" .. f.od) or "",
			n, n == 1 and "" or "s", TK.stop, fp > 0 and string.format(", then the %d foolproof imbue%s", fp, fp == 1 and "" or "s") or "",
			guessed and " Chances past the 10th tinker are estimates." or "", also and (" " .. also) or "")
	end
	W.shop = TK.shopping(steps, TK.held())
	W.changed = true
end

function W.plan_rows()
	local rows = {}
	for _, s in ipairs(W.steps or {}) do
		local chance = s.foolproof and string.format("100%% (%s without)", pct(s.raw)) or pct(s.chance) .. (s.guessed and " (est.)" or "")
		rows[#rows + 1] = { tostring(s.n), s.salvage.name .. (s.foolproof and " (FP)" or ""), s.salvage.does,
			{ text = chance, color = s.ok and GOOD or BAD }, s.why or "" }
	end
	return rows
end

function W.shop_rows()
	local rows = {}
	for _, r in ipairs(W.shop or {}) do
		rows[#rows + 1] = { r.salvage.name, r.salvage.skill, tostring(r.need), tostring(r.have) .. (r.have > 0 and string.format(" (best W%.1f)", r.best) or ""),
			{ text = r.short > 0 and tostring(r.short) or "none", color = r.short > 0 and BAD or GOOD } }
	end
	return rows
end

function W.gear_rows()
	local rows = {}
	for _, f in ipairs(pieces()) do
		local verdict, why = TK.verdict(f)
		rows[#rows + 1] = { f.name .. (f.where ~= "worn" and (" (" .. (WHERE[f.where] or f.where) .. ")") or ""), f.kind or "?", f.work and string.format("%.1f", f.work) or "?", string.format("%d / 20", f.done),
			f.imbued and "yes" or "no", f.od and ("OD" .. f.od) or "", { text = verdict, color = verdict == "Good to tinker" and GOOD or verdict == "Careful" and BAD or DIM }, why }
	end
	return rows
end

function W.refresh()
	if win == nil then
		return
	end
	node("tk_salvage").rows = W.salvage_rows()
	node("tk_trink").rows = W.trinket_rows()
	node("tk_plan").rows = W.plan_rows()
	node("tk_shop").rows = W.shop_rows()
	node("tk_gear").rows = W.gear_rows()
	node("tk_note").text = W.note or "Pick a piece, then Plan It. Or select any item in the game and press Plan Selected Item."
	node("tk_do").text = require("tinkrun").running and "Stop" or "Tinker Next Step"
	node("tk_do_said").text = require("tinkrun").status
	local names = piece_names()
	node("tk_piece").options = names
	local v = names[W.picked or 1] or names[1]
	if node("tk_piece").value ~= v then
		node("tk_piece").value = v
	end
	local mats = TK.wanted_mats()
	local names = {}
	for _, m in ipairs(mats) do
		names[#names + 1] = (TK.salvage(m) or { name = "?" }).name
	end
	node("tk_keep_now").text = #names > 0 and ("Kept when looting: " .. table.concat(names, ", ")) or "No salvage kept for tinkering yet."
	local file = tostring(require("tank").values.LootProfile or "")
	node("tk_salv_now").text = (#names > 0 and ("Collected when looting: " .. table.concat(names, ", ")) or "No salvage collected for tinkering yet.")
		.. (file ~= "" and (". Loot file in use: " .. file) or ". No loot file in use: pick a new one's name.")
	local e = W.salv_pick
	node("tk_salv_picked").text = e == nil and "Click a salvage above to collect it when looting."
		or (e.mat > 0 and ("Picked: " .. e.name) or ("Picked: " .. e.name .. " (it's bought as a foolproof bag, not salvaged)"))
	local you = TK.you()
	node("tk_you").text = string.format("Your skills now: Armor %d, Weapon %d, Magic Item %d, Item %d tinkering%s%s.", you["Armor Tinkering"],
		you["Weapon Tinkering"], you["Magic Item Tinkering"], you["Item Tinkering"], you.lum > 0 and string.format("; +%d craft (luminance)", you.lum) or "",
		you.smith > 0 and string.format("; Charmed Smith x%d", you.smith) or "")
	W.changed = false
end

function W.open()
	if win ~= nil then
		win:show()
		return
	end
	local rules = { title = "How It Works" }
	for _, r in ipairs(TK.RULES) do
		rules[#rules + 1] = ui.label{ text = r, color = DIM }
	end
	local trinkets = { title = "Trinkets",
		ui.label{ text = "What a material adds to a trinket (compass, goggles, mechanical scarab, puzzle box, pocket watch, top).", color = ACCENT },
		ui.row{ C.ui_number{ id = "tk_trink_w", text = "The trinket's workmanship", value = W.trink_w, min = 1, max = 10, step = 1 },
			ui.label{ text = "Your bags' workmanship is the one on Plan a Piece.", color = DIM, grow = 1 } },
		ui.list{ id = "tk_trink", columns = { { title = "Salvage", width = 14 }, { title = "Gives", width = 28 }, { title = "Minor", grow = 1 }, { title = "Moderate", width = 10 },
			{ title = "Major", width = 8 }, { title = "Minor, Mod. chance", width = 20 }, { title = "Major chance", width = 14 } }, rows = {}, height = 7 } }
	for _, r in ipairs(TK.TRINKET_RULES) do
		trinkets[#trinkets + 1] = ui.label{ text = r, color = DIM }
	end
	win = C.ui_window{ id = "tinker", title = "Tinkering Guide", width = 132, height = 46, resizable = true,
		ui.label{ id = "tk_you", text = "", color = ACCENT },
		ui.tabs{ id = "tk_tabs", selected = 1, grow = 1,
			ui.group{ title = "Salvage",
				ui.row{ ui.choice{ id = "tk_filter", text = "Show", options = FILTERS, value = W.filter },
					ui.label{ text = "Chance: your first tinker on a workmanship 6 piece with a workmanship 10 bag. * Conquest's own.", color = DIM, grow = 1 } },
				ui.list{ id = "tk_salvage", columns = { { title = "Salvage", width = 18 }, { title = "Skill", width = 20 }, { title = "Goes on", width = 13 },
					{ title = "Does", grow = 1 }, { title = "Chance", width = 7 } }, rows = {}, height = 14 },
				ui.label{ id = "tk_salv_picked", text = "Click a salvage above to collect it when looting.", color = ACCENT },
				ui.row{ C.ui_number{ id = "tk_salv_w", text = "Salvage items of workmanship at least", value = TK.loot_w or 7, min = 1, max = 10, step = 1 },
					ui.choice{ id = "tk_salv_to", text = "Into", options = W.INTO, value = W.into } },
				ui.row{ ui.input{ id = "tk_salv_name", text = "New loot file's name", value = "", placeholder = "Void Wand Salvage", grow = 1 } },
				ui.row{ ui.button{ id = "tk_salv_keep", text = "Collect This Salvage When Looting" }, ui.button{ id = "tk_salv_drop", text = "Stop Collecting It" } },
				ui.label{ id = "tk_salv_now", text = "", color = DIM },
				ui.label{ text = "Items of that material are salvaged as they're looted (your Ust makes the bags), and bags of it are kept.", color = DIM } },
			ui.group{ title = "Plan a Piece",
				ui.row{ ui.choice{ id = "tk_piece", text = "Piece", options = piece_names(), value = piece_names()[1], grow = 1 } },
				ui.row{ ui.button{ id = "tk_sel", text = "Plan Selected Item" }, ui.button{ id = "tk_read", text = "Read My Gear" },
					ui.button{ id = "tk_packs", text = "Read My Packs" },
					ui.label{ text = "Selected: any item you click (pack, trade window, ground).", color = DIM, grow = 1 } },
				ui.row{ C.ui_number{ id = "tk_bag", text = "Your bags' workmanship", value = TK.bag_w, min = 1, max = 10, step = 1 },
					C.ui_slider{ id = "tk_stop", text = "Stop below (%)", value = TK.stop, min = 1, max = 100, step = 5 },
					ui.button{ id = "tk_plan_btn", text = "Plan It" } },
				ui.row{ ui.button{ id = "tk_do", text = "Tinker Next Step" }, C.ui_slider{ id = "tk_auto", text = "Go on by itself at or above (%)", value = require("tinkrun").auto, min = 50, max = 100, step = 5 },
					ui.label{ id = "tk_do_said", text = "", color = ACCENT, grow = 1 } },
				ui.label{ id = "tk_note", text = "", color = ACCENT },
				ui.list{ id = "tk_plan", columns = { { title = "#", width = 3 }, { title = "Salvage", width = 16 }, { title = "Does", width = 26 },
					{ title = "Chance", width = 18 }, { title = "Why", grow = 1 } }, rows = {}, height = 12 },
				ui.label{ text = "Red: below your stop. A failed tinker destroys the piece. Below what you set above, it stops and tells you the chance; press again to risk it.", color = DIM } },
			ui.group{ title = "Shopping List",
				ui.label{ text = "The salvage the plan's worthwhile tinkers need, against the full bags you carry.", color = DIM },
				ui.list{ id = "tk_shop", columns = { { title = "Salvage", width = 18 }, { title = "Skill", width = 20 }, { title = "Bags", width = 6 },
					{ title = "You have", width = 18 }, { title = "Still need", grow = 1 } }, rows = {}, height = 8 },
				ui.row{ C.ui_number{ id = "tk_loot_w", text = "Salvage items of workmanship at least", value = 7, min = 1, max = 10, step = 1 },
					ui.button{ id = "tk_keep", text = "Keep This Salvage When Looting" }, ui.button{ id = "tk_keep_off", text = "Stop" } },
				ui.label{ id = "tk_keep_now", text = "", color = ACCENT },
				ui.label{ text = "Loot rules: items of these materials are salvaged (your Ust makes the bags), and bags of them are kept.", color = DIM } },
			ui.group{ title = "Your Gear",
				ui.row{ ui.button{ id = "tk_read2", text = "Read My Gear" },
					ui.button{ id = "tk_packs2", text = "Read My Packs" },
					ui.label{ text = "Which of what you wear (and what's in your packs, once read) is worth tinkering. Lower workmanship is easier to tinker.", color = DIM, grow = 1 } },
				ui.list{ id = "tk_gear", columns = { { title = "Piece", width = 26 }, { title = "Kind", width = 8 }, { title = "Work", width = 5 },
					{ title = "Tinkers", width = 8 }, { title = "Imbued", width = 7 }, { title = "OD", width = 5 }, { title = "Verdict", width = 15 }, { title = "Why", grow = 1 } }, rows = {}, height = 14 } },
			ui.group(trinkets), ui.group(rules) },
	}
	win:show()
	W.changed = true
	if GB.worn == nil then
		C.spawn("tinker", function() GB.read(); W.changed = true end)
	end
end

local function read_gear()
	C.spawn("tinker", function()
		GB.read()
		W.changed = true
	end)
end

-- An item appraised: { name, class, ints, floats }, or nil and why. Inside a task.
local function appraised(id, name, class)
	local ok, a = pawait(act.appraise(id))
	if not ok or type(a) ~= "table" then
		return nil, tostring(a)
	end
	return { id = id, name = name or "?", class = class, ints = a.ints or {}, floats = a.floats or {} }
end
-- The weapons, wands and armor in your packs (not worn), appraised. Inside a task.
function W.read_packs()
	local me = game.player.id
	local out = {}
	for _, it in ipairs(game.inventory.items()) do
		if (it.wielder == nil or it.wielder ~= me) and tinkerable(TK.facts({ class = it.class, ints = { [28] = 1 } }).kind) then
			local a = appraised(it.id, it.name, it.class)
			if a ~= nil then
				out[#out + 1] = a
			end
		end
	end
	W.pack = out
	W.note = string.format("%d weapon%s, wand%s and armor in your packs read. Pick one under Piece.", #out, #out == 1 and "" or "s", #out == 1 and "" or "s")
	W.changed = true
end
-- The item selected in the game (in your pack, on the ground, in a trade window), planned. Inside a task.
function W.plan_selected()
	local o = game.selection()
	if o == nil then
		W.note = "Select the item in the game first (click it in your pack, a trade window, or on the ground)."
		W.changed = true
		return
	end
	local a, why = appraised(o.id, o.name, o.class)
	if a == nil then
		W.note = "Couldn't examine " .. tostring(o.name) .. ": " .. tostring(why)
		W.changed = true
		return
	end
	if not tinkerable(TK.facts(a).kind) then
		W.note = tostring(o.name) .. " isn't a weapon, wand or armor: nothing to tinker."
		W.changed = true
		return
	end
	-- The newest selected first, and planned at once.
	for i = #W.chosen, 1, -1 do
		if W.chosen[i].id == o.id then
			table.remove(W.chosen, i)
		end
	end
	table.insert(W.chosen, 1, a)
	W.picked = 1
	W.plan()
end

function W.clicked(e)
	if e.window ~= "tinker" then
		return false
	end
	local id = e.id
	if id == "tk_read" or id == "tk_read2" then
		read_gear()
	elseif id == "tk_sel" then
		C.spawn("tinker", W.plan_selected)
	elseif id == "tk_packs" or id == "tk_packs2" then
		C.spawn("tinker", W.read_packs)
	elseif id == "tk_plan_btn" then
		C.spawn("tinker", W.plan)
	elseif id == "tk_do" then
		local TR = require("tinkrun")
		TR.tell = function() W.changed = true end
		if TR.running then
			TR.run()
		elseif W.piece == nil or W.steps == nil or #W.steps == 0 then
			C.say("Tinkering: pick a piece and press Plan It first.")
		elseif W.piece.id == nil or W.piece.where == "worn" then
			C.say("Tinkering: that's a piece you wear. Take it off, press Read My Packs, and plan it from there.")
		else
			-- (Planned anew after, from how the piece stands then.)
			TR.run(W.steps, W.piece, function() W.changed = true end)
		end
	elseif id == "tk_keep" then
		local mats = {}
		for _, r in ipairs(W.shop or {}) do
			-- (Foolproof bags are bought, not salvaged.)
			if r.salvage.mat > 0 then
				mats[#mats + 1] = r.salvage.mat
			end
		end
		if #mats == 0 then
			C.say("Tinkering: plan a piece first; the salvage its plan needs is what gets kept.")
		else
			-- Added to what's collected already (Onyx picked on the Salvage page stays).
			for _, m in ipairs(TK.wanted_mats()) do
				local have = false
				for _, x in ipairs(mats) do
					have = have or x == m
				end
				if not have then
					mats[#mats + 1] = m
				end
			end
			TK.set_wanted(mats)
			local LX = require("loot")
			LX.numbers.tinksalv = TK.loot_w or 7
			LX.set_tick("tinksalv", true)
			C.say("Tinkering: your loot file now salvages and keeps %d kind%s of salvage for the plan.", #mats, #mats == 1 and "" or "s")
			W.combine_for(mats)
		end
		W.changed = true
	elseif id == "tk_salv_keep" then
		W.collect(true)
	elseif id == "tk_salv_drop" then
		W.collect(false)
	elseif id == "tk_keep_off" then
		TK.set_wanted({})
		require("loot").set_tick("tinksalv", false)
		W.changed = true
	else
		return false
	end
	return true
end

function W.change(e)
	if e.window ~= "tinker" then
		return false
	end
	if e.id == "tk_filter" then
		W.filter = e.value
	elseif e.id == "tk_piece" then
		W.picked = tonumber(string.match(tostring(e.value or ""), "^(%d+)%.")) or 1
	elseif e.id == "tk_bag" then
		TK.bag_w = tonumber(e.value) or TK.bag_w
	elseif e.id == "tk_trink_w" then
		W.trink_w = tonumber(e.value) or 6
	elseif e.id == "tk_stop" then
		TK.stop = tonumber(e.value) or TK.stop
	elseif e.id == "tk_auto" then
		require("tinkrun").auto = tonumber(e.value) or 100
	elseif e.id == "tk_loot_w" or e.id == "tk_salv_w" then
		TK.loot_w = tonumber(e.value) or 7
	elseif e.id == "tk_salv_to" then
		W.into = e.value
	elseif e.id == "tk_salv_name" then
		W.new_name = tostring(e.value or "")
		return true
	else
		return false
	end
	W.changed = true
	return true
end

-- Salvage collected is combined into full bags (a tinker takes a full one): Tank's Combine salvage bags turned on,
-- the loot file given ranges for the material where it has none, and an Ust looked for (Tank pours bags together
-- with it). Says only what it changed or what's missing.
function W.combine_for(mats)
	local T = require("tank")
	C.spawn("tinker combine", function()
		local said = {}
		if T.values.CombineSalvage ~= true then
			T.set("CombineSalvage", true)
			said[#said + 1] = "Combine salvage bags turned on (Loot tab, Your pack)"
		end
		-- (After the loot tick's own save: the file may be being read again.)
		task.sleep(2500)
		local ok, r
		for _ = 1, 5 do
			ok, r = T.ask("bb_loot", { what = "combine", mats = mats })
			if ok or not string.find(tostring(r), "being read", 1, true) then
				break
			end
			task.sleep(1500)
		end
		if ok and r == "made" then
			said[#said + 1] = "your loot file now combines bags by workmanship 1-6, 7, 8, 9 and 10 (it had no ranges)"
		elseif ok and r == "added" then
			said[#said + 1] = "your loot file now has combine ranges for it (1-6, 7, 8, 9, 10)"
		elseif not ok then
			said[#said + 1] = "couldn't add combine ranges to your loot file: " .. tostring(r)
		end
		local ust = false
		for _, it in ipairs(game.inventory.items()) do
			ust = ust or it.name == "Ust"
		end
		if not ust then
			said[#said + 1] = "no Ust in your pack: Tank needs one to salvage and to combine bags"
		end
		if #said > 0 then
			C.say("Tinkering: %s.", table.concat(said, "; "))
		end
	end)
end

-- A salvage clicked on the Salvage page.
function W.selected(e)
	if e.window ~= "tinker" or e.id ~= "tk_salvage" then
		return false
	end
	W.salv_pick = (W.salv_shown or {})[e.rows and e.rows[1] or 0]
	W.changed = true
	return true
end

-- The materials wanted, with `mat` added or taken out.
local function with(mat, on)
	local out = {}
	for _, m in ipairs(TK.wanted_mats()) do
		if m ~= mat then
			out[#out + 1] = m
		end
	end
	if on then
		out[#out + 1] = mat
	end
	return out
end

-- The picked salvage collected when looting (or no longer): its rules in the loot file in use, or in a new one.
function W.collect(on)
	local e = W.salv_pick
	if e == nil then
		C.say("Tinkering: click a salvage in the list first.")
		return
	elseif e.mat <= 0 then
		C.say("Tinkering: %s comes as a foolproof bag you buy; there's no salvage of it to collect.", e.name)
		return
	end
	local LX, T = require("loot"), require("tank")
	local function put()
		local mats = with(e.mat, on)
		TK.set_wanted(mats)
		LX.numbers.tinksalv = TK.loot_w or 7
		LX.set_tick("tinksalv", #mats > 0)
		W.changed = true
		if on then
			W.combine_for({ e.mat })
		end
	end
	if not on or W.into ~= W.INTO[2] then
		if on and tostring(T.values.LootProfile or "") == "" then
			C.say("Tinkering: no loot file is in use. Choose \"%s\" and type its name, or pick a loot file on the Loot tab.", W.INTO[2])
			return
		end
		put()
		C.say("Tinkering: %s %s, workmanship %d and up (loot file %s).", e.name, on and "is collected when looting" or "is no longer collected",
			TK.loot_w or 7, tostring(T.values.LootProfile))
		return
	end
	local name = string.match(W.new_name or "", "^%s*(.-)%s*$")
	if name == "" then
		C.say("Tinkering: type the new loot file's name first.")
		return
	end
	C.spawn("tinker", function()
		local ok, said
		if tostring(T.values.LootProfile or "") ~= "" then
			-- A copy of the file in use, then used: everything it keeps, and this salvage too.
			ok, said = T.ask("bb_loot", { what = "save_as", to = name })
		else
			local rules = TK.loot_rules({ e.mat }, TK.loot_w or 7)
			for _, r in ipairs(rules) do
				-- (Named as the loot tick's own, so the tick's rules take their place.)
				r.name = "[BB] Salvage for my tinkering plan"
			end
			ok, said = T.ask("bb_loot", { what = "create", to = name, rules = rules })
			if ok then
				ok, said = false, "Tank did not finish making it"
				for _ = 1, 120 do
					task.sleep(500)
					local asked, st = T.ask("bb_loot", { what = "made" })
					if asked and type(st) == "table" and st.done then
						ok, said = st.ok, st.said
						break
					end
				end
			end
		end
		if not ok then
			C.say("Tinkering: couldn't make %s: %s.", name, tostring(said))
			return
		end
		C.ask_tank()
		T.changed = true
		-- (The new file is read by Tank before the rules go in.)
		task.sleep(1500)
		put()
		C.say("Tinkering: now using loot file %s, and %s is collected in it, workmanship %d and up.", name, e.name, TK.loot_w or 7)
	end)
end

function W.closed(e)
	if e.window == "tinker" then
		win = nil
	end
end

function W.tick()
	-- (The Gear Builder's reading, when it changes: its status line says so.)
	if win ~= nil and (W.changed or GB.status ~= W.gb_status) then
		W.gb_status = GB.status
		W.refresh()
	end
end

return W
