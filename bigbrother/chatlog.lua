-- A log of your chat, kept on this PC if you turn it on (UtilityBelt's and Mag-Tools' chat loggers, for Decal). A folder a day
-- for the last 14 days, the oldest written over; nothing of it ever goes in Collect Logs or anywhere else.

local C = require("core")
local CG = { buffer = {} }
CG.DAYS, CG.PART, CG.PARTS, CG.EVERY = 14, 200000, 20, 60
local cur = { day = nil, part = 1, text = "" }

C.on("chat.line", function(e)
	if C.S == nil or C.S.chat_log ~= true or #CG.buffer > 2000 then
		return
	end
	CG.buffer[#CG.buffer + 1] = os.date("%Y-%m-%d %H:%M:%S") .. "\t" .. tostring(e.kind or "") .. "\t" .. string.sub(string.gsub(tostring(e.text or ""), "[\r\n]+", " / "), 1, 1000)
end)
local function folder(day)
	return string.format("chat/day%02d", day % CG.DAYS)
end
function CG.flush()
	if #CG.buffer == 0 then
		return
	end
	local day = math.floor(os.time() / 86400)
	if cur.day ~= day then
		cur.day, cur.part, cur.text = day, 1, ""
		local ok, idx = pcall(files.data, folder(day) .. "/index.txt")
		if ok and idx ~= nil and tonumber(string.match(idx, "day (%d+)")) == day then
			cur.part = tonumber(string.match(idx, "parts (%d+)")) or 1
			local okp, t = pcall(files.data, string.format("%s/part%02d.txt", folder(day), cur.part))
			cur.text = okp and t or ""
		end
	end
	local add = table.concat(CG.buffer, "\n") .. "\n"
	CG.buffer = {}
	if #cur.text > 0 and #cur.text + #add > CG.PART then
		cur.part, cur.text = cur.part < CG.PARTS and cur.part + 1 or cur.part, ""
	end
	cur.text = cur.text .. add
	pcall(files.save_data, string.format("%s/part%02d.txt", folder(day), cur.part), cur.text)
	pcall(files.save_data, folder(day) .. "/index.txt", string.format("%s day %d parts %d\n", os.date("%Y-%m-%d"), day, cur.part))
end
function CG.tick()
	if os.time() - (CG.at or 0) >= CG.EVERY then
		CG.at = os.time()
		CG.flush()
	end
end
C.on("session.logout", CG.flush)
return CG
