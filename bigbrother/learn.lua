-- What Big Brother learns from running quests and loops, to do them faster next time (25 Dec: a coin run of 21
-- tusks and pincers spent twenty minutes on each one that wasn't going to happen).
--
-- For each quest (by its script's name), its last runs: how long, how it ended, why. From them:
--   * its time box: a collect or kill step that has always taken 2 minutes isn't waited on for 20. Three times the
--     slowest of its last good runs, 5 minutes at the least, 20 at the most; 20 until it has been done twice.
--   * on probation: failed its last 2 runs, it gets 6 minutes, and a loop does it last in the round, so the ones that
--     work are done first.
--   * where its item really dropped: the place the item came into your pack (the Quest Knowledge Base keeps it, seen), so
--     the next run hunts there first (where.lua, qscript.lua).
-- Kept in store.world, shared by your characters on the world. Collect Logs shows it all.

local C = require("core")
local LN = {}

LN.KEEP, LN.MIN_BOX, LN.MAX_BOX, LN.PROBATION_BOX = 12, 300, 1200, 360

local D = nil
local function data()
	if D == nil then
		local ok, v = pcall(function() return store.world.bigbrother_learned end)
		D = ok and type(v) == "table" and v or {}
		D.quests = D.quests or {}
	end
	return D
end
local function save()
	pcall(function() store.world.bigbrother_learned = D end)
end
C.on("session.login", function()
	D = nil
end)
function LN.reset()
	D = nil
end

local function quest(name)
	local q = data().quests[tostring(name)]
	if q == nil then
		q = { runs = {} }
		data().quests[tostring(name)] = q
	end
	return q
end
function LN.of(name)
	return data().quests[tostring(name)]
end

-- A run's end: whether it was done, in how many seconds, and why not.
function LN.record(name, ok, secs, why, lent)
	if name == nil then
		return
	end
	local q = quest(name)
	q.runs[#q.runs + 1] = { t = os.time(), ok = ok == true, secs = math.floor((secs or 0) + 0.5), why = why and tostring(why) or nil, lent = lent or nil }
	while #q.runs > LN.KEEP do
		table.remove(q.runs, 1)
	end
	if ok then
		q.fails = 0
	else
		q.fails = (q.fails or 0) + 1
	end
	save()
	pcall(function()
		require("telemetry").event("quest", { name = name, ok = ok == true, secs = math.floor(secs or 0), why = why or "", fails = q.fails })
	end)
end

-- Whether Big Brother's own steps for a quest work: its last good run was by them (not a pack's: `lent`), and it hasn't
-- failed twice since.
function LN.works(name)
	local q = LN.of(name)
	for i = q ~= nil and (q.fails or 0) < 2 and #q.runs or 0, 1, -1 do
		if q.runs[i].ok then
			return not q.runs[i].lent
		end
	end
	return false
end

-- The good runs' seconds, the slowest first.
local function good_secs(q)
	local out = {}
	for _, r in ipairs(q and q.runs or {}) do
		if r.ok and (r.secs or 0) > 0 then
			out[#out + 1] = r.secs
		end
	end
	table.sort(out, function(a, b) return a > b end)
	return out
end

function LN.on_probation(name)
	local q = LN.of(name)
	return q ~= nil and (q.fails or 0) >= 2
end

-- How long a quest's hunting step is given, in seconds, and in words why.
function LN.time_box(name)
	local q = LN.of(name)
	if q == nil then
		return LN.MAX_BOX, "first time"
	end
	if (q.fails or 0) >= 2 then
		return LN.PROBATION_BOX, string.format("failed its last %d runs", q.fails)
	end
	local good = good_secs(q)
	if #good < 2 then
		return LN.MAX_BOX, "done fewer than twice yet"
	end
	local box = math.max(LN.MIN_BOX, math.min(LN.MAX_BOX, good[1] * 3))
	return box, string.format("its slowest good run took %s", LN.words(good[1]))
end

function LN.words(secs)
	secs = math.floor(secs or 0)
	if secs < 90 then
		return string.format("%d s", secs)
	end
	return string.format("%d min", math.floor(secs / 60 + 0.5))
end

-- A loop's quests in the order to do them: as listed, those on probation last (said once a round).
function LN.order(items)
	local first, last = {}, {}
	for i, name in ipairs(items or {}) do
		if LN.on_probation(name) then
			last[#last + 1] = i
		else
			first[#first + 1] = i
		end
	end
	local out = {}
	for _, i in ipairs(first) do
		out[#out + 1] = i
	end
	for _, i in ipairs(last) do
		out[#out + 1] = i
	end
	return out, #last
end

-- For Collect Logs: each quest's runs, its time box and how it went lately.
function LN.describe()
	local names = {}
	for name in pairs(data().quests) do
		names[#names + 1] = name
	end
	table.sort(names)
	local out = {}
	for _, name in ipairs(names) do
		local q = data().quests[name]
		local ok_n, fail_n = 0, 0
		for _, r in ipairs(q.runs or {}) do
			if r.ok then
				ok_n = ok_n + 1
			else
				fail_n = fail_n + 1
			end
		end
		local good = good_secs(q)
		local box, why = LN.time_box(name)
		local last = q.runs[#q.runs]
		out[#out + 1] = string.format("%s: %d done, %d not; %s; time box %s (%s)%s%s", name, ok_n, fail_n,
			#good > 0 and ("slowest good run " .. LN.words(good[1])) or "no good run yet", LN.words(box), why,
			LN.on_probation(name) and "; on probation (done last in a loop)" or "",
			last and not last.ok and last.why and ("; last: " .. last.why) or "")
	end
	if #out == 0 then
		return { "Nothing yet: a quest's first run starts it." }
	end
	return out
end

return LN
