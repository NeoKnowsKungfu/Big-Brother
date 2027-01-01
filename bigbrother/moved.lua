-- What Conquest has moved: portals and people Big Brother has seen somewhere else than the game's own data has them, or a
-- portal standing where the data has another. (1 Jan: "I need to be able to update this for anyone else that uses BB ...
-- Same thing with anyone else that uses BB and finds these exact same things".)
--
-- Written as the lines of the live info file (live/live.txt), so what one player finds can be put right for everyone with
-- no new version. Only what Big Brother saw itself: never a place a player set, a note, or who found it. Nothing is sent:
-- it's in Collect Logs, and in a file by the Export What's Moved button, for the player to pass on.
local C = require("core")
local P, W = require("portals"), require("world")
local MV = {}

local function low(s)
	return string.lower(tostring(s or ""))
end
-- Names that stand all over the world, and say nothing.
local COMMON = { ["surface"] = true, ["surface exit"] = true, ["exit"] = true, ["town network"] = true, ["marketplace of dereth"] = true }
local function gap(a, b)
	if P.block(a) ~= P.block(b) then
		return math.huge
	end
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end
-- The portals: { line for live.txt, why }. In a task.
function MV.portals()
	local out = {}
	-- The data's portals by where they stand.
	local at = {}
	for _, e in ipairs(W.all_portals()) do
		C.breathe(0.5)
		local b = P.block(e.from)
		at[b] = at[b] or {}
		table.insert(at[b], e)
	end
	for _, k in ipairs(P.list()) do
		C.breathe(1)
		local name = low(P.short(k.name))
		if not k.seed and k.from ~= nil and k.from.cell ~= nil and k.from.x ~= nil and not COMMON[name] then
			local why, same = nil, false
			for _, e in ipairs(at[P.block(k.from)] or {}) do
				if gap(e.from, k.from) < 5 then
					if low(P.short(e.name)) == name or k.to ~= nil and k.to.cell ~= nil and P.block(k.to) == e.b then
						same = true
					else
						why = "stands where the game's data has " .. e.name
					end
				end
			end
			if not same and why == nil then
				local known = W.portal_named(k.name)
				if #known == 0 then
					known = W.portal_named(P.short(k.name))
				end
				local near = false
				for _, e in ipairs(known) do
					near = near or gap(e.from, k.from) < 30
				end
				if #known > 0 and not near then
					why = "moved, or a second one: the game's data has it elsewhere"
				end
			end
			if why ~= nil and not same then
				out[#out + 1] = { line = "portal " .. P.line(k), why = k.name .. " " .. why }
			end
		end
	end
	return out
end
-- The people. In a task.
function MV.people()
	local out = {}
	local WH = require("where")
	local text = nil
	for _, p in pairs(WH.data().people or {}) do
		C.breathe(1)
		if p.by == WH.SEEN and type(p.at) == "table" and p.at.cell ~= nil and p.at.x ~= nil and (p.name or "") ~= "" then
			if text == nil then
				C.breathe(math.huge)
				text = require("places").text() or ""
				C.breathe(math.huge)
			end
			local i, found, near = 1, 0, false
			local look = "\n" .. low(p.name) .. "\t"
			while found < 12 do
				local a, b = string.find(text, look, i, true)
				C.breathe(0.5)
				if a == nil then
					break
				end
				local cell, x, y = string.match(string.sub(text, b + 1, (string.find(text, "\n", b + 1, true) or #text + 1) - 1), "\t(%d+) (%S+) (%S+) %S+\t")
				if cell ~= nil then
					found = found + 1
					near = near or gap({ cell = tonumber(cell), x = tonumber(x), y = tonumber(y) }, p.at) < 60
				end
				i = b
			end
			if found > 0 and not near then
				out[#out + 1] = { line = string.format("npc %s = 0x%08X %.2f %.2f %.2f", p.name, p.at.cell, p.at.x, p.at.y, p.at.z or 0),
					why = p.name .. " seen elsewhere than the game's data has them" }
			end
		end
	end
	return out
end
-- All of it as text, and how many. In a task.
function MV.text()
	local out, n = {}, 0
	for _, list in ipairs({ MV.portals(), MV.people() }) do
		C.sort(list, function(a, b) return a.line < b.line end)
		for _, e in ipairs(list) do
			n = n + 1
			out[#out + 1] = "# " .. e.why
			out[#out + 1] = e.line
		end
	end
	return table.concat(out, "\n"), n
end
MV.FILE = "moved-on-conquest.txt"
function MV.export()
	local text, n = MV.text()
	if n > 0 then
		files.save_data(MV.FILE, text .. "\n")
	end
	return MV.FILE, n
end
return MV
