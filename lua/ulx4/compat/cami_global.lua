--[[
	CAMI core (Common Admin Mod Interface)

	Independent implementation of the shared CAMI contract used by third-party
	admin addons: usergroup / privilege registries plus callback-based access
	queries. Only the public CAMI names are kept for interoperability.
]]

local CAMI_VERSION = 20150902.1
if CAMI and CAMI.Version and CAMI.Version >= CAMI_VERSION then return end

CAMI = CAMI or {}
CAMI.Version = CAMI_VERSION

-- Internal registries. Consumers may already have populated them via the
-- CAMI.Get* hooks before this module loads.
local groups = (CAMI.GetUsergroups and CAMI.GetUsergroups()) or {
	user = { Name = "user", Inherits = "user" },
	admin = { Name = "admin", Inherits = "user" },
	superadmin = { Name = "superadmin", Inherits = "admin" },
}

local privs = (CAMI.GetPrivileges and CAMI.GetPrivileges()) or {}

local function fire(eventName, ...)
	if hook and hook.Call then
		hook.Call(eventName, nil, ...)
	end
end

function CAMI.RegisterUsergroup(definition, source)
	if type(definition) ~= "table" or type(definition.Name) ~= "string" then
		return definition
	end
	groups[definition.Name] = definition
	fire("CAMI.OnUsergroupRegistered", definition, source)
	return definition
end

function CAMI.UnregisterUsergroup(name, source)
	local old = groups[name]
	if not old then return false end
	groups[name] = nil
	fire("CAMI.OnUsergroupUnregistered", old, source)
	return true
end

function CAMI.GetUsergroups()
	return groups
end

function CAMI.GetUsergroup(name)
	return groups[name]
end

-- Returns true when `child` is `ancestor` or eventually inherits from it.
function CAMI.UsergroupInherits(child, ancestor)
	if child == ancestor then return true end
	local visited = {}
	local cursor = child
	while true do
		if visited[cursor] then break end
		visited[cursor] = true
		local entry = groups[cursor]
		if not entry or not entry.Inherits or entry.Inherits == cursor then break end
		cursor = entry.Inherits
		if cursor == ancestor then return true end
	end
	-- Unknown groups are assumed to fall back to the default "user" group.
	return ancestor == "user"
end

-- Walks the inheritance chain until a group with no registered parent is met.
function CAMI.InheritanceRoot(name)
	local visited = {}
	local cursor = name
	while groups[cursor] and not visited[cursor] do
		visited[cursor] = true
		local parent = groups[cursor].Inherits
		if not parent or parent == cursor or not groups[parent] then
			return cursor
		end
		cursor = parent
	end
	return cursor
end

function CAMI.RegisterPrivilege(definition)
	if type(definition) ~= "table" or type(definition.Name) ~= "string" then
		return definition
	end
	privs[definition.Name] = definition
	fire("CAMI.OnPrivilegeRegistered", definition)
	return definition
end

function CAMI.UnregisterPrivilege(name)
	local old = privs[name]
	if not old then return false end
	privs[name] = nil
	fire("CAMI.OnPrivilegeUnregistered", old)
	return true
end

function CAMI.GetPrivileges()
	return privs
end

function CAMI.GetPrivilege(name)
	return privs[name]
end

local function resolveFallback(actorPly, extra)
	local mode = extra and extra.Fallback
	if mode == "user" then
		return true
	elseif mode == "admin" then
		return actorPly:IsAdmin() and true or false
	elseif mode == "superadmin" then
		return actorPly:IsSuperAdmin() and true or false
	end
	-- Default fallback trusts GMod's admin flag.
	return actorPly:IsAdmin() and true or false
end

local function privilegeAllows(priv, actorPly)
	local need = priv.MinAccess
	if need == "user" then return true end
	if need == "admin" then return actorPly:IsAdmin() and true or false end
	if need == "superadmin" then return actorPly:IsSuperAdmin() and true or false end
	return false
end

local defaults = {}

defaults["CAMI.PlayerHasAccess"] = function(_, actorPly, privilegeName, callback, _, extra)
	if not IsValid(actorPly) then
		if callback then callback(true, "Fallback.") end
		return
	end
	local priv = privs[privilegeName]
	if not priv then
		if callback then callback(resolveFallback(actorPly, extra), "Fallback.") end
		return
	end
	if callback then
		callback(privilegeAllows(priv, actorPly), "Fallback.")
	end
end

defaults["CAMI.SteamIDHasAccess"] = function(_, _, _, callback)
	if callback then callback(false, "No stored information.") end
end

CAMI._defaultAccessHandler = defaults

function CAMI.PlayerHasAccess(actorPly, privilegeName, callback, targetPly, extra)
	if hook and hook.Call then
		hook.Call("CAMI.PlayerHasAccess", defaults, actorPly, privilegeName, callback, targetPly, extra)
	else
		defaults["CAMI.PlayerHasAccess"](nil, actorPly, privilegeName, callback, targetPly, extra)
	end
end

function CAMI.SteamIDHasAccess(steamId, privilegeName, callback, targetSteam, extra)
	if hook and hook.Call then
		hook.Call("CAMI.SteamIDHasAccess", defaults, steamId, privilegeName, callback, targetSteam, extra)
	else
		defaults["CAMI.SteamIDHasAccess"](nil, steamId, privilegeName, callback, targetSteam, extra)
	end
end

-- Collects online players allowed to use a privilege.
function CAMI.GetPlayersWithAccess(privilegeName, callback, targetPly, extra)
	local online = (player and player.GetAll and player.GetAll()) or {}
	local result = {}
	if #online == 0 then
		if callback then callback(result) end
		return
	end
	local remaining = #online
	for i = 1, #online do
		local ply = online[i]
		CAMI.PlayerHasAccess(ply, privilegeName, function(allowed)
			if allowed then result[#result + 1] = ply end
			remaining = remaining - 1
			if remaining == 0 and callback then callback(result) end
		end, targetPly, extra)
	end
end

function CAMI.SignalUserGroupChanged(ply, oldGroup, newGroup, source)
	fire("CAMI.PlayerUsergroupChanged", ply, oldGroup, newGroup, source)
end

function CAMI.SignalSteamIDUserGroupChanged(steamId, oldGroup, newGroup, source)
	fire("CAMI.SteamIDUsergroupChanged", steamId, oldGroup, newGroup, source)
end
