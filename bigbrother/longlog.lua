-- The long log (Settings > Extra Settings; off unless you turn it on): everything Big Brother and Tank say, what the game
-- says to you, and how you're doing every 5 minutes, kept on this PC for the last 7 days, through logouts and restarts.
-- (30 Dec 06:30: "we may need to keep logs for longer... these long over night sessions"; and "an option that needs to be
-- turned on/off in the settings tab".) What players say isn't in it, nor each blow and kill: those would be most of it.
local C = require("core")
local LL = { buffer = {}, left = 0 }
LL.DAYS, LL.PART, LL.PARTS, LL.EVERY, LL.STATE = 7, 200000, 60, 60, 300
-- (A file of 1.5 MB in one go ran past Pyreal's time budget: 2 Jan 03:12, "Collect Logs failed". Each of its own frame now.)
LL.FILE, LL.HOURS, LL.FILES = 400000, 24, 10
local cur = { day = nil, part = 1, text = "" }

function LL.on()
	return C.S ~= nil and C.S.long_log == true
end
local function put(who, text)
	if #LL.buffer >= 6000 then
		LL.left = LL.left + 1
		return
	end
	LL.buffer[#LL.buffer + 1] = os.date("%Y-%m-%d %H:%M:%S ") .. who .. " " .. string.sub((string.gsub(tostring(text or ""), "[\r\n]+", " / ")), 1, 500)
end
LL.put = put
-- (Every line Big Brother keeps, said or quiet: core.lua hands them on.)
C.on_line = function(line)
	if LL.on() then
		put("BB", line)
	end
end

-- The game's own lines worth having: not what players say, nor the blow by blow.
local SAID = { channel = true, tell = true, speech = true, fellowship = true, allegiance = true, emote = true, combat = true, combat_enemy = true, magic = true, spellcasting = true }
local NOISE = { "^You have killed %d+ ", "^You've banked ", "^In Portal Space", "^Casting ", "^Using ", " is dessicated by ", "^No .- found to deposit", "^%s*$" }
function LL.wanted(e)
	local text = tostring(e.text or "")
	if SAID[tostring(e.kind)] or string.find(text, "<Tell:", 1, true) or string.find(text, "[Big Brother]", 1, true) or string.find(text, "tells you, \"", 1, true) and not string.find(tostring(e.kind), "^default") then
		return false
	end
	for _, p in ipairs(NOISE) do
		if string.find(text, p) then
			return false
		end
	end
	return true
end
C.on("chat.line", function(e)
	if LL.on() and LL.wanted(e) then
		put("game", e.text)
	end
end)

local function folder(day)
	return string.format("longlog/day%d", day % LL.DAYS)
end
local function index(day)
	local ok, idx = pcall(files.data, folder(day) .. "/index.txt")
	if ok and idx ~= nil and tonumber(string.match(idx, "day (%d+)")) == day then
		return tonumber(string.match(idx, "parts (%d+)")) or 1
	end
	return nil
end
function LL.flush()
	if #LL.buffer == 0 then
		return
	end
	local day = math.floor(os.time() / 86400)
	if cur.day ~= day then
		cur.day, cur.part, cur.text = day, 1, ""
		local parts = index(day)
		if parts ~= nil then
			local ok, t = pcall(files.data, string.format("%s/part%02d.txt", folder(day), parts))
			cur.part, cur.text = parts, ok and t or ""
		end
	end
	if LL.left > 0 then
		LL.buffer[#LL.buffer + 1] = string.format("(%d more lines in that minute left out)", LL.left)
		LL.left = 0
	end
	local add = table.concat(LL.buffer, "\n") .. "\n"
	LL.buffer = {}
	if #cur.text > 0 and #cur.text + #add > LL.PART then
		cur.part, cur.text = math.min(LL.PARTS, cur.part + 1), ""
	end
	cur.text = cur.text .. add
	pcall(files.save_data, string.format("%s/part%02d.txt", folder(day), cur.part), cur.text)
	pcall(files.save_data, folder(day) .. "/index.txt", string.format("day %d parts %d\n", day, cur.part))
end

-- Tank's lines since the last look, over a service that writes nothing.
local seen = 0
local function tank_lines()
	local ok, l = require("tank").ask("bb_lines", { since = seen })
	if ok and type(l) == "table" and type(l.lines) == "table" then
		for _, t in ipairs(l.lines) do
			put("Tank", t)
		end
		seen = tonumber(l.at) or seen
	end
end
-- How you're doing.
local function state()
	local p = game.player
	local function pct(v)
		return v ~= nil and (v.max or 0) > 0 and math.floor(100 * v.current / v.max + 0.5) or "?"
	end
	local at = p.coords
	local okn, near = pcall(function() return #game.world:find({ monster = true, within = 30, limit = 60 }) end)
	put("state", string.format("level %s, health %s%%, stamina %s%%, mana %s%%, at %s; Tank %s; busy with %s; quest %s; %s monsters within 30 m", tostring(p.level), pct(p.health), pct(p.stamina), pct(p.mana),
		at and string.format("%.1f, %.1f", at.y or 0, at.x or 0) or "?", tostring(C.tank and C.tank.mode), tostring(C.job), tostring(require("qscript").running),
		okn and tostring(near) or "?"))
end
local at, state_at, was = 0, 0, false
function LL.tick()
	if not LL.on() then
		if was then
			was = false
			LL.flush()
		end
		return
	end
	if not was then
		was = true
		put("BB", string.format("long log on: Big Brother %s, Tank %s, %s", C.VERSION, C.TANK_VERSION, tostring(game.player.name)))
	end
	if os.time() - at >= LL.EVERY then
		at = os.time()
		C.spawn("long log", function()
			pcall(tank_lines)
			if os.time() - state_at >= LL.STATE and C.in_world() then
				state_at = os.time()
				pcall(state)
			end
			C.breathe(math.huge)
			LL.flush()
		end)
	end
end
C.on("session.logout", function()
	pcall(LL.flush)
end)

-- The last day's, for Collect Logs, in files of up to 400 KB (the newest ten) beside the report. Inside a task. Answers their names.
function LL.export(who, stamp)
	LL.flush()
	local out, size, names, n = {}, 0, {}, 0
	local function save()
		if #out == 0 then
			return
		end
		-- (The oldest written over by the newest, past so many.)
		n = n + 1
		local name = string.format("big-brother-long-log-%s-%s-%d.txt", who, stamp, (n - 1) % LL.FILES + 1)
		C.breathe(math.huge)
		local text = table.concat(out)
		out, size = {}, 0
		C.breathe(math.huge)
		if pcall(files.save_data, name, text) and n <= LL.FILES then
			names[#names + 1] = name
		end
		text = nil
		C.breathe(math.huge)
	end
	local today = math.floor(os.time() / 86400)
	local from = os.date("%Y-%m-%d %H:%M:%S", os.time() - LL.HOURS * 3600)
	for day = today - 1, today do
		for p = 1, index(day) or 0 do
			local ok, t = pcall(files.data, string.format("%s/part%02d.txt", folder(day), p))
			C.breathe(math.huge)
			if ok and t ~= nil and #t > 0 then
				-- (A part's last line says how new it gets: one all older than a day is left out.)
				local last = string.match(t, "([^\n]+)\n*$") or ""
				if string.sub(last, 1, 19) >= from or string.sub(last, 1, 1) == "(" then
					if size + #t > LL.FILE then
						save()
					end
					out[#out + 1], size = t, size + #t
				end
			end
		end
	end
	save()
	return names
end
return LL
