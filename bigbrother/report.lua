-- Collect Logs (Settings, Bugs? Contact Me!): one file with what is needed to find a problem: versions, the
-- character, Tank's state and settings, Big Brother's settings, the errors, what Big Brother and Tank said,
-- and the last of chat (not tells).

local C = require("core")
local T = require("tank")
local Rp = {}

local CHAT = {}
C.on("chat.line", function(e)
	if e.kind == "tell" then
		return
	end
	CHAT[#CHAT + 1] = os.date("%H:%M:%S ") .. "[" .. tostring(e.kind) .. "] " .. string.sub(tostring(e.text), 1, 300)
	if #CHAT > 300 then
		table.remove(CHAT, 1)
	end
end)

-- A value in a line: tables shortly.
local function show(v, depth, whole)
	depth = depth or 0
	if type(v) ~= "table" then
		return tostring(v)
	end
	if depth >= 2 then
		local n = 0
		for _ in pairs(v) do
			n = n + 1
		end
		return "{" .. n .. " entries}"
	end
	local keys = {}
	for k in pairs(v) do
		keys[#keys + 1] = k
	end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	local parts = {}
	for i, k in ipairs(keys) do
		if i > 40 and not whole then
			parts[#parts + 1] = "... " .. (#keys - 40) .. " more"
			break
		end
		parts[#parts + 1] = tostring(k) .. "=" .. show(v[k], depth + 1)
	end
	local s = "{" .. table.concat(parts, ", ") .. "}"
	return (#s > 600 and not whole) and (string.sub(s, 1, 600) .. "...}") or s
end

-- Writes the report; inside a task. Answers what to tell the player.
function Rp.collect()
	C.say("Collecting logs...")
	local out = {}
	local function add(line)
		out[#out + 1] = line
	end
	local function head(t)
		add("")
		add("=== " .. t .. " ===")
	end
	local p = game.player
	add("Big Brother report, " .. os.date("%Y-%m-%d %H:%M:%S"))
	add("Big Brother " .. C.VERSION .. ", with Tank " .. C.TANK_VERSION .. " (shipped)")
	add(require("memory").words())
	add(string.format("Character: %s, level %s; in world: %s; debug mode: %s", tostring(p.name), tostring(p.level), tostring(C.in_world()), tostring(C.S.debug == true)))
	local pos = p.coords
	add("Where: " .. (pos and string.format("%.1f, %.1f", pos.y or 0, pos.x or 0) or "?") .. (p.outside == false and " (indoors)" or ""))
	add("Busy with: " .. tostring(C.job) .. "; restock: " .. tostring(require("restock").status) .. "; bank: " .. tostring(require("restock").bank_status))
	-- The time budget at a glance: Big Brother's three slowest steps (the full list is further down) and how
	-- often Pyreal cut either plugin off. On a slower PC this line says where to look first.
	do
		local slow, overs = {}, 0
		for name, tm in pairs(C.timing or {}) do
			slow[#slow + 1] = { name = name, t = tm }
			overs = overs + (tm.over or 0)
		end
		table.sort(slow, function(a, b) return a.t.max > b.t.max end)
		local parts = {}
		for i = 1, math.min(3, #slow) do
			parts[#parts + 1] = string.format("%s %.2f ms", slow[i].name, slow[i].t.max)
		end
		add(string.format("Time budget: Gentle Mode %s; Big Brother cut off %d times; slowest steps: %s", C.gentle_now and "on" or "off",
			overs, #parts > 0 and table.concat(parts, ", ") or "none timed"))
	end
	task.sleep(0)

	head("Hunting engine")
	do
		local R = require("rynth")
		add(string.format("Engine: %s (chosen: %s); Big Brother's mode for it: %s%s", R.name(), tostring(C.S.engine or R.TANK), tostring(R.mode), R.paused and ", paused" or ""))
		if R.available() then
			add("RynthAI: " .. R.describe())
			-- Its heal lines as it has them (Stamina to Health's among them, which a plugin can't set).
			pcall(function()
				local st = automation.state("vitals")
				local set = type(st) == "table" and st.settings or nil
				-- (Pyreal gives them as a line of text.)
				if type(set) == "string" and set ~= "" then
					add("RynthAI's heal settings: " .. set)
				elseif type(set) == "table" then
					local keys = {}
					for k in pairs(set) do
						keys[#keys + 1] = k
					end
					table.sort(keys)
					local bits = {}
					for _, k in ipairs(keys) do
						bits[#bits + 1] = k .. "=" .. tostring(set[k])
					end
					add("RynthAI's heal settings: " .. table.concat(bits, ", "))
				end
			end)
			add("Vitals first (Big Brother's own actions held): " .. tostring(C.vitals_hold(true) or "nothing held now"))
		end
	end
	head("Combat mode")
	pcall(function() add(require("stance").describe()) end)
	head("Summoning")
	pcall(function() add(require("summon").describe()) end)
	head("Slide casting")
	pcall(function()
		local SL = require("slide")
		add((C.S.slide_on and "On. " or "Off. ") .. SL.summary())
		for _, l in ipairs(SL.lines) do
			add(l)
		end
	end)
	head("Group boss (Uber Bellas): what the last run met and heard")
	pcall(function()
		local UB = require("uber")
		for _, l in ipairs(#UB.story > 0 and UB.story or C.S.uber_story ~= nil and #C.S.uber_story > 0 and C.S.uber_story or { "No run yet." }) do
			add(l)
		end
	end)
	head("Idle watchdog")
	pcall(function() add(require("idle").describe()) end)
	pcall(function() add(require("hot").describe()) end)
	pcall(function()
		local n = require("way").notes
		if #n > 0 then
			add("")
			add("=== The way through dungeons, the last " .. #n .. " notes ===")
			for _, l in ipairs(n) do
				add(l)
			end
		end
	end)
	head("Debuffs")
	pcall(function() add(require("debuff").describe()) end)
	head("Big Brother Mode")
	pcall(function() add(require("guardian").status) end)
	head("Conquest augmentations: what the server answered")
	pcall(function()
		for _, l in ipairs(require("augs").raw or {}) do
			add(tostring(l))
		end
	end)
	head("Loops and hand-ins")
	pcall(function() add(require("loops").describe()) end)
	head("What Big Brother learned (quests and loops)")
	pcall(function()
		for _, l in ipairs(require("learn").describe()) do
			add(l)
		end
	end)
	head("Telemetry")
	pcall(function() add(require("telemetry").describe()) end)
	head("Anchored hunting")
	pcall(function() add(require("anchor").describe()) end)
	head("Tank")
	add("As Big Brother last heard: " .. show(C.tank))
	local ok, log = T.ask("bb_log", { lines = 200 })
	if ok and type(log) == "table" then
		-- How often Pyreal cut Tank off in its kept lines (it says so in its log).
		local cut = 0
		for _, l in ipairs(log.log or {}) do
			if string.find(tostring(l), "past its time budget", 1, true) or string.find(tostring(l), "past Pyreal's time budget", 1, true) then
				cut = cut + 1
			end
		end
		add(string.format("Tank cut off by Pyreal's time budget: %d times in the lines below", cut))
		add(string.format("State %s; running %s; paused %s; loot profile %s; route %s; meta %s", tostring(log.state), tostring(log.running),
			tostring(log.paused), tostring(log.profile), tostring(log.route), tostring(log.meta)))
		add("Tank's whole kept log was also written to Tank's data folder: " .. tostring(log.file))
	else
		add("Tank did not answer: " .. tostring(log))
	end
	-- All of them: a cut-off list hid the setting that mattered.
	add("Tank's settings as Big Brother shows them: " .. show(T.values, 0, true))
	local far = (tonumber(T.values.AttackDistance) or 0) * 240
	if far > T.FAR then
		add(string.format("Watch out: attack range %d m (over %d m pulls: far monsters are targets, and walked to when out of sight).", math.floor(far + 0.5), T.FAR))
	end
	task.sleep(0)

	head("Big Brother's settings")
	local keys = {}
	for k in pairs(C.S) do
		keys[#keys + 1] = k
	end
	table.sort(keys)
	-- (Places a player saved are theirs: only how many.)
	local PRIVATE = { my_spots = true, places = true, spot_hunts = true, my_places = true }
	for _, k in ipairs(keys) do
		if PRIVATE[k] and type(C.S[k]) == "table" then
			local n = 0
			for _ in pairs(C.S[k]) do
				n = n + 1
			end
			add(k .. " = " .. n .. " of the player's own (left out)")
		else
			add(k .. " = " .. show(C.S[k]))
		end
	end
	task.sleep(0)

	head("What Big Brother sees")
	local function try_add(name, fn)
		local good, v = pcall(fn)
		add(name .. ": " .. (good and tostring(v) or ("(error) " .. tostring(v))))
	end
	try_add("Loot file", function() return require("loot").status() end)
	try_add("Never Loot", function() return require("loot").never_summary() end)
	try_add("Loot ticks saved since login", function()
		local s = require("loot").saves
		return #s == 0 and "none" or "\n  " .. table.concat(s, "\n  ")
	end)
	try_add("Monsters learned", function()
		local n, l = 0, {}
		for _, m in pairs(require("bestiary").book or {}) do
			n = n + 1
			if #l < 12 then
				l[#l + 1] = string.format("%s (level %s; %s; %d kills)", m.name, tostring(m.level or "?"), require("bestiary").words(m), m.kills or 0)
			end
		end
		return n .. (n > 0 and "\n  " .. table.concat(l, "\n  ") or "")
	end)
	try_add("Meta", function() return require("metas").status() end)
	try_add("Fellowship", function() return require("fellow").status end)
	try_add("Buffing others", function() return require("buffs").status end)
	try_add("Lazy Mode", function() local Z = require("lazy") return tostring(Z.on) .. ", " .. tostring(Z.status) end)
	try_add("Portals learned", function()
		local P = require("portals")
		local f = P.from_pyreal or {}
		return string.format("%d (%d of them from Pyreal's own store, and where %d of Big Brother's own lead)", #P.list(), f.added or 0, f.filled or 0)
	end)
	try_add("Gear Builder", function() return require("gear").summary() end)
	try_add("Dailies", function()
		local parts = {}
		for i, e in ipairs(require("quests").list()) do
			if i > 40 then
				break
			end
			parts[#parts + 1] = e.name .. ": " .. tostring(e.status)
		end
		return table.concat(parts, "; ")
	end)
	try_add("Packs", function()
		local parts = {}
		for _, k in ipairs(game.inventory.packs()) do
			parts[#parts + 1] = string.format("%s %d/%d", tostring(k.name), k.used or 0, k.capacity or 0)
		end
		return table.concat(parts, ", ")
	end)
	task.sleep(0)

	head("What Conquest has moved, as Big Brother has seen it (lines for the live info file)")
	do
		local good, text, n = pcall(function() return require("moved").text() end)
		add(good and ((n or 0) > 0 and text or "Nothing seen yet.") or "(error) " .. tostring(text))
	end
	task.sleep(0)

	head("Portals learned")
	for _, k in ipairs(require("portals").list()) do
		add(require("portals").line(k))
	end
	task.sleep(0)

	-- How close each step came to Pyreal's 4 ms an entry, slowest first.
	local timing = {}
	for name, tm in pairs(C.timing or {}) do
		timing[#timing + 1] = { name = name, t = tm }
	end
	table.sort(timing, function(a, b) return a.t.max > b.t.max end)
	head("Time budget (Pyreal allows 4 ms an entry; Gentle Mode " .. (C.gentle_now and "on" or "off") .. ")")
	if #timing == 0 then
		add("No timings: this Pyreal doesn't say how much of the budget is left (needs 0.5.0-preview.2 or newer).")
	end
	for i, e in ipairs(timing) do
		if i > 40 then
			break
		end
		add(string.format("%-40s most %.2f ms   runs %d   over 3 ms %d   over the budget %d", e.name, e.t.max, e.t.n, e.t.near, e.t.over or 0))
	end
	head("Errors in Big Brother (" .. #C.errors .. ")")
	for _, e in ipairs(C.errors) do
		add(e)
	end
	if ok and type(log) == "table" then
		head("Errors in Tank (" .. #(log.errors or {}) .. ")")
		for _, e in ipairs(log.errors or {}) do
			add(tostring(e))
		end
	end

	head("What Big Brother said, the last " .. #C.lines .. " lines ((quiet) ones only show in Debug mode)")
	for _, l in ipairs(C.lines) do
		add(l)
	end
	task.sleep(0)
	if ok and type(log) == "table" then
		head("Tank's log, the last " .. #(log.log or {}) .. " lines")
		for _, l in ipairs(log.log or {}) do
			add(tostring(l))
		end
	end
	head("DAFUQ: the last death")
	for _, l in ipairs(require("dafuq").text(1)) do
		add(l)
	end
	add("")
	head("Chat, the last " .. #CHAT .. " lines (tells left out)")
	for _, l in ipairs(CHAT) do
		add(l)
	end
	task.sleep(0)

	local who = string.gsub(tostring(p.name), "[^%w]", "")
	local name = "big-brother-report-" .. who .. "-" .. os.date("%Y%m%d-%H%M") .. ".txt"
	files.save_data(name, table.concat(out, "\n") .. "\n")
	-- (The report's done: the long log after it, by itself, so nothing that goes wrong there looks like there's no report.)
	if C.S.long_log == true then
		local stamp = os.date("%Y%m%d-%H%M")
		C.spawn("long log", function()
			task.sleep(500)
			local good, long = pcall(require("longlog").export, who, stamp)
			if good and #long > 0 then
				C.say("The long log is there too, in %d file%s: big-brother-long-log-%s-%s-1.txt%s.", #long, #long == 1 and "" or "s", who, stamp, #long > 1 and " to -" .. #long .. ".txt" or "")
			elseif not good then
				C.say("The long log couldn't be written (%s). The report is fine without it.", tostring(long))
			end
		end)
	end
	return string.format("Logs collected in %s, in %%APPDATA%%\\Pyreal\\plugin-data\\com.cyberchrist.bigbrother. Send it to CyberChrist on Discord%s.", name,
		ok and type(log) == "table" and (", with " .. tostring(log.file) .. " from ...\\plugin-data\\com.cyberchrist.tank") or "")
end

return Rp
