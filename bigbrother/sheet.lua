-- A quest's page of the Quest Knowledge Base: everything known of it, put together from its steps (yours, else the script
-- written for it, else those worked out from its write-up), each person, portal, door, item and monster in them where it
-- really goes by: yours, then seen in the game, then the live info, then Big Brother's data. Do It All, Guide Me, Lazy Mode,
-- loops and callouts run those same steps at those same places, so a place set here is where they go. (1 Jan 03:43: "It
-- should be pulling all of the quest information from the knowledge base. Everything we learn about quests, the write ups,
-- the steps, the coordinates of the quest givers, the quest items to collect ... should be feeding into and out from the
-- knowledge base.")
local C = require("core")
local WH, KB = require("where"), require("kb")
local QP = { none = {} }

local function low(s)
	return string.lower(tostring(s or ""))
end
local function trim(s)
	return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end

-- The steps a quest is run by, if they're known yet (worked-out ones are once QP.work has been through): or nil.
function QP.script(title)
	if title == nil then
		return nil
	end
	local sc = require("qscript").find(title)
	if sc == nil then
		pcall(function()
			local SO = require("society")
			local s = SO.mine()
			sc = s ~= nil and require("qscript").find(title, s.name) or nil
		end)
	end
	return sc or require("maker").known_script(title)
end
-- Works a quest's steps out from its write-up, when nobody wrote any. In a task.
function QP.work(title)
	local sc = QP.script(title)
	if sc ~= nil or title == nil or QP.none[title] ~= nil then
		return sc
	end
	local ok, made, why = pcall(require("maker").script, title)
	if ok and made ~= nil then
		return made
	end
	QP.none[title] = tostring(ok and why or made)
	return nil
end

-- Doing one of the Quests tab's quests -----------------------------------------------------------------------
-- One button for both engines (1 Jan: "It makes it easier to understand for the users"): a quest's steps, one after
-- another (qscript.lua), or a kill task hunted till the game's count is done (lazy.lua).

-- A kill task as Lazy Mode takes it, with what the quest's page has for who gives it, who takes it in and where it's hunted.
function QP.dress(e, title)
	local jk = { WH.job_key("quest", title), WH.job_key("daily", e.key) }
	local g, t, h = WH.role(jk, "giver"), WH.role(jk, "turnin"), WH.role(jk, "hunt")
	if g ~= nil and (g.name or "") ~= "" then
		e.who, e.person, e.npc = g.name, g.name, WH.role_place(g, "giver") or e.npc
	elseif e.person ~= nil then
		-- (Seen standing somewhere else than the data has them, or put there by you.)
		e.npc = WH.person_known(e.person) or e.npc
	end
	if t ~= nil and (t.name or "") ~= "" then
		e.turnin = { name = t.name, at = WH.role_place(t, "turnin") }
	end
	e.spot, e.hunts = h ~= nil and WH.role_place(h, "hunt") or e.spot, h ~= nil and h.what or nil
	return e
end
-- Whether a quest is done by its kill count: a kill task nobody wrote steps for, its giver's place known.
function QP.counts(q)
	local SO = require("society")
	local s = SO.mine()
	return q.tags ~= nil and q.tags.kill == true and require("qscript").find(q.title, s and s.name or nil) == nil
		and require("callouts").quest_entry(q).npc ~= nil
end
-- The whole of it; pressed again while it's at it: stopped.
function QP.do_it(q)
	local QS, Z = require("qscript"), require("lazy")
	if Z.on then
		Z.stop()
		return
	end
	local J = require("johnloop")
	if q.title == "Facility Hub Quests" then
		-- (The Facility Hub's wardens: every task of theirs not yet done, in turn.)
		if J.running then
			J.stop()
		else
			C.spawn("john", J.hub)
		end
		return
	elseif QS.running ~= nil then
		if QP.doing == q.title then
			C.say("Stopping %s. Do It goes on from there.", q.title)
			QS.stop()
		else
			C.say("%s is running. Cancel stops it; then Do It.", tostring(QS.running))
		end
		return
	elseif QP.counts(q) then
		local e = require("callouts").quest_entry(q)
		if e.spot == nil then
			C.say("No hunting spot is known for %s: where the monsters are known to be, else where it gets the task. Stand where to hunt and press Save This Spot to set one.", q.title)
		end
		Z.start(require("quests"), e)
		return
	end
	C.spawn("qscript", function()
		QP.doing = q.title
		local fine, err = pcall(require("society").go_quest, q.title, true)
		QP.doing = nil
		if not fine then
			error(err, 0)
		end
	end)
end

-- What a step is about, for the page: { label, kind, name, was, by }.
local ABOUT = {
	talk = { "Talk to", "person" }, give = { "Hand in to", "person" }, collect = { "Collect", "item" }, loot = { "Collect", "item" }, grab = { "Collect", "item" },
	pickup = { "Pick up", "item" }, kill = { "Hunt", "monster" }, clear = { "Hunt", "monster" }, task = { "Hunt", "monster" }, tasks = { "Hunt", "monster" },
	seek = { "Use", "thing" }, sweep = { "Use", "thing" }, round = { "Collect", "item" }, portal = { "Portal", "portal" }, use = { "Use", "thing" }, useon = { "Use", "thing" },
	search = { "Search", "thing" },
}
-- The page's rows after the first four, and each step's place, in words. In a task. `have`: names shown already.
function QP.build(j, have)
	local QS = require("qscript")
	local out = { rows = {}, at = {}, text = "" }
	local sc = QP.script(j.title)
	local seen = {}
	-- (Steps worked out from the game's data say where a thing is, and the trip finds its own way in: that way in, here to
	-- see and to set right.)
	local ways_told, in_block = sc ~= nil and sc.made == true, nil
	for _, st in ipairs(ways_told and sc.steps or {}) do
		ways_told = ways_told and st.op ~= "portal"
	end
	local function way_in(at, i)
		local b = at ~= nil and at.cell ~= nil and at.cell % 0x10000 >= 0x100 and math.floor(at.cell / 0x10000) or nil
		if b == nil or b == in_block then
			return
		end
		in_block = b
		local W = require("world")
		local k = W.ways_into(b)[1]
		local id = k ~= nil and "portal:" .. low(k.name) .. ":" or ""
		if k ~= nil and not seen[id] then
			seen[id] = true
			local now = W.portal_now(k.name, k.to, k.from) or k
			out.rows[#out.rows + 1] = { label = "Portal", kind = "portal", name = k.name, more = "", was = k.from, at = now.from, by = now.by or WH.DATA, place = WH.words(now.from), step = i }
		end
	end
	for i, st in ipairs(sc and sc.steps or {}) do
		C.breathe(4)
		local r = QS.resolve(sc, st) or st
		local s = QS.with_places(sc, i, r, { j.key })
		local round = s.round ~= nil and #s.round or 0
		local at = s.at or (round > 0 and s.round[1]) or nil
		if at ~= nil and at.inside then
			at = nil
			out.at[i] = "in the dungeon"
		else
			out.at[i] = at ~= nil and WH.words(at) .. (round > 1 and string.format(" and %d more", round - 1) or "") or ""
		end
		if ways_told and at ~= nil then
			way_in(at, i)
		end
		local a = ABOUT[st.op]
		local name = a ~= nil and trim(st.op == "give" and s.b or st.op == "useon" and s.b or s.a) or ""
		if name ~= "" then
			local was = QS.thing_was(r)
			local id = a[2] .. ":" .. low(name) .. ":" .. (a[2] == "person" and "" or a[2] == "portal" and "" or WH.words(was))
			if not seen[id] and not (have ~= nil and have[low(name)] and (a[2] == "person" or a[2] == "monster" or a[2] == "item" and have[low(name)] == WH.words(at))) then
				seen[id] = true
				local by = WH.DATA
				if a[2] ~= "person" and a[2] ~= "portal" and WH.thing({ j.key }, name, was) ~= nil or sc.yours then
					by = WH.YOU
				elseif a[2] == "person" then
					by = select(2, WH.person_known(name)) or by
				elseif a[2] == "item" then
					local p, whose = WH.item_spot(name)
					by = p ~= nil and at ~= nil and p.cell == at.cell and p.x == at.x and whose or by
				elseif a[2] == "portal" then
					local now = require("world").portal_now(name, require("world").leads_all(name), r.at)
					by = now ~= nil and now.by or by
				end
				local more = ""
				if st.op == "collect" then
					more = ((s.n or 1) > 1 and " x " .. s.n or "") .. ((s.b or "") ~= "" and " from " .. s.b or "")
				elseif (st.op == "loot" or st.op == "grab") and (s.b or "") ~= "" then
					more = " from " .. s.b
				elseif st.op == "useon" then
					more = ", with " .. tostring(s.a)
				elseif st.op == "give" then
					more = ": " .. tostring(s.a)
				elseif st.op == "kill" and (s.n or 1) > 1 then
					more = " x " .. s.n
				end
				out.rows[#out.rows + 1] = { label = a[1], kind = a[2], name = name, more = more, was = was, at = at, by = at ~= nil and by or nil, place = out.at[i], step = i }
			end
		end
	end
	-- An item, a monster or a portal by itself: where the game's data has it.
	local W = require("world")
	if j.kind == "item" then
		local w = require("maker").what(j.title)
		local it = w ~= nil and w.item or nil
		local function info(label, name, p)
			if #out.rows < 24 then
				out.rows[#out.rows + 1] = { label = label, kind = "info", name = name, more = "", at = p, by = p and WH.DATA or nil, place = p and WH.words(p) or "not set" }
			end
		end
		for _, m in ipairs(it and it.hands or {}) do
			info("Given by", m, (WH.person(m)))
		end
		for k, p in ipairs(it and it.lies or {}) do
			if k <= 4 then
				info("Lies at", j.title, p)
			end
		end
		for k, c in ipairs(it and it.chests or {}) do
			if k <= 4 then
				info("Inside", c.name, c.at)
			end
		end
		for k, m in ipairs(it and it.from or {}) do
			if k <= 6 then
				C.breathe(8)
				info("Carried by", m, (W.best(m, j.title)))
			end
		end
	elseif j.kind == "person" then
		local w = require("maker").what(j.title)
		for _, t in ipairs({ { "Takes", "takes" }, { "Hands out", "hands" } }) do
			for k, x in ipairs(w ~= nil and w.person ~= nil and w.person[t[2]] or {}) do
				if k <= 12 then
					out.rows[#out.rows + 1] = { label = t[1], kind = "info", name = x, more = "", place = "" , by = WH.DATA }
				end
			end
		end
	elseif j.kind == "monster" then
		local p, n = W.best(j.title)
		if p ~= nil then
			out.rows[1] = { label = "Most at", kind = "info", name = j.title, more = string.format("  (%d there)", n), at = p, by = WH.DATA, place = WH.words(p) }
		end
	elseif j.kind == "portal" then
		local to = W.leads_all(j.title)
		local data = require("places").place(j.title, "\tPortal\t")
		local now = W.portal_now(j.title, to, data)
		out.portal = now ~= nil and { at = now.from, by = now.by } or data ~= nil and { at = data, by = WH.DATA } or nil
		if now ~= nil and now.to ~= nil then
			to = now.to
		end
		if to ~= nil then
			out.rows[1] = { label = "Leads to", kind = "info", name = WH.words(to), more = "", at = to, by = WH.DATA, place = WH.words(to) }
		end
	end
	-- The write-up.
	local RQ = require("retail")
	pcall(RQ.load)
	for _, q in ipairs(RQ.list or {}) do
		if q.title == j.title or j.of ~= nil and j.of.retail == q then
			local parts, size = {}, 0
			for _, s in ipairs(RQ.walkthrough(q)) do
				C.breathe(4)
				local t = tostring(s.title) .. "\n" .. tostring(s.text or "")
				if size + #t > 20000 then
					parts[#parts + 1] = string.sub(t, 1, math.max(0, 20000 - size)) .. "\n(the rest is on the Quests tab)"
					break
				end
				size = size + #t
				parts[#parts + 1] = t
			end
			out.text = table.concat(parts, "\n\n")
			break
		end
	end
	return out
end

-- A row's place set, or taken back (`at` nil).
function QP.set_row(j, r, at)
	local d = WH.data()
	if r.kind == "person" then
		if at ~= nil then
			return WH.set_person(r.name, at, WH.YOU)
		end
		WH.forget_person(r.name)
	elseif r.kind == "portal" then
		WH.set_portal(r.name, at)
	elseif r.kind ~= "info" then
		WH.set_thing(j.key, r.name, r.was, at)
	else
		return false
	end
	return d ~= nil
end
-- Where you stand, for a row: the portal's own place when it's in sight by you, the door's likewise; else yours.
function QP.here(r)
	local me = game.player.position
	local at = WH.place(me)
	if r == nil or r.kind ~= "portal" and r.kind ~= "thing" then
		return at
	end
	local P = require("portals")
	local function bare(n)
		return r.kind == "portal" and low(P.short(n)) or low(n)
	end
	local ok, list = pcall(function() return game.world:find({ within = 20, sort = "distance", limit = 30, class = r.kind == "portal" and "Portal" or nil }) end)
	for _, o in ipairs(ok and type(list) == "table" and list or {}) do
		if o.position ~= nil and bare(o.name) == bare(r.name) then
			return WH.place(o.position)
		end
	end
	return at
end

-- For everyone ---------------------------------------------------------------------------------------------
-- What you changed of a quest as lines of the live info file (live/live.txt), for CyberChrist to put right for everyone.
-- Written to a file only when you press the button, and never your notes. In a task.
local function words_at(at)
	return at ~= nil and " @ " .. KB.place_text(at) or ""
end
function QP.lines(j)
	local QS, P, W = require("qscript"), require("portals"), require("world")
	local out = {}
	local title = string.match(j.key, "^%a+:(.+)$") or j.title
	local key = j.key
	local job = WH.job(j.key) or {}
	local function know(field, v)
		out[#out + 1] = string.format("know %s :: %s = %s", key, field, v)
	end
	if string.find(key, "^quest:") or string.find(key, "^daily:") then
		for _, role in ipairs({ "giver", "turnin" }) do
			local r = job[role]
			if r ~= nil and r.by == WH.YOU and (r.name or "") ~= "" then
				know(role, r.name .. words_at(r.at))
			end
		end
		for _, role in ipairs({ "hunt", "collect" }) do
			local r = job[role]
			local s = r ~= nil and r.spots ~= nil and r.spots[#r.spots] or nil
			if s ~= nil and s.by == WH.YOU then
				know(role, (r.what or "") .. words_at(s.at))
			end
		end
		for _, f in ipairs({ "level", "enl", "hours", "reward", "note" }) do
			if job.facts ~= nil and job.facts[f] ~= nil then
				know(f, tostring(job.facts[f]))
			end
		end
	end
	local sc = QP.script(j.title)
	if sc ~= nil and (sc.yours or job.things ~= nil) then
		local lines = {}
		for i, st in ipairs(sc.steps) do
			C.breathe(3)
			local line = KB.full_line(st)
			local nm, was = QS.thing_of(st), QS.thing_was(st)
			local t = nm ~= nil and WH.thing({ j.key }, nm, was) or nil
			if t ~= nil then
				local bare, hint = string.match(line, "^(.-)(%s+~~%s+.*)$")
				line = (string.match(bare or line, "^(.-)%s+@%s") or bare or line) .. words_at(t) .. (hint or "")
			end
			lines[i] = line
		end
		out[#out + 1] = string.format("know quest:%s :: steps = %s", string.match(j.title, "^(.-) / ") and j.title or title, table.concat(lines, " || ") .. (#lines == 1 and " || " or ""))
	end
	local named = {}
	local function portal(name, at)
		if at ~= nil and not named[low(name)] then
			named[low(name)] = true
			out[#out + 1] = "portal " .. P.line({ name = name, from = at, to = W.leads_all(name) })
		end
	end
	local function person(name)
		local at, by = WH.person_known(name)
		if at ~= nil and by == WH.YOU and not named["npc " .. low(name)] then
			named["npc " .. low(name)] = true
			out[#out + 1] = "npc " .. name .. " = " .. KB.place_text(at)
		end
	end
	if j.kind == "person" then
		person(j.title)
	elseif j.kind == "portal" then
		portal(j.title, WH.portal_spot(j.title))
	end
	for _, st in ipairs(sc and sc.steps or {}) do
		if st.op == "portal" then
			local now = W.portal_now(st.a, W.leads_all(st.a), st.at)
			-- (Seen elsewhere than the game has it counts too: that's a find.)
			if now ~= nil and (now.by == WH.YOU or now.moved and now.by == WH.SEEN) then
				portal(now.name, now.from)
			end
		elseif st.op == "talk" then
			person(st.a)
		elseif st.op == "give" then
			person(st.b)
		end
	end
	return out
end
QP.FILE = "quest-fixes.txt"
local written, order = {}, {}
function QP.export(j)
	local lines = QP.lines(j)
	if #lines == 0 then
		return QP.FILE, 0
	end
	if written[j.key] == nil then
		order[#order + 1] = j.key
	end
	written[j.key] = "# " .. tostring(j.label) .. "\n" .. table.concat(lines, "\n")
	local out = {}
	for i, k in ipairs(order) do
		out[i] = written[k]
	end
	files.save_data(QP.FILE, table.concat(out, "\n") .. "\n")
	return QP.FILE, #lines
end
return QP
