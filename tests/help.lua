local F={};local S={share=function() return .6 end,metres=function() return 25 end};local MARK={};local REACH={};local helped={};HELP_AGAIN=20;__acx={ipairs=ipairs};game={world={get=function() return {distance=function() return 5 end} end}}
F.fellows=function() return {{id=1,name="Pal",health={current=70,max=100},mana={current=10,max=100}}} end
F.off, F.marks = {}, {}
local function mark(m, vital)
	local own = F.marks[string.lower(m.name or "")]
	return own ~= nil and own[vital] or S.share(MARK[vital])
end

-- The fellow most in need of help now, or nil: { fellow, object, vital }.
function F.needing_help()
	for _, vital in __acx.ipairs({ "health", "stamina", "mana" }) do
		local best, best_share, best_o = nil, nil, nil
		for _, m in __acx.ipairs(F.fellows()) do
			local v = m[vital]
			if v ~= nil and (v.max or 0) > 0 and v.current ~= nil and not F.off[vital] and v.current < v.max * mark(m, vital) then
				local o = game.world:get(m.id)
				local d = o and o:distance()
				local last = helped[m.id .. ":" .. vital]
				local waiting = last ~= nil and last.figure == v.current and os.clock() - last.at < HELP_AGAIN
				if d ~= nil and d <= S.metres(REACH[vital]) and not waiting then
					local share = v.current / v.max
					if best == nil or share < best_share then
						best, best_share, best_o = m, share, o
					end
				end
			end
		end
		if best ~= nil then
			return { fellow = best, object = best_o, vital = vital }
		end
	end
	return nil
end

assert(F.needing_help().vital=="mana");F.off={mana=true};assert(F.needing_help()==nil);F.marks={pal={health=.9}};assert(F.needing_help().vital=="health");print("help marks ok")