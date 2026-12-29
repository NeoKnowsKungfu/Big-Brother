-- Your chat, kept as you like it: lines left out, kill-task counts gathered instead of shown one by one, words that set
-- something off, and a word when a player killer comes near. (29 Dec 11:10: UtilityBelt's chat filter and aliases, Oracle of
-- Dereth's, and Mag-Tools' player tracker had these for Decal; here a PK warning only, nobody is logged.)
--
-- Nothing is ever hidden that a player said to you (tells). A trigger that does something is set off by the game's own
-- lines only: what other players say can pop up a message, never make your character act.

local C = require("core")
local CF = { tasks = {}, hidden = 0, changed = true }
CF.DOES = { "Pop up a message", "Stop hunting", "Go to the Marketplace", "Type a command" }
CF.RULES_MOST, CF.AGAIN = 30, 30
-- { key in C.S, what it hides, a pattern }.
CF.OURS = {
	{ "cf_tasks", "\"You have killed N...\" kill-task counts (the Session window has them)", "^You have killed [%d,]+ .-! You must kill [%d,]+ to complete your task" },
	{ "cf_lum", "\"You've banked N Luminance.\"", "^You've banked [%d,]+ Luminance%.%s*$" },
	{ "cf_heal0", "\"You receive 0 points of periodic healing.\"", "^You receive 0 points of periodic healing%.%s*$" },
}
local PLAYERS = { speech = true, tell = true, tell_sent = true, channel = true, channel_sent = true, social = true, social_sent = true, emote = true,
	allegiance = true, fellowship = true, all_channels = true }

local function low(s)
	return string.lower(tostring(s or ""))
end
-- Whether a player said it: by its kind, and by how such lines read.
function CF.from_player(e)
	local t = tostring(e.text or "")
	return PLAYERS[e.kind or ""] == true or string.find(t, "says, \"", 1, true) ~= nil or string.find(t, "tells you, \"", 1, true) ~= nil
		or string.find(t, "^%[[^%]]+%] .-:") ~= nil or string.find(t, "<Tell:", 1, true) ~= nil
end
function CF.words()
	local out = {}
	for w in string.gmatch(tostring(C.S.cf_words or ""), "[^;\n]+") do
		w = string.match(w, "^%s*(.-)%s*$")
		if #w >= 3 then
			out[#out + 1] = low(w)
		end
	end
	return out
end
function CF.hides(e)
	if e.kind == "tell" or e.kind == "tell_sent" then
		return false
	end
	local t = tostring(e.text or "")
	if string.find(t, "[Big Brother]", 1, true) or string.find(t, "[Tank]", 1, true) then
		return false
	end
	if not CF.from_player(e) then
		for _, r in ipairs(CF.OURS) do
			if C.S[r[1]] == true and string.find(t, r[3]) then
				return true
			end
		end
	end
	local l = low(t)
	for _, w in ipairs(CF.words()) do
		if string.find(l, w, 1, true) then
			return true
		end
	end
	return false
end

-- Kill tasks, from the game's own lines: { n, of, from, at } by the task's monsters.
function CF.task(text)
	local n, name, all = string.match(text, "^You have killed ([%d,]+) (.-)! You must kill ([%d,]+) to complete your task")
	if n == nil then
		local done = string.match(text, "^You have killed [%d,]+ (.-)! Your task is complete")
		if done ~= nil and CF.tasks[done] ~= nil then
			CF.tasks[done].done = true
		end
		return
	end
	n, all = tonumber((string.gsub(n, ",", ""))), tonumber((string.gsub(all, ",", "")))
	local t = CF.tasks[name]
	if t == nil or n < t.n then
		-- (The first heard is where the count starts from: its kill was before we were counting.)
		CF.tasks[name] = { n = n, of = all, from = n, since = os.clock(), at = os.clock() }
		return
	end
	t.n, t.of, t.at, t.done = n, all, os.clock(), nil
end
function CF.task_rows()
	local P = require("progress")
	local names, rows = {}, {}
	for k in pairs(CF.tasks) do
		names[#names + 1] = k
	end
	C.sort(names, function(a, b) return CF.tasks[a].at > CF.tasks[b].at end)
	for i, k in ipairs(names) do
		local t = CF.tasks[k]
		local secs = t.at - t.since
		local rate = secs >= 30 and (t.n - t.from) * 3600 / secs or 0
		rows[i] = { k, string.format("%d of %d", t.n, t.of), string.format("%.1f%%", t.of > 0 and t.n * 100 / t.of or 0), rate > 0 and P.short(rate) or "-",
			t.done and "Done: hand it in" or rate > 0 and P.time((t.of - t.n) / rate * 3600) or "-" }
	end
	return rows
end

-- Triggers: C.S.cf_rules = { { when, does, what, on } }.
function CF.rules()
	C.S.cf_rules = type(C.S.cf_rules) == "table" and C.S.cf_rules or {}
	return C.S.cf_rules
end
local last = {}
function CF.fire(r, e)
	local key = r.when .. "|" .. r.does
	if last[key] ~= nil and os.clock() - last[key] < CF.AGAIN then
		return false
	end
	if r.does ~= CF.DOES[1] and CF.from_player(e) then
		return false
	end
	last[key] = os.clock()
	if r.does == CF.DOES[2] then
		C.toast("Trigger \"%s\": hunting stopped.", r.when)
		require("tank").hunt(false)
	elseif r.does == CF.DOES[3] then
		C.toast("Trigger \"%s\": going to the Marketplace.", r.when)
		require("tank").hunt(false)
		C.type("/mp")
	elseif r.does == CF.DOES[4] then
		C.say("Trigger \"%s\": %s", r.when, r.what)
		C.type(r.what)
	else
		C.toast("%s", r.what ~= nil and r.what ~= "" and r.what or string.sub(tostring(e.text or ""), 1, 120))
	end
	return true
end
function CF.heard(e)
	local t = tostring(e.text or "")
	if string.find(t, "[Big Brother]", 1, true) or string.find(t, "[Tank]", 1, true) then
		return
	end
	if not CF.from_player(e) then
		CF.task(t)
	end
	local l = nil
	for _, r in ipairs(CF.rules()) do
		if r.on ~= false and #tostring(r.when or "") >= 3 then
			l = l or low(t)
			if string.find(l, low(r.when), 1, true) then
				CF.fire(r, e)
			end
		end
	end
end
C.on("chat.line", function(e)
	if CF.hides(e) then
		pcall(chat.hide, e)
		CF.hidden = CF.hidden + 1
	end
	CF.heard(e)
end)
-- Adds a trigger; or nil and why not.
function CF.add(when, does, what)
	when = string.match(tostring(when or ""), "^%s*(.-)%s*$")
	what = string.match(tostring(what or ""), "^%s*(.-)%s*$")
	if #when < 3 then
		return nil, "type at least 3 letters of the line to listen for"
	elseif #CF.rules() >= CF.RULES_MOST then
		return nil, "that's " .. CF.RULES_MOST .. " already; remove one first"
	elseif does == CF.DOES[4] and string.sub(what, 1, 1) ~= "/" then
		return nil, "type the command, starting with /"
	end
	table.insert(CF.rules(), { when = when, does = does, what = what, on = true })
	C.save()
	return true
end
function CF.rule_rows()
	local rows = {}
	for i, r in ipairs(CF.rules()) do
		rows[i] = { r.on ~= false and "On" or "Off", r.when, r.does, r.what or "" }
	end
	return rows
end

-- A player killer near you: said once in ten minutes each. (On by your choice; not a fellow.)
CF.PK, CF.PK_AGAIN, CF.PK_WITHIN = 0x04 + 0x40, 600, 200 -- PlayerKillerStatus (134): PK, PK Lite
local seen, looked = {}, -100
function CF.tick()
	if C.S.cf_pk ~= true or os.clock() - looked < 2 then
		return
	end
	looked = os.clock()
	local ok, list = pcall(function() return game.world:find({ class = "Player", within = CF.PK_WITHIN }) end)
	local fellows = {}
	local f = game.player.fellowship
	for _, m in ipairs(f and f.members or {}) do
		if m.id ~= nil then
			fellows[m.id] = true
		end
	end
	for _, o in ipairs(ok and type(list) == "table" and list or {}) do
		if o.id ~= game.player.id and not fellows[o.id] and (seen[o.id] == nil or os.clock() - seen[o.id] >= CF.PK_AGAIN) then
			local got, st = pcall(function() return o:int(134) end)
			if got and bit32.band(tonumber(st) or 0, CF.PK) ~= 0 then
				seen[o.id] = os.clock()
				local d = nil
				pcall(function() d = o:distance() end)
				C.toast("%s near you: %s%s.", bit32.band(st, 0x40) ~= 0 and "PK Lite player" or "Player killer", tostring(o.name), d and string.format(", %d m away", math.floor(d + 0.5)) or "")
			end
		end
	end
end
return CF
