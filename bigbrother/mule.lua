-- Mules: characters of yours that hold what you keep. They wait in the Marketplace (Conquest lets one character
-- per IP out of it). A mule run salvages your junk where you stand, goes by /mp to the first of your mules that
-- is logged in, gives it the items to keep, and comes back.
-- What is kept and what is junk: Big Brother's own marks (Mark Selected Keep / Junk), the loot profile Tank uses
-- (its Keep and Salvage rules), or both.

local C = require("core")
local MU = {}

MU.DECIDE = { "both", "Big Brother's marks", "the loot profile" }
-- When every mule refuses (too full): what the pack-full choices do, without "mule".
MU.WHEN_FULL = { "stop looting, keep hunting", "marketplace", "marketplace, log out", "stop", "recall", "vendor", "keep" }
MU.status = "Mule: no run yet"

-- Kinds of item a mule can be given only of: { name, the item classes }. A mule with none takes everything.
MU.KINDS = {
	{ "Jewelry", { Jewelry = true } },
	{ "Weapons", { MeleeWeapon = true, MissileWeapon = true } },
	{ "Wands, staves and orbs", { WandStaffOrb = true } },
	{ "Armor", { Armor = true } },
	{ "Clothing", { Clothing = true } },
	{ "Salvage", { Salvage = true } },
	{ "Gems", { Gem = true } },
	{ "Scrolls", { Scroll = true } },
	{ "Keys", { Key = true } },
	{ "Mana stones", { ManaStone = true } },
}
MU.KIND_NAMES = {}
for _, k in ipairs(MU.KINDS) do
	MU.KIND_NAMES[#MU.KIND_NAMES + 1] = k[1]
end
-- The kind an item is, or nil (one no kind names: the mules that take everything have it).
function MU.kind_of(it)
	for _, k in ipairs(MU.KINDS) do
		if k[2][it.class or ""] then
			return k[1]
		end
	end
	return nil
end
-- Your mules, kept for the world (every character of yours there shares them): { name, at = place or nil }.
-- (Above everything that changes them: set_takes wrote with a keep_list declared below it, which was nothing, so
-- what a mule takes never got saved.)
function MU.list()
	local ok, m = pcall(function() return store.world.bigbrother_mules end)
	return ok and type(m) == "table" and m or {}
end
local function keep_list(m)
	pcall(function() store.world.bigbrother_mules = m end)
	MU.changed = true
end
local function takes_kind(m, kind)
	for _, k in ipairs(m.takes or {}) do
		if k == kind then
			return true
		end
	end
	return false
end
-- What a mule takes, in words.
function MU.takes_words(m)
	return (m.takes == nil or #m.takes == 0) and "everything" or table.concat(m.takes, ", ")
end
-- Whether mule `m` is given `it`: one that takes its kind; one that takes everything, the rest (and, as the run
-- comes to it after them, what the others couldn't hold).
function MU.gets(m, it)
	if m.takes == nil or #m.takes == 0 then
		return true
	end
	local kind = MU.kind_of(it)
	return kind ~= nil and takes_kind(m, kind)
end
-- The mules in the order a run visits them: those that take only some kinds first, then the rest, each in list order.
function MU.visit_order()
	local first, rest = {}, {}
	for _, m in ipairs(MU.list()) do
		if m.takes ~= nil and #m.takes > 0 then
			first[#first + 1] = m
		else
			rest[#rest + 1] = m
		end
	end
	for _, m in ipairs(rest) do
		first[#first + 1] = m
	end
	return first
end
-- Whether mule `m` takes `kind` (not counting "everything").
function MU.takes(m, kind)
	return takes_kind(m, kind)
end
-- Mule `i` takes `kind` (on) or not; answers like set_takes.
function MU.set_kind(i, kind, on)
	local m = MU.list()[i]
	if m == nil then
		return false, "pick a mule in the list first"
	end
	if takes_kind(m, kind) == (on == true) then
		return true, string.format("%s takes %s", m.name, MU.takes_words(m))
	end
	return MU.set_takes(i, kind)
end
-- Mule `i` takes `kind` too, or no longer if it did (nil: everything again). Answers true, or false and why.
function MU.set_takes(i, kind)
	local m = MU.list()
	if m[i] == nil then
		return false, "pick a mule in the list first"
	end
	if kind == nil then
		m[i].takes = nil
	elseif takes_kind(m[i], kind) then
		local out = {}
		for _, k in ipairs(m[i].takes) do
			if k ~= kind then
				out[#out + 1] = k
			end
		end
		m[i].takes = #out > 0 and out or nil
	else
		m[i].takes = m[i].takes or {}
		m[i].takes[#m[i].takes + 1] = kind
	end
	keep_list(m)
	return true, string.format("%s takes %s", m[i].name, MU.takes_words(m[i]))
end

-- Never given or salvaged by the loot profile's say (a mark of yours still counts): what you use to play.
local NEVER = { Container = true, Money = true, SpellComponent = true, HealingKit = true, Lockpick = true, Food = true,
	Foci = true, TradeNote = true }

local function trim(s)
	return (string.gsub(tostring(s or ""), "^%s*(.-)%s*$", "%1"))
end
local function plain(p)
	return p ~= nil and p.cell ~= nil and { cell = p.cell, x = p.x or 0, y = p.y or 0, z = p.z or 0 } or nil
end

-- Adds a mule by name (and where it stands, when known). Answers true, or false and why.
function MU.add(name, at)
	name = trim(name)
	if name == "" then
		return false, "type your mule's name, or select your mule in the game and press Add Selected"
	end
	local m = MU.list()
	for i, x in ipairs(m) do
		if string.lower(x.name) == string.lower(name) then
			x.at = plain(at) or x.at
			keep_list(m)
			MU.last_added = i
			return true, x.name .. " is on the list already" .. (at and "; where it stands is noted" or "")
		end
	end
	m[#m + 1] = { name = name, at = plain(at) }
	keep_list(m)
	MU.last_added = #m
	return true, "added " .. name .. " (picked: tick what it takes below, or leave them all for everything). Big Brother looks for it in the Marketplace"
end

-- The player selected in the game, added with where it stands.
function MU.add_selected()
	local o = game.selection()
	if o == nil or o.name == nil or o.name == game.player.name or (o.class ~= nil and o.class ~= "Player") then
		return false, "select your mule (a player) in the game first"
	end
	return MU.add(o.name, o.position)
end

function MU.remove(i)
	local m = MU.list()
	if m[i] == nil then
		return false, "pick a mule in the list first"
	end
	local name = m[i].name
	table.remove(m, i)
	keep_list(m)
	return true, "removed " .. name
end

-- The mule picked stands where you stand now.
function MU.here(i)
	local m = MU.list()
	local p = plain(game.player.position)
	if m[i] == nil then
		return false, "pick a mule in the list first"
	elseif p == nil then
		return false, "your position can't be read"
	end
	m[i].at = p
	keep_list(m)
	return true, m[i].name .. " stands here: noted"
end

-- Big Brother's marks, by item id: "keep" or "junk". Kept for the character.
local function marks()
	C.S.marks = type(C.S.marks) == "table" and C.S.marks or {}
	return C.S.marks
end
-- Marks the item selected in your pack; the same mark again takes it off. Answers what it did.
function MU.mark_selected(kind)
	local o = game.selection()
	if o == nil or o.id == nil then
		return false, "select an item in your pack first"
	end
	local mine = false
	for _, it in ipairs(game.inventory.items()) do
		mine = mine or it.id == o.id
	end
	if not mine then
		return false, tostring(o.name) .. " isn't in your pack"
	end
	local m = marks()
	local key = tostring(o.id)
	if kind == nil or m[key] == kind then
		m[key] = nil
		C.save()
		MU.changed = true
		return true, tostring(o.name) .. ": mark taken off"
	end
	m[key] = kind
	C.save()
	MU.changed = true
	return true, string.format("%s marked %s", tostring(o.name), kind == "keep" and "Keep (goes to your mule)" or kind == "mine" and "Mine (never given or salvaged)" or "Junk (salvaged)")
end
-- Marks on items still carried, and how many of each.
function MU.marked()
	local m, keep, junk, here, mine = marks(), 0, 0, {}, 0
	for _, it in ipairs(game.inventory.items()) do
		local k = m[tostring(it.id)]
		if k ~= nil then
			here[tostring(it.id)] = k
			if k == "keep" then
				keep = keep + 1
			elseif k == "mine" then
				mine = mine + 1
			else
				junk = junk + 1
			end
		end
	end
	-- Marks on items no longer carried go.
	local gone = false
	for id in pairs(m) do
		if here[id] == nil then
			m[id], gone = nil, true
		end
	end
	if gone then
		C.save()
	end
	return keep, junk, mine
end

-- What you fight with, carried and not wielded right now, is never given or salvaged: Tank's usual weapon, wand,
-- offhand and ammo (by name), and each weapon the Monsters list names (by name and by the very item). Tank takes
-- them up and puts them away as it fights, so one is often in your pack. Inside a task. Answers
-- { names = { [lower name] = true }, ids = { [id] = true } }.
function MU.tools()
	local T = require("tank")
	local names, ids = {}, {}
	local function name(n)
		if type(n) == "string" and n ~= "" then
			names[string.lower(n)] = true
		end
	end
	for _, k in ipairs({ "CasterWeapon", "Weapon", "Offhand", "Ammo" }) do
		name(T.values[k])
	end
	if tonumber(T.values.BBCasterId) then
		ids[tonumber(T.values.BBCasterId)] = true
	end
	local ok, rows = T.ask("bb_monsters", {})
	if ok and type(rows) == "table" then
		for _, r in ipairs(rows) do
			name(r.weapon)
			if tonumber(r.id) then
				ids[tonumber(r.id)] = true
			end
		end
	end
	return { names = names, ids = ids }
end

-- What a run would do: { give = { item, ... }, salvage = { item, ... } }. Inside a task (the profile is Tank's).
function MU.plan()
	local how = C.S.mule_decide or MU.DECIDE[1]
	local use_marks = how ~= "the loot profile"
	local use_profile = how ~= "Big Brother's marks"
	local restocked = {}
	for _, i in ipairs(C.all_items()) do
		restocked[i.name] = true
	end
	local m = marks()
	local give, salvage, ask = {}, {}, {}
	local tools = MU.tools()
	local SU = require("summon")
	-- (Essences: you summon from them, so they stay, all but those past your limit.)
	local extra = use_profile and SU.over() or {}
	MU.kept_back = {}
	for _, it in ipairs(game.inventory.items()) do
		local worn = (it.wielder or 0) ~= 0
		local mark = m[tostring(it.id)]
		local tool = tools.ids[it.id] or tools.names[string.lower(it.name or "")]
		if mark ~= "mine" and not use_marks then
			mark = nil
		end
		if worn then
			-- Never what you wear or wield.
		elseif mark == "mine" or tool then
			-- Never what you fight with, nor what you marked Mine, whatever a mark or the loot profile says.
			MU.kept_back[#MU.kept_back + 1] = it.name
		elseif mark == "keep" then
			give[#give + 1] = it
		elseif mark == "junk" then
			salvage[#salvage + 1] = it
		elseif extra[it.id] then
			give[#give + 1] = it
		elseif use_profile and not C.is_pack(it) and not NEVER[it.class or ""] and not restocked[it.name or ""] and it.name ~= "Ust"
			and not SU.is_essence(it) then
			ask[#ask + 1] = it
		end
	end
	if #ask > 0 then
		local ids = {}
		for i, it in ipairs(ask) do
			ids[i] = it.id
		end
		local ok, said = require("tank").ask("bb_loot", { what = "classify", ids = ids })
		if ok and type(said) == "table" then
			for _, it in ipairs(ask) do
				local a = said[tostring(it.id)]
				if a == "keep" or a == "keep_up_to" then
					give[#give + 1] = it
				elseif a == "salvage" then
					salvage[#salvage + 1] = it
				end
			end
		elseif not ok then
			C.say("Mule: the loot profile couldn't be asked (%s); only your marks count this time.", tostring(said))
		end
	end
	return { give = give, salvage = salvage }
end

local function say(fmt, ...)
	MU.status = "Mule: " .. string.format(fmt, ...)
	C.info("%s.", MU.status)
end

-- Your mule in sight, or nil.
local function in_sight(name)
	return game.world:first({ name = name, class = "Player", sort = "distance" })
end

-- Salvages the items with the Ust in your pack, a few at a time. Answers how many were salvaged.
local function salvage_all(list)
	local ust = false
	for _, it in ipairs(game.inventory.items()) do
		ust = ust or it.name == "Ust"
	end
	if not ust then
		say("no Ust in your pack, so %d junk items weren't salvaged", #list)
		return 0
	end
	local done = 0
	for i = 1, #list, 8 do
		local ids = {}
		for j = i, math.min(#list, i + 7) do
			ids[#ids + 1] = list[j].id
		end
		local ok = pawait(items.salvage(ids))
		if ok then
			done = done + #ids
		end
		if C.cancelled then
			break
		end
		task.sleep(500)
	end
	return done
end

-- Gives the items to the mule in sight. Answers how many went, and the names of those that didn't.
-- Gives the items to the mule in sight. Answers how many went, the names of those that can't be given
-- (attuned), and the items the mule refused (too full, mostly), to try on another mule.
local function give_all(list, mule)
	local went, left, refused = 0, {}, {}
	for _, it in ipairs(list) do
		if C.cancelled then
			break
		end
		local ok, why = pawait(items.give(it.id, mule.id))
		if ok then
			went = went + 1
			marks()[tostring(it.id)] = nil
		else
			local w = string.lower(tostring(why or ""))
			if string.find(w, "attun", 1, true) or string.find(w, "bond", 1, true) or string.find(w, "can't be given", 1, true)
				or string.find(w, "cannot be given", 1, true) then
				left[#left + 1] = tostring(it.name)
			else
				refused[#refused + 1] = it
			end
		end
		task.sleep(300)
	end
	C.save()
	return went, left, refused
end

-- Whether the character is away from a place (another landblock, or 30 m off).
local function moved(origin)
	local p = game.player.position
	if p == nil or p.cell == nil then
		return false
	end
	if math.floor(p.cell / 0x10000) ~= math.floor(origin.cell / 0x10000) then
		return true
	end
	return ((p.x or 0) - origin.x) ^ 2 + ((p.y or 0) - origin.y) ^ 2 > 900
end

-- The whole run; inside a task. `reason` is said; Answers whether everything was given that was to be.
-- Your packs are full and Tank stopped looting ("stop looting, keep hunting"): said when it happens, and every half
-- hour while it lasts, with the way out: room, or a mule. Said again when there's room. (27 Dec 13:03: it was only in
-- Tank's log, and "Why is BB not looting?") One slot coming and going isn't said each time.
MU.FULL_AGAIN = 1800
local full_said, full_told = -100000, false
function MU.full_words()
	local free = game.inventory.free_slots
	local need = tonumber(require("tank").values.MinFreeSlots) or 2
	local head = string.format("Your packs are full (%d free, looting needs %d), so you've stopped looting. You're still hunting, and looting starts again by itself once there's room.",
		free or 0, need)
	local names = {}
	for _, m in ipairs(MU.list()) do
		names[#names + 1] = m.name
	end
	if tostring(require("tank").values.OnFullPack) == "mule" then
		return head .. " Your mules are full too, or weren't found: log one in with room, in the Marketplace, or empty some yourself."
	elseif #names == 0 then
		return head .. " A mule can do it for you: add a character of yours under Mules, log it in at the Marketplace, and Mule Now salvages your junk and gives it what you keep."
	end
	return head .. string.format(" Or have your mule take it: with %s logged in at the Marketplace, press Mule Now (or type /bb mule). For that every time, set When your pack is full (Hunt tab) to mule.",
		#names == 1 and names[1] or table.concat(names, " or "))
end
function MU.watch_full()
	local t = C.tank
	if t.running ~= true or t.here ~= true then
		return
	end
	if t.no_swap == true and os.clock() - (MU.swap_said or -100000) >= MU.FULL_AGAIN then
		MU.swap_said = os.clock()
		C.toast("Every pack is full, so Tank can't put one wand away to take up another. It's fighting, healing and buffing with the one in your hand. One free slot fixes it.")
	end
	if t.loot_off == true then
		if os.clock() - full_said >= MU.FULL_AGAIN or (not full_told and os.clock() - full_said >= 600) then
			full_said, full_told = os.clock(), true
			C.toast("%s", MU.full_words())
		end
	elseif full_told then
		full_told = false
		C.toast("There's room in your packs again: looting again.")
	end
end

function MU.run(reason, full_pack)
	local result = false
	MU.full_pack, MU.resume = full_pack == true, false
	local ran, busy = C.run("the mule run", function()
		say("starting (%s)", reason)
		local plan = MU.plan()
		if #(MU.kept_back or {}) > 0 then
			C.say("Mule: kept on you (you fight with %s, or marked %s Mine): %s.", #MU.kept_back == 1 and "it" or "them",
				#MU.kept_back == 1 and "it" or "them", table.concat(MU.kept_back, ", "))
		end
		if #plan.give == 0 and #plan.salvage == 0 then
			say("nothing to give or salvage")
			result = true
			return
		end
		if #plan.salvage > 0 then
			local n = salvage_all(plan.salvage)
			if n > 0 then
				C.info("Mule: salvaged %d junk items.", n)
			end
		end
		if C.cancelled then
			return "stay"
		end
		if #plan.give == 0 then
			say("junk salvaged; nothing to give")
			result = true
			return
		end
		local p = game.player.position
		local origin = plain(p)
		local V, R = require("travel"), require("restock")
		local todo, given, cant, tried, met = plan.give, 0, {}, {}, {}
		local all = MU.list()
		for _, m in ipairs(MU.visit_order()) do
			if C.cancelled then
				return "stay"
			elseif #todo == 0 then
				break
			end
			-- What of what's left this mule is given.
			local mine, others = {}, {}
			for _, it in ipairs(todo) do
				if MU.gets(m, it) then
					mine[#mine + 1] = it
				else
					others[#others + 1] = it
				end
			end
			-- Conquest lets one character per IP out of the Marketplace, so mules wait there: always met there.
			local mule = #mine > 0 and in_sight(m.name) or nil
			if mule == nil and #mine > 0 then
				local here = game.player.position
				if here == nil or here.cell == nil or math.floor(here.cell / 0x10000) ~= R.MARKET then
					C.info("Mule: to the Marketplace for %s.", m.name)
					C.recall(function() return C.type("/mp") end)
				end
				C.wait_for(function() return in_sight(m.name) ~= nil or C.cancelled end, 8)
				mule = in_sight(m.name)
				if mule == nil and m.at ~= nil and math.floor(m.at.cell / 0x10000) == R.MARKET then
					-- Not in sight from where /mp lands: where it was last seen in the Marketplace (another floor).
					V.to(m.at)
					C.wait_for(function() return in_sight(m.name) ~= nil or C.cancelled end, 8)
					mule = in_sight(m.name)
				end
				if mule == nil then
					tried[#tried + 1] = m.name .. " (not in the Marketplace: logged out?)"
				end
			end
			if mule ~= nil then
				m.at = plain(mule.position) or m.at
				keep_list(MU.list())
				R.walk_to(function() return mule.id end, function() return (mule:distance() or 99) <= 3 end, false, "Mule")
				local went, left, refused = give_all(mine, mule)
				given = given + went
				if went > 0 then
					met[#met + 1] = mule.name
				end
				for _, n in ipairs(left) do
					cant[#cant + 1] = n
				end
				if #refused > 0 then
					tried[#tried + 1] = m.name .. " (full: refused " .. #refused .. ")"
				end
				for _, it in ipairs(refused) do
					others[#others + 1] = it
				end
				todo = others
			end
		end
		-- Left with no mule that takes them.
		local nobody = {}
		for _, it in ipairs(todo) do
			local any = false
			for _, m in ipairs(all) do
				any = any or MU.gets(m, it)
			end
			if not any then
				nobody[#nobody + 1] = tostring(it.name)
			end
		end
		if #nobody > 0 then
			tried[#tried + 1] = string.format("no mule takes %s (give one Everything, or that kind)", table.concat(nobody, ", "))
		end
		local any_full = string.find(table.concat(tried, ","), "full:", 1, true) ~= nil
		if given == 0 and not any_full then
			say("no mule found%s", #tried > 0 and (": " .. table.concat(tried, ", ")) or ": add one on the Loot tab")
		else
			say("gave %d items%s%s%s", given, #met > 0 and (" to " .. table.concat(met, " and ")) or "",
				#cant > 0 and (", not given: " .. table.concat(cant, ", ") .. " (attuned)") or "",
				#todo > 0 and string.format("; %d refused by every mule (full)", #todo) or "")
		end
		MU.left = #todo
		result = #todo == 0 and #cant == 0 and (given > 0 or #plan.give == 0)
		if C.cancelled then
			return "stay"
		end
		if #todo > 0 and MU.full_pack then
			-- Every mule full, and your pack too: what you chose for that.
			local how = C.S.mule_full or MU.WHEN_FULL[1]
			C.toast("Your mules are full too: %s.", how)
			if how == "stop" then
				return "stay"
			elseif how == "recall" then
				C.recall(function() return C.type("/ls") end)
				return "stay"
			elseif how == "marketplace" or how == "marketplace, log out" then
				C.recall(function() return C.type("/mp") end)
				if how == "marketplace, log out" then
					pcall(function() require("death").logout("Your packs filled up: at the Marketplace, and logged out") end)
				end
				return "stay"
			end
			-- Back to hunting, and Tank does this with the full pack until there is room.
			require("tank").ask("bb_do", { what = "full_once", choice = how })
			MU.resume = true
		end
		if origin ~= nil and moved(origin) then
			local back, why = R.go_back(origin)
			if not back then
				C.say("Mule: not back where you started (%s).", tostring(why))
				MU.resume = false
				return "stay"
			end
		end
		pcall(function()
			if C.S.toasts ~= false then
				ui.toast(MU.status, 6)
			end
		end)
	end)
	if not ran then
		say("can't start: %s", tostring(busy))
		return false
	end
	return result
end


return MU
