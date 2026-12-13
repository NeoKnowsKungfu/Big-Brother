-- Slow-PC test mode: Pyreal's time budget, metered in the tests.
--
-- Pyreal stops a plugin entry (one event handler, or one resume of a task) that runs past 4 ms. The tests run on a
-- fast machine with no such limit, so a step that is too big for a slower PC passes here and fails for a player.
-- This meters every entry the harness runs: the real CPU time it took, times SLOW (how much slower the player's PC
-- is taken to be), plus a charge for each big read from the game (which the stand-ins make free). An entry past
-- the limit is recorded with where its time went (sampled), and task.budget_left answers from the same meter, so
-- the plugins' own pacing (C.breathe, __acx's pauses) sees the budget run down as it would in Pyreal.
--
-- Use: B = dofile(ROOT.."/tests/budget.lua") before the harness changes os.clock; resume entries with B.resume;
-- charge big host reads with B.host(ms); B.report() at the end (answers how many entries ran over).
--
-- Environment: SLOW (default 3), BUDGET_MS (default 4).

local B = {}
local rclock = os.clock
B.SLOW = tonumber(os.getenv("SLOW") or "") or 3
-- NEAR=0.7 also lists entries past 70% of the budget (to see what's close).
B.NEAR = tonumber(os.getenv("NEAR") or "")
B.LIMIT = tonumber(os.getenv("BUDGET_MS") or "") or 4
B.depth, B.start, B.extra = 0, 0, 0
B.over, B.entries, B.worst = {}, 0, 0
B.label = setmetatable({}, { __mode = "k" })

-- Milliseconds the entry under way has used, as the slow PC would have.
function B.used()
	if B.depth == 0 then
		return 0
	end
	return B.cost()
end
function B.left()
	return B.LIMIT - B.used()
end
-- A read from the game that costs about `ms` on the player's PC (the stand-ins answer at once).
-- HOST scales every read's charge (calibrated on a player's report: Tank 2.4.10's force buff, cut off reading the
-- enchantments of a level 300 character, must fail here).
B.HOSTX = tonumber(os.getenv("HOSTX") or "") or 1.15
function B.host(ms)
	if B.depth > 0 then
		B.extra = B.extra + ms * B.HOSTX
		if B.TRACE then B.check_trace() end
	end
end

-- The meter counts the entry's Lua instructions (a hook every 100), not the wall clock: the same test gives the same
-- numbers every run. NS is what one of them is taken to cost on the player's PC, and big string work done in C (a
-- search of a 384 KB file) is charged by the bytes it goes over (see B.watch_strings). Where the time goes: the
-- running line, sampled every 1000 instructions.
B.NS = tonumber(os.getenv("NS") or "") or 30
B.count = 0
local samples = {}
local ticks = 0
local function sample()
	B.count = B.count + 100
	ticks = ticks + 1
	if B.TRACE then B.check_trace() end
	if ticks % 10 == 0 then
		local info = debug.getinfo(2, "Sl")
		if info ~= nil then
			local k = (info.short_src or "?"):gsub("^.*/", "") .. ":" .. tostring(info.currentline)
			samples[k] = (samples[k] or 0) + 1
		end
	end
end
function B.cost()
	return B.count * B.NS / 1e6 + B.extra
end
local cost = B.cost
-- TRACE=1: the stack where an entry first goes past the budget, printed.
B.TRACE = os.getenv("TRACE") ~= nil
local traced = false
function B.check_trace()
	if B.TRACE and not traced and B.depth > 0 and cost() > B.LIMIT then
		traced = true
		print(debug.traceback(string.format("PAST %.1f ms here:", B.LIMIT), 3))
	end
end

-- String functions charged by the length of a long subject (a C search goes over it all; ~1 ns a byte on a fast
-- PC, taken as SLOW times that). Short strings are free.
function B.watch_strings()
	local BIG = 4096
	local function charge(bytes)
		if bytes > 0 and B.depth > 0 then
			B.extra = B.extra + bytes * 1e-6 * B.SLOW
		end
	end
	-- find and match: the bytes from where the search starts to where it stops (all of the rest when nothing matches;
	-- a few for a pattern anchored with ^).
	local find, match = string.find, string.match
	string.find = function(subject, pattern, init, plain)
		local r = table.pack(find(subject, pattern, init, plain))
		if type(subject) == "string" and #subject > BIG then
			local from = init or 1
			if from < 0 then from = #subject + from + 1 end
			if not plain and type(pattern) == "string" and pattern:sub(1, 1) == "^" then
				charge(r[2] and (r[2] - from + 1) or 64)
			else
				charge((r[2] or #subject) - from + 1)
			end
		end
		return table.unpack(r, 1, r.n)
	end
	string.match = function(subject, pattern, init)
		if type(subject) == "string" and #subject > BIG then
			local from = init or 1
			local a, b = find(subject, pattern, from)
			if type(pattern) == "string" and pattern:sub(1, 1) == "^" then
				charge(b and (b - from + 1) or 64)
			else
				charge((b or #subject) - from + 1)
			end
		end
		return match(subject, pattern, init)
	end
	-- gmatch and gsub go over all of it.
	for _, name in ipairs({ "gmatch", "gsub" }) do
		local f = string[name]
		string[name] = function(subject, ...)
			if type(subject) == "string" and #subject > BIG then
				charge(#subject)
			end
			return f(subject, ...)
		end
	end
end

local function top_samples(n)
	local list = {}
	for k, c in pairs(samples) do
		list[#list + 1] = { k, c }
	end
	table.sort(list, function(a, b) return a[2] > b[2] end)
	local out = {}
	for i = 1, math.min(n, #list) do
		out[#out + 1] = list[i][1] .. " x" .. list[i][2]
	end
	return table.concat(out, ", ")
end

-- Resumes `co` as one entry (a resume inside another entry is part of that entry, as task.spawn runs at once).
function B.resume(co, ...)
	local top = B.depth == 0
	if top then
		B.start, B.extra, B.count = rclock(), 0, 0
		traced = false
		samples = {}
		B.entries = B.entries + 1
	end
	B.depth = B.depth + 1
	debug.sethook(co, sample, "", 100)
	local r = table.pack(coroutine.resume(co, ...))
	B.depth = B.depth - 1
	if top then
		local ms = cost()
		B.worst = math.max(B.worst, ms)
		if ms > B.LIMIT or (B.NEAR and ms > B.LIMIT * B.NEAR) then
			local tb = debug.traceback(co, "", 0) or ""
			local at = tb:match("\n%s*([^\n]*%.lua:%d+[^\n]*)") or "(finished)"
			B.over[#B.over + 1] = { ms = ms, label = B.label[co] or "?", at = at, hot = top_samples(4), extra = B.extra }
		end
	end
	return table.unpack(r, 1, r.n)
end

-- Every entry past the limit, worst first; answers how many.
function B.report(name)
	table.sort(B.over, function(a, b) return a.ms > b.ms end)
	local n = 0
	for _, o in ipairs(B.over) do
		if o.ms > B.LIMIT then n = n + 1 end
	end
	print(string.format("BUDGET %s: %d entries, %d over %.1f ms (slow PC x%g), worst %.2f ms", name or "", B.entries,
		n, B.LIMIT, B.SLOW, B.worst))
	local seen = {}
	for _, o in ipairs(B.over) do
		local key = o.label .. "|" .. o.at .. "|" .. o.hot
		if not seen[key] then
			seen[key] = true
			print(string.format("  %.2f ms (%.2f of it reads) %s  yielded at: %s\n    hot: %s", o.ms, o.extra, o.label, o.at, o.hot))
		end
	end
	return n
end

return B
