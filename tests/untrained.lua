-- After a respec: spells of an untrained school are never picked, whatever number the skill reads.
__acx={ipairs=ipairs,sleep=function() end}
local TR={["Void Magic"]="untrained",["Life Magic"]="trained"}
__acx.skills=function() return {{name="Void Magic",training=TR["Void Magic"],current=140},{name="Life Magic",training=TR["Life Magic"],current=300}} end
local root=(arg and arg[0] and arg[0]:match("^(.*)/tests/[^/]*$")) or ".";package.path=(arg[1] or (root.."/tank")).."/?.lua;"..package.path
package.loaded["settings"]={list=function() return {} end}
magic={known=function() return {} end,spell=function() end,find=function() return {} end}
local M=require("spells");local fails=0
local function ok(c,w) if not c then fails=fails+1;print("FAIL",w) end end
ok(M.castable({school=5,difficulty=50},25)==false,"untrained void, low spell: not cast")
ok(M.castable({school=5,difficulty=50},nil)==false,"nor when no margin is asked")
ok(M.castable({school=2,difficulty=200},25)==true,"trained life: cast")
TR["Void Magic"]="specialized";ok(M.castable({school=5,difficulty=50},25)==true,"void trained again: cast")
print("untrained",fails==0 and "ok" or "failed")
