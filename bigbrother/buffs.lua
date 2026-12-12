-- Buffing other players: the one you select, or one who tells you the word.

local C = require("core")
local B = { status = "Ready", queue = {} }

local RANGE, QUEUE_MAX, COOLDOWN, RETRIES = 20, 5, 60, 3
-- The game's reasons a cast fails.
local NO_COMPONENTS, NO_MANA, FIZZLED, TOO_FAR = "0x0400", "0x0401", "0x0402", "0x0550"
local TO_MANA = { "Incantation of Stamina to Mana Self", "Meditative Trance", "Stamina to Mana Self VI" }
local TO_STAMINA = { "Incantation of Revitalize Self", "Robustification", "Revitalize Self VI" }

local asked = {}
local working = false

local function note(fmt, ...)
	B.status = string.format(fmt, ...)
	C.say("Buffs: " .. B.status)
end

-- The spells the character knows, by lower-case name; read a page at a time, since a book is long.
local book = {}
function B.learn()
	local all, from = {}, 1
	while true do
		local page = magic.known(from, 40) or {}
		for _, sp in ipairs(page) do
			all[string.lower(sp.name or "")] = sp
		end
		if #page < 40 then
			break
		end
		from = from + 40
		-- A big spellbook is many pages: room is made between them.
		C.breathe(40)
		task.sleep(50)
	end
	book = all
	B.ready = next(all) ~= nil
end

-- Whether the character knows a spell whose name has `word` in it.
function B.knows(word)
	for name in pairs(book) do
		if string.find(name, word, 1, true) then
			return true
		end
	end
	return false
end

-- The spell of that name the character knows, or nil.
function B.known(name)
	return book[string.lower(name or "")]
end

local function first_known(names)
	for _, n in ipairs(names) do
		local sp = B.known(n)
		if sp ~= nil then
			return sp
		end
	end
	return nil
end

function B.profiles()
	local out = {}
	for name in pairs(C.S.buffs) do
		table.insert(out, name)
	end
	table.sort(out)
	return out
end

local function share(vital)
	local v = game.player[vital]
	return v and v.max and v.max > 0 and v.current / v.max or 1
end

-- Mana for the next casts. Answers false when it could not be had.
local function ready_mana()
	for _ = 1, 6 do
		if share("mana") >= 0.25 then
			return true
		end
		local sp = share("stamina") < 0.35 and first_known(TO_STAMINA) or first_known(TO_MANA)
		if sp == nil or not pawait(magic.cast(sp.id, game.player.id)) then
			task.sleep(2000)
		end
	end
	return share("mana") >= 0.1
end

-- One spell on the target. Answers true, or false, why, and whether to give the player up.
local function cast(sp, id)
	for _ = 1, RETRIES do
		if C.cancelled or not C.alive() then
			return false, "cancelled", true
		end
		if not ready_mana() then
			return false, "out of mana", true
		end
		local ok, why = pawait(magic.cast(sp.id, id))
		if ok then
			return true
		end
		why = tostring(why)
		if string.find(why, NO_COMPONENTS, 1, true) then
			return false, "out of components", true
		elseif string.find(why, TOO_FAR, 1, true) or why == "target_gone" then
			return false, "too far away", true
		elseif not string.find(why, FIZZLED, 1, true) and not string.find(why, NO_MANA, 1, true) then
			return false, why, false
		end
	end
	return false, "kept fizzling", false
end

local function tell(name, text)
	C.type(string.format("/tell %s, %s", name, text))
end

local function serve(r)
	B.learn()
	local names = C.S.buffs[r.profile] or {}
	local list = {}
	for _, n in ipairs(names) do
		local sp = B.known(n)
		if sp ~= nil then
			table.insert(list, sp)
		end
	end
	if #list == 0 then
		note("no spells you know in profile %s", r.profile)
		return
	end
	if not C.wait_for(function() return not C.monsters_near(15) or C.cancelled end, 120) then
		note("monsters are too close to buff %s", r.name)
		if r.asked then
			tell(r.name, "Sorry, I'm in a fight. Try again in a minute.")
		end
		return
	end
	local ran, why = C.run("buffing " .. r.name, function()
		local o = game.world:get(r.id)
		if o == nil or (o:distance() or 999) > RANGE then
			note("%s is too far away", r.name)
			if r.asked then
				tell(r.name, "Please come closer and ask again.")
			end
			return
		end
		local fight = require("dereth.combat")
		local was_peace = not combat.fighting()
		local ok, put_away = fight.ready_magic({})
		if not ok then
			note("could not take the magic stance: %s", tostring(put_away))
			return
		end
		note("casting %d spells on %s", #list, r.name)
		local done, refused, reason = 0, 0, nil
		for i, sp in ipairs(list) do
			B.status = string.format("%s: %d of %d", r.name, i, #list)
			local good, err, give_up = cast(sp, r.id)
			if good then
				done, refused = done + 1, 0
			else
				reason, refused = err, refused + 1
				if give_up or refused >= 2 then
					break
				end
			end
		end
		if put_away ~= nil then
			fight.take_up(put_away)
		end
		if was_peace then
			pawait(combat.set_mode("peace"))
		end
		note("%s: %d of %d cast%s", r.name, done, #list, reason and (" (" .. reason .. ")") or "")
		if r.asked then
			tell(r.name, done == #list and "Done!" or string.format("Cast %d of %d%s.", done, #list, reason and (", " .. reason) or ""))
		end
	end)
	if not ran then
		note("%s", tostring(why))
		if r.asked then
			tell(r.name, "Sorry, I'm busy right now. Try again in a few minutes.")
		end
	end
end

function B.add(r)
	if #B.queue >= QUEUE_MAX then
		note("the line is full")
		return false
	end
	table.insert(B.queue, r)
	if not working then
		working = true
		C.spawn("buffs", function()
			while #B.queue > 0 do
				local ok, err = pcall(serve, table.remove(B.queue, 1))
				if not ok then
					note("error: %s", tostring(err))
				end
			end
			working = false
		end)
	end
	return true
end

function B.selected()
	local o = game.selection()
	if o == nil or o.class ~= "Player" or o.id == game.player.id then
		C.say("Select the player to buff first.")
		return
	end
	B.add({ id = o.id, name = o.name, profile = C.S.buff_profile, asked = false })
end

local function allowed(name)
	if C.S.buff_access == "anyone" then
		return true
	end
	local f = game.player.fellowship
	for _, m in ipairs(f and f.members or {}) do
		if string.lower(m.name or "") == string.lower(name) then
			return true
		end
	end
	return false
end

-- A tell's sender and words, or nil. The name may come wrapped in the chat's clickable tag.
function B.tell_of(text)
	text = string.gsub(text, "<Tell:[^>]*>", "")
	text = string.gsub(text, "<\\Tell>", "")
	return string.match(text, '^%s*%+?(.-) tells you, "(.*)"')
end

C.on("chat.line", function(e)
	if not C.loaded or not C.S.buff_answer or e.kind ~= "tell" then
		return
	end
	local name, words = B.tell_of(e.text or "")
	if name == nil or C.S.buff_keyword == "" then
		return
	end
	words = string.lower(words)
	if not string.find(words, string.lower(C.S.buff_keyword), 1, true) or not allowed(name) then
		return
	end
	local now = os.time()
	if now < (asked[string.lower(name)] or 0) then
		return
	end
	asked[string.lower(name)] = now + COOLDOWN
	local o = game.world:first({ name = name, class = "Player" })
	if o == nil then
		tell(name, "I can't see you from here.")
		return
	end
	local profile = C.S.buff_profile
	for _, p in ipairs(B.profiles()) do
		if string.find(words, string.lower(p), 1, true) then
			profile = p
		end
	end
	if B.add({ id = o.id, name = name, profile = profile, asked = true }) then
		note("%s asked for %s", name, profile)
	else
		tell(name, "The line is full. Try again soon.")
	end
end)

return B
