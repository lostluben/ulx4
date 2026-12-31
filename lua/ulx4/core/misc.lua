--[[
	Chat, MOTD, temporary-group, view-mode and vote-punishment commands.

	Includes gimp/mute/gag toggles, informational link commands, the MOTD
	request command, timed group assignments, third/first person toggles
	and vote-based gag/mute actions.
]]

if not SERVER then return end

ulx4 = ulx4 or {}
local API = ulx4
local Cmd = API.commands
local ARG = Cmd and Cmd.args
local Chat = API.chat
local Util = API.util
local UCL = ulx.UCL
local Ucl = API.ucl

if not Cmd or not ARG or not Chat then return end

local function addPlayers(cmd, optional, hint)
	local spec = { type = ARG.PlayersArg, hint = hint or "target(s)" }
	if optional then spec[ARG.optional] = true end
	cmd:addParam(spec)
	return spec
end

local function addPlayer(cmd, optional, hint, default, target, ignoreCanTarget)
	local spec = { type = ARG.PlayerArg, hint = hint or "player", default = default }
	if optional then spec[ARG.optional] = true end
	if target then spec.target = target end
	if ignoreCanTarget then spec.ignoreCanTarget = true end
	cmd:addParam(spec)
	return spec
end

local function addString(cmd, hint, optional, default, completes)
	local spec = { type = ARG.StringArg, hint = hint or "text", default = default }
	if optional then spec[ARG.optional] = true end
	if type(completes) == "table" then spec.completes = completes end
	cmd:addParam(spec)
	return spec
end

local function addRest(cmd, hint, optional, completes)
	local spec = { type = ARG.StringArg, hint = hint or "text", [ARG.takeRestOfLine] = true }
	if optional then spec[ARG.optional] = true end
	if type(completes) == "table" then spec.completes = completes end
	cmd:addParam(spec)
	return spec
end

local function addNum(cmd, hint, optional, default, min, max, allowTime)
	local spec = { type = ARG.NumArg, hint = hint or "number", default = default }
	if min then spec.min = min end
	if max then spec.max = max end
	if optional then spec[ARG.optional] = true end
	if allowTime then spec[ARG.allowTimeString] = true end
	cmd:addParam(spec)
	return spec
end

local function validPly(ply)
	return IsValid(ply) and ply:IsPlayer()
end

local function eachTarget(targets, fn)
	if type(targets) ~= "table" then return end
	for i = 1, #targets do
		local target = targets[i]
		if IsValid(target) then
			local ok, err = pcall(fn, target)
			if not ok then
				ErrorNoHalt("[ULX4] target error: " .. tostring(err) .. "\n")
			end
		end
	end
end

local function logAction(calling_ply, formatStr, ...)
	if ulx.fancyLogAdmin then
		local ok = pcall(ulx.fancyLogAdmin, calling_ply, formatStr, ...)
		if ok then return end
	end
	if print then print("[ULX] " .. tostring(formatStr)) end
end

local function cvString(name, default)
	local cv = GetConVar and GetConVar(name) or nil
	if cv and cv.GetString then return cv:GetString() end
	return default
end

local function cvFloat(name, default)
	local cv = GetConVar and GetConVar(name) or nil
	if cv then
		if cv.GetFloat then
			local ok, v = pcall(cv.GetFloat, cv)
			if ok then return tonumber(v) or default end
		end
		local ok2, v2 = pcall(function() return tonumber(cv:GetString()) end)
		if ok2 and v2 then return v2 end
	end
	return default
end

-------------------------------------------------------------------------------
-- FAQ / chat commands
-------------------------------------------------------------------------------

local function openURLCommand(commandName, sayName, url, help)
	local cmd = Cmd.new("FAQ", commandName, function(calling_ply)
		if not validPly(calling_ply) then
			Chat.error(calling_ply, "This command requires a player.")
			return
		end
		local escaped = url:gsub("\\", "\\\\"):gsub('"', '\\"')
		if calling_ply.SendLua then
			local ok, err = pcall(function() calling_ply:SendLua('gui.OpenURL("' .. escaped .. '")') end)
			if not ok then ErrorNoHalt("[ULX4] SendLua error: " .. tostring(err) .. "\n") end
		end
	end, sayName, true, true)
	cmd:defaultAccess(API.access.ALL)
	cmd:help(help)
	return cmd
end

openURLCommand("ulx donate", "!donate", "https://docs.qq.com/doc/DVEdMc0VDS2hzSXBt", "Opens the donation page.")
openURLCommand("ulx steam", "!steam", "https://steamcommunity.com/groups/RXSEND", "Opens the Steam group page.")
openURLCommand("ulx discord", "!discord", "https://discord.gg/evnTaEKnGq", "Opens the Discord invite.")
openURLCommand("ulx rules", "!rules", "https://www.kdocs.cn/l/cg23dmJ9DPwk", "Opens the server rules.")
openURLCommand("ulx faq", "!faq", "https://steamcommunity.com/groups/RXSEND/discussions/0/4287991687312245493/", "Opens the FAQ page.")

-------------------------------------------------------------------------------
-- Gimp / Mute / Gag
-------------------------------------------------------------------------------

ulx.gimpSays = ulx.gimpSays or {
	"Potato mode activated.",
	"What did you just say?",
	"Gibberish generator online.",
	"Cluck cluck cluck!",
}

function ulx.addGimpSay(say)
	table.insert(ulx.gimpSays, tostring(say))
end

function ulx.clearGimpSays()
	for i = #ulx.gimpSays, 1, -1 do ulx.gimpSays[i] = nil end
end

do
	local cmd = Cmd.new("Chat", "ulx gimp", function(calling_ply, target_plys, should_ungimp)
		eachTarget(target_plys, function(target)
			target.ulx_gimped = not should_ungimp
			if target.SetNWBool then target:SetNWBool("ulx_gimped", target.ulx_gimped) end
		end)
		if should_ungimp then
			logAction(calling_ply, "#A restored normal chat for #T", target_plys)
		else
			logAction(calling_ply, "#A turned #T into a gimp", target_plys)
		end
	end, "!gimp")
	addPlayers(cmd, false, "target(s)")
	cmd:addParam({ type = ARG.BoolArg, invisible = true })
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Marks the target player(s) as gimped (gibberish chat).")
	local opp = {}
	opp[3] = true
	cmd:setOpposite("ulx ungimp", opp, "!ungimp")
end

do
	local cmd = Cmd.new("Chat", "ulx mute", function(calling_ply, target_plys, should_unmute)
		eachTarget(target_plys, function(target)
			target.ulx_muted = not should_unmute
			if target.SetNWBool then target:SetNWBool("ulx_muted", target.ulx_muted) end
		end)
		if should_unmute then
			logAction(calling_ply, "#A restored voice chat for #T", target_plys)
		else
			logAction(calling_ply, "#A silenced #T", target_plys)
		end
	end, "!mute")
	addPlayers(cmd, false, "target(s)")
	cmd:addParam({ type = ARG.BoolArg, invisible = true })
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Mutes the target player(s) so they are unable to chat.")
	local opp = {}
	opp[3] = true
	cmd:setOpposite("ulx unmute", opp, "!unmute")
end

do
	local cmd = Cmd.new("Chat", "ulx gag", function(calling_ply, target_plys, should_ungag)
		eachTarget(target_plys, function(target)
			target.ulx_gagged = not should_ungag
			if target.SetNWBool then target:SetNWBool("ulx_gagged", target.ulx_gagged) end
		end)
		if should_ungag then
			logAction(calling_ply, "#A removed the gag from #T", target_plys)
		else
			logAction(calling_ply, "#A gagged #T", target_plys)
		end
	end, "!gag")
	addPlayers(cmd, false, "target(s)")
	cmd:addParam({ type = ARG.BoolArg, invisible = true })
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Gags the target player(s), disabling their microphone.")
	local opp = {}
	opp[3] = true
	cmd:setOpposite("ulx ungag", opp, "!ungag")
end

hook.Add("PlayerSay", "ULX4_CoreMuteGimp", function(ply, text)
	if not validPly(ply) then return end
	if ply.ulx_muted or ply.ulx_gimped then
		if ply.ulx_muted then return "" end
		if ply.ulx_gimped and ulx.gimpSays and #ulx.gimpSays > 0 then
			return ulx.gimpSays[math.random(#ulx.gimpSays)]
		end
		return ""
	end
end, HOOK_LOW or 1)

hook.Add("PlayerCanHearPlayersVoice", "ULX4_CoreGag", function(listener, talker)
	if not IsValid(talker) then return end
	if talker.ulx_gagged then return false end
	if talker.ulx_vote_gag_until and os.time() < talker.ulx_vote_gag_until then return false end
end)

-------------------------------------------------------------------------------
-- MOTD
-------------------------------------------------------------------------------

util.AddNetworkString("ulx4_motd")

local function buildDefaultMotdHTML()
	local hostname = cvString("hostname", "Garry's Mod Server")
	local mapName = (game and game.GetMap and game:GetMap()) or ""
	return "<html><head><style>body{background:#1b1f24;color:#d7dde5;font-family:sans-serif;padding:16px;}h1{color:#5fb3ff;}</style></head><body>"
		.. "<h1>" .. tostring(hostname) .. "</h1>"
		.. "<p>当前地图：" .. tostring(mapName) .. "</p>"
		.. "<p>欢迎来到本服务器！</p></body></html>"
end

local function sendMotdTo(ply)
	if not validPly(ply) then return end
	local mode = tonumber(cvString("ulx_showMotd", "2")) or 2
	if mode == 0 then return end
	local payload
	if mode == 1 then
		local path = cvString("ulx_motdfile", "ulx_motd.txt")
		payload = (file and file.Read and (file.Read(path, "GAME") or file.Read(path, "DATA"))) or nil
		if not payload then return end
	elseif mode == 2 then
		if ulx.generateMotdHTML then
			payload = ulx.generateMotdHTML()
		else
			payload = buildDefaultMotdHTML()
		end
	else
		payload = cvString("ulx_motdurl", "example.com/motd")
		if not payload:find("://", 1, true) then payload = "http://" .. payload end
	end
	net.Start("ulx4_motd")
	net.WriteUInt(mode, 8)
	net.WriteString(tostring(payload or ""))
	net.Send(ply)
end

function ulx.sendMotd(ply)
	sendMotdTo(ply)
end

do
	local cmd = Cmd.new("Menus", "ulx motd", function(calling_ply)
		if not validPly(calling_ply) then
			Chat.error(calling_ply, "控制台无法查看 MOTD。")
			return
		end
		if cvString("ulx_showMotd", "2") == "0" then
			local msg = cvString("ulx_motddisabledmessage", "")
			if msg == "" then msg = "本服务器已关闭 MOTD。" end
			Chat.tsay(calling_ply, msg)
			return
		end
		if cvString("ulx_showMotd", "2") == "1" then
			local path = cvString("ulx_motdfile", "ulx_motd.txt")
			local exists = false
			if file and file.Exists then
				exists = file.Exists(path, "GAME") or file.Exists(path, "DATA")
			end
			if not exists then
				Chat.error(calling_ply, "找不到 MOTD 文件。")
				return
			end
		end
		sendMotdTo(calling_ply)
	end, "!motd")
	cmd:defaultAccess(API.access.ALL)
	cmd:help("Opens the server MOTD window.")
end

hook.Add("PlayerInitialSpawn", "ULX4_CoreAutoMotd", function(ply)
	timer.Simple(2, function()
		if not IsValid(ply) then return end
		local mode = tonumber(cvString("ulx_showMotd", "2")) or 2
		if mode == 0 then return end
		sendMotdTo(ply)
	end)
end)

-------------------------------------------------------------------------------
-- Temporary user groups
-------------------------------------------------------------------------------

local TEMP_DIR = "ulx/tempuserdata"
if file and file.CreateDir then
	pcall(file.CreateDir, "ulx")
	pcall(file.CreateDir, TEMP_DIR)
end

local function splitPipes(str)
	local out = {}
	for piece in string.gmatch(tostring(str or ""), "([^|]*)") do
		out[#out + 1] = piece
	end
	return out
end

local function tempPath(id)
	return TEMP_DIR .. "/" .. tostring(id) .. ".txt"
end

local function readTempFile(id)
	if not (file and file.Read) then return nil end
	local raw = file.Read(tempPath(id), "DATA") or file.Read(tempPath(id))
	if not raw or raw == "" then return nil end
	local parts = splitPipes(raw)
	local returnGroup = parts[2]
	local tempGroup = parts[3]
	if returnGroup == "" then returnGroup = nil end
	if tempGroup == "" then tempGroup = nil end
	return tonumber(parts[1]), returnGroup, tempGroup
end

local function clearTempFile(id)
	if timer and timer.Remove then timer.Remove("ULX4TempExpire_" .. tostring(id)) end
	if file and file.Exists and (file.Exists(tempPath(id), "DATA") or file.Exists(tempPath(id))) then
		pcall(file.Delete, tempPath(id))
	end
end

local function playerTempID(ply)
	if not validPly(ply) then return nil end
	local id64
	if ply.SteamID64 then
		local ok, value = pcall(ply.SteamID64, ply)
		if ok and value then id64 = value end
	end
	if not id64 or id64 == "" then
		if ply.SteamID then id64 = ply:SteamID() end
	end
	return id64
end

local function scheduleTempExpiry(key, seconds, callback)
	if not (timer and timer.Create) then return end
	timer.Create("ULX4TempExpire_" .. tostring(key), math.max(1, seconds), 1, callback)
end

local function cancelTempExpiry(key)
	if timer and timer.Remove then timer.Remove("ULX4TempExpire_" .. tostring(key)) end
end

local function writeTempRecord(key, minutes, returnGroup, temporaryGroup)
	local expiresAt = (tonumber(minutes) or 0) * 60 + os.time()
	cancelTempExpiry(key)
	file.Write(tempPath(key), expiresAt .. "|" .. tostring(returnGroup) .. "|" .. tostring(temporaryGroup or ""))
end

function ulx.ExpireGroupChange(pl, group, tempgroup)
	if not validPly(pl) then return end
	local playerKey = playerTempID(pl)
	if not playerKey then return end
	local expiresAt, storedReturn, storedTemp = readTempFile(playerKey)
	if expiresAt and os.time() < expiresAt then
		scheduleTempExpiry(playerKey, expiresAt - os.time(), function()
			ulx.ExpireGroupChange(pl, storedReturn or group, storedTemp or tempgroup)
		end)
		return
	end

	local targetGroup = storedReturn or group
	if type(targetGroup) ~= "string" or targetGroup == "" or not UCL.Groups[targetGroup] then
		targetGroup = UCL.ACCESS_ALL
	end
	local expectedTemp = tempgroup or storedTemp
	if expectedTemp and expectedTemp ~= "" and expectedTemp ~= UCL.ACCESS_ALL and UCL.GetUserGroup(pl) ~= expectedTemp then
		-- The player was moved by an admin while timed; keep the manual group.
		clearTempFile(playerKey)
		return
	end

	local record = UCL.Authed[pl:UniqueID()]
	local allows = record and record.Allows or nil
	local denies = record and record.Denies or nil
	local steamId = pl:SteamID()
	if targetGroup == UCL.ACCESS_ALL then
		Ucl.removeUser(steamId)
	else
		Ucl.addUser(steamId, allows, denies, targetGroup)
	end
	logAction(pl, "#A was returned to group #s by the expiry timer.", targetGroup)
	clearTempFile(playerKey)
end

function ulx.CheckExpiration(pl)
	if not validPly(pl) then return end
	local playerKey = playerTempID(pl)
	if not playerKey then return end
	local expiresAt, returnGroup, tempGroup = readTempFile(playerKey)
	if not expiresAt then return end
	cancelTempExpiry(playerKey)
	local remaining = expiresAt - os.time()
	if remaining <= 0 then
		ulx.ExpireGroupChange(pl, returnGroup, tempGroup)
	else
		scheduleTempExpiry(playerKey, remaining, function()
			ulx.ExpireGroupChange(pl, returnGroup, tempGroup)
		end)
	end
end

function ulx.PeriodicExpirationCheck()
	for _, pl in ipairs(player.GetAll()) do
		if validPly(pl) then ulx.CheckExpiration(pl) end
	end
end

if timer and timer.Create then
	timer.Create("ULX4_TempExpiryTick", 3600, 0, ulx.PeriodicExpirationCheck)
end
hook.Add("PlayerAuthed", "ULX4_CoreCheckExpiration", function(pl)
	ulx.CheckExpiration(pl)
end)

function ulx.CreateExpiration(pl, exp_time, return_group, temp_group)
	local playerKey = playerTempID(pl)
	if not playerKey then return end
	writeTempRecord(playerKey, exp_time, return_group, temp_group)
end

function ulx.CreateExpirationByID(id, exp_time, return_group, temp_group)
	writeTempRecord(tostring(id), exp_time, return_group, temp_group)
end

function ulx.SteamIDTo64(id)
	id = string.Trim(tostring(id or ""))
	if string.sub(id, 1, 6) == "STEAM_" then
		local parts = splitPipes(id:gsub(":", "|"):sub(7))
		if #parts < 2 then return nil end
		local a, b = tonumber(parts[1]), tonumber(parts[2])
		if not a or not b then return nil end
		local id64 = (1197960265728 + b) + (a * 2)
		local str = string.format("%f", id64)
		return "7656" .. string.sub(str, 1, string.find(str, ".", 1, true) - 1)
	end
	return nil
end

ulx.tempuser_group_names = ulx.tempuser_group_names or {}
local function refreshTempGroupNames()
	for i = #ulx.tempuser_group_names, 1, -1 do ulx.tempuser_group_names[i] = nil end
	local names = {}
	for name in pairs(UCL.Groups) do names[#names + 1] = tostring(name) end
	table.sort(names)
	for i = 1, #names do ulx.tempuser_group_names[#ulx.tempuser_group_names + 1] = names[i] end
end
refreshTempGroupNames()
hook.Add("UCLChanged", "ULX4_CoreTempGroupNames", refreshTempGroupNames)

local function tempAssignAllowed(calling_ply, target_group, target_ply, target_id)
	if not validPly(calling_ply) then return true end
	if ulx.pgCanTempAssign then
		local ok, err = ulx.pgCanTempAssign(calling_ply, target_group)
		if not ok then
			Chat.error(calling_ply, err or "不能将玩家分配到该权限组")
			return false
		end
	end
	local callerGroup = UCL.GetUserGroup(calling_ply)
	local curGroup
	if validPly(target_ply) then
		curGroup = UCL.GetUserGroup(target_ply)
	elseif target_id then
		local key = UCL.Users[target_id] or UCL.Users[string.upper(tostring(target_id))]
		curGroup = key and key.Group or nil
	end
	if curGroup and ulx.pgCanControlGroup and not ulx.pgCanControlGroup(callerGroup, curGroup) then
		Chat.error(calling_ply, "你不能操作级别高于自身或受保护的玩家")
		return false
	end
	return true
end

do
	local cmd = Cmd.new("User Management", "ulx tempadduser", function(calling_ply, target_ply, group_name, exp_time, return_group_name)
		group_name = tostring(group_name or "")
		return_group_name = tostring(return_group_name or "user")
		exp_time = tonumber(exp_time) or 0
		if not UCL.Groups[group_name] then
			Chat.error(calling_ply, "权限组无效：" .. group_name)
			return
		end
		if not UCL.Groups[return_group_name] then
			Chat.error(calling_ply, "返回权限组无效：" .. return_group_name)
			return
		end
		if not tempAssignAllowed(calling_ply, group_name, target_ply) then return end
		if not tempAssignAllowed(calling_ply, return_group_name, target_ply) then return end

		local uid = target_ply:UniqueID()
		local info = UCL.Authed[uid]
		if not info then
			UCL.Probe(target_ply)
			info = UCL.Authed[uid] or UCL.NewGuest()
			UCL.Authed[uid] = info
		end
		local id = target_ply:SteamID()
		Ucl.addUser(id, info.Allows, info.Denies, group_name)
		logAction(calling_ply, "#A put #T into group #s for " .. exp_time .. " minutes.", target_ply, group_name)
		ulx.CreateExpiration(target_ply, exp_time, return_group_name, group_name)
		local SID = playerTempID(target_ply)
		timer.Create("ULX4TempExpire_" .. tostring(SID), math.max(1, exp_time * 60), 1, function()
			ulx.ExpireGroupChange(target_ply, return_group_name, group_name)
		end)
	end)
	addPlayer(cmd, false, "player")
	addString(cmd, "group", false, nil, ulx.tempuser_group_names)
	addNum(cmd, "minutes", false, 0, 0)
	addString(cmd, "return group", false, "user", ulx.tempuser_group_names)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Temporarily adds a player to a group for a number of minutes.")
end

do
	local cmd = Cmd.new("User Management", "ulx tempadduserid", function(calling_ply, target_id, group_name, exp_time, return_group_name)
		target_id = string.upper(string.Trim(tostring(target_id or "")))
		group_name = tostring(group_name or "")
		return_group_name = tostring(return_group_name or "user")
		exp_time = tonumber(exp_time) or 0
		if not UCL.Groups[group_name] then
			Chat.error(calling_ply, "权限组无效：" .. group_name)
			return
		end
		if not UCL.Groups[return_group_name] then
			Chat.error(calling_ply, "返回权限组无效：" .. return_group_name)
			return
		end
		local id64 = ulx.SteamIDTo64(target_id)
		if not id64 then
			Chat.error(calling_ply, "SteamID 无效。")
			return
		end
		local target_ply
		for _, p in ipairs(player.GetAll()) do
			if validPly(p) then
				local sid = p.SteamID and p:SteamID() or ""
				if sid == target_id or string.upper(sid) == target_id then
					target_ply = p
					break
				end
			end
		end
		if not tempAssignAllowed(calling_ply, group_name, target_ply, target_id) then return end
		if not tempAssignAllowed(calling_ply, return_group_name, target_ply, target_id) then return end

		if validPly(target_ply) then
			local uid = target_ply:UniqueID()
			local info = UCL.Authed[uid]
			if not info then
				UCL.Probe(target_ply)
				info = UCL.Authed[uid] or UCL.NewGuest()
				UCL.Authed[uid] = info
			end
			Ucl.addUser(target_ply:SteamID(), info.Allows, info.Denies, group_name)
			logAction(calling_ply, "#A put #T into group #s for " .. exp_time .. " minutes.", target_ply, group_name)
			ulx.CreateExpiration(target_ply, exp_time, return_group_name, group_name)
			local SID = playerTempID(target_ply)
			timer.Create("ULX4TempExpire_" .. tostring(SID), math.max(1, exp_time * 60), 1, function()
				ulx.ExpireGroupChange(target_ply, return_group_name, group_name)
			end)
		else
			local key = UCL.Users[target_id] or UCL.Users[id64]
			if key then
				Ucl.addUser(target_id, key.Allows, key.Denies, group_name)
			else
				Ucl.addUser(target_id, nil, nil, group_name)
			end
			logAction(calling_ply, "#A put ID " .. target_id .. " into group #s for " .. exp_time .. " minutes.", group_name)
			ulx.CreateExpirationByID(id64, exp_time, return_group_name, group_name)
			local function expireID()
				local exptime, rgroup, tgroup = readTempFile(id64)
				if exptime and os.time() < exptime then
					timer.Create("ULX4TempExpire_" .. id64, math.max(1, exptime - os.time()), 1, expireID)
					return
				end
				local online
				for _, p in ipairs(player.GetAll()) do
					if validPly(p) and p.SteamID64 then
						local okId, sid64 = pcall(p.SteamID64, p)
						if okId and tostring(sid64) == id64 then online = p break end
					end
				end
				if online then
					ulx.ExpireGroupChange(online, rgroup or return_group_name, tgroup or group_name)
				else
					local targetGroup = rgroup or return_group_name
					if type(targetGroup) ~= "string" or targetGroup == "" or not UCL.Groups[targetGroup] then
						targetGroup = UCL.ACCESS_ALL
					end
					Ucl.addUser(target_id, nil, nil, targetGroup)
					clearTempFile(id64)
				end
			end
			timer.Create("ULX4TempExpire_" .. id64, math.max(1, exp_time * 60), 1, expireID)
		end
	end)
	addString(cmd, "SteamID", false)
	addString(cmd, "group", false, nil, ulx.tempuser_group_names)
	addNum(cmd, "minutes", false, 0, 0)
	addString(cmd, "return group", false, "user", ulx.tempuser_group_names)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Temporarily adds a player ID to a group for a number of minutes.")
end

-------------------------------------------------------------------------------
-- Third person / first person
-------------------------------------------------------------------------------

util.AddNetworkString("ulx4_view_third")
util.AddNetworkString("ulx4_view_first")

function ulx.thirdperson(calling_ply, target_plys)
	eachTarget(target_plys, function(target)
		net.Start("ulx4_view_third")
		net.Send(target)
		target.IsInThirdPerson = true
	end)
end

function ulx.firstperson(calling_ply, target_plys)
	eachTarget(target_plys, function(target)
		net.Start("ulx4_view_first")
		net.Send(target)
		target.IsInThirdPerson = false
	end)
end

do
	local cmd = Cmd.new("Fun", "ulx thirdperson", function(calling_ply, target_plys)
		ulx.thirdperson(calling_ply, target_plys)
	end, "!thirdperson")
	addPlayers(cmd, false, "target(s)")
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Enables third person for the target player(s).")
end

do
	local cmd = Cmd.new("Fun", "ulx firstperson", function(calling_ply, target_plys)
		ulx.firstperson(calling_ply, target_plys)
	end, "!firstperson")
	addPlayers(cmd, false, "target(s)")
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Disables third person for the target player(s).")
end

-------------------------------------------------------------------------------
-- Votegag / votemute
-------------------------------------------------------------------------------

local Vote = API.vote

local function voteYesPassed(t, ratioName, minName, defaultRatio, defaultMin)
	local yes = tonumber(t.results and t.results[1]) or 0
	local no = tonumber(t.results and t.results[2]) or 0
	local ratio = cvFloat(ratioName, defaultRatio)
	local minVotes = cvFloat(minName, defaultMin)
	if yes <= no or yes <= 0 then return false end
	if yes < minVotes then return false end
	if t.voters > 0 and (yes / t.voters) < ratio then return false end
	return true
end

local function clearVoteGag(ply)
	if not IsValid(ply) then return end
	ply.ulx_vote_gag_until = nil
	if ply.RemovePData then pcall(function() ply:RemovePData("votegagged") end) end
end

local function clearVoteMute(ply)
	if not IsValid(ply) then return end
	ply.ulx_vote_mute_until = nil
	if ply.RemovePData then pcall(function() ply:RemovePData("votemuted") end) end
end

local function isVoteGagged(ply)
	if not IsValid(ply) then return false end
	if ply.ulx_vote_gag_until then
		if os.time() < ply.ulx_vote_gag_until then return true end
		clearVoteGag(ply)
	end
	return false
end

local function isVoteMuted(ply)
	if not IsValid(ply) then return false end
	if ply.ulx_vote_mute_until then
		if os.time() < ply.ulx_vote_mute_until then return true end
		clearVoteMute(ply)
	end
	return false
end

hook.Add("PlayerCanHearPlayersVoice", "ULX4_CoreVoteGag", function(listener, talker)
	if IsValid(talker) and isVoteGagged(talker) then return false end
end)

hook.Add("PlayerSay", "ULX4_CoreVoteMute", function(ply, text)
	if validPly(ply) and isVoteMuted(ply) then return "" end
end, HOOK_HIGH or 5)

if Vote then
	do
		local cmd = Cmd.new("Voting", "ulx votegag", function(calling_ply, target_ply, minutes, reason)
			if not validPly(target_ply) then
				Chat.error(calling_ply, "目标玩家无效。")
				return
			end
			minutes = tonumber(minutes) or 10
			local title = "是否禁止 " .. target_ply:Nick() .. " 使用语音 " .. minutes .. " 分钟？"
			if reason and reason ~= "" then title = title .. " (" .. reason .. ")" end
			local ok, err = Vote.doVote(title, { "Yes", "No" }, function(t)
				if voteYesPassed(t, "ulx_votegagSuccessratio", "ulx_votegagMinvotes", 0.75, 6) then
					target_ply.ulx_vote_gag_until = os.time() + minutes * 60
					if target_ply.SetPData then pcall(function() target_ply:SetPData("votegagged", minutes) end) end
					Chat.tsay(nil, "投票通过：" .. target_ply:Nick() .. " 被禁音 " .. minutes .. " 分钟。")
				else
					Chat.tsay(nil, "投票未通过：该玩家不会被禁音。")
				end
			end, 20)
			if not ok then Chat.error(calling_ply, tostring(err or "无法发起投票")) end
		end, "!votegag")
		addPlayer(cmd, false, "player")
		addNum(cmd, "minutes", true, 10, 0, 9999, true)
		addRest(cmd, "reason", true)
		cmd:defaultAccess(API.access.ALL)
		cmd:help("Starts a public vote to gag a player.")
	end

	do
		local cmd = Cmd.new("Voting", "ulx unvotegag", function(calling_ply, target_plys)
			eachTarget(target_plys, function(target)
				if isVoteGagged(target) or target.ulx_vote_gag_until then
					clearVoteGag(target)
					logAction(calling_ply, "#A 通过投票解除了 #T 的禁音", target)
				else
					Chat.error(calling_ply, target:Nick() .. " 当前没有被禁音。")
				end
			end)
		end, "!unvotegag")
		addPlayers(cmd, false, "target(s)")
		cmd:defaultAccess(API.access.ADMIN)
		cmd:help("Removes a vote-gag from player(s).")
	end

	do
		local cmd = Cmd.new("Voting", "ulx votemute", function(calling_ply, target_ply, minutes, reason)
			if not validPly(target_ply) then
				Chat.error(calling_ply, "目标玩家无效。")
				return
			end
			minutes = tonumber(minutes) or 1440
			local title = "是否禁止 " .. target_ply:Nick() .. " 聊天 " .. minutes .. " 分钟？"
			if reason and reason ~= "" then title = title .. " (" .. reason .. ")" end
			local ok, err = Vote.doVote(title, { "Yes", "No" }, function(t)
				if voteYesPassed(t, "ulx_votemuteSuccessratio", "ulx_votemuteMinvotes", 0.75, 6) then
					target_ply.ulx_vote_mute_until = os.time() + minutes * 60
					if target_ply.SetPData then pcall(function() target_ply:SetPData("votemuted", minutes) end) end
					Chat.tsay(nil, "投票通过：" .. target_ply:Nick() .. " 被禁言 " .. minutes .. " 分钟。")
				else
					Chat.tsay(nil, "投票未通过：该玩家不会被禁言。")
				end
			end, 20)
			if not ok then Chat.error(calling_ply, tostring(err or "无法发起投票")) end
		end, "!votemute")
		addPlayer(cmd, false, "player")
		addNum(cmd, "minutes", true, 1440, 0, 99999, true)
		addRest(cmd, "reason", true)
		cmd:defaultAccess(API.access.ALL)
		cmd:help("Starts a public vote to mute a player.")
	end

	do
		local cmd = Cmd.new("Voting", "ulx unvotemute", function(calling_ply, target_plys)
			eachTarget(target_plys, function(target)
				if isVoteMuted(target) or target.ulx_vote_mute_until then
					clearVoteMute(target)
					logAction(calling_ply, "#A 通过投票解除了 #T 的禁言", target)
				else
					Chat.error(calling_ply, target:Nick() .. " 当前没有被禁言。")
				end
			end)
		end, "!unvotemute")
		addPlayers(cmd, false, "target(s)")
		cmd:defaultAccess(API.access.ADMIN)
		cmd:help("Removes a vote-mute from player(s).")
	end
end
