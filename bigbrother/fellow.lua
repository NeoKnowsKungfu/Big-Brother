-- Finding an open fellowship by name and asking its leader in.

local C = require("core")
local F = { status = "Ready" }

local ATTEMPTS, AGAIN = 3, 900
local listing, found = false, nil
local running, next_try = false, 0

C.on("chat.line", function(e)
	if not listing then
		return
	end
	local name, leader, now, most = string.match(e.text or "", "^%s*%-%s*(.-)%s*%(Leader:%s*(.-)%)%s*%[(%d+)/(%d+)%]")
	now, most = tonumber(now), tonumber(most)
	if name == nil or now == nil or most == nil or now >= most then
		return
	end
	if string.find(string.lower(name), string.lower(C.S.fellow_keyword), 1, true) and (found == nil or now > found.now) then
		found = { name = name, leader = leader, now = now, most = most }
	end
end)

local function fellowship()
	return game.player.fellowship
end

-- An invite answered Yes, only while Big Brother is waiting for the one it asked for: it told `who` "xp" (F.expect),
-- and Pyreal asks you about the invite that comes. (Nothing answered it before: with nobody at the keyboard, the
-- question was left and the invite lapsed.) Any other invite is yours to answer.
local expecting = nil
F.asked_at = 0
function F.expect(who, seconds)
	expecting = who and { who = who, till = os.clock() + (seconds or 20) } or nil
	F.asked_at = os.clock()
end
C.on("social.question", function(e)
	if e.type ~= "fellowship" or expecting == nil or os.clock() > expecting.till or fellowship() ~= nil then
		return
	end
	local who = expecting.who
	-- (Someone else's invite meanwhile, where the question names them.)
	if not string.find(string.lower(tostring(e.text or "")), string.lower(who), 1, true) then
		C.info("Fellowship: an invite that isn't %s's (%s); left for you to answer.", who, tostring(e.text))
		return
	end
	C.spawn("fellow", function()
		local ok, why = pawait(social.answer(e.question, true))
		C.info("Fellowship: %s's invite answered Yes%s.", who, ok and "" or (" (" .. tostring(why) .. ")"))
	end)
end)

-- The server's list of fellowships, as /fship list gives it, for the player to read.
F.lines, F.lines_at, F.changed = {}, nil, true
local reading_list = false
C.on("chat.line", function(e)
	if not reading_list then
		return
	end
	local t = e.text or ""
	if string.find(t, "[Big Brother]", 1, true) or string.find(t, "[Tank]", 1, true) or e.kind == "tell" or e.kind == "speech" or e.kind == "channel" then
		return
	end
	for line in string.gmatch(t, "[^\r\n]+") do
		if #F.lines < 120 and not require("progress").noise(e.kind, line) then
			table.insert(F.lines, { string.sub(line, 1, 200) })
		end
	end
	F.changed = true
end)
function F.list()
	F.lines, F.changed = {}, true
	reading_list = true
	local ok, why = C.type("/fship list")
	F.lines_at = ok and "/fship list at " .. os.date("%H:%M:%S") or tostring(why)
	task.after(5000, function()
		reading_list = false
		F.changed = true
	end)
end

function F.join(reason)
	if running then
		return
	end
	if C.S.fellow_keyword == "" then
		F.status = "Type the fellowship's name first"
		return
	end
	running = true
	C.spawn("fellow", function()
		local ok, err = pcall(function()
			for attempt = 1, ATTEMPTS do
				if fellowship() ~= nil then
					break
				end
				F.status = string.format("Looking for %s (%d of %d)", C.S.fellow_keyword, attempt, ATTEMPTS)
				found, listing = nil, true
				C.type("/fship list")
				task.sleep(4000)
				listing = false
				if found ~= nil and fellowship() == nil then
					F.status = string.format("Asked %s for %s [%d/%d]", found.leader, found.name, found.now, found.most)
					C.info("Fellowship: " .. F.status)
					F.expect(found.leader, 25)
					C.type("/tell " .. found.leader .. ", xp")
					C.wait_for(function() return fellowship() ~= nil end, 20)
				else
					task.sleep(5000)
				end
			end
			local f = fellowship()
			if f ~= nil then
				F.status = "In " .. tostring(f.name)
			else
				F.status = "No open fellowship named " .. C.S.fellow_keyword .. " took you in"
				next_try = os.time() + AGAIN
			end
		end)
		listing, running = false, false
		if not ok then
			F.status = "Error: " .. tostring(err)
		end
	end)
end

-- Into a fellowship of the players about you, for a kill task done quicker together (Crater Village): each of the
-- nearest players within `within` m is told "xp" in turn (at most `most`, none asked in the last half hour), and
-- answered once one takes you in. `stop()` ends it early. Answers whether you're in a fellowship.
F.asked = {}
F.ASK_AGAIN, F.ASK_WAIT = 1800, 12
function F.ask_nearby(within, most, stop)
	if fellowship() ~= nil then
		return true
	end
	local me = game.player.id
	local ok, list = pcall(function() return game.world:find({ class = "Player", sort = "distance", within = within or 80 }) end)
	local n = 0
	for _, p in ipairs(ok and list or {}) do
		if fellowship() ~= nil or (stop ~= nil and stop()) or n >= (most or 4) then
			break
		end
		local name = p.name
		if p.id ~= me and name ~= nil and name ~= game.player.name and os.time() - (F.asked[name] or -1e9) >= F.ASK_AGAIN then
			F.asked[name] = os.time()
			n = n + 1
			F.status = "Asked " .. name .. " to let you into their fellowship"
			C.info("Fellowship: telling %s \"xp\" to join their fellowship (%d m off).", name, math.floor(p:distance() or 0))
			F.expect(name, F.ASK_WAIT + 5)
			C.type("/tell " .. name .. ", xp")
			C.wait_for(function() return fellowship() ~= nil or (stop ~= nil and stop()) end, F.ASK_WAIT)
		end
	end
	local f = fellowship()
	if f ~= nil then
		F.status = "In " .. tostring(f.name)
		C.info("Fellowship: in %s.", tostring(f.name))
		return true
	end
	if n == 0 then
		C.info("Fellowship: no one about to ask (or everyone asked in the last half hour).")
	else
		C.info("Fellowship: %d asked, no one took you in yet; hunting on alone.", n)
	end
	return false
end

-- Out of a fellowship (at login, when it ends, or since the last try): looked for again.
local out_since = nil
function F.tick()
	local f = fellowship()
	if f ~= nil then
		out_since = nil
		if not running then
			F.status = "In " .. tostring(f.name)
		end
		return
	end
	if require("helpers").on ~= nil then
		return -- (Between two, on the way to help someone.)
	end
	out_since = out_since or os.time()
	if C.S.fellow_auto and C.S.fellow_keyword ~= "" and not running and C.job == nil
		and os.time() - out_since >= math.max(10, C.S.fellow_delay) and os.time() >= next_try then
		F.join("automatic")
	end
end

function F.reset()
	out_since, next_try = nil, 0
end

return F
