-- "bb report in": a player allowed to ask tells you those words and is told how your session goes: "bb report in" in one
-- line, "bb report in extended" with the rest. (30 Dec 08:24.) The figures are the Session window's own.

local C = require("core")
local P = require("progress")
local RI = {}
RI.MOST = 230          -- letters to a line of chat

-- "short", "long", or nil when that isn't what was asked. (Only at the start of the tell: no answer of Big Brother's
-- starts so, and two Big Brothers can't set each other off.)
function RI.asks(words)
	local s = string.gsub(string.gsub(string.lower(tostring(words or "")), "[^%w]+", " "), "^ ", "")
	if string.match(s, "^bb report in ext") then
		return "long"
	end
	return (string.match(s, "^bb report in$") or string.match(s, "^bb report in ")) and "short" or nil
end

-- " (380.1M/h)"; nothing in a session's first five minutes, when an hour's worth can't be told yet.
local function rate(n, secs)
	return secs >= 300 and string.format(" (%s/h)", P.short(n * 3600 / secs)) or ""
end
local function count(n, one, many)
	return string.format("%s %s", n >= 10000 and P.short(n) or tostring(math.floor(n)), n == 1 and one or many)
end
local function left_words(s)
	if s >= 86400 then
		return string.format("%dd %dh", math.floor(s / 86400), math.floor(s % 86400 / 3600))
	elseif s >= 3600 then
		return string.format("%dh %dm", math.floor(s / 3600), math.floor(s % 3600 / 60))
	end
	return string.format("%dm", math.max(1, math.floor(s / 60)))
end
-- The dailies Big Brother knows and yours, not every quest flag you have: on cooldown (soonest first), and ready.
function RI.dailies()
	local Q = require("quests")
	local known, wait, ready = {}, {}, {}
	for _, k in ipairs(Q.known()) do
		known[k.key] = true
	end
	for _, e in ipairs(Q.list()) do
		if known[e.key] or string.sub(tostring(e.key), 1, 4) == "own:" then
			if (e.left or 0) > 0 then
				wait[#wait + 1] = e.name .. " " .. left_words(e.left)
			elseif e.left ~= nil then
				ready[#ready + 1] = e.name
			end
		end
	end
	return wait, ready
end
-- "Head (12): a, b, c", as many as fit in a line, and how many more.
local function listed(head, l)
	local s = string.format("%s (%d): ", head, #l)
	for i, x in ipairs(l) do
		local more = string.format(" and %d more", #l - i + 1)
		if #s + #x + #more + 2 > RI.MOST then
			return string.gsub(s, ", $", "") .. more .. "."
		end
		s = s .. x .. (i < #l and ", " or ".")
	end
	return s
end

-- The report's lines. Inside a task.
function RI.lines(long)
	local SE = require("session")
	local m, a = SE.money, SE.all
	local secs = math.max(1, os.clock() - m.since)
	local out = {}
	out[1] = string.format("My session: %s (%s hunting), %s. %s%s, %s. %s XP%s, %s luminance, %s.", P.time(secs), P.time(m.hunted),
		SE.hunting and "hunting now" or "not hunting right now", count(a.kills, "kill", "kills"), rate(a.kills, secs), count(SE.deaths or 0, "death", "deaths"),
		P.short(m.xp), rate(m.xp, secs), P.short(m.lum), count(m.coins, "Conquest Coin", "Conquest Coins"))
	if not long then
		return out
	end
	out[2] = string.format("Earned: %s luminance%s, %s%s, %s pyreals in coins and notes%s. Level %s.", P.short(m.lum), rate(m.lum, secs),
		count(m.coins, "Conquest Coin", "Conquest Coins"), rate(m.coins, secs), P.short(m.pyreals), rate(m.pyreals, secs), tostring(game.player.level or "?"))
	local loot = SE.kept ~= nil and string.format("Loot: %s kept by my loot profile", count(SE.kept, "item", "items"))
		or "Loot: not counted (RynthAI is hunting)"
	local l = {}
	for _, x in pairs(SE.mon) do
		if x.kills > 0 then
			l[#l + 1] = x
		end
	end
	C.sort(l, function(p, q) return p.kills > q.kills or p.kills == q.kills and p.name < q.name end)
	local most = {}
	for i = 1, math.min(3, #l) do
		most[i] = string.format("%s %d", l[i].name, l[i].kills)
	end
	out[3] = string.format("%s. %s damage a second in fights.%s", loot, P.short(SE.dps()), #most > 0 and (" Most killed: " .. table.concat(most, ", ") .. ".") or "")
	local wait, ready = RI.dailies()
	out[4] = #wait > 0 and listed("Dailies on cooldown", wait) or "Dailies on cooldown: none I know of."
	if #ready > 0 then
		out[5] = listed("Dailies ready", ready)
	end
	return out
end
-- The same, in your own chat: /bb report in, /bb report in extended.
function RI.show(long)
	C.spawn("report in", function()
		for _, l in ipairs(RI.lines(long)) do
			C.say("%s", l)
		end
	end)
end

return RI
