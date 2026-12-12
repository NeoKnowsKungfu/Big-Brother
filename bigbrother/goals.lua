-- Skill Goals (Conquest tab): a skill and the number it should reach (an item's Arcane Lore, say), what the
-- character has now, and every way there is to close the gap, each marked as had or not.

local C = require("core")
local K = { skill = "Arcane Lore", target = nil }

-- How a skill comes from attributes (retail formulas): each { attribute, share }.
local FORMULA = {
	["Arcane Lore"] = { { "focus", 1 / 3 } },
	["War Magic"] = { { "focus", 1 / 4 }, { "self", 1 / 4 } }, ["Void Magic"] = { { "focus", 1 / 4 }, { "self", 1 / 4 } },
	["Life Magic"] = { { "focus", 1 / 4 }, { "self", 1 / 4 } }, ["Creature Enchantment"] = { { "focus", 1 / 4 }, { "self", 1 / 4 } },
	["Item Enchantment"] = { { "focus", 1 / 4 }, { "self", 1 / 4 } }, ["Mana Conversion"] = { { "focus", 1 / 6 }, { "self", 1 / 6 } },
}
local ATTR = { focus = "Focus", self = "Self", strength = "Strength", endurance = "Endurance", coordination = "Coordination", quickness = "Quickness" }
-- The buff spell that raises a skill, where its name is known (the level 8 is the most).
local BUFF = { ["Arcane Lore"] = "Arcane Enlightenment" }
-- An attribute incantation, and a Legendary cantrip, as Conquest's read (the bracelet's: +45 Strength; Legendary +35).
local INCANTATION, LEGENDARY = 45, 35

local function skills()
	local out = {}
	for _, sk in ipairs(game.player.skills or {}) do
		if sk.name ~= nil then
			out[sk.name] = sk
		end
	end
	return out
end
local function attr(name)
	for _, a in ipairs(game.player.attributes or {}) do
		if string.lower(tostring(a.name)) == name then
			return a
		end
	end
	return nil
end
local function enchanted(words)
	for _, e in ipairs(game.player.enchantments or {}) do
		if string.find(string.lower(e.name or ""), string.lower(words), 1, true) then
			return true
		end
	end
	return false
end

-- The trained skills, for the choice; the one chosen always among them.
function K.names()
	local out, have = {}, false
	for _, sk in ipairs(game.player.skills or {}) do
		if sk.name ~= nil and sk.training ~= "untrained" then
			out[#out + 1] = sk.name
			have = have or sk.name == K.skill
		end
	end
	table.sort(out)
	if not have then
		table.insert(out, 1, K.skill)
	end
	return out
end

-- The heading, and the rows: { way, what it gives, where you stand }.
function K.rows()
	local all = skills()
	local name = K.skill
	local sk = all[name]
	local now = sk and (sk.current or sk.base) or 0
	local base = sk and sk.base or 0
	local training = sk and sk.training or "untrained"
	local target = K.target or now
	local short = target - now
	local rows, quick = {}, 0
	local function row(way, gives, status)
		rows[#rows + 1] = { way, gives, status }
	end
	row("Training", training == "specialized" and "done" or "specialize it at the Shrine of Knowledge (Marketplace). Out of specialized credits? The Spirit Keeper's Totem of Specialized Skill raises the limit (125 coins, then luminance)",
		training == "specialized" and "Specialized" or training == "trained" and "Trained" or "Untrained: train it first")
	local xp = game.player.xp
	row("Experience: hold quests until you enlighten", "Ice Giant task 1.75B, Oubliette 1.1B, Falatacot 500M, Darshmaul 450M... (ConQUESTS lists them)", "-")
	row("Quest bonus", "a permanent XP multiplier: run cheap quests; /bonus shows yours", "-")
	row("Experience", "raise its base; +1 a point", string.format("base %d%s", base, xp and xp.unassigned and xp.unassigned > 0
		and string.format(", %s unassigned XP", require("progress").short(xp.unassigned)) or ""))
	for _, f in ipairs(FORMULA[name] or {}) do
		local a = attr(f[1])
		local per = math.floor(1 / f[2] + 0.5)
		local an = ATTR[f[1]]
		row("Raise " .. an, string.format("every %d %s is +1", per, an), a and string.format("%s %d (base %d)", an, a.current or 0, a.base or 0) or "?")
		local on = enchanted(an .. " Self")
		local gives = math.floor(INCANTATION * f[2])
		row(an .. " buff (Incantation of " .. an .. " Self)", string.format("+%d %s = +%d", INCANTATION, an, gives), on and "On" or "Not on")
		if not on then
			quick = quick + gives
		end
	end
	if BUFF[name] ~= nil then
		local on = enchanted(BUFF[name])
		row(BUFF[name] .. " buff", "the level 8 is the largest single boost", on and "On" or "Not on")
	else
		row("Its buff", "the level 8 skill buff (a buffbot or your own Creature Enchantment)", "-")
	end
	local GB = require("gear")
	local words = GB.CANTRIP[name]
	if words ~= nil then
		local worn = nil
		if GB.worn ~= nil then
			worn = false
			for _, it in ipairs(GB.worn) do
				for _, sp in ipairs(it.spells) do
					worn = worn or string.find(sp, "^Legendary .*" .. words) ~= nil
				end
			end
		end
		row("Legendary " .. name .. " cantrip in your gear", string.format("+%d", LEGENDARY),
			worn == nil and "Read Character in the Gear Builder to see" or worn and "Worn" or "Not worn")
		if worn == false then
			quick = quick + LEGENDARY
		end
	end
	for _, f in ipairs(FORMULA[name] or {}) do
		row("Legendary " .. ATTR[f[1]] .. " cantrip", string.format("+%d %s = +%d", LEGENDARY, ATTR[f[1]], math.floor(LEGENDARY * f[2])), "Gear Builder lists it")
	end
	local jack = false
	for k in pairs(game.player.augmentations or {}) do
		jack = jack or string.find(string.lower(tostring(k)), "jack", 1, true) ~= nil
	end
	row("Jack of All Trades augmentation", "+5 to all skills", jack and "Have it" or "Not yet")
	if not jack then
		quick = quick + 5
	end
	local enl = require("progress").values["Enlightenment"]
	-- Conquest's wiki: by ENL 100, +100 to all skills and to all six attributes, for every character on the account.
	row("Enlightenment", string.format("+1 to all skills and +1 to all attributes each time%s", FORMULA[name] and " (the attributes add a little more here)" or ""),
		enl and ("ENL " .. enl) or "press Balance on Bank to read it")
	if name == "Arcane Lore" then
		row("Trapped Virindi Essence (Gearcrafting)", "+8 to +40 Arcane Lore, by its gem and metal", "-")
		row("Or pick easier items", "jewelry with more spells asks more Arcane Lore", "Gear Builder: Check Selected Item")
	end
	local head
	if K.target == nil or short <= 0 then
		head = string.format("%s: %d now (base %d)%s.", name, now, base, K.target and string.format(", at or above %d", target) or "")
	else
		head = string.format("%s: %d now, %d wanted: %d short. Boosts below you don't have yet add about +%d%s.", name, now, target, short, quick,
			quick >= short and " (enough)" or "; the rest is experience, enlightenment and attributes")
	end
	return head, rows
end

return K
