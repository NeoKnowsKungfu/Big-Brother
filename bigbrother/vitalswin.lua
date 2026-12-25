-- The Vitals window (Settings tab, Vitals): when to heal, in Big Brother, for either engine. RynthAI takes six of its
-- lines from Big Brother (Pyreal lets a plugin set those and no others): changed here, they're RynthAI's at once, as
-- its Recharge window shows them. The rest of RynthAI's Recharge window a plugin can't set (Stamina To Health At,
-- Emergency Heal At, Top HP and the rest), nor open: shown here as RynthAI has them, to be set once there. Tank's own
-- vitals settings are Tank's only.

local C = require("core")
local T = require("tank")
local VW = {}

local DIM, ACCENT = "#A8A29A", "#E8B04A"
local win, shown, at = nil, {}, -100
local function set(id, key, value, mark)
	local k = id .. "." .. key
	if mark == nil then
		mark = value
	end
	if win == nil or shown[k] == mark then
		return
	end
	local got, n = pcall(win.get, win, id)
	if got and n ~= nil then
		shown[k] = mark
		n[key] = value
	end
end

-- RynthAI's heal settings as it has them (Pyreal gives them as a line of text), or why not.
function VW.rynth_settings()
	local ok, st = pcall(function() return automation.state("vitals") end)
	local s = ok and type(st) == "table" and st.settings or nil
	if type(s) == "string" and s ~= "" then
		return s
	end
	return "RynthAI isn't reachable just now"
end

function VW.open()
	if win ~= nil then
		win:show()
		return
	end
	shown = {}
	local kids = { id = "vitalswin", title = "Vitals", width = 116, height = 42, resizable = true }
	local function add(n)
		kids[#kids + 1] = n
	end
	local function page(name)
		for _, n in ipairs(T.nodes(name)) do
			add(n)
		end
	end
	add(ui.label{ text = "RynthAI's Recharge window, from here", color = ACCENT })
	page("vitals_rynth")
	add(ui.label{ text = "These go to RynthAI as you move them (and to Tank, when Tank hunts).", color = DIM })
	add(ui.label{ text = "Set in RynthAI's own Recharge window", color = ACCENT })
	add(ui.label{ text = "Pyreal lets a plugin set only the six above, and open none of RynthAI's windows. The rest of its", color = DIM })
	add(ui.label{ text = "Recharge window (Stamina To Health At, Emergency Heal At, Top HP and the others) is set there once; it stays.", color = DIM })
	add(ui.label{ text = "RynthAI has them as:", color = DIM })
	add(ui.label{ id = "vw_rynth", text = "" })
	add(ui.label{ text = "Tank only", color = ACCENT })
	page("vitals_tank")
	add(ui.label{ text = "RynthAI doesn't do these (its Stamina To Health At line is in its own window, above).", color = DIM })
	win = C.ui_window(kids)
	T.show(set)
	VW.tick(true)
	win:show()
end

function VW.mark(id, value)
	shown[id .. ".value"] = value
end

function VW.closed(e)
	if e.window == "vitalswin" then
		win = nil
	end
end

function VW.tick(now)
	if win == nil or (not now and os.clock() - at < 2) then
		return
	end
	at = os.clock()
	T.show(set)
	set("vw_rynth", "text", VW.rynth_settings())
end

return VW
