--[[
	CAMI integration for ULX4

	Independent bridge implementing the CAMI contract on top of the ULX4 UCL:
	- CAMI access queries are answered from UCL permission checks.
	- Groups/privileges announced through CAMI are mirrored into UCL.
	- UCL group and user changes are announced back to CAMI listeners.
]]

if not CAMI then
	include("ulx4/compat/cami_global.lua")
end
if not CAMI then return end

CAMI.ULX_TOKEN = "ULX"
local TOKEN = CAMI.ULX_TOKEN
local CORE_GROUPS = { user = true, admin = true, superadmin = true }

local function isCoreGroup(name)
	return CORE_GROUPS[name] == true
end

local function validInherit(candidate, selfName)
	if type(candidate) ~= "string" or candidate == selfName or not ULib.ucl.groups[candidate] then
		return ULib.ACCESS_ALL
	end
	return candidate
end

local function resolveUclGroup(candidate, selfName)
	if type(candidate) == "string" and candidate ~= selfName and ULib.ucl.groups[candidate] then
		return candidate
	end
	return ULib.ACCESS_ALL
end

-- Replies to CAMI permission checks from UCL.
local function answerPlayerQuery(actorPly, privilegeName, callback)
	if type(privilegeName) ~= "string" then
		if callback then callback(false, "ULX") end
		return true
	end
	local ok, allowed = pcall(ULib.ucl.query, actorPly, privilegeName:lower(), true)
	if not ok then
		-- Not authed yet: leave the answer to CAMI's default handler.
		return nil
	end
	if callback then callback(allowed and true or false) end
	return true
end

hook.Add("CAMI.PlayerHasAccess", "ULX4_CAMI_PlayerQuery", function(actorPly, privilegeName, callback)
	return answerPlayerQuery(actorPly, privilegeName, callback)
end)

hook.Add("CAMI.SteamIDHasAccess", "ULX4_CAMI_SteamIDQuery", function(steamId, privilegeName, callback)
	if type(steamId) ~= "string" or type(privilegeName) ~= "string" then return end
	steamId = steamId:upper()
	privilegeName = privilegeName:lower()
	if not ULib.isValidSteamID(steamId) then return end
	local onlinePly = ULib.getPlyByID(steamId)
	if onlinePly then
		return answerPlayerQuery(onlinePly, privilegeName, callback)
	end
	-- Offline users are not resolved here; CAMI's fallback handler answers false.
end)

-- Publish the current UCL group tree to CAMI.
local function publishGroupsToCami()
	if not CAMI or not ULib or not ULib.ucl then return end
	local registry = CAMI.GetUsergroups()
	if not registry then return end
	for groupName, info in pairs(ULib.ucl.groups or {}) do
		if type(groupName) == "string" and not isCoreGroup(groupName) then
			local parent = (type(info) == "table" and info.inherit_from) or ULib.ACCESS_ALL
			local known = registry[groupName]
			if not known or known.Inherits ~= parent then
				CAMI.RegisterUsergroup({ Name = groupName, Inherits = parent }, TOKEN)
			end
		end
	end
end

ulx4 = ulx4 or {}
ulx4.cami = ulx4.cami or {}
ulx4.cami.token = TOKEN
ulx4.cami.syncGroups = publishGroupsToCami

if CLIENT then
	hook.Add("UCLChanged", "ULX4_CAMI_ClientGroupSync", function()
		pcall(publishGroupsToCami)
	end)
	return
end

local mirroring = false

local function withMirrorGuard(fn)
	mirroring = true
	pcall(fn)
	mirroring = false
end

local function acceptCamiGroup(camiGroup, originToken)
	if type(camiGroup) ~= "table" or type(camiGroup.Name) ~= "string" then return end
	if originToken == TOKEN or isCoreGroup(camiGroup.Name) then return end
	if ULib.ucl.groups[camiGroup.Name] then return end

	local parent = camiGroup.Inherits
	if type(parent) ~= "string" or parent == camiGroup.Name or not ULib.ucl.groups[parent] then
		parent = ULib.ACCESS_ALL
	end
	withMirrorGuard(function()
		ULib.ucl.addGroup(camiGroup.Name, nil, parent, true)
	end)
end

hook.Add("CAMI.OnUsergroupRegistered", "ULX4_CAMI_GroupAdded", acceptCamiGroup)

hook.Add("CAMI.OnUsergroupUnregistered", "ULX4_CAMI_GroupRemoved", function(camiGroup, originToken)
	if type(camiGroup) ~= "table" or type(camiGroup.Name) ~= "string" then return end
	if originToken == TOKEN or isCoreGroup(camiGroup.Name) then return end
	if not ULib.ucl.groups[camiGroup.Name] then return end
	withMirrorGuard(function()
		ULib.ucl.removeGroup(camiGroup.Name, true)
	end)
end)

local function applyCamiUserGroup(steamId, newGroup, originToken)
	if originToken == TOKEN then return end
	if type(steamId) ~= "string" or steamId == "" then return end
	if type(newGroup) ~= "string" or newGroup == "" then
		newGroup = ULib.ACCESS_ALL
	end

	if newGroup == ULib.ACCESS_ALL then
		if ULib.ucl.users[steamId] or ULib.ucl.getUserInfoFromID(steamId) then
			withMirrorGuard(function()
				ULib.ucl.removeUser(steamId, true)
			end)
		end
		return
	end

	if not ULib.ucl.groups[newGroup] then
		local camiGroup = CAMI.GetUsergroup(newGroup)
		withMirrorGuard(function()
			ULib.ucl.addGroup(newGroup, nil, resolveUclGroup(camiGroup and camiGroup.Inherits, newGroup), true)
		end)
	end

	local existing = ULib.ucl.getUserGroup and ULib.ucl.getUserGroup(steamId) or nil
	if existing ~= newGroup then
		withMirrorGuard(function()
			ULib.ucl.addUser(steamId, nil, nil, newGroup, true)
		end)
	end
end

hook.Add("CAMI.SteamIDUsergroupChanged", "ULX4_CAMI_SteamGroupChanged", function(steamId, _, newGroup, originToken)
	applyCamiUserGroup(steamId, newGroup, originToken)
end)

hook.Add("CAMI.PlayerUsergroupChanged", "ULX4_CAMI_PlayerGroupChanged", function(ply, oldGroup, newGroup, originToken)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	if originToken == TOKEN then return end

	local id = ULib.ucl.getUserRegisteredID(ply)
	if not id or id == "" then id = ply:SteamID() end
	if not id or id == "" then return end
	applyCamiUserGroup(id, newGroup, originToken)
end)

local function acceptCamiPrivilege(camiPriv)
	if type(camiPriv) ~= "table" or type(camiPriv.Name) ~= "string" then return end
	local level = camiPriv.MinAccess
	if level ~= "user" and level ~= "admin" and level ~= "superadmin" then
		level = "admin"
	end
	pcall(ULib.ucl.registerAccess, camiPriv.Name:lower(), level, "CAMI bridge privilege", "CAMI")
end

hook.Add("CAMI.OnPrivilegeRegistered", "ULX4_CAMI_PrivilegeAdded", acceptCamiPrivilege)

-- Import everything that was registered before ULX4 loaded.
for _, priv in pairs(CAMI.GetPrivileges()) do
	acceptCamiPrivilege(priv)
end
for _, camiGroup in pairs(CAMI.GetUsergroups()) do
	acceptCamiGroup(camiGroup)
end

publishGroupsToCami()

-------------------------------------------------------------------------------
-- UCL -> CAMI notifications
-------------------------------------------------------------------------------

local function lookupOnline(steamId)
	if not (ULib.getPlyByID) then return nil end
	local ply = ULib.getPlyByID(steamId)
	if IsValid(ply) and ply:IsPlayer() then return ply end
	return nil
end

local function emitUserGroupChange(id, oldGroup, newGroup)
	if not CAMI or not id or id == "" then return end
	id = tostring(id)
	oldGroup = oldGroup or ULib.ACCESS_ALL
	newGroup = newGroup or ULib.ACCESS_ALL
	local online = lookupOnline(id)
	if online then
		CAMI.SignalUserGroupChanged(online, oldGroup, newGroup, TOKEN)
	else
		CAMI.SignalSteamIDUserGroupChanged(id, oldGroup, newGroup, TOKEN)
	end
end

function ulx4.cami.signalUserGroupChanged(target, oldGroup, newGroup)
	if mirroring then return end
	oldGroup = oldGroup or ULib.ACCESS_ALL
	newGroup = newGroup or ULib.ACCESS_ALL
	if oldGroup == newGroup then return end
	if IsValid(target) and target.IsPlayer and target:IsPlayer() then
		local id = ULib.ucl.getUserRegisteredID(target) or target:SteamID()
		emitUserGroupChange(id, oldGroup, newGroup)
	else
		emitUserGroupChange(target, oldGroup, newGroup)
	end
end

local function publishOneGroup(groupName, info)
	if type(groupName) ~= "string" or isCoreGroup(groupName) then return end
	local inherits = (type(info) == "table" and info.inherit_from) or ULib.ACCESS_ALL
	CAMI.RegisterUsergroup({ Name = groupName, Inherits = inherits }, TOKEN)
end

local function withdrawOneGroup(groupName)
	if type(groupName) ~= "string" or isCoreGroup(groupName) then return end
	if CAMI.GetUsergroup(groupName) then
		CAMI.UnregisterUsergroup(groupName, TOKEN)
	end
end

hook.Add(ULib.HOOK_GROUP_CREATED, "ULX4_CAMI_GroupCreated", function(groupName, info)
	if mirroring then return end
	publishOneGroup(groupName, info)
end)

hook.Add(ULib.HOOK_GROUP_REMOVED, "ULX4_CAMI_GroupRemovedNotify", function(groupName)
	if mirroring then return end
	withdrawOneGroup(groupName)
end)

hook.Add(ULib.HOOK_GROUP_RENAMED, "ULX4_CAMI_GroupRenamed", function(oldName, newName)
	if mirroring then return end
	withdrawOneGroup(oldName)
	publishOneGroup(newName, ULib.ucl.groups and ULib.ucl.groups[newName])
end)

hook.Add(ULib.HOOK_GROUP_INHERIT_CHANGE, "ULX4_CAMI_GroupInheritance", function(groupName, parent)
	if mirroring or isCoreGroup(groupName) then return end
	withdrawOneGroup(groupName)
	local liveGroup = ULib.ucl.groups and ULib.ucl.groups[groupName]
	publishOneGroup(groupName, {
		inherit_from = (liveGroup and liveGroup.inherit_from) or parent or ULib.ACCESS_ALL,
	})
end)

hook.Add(ULib.HOOK_USER_GROUP_CHANGE, "ULX4_CAMI_UserGroupChange", function(id, _, _, newGroup, oldGroup)
	if mirroring then return end
	emitUserGroupChange(id, oldGroup, newGroup)
end)

hook.Add(ULib.HOOK_USER_REMOVED, "ULX4_CAMI_UserRemoved", function(id, oldInfo)
	if mirroring then return end
	local oldGroup = ULib.ACCESS_ALL
	if type(oldInfo) == "table" then
		oldGroup = oldInfo.group or oldInfo.Group or ULib.ACCESS_ALL
	end
	emitUserGroupChange(id, oldGroup, ULib.ACCESS_ALL)
end)

-- Safety net for direct UCL edits that bypass ulx4.ucl.* hooks.
hook.Add("UCLChanged", "ULX4_CAMI_GroupSyncOnUCLChanged", function()
	pcall(publishGroupsToCami)
end)
