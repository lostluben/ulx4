--[[
	Server-side admin chat / player reports (asay).

	Behavior on MBreach:
	  - "@ <text>" from staff and "!report <text>" from anyone are sent to
	    online admins (and echoed to the sender). Non-admin "@" input is first
	    offered to sReport when that addon is loaded.
	  - Every group inherits the "ulx asay" permission from user.
	  - Each sender rank gets its own colour and tag; ordinary users show up
	    as a red report entry.
	  - Non-staff have a 30 second cooldown; with no admin online they receive
	    an error and the report page is opened.
]]

local UCL = ulx.UCL

local ASAY_ACCESS = "ulx asay"
local ASAY_COOLDOWN = 30
local REPORT_URL = "https://steamcommunity.com/groups/RXSEND/discussions/3/3193621324037941231/"

-- Register asay access metadata and grant it to the default "user" group.
-- Every group inherits from user, so all groups have access by default.
UCL.RegisterAccess(ASAY_ACCESS, nil, "Send a message to admins (asay / report)", "Chat")
UCL.GroupAllow(UCL.ACCESS_ALL, ASAY_ACCESS)

local function ensureAuthed(ply)
	local session = UCL.GetUniqueID(ply)
	if not UCL.Authed[session] then
		UCL.Authed[session] = UCL.NewGuest()
	end
	return session
end

local function steam64Of(ply)
	if not (ply and ply.SteamID64) then return "" end
	local ok, value = pcall(ply.SteamID64, ply)
	return ok and tostring(value or "") or ""
end

local function groupOf(ply)
	if ply.GetUserGroup then return tostring(ply:GetUserGroup() or "") end
	return ""
end

local ADMIN_TAG_COLOR = Color(165, 55, 0)
local ASAY_TAG_RULES = {
	{ matches = function(ply) return steam64Of(ply) == "76561199023155473" end,
	  color = Color(155, 145, 246), text = "[Daxian] " },
	{ matches = function(ply) return groupOf(ply) == "developer" end,
	  color = ADMIN_TAG_COLOR, text = "[开发者] " },
	{ matches = function(ply) return steam64Of(ply) == "76561199160148565" end,
	  color = Color(204, 7, 244), text = "[E4D] " },
	{ matches = function(ply) return ply:IsSuperAdmin() end,
	  color = ADMIN_TAG_COLOR, text = "[超管] " },
	{ matches = function(ply) return groupOf(ply) == "spectator" end,
	  color = ADMIN_TAG_COLOR, text = "[鸡巴] " },
	{ matches = function(ply) return groupOf(ply) == "adminn" end,
	  color = ADMIN_TAG_COLOR, text = "[高级管理员] " },
	{ matches = function(ply) return groupOf(ply) == "headadmin" end,
	  color = ADMIN_TAG_COLOR, text = "[管理员主管] " },
	{ matches = function(ply) return groupOf(ply) == "Supporter" end,
	  color = ADMIN_TAG_COLOR, text = "[服务器支持者] " },
	{ matches = function(ply) return groupOf(ply) == "groupadmin" end,
	  color = ADMIN_TAG_COLOR, text = "[管理员组长] " },
	{ matches = function(ply) return ply:IsAdmin() end,
	  color = ADMIN_TAG_COLOR, text = "[管理] " },
}

local function resolveAsayTag(ply)
	for i = 1, #ASAY_TAG_RULES do
		local rule = ASAY_TAG_RULES[i]
		if rule.matches(ply) then return rule.color, rule.text, false end
	end
	return Color(255, 0, 0), "[举报] ", true
end

local function senderGroupTag(ply)
	if IsValid(ply) and ply:IsPlayer() then
		local group = groupOf(ply)
		if group ~= "" then return group end
	end
	return "ADMIN"
end

function ulx.tsay(calling_ply, message)
	local senderName = IsValid(calling_ply) and calling_ply:IsPlayer() and calling_ply:Nick() or "Console"
	ulx.TSay(nil, "[" .. senderGroupTag(calling_ply) .. "] " .. senderName .. ": " .. tostring(message))
end

function ulx.csay(calling_ply, message)
	if ulx4 and ulx4.chat and ulx4.chat.csay then
		ulx4.chat.csay(nil, tostring(message), Color(255, 255, 255, 255), 5, 0.5)
	else
		ulx.TSay(nil, tostring(message))
	end
end

local function hasAsayAccess(ply)
	ensureAuthed(ply)
	return UCL.Query(ply, ASAY_ACCESS) and true or false
end

-- Sends an asay message from calling_ply to the appropriate recipients.
function ulx.asay(calling_ply, message)
	if not IsValid(calling_ply) or not calling_ply:IsPlayer() then return end

	if not hasAsayAccess(calling_ply) then
		ulx.TSayError(calling_ply, "你没有权限使用该命令!")
		return
	end

	if calling_ply:GetPData("banned_report_folife") then
		ulx.TSayError(calling_ply, "你已被禁止使用举报功能.")
		return
	end

	local isAdmin = calling_ply:IsAdmin()
	if not isAdmin then
		if not calling_ply.ulx_asay_cd then
			calling_ply.ulx_asay_cd = 0
		end
		if CurTime() < calling_ply.ulx_asay_cd then
			ulx.TSayError(calling_ply, "你发送举报过于频繁, 请稍后再试!")
			return
		end
		calling_ply.ulx_asay_cd = CurTime() + ASAY_COOLDOWN
	end

	-- Check whether any admin is online
	local humans = player.GetHumans()
	local adminsOnline = false
	for i = 1, #humans do
		if humans[i]:IsAdmin() then
			adminsOnline = true
			break
		end
	end

	if not adminsOnline then
		ulx.TSayError(calling_ply, "当前没有管理员在线, 无法发送举报!")
		calling_ply:SendLua(string.format("gui.OpenURL(%q)", REPORT_URL))
		return
	end

	local tagColor, tagText, isReport = resolveAsayTag(calling_ply)
	local name = calling_ply:Nick()

	-- Deliver only to admins and the sender; regular users never see admin asay.
	for i = 1, #humans do
		local admin = humans[i]
		local canSee = admin == calling_ply or admin:IsAdmin()
		if canSee then
			ulx.TSayColor(admin, tagColor, tagText, Color(255, 255, 255), "(", name, ") ", message)
			if isReport then admin:SendLua("system.FlashWindow()") end
		end
	end
end

-- Parses "@..." and "!report..." chat aliases into an asay message.
local function extractAsayMessage(text)
	if type(text) ~= "string" then return nil end

	if text:sub(1, 1) == "@" then
		return string.Trim(text:sub(2))
	end

	if string.lower(text:sub(1, 7)) == "!report" then
		return string.Trim(text:sub(8))
	end

	return nil
end

hook.Add("PlayerSay", "ULX4_Asay", function(ply, text, teamChat)
	-- admin chat shortcuts: @@ = tsay, @@@ = csay
	if ply:IsAdmin() and type(text) == "string" then
		if text:sub(1, 3) == "@@@" then
			local message = string.Trim(text:sub(4))
			if message == "" then
				ulx.TSayError(ply, "用法: @@@ <消息>")
			else
				ulx.csay(ply, message)
			end
			return ""
		elseif text:sub(1, 2) == "@@" then
			local message = string.Trim(text:sub(3))
			if message == "" then
				ulx.TSayError(ply, "用法: @@ <消息>")
			else
				ulx.tsay(ply, message)
			end
			return ""
		end
	end

	-- ULX3 lets sReport handle non-admin "@" messages first (opens the report UI).
	-- Only admins fall through to asay with "@".
	if sReport and type(sReport.OpenReportFromChat) == "function" then
		local handled, result = pcall(sReport.OpenReportFromChat, ply, text)
		if handled and result then
			return ""
		end
	end

	local message = extractAsayMessage(text)
	if message == nil then return end

	if message == "" then
		ulx.TSayError(ply, "用法: @ <消息> 或 !report <消息>")
		return ""
	end

	ulx.asay(ply, message)
	return ""
end, HOOK_HIGH)
