-- The monsters Big Brother learns for itself: Conquest's own creatures aren't in the game's world data, and some of the others
-- were changed. Monsters Around Me examines them (level and health: all the game tells of a creature), and what they hit you
-- with, what your blows do to them and where they live is noted as you fight. Kept for the world, for all your characters.
-- (29 Dec 12:03: "Is there any way to use this data after scanning the monsters around me to update the database".)

local C = require("core")
local BE = { asked = {}, near = {} }
BE.FILE, BE.PACKAGE, BE.MOST = "monsters-learned.txt", "questdata/conquestmonsters.txt", 600
BE.PLACES, BE.SPELLS = 6, 8

local function low(s)
	return string.lower(tostring(s or ""))
end
local function book()
	if BE.book == nil then
		local ok, b = pcall(function() return store.world.bigbrother_monsters end)
		BE.book = ok and type(b) == "table" and b or {}
	end
	return BE.book
end
function BE.of(name)
	return book()[low(name)]
end
local function entry(name)
	local b = book()
	local m = b[low(name)]
	if m == nil then
		local n = 0
		for _ in pairs(b) do
			n = n + 1
		end
		if n >= BE.MOST then
			return nil
		end
		m = { name = name, by = {}, did = {}, spells = {}, lbs = {}, kills = 0 }
		b[low(name)] = m
	end
	BE.dirty = true
	return m
end
-- Only monsters: never a player who hit you, nor someone's pet.
local function monster(id)
	if id == nil then
		return nil
	end
	local o = game.world:get(id)
	return o ~= nil and o.class == "Monster" and o or nil
end
local function add(list, x, most)
	for _, y in ipairs(list) do
		if y == x then
			return
		end
	end
	if #list < most then
		list[#list + 1] = x
	end
end

-- What it says when examined. In a task. Answers its entry, or nil.
function BE.examine(o)
	local ok, a = pawait(act.appraise(o.id))
	if not ok or type(a) ~= "table" then
		return nil
	end
	local level = tonumber((a.ints or {})[25])
	local hp = nil
	pcall(function()
		local h = o:health()
		hp = h and tonumber(h.max)
	end)
	if (level == nil or level <= 0) and hp == nil then
		return nil
	end
	local m = entry(o.name)
	if m == nil then
		return nil
	end
	m.level = level ~= nil and level > 0 and math.max(level, m.level or 0) or m.level
	m.health = hp ~= nil and hp > 0 and math.max(hp, m.health or 0) or m.health
	m.wcid = o.wcid or m.wcid
	BE.place(m)
	return m
end
function BE.place(m)
	local at = game.player.place or game.player.position
	local cell = type(at) == "table" and tonumber(at.cell) or nil
	if cell ~= nil then
		add(m.lbs, string.format("%04X", bit32.band(bit32.rshift(cell, 16), 0xFFFF)), BE.PLACES)
	end
end

C.on("combat.damage", function(e)
	local o = e.name ~= nil and monster(e.id) or nil
	if o == nil then
		return
	end
	local m = entry(e.name)
	if m == nil then
		return
	end
	local kind, n = tostring(e.type or "other"), tonumber(e.amount) or 0
	if e.side == "taken" then
		m.by[kind] = math.max(m.by[kind] or 0, n)
		if e.spell ~= nil and tostring(e.spell) ~= "" then
			add(m.spells, tostring(e.spell), BE.SPELLS)
		end
	elseif e.side == "dealt" and e.critical ~= true then
		local d = m.did[kind] or { 0, 0 }
		d[1], d[2] = d[1] + 1, d[2] + n
		m.did[kind] = d
	end
	-- (Level and health, for one not examined yet: asked once, between other things.)
	if (m.level == nil or m.health == nil) and not BE.asked[low(e.name)] then
		BE.asked[low(e.name)] = true
		C.spawn("monster notes", function() pcall(BE.examine, o) end)
	end
end)
C.on("combat.kill", function(e)
	local m = e.own == true and e.name ~= nil and BE.of(e.name) or nil
	if m ~= nil then
		m.kills = (m.kills or 0) + 1
		BE.dirty = true
		BE.place(m)
	end
end)

-- As Ready for it? wants a monster: retail's figures with what the server really says over them, or, for one retail never had,
-- only what's been learned.
function BE.over(name, had)
	local m = BE.of(name) or BE.shipped(name)
	if m == nil then
		return had
	end
	if had ~= nil then
		if (m.level or had.level) == had.level and (m.health or had.health) == had.health then
			return had
		end
		local c = {}
		for k, v in pairs(had) do
			c[k] = v
		end
		c.level, c.health, c.changed = m.level or had.level, m.health or had.health, true
		return c
	end
	return { name = m.name, level = m.level or 0, health = m.health or 0, melee = 0, missile = 0, melee_d = 0, missile_d = 0, magic_d = 0, war = 0, void = 0, life = 0,
		str = 0, attacks = {}, xp = 0, dr = 0, spells = {}, learned = m }
end
-- Those met at a landblock that `has` doesn't have.
function BE.at(lb, has)
	local out = {}
	for k, m in pairs(book()) do
		if not has[k] then
			for _, x in ipairs(m.lbs or {}) do
				if x == lb then
					out[#out + 1] = BE.over(m.name, nil)
					break
				end
			end
		end
	end
	return out
end

local function kinds(t, value)
	local l = {}
	for k, v in pairs(t or {}) do
		l[#l + 1] = { k, value(v) }
	end
	C.sort(l, function(a, b) return a[2] > b[2] end)
	return l
end
-- "hits with nether (up to 210), slash (up to 90)"; "your nether does 5,200 a hit, fire 900".
function BE.words(m)
	local out = {}
	local by, did = {}, {}
	for i, k in ipairs(kinds(m.by, function(v) return v end)) do
		if i <= 3 and k[2] > 0 then
			by[#by + 1] = string.format("%s up to %d", k[1], k[2])
		end
	end
	for i, k in ipairs(kinds(m.did, function(v) return v[1] >= 5 and v[2] / v[1] or 0 end)) do
		if i <= 3 and k[2] > 0 then
			did[#did + 1] = string.format("%s %d", k[1], k[2])
		end
	end
	if (m.health or 0) > 0 then
		out[1] = string.format("health %d", m.health)
	end
	if #by > 0 then
		out[#out + 1] = "hits with " .. table.concat(by, ", ")
	end
	if #did > 0 then
		out[#out + 1] = "your average blow: " .. table.concat(did, ", ")
	end
	return table.concat(out, "; ")
end

-- The list as text, a line each: name|level|health|its kinds:most|its spells|landblocks. No name, place or fight of yours.
function BE.text()
	local names = {}
	for k in pairs(book()) do
		names[#names + 1] = k
	end
	C.sort(names, function(a, b) return a < b end)
	local out = { "# Monsters Big Brother learned by examining and fighting them. name|level|health|hits with:most|spells|landblocks" }
	for _, k in ipairs(names) do
		C.breathe(1)
		local m = book()[k]
		if m.level ~= nil or m.health ~= nil then
			local by = {}
			for _, x in ipairs(kinds(m.by, function(v) return v end)) do
				by[#by + 1] = string.format("%s:%d", x[1], x[2])
			end
			out[#out + 1] = table.concat({ (string.gsub(m.name, "|", "/")), tostring(m.level or ""), tostring(m.health or ""), table.concat(by, ","), table.concat(m.spells or {}, ","), table.concat(m.lbs or {}, ",") }, "|")
		end
	end
	return table.concat(out, "\n") .. "\n", #out - 1
end
function BE.save_list()
	C.spawn("monster notes", function()
		local text, n = BE.text()
		if n == 0 then
			C.say("No monsters learned yet: press Monsters Around Me among some.")
			return
		end
		local ok, err = pcall(files.save_data, BE.FILE, text)
		C.say(ok and "%d monsters saved to %s in Big Brother's data folder." or "Couldn't save them (%d, %s): %s", n, BE.FILE, tostring(err))
	end)
end
-- The ones Big Brother comes with, in the same words (none until a list is put in).
function BE.shipped(name)
	if BE.ship == nil then
		BE.ship = {}
		local ok, text = pcall(files.package, BE.PACKAGE)
		for line in string.gmatch(ok and type(text) == "string" and text or "", "[^\r\n]+") do
			local n, lvl, hp, by, sp, lbs = string.match(line, "^([^#|][^|]*)|(%d*)|(%d*)|([^|]*)|([^|]*)|([^|]*)$")
			if n ~= nil then
				local m = { name = n, level = tonumber(lvl), health = tonumber(hp), by = {}, did = {}, spells = {}, lbs = {}, kills = 0 }
				for k, v in string.gmatch(by, "(%a+):(%d+)") do
					m.by[k] = tonumber(v)
				end
				BE.ship[low(n)] = m
			end
		end
	end
	return BE.ship[low(name)]
end
function BE.tick()
	if BE.dirty and os.clock() - (BE.saved_at or -100) > 30 then
		BE.dirty, BE.saved_at = false, os.clock()
		pcall(function() store.world.bigbrother_monsters = BE.book end)
	end
end
return BE
