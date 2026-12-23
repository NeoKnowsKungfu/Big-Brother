-- Pyreal 0.5.6: "refused by the client" may carry the check that stopped it, "refused by the client (why)". Tank
-- compared the answer whole, so a refused attack (still moving) was no longer stopped and settled.
local src = io.open(arg[1] or "tank/engine.lua"):read("a")
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
local a = src:find("local function client_refused(why)", 1, true)
ok(a ~= nil, "Tank matches the start of \"refused by the client\"")
if a ~= nil then
	local b = src:find("\nend\n", a, true)
	local env = setmetatable({}, { __index = _G })
	local f = assert(load(src:sub(a, b + 4) .. "return client_refused\n", "cr", "t", env))()
	ok(f("refused by the client") and f("refused by the client (busy)") and not f("refused (0x0403)") and not f(nil), "the 0.5.6 answer with its reason is still a refusal")
end
ok(not src:find('why == "refused by the client"', 1, true), "no whole-answer comparison left")
print("refused_why", "pass", pass, "fail", fail)
os.exit(fail == 0 and 0 or 1)
