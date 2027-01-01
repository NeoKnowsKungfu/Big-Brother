-- Live info: what Big Brother knows of the world (where people stand, timers, a callout's steps, portals, notes),
-- kept right without a new version. One text file, live/live.txt in Big Brother's repository, read from GitHub at login
-- and as often as it looks for a new version, kept for this PC and used at once. (27 Dec: "a system or feature where we
-- can make these updates from the plugin in the game".)
--
-- It is information, never code: Pyreal runs only the code in the package. What you set yourself always wins over it:
-- a guide entry you edited, a callout whose words or steps you changed, where you said someone stands. It never turns
-- anything on; it can turn one of the few features named in LV.FEATURES off for the versions it's broken in.

local C = require("core")
local UP = require("update")
local LV = { changed = true, status = "Not read yet." }

LV.URL = "https://api.github.com/repos/" .. UP.REPO .. "/contents/live/live.txt?ref=main"
LV.FORMAT = 1
LV.MOST = 131072 -- bytes; a longer file is refused
LV.FEATURES = { slide = "Slide casting", callouts = "Callouts", uber = "Group bosses" }
-- The fields a guide entry, a daily or a callout can be given.
local TEXT = { name = true, note = true, who = true, person = true, reward = true, portal = true, rates = true, weapon = true, via = true, via_note = true, kind = true }
local NUMBER = { hours = true, level = true, enl = true }
local PLACE = { npc = true, spot = true }
local BLOCKS = { lbs = true } -- (landblocks, in hex: a dungeon's own)

local function trim(s)
	return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end
local function empty()
	return { serial = 0, guide = {}, daily = {}, callout = {}, npc = {}, portals = {}, off = {}, skipped = {}, know = {}, called = {} }
end

-- A callout's steps, each one this version can do; or nil.
local function good_steps(text)
	local QS = require("qscript")
	local n = 0
	for line in string.gmatch(text, "[^;]+") do
		local s = QS.parse_step(line)
		if s == nil or QS.DO[s.op] == nil then
			return nil
		end
		n = n + 1
	end
	return n > 0 and text or nil
end

-- The file's text read: what it holds, or nil and why. A line this version can't use is passed over (`skipped`), so a
-- newer file still serves an older Big Brother.
function LV.parse(text, most)
	if type(text) ~= "string" or #text > (most or LV.MOST) then
		return nil, "it's too long"
	end
	local d, format = empty(), nil
	local n = 0
	for raw in string.gmatch(text, "[^\r\n]+") do
		n = n + 1
		if n % 20 == 0 then
			C.breathe(2)
		end
		local line = trim(raw)
		if line ~= "" and string.sub(line, 1, 1) ~= "#" then
			local word, rest = string.match(line, "^(%a+)%s+(.+)$")
			local ok = false
			if word == "format" then
				format = tonumber(rest)
				ok = true
			elseif word == "serial" then
				d.serial = tonumber(rest) or 0
				ok = d.serial > 0
			elseif word == "notice" then
				d.notice = string.sub(rest, 1, 300)
				ok = true
			elseif word == "off" then
				-- off <feature> <the last version it's broken in> <why>
				local f, v, why = string.match(rest, "^(%S+)%s+(%S+)%s+(.+)$")
				if f ~= nil and LV.FEATURES[f] ~= nil and UP.parse(v) ~= nil then
					ok = true
					if not UP.newer(C.VERSION, v) then
						d.off[f] = string.sub(why, 1, 200)
					end
				end
			elseif word == "npc" then
				local name, at = string.match(rest, "^(.-)%s*=%s*(.+)$")
				local p = at and require("qscript").parse_place(at)
				if p ~= nil and name ~= "" then
					d.npc[string.lower(name)] = { name = name, at = p }
					ok = true
				end
			elseif word == "portal" then
				local k = require("portals").parse(rest)
				if k ~= nil and k.name ~= nil and k.from ~= nil and k.from.cell ~= nil then
					d.portals[#d.portals + 1] = k
					ok = true
				end
			elseif word == "know" or word == "called" then
				-- (The Quest Knowledge Base's: as questdata/knowledge.txt says them.)
				ok = require("kb").parse_line(word, rest, d)
			elseif word == "guide" or word == "daily" or word == "callout" then
				local key, field, v = string.match(rest, "^(%S+)%s+(%S+)%s*=%s*(.+)$")
				local val = nil
				if key == nil then
					val = nil
				elseif field == "words" then
					if word == "callout" then
						val = v
					else
						val = {}
						for w in string.gmatch(v, "[^,]+") do
							val[#val + 1] = string.lower(trim(w))
						end
					end
				elseif word == "callout" then
					val = field == "steps" and good_steps(v) or field == "name" and v or nil
				elseif NUMBER[field] then
					val = tonumber(v)
				elseif PLACE[field] then
					val = require("qscript").parse_place(v)
				elseif BLOCKS[field] then
					val = {}
					for h in string.gmatch(v, "%x+") do
						val[#val + 1] = tonumber(h, 16)
					end
					val = #val > 0 and val or nil
				elseif TEXT[field] then
					val = v
				end
				if val ~= nil then
					d[word][key] = d[word][key] or {}
					d[word][key][field] = val
					ok = true
				end
			end
			if not ok then
				d.skipped[#d.skipped + 1] = line
			end
		end
	end
	if format == nil or d.serial <= 0 then
		return nil, "it isn't Big Brother's live info"
	elseif format > LV.FORMAT then
		return nil, "it's for a newer Big Brother"
	end
	return d
end

local data = nil
-- What's in use: what was last read, kept on this PC, unless it's switched off.
-- (With your pack over it, when there is one: pack.lua.)
function LV.data()
	return require("pack").over(LV.own())
end
local nothing = nil
function LV.own()
	if data == nil then
		data = empty()
		local ok, text = pcall(function() return store.global.bigbrother_live end)
		if ok and type(text) == "string" then
			data = LV.parse(text) or data
		end
	end
	if C.S ~= nil and C.S.live_on == false then
		nothing = nothing or empty()
		return nothing
	end
	return data
end
-- Why `feature` is off for this version, or nil.
function LV.off(feature)
	return LV.data().off[feature]
end
-- `t` (a guide entry or a daily, by its key) with the live info over it. A copy is changed, never what's shipped.
function LV.over(what, t)
	local all = LV.data()[what]
	local x = all[t.key or LV.slug(t.name)]
	for k, v in pairs(x or {}) do
		t[k] = v
	end
	return t
end
-- What an entry without a key goes by: its name's letters and digits ("Treasure Vault": treasurevault).
function LV.slug(name)
	return (string.gsub(string.lower(tostring(name or "")), "[^%w]", ""))
end
function LV.person(name)
	local p = LV.data().npc[string.lower(tostring(name or ""))]
	if p == nil then
		for low, q in pairs(LV.data().npc) do
			if string.find(low, string.lower(tostring(name or "")), 1, true) and name ~= "" then
				p = q
			end
		end
	end
	return p and p.at or nil
end

-- Put to use: whatever was made from the shipped info is made again.
function LV.apply()
	require("kb").touch()
	require("rules").reset()
	require("callouts").live(LV.data().callout)
	require("portals").add_live(LV.data().portals)
	require("portals").add_live(require("kb").shipped().portals)
	LV.changed = true
end

local checked = -1e9
-- Reads it from GitHub. In a task. Answers whether something new came, or nil and why.
function LV.check(now)
	if C.S.live_on == false then
		LV.status = "Off."
		LV.changed = true
		return nil, "live info is off"
	elseif not now and os.time() - checked < 60 then
		return false
	end
	checked = os.time()
	local good, ok, r = pcall(function()
		return pawait(net.fetch({ url = LV.URL, headers = { ["User-Agent"] = "BigBrother-plugin", Accept = "application/vnd.github.raw+json" } }))
	end)
	ok = good and ok
	local function no(why)
		LV.status = "Couldn't read the live info (" .. why .. "); using what's here."
		LV.changed = true
		return nil, LV.status
	end
	if not ok or type(r) ~= "table" or tonumber(r.status) ~= 200 or type(r.body) ~= "string" then
		return no(ok and type(r) == "table" and r.status and ("GitHub answered " .. tostring(r.status)) or "no answer")
	end
	local d, why = LV.parse(r.body)
	if d == nil then
		return no(why)
	end
	LV.at = os.time()
	local had = LV.own().serial
	-- (Never back to an older one, from a cache on the way.)
	if d.serial <= had then
		LV.status = "Up to date."
		LV.changed = true
		return false
	end
	local before = data and data.notice
	data = d
	pcall(function() store.global.bigbrother_live = r.body end)
	LV.apply()
	LV.status = "Up to date."
	C.say("Live info updated%s", d.notice ~= nil and d.notice ~= before and (": " .. d.notice) or ".")
	for f, reason in pairs(d.off) do
		C.toast("%s is off for Big Brother %s until the next version: %s", LV.FEATURES[f], C.VERSION, reason)
	end
	return true
end

-- What's kept, put to use for each character once it's in the world.
local applied = nil
function LV.tick()
	local me = tostring(game.player.name) .. tostring(C.S.live_on)
	if C.loaded and applied ~= me then
		applied = me
		LV.apply()
	end
end

-- For the Settings tab.
function LV.words()
	if C.S.live_on == false then
		return "Live info: off."
	end
	local s = LV.data().serial
	return string.format("Live info: %s%s%s", LV.status, s > 0 and (" Version " .. string.format("%d", s) .. ".") or "",
		LV.at and os.date(" Checked %H:%M.", LV.at) or "")
end

return LV
