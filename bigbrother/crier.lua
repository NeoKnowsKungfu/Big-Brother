-- Reward items given away to the Town Crier (28 Dec 04:52: "give all of the rewards like the jewelry, the treated medkits
-- and anything else (other than trade notes and other currencies) to the nearest town crier").
-- Off everywhere until switched on: for a loop (lp.crier), a daily or quest (C.S.crier_for[name]), or all quests, dailies
-- and callouts (C.S.crier_on).
-- Only what was just handed to you goes: an item an NPC said it gave you ("Black Market Behdo gives you Treated Healing
-- Kit.") that wasn't in your packs when the quest or loop began; of a stack that grew, only what it grew by. Never
-- money, notes, keys and the like, an item some quest asks for, one marked Mine or Keep, or one you've named.
local C = require("core")
local CR = {}

CR.queue, CR.cap, CR.changed = {}, nil, false
-- Words of what's never given away. (Whole words.)
CR.NEVER = { "note", "notes", "coin", "coins", "pyreal", "pyreals", "pea", "peas", "key", "keys", "token", "tokens", "fragment", "fragments",
	"augmentation", "egg", "luminance", "salvage", "salvaged", "ribbon", "ribbons", "commendation", "commendations", "stamp", "stamps", "contract",
	"shard", "shards", "medallion", "seal", "deed", "writ" }

local function low(s)
	return string.lower(tostring(s or ""))
end
local function stack(it)
	return math.max(1, tonumber(it.stack) or 1)
end
local function marked(it)
	return type(C.S.marks) == "table" and C.S.marks[tostring(it.id)] ~= nil
end

-- Whether the rewards of this quest, daily or callout go to the crier.
function CR.wanted(name)
	local own = CR.own(name)
	if own ~= nil then
		return own
	end
	return C.S.crier_on == true
end
-- A quest's or daily's own settings, the same wherever they're changed (Quests, Dailies, Custom loops): whether its
-- rewards go (true, false, or nil: not chosen), and what of them never does (names with, commas between).
function CR.key(name)
	local sc = name ~= nil and require("qscript").find(name) or nil
	return sc ~= nil and sc.name or tostring(name or "")
end
local function by_name(t, name)
	if type(t) ~= "table" or name == nil then
		return nil
	end
	if t[name] ~= nil then
		return t[name]
	end
	local n = low(name)
	for k, v in pairs(t) do
		if low(k) == n then
			return v
		end
	end
	return nil
end
function CR.own(name)
	local v = by_name(C.S.crier_for, name)
	if v == nil then
		return nil
	end
	return v == true
end
function CR.keep_of(name)
	return tostring(by_name(C.S.crier_keep_for, name) or "")
end
local function put(field, name, v)
	local t = type(C.S[field]) == "table" and C.S[field] or {}
	for k in pairs(t) do
		if low(k) == low(name) then
			t[k] = nil
		end
	end
	t[name] = v
	C.S[field] = t
	C.save()
	CR.changed = true
end
function CR.set_own(name, v)
	put("crier_for", name, v)
end
function CR.set_keep(name, words)
	words = string.match(tostring(words or ""), "^%s*(.-)%s*$")
	put("crier_keep_for", name, words ~= "" and words or nil)
end
local function has_word(words, n)
	for w in string.gmatch(low(words), "[^,;]+") do
		w = string.match(w, "^%s*(.-)%s*$")
		if w ~= "" and string.find(n, w, 1, true) then
			return true
		end
	end
	return false
end

-- The items quests ask for, by name in lower case: a hand-in given back, or a reward the next quest wants, stays.
local asked, asked_of = nil, nil
function CR.asked_for()
	local all = require("qscript").all()
	if asked == nil or asked_of ~= all then
		local out, n = {}, 0
		for _, sc in pairs(all) do
			n = n + 1
			if n % 40 == 0 then
				C.breathe(2)
			end
			for _, s in ipairs(sc.steps or {}) do
				if s.a ~= nil and (s.op == "give" or s.op == "have" or s.op == "useon" or s.op == "collect" or s.op == "loot" or s.op == "pickup" or s.op == "grab" or s.op == "search") then
					out[low(s.a)] = true
				end
			end
		end
		asked, asked_of = out, all
	end
	return asked
end
-- Why an item is never given away, or nil.
function CR.keeps(it)
	local n = low(it.name)
	for _, w in ipairs(CR.NEVER) do
		if string.find(n, "%f[%a]" .. w .. "%f[%A]") then
			return "money, a key or the like"
		end
	end
	if has_word(C.S.crier_keep, n) then
		return "on your list"
	end
	if marked(it) then
		return "marked"
	end
	-- (An asked-for item by its whole name, or part of it: scripts name some in part.)
	for a in pairs(CR.asked_for()) do
		if n == a or (#a >= 6 and string.find(n, a, 1, true)) then
			return "a quest asks for it"
		end
	end
	return nil
end

-- Whether something that runs many quests is under way: what they gave you goes at its end, in one trip.
local function batch()
	local okL, L = pcall(require, "loops")
	local okJ, J = pcall(require, "johnloop")
	return (okL and L.running ~= nil) or require("lazy").all_on == true or (okJ and J.running and true or false)
end

-- Whether a loop's go: its own choice, else the general one.
function CR.loop_wanted(lp)
	if lp ~= nil and lp.crier ~= nil then
		return lp.crier == true
	end
	return C.S.crier_on == true
end

-- What you carry as it begins. `owner`: "loop", "lazy" or "quest"; `on`: whether to take note at all. Inside a loop or a
-- daily's own run, a quest's doesn't begin anew.
-- `name`: the quest it is (a loop tells of each as it comes to it: CR.from). `lp`: the loop.
function CR.begin(owner, on, name, lp)
	local cap = CR.cap
	if cap ~= nil and cap.owner ~= owner and owner ~= "loop" then
		if (cap.owner == "loop" and require("loops").running ~= nil) or (cap.owner == "lazy" and require("lazy").on == true) then
			return false
		end
	end
	-- (Left from one that was stopped: those stay yours.)
	if owner == "loop" or not batch() then
		CR.queue = {}
	end
	local note = on == true
	for _, n in ipairs(lp ~= nil and lp.items or {}) do
		note = note or CR.own(CR.key(n)) == true
	end
	CR.cap = { owner = owner, on = note, all = on == true, quest = name, before = {}, named = {}, keep = {}, any = false }
	if note then
		for _, it in ipairs(game.inventory.items()) do
			CR.cap.before[it.id] = stack(it)
		end
	end
	return true
end
-- In a loop: the quest whose rewards come next.
function CR.from(name)
	if CR.cap ~= nil and CR.cap.owner == "loop" then
		CR.cap.quest = name ~= nil and CR.key(name) or nil
	end
end
-- "X gives you 2 Trade Notes (250,000)." while one is under way.
C.on("chat.line", function(e)
	local cap = CR.cap
	if cap == nil or not cap.on or e == nil or e.kind == "tell" or e.kind == "speech" or e.kind == "channel" or e.kind == "fellowship" or e.kind == "allegiance" then
		return
	end
	local text = tostring(e.text or "")
	if string.find(text, 'says, "', 1, true) or string.find(text, 'tells you, "', 1, true) then
		return
	end
	local giver, what = string.match(text, "^(.-) gives you (.-)%.?%s*$")
	if what == nil or what == "" then
		return
	end
	-- (An NPC's only: what a player hands you is a gift, not a reward. One not in sight isn't counted either.)
	local okw, o = pcall(function() return game.world:first({ name = giver, sort = "distance", within = 60 }) end)
	if not okw or o == nil or o.class == "Player" or o.class == "Monster" or tostring(o.name) ~= giver then
		return
	end
	local n, rest = string.match(what, "^(%d+) (.+)$")
	local name = low(rest or what)
	cap.named[name] = (cap.named[name] or 0) + (tonumber(n) or 1)
	-- (Kept by the quest it came from: its own choice, or its own words.)
	local go = cap.all
	if cap.quest ~= nil then
		local own = CR.own(cap.quest)
		if own ~= nil then
			go = own
		end
		go = go and not has_word(CR.keep_of(cap.quest), name)
	end
	if go then
		cap.any = true
	else
		cap.keep[name] = (cap.keep[name] or 0) + (tonumber(n) or 1)
	end
end)
-- The name it was given by that is this item's, or nil: whole, in the plural, or with its material before it.
local function given_as(cap, it)
	local n = low(it.name)
	if n == "" then
		return nil
	end
	if (cap.named[n] or 0) > 0 then
		return n
	end
	for g, left in pairs(cap.named) do
		if left > 0 and (g == n .. "s" or string.sub(g, -#n - 1) == " " .. n) then
			return g
		end
	end
	return nil
end
-- It's over (`ok`: done): what it gave you put with what's to go.
function CR.close(owner, ok)
	local cap = CR.cap
	if cap == nil or cap.owner ~= owner then
		return
	end
	CR.cap = nil
	if not cap.on or not ok or not cap.any then
		return
	end
	for _, it in ipairs(game.inventory.items()) do
		local more = stack(it) - (cap.before[it.id] or 0)
		if more > 0 and (it.wielder or 0) == 0 then
			local g = given_as(cap, it)
			if g ~= nil then
				more = math.min(more, cap.named[g])
				cap.named[g] = cap.named[g] - more
				local stay = math.min(more, cap.keep[g] or 0)
				if stay > 0 then
					cap.keep[g] = cap.keep[g] - stay
					more = more - stay
				end
				if more > 0 and CR.keeps(it) == nil then
					CR.queue[it.id] = (CR.queue[it.id] or 0) + more
				end
			end
		end
	end
end

-- The Town Crier: one in sight within 80 m; the nearest one within 250 m on foot; else the Marketplace's.
CR.NAME, CR.MARKET_NAME = "Town Crier", "Conquest Town Crier"
local function in_sight(within)
	local ok, o = pcall(function() return game.world:first({ name_contains = CR.NAME, sort = "distance", within = within }) end)
	return ok and o ~= nil and o.class ~= "Corpse" and o or nil
end
local function in_market()
	local p = game.player.position
	return p ~= nil and math.floor((p.cell or 0) / 0x10000) == require("loops").MARKET
end
function CR.find()
	local o = in_sight(80)
	if o ~= nil then
		return o.name, o.position
	end
	if not in_market() then
		local A, best, bd = require("anchor"), nil, 250
		for _, line in ipairs(require("places").lines(CR.NAME)) do
			local at = require("places").spot(line)
			local d = at ~= nil and A.distance(at, game.player.position) or nil
			if d ~= nil and d < bd then
				best, bd = at, d
			end
		end
		if best ~= nil then
			return CR.NAME, best
		end
		if not C.recall(function() return C.type("/mp") end) then
			return nil, "couldn't get to the Marketplace"
		end
		task.sleep(1500)
	end
	C.wait_for(function()
		o = in_sight(200)
		return o ~= nil or C.cancelled
	end, 8)
	if o ~= nil then
		return o.name, o.position
	end
	local at = C.S.npc_at and C.S.npc_at[CR.MARKET_NAME]
	if at ~= nil then
		return CR.MARKET_NAME, at
	end
	return nil, "Big Brother hasn't seen where the Marketplace's Town Crier stands yet: walk up to him once"
end

-- Everything put by, given to him. In a task, with no job under way. Answers how many went.
function CR.deliver(who)
	local list, words = {}, {}
	for id, n in pairs(CR.queue) do
		local it = game.world:get(id)
		-- (Looked at again: worn, marked or used up since.)
		if it ~= nil and (it.wielder or 0) == 0 and CR.keeps(it) == nil then
			list[#list + 1] = { id = id, n = math.min(n, stack(it)), name = tostring(it.name) }
		end
	end
	CR.queue = {}
	if #list == 0 or not C.alive() or not C.in_world() then
		return 0
	end
	table.sort(list, function(a, b) return a.name < b.name end)
	local began, QS = os.clock(), require("qscript")
	C.say("%s: taking %d reward item%s to the Town Crier.", who or "Rewards", #list, #list == 1 and "" or "s")
	local name, at = CR.find()
	local o, why = nil, at
	if name ~= nil then
		QS.stopping = false
		o, why = QS.reach(name, at, 3)
	end
	if o == nil then
		C.say("%s: the rewards stay in your pack: %s.", who or "Rewards", tostring(why))
		return 0
	end
	local gone, refused, in_row = 0, 0, 0
	for _, x in ipairs(list) do
		if C.halted(began) or not C.alive() or in_row >= 3 then
			break
		end
		local it = game.world:get(x.id)
		if it ~= nil and (it.wielder or 0) == 0 then
			local had = stack(it)
			local good, ok = pcall(function()
				if x.n < had then
					return pawait(items.give(x.id, o.id, x.n))
				end
				return pawait(items.give(x.id, o.id))
			end)
			if good and ok then
				gone, in_row = gone + 1, 0
				words[x.name] = (words[x.name] or 0) + x.n
			else
				refused, in_row = refused + 1, in_row + 1
			end
			task.sleep(700)
		end
	end
	local said = {}
	for n, k in pairs(words) do
		said[#said + 1] = k > 1 and string.format("%d %s", k, n) or n
	end
	table.sort(said)
	C.say("%s: gave %s to the %s.%s", who or "Rewards", gone > 0 and table.concat(said, ", ") or "nothing", tostring(o.name),
		refused > 0 and string.format(" %d he wouldn't take stay in your pack.", refused) or "")
	CR.changed = true
	return gone
end
-- Partway through a loop, the packs full: what's to go so far is given now, and the taking note goes on.
function CR.pass(who)
	local cap = CR.cap
	CR.close("loop", true)
	pcall(CR.deliver, who)
	CR.cap = cap
	cap.named, cap.keep, cap.any, cap.before = {}, {}, false, {}
	for _, it in ipairs(game.inventory.items()) do
		cap.before[it.id] = stack(it)
	end
end
-- At the end of one quest or daily: given now, or at the end of the loop, Do All Ready or John Loop it's part of.
function CR.finish(owner, ok, who)
	CR.close(owner, ok)
	if not batch() and next(CR.queue) ~= nil then
		pcall(CR.deliver, who)
	end
end

return CR
