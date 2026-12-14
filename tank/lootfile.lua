__acx = __acx or require("acx")
-- Loot profiles read within the plugin's time budget. Added for BigBrother.
--
-- The host reads a profile in one call, compiling every pattern in it: a large one (hundreds of
-- rules) takes longer than the 4 ms an entry has. So a large profile's text is cut, between rules,
-- into parts of which each is read in an entry of its own. Asking the parts in order gives what the
-- whole would give, since the first rule an item meets decides. Each text is read once and kept:
-- the host lets a plugin read 64 in all.

local lootlib = require("dereth.loot")
local M = {}

local SMALL = 12000     -- bytes: read at once
M.PART = 6500           -- about the microseconds a part takes the host, at most: patterns weigh most
local MOST_PARTS = 16

-- The lines of each kind of requirement; those not here have two.
local LINES = { [0] = 1, [6] = 1, [7] = 1, [8] = 1, [9] = 3, [10] = 1, [14] = 5, [15] = 6, [16] = 6, [1001] = 1,
	[1002] = 1, [1003] = 1, [1004] = 3, [9999] = 1, [1] = 2, [2] = 2, [3] = 2, [4] = 2, [5] = 2, [11] = 2, [12] = 2,
	[13] = 2, [17] = 2, [1000] = 2 }

-- What a rule costs the host to read, and its patterns, of its kinds and the lines of each.
local function weigh(kinds, bodies)
	local add, pats = 2 + #kinds, {}
	for i, k in __acx.ipairs(kinds) do
		local b = bodies[i]
		if k == 0 or k == 1 or k == 9 then
			table.insert(pats, b[1] or "")
		end
		if k == 9 then
			table.insert(pats, b[2] or "")
		end
	end
	return add, pats
end

-- A rule of a profile, from its own text: { name, expr, priority, action, count, reqs }, each of reqs
-- { kind, lines }. Raises when it is not laid out as expected.
function M.rule(text)
	local at, size = 1, #text
	local function line()
		assert(at <= size, "ends early")
		local e = string.find(text, "\n", at, true) or size + 1
		local s = string.sub(text, at, e - 1)
		at = e + 1
		if string.sub(s, -1) == "\r" then
			s = string.sub(s, 1, -2)
		end
		return s
	end
	local r = { name = line(), expr = line(), reqs = {} }
	local n, kinds = 0, {}
	for w in string.gmatch(line(), "[^;]+") do
		n = n + 1
		if n == 1 then
			r.priority = w
		elseif n == 2 then
			r.action = assert(tonumber(w), "no action")
		else
			table.insert(kinds, (assert(tonumber(w), "not a kind")))
		end
	end
	if r.action == 10 then
		r.count = tonumber(line()) or 0
	end
	for _, k in __acx.ipairs(kinds) do
		local len, lines, b = assert(tonumber(line()), "no length"), LINES[k], {}
		if lines == nil then
			local skipped = 0
			while skipped < len and at <= size do
				local s = line()
				skipped = skipped + #s + 2
				table.insert(b, s)
			end
		else
			for _ = 1, lines do
				table.insert(b, line())
			end
		end
		table.insert(r.reqs, { k, b })
	end
	return r
end

-- And its text again.
function M.rule_text(r)
	local head, out = { r.priority or "0", tostring(r.action) }, { r.name, r.expr or "" }
	for _, q in __acx.ipairs(r.reqs) do
		table.insert(head, string.format("%d", q[1]))
	end
	table.insert(out, table.concat(head, ";"))
	if r.action == 10 then
		table.insert(out, string.format("%d", r.count or 0))
	end
	for _, q in __acx.ipairs(r.reqs) do
		local len = 0
		for _, l in __acx.ipairs(q[2]) do
			len = len + #l + 2
		end
		table.insert(out, tostring(len))
		for _, l in __acx.ipairs(q[2]) do
			table.insert(out, l)
		end
	end
	return table.concat(out, "\r\n") .. "\r\n"
end

-- A rule as a profile's list holds it: its text, name, cost and patterns.
function M.entry(text)
	local r = M.rule(text)
	local kinds, bodies = {}, {}
	for i, q in __acx.ipairs(r.reqs) do
		kinds[i], bodies[i] = q[1], q[2]
	end
	local cost, pats = weigh(kinds, bodies)
	return { text = text, name = r.name, cost = cost, pats = pats }
end

-- Whether the entry under way has little of Pyreal's time budget left (task.budget_left, in ms).
local function nearly_out()
	if task == nil or task.budget_left == nil then
		return false
	end
	local ok, left = pcall(task.budget_left)
	return ok and type(left) == "number" and left < 2
end

-- A profile's text as { rules, tail }: each rule an entry, and what follows them; or nil when it is not laid
-- out as expected. `rest()` is called now and then, to wait a frame.
function M.parse(text, rest)
	local at, size = 1, #text
	local function line()
		assert(at <= size, "ends early")
		local e = string.find(text, "\n", at, true) or size + 1
		local s = string.sub(text, at, e - 1)
		at = e + 1
		if string.sub(s, -1) == "\r" then
			s = string.sub(s, 1, -2)
		end
		return s
	end
	local function whole()
		return assert(tonumber(line()), "not a number")
	end
	if line() ~= "UTL" or whole() ~= 1 then
		return nil
	end
	local count = whole()
	local rules = {}
	for i = 1, count do
		local start = at
		local name = line()
		line()
		local n, action = 0, nil
		local kinds, bodies = {}, {}
		for w in string.gmatch(line(), "[^;]+") do
			n = n + 1
			if n == 2 then
				action = tonumber(w)
			elseif n > 2 then
				table.insert(kinds, (assert(tonumber(w), "not a kind")))
			end
		end
		if action == 10 then
			line()
		end
		for j, k in __acx.ipairs(kinds) do
			local len = whole()
			local lines, b = LINES[k], {}
			if lines == nil then
				local skipped = 0
				while skipped < len and at <= size do
					skipped = skipped + #line() + 2
				end
			else
				for l = 1, lines do
					b[l] = line()
				end
			end
			bodies[j] = b
		end
		local raw = string.sub(text, start, math.min(at - 1, size))
		if string.sub(raw, -1) ~= "\n" then
			raw = raw .. "\r\n"
		end
		local cost, pats = weigh(kinds, bodies)
		rules[i] = { text = raw, name = name, cost = cost, pats = pats }
		-- (A pause every 25 rules, and whenever the entry is nearly out of time: a big file on a slower PC ran
		-- past Pyreal's budget between two pauses. BigBrother.)
		if rest ~= nil and (i % 25 == 0 or nearly_out()) then
			rest()
		end
	end
	return { rules = rules, tail = at <= size and string.sub(text, at) or "" }
end

-- The whole text of a parsed profile.
function M.text(doc)
	local out = { "UTL\r\n1\r\n" .. #doc.rules .. "\r\n" }
	for i, r in __acx.ipairs(doc.rules) do
		out[i + 1] = r.text
	end
	out[#out + 1] = doc.tail
	return table.concat(out)
end

-- The runs of rules the host has read, by the text of the first: { rules, tail, profile }. A profile a rule of
-- which has changed is read again but for the run it is in: the host reads only so many in all.
local known = {}
M.used, M.MOST = 0, 64

local function same(piece, doc, i)
	local n = #piece.rules
	if i + n - 1 > #doc.rules then
		return false
	end
	for k = 1, n do
		if piece.rules[k] ~= doc.rules[i + k - 1].text then
			return false
		end
	end
	return (i + n - 1 == #doc.rules and doc.tail or "") == piece.tail
end

-- A parsed profile cut into such runs, those read already where there are any.
function M.pieces(doc)
	local out = {}
	local rules, cost, seen = {}, 0, {}
	local function close(tail)
		if #rules > 0 or tail ~= "" then
			table.insert(out, { rules = rules, tail = tail })
		end
		rules, cost, seen = {}, 0, {}
	end
	local i, ended = 1, false
	while i <= #doc.rules do
		local best = nil
		for _, p in __acx.ipairs(known[doc.rules[i].text] or {}) do
			if (best == nil or #p.rules > #best.rules) and same(p, doc, i) then
				best = p
			end
		end
		if best ~= nil then
			close("")
			table.insert(out, best)
			i = i + #best.rules
			ended = i > #doc.rules
		else
			local r = doc.rules[i]
			local add = r.cost
			for _, p in __acx.ipairs(r.pats) do
				if not seen[p] then
					add = add + 25 + 2 * #p
				end
			end
			if cost + add > M.PART and #out < MOST_PARTS - 1 and #rules > 0 then
				close("")
				add = r.cost
				for _, p in __acx.ipairs(r.pats) do
					add = add + 25 + 2 * #p
				end
			end
			table.insert(rules, r.text)
			cost = cost + add
			for _, p in __acx.ipairs(r.pats) do
				seen[p] = true
			end
			i = i + 1
		end
	end
	if not ended then
		close(doc.tail)
	end
	for _, p in __acx.ipairs(out) do
		p.text = p.profile == nil and "UTL\r\n1\r\n" .. #p.rules .. "\r\n" .. table.concat(p.rules) .. p.tail or nil
	end
	return out
end

-- The text's parts, each a whole profile of some of the rules, and how many rules it has; or nil.
function M.split(text, rest)
	local doc = M.parse(text, rest)
	if doc == nil then
		return nil
	end
	local out = {}
	for i, p in __acx.ipairs(M.pieces(doc)) do
		out[i] = p.text or "UTL\r\n1\r\n" .. #p.rules .. "\r\n" .. table.concat(p.rules) .. p.tail
	end
	return out, #doc.rules
end

local function host_read(text)
	local ok, p = pcall(lootlib.load, text)
	if ok then
		M.used = M.used + 1
	end
	return ok, p
end

-- A profile of one part or several, asked as one the host read. `__acx.cost` waits for the next frame
-- when this one has had its share of them.
local P = {}
P.__index = P
local ASK = 120
function P:classify(item)
	for _, p in __acx.ipairs(self.parts) do
		__acx.cost(ASK)
		local hit = p:classify(item)
		if hit ~= nil then
			return hit
		end
	end
	return nil
end
P.match = P.classify
function P:needs_appraisal(item)
	for i, p in __acx.ipairs(self.parts) do
		__acx.cost(ASK)
		if p:needs_appraisal(item) then
			return true
		end
		-- A rule of this part it meets already decides it.
		if i < #self.parts then
			__acx.cost(ASK)
			if p:classify(item) ~= nil then
				return false
			end
		end
	end
	return false
end
function P:salvage_combine()
	return self.parts[#self.parts]:salvage_combine()
end

-- As `classify`, each item judged once: for counting the pack by a rule, where each item is asked of often.
function P:known(item)
	if not item.appraised then
		return self:classify(item)
	end
	local k = self.judged[item.id]
	if k == nil then
		k = self:classify(item) or false
		self.judged[item.id] = k
	end
	return k or nil
end

local read = {}       -- text -> { profile } | { error } | { loading }

local function finish(r, parts, count)
	r.profile = setmetatable({ parts = parts, count = count, judged = {} }, P)
end

-- The profile of `text`: the profile, or nil and why it does not read, or nil and nothing while it is
-- being read: `done(profile, why)` is called when that ends. `doc`, when given, is the text parsed.
function M.load(text, done, doc)
	local r = read[text]
	if r == nil then
		r = {}
		read[text] = r
		if #text <= SMALL and doc == nil then
			local ok, p = host_read(text)
			if ok then
				finish(r, { p }, tonumber(string.match(text, "^UTL\r?\n%d+\r?\n(%d+)")) or 0)
			else
				r.error = tostring(p)
			end
		else
			r.waiting = {}
			task.spawn(function()
				__acx.sleep(0)
				if doc == nil then
					local ok, d = pcall(M.parse, text, function() __acx.sleep(0) end)
					doc = ok and d or nil
				end
				local pieces = doc ~= nil and M.pieces(doc) or {}
				if #pieces == 0 then
					pieces = { { rules = {}, tail = "", text = text } }
				end
				local parts = {}
				for _, p in __acx.ipairs(pieces) do
					if p.profile == nil then
						-- Each in an entry of its own.
						__acx.sleep(0)
						local good, v = host_read(p.text)
						__acx.sleep(0)
						if not good then
							r.error = tostring(v)
							break
						end
						p.profile, p.text = v, nil
						local first = p.rules[1]
						if first ~= nil then
							known[first] = known[first] or {}
							table.insert(known[first], p)
						end
					end
					table.insert(parts, p.profile)
				end
				if r.error == nil then
					finish(r, parts, doc ~= nil and #doc.rules or tonumber(string.match(text, "^UTL\r?\n%d+\r?\n(%d+)")) or 0)
				end
				local w = r.waiting
				r.waiting = nil
				for _, fn in __acx.ipairs(w) do
					fn(r.profile, r.error)
				end
				if r.error ~= nil then
					-- Tried again when next asked for.
					read[text] = nil
				end
			end)
		end
	end
	if r.waiting ~= nil then
		if done ~= nil then
			table.insert(r.waiting, done)
		end
		return nil, nil
	end
	if r.error ~= nil then
		read[text] = nil
	end
	return r.profile, r.error
end

-- A text no longer used.
function M.forget(text)
	if text ~= nil and read[text] ~= nil and read[text].waiting == nil then
		read[text] = nil
	end
end

return M
