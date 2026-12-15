-- A loop paced by acx inside a coroutine that can wait but isn't a task (a service called by another plugin):
-- task.sleep refuses it there, and the loop must still run to the end.
package.path = "tank/?.lua;" .. package.path
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL", m) end end
local tasks = {}
task = { sleep = function() if not tasks[coroutine.running()] then error("task.sleep can only be called inside task.spawn") end; coroutine.yield() end,
	spawn = function(f) local co = coroutine.create(f); tasks[co] = true; coroutine.resume(co); return co end,
	budget_left = function() return 0.1 end, every = function() end, cancel = function() end }
host = { has = function() return true end }
local A = require("acx")
local acx = __acx or A
local big = {}
for i = 1, 5000 do big[i] = i end
-- not a task: no pause, but no error either
local co = coroutine.create(function() local n = 0; for _, v in acx.ipairs(big) do acx.cost(50); n = n + v end; return n end)
local okr, n = coroutine.resume(co)
ok(okr and n == 5000 * 5001 / 2, "a service's loop runs to the end: " .. tostring(n))
-- a task: it pauses
local paused = 0
local t = task.spawn(function() for _ in acx.ipairs(big) do acx.cost(50) end end)
while coroutine.status(t) ~= "dead" do paused = paused + 1; coroutine.resume(t) end
ok(paused > 0, "a task's loop pauses: " .. paused)
print("acx_service", "pass", pass, "fail", fail)
