__acx = __acx or require("acx")
-- BigBrother's editing of the loot file in use: its rules read, changed, saved, and read afresh while Tank runs.
-- Added for BigBrother.

local lootfile = require("lootfile")
local N = require("lootwords")

local B = {}
-- Set by main: the engine and the settings.
B.E, B.S = nil, nil

-- The file being worked on: { name, base (its text as last saved), doc, changes, undo, note }; or { name, busy };
-- or { name, why }.
local W = nil

-- The mark of the rules BigBrother's ticks make.
local MARK = "[BB] "
local BACKUPS = "loot-backups/"
local MOST, WHEN = 60, 150

local function open(text)
	local name = B.S.get("LootProfile")
	if name == "" then
		W = nil
		return nil
	end
	-- (One that can't be read is looked at again now and then.)
	if W ~= nil and W.name == name and text == nil and (W.why == nil or os.clock() - (W.at or 0) < 30) then
		return W
	end
	text = text or B.E.read_file("profiles", name)
	local was = W ~= nil and W.name == name and W or {}
	if text == nil or text == "" then
		W = { name = name, why = name .. " can't be found", at = os.clock() }
		return W
	end
	B.rev = (B.rev or 0) + 1
	local w = { name = name, at = os.clock(), busy = true, undo = was.undo, changes = 0 }
	W = w
	task.spawn(function()
		local ok, doc = pcall(lootfile.parse, text, function() task.sleep(0) end)
		w.busy = nil
		if ok and doc ~= nil then
			w.base, w.doc = text, doc
		else
			w.why = ok and "this file is in an older format, which can't be edited here" or "this file can't be read: " .. string.sub(tostring(doc), -80)
		end
	end)
	return W
end
-- The file, ready to change; or an error the player reads.
local function ready()
	local w = open()
	assert(w ~= nil, "choose a loot file first")
	assert(not w.busy, "the loot file is still being read: try again in a moment")
	assert(w.doc ~= nil, w.why)
	return w
end

-- Rule number `i`, which the player saw as `text`.
local function rule_at(w, i, text)
	local e = w.doc.rules[tonumber(i) or 0]
	assert(e ~= nil, "choose a rule first")
	assert(text == nil or text == e.text, "the rules have moved: click the rule again")
	return e
end
-- The file as it is on the disk, unless there are changes to it here.
local function sync(w)
	local text = w.changes == 0 and B.E.read_file("profiles", w.name) or nil
	if text ~= nil and text ~= w.base then
		open(text)
		error("the file was changed outside Big Brother and has been read again: try once more", 0)
	end
end
local function is_on(r)
	for _, q in __acx.ipairs(r.reqs) do
		if q[1] == 9999 and q[2][1] == "true" then
			return false
		end
	end
	return true
end
local function does(r)
	return (N.of(N.ACTIONS, r.action) or "Action " .. tostring(r.action)) .. (r.action == 10 and " " .. tostring(r.count) or "")
end
local function when(r)
	local out = {}
	for _, q in __acx.ipairs(r.reqs) do
		if q[1] ~= 9999 then
			out[#out + 1] = N.words(q)
		end
	end
	return #out > 0 and table.concat(out, ";  ") or "everything"
end
local function row(i, e)
	local r = lootfile.rule(e.text)
	return { i, is_on(r), string.sub(r.name, 1, 60), does(r), string.sub(when(r), 1, WHEN) }
end

-- A rule as BigBrother sends it, as the file holds it; or an error the player reads.
local function entry(r)
	local function line(s)
		return (string.gsub(tostring(s or ""), "[\r\n]", " "))
	end
	local out = { name = line(r.name), expr = line(r.expr), priority = string.match(tostring(r.priority or "0"), "^%-?%d+$") or "0",
		action = math.floor(tonumber(r.action) or 1), count = math.floor(tonumber(r.count) or 1), reqs = {} }
	for _, q in __acx.ipairs(r.reqs or {}) do
		local kind, b = math.floor(assert(tonumber(q[1]), "not a condition")), {}
		local k = N.kind(kind)
		for i, s in __acx.ipairs(q[2] or {}) do
			s = line(s)
			local f = k ~= nil and k[3][i] or nil
			if f ~= nil and f[2] ~= "text" then
				local n = tonumber((string.gsub(s, ",", ".")))
				assert(n ~= nil, f[1] .. ": " .. s .. " is not a number")
				s = f[2] == "decimal" and string.gsub(string.format("%.6f", n), "%.?0+$", "") or string.format("%d", math.floor(n))
			end
			b[i] = s
		end
		out.reqs[#out.reqs + 1] = { kind, b }
	end
	return lootfile.entry(lootfile.rule_text(out))
end

local function changed(w)
	w.changes = w.changes + 1
	B.rev = (B.rev or 0) + 1
	w.note = nil
end

-- The profile Tank loots by, from a parsed file.
local function use(w, text, doc)
	local name = w.name
	local copy = { rules = {}, tail = doc.tail }
	for i, e in __acx.ipairs(doc.rules) do
		copy.rules[i] = e
	end
	local function show(profile, why)
		if B.S.get("LootProfile") ~= name then
			return
		elseif profile ~= nil then
			B.E.profile = profile
			w.note = string.format("Saved: Tank is using all %d rules", profile.count)
		elseif why ~= nil then
			w.note = string.find(why, "at most 64", 1, true) and "Saved, but Pyreal won't load any more changes until you restart it"
				or "Saved, but Tank can't read it: " .. string.sub(why, 1, 120)
		end
	end
	w.note = "Saved. Loading it..."
	show(lootfile.load(text, show, copy))
end

local function write(w, text)
	local path = "profiles/" .. w.name
	local first = BACKUPS .. "original " .. (string.gsub(w.name, "/", " "))
	if not w.kept then
		w.kept = true
		local there = false
		for _, f in __acx.ipairs(files.data_list()) do
			there = there or f == first
		end
		if not there then
			files.save_data(first, w.base)
		end
	end
	files.save_data(path, text)
end

local DO = {}
function DO.sync()
	sync(ready())
	return true
end
function DO.list(args)
	local w = ready()
	local find, from = string.lower(tostring(args.find or "")), math.max(1, math.floor(tonumber(args.from) or 1))
	local out, total = {}, 0
	for i, e in __acx.ipairs(w.doc.rules) do
		if find == "" or string.find(string.lower(e.text), find, 1, true) then
			total = total + 1
			if total >= from and #out < MOST then
				out[#out + 1] = row(i, e)
			end
		end
	end
	return { rows = out, total = total, from = from, most = MOST }
end
function DO.rule(args)
	local w = ready()
	local r = lootfile.rule(rule_at(w, args.i, args.text).text)
	r.off, r.text = not is_on(r), w.doc.rules[args.i].text
	return r
end
-- A rule in place of number `i`; or with `at`, put in before that one.
function DO.put(args)
	local w = ready()
	local e = entry(args.rule)
	local i = tonumber(args.at) or tonumber(args.i)
	if args.at ~= nil then
		i = math.max(1, math.min(i, #w.doc.rules + 1))
		table.insert(w.doc.rules, i, e)
	else
		if rule_at(w, i, args.text).text == e.text then
			return { i = i, row = row(i, e), text = e.text }
		end
		w.doc.rules[i] = e
	end
	changed(w)
	return { i = i, row = row(i, e), text = e.text }
end
function DO.remove(args)
	local w = ready()
	rule_at(w, args.i, args.text)
	table.remove(w.doc.rules, args.i)
	changed(w)
	return true
end
function DO.copy(args)
	local w = ready()
	table.insert(w.doc.rules, args.i + 1, rule_at(w, args.i, args.text))
	changed(w)
	return { i = args.i + 1 }
end
function DO.move(args)
	local w = ready()
	local e = rule_at(w, args.i, args.text)
	local to = math.max(1, math.min(#w.doc.rules, math.floor(args.to)))
	if to ~= args.i then
		table.remove(w.doc.rules, args.i)
		table.insert(w.doc.rules, to, e)
		changed(w)
	end
	return { i = to }
end
function DO.switch(args)
	local w = ready()
	local r = lootfile.rule(rule_at(w, args.i, args.text).text)
	local off = is_on(r)
	local reqs = {}
	for _, q in __acx.ipairs(r.reqs) do
		if q[1] ~= 9999 then
			reqs[#reqs + 1] = q
		end
	end
	if off then
		reqs[#reqs + 1] = { 9999, { "true" } }
	end
	r.reqs = reqs
	w.doc.rules[args.i] = lootfile.entry(lootfile.rule_text(r))
	changed(w)
	return true
end
-- The file's own rules, those no tick made, 20 at a time from number `from`: { name, on, action, count, conditions, text }
-- each, and where to go on from. (29 Dec 12:19: Always Loot and Never Loot show what the file itself says too.)
function DO.own(args)
	local w = ready()
	local out, i = {}, math.max(1, math.floor(tonumber(args.from) or 1))
	while i <= #w.doc.rules and #out < 20 do
		local e = w.doc.rules[i]
		if string.sub(e.name, 1, #MARK) ~= MARK then
			local r = lootfile.rule(e.text)
			local reqs = {}
			for _, q in __acx.ipairs(r.reqs) do
				if q[1] ~= 9999 then
					reqs[#reqs + 1] = q
				end
			end
			out[#out + 1] = { r.name, is_on(r), r.action, r.count, reqs, e.text }
		end
		i = i + 1
	end
	return { rules = out, next = i <= #w.doc.rules and i or nil, rev = B.rev }
end
-- The ticks: those of `sets`, each { title, rules, last }, put in place of what that title had: at the file's top,
-- or with `last` its end. With no rules, taken out. The file is saved. `drop`: rules of the file's own the ticks stand
-- for now, by their text: taken out.
function DO.ticks(args)
	local w = ready()
	sync(w)
	for _, text in __acx.ipairs(args.drop or {}) do
		for i = #w.doc.rules, 1, -1 do
			if w.doc.rules[i].text == text then
				table.remove(w.doc.rules, i)
				break
			end
		end
	end
	for _, t in __acx.ipairs(args.sets) do
		local title = MARK .. tostring(t.title)
		for i = #w.doc.rules, 1, -1 do
			if w.doc.rules[i].name == title then
				table.remove(w.doc.rules, i)
			end
		end
		for n, r in __acx.ipairs(t.rules or {}) do
			r.name = title
			table.insert(w.doc.rules, t.last and #w.doc.rules + 1 or n, entry(r))
		end
	end
	changed(w)
	return DO.save()
end
function DO.save()
	local w = ready()
	if w.changes == 0 then
		return "there is nothing to save"
	end
	local text = lootfile.text(w.doc)
	write(w, text)
	lootfile.forget(w.base)
	if text ~= w.base then
		w.undo = w.base
	end
	w.base, w.changes = text, 0
	use(w, text, w.doc)
	return "saved " .. w.name
end
function DO.discard()
	local w = ready()
	local text = w.base
	open(text)
	return "changes discarded"
end
function DO.undo()
	local w = ready()
	assert(w.undo ~= nil, "there is nothing to undo")
	local text, now = w.undo, w.base
	write(w, text)
	w = open(text)
	w.undo = now
	task.spawn(function()
		while w.busy do
			task.sleep(50)
		end
		if w.doc ~= nil and W == w then
			use(w, text, w.doc)
		end
	end)
	return "the last save was undone"
end
-- The file under another name, which is the one used from then on.
function DO.save_as(args)
	local w = ready()
	local name = string.match(tostring(args.to or ""), "^%s*(.-)%s*$")
	assert(name ~= "", "type a name first")
	name = string.lower(string.sub(name, -4)) == ".utl" and name or name .. ".utl"
	assert(string.find(name, "^[%w_][%w _%-%.%(%)]*$") and #name <= 60, "use only letters, numbers, spaces, - and _ in the name")
	assert(B.E.read_file("profiles", name) == nil, name .. " is already there")
	local text = lootfile.text(w.doc)
	files.save_data("profiles/" .. name, text)
	B.keep({ name = "LootProfile", value = name })
	W = nil
	return "saved as " .. name .. ", and using it"
end
-- A new file, made of `rules` (BigBrother's gear rules), with the rules of the file in use after them when
-- `keep`; then used. `replace`: one of that name may be written over (one BigBrother made before).
-- Made over several frames (a call must answer within its frame's time): the call answers at once, and
-- `made` answers how it went.
local making = nil
function DO.create(args)
	local name = string.match(tostring(args.to or ""), "^%s*(.-)%s*$")
	assert(name ~= "", "type a name first")
	name = string.lower(string.sub(name, -4)) == ".utl" and name or name .. ".utl"
	assert(string.find(name, "^[%w_][%w _%-%.%(%)]*$") and #name <= 60, "use only letters, numbers, spaces, - and _ in the name")
	assert(type(args.rules) == "table" and #args.rules > 0, "nothing to put in it")
	assert(making == nil or making.done, "a profile is already being made")
	local job = { name = name, done = false }
	making = job
	task.spawn(function()
		local ok, said = pcall(function()
			task.sleep(0)
			local there = B.E.read_file("profiles", name)
			-- One BigBrother made (its gear rules come first) may be made again; another file is left alone.
			local ours = there ~= nil and string.find(there, "\n[Gear] ", 1, true) ~= nil
			assert(there == nil or args.replace == true or ours, name .. " is already there and was not made by the Gear Builder: pick another name")
			task.sleep(0)
			local doc = { rules = {}, tail = "" }
			for i, r in __acx.ipairs(args.rules) do
				doc.rules[#doc.rules + 1] = entry(r)
				if i % 4 == 0 then
					task.sleep(0)
				end
			end
			local w = open()
			for _ = 1, 600 do
				if w == nil or not w.busy then
					break
				end
				task.sleep(50)
			end
			local ticked = 0
			if w ~= nil and not w.busy and w.doc ~= nil then
				doc.tail = w.doc.tail or ""
				-- (`only`: just what was sent, nothing of the file in use. BigBrother's short file.)
				-- What Always Loot and Never Loot put on top stays on top, whether the usual rules are kept or not. (29 Dec 12:19:
				-- it went below the gear rules, or was lost.)
				local gear_seen = false
				local top = {}
				for _, e in __acx.ipairs(w.doc.rules) do
					local bb = string.sub(e.name, 1, #MARK) == MARK
					if args.only then
						-- (Left out.)
					elseif bb and (not gear_seen or string.sub(e.name, 1, #MARK + 7) == MARK .. "Never: ") then
						top[#top + 1] = e
					elseif not bb and (w.name ~= name or string.sub(e.name, 1, 7) ~= "[Gear] ") then
						gear_seen = true
					end
				end
				for i, e in __acx.ipairs(top) do
					table.insert(doc.rules, i, e)
				end
				ticked = #top
				local on_top = {}
				for _, e in __acx.ipairs(top) do
					on_top[e] = true
				end
				if args.keep and not args.only then
					-- (The file rebuilt keeps its usual rules, not its old gear ones.)
					for _, e in __acx.ipairs(w.doc.rules) do
						if not on_top[e] and (w.name ~= name or string.sub(e.name, 1, 7) ~= "[Gear] ") then
							doc.rules[#doc.rules + 1] = e
						end
					end
				end
			elseif args.keep and w ~= nil then
				error(w.busy and "the loot file in use is still being read: try again in a moment" or tostring(w.why), 0)
			end
			local made = #args.rules
			task.sleep(0)
			local text = lootfile.text(doc)
			task.sleep(0)
			files.save_data("profiles/" .. name, text)
			task.sleep(0)
			B.keep({ name = "LootProfile", value = name })
			W = nil
			return string.format("%s %s with %d %srules%s, and in use", name, there and "rebuilt" or "made", made, args.only and "" or "gear ",
				(ticked > 0 and string.format(" below your %d Always and Never Loot rules", ticked) or "")
				.. (#doc.rules > made + ticked and string.format(" before your %d usual ones", #doc.rules - made - ticked) or ""))
		end)
		job.done, job.ok = true, ok
		job.said = ok and said or (string.gsub(tostring(said), "^[^:]*:%d+: ", ""))
	end)
	return "making " .. name
end
function DO.made()
	if making == nil then
		return { done = true, ok = false, said = "nothing is being made" }
	end
	return { done = making.done, ok = making.ok == true, said = making.said and tostring(making.said) or nil, name = making.name }
end
-- What the profile in use makes of an item.
function DO.test(args)
	local o = game.world:get(args.id)
	assert(o ~= nil, "select an item first")
	assert(B.E.profile ~= nil, "no loot file is in use")
	local hit = B.E.profile:classify(o)
	if hit == nil or hit.action == "none" then
		return tostring(o.name) .. ": left" .. (hit and " (rule " .. hit.name .. ")" or ", no rule wants it")
	end
	return string.format("%s: %s, by the rule %s", tostring(o.name), (string.gsub(hit.action, "_", " ")), hit.name)
end

-- What the profile in use makes of each item, by id: { ["id"] = "keep" | "salvage" | "sell" | ... }, nothing for
-- one it leaves. For Big Brother's mule run.
function DO.classify(args)
	assert(B.E.profile ~= nil, "no loot file is in use")
	local out = {}
	for i, id in __acx.ipairs(args.ids or {}) do
		local o = game.world:get(id)
		if o ~= nil then
			local hit = B.E.profile:classify(o)
			if hit ~= nil and hit.action ~= "none" then
				out[tostring(id)] = hit.action
			end
		end
		-- (No task.sleep here: this runs as a service Big Brother calls, where Pyreal refuses it, and with a pack
		-- of more than 20 items the whole question failed. __acx.ipairs paces it where pacing is possible.)
	end
	return out
end

-- How the file stands.
function B.info()
	local w = open()
	if w == nil then
		return { why = "No loot file is chosen" }
	end
	local out = { name = w.name, busy = w.busy, why = w.why, note = w.note, changes = w.changes or 0, undo = w.undo ~= nil, ticks = {}, rev = B.rev }
	if w.doc ~= nil then
		out.count = #w.doc.rules
		for _, e in __acx.ipairs(w.doc.rules) do
			if string.sub(e.name, 1, #MARK) == MARK and #out.ticks < 80 then
				local r = lootfile.rule(e.text)
				out.ticks[#out.ticks + 1] = { string.sub(e.name, #MARK + 1), is_on(r), r.reqs[1] and r.reqs[1][2][1] or "", r.action == 10 and r.count or nil }
			end
		end
	end
	return out
end
-- Salvage combining (VTank's SalvageCombine block, after the rules): which workmanships Tank pours together.
-- The block, as lines: "SalvageCombine", its length (each line's characters and two for its end), then the
-- version (1), the ranges for any material, how many materials have their own, each material and its ranges,
-- and whatever a newer VTank adds after.
local COMBINE = "SalvageCombine"
B.COMBINE_RANGES = "1-6,7,8,9,10"
local function split_lines(text)
	local out = {}
	for l in string.gmatch(text, "([^\n]*)\n") do
		out[#out + 1] = (string.gsub(l, "\r$", ""))
	end
	local last = string.match(text, "([^\n]+)$")
	if last ~= nil then
		out[#out + 1] = (string.gsub(last, "\r$", ""))
	end
	return out
end
-- The tail's combine block: { at (its first line), upto (its last), default, mats = { {mat, ranges} }, more = {lines} },
-- or nil.
local function combine_of(lines)
	for i, l in __acx.ipairs(lines) do
		if l == COMBINE then
			local len = tonumber(lines[i + 1])
			if len == nil then
				return nil
			end
			local j, used = i + 2, 0
			local body = {}
			while used < len and j <= #lines do
				body[#body + 1] = lines[j]
				used = used + #lines[j] + 2
				j = j + 1
			end
			local c = { at = i, upto = j - 1, default = body[2] or "", mats = {}, more = {} }
			local n = tonumber(body[3]) or 0
			for k = 1, n do
				c.mats[k] = { tonumber(body[2 + 2 * k]), body[3 + 2 * k] or "" }
			end
			for k = 4 + 2 * n, #body do
				c.more[#c.more + 1] = body[k]
			end
			return c
		end
	end
	return nil
end
local function combine_lines(c)
	local body = { "1", c.default, tostring(#c.mats) }
	for _, m in __acx.ipairs(c.mats) do
		body[#body + 1] = tostring(m[1])
		body[#body + 1] = m[2]
	end
	for _, l in __acx.ipairs(c.more) do
		body[#body + 1] = l
	end
	local len = 0
	for _, l in __acx.ipairs(body) do
		len = len + #l + 2
	end
	table.insert(body, 1, tostring(len))
	table.insert(body, 1, COMBINE)
	return body
end
-- Bags of each of `args.mats` (material numbers) combined: ranges added where the loot file has none for them
-- (a combine block made when it has none). Answers what was done.
function DO.combine(args)
	local w = ready()
	local nl = string.find(w.base or "", "\r\n", 1, true) and "\r\n" or "\n"
	local lines = split_lines(w.doc.tail or "")
	local c = combine_of(lines)
	local made = c == nil
	if made then
		c = { at = #lines + 1, upto = #lines, default = B.COMBINE_RANGES, mats = {}, more = { "0" } }
	end
	local added = {}
	if not made then
		local any = string.match(c.default, "%d") ~= nil
		for _, mat in __acx.ipairs(args.mats or {}) do
			local own = nil
			for _, m in __acx.ipairs(c.mats) do
				if m[1] == mat then
					own = m
				end
			end
			-- A material's own ranges win over the default: empty ones would keep it from ever combining.
			if own ~= nil and string.match(own[2], "%d") == nil then
				own[2] = B.COMBINE_RANGES
				added[#added + 1] = mat
			elseif own == nil and not any then
				c.mats[#c.mats + 1] = { mat, B.COMBINE_RANGES }
				added[#added + 1] = mat
			end
		end
	end
	if not made and #added == 0 then
		return "already"
	end
	local out = {}
	for i = 1, c.at - 1 do
		out[#out + 1] = lines[i]
	end
	for _, l in __acx.ipairs(combine_lines(c)) do
		out[#out + 1] = l
	end
	for i = c.upto + 1, #lines do
		out[#out + 1] = lines[i]
	end
	w.doc.tail = table.concat(out, nl) .. nl
	changed(w)
	DO.save()
	return made and "made" or "added"
end

function B.act(args)
	local fn = DO[args.what]
	assert(fn ~= nil, "nothing to do")
	return fn(args)
end

return B
