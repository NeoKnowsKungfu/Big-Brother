-- Stalk Me Mode: a player who tells you the word is told where you are (map coordinates, and the dungeon you
-- are in or the town or dungeon you are near), if Stalk Me Mode lets that player ask.

local C = require("core")
local SK = {}

SK.WHO = { "fellowship only", "fellowship and allegiance", "only the names I list", "anyone" }
local COOLDOWN = 30      -- seconds before the same player is answered again
local NEAR = 3           -- map units: within this of a town or dungeon is "near" it
local UNIT = 240         -- metres to a map unit

-- Names heard on allegiance chat: in your allegiance.
local allegiance = {}
local asked = {}
SK.answered = {}

local function low(s)
	return string.lower(tostring(s or ""))
end

-- The names typed in Stalk Me Mode's box, split by commas, in lower case.
function SK.names()
	local out = {}
	for n in string.gmatch(tostring(C.S.stalk_names or ""), "[^,;]+") do
		n = string.match(n, "^%s*(.-)%s*$")
		if n ~= "" then
			out[low(n)] = true
		end
	end
	return out
end

local function in_fellowship(name)
	local f = game.player.fellowship
	for _, m in ipairs(f and f.members or {}) do
		if low(m.name) == low(name) then
			return true
		end
	end
	return false
end

-- In your allegiance: your monarch, patron or a vassal (where Pyreal gives them), or heard on allegiance chat.
local function in_allegiance(name)
	if allegiance[low(name)] then
		return true
	end
	local ok, al = pcall(function() return game.player.allegiance end)
	if not ok or type(al) ~= "table" then
		return false
	end
	for _, k in ipairs({ "monarch", "patron" }) do
		local p = al[k]
		if type(p) == "table" and low(p.name) == low(name) or type(p) == "string" and low(p) == low(name) then
			return true
		end
	end
	for _, k in ipairs({ "vassals", "members" }) do
		for _, p in ipairs(type(al[k]) == "table" and al[k] or {}) do
			if low(type(p) == "table" and p.name or p) == low(name) then
				return true
			end
		end
	end
	return false
end

-- May this player ask? The names in the box always may.
function SK.allowed(name)
	if SK.names()[low(name)] then
		return true
	end
	local who = C.S.stalk_who
	if who == "anyone" then
		return true
	elseif who == "only the names I list" then
		return false
	elseif who == "fellowship and allegiance" then
		return in_fellowship(name) or in_allegiance(name)
	end
	return in_fellowship(name)
end

-- Towns, dungeons and lifestones from places.txt, read once, a little at a time: { name, kind, ns, ew } outdoors,
-- and the dungeons by landblock.
local spots, dungeons = nil, nil
local function read_places()
	if spots ~= nil then
		return
	end
	local s, d = {}, {}
	-- A dungeon's entrance by its name, and the landblocks of people and things "in" it, to tie each to it.
	local by_name, inside = {}, {}
	-- Landblocks with places indoors that are on the map (Erik Festus, 59.8S 87.8W): a town's buildings.
	local building = {}
	local all = require("places").text()
	for line in string.gmatch(all, "[^\n]+") do
		C.breathe(1)
		local name, kind, where, spot, map = string.match(line, "^[^\t]*\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
		local cell = tonumber(string.match(spot or "", "^(%d+)"))
		if kind == "Town" or kind == "Dungeon" then
			local ns, ew = string.match(map or "", "^(%S+) (%S+)$")
			ns, ew = tonumber(ns), tonumber(ew)
			if ns ~= nil then
				s[#s + 1] = { name = name, kind = kind, ns = ns, ew = ew }
			end
			local c, x, y, z = string.match(spot or "", "^(%d+) (%S+) (%S+) (%S+)$")
			-- (An entrance indoors is a building's, as the Mhoire Armory's in the Graveyard: kept too.)
			local entry = { name = name, ns = ns, ew = ew,
				at = c and { cell = tonumber(c), x = tonumber(x), y = tonumber(y), z = tonumber(z) } or nil }
			if kind == "Dungeon" and ns ~= nil then
				by_name[string.lower(name)] = by_name[string.lower(name)] or entry
			end
			if kind == "Dungeon" and cell ~= nil and cell % 0x10000 >= 0x100 then
				local b = math.floor(cell / 0x10000)
				d[b] = d[b] or entry
			end
		elseif cell ~= nil and cell % 0x10000 >= 0x100 and string.match(map or "", "^%-?%d") then
			building[math.floor(cell / 0x10000)] = true
		elseif cell ~= nil and cell % 0x10000 >= 0x100 and where ~= nil then
			-- "Drocogst ... in Radiant Blood Stronghold": the Stronghold is that landblock.
			local dn = string.match(where, "^in (.+)$")
			if dn ~= nil then
				inside[#inside + 1] = { b = math.floor(cell / 0x10000), dn = string.lower(dn) }
			end
		end
	end
	for _, it in ipairs(inside) do
		if d[it.b] == nil and by_name[it.dn] ~= nil then
			d[it.b] = by_name[it.dn]
		end
	end
	-- Each dungeon's inside from the game's portals (Tusker Lodge is 0x5749). Without it a trip into a dungeon never
	-- entered went by the learned portal whose drop looked nearest: the Male Tusker step went back into Tusker
	-- Burrow (0x5748, next to it by number).
	local okd, dtext = pcall(function() return files.package("dungeonblocks.txt") end)
	for line in string.gmatch(okd and dtext or "", "[^\n]+") do
		C.breathe(1)
		local hex, dn = string.match(line, "^(%x%x%x%x)\t(.+)$")
		local b = hex and tonumber(hex, 16) or nil
		if b ~= nil and d[b] == nil and by_name[string.lower(dn)] ~= nil then
			d[b] = by_name[string.lower(dn)]
		end
	end
	spots, dungeons, SK.buildings = s, d, building
end

-- The dungeon a landblock holds ({ name, ns, ew } of its entrance), false when it holds none, or nil while the
-- places are still being read.
-- Whether a landblock's indoor places are a town's buildings (walked into, not entered by a portal). Ayan Baqur's
-- block has a building with a portal into Colossus Foundry, and Erik Festus in another: every trip to him set off
-- to "go in by Colossus Foundry's entrance", round and round. (BigBrother.)
function SK.is_building(block)
	return SK.buildings ~= nil and SK.buildings[block] == true
end
function SK.dungeon_of(block)
	if dungeons == nil then
		return nil
	end
	return dungeons[block] or false
end
C.spawn("stalk", read_places)

-- The town named `word` ("Ayan Baqur"), as { name, ns, ew }; nil when there's none, or the places aren't read yet.
-- Towns the place list doesn't have.
local MORE_TOWNS = { { name = "Ayan Baqur", kind = "Town", ns = -59.9, ew = -88.0 } }
function SK.town_named(word)
	if spots == nil or word == nil then
		return nil
	end
	word = string.lower(word)
	for _, list in ipairs({ spots, MORE_TOWNS }) do
		for _, s in ipairs(list) do
			if s.kind == "Town" and string.lower(s.name) == word then
				return s
			end
		end
	end
	-- The Town Network's towns ("Al-Jalima Portal").
	for _, tw in ipairs(require("towns")) do
		if string.lower((string.gsub(tw[1], " Portal$", ""))) == word then
			return { name = tw[1], kind = "Town", ns = tw[2], ew = tw[3] }
		end
	end
	return nil
end

local function map(ns, ew)
	return string.format("%.1f%s, %.1f%s", math.abs(ns), ns >= 0 and "N" or "S", math.abs(ew), ew >= 0 and "E" or "W")
end

-- Where the character is, in words: "in Mosswart Hideout (entrance 72.7S, 90.7E)", or "42.1N, 33.7E, near Holtburg".
-- Where a place is in words (default: where you stand now).
function SK.where(p)
	p = p or game.player.position
	if p == nil or p.cell == nil then
		return "somewhere I can't read right now"
	end
	read_places()
	local block = math.floor(p.cell / 0x10000)
	if p.cell % 0x10000 >= 0x100 then
		local dg = dungeons[block]
		if dg ~= nil then
			return "in " .. dg.name .. (dg.ns ~= nil and (" (entrance " .. map(dg.ns, dg.ew) .. ")") or "")
		end
		-- Not in the list: through the last portal taken, when it led to this landblock.
		local okp, t = pcall(function() return require("portals").through() end)
		if okp and t ~= nil and type(t.to) == "table" and t.to.cell ~= nil and math.floor(t.to.cell / 0x10000) == block then
			local name = string.gsub(tostring(t.name or "a portal"), "^Portal to ", "")
			return "in " .. name .. " (I came in through its portal)"
		end
		return "indoors, in a building or a dungeon I don't know the name of"
	end
	local ns = (block % 0x100) * 192 / UNIT + (p.y or 0) / UNIT - 101.95
	local ew = math.floor(block / 0x100) * 192 / UNIT + (p.x or 0) / UNIT - 101.95
	local best, bd = nil, NEAR
	for _, s in ipairs(spots) do
		C.breathe(0.2)
		local dd = math.sqrt((s.ns - ns) ^ 2 + (s.ew - ew) ^ 2)
		if dd < bd or dd == bd and best ~= nil and s.kind == "Town" then
			best, bd = s, dd
		end
	end
	return map(ns, ew) .. (best ~= nil and (", near " .. best.name) or "")
end

-- A tell's sender and words, or nil (the name may come wrapped in the chat's clickable tag).
function SK.tell_of(text)
	text = string.gsub(tostring(text or ""), "<Tell:[^>]*>", "")
	text = string.gsub(text, "<\\Tell>", "")
	return string.match(text, '^%s*%+?(.-) tells you, "(.*)"')
end

-- The tell is the word (alone, or with other words around it, case aside).
function SK.asks(words)
	local w = low(C.S.stalk_word)
	if w == "" then
		return false
	end
	words = " " .. string.gsub(low(words), "[^%w']+", " ") .. " "
	return string.find(words, " " .. string.gsub(w, "[^%w']+", " ") .. " ", 1, true) ~= nil
end

C.on("chat.line", function(e)
	if not C.loaded or e.kind == nil then
		return
	end
	if e.kind == "allegiance" then
		local n = string.match(string.gsub(tostring(e.text or ""), "<[^>]*>", ""), "^%s*%[?[^%]]*%]?%s*(.-) says,")
		if n ~= nil and n ~= "" then
			allegiance[low(n)] = true
		end
		return
	end
	if e.kind ~= "tell" then
		return
	end
	local name, words = SK.tell_of(e.text)
	if name == nil then
		return
	end
	local report = require("reportin").asks(words)
	if report ~= nil and C.S.report_on ~= true or report == nil and (not C.S.stalk_on or not SK.asks(words) or SK.ours(words)) then
		if report ~= nil then
			C.info("Report in: %s asked, and it's off (Settings, Stalk Me Mode).", name)
		end
		return
	end
	if not SK.allowed(name) then
		C.info(report and "Report in: %s asked and isn't allowed to (%s)." or "Stalk Me Mode: %s asked where you are and isn't allowed to (%s).", name, tostring(C.S.stalk_who))
		return
	end
	local now, key = os.time(), low(name) .. (report or "")
	if now < (asked[key] or 0) then
		return
	end
	asked[key] = now + COOLDOWN
	if report ~= nil then
		C.spawn("report in", function()
			task.sleep(0)
			for _, l in ipairs(require("reportin").lines(report == "long")) do
				C.type(string.format("/tell %s, %s", name, l))
			end
			C.say("Report in: told %s how your session goes%s.", name, report == "long" and ", in full" or "")
		end)
		return
	end
	C.spawn("stalk", function()
		task.sleep(0)
		local ok, where = pcall(SK.where)
		where = ok and where or "somewhere I can't read right now"
		C.type(string.format("/tell %s, I'm %s.", name, where))
		if C.S.stalk_way ~= false then
			C.type(string.format("/tell %s, %s", name, SK.way_line()))
		end
		table.insert(SK.answered, 1, { name = name, at = os.date("%H:%M"), where = where })
		while #SK.answered > 5 do
			table.remove(SK.answered)
		end
		C.say("Stalk Me Mode: told %s you are %s.", name, where)
	end)
end)
-- The way to you from the Marketplace, as it's told. Inside a task.
local WAY = "To me from the MP: "
function SK.way_line()
	local ok, w, why = pcall(function() return require("wayto").words() end)
	if ok and w ~= nil then
		return WAY .. w .. "."
	end
	return WAY .. "no way I can give you (" .. (ok and why or "couldn't work it out") .. ")."
end
-- An answer of another Big Brother's, never answered in turn (your word could be one in it).
function SK.ours(words)
	return string.sub(tostring(words or ""), 1, #WAY) == WAY or string.sub(tostring(words or ""), 1, 5) == "[BB] "
end

return SK
