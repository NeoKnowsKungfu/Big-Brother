-- Every other Tank setting: what Tank's own window has that the tabs don't, in a window of Big Brother's, so Tank's
-- window is never needed. The controls are the Hunt tab's kind (tank.lua's pages): changed here, sent to Tank the
-- same way; shown from Tank's values as Big Brother last read them.

local C = require("core")
local T = require("tank")
local TM = {}

local DIM = "#A8A29A"
-- Each tab: its title, the pages of tank.lua it shows, and a line about it.
TM.TABS = {
	{ "Fighting", { "fight_more" }, "Weapon names: leave them empty for what Use Selected Wand and the Monsters list (Hunt tab) say." },
	{ "Pets", { "pets_more" }, "Summon pets and when: Hunt tab, Pets." },
	{ "Navigation", { "nav_more" }, "Routes: Nav tab." },
	{ "Looting", { "loot_more" }, "The loot file and what's kept: Loot tab." },
	{ "Vitals", { "vitals_more" }, "When to heal and rest: Settings tab." },
	{ "Buffs", { "buffs_more" }, "Which buffs, and their levels: Buffs tab." },
	{ "Stopping", { "stop" }, "What happens when you die: Hunt tab, When you die." },
	{ "Vendor", { "vendor" }, "Tank's own vendor trips (Sell rules, its buy list), when When your pack is full says vendor. Big Brother's restocking is on the Supplies tab." },
}

local win, shown, at = nil, {}, -100
local function set(id, key, value, mark)
	local k = id .. "." .. key
	if mark == nil then
		mark = value
	end
	if win == nil or shown[k] == mark then
		return
	end
	local got, n = pcall(win.get, win, id)
	if got and n ~= nil then
		shown[k] = mark
		n[key] = value
	end
end

function TM.open()
	if win ~= nil then
		win:show()
		return
	end
	local pages = {}
	for _, t in ipairs(TM.TABS) do
		local g = { title = t[1] }
		for _, page in ipairs(t[2]) do
			for _, n in ipairs(T.nodes(page)) do
				g[#g + 1] = n
			end
		end
		g[#g + 1] = ui.label{ text = t[3], color = DIM }
		pages[#pages + 1] = ui.group(g)
	end
	pages.id, pages.grow = "tm_tabs", 1
	shown = {}
	win = C.ui_window{ id = "tankmore", title = "Every Other Tank Setting", width = 90, height = 40, resizable = true,
		ui.tabs(pages),
		ui.label{ text = "Changes go to Tank at once, as on Big Brother's tabs.", color = DIM } }
	T.show(set)
	win:show()
end

-- A change of one of its controls shown by itself (the number beside a slider, say).
function TM.mark(id, value)
	shown[id .. ".value"] = value
end

function TM.closed(e)
	if e.window == "tankmore" then
		win = nil
	end
end

-- Kept up to date with Tank's values while open.
function TM.tick()
	if win == nil or os.clock() - at < 2 then
		return
	end
	at = os.clock()
	T.show(set)
end

return TM
