-- The server's dailies: when each can be done again (read out of /myquests), who to see, and going there.

local C = require("core")
local R = require("restock")
local G = require("guide")
local Q = { status = "Press Read Timers", chosen = nil }

local HOUR, DAY = 3600, 86400
local SHORTEST, LONGEST = HOUR, 30 * DAY

-- What the Conquest wiki says of its dailies. `words`: any of them in the server's name for a quest makes
-- it that one. Each player adds the rest: whom to see and where to hunt, from the window.
Q.KNOWN = {
	{ key = "aimaru", name = "Aimaru Fort: Darshmaul", words = { "darshmaul", "aimaru", "vovran" }, hours = 20,
		who = "Vovran of the Web, Shoushi 33.4S 72.8E", npc = { ns = -33.4, ew = 72.8 }, spot = { ns = -34.1, ew = 80.7 } },
	{ key = "icegiants", name = "Ice Giants kill task", words = { "icegiant", "ice_giant" }, hours = 100, who = "" },
	-- (Your /myquests: apstipendtimer every 6 days, stipendtimer every 4; the first is Anti Parazi's. Listed first, so
	-- "apstipendtimer" is not taken for the other.)
	{ key = "stipend1", name = "Stipend: Anti Parazi (6 days)", words = { "apstipend", "parazi" }, hours = 144, who = "Anti Parazi, Marketplace 2nd floor", market = true, person = "Parazi" },
	{ key = "stipend2", name = "Stipend: Monroe (4 days)", words = { "stipendtimer", "monroe" }, hours = 96, who = "Monroe, Marketplace 2nd floor", market = true, person = "Monroe" },
	-- (Where people stand: the ACEmulator project's world data, as places.txt; retail quests from the Asheron's Call
	-- Community Wiki.) Sir Bellas is killed, not talked to: `boss`, what his corpse gives.
	{ key = "bellasgem", name = "Sir Bellas: blank aug gem", words = { "augmentationblankgem" }, hours = 44,
		who = "Sir Bellas, at the end of the Augmentation Realm Main Level (kill him: the gem is on his corpse)",
		portal = "Augmentation Realm Main Level", npc = { cell = 0x00560124, x = 150.01, y = -9.32, z = -34.30 }, person = "Sir Bellas",
		boss = "Blank Augmentation Gem" },
	{ key = "lumgem", name = "Augmentation gem turn-in (luminance)", words = { "blankaugluminance" }, hours = 164,
		who = "Nalicana, Asheron's Castle 21.1N 69.3E", npc = { cell = 0xD6990007, x = 4.18, y = 146.61, z = 374.01 }, person = "Nalicana" },
	{ key = "jawaq", name = "Jawaq head turn-in", words = { "jawaqhead" }, hours = 20,
		who = "Jawaq ibn Janath, 65.3S 42.3W", npc = { cell = 0x4A2D0027, x = 98.53, y = 162.53, z = 8.01 }, person = "Jawaq" },
	-- The Curator of Torment (the Rynthid plains): Morgethais's encampment is where it starts; the inner sanctum, the
	-- shard and the tentacle weapons are on the way through.
	{ key = "curator", name = "Curator of Torment", words = { "rtwcompleted" }, hours = 20,
		who = "Morgethais, encampment by the Rynthid plains 61.6S 63.3W", npc = { cell = 0x30320014, x = 50.39, y = 76.54, z = 132.01 }, person = "Morgethais" },
	{ key = "torment", name = "Torment: inner sanctum", words = { "tormentinnersanctum" }, hours = 20,
		who = "Curator of Torment's dungeon; starts by Morgethais 61.6S 63.3W", npc = { cell = 0x30320014, x = 50.39, y = 76.54, z = 132.01 }, person = "Morgethais" },
	{ key = "tormentshard", name = "Torment: shard pickup", words = { "tormentshardpickup" }, hours = 20,
		who = "Curator of Torment's dungeon; starts by Morgethais 61.6S 63.3W", npc = { cell = 0x30320014, x = 50.39, y = 76.54, z = 132.01 }, person = "Morgethais" },
	{ key = "tentacle", name = "Tentacle weapon pickup", words = { "tentacleweaponpickup" }, hours = 20,
		who = "Curator of Torment's dungeon; starts by Morgethais 61.6S 63.3W", npc = { cell = 0x30320014, x = 50.39, y = 76.54, z = 132.01 }, person = "Morgethais" },
	{ key = "treasuremaps", name = "Treasure maps (two a day)", words = { "treasuremap" }, hours = 20, who = "Maps from monsters; shovel from Tindallion", market = true, person = "Tindallion" },
	{ key = "deathtemple", name = "Death Temple Run (level 100+)", words = { "deathtemple" }, hours = 20, who = "Yaraq" },
	{ key = "shadowfang", name = "Shadowfang kill task (ENL 5+)", words = { "shadowfang" }, hours = 20, who = "Shadowfang Dungeon" },
	{ key = "blood", name = "Captain of Blood kill task", words = { "captainofblood", "bloodcaptain" }, hours = 20,
		who = "Outside the Darktide Temple" },
	{ key = "khao", name = "Captain of Khao kill task", words = { "captainofkhao", "khaocaptain" }, hours = 20,
		who = "Outside the Darktide Temple" },
	{ key = "dragons", name = "Dragon culling", words = { "dragoncull", "alessia" }, hours = 20,
		-- `person`: a word of their name, to look for where the place is only near.
		who = "Alessia Renault, crater near Arwic 34.0N 56.5E", npc = { ns = 34.0, ew = 56.5 }, person = "Alessia" },
	-- John Loop: 150 Conquest Coins (raised from 100 in July 2026) and up to 3B XP, every 20 hours. Where it's
	-- handed in isn't in any data Big Brother has: saved the first time (Save Selected NPC, or Save Where I Stand).
	{ key = "johnloop", name = "John Loop (150 coins)", words = { "johnloop" }, hours = 20,
		who = "a chain of quests; Whispers Beneath the Earth can stand in for the Oubliette of Mhoire" },
	-- The Secret Cow Level (the northwest Direlands; Conquest's own, so in no data Big Brother has): the task giver is
	-- saved the first time (Save Selected NPC), the hunting spot with Save Spot Here; then Lazy Mode does it.
	{ key = "hellbovines", name = "Hell Bovines kill task", words = { "hellbovine" }, hours = 20,
		who = "Dec Kane, by the Cow lifestone (the Secret Cow Level, northwest Direlands)", person = "Dec Kane" },
	-- Conquest, February 2026: more luminance, coins and the rest for these (its wiki's Patch:2026-02). Asked for on the list
	-- 29 Dec 12:52. Who and where: the ACEmulator project's world data; `script`: the quest's own title, for its steps.
	{ key = "toutoukt", name = "Tou-Tou kill tasks", words = { "killtasktoutou" }, hours = 20,
		who = "The Royal and Umbral Guards, Tou-Tou Outpost 30.3S 94.8E (six tasks, level 180+)", npc = { cell = 0xF559003D, x = 185.0, y = 113.5, z = 20.01 } },
	{ key = "fvkt", name = "Frozen Valley kill tasks", words = { "killtaskgurog", "snowtuskerkill", "frozenwightkilltask", "frozendreadkilltask", "frozencrystalkilltask", "frostgolemkilltask" }, hours = 20,
		who = "Gregoria, Hunter, Leilah, Kumiko, George and Boone, the cabin at 83.8N 4.3W (ten tasks, level 200+)", npc = { cell = 0x7AE80002, x = 9.16, y = 32.09, z = 120.01 }, person = "Gregoria" },
	{ key = "hoshinokt", name = "Hoshino kill tasks", words = { "killtaskspectral", "killtaskgolemsamurai", "sarcophaguskilltask" }, hours = 20,
		who = "The Royal Tent, 80.7N 43.0W (nine tasks, level 200+)", npc = { cell = 0x49E4002B, x = 138.2, y = 64.0, z = 12.01 }, person = "Aun Kirtal" },
	{ key = "neftetkt", name = "Neftet kill tasks", words = { "killtaskdesertarea", "desertcactuskilltask" }, hours = 20,
		who = "The encampment near Neftet, 22.2S 6.2E (five tasks, level 200+)", npc = { cell = 0x8763000E, x = 34.32, y = 136.16, z = 8.01 }, person = "Sir Ibreh" },
	{ key = "savingasheron", name = "Saving Asheron", words = { "saveasheroncompleted" }, hours = 20, who = "Kor-Gursha, on Bur (Rithwic, Glystaene Cottages, then the Portal to Bur 67.4N 30.5E); a group",
		npc = { ns = 67.4, ew = 30.5 }, person = "Kor-Gursha" },
	{ key = "falatacotdepot", name = "Falatacot Depot Quest", words = { "falatacotdepotquest_completed" }, hours = 20, who = "Neelic, Linvak Tukal 22.2S 8.6E",
		npc = { cell = 0xA21E0026, x = 99.35, y = 132.98, z = 569.01 }, person = "Neelic" },
	{ key = "apostateexcavation", name = "Apostate Excavation", script = "Apostate Excavation Investigation", words = { "gearknightexcavationcomplete" }, hours = 20,
		who = "Felizio Calmasi, Cragstone 25.7N 48.8E", npc = { cell = 0xBC9F001D, x = 76.75, y = 115.99, z = 54.01 }, person = "Felizio" },
	{ key = "moufp", name = "Rescuing Mouf P", words = { "moufreward" }, hours = 20, who = "Uber P, the Isle of Ruin 94.6N 53.2W (from Fiun Outpost); a group",
		npc = { cell = 0x3CF5003E, x = 173.87, y = 136.15, z = -0.1 }, person = "Uber P" },
	{ key = "nexuscrawl", name = "Nexus Crawl", words = { "nexuscrawlcompleted" }, hours = 20, who = "Ned the Clever, Zaikhal 13.4N 0.9E",
		npc = { cell = 0x80900163, x = 107.09, y = 34.14, z = 123.7 }, person = "Ned the Clever" },
	{ key = "virindirescue", name = "Virindi Rescue", words = { "virindirescuecompleted" }, hours = 20, who = "Omarah, Plateau Village 44.2N 43.2W; a group",
		npc = { cell = 0x49B60127, x = 84.0, y = 132.0, z = 236.0 }, person = "Omarah" },
	{ key = "apostatefinale", name = "Apostate Finale", words = { "apostatefinalecompleted" }, hours = 20, who = "Emissary of Asheron, the Direlands Gear Knight Resistance Camp; a group",
		npc = { cell = 0x95D6001C, x = 73.51, y = 80.08, z = 100.0 }, person = "Emissary of Asheron" },
	{ key = "foothold", name = "Rynthid Foothold (Rynthid Recall)", script = "Rynthid Foothold", words = { "rynthidfoothold", "genesiscompleted" }, hours = 20,
		who = "Vision of Horror, by the Rynthid plains 61.6S 63.3W; a group", npc = { cell = 0x3032001C, x = 72.29, y = 77.32, z = 132.03 }, person = "Vision of Horror" },
	{ key = "janthef", name = "Janthef's Release", words = { "escapecompleted" }, hours = 20, who = "Nekshla, the encampment near Neftet 22.2S 6.2E",
		npc = { cell = 0x8763000E, x = 26.7, y = 122.99, z = 8.06 }, person = "Nekshla" },
	{ key = "lostlore", name = "Lost Lore", words = { "lostlorepagecompleted" }, hours = 20, who = "Popkin of the Gate, Cragstone 26.2N 47.1E",
		npc = { ns = 26.2, ew = 47.1 }, person = "Popkin" },
	{ key = "karul", name = "Save Karul", words = { "deconstructioncompleted" }, hours = 20, who = "Lieutenant Roothe, the Royal Tent at Hoshino 80.7N 43.0W",
		npc = { cell = 0x49E4002B, x = 125.6, y = 64.07, z = 12.01 }, person = "Lieutenant Roothe" },
	{ key = "castlemhoire", name = "Castle of Lord Mhoire Quest", words = { "cleansingthethronewaiting" }, hours = 20, who = "Shade of Antemy, Mhoire Castle (from the Graveyard, 64.6S 44.1W); a group",
		npc = { ns = -64.6, ew = -44.1 }, person = "Shade of Antemy" },
	{ key = "serpentburial", name = "Serpent Burial Grounds Quest", words = { "serpentburialgroundsdone" }, hours = 20, who = "Kraytuss Nallah, Stonehold 68.8N 21.7W; a group",
		npc = { cell = 0x64D50014, x = 65.89, y = 92.35, z = 78.0 }, person = "Kraytuss" },
	{ key = "gurogcreation", name = "Gurog Creation", words = { "gurogcreationcompleted" }, hours = 20, who = "Fayza, Xarabydun 41.9S 15.9E",
		npc = { ns = -41.9, ew = 15.9 }, person = "Fayza" },
	{ key = "ubertusker", name = "Uber Tusker Arena (ENL 2+, group)", words = { "ubertusker", "jhango" }, hours = 116,
		who = "Jhango, Throne of the Tusker King" },
}

-- The core dailies, and the guide's entries (as the player has changed them): shown among the dailies once the
-- player adds one.
local CORE = {}
for _, k in ipairs(Q.KNOWN) do
	CORE[k.key] = k
end
local known_kept, known_at = nil, -100
function Q.known()
	-- (Kept for a moment: a reading of /myquests asks once for each of hundreds of quests.)
	if known_kept ~= nil and os.clock() - known_at < 2 and not G.changed then
		return known_kept
	end
	local out = {}
	-- (Copies, with the live info over them: what's shipped is never changed.)
	local core = {}
	for _, k in ipairs(Q.KNOWN) do
		local e = {}
		for f, v in pairs(k) do
			e[f] = v
		end
		out[#out + 1] = require("live").over("daily", e)
		core[k.key] = e
	end
	for _, g in ipairs(G.all()) do
		local k = core[g.key]
		if k ~= nil then
			-- A core daily the player has changed in the guide: its people and places from there.
			if g.edited then
				k.who, k.npc, k.portal, k.person, k.market = g.who or k.who, g.npc, g.portal, g.person, g.market
			end
		else
			out[#out + 1] = { key = g.key, name = g.name, words = g.words or {}, hours = g.hours, who = g.who or "", npc = g.npc, spot = g.spot,
				portal = g.portal, person = g.person, market = g.market, extra = true }
		end
	end
	known_kept, known_at = out, os.clock()
	return out
end

-- Kept with the character: timers[quest] = { last, delta, solves, text }; info[key] = { npc, who, spot, route,
-- hidden, done }; own = the names the player added.
local D = { timers = {}, info = {}, own = {} }
-- Q.list's answers, kept for a moment (Lazy Mode and the window ask often; building it is work): by hidden.
local lists = {}

function Q.load()
	lists = {}
	local ok, saved = pcall(function() return store.character.bigbrother_quests end)
	D = { timers = {}, info = {}, own = {} }
	if ok and type(saved) == "table" then
		for k in pairs(D) do
			D[k] = saved[k] or D[k]
		end
		D.counts = saved.counts or {}
		D.all = saved.all or {}
		D.read_at = saved.read_at
	end
	Q.changed = true
end
local function save()
	store.character.bigbrother_quests = D
	Q.changed = true
	lists = {}
end
-- Saved once the lines stop coming: a /myquests list is hundreds of lines, and saving it all after each one
-- ran past Pyreal's time budget on slower PCs.
local save_due = 0
local function save_soon()
	lists = {}
	Q.changed = true
	C.soon("quests save", 1500, save)
end

-- What /myquests last said of a quest name (lower case): { last, delta, solves }, or nil; and when it was read.
function Q.flag(name)
	return D.all ~= nil and D.all[string.lower(name)] or nil
end
function Q.read_at()
	return D.read_at
end
-- Called after each reading of the quest timers.
Q.on_read = {}
-- The timed quests last solved at `since` or after: { name, last, delta }.
function Q.recent(since)
	local out = {}
	for name, f in pairs(D.all or {}) do
		if (tonumber(f.last) or 0) >= since and (tonumber(f.delta) or 0) > 0 then
			out[#out + 1] = { name = name, last = f.last, delta = f.delta }
		end
	end
	table.sort(out, function(a, b) return a.last > b.last end)
	return out
end
-- Seconds until a quest timer (by its name) is up: 0 or less when it is; nil when the game gave none.
function Q.flag_left(name)
	local f = Q.flag(name)
	if f == nil or (tonumber(f.delta) or 0) <= 0 then
		return nil
	end
	return (tonumber(f.last) or 0) + f.delta - os.time()
end

-- One line of /myquests: its quest, times done, when last, words, most times and seconds between; or nil.
function Q.parse(line)
	local name, solves, last, rest = string.match(line, "^%s*([%w_@%-%.']+)%s+%-%s+(%d+)%s+solves?%s*%((%d+)%)(.*)$")
	if name == nil then
		return nil
	end
	local text, most, delta = string.match(rest, '^%s*"(.-)"%s*(%-?%d+)%s+(%d+)')
	return string.lower(name), { solves = tonumber(solves), last = tonumber(last), text = text or "", most = tonumber(most) or -1,
		delta = tonumber(delta) or 0 }
end

-- The lines heard while /myquests answers.
local heard, unread = 0, 0
function Q.hear(line)
	local name, q = Q.parse(line)
	if name == nil then
		unread = unread + 1
		return
	end
	heard = heard + 1
	-- Every quest the server lists, for the Quests tab: done or not, and when it can be done again.
	D.all = D.all or {}
	D.all[name] = { last = q.last, delta = q.delta, solves = q.solves }
	if q.delta >= SHORTEST and q.delta <= LONGEST and q.most ~= 1 then
		D.timers[name] = { last = q.last, delta = q.delta, solves = q.solves, text = string.sub(q.text, 1, 60) }
	elseif q.delta == 0 and q.most > 1 and (string.find(name, "kill", 1, true) or string.find(name, "legendaryquestcounter", 1, true)) then
		-- A count toward a task: kills, or legendary quests for John's contract.
		D.counts = D.counts or {}
		D.counts[name] = { n = q.solves, most = q.most, text = string.sub(q.text, 1, 60), at = os.time() }
	end
end
-- Every /myquests list, whoever asked for it (you, Big Brother, or Pyreal's Journal): its lines are kept as
-- timers, and kept out of chat unless Debug mode is on.
local passive_at = 0
C.on("chat.line", function(e)
	local text = tostring(e.text or "")
	if e.kind == "tell" or e.kind == "speech" or e.kind == "channel" or not string.find(text, " solves? %(") then
		return
	end
	local name = Q.parse(text)
	if name == nil then
		return
	end
	if not Q.reading then
		-- Not one Big Brother asked for: read all the same.
		Q.hear(text)
		passive_at = os.time()
		D.read_at = passive_at
		save_soon()
	end
	if not (C.S and C.S.debug) then
		pcall(chat.hide, e)
	end
end)

-- Pyreal 0.5.2's own reading of the quest flags (capability quests.flags, plugin API 0.10): it asks the server,
-- keeps the answer out of the chat itself, and gives each flag whole. Used where the host has it; the chat reading
-- above stays for an older Pyreal, and for the player's own /myquests.
function Q.host_flags()
	local ok, has = pcall(function() return host.has("quests.flags") end)
	return ok and has == true and quests ~= nil and quests.flags ~= nil
end
-- The flags the host gives (`quests.flags()`), taken in as a /myquests list.
function Q.take_flags(f)
	if type(f) ~= "table" or f.state ~= "shared" or type(f.flags) ~= "table" then
		return false
	end
	Q.begin()
	for name, fl in pairs(f.flags) do
		C.breathe(1)
		local n = string.lower(tostring(fl.name or name))
		local q = { solves = tonumber(fl.solves) or 0, last = tonumber(fl.last_solved) or 0, text = tostring(fl.message or ""),
			most = tonumber(fl.max_solves) or -1, delta = tonumber(fl.delay) or 0 }
		heard = heard + 1
		D.all = D.all or {}
		D.all[n] = { last = q.last, delta = q.delta, solves = q.solves }
		if q.delta >= SHORTEST and q.delta <= LONGEST and q.most ~= 1 then
			D.timers[n] = { last = q.last, delta = q.delta, solves = q.solves, text = string.sub(q.text, 1, 60) }
		elseif q.delta == 0 and q.most > 1 and (string.find(n, "kill", 1, true) or string.find(n, "legendaryquestcounter", 1, true)) then
			D.counts = D.counts or {}
			D.counts[n] = { n = q.solves, most = q.most, text = string.sub(q.text, 1, 60), at = os.time() }
		end
	end
	Q.finish()
	return true
end
-- Asks for the flags: by the host where it can, else typed (answers false, and the caller types /myquests).
function Q.refresh()
	if not Q.host_flags() then
		return false
	end
	local ok, why = pcall(quests.refresh_flags)
	if not ok then
		Q.status = tostring(why)
		return false
	end
	Q.status = "Reading..."
	return true
end
pcall(function()
	C.on("quests.flags_changed", function()
		local ok, f = pcall(quests.flags)
		if ok and type(f) == "table" then
			if f.state == "shared" then
				C.spawn("quests", function() Q.take_flags(f) end)
			else
				Q.status = "The server doesn't share its quest list (" .. tostring(f.why) .. ")"
				Q.changed = true
			end
		end
	end)
end)

function Q.begin()
	Q.reading = true
	heard, unread = 0, 0
	D.counts = {}
	D.all = {}
	Q.status = "Reading..."
end
function Q.finish()
	Q.reading = false
	local n = 0
	for _ in pairs(D.timers) do
		n = n + 1
	end
	if heard > 0 then
		D.read_at = os.time()
		Q.status = string.format("%d timers read at %s", n, os.date("%H:%M"))
		save()
		for _, f in ipairs(Q.on_read) do
			pcall(f)
		end
	elseif unread > 0 then
		Q.status = "The server answered in a form Big Brother can't read yet (see the lines below)"
	else
		Q.status = "The server did not answer /myquests"
	end
end

local matched = {}
-- (The live info changed: which quest is which daily, and the lists, made again.)
function Q.remake()
	matched, lists, known_kept = {}, {}, nil
	Q.changed = true
end
local function known_for(quest)
	if matched[quest] ~= nil then
		return matched[quest] or nil
	end
	matched[quest] = false
	for _, k in ipairs(Q.known()) do
		C.breathe(1)
		for _, w in ipairs(k.words) do
			if string.find(quest, w, 1, true) then
				matched[quest] = k
				return k
			end
		end
	end
	return nil
end

-- A quest's own name, made readable where the server gives no words for it ("quest timer").
local NAMES = { killtaskchaosdragwait = "Chaos dragons kill task", killtasksawatoreddragwait = "Sawato red dragons kill task",
	rtwcompleted = "Curator", tormentinnersanctum = "Torment: inner sanctum", tormentshardpickup = "Torment: shard pickup",
	tentacleweaponpickup = "Tentacle weapon pickup", legendaryquestcounter = "John's Loop: legendary quests for the contract" }
local function readable(quest, text)
	local base = string.gsub(quest, "_%d+$", "")
	if NAMES[base] then
		return NAMES[base]
	end
	-- (A bare number is no name: "-1: READY" headed the dailies, 27 Dec.)
	if text == "" or string.find(text, "^%-?%d+$") then
		return quest
	elseif string.lower(text) ~= "quest timer" then
		return text
	end
	local s = string.gsub(string.gsub(base, "^killtask", "kill task: "), "wait$", "")
	return (string.gsub(s, "^%l", string.upper))
end
local function commas(n)
	local s = tostring(math.floor(n))
	local out = s
	repeat
		s, out = out, string.gsub(out, "^(%d+)(%d%d%d)", "%1,%2")
	until s == out
	return out
end

local function wait_words(s)
	if s >= DAY then
		return string.format("in %dd %dh", math.floor(s / DAY), math.floor(s % DAY / HOUR))
	elseif s >= HOUR then
		return string.format("in %dh %dm", math.floor(s / HOUR), math.floor(s % HOUR / 60))
	end
	return string.format("in %dm", math.max(1, math.floor(s / 60)))
end

-- The dailies, the ready ones first: each { key, name, status, left, who, npc, spot, route }.
function Q.list(hidden)
	local key = hidden == true and "hidden" or "shown"
	local kept = lists[key]
	if kept ~= nil and os.clock() - kept.at < 2 then
		return kept.list
	end
	local list = Q.build_list(hidden)
	lists[key] = { at = os.clock(), list = list }
	return list
end
function Q.build_list(hidden)
	local by, out = {}, {}
	local function entry(key, name, k)
		local i = D.info[key] or {}
		local e = { key = key, name = name, who = i.who or k and k.who or "", npc = i.npc or k and k.npc,
			spot = i.spot or k and k.spot, route = i.route, portal = not i.here and k and k.portal or nil, here = i.here, person = k and k.person, market = k and k.market, boss = k and k.boss, script = k and k.script, saved = i.npc ~= nil,
			hidden = i.hidden, done = i.done, hours = require("kb").fact("daily:" .. key, "hours") or k and k.hours or 20 }
		-- What you told Big Brother of it (the Quest Knowledge Base) over the list's own: who gives it, where it's hunted,
		-- who it's handed in to.
		local WH = require("where")
		local jk = WH.job_key("daily", key)
		local g = WH.role(jk, "giver")
		if g ~= nil and (g.name or "") ~= "" then
			e.who, e.person = g.name, g.name
			local at = WH.role_place(g, "giver")
			if at ~= nil then
				e.npc, e.saved, e.portal = at, true, nil
			end
		elseif e.npc == nil and e.person ~= nil then
			-- (Where its NPC was seen: Dec Kane, by the Cow lifestone.)
			local at = WH.person_known(e.person)
			if at ~= nil then
				e.npc = at
			end
		end
		local h = WH.role(jk, "hunt")
		local hs = h and WH.role_place(h, "hunt") or nil
		if hs ~= nil then
			e.spot = hs
		end
		local t = WH.role(jk, "turnin")
		if t ~= nil and (t.name or "") ~= "" then
			e.turnin = { name = t.name, at = WH.role_place(t, "turnin") }
		end
		by[key] = e
		table.insert(out, e)
		return e
	end
	for _, k in ipairs(Q.known()) do
		if not k.extra or (D.info[k.key] or {}).added then
			entry(k.key, k.name, k)
		end
	end
	for _, n in ipairs(D.own) do
		entry("own:" .. n, n)
	end
	local now = os.time()
	for quest, t in pairs(D.timers) do
		C.breathe(2)
		local k = known_for(quest)
		local e = k ~= nil and (by[k.key] or entry(k.key, k.name, k)) or entry(quest, readable(quest, t.text))
		local left = t.last + t.delta - now
		-- Of two quests that are one daily, the later to come ready.
		if e.left == nil or left > e.left then
			e.left, e.wait = left, t.delta
		end
		e.last = math.max(e.last or 0, t.last)
	end
	for quest, c in pairs(D.counts or {}) do
		local e = entry("count:" .. quest, readable(quest, c.text))
		e.count = string.format("%s / %s%s", commas(c.n), commas(c.most), c.n >= c.most and " done" or "")
	end
	local shown = {}
	for _, e in ipairs(out) do
		-- Marked done since the game last timed it: counted from then. (27 Dec 19:35: marked done again and again and still
		-- READY: a timer the game gave days ago, long run out, was gone by instead of the mark.)
		if e.done ~= nil and (e.left == nil or e.done > (e.last or 0)) then
			local left = e.done + (e.wait or e.hours * HOUR) - now
			if left > (e.left or 0) then
				e.left, e.marked = left, true
			end
		end
		e.status = e.count or e.left == nil and "Not done yet" or e.left <= 0 and "READY" or wait_words(e.left)
		e.ready = e.count == nil and (e.left == nil or e.left <= 0)
		if (e.hidden == true) == (hidden == true) then
			table.insert(shown, e)
		end
		-- The sort's keys, worked out once here: a sort can't pause, so its comparisons must be cheap (hundreds of
		-- quests on a high-level character).
		e.sort_group = e.count and 3 or e.left and (e.left <= 0 and 0 or 2) or 1
		e.sort_name = string.lower(e.name)
	end
	C.sort(shown, function(a, b)
		local x, y = a.sort_group, b.sort_group
		if x ~= y then
			return x < y
		elseif x == 2 and a.left ~= b.left then
			return a.left < b.left
		end
		return a.sort_name < b.sort_name
	end)
	return shown
end

-- What the ready dailies pay, added up from the wiki's rewards: "about 1.2M lum, 80 coins, 120 MMD, 2.4B XP", or nil.
local UNIT = { k = 1e3, m = 1e6, b = 1e9 }
function Q.worth(list)
	local sum = { lum = 0, coins = 0, mmd = 0, xp = 0 }
	for _, e in ipairs(list) do
		C.breathe(2)
		local g = e.ready and G.by(e.key) or nil
		local text = g and g.reward and string.lower(g.reward) or nil
		if text ~= nil then
			for n, u, what in string.gmatch(text, "([%d%.]+)([kmb]?)%s*(%a+)") do
				local v = (tonumber(n) or 0) * (UNIT[u] or 1)
				local k = what == "luminance" and "lum" or what
				if sum[k] ~= nil then
					sum[k] = sum[k] + v
				end
			end
		end
	end
	local function short(v)
		return v >= 1e9 and string.format("%.1fB", v / 1e9) or v >= 1e6 and string.format("%.1fM", v / 1e6) or v >= 1e3 and string.format("%dK", math.floor(v / 1e3)) or tostring(math.floor(v))
	end
	local out = {}
	for _, k in ipairs({ { "lum", " lum" }, { "coins", " coins" }, { "mmd", " MMD" }, { "xp", " XP" } }) do
		if sum[k[1]] > 0 then
			out[#out + 1] = short(sum[k[1]]) .. k[2]
		end
	end
	return #out > 0 and ("about " .. table.concat(out, ", ")) or nil
end

function Q.find(key)
	for _, h in ipairs({ false, true }) do
		for _, e in ipairs(Q.list(h)) do
			if e.key == key then
				return e
			end
		end
	end
	return nil
end

-- The daily picked in the list, or nil and a word to the player.
local function picked()
	local e = Q.chosen ~= nil and Q.find(Q.chosen) or nil
	if e == nil then
		C.say("Click a daily in the list first.")
	end
	return e
end
local function change(e, fields)
	local i = D.info[e.key] or {}
	for k, v in pairs(fields) do
		i[k] = v
	end
	D.info[e.key] = i
	save()
end

function Q.place(p)
	return p ~= nil and { cell = p.cell, x = p.x, y = p.y, z = p.z } or nil
end

function Q.add(name)
	name = string.match(name or "", "^%s*(.-)%s*$")
	if name == "" then
		C.say("Type the daily's name first.")
		return
	end
	for _, n in ipairs(D.own) do
		if n == name then
			return
		end
	end
	table.insert(D.own, name)
	Q.chosen = "own:" .. name
	save()
end
function Q.hide()
	local e = picked()
	if e ~= nil then
		change(e, { hidden = true })
		Q.chosen = nil
	end
end
function Q.unhide_all()
	for _, i in pairs(D.info) do
		i.hidden = nil
	end
	save()
end
-- Saves fields on a daily (its NPC and who they are, say), as the player's own buttons do.
function Q.set_info(key, fields)
	change({ key = key }, fields)
end
-- For sharing (share.lua): what's set on a daily, which have something set, and all of it kept and put back.
function Q.info_of(key)
	return D.info[key]
end
function Q.info_keys()
	local out = {}
	for k, i in pairs(D.info) do
		if i.npc ~= nil or i.spot ~= nil or i.route ~= nil then
			out[#out + 1] = k
		end
	end
	for _, n in ipairs(D.own) do
		out[#out + 1] = "own:" .. n
	end
	return out
end
function Q.keep_copy()
	local info, own = {}, {}
	for k, i in pairs(D.info) do
		info[k] = {}
		for f, v in pairs(i) do
			info[k][f] = v
		end
	end
	for i, n in ipairs(D.own) do
		own[i] = n
	end
	return { info = info, own = own }
end
function Q.put_back(s)
	D.info, D.own = s.info, s.own
	save()
end
function Q.mark_entry_done(e)
	change(e, { done = os.time() })
end
function Q.chosen_entry()
	return picked()
end
-- The mark taken off (a daily marked done that wasn't): as the game last said.
function Q.unmark(e)
	if e ~= nil and D.info[e.key] ~= nil then
		D.info[e.key].done = nil
		save()
	end
end
function Q.mark_done()
	local e = picked()
	if e == nil then
		return
	elseif e.count ~= nil then
		C.say("%s is a count the game keeps, so there's nothing to mark: it changes as you kill.", e.name)
		return
	elseif e.marked then
		-- (Marked by mistake: pressed again, it's as the game last said.)
		D.info[e.key].done = nil
		save()
		C.say("%s: the mark is taken off again.", e.name)
		return
	end
	change(e, { done = os.time() })
	local now = Q.find(e.key)
	C.say("%s marked done: ready again %s. Press Mark Done again to take the mark off.", e.name, now and now.status or "later")
	-- The game's own timer, when it has started one: asked for now, and used from then on.
	Q.refresh()
end
function Q.set_npc()
	local e = picked()
	local o = e and game.selection()
	if e == nil then
		return
	elseif o == nil or o.id == game.player.id or o.position == nil then
		C.say("Click the NPC in the game first.")
		return
	end
	change(e, { npc = Q.place(o.position), who = tostring(o.name) })
	local WH = require("where")
	WH.set_role(WH.job_key("daily", e.key), "giver", { name = tostring(o.name), at = o.position, label = e.name })
	C.say("%s: see %s.", e.name, tostring(o.name))
end
-- Where you stand is where the quest is (its entrance, found somewhere other than where the data said: Sir Bellas'
-- in the Marketplace's lower level, say). Go There then travels here, whatever the data says. (BigBrother.)
function Q.set_here()
	local e = picked()
	if e ~= nil and game.player.position ~= nil then
		change(e, { npc = Q.place(game.player.position), here = true })
		local WH = require("where")
		WH.set_role(WH.job_key("daily", e.key), "giver", { name = e.person or string.match(e.who or "", "^([^,]+)") or "", at = game.player.position, label = e.name })
		C.say("%s: it's where you stand now. Go There comes here from now on.", e.name)
	end
end
function Q.set_spot()
	local e = picked()
	if e ~= nil and game.player.position ~= nil then
		change(e, { spot = Q.place(game.player.position) })
		local WH = require("where")
		WH.set_role(WH.job_key("daily", e.key), "hunt", { at = game.player.position, label = e.name })
		C.say("%s: the kill spot is where you stand. Lazy Mode hunts here and keeps you near it.", e.name)
	end
end
function Q.set_route(route)
	local e = picked()
	if e ~= nil then
		change(e, { route = route ~= "" and route or nil })
		C.say(route ~= "" and "%s: hunted by the route %s." or "%s: no route.", e.name, route)
	end
end

-- The person of that name in sight, or nil. (Players and monsters may be called anything.)
local NOT = { Player = true, Monster = true, Corpse = true, Portal = true }
local function person(word)
	for _, o in ipairs(game.world:find({ name_contains = word, sort = "distance", limit = 20 })) do
		if o.position ~= nil and not NOT[o.class] and (o.container or 0) == 0 and (o.wielder or 0) == 0 then
			return o
		end
	end
	return nil
end

-- How far from where the portal leads a person not in sight is looked for, in map units (80 m).
local AROUND = 80 / 240
Q.person = person

-- Travels by `go`, then to the person whose name has `word`, looked for where that leads. For Q.travel.
-- `found`, when given, is told of them. Answers true, or false and why.
local function to_person(word, go, found, around)
	local V = require("travel")
	if person(word) == nil then
		local ok, why = go()
		if C.cancelled then
			return false, "cancelled"
		elseif not ok and person(word) == nil then
			return false, why
		end
		C.wait_for(function() return person(word) ~= nil or C.cancelled end, 5)
		local n, w = V.coords(game.player.position)
		if around and n ~= nil and person(word) == nil and not C.cancelled then
			C.info("Looking around for %s.", word)
			for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
				local h = game.player.health
				if h ~= nil and (h.max or 0) > 0 and h.current < h.max * 0.5 then
					return false, "you are being hurt, so the search stopped"
				end
				R.walk_to(function() return { ns = n + d[1] * AROUND, ew = w + d[2] * AROUND } end,
					function() return person(word) ~= nil end, false, "Travel")
				if C.cancelled or person(word) ~= nil then
					break
				end
			end
		end
	end
	if C.cancelled then
		return false, "cancelled"
	end
	local o = person(word)
	if o == nil then
		return false, word .. " is not in sight here"
	end
	local name = tostring(o.name)
	if found ~= nil then
		found(o, name)
	end
	if not V.up_to(name) then
		return false, "could not get up to " .. name
	end
	return true
end

-- The Marketplace, if the character is not in it.
local function to_market()
	local W = require("portals")
	if W.block(game.player.position) == R.MARKET then
		return true
	end
	return C.recall(function() return C.type("/mp") end)
end

-- Travels to `place` (and up to the person `who`); Tank is left paused at the end. `journey`, when given, is
-- what does the travelling.
-- `hunt`: once there, hunting starts (Go Hunt); else the trip leaves Tank as it is, paused if the trip paused it.
-- `stop`, when given: the trip ends as soon as it answers true (Lazy Mode: inside the boss's dungeon, where Pyreal's
-- patrol takes over).
function Q.travel(place, what, who, journey, hunt, stop)
	-- (One given to go_entry holds for whichever way it travels: by a portal it knows of, or straight there.)
	stop = stop or Q.trip_stop
	Q.trip_stop = nil
	-- (Seen by the walk of a trip by a portal it knows of, too.)
	Q.walk_stop = stop
	local V = require("travel")
	local arrived = false
	-- How the last trip ended (Lazy Mode reads it: a trip that didn't get there isn't hunted at).
	Q.last_trip = { what = what }
	-- The arrow points where the trip goes, for as long as it isn't pointed elsewhere.
	pcall(function() require("mk").arrow(place, what) end)
	C.spawn("quests", function()
		local ran, why = C.run("the trip to " .. what, function()
			C.say("Travelling to %s. Press Cancel to stop.", what)
			local done = false
			-- Tank is not healing: the player is told when the character is being hurt.
			C.spawn("quests", function()
				local told = false
				while not done and not told do
					local h = game.player.health
					if h ~= nil and (h.max or 0) > 0 and h.current < h.max * 0.5 then
						told = true
						C.say("You are being hurt! Press Cancel, then Start Monitor, to heal.")
					end
					task.sleep(1000)
				end
			end)
			-- Going to a person: the trip ends once they are in reach, not on the spot they stand on.
			local good, ok, err
			if journey == nil and who ~= nil then
				local near = V.near(who)
				good, ok, err = pcall(V.to, place, function() return (stop ~= nil and stop() == true) or near() end)
			elseif journey == nil and stop ~= nil then
				good, ok, err = pcall(V.to, place, stop)
			else
				good, ok, err = pcall(journey or V.to, place)
			end
			if good and stop ~= nil and stop() == true then
				-- Where the trip was for: in.
				ok = true
			elseif good and who ~= nil and not C.cancelled then
				-- Up to the person; one behind a counter is reached from the front of it.
				local near, reached = pcall(V.up_to, who)
				ok = ok or near and reached
			end
			done = true
			if not good then
				error(ok, 0)
			end
			C.say(ok and "You are at %s." or "Did not reach %s: %s.", what, tostring(err))
			arrived = ok and not C.cancelled
			Q.last_trip.arrived = arrived
			-- Go Hunt: Tank, paused for the trip, carries on as the trip ends.
			if hunt and arrived then
				return nil
			end
			return "stay"
		end)
		if not ran then
			C.say("%s.", tostring(why))
		end
		-- Go Hunt: hunting at the kill spot, whatever Tank was doing before. Before, Tank was left as it was
		-- (stopped, or paused for the trip), so you stood at the spot doing nothing. (BigBrother.)
		if hunt and arrived and C.in_world() then
			local T = require("tank")
			if T.mode() ~= "hunting" then
				pcall(T.hunt, true)
			end
			C.say("Hunting here.")
		end
	end)
end
-- Goes to whom or what a daily, or an entry of the guide, is about, where that takes more than walking to a
-- saved place. Answers whether it did something.
function Q.visit(e)
	local place, word = e.npc, e.person
	local who = e.who ~= nil and e.who ~= "" and e.who or e.name
	local function found(o, name)
		if e.key ~= nil then
			change(e, { npc = Q.place(o.position), who = name })
			if not e.saved then
				C.say("Found %s. Saved for next time.", name)
			end
		end
	end
	-- By a scanned portal from the Marketplace, then to where they stand (or near where it leads) and to them.
	local k = e.portal ~= nil and require("portals").called(e.portal, R.MARKET) or nil
	if k ~= nil then
		Q.travel(nil, who, nil, function()
			local go = function()
				local ok, why = require("travel").learned(k)
				if ok and place ~= nil and not C.cancelled and (word == nil or person(word) == nil) then
					R.walk_to(function() return place end, function() return (word ~= nil and person(word) ~= nil) or (Q.walk_stop ~= nil and Q.walk_stop() == true) end, false, "Travel")
				end
				return ok, why
			end
			if word == nil then
				return go()
			end
			return to_person(word, go, found, place == nil)
		end)
		return true
	elseif e.saved and e.portal == nil then
		return false
	elseif e.market then
		Q.travel(nil, word and who or "the Marketplace", nil, function()
			if word ~= nil then
				return to_person(word, to_market, found, false)
			end
			return to_market()
		end)
		return true
	elseif place ~= nil and word ~= nil then
		Q.travel(nil, who, nil, function()
			return to_person(word, function() return require("travel").to(place) end, found, true)
		end)
		return true
	elseif e.portal ~= nil then
		do
			C.say("No portal with \"%s\" in its name has been scanned in the Marketplace, or your level can't use it. See Portals on the Nav tab.", e.portal)
			return true
		end
	end
	return false
end

-- Goes to an entry of the guide.
function Q.visit_guide(g)
	local e = g.key ~= nil and Q.find(g.key) or nil
	-- What the player has saved of it comes first.
	local i = g.key ~= nil and D.info[g.key] or nil
	if i ~= nil and i.npc ~= nil and (g.portal == nil or i.here) then
		Q.travel(i.npc, i.who or g.name, i.who and string.match(i.who, "^([^,]+)"))
	elseif not Q.visit(g) then
		local place = g.npc or e and e.npc
		if place ~= nil then
			Q.travel(place, g.name)
		else
			C.say("No place is known for %s. Edit it below: Use Selected NPC by them, or type coordinates or a Marketplace portal.", g.name)
		end
	end
end
function Q.add_guide(g)
	local i = D.info[g.key] or {}
	i.added, i.hidden = true, nil
	D.info[g.key] = i
	Q.chosen = g.key
	save()
	C.say("%s is in your dailies.", g.name)
end

-- What the daily of a guide entry has saved of where its NPC is: forgotten when the entry is changed.
function Q.forget_place(key)
	local i = D.info[key]
	if i ~= nil and (i.npc ~= nil or i.who ~= nil) then
		i.npc, i.who, i.here = nil, nil, nil
		save()
	end
end

function Q.go(where, hunt)
	return Q.go_entry(picked(), where, hunt)
end
-- The same for a daily given. Answers it when a trip began.
function Q.go_entry(e, where, hunt, stop)
	if e == nil then
		return
	end
	Q.trip_stop = stop
	local place = e[where]
	if where == "npc" and Q.visit(e) then
		return e
	end
	-- Where the person stands, from the world's data (not the Marketplace's own people: theirs aren't retail's).
	if place == nil and where == "npc" and not e.market then
		local RQ = require("retail")
		for _, n in ipairs({ e.person or "", string.match(e.who or "", "^([^,]+)") or "" }) do
			if place == nil and n ~= "" then
				place = RQ.person_place(n)
			end
		end
	end
	if place == nil then
		C.say(where == "npc" and "Big Brother doesn't know where that NPC is yet. Go there once, click them in the game, and press Save Selected NPC. Any portal you take on the way is learned too."
			or "No kill spot yet. Stand there and press Save Kill Spot Here.")
		return
	end
	Q.travel(place, where == "npc" and (e.who ~= "" and e.who or e.name) or e.name,
		where == "npc" and string.match(e.who, "^([^,]+)") or nil, nil, hunt == true and where == "spot", stop)
	return e
end

-- How many can be done now, of those with a timer.
function Q.count(list)
	local ready, all = 0, 0
	for _, e in ipairs(list or Q.list()) do
		if e.left ~= nil then
			all = all + 1
			ready = ready + (e.left <= 0 and 1 or 0)
		end
	end
	return ready, all
end

return Q
