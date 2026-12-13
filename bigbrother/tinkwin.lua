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
	for _, s in ipairs(TK.SALVAGE) do
		local e = TK.salvage(s[1])
		local want = FILTER_ON[W.filter]
		if want == nil or want[e.on] then
			local chance = "-"
			if e.skill ~= "" and e.on ~= "none" then
				chance = pct((TK.chance(you[e.skill] or 0, e.mat, 6, 10, 0, e.imbue ~= nil, you.lum, you.smith)))
			end
			rows[#rows + 1] = { e.name .. (e.conquest and " *" or ""), e.skill ~= "" and e.skill or "-", ON_WORDS[e.on] or e.on, e.does, chance }
		end
	end
	return rows
end

-- The pieces you wear, as the Gear Builder read them.
local function pieces()
	local out = {}
	for _, it in ipairs(GB.worn or {}) do
		local f = TK.facts(it)
		if f.kind == "armor" or f.kind == "melee" or f.kind == "missile" or f.kind == "caster" then
			out[#out + 1] = f
		end
	end
	return out
end
local function piece_names()
	local names = {}
	for i, f in ipairs(pieces()) do
		names[#names + 1] = string.format("%d. %s", i, f.name)
	end
	if #names == 0 then
		names[1] = "(press Read My Gear)"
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
		W.steps, W.note = {}, "Read your gear first (Read My Gear), then pick a piece."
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
		rows[#rows + 1] = { f.name, f.kind or "?", f.work and string.format("%.1f", f.work) or "?", string.format("%d / 20", f.done),
			f.imbued and "yes" or "no", f.od and ("OD" .. f.od) or "", { text = verdict, color = verdict == "Good to tinker" and GOOD or verdict == "Careful" and BAD or DIM }, why }
	end
	return rows
end

function W.refresh()
	if win == nil then
		return
	end
	node("tk_salvage").rows = W.salvage_rows()
	node("tk_plan").rows = W.plan_rows()
	node("tk_shop").rows = W.shop_rows()
	node("tk_gear").rows = W.gear_rows()
	node("tk_note").text = W.note or "Pick a piece you wear, then Plan It."
	node("tk_piece").options = piece_names()
	local mats = TK.wanted_mats()
	local names = {}
	for _, m in ipairs(mats) do
		names[#names + 1] = (TK.salvage(m) or { name = "?" }).name
	end
	node("tk_keep_now").text = #names > 0 and ("Kept when looting: " .. table.concat(names, ", ")) or "No salvage kept for tinkering yet."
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
	win = ui.window{ id = "tinker", title = "Tinkering Guide", width = 132, height = 46, resizable = true,
		ui.label{ id = "tk_you", text = "", color = ACCENT },
		ui.tabs{ id = "tk_tabs", selected = 1, grow = 1,
			ui.group{ title = "Salvage",
				ui.row{ ui.choice{ id = "tk_filter", text = "Show", options = FILTERS, value = W.filter },
					ui.label{ text = "Chance: your first tinker on a workmanship 6 piece with a workmanship 10 bag. * Conquest's own.", color = DIM, grow = 1 } },
				ui.list{ id = "tk_salvage", columns = { { title = "Salvage", width = 18 }, { title = "Skill", width = 20 }, { title = "Goes on", width = 13 },
					{ title = "Does", grow = 1 }, { title = "Chance", width = 7 } }, rows = {}, height = 16 } },
			ui.group{ title = "Plan a Piece",
				ui.row{ ui.choice{ id = "tk_piece", text = "Piece", options = piece_names(), value = piece_names()[1], grow = 1 },
					ui.button{ id = "tk_read", text = "Read My Gear" } },
				ui.row{ ui.number{ id = "tk_bag", text = "Your bags' workmanship", value = TK.bag_w, min = 1, max = 10, step = 1 },
					ui.number{ id = "tk_stop", text = "Stop below (%)", value = TK.stop, min = 1, max = 100, step = 5 },
					ui.button{ id = "tk_plan_btn", text = "Plan It" } },
				ui.label{ id = "tk_note", text = "", color = ACCENT },
				ui.list{ id = "tk_plan", columns = { { title = "#", width = 3 }, { title = "Salvage", width = 16 }, { title = "Does", width = 26 },
					{ title = "Chance", width = 18 }, { title = "Why", grow = 1 } }, rows = {}, height = 12 },
				ui.label{ text = "Red: below your stop. A failed tinker destroys the piece. Apply each bag yourself, and check the game's own chance first.", color = DIM } },
			ui.group{ title = "Shopping List",
				ui.label{ text = "The salvage the plan's worthwhile tinkers need, against the full bags you carry.", color = DIM },
				ui.list{ id = "tk_shop", columns = { { title = "Salvage", width = 18 }, { title = "Skill", width = 20 }, { title = "Bags", width = 6 },
					{ title = "You have", width = 18 }, { title = "Still need", grow = 1 } }, rows = {}, height = 8 },
				ui.row{ ui.number{ id = "tk_loot_w", text = "Salvage items of workmanship at least", value = 7, min = 1, max = 10, step = 1 },
					ui.button{ id = "tk_keep", text = "Keep This Salvage When Looting" }, ui.button{ id = "tk_keep_off", text = "Stop" } },
				ui.label{ id = "tk_keep_now", text = "", color = ACCENT },
				ui.label{ text = "Loot rules: items of these materials are salvaged (your Ust makes the bags), and bags of them are kept.", color = DIM } },
			ui.group{ title = "Your Gear",
				ui.row{ ui.button{ id = "tk_read2", text = "Read My Gear" },
					ui.label{ text = "Which of what you wear is worth tinkering. Lower workmanship is easier to tinker.", color = DIM, grow = 1 } },
				ui.list{ id = "tk_gear", columns = { { title = "Piece", width = 26 }, { title = "Kind", width = 8 }, { title = "Work", width = 5 },
					{ title = "Tinkers", width = 8 }, { title = "Imbued", width = 7 }, { title = "OD", width = 5 }, { title = "Verdict", width = 15 }, { title = "Why", grow = 1 } }, rows = {}, height = 14 } },
			ui.group(rules) },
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

function W.clicked(e)
	if e.window ~= "tinker" then
		return false
	end
	local id = e.id
	if id == "tk_read" or id == "tk_read2" then
		read_gear()
	elseif id == "tk_plan_btn" then
		C.spawn("tinker", W.plan)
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
			TK.set_wanted(mats)
			local LX = require("loot")
			LX.numbers.tinksalv = TK.loot_w or 7
			LX.set_tick("tinksalv", true)
			C.say("Tinkering: your loot file now salvages and keeps %d kind%s of salvage for the plan.", #mats, #mats == 1 and "" or "s")
		end
		W.changed = true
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
	elseif e.id == "tk_stop" then
		TK.stop = tonumber(e.value) or TK.stop
	elseif e.id == "tk_loot_w" then
		TK.loot_w = tonumber(e.value) or 7
	else
		return false
	end
	W.changed = true
	return true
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
