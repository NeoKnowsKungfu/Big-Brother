-- Tank's side of Share: a nav route read and written a piece at a time; never over one that's there, never out of its folder.
local src = io.open("tank/main.lua"):read("a")
local i = assert(src:find("	local writing = nil\n", 1, true)); local j = assert(src:find("	end, BIGBROTHER)\n", i, true))
local FS, offered = { ["routes/a.nav"] = "uTank2 NAV" .. string.rep("x", 50000) }, nil
local env = setmetatable({ E = { read_file = function(d, n) return FS[d .. "/" .. n] end }, services = { offer = function(_, f) offered = f end }, BIGBROTHER = {}, listed = function() return { "", "a.nav" } end,
	files = { save_data = function(n, t) FS[n] = t; return true end }, require = function() return { load = function(t) assert(t:find("^uTank2"), "no") return {} end } end }, { __index = _G })
assert(load(src:sub(i, j + #"	end, BIGBROTHER)\n" - 1), "s", "t", env))()
local pass, fail = 0, 0
local function ok(c, m) if c then pass = pass + 1 else fail = fail + 1; print("FAIL " .. m) end end
local t, from = "", 1; repeat local v = offered({ read = "a.nav", from = from, n = 20000 }); t = t .. v.text; from = from + #v.text until from > v.size
ok(t == FS["routes/a.nav"], "read whole, in pieces")
offered({ write = "b.nav", text = "uTank2 ", first = true }); offered({ write = "b.nav", text = "NAV", last = true }); ok(FS["routes/b.nav"] == "uTank2 NAV", "written whole, in pieces")
for _, n in ipairs({ "../x.nav", "c\\d.nav", ".nav", "x.exe" }) do ok(not pcall(offered, { write = n, text = "uTank2", first = true, last = true }), "refused: " .. n) end
ok(not pcall(offered, { write = "a.nav", text = "uTank2", first = true, last = true }), "never over one that's there")
ok(not pcall(offered, { write = "e.nav", text = "junk", first = true, last = true }) and FS["routes/e.nav"] == nil, "not a route: not saved")
print(string.format("share routes: %d pass, %d fail", pass, fail)); if fail > 0 then os.exit(1) end
