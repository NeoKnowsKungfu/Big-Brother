-- Spend XP: your unassigned experience put where you say, by how much each thing matters to you. (29 Dec 11:10: UtilityBelt's
-- AutoXp for Decal.) Pyreal lets a plugin raise anything only in the 30 seconds after your own click, so it's a button, not
-- something it does by itself: each press spends for up to 28 seconds.
--
-- What to raise next: the least experience for what it's worth to you (its cost divided by its number), over and over. An
-- attribute's and a vital's cost the game says; a skill's isn't given, so it's what the last raise of it took.

local C = require("core")
local XS = { changed = true, status = "", running = false }
XS.SECS, XS.MOST = 28, 400
XS.ATTR = { "Strength", "Endurance", "Coordination", "Quickness", "Focus", "Self" }
XS.VITAL = { "Health", "Stamina", "Mana" }

-- Everything that can be raised: { name, kind, id, cost, base }.
function XS.things()
	local out = {}
	for _, a in ipairs(game.player.attributes or {}) do
		out[#out + 1] = { name = string.upper(string.sub(tostring(a.name), 1, 1)) .. string.sub(tostring(a.name), 2), kind = "attribute", id = a.id, cost = tonumber(a.cost), base = a.base }
	end
	for _, v in ipairs(game.player.vital_stats or {}) do
		out[#out + 1] = { name = "Max " .. string.upper(string.sub(tostring(v.name), 1, 1)) .. string.sub(tostring(v.name), 2), kind = "vital", id = v.id, cost = tonumber(v.cost), base = v.base }
	end
	for _, s in ipairs(game.player.skills or {}) do
		if s.name ~= nil and (s.training == "trained" or s.training == "specialized") then
			out[#out + 1] = { name = s.name, kind = "skill", id = s.id, base = s.base, spec = s.training == "specialized" }
		end
	end
	return out
end
function XS.weights()
	C.S.xp_weights = type(C.S.xp_weights) == "table" and C.S.xp_weights or {}
	return C.S.xp_weights
end
function XS.names()
	local out = {}
	for i, t in ipairs(XS.things()) do
		out[i] = t.name
	end
	return #out > 0 and out or { "-" }
end
-- Numbers to start from, by what you have specialized and trained.
local FIGHT = { ["War Magic"] = { "Focus", "Self" }, ["Void Magic"] = { "Focus", "Self" }, ["Heavy Weapons"] = { "Strength", "Coordination" },
	["Light Weapons"] = { "Strength", "Coordination" }, ["Finesse Weapons"] = { "Coordination", "Quickness" }, ["Two Handed Combat"] = { "Strength", "Coordination" },
	["Missile Weapons"] = { "Coordination" }, ["Summoning"] = { "Endurance", "Self" } }
function XS.suggest()
	local w = {}
	local things = XS.things()
	for _, t in ipairs(things) do
		if t.kind == "skill" then
			local defense = string.find(t.name, "Defense", 1, true) ~= nil
			if FIGHT[t.name] ~= nil then
				w[t.name] = t.spec and 10 or 4
				for _, a in ipairs(FIGHT[t.name]) do
					w[a] = math.max(w[a] or 0, t.spec and 6 or 2)
				end
			elseif defense then
				w[t.name] = t.spec and 8 or 6
			elseif t.spec then
				w[t.name] = 5
			elseif t.name == "Life Magic" or t.name == "Creature Enchantment" or t.name == "Item Enchantment" or t.name == "Mana Conversion" then
				w[t.name] = 3
			end
		end
	end
	w["Endurance"] = math.max(w["Endurance"] or 0, 4)
	w["Max Health"] = 6
	C.S.xp_weights = w
	C.save()
	XS.changed = true
end
function XS.set(name, n)
	n = math.max(0, math.min(10, math.floor(tonumber(n) or 0)))
	XS.weights()[name] = n > 0 and n or nil
	C.save()
	XS.changed = true
end

-- Costs of skills as last paid, by name; and what won't go higher (or was refused).
XS.paid, XS.shut = {}, {}
-- What to raise next with `have` to spend: the thing, or nil and why.
function XS.next(have)
	local best, score, wanted = nil, nil, false
	for _, t in ipairs(XS.things()) do
		local w = tonumber(XS.weights()[t.name]) or 0
		if w > 0 then
			wanted = true
			local cost = t.cost or XS.paid[t.name]
			if not XS.shut[t.name] and cost ~= 0 and (cost == nil or cost <= have) then
				-- (A skill not raised yet: tried first, to learn its cost.)
				local s = cost ~= nil and cost / w or -w
				if score == nil or s < score then
					best, score = t, s
				end
			end
		end
	end
	if best == nil then
		return nil, wanted and "nothing you gave a number to can be raised with what's left" or "give something a number first (or press Suggest)"
	end
	return best
end
local function unassigned()
	local x = game.player.xp
	return x ~= nil and tonumber(x.unassigned) or 0
end
-- Spends, inside a task begun by your click. Answers what was raised: { name = times }, spent, why it stopped.
function XS.spend()
	local keep = math.max(0, (tonumber(C.S.xp_keep) or 0) * 1e6)
	local start, raised, spent, n, why = os.clock(), {}, 0, 0, nil
	XS.shut = {}
	while true do
		if XS.stop or C.cancelled then
			why = "stopped"
			break
		elseif os.clock() - start >= XS.SECS or n >= XS.MOST then
			why = "that's this press's half minute; press it again for more"
			break
		end
		local have = unassigned() - keep
		local t, no = XS.next(have)
		if t == nil or have <= 0 then
			why = have <= 0 and (keep > 0 and "down to what you keep back" or "nothing left to spend") or no
			break
		end
		local before = unassigned()
		local fn = t.kind == "attribute" and character.raise_attribute or t.kind == "vital" and character.raise_vital or character.raise_skill
		local called, p = pcall(fn, t.id)
		local ok, err = false, p
		if called then
			ok, err = pawait(p)
		end
		if ok then
			C.wait_for(function() return unassigned() ~= before end, 2)
			local cost = before - unassigned()
			if cost > 0 then
				spent = spent + cost
				if t.kind == "skill" then
					XS.paid[t.name] = cost
				end
			end
			raised[t.name], n = (raised[t.name] or 0) + 1, n + 1
			XS.status = string.format("Raising: %d so far...", n)
			XS.changed = true
		else
			if string.find(string.lower(tostring(err)), "activation", 1, true) or string.find(string.lower(tostring(err)), "gesture", 1, true) then
				why = "Pyreal wants another click; press it again for more"
				break
			end
			-- (At its most, or refused: not again this time.)
			XS.shut[t.name] = true
		end
	end
	return raised, spent, why, n
end
function XS.go()
	if XS.running then
		XS.stop = true
		return
	end
	XS.running, XS.stop = true, false
	C.spawn("spend xp", function()
		local ok, raised, spent, why, n = pcall(XS.spend)
		XS.running = false
		if not ok then
			XS.status = "Stopped: " .. tostring(raised)
		else
			local l = {}
			for name, k in pairs(raised) do
				l[#l + 1] = string.format("%s +%d", name, k)
			end
			table.sort(l)
			XS.status = string.format("%s: %s XP spent. %s%s.", #l > 0 and table.concat(l, ", ") or "Nothing raised", require("progress").short(spent),
				string.upper(string.sub(why, 1, 1)), string.sub(why, 2))
		end
		C.say("Spend XP: %s", XS.status)
		XS.changed = true
	end)
end
function XS.rows()
	local rows, list = {}, {}
	for _, t in ipairs(XS.things()) do
		local w = tonumber(XS.weights()[t.name]) or 0
		if w > 0 then
			list[#list + 1] = { t, w }
		end
	end
	C.sort(list, function(a, b)
		if a[2] ~= b[2] then
			return a[2] > b[2]
		end
		return a[1].name < b[1].name
	end)
	for i, x in ipairs(list) do
		local cost = x[1].cost or XS.paid[x[1].name]
		rows[i] = { x[1].name, tostring(x[2]), tostring(x[1].base or "?"), cost == 0 and "at its most" or cost ~= nil and require("progress").short(cost) or "known once raised" }
	end
	return rows
end
return XS
