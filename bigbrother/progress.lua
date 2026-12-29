-- Experience (a rolling five minutes, and the time to the next level) and the server's own figures.

local P = { lines = {}, status = "Ready", values = {} }
local C = require("core")

local WINDOW = 300
local samples, start = {}, nil
-- Experience an hour, a figure a minute, the last hour of them.
P.history = {}
local minute = 0
P.xp = {}

function P.reset_xp()
	samples, start = {}, nil
	P.history, minute = {}, 0
end

function P.tick()
	local xp = game.player.xp
	if xp == nil or xp.total == nil then
		return
	end
	local now = os.time()
	if start == nil or xp.total < start.xp then
		start = { t = now, xp = xp.total }
		samples = { start }
	end
	table.insert(samples, { t = now, xp = xp.total })
	while #samples > 2 and samples[2].t <= now - WINDOW do
		table.remove(samples, 1)
	end
	local first = samples[1]
	local rate = now > first.t and (xp.total - first.xp) * 3600 / (now - first.t) or 0
	if now - minute >= 60 then
		minute = now
		table.insert(P.history, math.floor(rate / 1e6 * 10) / 10)
		if #P.history > 60 then
			table.remove(P.history, 1)
		end
	end
	-- Past 275 the game has no XP to the next level (it shows infinity), though Conquest goes to 300.
	local to = tonumber(xp.to_level)
	if to ~= nil and (to ~= to or to >= 1e15) then
		to = nil
	end
	-- (29 Dec 11:58: at 276 the game gives next to nothing left, not nothing at all: "next level in 0m".)
	local own = P.past_275(tonumber(game.player.level), tonumber(xp.total))
	if own ~= nil then
		to = own
	elseif (tonumber(game.player.level) or 0) >= 275 or to ~= nil and to <= 0 then
		to = nil
	end
	P.xp = { level = game.player.level, rate = rate, earned = xp.total - start.xp, to_level = to,
		unassigned = xp.unassigned, seconds = rate > 0 and to and to / rate * 3600 or nil }
end

-- Conquest goes on to 300: the experience in all that each level past 275 takes (its own figures, from its wiki and Oracle of
-- Dereth's table).
P.LEVELS = { [276] = 194665023377, [277] = 198152685223, [278] = 201689992550, [279] = 205277652043, [280] = 208916380445, [281] = 212606904701,
	[282] = 216349962105, [283] = 220146300445, [284] = 223996678153, [285] = 227901864460, [286] = 231862639544, [287] = 235879794689, [288] = 239954132442,
	[289] = 244086466776, [290] = 248277623248, [291] = 252528439169, [292] = 256839763767, [293] = 261212458359, [294] = 265647396522, [295] = 270145464270,
	[296] = 274707560226, [297] = 279334595807, [298] = 284027495403, [299] = 288787196561, [300] = 293614650176 }
-- What's left to the next level past 275, or nil.
function P.past_275(level, total)
	local need = level ~= nil and level >= 275 and P.LEVELS[level + 1] or nil
	if need == nil or total == nil then
		return nil
	end
	-- (Your total isn't between this level's and the next's: this isn't a world that goes by these figures.)
	local from = level == 275 and 191226310247 or P.LEVELS[level]
	return total >= from and need > total and need - total or nil
end

function P.short(n)
	if n == nil then
		return "?"
	elseif n >= 1e9 then
		return string.format("%.2fB", n / 1e9)
	elseif n >= 1e6 then
		return string.format("%.1fM", n / 1e6)
	elseif n >= 1e3 then
		return string.format("%.1fK", n / 1e3)
	end
	return string.format("%.0f", n)
end

function P.time(s)
	if s == nil then
		return "?"
	end
	local m = math.floor(s / 60)
	if m >= 60 then
		return string.format("%dh %dm", math.floor(m / 60), m % 60)
	end
	return string.format("%dm", m)
end

-- The server's commands, and the figures read out of what it answers.
P.BANK = { { "bank", "Balance", "/b b" }, { "deposit", "Deposit All", "/b d" }, { "lhs", "Lum Sent", "/lhs" }, { "lhr", "Lum Received", "/lhr" } }
P.CHARACTER = { { "augs", "Augs", "/augs" }, { "aug_info", "Aug Detail", "/aug info" }, { "enl_augs", "ENL Perks", "/enl augs" }, { "enl", "ENL Rank", "/top enl" },
	{ "qb", "QB Rank", "/top qb" }, { "quests", "Quests", "/myquests" }, { "qstlist", "Account Quests", "/myqstlist" } }
P.MORE = { { "fi", "Fix Invisible", "/fi" } }
P.FIGURES = { "Enlightenment", "Luminance", "Pyreals", "Conquest Coins", "Soul Fragments", "Event Tokens", "Legendary Keys" }

local hearing, quests = 0, false
C.on("chat.line", function(e)
	if hearing == 0 or e.kind == "tell" or string.find(e.text or "", "^%[") and (string.find(e.text, "[Big Brother]", 1, true)
		or string.find(e.text, "[Tank]", 1, true)) then
		return
	end
	local Q = quests and require("quests") or nil
	for line in string.gmatch(e.text or "", "[^\r\n]+") do
		if #P.lines < 120 then
			table.insert(P.lines, { string.sub(line, 1, 200) })
		end
		if Q ~= nil then
			Q.hear(line)
		else
			local low = string.lower(line)
			for _, f in ipairs(P.FIGURES) do
				local v = string.match(low, string.lower(f) .. "[^%d%-]*([%d,]+)")
				if v ~= nil then
					P.values[f] = v
				end
			end
		end
	end
end)

-- Types `command` and shows what the server answers.
function P.run(command)
	-- /myquests: read by Pyreal itself where it can (0.5.2 and later), the list kept out of the chat by it.
	if command == "/myquests" and require("quests").refresh() then
		P.status = "Asked for your quest list (by Pyreal)"
		return
	end
	P.lines = {}
	hearing = hearing + 1
	require("augs").expect(command)
	local ok, why = C.type(command)
	P.status = ok and ("Asked " .. command) or tostring(why)
	local reading = command == "/myquests"
	if reading then
		quests = true
		require("quests").begin()
	end
	task.after(reading and 8000 or 5000, function()
		hearing = hearing - 1
		P.status = command .. " at " .. os.date("%H:%M:%S")
		if reading then
			quests = false
			require("quests").finish()
		end
	end)
end

function P.ask(id)
	for _, list in ipairs({ P.BANK, P.CHARACTER, P.MORE }) do
		for _, c in ipairs(list) do
			if c[1] == id then
				P.run(c[3])
			end
		end
	end
end

return P
