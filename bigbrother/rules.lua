-- Conquest's rules, kept while Big Brother hunts (26 Dec, from the server's #server-rules):
--
-- UCM dungeons (Treasure Vault, Olthoi X, Misery of Magic, Hatred Tunnels, and since 21 Sep every UCM dungeon): one
-- character on ONE spawn, standing still. Camping two or more spawns is disciplined. Hunting where you stand in one,
-- Big Brother anchors you where you start and keeps you within RU.LEASH metres (your own anchor distance when it's
-- shorter). A route, or RynthAI's dungeon hunt, walks between spawns: Big Brother says so once rather than changing
-- your settings.
--
-- PvP: plugins that act for you in PvP are banned (the PvP addendum, 4 May: scripts, autocast). While you're PK or PK
-- Lite, Big Brother stops hunting and stays out of it until you're not.

local C = require("core")
local RU = {}

RU.LEASH = 15
RU.EVERY = 2
RU.PK_BITS = 0x04 + 0x40 -- PlayerKillerStatus (property 134): PK, PK Lite
RU.said = {}
RU.ucm = nil -- the UCM place you're in, its guide entry
local at = -100

-- The guide's UCM places, by landblock.
local by_lb = nil
local function ucm_blocks()
	if by_lb ~= nil then
		return by_lb
	end
	by_lb = {}
	local ok, G = pcall(require, "guide")
	if ok then
		for _, g in ipairs(G.all()) do
			if g.ucm and type(g.lbs) == "table" then
				for _, lb in ipairs(g.lbs) do
					by_lb[lb] = g
				end
			end
		end
	end
	return by_lb
end
function RU.reset()
	by_lb = nil
end

-- The UCM place `p` (default: where you are) is in, or nil.
function RU.ucm_at(p)
	p = p or game.player.position
	if p == nil or p.cell == nil or p.cell % 0x10000 < 0x100 then
		return nil
	end
	local g = ucm_blocks()[math.floor(p.cell / 0x10000)]
	if g ~= nil then
		return g
	end
	-- A UCM dungeon whose landblock isn't known: by the portal that brought you here.
	local okp, t = pcall(function() return require("portals").through() end)
	if okp and t ~= nil and type(t.to) == "table" and t.to.cell ~= nil and math.floor(t.to.cell / 0x10000) == math.floor(p.cell / 0x10000) then
		local name = string.lower(tostring(t.name or ""))
		for _, e in pairs(ucm_blocks()) do
			local short = string.lower(string.match(e.name, "^([^%(]-)%s*%(") or e.name)
			if name ~= "" and string.find(name, short, 1, true) then
				return e
			end
		end
	end
	return nil
end

-- How far an anchor lets you go: shorter in a UCM dungeon.
function RU.leash()
	local mine = tonumber(C.S.anchor_leash) or 30
	if RU.ucm ~= nil then
		return math.min(mine, RU.LEASH)
	end
	return mine
end

-- Whether you're flagged PK or PK Lite (nil when the game doesn't say).
function RU.pk()
	local ok, n = pcall(game.player_int, 134)
	if not ok or type(n) ~= "number" then
		return nil
	end
	return bit32.band(n, RU.PK_BITS) ~= 0
end

local function once(key, fmt, ...)
	if RU.said[key] then
		return
	end
	RU.said[key] = true
	C.toast(fmt, ...)
end

local function hunting()
	return C.tank ~= nil and (C.tank.mode == "hunting" or C.tank.mode == "monitoring")
end

-- One look.
function RU.tick()
	if os.clock() - at < RU.EVERY then
		return
	end
	at = os.clock()
	if not C.in_world() then
		return
	end
	-- PvP: no automation while flagged.
	if RU.pk() == true then
		if hunting() or C.job ~= nil then
			once("pk", "You're PK: Big Brother stopped hunting. Conquest bans plugins that act for you in PvP; it stays out of it until you're not PK (/pk off).")
			pcall(function() require("tank").act("stop") end)
			if C.job ~= nil then
				C.cancel("PvP")
			end
			pcall(function() require("slide").release("you're PK") end)
		end
		return
	elseif RU.said.pk then
		RU.said.pk = nil
		C.say("You're not PK any more: Big Brother can hunt again (press Start Hunting).")
	end
	-- UCM: one spawn, standing still.
	local g = RU.ucm_at()
	if g ~= RU.ucm then
		RU.ucm = g
		RU.said.ucm_anchor, RU.said.ucm_route = nil, nil
	end
	if g == nil or not hunting() or C.job ~= nil then
		return
	end
	local A = require("anchor")
	if not A.no_route() then
		once("ucm_route", "%s is a UCM dungeon: Conquest allows one character on one spawn there, standing still, and a route walks between spawns. Set Route to none (Nav tab) and Big Brother keeps you on one.", g.name)
		return
	end
	local R = require("rynth")
	if R.on() and R.dunhunt then
		once("ucm_route", "%s is a UCM dungeon: Conquest allows one character on one spawn there, standing still. RynthAI's dungeon hunt walks the whole dungeon: hunt where you stand instead.", g.name)
		return
	end
	local here = game.player.position
	local d = A.spot ~= nil and A.distance(A.spot, here) or nil
	-- (Once: a Drop Anchor after it is yours to make.)
	if not RU.said.ucm_anchor and (A.spot == nil or d == nil or math.floor(A.spot.cell / 0x10000) ~= math.floor(here.cell / 0x10000)) then
		A.set_here("a UCM dungeon")
		once("ucm_anchor", "%s is a UCM dungeon: Conquest allows one character on one spawn there, standing still. Big Brother anchored you here and keeps you within %d m. Drop Anchor lets it go.", g.name, RU.leash())
	end
end

return RU
