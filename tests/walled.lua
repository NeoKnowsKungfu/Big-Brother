-- Go There on a walkthrough section that says "Talk to X" first; travel's walled-in places; no repeat recalls.
local ROOT = arg[1] or "bigbrother"
package.path = ROOT .. "/?.lua;" .. package.path
local pass, fail = 0, 0
local function check(name, ok) if ok then pass = pass + 1 print("pass", name) else fail = fail + 1 print("FAIL", name) end end
local function read(p) local f = io.open(p, "rb"); local t = f:read("a"); f:close(); return t end
files = { package = function(n) return read(ROOT .. "/" .. n) end }
package.loaded.core = setmetatable({ S = {} }, { __index = function() return function() end end })
package.loaded.quests = {}
local RQ = require("retail")
local text = [[• Talk to Jondor Torgren in Zaikhal.
• Travel to east side of Graveyard and speak to Jawaq ibn Janath at 65.3S 42.3W. Kill the Blight Lictor.]]
local who, at = RQ.first_person(text)
check("Radiant Blood section starts at Jondor Torgren, not the Graveyard", who == "Jondor Torgren" and at and at.cell == 2156920852)
local w2 = RQ.first_person("• Go to 65.3S 42.3W and talk to Jawaq ibn Janath.")
check("coordinates first: the coordinates stand", w2 == nil)
check("unknown person: nothing", RQ.first_person("• Talk to Nobody Atall in Nowhere.") == nil)

package.loaded.restock = { MARKET = 0x5756 }; chat = setmetatable({}, { __index = function() return function() end end })
package.loaded.towns = {}
package.loaded.portals = { list = function() return {} end, short = function(n) return n end, block = function() return 0 end }
package.loaded.stalk = { dungeon_of = function() return nil end }
local V = require("travel")
check("Jawaq (65.3S 42.3W) is in the walled Graveyard", V.walled({ ns = -65.3, ew = -42.3 }) ~= nil)
check("Blight Lictor cell is in it", V.walled({ cell = 0x4A2D0034, x = 147.4, y = 89.3, z = 0 }) ~= nil)
check("Zaikhal (Jondor) is not", V.walled({ cell = 2156920852, x = 54, y = 94.49, z = 124 }) == nil)
check("Black Hill area is not", V.walled({ ns = -50.4, ew = -62.1 }) == nil)

-- A far walk that recalled (arrived somewhere) and still found no way: the next tries cast no recall.
package.loaded.restock = nil
local arrivals, seen = 0, {}
package.loaded.core = setmetatable({ S = {}, cancelled = false, arrivals = function() return arrivals end, teleporting = function() return false end },
	{ __index = function(_, k) if k == "hold" then return nil end return function() end end })
task = { sleep = function() end }
package.loaded.step = { go = function(to, opts)
	seen[#seen + 1] = tostring(opts.recalls)
	if #seen == 1 then arrivals = arrivals + 1 end
	return false, "no_route"
end, unstick = function() end }
local R = require("restock")
R.in_trip = true
R.walk_to(function() return { ns = 1, ew = 1 } end, function() return false end, true, "Travel")
check("first try may recall; the next doesn't", seen[1] == "nil" and seen[2] == "false")
check("the trip remembers it", R.no_recall == true)
seen = {}
R.walk_to(function() return { ns = 1, ew = 1 } end, function() return false end, true, "Travel")
check("a later walk on the same trip doesn't recall at all", seen[1] == "false")
-- A dungeon's inside is tied to its entrance by who stands "in" it: Drocogst's landblock is the Radiant Blood
-- Stronghold, entered at Zaikhal.
do package.loaded.stalk=nil;local oc=package.loaded.core;package.loaded.core=setmetatable({S={},spawn=function(_,f) f() end},{__index=function() return function() end end})
 local SK=require("stalk");local d=SK.dungeon_of(0x00B9)
 check("Drocogst's landblock is the Radiant Blood Stronghold, its entrance in Zaikhal", d and d.name=="Radiant Blood Stronghold" and d.at and d.at.cell==2156855316)
 package.loaded.core=oc end
-- The Initiate quests' places: the Mhoire Armory (inside the Graveyard, entered by a door in a building there), The
-- Deep and Vaeshok on the Dark Isle (reached by its portal), the Mana Siphon in the Direlands (walked to).
do local oc=package.loaded.core;package.loaded.core=setmetatable({S={},spawn=function(_,f) f() end},{__index=function() return function() end end})
 package.loaded.stalk=nil;package.loaded.travel=nil;local SK=require("stalk");local V=require("travel")
 local d=SK.dungeon_of(0x00EA)
 check("the Mhoire Armory's inside, entered by its door at 0x482E0140", d and d.name=="Mhoire Armory" and d.at and d.at.cell==0x482E0140)
 local w=V.walled({cell=0x00EA0187,x=140.7,y=-107.8,z=-66})
 check("a spot inside the Mhoire Armory is in the walled Graveyard (so in by the Graveyard portal first)", w and w.name=="the Graveyard")
 local di=V.walled({cell=0xC6EA0100,x=174.6,y=60,z=-0.9});local va=V.walled({cell=0xCAEC0162,x=72,y=16.4,z=70.1})
 check("The Deep and Vaeshok are on the Dark Isle (in by its portal)", di and di.name=="the Dark Isle" and va and va.name=="the Dark Isle")
 check("the Mana Siphon (10.2S 75.1W) is walked to, not walled", V.walled({ns=-10.2,ew=-75.1})==nil)
 package.loaded.core=oc end
print("pass", pass, "fail", fail)
os.exit(fail == 0 and 0 or 1)
