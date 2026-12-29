--[[
	User and group management commands (server side).

	Implements the ulx usermanagementhelp/adduser/adduserid/removeuser/removeuserid,
	userallow/userallowid/userdeny/userdenyid and addgroup/renamegroup/
	setgroupcantarget/removegroup/groupallow/groupdeny commands.

	Also provides the ulx.pg* rank helpers used by the MBreach gamemode.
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

if not Cmd or not ARG or not Chat or not Ucl then return end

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

local function addBool(cmd, invisible, optional)
	local spec = { type = ARG.BoolArg }
	if invisible then spec.invisible = true end
	if optional then spec[ARG.optional] = true end
	cmd:addParam(spec)
	return spec
end

local function validPly(ply)
	return IsValid(ply) and ply:IsPlayer()
end

local function logAction(calling_ply, formatStr, ...)
	if ulx.fancyLogAdmin then
		local ok = pcall(ulx.fancyLogAdmin, calling_ply, formatStr, ...)
		if ok then return end
	end
	if print then
		print("[ULX] " .. tostring(formatStr))
	end
end

local function isPrivileged(calling_ply)
	if not validPly(calling_ply) then return true end
	if UCL.IsOwner and UCL.IsOwner(calling_ply) then return true end
	return false
end

-------------------------------------------------------------------------------
-- Group name autocomplete lists
-------------------------------------------------------------------------------

local groupNames = {}
local groupNamesNoUser = {}

local function refreshGroupNames()
	for i = #groupNames, 1, -1 do groupNames[i] = nil end
	for i = #groupNamesNoUser, 1, -1 do groupNamesNoUser[i] = nil end
	local names = {}
	for name in pairs(UCL.Groups) do
		names[#names + 1] = tostring(name)
	end
	table.sort(names)
	for i = 1, #names do
		groupNames[#groupNames + 1] = names[i]
		if names[i] ~= UCL.ACCESS_ALL then
			groupNamesNoUser[#groupNamesNoUser + 1] = names[i]
		end
	end
	if ulx then
		ulx.group_names = ulx.group_names or {}
		ulx.group_names_no_user = ulx.group_names_no_user or {}
		for i = #ulx.group_names, 1, -1 do ulx.group_names[i] = nil end
		for i = #ulx.group_names_no_user, 1, -1 do ulx.group_names_no_user[i] = nil end
		for i = 1, #names do
			ulx.group_names[#ulx.group_names + 1] = names[i]
			if names[i] ~= UCL.ACCESS_ALL then
				ulx.group_names_no_user[#ulx.group_names_no_user + 1] = names[i]
			end
		end
	end
end

refreshGroupNames()
if hook and hook.Add then
	hook.Add("UCLChanged", "ULX4_CoreUserGroupNames", refreshGroupNames)
end

-------------------------------------------------------------------------------
-- MBreach / PGBreach hierarchy helpers (ulx.pg*)
-------------------------------------------------------------------------------

local RANK_TIERS = {
	{ "user", 0 },
	{ "premium", 10 },
	{ "主播", 20 },
	{ "newadmin", 30 },
	{ "admin", 40 },
	{ "Supporter", 50 },
	{ "adminn", 60 },
	{ "groupadmin", 70 },
	{ "headadmin", 80 },
	{ "superadmin", 90 },
	{ "Daxian", 100 },
	{ "developer", 110 },
}

local PG_GROUP_RANK = {}
for i = 1, #RANK_TIERS do
	PG_GROUP_RANK[RANK_TIERS[i][1]] = RANK_TIERS[i][2]
end

local function groupChainHas(group, target)
	local cursor, visited = group, {}
	while cursor and not visited[cursor] do
		if cursor == target then return true end
		visited[cursor] = true
		cursor = UCL.GroupInheritsFrom(cursor)
	end
	return false
end

local function groupInCanTarget(callerGroup, targetGroup)
	if not callerGroup or not targetGroup then return false end
	local ok, ct = pcall(UCL.GetGroupCanTarget, callerGroup)
	if not ok or not ct or ct == "" then return false end
	for _, piece in ipairs(Util.explode(",", ct)) do
		piece = string.Trim(piece)
		if piece:sub(1, 2) == "!%" then
			local negGroup = piece:sub(3)
			if UCL.Groups[negGroup] and groupChainHas(targetGroup, negGroup) then
				return true
			end
		end
	end
	return false
end

local function pgIsBypass(group)
	return group == "developer" or group == "superadmin"
end

function ulx.pgGroupRank(group)
	if not group or group == UCL.ACCESS_ALL then return 0 end
	if PG_GROUP_RANK[group] then return PG_GROUP_RANK[group] end
	local depth, cursor, visited = 0, group, {}
	while cursor and cursor ~= UCL.ACCESS_ALL and not visited[cursor] do
		visited[cursor] = true
		depth = depth + 1
		cursor = UCL.GroupInheritsFrom(cursor)
	end
	return depth
end

function ulx.pgCanTargetLocked(group)
	if UCL.CanTargetIsLocked then return UCL.CanTargetIsLocked(group) end
	return false
end

function ulx.pgIsBypass(group)
	return pgIsBypass(group)
end

function ulx.pgGroupChainHas(group, target)
	return groupChainHas(group, target)
end

function ulx.pgGroupInCanTarget(callerGroup, targetGroup)
	return groupInCanTarget(callerGroup, targetGroup)
end

function ulx.pgCanControlGroup(callerGroup, targetGroup)
	if not callerGroup or not targetGroup then return false end
	if pgIsBypass(callerGroup) then return true end
	if targetGroup == "developer" then return false end
	if ulx.pgCanTargetLocked(callerGroup) then
		return not groupInCanTarget(callerGroup, targetGroup)
	end
	return ulx.pgGroupRank(targetGroup) <= ulx.pgGroupRank(callerGroup)
end

function ulx.pgCanAddUserGroup(callerGroup, targetGroup)
	if not targetGroup or targetGroup == "" then return false end
	if not UCL.Groups[targetGroup] then return false end
	if targetGroup == "developer" then
		return not groupInCanTarget(callerGroup, "developer")
	end
	if pgIsBypass(callerGroup) then return true end
	return ulx.pgCanControlGroup(callerGroup, targetGroup)
end

function ulx.pgCanEditGroupAccess(calling_ply, group_name, access_string, is_grant)
	if not validPly(calling_ply) then return true end
	local callerGroup = UCL.GetUserGroup(calling_ply)
	if not callerGroup or not UCL.Groups[callerGroup] then return false, "权限组无效" end
	if not group_name or not UCL.Groups[group_name] then return false, "指定的权限组不存在" end
	if pgIsBypass(callerGroup) then return true end
	if not ulx.pgCanControlGroup(callerGroup, group_name) then
		return false, "该权限组高于自身级别或位于 can_target 限制内，无法编辑"
	end
	if group_name == callerGroup and is_grant and not pgIsBypass(callerGroup) then
		return false, "对自己所在的权限组只能撤销权限，不能添加"
	end
	local ok, allowed = pcall(UCL.Query, calling_ply, access_string)
	if not ok or not allowed then
		return false, "你尚未持有这项权限，无法对它进行授权或撤销"
	end
	return true
end

function ulx.pgCanTempAssign(calling_ply, target_group)
	if not validPly(calling_ply) then return true end
	local callerGroup = UCL.GetUserGroup(calling_ply)
	if not callerGroup or not UCL.Groups[callerGroup] then return false, "权限组无效" end
	if not target_group or not UCL.Groups[target_group] then return false, "指定的权限组不存在" end
	if not ulx.pgCanAddUserGroup(callerGroup, target_group) then
		return false, "不能分配高于自身级别、受保护或位于 can_target 限制内的权限组"
	end
	return true
end

function ulx.pgCanEditUserAccess(calling_ply, access_string)
	if not validPly(calling_ply) then return true end
	local callerGroup = UCL.GetUserGroup(calling_ply)
	if not callerGroup or not UCL.Groups[callerGroup] then return false, "权限组无效" end
	if pgIsBypass(callerGroup) then return true end
	local ok, allowed = pcall(UCL.Query, calling_ply, access_string)
	if not ok or not allowed then
		return false, "你尚未持有这项权限，无法对它进行授权或撤销"
	end
	return true
end

-------------------------------------------------------------------------------
-- Identifier helpers
-------------------------------------------------------------------------------

local function checkForValidId(calling_ply, id)
	if type(id) ~= "string" or id == "" then
		Chat.error(calling_ply, "ID 无效。")
		return false
	end
	if id == "BOT" or id == "NULL" then return true end
	if id:find("%.") then
		if not id:match("^%d+%.%d+%.%d+%.%d+(:%d+)?$") then
			Chat.error(calling_ply, "IP 地址无效。")
			return false
		end
	elseif id:find(":") then
		if not Util.isValidSteamID(id) then
			Chat.error(calling_ply, "SteamID 无效。")
			return false
		end
	elseif not tonumber(id) then
		Chat.error(calling_ply, "唯一 ID 无效")
		return false
	end
	return true
end

local function findUserKey(id)
	if type(id) ~= "string" then return nil end
	if UCL.Users[id] then return id end
	local upper = string.upper(id)
	if UCL.Users[upper] then return upper end
	for key in pairs(UCL.Users) do
		if string.upper(tostring(key)) == upper then return key end
	end
	return nil
end

local function registeredID(ply)
	if not validPly(ply) then return nil end
	local steamid = ply.SteamID and ply:SteamID() or nil
	local uid = ply.UniqueID and tostring(ply:UniqueID()) or nil
	local ip = ""
	if ply.IPAddress then
		ip = Util.splitPort(ply:IPAddress() or "")
	end
	local candidates = { steamid, steamid and string.upper(steamid), ip, uid }
	for i = 1, #candidates do
		local id = candidates[i]
		if id and id ~= "" and UCL.Users[id] then
			return steamid or id
		end
	end
	return steamid or uid
end

local function userGroupOfTarget(target_ply)
	local uid = target_ply:UniqueID()
	local info = UCL.Authed[uid]
	if info and info.Group and info.Group ~= "" then return info.Group end
	return UCL.GetUserGroup(target_ply)
end

local function userGroupOfID(id)
	local key = findUserKey(id)
	if key and UCL.Users[key] then
		return UCL.Users[key].Group or UCL.ACCESS_ALL
	end
	local info = UCL.Authed[id] or UCL.Authed[string.upper(tostring(id))]
	if info then return info.Group or UCL.ACCESS_ALL end
	return nil
end

local function canControlPlayer(calling_ply, target_ply)
	if isPrivileged(calling_ply) then return true end
	local callerGroup = UCL.GetUserGroup(calling_ply)
	local curGroup = userGroupOfTarget(target_ply)
	if not ulx.pgCanControlGroup(callerGroup, curGroup) then
		Chat.error(calling_ply, "你不能操作级别高于自身或受保护的玩家")
		return false
	end
	return true
end

-------------------------------------------------------------------------------
-- Help command
-------------------------------------------------------------------------------

do
	local helpText = [[
User management overview

Permissions are stored in the UCL tree. Each user belongs to one group;
groups may inherit permissions from a parent group. Target masks configured
with 'ulx setgroupcantarget' decide which ranks a group may act upon.

Commands:
  ulx adduser <player> <group>          assign a connected player to a group
  ulx adduserid <id> <group>            assign a stored ID to a group
  ulx removeuser <player>               clear a connected player's entry
  ulx removeuserid <id>                 clear an ID's entry
  ulx userallow <player> <access> [tag] grant one permission to a player
  ulx userallowid <id> <access> [tag]   same, using a stored ID
  ulx userdeny <player> <access> [neutral] deny one permission to a player
  ulx userdenyid <id> <access> [neutral] same, using a stored ID
  ulx addgroup <group> [parent]         create a group
  ulx renamegroup <old> <new>           rename a group
  ulx setgroupcantarget <group> [mask]  set or clear the target mask
  ulx removegroup <group>               delete a group
  ulx groupallow <group> <access> [tag] grant permission to a group
  ulx groupdeny <group> <access>        remove permission from a group
]]

	function ulx.showUserHelp(calling_ply)
		if validPly(calling_ply) then
			Chat.console(calling_ply, helpText)
		else
			print(helpText)
		end
	end

	local cmd = Cmd.new("User Management", "ulx usermanagementhelp", function(calling_ply)
		ulx.showUserHelp(calling_ply)
	end)
	cmd:help("Shows the user management help.")
	cmd:defaultAccess(API.access.ALL)
end

-------------------------------------------------------------------------------
-- Player group assignment
-------------------------------------------------------------------------------

do
	local cmd = Cmd.new("User Management", "ulx adduser", function(calling_ply, target_ply, group_name)
		group_name = tostring(group_name or "")
		if not UCL.Groups[group_name] then
			Chat.error(calling_ply, "权限组无效：" .. group_name)
			return
		end
		if not isPrivileged(calling_ply) then
			local callerGroup = UCL.GetUserGroup(calling_ply)
			if not ulx.pgCanAddUserGroup(callerGroup, group_name) then
				Chat.error(calling_ply, "你不能将玩家分配到高于自身级别、受保护或位于 can_target 限制内的权限组")
				return
			end
		end
		if not canControlPlayer(calling_ply, target_ply) then return end

		local uid = target_ply:UniqueID()
		local userInfo = UCL.Authed[uid]
		if not userInfo then
			if UCL.Probe then UCL.Probe(target_ply) end
			userInfo = UCL.Authed[uid] or UCL.NewGuest()
			UCL.Authed[uid] = userInfo
		end

		local id = registeredID(target_ply) or target_ply:SteamID()
		Ucl.addUser(id, userInfo.Allows, userInfo.Denies, group_name)
		logAction(calling_ply, "#A assigned #T to permission group #s", target_ply, group_name)
	end, nil, false, false, true)
	addPlayer(cmd, false, "player")
	addString(cmd, "group", false, nil, groupNamesNoUser)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Adds a connected player to a group.")
end

do
	local cmd = Cmd.new("User Management", "ulx adduserid", function(calling_ply, id, group_name)
		id = string.upper(string.Trim(tostring(id or "")))
		group_name = tostring(group_name or "")
		if not checkForValidId(calling_ply, id) then return end
		if not UCL.Groups[group_name] then
			Chat.error(calling_ply, "权限组无效：" .. group_name)
			return
		end
		if not isPrivileged(calling_ply) then
			local callerGroup = UCL.GetUserGroup(calling_ply)
			if not ulx.pgCanAddUserGroup(callerGroup, group_name) then
				Chat.error(calling_ply, "你不能将玩家分配到高于自身级别、受保护或位于 can_target 限制内的权限组")
				return
			end
			local curGroup = userGroupOfID(id) or UCL.ACCESS_ALL
			if not ulx.pgCanControlGroup(callerGroup, curGroup) then
				Chat.error(calling_ply, "你不能操作级别高于自身或受保护的玩家")
				return
			end
		end

		local key = findUserKey(id)
		local userInfo = (key and UCL.Users[key]) or UCL.Authed[id] or {}
		Ucl.addUser(id, userInfo.Allows or userInfo.allow, userInfo.Denies or userInfo.deny, group_name)

		local saved = UCL.Users[string.upper(id)]
		if saved and saved.Name then
			logAction(calling_ply, "#A assigned user #s to permission group #s", saved.Name, group_name)
		else
			logAction(calling_ply, "#A assigned ID #s to permission group #s", id, group_name)
		end
	end, nil, false, false, true)
	addString(cmd, "SteamID / IP / UniqueID", false)
	addString(cmd, "group", false, nil, groupNamesNoUser)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Adds a user ID to a group.")
end

do
	local cmd = Cmd.new("User Management", "ulx removeuser", function(calling_ply, target_ply)
		if not canControlPlayer(calling_ply, target_ply) then return end
		local candidates = {
			registeredID(target_ply),
			target_ply:SteamID(),
			target_ply:UniqueID(),
		}
		local key
		for i = 1, #candidates do
			key = findUserKey(candidates[i]) or key
			if key then break end
		end
		if not key then
			Chat.error(calling_ply, "权限列表中找不到这个玩家 ID")
			return
		end
		Ucl.removeUser(key)
		if target_ply.SetUserGroup then
			pcall(function() target_ply:SetUserGroup(UCL.ACCESS_ALL) end)
		end
		logAction(calling_ply, "#A stripped all permissions from #T", target_ply)
	end, nil, false, false, true)
	addPlayer(cmd, false, "player")
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Removes all access rights from a user.")
end

do
	local cmd = Cmd.new("User Management", "ulx removeuserid", function(calling_ply, id)
		id = string.upper(string.Trim(tostring(id or "")))
		if not checkForValidId(calling_ply, id) then return end
		local key = findUserKey(id)
		if not key and not UCL.Authed[id] then
			Chat.error(calling_ply, "权限列表中找不到该 ID：" .. id)
			return
		end
		local lookupKey = key or id
		local userInfo = UCL.Users[lookupKey] or UCL.Authed[id] or UCL.Authed[lookupKey]
		local targetGroup = userInfo and userInfo.Group or UCL.ACCESS_ALL
		if not isPrivileged(calling_ply) then
			local callerGroup = UCL.GetUserGroup(calling_ply)
			if not ulx.pgCanControlGroup(callerGroup, targetGroup) then
				Chat.error(calling_ply, "你不能移除级别高于自身或受保护玩家的权限")
				return
			end
		end
		local name = userInfo and userInfo.Name
		Ucl.removeUser(key or id)
		if name then
			logAction(calling_ply, "#A stripped all permissions from #s", name)
		else
			logAction(calling_ply, "#A stripped all permissions from #s", id)
		end
	end, nil, false, false, true)
	addString(cmd, "SteamID / IP / UniqueID", false)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Removes all access rights from a user ID.")
end

-------------------------------------------------------------------------------
-- User access allow / deny
-------------------------------------------------------------------------------

local function buildAccessTable(access_string, access_tag)
	if access_tag and access_tag ~= "" then
		return { [access_string] = access_tag }
	end
	return { access_string }
end

do
	local cmd = Cmd.new("User Management", "ulx userallow", function(calling_ply, target_ply, access_string, access_tag)
		if not access_string or access_string == "" then
			Chat.error(calling_ply, "未指定权限项。")
			return
		end
		local pgok, pgerr = ulx.pgCanEditUserAccess(calling_ply, access_string)
		if not pgok then
			Chat.error(calling_ply, pgerr or "你没有权限单独授予或撤销这项权限")
			return
		end
		if not canControlPlayer(calling_ply, target_ply) then return end
		local id = registeredID(target_ply) or target_ply:SteamID()
		local key = findUserKey(id)
		if key then id = key end
		local success = Ucl.userAllow(id, buildAccessTable(access_string, access_tag))
		if not success then
			Chat.error(calling_ply, string.format('玩家 "%s" 已拥有权限 "%s"', target_ply:Nick(), access_string))
		elseif not access_tag or access_tag == "" then
			logAction(calling_ply, "#A gave #T permission #q", access_string, target_ply)
		else
			logAction(calling_ply, "#A gave #T permission #q using tag #q", access_string, access_tag, target_ply)
		end
	end, nil, false, false, true)
	addPlayer(cmd, false, "player")
	addString(cmd, "command", false)
	addString(cmd, "access tag", true)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Grants an access to a user.")
end

do
	local cmd = Cmd.new("User Management", "ulx userallowid", function(calling_ply, id, access_string, access_tag)
		id = string.upper(string.Trim(tostring(id or "")))
		if not checkForValidId(calling_ply, id) then return end
		if not access_string or access_string == "" then
			Chat.error(calling_ply, "未指定权限项。")
			return
		end
		local key = findUserKey(id)
		if not key and not UCL.Authed[id] then
			Chat.error(calling_ply, "权限列表中找不到该 ID：" .. id)
			return
		end
		local userInfo = (key and UCL.Users[key]) or UCL.Authed[id] or {}
		local targetGroup = userInfo.Group or UCL.ACCESS_ALL
		if not isPrivileged(calling_ply) then
			local pgok, pgerr = ulx.pgCanEditGroupAccess(calling_ply, targetGroup, access_string, true)
			if not pgok then
				Chat.error(calling_ply, pgerr or "你没有权限修改该级别玩家的权限项")
				return
			end
			local ok2, err2 = ulx.pgCanEditUserAccess(calling_ply, access_string)
			if not ok2 then
				Chat.error(calling_ply, err2 or "你尚未持有这项权限，无法对它进行授权或撤销")
				return
			end
		end
		local success = Ucl.userAllow(key or id, buildAccessTable(access_string, access_tag))
		local name = userInfo.Name or id
		if not success then
			Chat.error(calling_ply, string.format('玩家 "%s" 已拥有权限 "%s"', name, access_string))
		elseif not access_tag or access_tag == "" then
			logAction(calling_ply, "#A gave #s permission #q", access_string, name)
		else
			logAction(calling_ply, "#A gave #s permission #q using tag #q", access_string, access_tag, name)
		end
	end, nil, false, false, true)
	addString(cmd, "SteamID / IP / UniqueID", false)
	addString(cmd, "command", false)
	addString(cmd, "access tag", true)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Grants an access to a user ID.")
end

local function applyUserDeny(calling_ply, lookupID, access_string, should_use_neutral)
	local success = Ucl.userAllow(lookupID, access_string, should_use_neutral and true or false, true)
	if should_use_neutral then
		-- userdeny with neutral flag also clears explicit allows
		local second = Ucl.userAllow(lookupID, access_string, true, false)
		success = success or second
	end
	return success
end

do
	local cmd = Cmd.new("User Management", "ulx userdeny", function(calling_ply, target_ply, access_string, should_use_neutral)
		if not access_string or access_string == "" then
			Chat.error(calling_ply, "未指定权限项。")
			return
		end
		local pgok, pgerr = ulx.pgCanEditUserAccess(calling_ply, access_string)
		if not pgok then
			Chat.error(calling_ply, pgerr or "你没有权限单独授予或撤销这项权限")
			return
		end
		if not canControlPlayer(calling_ply, target_ply) then return end
		local id = registeredID(target_ply) or target_ply:SteamID()
		local key = findUserKey(id)
		if key then id = key end
		local success = applyUserDeny(calling_ply, id, access_string, should_use_neutral)
		if should_use_neutral then
			if success then
				logAction(calling_ply, "#A cleared #T's explicit rule for #q", access_string, target_ply)
			else
				Chat.error(calling_ply, string.format('玩家 "%s" 的权限 "%s" 既未被允许也未被拒绝', target_ply:Nick(), access_string))
			end
		else
			if not success then
				Chat.error(calling_ply, string.format('玩家 "%s" 已被拒绝权限 "%s"', target_ply:Nick(), access_string))
			else
				logAction(calling_ply, "#A blocked #T from using #q", access_string, target_ply)
			end
		end
	end, nil, false, false, true)
	addPlayer(cmd, false, "player")
	addString(cmd, "command", false)
	addBool(cmd, false, true)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Denies an access to a user.")
end

do
	local cmd = Cmd.new("User Management", "ulx userdenyid", function(calling_ply, id, access_string, should_use_neutral)
		id = string.upper(string.Trim(tostring(id or "")))
		if not checkForValidId(calling_ply, id) then return end
		if not access_string or access_string == "" then
			Chat.error(calling_ply, "未指定权限项。")
			return
		end
		local key = findUserKey(id)
		if not key and not UCL.Authed[id] then
			Chat.error(calling_ply, "权限列表中找不到该 ID：" .. id)
			return
		end
		local userInfo = (key and UCL.Users[key]) or UCL.Authed[id] or {}
		local targetGroup = userInfo.Group or UCL.ACCESS_ALL
		if not isPrivileged(calling_ply) then
			local pgok, pgerr = ulx.pgCanEditGroupAccess(calling_ply, targetGroup, access_string, false)
			if not pgok then
				Chat.error(calling_ply, pgerr or "你没有权限修改该级别玩家的权限项")
				return
			end
			local ok2, err2 = ulx.pgCanEditUserAccess(calling_ply, access_string)
			if not ok2 then
				Chat.error(calling_ply, err2 or "你尚未持有这项权限，无法对它进行授权或撤销")
				return
			end
		end
		local success = applyUserDeny(calling_ply, key or id, access_string, should_use_neutral)
		local name = userInfo.Name or id
		if should_use_neutral then
			if success then
				logAction(calling_ply, "#A cleared #s's explicit rule for #q", access_string, name)
			else
				Chat.error(calling_ply, string.format('玩家 "%s" 的权限 "%s" 既未被允许也未被拒绝', name, access_string))
			end
		else
			if not success then
				Chat.error(calling_ply, string.format('玩家 "%s" 已被拒绝权限 "%s"', name, access_string))
			else
				logAction(calling_ply, "#A blocked #s from using #q", access_string, name)
			end
		end
	end, nil, false, false, true)
	addString(cmd, "SteamID / IP / UniqueID", false)
	addString(cmd, "command", false)
	addBool(cmd, false, true)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Denies an access to a user ID.")
end

-------------------------------------------------------------------------------
-- Group management
-------------------------------------------------------------------------------

do
	local cmd = Cmd.new("User Management", "ulx addgroup", function(calling_ply, group_name, inherit_from)
		group_name = tostring(group_name or "")
		inherit_from = tostring(inherit_from or "user")
		if inherit_from == "" then inherit_from = "user" end
		if UCL.Groups[group_name] ~= nil then
			Chat.error(calling_ply, "该权限组已经存在")
			return
		end
		if not UCL.Groups[inherit_from] then
			Chat.error(calling_ply, "指定的继承权限组不存在")
			return
		end
		if not isPrivileged(calling_ply) then
			local callerGroup = UCL.GetUserGroup(calling_ply)
			if (inherit_from == "developer" and not pgIsBypass(callerGroup))
				or not ulx.pgCanControlGroup(callerGroup, inherit_from) then
				Chat.error(calling_ply, "你不能创建继承自高于自身级别或位于 can_target 限制内权限组的新组")
				return
			end
		end
		Ucl.addGroup(group_name, nil, inherit_from)
		refreshGroupNames()
		logAction(calling_ply, "#A created group #s inheriting from #s", group_name, inherit_from)
	end, nil, false, false, true)
	addString(cmd, "group", false)
	addString(cmd, "inherits from", true, "user", groupNames)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Creates a new group.")
end

do
	local cmd = Cmd.new("User Management", "ulx renamegroup", function(calling_ply, current_group, new_group)
		current_group = tostring(current_group or "")
		new_group = tostring(new_group or "")
		if not UCL.Groups[current_group] then
			Chat.error(calling_ply, "该权限组不存在")
			return
		end
		if UCL.Groups[new_group] then
			Chat.error(calling_ply, "目标权限组名称已被占用")
			return
		end
		if not isPrivileged(calling_ply) then
			local callerGroup = UCL.GetUserGroup(calling_ply)
			if not ulx.pgCanControlGroup(callerGroup, current_group) then
				Chat.error(calling_ply, "该权限组高于自身级别或位于 can_target 限制内，无法重命名")
				return
			end
			if current_group == callerGroup and not pgIsBypass(callerGroup) then
				Chat.error(calling_ply, "无法重命名自己所在的权限组")
				return
			end
		end
		Ucl.renameGroup(current_group, new_group)
		refreshGroupNames()
		logAction(calling_ply, "#A changed group name #s to #s", current_group, new_group)
	end, nil, false, false, true)
	addString(cmd, "current group", false, nil, groupNamesNoUser)
	addString(cmd, "new group", false)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Renames a group.")
end

do
	local cmd = Cmd.new("User Management", "ulx setgroupcantarget", function(calling_ply, group, can_target)
		group = tostring(group or "")
		if not UCL.Groups[group] then
			Chat.error(calling_ply, "该权限组不存在")
			return
		end
		can_target = can_target and string.Trim(tostring(can_target)) or nil
		if can_target == "" then can_target = nil end

		if UCL.CanTargetIsLocked and UCL.CanTargetIsLocked(group) then
			local requested = (can_target and can_target ~= "" and can_target ~= "*") and can_target or "*"
			if requested ~= UCL.GetCanTargetLock(group) then
				if validPly(calling_ply) then
					Chat.error(calling_ply, "该权限组的 can_target 已受还原点保护，无法改动")
				end
				return
			end
			return
		end

		if not isPrivileged(calling_ply) then
			local callerGroup = UCL.GetUserGroup(calling_ply)
			if not ulx.pgCanControlGroup(callerGroup, group) then
				Chat.error(calling_ply, "你不能修改级别高于自身、受保护或位于 can_target 限制内的权限组")
				return
			end
			if group == callerGroup and not pgIsBypass(callerGroup) then
				Chat.error(calling_ply, "无法修改自己所在权限组的 can_target")
				return
			end
		end

		if can_target and can_target ~= "*" then
			Ucl.setGroupCanTarget(group, can_target)
			logAction(calling_ply, "#A restricted group #s targeting to #s", group, can_target)
		else
			Ucl.setGroupCanTarget(group, nil)
			logAction(calling_ply, "#A opened group #s targeting to everyone", group)
		end
	end, nil, false, false, true)
	addString(cmd, "group", false, nil, groupNames)
	addRest(cmd, "target string", true)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Limits which players a group can target.")
end

do
	local cmd = Cmd.new("User Management", "ulx removegroup", function(calling_ply, group_name)
		group_name = tostring(group_name or "")
		if not UCL.Groups[group_name] then
			Chat.error(calling_ply, "该权限组不存在")
			return
		end
		if group_name == UCL.ACCESS_ALL then
			Chat.error(calling_ply, "这个权限组不能删除")
			return
		end
		if not isPrivileged(calling_ply) then
			local callerGroup = UCL.GetUserGroup(calling_ply)
			if group_name == "developer" and not pgIsBypass(callerGroup) then
				Chat.error(calling_ply, "developer 是受保护的权限组，无法删除")
				return
			end
			if not ulx.pgCanControlGroup(callerGroup, group_name) then
				Chat.error(calling_ply, "该权限组高于自身级别或位于 can_target 限制内，无法删除")
				return
			end
			if group_name == callerGroup and not pgIsBypass(callerGroup) then
				Chat.error(calling_ply, "无法删除自己所在的权限组")
				return
			end
		end
		Ucl.removeGroup(group_name)
		refreshGroupNames()
		logAction(calling_ply, "#A deleted permission group #s", group_name)
	end, nil, false, false, true)
	addString(cmd, "group", false, nil, groupNamesNoUser)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Removes a group.")
end

do
	local cmd = Cmd.new("User Management", "ulx groupallow", function(calling_ply, group_name, access_string, access_tag)
		group_name = tostring(group_name or "")
		access_string = tostring(access_string or "")
		if not UCL.Groups[group_name] then
			Chat.error(calling_ply, "该权限组不存在")
			return
		end
		if access_string == "" then
			Chat.error(calling_ply, "未指定权限项。")
			return
		end
		local pgok, pgerr = ulx.pgCanEditGroupAccess(calling_ply, group_name, access_string, true)
		if not pgok then
			Chat.error(calling_ply, pgerr or "你没有权限修改该权限组的这项权限")
			return
		end
		local success = Ucl.groupAllow(group_name, buildAccessTable(access_string, access_tag))
		if not success then
			Chat.error(calling_ply, string.format('权限组 "%s" 已经拥有权限 "%s"', group_name, access_string))
		elseif not access_tag or access_tag == "" then
			logAction(calling_ply, "#A gave group #s permission #q", access_string, group_name)
		else
			logAction(calling_ply, "#A gave group #s permission #q using tag #q", access_string, access_tag, group_name)
		end
	end, nil, false, false, true)
	addString(cmd, "group", false, nil, groupNames)
	addString(cmd, "command", false)
	addString(cmd, "access tag", true)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Grants an access to a group.")
end

do
	local cmd = Cmd.new("User Management", "ulx groupdeny", function(calling_ply, group_name, access_string)
		group_name = tostring(group_name or "")
		access_string = tostring(access_string or "")
		if not UCL.Groups[group_name] then
			Chat.error(calling_ply, "该权限组不存在")
			return
		end
		if access_string == "" then
			Chat.error(calling_ply, "未指定权限项。")
			return
		end
		local pgok, pgerr = ulx.pgCanEditGroupAccess(calling_ply, group_name, access_string, false)
		if not pgok then
			Chat.error(calling_ply, pgerr or "你没有权限修改该权限组的这项权限")
			return
		end
		local success = Ucl.groupAllow(group_name, access_string, true)
		if success then
			logAction(calling_ply, "#A removed permission #q from group #s", access_string, group_name)
		else
			Chat.error(calling_ply, string.format('权限组 "%s" 尚未拥有权限 "%s"', group_name, access_string))
		end
	end, nil, false, false, true)
	addString(cmd, "group", false, nil, groupNames)
	addString(cmd, "command", false)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Revokes an access from a group.")
end
