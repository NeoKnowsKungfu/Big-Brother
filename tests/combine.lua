-- Salvage combining written into the loot file (tank/bbloot.lua's combine), against the files Tank ships.
package.path = "tank/?.lua;" .. package.path
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
package.preload["dereth.loot"] = function() return {} end
package.preload["lootwords"] = function() return setmetatable({}, { __index = function() return function() end end }) end
task = { spawn = function(f) f() end, sleep = function() end }
local saved = {}
files = { data_list = function() return {} end, save_data = function(p, t) saved[p] = t end }
local B = require("bbloot")
local lf = require("lootfile")
lf.load = function() return nil end
local FILE
B.S = { get = function(k) if k == "LootProfile" then return FILE end end }
local TEXT = {}
B.E = { read_file = function(_, n) return TEXT[n] end }
local function read(n) local f = io.open("tank/profiles/" .. n, "rb"); local t = f:read("a"); f:close(); return t end
-- The block as Tank reads it: its lines after the rules.
local function block(text)
	local i = string.find(text, "SalvageCombine", 1, true)
	return i and string.sub(text, i) or nil
end
local function check_len(text)
	local b = block(text)
	local lines = {}
	for l in string.gmatch(b, "([^\n]*)\n") do lines[#lines + 1] = (string.gsub(l, "\r$", "")) end
	local len, used, k = tonumber(lines[2]), 0, 3
	while used < len and k <= #lines do used = used + #lines[k] + 2; k = k + 1 end
	return used == len, lines
end
-- 1. No block: one made, every material 1-6,7,8,9,10.
FILE = "basic.utl"; TEXT[FILE] = read(FILE)
local said = B.act({ what = "combine", mats = { 23 } })
local t = saved["profiles/basic.utl"]
ok(said == "made" and t ~= nil and block(t) ~= nil, "no block: made " .. tostring(said))
local good, lines = check_len(t)
ok(good and lines[3] == "1" and lines[4] == "1-6,7,8,9,10" and lines[5] == "0", "its length and default: " .. table.concat(lines, "|"))
ok(lf.parse(t) ~= nil and #lf.parse(t).rules == 3, "the rules still read")
-- 2. Asked again: already.
TEXT[FILE] = t; package.loaded.bbloot = nil
ok(B.act({ what = "combine", mats = { 23 } }) == "already", "asked again: nothing to do")
-- 3. LootSnob: a block whose default is empty and each material its own: Green Garnet's kept if it has one.
B = (function() package.loaded.bbloot = nil; local b = require("bbloot"); b.S, b.E = B.S, B.E; return b end)()
FILE = "LootSnobV4-Pyreal041.utl"; TEXT[FILE] = read(FILE); saved = {}
said = B.act({ what = "combine", mats = { 23, 99 } })
t = saved["profiles/" .. FILE]
ok(said == "added" and t ~= nil, "LootSnob: a material without ranges added: " .. tostring(said))
good, lines = check_len(t)
ok(good, "LootSnob: the block's length right")
local n = tonumber(lines[5]); ok(n == 73 and lines[#lines] == "0", "one more material, the 0 after kept: " .. tostring(n))
local found = false
for k = 6, #lines - 1, 2 do if lines[k] == "99" and lines[k + 1] == "1-6,7,8,9,10" then found = true end end
ok(found, "the new material's ranges")
ok(#lf.parse(t).rules == #lf.parse(TEXT[FILE]).rules, "the rules unchanged")
-- 4. A big file on a slower PC: the reading pauses whenever the entry is nearly out of time, not only every 25 rules.
do
	local rests, n = 0, #lf.parse(read("LootSnobV4-Pyreal041.utl")).rules
	task.budget_left = function() return 1 end
	lf.parse(read("LootSnobV4-Pyreal041.utl"), function() rests = rests + 1 end)
	task.budget_left = nil
	ok(rests == n, "nearly out of time: a pause after every rule (" .. rests .. " of " .. n .. ")")
end
-- 5. What goes to the mule, asked as a service (where task.sleep is refused), for a full pack.
do
	local osleep = task.sleep
	task.sleep = function() error("task.sleep can only be called inside task.spawn") end
	__acx = __acx or require("acx")
	game = { world = { get = function(_, id) return { id = id, name = "Item " .. id } end } }
	B.E.profile = { classify = function(_, o) return o.id % 2 == 0 and { action = "keep" } or nil end }
	local ids = {}
	for i = 1, 98 do ids[i] = i end
	local okc, out = pcall(B.act, { what = "classify", ids = ids })
	local n = 0
	for _ in pairs(type(out) == "table" and out or {}) do n = n + 1 end
	ok(okc and n == 49, "a full pack classified as a service: " .. tostring(okc and n or out))
	task.sleep = osleep
end
print("combine", "pass", pass, "fail", fail)
