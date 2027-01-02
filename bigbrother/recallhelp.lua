-- What a recall needs, said where it's chosen and when it's refused: what's missing, whose setting asked for it, and where
-- that is set. (1 Jan 14:17: "Recall after death skipped because no portal destination is available". Those are Pyreal's words
-- for RynthSuite's own Recall On Death: set to cast Primary Portal Recall, with no portal tied. Nothing said whose setting it
-- was, and Big Brother's own button for the Lifestone Recall spell was pressed for it instead, which is another thing.)
local C = require("core")
local H = { mine = nil, said = {}, EVERY = 60 }
H.WHERE = "RynthSuite's Settings, General tab, On Death, Recall On Death"
H.PORTAL = "Tie a portal first: stand by the portal you want to come back to and cast Primary Portal Tie on it (Secondary Portal Tie for Secondary Portal Recall)."
H.STONE = "Link to a lifestone first: stand by it and cast Lifestone Tie on it. (Using a lifestone is something else: that sets where you come back to life, and where /ls goes.)"

-- Said once a minute at most, each.
local function say(key, text)
	local now = os.clock()
	if H.said[key] ~= nil and now - H.said[key] < H.EVERY then
		return false
	end
	H.said[key] = now
	C.say("%s", text)
	return true
end
-- Big Brother is casting a recall itself (restock.lua): a refusal in the next seconds is of that one.
function H.casting()
	H.mine = os.clock()
end
local function own()
	return H.mine ~= nil and os.clock() - H.mine < 20
end
local function with_rynth()
	local ok, on = pcall(function() return require("rynth").on() end)
	return ok and on == true
end
-- A line in chat: the server's refusal of a recall, or Pyreal's words about its own Recall On Death. Answers what it's about.
function H.hear(text)
	local t = string.lower(tostring(text or ""))
	local pyreal = string.find(t, "recall after death", 1, true) ~= nil or string.find(t, "^%W*recall skipped because") ~= nil or string.find(t, "recall skipped.", 1, true) ~= nil
	local portal = string.find(t, "linked with a portal in order to recall", 1, true) ~= nil or pyreal and string.find(t, "portal destination", 1, true) ~= nil
	local stone = string.find(t, "linked with a lifestone in order to recall", 1, true) ~= nil or pyreal and string.find(t, "lifestone destination", 1, true) ~= nil
	if not (portal or stone or pyreal) then
		return nil
	end
	local theirs = pyreal or not own() and with_rynth() and H.died ~= nil and os.clock() - H.died < 180
	local need = portal and "no portal is tied on this character. " .. H.PORTAL or stone and "this character isn't linked to a lifestone. " .. H.STONE or nil
	if theirs then
		say("pyreal", "The recall after you died was Pyreal's own, not Big Brother's: " .. H.WHERE .. ". "
			.. (need ~= nil and "It was refused because " .. need .. " Or set it to Off there: " or "It needs what it says; set it to Off there if you don't want it: ")
			.. "Big Brother has its own (Hunt tab, When you die, After you die), and that's the one to use with it.")
		return "pyreal"
	end
	if need ~= nil then
		say(portal and "portal" or "stone", "That recall was refused: " .. need)
		return portal and "portal" or "stone"
	end
	return nil
end
C.on("chat.line", function(e)
	local t = type(e) == "table" and e.text or nil
	if t ~= nil and (string.find(t, "ecall", 1, true) ~= nil) and e.sender == nil and e.kind ~= "tell" then
		H.hear(t)
	end
end)
C.on("character.death", function() H.died = os.clock() end)

-- What After You Die, as chosen, still needs: words, or nil when nothing's missing as far as Big Brother can tell.
function H.needs(how)
	if how == "Lifestone Recall spell" then
		if C.S.ls_tie == nil then
			return "Needs the Lifestone Recall spell, and a lifestone linked with Lifestone Tie. Big Brother hasn't seen where yours goes: stand there and press My Lifestone Recall Comes Here, or cast it once."
		end
	elseif how == "/hom to your mansion" then
		return "Needs a mansion of your own, or your allegiance's."
	elseif how == "/ls to your lifestone" and C.S.respawn == nil then
		return "Goes to the lifestone you last used. None used yet on this character: use one."
	end
	return nil
end
return H
