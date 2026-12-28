-- The character's build: how it fights, so the Hunt tab shows the options that build uses (a mage's wand, arcs and
-- rings; a melee or missile character's weapon, ammo or shield, the height it aims at and the power of its swings or
-- shots). Picked on the Hunt tab, per character, and switched there any time; "Auto" reads it from the skills.
-- (25 Dec: "make sure its outfitted and working correctly for other builds too... melee characters, archers, war magic
-- caster... the hunt tab to be customized for their build".)
local C = require("core")

local B = {}

B.KEYS = { "auto", "void", "war", "melee", "missile" }
B.WORDS = { auto = "Auto (from your skills)", void = "Void mage", war = "War mage", melee = "Melee", missile = "Archer (missile)" }
-- The skills each build fights with, best first by training then by how high.
local FIGHT = {
	{ "Void Magic", "void" }, { "War Magic", "war" },
	{ "Two Handed Combat", "melee" }, { "Heavy Weapons", "melee" }, { "Light Weapons", "melee" },
	{ "Finesse Weapons", "melee" }, { "Missile Weapons", "missile" },
}

function B.options()
	local out = {}
	for i, k in ipairs(B.KEYS) do
		out[i] = B.WORDS[k]
	end
	return out
end
function B.from_words(w)
	for _, k in ipairs(B.KEYS) do
		if B.WORDS[k] == w then
			return k
		end
	end
	return nil
end

-- The build the skills say: the specialized fighting skill (else trained) that's highest, and that skill. Nil when none can be read.
function B.detect()
	local best, rank, name = nil, -1, nil
	local ok, skills = pcall(function() return game.player.skills end)
	for _, sk in ipairs(ok and type(skills) == "table" and skills or {}) do
		for _, f in ipairs(FIGHT) do
			if sk.name == f[1] and (sk.training == "specialized" or sk.training == "trained") then
				local r = (sk.training == "specialized" and 100000 or 0) + (tonumber(sk.current) or 0)
				if r > rank then
					best, rank, name = f[2], r, sk.name
				end
			end
		end
	end
	return best, name
end

-- The build picked (C.S.build: one of B.KEYS), "auto" when none was.
function B.picked()
	local k = C.S and C.S.build or nil
	return B.WORDS[k or ""] ~= nil and k or "auto"
end
-- The build in use: the one picked, or the skills' with Auto (a mage's when they say nothing).
function B.get()
	local k = B.picked()
	if k == "auto" then
		return B.detect() or "void"
	end
	return k
end
-- How it fights: "magic", "melee" or "missile".
function B.kind()
	local k = B.get()
	return (k == "void" or k == "war") and "magic" or k
end
-- The words for the choice box: Auto with what it found.
function B.choice_words()
	local k = B.picked()
	if k == "auto" then
		return B.WORDS.auto
	end
	return B.WORDS[k]
end
function B.describe()
	local k = B.picked()
	if k == "auto" then
		local d = B.detect()
		return d and ("Auto: " .. B.WORDS[d] .. ", by your skills") or "Auto: no fighting skill read yet (a mage's options until one is)"
	end
	return B.WORDS[k]
end

-- The item classes the build fights with (for keeping the usual weapon in hand).
function B.weapon_classes()
	local kind = B.kind()
	if kind == "melee" then
		return { MeleeWeapon = true }
	elseif kind == "missile" then
		return { MissileWeapon = true }
	end
	return { WandStaffOrb = true }
end
-- The Tank setting that names the build's usual weapon.
function B.weapon_setting()
	return B.kind() == "magic" and "CasterWeapon" or "Weapon"
end

-- Picks a build (one of B.KEYS). Answers whether it changed.
function B.pick(k)
	if B.WORDS[k] == nil or k == B.picked() then
		return false
	end
	C.S.build = k
	C.save()
	return true
end

return B
