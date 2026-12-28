-- When you change what you are: a mage become a melee, say. Big Brother keeps a good deal about a character (the best
-- each skill and attribute has been, the gear and cantrips to look for, the weapon hunting uses), and all of it was
-- about the old build. (28 Dec 2026: a void mage about to respec to melee.)
--
-- Seen by your skills, no button: a different way of fighting trained, and the old one not, for a while (halfway
-- through at the skill heads nothing is). What it changes it says, and what is still yours to do.

local C = require("core")
local RS = { STEADY = 45 }

require("tank").want({ "Weapon", "CasterWeapon", "BuffSpells" })
local WORDS = { magic = "a mage", melee = "a melee", missile = "an archer" }

-- How you fight now by your skills: { kind, skill }, or nil when no fighting skill is trained (or none can be read).
function RS.now()
	local k, skill = require("build").detect()
	return k and { kind = (k == "void" or k == "war") and "magic" or k, skill = skill } or nil
end
-- How you fought before: as kept, else (from before this was kept) by what hunting was set up with.
function RS.was()
	local w = C.S.fights_as
	if type(w) == "table" and w.kind ~= nil then
		return w
	end
	local T = require("tank")
	local caster, weapon = T.values.CasterWeapon, T.values.Weapon
	if caster ~= nil and caster ~= "" and (weapon == nil or weapon == "") then
		return { kind = "magic" }
	end
	return nil
end

local FIGHTS = { melee = { MeleeWeapon = true }, missile = { MissileWeapon = true }, magic = { WandStaffOrb = true } }
-- The weapon of the new kind in your hand, by name; or nil.
local function in_hand(kind)
	for _, it in ipairs(game.inventory.items()) do
		if it.wielder ~= nil and it.wielder == game.player.id and FIGHTS[kind][it.class or ""] and not (kind == "missile" and (it.name or ""):find("Arrow")) then
			return it.name
		end
	end
	return nil
end

-- What Big Brother keeps, put right for the new way of fighting. Answers what it did and what's left, two lists.
function RS.switch(was, now)
	local T, G = require("tank"), require("gear")
	local did, left = {}, {}
	-- The build, when one was picked by hand that isn't you any more.
	local B = require("build")
	if B.picked() ~= "auto" and B.kind() ~= now.kind then
		C.S.build = "auto"
	end
	did[#did + 1] = "the Hunt tab shows your new build's options"
	G.read_char()
	-- The Gear Builder's own changes to the old build's list are kept aside, not lost.
	if G.respec(was.kind) then
		did[#did + 1] = "the Gear Builder's set and cantrips are your new build's"
	end
	-- The usual weapon.
	local mine = in_hand(now.kind)
	if now.kind == "magic" then
		if (T.values.Weapon or "") ~= "" then
			T.set("Weapon", "")
		end
		if mine ~= nil then
			T.set("CasterWeapon", mine)
			did[#did + 1] = "hunting uses your " .. mine
		else
			left[#left + 1] = "select your wand and press Use Selected Wand (Hunt tab)"
		end
	elseif mine ~= nil then
		T.set("Weapon", mine)
		did[#did + 1] = "hunting uses your " .. mine
	else
		left[#left + 1] = "wield your weapon, select it and press Use Selected Weapon (Hunt tab)"
	end
	-- A buff set that names its spells is left as it is, and said: it is the player's own.
	local own = tostring(T.values.BuffSpells or "")
	if own ~= "" then
		left[#left + 1] = string.format("your buff set (%s) names its spells one by one: choose Default, or add your new skills' buffs (Buffs tab)", tostring(C.S.buff_set))
	end
	if (C.S.rb_skills or "") == require("rebuild").SKILLS[2] then
		left[#left + 1] = "your own skill lists for after enlightening are still the old build's (Conquest > Enlightenment)"
	end
	left[#left + 1] = "press Make Profile and Use It (Gear Builder) so looting looks for your new gear"
	return did, left
end

-- Looked at now and then; `at`: the clock. Answers true when it switched.
function RS.look(at)
	if not C.in_world() or C.in_portal_space() or not C.alive() or C.S == nil then
		return false
	end
	local now = RS.now()
	if now == nil then
		RS.since, RS.seen = nil, nil
		return false
	end
	local was = RS.was()
	if was == nil or was.kind == now.kind then
		if was == nil or was.skill ~= now.skill then
			C.S.fights_as = now
			C.save()
		end
		RS.since, RS.seen = nil, nil
		return false
	end
	if RS.seen ~= now.kind then
		RS.seen, RS.since = now.kind, at
		return false
	elseif at - RS.since < RS.STEADY then
		return false
	end
	RS.since, RS.seen = nil, nil
	local did, left = RS.switch(was, now)
	C.S.fights_as = now
	C.save()
	C.say("You're %s now (%s). Done: %s.", WORDS[now.kind] or now.kind, now.skill, table.concat(did, "; "))
	C.say("Yours to do: %s.", table.concat(left, "; "))
	if RS.changed ~= nil then
		pcall(RS.changed)
	end
	return true
end
C.spawn("respec", function()
	while true do
		task.sleep(15000)
		pcall(RS.look, os.clock())
	end
end)

return RS
