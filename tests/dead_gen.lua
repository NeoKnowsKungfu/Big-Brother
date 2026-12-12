E={running=true};__acx={};local now=1000;os.time=function() return now end
local notes={};E.note=function(f,...) notes[#notes+1]=string.format(f,...) end;E.show_status=function() end
local starts,mon=0,0;E.start=function() starts=starts+1;E.running=true;__acx.beat_co=coroutine.create(function() coroutine.yield() end);coroutine.resume(__acx.beat_co);__acx.beat_at=now end
E.on_give_up=function() mon=mon+1;E.start() end
E.run_gen = 0
function E.dead()
	local co = __acx.beat_co
	if not E.running or co == nil then
		return false
	end
	if coroutine.status(co) == "dead" then
		return true
	end
	return os.time() - (__acx.beat_at or 0) > 120
end
-- A dead run started again as it was (hunting, monitoring or an errand), at most 3 times in 5 minutes; after
-- that it is stopped, and says why, so that nothing claims to be hunting while nothing is. Answers what it did.
local restarts = {}
function E.restart()
	local now, kept = os.time(), {}
	for _, t in ipairs(restarts) do
		if now - t < 300 then
			kept[#kept + 1] = t
		end
	end
	restarts = kept
	E.run_gen = E.run_gen + 1
	E.running = false
	-- Cut off now and then (a busy spot) is started again every time. Three times inside a minute is a run that can't
	-- get going: hunting is given up, but healing goes on (monitoring), so the character isn't left defenceless.
	local quick = 0
	for _, t in ipairs(restarts) do
		if now - t < 60 then
			quick = quick + 1
		end
	end
	restarts[#restarts + 1] = now
	if quick >= 3 and E.on_give_up ~= nil then
		E.stop_reason = "Pyreal cut Tank's run off 4 times in a minute: hunting stopped, healing and buffing go on (monitoring)"
		E.note("%s", E.stop_reason)
		restarts = {}
		E.on_give_up()
		return "monitoring"
	end
	E.note("the run had stopped (Pyreal cut it off past its time budget): starting it again (%d in the last 5 minutes)", #restarts)
	E.start(E.last_opts)
	return "restarted"
end

local function kill() local co=coroutine.create(function() end);coroutine.resume(co);__acx.beat_co=co end
E.start();assert(not E.dead(),"alive")
now=now+100;assert(not E.dead(),"waiting 100 s is alive (resting)")
now=now+30;assert(E.dead(),"no wait in 130 s: dead")
__acx.beat_at=now
for k=1,10 do now=now+70;kill();assert(E.restart()=="restarted","now and then: always started again "..k);assert(E.running and not E.dead()) end
now=now+61;for k=1,3 do now=now+5;kill();assert(E.restart()=="restarted") end
now=now+5;kill();assert(E.restart()=="monitoring","4 in a minute: monitoring");assert(mon==1 and E.running)
now=now+5;kill();assert(E.restart()=="restarted","counted afresh after that")
print("dead/restart ok",starts,mon)
