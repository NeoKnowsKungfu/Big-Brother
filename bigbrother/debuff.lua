-- Debuffing with RynthAI. Big Brother's debuff switches (Hunt tab, Cast on every monster first) were Tank's own
-- settings: RynthAI takes its debuffs only from its own monster rules, which a plugin can't write, so with RynthAI
-- hunting nothing was ever cast. Big Brother casts them itself now, as it summons: on the monster RynthAI is
-- fighting (the one selected), your best known level of each switched-on debuff (at most Tank's Max spell level), and
-- again before it runs out (Recast debuffs with seconds left; one that does its damage over time, once it has run
-- its course). Vuln is the vulnerability of your pet's element (Hunt tab, Pets), as it's your pets it helps; Nether
-- has none. Not while your health is under half or your mana under a fifth: RynthAI's heals and bolts come first.

local C = require("core")
local D = {}

-- Seconds between looks; after a cast that was refused (busy, a fizzle); before one cast on a monster is tried again
-- (it may not have landed, or the game was slow to say).
D.EVERY, D.AFTER_REFUSAL, D.RETRY = 1, 3, 15
-- Seconds after one of Big Brother's casts before the next: RynthAI's own casts go between.
D.GAP = 4
D.HEALTH, D.MANA = 0.5, 0.2
-- The switches' spells, by their names in the game (Tank's).
D.FAMILIES = { imperil = "Imperil Other", yield = "Magic Yield Other", fester = "Fester Other", broadside = "Broadside of a Barn",
	gravity = "Gravity Well", weaken = "Weakening Curse", festering = "Festering Curse", corruption = "Corruption",
	destructive = "Destructive Curse", corrosion = "Corrosion" }
D.VULNS = { fire = "Fire Vulnerability Other", cold = "Cold Vulnerability Other", acid = "Acid Vulnerability Other",
	lightning = "Lightning Vulnerability Other", slash = "Blade Vulnerability Other", pierce = "Piercing Vulnerability Other",
	bludgeon = "Bludgeoning Vulnerability Other" }
-- Those that do their damage over time: cast again once they've run their course, not before.
D.DOTS = { ["corruption"] = true, ["destructive curse"] = true, ["corrosion"] = true }
D.ORDER = { "imperil", "vuln", "corrosion", "corruption", "destructive", "festering", "weaken", "yield", "fester", "broadside", "gravity" }

-- A spell's family: its name in lower case without "Incantation of" and a level's numeral ("Imperil Other VII").
function D.family(name)
	local n = string.lower(tostring(name or ""))
	n = string.gsub(n, "^incantation of ", "")
	n = string.gsub(n, "%s+[ivxl]+$", "")
	return n
end

-- The spell book by family: the highest level known of each (a page a frame, read again every 15 minutes).
local book, read_at = nil, -10000
function D.read_book()
	if book ~= nil and os.clock() - read_at < 900 then
		return book
	end
	local all, from = {}, 1
	while true do
		local okp, page = pcall(magic.known, from, 40)
		page = okp and page or {}
		for _, sp in ipairs(page) do
			local f = D.family(sp.name)
			local had = all[f]
			if had == nil or (tonumber(sp.level) or 0) > (tonumber(had.level) or 0) then
				all[f] = sp
			end
		end
		if #page < 40 then
			break
		end
		from = from + 40
		C.breathe(40)
		task.sleep(50)
	end
	book, read_at = all, os.clock()
	return book
end

function D.forget_book()
	book, read_at = nil, -10000
end

local function value(name, default)
	local ok, T = pcall(require, "tank")
	local v = ok and type(T.values) == "table" and T.values[name] or nil
	if v == nil then
		return default
	end
	return v
end

-- The switches on (Hunt tab).
function D.wanted()
	local ok, T = pcall(require, "tank")
	local on = {}
	local d = ok and type(T.debuffs) == "table" and T.debuffs or (C.S.tank_cache and C.S.tank_cache.debuffs) or {}
	for _, key in ipairs(D.ORDER) do
		if d[key] == true then
			on[#on + 1] = key
		end
	end
	return on
end

-- The spell to cast for a switch, or nil and why not.
function D.spell_for(key)
	local fam
	if key == "vuln" then
		local e = C.S.pet_element
		if e == nil or e == "auto" then
			local SU = require("summon")
			e = SU.last_element
		end
		fam = e and D.VULNS[e] or nil
		if fam == nil then
			return nil, e == "nether" and "nether has no vulnerability spell" or "no pet element to make it vulnerable to yet"
		end
	else
		fam = D.FAMILIES[key]
	end
	if fam == nil then
		return nil, "no spell for " .. tostring(key)
	end
	local sp = D.read_book()[string.lower(fam)]
	if sp == nil then
		return nil, "you don't know " .. fam
	end
	local most = tonumber(value("MaxSpellLevel", 8)) or 8
	if (tonumber(sp.level) or 0) > most then
		-- (The book keeps the highest level; one over Max spell level is left out.)
		return nil, string.format("%s is over your Max spell level (%d)", tostring(sp.name), most)
	end
	return sp, string.lower(fam)
end

-- How long a debuff stays (seconds) before it's cast again: its duration less Recast debuffs with seconds left;
-- one doing damage over time, its whole run.
local function lasts(sp, fam)
	local info = nil
	pcall(function() info = magic.spell(sp.id) end)
	local d = info and tonumber(info.duration) or nil
	if d == nil and info and info.description then
		d = tonumber(string.match(info.description, "over (%d+) seconds"))
	end
	d = d or 60
	if D.DOTS[fam] then
		return d
	end
	return math.max(10, d - (tonumber(value("DebuffPrecastSeconds", 15)) or 15))
end

-- Landed on a monster: by its id, each family's time it's good until.
D.on_monster = {}
local tried = {}
C.on("combat.landed", function(e)
	if type(e) ~= "table" or e.id == nil then
		return
	end
	local name = e.spell
	if type(name) == "number" then
		local ok, info = pcall(magic.spell, name)
		name = ok and info and info.name or nil
	end
	local fam = D.family(name)
	local sp = D.read_book and book and book[fam] or nil
	D.on_monster[e.id] = D.on_monster[e.id] or {}
	D.on_monster[e.id][fam] = os.clock() + (sp and lasts(sp, fam) or 60)
end)
C.on("combat.kill", function(e)
	if type(e) == "table" and e.id ~= nil then
		D.on_monster[e.id], tried[e.id] = nil, nil
	end
end)

-- Whether Big Brother debuffs now: RynthAI hunting and fighting, nothing of Big Brother's own going, alive.
function D.applies()
	local okR, R = pcall(require, "rynth")
	if not okR or not R.on() or R.mode ~= "hunting" or R.paused or C.job ~= nil or not C.in_world() or not C.alive() then
		return false
	end
	local ok, st = pcall(function() return automation.state("combat") end)
	local s = ok and type(st) == "table" and tostring(st.state or "") or ""
	return s == "Running" or s == "WaitingForServer"
end

local function share(v)
	local x = game.player[v]
	return x and x.max and x.max > 0 and (x.current or 0) / x.max or 1
end

-- The monster RynthAI fights: the one selected, within the attack range.
function D.target()
	local range = (tonumber(value("AttackDistance", 25 / 240)) or 0) * 240
	local ok, list = pcall(function() return game.world:find({ monster = true, within = math.max(5, range) }) end)
	for _, o in ipairs(ok and list or {}) do
		if o.selected then
			return o
		end
	end
	return nil
end

local wait_until = 0
-- One cast, when one is due. Answers what was cast, or nil and why not.
function D.step()
	if os.clock() < wait_until then
		return nil, "waiting"
	end
	local on = D.wanted()
	if #on == 0 then
		return nil, "no debuff switched on"
	end
	if not D.applies() then
		return nil, "RynthAI isn't fighting"
	end
	-- Vitals first: a debuff cast makes you busy, and a heal due meanwhile is refused and waits longer each time.
	local hold = C.vitals_hold(true)
	if hold ~= nil then
		D.held = hold
		return nil, hold
	end
	D.held = nil
	-- One of Big Brother's casts at a time, with room between them for RynthAI's own (its bolts, its heals).
	if os.clock() - (D.cast_at or -100) < D.GAP then
		return nil, "room for RynthAI's casts"
	end
	local o = D.target()
	if o == nil or o.name == nil then
		return nil, "no monster selected"
	end
	local now = os.clock()
	local has = D.on_monster[o.id] or {}
	tried[o.id] = tried[o.id] or {}
	for _, key in ipairs(on) do
		local sp, fam = D.spell_for(key)
		if sp ~= nil and (has[fam] or 0) <= now and (tried[o.id][fam] or -1000) + D.RETRY <= now then
			tried[o.id][fam] = now
			D.cast_at = os.clock()
			local okc, why = pawait(magic.cast(sp.id, o.id))
			D.cast_at = os.clock()
			if okc then
				D.last = string.format("%s on %s", tostring(sp.name), tostring(o.name))
				C.info("Debuffs: %s.", D.last)
				return sp.name
			end
			wait_until = os.clock() + D.AFTER_REFUSAL
			D.last = string.format("%s on %s: %s", tostring(sp.name), tostring(o.name), tostring(why))
			return nil, tostring(why)
		end
	end
	return nil, "every debuff is on it"
end

-- For Collect Logs.
function D.describe()
	local on = D.wanted()
	local parts = {}
	for _, key in ipairs(on) do
		local sp, why = D.spell_for(key)
		parts[#parts + 1] = key .. ": " .. (sp and tostring(sp.name) or tostring(why))
	end
	return string.format("Switched on: %s. Casting now: %s. Held for vitals: %s. Last: %s.", #parts > 0 and table.concat(parts, "; ") or "none",
		tostring(D.applies()), tostring(D.held or "no"), tostring(D.last or "none yet"))
end

C.spawn("debuff", function()
	while true do
		task.sleep(D.EVERY * 1000)
		C.breathe(1)
		pcall(D.step)
	end
end)

return D
