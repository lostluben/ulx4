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
local function ensureLegacyConVar(name, default)
	if not (GetConVar and CreateConVar) then return end
	if GetConVar(name) then return end
	CreateConVar(name, default, FCVAR_ARCHIVE or 0)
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

local function makeAliasMeta(aliases)
	return {
		__index = function(self, key)
			local real = aliases[key]
			if real then return rawget(self, real) end
		end,
		__newindex = function(self, key, value)
			local real = aliases[key]
			if real then rawset(self, real, value) else rawset(self, key, value) end
		end,
	}
end

local GROUP_MT = makeAliasMeta({
	allow = "Allows",
	inherit_from = "InheritFrom",
	can_target = "CanTarget",
	name = "Name",
})

local USER_MT = makeAliasMeta({
	allow = "Allows",
	deny = "Denies",
	group = "Group",
	name = "Name",
	id = "ID",
})

local function decorateGroup(group)
	if type(group) == "table" and getmetatable(group) == nil then
		setmetatable(group, GROUP_MT)
	end
	return group
end

local function decorateUser(user)
	if type(user) == "table" and getmetatable(user) == nil then
		setmetatable(user, USER_MT)
	end
	return user
end

for _, group in pairs(UCL_CORE.Groups) do decorateGroup(group) end
for _, user in pairs(UCL_CORE.Users) do decorateUser(user) end
for _, user in pairs(UCL_CORE.Authed) do decorateUser(user) end

if UCL_CORE.NewGroup then
	local origNewGroup = UCL_CORE.NewGroup
	UCL_CORE.NewGroup = function(...)
		return decorateGroup(origNewGroup(...))
	end
end
if UCL_CORE.NewUser then
	local origNewUser = UCL_CORE.NewUser
	UCL_CORE.NewUser = function(...)
		return decorateUser(origNewUser(...))
	end
end
if UCL_CORE.NewGuest then
	local origNewGuest = UCL_CORE.NewGuest
	UCL_CORE.NewGuest = function(...)
		return decorateUser(origNewGuest(...))
	end
end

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

-- Legacy ULib.ucl helpers not exposed directly by ulx4.ucl
function ULib.ucl.getUserRegisteredID(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return nil end
	local steamid = ply.SteamID and ply:SteamID() or nil
	local uid = ply.UniqueID and tostring(ply:UniqueID()) or nil
	local ip = ""
	if ply.IPAddress and ulx4.util and ulx4.util.splitPort then
		ip = ulx4.util.splitPort(ply:IPAddress() or "")
	end
	local checkIndexes = { steamid, ip, uid }
	for i = 1, #checkIndexes do
		local index = checkIndexes[i]
		if index and index ~= "" and ulx4.ucl.users[index] then
			return steamid
		end
	end
	return nil
end

function ULib.ucl.getUserInfoFromID(id)
	if type(id) ~= "string" then return nil end
	id = string.upper(id)
	if ulx4.ucl.users[id] then return ulx4.ucl.users[id] end
	for key, record in pairs(ulx4.ucl.users) do
		if string.upper(tostring(key)) == id then return record end
	end
	return nil
end

function ULib.getUserRegisteredID(ply)
	return ULib.ucl.getUserRegisteredID(ply)
end

-------------------------------------------------------------------------------
-- Chat / console
-------------------------------------------------------------------------------

function ULib.tsay(ply, msg, wait)
	if wait then
		ulx4.util.namedQueueFunctionCall("ULibChats", ULib.tsay, ply, msg, false)
		return
	end
	ulx4.chat.tsay(ply, msg)
end

function ULib.tsayError(ply, msg, wait)
	if wait then
		ulx4.util.namedQueueFunctionCall("ULibChats", ULib.tsayError, ply, msg, false)
		return
	end
	ulx4.chat.error(ply, msg)
end

function ULib.tsayColor(ply, wait, ...)
	if wait then
		ulx4.util.namedQueueFunctionCall("ULibChats", ULib.tsayColor, ply, false, ...)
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
	else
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

function ULib.clientRPC(plys, fn, ...)
	if SERVER and ulx4.rpc then
		return ulx4.rpc.send(plys, fn, ...)
	end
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
	commentChar = commentChar or ";"
	local lines = {}
	for line in (tostring(data or "") .. "\n"):gmatch("(.-)\r?\n") do
		lines[#lines + 1] = line
	end
	local headerEnd = 0
	for i = 1, #lines do
		local trimmed = string.Trim(lines[i])
		if trimmed == "" or trimmed:sub(1, 1) == commentChar then
			headerEnd = i
		else
			break
		end
	end
	return string.Trim(table.concat(lines, "\n", headerEnd + 1))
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
	local meta = ULib.plugins and ULib.plugins[plugin]
	if not meta then
		return ulx4.util.pluginVersionStr(plugin)
	end
	local version = tostring(meta.Version)
	if meta.WorkshopMounted then
		return "v" .. version .. "w"
	end
	if meta.IsRelease then
		return "v" .. version
	end
	local build = meta.BuildNumLocal
	if build and not meta.BuildHidden then
		if type(build) == "number" and build > 1400000000 and build < 5000000000 then
			build = os.date("%x", build)
		end
		return string.format("v%sd (%s)", version, tostring(build))
	end
	return "v" .. version .. "d"
end

-------------------------------------------------------------------------------
-- Plugin registry helpers
-------------------------------------------------------------------------------

local function prunePluginTable(value, depth)
	depth = depth or 0
	if depth > 8 then return nil end
	local kind = type(value)
	if kind == "string" or kind == "number" or kind == "boolean" then return value end
	if kind ~= "table" then return nil end
	local copy = {}
	for key, item in pairs(value) do
		if type(key) == "string" or type(key) == "number" then
			local cleaned = prunePluginTable(item, depth + 1)
			if cleaned ~= nil then copy[key] = cleaned end
		end
	end
	return copy
end

local function markWorkshopPresence(data)
	if not data.WorkshopID or not engine or not engine.GetAddons then return end
	local ok, installed = pcall(engine.GetAddons)
	if not ok or type(installed) ~= "table" then return end
	local folderKey = tostring(data.WorkshopID)
	for i = 1, #installed do
		local item = installed[i]
		if item and item.mounted and type(item.file) == "string" and item.file:find(folderKey, 1, true) then
			data.WorkshopMounted = true
			return
		end
	end
end

function ULib.registerPlugin(pluginData)
	if type(pluginData) ~= "table" or type(pluginData.Name) ~= "string" then return end

	local name = pluginData.Name
	local stored = ULib.plugins[name]
	if stored then
		table.Merge(stored, pluginData)
		pluginData = stored
	else
		ULib.plugins[name] = pluginData
	end

	markWorkshopPresence(pluginData)

	if SERVER then
		ULib.clientRPC(nil, "ULib.registerPlugin", prunePluginTable(pluginData))
	end
	return pluginData
end

if SERVER then
	hook.Add("PlayerInitialSpawn", "ULX4_SendLegacyPlugins", function(ply)
		for _, info in pairs(ULib.plugins) do
			ULib.clientRPC(ply, "ULib.registerPlugin", prunePluginTable(info))
		end
	end)
end

local function pluginUpdateReceiver(plugin)
	return function(body)
		local remoteBuild = tonumber(body)
		if not remoteBuild then return end
		plugin.BuildNumRemote = remoteBuild
		if plugin.BuildNumRemoteReceivedCallback then
			pcall(plugin.BuildNumRemoteReceivedCallback, plugin.BuildNumLocal, remoteBuild)
		end
	end
end

function ULib.updateCheck(name, url)
	local plugin = ULib.plugins[name]
	if not plugin or plugin.BuildNumRemote then return nil end
	if not (http and http.Fetch) then return nil end
	if type(url) ~= "string" or url == "" then return nil end
	http.Fetch(url, pluginUpdateReceiver(plugin))
	return true
end

function ULib.error(msg, level)
	return ulx4.util.error(msg, level)
end

function ULib.pcallError(fn, ...)
	return ulx4.util.pcallError(fn, ...)
end

local function legacyDataPath(path)
	path = tostring(path or "")
	if path:sub(1, 5):lower() == "data/" then
		return path:sub(6), true
	end
	return path, false
end

function ULib.fileExists(path, noMount)
	path = tostring(path or "")
	local noData, isData = legacyDataPath(path)
	if file.Exists(path, "MOD") then return true end
	if isData and file.Exists(noData, "DATA") then return true end
	if not noMount and file.Exists(path, "GAME") then return true end
	if not noMount and isData and file.Exists(noData, "MOD") then return true end
	return false
end

function ULib.fileRead(path, noMount)
	path = tostring(path or "")
	local noData, isData = legacyDataPath(path)
	if not ULib.fileExists(path, noMount) then return nil end
	if isData then
		if file.Exists(noData, "DATA") then
			local content = file.Read(noData, "DATA")
			if content ~= nil then return content end
		end
		if file.Exists(path, "MOD") then
			local content = file.Read(path, "MOD")
			if content ~= nil then return content end
		end
		if not noMount and file.Exists(path, "GAME") then return file.Read(path, "GAME") end
	else
		if not noMount and file.Exists(path, "GAME") then
			local content = file.Read(path, "GAME")
			if content ~= nil then return content end
		end
		if file.Exists(path, "MOD") then return file.Read(path, "MOD") end
	end
	return nil
end

function ULib.fileWrite(path, content)
	local noData, isData = legacyDataPath(path)
	if not isData then return nil end
	return file.Write(noData, tostring(content or ""))
end

function ULib.fileAppend(path, content)
	local noData, isData = legacyDataPath(path)
	if not isData then return nil end
	if file.Append then
		file.Append(noData, tostring(content or ""))
		return true
	end
	local existing = file.Read(noData) or ""
	return file.Write(noData, existing .. tostring(content or ""))
end

function ULib.fileDelete(path)
	local noData, isData = legacyDataPath(path)
	if not isData then return nil end
	return file.Delete(noData)
end

function ULib.fileCreateDir(path)
	local noData, isData = legacyDataPath(path)
	if not isData then return nil end
	if file.CreateDir then return file.CreateDir(noData) end
end

function ULib.fileIsDir(path, noMount)
	if file.IsDir then
		return file.IsDir(path, noMount and "MOD" or "GAME")
	end
	return false
end

function ULib.isSandbox()
	if GAMEMODE and GAMEMODE.IsSandboxDerived ~= nil then
		return GAMEMODE.IsSandboxDerived == true
	end
	if not game or not game.GetMap then return false end
	local gm = (GAMEMODE and GAMEMODE.FolderName) or (engine and engine.ActiveGamemode and engine.ActiveGamemode()) or ""
	if gm == "sandbox" then return true end
	if GAMEMODE and GAMEMODE.DerivedFrom then
		for _, name in ipairs(GAMEMODE.DerivedFrom) do
			if name == "sandbox" then return true end
		end
	end
	return false
end

function ULib.log(str)
	if SERVER then
		print("[" .. os.date("%H:%M:%S") .. "] " .. tostring(str))
	end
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

function ULib.getPicker(ply, radius)
	if not IsValid(ply) then return nil end
	radius = tonumber(radius) or 30
	local ok, picked = pcall(function()
		if util and util.GetPlayerTrace and util.TraceLine then
			local hit = util.TraceLine(util.GetPlayerTrace(ply))
			if hit and IsValid(hit.Entity) and hit.Entity:IsPlayer() then
				return hit.Entity
			end
		end
		if not (ply.GetPos and ply.GetAimVector) then return nil end
		local origin = ply:GetPos()
		local viewAngle = ply:GetAimVector():Angle()
		local candidate, bestDelta
		local everyone = player.GetAll()
		for i = 1, #everyone do
			local other = everyone[i]
			if other ~= ply and IsValid(other) and other:IsPlayer() then
				local aimVec = other:GetPos() - Vector(0, 0, 16) - origin
				local otherAngle = aimVec:Angle()
				local delta = math.abs(math.NormalizeAngle(otherAngle.pitch - viewAngle.pitch))
					+ math.abs(math.NormalizeAngle(otherAngle.yaw - viewAngle.yaw))
				if not bestDelta or delta < bestDelta then
					bestDelta = delta
					candidate = other
				end
			end
		end
		if candidate and bestDelta and bestDelta <= radius then return candidate end
		return nil
	end)
	if ok then return picked end
	return nil
end

local function keywordMatches(piece, ply, players)
	local found = {}
	local lead = piece:sub(1, 1)
	if lead == "$" then
		local p = ULib.getPlyByID(piece:sub(2))
		if p then found[#found + 1] = p end
	elseif piece == "*" then
		for i = 1, #players do found[#found + 1] = players[i] end
	elseif piece == "^" then
		if IsValid(ply) then found[1] = ply end
	elseif lead == "@" then
		if #piece == 1 then
			local target = ULib.getPicker(ply)
			if target then found[1] = target end
		elseif team and team.GetPlayers then
			local teamKey = piece:sub(2)
			local teamNumber = tonumber(teamKey)
			if teamNumber then
				local list = team.GetPlayers(teamNumber) or {}
				for i = 1, #list do found[#found + 1] = list[i] end
			elseif team.GetAllTeams then
				for id, info in pairs(team.GetAllTeams() or {}) do
					if info.Name == teamKey then
						local list = team.GetPlayers(id) or {}
						for i = 1, #list do found[#found + 1] = list[i] end
						break
					end
				end
			end
		end
	elseif lead == "#" or lead == "%" then
		local groupName = piece:sub(2)
		if UCL_CORE.Groups[groupName] then
			for i = 1, #players do
				local p = players[i]
				if IsValid(p) then
					local hit
					if lead == "#" then
						hit = UCL_CORE.GetUserGroup(p) == groupName
					else
						hit = UCL_CORE.CheckGroup(p, groupName)
					end
					if hit then found[#found + 1] = p end
				end
			end
		end
	else
		local additional = hook and hook.Run and hook.Run(ULib.HOOK_GETUSERS_CUSTOM_KEYWORD, piece, ply)
		if type(additional) == "table" then
			for i = 1, #additional do found[#found + 1] = additional[i] end
		end
	end
	return found
end

function ULib.getUsers(target, enable_keywords, ply)
	if type(target) ~= "string" or target == "" then return false, "Empty target string." end
	local players = player.GetAll()
	local whole = target:lower()
	for i = 1, #players do
		local p = players[i]
		if IsValid(p) and p:IsPlayer() and p:Nick():lower() == whole then
			return { p }
		end
	end

	local gathered = {}
	for rawPiece in string.gmatch(target, "[^,]+") do
		local piece = tostring(rawPiece):gsub("^%s+", ""):gsub("%s+$", "")
		if piece ~= "" then
			local resolved = false
			if enable_keywords then
				local inverted = false
				if piece:sub(1, 1) == "!" and #piece > 1 then
					inverted = true
					piece = piece:sub(2)
				end
				local hits = keywordMatches(piece, ply, players)
				if inverted then
					resolved = true
					local selected = {}
					for i = 1, #hits do selected[hits[i]] = true end
					for i = 1, #players do
						local p = players[i]
						if not selected[p] then gathered[#gathered + 1] = p end
					end
				elseif #hits > 0 then
					resolved = true
					for i = 1, #hits do gathered[#gathered + 1] = hits[i] end
				end
			end
			if not resolved then
				local needle = piece:lower()
				for i = 1, #players do
					local p = players[i]
					if IsValid(p) and p:IsPlayer() and p:Nick():lower():find(needle, 1, true) then
						gathered[#gathered + 1] = p
					end
				end
			end
		end
	end

	local output, present = {}, {}
	for i = 1, #gathered do
		local p = gathered[i]
		if not present[p] then
			present[p] = true
			output[#output + 1] = p
		end
	end
	if #output == 0 then return false, "No matching target could be resolved." end
	return output
end

function ULib.getUser(target, enable_keywords, ply)
	if type(target) ~= "string" or target == "" then return false, "Empty target string." end
	local players = player.GetAll()
	local query = target:lower()
	for i = 1, #players do
		local p = players[i]
		if IsValid(p) and p:IsPlayer() and p:Nick():lower() == query then
			return p
		end
	end

	if enable_keywords then
		if query == "^" and ply then
			if IsValid(ply) then return ply end
			return false, "A console caller cannot use ^ as a target."
		elseif query == "@" and IsValid(ply) then
			local picked = ULib.getPicker(ply)
			if not picked then return false, "Crosshair picker did not find a player." end
			return picked
		elseif query:sub(1, 1) == "$" then
			local p = ULib.getPlyByID(query:sub(2))
			if p then return p end
		end
		local custom = hook and hook.Run and hook.Run(ULib.HOOK_GETUSER_CUSTOM_KEYWORD, query, ply)
		if IsValid(custom) then return custom end
	end

	local hits = {}
	for i = 1, #players do
		local p = players[i]
		if IsValid(p) and p:IsPlayer() and p:Nick():lower():find(query, 1, true) then
			hits[#hits + 1] = p
		end
	end
	if #hits == 0 then return false, "No matching target could be resolved." end
	if #hits == 1 then return hits[1] end
	local labels = {}
	for i = 1, #hits do labels[i] = hits[i]:Nick() end
	return false, "Several players match: " .. table.concat(labels, ", ") .. ". Please enter a more specific name."
end

-------------------------------------------------------------------------------
-- Say commands
-------------------------------------------------------------------------------

ULib.sayCmds = ULib.sayCmds or {}

function ULib.addSayCommand(say_cmd, fn_call, access, hide_say, nospace)
	local alias = string.lower(tostring(say_cmd))
	ULib.sayCmds[alias] = { fn = fn_call, access = access, hide = hide_say, noSpace = nospace }
	return ulx4.commands.addSay(say_cmd, function(ply, match, argv, argsString)
		return fn_call(ply, match, argv, argsString)
	end, access, hide_say, nospace)
end

function ULib.removeSayCommand(say_cmd)
	local alias = string.lower(tostring(say_cmd))
	ULib.sayCmds[alias] = nil
	ulx4.commands.sayAliases[alias] = nil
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
	local name = string.lower(tostring(commandName or ""))
	argv = type(argv) == "table" and argv or {}
	local cmd = ulx4.commands.translatedCmds[name]
	local consumed = 0
	while not cmd and consumed < #argv do
		local nextName = name .. " " .. string.lower(tostring(argv[consumed + 1]))
		local nextCmd = ulx4.commands.translatedCmds[nextName]
		if not nextCmd then break end
		name = nextName
		cmd = nextCmd
		consumed = consumed + 1
	end
	local rest = {}
	for i = consumed + 1, #argv do rest[#rest + 1] = argv[i] end
	return cmd, name, rest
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
	local prefix = tostring(args or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local result = {}
	local folder = prefix:match("^(.*[/\\])") or ""
	local entries = {}
	if file and file.Find then
		local ok, listed = pcall(file.Find, "sound/" .. folder .. "*", "GAME")
		if ok and type(listed) == "table" then entries = listed end
	end
	for i = 1, #entries do
		local fullPath = folder .. entries[i]
		if prefix == "" or fullPath:sub(1, #prefix) == prefix then
			result[#result + 1] = fullPath
		end
	end
	return result
end

function ulx.convar(command, value, help, access)
	if not access then access = ULib.ACCESS_ALL end
	if not help then help = "" end
	ulx4.ucl.registerAccess("ulx " .. command, access, help, "Cvar")

	local cvarSuffix = tostring(command):gsub(" ", "_")
	local cvarName = "ulx_" .. cvarSuffix

	local handle = ulx4.cvars.replicated(cvarName, cvarName, tostring(value), true, false, access)

	ulx.cvars[string.lower(tostring(command))] = {
		help = help,
		cvar = cvarSuffix,
		original = command,
		obj = handle,
	}
	return handle
end

function ulx.addToHelpManually(category, cmd, helpStr, access_tag)
	if ulx4.cn and ulx4.cn.category then category = ulx4.cn.category(category) end
	ulx.cmdsByCategory[category] = ulx.cmdsByCategory[category] or {}
	table.insert(ulx.cmdsByCategory[category], {
		access_tag = access_tag,
		cmd = cmd,
		helpStr = helpStr,
		manual = true,
	})
end

function ulx.logString(str)
	if SERVER and ulx4.log and ulx4.log.write then
		ulx4.log.write(tostring(str))
		return
	end
	local line = "[" .. os.date("%H:%M:%S") .. "] " .. tostring(str)
	if SERVER then
		print(line)
	end
end

function ulx.fancyLogAdmin(calling_ply, formatStr, ...)
	local args = { ... }
	-- Legacy callers sometimes pass a leading boolean (logToAdmins / hide echo style)
	if type(formatStr) == "boolean" then
		formatStr = args[1]
		table.remove(args, 1)
	elseif type(formatStr) == "table" then
		formatStr = args[1]
		table.remove(args, 1)
	end
	local adminName = IsValid(calling_ply) and calling_ply:Nick() or "Console"

	local index = 0
	local msg = tostring(formatStr or ""):gsub("#([%.%d]*)(%a)", function(lenSpec, code)
		if code == "A" then return adminName end
		index = index + 1
		local value = args[index]
		if code == "T" or code == "p" then
			if type(value) == "table" then
				local names = {}
				for i = 1, #value do
					if IsValid(value[i]) then names[#names + 1] = value[i]:Nick() end
				end
				return table.concat(names, ", ")
			elseif IsValid(value) then
				return value:Nick()
			end
			return tostring(value or "?")
		elseif code == "q" then
			return '"' .. tostring(value or "") .. '"'
		elseif code == "i" then
			return tostring(tonumber(value) or value or "")
		end
		if lenSpec and tonumber(lenSpec) then
			return tostring(value or ""):sub(1, tonumber(lenSpec))
		end
		return tostring(value or "")
	end)

	ulx.logString(msg)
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
	indent = indent or 0
	seen = seen or {}
	if type(tbl) ~= "table" then return tostring(tbl) end
	if seen[tbl] then return "<recursive>" end
	seen[tbl] = true
	local out = {}
	for k, v in pairs(tbl) do
		local prefix = string.rep("  ", indent)
		if type(v) == "table" then
			out[#out + 1] = prefix .. tostring(k) .. ":\n" .. ulx.dumpTable(v, indent + 1, seen)
		else
			out[#out + 1] = prefix .. tostring(k) .. " = " .. tostring(v)
		end
	end
	return table.concat(out, "\n")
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
	local names = {}
	local groups = ulx4.ucl.groups or {}
	for name in pairs(groups) do
		names[#names + 1] = tostring(name)
	end
	table.sort(names)

	for i = #ulx.group_names, 1, -1 do ulx.group_names[i] = nil end
	for i = #ulx.group_names_no_user, 1, -1 do ulx.group_names_no_user[i] = nil end
	for i = 1, #names do
		ulx.group_names[#ulx.group_names + 1] = names[i]
		if names[i] ~= "user" then
			ulx.group_names_no_user[#ulx.group_names_no_user + 1] = names[i]
		end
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
local exclusiveState = {}

function ulx.setExclusive(ply, reason)
	if not IsValid(ply) then return end
	if reason == nil or reason == false then
		exclusiveState[ply] = nil
	else
		exclusiveState[ply] = tostring(reason)
	end
end

function ulx.getExclusive(ply, calling_ply)
	if not IsValid(ply) then return false end
	local reason = exclusiveState[ply]
	if not reason then return false end
	if calling_ply ~= nil and ply == calling_ply then
		return "You are currently " .. reason .. "!"
	end
	local nick = (ply.Nick and ply:Nick()) or "Target"
	return nick .. " is currently " .. reason .. "!"
end

if hook and hook.Add then
	hook.Add("PlayerDisconnected", "LegacyULib_ExclusiveCleanup", function(ply)
		exclusiveState[ply] = nil
	end)
end

function ulx.uteamEnabled()
	if ULib and ULib.isSandbox then
		return ULib.isSandbox() and not (GAMEMODE and GAMEMODE.Name == "DarkRP")
	end
	return false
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
