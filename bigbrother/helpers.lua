-- Help with kill quests (part of Stalk Me): one Big Brother calls others, and they come, join its fellowship, fight beside it
-- till its quest is done, hand in their own if it was ready for them, and go back to what they were doing. All by itself.
--
-- Only between players whose packs carry the same help key (pack.lua): without one none of this is there, and a call from
-- anyone else is not answered. Each call carries a code made from that key, the two names, the quest and the time; the key
-- itself is never sent. Coming at all is each player's own choice (off until turned on).
--
-- What makes it count (the server's own rules): a kill counts for everyone in the fellowship who has that task and is within
-- 75 m and in sight of who made it, whether or not that one has the task too. So a helper joins, and stays close.
local C = require("core")
local PK, SK = require("pack"), require("stalk")
local HP = { calls = {}, calling = nil, on = nil, changed = true, note = nil }

HP.TAG = "[BB] "
HP.SLOT = 300          -- seconds a call's code is for (the one before and after too: clocks differ)
HP.NEAR, HP.FAR = 15, 45 -- metres: walked up to this near, once further than that
HP.ASK_EVERY = 30      -- seconds between asking where the one helped is
HP.SILENT = 480        -- seconds with no sign of them before the helper goes home
HP.REACH = 2500        -- metres from the quest's places: further than that isn't followed
HP.RECRUIT = 20        -- metres a helper is let in from

local function low(s)
	return string.lower(tostring(s or ""))
end
local function trim(s)
	return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end
local function me()
	return tostring(game.player.name or "")
end
local function fellowship()
	return game.player.fellowship
end
local function say(fmt, ...)
	HP.note, HP.changed = string.format(fmt, ...), true
	C.say("Help: " .. HP.note)
end
local function tell(name, fmt, ...)
	C.type(string.format("/tell %s, %s%s", name, HP.TAG, string.format(fmt, ...)))
end

-- The code ---------------------------------------------------------------------------------------------
-- HMAC-SHA256, in Pyreal's bit32.
local K = {}
do
	local function frac(x)
		return math.floor((x - math.floor(x)) * 4294967296)
	end
	local n, p = 0, 2
	while n < 64 do
		local prime = true
		for d = 2, math.floor(math.sqrt(p)) do
			if p % d == 0 then
				prime = false
				break
			end
		end
		if prime then
			n = n + 1
			K[n] = { p, frac(p ^ (1 / 3)) }
		end
		p = p + 1
	end
end
local function sha256(s)
	local band, bxor, bnot, rr, shr = bit32.band, bit32.bxor, bit32.bnot, bit32.rrotate, bit32.rshift
	local H = { 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19 }
	local len = #s
	s = s .. "\128" .. string.rep("\0", (55 - len) % 64) .. "\0\0\0\0"
		.. string.char(math.floor(len * 8 / 16777216) % 256, math.floor(len * 8 / 65536) % 256, math.floor(len * 8 / 256) % 256, len * 8 % 256)
	for at = 1, #s, 64 do
		local w = {}
		for i = 1, 16 do
			local a, b, c, d = string.byte(s, at + i * 4 - 4, at + i * 4 - 1)
			w[i] = a * 16777216 + b * 65536 + c * 256 + d
		end
		for i = 17, 64 do
			local x, y = w[i - 15], w[i - 2]
			local s0 = bxor(rr(x, 7), rr(x, 18), shr(x, 3))
			local s1 = bxor(rr(y, 17), rr(y, 19), shr(y, 10))
			w[i] = (w[i - 16] + s0 + w[i - 7] + s1) % 4294967296
		end
		local a, b, c, d, e, f, g, h = H[1], H[2], H[3], H[4], H[5], H[6], H[7], H[8]
		for i = 1, 64 do
			local t1 = (h + bxor(rr(e, 6), rr(e, 11), rr(e, 25)) + bxor(band(e, f), band(bnot(e), g)) + K[i][2] + w[i]) % 4294967296
			local t2 = (bxor(rr(a, 2), rr(a, 13), rr(a, 22)) + bxor(band(a, b), band(a, c), band(b, c))) % 4294967296
			h, g, f, e, d, c, b, a = g, f, e, (d + t1) % 4294967296, c, b, a, (t1 + t2) % 4294967296
		end
		for i, v in ipairs({ a, b, c, d, e, f, g, h }) do
			H[i] = (H[i] + v) % 4294967296
		end
	end
	return H
end
HP.sha256 = sha256
local function bytes(H)
	local out = {}
	for i, v in ipairs(H) do
		out[i] = string.char(math.floor(v / 16777216) % 256, math.floor(v / 65536) % 256, math.floor(v / 256) % 256, v % 256)
	end
	return table.concat(out)
end
function HP.mac(key, text)
	if #key > 64 then
		key = bytes(sha256(key))
	end
	key = key .. string.rep("\0", 64 - #key)
	local function pad(x)
		return (string.gsub(key, ".", function(c) return string.char(bit32.bxor(string.byte(c), x)) end))
	end
	C.breathe(3)
	local inner = bytes(sha256(pad(0x36) .. text))
	C.breathe(3)
	local H = sha256(pad(0x5c) .. inner)
	return string.format("%08x%08x", H[1], H[2])
end
-- (Four letters of its own at the front: called twice in a minute, each call is a new one.)
function HP.code(from, to, quest, slot, own)
	own = own or string.format("%04x", math.random(0, 65535))
	return own .. HP.mac(PK.help_key, table.concat({ "come", low(from), low(to), low(quest), tostring(slot), own }, "|"))
end
local used = {}
-- Whether a call's code is right: made with this pack's key, for these two and this quest, just now, and not used yet.
function HP.fits(from, quest, code)
	local now = math.floor(os.time() / HP.SLOT)
	for c, till in pairs(used) do
		if till < os.time() then
			used[c] = nil
		end
	end
	for _, slot in ipairs({ now, now - 1, now + 1 }) do
		if HP.code(from, me(), quest, slot, string.sub(code, 1, 4)) == code then
			if used[code] ~= nil then
				return false, "that call was answered already"
			end
			used[code] = os.time() + HP.SLOT * 3
			return true
		end
	end
	return false, "its code doesn't fit (not from someone with your pack, or your clocks are over five minutes apart)"
end

-- The quests ---------------------------------------------------------------------------------------------
function HP.can()
	return PK.help_key ~= nil and #(PK.help_quests or {}) > 0
end
local function quest_named(name)
	for _, q in ipairs(PK.help_quests or {}) do
		if low(q) == low(name) then
			return q
		end
	end
	return nil
end
-- A kill quest's script, which step hunts, and that step. In a task.
local function script(quest)
	local sc = require("qscript").find(quest)
	for i, s in ipairs(sc and sc.steps or {}) do
		if s.op == "tasks" then
			return sc, i, s
		end
	end
	return nil
end
-- How many of its tasks are ready for you, and of how many.
function HP.ready(quest)
	local QS, Q = require("qscript"), require("quests")
	local sc, _, s = script(quest)
	local n, all = 0, 0
	for _, t in ipairs(s ~= nil and QS.parse_tasks(s.a) or {}) do
		all = all + 1
		if t.flag == nil or (Q.flag_left(t.flag) or 0) <= 0 then
			n = n + 1
		end
	end
	return n, all, sc
end

-- The one who calls --------------------------------------------------------------------------------------
-- The names typed, or everyone else in your fellowship when none are.
function HP.names(text)
	local out, have = {}, { [low(me())] = true }
	local function add(n)
		n = trim(n)
		if n ~= "" and not have[low(n)] then
			have[low(n)] = true
			out[#out + 1] = n
		end
	end
	for n in string.gmatch(tostring(text or ""), "[^,;]+") do
		add(n)
	end
	if #out == 0 then
		local f = fellowship()
		for _, m in ipairs(f and f.members or {}) do
			add(m.name)
		end
	end
	return out
end
local function state_of(name, state)
	local c = HP.calls[low(name)]
	if c ~= nil then
		c.state, c.at, HP.changed = state, os.clock(), true
	end
	return c
end
function HP.call_off(why)
	local told = HP.calls
	HP.calling, HP.calls, HP.changed = nil, {}, true
	for _, c in pairs(told) do
		if c.coming then
			tell(c.name, "%s", why or "Called off.")
		end
	end
end
-- Calls them, and does the quest yourself; they're told when it's over. In a task.
function HP.call(text, quest)
	local QS = require("qscript")
	quest = quest_named(quest) or (PK.help_quests or {})[1]
	if not HP.can() or quest == nil then
		return say("your pack has no quests to call for help with.")
	elseif HP.calling ~= nil then
		return say("you've called for help with %s already. Call It Off first.", HP.calling)
	elseif HP.on ~= nil then
		return say("you're helping %s.", HP.on.who)
	elseif QS.running ~= nil or C.job ~= nil then
		return say("Big Brother is busy (%s).", tostring(QS.running or C.job))
	end
	local names = HP.names(text)
	if #names == 0 then
		return say("type who to call (names, with commas between), or be in a fellowship with them.")
	end
	pcall(function() require("progress").run("/myquests") end)
	task.sleep(4000)
	local n, all, sc = HP.ready(quest)
	if sc == nil then
		return say("there are no steps for %s.", quest)
	elseif n == 0 then
		return say("none of the %s is ready for you yet.", quest)
	end
	local f = fellowship()
	if f ~= nil and f.leader ~= game.player.id and f.open ~= true then
		return say("you don't lead your fellowship and it's closed, so nobody could be let in. Leave it, or have its leader call.")
	elseif f == nil then
		local ok, why = pawait(social.fellowship_create(string.sub(me(), 1, 20) .. " helpers", true))
		if not ok or not C.wait_for(function() return fellowship() ~= nil end, 6) then
			return say("couldn't make a fellowship for them to join (%s).", tostring(why))
		end
	end
	HP.calling, HP.calls = quest, {}
	for _, name in ipairs(names) do
		HP.calls[low(name)] = { name = name, state = "called", at = os.clock() }
		tell(name, "Come help me: %s (%s)", quest, HP.code(me(), name, quest, math.floor(os.time() / HP.SLOT)))
	end
	require("callouts").busy = "a kill quest with help"
	say("called %s for %s (%d of %d ready for you). Going.", table.concat(names, ", "), quest, n, all)
	QS.start_over(quest)
	local good, ok = pcall(QS.run, sc)
	require("callouts").busy = nil
	if HP.calling ~= nil then
		HP.call_off(good and ok and "Done, thank you." or "Called off.")
		say("%s: %s.", quest, good and ok and "done; your helpers are on their way back" or "stopped, so your helpers were sent back")
	end
end
-- A helper beside you: into your fellowship.
local function let_in(name)
	for _ = 1, 6 do
		if require("uber").with(name) then
			state_of(name, "in your fellowship")
			return
		end
		local o = game.world:first({ class = "Player", name = name })
		if o ~= nil and (o:distance() or 99) <= HP.RECRUIT then
			local ok, why = pawait(social.fellowship_recruit(o.id))
			if not ok then
				C.info("Help: recruiting %s: %s", name, tostring(why))
			end
		end
		C.wait_for(function() return require("uber").with(name) end, 8)
	end
	if not require("uber").with(name) then
		state_of(name, "there, but not in your fellowship")
		C.say("Help: couldn't let %s into your fellowship. Their kills won't count for you until they're in.", name)
	end
end

-- The helper ---------------------------------------------------------------------------------------------
local function seen()
	return HP.on ~= nil and game.world:first({ class = "Player", name = HP.on.who }) or nil
end
-- Beside the one you help till they say it's over: fighting what's about, and after them when they move on. A step of its
-- own, so a death is got up from and gone back after like any quest's.
local function alongside()
	local QS, HO, H = require("qscript"), require("hold"), HP.on
	if H == nil then
		return true
	end
	H.heard = os.clock()
	local claim, asked, here_at = HO.want({ name = "helping " .. H.who, stay = true }), -1e9, -1e9
	QS.hunting = true
	local why = nil
	while not QS.stopping and not H.over do
		task.sleep(1000)
		local now = os.clock()
		pcall(function() require("idle").progress("helping " .. H.who) end)
		local o = seen()
		if o ~= nil then
			H.heard = now
			if not require("uber").with(H.who) and (o:distance() or 99) <= HP.RECRUIT and now - here_at >= 25 and (H.asks or 0) < 6 then
				-- (Out of another fellowship only now, with them in front of you.)
				if fellowship() ~= nil then
					pawait(social.fellowship_quit())
					C.wait_for(function() return fellowship() == nil end, 5)
				end
				here_at, H.asks = now, (H.asks or 0) + 1
				H.joined = true
				require("fellow").expect(H.who, 20)
				tell(H.who, "Here.")
			end
		elseif now - asked >= HP.ASK_EVERY then
			asked = now
			tell(H.who, "Your place?")
		end
		local d = o ~= nil and o:distance() or nil
		local at = o ~= nil and o.position or H.place
		local far = d == nil and at ~= nil or d ~= nil and d > HP.FAR
		-- (Not off in the middle of a fight, unless they're out of the range a kill counts in.)
		if far and (QS.foe_at_hand(8) == nil or d == nil or d > 70) and not H.over then
			H.place = o == nil and nil or H.place
			QS.walk(at, function()
				local x = seen()
				return H.over or x ~= nil and (x:distance() or 99) <= HP.NEAR
			end, H.who)
			HO.moved(claim)
			if not QS.stopping and not H.over then
				HO.back("hunt")
			end
		elseif now - H.heard >= HP.SILENT then
			H.over = "no word from " .. H.who .. " for " .. math.floor(HP.SILENT / 60) .. " minutes"
		end
		if not H.over then
			local on, off = HO.keep(claim)
			if not on then
				why = off
				break
			end
		end
	end
	HO.done(claim)
	QS.hunting = false
	return H.over ~= nil and H.over ~= false, why or "stopped"
end
require("qscript").DO.alongside = alongside

-- Why you can't come now, or nil.
function HP.busy()
	local CO = require("callouts")
	if C.S.help_on ~= true then
		return "helping is off here"
	elseif HP.on ~= nil then
		return "already helping " .. HP.on.who
	elseif HP.calling ~= nil then
		return "doing " .. HP.calling
	elseif CO.busy ~= nil then
		return "on a callout"
	elseif not C.alive() or not C.in_world() then
		return "dead just now"
	elseif C.job ~= nil then
		return "busy: " .. tostring(C.job)
	end
	return nil
end
function HP.help(who, quest)
	local QS, CO, AS, T = require("qscript"), require("callouts"), require("aside"), require("tank")
	local f = fellowship()
	local with = require("uber").with(who)
	if f ~= nil and not with and C.S.help_leave ~= true then
		tell(who, "Not coming: in another fellowship.")
		return say("%s called for %s; not going: you're in another fellowship (tick Leave my fellowship to help).", who, quest)
	end
	local sc, ti, step = script(quest)
	local held, no = AS.what()
	if sc == nil or no ~= nil then
		tell(who, "Not coming: %s.", no or "no steps for it here")
		return say("%s called for %s; not going: %s.", who, quest, no or "there are no steps for it here")
	end
	local n = HP.ready(quest)
	if n == 0 and C.S.help_any == false then
		tell(who, "Not coming: it isn't ready for me.")
		return say("%s called for %s; not going: none of it is ready for you.", who, quest)
	end
	local began, back = os.clock(), game.player.position
	local was = held ~= nil and "monitoring" or C.tank.mode
	HP.on = { who = who, quest = quest, began = began, near = step.round ~= nil and step.round[1] or step.at }
	local H = HP.on
	CO.busy = "Helping " .. who
	tell(who, "Coming.")
	say("going to help %s with %s%s.", who, quest, n > 0 and string.format("; %d of it is ready for you too, so you'll take it along", n) or "")
	if held ~= nil and not AS.pause(held) then
		tell(who, "Not coming after all: %s didn't stop.", held.name)
		say("not going: %s didn't stop in time.", held.name)
		HP.on, CO.busy, HP.changed = nil, nil, true
		return
	end
	CO.up()
	CO.owed = was == "hunting" and { at = back, from = began } or nil
	if was == "hunting" then
		pcall(function() T.ask("bb_do", { what = "monitor" }) end)
		task.sleep(1500)
	end
	local good, err = pcall(function()
		-- (Yours too, when it's ready: taken on the way.)
		if n > 0 and ti > 1 and not H.over then
			QS.start_over(quest)
			QS.run(sc, 1, ti)
		end
		if not H.over and not C.halted(began) then
			H.place = H.place or H.near
			QS.run({ name = "Helping " .. who, steps = { { op = "alongside", a = who, line = "alongside " .. who } } }, 1)
		end
		if n > 0 and ti < #sc.steps and not C.halted(began) and C.alive() then
			QS.run(sc, ti + 1)
		end
		QS.start_over(quest)
	end)
	if not good then
		C.info("Help: %s", tostring(err))
	end
	if C.halted(began) then
		tell(who, "Leaving.")
	end
	say("done helping %s (%s).", who, tostring(H.over or "stopped"))
	-- (Only the fellowship joined for this is left.)
	if H.joined and require("uber").with(who) then
		pawait(social.fellowship_quit())
	end
	HP.on, HP.changed = nil, true
	if not C.halted(began) then
		CO.go_back(back, true)
		if was == "hunting" and not C.halted(began) then
			pcall(T.hunt, true, back)
		end
		if held ~= nil then
			CO.carry_on(held, began)
		end
	end
	CO.busy, CO.changed = nil, true
end
function HP.stop()
	if HP.on ~= nil then
		HP.on.over = "you stopped it"
		C.halt("stopped helping")
		require("qscript").stop()
	elseif HP.calling ~= nil then
		HP.call_off("Called off.")
		require("qscript").stop()
	end
end

-- What's heard ------------------------------------------------------------------------------------------
local placed = {}
local function place_words(p)
	return string.format("0x%08X %.1f %.1f %.1f", p.cell, p.x, p.y, p.z)
end
function HP.heard(name, words)
	local said = trim(string.sub(words, #HP.TAG + 1))
	local quest, code = string.match(said, "^Come help me: (.-) %((%x+)%)$")
	if quest ~= nil then
		quest = quest_named(quest)
		if quest == nil then
			return C.info("Help: %s called for a quest your pack doesn't know.", name)
		end
		local fits, why = HP.fits(name, quest, low(code))
		if not fits then
			-- (Not answered: nothing is told to who can't have made it.)
			return C.say("Help: %s called for %s; not answered: %s.", name, quest, why)
		end
		local no = HP.busy()
		if no ~= nil then
			tell(name, "Not coming: %s.", no)
			return say("%s called for %s; not going: %s.", name, quest, no)
		end
		return HP.help(name, quest)
	end
	local c = HP.calls[low(name)]
	if HP.calling ~= nil and c ~= nil then
		if said == "Coming." then
			c.coming = true
			state_of(name, "coming")
			say("%s is coming.", name)
		elseif string.find(said, "^Not coming") then
			c.coming = nil
			state_of(name, string.sub(said, 1, 80))
			say("%s: %s", name, string.sub(said, 1, 120))
		elseif said == "Here." then
			c.coming = true
			state_of(name, "there")
			let_in(name)
		elseif said == "Your place?" then
			if os.clock() - (placed[low(name)] or -1e9) >= 15 and game.player.position ~= nil and not C.in_portal_space() then
				placed[low(name)] = os.clock()
				tell(name, "At %s", place_words(game.player.position))
			end
		elseif said == "Leaving." then
			c.coming = nil
			state_of(name, "left")
			say("%s had to leave.", name)
		end
		return
	end
	local H = HP.on
	if H ~= nil and low(name) == low(H.who) then
		H.heard = os.clock()
		local at = string.match(said, "^At (0x%x+ %S+ %S+ %S+)$")
		if at ~= nil then
			local QS = require("qscript")
			local p = QS.parse_place(at)
			local a, b = p ~= nil and require("step").meters(p) or nil, require("step").meters(H.near)
			-- (In the quest's own parts: not after them to the Marketplace.)
			if a ~= nil and b ~= nil and math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) <= HP.REACH then
				H.place = p
			end
		elseif said == "Done, thank you." or said == "Called off." then
			H.over = said == "Called off." and "called off" or "their quest is done"
		end
	elseif said == "Your place?" or said == "Here." then
		-- (A helper of a call that's over, its word missed.)
		tell(name, "Done, thank you.")
	end
end
-- (A wrong tell can't set two Big Brothers answering each other for ever: at most so many of a player's in a minute.)
local lately = {}
C.on("chat.line", function(e)
	if e.kind ~= "tell" or not C.loaded or not HP.can() then
		return
	end
	local name, words = SK.tell_of(e.text)
	if name == nil or string.sub(words, 1, #HP.TAG) ~= HP.TAG then
		return
	end
	local l, now = lately[low(name)] or {}, os.clock()
	while l[1] ~= nil and now - l[1] > 60 do
		table.remove(l, 1)
	end
	lately[low(name)] = l
	if #l >= 12 then
		return
	end
	l[#l + 1] = now
	C.spawn("help", HP.heard, name, words)
end)

-- The window --------------------------------------------------------------------------------------------
local win = nil
local DIM, ACCENT = "#A8A29A", "#8FC7F0"
function HP.open()
	if not HP.can() then
		return
	end
	if win == nil then
		local quest = PK.help_quests[1]
		HP.quest = quest_named(HP.quest) or quest
		win = C.ui_window{ id = "helpers", title = "Help with Kill Quests", width = 84, height = 24, resizable = true,
			ui.label{ text = "Call others with " .. tostring(PK.name) .. ":", color = ACCENT },
			ui.row{ ui.input{ id = "hp_names", text = "Who", value = C.S.help_names or "", placeholder = "Friend One, Friend Two (empty: your fellowship)", grow = 1 },
				ui.choice{ id = "hp_quest", text = "", options = PK.help_quests, value = HP.quest } },
			ui.row{ ui.button{ id = "hp_call", text = "Call Them and Start" }, ui.button{ id = "hp_stop", text = "Call Off / Stop Helping" }, ui.label{ id = "hp_state", text = "", color = DIM, grow = 1 } },
			ui.list{ id = "hp_list", columns = { { title = "Who", width = 26 }, { title = "Now", grow = 1 } }, rows = {}, height = 6, grow = 1 },
			ui.label{ text = "When others call you:", color = ACCENT },
			ui.toggle{ id = "help_on", text = "Come and help when I'm called", value = C.S.help_on == true },
			ui.toggle{ id = "help_any", text = "Even when none of it is ready for me", value = C.S.help_any ~= false },
			ui.toggle{ id = "help_leave", text = "Leave my fellowship to help", value = C.S.help_leave == true },
			ui.label{ id = "hp_note", text = "", color = DIM },
		}
	end
	win:show()
	HP.changed = true
end
function HP.tick()
	if win == nil or not HP.changed then
		return
	end
	HP.changed = false
	local rows = {}
	for _, c in pairs(HP.calls) do
		rows[#rows + 1] = { c.name, c.state }
	end
	table.sort(rows, function(a, b) return a[1] < b[1] end)
	pcall(function()
		win:get("hp_list").rows = rows
		win:get("hp_note").text = HP.note or ""
		win:get("hp_state").text = HP.on ~= nil and "Helping " .. HP.on.who or HP.calling ~= nil and "Doing " .. HP.calling or ""
	end)
end
function HP.clicked(e)
	if e.window ~= "helpers" then
		return false
	end
	if e.id == "hp_call" then
		C.spawn("help", HP.call, C.S.help_names, HP.quest)
	elseif e.id == "hp_stop" then
		C.spawn("help", HP.stop)
	end
	return true
end
function HP.change(e)
	if e.window ~= "helpers" then
		return false
	end
	if e.id == "hp_names" then
		C.S.help_names = tostring(e.value or "")
	elseif e.id == "hp_quest" then
		HP.quest = e.value
	elseif e.id == "help_on" or e.id == "help_any" or e.id == "help_leave" then
		C.S[e.id] = e.value == true
	end
	C.save()
	return true
end
function HP.closed(e)
	if e.window == "helpers" then
		win = nil
	end
end
return HP
