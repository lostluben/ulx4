--[[
	Compatibility shim exposing the historical ULib / ULX3 scripting surface.

	Each ULib.* and legacy ulx.* entry point forwards to the ulx4 API so older
	third-party addons keep working without shipping a second admin backend.
]]

if ULib then
	if ULib.__ulx4_legacy then return end
	-- A different (original) ULib is already loaded; do not overwrite it.
	return
end

if not ulx4 then
	error("[legacy_ulib] ulx4 API is not loaded yet!")
end

ULib = {}
ULib.__ulx4_legacy = true

ULib.RELEASE = true
ULib.VERSION = 2.71
ULib.AUTOMATIC_UPDATE_CHECKS = false
ULib.plugins = {}

ULib.ACCESS_ALL = ulx4.access.ALL
ULib.ACCESS_OPERATOR = ulx4.access.OPERATOR
ULib.ACCESS_ADMIN = ulx4.access.ADMIN
ULib.ACCESS_SUPERADMIN = ulx4.access.SUPERADMIN
ULib.DEFAULT_ACCESS = ULib.ACCESS_ALL
ULib.DEFAULT_TSAY_COLOR = Color(151, 211, 255)
ULib.DEFAULT_GRANT_ACCESS = { allow = {}, deny = {} }

-- Hook constants
ULib.HOOK_UCLAUTH = ulx4.hooks.UCLAuthed
ULib.HOOK_UCLCHANGED = ulx4.hooks.UCLChanged
ULib.HOOK_ACCESS_REGISTERED = ulx4.hooks.AccessRegistered
ULib.HOOK_REPCVARCHANGED = ulx4.hooks.ReplicatedCvarChanged
ULib.HOOK_LOCALPLAYERREADY = ulx4.hooks.LocalPlayerReady
ULib.HOOK_COMMAND_CALLED = ulx4.hooks.CommandCalled
ULib.HOOK_PLAYER_TARGET = ulx4.hooks.PlayerTarget
ULib.HOOK_PLAYER_TARGETS = ulx4.hooks.PlayerTargets
ULib.HOOK_POST_TRANSLATED_COMMAND = ulx4.hooks.PostTranslatedCommand
ULib.HOOK_PLAYER_NAME_CHANGED = ulx4.hooks.PlayerNameChanged
ULib.HOOK_GETUSERS_CUSTOM_KEYWORD = ulx4.hooks.GetUsersCustomKeyword
ULib.HOOK_GETUSER_CUSTOM_KEYWORD = ulx4.hooks.GetUserCustomKeyword
ULib.HOOK_USER_KICKED = ulx4.hooks.UserKicked
ULib.HOOK_USER_BANNED = ulx4.hooks.UserBanned
ULib.HOOK_USER_UNBANNED = ulx4.hooks.UserUnbanned
ULib.HOOK_GROUP_CREATED = ulx4.hooks.GroupCreated
ULib.HOOK_GROUP_REMOVED = ulx4.hooks.GroupRemoved
ULib.HOOK_GROUP_ACCESS_CHANGE = ulx4.hooks.GroupAccessChanged
ULib.HOOK_GROUP_RENAMED = ulx4.hooks.GroupRenamed
ULib.HOOK_GROUP_INHERIT_CHANGE = ulx4.hooks.GroupInheritanceChanged
ULib.HOOK_GROUP_CANTARGET_CHANGE = ulx4.hooks.GroupCanTargetChanged
ULib.HOOK_USER_GROUP_CHANGE = ulx4.hooks.UserGroupChanged
ULib.HOOK_USER_ACCESS_CHANGE = ulx4.hooks.UserAccessChanged
ULib.HOOK_USER_REMOVED = ulx4.hooks.UserRemoved

ULib.UCL_USERS = "data/ulib/users.txt"
ULib.UCL_GROUPS = "data/ulib/groups.txt"
ULib.UCL_REGISTERED = "data/ulib/misc_registered.txt"
ULib.UCL_CANTARGET_LOCK = "data/ulib/can_target.txt"
ULib.BANS_FILE = "data/ulib/bans.txt"

-- Legacy ULX3 log/vote convars queried by external addons (e.g. custom_ulx_commands)
local function ensureLegacyConVar(cvarName, initialValue)
	if type(GetConVar) ~= "function" or type(CreateConVar) ~= "function" then return end
	if GetConVar(cvarName) ~= nil then return end
	CreateConVar(cvarName, initialValue, FCVAR_ARCHIVE or 0)
end
if SERVER then
	ensureLegacyConVar("ulx_logecho", "1")
	ensureLegacyConVar("ulx_logChat", "1")
	ensureLegacyConVar("ulx_hide_notify_superadmins", "0")
	ensureLegacyConVar("ulx_votemuteSuccessratio", "0.75")
	ensureLegacyConVar("ulx_votemuteMinvotes", "6")
	ensureLegacyConVar("ulx_votegagSuccessratio", "0.75")
	ensureLegacyConVar("ulx_votegagMinvotes", "6")
end

-------------------------------------------------------------------------------
-- UCL
-------------------------------------------------------------------------------

-- Attach ULib-style field names (allow/inherit_from/can_target/group/deny/name)
-- onto ulx4 UCL records without changing the underlying core implementation.
local UCL_CORE = ulx.UCL

local function buildAliasMetatable(fieldMap)
	return {
		__index = function(record, key)
			local underlying = fieldMap[key]
			if underlying ~= nil then return rawget(record, underlying) end
			return nil
		end,
		__newindex = function(record, key, value)
			local underlying = fieldMap[key]
			rawset(record, underlying or key, value)
		end,
	}
end

local GROUP_ALIASES = {
	allow = "Allows",
	inherit_from = "InheritFrom",
	can_target = "CanTarget",
	name = "Name",
}

local USER_ALIASES = {
	allow = "Allows",
	deny = "Denies",
	group = "Group",
	name = "Name",
	id = "ID",
}

local GROUP_ALIAS_MT = buildAliasMetatable(GROUP_ALIASES)
local USER_ALIAS_MT = buildAliasMetatable(USER_ALIASES)

local function attachAliasMeta(record, meta)
	if type(record) == "table" and getmetatable(record) == nil then
		setmetatable(record, meta)
	end
	return record
end

local function wrapRecordFactory(container, fieldName, meta)
	local factory = container[fieldName]
	if type(factory) ~= "function" then return end
	container[fieldName] = function(...)
		return attachAliasMeta(factory(...), meta)
	end
end

for _, groupRecord in pairs(UCL_CORE.Groups) do attachAliasMeta(groupRecord, GROUP_ALIAS_MT) end
for _, userRecord in pairs(UCL_CORE.Users) do attachAliasMeta(userRecord, USER_ALIAS_MT) end
for _, sessionRecord in pairs(UCL_CORE.Authed) do attachAliasMeta(sessionRecord, USER_ALIAS_MT) end

wrapRecordFactory(UCL_CORE, "NewGroup", GROUP_ALIAS_MT)
wrapRecordFactory(UCL_CORE, "NewUser", USER_ALIAS_MT)
wrapRecordFactory(UCL_CORE, "NewGuest", USER_ALIAS_MT)

ULib.ucl = setmetatable({
	groups = ulx4.ucl.groups,
	users = ulx4.ucl.users,
	authed = ulx4.ucl.authed,
	accessStrings = ulx4.ucl.registered,
}, {
	__index = function(_, key)
		return ulx4.ucl[key]
	end,
})

local accessCategories = {}
ULib.ucl.accessCategories = accessCategories

local function refreshAccessCategories()
	for access, definition in pairs(ulx4.ucl.registered or {}) do
		if type(access) == "string" and type(definition) == "table" and definition.Category ~= nil then
			accessCategories[access] = definition.Category
		end
	end
end
refreshAccessCategories()

if type(UCL_CORE.RegisterAccess) == "function" and not UCL_CORE.__ulx4AccessCategoryHook then
	UCL_CORE.__ulx4AccessCategoryHook = true
	local baseRegisterAccess = UCL_CORE.RegisterAccess
	UCL_CORE.RegisterAccess = function(...)
		local result = baseRegisterAccess(...)
		refreshAccessCategories()
		return result
	end
end

-- Legacy ULib.ucl helpers not exposed directly by ulx4.ucl
function ULib.ucl.getUserRegisteredID(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return nil end
	local records = ulx4.ucl.users or {}
	local steamID = ply.SteamID and ply:SteamID() or nil
	local address = ""
	if ply.IPAddress then
		local rawAddress = ply:IPAddress() or ""
		if ulx4.util and ulx4.util.splitPort then
			address = ulx4.util.splitPort(rawAddress)
		else
			address = rawAddress
		end
	end
	local uniqueID = ply.UniqueID and tostring(ply:UniqueID()) or ""
	if steamID and steamID ~= "" and records[steamID] ~= nil then return steamID end
	if address ~= "" and records[address] ~= nil then return steamID end
	if uniqueID ~= "" and records[uniqueID] ~= nil then return steamID end
	return nil
end

function ULib.ucl.getUserInfoFromID(id)
	if type(id) ~= "string" then return nil end
	local wanted = id:upper()
	local records = ulx4.ucl.users or {}
	local direct = records[wanted]
	if direct ~= nil then return direct end
	for storedID, record in pairs(records) do
		if tostring(storedID):upper() == wanted then return record end
	end
	return nil
end

function ULib.getUserRegisteredID(ply)
	return ULib.ucl.getUserRegisteredID(ply)
end

-------------------------------------------------------------------------------
-- Chat / console
-------------------------------------------------------------------------------

local function queueChatOutput(fn, ply, ...)
	if ulx4.util and ulx4.util.namedQueueFunctionCall then
		ulx4.util.namedQueueFunctionCall("ULibChats", fn, ply, ...)
	end
end

function ULib.tsay(ply, msg, wait)
	if wait then
		queueChatOutput(ULib.tsay, ply, msg, false)
		return
	end
	ulx4.chat.tsay(ply, msg)
end

function ULib.tsayError(ply, msg, wait)
	if wait then
		queueChatOutput(ULib.tsayError, ply, msg, false)
		return
	end
	ulx4.chat.error(ply, msg)
end

function ULib.tsayColor(ply, wait, ...)
	if wait then
		queueChatOutput(ULib.tsayColor, ply, false, ...)
		return
	end
	ulx4.chat.color(ply, ...)
end

function ULib.console(ply, msg)
	ulx4.chat.console(ply, msg)
end

function ULib.consoleCommand(ply, cmd)
	if CLIENT then
		RunConsoleCommand(cmd)
	elseif IsValid(ply) then
		ply:ConCommand(cmd)
	elseif game and game.ConsoleCommand then
		game.ConsoleCommand(cmd .. "\n")
	end
end

function ULib.csay(ply, msg, color, duration, fade)
	return ulx4.chat.csay(ply, msg, color, duration, fade)
end

function ULib.invisible(ply, bool, visibility)
	return ulx4.players.invisible(ply, bool, visibility)
end

function ULib.execFile(path, queueName, noMount)
	return ulx4.util.execFile(path)
end

function ULib.execString(f, queueName)
	local lines = string.Explode("\n", tostring(f or ""))
	local buffer = {}
	local bufferLines = 0

	local function flush()
		if bufferLines == 0 then return end
		local text = table.concat(buffer, "\n") .. "\n"
		buffer = {}
		bufferLines = 0
		if ulx4.util and ulx4.util.queueFunctionCall then
			ulx4.util.queueFunctionCall(ULib.consoleCommand, nil, text)
		else
			ULib.consoleCommand(nil, text)
		end
	end

	for i = 1, #lines do
		local line = string.Trim(lines[i])
		local lower = line:lower()
		if lower:sub(1, 5) == "exec " then
			local cfg = lower:match("^exec%s+([%w%.]+)%s*/?/?.*$")
			if cfg then
				if not cfg:find(".cfg", 1, true) then cfg = cfg .. ".cfg" end
				ULib.execFile("cfg/" .. cfg, queueName)
			end
		elseif line ~= "" then
			buffer[#buffer + 1] = line
			bufferLines = bufferLines + 1
			if bufferLines >= 10 then flush() end
		end
	end
	flush()
end

function ULib.clientRPC(plys, fn, ...)
	if not (SERVER and ulx4.rpc) then return nil end
	return ulx4.rpc.send(plys, fn, ...)
end

function ULib.replicatedWritableCvar(sv_cvar, cl_cvar, default_value, save, notify, access)
	return ulx4.cvars.replicated(sv_cvar, cl_cvar, default_value, save, notify, access)
end

-------------------------------------------------------------------------------
-- Bans
-------------------------------------------------------------------------------

ULib.bans = ulx4.bans.list
ULib.BanMessage = ulx4.bans.BanMessage

function ULib.getBanMessage(steamid, banData, templateMessage)
	return ulx4.bans.getMessage(steamid, banData, templateMessage or ULib.BanMessage)
end

function ULib.refreshBans()
	return ulx4.bans.refresh()
end

function ULib.getLegacyBans()
	if ulx4.bans.getLegacyBans then return ulx4.bans.getLegacyBans() end
	return {}
end

function ULib.addBan(steamid, time, reason, name, admin)
	return ulx4.bans.add(steamid, time, reason, name, admin)
end

function ULib.ban(ply, time, reason, admin)
	return ulx4.bans.ban(ply, time, reason, admin)
end

ULib.kickban = ULib.ban

function ULib.unban(steamid, admin)
	return ulx4.bans.unban(steamid, admin)
end

function ULib.kick(ply, reason, calling_ply, wasValid)
	return ulx4.bans.kick(ply, reason, calling_ply, wasValid)
end

-------------------------------------------------------------------------------
-- Utility / file helpers
-------------------------------------------------------------------------------

function ULib.checkArg(argnum, fnName, expected, data)
	return ulx4.util.checkArg(argnum, fnName, expected, data)
end

function ULib.explode(separator, str, limit)
	return ulx4.util.explode(separator, str, limit)
end

function ULib.splitPort(ipAndPort)
	return unpack(ULib.explode(":", tostring(ipAndPort or "")))
end

function ULib.splitArgs(str, startToken, endToken)
	return ulx4.util.splitArgs(str, startToken, endToken)
end

function ULib.findInTable(tbl, value)
	return ulx4.util.findInTable(tbl, value)
end

function ULib.toBool(value)
	return ulx4.util.toBool(value)
end

function ULib.stripComments(str, comment, blockcommentbeg, blockcommentend)
	return ulx4.util.stripComments(str, comment, blockcommentbeg, blockcommentend)
end

function ULib.unescapeBackslash(str)
	return ulx4.util.unescapeBackslash(str)
end

function ULib.findVar(varLocation, rootTable)
	return ulx4.util.findVar(varLocation, rootTable)
end

function ULib.setVar(varLocation, varValue, rootTable)
	return ulx4.util.setVar(varLocation, varValue, rootTable)
end

function ULib.removeCommentHeader(data, commentChar)
	local marker = commentChar or ";"
	local source = tostring(data or "") .. "\n"
	local rows = {}
	for chunk in source:gmatch("([^\n]*)\n") do
		rows[#rows + 1] = chunk:gsub("\r$", "")
	end
	local bodyStart = #rows + 1
	for index = 1, #rows do
		local candidate = string.Trim(rows[index])
		if candidate ~= "" and candidate:sub(1, 1) ~= marker then
			bodyStart = index
			break
		end
	end
	local body = {}
	for index = bodyStart, #rows do
		body[#body + 1] = rows[index]
	end
	return string.Trim(table.concat(body, "\n"))
end

function ULib.stripQuotes(str)
	return ulx4.util.stripQuotes(str)
end

function ULib.makePatternSafe(str)
	return ulx4.util.makePatternSafe(str)
end

function ULib.queueFunctionCall(fn, ...)
	return ulx4.util.queueFunctionCall(fn, ...)
end

function ULib.namedQueueFunctionCall(name, fn, ...)
	return ulx4.util.namedQueueFunctionCall(name, fn, ...)
end

function ULib.secondsToStringTime(seconds)
	return ulx4.util.secondsToStringTime(seconds)
end

function ULib.stringTimeToMinutes(str)
	return ulx4.util.stringTimeToMinutes(str)
end

function ULib.isValidSteamID(id)
	return ulx4.util.isValidSteamID(id)
end

function ULib.isValidIP(ip)
	return ulx4.util.isValidIP(ip)
end

function ULib.pluginVersionStr(plugin)
	local entry = ULib.plugins and ULib.plugins[plugin]
	if not entry then return ulx4.util.pluginVersionStr(plugin) end
	local versionText = tostring(entry.Version)
	if entry.WorkshopMounted then return "v" .. versionText .. "w" end
	if entry.IsRelease then return "v" .. versionText end
	local localBuild = entry.BuildNumLocal
	if not localBuild or entry.BuildHidden then
		return "v" .. versionText .. "d"
	end
	local rendered = localBuild
	if type(localBuild) == "number" and not (localBuild <= 1400000000 or localBuild >= 5000000000) then
		rendered = os.date("%x", localBuild)
	end
	return string.format("v%sd (%s)", versionText, tostring(rendered))
end

-------------------------------------------------------------------------------
-- Plugin registry helpers
-------------------------------------------------------------------------------

local function trimPluginPayload(value, level)
	level = level or 0
	if level > 8 then return nil end
	local valueType = type(value)
	if valueType == "string" or valueType == "number" or valueType == "boolean" then
		return value
	end
	if valueType ~= "table" then return nil end
	local cleaned = {}
	for field, child in pairs(value) do
		local fieldType = type(field)
		if fieldType == "string" or fieldType == "number" then
			local cloned = trimPluginPayload(child, level + 1)
			if cloned ~= nil then cleaned[field] = cloned end
		end
	end
	return cleaned
end

local function detectWorkshopMounted(plugin)
	if not plugin.WorkshopID or not engine or type(engine.GetAddons) ~= "function" then return end
	local ok, addonList = pcall(engine.GetAddons)
	if not ok or type(addonList) ~= "table" then return end
	local wanted = tostring(plugin.WorkshopID)
	for _, addonEntry in ipairs(addonList) do
		if addonEntry and addonEntry.mounted and type(addonEntry.file) == "string" then
			if addonEntry.file:find(wanted, 1, true) then
				plugin.WorkshopMounted = true
				return
			end
		end
	end
end

function ULib.registerPlugin(pluginData)
	if type(pluginData) ~= "table" or type(pluginData.Name) ~= "string" then return nil end
	local pluginKey = pluginData.Name
	local existing = ULib.plugins[pluginKey]
	local record
	if existing then
		table.Merge(existing, pluginData)
		record = existing
	else
		record = pluginData
		ULib.plugins[pluginKey] = record
	end
	detectWorkshopMounted(record)
	if SERVER then
		ULib.clientRPC(nil, "ULib.registerPlugin", trimPluginPayload(record))
	end
	return record
end

if SERVER then
	hook.Add("PlayerInitialSpawn", "ULX4_SendLegacyPlugins", function(ply)
		for _, pluginInfo in pairs(ULib.plugins) do
			ULib.clientRPC(ply, "ULib.registerPlugin", trimPluginPayload(pluginInfo))
		end
	end)
end

local function makePluginUpdateHandler(plugin)
	return function(response)
		local remoteBuild = tonumber(response)
		if not remoteBuild then return end
		plugin.BuildNumRemote = remoteBuild
		local notify = plugin.BuildNumRemoteReceivedCallback
		if notify then pcall(notify, plugin.BuildNumLocal, remoteBuild) end
	end
end

function ULib.updateCheck(name, url)
	local plugin = ULib.plugins[name]
	if not plugin or plugin.BuildNumRemote then return nil end
	if type(url) ~= "string" or url == "" then return nil end
	if not (http and http.Fetch) then return nil end
	http.Fetch(url, makePluginUpdateHandler(plugin))
	return true
end

function ULib.error(msg, level)
	return ulx4.util.error(msg, level)
end

function ULib.pcallError(fn, ...)
	return ulx4.util.pcallError(fn, ...)
end

local function resolveLegacyPath(path)
	local normalized = tostring(path or "")
	if normalized:sub(1, 5):lower() == "data/" then
		return normalized:sub(6), true
	end
	return normalized, false
end

function ULib.fileExists(path, noMount)
	local rawPath = tostring(path or "")
	local innerPath, isData = resolveLegacyPath(rawPath)
	if file.Exists(rawPath, "MOD") then return true end
	if isData and file.Exists(innerPath, "DATA") then return true end
	if noMount then return false end
	if file.Exists(rawPath, "GAME") then return true end
	if isData and file.Exists(innerPath, "MOD") then return true end
	return false
end

function ULib.fileRead(path, noMount)
	local rawPath = tostring(path or "")
	local innerPath, isData = resolveLegacyPath(rawPath)
	if not ULib.fileExists(rawPath, noMount) then return nil end
	if isData then
		if file.Exists(innerPath, "DATA") then
			local payload = file.Read(innerPath, "DATA")
			if payload ~= nil then return payload end
		end
		if file.Exists(rawPath, "MOD") then
			local payload = file.Read(rawPath, "MOD")
			if payload ~= nil then return payload end
		end
		if not noMount and file.Exists(rawPath, "GAME") then
			return file.Read(rawPath, "GAME")
		end
	else
		if not noMount and file.Exists(rawPath, "GAME") then
			local payload = file.Read(rawPath, "GAME")
			if payload ~= nil then return payload end
		end
		if file.Exists(rawPath, "MOD") then
			return file.Read(rawPath, "MOD")
		end
	end
	return nil
end

function ULib.fileWrite(path, content)
	local innerPath, isData = resolveLegacyPath(path)
	if not isData then return nil end
	return file.Write(innerPath, tostring(content or ""))
end

function ULib.fileAppend(path, content)
	local innerPath, isData = resolveLegacyPath(path)
	if not isData then return nil end
	local addition = tostring(content or "")
	if file.Append then
		file.Append(innerPath, addition)
		return true
	end
	local prior = file.Read(innerPath) or ""
	return file.Write(innerPath, prior .. addition)
end

function ULib.fileDelete(path)
	local innerPath, isData = resolveLegacyPath(path)
	if not isData then return nil end
	return file.Delete(innerPath)
end

function ULib.fileCreateDir(path)
	local innerPath, isData = resolveLegacyPath(path)
	if not isData then return nil end
	if file.CreateDir then return file.CreateDir(innerPath) end
end

function ULib.fileIsDir(path, noMount)
	if not file.IsDir then return false end
	return file.IsDir(path, noMount and "MOD" or "GAME")
end

local function insertDirEntry(files, entry, relDir)
	if relDir then
		files[#files + 1] = relDir .. "/" .. entry
	else
		files[#files + 1] = entry
	end
end

function ULib.filesInDir(dir, recurse, noMount, root)
	if not ULib.fileIsDir(dir) then return nil end
	if not (file and file.Find) then return nil end

	local files = {}
	local relDir
	if root then
		relDir = string.gsub(dir, root .. "[\\/]", "")
	end
	root = root or dir

	local resultFiles, resultFolders = file.Find(dir .. "/*", noMount and "MOD" or "GAME")
	resultFiles = resultFiles or {}
	resultFolders = resultFolders or {}

	for i = 1, #resultFiles do
		insertDirEntry(files, resultFiles[i], relDir)
	end
	for i = 1, #resultFolders do
		if recurse then
			local subFiles = ULib.filesInDir(dir .. "/" .. resultFolders[i], recurse, noMount, root)
			if subFiles then
				for j = 1, #subFiles do files[#files + 1] = subFiles[j] end
			end
		else
			insertDirEntry(files, resultFolders[i], relDir)
		end
	end
	return files
end

function ULib.isSandbox()
	local mode = GAMEMODE
	if mode and mode.IsSandboxDerived ~= nil then
		return mode.IsSandboxDerived == true
	end
	if not (game and game.GetMap) then return false end
	local folder = mode and mode.FolderName or nil
	if not folder and engine and engine.ActiveGamemode then
		folder = engine.ActiveGamemode()
	end
	if folder == "sandbox" then return true end
	if mode and type(mode.DerivedFrom) == "table" then
		for index = 1, #mode.DerivedFrom do
			if mode.DerivedFrom[index] == "sandbox" then return true end
		end
	end
	return false
end

function ULib.log(str)
	if not SERVER then return end
	print(string.format("[%s] %s", os.date("%H:%M:%S"), tostring(str)))
end

function ULib.parseKeyValues(str, convert)
	return ulx4.files.parseKeyValues(str, convert)
end

function ULib.makeKeyValues(tbl, indentation, completed)
	return ulx4.files.makeKeyValues(tbl, indentation, completed)
end

function ULib.getPlyByID(id)
	return ulx4.ucl.getPlyByID(id)
end

function ULib.getUniqueIDForPlayer(ply)
	return ulx4.ucl.getUniqueIDForPlayer(ply)
end

local function tracePlayerUnderCrosshair(ply)
	if not (util and util.GetPlayerTrace and util.TraceLine) then return nil end
	local traceResult = util.TraceLine(util.GetPlayerTrace(ply))
	if not traceResult then return nil end
	local hitEntity = traceResult.Entity
	if IsValid(hitEntity) and hitEntity:IsPlayer() then return hitEntity end
	return nil
end

local function angularOffsetFromAim(origin, viewAngles, targetPly)
	local targetOffset = targetPly:GetPos() - Vector(0, 0, 16) - origin
	local targetAngles = targetOffset:Angle()
	local pitchDelta = math.NormalizeAngle(targetAngles.pitch - viewAngles.pitch)
	local yawDelta = math.NormalizeAngle(targetAngles.yaw - viewAngles.yaw)
	return math.abs(pitchDelta) + math.abs(yawDelta)
end

function ULib.getPicker(ply, radius)
	if not IsValid(ply) then return nil end
	local maxAngle = tonumber(radius) or 30
	local ok, picked = pcall(function()
		local directHit = tracePlayerUnderCrosshair(ply)
		if directHit then return directHit end
		if not (ply.GetPos and ply.GetAimVector) then return nil end
		local origin = ply:GetPos()
		local viewAngles = ply:GetAimVector():Angle()
		local closestPlayer, closestOffset = nil, nil
		local candidates = player.GetAll()
		for index = 1, #candidates do
			local other = candidates[index]
			if other ~= ply and IsValid(other) and other:IsPlayer() then
				local offset = angularOffsetFromAim(origin, viewAngles, other)
				if closestOffset == nil or offset < closestOffset then
					closestPlayer, closestOffset = other, offset
				end
			end
		end
		if closestPlayer and closestOffset and closestOffset <= maxAngle then
			return closestPlayer
		end
		return nil
	end)
	if not ok then return nil end
	return picked
end

local function collectTeamMembers(teamSelector)
	if teamSelector == "" or not (team and team.GetPlayers) then return {} end
	local numericTeam = tonumber(teamSelector)
	if numericTeam then
		return team.GetPlayers(numericTeam) or {}
	end
	if not team.GetAllTeams then return {} end
	local teams = team.GetAllTeams() or {}
	for teamID, teamInfo in pairs(teams) do
		if teamInfo and teamInfo.Name == teamSelector then
			return team.GetPlayers(teamID) or {}
		end
	end
	return {}
end

local function collectCustomKeywordPlayers(piece, caller)
	if not (hook and hook.Run) then return {} end
	local result = hook.Run(ULib.HOOK_GETUSERS_CUSTOM_KEYWORD, piece, caller)
	if type(result) == "table" then return result end
	return {}
end

local function collectGroupMembers(players, prefix, groupName)
	local matched = {}
	if not UCL_CORE.Groups[groupName] then return matched end
	for index = 1, #players do
		local candidate = players[index]
		if IsValid(candidate) then
			local isMember
			if prefix == "#" then
				isMember = UCL_CORE.GetUserGroup(candidate) == groupName
			else
				isMember = UCL_CORE.CheckGroup(candidate, groupName)
			end
			if isMember then matched[#matched + 1] = candidate end
		end
	end
	return matched
end

local function resolveKeywordPlayers(piece, caller, players)
	local sigil = piece:sub(1, 1)
	if sigil == "$" then
		local target = ULib.getPlyByID(piece:sub(2))
		if target then return { target } end
		return {}
	elseif piece == "*" then
		local everyone = {}
		for index = 1, #players do everyone[index] = players[index] end
		return everyone
	elseif piece == "^" then
		if IsValid(caller) then return { caller } end
		return {}
	elseif sigil == "@" then
		if #piece == 1 then
			local aimed = ULib.getPicker(caller)
			if aimed then return { aimed } end
			return {}
		end
		return collectTeamMembers(piece:sub(2))
	elseif sigil == "#" or sigil == "%" then
		return collectGroupMembers(players, sigil, piece:sub(2))
	end
	return collectCustomKeywordPlayers(piece, caller)
end

local function appendMatchingNames(destination, players, pattern)
	local needle = pattern:lower()
	for index = 1, #players do
		local candidate = players[index]
		if IsValid(candidate) and candidate:IsPlayer() and candidate:Nick():lower():find(needle, 1, true) then
			destination[#destination + 1] = candidate
		end
	end
end

function ULib.getUsers(target, enable_keywords, ply)
	if type(target) ~= "string" or target == "" then
		return false, "Empty target string."
	end
	local players = player.GetAll()
	local lowerTarget = target:lower()
	for index = 1, #players do
		local candidate = players[index]
		if IsValid(candidate) and candidate:IsPlayer() and candidate:Nick():lower() == lowerTarget then
			return { candidate }
		end
	end
	local collected = {}
	for rawToken in string.gmatch(target, "[^,]+") do
		local token = tostring(rawToken):gsub("^%s+", ""):gsub("%s+$", "")
		if token ~= "" then
			local handled = false
			if enable_keywords then
				local negate = false
				if token:sub(1, 1) == "!" and #token > 1 then
					negate = true
					token = token:sub(2)
				end
				local hits = resolveKeywordPlayers(token, ply, players)
				if negate then
					handled = true
					local hitSet = {}
					for index = 1, #hits do hitSet[hits[index]] = true end
					for index = 1, #players do
						local candidate = players[index]
						if not hitSet[candidate] then collected[#collected + 1] = candidate end
					end
				elseif #hits > 0 then
					handled = true
					for index = 1, #hits do collected[#collected + 1] = hits[index] end
				end
			end
			if not handled then
				appendMatchingNames(collected, players, token)
			end
		end
	end
	local unique = {}
	local seen = {}
	for index = 1, #collected do
		local candidate = collected[index]
		if not seen[candidate] then
			seen[candidate] = true
			unique[#unique + 1] = candidate
		end
	end
	if #unique == 0 then return false, "No matching target could be resolved." end
	return unique
end

local function lookupKeywordUser(query, caller)
	if query == "^" and caller then
		if IsValid(caller) then return caller end
		return false, "A console caller cannot use ^ as a target."
	end
	if query == "@" and IsValid(caller) then
		local aimed = ULib.getPicker(caller)
		if aimed then return aimed end
		return false, "Crosshair picker did not find a player."
	end
	if query:sub(1, 1) == "$" then
		local target = ULib.getPlyByID(query:sub(2))
		if target then return target end
	end
	if hook and hook.Run then
		local custom = hook.Run(ULib.HOOK_GETUSER_CUSTOM_KEYWORD, query, caller)
		if IsValid(custom) then return custom end
	end
	return nil
end

function ULib.getUser(target, enable_keywords, ply)
	if type(target) ~= "string" or target == "" then
		return false, "Empty target string."
	end
	local players = player.GetAll()
	local query = target:lower()
	for index = 1, #players do
		local candidate = players[index]
		if IsValid(candidate) and candidate:IsPlayer() and candidate:Nick():lower() == query then
			return candidate
		end
	end
	if enable_keywords then
		local keywordResult, keywordError = lookupKeywordUser(query, ply)
		if keywordResult then return keywordResult end
		if keywordError then return false, keywordError end
	end
	local matches = {}
	for index = 1, #players do
		local candidate = players[index]
		if IsValid(candidate) and candidate:IsPlayer() and candidate:Nick():lower():find(query, 1, true) then
			matches[#matches + 1] = candidate
		end
	end
	if #matches == 0 then return false, "No matching target could be resolved." end
	if #matches == 1 then return matches[1] end
	local names = {}
	for index = 1, #matches do names[index] = matches[index]:Nick() end
	return false, "Several players match: " .. table.concat(names, ", ") .. ". Please enter a more specific name."
end

-------------------------------------------------------------------------------
-- Say commands
-------------------------------------------------------------------------------

ULib.sayCmds = ULib.sayCmds or {}

function ULib.addSayCommand(say_cmd, fn_call, access, hide_say, nospace)
	local key = tostring(say_cmd):lower()
	ULib.sayCmds[key] = { fn = fn_call, access = access, hide = hide_say, noSpace = nospace }
	return ulx4.commands.addSay(say_cmd, fn_call, access, hide_say, nospace)
end

function ULib.removeSayCommand(say_cmd)
	local key = tostring(say_cmd):lower()
	ULib.sayCmds[key] = nil
	ulx4.commands.sayAliases[key] = nil
end

-------------------------------------------------------------------------------
-- Commands (cmds)
-------------------------------------------------------------------------------

local ARG = ulx4.commands.args

ULib.cmds = {
	optional = ARG.optional,
	restrictToCompletes = ARG.restrictToCompletes,
	takeRestOfLine = ARG.takeRestOfLine,
	allowTimeString = ARG.allowTimeString,
	round = ARG.round,
	ignoreCanTarget = ARG.ignoreCanTarget,
	BaseArg = ARG.BaseArg,

	PlayerArg = ARG.PlayerArg,
	PlayersArg = ARG.PlayersArg,
	StringArg = ARG.StringArg,
	NumArg = ARG.NumArg,
	BoolArg = ARG.BoolArg,
	CallingPlayerArg = ARG.CallingPlayerArg,

	translatedCmds = ulx4.commands.translatedCmds,
	commands = ulx4.commands.translatedCmds,
	routedCmds = ulx4.commands.translatedCmds,
	TranslatedCommand = ARG and ulx4.commands or nil,
}

-- Legacy command-table helpers used by a few ULX3 addons / debug tools
function ULib.cmds.getCommandTableAndArgv(commandName, argv, valveErrorCorrection)
	local lookup = string.lower(tostring(commandName or ""))
	local arguments = type(argv) == "table" and argv or {}
	local command = ulx4.commands.translatedCmds[lookup]
	local consumed = 0
	while command == nil and consumed < #arguments do
		local extended = lookup .. " " .. string.lower(tostring(arguments[consumed + 1]))
		local candidate = ulx4.commands.translatedCmds[extended]
		if candidate == nil then break end
		lookup = extended
		command = candidate
		consumed = consumed + 1
	end
	local remainder = {}
	for index = consumed + 1, #arguments do remainder[#remainder + 1] = arguments[index] end
	return command, lookup, remainder
end

function ULib.cmds.execute(cmdTable, ply, commandName, argv)
	if type(cmdTable) ~= "table" then
		cmdTable = ulx4.commands.translatedCmds[string.lower(tostring(commandName or ""))]
	end
	if not cmdTable then return false end
	return ulx4.commands.execute(ply, commandName, cmdTable, argv or {})
end

function ULib.cmds.addCommand(cmd, fn, autocomplete, access_string, say_cmd, hide_say, no_space_in_say, unsafe)
	return ulx4.commands.addRaw(cmd, fn, {
		autocomplete = autocomplete,
		access = access_string,
		sayCmd = say_cmd,
		hideSay = hide_say,
		noSpace = no_space_in_say,
		unsafe = unsafe,
	})
end

function ULib.cmds.addCommandClient(cmd, fn, autocomplete, unsafe)
	if CLIENT and concommand then
		concommand.Add(cmd, function(ply, command, args)
			if fn then fn(ply, command, args) end
		end)
	end
end

function ULib.cmds.TranslateCommand(cmd, fn, say_cmd, hide_say, no_space, unsafe)
	return ulx4.commands.new("unknown", cmd, fn, say_cmd, hide_say, no_space, unsafe)
end

-------------------------------------------------------------------------------
-- Legacy ulx.* helpers used by ULX3-style addons at load / runtime
-------------------------------------------------------------------------------

ulx = ulx or {}
ulx.cmdsByCategory = ulx4.commands.byCategory
ulx.cvars = ulx.cvars or {}
ulx.HOOK_ULXDONELOADING = "ULXLoaded"

function ulx.getVersion()
	return ULib.pluginVersionStr("ULX")
end

function ulx.command(category, command, fn, say_cmd, hide_say, nospace, unsafe)
	return ulx4.commands.new(category, command, fn, say_cmd, hide_say, nospace, unsafe)
end

function ulx.soundComplete(ply, args)
	local typed = tostring(args or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local directory = typed:match("^(.*[/\\])") or ""
	local names = {}
	if file and file.Find then
		local ok, listed = pcall(file.Find, "sound/" .. directory .. "*", "GAME")
		if ok and type(listed) == "table" then names = listed end
	end
	local suggestions = {}
	for index = 1, #names do
		local candidate = directory .. names[index]
		if typed == "" or candidate:sub(1, #typed) == typed then
			suggestions[#suggestions + 1] = candidate
		end
	end
	return suggestions
end

function ulx.convar(command, value, help, access)
	access = access or ULib.ACCESS_ALL
	help = help or ""
	ulx4.ucl.registerAccess("ulx " .. command, access, help, "Cvar")
	local suffix = tostring(command):gsub(" ", "_")
	local convarName = "ulx_" .. suffix
	local handle = ulx4.cvars.replicated(convarName, convarName, tostring(value), true, false, access)
	ulx.cvars[string.lower(tostring(command))] = {
		help = help,
		cvar = suffix,
		original = command,
		obj = handle,
	}
	return handle
end

function ulx.addToHelpManually(category, cmd, helpStr, access_tag)
	if ulx4.cn and ulx4.cn.category then category = ulx4.cn.category(category) end
	local bucket = ulx.cmdsByCategory[category]
	if not bucket then
		bucket = {}
		ulx.cmdsByCategory[category] = bucket
	end
	bucket[#bucket + 1] = {
		access_tag = access_tag,
		cmd = cmd,
		helpStr = helpStr,
		manual = true,
	}
end

function ulx.logString(str)
	if SERVER and ulx4.log and ulx4.log.write then
		ulx4.log.write(tostring(str))
		return
	end
	if not SERVER then return end
	print(string.format("[%s] %s", os.date("%H:%M:%S"), tostring(str)))
end

local function renderLogTarget(value)
	if type(value) == "table" then
		local labels = {}
		for index = 1, #value do
			local member = value[index]
			if IsValid(member) then labels[#labels + 1] = member:Nick() end
		end
		return table.concat(labels, ", ")
	end
	if IsValid(value) then return value:Nick() end
	return tostring(value or "?")
end

local function renderLogTemplate(template, adminLabel, arguments)
	local cursor = 0
	local function substitute(lengthSpec, code)
		if code == "A" then return adminLabel end
		cursor = cursor + 1
		local current = arguments[cursor]
		if code == "T" or code == "p" then
			return renderLogTarget(current)
		elseif code == "q" then
			return '"' .. tostring(current or "") .. '"'
		elseif code == "i" then
			local numeric = tonumber(current)
			return tostring(numeric ~= nil and numeric or current or "")
		end
		local text = tostring(current or "")
		local limit = tonumber(lengthSpec)
		if limit then return text:sub(1, limit) end
		return text
	end
	return tostring(template or ""):gsub("#([%.%d]*)(%a)", substitute)
end

function ulx.fancyLogAdmin(calling_ply, formatStr, ...)
	local arguments = { ... }
	local formatKind = type(formatStr)
	if formatKind == "boolean" or formatKind == "table" then
		formatStr = arguments[1]
		table.remove(arguments, 1)
	end
	local adminLabel = IsValid(calling_ply) and calling_ply:Nick() or "Console"
	ulx.logString(renderLogTemplate(formatStr, adminLabel, arguments))
end

function ulx.fancyLog(calling_ply, formatStr, ...)
	return ulx.fancyLogAdmin(calling_ply, formatStr, ...)
end

function ulx.logUserAct(ply, target, str)
	ulx.logString(tostring(str))
end

function ulx.logServAct(str)
	ulx.logString(tostring(str))
end

function ulx.dumpTable(tbl, indent, seen)
	local level = indent or 0
	local visited = seen or {}
	if type(tbl) ~= "table" then return tostring(tbl) end
	if visited[tbl] then return "<recursive>" end
	visited[tbl] = true
	local pad = string.rep("  ", level)
	local rows = {}
	for key, value in pairs(tbl) do
		local label = tostring(key)
		if type(value) == "table" then
			rows[#rows + 1] = pad .. label .. ":\n" .. ulx.dumpTable(value, level + 1, visited)
		else
			rows[#rows + 1] = pad .. label .. " = " .. tostring(value)
		end
	end
	return table.concat(rows, "\n")
end

-------------------------------------------------------------------------------
-- Common ULX3 data tables / helpers used by external modules at load/runtime
-------------------------------------------------------------------------------

local sharedFields = {
	"common_kick_reasons",
	"votemaps",
	"maps",
	"motdSettings",
	"teams",
	"adverts",
	"gamemodes",
	"group_names",
	"group_names_no_user",
}
for i = 1, #sharedFields do
	local field = sharedFields[i]
	if ulx[field] == nil then ulx[field] = {} end
end

function ulx.addKickReason(reason)
	table.insert(ulx.common_kick_reasons, tostring(reason))
	table.sort(ulx.common_kick_reasons)
end

local function refreshGroupNames()
	local roster = {}
	for groupName in pairs(ulx4.ucl.groups or {}) do
		roster[#roster + 1] = tostring(groupName)
	end
	table.sort(roster)
	local allGroups = ulx.group_names
	local withoutUser = ulx.group_names_no_user
	for index = #allGroups, 1, -1 do allGroups[index] = nil end
	for index = #withoutUser, 1, -1 do withoutUser[index] = nil end
	for index = 1, #roster do
		local groupName = roster[index]
		allGroups[#allGroups + 1] = groupName
		if groupName ~= "user" then withoutUser[#withoutUser + 1] = groupName end
	end
end

function ulx.refreshGroupNames()
	refreshGroupNames()
end

refreshGroupNames()
if hook and hook.Add then
	hook.Add("UCLChanged", "LegacyULib_GroupNames", refreshGroupNames)
end

-- ULX3 exclusive state (used by teleport / freeze-like commands)
local exclusiveReasons = {}

function ulx.setExclusive(ply, reason)
	if not IsValid(ply) then return end
	if reason == nil or reason == false then
		exclusiveReasons[ply] = nil
	else
		exclusiveReasons[ply] = tostring(reason)
	end
end

function ulx.getExclusive(ply, calling_ply)
	if not IsValid(ply) then return false end
	local reason = exclusiveReasons[ply]
	if not reason then return false end
	if calling_ply ~= nil and ply == calling_ply then
		return "You are currently " .. reason .. "!"
	end
	local nick = ply.Nick and ply:Nick() or "Target"
	return nick .. " is currently " .. reason .. "!"
end

if hook and hook.Add then
	hook.Add("PlayerDisconnected", "LegacyULib_ExclusiveCleanup", function(ply)
		exclusiveReasons[ply] = nil
	end)
end

function ulx.uteamEnabled()
	if not (ULib and ULib.isSandbox) then return false end
	local sandbox = ULib.isSandbox()
	if not sandbox then return sandbox end
	return not (GAMEMODE and GAMEMODE.Name == "DarkRP")
end

-- ULib player noclip restriction compatibility (NoNoclip / DisallowNoclip)
if SERVER and FindMetaTable then
	local playerMeta = FindMetaTable("Player")
	if playerMeta and not playerMeta.DisallowNoclip then
		function playerMeta:DisallowNoclip(flag)
			self.NoNoclip = flag and true or false
		end
	end
	if hook and hook.Add then
		hook.Add("PlayerNoClip", "ULibNoclipCheck", function(ply)
			if IsValid(ply) and ply.NoNoclip then return false end
		end, HOOK_HIGH)
	end
end

if SERVER then
	local slapSounds = {
		"physics/body/body_medium_impact_hard1.wav",
		"physics/body/body_medium_impact_hard2.wav",
		"physics/body/body_medium_impact_hard3.wav",
		"physics/body/body_medium_impact_hard5.wav",
		"physics/body/body_medium_impact_hard6.wav",
		"physics/body/body_medium_impact_soft5.wav",
		"physics/body/body_medium_impact_soft6.wav",
		"physics/body/body_medium_impact_soft7.wav",
	}

	function ULib.slap(ent, damage, power, nosound)
		if not IsValid(ent) then return end
		if ent:GetMoveType() == MOVETYPE_OBSERVER then return end

		damage = damage or 0
		power = power or 500

		if ent:IsPlayer() then
			if not ent:Alive() then return end
			if ent.InVehicle and ent:InVehicle() then ent:ExitVehicle() end
			if ent:GetMoveType() == MOVETYPE_NOCLIP then ent:SetMoveType(MOVETYPE_WALK) end
		end

		if not nosound then
			ent:EmitSound(slapSounds[math.random(#slapSounds)])
		end

		local direction = Vector(math.random(20) - 10, math.random(20) - 10, math.random(20) - 5)
		if direction:LengthSqr() > 0 then direction:Normalize() end
		local accel = direction * power
		local moveType = ent:GetMoveType()
		if moveType == MOVETYPE_VPHYSICS and ent.GetPhysicsObject then
			local phys = ent:GetPhysicsObject()
			if IsValid(phys) then
				phys:ApplyForceCenter(accel * phys:GetMass())
			else
				ent:SetVelocity(accel)
			end
		else
			ent:SetVelocity(accel)
		end

		local punchPitch = math.Rand(-20, 20)
		local punchYaw = math.sqrt(math.max(0, 400 - punchPitch * punchPitch))
		if math.random(0, 1) == 1 then punchYaw = -punchYaw end
		if ent.ViewPunch then ent:ViewPunch(Angle(punchPitch, punchYaw, 0)) end

		local newHp = ent:Health() - damage
		if newHp <= 0 then
			if ent:IsPlayer() then
				ent:Kill()
			else
				ent:Fire("break", 1, 0)
			end
			return
		end
		ent:SetHealth(newHp)
	end

	function ULib.getSpawnInfo(ply)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		local info = {}
		ply.ULibSpawnInfo = info
		info.health = ply:Health()
		info.maxhealth = ply:GetMaxHealth()
		info.armor = ply:Armor()

		local active = ply:GetActiveWeapon()
		if IsValid(active) then info.curweapon = active:GetClass() end

		local weapons = ply:GetWeapons()
		local data = {}
		for i = 1, #weapons do
			local weapon = weapons[i]
			local class = weapon:GetClass()
			data[class] = {
				clip1 = weapon:Clip1(),
				clip2 = weapon:Clip2(),
				ammo1 = ply:GetAmmoCount(weapon:GetPrimaryAmmoType()),
				ammo2 = ply:GetAmmoCount(weapon:GetSecondaryAmmoType()),
			}
		end
		info.data = data
	end

	local function restoreSpawnWeapons(ply, info)
		if not IsValid(ply) then return end
		ply:StripAmmo()
		ply:StripWeapons()
		for class, data in pairs(info.data or {}) do
			if ply.BreachGive then
				ply:BreachGive(class)
			else
				ply:Give(class)
			end
			local weapon = ply:GetWeapon(class)
			if IsValid(weapon) then
				weapon:SetClip1(data.clip1 or 0)
				weapon:SetClip2(data.clip2 or 0)
				ply:SetAmmo(data.ammo1 or 0, weapon:GetPrimaryAmmoType())
				ply:SetAmmo(data.ammo2 or 0, weapon:GetSecondaryAmmoType())
			end
		end
		if info.curweapon then ply:SelectWeapon(info.curweapon) end
	end

	function ULib.spawn(ply, restore)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		ply:Spawn()
		if restore and ply.ULibSpawnInfo then
			local info = ply.ULibSpawnInfo
			ply:SetHealth(info.health or 100)
			ply:SetMaxHealth(info.maxhealth or 100)
			ply:SetArmor(info.armor or 0)
			timer.Simple(0.1, function() restoreSpawnWeapons(ply, info) end)
			ply.ULibSpawnInfo = nil
		end
	end
end

-------------------------------------------------------------------------------
-- Built-in plugin registrations (ULib / ULX)
-------------------------------------------------------------------------------

local builtinPluginSpecs = {
	{
		name = "ULib",
		version = string.format("%.2f", ULib.VERSION),
		release = ULib.RELEASE,
		workshopID = 557962238,
		buildFile = "ulib.build",
	},
	{
		name = "ULX",
		version = tostring(ulx.VERSION or (ulx4 and ulx4.version) or "4.0.0"),
		release = true,
		workshopID = 557962280,
		buildFile = "ulx.build",
	},
}

for i = 1, #builtinPluginSpecs do
	local spec = builtinPluginSpecs[i]
	local info = {
		Name = spec.name,
		Version = spec.version,
		IsRelease = spec.release,
		WorkshopID = spec.workshopID,
		BuildNumLocal = tonumber(ULib.fileRead(spec.buildFile)),
	}
	info.Author = "Team Ulysses"
	info.URL = "https://ulyssesmod.net"
	ULib.registerPlugin(info)
end

local function exportUlxCommandFunction(commandName, cmdObj)
	if type(commandName) ~= "string" then return end
	local lower = string.lower(commandName)
	if lower:sub(1, 4) ~= "ulx " then return end
	local shortName = string.gsub(lower:sub(5), "%s+", "_")
	if shortName == "" or ulx[shortName] ~= nil then return end
	local callback = cmdObj and (cmdObj.callback or cmdObj.fn)
	if type(callback) == "function" then
		ulx[shortName] = callback
	end
end

if ulx4 and ulx4.commands then
	local commands = ulx4.commands
	local wrapped = {}
	local function wrapRegistrar(methodName)
		if wrapped[methodName] then return end
		local base = commands[methodName]
		if type(base) ~= "function" then return end
		local wrapper = function(...)
			local result = base(...)
			if type(result) == "table" then
				exportUlxCommandFunction(result.cmd, result)
			end
			return result
		end
		wrapped[methodName] = true
		commands[methodName] = wrapper
	end
	wrapRegistrar("new")
	wrapRegistrar("addRaw")
	for name, cmdObj in pairs(commands.translatedCmds or {}) do
		exportUlxCommandFunction(name, cmdObj)
	end
end
