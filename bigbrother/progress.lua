-- Experience (a rolling five minutes, and the time to the next level) and the server's own figures.

local P = { lines = {}, status = "Ready", values = {} }
local C = require("core")

local WINDOW = 300
local samples, start = {}, nil
-- Experience an hour, a figure a minute, the last hour of them.
P.history = {}
-- And the last 12 hours of them with their times, for the graph: { t, v (an hour), xp (your total then) }.
P.track = {}
P.SPANS = { "Last hour", "Last 4 hours", "Last 12 hours" }
P.SPAN_MIN = { ["Last hour"] = 60, ["Last 4 hours"] = 240, ["Last 12 hours"] = 720 }
local minute = 0
P.xp = {}

function P.reset_xp()
	samples, start = {}, nil
	P.history, P.track, minute = {}, {}, 0
end

function P.tick()
	local xp = game.player.xp
	if xp == nil or xp.total == nil then
		return
	end
	local now = os.time()
	if start == nil or xp.total < start.xp then
		-- (Another character, or enlightened: a graph of its own.)
		P.history, P.track, minute = {}, {}, 0
		start = { t = now, xp = xp.total }
		samples = { start }
	end
	table.insert(samples, { t = now, xp = xp.total })
	while #samples > 2 and samples[2].t <= now - WINDOW do
		table.remove(samples, 1)
	end
	local first = samples[1]
	local rate = now > first.t and (xp.total - first.xp) * 3600 / (now - first.t) or 0
	-- (Not in the first half minute: nothing's been measured yet, and the graph began at nought.)
	if now - minute >= 60 and now - start.t >= 30 then
		minute = now
		table.insert(P.track, { t = now, v = rate, xp = xp.total })
		if #P.track > 720 then
			table.remove(P.track, 1)
		end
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

-- As P.short, without noughts after the point: "2B", "2.5B".
function P.round(n)
	return (string.gsub(string.gsub(P.short(n), "(%.%d-)0+(%a?)$", "%1%2"), "%.(%a?)$", "%1"))
end
-- "12:24 AM".
function P.clock(t)
	return (string.gsub(os.date("%I:%M %p", t), "^0", ""))
end
-- The graph's own: what's shown of the track, over the time chosen.
local seen, seen_of = nil, nil
function P.view()
	local last = P.track[#P.track]
	local of = tostring(P.track) .. #P.track .. tostring(last and last.t) .. tostring(C.S.xp_span)
	if seen_of ~= of then
		seen, seen_of = P.look(), of
	end
	return seen
end
function P.look()
	local span = (P.SPAN_MIN[C.S.xp_span] or 60) * 60
	local now = os.time()
	local all = {}
	for _, p in ipairs(P.track) do
		if p.t >= now - span then
			all[#all + 1] = p
		end
	end
	local out = { points = {}, words = P.round, clock = P.clock, none = "Measuring: the graph starts in a minute or two" }
	if #all < 2 then
		return out
	end
	-- (At most 120 points: several minutes to one, averaged.)
	local each = math.ceil(#all / 120)
	for i = 1, #all, each do
		local t, v, k = 0, 0, 0
		for j = i, math.min(#all, i + each - 1) do
			t, v, k = all[j].t, v + all[j].v, k + 1
		end
		local was = out.points[#out.points]
		out.points[#out.points + 1] = { t = t, v = v / k, gap = was ~= nil and t - was.t > 60 * each + 120 or nil }
	end
	local first, last = all[1], all[#all]
	-- (A young one: ten minutes wide at least, filling from the left.)
	out.t0 = first.t
	out.t1 = math.max(last.t, first.t + 600)
	out.earned = math.max(0, last.xp - first.xp)
	out.average = last.t > first.t and out.earned * 3600 / (last.t - first.t) or 0
	for _, p in ipairs(all) do
		if out.best == nil or p.v > out.best.v then
			out.best = p
		end
	end
	-- Round times by the clock, `most` of them at most.
	out.ticks = function(most)
		local step = 720
		for _, m in ipairs({ 1, 2, 5, 10, 15, 30, 60, 120, 180 }) do
			if (out.t1 - out.t0) / 60 / m <= most then
				step = m
				break
			end
		end
		local mins = tonumber(os.date("%H", out.t0)) * 60 + tonumber(os.date("%M", out.t0))
		local at = out.t0 - tonumber(os.date("%S", out.t0)) + (math.ceil(mins / step) * step - mins) * 60
		local l = {}
		while at <= out.t1 do
			if at >= out.t0 then
				l[#l + 1] = at
			end
			at = at + step * 60
		end
		return l
	end
	return out
end
-- The line over it, in words.
function P.graph_words()
	local v = P.view()
	if v.best == nil then
		return v.none
	end
	return string.format("Since %s: %s earned, %s an hour on average. Best: %s an hour at %s.", P.clock(v.t0), P.short(v.earned), P.round(v.average), P.round(v.best.v), P.clock(v.best.t))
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

-- What the server answers, and nothing else said meanwhile. (31 Dec 04:31: Balance pressed in a fight showed the fight.)
-- The game marks every line with its kind: an answer is "system", "default" (or "help", a command it doesn't know); fights,
-- spells, the game's own notices and players' talk have kinds of their own.
local KINDS = { system = true, default = true, broadcast = true, help = true }
-- "default" is also where these come: kills and cheers ("...!"), and the rest by their words.
local NOISE = { "^You've banked ", "^You've earned ", "^You have killed ", "^You have entered the ", " gives you ", "^You give ", "^Added .+ to your map",
	"^Debited ", "^You can repeat ", "^\".*\" %-%- ", " solves %(", " tells you, \"", " says, \"", "^Welcome to ", "^You receive " }
-- A command whose answer is known by its look; anything else is kept only if none of that comes.
local LOOKS = { ["/b b"] = "^%[[Bb][Aa][Nn][Kk]%]" }
local QUIET = 1.5           -- seconds without a line of it: the answer is over
local hearing, quests = 0, false
local now_asked, last, maybe, empty = nil, nil, {}, false

function P.noise(kind, line)
	if kind ~= nil and not KINDS[kind] then
		return true
	end
	if kind ~= "system" and string.find(line, "!%s*$") and not string.find(line, "^%[") then
		return true
	end
	for _, p in ipairs(NOISE) do
		if string.find(line, p) then
			return true
		end
	end
	return false
end
-- "[BANK] Luminance: 3,477,246" as { "Luminance", "3,477,246" }; a line that isn't a name and a figure whole.
function P.row(line)
	line = string.gsub(line, "^%[%a+%]:?%s*", "")
	local what, value = string.match(line, "^%s*(.-):%s+(.*%d.*)$")
	if what ~= nil and what ~= "" and #what <= 60 then
		return { what, string.sub(value, 1, 120) }
	end
	return { string.sub(line, 1, 200), "" }
end

C.on("chat.line", function(e)
	if hearing == 0 then
		return
	end
	local Q = quests and require("quests") or nil
	for line in string.gmatch(e.text or "", "[^\r\n]+") do
		if Q ~= nil then
			if e.kind ~= "tell" then
				Q.hear(line)
			end
			if KINDS[e.kind or "system"] and string.find(line, " solves %(") and #P.lines < 120 then
				P.lines[#P.lines + 1] = P.row(line)
			end
		elseif not P.noise(e.kind, line) and not string.find(line, "[Big Brother]", 1, true) and not string.find(line, "[Tank]", 1, true)
			and (last == nil or os.clock() - last <= QUIET) then
			local look = LOOKS[now_asked]
			if look ~= nil and not string.find(line, look) then
				maybe[#maybe + 1] = P.row(line)
			elseif string.find(line, "^No .+ to deposit") or string.find(line, "^Deposited all ") then
				-- (Said of every currency at each deposit: what did go in is told by its own line.)
				empty = true
			elseif not string.find(line, "^%[%a+%] Your balances[%a ]*:%s*$") and string.find(line, "[%w]") then
				last = os.clock()
				if #P.lines < 120 then
					P.lines[#P.lines + 1] = P.row(line)
				end
				local low = string.lower(line)
				for _, f in ipairs(P.FIGURES) do
					local v = string.match(low, string.lower(f) .. "[^%d%-]*([%d,]+)")
					if v ~= nil then
						P.values[f] = v
					end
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
	local mine = {}
	P.asking, now_asked, last, maybe, empty = mine, command, nil, {}, false
	local name = command
	for _, list in ipairs({ P.BANK, P.CHARACTER, P.MORE }) do
		for _, c in ipairs(list) do
			if c[3] == command then
				name = c[2]
			end
		end
	end
	require("augs").expect(command)
	local ok, why = C.type(command)
	P.status = ok and ("Asked: " .. name) or tostring(why)
	local reading = command == "/myquests"
	if reading then
		quests = true
		require("quests").begin()
	end
	task.after(reading and 8000 or 5000, function()
		hearing = hearing - 1
		if P.asking == mine and ok then
			if #P.lines == 0 and #maybe > 0 then
				P.lines = maybe
			elseif #P.lines == 0 and empty then
				P.lines = { { "Nothing to deposit: it's all in the bank.", "" } }
			end
			P.status = name .. ", " .. os.date("%H:%M:%S") .. (#P.lines == 0 and ": the server said nothing back" or "")
		end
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
