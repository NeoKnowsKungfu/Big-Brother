-- Slow-PC test mode, part two: Big Brother on a full-size character (run by t2.lua after its own tests, with
-- BUDGET=1). A level 300 character: 1,122 spells, 150 enchantments, 300 items, a /myquests list of 600 quests. Every
-- page is opened, the quest list read, Go There searched, the society page and Collect Logs used: each step metered.
print("== full-size character")
local before = #BUD.over

-- The real package files (places.txt is 384 KB), each read charged by its size.
local ofiles = files.package
files.package = function(p)
	local f = io.open(ROOT .. "/bigbrother/" .. p, "rb")
	if not f then return nil end
	local t = f:read("a"); f:close()
	BUD.host(#t * 1e-6)
	return t
end
-- 1,122 spells (big reads charged per spell, as the player's PC takes them).
local BOOK = {}
for i = 1, 1122 do BOOK[i] = { id = 10000 + i, name = (i % 7 == 0) and ("Incantation of Filler " .. i) or ("Filler Spell " .. i .. " VI"), level = 6, school = 4, category = i } end
for _, n in ipairs({ "Calming Gaze", "Adja's Boon", "Meditative Trance", "Corrosion VII", "Incantation of Corruption" }) do BOOK[#BOOK + 1] = { id = 20000 + #BOOK, name = n, level = 7 } end
local oknown = magic.known
magic.known = function(a, b)
	a = a or 1
	local last = b and math.min(#BOOK, a + b - 1) or #BOOK
	local o = {}
	for i = a, last do o[#o + 1] = BOOK[i] end
	BUD.host(0.02 + 0.012 * #o)
	return o
end
-- 150 enchantments.
local ENCH = {}
for i = 1, 150 do ENCH[i] = { name = "Incantation of Filler " .. (i * 7), spell = 10000 + i * 7, category = i * 7, remaining = 1200 + i, beneficial = true } end
ME.enchantments = ENCH
-- 300 items.
for i = 1, 300 do INV["Filler Item " .. i] = 1 end
-- A /myquests list of 600 quests, as the server sends it (one chat line each).
local t = os.time()
for i = 1, 600 do
	fire("chat.line", { text = string.format('bigquest%03d - %d solves (%d)"Quest number %d of a long list" -1 72000', i, i % 5 + 1, t - i * 97, i), kind = "system" })
end
pump(5)
-- Logging in again: everything Big Brother reads at the start.
fire("session.login"); pump(30)
-- Every page, and every Conquest page.
for p = 1, 13 do pcall(function() WIN.main.tabs.selected = p end); pump(3) end
for p = 1, 6 do pcall(function() WIN.main.cq_tabs.selected = p end); pump(3) end
-- Go There searches (places.txt).
for _, w in ipairs({ "drocogst", "commendations officer", "zaikhal", "lifestone", "portal" }) do
	fire("ui.changed", { id = "coords", value = w }); pump(3)
end
-- People and places looked up by name (stronghold officers, quest-script NPCs, walkthrough people).
task.spawn(function()
	local SOb, QSb, RQb = require("society"), require("qscript"), require("retail")
	for _, n in ipairs({ "Commendations Officer", "Promotions Officer", "Aldoro di Belleforte" }) do
		SOb.place_of(n, { name = "Radiant Blood", tag = "RB" })
		task.sleep(0)
	end
	for _, n in ipairs({ "Jawaq ibn Janath", "Rheda the Watcher", "Jondor Torgren", "Nobody Of That Name" }) do
		QSb.npc_place(n); RQb.person_place(n); task.sleep(0)
	end
end)
pump(10)
-- Find a quest, a setting.
fire("ui.changed", { id = "rq_find", value = "shadow" }); pump(3)
fire("ui.changed", { id = "search_q", value = "buff" }); pump(3)
-- Collect Logs.
pcall(function() fire("ui.clicked", { id = "collect_logs" }) end); pump(20)
magic.known = oknown
files.package = ofiles
print(string.format("== full-size character: %d entries over the budget", #BUD.over - before))
