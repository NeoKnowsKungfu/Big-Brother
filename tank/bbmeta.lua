__acx = __acx or require("acx")
-- BigBrother's work on the metas: the list of them, one used, made, copied, deleted or brought back, and the
-- meta editor (metaedit.lua) worked from BigBrother's window. Added for BigBrother.

local metas = require("metas")
local metaedit = require("metaedit")
local metalib = require("dereth.meta")

-- A data file's path with its folders in lower case: a player's "Profiles" or "Routes" folder (Windows
-- doesn't mind the case) is found as profiles or routes.
local function folded(f)
	local dirs, name = string.match(f, "^(.*/)([^/]*)$")
	return dirs and (string.lower(dirs) .. name) or f
end

local B = {}

-- Set by main: the engine, the settings, and main's own way to keep a setting and to start or stop the meta.
B.E, B.S, B.keep, B.run = nil, nil, nil, nil

-- A plugin cannot remove a file. A meta deleted is kept here, and an empty file stands in its place.
local BIN = "deleted-metas/"
local MOST_RULES, CELL, MOST_STATES = 120, 100, 150

local function is_met(name)
	return string.lower(string.sub(name, -4)) == ".met"
end

-- Every meta there is: { name, yours, deleted }, by name.
function B.list()
	local out, seen, binned = {}, {}, {}
	local data = files.data_list()
	for _, f in __acx.ipairs(data) do
		local name = string.match(folded(f), "^deleted%-metas/([^/]+)$")
		if name ~= nil and #(files.data("metas/" .. name) or "keep") == 0 then
			binned[string.lower(name)] = true
		end
	end
	local function add(name, yours)
		local low = name ~= nil and string.lower(name) or nil
		if low ~= nil and is_met(name) and not seen[low] then
			seen[low] = true
			table.insert(out, { name = name, yours = yours, deleted = binned[low] == true })
		end
	end
	for _, f in __acx.ipairs(data) do
		add(string.match(folded(f), "^metas/([^/]+)$") or string.match(f, "^([^/]+)$"), true)
	end
	for _, f in __acx.ipairs(files.package_list()) do
		add(string.match(folded(f), "^metas/([^/]+)$"), false)
	end
	table.sort(out, function(a, b) return string.lower(a.name) < string.lower(b.name) end)
	return out
end

local function find(name)
	for _, m in __acx.ipairs(B.list()) do
		if string.lower(m.name) == string.lower(tostring(name or "")) then
			return m
		end
	end
	return nil
end

-- A name typed for a new meta, as a file's; or an error the player reads.
local function new_name(text)
	local name = string.match(tostring(text or ""), "^%s*(.-)%s*$")
	assert(name ~= "", "type a name first")
	name = is_met(name) and name or name .. ".met"
	assert(string.find(name, "^[%w_][%w _%-%.%(%)]*$") and #name <= 60, "use only letters, numbers, spaces, - and _ in the name")
	local m = find(name)
	assert(m == nil, m and m.deleted and name .. " was deleted: bring it back, or use another name" or name .. " is already there")
	return name
end

function B.states()
	local out = {}
	for s in pairs(metas.meta and metas.meta.states or {}) do
		table.insert(out, tostring(s))
	end
	table.sort(out)
	while #out > MOST_STATES do
		table.remove(out)
	end
	return out
end

function B.info()
	local m = metas.meta
	return { list = B.list(), chosen = B.S.get("Meta"), loaded = m ~= nil and metas.name or nil, running = m ~= nil and m:running() == true,
		state = m ~= nil and tostring(m.state) or nil, states = B.states(), rules = m ~= nil and metas.file ~= nil and #metas.file.rules or 0,
		lacks = m ~= nil and #(m.unsupported or {}) or 0 }
end

-- No meta.
local function none()
	metas.stop()
	metas.meta, metas.name, metas.file = nil, nil, nil
	B.E.meta_state = nil
	B.keep({ name = "Meta", value = "" })
end

local function text_of(name)
	local m = find(name)
	assert(m ~= nil, "choose a meta first")
	assert(not m.deleted, m.name .. " was deleted: bring it back first")
	local text = B.E.read_file("metas", m.name)
	assert(text ~= nil and text ~= "", m.name .. " can't be read")
	return text, m.name
end

local DO = {}
function DO.use(args)
	local text, name = text_of(args.name)
	local m, why = metas.load(text, name)
	if m == nil then
		none()
		error(name .. " isn't a meta Tank can read (" .. string.sub((string.gsub(tostring(why), "^.*:%d+: ", "")), 1, 120) .. ")", 0)
	end
	B.keep({ name = "Meta", value = name })
	B.run()
	return "using " .. name .. (#(m.unsupported or {}) > 0 and string.format(" (%d things in it Tank can't do)", #m.unsupported) or "")
end
function DO.none()
	none()
	return "no meta in use"
end
function DO.new(args)
	local name = new_name(args.to)
	files.save_data("metas/" .. name, metalib.write_met({ rules = {} }))
	if not B.E.running then
		DO.use({ name = name })
	end
	return "made " .. name
end
function DO.copy(args)
	local text, from = text_of(args.name)
	local name = new_name(args.to)
	files.save_data("metas/" .. name, text)
	return "copied " .. from .. " to " .. name
end
function DO.delete(args)
	local text, name = text_of(args.name)
	files.save_data(BIN .. name, text)
	files.save_data("metas/" .. name, "")
	if string.lower(B.S.get("Meta") or "") == string.lower(name) or metas.name == name then
		none()
	end
	return "deleted " .. name
end
function DO.restore(args)
	local m = find(args.name)
	assert(m ~= nil and m.deleted, "choose a deleted meta first")
	-- (The bin's own spelling of it.)
	for _, f in __acx.ipairs(files.data_list()) do
		local name = string.match(folded(f), "^deleted%-metas/([^/]+)$")
		if name ~= nil and string.lower(name) == string.lower(m.name) then
			files.save_data("metas/" .. m.name, files.data(f))
			return "brought back " .. m.name
		end
	end
	error("its copy is gone", 0)
end
function DO.state(args)
	assert(metas.meta ~= nil, "no meta is in use")
	return metas.set_state(tostring(args.state))
end
function B.act(args)
	local fn = DO[args.how]
	assert(fn ~= nil, "nothing to do")
	return fn(args)
end

-- The editor ---------------------------------------------------------------------------------------

-- The editor's controls as data: { k = kind, p = properties, c = those within }.
local kit = setmetatable({}, { __index = function(_, kind)
	return function(t)
		local n = { k = kind, p = {}, c = {} }
		for key, v in pairs(t) do
			if type(key) == "number" then
				n.c[key] = v
			elseif key ~= "tooltip" then
				if type(v) == "string" and #v > 3000 then
					-- Too long for a window: shown in part, and left as it is.
					v = string.sub(v, 1, 3000)
					if key == "value" then
						n.p.enabled = false
					end
				end
				n.p[key] = v
			end
		end
		return n
	end
end })

local function route_files()
	local out, seen = {}, {}
	for _, list in __acx.ipairs({ files.data_list(), files.package_list() }) do
		for _, f in __acx.ipairs(list) do
			local name = string.match(folded(f), "^routes/(.+)$")
			if name ~= nil and string.lower(string.sub(name, -4)) == ".nav" and not seen[name] then
				seen[name] = true
				table.insert(out, name)
			end
		end
	end
	return out
end

-- The rules of `state` ("" for all): { number, state, if, then } each, and how many there are in all.
local function rules(state)
	local out, total = {}, 0
	for i, r in __acx.ipairs(metas.file.rules) do
		if state == "" or tostring(r.state) == state then
			total = total + 1
			if #out < MOST_RULES then
				table.insert(out, { i, string.sub(tostring(r.state), 1, 30), string.sub(metaedit.summary(metaedit.CONDITIONS, r.condition), 1, CELL),
					string.sub(metaedit.summary(metaedit.ACTIONS, r.action), 1, CELL) })
			end
		end
	end
	return out, total
end

-- What the player did in the editor: `what` is open, rules, rule (one chosen), change, part or click. Answers
-- `note`, words for the player; `nodes`, the controls, when they are to be drawn again; `rules` and `total`.
function B.edit(args)
	assert(metas.meta ~= nil and metas.file ~= nil, "no meta is in use")
	assert(args.name == nil or args.name == metas.name, "another meta is in use now: close the editor and open it again")
	local draw, list, note = false, false, nil
	if args.what == "open" then
		draw, list = true, true
	elseif args.what == "rules" then
		list = true
	elseif args.what == "rule" then
		metaedit.choose(metas.file, args.row)
		draw = true
	elseif args.what == "change" then
		draw, note = metaedit.changed(args.id, args.value, function(name)
			return B.E.read_file("routes", name)
		end)
	elseif args.what == "part" then
		metaedit.part_chosen(args.id, args.row)
	elseif args.what == "click" then
		local done, line = metaedit.part_clicked(args.id)
		note = line
		if not done then
			local file
			file, note = metaedit.rules_clicked(args.id, metas.file)
			if file ~= nil then
				note = note .. "; " .. metas.apply(file)
				list = true
			end
		end
		draw = true
	end
	local out = { name = metas.name, note = note, chosen = metaedit.chosen }
	if draw then
		out.nodes = metaedit.nodes(route_files(), kit)
	end
	if list then
		out.rules, out.total = rules(tostring(args.state or ""))
		out.states = B.states()
	end
	return out
end

return B
