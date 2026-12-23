-- Callouts: someone calls a daily in chat ("Darsh", "FO down", "Books") and Big Brother goes at once: the daily
-- is done (its own steps if the callout has some, else Lazy Mode: its script or its kill task), then you're
-- taken back to where you were and hunting goes on if it was. (BigBrother.)
local C = require("core")

local CO = {}
CO.log = {}
CO.busy = nil -- the callout being answered
CO.changed = true

-- Darsh down: the Lifestone Recall spell (to where you linked, right outside Aimaru Fort; not /ls, your attuned
-- lifestone), his finger from his body, then to Vovran.
local DARSH = "recall spell; loot Darshmaul's Finger from Darshmaul @ 34.1S 80.7E; give Darshmaul's Finger > Vovran @ 33.4S 72.8E"
CO.DARSH = DARSH

-- Starting callouts, for dailies Big Brother lists; their words and steps are yours to change.
CO.DEFAULTS = {
	{ name = "Darsh", words = "darsh, darshmaul", daily = "aimaru", steps = DARSH, on = true },
	{ name = "FO down", words = "fo down, fo is down, forgotten one", daily = "denofghosts", steps = "", on = true },
	{ name = "Books", words = "books", daily = "thuun", steps = "", on = true },
	{ name = "Ice Giants", words = "ice giants, ice giant", daily = "icegiants", steps = "", on = true },
}

local function low(s)
	return string.lower(tostring(s or ""))
end
local function trim(s)
	return (string.gsub(tostring(s or ""), "^%s*(.-)%s*$", "%1"))
end

function CO.cfg()
	local c = C.S.callouts
	if type(c) ~= "table" then
		c = { on = false, channels = "General, Allegiance, Fellowship", rules = {} }
		for _, r in ipairs(CO.DEFAULTS) do
			local n = {}
			for k, v in pairs(r) do
				n[k] = v
			end
			c.rules[#c.rules + 1] = n
		end
		C.S.callouts = c
	end
	c.rules = c.rules or {}
	-- (2.23.2: Conquest's global chat is General; "Global" is no channel there.)
	if not c.general then
		c.general = true
		local ch = string.lower(c.channels or "")
		if not string.find(ch, "general", 1, true) then
			c.channels = "General" .. ((c.channels or "") ~= "" and (", " .. c.channels) or "")
		end
	end
	-- (A Darsh callout with no steps of its own, or 2.23.2's /ls ones, gets the Lifestone Recall spell's way.)
	if not c.darsh_spell then
		c.darsh_spell = true
		for _, r in ipairs(c.rules) do
			if r.daily == "aimaru" and ((r.steps or "") == "" or string.sub(r.steps, 1, 8) == "recall; ") then
				r.steps = DARSH
			end
		end
	end
	return c
end

function CO.say(fmt, ...)
	local line = os.date("%H:%M:%S ") .. string.format(fmt, ...)
	table.insert(CO.log, 1, line)
	while #CO.log > 12 do
		table.remove(CO.log)
	end
	CO.changed = true
	C.say("Callouts: " .. string.format(fmt, ...))
end

local function list(text)
	local out = {}
	for w in string.gmatch(tostring(text or ""), "[^,]+") do
		w = low(trim(w))
		if w ~= "" then
			out[#out + 1] = w
		end
	end
	return out
end

-- A channel line: its channel (the bracketed name: "[Global]", "[Allegiance]") and what was said, or nil.
function CO.parse(text)
	text = tostring(text or "")
	local channel = nil
	for tag in string.gmatch(text, "%[([^%]]+)%]") do
		if not string.match(tag, "^%d+$") then
			channel = tag
			break
		end
	end
	if channel == nil then
		return nil
	end
	local said = string.match(text, 'says?, "(.*)"%s*$') or string.match(text, ':%s*(.*)$')
	if said == nil then
		return nil
	end
	local who = string.match(text, "<Tell:[^>]*>([^<]*)<\\Tell>")
	return channel, said, who
end

-- Whether `said` has `word` as whole words.
local function has_word(said, word)
	local s = " " .. string.gsub(low(said), "[^%w']", " ") .. " "
	local w = string.gsub(word, "[^%w' ]", " ")
	w = string.gsub(w, "%s+", "%%s+")
	return string.find(s, "[%s]" .. w .. "[%s]") ~= nil
end

-- The callout a chat line calls, or nil.
function CO.match(text)
	local c = CO.cfg()
	local channel, said = CO.parse(text)
	if channel == nil then
		return nil
	end
	local ok = false
	for _, ch in ipairs(list(c.channels)) do
		if string.find(low(channel), ch, 1, true) then
			ok = true
		end
	end
	if not ok then
		return nil
	end
	for _, r in ipairs(c.rules) do
		if r.on ~= false then
			for _, w in ipairs(list(r.words)) do
				if has_word(said, w) then
					return r, channel, said
				end
			end
		end
	end
	return nil
end

-- Why a callout can't be answered now, or nil.
function CO.blocked(r)
	local Q = require("quests")
	local e = Q.find(r.daily or "")
	if e ~= nil and e.ready == false then
		return e.name .. " isn't ready (on its timer)"
	end
	if r.last ~= nil and os.time() - r.last < 600 then
		return "answered less than 10 minutes ago"
	end
	if CO.busy ~= nil then
		return "already answering " .. CO.busy
	end
	local Z, QS, J = require("lazy"), require("qscript"), require("johnloop")
	if Z.on or Z.all_on or QS.running ~= nil or J.running or require("loops").running ~= nil then
		return "Lazy Mode or a quest script is running"
	end
	if C.job ~= nil then
		return "busy with " .. tostring(C.job)
	end
	local h = game.player.health
	if not C.in_world() or (h ~= nil and (h.current or 1) <= 0) then
		return "not in the world, or dead"
	end
	return nil
end

-- The steps of a callout's own (separated by ;), as a quest script, or nil.
function CO.script(r)
	local QS = require("qscript")
	local sc = { name = "Callout: " .. (r.name or "?"), steps = {} }
	for line in string.gmatch(tostring(r.steps or ""), "[^;]+") do
		local s = QS.parse_step(line)
		if s ~= nil then
			sc.steps[#sc.steps + 1] = s
		end
	end
	return #sc.steps > 0 and sc or nil
end

local function idle_for(seconds)
	local Z, QS, J = require("lazy"), require("qscript"), require("johnloop")
	local idle = 0
	while idle < seconds do
		task.sleep(1000)
		if Z.on or QS.running ~= nil or J.running or C.job ~= nil then
			idle = 0
		else
			idle = idle + 1
		end
	end
end

-- Answers callout `r` (in a task): the daily done, then back where you were, hunting again if you were.
function CO.answer(r, why)
	local Q, Z, QS = require("quests"), require("lazy"), require("qscript")
	local T = require("tank")
	CO.busy = r.name
	task.sleep(0)
	r.last = os.time()
	C.save()
	C.breathe(math.huge)
	local back = game.player.position
	local was = C.tank.mode
	CO.say("%s (%s): going.", r.name, why or "Run It Now")
	if was == "hunting" then
		pcall(function() T.ask("bb_do", { what = "monitor" }) end)
		task.sleep(1500)
	end
	local e = Q.find(r.daily or "")
	local sc = CO.script(r)
	local done = false
	local began_at = os.clock()
	if sc ~= nil then
		QS.fight_all = e ~= nil and Z.fight_for(e) or nil
		local good, ok = pcall(QS.run, sc, 1)
		QS.fight_all = nil
		done = good and ok == true
	elseif e ~= nil then
		Z.start(Q, e)
		task.sleep(2000)
		idle_for(5)
		local now = Q.find(e.key)
		done = now ~= nil and not now.ready
	else
		CO.say("%s: its daily (%s) isn't in Dailies, and it has no steps of its own.", r.name, tostring(r.daily))
	end
	CO.say("%s: %s.", r.name, done and "done" or "not done (see what Big Brother said above)")
	-- Back where you were, and hunting again (not after Cancel All).
	if C.halted(began_at) then
		CO.busy = nil
		CO.changed = true
		return
	end
	if back ~= nil and back.cell ~= nil and C.in_world() then
		local s = { op = "go", at = back, line = "go back" }
		pcall(QS.DO.go, s)
	end
	if was == "hunting" then
		pcall(function() T.hunt(true) end)
	end
	CO.busy = nil
	CO.changed = true
end

C.on("chat.line", function(e)
	local c = C.S.callouts
	if type(c) ~= "table" or not c.on or e.kind == "tell" then
		return
	end
	local r, channel, said = CO.match(e.text)
	if r == nil then
		return
	end
	local no = CO.blocked(r)
	if no ~= nil then
		CO.say("%s heard on %s (\"%s\"), not answered: %s.", r.name, channel, string.sub(said, 1, 60), no)
		return
	end
	CO.busy = r.name
	C.spawn("callout", function() CO.answer(r, "heard on " .. channel) end)
end)

return CO
