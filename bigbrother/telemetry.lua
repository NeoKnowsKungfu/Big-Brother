-- Telemetry: what Big Brother did, kept as it runs, for days at a time (25 Dec: "run BB all night over a period of
-- several days or a week to collect telemetry we can use to improve BB or fix any bugs that aren't as noticeable").
--
-- One line an event, tab separated: the time, what happened, then name=value pairs. Kept in Big Brother's data
-- folder (plugin-data/com.cyberchrist.bigbrother/telemetry/), a folder a day for the last eight days, the oldest
-- written over; each day's events in parts of up to 60 KB. Settings > Extra Settings, Export Telemetry, puts the
-- last days in one file to send. Nothing anyone says in chat goes in it: only what Big Brother does and how it went.

local C = require("core")
local TM = { buffer = {}, count = 0, since = os.time(), parts = 0 }

TM.DAYS, TM.PART_MAX, TM.PARTS_MAX, TM.EVERY = 8, 60000, 60, 60
TM.FIELDS_MAX = 400

local function clean(v)
	v = tostring(v == nil and "" or v)
	v = string.gsub(v, "[\t\r\n]", " ")
	if #v > TM.FIELDS_MAX then
		v = string.sub(v, 1, TM.FIELDS_MAX) .. "..."
	end
	return v
end

-- Whether it's kept (on unless turned off).
function TM.on()
	return C.S.telemetry ~= false
end

-- The day's folder: by the day's number, of eight, so the oldest is written over.
local function day_of(t)
	return math.floor((t or os.time()) / 86400)
end
local function slot(day)
	return string.format("telemetry/day%d", day % TM.DAYS)
end

local cur = { day = nil, part = 1, text = "" }
local function index_text(day, parts)
	return string.format("date\t%s\nday\t%d\nparts\t%d\ncharacter\t%s\nversion\t%s\n", os.date("!%Y-%m-%d", day * 86400), day, parts,
		tostring(game.player and game.player.name or "?"), tostring(C.VERSION))
end
local function write(path, text)
	local ok = pcall(function()
		if files.publish_data ~= nil then
			files.publish_data(path, text)
		else
			files.save_data(path, text)
		end
	end)
	return ok
end

-- One event. `kind` a word ("step", "loop", "death"...), then fields as a table.
function TM.event(kind, fields)
	if not TM.on() then
		return
	end
	local parts = { os.date("!%Y-%m-%dT%H:%M:%SZ"), clean(kind) }
	if type(fields) == "table" then
		local keys = {}
		for k in pairs(fields) do
			keys[#keys + 1] = tostring(k)
		end
		table.sort(keys)
		for _, k in ipairs(keys) do
			parts[#parts + 1] = k .. "=" .. clean(fields[k])
		end
	end
	TM.buffer[#TM.buffer + 1] = table.concat(parts, "\t")
	TM.count = TM.count + 1
	if #TM.buffer > 400 then
		TM.flush()
	end
end

-- The buffer into the day's part (a new part once one is full; a new folder once the day turns).
function TM.flush()
	if #TM.buffer == 0 then
		return
	end
	local day = day_of()
	if cur.day ~= day then
		cur.day, cur.part, cur.text = day, 1, ""
		-- Today's folder already written (Pyreal restarted): carried on at its last part. One eight days old: its
		-- index says this day now, its old parts unlisted.
		local okd, idx = pcall(files.data, slot(day) .. "/index.txt")
		if okd and idx ~= nil and tonumber(string.match(idx, "\nday\t(%d+)")) == day then
			cur.part = tonumber(string.match(idx, "parts\t(%d+)")) or 1
			local okp, t = pcall(files.data, string.format("%s/part%02d.tsv", slot(day), cur.part))
			cur.text = okp and t or ""
		end
	end
	local add = table.concat(TM.buffer, "\n") .. "\n"
	TM.buffer = {}
	if #cur.text + #add > TM.PART_MAX and #cur.text > 0 then
		if cur.part >= TM.PARTS_MAX then
			-- (A day's limit: the last part written over, so nothing else is.)
			cur.text = ""
		else
			cur.part, cur.text = cur.part + 1, ""
		end
	end
	cur.text = cur.text .. add
	write(string.format("%s/part%02d.tsv", slot(day), cur.part), cur.text)
	write(slot(day) .. "/index.txt", index_text(day, cur.part))
	TM.parts = cur.part
end

-- Every minute: written; every hour, how the hour went.
local hour = { at = os.time(), kills = 0, deaths = 0, nudges = 0, errors = 0, xp = nil }
C.on("combat.kill", function(e)
	if type(e) ~= "table" or e.own ~= false then
		hour.kills = hour.kills + 1
	end
end)
function TM.hour_summary()
	local xp = tonumber(game.player.xp)
	local R = require("rynth")
	TM.event("hour", { kills = hour.kills, deaths = hour.deaths, errors = #(C.errors or {}) - hour.errors,
		xp = (xp and hour.xp) and (xp - hour.xp) or "?", level = game.player.level, engine = R.name(),
		mode = C.tank and C.tank.mode or "?", loop = tostring(require("loops").status or "-"),
		quest = tostring(require("qscript").running or "-"), job = tostring(C.job or "-") })
	hour.at, hour.kills, hour.deaths, hour.errors, hour.xp = os.time(), 0, 0, #(C.errors or {}), xp
end

local last_death, last_errors = nil, 0
function TM.tick()
	if not TM.on() then
		return
	end
	-- Deaths, as Death noted them.
	if C.died_at ~= nil and C.died_at ~= last_death then
		last_death = C.died_at
		hour.deaths = hour.deaths + 1
		local p = game.player.position
		TM.event("death", { where = p and string.format("%08X %.1f %.1f %.1f", p.cell or 0, p.x or 0, p.y or 0, p.z or 0) or "?",
			quest = tostring(require("qscript").running or "-"), loop = tostring(require("loops").status or "-") })
	end
	-- Big Brother's errors, each once.
	local errs = C.errors or {}
	if #errs > last_errors then
		for i = last_errors + 1, #errs do
			TM.event("error", { what = errs[i] })
		end
	end
	last_errors = #errs
	if os.time() - hour.at >= 3600 then
		TM.hour_summary()
	end
	if os.time() - (TM.flushed_at or 0) >= TM.EVERY then
		TM.flushed_at = os.time()
		TM.flush()
	end
end

C.on("session.login", function()
	hour.xp = tonumber(game.player.xp)
	TM.event("login", { version = C.VERSION, level = game.player.level, engine = C.S.engine or "Tank" })
end)
C.on("session.logout", function()
	TM.event("logout", {})
	TM.flush()
end)

-- The last days in one file, newest last, to send. Answers the file's name and how many lines, or nil and why.
function TM.export()
	TM.flush()
	local today = day_of()
	local out, lines = {}, 0
	out[1] = string.format("# Big Brother telemetry, %s, %s, exported %s", tostring(C.VERSION), tostring(game.player.name or "?"), os.date("!%Y-%m-%d %H:%M UTC"))
	for d = today - TM.DAYS + 1, today do
		local idx = files.data(slot(d) .. "/index.txt")
		local parts = idx and tonumber(string.match(idx, "parts\t(%d+)")) or nil
		local at_day = idx and tonumber(string.match(idx, "\nday\t(%d+)")) or nil
		if parts ~= nil and at_day == d then
			for p = 1, parts do
				local t = files.data(string.format("%s/part%02d.tsv", slot(d), p))
				if t ~= nil and t ~= "" then
					out[#out + 1] = t
					for _ in string.gmatch(t, "\n") do
						lines = lines + 1
					end
				end
			end
		end
		C.breathe(1)
	end
	local text = table.concat(out, "\n")
	if #text > 4000000 then
		text = string.sub(text, #text - 4000000)
	end
	local name = string.format("telemetry-export-%s.txt", string.gsub(tostring(game.player.name or "character"), "[^%w]", ""))
	local ok, err = pcall(files.save_data, name, text)
	if not ok then
		return nil, tostring(err)
	end
	return name, lines
end

function TM.describe()
	return string.format("Telemetry: %s; %d events since %s; today's file part %d (Big Brother's data folder, telemetry/).",
		TM.on() and "kept" or "off", TM.count, os.date("%Y-%m-%d %H:%M", TM.since), TM.parts)
end

return TM
