-- The spells the character does not know, of those there are scrolls of: by school and level.

local C = require("core")
local A = { status = "Press Audit Spells to check your spell book", missing = nil, school = "All schools", level = "All levels",
	order = "Level, then school", trained = false, target = "Self and Other" }

A.SCHOOLS = { "War", "Life", "Item", "Creature", "Void" }
A.TARGETS = { "Self and Other", "Self", "Other", "Neither" }
A.ORDERS = { "Level, then school", "School, then level" }
local SKILL = { "War Magic", "Life Magic", "Item Enchantment", "Creature Enchantment", "Void Magic" }
-- Spells looked up a frame; and the most rows shown, which a window's text must hold.
local A_FRAME, MOST = 20, 300

A.SCHOOL_CHOICES = { "All schools" }
for _, s in ipairs(A.SCHOOLS) do
	table.insert(A.SCHOOL_CHOICES, s)
end
A.LEVEL_CHOICES = { "All levels" }
for l = 1, 8 do
	table.insert(A.LEVEL_CHOICES, "Level " .. l)
end

-- Whom a spell is cast on: its name says, or (the named ones of level 7, say) its description does.
function A.target_of(name, description)
	if string.find(name, "%f[%w]Self%f[%W]") then
		return "Self"
	elseif string.find(name, "%f[%w]Other%f[%W]") then
		return "Other"
	end
	local low = string.lower(description or "")
	if string.find(low, "target", 1, true) then
		return "Other"
	end
	return string.find(low, "caster", 1, true) and "Self" or "Neither"
end

-- Reads the book against the scrolls; a task, some seconds long.
local run = 0
function A.start()
	run = run + 1
	local mine = run
	A.status, A.changed = "Checking your spell book...", true
	C.spawn("audit", function()
		local ids = {}
		for _, r in ipairs(require("scrolls")) do
			for id = r[1], r[2] do
				ids[#ids + 1] = id
			end
		end
		task.sleep(0)
		local missing, known, all = {}, 0, 0
		for i, id in ipairs(ids) do
			local s = magic.spell(id)
			if s ~= nil and A.SCHOOLS[s.school or 0] ~= nil then
				all = all + 1
				if s.known then
					known = known + 1
				else
					missing[#missing + 1] = { name = s.name, school = s.school, level = s.level or 0, target = A.target_of(s.name, s.description), icon = s.icon }
				end
			end
			if i % A_FRAME == 0 then
				task.sleep(0)
				if mine ~= run then
					return
				elseif not C.in_world() then
					A.status, A.changed = "Press Audit Spells to check your spell book", true
					return
				end
			end
			if i % 400 == 0 then
				A.status, A.changed = string.format("Checking your spell book... %d%%", math.floor(i * 100 / #ids)), true
			end
		end
		local trained = {}
		for _, sk in ipairs(game.player.skills or {}) do
			for n, name in ipairs(SKILL) do
				if sk.name == name and sk.training ~= "untrained" then
					trained[n] = true
				end
			end
		end
		A.is_trained = trained
		if all == 0 then
			A.missing, A.status = nil, "The spell table could not be read. Try again in a moment"
		else
			-- In order once, a school's level at a time: sorting them all takes longer than an entry has.
			local held, sorted = {}, {}
			for _, m in ipairs(missing) do
				held[m.school] = held[m.school] or {}
				held[m.school][m.level] = held[m.school][m.level] or {}
				table.insert(held[m.school][m.level], m)
			end
			for school, levels in pairs(held) do
				sorted[school] = {}
				for level, names in pairs(levels) do
					task.sleep(0)
					table.sort(names, function(a, b) return a.name < b.name end)
					sorted[school][level] = names
				end
			end
			if mine ~= run then
				return
			end
			A.missing = sorted
			A.status = string.format("You know %d of %d spells; %d missing (checked %s)", known, all, #missing, os.date("%H:%M"))
		end
		A.changed = true
	end)
end

function A.reset()
	run = run + 1
	A.missing, A.status, A.changed = nil, "Press Audit Spells to check your spell book", true
end

local function counts(s)
	return not A.trained or (A.is_trained or {})[s]
end

-- Those of a list the Self or Other filter leaves.
local function wanted(m)
	return A.target == A.TARGETS[1] or m.target == A.target
end
local function number(spells)
	local n = 0
	for _, m in ipairs(spells or {}) do
		n = n + (wanted(m) and 1 or 0)
	end
	return n
end

-- The overview: how many are missing of each school, by level.
function A.overview(dim)
	local rows = {}
	A.shown_schools = {}
	if A.missing == nil then
		return rows
	end
	for s, name in ipairs(A.SCHOOLS) do
		if counts(s) then
			local row = { { text = name, color = not (A.is_trained or {})[s] and dim or nil } }
			local all = 0
			for _, names in pairs(A.missing[s] or {}) do
				all = all + number(names)
			end
			for l = 1, 8 do
				local names = A.missing[s] and A.missing[s][l]
				local n = number(names)
				row[#row + 1] = n > 0 and tostring(n) or "-"
			end
			row[#row + 1] = tostring(all)
			rows[#rows + 1] = row
			A.shown_schools[#rows] = name
		end
	end
	return rows
end

-- Each of the missing spells the filters leave, in order: `fn(level, school's name, spell)`. `rest` is called
-- between one school's level and the next.
local function each(fn, rest)
	local school, level = nil, tonumber(string.match(A.level, "%d+"))
	for s, name in ipairs(A.SCHOOLS) do
		if name == A.school then
			school = s
		end
	end
	local function take(s, l)
		if (school ~= nil and s ~= school) or (level ~= nil and l ~= level) or not counts(s) then
			return
		end
		for _, m in ipairs(A.missing[s] and A.missing[s][l] or {}) do
			if wanted(m) then
				fn(l, A.SCHOOLS[s], m)
			end
		end
		if rest ~= nil then
			rest()
		end
	end
	if A.order == A.ORDERS[2] then
		for s = 1, #A.SCHOOLS do
			for l = 0, 8 do
				take(s, l)
			end
		end
	else
		for l = 0, 8 do
			for s = 1, #A.SCHOOLS do
				take(s, l)
			end
		end
	end
end

-- The list's rows, and the words under it.
function A.rows()
	if A.missing == nil then
		return {}, ""
	end
	local rows, total = {}, 0
	each(function(l, school, m)
		total = total + 1
		if #rows < MOST then
			rows[#rows + 1] = { l > 0 and tostring(l) or "?", school, m.target == "Neither" and "-" or m.target, { text = m.name, icon = m.icon } }
		end
	end)
	return rows, total > MOST and string.format("%d spells; the first %d are shown. Choose a school or level to see the rest, or export them.", total, MOST)
		or total == 0 and "None missing here." or string.format("%d spells", total)
end

-- Saves what the filters leave, all of it and in the same order, as a text file. A task.
function A.export()
	if A.missing == nil then
		C.say("Press Audit Spells first.")
		return
	end
	C.spawn("audit", function()
		local out, total, part = {}, 0, nil
		local by_school = A.order == A.ORDERS[2]
		local ok, err = pcall(each, function(l, school, m)
			local level = l > 0 and "Level " .. l or "Level unknown"
			local head = by_school and school .. " Magic, " .. level or level .. ", " .. school .. " Magic"
			head = string.gsub(string.gsub(head, "Item Magic", "Item Enchantment"), "Creature Magic", "Creature Enchantment")
			if head ~= part then
				part = head
				out[#out + 1] = "\r\n" .. head .. "\r\n" .. string.rep("-", #head)
			end
			total = total + 1
			out[#out + 1] = "  " .. m.name .. (m.target ~= "Neither" and not string.find(m.name, m.target, 1, true) and " (" .. m.target .. ")" or "")
		end, function() task.sleep(0) end)
		if not ok then
			C.say("The audit changed while it was being saved. Try again.")
			return
		end
		local who = tostring(game.player.name or "character")
		local shown = {}
		for _, f in ipairs({ A.school ~= A.SCHOOL_CHOICES[1] and A.school or "", A.level ~= A.LEVEL_CHOICES[1] and A.level or "",
			A.target ~= A.TARGETS[1] and A.target or "", A.trained and "trained schools" or "" }) do
			if f ~= "" then
				shown[#shown + 1] = f
			end
		end
		local top = string.format("Missing spells for %s\r\n%s\r\n%d spells, sorted by %s%s\r\n", who, os.date("%Y-%m-%d %H:%M"), total,
			string.lower(A.order), #shown > 0 and "; only " .. table.concat(shown, ", ") or "")
		local name = "missing-spells-" .. string.lower((string.gsub(who, "[^%w]", ""))) .. ".txt"
		task.sleep(0)
		local saved, why = pcall(files.save_data, name, top .. table.concat(out, "\r\n") .. "\r\n")
		if saved and why ~= false then
			A.saved = name
			C.say("Saved %d spells to %s, in %%APPDATA%%\\Pyreal\\plugin-data\\%s", total, name, "com.cyberchrist.bigbrother")
		else
			C.say("Could not save the list: %s.", tostring(why))
		end
	end)
end

return A
