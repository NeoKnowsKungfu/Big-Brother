-- The Quests tab: every retail quest, from the Asheron's Call Community Wiki (asheron.fandom.com, CC BY-SA
-- 3.0) with walkthroughs, and from the ACE world data where each quest giver stands and the names /myquests
-- gives the quest. The data never changes: it is in questdata/, read in the background, a little a frame.

local C = require("core")
local Q = require("quests")
local RQ = { list = {}, by_id = {}, ready = false, loading = false, shown = {}, picked = nil, step = 1 }

RQ.FILTERS = { "Everything", "Around my level", "Ready now", "Not done yet", "Kill tasks", "Group", "Solo", "Society",
	"Flagging", "Luminance", "Augmentation gems", "Has a walkthrough", "Big Brother can do it" }
RQ.filter, RQ.words, RQ.hide_retired = "Everything", "", true
-- The most rows a list shows (a window's text is limited): the rest are found by typing.
RQ.MOST = 120

local function split(line)
	local out, from = {}, 1
	while true do
		local at = string.find(line, "\t", from, true)
		if at == nil then
			out[#out + 1] = string.sub(line, from)
			return out
		end
		out[#out + 1] = string.sub(line, from, at - 1)
		from = at + 1
	end
end

-- A place written "cell x y z" (exact, from the ACE data) or "ns ew" (from the wiki's coordinates).
function RQ.place(text)
	local c, x, y, z = string.match(text or "", "^(%d+) ([%-%d%.]+) ([%-%d%.]+) ([%-%d%.]+)$")
	if c ~= nil then
		return { cell = tonumber(c), x = tonumber(x), y = tonumber(y), z = tonumber(z) }
	end
	local ns, ew = string.match(text or "", "^([%-%d%.]+) ([%-%d%.]+)$")
	if ns ~= nil then
		return { ns = tonumber(ns), ew = tonumber(ew) }
	end
	return nil
end

-- Coordinates written in text ("80.7N, 43.0W"), each as a place, in the order they come.
function RQ.coords_in(text)
	local out = {}
	for a, h1, b, h2 in string.gmatch(text or "", "(%d+%.?%d*)%s*([NnSs])%s*,?%s*(%d+%.?%d*)%s*([EeWw])") do
		local ns, ew = tonumber(a), tonumber(b)
		if ns ~= nil and ew ~= nil and ns <= 102 and ew <= 102 then
			out[#out + 1] = { ns = (h1 == "S" or h1 == "s") and -ns or ns, ew = (h2 == "W" or h2 == "w") and -ew or ew }
		end
	end
	return out
end

-- Where a person stands, from places.txt (an exact name, any case), or nil.
function RQ.person_place(name)
	local line = require("places").lines(name)[1]
	return line and require("places").spot(line) or nil
end

-- The person a walkthrough says to talk to before it gives any coordinates ("Talk to Jondor Torgren in
-- Zaikhal."), and where they stand; or nil.
function RQ.first_person(text)
	text = text or ""
	local lower = string.lower(text)
	local coords = string.find(text, "%d+%.?%d*%s*[NnSs]%s*,?%s*%d+%.?%d*%s*[EeWw]") or math.huge
	local best = nil
	for _, verb in ipairs({ "talk to ", "speak to ", "speak with ", "talk with " }) do
		local i = string.find(lower, verb, 1, true)
		if i ~= nil and i < coords and (best == nil or i < best) then
			best = i + #verb
		end
	end
	if best == nil then
		return nil
	end
	local rest = string.match(text, "^([^%.,;\n]*)", best) or ""
	rest = string.gsub(rest, " in .*$", "")
	rest = string.gsub(rest, " at .*$", "")
	rest = string.gsub(rest, " on .*$", "")
	rest = string.match(rest, "^%s*(.-)%s*$")
	if rest == "" or #rest > 40 then
		return nil
	end
	local at = RQ.person_place(rest)
	if at == nil then
		return nil
	end
	return rest, at
end

-- One line of the index as a quest.
function RQ.read_line(line)
	local f = split(line)
	if #f < 15 or tonumber(f[1]) == nil then
		return nil
	end
	local q = { id = tonumber(f[1]), title = f[2], level = tonumber(f[3]) or 0, rec = tonumber(f[4]) or 0, kind = f[5],
		timer = tonumber(f[6]) or 0, who = f[7], at = f[8], place = RQ.place(f[9]), route = f[10], reward = f[11], tags = {},
		flags = {}, chunk = tonumber(f[14]) or 1, steps = {} }
	for t in string.gmatch(f[12], "[^,]+") do
		q.tags[t] = true
	end
	for fl in string.gmatch(f[13], "[^,]+") do
		q.flags[#q.flags + 1] = fl
	end
	for s in string.gmatch(f[15], "[^|]+") do
		q.steps[#q.steps + 1] = s
	end
	q.low = string.lower(q.title .. " " .. q.who .. " " .. q.at .. " " .. q.reward)
	return q
end

-- Reads the index; inside a task (a little a frame).
-- (A load cut short, by Pyreal's time budget say, leaves `loading` set: one started over a minute ago and not
-- done is started again, rather than the list staying empty all session.)
function RQ.load()
	if RQ.ready then
		return
	elseif RQ.loading and os.clock() - (RQ.loading_at or -1000) < 60 then
		-- Another task is loading it: wait for it (where waiting is allowed), so the caller finds it loaded.
		if coroutine.isyieldable == nil or coroutine.isyieldable() then
			pcall(C.wait_for, function() return RQ.ready or not RQ.loading end, 30)
		end
		return
	end
	RQ.loading, RQ.loading_at = true, os.clock()
	local ok, err = pcall(RQ.load_now)
	if not ok then
		RQ.loading = false
		error(err, 0)
	end
end
function RQ.load_now()
	local text = files.package("questdata/index.txt") or ""
	if text == "" then
		-- Not readable just now: not loaded (an empty list kept as loaded would stay empty).
		RQ.loading = false
		return
	end
	-- The timers a quest's own steps run into, by /myquests' names, where they're known (questdata/timers.txt).
	local timers = {}
	for title, names in string.gmatch("\n" .. (files.package("questdata/timers.txt") or ""), "\n([^\t\n#]+)\t([^\n]+)") do
		C.breathe(0.2)
		timers[title] = names
	end
	local list, n = {}, 0
	for line in string.gmatch(text, "[^\n]+") do
		if string.sub(line, 1, 1) ~= "#" then
			local q = RQ.read_line(line)
			if q ~= nil then
				if timers[q.title] ~= nil then
					q.flags = {}
					for fl in string.gmatch(timers[q.title], "[^,]+") do
						q.flags[#q.flags + 1] = fl
					end
				end
				list[#list + 1] = q
				RQ.by_id[q.id] = q
			end
		end
		n = n + 1
		C.breathe(3)
	end
	RQ.list, RQ.ready, RQ.loading, RQ.changed = list, true, false, true
end

-- What the character's /myquests says of a quest: "Ready", "in 3h 20m", "Done", "Not started", or "?" when
-- /myquests has never been read; and whether it can be done now.
local function wait_words(s)
	if s >= 86400 then
		return string.format("in %dd %dh", math.floor(s / 86400), math.floor(s % 86400 / 3600))
	elseif s >= 3600 then
		return string.format("in %dh %dm", math.floor(s / 3600), math.floor(s % 3600 / 60))
	end
	return string.format("in %dm", math.max(1, math.floor(s / 60)))
end
function RQ.status(q, now)
	if Q.read_at() == nil then
		return "?", true
	end
	now = now or os.time()
	local best = nil
	for _, fl in ipairs(q.flags) do
		local f = Q.flag(fl)
		if f ~= nil then
			if (f.delta or 0) > 0 then
				local left = (f.last or 0) + f.delta - now
				if left > 0 then
					return wait_words(left), false
				end
				best = best or "Ready"
			else
				best = best or "Done"
			end
		end
	end
	if best == "Done" and q.timer > 0 then
		return "Ready", true
	end
	return best or "Not started", best ~= "Done"
end

-- Timer words: "20h", "7d", "once", "-".
function RQ.timer_words(q)
	if q.timer < 0 then
		return "once"
	elseif q.timer == 0 then
		return "-"
	elseif q.timer >= 48 and q.timer % 24 == 0 then
		return string.format("%dd", q.timer / 24)
	end
	return string.format("%gh", q.timer)
end

local function my_level()
	local ok, l = pcall(function() return game.player.level end)
	return ok and tonumber(l) or nil
end

-- Whether the quest is one the boxes as they stand would list.
function RQ.fits(q)
	return RQ.passes(q, RQ.filter, string.lower(RQ.words or ""), my_level())
end
-- Whether a quest passes the filter and the words.
function RQ.passes(q, filter, words, level)
	if RQ.hide_retired and q.tags.retired then
		return false
	end
	if words ~= "" then
		for w in string.gmatch(words, "%S+") do
			if not string.find(q.low, w, 1, true) then
				return false
			end
		end
	end
	if filter == "Around my level" then
		return level == nil or q.level <= level and math.max(q.level, q.rec) >= level - 60
	elseif filter == "Ready now" then
		local s, can = RQ.status(q)
		return can and s ~= "Not started" and s ~= "?"
	elseif filter == "Not done yet" then
		local s = RQ.status(q)
		return s == "Not started" or s == "?"
	elseif filter == "Kill tasks" then
		return q.tags.kill == true
	elseif filter == "Group" then
		return q.tags.group == true
	elseif filter == "Solo" then
		return q.tags.solo == true
	elseif filter == "Society" then
		return q.tags.society == true
	elseif filter == "Flagging" then
		return q.tags.flag == true
	elseif filter == "Luminance" then
		return q.tags.lum == true or string.find(q.low, "luminance", 1, true) ~= nil
	elseif filter == "Augmentation gems" then
		return q.tags.aug == true or string.find(q.low, "augmentation", 1, true) ~= nil
	elseif filter == "Has a walkthrough" then
		return #q.steps > 1
	elseif filter == "Big Brother can do it" then
		return require("qscript").can(q.title)
	end
	return true
end

-- The quests the filter and words leave, at most RQ.MOST, and how many there were; inside a task.
function RQ.search()
	local out, n = {}, 0
	local words, level = string.lower(RQ.words or ""), my_level()
	for i, q in ipairs(RQ.list) do
		if RQ.passes(q, RQ.filter, words, level) then
			n = n + 1
			if #out < RQ.MOST then
				out[#out + 1] = q
			end
		end
		if i % 40 == 0 then
			C.breathe(8)
		end
	end
	return out, n
end

-- A quest's walkthrough, by its steps: { { title, text } }; read from its file (the last one read is kept).
local chunk_n, chunk_text = nil, nil
function RQ.walkthrough(q)
	if chunk_n ~= q.chunk then
		chunk_text = files.package("questdata/walk" .. q.chunk .. ".txt") or ""
		chunk_n = q.chunk
	end
	local at = string.find(chunk_text, "@@" .. q.id .. "\n", 1, true)
	if at == nil then
		return {}
	end
	local stop = string.find(chunk_text, "\n@@", at + 2, true) or (#chunk_text + 1)
	local block = string.sub(chunk_text, at, stop - 1)
	local out, cur = {}, nil
	for line in string.gmatch(block .. "\n", "([^\n]*)\n") do
		local h = string.match(line, "^## (.*)$")
		if h ~= nil then
			cur = { title = h, lines = {} }
			out[#out + 1] = cur
		elseif cur ~= nil then
			cur.lines[#cur.lines + 1] = line
		end
	end
	for _, s in ipairs(out) do
		s.text = (string.gsub(table.concat(s.lines, "\n"), "^%s+", ""))
		s.lines = nil
	end
	return out
end

-- The player's own saved spots for a quest: { { name, place } }.
local function own()
	local ok, t = pcall(function()
		store.world.bigbrother_retail = store.world.bigbrother_retail or {}
		return store.world.bigbrother_retail
	end)
	return ok and t or {}
end
function RQ.spots(q)
	return own()[tostring(q.id)] or {}
end
function RQ.save_spot(q, place, name)
	local all = own()
	local key = tostring(q.id)
	all[key] = all[key] or {}
	table.insert(all[key], { name = name, place = place })
	pcall(function() store.world.bigbrother_retail = all end)
end
function RQ.forget_spots(q)
	local all = own()
	all[tostring(q.id)] = nil
	pcall(function() store.world.bigbrother_retail = all end)
end

-- The steps shown for a quest: the wiki's sections, with the giver first and the player's spots after;
-- each { title, place, text }.
function RQ.steps(q)
	local out = {}
	out[1] = { title = "Start: " .. (q.who ~= "" and q.who or "?") .. (q.at ~= "" and (", " .. q.at) or ""), place = q.place,
		text = (q.route ~= "" and ("Route: " .. q.route .. "\n\n") or "") .. "Rewards: " .. (q.reward ~= "" and q.reward or "not listed") }
	for _, s in ipairs(RQ.walkthrough(q)) do
		local places = RQ.coords_in(s.text)
		-- "Talk to Jondor Torgren in Zaikhal" before any coordinates: that person first, not the far place after.
		local who, at = RQ.first_person(s.text)
		out[#out + 1] = { title = s.title, place = at or places[1], who = who, text = s.text }
	end
	for i, s in ipairs(RQ.spots(q)) do
		out[#out + 1] = { title = "Your spot " .. i .. ": " .. tostring(s.name), place = s.place, text = "A spot you saved for this quest." }
	end
	return out
end

-- The text of a step as a text box shows it (Pyreal shows at most 4,096 characters a text).
function RQ.text_of(step)
	local t = step and step.text or ""
	if #t > 4000 then
		t = string.sub(t, 1, 3990) .. "\n..."
	end
	return t
end

return RQ
