-- A pack: a player's or a group's own knowledge, kept on this PC in Big Brother's data folder (extras/pack.txt and
-- extras/routes/), laid over what Big Brother comes with and under what you set yourself. Big Brother ships none. It is
-- information, never code, in the live info's own words (live.lua), and a few of its own:
--
--   pack <name>                       what it's called ("Night Watch"); shown in the title and in Settings
--   edition <text>
--   seen <Creature> = <place>         where a creature stands
--   john <Quest's title> = <flag>     a Legendary quest of John's it has the steps for, and its timer's flag
--   helpkey <letters and digits>      calls for help with kill quests, between players whose packs have the same one (helpers.lua)
--   helpquest <quest's title>         a kill quest that can be called for
--   keep <route file>                 one of the pack's own files among Tank's routes: never offered for sharing
--
-- Nothing of a pack is ever sent, shared or put in a file made with Share.
local C = require("core")
local PK = { name = nil, edition = nil, seen = {}, john = {}, keep = {}, changed = true }

PK.FILE, PK.ROUTES = "extras/pack.txt", "extras/routes/"
PK.MOST = 2097152
local data, routes = nil, {}

local function low(s)
	return string.lower(tostring(s or ""))
end
local function read(name)
	local ok, text = pcall(files.data, name)
	return ok and type(text) == "string" and text or nil
end
-- Reads the pack, in a task. Answers whether there is one, or false and why.
function PK.load()
	routes = {}
	PK.name, PK.edition, PK.seen, PK.john, PK.keep = nil, nil, {}, {}, {}
	PK.help_key, PK.help_quests = nil, {}
	data = nil
	PK.rev = (PK.rev or 0) + 1
	PK.changed = true
	local text = read(PK.FILE)
	if text == nil then
		return false, "no pack"
	end
	local QS, rest = require("qscript"), {}
	-- (Its quests follow recorded runs: a step nobody knew yet at start-up, so all of them were passed over, "0 quests".)
	require("follow")
	for line in string.gmatch(text, "[^\r\n]+") do
		C.breathe(1)
		local word, v = string.match(line, "^%s*(%a+)%s+(.-)%s*$")
		if word == "pack" then
			PK.name = string.sub(v, 1, 40)
		elseif word == "edition" then
			PK.edition = string.sub(v, 1, 20)
		elseif word == "helpkey" then
			PK.help_key = #v >= 16 and v or nil
		elseif word == "helpquest" then
			PK.help_quests[#PK.help_quests + 1] = v
		elseif word == "keep" then
			PK.keep[low(v)] = true
		elseif word == "john" then
			local t, f = string.match(v, "^(.-)%s*=%s*(%S+)$")
			if t ~= nil then
				PK.john[#PK.john + 1] = { t, low(f) }
			end
		elseif word == "seen" then
			local n, at = string.match(v, "^(.-)%s*=%s*(.+)$")
			local p = at ~= nil and QS.parse_place(at) or nil
			if p ~= nil then
				PK.seen[low(n)] = PK.seen[low(n)] or {}
				table.insert(PK.seen[low(n)], p)
			end
		elseif word ~= nil then
			rest[#rest + 1] = line
		end
	end
	local d, why = require("live").parse("format 1\nserial 1\n" .. table.concat(rest, "\n"), PK.MOST)
	if d == nil then
		PK.name = nil
		return false, why
	end
	data = d
	PK.name = PK.name or "Your pack"
	return true
end
-- The live info `d` with the pack over it: a table of its own, made once for each.
local over_of, over_rev, over = nil, nil, nil
function PK.over(d)
	if data == nil then
		return d
	end
	if over_of == d and over_rev == PK.rev then
		return over
	end
	local out = {}
	for k, v in pairs(d) do
		out[k] = v
	end
	for _, part in ipairs({ "guide", "daily", "callout", "know" }) do
		local t = {}
		for key, fields in pairs(d[part] or {}) do
			t[key] = fields
		end
		for key, fields in pairs(data[part] or {}) do
			local f = {}
			for k, v in pairs(t[key] or {}) do
				f[k] = v
			end
			for k, v in pairs(fields) do
				f[k] = v
			end
			t[key] = f
		end
		out[part] = t
	end
	for _, part in ipairs({ "npc", "called" }) do
		local t = {}
		for k, v in pairs(d[part] or {}) do
			t[k] = v
		end
		for k, v in pairs(data[part] or {}) do
			t[k] = v
		end
		out[part] = t
	end
	over_of, over_rev, over = d, PK.rev, out
	return out
end
-- Lines the pack has that this version can't use.
function PK.skipped()
	return data ~= nil and data.skipped or {}
end
-- A recorded route of the pack, read when it's asked for; or nil. In a task.
function PK.route(name)
	local k = low(name)
	if routes[k] == nil then
		local safe = string.gsub(k, "[^%w_%-]", "_")
		local text = read(PK.ROUTES .. safe .. ".txt")
		routes[k] = text ~= nil and require("follow").parse(text) or false
	end
	return routes[k] or nil
end
-- Whether a callout's steps are the pack's (they stay out of what's shared).
function PK.owns_callout(r)
	local c = data ~= nil and data.callout[r.daily or ""] or nil
	return c ~= nil and c.steps ~= nil and c.steps == r.steps
end
function PK.owns_route(name)
	return PK.keep[low(name)] == true or PK.keep[low(name) .. ".nav"] == true
end
function PK.title()
	return PK.name ~= nil and "Big Brother: " .. PK.name or "Big Brother"
end
function PK.words()
	if PK.name == nil then
		return nil
	end
	local n = 0
	for _, v in pairs(data and data.know or {}) do
		n = n + (v.steps ~= nil and 1 or 0)
	end
	return string.format("%s%s: %d quests, %d of John's.", PK.name, PK.edition and " " .. PK.edition or "", n, #PK.john)
end

C.spawn("pack", function()
	local ok, why = PK.load()
	if ok then
		require("live").apply()
		C.info("Pack: %s", tostring(PK.words()))
		if PK.on_load ~= nil then
			PK.on_load()
		end
	elseif why ~= "no pack" then
		C.say("Your pack (extras/pack.txt) couldn't be read: %s.", tostring(why))
	end
end)

return PK
