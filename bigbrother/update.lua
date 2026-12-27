-- Is there a newer Big Brother? Asked of GitHub's list of releases at login and every few hours; the Home tab
-- and the chat say so, with what to do. (A plugin can't install itself: the desktop's Update Big Brother does
-- that.)

local C = require("core")
local UP = { newest = nil, url = nil, notes = nil, status = "", changed = true }

UP.REPO = "NeoKnowsKungfu/Big-Brother"
UP.LIST = "https://api.github.com/repos/" .. UP.REPO .. "/releases?per_page=10"
UP.PAGE = "https://github.com/" .. UP.REPO .. "/releases"
-- How often to ask, as the Settings tab offers it: hours, 0 at login only, -1 never.
UP.EVERY_NAMES = { "At login only", "Every hour", "Every 3 hours", "Every 6 hours", "Every 12 hours", "Every day", "Never" }
UP.EVERY_HOURS = { 0, 1, 3, 6, 12, 24, -1 }
UP.EVERY = 6 * 3600
function UP.every_name()
	local v = C.S.update_every
	for _, n in ipairs(UP.EVERY_NAMES) do
		if n == v then
			return n
		end
	end
	return "Every 6 hours"
end
-- Seconds between asking, 0 at login only, or nil never.
function UP.every()
	local name = UP.every_name()
	for i, n in ipairs(UP.EVERY_NAMES) do
		if n == name then
			local h = UP.EVERY_HOURS[i]
			return h >= 0 and h * 3600 or nil
		end
	end
	return UP.EVERY
end
-- Whether it's time to ask, the last asking at `last` (nil: not yet this session).
function UP.due(last)
	local every = UP.every()
	if every == nil then
		return false
	elseif last == nil then
		return true
	end
	return every > 0 and os.time() - last >= every
end
-- When it last asked and what it heard, for the Settings tab.
function UP.last_words()
	if UP.asked_at == nil then
		return UP.every() == nil and "Not checking (Never)." or "Not checked yet this session."
	end
	return string.format("Last checked %s: %s", os.date("%H:%M", UP.asked_at), UP.status)
end

-- "v2.3.15" or "2.3.15+x" as { 2, 3, 15 }, or nil.
function UP.parse(v)
	local a, b, c = string.match(tostring(v or ""), "(%d+)%.(%d+)%.(%d+)")
	if a == nil then
		return nil
	end
	return { tonumber(a), tonumber(b), tonumber(c) }
end
-- Whether version a is newer than b.
function UP.newer(a, b)
	local x, y = UP.parse(a), UP.parse(b)
	if x == nil or y == nil then
		return false
	end
	for i = 1, 3 do
		if x[i] ~= y[i] then
			return x[i] > y[i]
		end
	end
	-- (A release comes after its own betas.)
	local function beta(v) return string.find(tostring(v), "%d%-%a") ~= nil end
	return beta(b) and not beta(a)
end

-- The newest release in GitHub's answer that isn't a draft (pre-releases count): its tag, page and notes.
function UP.newest_in(body)
	local best, url, notes = nil, nil, nil
	local at = 1
	while true do
		local s, e, tag = string.find(body, '"tag_name"%s*:%s*"([^"]*)"', at)
		if s == nil then
			break
		end
		local next_at = string.find(body, '"tag_name"%s*:', e + 1) or (#body + 1)
		local rest = string.sub(body, e + 1, next_at - 1)
		local draft = string.find(rest, '"draft"%s*:%s*true') ~= nil
		if not draft and UP.parse(tag) ~= nil and (best == nil or UP.newer(tag, best)) then
			best = tag
			-- (Its page is the html_url just before the tag, in GitHub's order.)
			local before = string.sub(body, math.max(1, s - 4000), s)
			local page = nil
			for u in string.gmatch(before, '"html_url"%s*:%s*"(https://github%.com/[^"]-/releases/tag/[^"]*)"') do
				page = u
			end
			url = page
			local n = string.match(rest, '"body"%s*:%s*"(.-[^\\])"')
			notes = n and (string.gsub(string.gsub(n, "\\r", ""), "\\n", " ")) or nil
		end
		at = next_at
		C.breathe(2)
	end
	return best, url, notes
end

local checked = -1e9
-- Asks GitHub. In a task. Answers the newest version, or nil and why.
function UP.check(now)
	if not now and os.time() - checked < 60 then
		return UP.newest
	end
	checked = os.time()
	UP.asked_at = os.time()
	local good, ok, r = pcall(function()
		return pawait(net.fetch({ url = UP.LIST, headers = { ["User-Agent"] = "BigBrother-plugin", Accept = "application/vnd.github+json" } }))
	end)
	ok = good and ok
	if not ok or type(r) ~= "table" or tonumber(r.status) ~= 200 or type(r.body) ~= "string" then
		UP.status = "Couldn't check for updates" .. (ok and type(r) == "table" and r.status and (" (GitHub answered " .. tostring(r.status) .. ")") or "") .. "."
		UP.changed = true
		return nil, UP.status
	end
	local tag, url, notes = UP.newest_in(r.body)
	UP.newest, UP.url, UP.notes = tag, url or UP.PAGE, notes
	if tag ~= nil and UP.newer(tag, C.VERSION) then
		UP.status = string.format("Big Brother %s is out (you have %s).", string.gsub(tag, "^v", ""), C.VERSION)
		if UP.told ~= tag then
			UP.told = tag
			C.say("%s Log out to Pyreal's sign-in screen, open Plugins, press Refresh, then Update by Big Brother and by Tank. (Or double-click Update Big Brother on your desktop.) What's new: %s", UP.status, UP.url or UP.PAGE)
			pcall(function() ui.toast(UP.status .. " See the Home tab.", 10) end)
		end
	else
		UP.status = string.format("Big Brother %s is the newest.", C.VERSION)
	end
	UP.changed = true
	return tag
end

-- Whether a newer one is out.
function UP.behind()
	return UP.newest ~= nil and UP.newer(UP.newest, C.VERSION)
end

-- What the Home tab shows.
-- Tank is a plugin of its own with an Update button of its own: said when it's behind the one this Big Brother is made
-- with. Nil when it isn't, or hasn't been heard from.
function UP.tank_behind()
	local have = C.tank and C.tank.version
	if have == nil or not (UP.newer(C.TANK_VERSION, have) or string.find(C.TANK_VERSION, "%-%a") and not UP.newer(have, C.TANK_VERSION) and tostring(have) ~= C.TANK_VERSION) then
		return nil
	end
	return string.format("Tank is %s; this Big Brother is made with %s. Update it too: sign-in screen, Plugins, Refresh, Update by Tank.", tostring(have), C.TANK_VERSION)
end
function UP.words()
	local tank = UP.tank_behind()
	if tank ~= nil and not UP.behind() then
		return tank
	end
	if UP.behind() then
		return UP.status .. " To update: log out to the sign-in screen, Plugins, Refresh, then Update by Big Brother and by Tank."
	end
	return ""
end

return UP
