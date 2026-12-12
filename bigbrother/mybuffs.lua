-- The character's own buffs: Tank casts them; what is cast, at what level and in which profile is said here.

local C = require("core")
local T = require("tank")
local M = { rows = {}, status = "Waiting for Tank" }

-- Tank's settings a buff profile holds.
M.KEYS = { "BuffSpells", "AddedBuffs", "ExcludedBuffs", "BuffProfile_Prots", "BuffProfile-Prots", "BuffProfile_Banes", "BuffProfile-Banes",
	"BuffItems", "NoBuffItems", "MaxSpellLevel" }
T.want(M.KEYS)

-- The elements, by Tank's letters.
M.ELEMENTS = { { "S", "Slash" }, { "P", "Pierce" }, { "B", "Bludgeon" }, { "F", "Fire" }, { "C", "Cold" }, { "A", "Acid" }, { "L", "Lightning" } }
local PRESETS = { all = "BPSALFC", none = "", b = "B", bps = "BPS", bpsa = "BPSA", alfc = "ALFC" }

-- The letters protections ("Prots") or banes ("Banes") are cast for.
function M.letters(which)
	local mode = string.lower(tostring(T.values["BuffProfile_" .. which] or "all"))
	if mode == "custom" then
		return string.upper(tostring(T.values["BuffProfile-" .. which] or ""))
	end
	return PRESETS[mode] or string.upper(mode)
end
function M.set_element(which, letter, on)
	local now, out = M.letters(which), ""
	for _, e in ipairs(M.ELEMENTS) do
		local want = string.find(now, e[1], 1, true) ~= nil
		if e[1] == letter then
			want = on
		end
		out = out .. (want and e[1] or "")
	end
	T.set("BuffProfile_" .. which, "Custom")
	T.set("BuffProfile-" .. which, out)
end

-- Profiles -----------------------------------------------------------------------------------------

function M.profiles()
	local out, seen = {}, {}
	for name in pairs(C.S.buff_sets) do
		table.insert(out, name)
		seen[name] = true
	end
	if not seen[C.S.buff_set] then
		table.insert(out, C.S.buff_set)
	end
	table.sort(out, function(a, b) return string.lower(a) < string.lower(b) end)
	return out
end

local function snapshot()
	local out = {}
	for _, k in ipairs(M.KEYS) do
		out[k] = T.values[k]
	end
	return out
end
local function same(a, b)
	for _, k in ipairs(M.KEYS) do
		if a[k] ~= b[k] then
			return false
		end
	end
	return true
end

-- What Tank is set to is the chosen profile: kept as it changes, wherever it was changed.
function M.keep()
	if not T.known or M.loading or T.values.MaxSpellLevel == nil then
		return
	end
	local now, was = snapshot(), C.S.buff_sets[C.S.buff_set]
	if was == nil or not same(was, now) then
		C.S.buff_sets[C.S.buff_set] = now
		C.save()
	end
end

-- Tank set as profile `name` says.
function M.load(name)
	local set = C.S.buff_sets[name]
	if set == nil or name == C.S.buff_set then
		return
	end
	if M.loading then
		C.say("Still changing buff profiles.")
		return
	end
	M.keep()
	M.loading = true
	C.spawn("mybuffs", function()
		local ok, why = T.ask("bb_set_many", { values = set })
		if ok then
			C.S.buff_set = name
			C.save()
			C.info("Buff profile: %s.", name)
			-- Read back before it is kept again.
			for _ = 1, 10 do
				if T.read() then
					break
				end
				task.sleep(300)
			end
		else
			C.say("%s.", why)
		end
		M.loading = false
		T.changed, M.shown_set = true, nil
	end)
end

-- A new profile, a copy of the one in use.
function M.new(name)
	name = string.match(name or "", "^%s*(.-)%s*$")
	if name == "" then
		C.say("Type a name for the profile first.")
		return
	elseif C.S.buff_sets[name] ~= nil then
		C.say("There is a profile called %s already.", name)
		return
	elseif not T.known or M.loading then
		C.say("Waiting for Tank. Try again in a moment.")
		return
	end
	M.keep()
	C.S.buff_sets[name] = snapshot()
	C.S.buff_set = name
	C.save()
	M.shown_set = nil
	C.info("New buff profile: %s, a copy of the one you had.", name)
end
function M.delete()
	local name, other = C.S.buff_set, nil
	for _, n in ipairs(M.profiles()) do
		if n ~= name then
			other = other or n
		end
	end
	if other == nil then
		C.say("That is your only buff profile.")
		return
	elseif M.loading then
		return
	end
	-- Left first, so what it held is not kept under the other's name.
	M.load(other)
	C.S.buff_sets[name] = nil
	C.save()
	C.info("Deleted the buff profile %s.", name)
end


-- The list -----------------------------------------------------------------------------------------

local HOW = { chosen = "Profile", default = "Automatic", added = "Added", aura = "Weapon", armor = "Armor", excluded = "Never" }

local function words(s)
	if s == nil then
		return "-"
	elseif s >= 1e6 then
		return "on"
	elseif s >= 3600 then
		return string.format("%dh %dm", math.floor(s / 3600), math.floor(s % 3600 / 60))
	elseif s >= 60 then
		return string.format("%dm", math.floor(s / 60))
	end
	return s > 0 and string.format("%ds", math.floor(s)) or "off"
end

-- Asks Tank how the buffs stand; inside a task. Answers the list's rows, or nil.
function M.read(good, warn, dim)
	local ok, v = T.ask("bb_buffs")
	if not ok or type(v) ~= "table" then
		M.status = ok and "Waiting for Tank" or tostring(v)
		return nil
	end
	M.rows = v.rows or {}
	local out, up, off, low = {}, 0, 0, 0
	for i, b in ipairs(M.rows) do
		local never = b.how == "excluded"
		local casts = b.level == nil and (v.read and "None known" or "?")
			or b.top ~= nil and b.top > b.level and string.format("Level %d of %d%s", b.level, b.top, b.kept and " *" or "") or "Level " .. b.level
		local on = b.left ~= nil and b.left > 0
		if not never and b.level ~= nil then
			up, off = up + (on and 1 or 0), off + (on and 0 or 1)
			low = low + (b.top ~= nil and b.top > b.level and 1 or 0)
		end
		out[i] = { { text = b.family, color = never and dim or on and good or b.level ~= nil and warn or dim }, never and "Never cast" or casts,
			never and "-" or on and (b.on ~= nil and b.on > 0 and string.format("%s (level %d)", words(b.left), b.on) or words(b.left)) or "off", HOW[b.how] or b.how }
	end
	M.status = #M.rows == 0 and "Reading your spell book" or string.format("%d up, %d off%s%s", up, off, low > 0 and string.format(", %d cast below your best", low) or "",
		v.casting and ("     Casting " .. v.casting) or v.forcing and "     Buffing" or "")
	return out
end

function M.send_opts()
	return T.ask("bb_buff_opts", { trust = C.S.buff_trust, wheels = C.S.buff_wheels, tries = C.S.buff_tries })
end

return M
