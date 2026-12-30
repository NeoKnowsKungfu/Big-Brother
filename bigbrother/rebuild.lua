-- After enlightening: back to what you were. Enlightening takes you to level 1, everything you wore goes into your
-- packs and your skills are untrained. At the level you choose (the Enlightenment box's "Then hunt again at level"),
-- Big Brother puts a gear set back on, goes to the Shrine of Knowledge in the Marketplace and, with a gem bought for
-- 1 MMD each, trains and then specializes your skills again, recalls to your lifestone (/ls) and hunts.
--
-- Pyreal's own Equipment Sets (its Character window, Sets tab) are kept by Pyreal for its own windows: a plugin can
-- neither read nor put one on. So Big Brother keeps its own: what you wore and your skills, noted while you're
-- level 275 or more (the last before enlightening is what comes back), and sets you save by name.
local C = require("core")
local RB = { status = "Ready", running = false, using = false }
RB.SHRINE = "Shrine of Knowledge"
RB.WORN = "What I wore when I enlightened"
RB.SKILLS = { "The ones I had before", "My lists below", "Leave my skills" }
-- Noted from this level on (well before 300, and well after a level-1 restart).
RB.NOTE_FROM = 275

local function say(fmt, ...)
	C.say("After enlightening: " .. fmt, ...)
end
local function step(text)
	RB.status = text
	RB.changed = true
	C.info("After enlightening: %s", text)
end
local function low(s)
	return string.lower(tostring(s or ""))
end

-- What you wear and wield now: { { id, name, slot } }.
function RB.worn()
	local me, out = game.player.id, {}
	for _, it in ipairs(game.inventory.items() or {}) do
		if it.wielder ~= nil and it.wielder == me then
			local slot = nil
			pcall(function() slot = tonumber(it.slot) end)
			out[#out + 1] = { id = it.id, name = it.name, slot = slot }
		end
	end
	return out
end
-- Your skills, trained and specialized: two lists of names.
function RB.skills_now()
	local trained, spec = {}, {}
	for _, sk in ipairs(game.player.skills or {}) do
		if sk.training == "specialized" then
			spec[#spec + 1] = sk.name
			trained[#trained + 1] = sk.name
		elseif sk.training == "trained" then
			trained[#trained + 1] = sk.name
		end
	end
	table.sort(trained)
	table.sort(spec)
	return trained, spec
end
-- Noted (C.S.enl_kit): the gear worn and the skills, while you're far enough on to enlighten soon. Each note
-- replaces the one before, so the last before enlightening is what comes back.
function RB.note()
	local lvl = tonumber(game.player.level) or 0
	if lvl < RB.NOTE_FROM then
		return
	end
	local gear = RB.worn()
	if #gear == 0 then
		return
	end
	local trained, spec = RB.skills_now()
	C.S.enl_kit = { at = os.time(), level = lvl, gear = gear, trained = trained, spec = spec }
	C.save()
end

-- Saved sets: C.S.gear_sets[name] = { gear = { { id, name, slot } } }.
function RB.sets()
	C.S.gear_sets = C.S.gear_sets or {}
	return C.S.gear_sets
end
function RB.set_names()
	local out = { RB.WORN }
	local names = {}
	for n in pairs(RB.sets()) do
		names[#names + 1] = n
	end
	table.sort(names)
	for _, n in ipairs(names) do
		out[#out + 1] = n
	end
	return out
end
function RB.save_set(name)
	name = tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if name == "" or name == RB.WORN then
		return false, "give the set a name"
	end
	local gear = RB.worn()
	if #gear == 0 then
		return false, "you're wearing nothing to save"
	end
	RB.sets()[name] = { gear = gear }
	C.save()
	return true, #gear
end
function RB.remove_set(name)
	if RB.sets()[name] == nil then
		return false
	end
	RB.sets()[name] = nil
	C.save()
	return true
end
-- The gear to put back on: the chosen set's, or what you wore when you enlightened.
function RB.gear_wanted()
	local pick = C.S.rb_set or RB.WORN
	if pick ~= RB.WORN and RB.sets()[pick] ~= nil then
		return RB.sets()[pick].gear, pick
	end
	local kit = C.S.enl_kit
	return kit and kit.gear or {}, RB.WORN
end

-- A list typed in a box ("War Magic, Void Magic"): names, as the game spells them.
local function names_in(text)
	local out = {}
	for part in string.gmatch(tostring(text or ""), "[^,;\n]+") do
		part = part:gsub("^%s+", ""):gsub("%s+$", "")
		if part ~= "" then
			out[#out + 1] = part
		end
	end
	return out
end
RB.names_in = names_in
-- The skills to train and to specialize: from before enlightening, or your lists.
function RB.skills_wanted()
	local how = C.S.rb_skills or RB.SKILLS[1]
	if how == RB.SKILLS[3] then
		return {}, {}
	elseif how == RB.SKILLS[2] then
		local spec = names_in(C.S.rb_spec)
		local train = names_in(C.S.rb_train)
		-- (A skill to specialize is trained first.)
		local seen = {}
		for _, n in ipairs(train) do
			seen[low(n)] = true
		end
		for _, n in ipairs(spec) do
			if not seen[low(n)] then
				train[#train + 1] = n
			end
		end
		return train, spec
	end
	local kit = C.S.enl_kit or {}
	return kit.trained or {}, kit.spec or {}
end
local function training_of(name)
	for _, sk in ipairs(game.player.skills or {}) do
		if low(sk.name) == low(name) then
			return sk.training or "untrained"
		end
	end
	return nil
end
RB.training_of = training_of

-- Gear back on, one piece at a time, in peace mode: armor, clothing and jewelry first, then the weapon, then the
-- shield or off hand and ammunition (the server clears no slot for a wield). By id, else by name.
local WEAPON = 0x100000 + 0x400000 + 0x1000000 + 0x2000000 + 0x800000
local OFF = 0x200000
local function order(g)
	local s = tonumber(g.slot) or 0
	if bit32.band(s, WEAPON) ~= 0 then
		return 2
	elseif bit32.band(s, OFF) ~= 0 then
		return 3
	end
	return 1
end
function RB.wear(gear)
	local me = game.player.id
	local list = {}
	for _, g in ipairs(gear or {}) do
		list[#list + 1] = g
	end
	table.sort(list, function(a, b) return order(a) < order(b) end)
	-- (Kept in peace while gear goes back on: "Stay in combat mode" leaves you be.)
	require("stance").peace_for(180)
	pcall(function()
		if (tonumber(game.player.combat_mode) or 1) ~= 1 then
			pawait(combat.set_mode("peace"))
			task.sleep(1200)
		end
	end)
	local put, missing = 0, {}
	for _, g in ipairs(list) do
		if C.cancelled then
			break
		end
		local it = nil
		for _, x in ipairs(game.inventory.items() or {}) do
			if x.id == g.id then
				it = x
				break
			end
		end
		if it == nil then
			for _, x in ipairs(game.inventory.items() or {}) do
				if x.name == g.name and not (x.wielder ~= nil and x.wielder == me) then
					it = x
					break
				end
			end
		end
		if it == nil then
			missing[#missing + 1] = g.name
		elseif it.wielder ~= nil and it.wielder == me then
			put = put + 1
		else
			step("putting on " .. tostring(g.name) .. ".")
			local ok = pawait(items.wield(it.id))
			if ok == false then
				task.sleep(1000)
				ok = pawait(items.wield(it.id))
			end
			if ok ~= false then
				put = put + 1
			else
				missing[#missing + 1] = g.name
			end
			C.breathe(math.huge)
		end
	end
	return put, missing
end

-- The Shrine's gem for training (or specializing) a skill, from its stock: { id, name } or nil.
function RB.gem_for(stock, skill, spec)
	-- (The game's own names: "War Magic Gem of Enlightenment" specializes.)
	local row = spec and require("replan").gem(stock, "spec", skill)
	if row then
		return row
	end
	local s = low(skill)
	for _, row in ipairs(stock or {}) do
		local n = low(row.name)
		if string.find(n, s, 1, true) ~= nil then
			if spec then
				if string.find(n, "speciali", 1, true) ~= nil and string.find(n, "unspeciali", 1, true) == nil then
					return row
				end
			elseif string.find(n, "train", 1, true) ~= nil and string.find(n, "untrain", 1, true) == nil then
				return row
			end
		end
	end
	return nil
end
local function in_pack(name)
	for _, it in ipairs(game.inventory.items() or {}) do
		if it.name == name and it.wielder == nil then
			return it
		end
	end
	return nil
end
-- Buys the gem and uses it (Yes to its question, see main.lua). Answers true, or false and why.
local function gem(row, skill, spec)
	local want = spec and "specialized" or "trained"
	local ok, why = pawait(vendor.buy({ { id = row.id, count = 1 } }))
	local got = nil
	C.wait_for(function()
		got = in_pack(row.name)
		return got ~= nil or C.cancelled
	end, 6)
	if got == nil then
		return false, "the " .. row.name .. " wasn't bought (" .. tostring(why) .. "; 1 MMD in hand or the bank?)"
	end
	RB.using = true
	pawait(act.use(got.id))
	C.wait_for(function()
		local t = training_of(skill)
		return t == want or (not spec and t == "specialized") or C.cancelled
	end, 8)
	RB.using = false
	local t = training_of(skill)
	if t == want or (not spec and t == "specialized") then
		return true
	end
	return false, string.format("%s is still %s after the %s (skill credits short?)", skill, tostring(t), row.name)
end
-- Trains, then specializes, at the Shrine of Knowledge. Answers how many were done, and what wasn't.
function RB.skills(train, spec)
	local todo_t, todo_s = {}, {}
	for _, n in ipairs(train or {}) do
		local t = training_of(n)
		if t == nil then
			say("no skill called %s; left out.", n)
		elseif t == "untrained" then
			todo_t[#todo_t + 1] = n
		end
	end
	for _, n in ipairs(spec or {}) do
		local t = training_of(n)
		if t ~= nil and t ~= "specialized" then
			todo_s[#todo_s + 1] = n
		end
	end
	if #todo_t + #todo_s == 0 then
		return 0, {}
	end
	step(string.format("to the %s: %d to train, %d to specialize.", RB.SHRINE, #todo_t, #todo_s))
	local R = require("restock")
	local ok, why = R.reach_vendor({ name = RB.SHRINE })
	if not ok then
		return 0, { "the " .. RB.SHRINE .. " (" .. tostring(why) .. ")" }
	end
	local info = vendor.info() or {}
	local stock = info.stock or {}
	local done, failed, need_click = 0, {}, false
	local function each(list, spec_it)
		for _, n in ipairs(list) do
			if C.cancelled then
				return
			end
			local row = RB.gem_for(stock, n, spec_it)
			if row == nil then
				failed[#failed + 1] = string.format("%s (the Shrine sells no gem to %s it that I could tell)", n, spec_it and "specialize" or "train")
				-- (Training takes only credits, and Pyreal wants your click for it: left ready in the Respec box.)
				C.S.rp_skills = type(C.S.rp_skills) == "table" and C.S.rp_skills or {}
				C.S.rp_skills[n] = math.max(C.S.rp_skills[n] or 0, spec_it and 2 or 1)
				need_click = true
			else
				step(string.format("%s %s with the %s.", spec_it and "specializing" or "training", n, row.name))
				if vendor.info() == nil then
					R.reach_vendor({ name = RB.SHRINE })
				end
				local good, w = gem(row, n, spec_it)
				if good then
					done = done + 1
				else
					failed[#failed + 1] = n .. ": " .. tostring(w)
				end
			end
		end
	end
	each(todo_t, false)
	each(todo_s, true)
	if need_click then
		C.say("After enlightening: Progression > Respec has your skills set: press Respec for Me there (Pyreal needs your click to train a skill).")
	end
	if #failed > 0 then
		local names = {}
		for _, row in ipairs(stock) do
			names[#names + 1] = row.name
		end
		C.info("After enlightening: the Shrine of Knowledge sells: %s", table.concat(names, "; "))
	end
	return done, failed
end

-- The whole of it: gear, skills, back to your lifestone, hunting. Inside a task of its own.
function RB.run(why)
	if RB.running then
		return false
	end
	RB.running = true
	local began_at = os.clock()
	local ok, err = pcall(function()
		task.sleep(0)
		say("level %d (%s): putting things back.", tonumber(game.player.level) or 0, why or "Do It Now")
		local gear, from = RB.gear_wanted()
		if C.S.rb_gear ~= false and #gear > 0 then
			local put, missing = RB.wear(gear)
			say("%d of %d pieces of %s on%s.", put, #gear, from == RB.WORN and "what you wore" or ("\"" .. from .. "\""),
				#missing > 0 and ("; not found or refused: " .. table.concat(missing, ", ")) or "")
		elseif C.S.rb_gear ~= false then
			say("no gear noted to put back on (Big Brother notes it from level %d; or save a set).", RB.NOTE_FROM)
		end
		C.breathe(math.huge)
		if C.halted(began_at) then
			return
		end
		local train, spec = RB.skills_wanted()
		if #train + #spec > 0 then
			local done, failed = RB.skills(train, spec)
			say("skills: %d trained or specialized%s.", done, #failed > 0 and ("; not done: " .. table.concat(failed, "; ")) or "")
		end
		if C.cancelled or C.halted(began_at) then
			return
		end
		if C.S.rb_home ~= false then
			step("recalling to your lifestone (/ls).")
			C.recall(function() return C.type("/ls") end)
			task.sleep(2000)
			step("hunting.")
			require("tank").act("hunt")
		end
		step("done.")
	end)
	RB.running = false
	RB.changed = true
	if not ok then
		C.say("After enlightening: stopped: %s", tostring(err))
	end
	return ok
end

-- What's noted, for the window.
function RB.summary()
	local kit = C.S.enl_kit
	if kit == nil then
		return string.format("Nothing noted yet: Big Brother notes your gear and skills from level %d.", RB.NOTE_FROM)
	end
	return string.format("Noted at level %d, %s: %d pieces worn, %d skills trained (%d specialized).", kit.level or 0,
		os.date("%b %d %H:%M", kit.at or 0), #(kit.gear or {}), #(kit.trained or {}), #(kit.spec or {}))
end
-- Noting, once a minute.
local noted_at = -999
function RB.tick()
	if os.clock() - noted_at < 60 then
		return
	end
	noted_at = os.clock()
	RB.note()
end

return RB
