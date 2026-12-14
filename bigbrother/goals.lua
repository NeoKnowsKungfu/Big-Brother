-- Skill Goals (Conquest tab): a skill and the number it should reach (an item's Arcane Lore, say), what the
-- character has now, and every way there is to close the gap, each marked as had or not.

local C = require("core")
-- base: the goal is the skill's base (a "Wield requires base ..." line), which buffs and cantrips don't raise.
-- item: the item the goal came from, and what for.
local K = { skill = "Arcane Lore", target = nil, base = false, item = nil }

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
-- Training and specializing a skill: +5 each (retail's 5 for trained, 10 for specialized); a specialized skill takes
-- 18 more points from experience (226 ranks, to a trained one's 208), each costing less.
local TRAIN, SPEC, SPEC_RANKS = 5, 5, 18
-- Skill buffs by level (retail's): level 8, the Incantation, the most.
local BUFF_LEVELS = { [8] = 45, [7] = 40, [6] = 35, [5] = 30 }
-- Cantrips by level. Legendary is Conquest's, read in game; the others are retail's, and may be more here.
local CANTRIPS = { { "Legendary", LEGENDARY }, { "Epic", 15 }, { "Major", 10 }, { "Minor", 5 } }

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
	local rows, quick, quick_base = {}, 0, 0
	local function row(way, gives, status)
		rows[#rows + 1] = { way, gives, status }
	end
	-- What each step up in training gives.
	if training == "untrained" then
		row("Train it", string.format("+%d, and experience can raise it from then on", TRAIN), "Untrained")
		row("Then specialize it", string.format("+%d more (+%d in all), and %d more points experience can buy, each cheaper", SPEC, TRAIN + SPEC, SPEC_RANKS), "-")
		quick_base = quick_base + TRAIN + SPEC
	elseif training == "trained" then
		row("Specialize it", string.format("+%d, and %d more points experience can buy, each cheaper. The Shrine of Knowledge (Marketplace); out of specialized credits? The Spirit Keeper's Totem of Specialized Skill raises the limit (125 coins, then luminance)", SPEC, SPEC_RANKS), "Trained")
		quick_base = quick_base + SPEC
	else
		row("Training", "specialized: the most it goes", "Specialized")
	end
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
	local bname = BUFF[name] or (name .. " Mastery")
	local on = enchanted(bname)
	row(bname .. " buff", string.format("level 8 (Incantation) +%d; level 7 +%d, level 6 +%d", BUFF_LEVELS[8], BUFF_LEVELS[7], BUFF_LEVELS[6]),
		on and "On" or "Not on")
	if not on then
		quick = quick + BUFF_LEVELS[8]
	end
	local GB = require("gear")
	local words = GB.CANTRIP[name]
	if words ~= nil then
		-- The best of it worn now.
		local best = nil
		if GB.worn ~= nil then
			best = 0
			for _, it in ipairs(GB.worn) do
				for _, sp in ipairs(it.spells) do
					for _, c in ipairs(CANTRIPS) do
						if string.find(sp, "^" .. c[1] .. " .-" .. words) ~= nil then
							best = math.max(best, c[2])
						end
					end
				end
			end
		end
		local parts = {}
		for _, c in ipairs(CANTRIPS) do
			parts[#parts + 1] = string.format("%s +%d", c[1], c[2])
		end
		row(name .. " cantrip in your gear (" .. words .. ")", table.concat(parts, ", ") .. " (only the best one counts; Epic and below are retail's)",
			best == nil and "Read Character in the Gear Builder to see" or best == 0 and "None worn" or string.format("+%d worn", best))
		if best ~= nil and best < LEGENDARY then
			quick = quick + LEGENDARY - best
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
		quick_base = quick_base + 5
	end
	local enl = require("progress").values["Enlightenment"]
	-- Conquest's wiki: by ENL 100, +100 to all skills and to all six attributes, for every character on the account.
	row("Enlightenment", string.format("+1 to all skills and +1 to all attributes each time%s", FORMULA[name] and " (the attributes add a little more here)" or ""),
		enl and ("ENL " .. enl) or "press Balance on Bank to read it")
	if name == "Arcane Lore" then
		row("Trapped Virindi Essence (Gearcrafting)", "+8 to +40 Arcane Lore, by its gem and metal", "-")
		row("Or pick easier items", "jewelry with more spells asks more Arcane Lore", "Gear Builder: Check Selected Item")
	end
	-- A base goal: buffs and cantrips don't count.
	if K.base then
		now = base
		short = target - now
		quick = quick_base
	end
	local what = K.base and (name .. " (base)") or name
	local from = K.item and string.format(" (to %s %s)", K.item.what, K.item.name) or ""
	local head
	if K.target == nil or short <= 0 then
		head = string.format("%s: %d now%s%s.", what, now, K.base and "" or string.format(" (base %d)", base),
			K.target and string.format(", at or above %d%s", target, from) or "")
	else
		head = string.format("%s: %d now, %d wanted%s: %d short. %s about +%d%s.", what, now, target, from, short,
			K.base and "A base goal: buffs and cantrips don't count. Training, specializing and Jack of All Trades below add" or "Boosts below you don't have yet add",
			quick, quick >= short and " (enough)" or "; the rest is experience, enlightenment and attributes")
	end
	return head, rows
end

return K
