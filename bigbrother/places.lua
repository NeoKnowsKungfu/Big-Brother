-- places.txt, shared: Dereth's towns, dungeons, shops, people, lifestones and portals (made from the ACEmulator
-- project's public world data), one line each: name in lower case, name, kind, where, cell and offset, map coordinates.
--
-- The file is 384 KB. It is read from the package once and kept, and a name is looked up with a search the client
-- does in one go (the line starts "\n<name>\t"), not line by line in Lua: going over its 8,000 lines one at a time
-- ran long on a slower PC. Each name's lines are kept once found.

local PL = {}

local text, read_with = nil, nil
local lines_of = {}
function PL.text()
	-- (Read again only if the package reader itself changed, as the tests change it.)
	if text == nil or read_with ~= files.package then
		read_with = files.package
		text = "\n" .. (files.package("places.txt") or "")
		lines_of = {}
	end
	return text
end

-- Every line whose name (any case) is `name`, as text; kept per name.
function PL.lines(name)
	local key = string.lower(name or "")
	PL.text()
	local got = lines_of[key]
	if got ~= nil then
		return got
	end
	got = {}
	if key ~= "" then
		local all, want, from = PL.text(), "\n" .. key .. "\t", 1
		while true do
			local i = string.find(all, want, from, true)
			if i == nil then
				break
			end
			local stop = string.find(all, "\n", i + 1, true) or #all + 1
			got[#got + 1] = string.sub(all, i + 1, stop - 1)
			from = stop
		end
	end
	lines_of[key] = got
	return got
end

-- A line's place: { cell, x, y, z }, or nil.
function PL.spot(line)
	local c, x, y, z = string.match(line or "", "\t(%d+) (%S+) (%S+) (%S+)\t")
	if c == nil then
		return nil
	end
	return { cell = tonumber(c), x = tonumber(x), y = tonumber(y), z = tonumber(z) }
end

-- Where the first of that name stands (with `also`: the first whose line has those words too), or nil.
function PL.place(name, also)
	for _, line in ipairs(PL.lines(name)) do
		if also == nil or string.find(line, also, 1, true) then
			local p = PL.spot(line)
			if p ~= nil then
				return p
			end
		end
	end
	return nil
end

-- (Tests: a different file.)
function PL.reset()
	text, lines_of = nil, {}
end

return PL
