-- Lazy Mode: a daily done for the player. To its NPC and a word with them, out to hunt until the game says the
-- task is done, back to the NPC to hand it in, and then a word to the player.

local C = require("core")
local HO = require("hold")
local Z = { on = false, status = "Off", changed = true }

-- What says a task is done, on top of what the player adds; and what says an NPC won't give one now.
local DONE = { "task is complete", "task complete", "completed your task", "completed the task", "you have completed",
	"report back", "have killed enough", "have slain enough" }
-- What an NPC says when the task you hand in isn't done.
local NOT_YET = { "can be found", "still need", "haven't killed", "have not killed", "not yet", "come back when", "return when", "you must kill" }
local NOT_NOW = { "you must wait", "too soon", "try again in", "already completed", "already done", "come back tomorrow", "cannot give you" }
-- Seconds: how long an NPC is listened to, and the longest hunt.
local LISTEN, LONGEST = 5, 3 * 3600

local run = 0
local heard = {}
local listening = false
local hunting_since = nil

local function low(s)
	return string.lower(s or "")
end
local function has_any(text, list)
	local t = low(text)
	for _, w in ipairs(list) do
		if w ~= "" and string.find(t, low(w), 1, true) then
			return true
		end
	end
	return false
end
-- The player's own words that say it is done: comma separated.
local function their_words()
	local out = {}
	for w in string.gmatch(C.S.lazy_words or "", "[^,]+") do
		w = string.match(w, "^%s*(.-)%s*$")
		if w ~= "" then
			out[#out + 1] = w
		end
	end
	return out
end

-- The monster one of many is called: "Bronze Dragons" is "Bronze Dragon".
function Z.one(name)
	name = string.match(name or "", "^%s*(.-)%s*$")
	if string.find(name, "ies$") then
		return (string.gsub(name, "ies$", "y"))
	elseif string.find(name, "[^s]s$") then
		return string.sub(name, 1, -2)
	end
	return name
end

-- A name as it's compared: small letters, one of them, no possessives ("Dragon's Eggs" and "Dragon Egg" are one).
function Z.plain(name)
	return (string.gsub(string.gsub(string.lower(Z.one(name or "")), "'s%f[%A]", ""), "'", ""))
end
-- Whether two names are the same monster's, or one is a kind of the other ("Dragon", "Bronze Dragon").
function Z.same(a, b)
	a, b = Z.plain(a), Z.plain(b)
	return a ~= "" and b ~= "" and (string.find(a, b, 1, true) ~= nil or string.find(b, a, 1, true) ~= nil)
end
-- What the monster is really called, when its NPC calls it something else: as learned from the game's own count, as
-- known here, or as one in sight is named; else as told.
function Z.real(name)
	local p = Z.plain(name)
	local known = type(C.S.task_names) == "table" and C.S.task_names[p] or require("kb").called(p)
	if known ~= nil then
		return known
	end
	local ok, list = pcall(function() return game.world:find({ monster = true, within = 150 }) end)
	for _, o in ipairs(ok and list or {}) do
		if o.name ~= nil and Z.plain(o.name) == p then
			return o.name
		end
	end
	return name
end

-- What a task is, from what its NPC says: the monster and how many; or nil.
function Z.task_of(text)
	for _, verb in ipairs({ "destroy", "kill", "slay", "defeat", "eliminate", "hunt down", "hunt", "cull", "thin out" }) do
		local n, rest = string.match(string.lower(text), verb .. " (%d+) (.+)$")
		if n ~= nil then
			-- The same words in their own case.
			local at = string.find(string.lower(text), verb .. " " .. n .. " ", 1, true)
			local name = string.sub(text, at + #verb + #n + 2)
			name = string.match(name, "^(.-)[%.,!;\"]") or name
			for _, cut in ipairs({ " to ", " for ", " in ", " from ", " before ", " near ", " at ", " and " }) do
				local c = string.find(name, cut, 1, true)
				if c ~= nil then
					name = string.sub(name, 1, c - 1)
				end
			end
			name = string.gsub(string.gsub(name, "^the ", ""), "^of the ", "")
			if #name >= 3 then
				return { monster = Z.one(name), many = name, count = tonumber(n) }
			end
		end
	end
	-- Where they are, without how many: "Those Dragon Eggs can be found just outside the village".
	local many = string.match(text, "[Tt]hose ([%a' %-]-) can be found") or string.match(text, "[Tt]hose ([%a' %-]-) are found")
	if many ~= nil and #many >= 3 then
		return { monster = Z.one(many), many = many }
	end
	return nil
end

-- A kill task's own line: how many so far, the monsters, how many in all (nil once done) and whether it is done.
function Z.progress(text)
	local n, name, all = string.match(text, "You have killed (%d+) (.-)! You must kill (%d+)")
	if n ~= nil then
		return tonumber(n), name, tonumber(all), false
	end
	n, name = string.match(text, "You have killed (%d+) (.-)! Your task is complete")
	if n ~= nil then
		return tonumber(n), name, tonumber(n), true
	end
	return nil
end

function Z.say(fmt, ...)
	Z.status = string.format(fmt, ...)
	Z.changed = true
end

-- A line that is not BigBrother's or Tank's own, nor something the player or another player said.
local function theirs(e)
	local t = e.text or ""
	return not (string.find(t, "[Big Brother]", 1, true) or string.find(t, "[Tank]", 1, true)) and e.kind ~= "tell_sent" and e.kind ~= "channel"
		and e.kind ~= "channel_sent" and e.kind ~= "speech" and e.kind ~= "social"
end

-- Someone talking: a channel ("[Trade] Mortarion says, ..."), speech, a tell or an emote. Never a sign a task is done.
local CHANNELS = { trade = true, allegiance = true, fellowship = true, general = true, lfg = true, roleplay = true,
	society = true, olthoi = true, emote = true, tell = true, channel = true, speech = true, social = true }
local function spoken(e, text)
	return CHANNELS[tostring(e.kind)] == true or string.find(text, "^%s*%[[^%]]+%]") ~= nil
		or string.find(text, ' says, "', 1, true) ~= nil or string.find(text, ' tells you, "', 1, true) ~= nil
end
Z.spoken = spoken
-- The game's own count of the task, once it has given one: then only that count says it is done.
local counted = nil

-- The task's monsters fought first (`on`), or as any other again. `focus`: the others left alone meanwhile, unless
-- they come at you (Lazy Mode, which walks you to the next one).
function Z.first(monster, on, focus)
	return require("tank").ask("bb_do", { what = "target", monster = monster, on = on == true, focus = focus == true or nil })
end
function Z.first_words(what)
	if require("rynth").on() then
		return "the task is " .. what .. ". RynthAI picks its own targets, so they're fought as they come; with Tank hunting (Hunt tab) they're fought first"
	end
	return "the task is " .. what .. ". Those are fought first"
end
-- The task's monster is called something else in the game than its NPC said: that name from here on, and next time.
function Z.rename(name)
	local t = Z.task
	if t == nil or name == nil or name == t.monster or Z.plain(name) ~= Z.plain(t.monster) then
		return false
	end
	local old = t.monster
	t.monster = name
	C.S.task_names = type(C.S.task_names) == "table" and C.S.task_names or {}
	C.S.task_names[Z.plain(name)] = name
	C.spawn("lazy", function()
		C.save()
		Z.first(old, false)
		Z.first(name, true, true)
	end)
	return true
end

-- A kill task taken by hand at Crater Village (Edric Thane's; Rorf's): its monsters fought first in any hunting, until
-- the game says it's done. Kept from one login to the next; forgotten after a day.
Z.GIVERS = { edric = "Edric Thane", cratervillage = "Rorf Legget" }
Z.KEEP_TASK = 24 * 3600
function Z.giver_of(text)
	local who = string.match(text, '^%s*([^"]-) tells you, "')
	for key, name in pairs(Z.GIVERS) do
		if who == name then
			return { key = key, person = name }
		end
	end
	return nil
end
function Z.keep_task(t, e)
	C.S.kill_first = { monster = t.monster, many = t.many, key = e and e.key, at = os.time() }
end
function Z.drop_task()
	local k = C.S.kill_first
	if k ~= nil then
		C.S.kill_first = nil
		C.spawn("lazy", function()
			C.save()
			Z.first(k.monster, false)
		end)
	end
end
C.on("chat.line", function(e)
	if Z.on or not C.loaded or not theirs(e) then
		return
	end
	local text = string.gsub(e.text or "", "%s+$", "")
	local k = C.S.kill_first
	if k ~= nil then
		local _, name, _, done = Z.progress(text)
		if (done and Z.same(name, k.monster)) or os.time() - (k.at or 0) > Z.KEEP_TASK then
			Z.drop_task()
			return
		end
	end
	if string.find(text, ' tells you, "', 1, true) == nil then
		return
	end
	local t = Z.task_of(text)
	local g = t ~= nil and Z.giver_of(text) or nil
	if g == nil then
		return
	end
	t.monster = Z.real(t.monster)
	if k ~= nil and k.monster == t.monster then
		k.at = os.time()
		return
	end
	if k ~= nil then
		Z.drop_task()
	end
	Z.keep_task(t, g)
	C.spawn("lazy", function()
		C.save()
		C.say("%s: %s. Lazy Mode does the whole task for you.", g.person, Z.first_words(t.many))
		Z.first(t.monster, true)
	end)
end)

C.on("chat.line", function(e)
	if not Z.on or not theirs(e) then
		return
	end
	local text = string.gsub(e.text or "", "%s+$", "")
	if listening then
		heard[#heard + 1] = text
	end
	if hunting_since ~= nil and not spoken(e, text) then
		local k, name, all, done = Z.progress(text)
		-- (Another task's count, a fellow's Hell Bovines say, isn't this one's.)
		if k ~= nil and Z.task ~= nil and not Z.same(name, Z.task.monster) then
			return
		end
		if k ~= nil then
			Z.rename(Z.one(name))
			Z.task = Z.task or { monster = Z.one(name), many = name, count = all }
			counted = { k = k, all = all }
			Z.say("Hunting: %d of %d %s", k, all, name)
			if done or k >= all then
				Z.done_line = text
			end
			return
		end
		if counted ~= nil then
			-- "You have killed 6 Black Dragons! You must kill 25" is the word on it; other lines aren't.
			if has_any(text, DONE) and counted.k >= counted.all - 1 then
				Z.done_line = text
			end
			return
		end
		local a, b = string.match(text, "(%d+)%s*/%s*(%d+)")
		if a == nil then
			a, b = string.match(text, "(%d+) of (%d+)")
		end
		if a ~= nil and (string.find(low(text), "kill") or string.find(low(text), "slain") or string.find(low(text), "task")) then
			Z.say("Hunting: %s of %s", a, b)
		end
		local counts = a ~= nil and (string.find(low(text), "kill") or string.find(low(text), "slain") or string.find(low(text), "task"))
		if has_any(text, DONE) or has_any(text, their_words()) or (counts and tonumber(a) >= tonumber(b) and tonumber(b) > 0) then
			Z.done_line = text
		end
	end
end)

-- Runs `start` (which begins one of BigBrother's trips) and waits for that trip to end. Answers whether it began.
-- A trip (to the giver or the kill spot); a monster that comes at you on the way is fought as quest scripts do
-- (Fight everything on the way, chosen for this daily), and the trip taken up again.
local function trip(start, fight_in)
	local QS = require("qscript")
	local IN = require("inroad")
	for _ = 1, fight_in and 200 or 10 do
		for _ = 1, 60 do
			if C.job == nil then
				break
			end
			task.sleep(1000)
		end
		require("quests").last_trip = nil
		local began = start()
		if began == nil then
			return false
		end
		C.wait_for(function() return C.job ~= nil end, 3)
		local met = false
		while C.job ~= nil do
			task.sleep(500)
			IN.on = fight_in or nil
			local at_you = not met and Z.on and QS.attacked()
			IN.on = nil
			if at_you then
				met = QS.why_attacked or true
				C.cancel("a fight on the way")
			end
		end
		if not met then
			-- Ended, but where? A trip that didn't get there (into the wrong portal, no way known) is not one to hunt
			-- at the end of: Sir Bellas's step went in by the Graveyard by mistake, and Tank hunted there.
			local Q = require("quests")
			return not (Q.last_trip ~= nil and Q.last_trip.arrived == false)
		end
		QS.fight("on the way", nil, met == "in reach" and IN.reach() or met == "a crowd" and 15 or nil)
		if not Z.on then
			return true
		end
	end
	return true
end

-- Whether you're where a trip was going, whatever travel said: in its dungeon (Sir Bellas's trip walks to him and
-- then can't "get up to" a boss as to an NPC, so it says it didn't reach him while you stand in his dungeon: 3.0.0
-- Setup 235 stopped there), within 150 m of it outside, or with `person` in sight. Not in the Graveyard instead.
function Z.there(place, person)
	local QS = require("qscript")
	if person ~= nil and person ~= "" and QS.monster_like ~= nil then
		local ok, o = pcall(function() return game.world:first({ name_contains = person, within = 80 }) end)
		if ok and o ~= nil then
			return true
		end
	end
	if place == nil or place.cell == nil then
		return true
	end
	if QS.dungeon_spot(place) then
		return QS.inside_of(place)
	end
	local p = game.player.position
	return p ~= nil and QS.dist(p, place) <= 150
end

-- "Fight everything on the way" for a daily: true or false as chosen for it (Conquest > Dailies), else nil
-- (Quests' own setting).
function Z.fight_for(e)
	local t = C.S.daily_fight
	if e == nil or type(t) ~= "table" then
		return nil
	end
	return t[e.key]
end

-- Whether a daily asks the players about its kill spot to let you into their fellowship ("xp"): your choice for it,
-- else on for the Crater Village kill tasks (Edric Thane's, and Rorf's dragons), where people hunt together.
Z.XP_DEFAULT = { edric = true, cratervillage = true }
function Z.xp_for(e)
	if e == nil then
		return false
	end
	local t = C.S.daily_xp
	if type(t) == "table" and t[e.key] ~= nil then
		return t[e.key] == true
	end
	return Z.XP_DEFAULT[e.key] == true
end

local function stopped(mine)
	return run ~= mine or not Z.on or not C.in_world()
end

-- To the NPC and a word with them. Answers what they said, or nil and why not.
local function talk(Q, e, mine)
	if not trip(function() return Q.go_entry(e, "npc") end) then
		return nil, "no place is known for " .. e.name .. "'s NPC"
	end
	if stopped(mine) then
		return nil
	end
	local word = e.person or string.match(e.who or "", "^([^,]+)")
	local o = word ~= nil and Q.person(word) or nil
	if o == nil or (o:distance() or 99) > 6 then
		return nil, "didn't reach " .. tostring(word or e.name)
	end
	heard, listening = {}, true
	pawait(act.use(o.id))
	task.sleep(LISTEN * 1000)
	listening = false
	local said = {}
	for _, l in ipairs(heard) do
		if string.find(l, tostring(o.name), 1, true) == 1 or string.find(l, "tells you", 1, true) then
			said[#said + 1] = l
		end
	end
	return #said > 0 and said or heard
end

-- The daily as handed in: to its hand-in NPC when one is set (the Quest Knowledge Base), else to who gave it.
function Z.hand_entry(e)
	local t = e and e.turnin
	if t == nil or (t.name or "") == "" then
		return e
	end
	local at = t.at or require("where").person(t.name)
	return { key = e.key, name = e.name, npc = at, who = t.name, person = t.name, saved = at ~= nil, hours = e.hours }
end

-- The task's monsters fought as any other again.
-- (Edric's, not done yet: still first in whatever hunting you do yourself.)
local function untarget()
	if Z.task ~= nil then
		local t = Z.task
		local k = C.S.kill_first
		local keep = Z.done_line == nil and k ~= nil and Z.same(k.monster, t.monster)
		if not keep then
			C.S.kill_first = nil
		end
		C.spawn("lazy", function()
			Z.first(t.monster, keep)
		end)
	end
end

-- Inside a dungeon Lazy Mode hands the hunt to Pyreal's dungeon patrol (RynthAI), as quest steps do: it roams the
-- dungeon, finds the monsters and fights them. Tank only fights what it sees from where you stand. Answers whether
-- the patrol is on.
Z.patrolling = false
function Z.patrol(monster)
	local QS = require("qscript")
	if not QS.in_dungeon() then
		return false
	end
	Z.patrolling = QS.patrol_on(monster or "the task") == true
	return Z.patrolling
end
local function end_patrol()
	local R = require("rynth")
	if Z.patrolling or (R.on() and R.dunhunt) then
		Z.patrolling = false
		pcall(function() require("qscript").end_patrol() end)
	end
end
-- While the patrol is on: still on? (Gone off, Tank hunts instead, as quest steps do.)
local patrol_looked = 0
local still_at, still_pos = nil, nil
local function patrol_still(monster)
	if Z.patrolling and os.clock() - patrol_looked > 10 then
		patrol_looked = os.clock()
		Z.patrolling = require("qscript").patrol_check(monster or "the task") == true
		-- Gone off: back on (the dungeon is where the patrol is wanted).
		if not Z.patrolling and require("qscript").in_dungeon() then
			C.info("Lazy Mode: the dungeon patrol was off; turning it back on.")
			Z.patrol(monster)
		end
	end
	-- Watchdog: on, but standing still with nothing to fight for 20 seconds: what RynthAI says, and the patrol on again.
	if Z.patrolling then
		local p = game.player.position
		local moved = p ~= nil and (still_pos == nil or require("qscript").dist(p, still_pos) > 2)
		local h = game.player.health
		if moved or require("qscript").foe_at_hand(25) ~= nil then
			still_at, still_pos = os.clock(), p
		elseif still_at ~= nil and os.clock() - still_at > 20 then
			still_at, still_pos = os.clock(), p
			local R = require("rynth")
			C.say("Lazy Mode: standing still 20 seconds with the patrol on. RynthAI says: %s. Starting it again.", R.describe())
			if R.on() then
				R.dungeon_hunt_again()
			else
				Z.patrol(monster)
			end
		end
	end
	return Z.patrolling
end

local function finish(mine, fmt, ...)
	if run == mine then
		HO.drop(Z.claim)
		Z.claim = nil
		require("rynth").no_dunhunt = false
		end_patrol()
		require("qscript").fight_all = nil
		untarget()
		Z.on = false
		hunting_since = nil
		Z.say(fmt, ...)
		C.say(fmt, ...)
	end
end

-- How many of `name` the character carries.
local function carried(name)
	local n = 0
	for _, it in ipairs(game.inventory.items()) do
		if it.name == name then
			n = n + math.max(1, it.stack or 1)
		end
	end
	return n
end
-- RynthAI's dungeon hunt gets no nearer his spot for a minute (none to fight, him not in sight): Pyreal's dungeon map
-- closes every ledge as a wall, so the hunt never goes down one (the pit inside the Augmentation Realm, on the way to
-- Sir Bellas: it ran along the edge, "couldn't get past something"). Big Brother walks you there instead, by Pyreal's
-- own journey, which jumps down a ledge (one you land from unhurt, or that costs up to the health Settings allows),
-- and the hunt goes on from there. Twice at most.
Z.STUCK_SECONDS = 60
function Z.unblock(e, best_at, walks, put, best)
	local QS = require("qscript")
	local d = QS.dist(game.player.position, e.npc)
	if d ~= nil and d < best - 5 then
		put(d, os.clock(), walks)
		return
	end
	if os.clock() - best_at < Z.STUCK_SECONDS or walks >= 2 or QS.foe_at_hand(25) ~= nil
		or (e.person ~= nil and QS.seen_like(e.person, 40) ~= nil) or (d ~= nil and d <= 15) then
		return
	end
	walks = walks + 1
	put(best, os.clock(), walks)
	C.say("Lazy Mode: RynthAI's dungeon hunt has got no nearer %s in a minute (it never goes down a ledge); walking you there instead.", e.person or "the boss")
	end_patrol()
	task.sleep(800)
	local ok, why = QS.walk(e.npc, function()
		return (e.person ~= nil and QS.seen_like(e.person, 30) ~= nil) or (QS.dist(game.player.position, e.npc) or 99) <= 10
	end, e.person or "the boss")
	if not ok and not QS.stopping and not C.cancelled then
		local share = tonumber(C.S.fall_share) or 0
		C.say("Lazy Mode: couldn't walk to %s either (%s).%s", e.person or "the boss", tostring(why),
			share <= 0 and " If the way is down a ledge that would hurt to land from, Settings, \"Trips may jump down ledges that cost up to this much health\" is 0%: only drops you land from unhurt are taken." or "")
	end
	local nd = QS.dist(game.player.position, e.npc)
	put(math.min(best, nd or math.huge), os.clock(), walks)
	if not QS.stopping and not C.cancelled then
		Z.patrol(e.person)
	end
end
-- A daily that is a boss killed for what his corpse gives (Sir Bellas's blank gem): to him, the boss fought first,
-- the loot file told to keep it, and done once it is in the pack.
function Z.boss(Q, e, mine)
	local T = require("tank")
	local had = carried(e.boss)
	Z.say("Going to %s", e.person or e.name)
	local QSx = require("qscript")
	local inside = e.npc ~= nil and QSx.inside_of(e.npc)
	-- A boss in a dungeon: the trip ends as soon as you're inside it; Pyreal's patrol finds him from there.
	local in_dungeon = e.npc ~= nil and QSx.dungeon_spot(e.npc) and function() return QSx.inside_of(e.npc) end or nil
	if not inside and not trip(function() return Q.go_entry(e, "npc", nil, in_dungeon) end) and not stopped(mine) and not Z.there(e.npc, e.person) then
		finish(mine, "Lazy Mode stopped: didn't reach %s (see Travel above), so not fighting where you are.", e.person or e.name)
		return
	end
	if stopped(mine) then
		return
	end
	-- Kept when looted, whatever the loot file says.
	local LX = require("loot")
	if not LX.tick("auggem") and e.boss == "Blank Augmentation Gem" then
		LX.set_tick("auggem", true)
	end
	if e.person ~= nil then
		-- (Fought first; untargeted when Lazy Mode ends, as a task's monsters are.)
		Z.task = { monster = e.person, many = e.person }
	end
	-- RynthAI, in his dungeon, his spot known: straight to him, as with Tank, running past what's on the way unless
	-- "Fight everything on the way" says otherwise (the walk fights only what that allows), and the dungeon hunt held
	-- off: it goes to every monster in the dungeon (Sir Bellas's trip killed everything on the way). The walk jumps
	-- down a ledge where the hunt can't (the Augmentation Realm's pit). Only if the walk can't get there, the hunt.
	local walked = false
	-- (With Tank too, since 28 Dec: where he stands is known, so you're walked there and Tank fights him.)
	if e.npc ~= nil and e.npc.cell ~= nil and QSx.in_dungeon() and QSx.inside_of(e.npc) then
		require("rynth").no_dunhunt = true
		local ok, why = QSx.walk(e.npc, function()
			return (e.person ~= nil and QSx.seen_like(e.person, 30) ~= nil) or (QSx.dist(game.player.position, e.npc) or 99) <= 10
		end, e.person or "the boss")
		if stopped(mine) then
			require("rynth").no_dunhunt = false
			return
		end
		walked = ok == true
		if not walked then
			require("rynth").no_dunhunt = false
			local share = tonumber(C.S.fall_share) or 0
			C.say("Lazy Mode: couldn't walk to %s (%s); %s looks for him instead (it fights what it meets).%s", e.person or "the boss", tostring(why),
				require("rynth").on() and "RynthAI's dungeon hunt" or "Pyreal's dungeon patrol",
				share <= 0 and " If the way is down a ledge that would hurt to land from, Settings, \"Trips may jump down ledges that cost up to this much health\" is 0%: only drops you land from unhurt are taken." or "")
		end
	end
	-- In his dungeon (no walk there): Pyreal's patrol roams it to him and fights. Outside one (or the patrol refused):
	-- Tank hunts, and with nothing in sight for a few seconds you're walked on to where he stands.
	HO.reset()
	Z.claim = HO.want({ name = e.person or e.name, monster = e.person, fresh = true, stay = e.route == nil, patrol = not walked and Z.patrol(e.person) })
	Z.say("Fighting %s until %s is in your pack", e.person or "the boss", e.boss)
	local began = os.clock()
	local looted = {}
	local seek = nil
	if e.person ~= nil and e.npc ~= nil and e.npc.cell ~= nil then
		seek = QSx.seeker(e.person, { e.npc }, 60)
	end
	-- How near his spot the hunt has got, and since when no nearer.
	local best, best_at, walks = math.huge, os.clock(), 0
	while not stopped(mine) do
		task.sleep(1000)
		local patrolling = patrol_still(e.person)
		-- (In a dungeon with RynthAI hunting, its dungeon hunt finds him: no walks of Big Brother's beside it.)
		local rynth_inside = require("rynth").on() and QSx.in_dungeon() and not walked
		if rynth_inside and e.npc ~= nil and e.npc.cell ~= nil and carried(e.boss) <= had then
			Z.unblock(e, best_at, walks, function(b, at, w) best, best_at, walks = b, at, w end, best)
		end
		if seek ~= nil and not patrolling and not rynth_inside and carried(e.boss) <= had then
			pcall(seek)
		end
		if stopped(mine) then
			break
		end
		-- His corpse: the item taken from it (the patrol doesn't loot, and Tank isn't hunting while it roams).
		if carried(e.boss) <= had and e.person ~= nil and QSx.foe_at_hand(12) == nil then
			local ok, list = pcall(function() return game.world:find({ name_contains = "Corpse of " .. e.person, sort = "distance", within = 60 }) end)
			for _, o in ipairs(ok and list or {}) do
				if not looted[o.id] then
					looted[o.id] = true
					if Z.patrolling then
						end_patrol()
						task.sleep(800)
					end
					local box = QSx.to_object(o, 2.5)
					local inside_box = box ~= nil and QSx.open_box(box.id) or nil
					if inside_box ~= nil then
						QSx.take_from(inside_box, e.boss, 1)
					else
						looted[o.id] = nil
					end
					break
				end
			end
		end
		if carried(e.boss) > had then
			T.ask("bb_do", { what = "stop" })
			finish(mine, "Lazy Mode: %s done. %s is in your pack.", e.name, e.boss)
			return
		end
		Z.claim.patrol = Z.patrolling
		local on, whyoff = HO.keep(Z.claim)
		if not on then
			finish(mine, "Lazy Mode stopped: %s.", whyoff)
			return
		end
		Z.patrolling = Z.claim.patrol
		if os.clock() - began > 45 * 60 then
			T.ask("bb_do", { what = "stop" })
			finish(mine, "Lazy Mode stopped: 45 minutes and no %s.", e.boss)
			return
		end
	end
	-- Stopped (Lazy Mode off, Cancel All): RynthAI's dungeon hunt ends with it.
	require("rynth").no_dunhunt = false
	end_patrol()
end

-- The best place known for a task's monsters: seen in the game, or in its data (world.lua). Kept while the task runs.
local spot_for, spot_at = nil, nil
function Z.known_spot(monster)
	if spot_for ~= monster then
		spot_for = monster
		local ok, p = pcall(function() return (require("world").best(monster)) end)
		spot_at = ok and p or nil
	end
	return spot_at
end
-- Dying on a daily Lazy Mode is doing: while Tank hunts it, Tank goes back to where it fell and Lazy Mode goes on;
-- before that (on the way, at the giver) or on a patrol, Lazy Mode goes back itself, as often as quests may.
Z.falls = 0
function Z.hunting()
	return Z.on and hunting_since ~= nil and not Z.patrolling and C.tank.mode == "hunting"
end
function Z.name()
	return Z.e ~= nil and Z.e.name or "the daily"
end
function Z.goes_back()
	return Z.on and Z.e ~= nil and Z.e.boss == nil and not Z.hunting() and C.death_keeps_hunting(C.S.death)
		and require("callouts").busy == nil and require("qscript").may_go_back(Z.falls)
end
-- Answers which death of the run this is. `p`: where you died.
function Z.fall(p)
	Z.falls = Z.falls + 1
	local e, n = Z.e, Z.falls
	local back = { task = Z.task, got = Z.got, at = hunting_since ~= nil and p ~= nil and p.cell ~= nil and { cell = p.cell, x = p.x, y = p.y, z = p.z } or nil }
	-- (The try under way ends; Lazy Mode stays on, so a loop goes on waiting for it.)
	run = run + 1
	local mine = run
	HO.drop(Z.claim)
	Z.claim = nil
	end_patrol()
	hunting_since = nil
	Z.say("Died; going back to %s once you're up, healed and buffed", e.name)
	Z.rising = true
	C.spawn("lazy", function()
		local D = require("death")
		task.sleep(3000)
		C.wait_for(function() return stopped(mine) or C.alive() and C.in_world() and not C.in_portal_space() and D.holding ~= true and C.job == nil end, 900)
		if not stopped(mine) then
			D.make_ready()
		end
		if run == mine then
			Z.rising = false
		end
		if stopped(mine) then
			return
		elseif not C.alive() then
			if Z.goes_back() then
				Z.task, Z.got = back.task, back.got
				Z.fall(back.at)
			else
				finish(mine, "Lazy Mode stopped: you died.")
			end
			return
		end
		Z.went_back = true
		Z.start(require("quests"), e, true, back)
	end)
	return n
end
function Z.start(Q, e, again, back)
	if e == nil then
		return
	end
	-- The John Loop is thirty quests, not one task: its own runner does every scripted one off its timer.
	-- A daily with a quest script of its own (a boss and a hand-in, not a kill count): the script does it.
	local QS = require("qscript")
	local sc = QS.find(e.script or e.name or "")
	if sc ~= nil and e.boss == nil then
		if QS.running ~= nil then
			QS.stop()
		else
			C.spawn("lazy", function()
				QS.fight_all = Z.fight_for(e)
				QS.job_keys = { require("where").job_key("daily", e.key) }
				QS.crier_as = e.name
				QS.run(sc)
				QS.crier_as = nil
				QS.job_keys = nil
				QS.fight_all = nil
			end)
		end
		return
	end
	if e.key == "johnloop" then
		local J = require("johnloop")
		if J.running then
			J.stop()
		else
			C.spawn("john", function()
				QS.fight_all = Z.fight_for(e)
				J.run()
				QS.fight_all = nil
				pcall(function() require("crier").deliver("John Loop") end)
			end)
		end
		return
	end
	QS.fight_all = Z.fight_for(e)
	if not again then
		Z.again = 0
		-- Pyreal's own Auto-Heal or Auto-Buff would stop Tank's heals and buffs the whole task.
		local PA = require("pyauto")
		if not PA.clear("tank", "Lazy Mode") or not PA.clear("travel", "Lazy Mode") then
			return
		end
	end
	-- (A quest script stopped earlier left its "stopping" set: every walk of this one would end at once.)
	if QS.running == nil then
		QS.stopping = false
	end
	run = run + 1
	local mine = run
	Z.on, Z.key, Z.done_line, Z.task, Z.e, Z.got = true, e.key, nil, back and back.task or nil, e, back and back.got or nil
	Z.hunted = false
	if back == nil or not again then
		Z.falls, Z.went_back = 0, nil
	end
	counted = nil
	Z.say("Going to %s", e.name)
	C.say("Lazy Mode on for %s. Press Lazy Mode again to stop.", e.name)
	require("crier").begin("lazy", require("crier").wanted(e.name), e.name)
	C.spawn("lazy", function()
		local T = require("tank")
		if e.boss ~= nil then
			Z.boss(Q, e, mine)
			return
		end
		-- 1. The task.
		Z.say("Going to get the task")
		local said, why = {}, nil
		if not Z.got then
			said, why = talk(Q, e, mine)
		end
		if stopped(mine) then
			return
		elseif said == nil then
			finish(mine, "Lazy Mode stopped: %s.", tostring(why))
			return
		end
		local words = table.concat(said, " ")
		if has_any(words, NOT_NOW) then
			finish(mine, "Lazy Mode stopped: the NPC won't give the task now. They said: %s", string.sub(words, 1, 200))
			return
		end
		Z.got = true
		for _, l in ipairs(said) do
			Z.task = Z.task or Z.task_of(l)
		end
		-- (He names it only as he gives it: asked again partway, it's the one he gave.)
		local kept = C.S.kill_first
		if Z.task == nil and kept ~= nil and kept.key == e.key and os.time() - (kept.at or 0) < Z.KEEP_TASK then
			Z.task = { monster = kept.monster, many = kept.many or kept.monster }
		end
		-- (He didn't say, but the knowledge base does: what's hunted for it.)
		if Z.task == nil then
			local h = require("where").role({ require("where").job_key("daily", e.key) }, "hunt")
			if h ~= nil and (h.what or "") ~= "" then
				Z.task = { monster = h.what, many = h.what }
			end
		end
		if Z.task == nil and (e.hunts or "") ~= "" then
			Z.task = { monster = e.hunts, many = e.hunts }
		end
		if Z.task ~= nil then
			Z.task.monster = Z.real(Z.task.monster)
			C.info("Lazy Mode: %s.", Z.first_words((Z.task.count ~= nil and (Z.task.count .. " ") or "") .. Z.task.many))
			if Z.GIVERS[e.key] ~= nil then
				Z.keep_task(Z.task, e)
			end
			Z.first(Z.task.monster, true, true)
		else
			C.info("Lazy Mode: got the task%s", #said > 0 and (". " .. string.sub(said[#said], 1, 200)) or ".")
		end
		-- 2. Out to hunt.
		if e.spot ~= nil then
			Z.say("Going to the hunting spot")
			-- A kill spot in a dungeon: in it is there; Pyreal's patrol hunts it from where you come in.
			local QSk = require("qscript")
			local in_dungeon = e.spot.cell ~= nil and QSk.dungeon_spot(e.spot) and function() return QSk.inside_of(e.spot) end or nil
			if QSk.dungeon_spot(e.spot) and QSk.inside_of(e.spot) then
				-- (Inside already.)
			elseif not trip(function() return Q.go_entry(e, "spot", nil, in_dungeon) end, in_dungeon == nil) and not stopped(mine) and not Z.there(e.spot) then
				finish(mine, "Lazy Mode stopped: didn't reach the hunting spot for %s.", e.name)
				return
			end
		elseif Z.task ~= nil and Z.known_spot(Z.task.monster) ~= nil then
			-- (None saved: the best one known for the task's monsters.)
			local at = Z.known_spot(Z.task.monster)
			C.say("Lazy Mode: no hunting spot saved for %s; going to where %s are known to be. Save Kill Spot Here sets your own.", e.name, Z.task.many or Z.task.monster)
			local QSk = require("qscript")
			local ok, why = QSk.walk(at, function() return QSk.dungeon_spot(at) and QSk.inside_of(at) or QSk.seen_like(Z.task.monster, 40) ~= nil end, Z.task.monster)
			if not ok and not stopped(mine) then
				finish(mine, "Lazy Mode stopped: couldn't get to where the %s are (%s).", Z.task.many or Z.task.monster, tostring(why))
				return
			end
		elseif back ~= nil and back.at ~= nil then
			-- (None saved: where you were hunting when you died.)
			local ok, why2 = require("qscript").walk(back.at, nil, "where you died")
			if not ok and not stopped(mine) then
				finish(mine, "Lazy Mode stopped: couldn't get back to where you died (%s).", tostring(why2))
				return
			end
		else
			C.say("Lazy Mode: no hunting spot saved for %s, so hunting here. Save Spot Here sets one.", e.name)
		end
		if stopped(mine) then
			return
		end
		if e.route ~= nil then
			T.set("Route", e.route)
		end
		-- Others hunting here: into their fellowship, so the kills count quicker.
		if Z.xp_for(e) and game.player.fellowship == nil then
			Z.say("Asking players here to let you into their fellowship")
			require("fellow").ask_nearby(80, 4, function() return stopped(mine) end)
			if stopped(mine) then
				return
			end
		end
		Z.done_line = nil
		hunting_since = os.clock()
		Z.hunted = true
		local began = hunting_since
		-- In a dungeon: Pyreal's patrol roams it and fights the task's monsters. Else (or refused): Tank hunts.
		HO.reset()
		Z.claim = HO.want({ name = e.name, fresh = true, stay = e.route == nil, patrol = Z.patrol(Z.task and Z.task.monster or e.name) })
		Z.say(Z.patrolling and "Patrolling the dungeon until the task is done" or "Hunting until the task is done")
		local away_since = nil
		local S = require("step")
		-- With nothing in sight for a few seconds, to the nearest of the task's monsters about the kill spot (or about
		-- where the game's data places them), as the tusk and pincer quests do; none about, back to the spot.
		local seek, seek_for = nil, nil
		local function seek_task()
			seek, seek_for = nil, Z.task ~= nil and Z.task.monster or nil
			if seek_for == nil then
				return
			end
			local QS = require("qscript")
			local home = Q.find(e.key) and Q.find(e.key).spot or e.spot
			local spots, known = QS.spots_for(Z.task.monster, home)
			if known then
				seek = QS.seeker(Z.task.monster, spots, #spots > 1 and 20 or 30)
			elseif home ~= nil and home.cell ~= nil then
				seek = QS.seeker(Z.task.monster, { home }, C.S.lazy_leash or 60)
			end
		end
		while not stopped(mine) and Z.done_line == nil do
			task.sleep(1000)
			-- (Its real name, once one is in sight; and one looked for by the name it has.)
			if Z.task ~= nil and Z.task.monster ~= nil then
				Z.rename(Z.real(Z.task.monster))
				if seek_for ~= Z.task.monster then
					seek_task()
				end
			end
			local patrolling = patrol_still(Z.task and Z.task.monster or e.name)
			if seek ~= nil and not patrolling and not (require("rynth").on() and require("qscript").in_dungeon()) and C.job == nil and C.tank.mode == "hunting" then
				pcall(seek)
			end
			-- Kept near the kill spot: walked back to it once well away for a while.
			local spot = Q.find(e.key) and Q.find(e.key).spot or e.spot
			local a, b = S.meters(game.player.position), S.meters(spot)
			local far = a ~= nil and b ~= nil and math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) > (C.S.lazy_leash or 60)
			if far and not patrolling and C.job == nil and C.tank.mode == "hunting" then
				away_since = away_since or os.clock()
				if os.clock() - away_since > 15 then
					away_since = nil
					C.info("Lazy Mode: drifted from the kill spot, going back.")
					trip(function() return Q.go_entry(Q.find(e.key) or e, "spot") end)
					if stopped(mine) then
						return
					end
					HO.moved(Z.claim)
					HO.back("hunt")
				end
			else
				away_since = nil
			end
			-- Kept hunting; ended for good by something else (you, a full pack, a death): Lazy Mode ends too.
			Z.claim.patrol = Z.patrolling
			local on, whyoff = HO.keep(Z.claim)
			if not on then
				finish(mine, "Lazy Mode stopped: %s.", whyoff)
				return
			end
			Z.patrolling = Z.claim.patrol
			if os.clock() - began > LONGEST then
				T.ask("bb_do", { what = "stop" })
				finish(mine, "Lazy Mode stopped: three hours and the task isn't done.")
				return
			end
		end
		if stopped(mine) then
			return
		end
		hunting_since = nil
		HO.drop(Z.claim)
		Z.claim = nil
		untarget()
		end_patrol()
		C.toast("Lazy Mode: the task looks done (%s). Going back.", string.sub(Z.done_line, 1, 160))
		-- A last look round for loot, then back.
		task.sleep(5000)
		T.ask("bb_do", { what = "stop" })
		task.sleep(1000)
		-- 3. Handed in: to whom you said it's handed in to (the Quest Knowledge Base), else its giver.
		Z.say("Handing the task in")
		said, why = talk(Q, Z.hand_entry(e), mine)
		if stopped(mine) then
			return
		elseif said == nil then
			finish(mine, "Lazy Mode stopped on the way back: %s.", tostring(why))
			return
		end
		-- The NPC tells the task again ("Those Black Dragons can be found..."), or the count isn't there yet: not done.
		local reply = table.concat(said, " ")
		local not_yet = (counted ~= nil and counted.k < counted.all)
			or (not has_any(reply, DONE) and (has_any(reply, NOT_YET) or Z.task_of(reply) ~= nil))
		if not_yet then
			Z.again = (Z.again or 0) + 1
			if Z.again <= 2 then
				finish(mine, "Lazy Mode: %s says the task isn't done yet, so back to hunting.", (string.match(e.who or "", "^([^,]+)") or "the NPC"))
				C.spawn("lazy", function() Z.start(Q, e, true) end)
			else
				finish(mine, "Lazy Mode stopped: %s keeps saying the task isn't done. Check it yourself.", (string.match(e.who or "", "^([^,]+)") or "the NPC"))
			end
			return
		end
		Q.mark_entry_done(e)
		if #said > 0 then
			C.info("%s", string.sub(said[#said], 1, 220))
		end
		finish(mine, "%s is done. Now stop being lazy and go do something yourself!", e.name)
		require("crier").finish("lazy", true, e.name)
	end)
end

-- Whether Lazy Mode can do a daily by itself: it has a script, or it is a task with its giver's place and a kill spot
-- saved (a boss: his place). Counts (kills toward a task) are not dailies of their own.
function Z.alone(e)
	if e == nil or e.count ~= nil then
		return false
	end
	if e.key == "johnloop" or require("qscript").find(e.script or e.name or "") ~= nil then
		return true
	end
	return e.npc ~= nil and (e.spot ~= nil or e.boss ~= nil) and (e.person ~= nil or (e.who or "") ~= "")
end

-- Do All Ready: every ready daily Lazy Mode can do by itself, one after another (coin kill tasks among them). A
-- daily Lazy Mode stops on (refused, hunting stopped) is left and the next one done.
Z.all_on = false
function Z.all(Q)
	if Z.all_on then
		Z.all_on = false
		Z.stop()
		local QS = require("qscript")
		if QS.running ~= nil then
			QS.stop()
		end
		local J = require("johnloop")
		if J.running then
			J.stop()
		end
		C.say("Do All Ready off.")
		Z.changed = true
		return
	end
	Z.all_on = true
	require("crier").queue = {}
	Z.changed = true
	C.spawn("lazyall", function()
		local todo = {}
		for _, e in ipairs(Q.list(false)) do
			C.breathe(2)
			-- (Steps worked out and never yet run to their end: started by you the first time, not by this.)
			local QS = require("qscript")
			if e.ready and Z.alone(e) and not QS.untried(QS.find(e.script or e.name or "")) then
				todo[#todo + 1] = e
			end
		end
		if #todo == 0 then
			Z.all_on = false
			Z.changed = true
			C.say("Nothing ready that Lazy Mode can do by itself. For a kill task, select its giver and press Save Selected NPC, then stand where its monsters are and press Save Kill Spot Here.")
			return
		end
		C.say("Do All Ready: %d dailies (%s). Press Do All Ready again to stop.", #todo, table.concat((function()
			local n = {}
			for _, e in ipairs(todo) do
				n[#n + 1] = e.name
			end
			return n
		end)(), ", "))
		local QS, J = require("qscript"), require("johnloop")
		local done = 0
		for i, e in ipairs(todo) do
			if not Z.all_on then
				break
			end
			Z.all_status = string.format("%d of %d: %s", i, #todo, e.name)
			Z.changed = true
			Z.start(Q, e)
			task.sleep(2000)
			-- Over once nothing of it has run for 5 s (Lazy Mode goes back to hunting by itself when told the task
			-- isn't done yet, after a moment off).
			local idle = 0
			while Z.all_on and idle < 5 do
				task.sleep(1000)
				if Z.on or QS.running ~= nil or J.running or C.job ~= nil then
					idle = 0
				else
					idle = idle + 1
				end
			end
			local now = Q.find(e.key)
			if now ~= nil and not now.ready then
				done = done + 1
			end
		end
		local was = Z.all_on
		Z.all_on, Z.all_status = false, nil
		Z.changed = true
		if was then
			C.say("Do All Ready finished: %d of %d done.", done, #todo)
			pcall(function() require("crier").deliver("Do All Ready") end)
		end
	end)
end

function Z.stop()
	require("rynth").no_dunhunt = false
	end_patrol()
	if Z.on then
		untarget()
		run = run + 1
		HO.drop(Z.claim)
		Z.claim = nil
		Z.on, hunting_since, listening = false, nil, false
		Z.say("Off")
		C.say("Lazy Mode off. Tank keeps doing whatever it was doing.")
	end
end

return Z
