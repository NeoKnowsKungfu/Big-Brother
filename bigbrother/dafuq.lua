-- DAFUQ: what just killed you. The game's own lines (combat, magic, game text) and your health, stamina and mana
-- second by second are kept as you play; when you die, the last 45 seconds of them are kept with a summary of who
-- hit you and how hard, for the Hunt tab, chat, a file and Collect Logs. The last five deaths are kept.

local C = require("core")
local DQ = {}

local WINDOW = 45      -- seconds before the death that are kept
local KEEP = 5         -- deaths kept
local MOST = 400       -- lines held while playing
local FULL = 2         -- deaths that keep their whole timeline

-- What's kept, written to the character's store in a frame of its own (a fresh slice of the time budget). In a task.
-- (Pyreal hands back a copy at every read of a store: the deaths are read once per character and kept here.)
local mem, mem_for = nil, nil
function DQ.write(d)
	C.breathe(math.huge)
	mem, mem_for = d, game.player and game.player.name
	store.character.bigbrother_dafuq = d
end

local held = {}        -- { at = os.time(), clock = "21:41:07", kind, text }
local vitals = {}      -- { at, h, s, m } a second

-- Someone talking (a channel, a tell, another player's spell words): not what happened to you.
local function chatter(e, text)
	local k = tostring(e.kind)
	if k == "tell" or k == "tell_sent" or k == "channel" or k == "channel_sent" or k == "speech" or k == "emote" or k == "social"
		or k == "allegiance" or k == "fellowship" or k == "trade" or k == "general" or k == "lfg" then
		return true
	end
	if string.find(text, "^%s*%[%d+%]") or string.find(text, "<Tell:", 1, true) then
		return true
	end
	return string.find(text, "[Big Brother]", 1, true) ~= nil and not string.find(text, "Tank", 1, true)
end

C.on("chat.line", function(e)
	local text = string.gsub(tostring(e.text or ""), "%s+$", "")
	if text == "" or chatter(e, text) then
		return
	end
	held[#held + 1] = { at = os.time(), clock = os.date("%H:%M:%S"), kind = tostring(e.kind), text = string.sub(text, 1, 240) }
	if #held > MOST then
		table.remove(held, 1)
	end
end)

local function share(v)
	local x = game.player[v]
	if type(x) ~= "table" or not x.max or x.max == 0 then
		return nil
	end
	return math.floor(100 * (x.current or 0) / x.max + 0.5)
end

-- Your vitals a second (a cheap read: three numbers).
C.spawn("dafuq", function()
	while true do
		task.sleep(1000)
		local ok, h, s, m = pcall(function() return share("health"), share("stamina"), share("mana") end)
		if ok and h ~= nil then
			vitals[#vitals + 1] = { at = os.time(), h = h, s = s, m = m }
			if #vitals > WINDOW + 15 then
				table.remove(vitals, 1)
			end
		end
	end
end)

-- Who hit you, from a line: "Black Dragon scratches your foot for 11 points of slashing damage!",
-- "Bronze Dragon incinerates you for 156 points with Flame Arc VI." Answers the attacker and the damage, or nil.
function DQ.hit(text)
	text = string.gsub(text, "^Critical hit! ", "")
	text = string.gsub(text, "^Overpower! ", "")
	text = string.gsub(text, "^Sneak Attack! ", "")
	local who, n = string.match(text, "^(.-) %a+ you for (%d+) points")
	if who == nil then
		who, n = string.match(text, "^(.-) %a+ your [%a ]- for (%d+) points")
	end
	if who == nil then
		n, who = string.match(text, "^You lose (%d+) points of %a+ due to (.-) casting")
	end
	if who ~= nil and not string.find(who, "^You") then
		return who, tonumber(n)
	end
	return nil
end

-- A summary of the lines: who did how much, the biggest hits, and what went wrong on your side.
function DQ.summary(lines, vit)
	local by, order, biggest, total = {}, {}, {}, 0
	local heals, nomana, busy, resisted, fizzled = 0, 0, 0, 0, 0
	for i, l in ipairs(lines) do
		-- (A few hundred lines of patterns: a slower PC's frame is filled well before the end.)
		if i % 10 == 0 then
			C.breathe()
		end
		local who, n = DQ.hit(l.text)
		if who ~= nil then
			if by[who] == nil then
				by[who] = 0
				order[#order + 1] = who
			end
			by[who] = by[who] + n
			total = total + n
			biggest[#biggest + 1] = { n = n, text = l.clock .. " " .. l.text }
		end
		local t = string.lower(l.text)
		if string.find(t, "you cast .* and restore") then
			heals = heals + 1
		elseif string.find(t, "enough mana", 1, true) then
			nomana = nomana + 1
		elseif string.find(t, "too busy", 1, true) then
			busy = busy + 1
		elseif string.find(t, "resists your spell", 1, true) then
			resisted = resisted + 1
		elseif string.find(t, "fizzle", 1, true) then
			fizzled = fizzled + 1
		end
	end
	table.sort(order, function(a, b) return by[a] > by[b] end)
	table.sort(biggest, function(a, b) return a.n > b.n end)
	local out = {}
	local parts = {}
	for i = 1, math.min(5, #order) do
		parts[#parts + 1] = string.format("%s %d", order[i], by[order[i]])
	end
	out[#out + 1] = string.format("Damage taken in the last %d seconds: %d%s", WINDOW, total, #parts > 0 and (" (" .. table.concat(parts, ", ") .. ")") or "")
	for i = 1, math.min(3, #biggest) do
		out[#out + 1] = "Big hit: " .. biggest[i].text
	end
	local v1, v2 = vit[1], vit[#vit]
	if v1 ~= nil and v2 ~= nil then
		local low_m = 100
		for _, v in ipairs(vit) do
			low_m = math.min(low_m, v.m or 100)
		end
		out[#out + 1] = string.format("Health %d%% -> %d%%, stamina %d%% -> %d%%, mana %d%% -> %d%% (lowest mana %d%%)",
			v1.h or 0, v2.h or 0, v1.s or 0, v2.s or 0, v1.m or 0, v2.m or 0, low_m)
	end
	local trouble = {}
	if heals > 0 then trouble[#trouble + 1] = heals .. " heals cast" end
	if nomana > 0 then trouble[#trouble + 1] = nomana .. " casts without the mana" end
	if busy > 0 then trouble[#trouble + 1] = busy .. " \"too busy\"" end
	if resisted > 0 then trouble[#trouble + 1] = resisted .. " of your spells resisted" end
	if fizzled > 0 then trouble[#trouble + 1] = fizzled .. " fizzles" end
	if #trouble > 0 then
		out[#out + 1] = "Your side: " .. table.concat(trouble, ", ")
	end
	return out
end

local function deaths()
	local who = game.player and game.player.name
	if mem ~= nil and mem_for == who then
		return mem
	end
	local ok, d = pcall(function() return store.character.bigbrother_dafuq end)
	mem, mem_for = (ok and type(d) == "table") and d or {}, who
	return mem
end
DQ.deaths = deaths

-- You died: the last WINDOW seconds kept, newest death first.
function DQ.died()
	local now = os.time()
	local lines, vit = {}, {}
	for _, l in ipairs(held) do
		if now - l.at <= WINDOW + 2 then
			lines[#lines + 1] = l
		end
	end
	for _, v in ipairs(vitals) do
		if now - v.at <= WINDOW then
			vit[#vit + 1] = v
		end
	end
	-- The timeline: the lines, with your vitals every 5 seconds between them.
	local timeline, last_v = {}, -100
	local vi = 1
	for n, l in ipairs(lines) do
		if n % 10 == 0 then
			C.breathe()
		end
		while vi <= #vit and vit[vi].at <= l.at do
			if vit[vi].at - last_v >= 5 then
				last_v = vit[vi].at
				timeline[#timeline + 1] = { os.date("%H:%M:%S", vit[vi].at), string.format("-- you: health %d%%, stamina %d%%, mana %d%%", vit[vi].h or 0, vit[vi].s or 0, vit[vi].m or 0) }
			end
			vi = vi + 1
		end
		timeline[#timeline + 1] = { l.clock, l.text }
	end
	while #timeline > 120 do
		table.remove(timeline, 1)
	end
	local summary = DQ.summary(lines, vit)
	-- Your health a second, oldest first, for the advice (a few dozen numbers: kept for every death).
	local hp = {}
	for _, v in ipairs(vit) do
		hp[#hp + 1] = v.h
	end
	local d = deaths()
	table.insert(d, 1, { when = os.date("%Y-%m-%d %H:%M:%S"), summary = summary, lines = timeline, hp = hp })
	while #d > KEEP do
		table.remove(d)
	end
	-- Only the newest deaths keep their whole timeline; the older ones their summary and body. (What's kept is
	-- written whole each time: five deaths of 120 lines each were too much to write in one frame.)
	for i = FULL + 1, #d do
		d[i].lines = nil
	end
	DQ.write(d)
	DQ.changed = true
	C.say("DAFUQ: %s. The whole story is at the bottom of the Hunt tab.", (summary[1] or "you died"))
	local tip = DQ.advice()
	if tip ~= nil then
		C.say("DAFUQ: %s", tip.text)
	end
end

-- Advice from the last deaths: what "Get out of a fight I'm losing" (Hunt tab, Big Brother Mode box) should be set
-- to, to have caught them, or that it can't, and Big Brother Mode if it's off. From each death's health a
-- second: the health a recall's time (LEAD seconds) before the end is the mark that leaves time to get out, and the
-- dips under it are how many times to ask for. Answers { text, pct, times } (pct nil: nothing to set), or nil
-- when there's nothing to say.
DQ.LEAD = 6
DQ.LOOK = 3
local function dips(hp, mark, upto)
	local n, under = 0, false
	for i = 1, upto do
		local h = hp[i]
		if h ~= nil and h < mark and not under then
			n, under = n + 1, true
		elseif h ~= nil and h >= mark + 15 then
			under = false
		end
	end
	return n
end
function DQ.advice()
	local all = deaths()
	local need, fast, used, many, quick = 0, 0, 0, 0, 0
	for i = 1, math.min(DQ.LOOK, #all) do
		local hp = all[i].hp
		if type(hp) == "table" and #hp > DQ.LEAD then
			used = used + 1
			local at = hp[#hp - DQ.LEAD] or 100
			-- (A death from full in a few seconds no mark could catch: told of, but it doesn't set the mark.)
			if at >= 90 then
				quick = quick + 1
			else
				need = math.max(need, at)
			end
			-- Full to dead: the seconds since health was last 95% or more.
			local secs = 0
			for j = #hp, 1, -1 do
				if hp[j] >= 95 then
					break
				end
				secs = secs + 1
			end
			fast = math.max(fast, secs)
		end
	end
	if used == 0 then
		return nil
	end
	local S = C.S
	local also = not S.bb_mode and " Big Brother Mode (same box) also heals earlier and pulls fewer when you keep dying in one place." or ""
	local deaths_words = used == 1 and "your last death" or string.format("your last %d deaths", used)
	if quick == used then
		return { text = string.format("in %s you went from full health to dead in about %d seconds: too fast for any recall to get you out. Fight closer (a shorter Attack range pulls fewer at once).%s", deaths_words, fast, also) }
	end
	-- The mark: rounded up to the next 5, kept between 20% and 70%.
	local pct = math.max(20, math.min(70, 5 * math.ceil((need + 1) / 5)))
	-- More than one dip under the mark before the end, in any of them: twice (a single spike won't send you home).
	for i = 1, math.min(DQ.LOOK, #all) do
		local hp = all[i].hp
		if type(hp) == "table" and #hp > DQ.LEAD and dips(hp, pct, #hp - DQ.LEAD) >= 2 then
			many = many + 1
		end
	end
	local times = many > 0 and 2 or 1
	local too = quick > 0 and string.format(" (%d of them went from full to dead too fast for any recall: a shorter Attack range helps there.)", quick) or ""
	if S.bb_escape then
		-- Would what's set have got out in time, each death?
		local caught = true
		for i = 1, math.min(DQ.LOOK, #all) do
			local hp = all[i].hp
			if type(hp) == "table" and #hp > DQ.LEAD and (hp[#hp - DQ.LEAD] or 100) < 90 then
				caught = caught and dips(hp, S.bb_escape_pct or 35, #hp - DQ.LEAD) >= (S.bb_escape_times or 2)
			end
		end
		if caught then
			return also ~= "" and { text = string.sub(also, 2) } or nil
		end
		return { pct = pct, times = times, text = string.format("Get out of a fight is set to %d%%, %d time%s: that wouldn't have caught %s. %d%%, %d time%s would have, with time to recall (Hunt tab, DAFUQ: Use the Suggestion).%s%s",
			S.bb_escape_pct or 35, S.bb_escape_times or 2, (S.bb_escape_times or 2) == 1 and "" or "s", deaths_words, pct, times, times == 1 and "" or "s", too, also) }
	end
	return { pct = pct, times = times, text = string.format("turn on Get out of a fight I'm losing (Hunt tab, Big Brother Mode box) at %d%%, %d time%s: in %s your health was still about %d%% %d seconds before the end, time enough to recall (Hunt tab, DAFUQ: Use the Suggestion).%s%s",
		pct, times, times == 1 and "" or "s", deaths_words, need, DQ.LEAD, too, also) }
end

-- A death as text lines, for chat, a file or Collect Logs.
function DQ.text(i)
	local d = deaths()[i or 1]
	if d == nil then
		return { "No deaths kept yet." }
	end
	local out = { "DAFUQ: died " .. d.when, DQ.body_words(d) }
	for _, l in ipairs(d.summary or {}) do
		out[#out + 1] = l
	end
	local tip = (i or 1) == 1 and DQ.advice() or nil
	if tip ~= nil then
		out[#out + 1] = "Suggestion: " .. tip.text
	end
	out[#out + 1] = ""
	for _, l in ipairs(d.lines or {}) do
		out[#out + 1] = l[1] .. " " .. l[2]
	end
	return out
end

function DQ.save(i)
	local d = deaths()[i or 1]
	if d == nil then
		return nil, "no deaths kept yet"
	end
	local name = string.format("dafuq-%s-%s.txt", string.gsub(tostring(game.player.name), "[^%w]", ""),
		string.gsub(d.when, "[^%d]", ""))
	local ok, why = pcall(files.save_data, name, table.concat(DQ.text(i), "\n") .. "\n")
	if not ok then
		return nil, tostring(why)
	end
	return name
end

-- The body each kept death left: { at = { cell, x, y, z }, where = words, opened = true once you open it }.

-- The death just kept gets its body at place `p`, put in words (in a task: naming the place takes a moment).
function DQ.add_body(p)
	local d = deaths()[1]
	if d == nil or type(p) ~= "table" or p.cell == nil then
		return
	end
	d.body = { at = { cell = p.cell, x = p.x or 0, y = p.y or 0, z = p.z or 0 }, where = "" }
	DQ.changed = true
	local body = d.body
	C.spawn("dafuq", function()
		local ok, words = pcall(function() return require("stalk").where(p) end)
		body.where = ok and tostring(words) or ""
		DQ.write(deaths())
		DQ.changed = true
	end)
end

-- Metres between two places in the same landblock, or nil.
local function apart(a, b)
	if math.floor(a.cell / 0x10000) ~= math.floor(b.cell / 0x10000) then
		return nil
	end
	return math.sqrt(((a.x or 0) - (b.x or 0)) ^ 2 + ((a.y or 0) - (b.y or 0)) ^ 2 + ((a.z or 0) - (b.z or 0)) ^ 2)
end

-- The kept death whose body lies nearest a place (within 30 m) and isn't opened yet, the newest of equals; or nil: its index.
function DQ.body_at(p)
	local best, bd = nil, 30.01
	for i, d in ipairs(deaths()) do
		local dd = d.body ~= nil and not d.body.opened and apart(d.body.at, p)
		if dd and dd < bd then
			best, bd = i, dd
		end
	end
	return best
end

-- A death's body in words: "54.3S 78.7W, near Holtburg (still there)".
function DQ.body_words(d)
	local b = d and d.body
	if b == nil then
		return "Body: not known (this death was kept before Big Brother noted bodies)"
	end
	return "Body: " .. (b.where ~= "" and b.where or "finding the place") .. (b.opened and " (you opened it)" or " (not opened yet; bodies decay after a while)")
end

-- Opening one of your bodies marks it opened.
C.on("inventory.container_opened", function(e)
	local o = e.id and game.world:get(e.id)
	if o == nil or o.name ~= "Corpse of " .. tostring(game.player.name) or o.position == nil or o.position.cell == nil then
		return
	end
	local i = DQ.body_at(o.position)
	if i ~= nil then
		deaths()[i].body.opened = true
		DQ.changed = true
		C.spawn("dafuq", function()
			DQ.write(deaths())
		end)
	end
end)

return DQ
