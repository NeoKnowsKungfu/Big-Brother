-- Restocking (Marketplace, the vendor, and back) and the Conquest bank.

local C = require("core")
local R = { status = "Ready", bank_status = "Ready" }

-- Where the component vendor stands in the Marketplace.
-- The Marketplace's landblock.
R.MARKET = 0x5756
local VENDOR_PLACE = { cell = 1465254192, x = 41.989, y = -30.752, z = 0.005 }
local PORTAL_RECALL, LIFESTONE_RECALL = 2645, 1635
local CHECK, AFTER, AFTER_FAILURE = 30, 120, 300

local next_try, failures = 0, 0
local bank_mode = nil

C.on("chat.line", function(e)
	local t = string.lower(e.text or "")
	if string.find(t, "vendor bank mode is now enabled", 1, true) then
		bank_mode = true
	elseif string.find(t, "vendor bank mode is now disabled", 1, true) then
		bank_mode = false
	end
end)

-- How many of each restocked item the character carries, by name.
-- The vendors bought from: the Marketplace's first, then those the player added. Each { name, place, builtin }.
function R.vendors()
	local out, seen = {}, {}
	local function add(v)
		if v.name ~= nil and v.name ~= "" and not seen[v.name] then
			seen[v.name] = true
			out[#out + 1] = v
		end
	end
	local mine = {}
	for _, v in ipairs(C.S.vendors or {}) do
		mine[v.name] = v
	end
	add(mine[C.DEFAULT_VENDOR] or { name = C.DEFAULT_VENDOR, place = VENDOR_PLACE, builtin = true })
	if mine[C.S.vendor] == nil and C.S.vendor ~= C.DEFAULT_VENDOR then
		add({ name = C.S.vendor })
	end
	for _, v in ipairs(C.S.vendors or {}) do
		add(v)
	end
	return out
end
function R.vendor(name)
	for _, v in ipairs(R.vendors()) do
		if v.name == name then
			return v
		end
	end
	return nil
end
-- Whom an item is bought from.
function R.from(key)
	local row = C.S.items[key]
	local f = row and row.from
	return (f ~= nil and f ~= C.DEFAULT_FROM and R.vendor(f) ~= nil) and f or C.S.vendor
end
-- Where a vendor stands, in words.
function R.where(v)
	local p = v.place
	if p == nil then
		return "the Marketplace (place not saved)"
	elseif require("portals").block(p) == R.MARKET then
		return "the Marketplace"
	end
	local n, e = require("travel").coords(p)
	if n ~= nil then
		return string.format("%.1f%s %.1f%s", math.abs(n), n < 0 and "S" or "N", math.abs(e), e < 0 and "W" or "E")
	end
	return "indoors, where you saved them"
end

function R.counts()
	local want, out = {}, {}
	for _, i in ipairs(C.all_items()) do
		want[i.name] = true
		out[i.name] = 0
	end
	for _, it in ipairs(game.inventory.items()) do
		local n = it.name
		if want[n] then
			out[n] = out[n] + (it.stack or 1)
		end
	end
	return out
end

-- What is at or under its low mark: each { name, count }, the count bringing it to its target.
-- `from`: only what that vendor sells.
-- `topup` (R.topup, while a trip you asked for runs): everything under its target, not only what is low.
function R.needed(counts, from, topup)
	counts = counts or R.counts()
	if topup == nil then
		topup = R.topup
	end
	local out = {}
	for _, i in ipairs(C.all_items()) do
		local row = C.S.items[i.key]
		local have = counts[i.name] or 0
		local v = R.from(i.key)
		if row.on and (topup or have <= row.low) and row.target > have and (from == nil or from == v) then
			table.insert(out, { name = i.name, count = row.target - have, target = row.target, vendor = v })
		end
	end
	return out
end

local function step(text)
	R.status = text
	C.info(text)
end

-- /autobank only toggles: typed once, and again when the server says that turned it off.
local function vendor_bank_on()
	if not C.S.vendor_bank then
		return true
	end
	for _ = 1, 2 do
		bank_mode = nil
		C.type("/autobank")
		C.wait_for(function() return bank_mode ~= nil end, 4)
		if bank_mode == true then
			return true
		elseif bank_mode == nil then
			return false
		end
		task.sleep(1200)
	end
	return false
end


-- Which stretches of land you and a place stand on, as Pyreal tells them apart (cliffs and water part them), for the log.
function R.land_words(to)
	if type(to) ~= "table" or nav.where == nil then
		return
	end
	local W = require("way")
	local ok1, a = W.await(nav.where(game.player.position), 3)
	local ok2, b = W.await(nav.where(to), 3)
	if ok1 == true and ok2 == true and type(a) == "table" and type(b) == "table" and a.area ~= nil and b.area ~= nil then
		C.info("The land here is %s; where the walk goes is %s%s.", tostring(a.area), tostring(b.area), a.area == b.area and " too: there's a way on foot" or ": cliffs or water between")
	end
end
-- Walks to what `target()` answers until `there()` (`far`: by any way there is), trying again when the walk is broken off: the
-- server taking over the character's movement (as it does about a landing), or a world not yet all
-- loaded, ends a walk after a step or two. Answers true, or false and why.
local TRIES = 6
-- `early`: `there` also ends a walk partway, as soon as it answers true.
function R.walk_to(target, there, far, label, early)
	local why = nil
	local before = C.arrivals()
	local stuck = 0
	-- On a trip (travel.lua), once a walk that recalled or took a portal still failed, no more recalls: Pyreal
	-- would cast the same recall to the same spot again and again.
	local no_recall = R.in_trip and R.no_recall or false
	local dropped, passed = false, nil
	-- (Off a cliff on the way: how many times, and the tries without a way since.)
	local downs, nones = 0, 0
	for try = 1, TRIES do
		if C.cancelled then
			return false, "cancelled"
		end
		local to = target()
		if to == nil then
			return false, "nowhere to walk to"
		end
		if early and there() then
			return true
		end
		local opts = far and {} or { portals = false, recalls = false }
		if far and no_recall then
			opts.recalls = false
		end
		opts.early = early and there or nil
		local arrived = C.arrivals()
		-- After sticking twice, Pyreal's own walk alone: Big Brother's way round portals led into the same corner.
		opts.plain = (stuck or 0) >= 2 or nil
		local ok, r = nil, nil
		-- (A shut door it ends at is seen to here, its key used or its lever pulled, and the same walk goes on.)
		for _ = 1, 20 do
			ok, r = require("step").go(to, opts)
			if ok or string.find(tostring(r), "^door_shut") == nil or C.cancelled or C.hold ~= nil or there() or require("way").at_door(there) ~= true then
				break
			end
		end
		if C.cancelled then
			return false, "cancelled"
		end
		-- Broken off on purpose (see death.lua).
		if C.hold ~= nil then
			return false, "stopped on the way", "hold"
		end
		if ok or there() then
			return true
		end
		if not far and C.teleporting(before) then
			-- Learned: that portal reaches further than the walk allowed for, and the way into it is marked.
			pcall(function()
				local e = require("portals").entered
				if e ~= nil and not e.unsure and e.at ~= nil then
					local S = require("step")
					S.wrong(S.meters(e.at), e.name)
					C.info("A walk was taken by %s on the way; Big Brother keeps further from it now.", tostring(e.name))
				end
			end)
			return false, "a portal took you on the way", "portal"
		end
		why = tostring(r)
		-- Pyreal's own automation in the way, or paused: every try would be refused the same.
		local refused = require("pyauto").refusal(why)
		if refused ~= nil then
			return false, refused, why
		end
		if far and C.arrivals() > arrived and not no_recall then
			no_recall = true
			if R.in_trip then
				R.no_recall = true
			end
		end
		-- Asked again at once these answer the same: once more, in case the land was still loading. Then what's in the
		-- way is found and dealt with (way.lua: a door, a ledge, a pit, off a cliff), once.
		local none = why == "no_path" or why == "no_route" or why == "no_target"
		local named = string.find(why, "^only_by_drop") ~= nil or string.find(why, "^door_shut") ~= nil
			or string.find(why, "^drop_") ~= nil or why == "too_many_replans"
		-- (Stood still in the very dungeon it goes to: something there is in the way. Never the way out of it.)
		local W = require("way")
		named = named or why == "stalled" and W.same_dungeon(to)
		nones = none and nones + 1 or 0
		if nones >= 2 or named or (why == "stuck" and (stuck or 0) >= 2) then
			if dropped then
				return false, passed or "no way there is known from here", none and why or "no_path"
			end
			dropped = true
			local ok2, w2, down = require("way").past(to, there)
			if ok2 or there() then
				return true
			elseif C.cancelled then
				return false, "cancelled"
			end
			passed = w2
			if down and downs < 2 and C.alive() then
				-- Down off it: on from the foot of it on foot alone (a recall or a portal would only lead back up).
				downs, nones, dropped = downs + 1, 0, false
				far, before = false, C.arrivals()
				pcall(R.land_words, to)
			end
			-- (Off any edge straight toward it only where the dungeon's rooms aren't known: the way there knows its own drops.
			-- 31 Dec 06:40: stepped off 3, 6 and 10 m toward a spot 100 m off, by Tusker Abode's pit.)
			local blind = w2 == nil or string.find(tostring(w2), "aren't known", 1, true) ~= nil
			if not down and not (blind and require("step").drop_toward(to)) and not (why == "stuck") then
				return false, passed or "no way there is known from here", none and why or "no_path"
			end
		end
		if why == "dead" then
			return false, "you died"
		end
		-- (Stood still, going nowhere: not the same journey again from the same spot. The trip takes another way.)
		if why == "stalled" and far and not W.same_dungeon(to) then
			return false, "the way from here went nowhere", why
		end
		if try < TRIES then
			C.info((label or "Restock") .. ": the walk broke off (%s); trying again (%d of %d).", require("step").blocker ~= nil and require("step").blocker.name .. " in the way" or why, try + 1, TRIES)
			if why == "stuck" then
				-- Not the same way into the same corner: out of it first.
				stuck = (stuck or 0) + 1
				require("step").unstick()
			end
			task.sleep(why == "player_moving" and 5500 or (why == "stuck" and 500 or 2000))
			if there() then
				return true
			end
		end
	end
	return false, "could not walk there (" .. tostring(why) .. ")", why
end

-- To the vendor, its wares open. Answers true, or false and why.
local function reach_vendor(v)
	local name = v.name
	local place = v.place
	local function vendor_object()
		return game.world:first({ name = name, sort = "distance" })
	end
	if vendor_object() == nil and place ~= nil and require("portals").block(place) ~= R.MARKET then
		-- Away from the Marketplace: by whatever way travel knows.
		step("Restock: travelling to " .. name .. ".")
		local ok, why = require("travel").to(place)
		if not ok and vendor_object() == nil then
			return false, "could not get to " .. name .. " (" .. tostring(why) .. ")"
		end
	elseif vendor_object() == nil then
		step("Restock: recalling to the Marketplace.")
		local ok, why = C.recall(function() return C.type("/mp") end)
		if not ok and not C.cancelled then
			C.info("Restock: %s; recalling again.", tostring(why))
			ok, why = C.recall(function() return C.type("/mp") end)
		end
		if not ok then
			return false, why
		end
	end
	step("Restock: walking to " .. name .. ".")
	local o = vendor_object()
	if o == nil then
		if place == nil then
			return false, name .. " is not in sight, and where they stand is not saved"
		end
		local walked, why = R.walk_to(function() return place end, function() return vendor_object() ~= nil end)
		if not walked then
			return false, why
		end
		C.wait_for(function()
			o = vendor_object()
			return o ~= nil or C.cancelled
		end, 10)
	end
	if C.cancelled then
		return false, "cancelled"
	end
	if o == nil then
		return false, name .. " is not in sight"
	end
	if (o:distance() or 99) > 3 then
		local walked, why = R.walk_to(function()
			o = vendor_object() or o
			return o.id
		end, function()
			return (o:distance() or 99) <= 3
		end)
		if not walked then
			return false, why
		end
	end
	for _ = 1, 3 do
		if C.cancelled then
			return false, "cancelled"
		end
		pawait(act.use(o.id))
		if C.wait_for(function()
			local v = vendor.info()
			return v ~= nil and v.id == o.id
		end, 4) then
			return true
		end
	end
	return false, "the vendor's window did not open"
end
R.reach_vendor = reach_vendor

-- Buys what is needed from the open vendor. Answers true, or false and why.
local function buy(from)
	local want = R.needed(nil, from)
	if #want == 0 then
		return true
	end
	local stock = {}
	for _, row in ipairs(vendor.info().stock or {}) do
		stock[row.name] = row
	end
	local order, cost, missing = {}, 0, {}
	for _, w in ipairs(want) do
		local row = stock[w.name]
		if row == nil then
			table.insert(missing, w.name)
		else
			cost = cost + w.count * (tonumber(row.price) or 0)
			if w.name == "Massive Mana Charge" then
				-- These don't stack: the vendor sells one a line.
				for _ = 1, w.count do
					table.insert(order, { id = row.id, count = 1 })
				end
			else
				table.insert(order, { id = row.id, count = w.count })
			end
			step(string.format("Restock: buying %d %s.", w.count, w.name))
		end
	end
	if #missing > 0 then
		C.say("Restock: the vendor doesn't sell %s.", table.concat(missing, ", "))
	end
	if #order == 0 then
		return false, "the vendor sells none of it"
	end
	if not vendor_bank_on() then
		C.info("Restock: Vendor Bank Mode was not confirmed; buying with what you carry.")
	end
	if vendor.info() == nil then
		return false, "the vendor's window closed"
	end
	local ok, why = pawait(vendor.buy(order))
	-- (Pyreal 0.5.7 leaves alone what you put in the vendor's Buy or Sell list yourself, and sends no order of a
	-- plugin's then.)
	if not ok and string.find(string.lower(tostring(why)), "pending cart", 1, true) then
		return false, "the vendor's window has items in its Buy or Sell list that you put there; Big Brother leaves them alone and buys nothing. Clear the list (or finish your sale), then press Resupply Now"
	end
	task.sleep(1500)
	if #R.needed(nil, from) > #missing and cost > 0 and cost <= C.S.withdraw_limit and vendor.info() ~= nil then
		step(string.format("Restock: withdrawing %d pyreals and trying once more.", math.ceil(cost)))
		C.type("/b w p " .. tostring(math.ceil(cost)))
		task.sleep(2500)
		-- Counted again: part of the first order may have come.
		order = {}
		for _, w in ipairs(R.needed(nil, from)) do
			local row = stock[w.name]
			if row ~= nil then
				for _ = 1, w.name == "Massive Mana Charge" and w.count or 1 do
					table.insert(order, { id = row.id, count = w.name == "Massive Mana Charge" and 1 or w.count })
				end
			end
		end
		if vendor.info() ~= nil then
			ok, why = pawait(vendor.buy(order))
			task.sleep(1500)
		end
	end
	local short = R.needed(nil, from)
	if #short > 0 then
		local names = {}
		for _, w in ipairs(short) do
			table.insert(names, w.name)
		end
		return false, "still low on " .. table.concat(names, ", ") .. (ok and "" or (" (" .. tostring(why) .. ")"))
	end
	return true
end

local cast_recall
R.PORTAL_RECALL, R.LIFESTONE_RECALL = PORTAL_RECALL, LIFESTONE_RECALL
-- Cast through R, so travel can too.
function R.cast_recall(spell, seconds)
	return cast_recall(spell, seconds)
end
function cast_recall(spell, seconds)
	return C.recall(function()
		local fight = require("dereth.combat")
		local ok, why = false, nil
		-- (The stance is asked for again when it didn't take: 27 Dec, three callouts ended at "not_in_magic_mode".)
		for try = 1, 3 do
			ok, why = fight.ready_magic({})
			if ok or why == "no_caster" or C.cancelled or not C.alive() then
				break
			end
			task.sleep(700)
		end
		if not ok then
			return false, why
		end
		require("recallhelp").casting()
		return pawait(magic.cast(spell))
	end, seconds)
end

-- How long a walk after a Portal Recall may be, seconds, and still the way back.
local RECALL_WALK = 300

-- Big Brain Mode: the way back worked out, not set. Portal Recall when the last portal taken lands near where
-- the trip began; otherwise travel, which weighs scanned portals, the lifestone and the Town Network.
local function big_brain(origin)
	if origin == nil then
		return false, "where you started is not known"
	end
	local W, V = require("portals"), require("travel")
	local function home()
		local s = V.seconds(game.player.position, origin)
		return W.block(game.player.position) == W.block(origin) and (s == nil or s < 60)
	end
	if home() then
		return R.walk_to(function() return origin end, function() return false end, true)
	end
	local t = W.through()
	local s = t and V.seconds(t.to, origin)
	if t ~= nil and (W.block(t.to) == W.block(origin) or s ~= nil and s <= RECALL_WALK) then
		step(string.format("Restock: Big Brain: Portal Recall to %s, the last portal you took, then walking.", W.short(t.name)))
		local ok, why = cast_recall(PORTAL_RECALL)
		if C.cancelled then
			return false, "cancelled"
		end
		if ok then
			local there, why2 = R.walk_to(function() return origin end, function() return false end, true)
			if there or C.cancelled then
				return there, why2
			end
			C.info("Restock: Big Brain: walking from the recall failed (%s); travelling another way.", tostring(why2))
		else
			C.info("Restock: Big Brain: Portal Recall failed (%s); travelling another way.", tostring(why))
		end
	else
		step("Restock: Big Brain: travelling back by the quickest way known (scanned portals, lifestone, Town Network).")
	end
	return V.to(origin)
end

-- Back to where the trip began. Answers true, or false and why.
local function go_back(origin)
	if C.S.big_brain then
		return big_brain(origin)
	end
	local how = C.S.return_by
	if how == "stay" then
		return false, "set to stay at the vendor"
	end
	step("Restock: heading back (" .. how .. ").")
	local ok, why = true, nil
	if how == "lifestone" then
		ok, why = C.recall(function() return C.type("/ls") end)
	elseif how == "portal recall" then
		ok, why = cast_recall(PORTAL_RECALL)
	elseif how == "lifestone recall" then
		ok, why = cast_recall(LIFESTONE_RECALL)
		if ok then
			require("travel").learn_tie()
		end
	elseif how == "town network" then
		local portal = game.world:first({ name_contains = "Portal to Town Network", sort = "distance" })
		if portal == nil then
			return false, "the Town Network portal is not in sight"
		end
		require("step").go(portal.id)
		ok, why = C.recall(function() return pawait(act.use(portal.id)) end)
	end
	if C.cancelled then
		return false, "cancelled"
	end
	if not ok then
		C.info("Restock: %s; trying to travel back from here.", tostring(why))
	end
	if not C.S.walk_back then
		return false, "walking back is switched off"
	end
	if origin == nil then
		return false, "where you started is not known"
	end
	-- A long way: by portals and recalls too.
	return R.walk_to(function() return origin end, function() return false end, true)
end

R.go_back = go_back

-- The whole trip. Call inside a task. Answers whether it restocked.
function R.trip(reason)
	local done = false
	-- Asked for: everything is brought up to its target; and with nothing under it, no trip.
	local asked = reason == "you asked"
	if asked and #R.needed(nil, nil, true) == 0 then
		R.status = "Restock: everything is at its target already"
		C.say("Restock: nothing to buy: everything you restock is at its Target already.")
		return true
	end
	R.topup = asked
	-- Tank stopped by its own give-up after a death (not ready within 5 minutes: out of components, say): once
	-- you're restocked, it hunts again, as After You Die (keep hunting) meant. A stop of yours stays a stop.
	local tk = C.ask_tank() or {}
	local again = not tk.running and string.find(tostring(tk.why or ""), "after dying", 1, true) ~= nil
	local ran, why = C.run("the restock trip", function()
		step("Restock: starting (" .. reason .. ").")
		if C.cancelled then
			return "stay"
		end
		local p = game.player.position
		local origin = p and { cell = p.cell, x = p.x, y = p.y, z = p.z } or nil
		-- Each vendor something is wanted from, the default first.
		local order, seen = { C.S.vendor }, { [C.S.vendor] = true }
		for _, w in ipairs(R.needed()) do
			if not seen[w.vendor] then
				seen[w.vendor] = true
				order[#order + 1] = w.vendor
			end
		end
		if #order > 1 and #R.needed(nil, C.S.vendor) == 0 then
			table.remove(order, 1)
		end
		local ok, err = true, nil
		done = true
		for _, name in ipairs(order) do
			ok, err = reach_vendor(R.vendor(name) or { name = name })
			if ok then
				ok, err = buy(name)
				pcall(vendor.close)
			end
			done = done and ok
			if not ok then
				R.status = "Restock: " .. tostring(err)
				C.say(R.status .. ".")
			end
			if C.cancelled or err == "you died" then
				break
			end
		end
		if C.cancelled or err == "you died" then
			return "stay"
		end
		-- (A quest under way goes back by itself, fighting its way in. Walked back to where it was, you stood among them
		-- with nothing running: 31 Dec 09:38, dead a minute after "done, and back".)
		if require("qscript").running ~= nil then
			step("Restock: done. The quest goes on from here.")
			return
		end
		local back, err2 = go_back(origin)
		if not back then
			R.status = "Restock: not back where you started: " .. tostring(err2)
			C.say(R.status .. ".")
			return "stay"
		end
		step(done and "Restock: done, and back." or "Restock: back, but not restocked.")
		if done then
			pcall(function()
				if C.S.toasts ~= false then
					ui.toast("Restock: done, and back.", 5)
				end
			end)
		end
	end)
	R.topup = nil
	if not ran then
		step("Restock: " .. tostring(why) .. ".")
		next_try = os.time() + 60
		return false
	end
	failures = done and 0 or failures + 1
	next_try = os.time() + (done and AFTER or AFTER_FAILURE)
	if done and again and not C.ask_tank().running then
		C.say("Restock done: hunting again (Tank had stopped after your death: %s).", tostring(tk.why))
		require("tank").hunt(true)
	end
	if not done then
		C.toast("Restock: the trip didn't work (%s). Trying again at %s; Resupply Now goes at once.", tostring(R.status), os.date("%H:%M", next_try))
	end
	return done
end

-- Every partial stack of one name (pyreal peas, tapers, scarabs...) merged by Tank, a merge at a time.
function R.stack()
	local T = require("tank")
	local ok, said = T.ask("bb_do", { what = "stack" })
	return ok, said
end
function R.deposit()
	local ok, why = C.type("/b d")
	R.bank_status = ok and ("Deposited at " .. os.date("%H:%M:%S")) or ("Deposit failed: " .. tostring(why))
	if C.S.bank_stack then
		local done = R.stack()
		if done then
			R.bank_status = R.bank_status .. ", stacking"
		end
	end
	return ok
end

-- What the bank keeps, and its letter in the bank's commands.
R.CURRENCIES = { { "Pyreals", "p" }, { "Trade notes (250k)", "n" }, { "Luminance", "l" }, { "Conquest Coins", "c" },
	{ "Soul Fragments", "s" }, { "Event Tokens", "e" }, { "Legendary Keys", "k" } }
-- Moves `amount` of a currency into (`d`) or out of (`w`) the bank. Answers the command typed, or nil.
function R.bank_command(way, currency, amount)
	local letter = "p"
	for _, c in ipairs(R.CURRENCIES) do
		if c[1] == currency then
			letter = c[2]
		end
	end
	amount = math.floor(tonumber((string.gsub(tostring(amount or ""), "[,%s]", ""))) or 0)
	if amount <= 0 then
		C.say("Type how many first.")
		return nil
	end
	return string.format("/b %s %s %.0f", way, letter, amount)
end

function R.reset()
	next_try, failures = 0, 0
end

-- Automatic trips and deposits happen only while Tank is hunting.
local last_deposit, last_check = os.time(), 0
-- Low on something, and why no trip goes for it yet: nil when nothing is low or a trip is about to go.
function R.waiting()
	local want = R.needed()
	if #want == 0 then
		return nil
	end
	local what = want[1].name
	if not C.S.restock_auto then
		return what .. " is low; restocking by itself is off (Resupply Now goes)"
	elseif C.job ~= nil then
		return what .. " is low; waiting until Big Brother is done " .. tostring(C.job)
	elseif not C.hunting() then
		return what .. " is low; a trip goes once you're hunting (Resupply Now goes at once)"
	elseif os.time() < next_try then
		return what .. " is low; " .. (failures > 0 and "the last trip failed" or "a trip just went") .. ", trying again at " .. os.date("%H:%M", next_try)
	elseif R.asking() then
		return what .. " is low; waiting for you: Resupply Now (Alt+Shift+R) goes"
	end
	return nil
end

-- Whether the character is indoors (a dungeon, or a building): an automatic trip there would mean the long way back.
function R.indoors()
	local p = game.player.position
	return p ~= nil and p.cell ~= nil and p.cell % 0x10000 >= 0x100
end
-- Whether an automatic trip asks first: always in a dungeon, and everywhere with Ask before a trip on.
function R.asking()
	return C.S.restock_ask ~= false or R.indoors()
end
local waiting_at, waiting_was = -10, nil
local plain_waiting = R.waiting
-- Counting the pack is work: once every 5 seconds is enough for a status line.
function R.waiting()
	if os.time() - waiting_at >= 5 then
		waiting_at = os.time()
		local ok, w = pcall(plain_waiting)
		waiting_was = ok and w or nil
	end
	return waiting_was
end

-- "Cannot deposit while busy. Complete your movement and try again!": tried again 30 s later, when you may have
-- stopped, rather than a whole bank_seconds later. (24 Dec: 10 s, and in a long fight that was /b d over and over.)
C.on("chat.line", function(e)
	if string.find(tostring(e.text or ""), "Cannot deposit while busy", 1, true) then
		last_deposit = os.time() - math.max(30, C.S.bank_seconds or 300) + 30
	end
end)

-- Whether Tank is between fights: not fighting, healing or debuffing, and you're not hurt.
function R.between_fights()
	local st = tostring(C.tank.state or "")
	if st == "Fighting" or st == "Healing" or st == "Buffing" then
		return false
	end
	-- RynthAI says no such words (its state is what it's doing): its fighting, looting or healing at work is a fight.
	local okR, RY = pcall(require, "rynth")
	if okR and RY.on() then
		for _, key in ipairs({ "combat", "loot", "vitals" }) do
			local ok, sv = pcall(function() return automation.state(key) end)
			local s = ok and type(sv) == "table" and tostring(sv.state or "") or ""
			if s == "Running" or s == "Wanting" or s == "WaitingForServer" then
				return false
			end
		end
	end
	if C.vitals_hold(false) ~= nil then
		return false
	end
	local h = game.player.health
	return not (h and h.max and h.max > 0 and (h.current or 0) / h.max < 0.9)
end

function R.tick()
	if C.job ~= nil or not C.hunting() or not C.alive() then
		return
	end
	local now = os.time()
	-- (24 Dec: every 90 seconds was too often. 1 1/2 minutes, the old default, becomes 5; one you chose stays.)
	if not C.S.bank_5min then
		C.S.bank_5min = true
		if C.S.bank_seconds == 90 then
			C.S.bank_seconds = 300
		end
		C.save()
	end
	-- Not in the middle of a fight: the server refuses it then ("Cannot deposit while busy"), and it was typed
	-- three times in the fight a death report showed. It waits until Tank is between fights.
	local every = math.max(30, C.S.bank_seconds)
	if C.S.bank_auto and now - last_deposit >= every and (R.between_fights() or (now - last_deposit >= every * 5 and C.vitals_hold(false) == nil)) then
		last_deposit = now
		R.deposit()
	end
	if C.S.restock_auto and now >= next_try and now - last_check >= CHECK then
		last_check = now
		local want = R.needed()
		if #want > 0 then
			if R.asking() then
				-- Not gone by itself: you're told (again every 10 minutes) and choose when.
				if now - (R.asked_at or 0) >= 600 then
					R.asked_at = now
					C.toast("Restock due: low on %s. Press Resupply Now (Alt+Shift+R) when you're ready to go%s.", want[1].name,
						R.indoors() and " (Big Brother never leaves a dungeon by itself)" or "")
				end
			else
				C.spawn("restock", R.trip, "low on " .. want[1].name)
			end
		else
			R.asked_at = nil
		end
	end
end

return R
