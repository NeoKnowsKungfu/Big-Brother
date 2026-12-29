-- Tinker for me: the plan's bags put on the piece, one at a time. (29 Dec 11:10: UtilityBelt's AutoTinker for Decal.)
--
-- A failed tinker destroys the piece, so: one press does the next step and goes on by itself only while the chance is at
-- least what you set (100% to begin with); below it, it stops and says the chance, and the next press is your yes to that
-- one. Below "Stop below" it's never tried. The chance the game itself gives is what counts, where it asks (your character's
-- craft question option); else the Tinkering Guide's. The bag: the lowest workmanship that still keeps the chance up.

local C = require("core")
local TK = require("tinker")
local TR = { running = false, status = "", auto = 100 }

-- Full bags of `mat` carried: { id, work } each, worst workmanship first.
function TR.bags(mat)
	local out = {}
	for _, it in ipairs(game.inventory.items()) do
		if it.class == "Salvage" then
			local m, units, w, n = it:int(131), it:int(92), it:int(105), it:int(170)
			if m == mat and (units or 0) >= 100 then
				out[#out + 1] = { id = it.id, work = w and w / math.max(1, n or 1) or 1 }
			end
		end
	end
	C.sort(out, function(a, b) return a.work < b.work end)
	return out
end
-- The bag for a step: the worst that keeps at least `least` (0 to 1), else the best there is; and its chance.
function TR.bag(step, f, done, least)
	local you = TK.you()
	local pick, chance = nil, 0
	for _, b in ipairs(TR.bags(step.salvage.mat)) do
		local c = TK.chance(you[step.salvage.skill] or 0, step.salvage.mat, f.work or 5, b.work, done, step.imbue, you.lum, you.smith)
		if pick == nil or c > chance then
			pick, chance = b, c
		end
		if c >= least then
			return b, c
		end
	end
	return pick, chance
end
local function read(id)
	local ok, a = pawait(act.appraise(id))
	if not ok or type(a) ~= "table" then
		return nil
	end
	return { done = tonumber((a.ints or {})[171]) or 0, imbued = tonumber((a.ints or {})[179]) or 0 }
end
local function pct(c)
	return string.format("%d%%", math.floor(c * 100 + 0.5))
end

-- The server's own question, with its chance: Yes only at what was allowed for this one.
C.on("craft.confirm", function(e)
	local a = TR.asked
	if a == nil then
		return
	end
	local real = tonumber(e.chance) or tonumber(string.match(tostring(e.text or ""), "(%d+%.?%d*)%s*%%"))
	if real ~= nil and real > 1 then
		real = real / 100
	end
	a.real = real or a.chance
	a.yes = e.item == a.bag and e.target == a.item and a.real + 0.0001 >= a.least
	C.spawn("tinker answer", function()
		pawait(act.confirm(e.question, a.yes))
	end)
end)

-- One bag on the piece: true; or false and why ("gone": it was destroyed).
function TR.one(bag, id, chance, least)
	local before = read(id)
	if before == nil then
		return false, "the piece couldn't be looked at"
	end
	TR.asked = { bag = bag.id, item = id, chance = chance, least = least }
	local ok, err = pawait(act.use_on(bag.id, id))
	local a = TR.asked
	-- (The answer to the question and its outcome come a moment after.)
	C.wait_for(function() return game.world:get(bag.id) == nil or game.world:get(id) == nil or a.yes == false end, ok and 10 or 4)
	TR.asked = nil
	if a.yes == false then
		return false, string.format("the game gives it %s, under your %s: not done", pct(a.real), pct(least)), a.real
	end
	if game.world:get(id) == nil then
		return false, "gone"
	end
	local after = read(id)
	if after ~= nil and (after.done > before.done or after.imbued ~= before.imbued) then
		return true, nil, a.real
	end
	return false, not ok and tostring(err) or "the game did nothing with it"
end

-- The next step or steps of a plan, inside a task. `f`: the piece (TK.facts, with its id).
function TR.go(steps, f)
	local item = game.world:get(f.id)
	if item == nil then
		return "Read My Packs or Plan Selected Item again: that piece isn't where it was."
	end
	if item.wielder ~= nil then
		return "Take it off first: you can't tinker what you wear."
	end
	local now = read(f.id)
	if now == nil then
		return "The piece couldn't be looked at."
	end
	local stop, auto, first, did = TK.stop / 100, TR.auto / 100, true, 0
	for _, s in ipairs(TK.worth(steps)) do
		if s.n > now.done then
			if TR.stopping or C.cancelled then
				return string.format("Stopped, %d done.", did)
			end
			if s.foolproof then
				return string.format("%d done. What's left is foolproof (%s): use those bags yourself.", did, s.salvage.name)
			end
			local bag, chance = TR.bag(s, f, s.n - 1, math.max(stop, auto))
			if bag == nil then
				return string.format("%d done. Next: %s, and you have no full bag of it.", did, s.salvage.name)
			elseif chance + 0.0001 < stop then
				return string.format("%d done. Next: %s at %s, below your %d%% stop. Left alone.", did, s.salvage.name, pct(chance), TK.stop)
			elseif not first and chance + 0.0001 < auto then
				return string.format("%d done. Next: %s at %s. A failure destroys it: press Tinker Next Step if you want to risk it.", did, s.salvage.name, pct(chance))
			elseif first and chance + 0.0001 < auto and TR.warned ~= f.id .. ":" .. s.n then
				-- (The first press only tells you, when it's a risk; the second is your yes.)
				TR.warned = f.id .. ":" .. s.n
				return string.format("Next: %s (workmanship %.1f bag) at %s. A failure destroys %s. Press again to do it.", s.salvage.name, bag.work, pct(chance), f.name)
			end
			TR.status = string.format("%s: %s, tinker %d, %s...", f.name, s.salvage.name, s.n, pct(chance))
			TR.tell()
			local ok, why = TR.one(bag, f.id, chance, first and stop or auto)
			TR.warned = nil
			if not ok then
				return why == "gone" and string.format("It failed: %s is gone (%s at %s).", f.name, s.salvage.name, pct(chance)) or string.format("%d done. %s: %s.", did, s.salvage.name, why)
			end
			C.say("Tinkered %s with %s: tinker %d of 20.", f.name, s.salvage.name, s.n)
			did, first = did + 1, false
			task.sleep(500)
		end
	end
	return string.format("%d done: that's every tinker worth trying.", did)
end
function TR.tell() end
function TR.run(steps, f, done)
	if TR.running then
		TR.stopping = true
		return
	end
	TR.running, TR.stopping = true, false
	C.spawn("tinker for me", function()
		local ok, said = pcall(TR.go, steps, f)
		TR.running, TR.asked = false, nil
		TR.status = tostring(said)
		C.say("Tinkering: %s", TR.status)
		TR.tell()
		if ok and done ~= nil then
			done()
		end
	end)
end
return TR
