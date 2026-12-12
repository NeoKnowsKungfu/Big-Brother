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
		if #F.lines < 120 then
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
