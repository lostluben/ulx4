--[[
	Core ConVars, non-command accesses and built-in server hooks.

	Defines the configurable chat/name/log/vote/slot settings and the hooks
	that enforce them.
]]

if not SERVER then return end

ulx4 = ulx4 or {}
local API = ulx4
local Chat = API.chat
local Util = API.util
local UCL = ulx.UCL
local Bans = API.bans

local ALL = API.access.ALL
local ADMIN = API.access.ADMIN
local SUPERADMIN = API.access.SUPERADMIN

ulx.cvars = ulx.cvars or {}

local function registerCvar(name, default, help, group, category)
	local access = "ulx " .. name
	UCL.RegisterAccess(access, group or ALL, help or "", category or "Cvar")
	local cvarName = "ulx_" .. tostring(name):gsub(" ", "_")
	local noSpace = tostring(name):gsub(" ", "_")
	local obj
	if API.cvars and API.cvars.replicated then
		obj = API.cvars.replicated(cvarName, cvarName, tostring(default), true, false, access)
	elseif CreateConVar then
		obj = GetConVar(cvarName) or CreateConVar(cvarName, tostring(default), FCVAR_ARCHIVE or 0)
	end
	ulx.cvars[string.lower(name)] = {
		help = help or "",
		cvar = noSpace,
		original = name,
		obj = obj,
		access = access,
	}
	return obj
end

-------------------------------------------------------------------------------
-- Chat / Util / MOTD / Slots / Log / Vote ConVars
-------------------------------------------------------------------------------

local chattimeCvar = registerCvar("chattime", "1.5", "<seconds> - Minimum delay between chat lines per player; 0 turns throttling off.", ADMIN)
registerCvar("meChatEnabled", "1", "Use of '/me' actions: 0 = blocked, 1 = Sandbox only, 2 = always allowed.", ADMIN)
registerCvar("welcomemessage", "", "<text> - Printed to each player after they spawn for the first time.", ADMIN)

registerCvar("kickAfterNameChanges", "0", "<count> - Maximum name changes allowed inside the cooldown window; 0 disables the limit.", ADMIN)
registerCvar("kickAfterNameChangesCooldown", "60", "<seconds> - Length of the rolling name-change window.", ADMIN)
registerCvar("kickAfterNameChangesWarning", "1", "1 to warn players before they run out of name changes, 0 to stay silent.", ADMIN)
registerCvar("gravityProtection", "1", "Prevent lower-ranked players from carrying higher-ranked players with the physgun or gravity gun.", ADMIN)

registerCvar("showMotd", "2", "0 = hidden, 1 = local HTML, 2 = info popup, 3 = web URL.", ADMIN)
registerCvar("motdfile", "ulx_motd.txt", "HTML file path relative to garrysmod/ used in mode 1.", ADMIN)
registerCvar("motdurl", "example.com/motd", "Web page shown when the MOTD mode is 3.", ADMIN)
registerCvar("motddisabledmessage", "", "Text displayed to players when the MOTD is switched off.", ADMIN)

registerCvar("rslotsMode", "0", "Reserved-slot strategy: 0 = off, 1 = dynamic, 2 = fixed count, 3 = kick newest.", ADMIN)
registerCvar("rslots", "2", "Number of slots reserved by the rslots system.", ADMIN)
registerCvar("rslotsVisible", "1", "1 keeps reserved slots visible to players, 0 hides them.", ADMIN)

registerCvar("logEcho", "2", "Command echo mode: 0 = silent, 1 = anonymous, 2 = show actor and targets.", SUPERADMIN)
registerCvar("logEchoColors", "1", "Colourise echoed commands in chat.", SUPERADMIN)
registerCvar("logEchoColorDefault", "151 211 255", "Fallback RGB text colour for echoes.", SUPERADMIN)
registerCvar("logEchoColorConsole", "0 0 0", "RGB colour assigned to console-originated actions.", SUPERADMIN)
registerCvar("logEchoColorSelf", "75 0 130", "RGB colour used for the calling player.", SUPERADMIN)
registerCvar("logEchoColorEveryone", "0 128 128", "RGB colour used when an action targets everyone.", SUPERADMIN)
registerCvar("logEchoColorPlayerAsGroup", "1", "Use each target group's colour in echoes.", SUPERADMIN)
registerCvar("logEchoColorPlayer", "255 255 0", "RGB colour for player targets when group colours are disabled.", SUPERADMIN)
registerCvar("logEchoColorMisc", "0 255 0", "RGB colour for remaining text in echoes.", SUPERADMIN)
registerCvar("logFile", "1", "Write log lines to disk.", SUPERADMIN)
registerCvar("logEvents", "1", "Record connection, disconnection and death events.", SUPERADMIN)
registerCvar("logChat", "1", "Record player chat messages.", SUPERADMIN)
registerCvar("logSpawns", "1", "Record spawns of props and entities.", SUPERADMIN)
registerCvar("logSpawnsEcho", "1", "Spawn echo visibility: -1 = off, 0 = console, 1 = staff, 2 = everyone.", SUPERADMIN)
registerCvar("logJoinLeaveEcho", "1", "Announce joins and leaves to connected staff.", SUPERADMIN)
registerCvar("logDir", "ulx_logs", "Folder below garrysmod/data where log files are written.", SUPERADMIN)

registerCvar("voteEcho", "0", "Broadcast vote progress publicly.", SUPERADMIN)
registerCvar("votegagSuccessratio", "0.75", "Fraction of yes votes required by a vote-gag.", SUPERADMIN)
registerCvar("votegagMinvotes", "6", "Smallest number of voters for vote-gag to pass.", SUPERADMIN)
registerCvar("votemuteSuccessratio", "0.75", "Fraction of yes votes required by a vote-mute.", SUPERADMIN)
registerCvar("votemuteMinvotes", "6", "Smallest number of voters for vote-mute to pass.", SUPERADMIN)

registerCvar("votebanSuccessratio", "0.7", "Fraction of yes votes required by a vote-ban.", ADMIN)
registerCvar("votebanMinvotes", "3", "Smallest number of voters for vote-ban to pass.", ADMIN)
registerCvar("votekickSuccessratio", "0.6", "Fraction of yes votes required by a vote-kick.", ADMIN)
registerCvar("votekickMinvotes", "2", "Smallest number of voters for vote-kick to pass.", ADMIN)
registerCvar("votemap2Successratio", "0.5", "Fraction of yes votes required by a map vote.", ADMIN)
registerCvar("votemap2Minvotes", "3", "Smallest number of voters for a map vote to pass.", ADMIN)
registerCvar("votemapEnabled", "1", "Allow players to start map votes.", ADMIN)
registerCvar("votemapMintime", "10", "Warm-up delay after a map change before votes are accepted.", ADMIN)
registerCvar("votemapWaittime", "5", "Cooldown before a player may recast their map vote.", ADMIN)
registerCvar("votemapSuccessratio", "0.5", "Share of votes needed to win a map vote.", ADMIN)
registerCvar("votemapMinvotes", "3", "Minimum participating voters for a map vote.", ADMIN)
registerCvar("votemapVetotime", "30", "Window in seconds for staff to veto a passed map vote.", ADMIN)
registerCvar("votemapMapmode", "1", "1 treats the map list as exclusions, 2 as an allow-list.", ADMIN)

-------------------------------------------------------------------------------
-- Extra non-command accesses
-------------------------------------------------------------------------------

UCL.RegisterAccess("ulx seeasay", API.access.OPERATOR, "Read admin-to-admin 'asay' messages.", "Other")
UCL.RegisterAccess("ulx physgunplayer", ADMIN, "Carry other players with the physgun.", "Other")
UCL.RegisterAccess("ulx reservedslots", ADMIN, "Join through reserved slots.", "Other")
UCL.RegisterAccess("ulx seeanonymousechoes", ADMIN, "Unmask anonymous command echoes.", "Other")
UCL.RegisterAccess("ulx spawnecho", ADMIN, "Receive spawn and join echoes in console.", "Other")
UCL.RegisterAccess("ulx hiddenecho", SUPERADMIN, "View echoes that are normally hidden.", "Other")
UCL.RegisterAccess("ulx menu", ALL, "Open the ULX4 administration menu.", "Command")

-------------------------------------------------------------------------------
-- Cvar helpers
-------------------------------------------------------------------------------

local function getCvar(name)
	return GetConVar and GetConVar(name) or nil
end

local function cvarInt(name, default)
	local cv = getCvar(name)
	if cv and cv.GetInt then
		local ok, v = pcall(cv.GetInt, cv)
		if ok then return tonumber(v) or default end
	end
	return default
end

local function cvarFloat(name, default)
	local cv = getCvar(name)
	if cv and cv.GetFloat then
		local ok, v = pcall(cv.GetFloat, cv)
		if ok then return tonumber(v) or default end
	end
	return default
end

local function cvarString(name, default)
	local cv = getCvar(name)
	if cv and cv.GetString then
		local ok, v = pcall(cv.GetString, cv)
		if ok then return tostring(v) end
	end
	return default
end

local function cvarBool(name, default)
	local cv = getCvar(name)
	if cv and cv.GetBool then
		local ok, v = pcall(cv.GetBool, cv)
		if ok then return v end
	end
	return default
end

-------------------------------------------------------------------------------
-- Chat hooks: anti-spam, /me, welcome
-------------------------------------------------------------------------------

local lastChat = {}

hook.Add("PlayerSay", "ULX4_CoreChatTime", function(ply, text, teamChat)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	local chattime = cvarFloat("ulx_chattime", 1.5)
	if chattime <= 0 then return end
	local now = CurTime()
	if lastChat[ply] and (lastChat[ply] + chattime) > now then
		return ""
	end
	lastChat[ply] = now
end, HOOK_LOW or 1)

hook.Add("PlayerSay", "ULX4_CoreMeChat", function(ply, text, teamChat)
	if type(text) ~= "string" or not IsValid(ply) then return end
	if ply.ulx_gimped or ply.ulx_muted then return end
	local enabled = cvarInt("ulx_meChatEnabled", 1)
	if enabled == 0 then return end
	if enabled ~= 2 then
		local gm = (GAMEMODE and GAMEMODE.Name) or ""
		if gm ~= "Sandbox" then return end
	end
	if text:sub(1, 4) ~= "/me " then return end
	local msg = string.format("*** %s %s", ply:Nick(), text:sub(5))
	if teamChat and team and team.GetPlayers then
		local players = team.GetPlayers(ply:Team())
		for i = 1, #(players or {}) do
			Chat.tsay(players[i], "(TEAM) " .. msg)
		end
	else
		Chat.tsay(nil, msg)
	end
	if cvarBool("ulx_logChat", true) then
		if API.log and API.log.write then API.log.write(msg) end
	end
	return ""
end, HOOK_LOW or 1)

hook.Add("PlayerInitialSpawn", "ULX4_CoreWelcome", function(ply)
	local message = cvarString("ulx_welcomemessage", "")
	if message == "" then return end
	message = message:gsub("%%curmap%%", tostring((game and game.GetMap and game:GetMap()) or ""))
	message = message:gsub("%%host%%", cvarString("hostname", ""))
	message = message:gsub("%%ulx_version%%", tostring(API.version))
	if ply.ChatPrint then pcall(function() ply:ChatPrint(message) end) else Chat.tsay(ply, message) end
end)

hook.Add("PlayerDisconnected", "ULX4_CoreChatCleanup", function(ply)
	lastChat[ply] = nil
end)

-------------------------------------------------------------------------------
-- Name change limit
-------------------------------------------------------------------------------

local nameChangeTable = {}
ulx.nameChangeTable = nameChangeTable

local function checkNameChangeLimit(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	local maxAttempts = cvarInt("ulx_kickAfterNameChanges", 0)
	if maxAttempts == 0 then return end
	local duration = cvarInt("ulx_kickAfterNameChangesCooldown", 60)
	local showWarning = cvarInt("ulx_kickAfterNameChangesWarning", 1)
	local key = ply:SteamID()
	nameChangeTable[key] = nameChangeTable[key] or {}
	local list = nameChangeTable[key]
	for i = #list, 1, -1 do
		if CurTime() - list[i] > duration then
			table.remove(list, i)
		end
	end
	table.insert(list, CurTime())
	local curAttempts = #list
	if curAttempts >= maxAttempts then
		local kickReason = "频繁更改昵称"
		if Bans and Bans.kick then
			Bans.kick(ply, kickReason)
		elseif ply.Kick then
			ply:Kick(kickReason)
		end
	elseif showWarning == 1 then
		Chat.tsay(ply, string.format("提示：你在过去 %d 秒内已改名 %d 次（上限 %d 次）", duration, curAttempts, maxAttempts))
	end
end

hook.Add("ULibPlayerNameChanged", "ULX4_CoreNameLimit", function(ply, oldname, newname)
	checkNameChangeLimit(ply)
end)

if gameevent and gameevent.Listen then
	pcall(gameevent.Listen, "player_changename")
end

hook.Add("player_changename", "ULX4_CoreNameLimitEvent", function(data)
	if type(data) == "table" and data.userid then
		for _, p in ipairs(player.GetAll()) do
			if IsValid(p) and p:IsPlayer() and p.UserID and p:UserID() == tonumber(data.userid) then
				checkNameChangeLimit(p)
				break
			end
		end
	elseif IsValid(data) then
		checkNameChangeLimit(data)
	end
end)

hook.Add("PlayerDisconnected", "ULX4_CoreNameLimitCleanup", function(ply)
	nameChangeTable[ply:SteamID()] = nil
end)

-------------------------------------------------------------------------------
-- Logger (file + console)
-------------------------------------------------------------------------------

local logApi = API.log or {}
API.log = logApi

local function logFilePath()
	local dir = cvarString("ulx_logDir", "ulx_logs")
	local fname = os.date("%m-%d-%y") .. ".txt"
	return dir, dir .. "/" .. fname
end

function logApi.write(msg)
	msg = tostring(msg or "")
	if cvarBool("ulx_logFile", true) then
		local dir, path = logFilePath()
		if file and file.CreateDir then pcall(file.CreateDir, dir) end
		if file then
			local existing = file.Exists and (file.Read(path, "DATA") or file.Read(path)) or nil
			if existing and file.Append then
				pcall(file.Append, path, msg .. "\n")
			elseif file.Write then
				pcall(file.Write, path, (existing or "") .. msg .. "\n")
			end
		end
	end
	if print then print("[" .. os.date("%H:%M:%S") .. "] " .. msg) end
end

function logApi.line(prefix, msg)
	logApi.write(os.date("[%H:%M:%S] ") .. tostring(prefix or "") .. " " .. tostring(msg or ""))
end

hook.Add("PlayerSay", "ULX4_CoreLogChat", function(ply, text, teamChat)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	if not cvarBool("ulx_logChat", true) then return end
	if type(text) ~= "string" then return end
	local flag = teamChat and "(TEAM) " or ""
	logApi.line(flag .. "[" .. ply:SteamID() .. "][" .. UCL.GetUserGroup(ply) .. "]", ply:Nick() .. ": " .. text)
end, HOOK_LOW or 1)

hook.Add("PlayerInitialSpawn", "ULX4_CoreLogJoin", function(ply)
	if not cvarBool("ulx_logEvents", true) then return end
	logApi.line("[JOIN]", string.format("%s (%s) <%s>", ply:Nick(), ply:SteamID(), ply.IPAddress and ply:IPAddress() or ""))
	if cvarInt("ulx_logJoinLeaveEcho", 1) == 1 then
		Chat.tsay(nil, "[ULX] " .. ply:Nick() .. " joined the server.")
	end
end)

hook.Add("PlayerDisconnected", "ULX4_CoreLogLeave", function(ply)
	if not cvarBool("ulx_logEvents", true) then return end
	logApi.line("[LEAVE]", string.format("%s (%s)", ply:Nick(), ply:SteamID()))
	if cvarInt("ulx_logJoinLeaveEcho", 1) == 1 then
		Chat.tsay(nil, "[ULX] " .. ply:Nick() .. " left the server.")
	end
end)

-------------------------------------------------------------------------------
-- Physgun player
-------------------------------------------------------------------------------

hook.Add("PhysgunPickup", "ULX4_CorePhysgunPlayer", function(ply, ent)
	if not IsValid(ply) or not IsValid(ent) then return end
	if ent:IsPlayer() and ent ~= ply then
		local allowPickup = true
		if ply.GetInfoNum then
			local ok, v = pcall(ply.GetInfoNum, ply, "cl_pickupplayers", 1)
			if ok then allowPickup = tonumber(v) ~= 0 end
		end
		local ok, allowed = pcall(UCL.Query, ply, "ulx physgunplayer")
		if ok and allowed and allowPickup then
			if cvarBool("ulx_gravityProtection", true) and not UCL.CanTarget(ply, ent) then return false end
			if ent.SetMoveType then ent:SetMoveType(MOVETYPE_NONE) end
			return true
		end
	end
end, HOOK_HIGH or 4)

hook.Add("GravGunPickupAllowed", "ULX4_CoreGravGunPlayer", function(ply, ent)
	if not IsValid(ply) or not IsValid(ent) then return end
	if ent:IsPlayer() and ent ~= ply and cvarBool("ulx_gravityProtection", true) then
		if not UCL.CanTarget(ply, ent) then return false end
	end
end, HOOK_HIGH or 4)

hook.Add("PhysgunDrop", "ULX4_CorePhysgunPlayerDrop", function(ply, ent)
	if IsValid(ent) and ent:IsPlayer() then
		if ent.SetMoveType then ent:SetMoveType(MOVETYPE_WALK) end
	end
end)

-------------------------------------------------------------------------------
-- Reserved slots
-------------------------------------------------------------------------------

local function calcSlots(disconnect)
	local mode = cvarInt("ulx_rslotsMode", 0)
	if mode == 3 then return 1 end
	local slots = cvarInt("ulx_rslots", 2)
	if mode == 2 then return slots end
	if mode == 1 then
		local admins = 0
		for _, p in ipairs(player.GetAll()) do
			if IsValid(p) and p:IsPlayer() and p.IsConnected and p:IsConnected() then
				local ok, allowed = pcall(UCL.Query, p, "ulx reservedslots")
				if ok and allowed then admins = admins + 1 end
			end
		end
		if disconnect then admins = admins - 1 end
		if admins < 0 then admins = 0 end
		local rslots = slots - admins
		if rslots < 0 then rslots = 0 end
		return rslots
	end
	return 0
end

local function updateVisibleSlots(disconnect)
	if cvarBool("ulx_rslotsVisible", true) then return end
	local slots = calcSlots(disconnect)
	local maxPlayers = (game and game.MaxPlayers and game:MaxPlayers()) or 0
	if maxPlayers > 0 and game and game.ConsoleCommand then
		game.ConsoleCommand("sv_visiblemaxplayers " .. math.max(0, maxPlayers - slots) .. "\n")
	end
end

function ulx4._updateReservedSlots(ply, disconnect)
	updateVisibleSlots(disconnect)
end

hook.Add("PlayerDisconnected", "ULX4_CoreSlotsLeave", function(ply)
	updateVisibleSlots(false)
end)

hook.Add("PlayerAuthed", "ULX4_CoreReservedSlots", function(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	local mode = cvarInt("ulx_rslotsMode", 0)
	if mode == 0 then return end
	local slots = calcSlots(false)
	local cur = #player.GetAll()
	local maxPlayers = (game and game.MaxPlayers and game:MaxPlayers()) or 0
	if maxPlayers <= 0 then return end
	local ok, allowed = pcall(UCL.Query, ply, "ulx reservedslots")
	if ok and allowed then
		if mode == 3 and cur + slots > maxPlayers then
			local shortest, shortestTime = nil, math.huge
			for _, p in ipairs(player.GetAll()) do
				if IsValid(p) and p:IsPlayer() then
					local ok2, allowed2 = pcall(UCL.Query, p, "ulx reservedslots")
					if not (ok2 and allowed2) then
						local t = p.TimeConnected and p:TimeConnected() or 0
						if t < shortestTime then shortestTime = t shortest = p end
					end
				end
			end
			if shortest then
				local releaseText = "为腾出预留位，你已被断开（你的连接时间最短）。"
				if Bans and Bans.kick then
					Bans.kick(shortest, releaseText)
				elseif shortest.Kick then
					shortest:Kick(releaseText)
				end
			end
		end
		return
	end
	if cur + slots > maxPlayers then
		if timer and timer.Simple then
			timer.Simple(0, function()
				if not IsValid(ply) then return end
				local slotText = "你已断开：当前仅剩预留位。"
				if Bans and Bans.kick then
					Bans.kick(ply, slotText)
				elseif ply.Kick then
					ply:Kick(slotText)
				end
			end)
		elseif Bans and Bans.kick then
			Bans.kick(ply, "你已断开：当前仅剩预留位。")
		end
	end
end, HOOK_MONITOR_LOW or 1)

if timer and timer.Simple then
	timer.Simple(0, function()
		updateVisibleSlots(false)
	end)
end
