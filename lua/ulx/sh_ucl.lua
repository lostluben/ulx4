--[[
	Permission model (UCL: users, groups, access strings).

	An access is a lowercase string attached to a group or user as either
	`true` or a tag string. Queries resolve in this order: nil access is
	allowed; an explicit user deny wins; then explicit user allow; then
	group allows walking the inheritance chain; otherwise denied.

	Structures:
	  Group         { Name, Allows = { [access] = true|tag }, InheritFrom, CanTarget }
	  User          { ID, Group, Allows, Denies, Name }
	  Authed        UniqueID -> live user record (or guest record)
	  AccessStrings access -> { Description, Category }

	Fresh installs start with user <- operator <- admin <- superadmin and no
	concrete permissions. Group mutation functions keep the runtime tables
	and persisted data/ulib files in sync.
]]

ulx = ulx or {}

local UCL = {}
ulx.UCL = UCL

UCL.ACCESS_ALL = "user"
UCL.ACCESS_OPERATOR = "operator"
UCL.ACCESS_ADMIN = "admin"
UCL.ACCESS_SUPERADMIN = "superadmin"

UCL.Groups = {}        -- group name -> group table
UCL.Users = {}         -- user identifier -> user table
UCL.Authed = {}        -- online player UniqueID -> user table (Users alias or guest)
UCL.AccessStrings = {} -- access string -> { Description, Category }

local function checkArg(fnName, argnum, expected, data)
	ulx.UtilX.CheckArg(fnName, argnum, expected, data)
end

-- Normalizes an "allows" table into the map form used by UCL:
--   array part {"ulx kick", ...}      -> { ["ulx kick"] = true, ... }
--   map part  { ["ulx kick"] = tag }  -> kept with lowercased keys (tags or true)
local function normalizeAccessTable(accesses)
	local out = {}
	if not accesses then return out end

	for _, value in ipairs(accesses) do
		if type(value) == "string" then
			out[string.lower(value)] = true
		end
	end

	for key, value in pairs(accesses) do
		if type(key) == "string" and (value == true or type(value) == "string") then
			out[string.lower(key)] = value
		end
	end

	return out
end

local function saveGroupsIfNeeded()
	if SERVER and UCL.SaveGroups and not UCL.SuppressSave then
		UCL.SaveGroups()
	end
end

local function saveUsersIfNeeded()
	if SERVER and UCL.SaveUsers and not UCL.SuppressSave then
		UCL.SaveUsers()
	end
end

function UCL.NormalizeAccess(access)
	checkArg("ulx.UCL.NormalizeAccess", 1, "string", access)
	return string.lower(access)
end

-------------------------------------------------------------------------------
-- Constructors
-------------------------------------------------------------------------------

function UCL.NewGroup(name, inheritFrom)
	checkArg("ulx.UCL.NewGroup", 1, "string", name)
	checkArg("ulx.UCL.NewGroup", 2, { "nil", "string" }, inheritFrom)

	local group = {
		Name = name,
		Allows = {},
		InheritFrom = inheritFrom,
	}

	if name == UCL.ACCESS_ALL then
		group.InheritFrom = nil
	elseif not group.InheritFrom or group.InheritFrom == "" then
		group.InheritFrom = UCL.ACCESS_ALL
	end

	return group
end

function UCL.NewUser(id, group, name)
	checkArg("ulx.UCL.NewUser", 1, "string", id)
	checkArg("ulx.UCL.NewUser", 2, { "nil", "string" }, group)
	checkArg("ulx.UCL.NewUser", 3, { "nil", "string" }, name)

	if not group or group == "" then
		group = UCL.ACCESS_ALL
	end

	return {
		ID = id,
		Group = group,
		Allows = {},
		Denies = {},
		Name = name,
	}
end

function UCL.NewGuest()
	return {
		Group = UCL.ACCESS_ALL,
		Allows = {},
		Denies = {},
		Guest = true,
	}
end

-------------------------------------------------------------------------------
-- Player / membership queries
-------------------------------------------------------------------------------

function UCL.GetUniqueID(ply)
	local uid = ply:UniqueID()
	return uid and tostring(uid) or ""
end

function UCL.GetUserGroup(ply)
	local uid = UCL.GetUniqueID(ply)
	local info = UCL.Authed[uid]
	if info and info.Group and info.Group ~= "" then
		return info.Group
	end
	return UCL.ACCESS_ALL
end

-- Local host ownership: listen server host / singleplayer host has full access
-- on both server and client (client relies on the synced owner flag or
-- game.SinglePlayer()).
function UCL.IsOwner(ply)
	if not IsValid(ply) then return false end

	if SERVER then
		if ply.IsListenServerHost then
			local ok, host = pcall(ply.IsListenServerHost, ply)
			if ok and host then return true end
		end
		return false
	end

	if CLIENT then
		local lp = LocalPlayer and LocalPlayer() or nil
		if IsValid(lp) and ply == lp then
			if game and game.SinglePlayer and game.SinglePlayer() then
				return true
			end
			local uid = UCL.GetUniqueID(ply)
			local info = UCL.Authed[uid] or UCL.Authed["1"]
			if info and info.Owner then return true end
		end
		if ply.IsListenServerHost then
			local ok, host = pcall(ply.IsListenServerHost, ply)
			if ok and host then return true end
		end
	end

	return false
end

function UCL.GroupInheritsFrom(group)
	if not UCL.Groups[group] then
		return false
	end
	if group == UCL.ACCESS_ALL then
		return nil
	end

	local inheritFrom = UCL.Groups[group].InheritFrom
	if not inheritFrom or inheritFrom == "" then
		return UCL.ACCESS_ALL
	end
	return inheritFrom
end

-- True when group inherits from ancestor (or is the same group).
function UCL.GroupInheritsGroup(group, ancestor)
	if type(group) ~= "string" or type(ancestor) ~= "string" then return false end
	if not UCL.Groups[group] or not UCL.Groups[ancestor] then return false end
	local current = group
	local seen = {}
	while current and not seen[current] do
		if current == ancestor then return true end
		seen[current] = true
		local g = UCL.Groups[current]
		if not g then break end
		current = g.InheritFrom
		if not current or current == "" then
			current = UCL.ACCESS_ALL
		end
	end
	return false
end

-- Evaluates a can_target / target pattern against a target group.
-- Supports comma or space separated tokens:
--   "*"          allow everyone
--   "%group"     allow only members of group (inheritance aware)
--   "!%group"    deny members of group (inheritance aware, AND-excluded)
-- Self is always allowed unless callingGroupName is excluded.
function UCL.PatternBlocksGroup(pattern, groupName, callingGroupName)
	if not pattern or pattern == "" or not groupName then return false end
	if callingGroupName and groupName == callingGroupName then return false end

	local hasPositive, allowedByPositive = false, false
	local denyAll, denyMatch = false, false

	for token in string.gmatch(tostring(pattern), "[^%s,]+") do
		if token ~= "" then
			local deny = token:sub(1, 1) == "!"
			local pat = deny and token:sub(2) or token
			if pat == "*" then
				if deny then
					denyAll = true
				else
					hasPositive = true
					allowedByPositive = true
				end
			else
				local grp = pat
				local isGroupPat = false
				if pat:sub(1, 1) == "%" or pat:sub(1, 1) == "#" then
					grp = pat:sub(2)
					isGroupPat = true
				elseif UCL.Groups[pat] then
					isGroupPat = true
				end
				if isGroupPat and grp and UCL.Groups[grp] then
					local match = UCL.GroupInheritsGroup(groupName, grp)
					if deny then
						if match then denyMatch = true end
					else
						hasPositive = true
						if match then allowedByPositive = true end
					end
				end
			end
		end
	end

	if denyAll or denyMatch then return true end
	if hasPositive and not allowedByPositive then return true end
	return false
end

-- Evaluates a ULib getUsers-style target pattern against a plain target
-- descriptor: { group, nick, ids = { ... }, team, teamName, isCaller }.
-- Supports *, ^, $id, @team, #group, %group, group names, nickname fragments
-- and "!" negation. Negated tokens are AND-excluded (e.g. "!%a,!%b").
function UCL.PatternBlocksInfo(pattern, info)
	if type(pattern) ~= "string" or pattern == "" or type(info) ~= "table" then return false end
	local targetGroup = info.group
	local targetNick = info.nick and string.lower(tostring(info.nick)) or ""
	local hasPositive, positiveMatched = false, false
	local denyMatch = false

	for token in string.gmatch(pattern, "[^%s,]+") do
		if token ~= "" then
			local deny = token:sub(1, 1) == "!"
			local pat = deny and token:sub(2) or token
			if pat ~= "" then
				local matched = false
				local lead = pat:sub(1, 1)
				if pat == "*" then
					matched = true
				elseif pat == "^" then
					matched = info.isCaller == true
				elseif lead == "$" then
					local needle = string.lower(pat:sub(2))
					if needle ~= "" and type(info.ids) == "table" then
						for i = 1, #info.ids do
							if string.lower(tostring(info.ids[i])) == needle then
								matched = true
								break
							end
						end
					end
				elseif lead == "@" then
					local key = pat:sub(2)
					if key ~= "" then
						local teamNum = tonumber(key)
						if teamNum and info.team == teamNum then
							matched = true
						elseif info.teamName and string.lower(tostring(info.teamName)) == string.lower(key) then
							matched = true
						end
					end
				elseif lead == "#" then
					local group = pat:sub(2)
					if group ~= "" and UCL.Groups[group] then
						matched = targetGroup == group
					end
				elseif lead == "%" then
					local group = pat:sub(2)
					if group ~= "" and UCL.Groups[group] and targetGroup then
						matched = UCL.GroupInheritsGroup(targetGroup, group)
					end
				elseif UCL.Groups[pat] then
					if targetGroup then matched = UCL.GroupInheritsGroup(targetGroup, pat) end
				elseif targetNick ~= "" then
					matched = targetNick:find(string.lower(pat), 1, true) ~= nil
				end
				if deny then
					if matched then denyMatch = true end
				else
					hasPositive = true
					if matched then positiveMatched = true end
				end
			end
		end
	end

	if denyMatch then return true end
	if hasPositive and not positiveMatched then return true end
	return false
end

local function buildTargetInfo(targetPly, callingPly)
	local info = {
		group = UCL.GetUserGroup(targetPly),
		ids = {},
		isCaller = IsValid(callingPly) and targetPly == callingPly or false,
	}
	if targetPly.Nick then
		local ok, nick = pcall(targetPly.Nick, targetPly)
		if ok and nick ~= nil then info.nick = tostring(nick) end
	end
	local seen = {}
	local function addID(value)
		if value == nil then return end
		local text = tostring(value)
		if text == "" or seen[text] then return end
		seen[text] = true
		info.ids[#info.ids + 1] = text
	end
	if targetPly.SteamID then pcall(function() addID(targetPly:SteamID()) end) end
	if targetPly.UniqueID then pcall(function() addID(targetPly:UniqueID()) end) end
	if targetPly.UserID then
		pcall(function()
			local uid = targetPly:UserID()
			addID(uid)
			if uid ~= nil then addID("BOT" .. tostring(uid)) end
		end)
	end
	if targetPly.Team then
		pcall(function() info.team = tonumber(targetPly:Team()) end)
	end
	if info.team and team and team.GetName then
		pcall(function() info.teamName = team.GetName(info.team) end)
	end
	return info
end

-- Returns true when the ULib-style target pattern excludes targetPly for callingPly.
function UCL.PatternBlocksPlayer(pattern, targetPly, callingPly)
	if type(pattern) ~= "string" or pattern == "" then return false end
	if not IsValid(targetPly) then return false end
	return UCL.PatternBlocksInfo(pattern, buildTargetInfo(targetPly, callingPly))
end

function UCL.PatternBlocksTarget(pattern, targetPly, callingPly)
	if not pattern or pattern == "" then return false end
	if not IsValid(targetPly) then return false end
	if IsValid(callingPly) and targetPly == callingPly then return false end
	local targetGroup = UCL.GetUserGroup(targetPly)
	return UCL.PatternBlocksGroup(pattern, targetGroup, nil)
end

-- Checks the caller's group can_target restriction against a player target.
function UCL.CanTarget(callingPly, targetPly)
	if not IsValid(callingPly) or not IsValid(targetPly) then return true end
	if targetPly == callingPly then return true end
	if UCL.IsOwner(callingPly) then return true end
	local pattern = UCL.GetGroupCanTarget(UCL.GetUserGroup(callingPly))
	if pattern then
		return not UCL.PatternBlocksTarget(pattern, targetPly, callingPly)
	end
	return true
end

-- Anti-escalation helpers: non-superadmins can only manage groups strictly
-- below their own group in the inheritance tree (and allowed by can_target).
function UCL.CanManageGroup(ply, groupName)
	if UCL.IsOwner(ply) or UCL.IsSuperAdmin(ply) then return true end
	if type(groupName) ~= "string" or not UCL.Groups[groupName] then return false end
	if not IsValid(ply) then return false end
	local callerGroup = UCL.GetUserGroup(ply)
	if not callerGroup or callerGroup == groupName then return false end
	if not UCL.GroupInheritsGroup(callerGroup, groupName) then return false end
	local pattern = UCL.GetGroupCanTarget(callerGroup)
	if pattern and UCL.PatternBlocksGroup(pattern, groupName, nil) then return false end
	return true
end

-- Can assign a user to groupName (group must be strictly below caller's own).
function UCL.CanGrantGroup(ply, groupName)
	if UCL.IsOwner(ply) or UCL.IsSuperAdmin(ply) then return true end
	if type(groupName) ~= "string" or not UCL.Groups[groupName] then return false end
	if not IsValid(ply) then return false end
	local callerGroup = UCL.GetUserGroup(ply)
	if not callerGroup or callerGroup == groupName then return false end
	if not UCL.GroupInheritsGroup(callerGroup, groupName) then return false end
	local pattern = UCL.GetGroupCanTarget(callerGroup)
	if pattern and UCL.PatternBlocksGroup(pattern, groupName, nil) then return false end
	return true
end

-- Default can_target masks for the built-in groups.
-- Existing groups missing a can_target are upgraded to these defaults once.
function UCL.ApplyDefaultCanTargets()
	local defaults = {
		[UCL.ACCESS_ALL] = "!%operator,!%admin,!%superadmin",
		[UCL.ACCESS_OPERATOR] = "!%admin",
		[UCL.ACCESS_ADMIN] = "!%superadmin",
	}
	for name, pattern in pairs(defaults) do
		local g = UCL.Groups[name]
		if g and (not g.CanTarget or g.CanTarget == "") then
			g.CanTarget = pattern
		end
	end
end

-- can_target.txt lock support (populated by server-side UCL.LoadCanTargetLocks)
UCL.CanTargetLocks = UCL.CanTargetLocks or {}

function UCL.CanTargetIsLocked(group)
	return type(group) == "string" and UCL.CanTargetLocks[group] ~= nil
end

function UCL.GetCanTargetLock(group)
	if type(group) ~= "string" then return nil end
	return UCL.CanTargetLocks[group]
end

function UCL.CheckGroup(ply, group)
	if not UCL.Groups[group] then
		return false
	end
	if UCL.IsOwner(ply) then
		return true
	end

	local current = UCL.GetUserGroup(ply)
	local seen = {}
	while current and not seen[current] do
		if current == group then
			return true
		end
		seen[current] = true
		current = UCL.GroupInheritsFrom(current)
	end

	return false
end

function UCL.IsAdmin(ply)
	if UCL.IsOwner(ply) then
		return true
	end
	if not UCL.Groups[UCL.ACCESS_ADMIN] then
		return false
	end
	return UCL.CheckGroup(ply, UCL.ACCESS_ADMIN)
end

function UCL.IsSuperAdmin(ply)
	if UCL.IsOwner(ply) then
		return true
	end
	if UCL.Groups["developer"] and UCL.CheckGroup(ply, "developer") then
		return true
	end
	if not UCL.Groups[UCL.ACCESS_SUPERADMIN] then
		return false
	end
	return UCL.CheckGroup(ply, UCL.ACCESS_SUPERADMIN)
end

function UCL.Query(ply, access, hide)
	if not ply or (IsValid and not IsValid(ply)) then
		return true -- Server console / invalid caller always has access (ULX3 behavior)
	end
	if SERVER and (not ply:IsValid() or (not hide and ply:IsListenServerHost())) then
		return true -- Server console / listen host always has access (ULX3 behavior)
	end
	if not hide and UCL.IsOwner(ply) then
		return true -- Singleplayer / listen host ownership
	end

	if access == nil then
		return true
	end
	access = string.lower(access)

	local uid = UCL.GetUniqueID(ply)
	local info = UCL.Authed[uid]
	if not info then
		error("[ULX] Unauthed player")
	end

	if info.Denies and rawget(info.Denies, access) then
		return false
	end

	if info.Allows then
		local value = rawget(info.Allows, access)
		if value then
			if value == true then return true end
			return true, value
		end
	end

	local group = UCL.GetUserGroup(ply)
	local seen = {}
	while group and not seen[group] do
		seen[group] = true
		local groupInfo = UCL.Groups[group]
		if not groupInfo then
			error("[ULX] Invalid group (" .. tostring(group) .. ") for player " .. tostring(ply:Nick()))
		end

		if groupInfo.Allows then
			local value = rawget(groupInfo.Allows, access)
			if value then
				if value == true then return true end
				return true, value
			end
		end

		group = UCL.GroupInheritsFrom(group)
	end

	return false
end

function UCL.RegisterAccess(access, groups, comment, category)
	checkArg("ulx.UCL.RegisterAccess", 1, "string", access)
	checkArg("ulx.UCL.RegisterAccess", 2, { "nil", "string", "table" }, groups)
	checkArg("ulx.UCL.RegisterAccess", 3, { "nil", "string" }, comment)
	checkArg("ulx.UCL.RegisterAccess", 4, { "nil", "string" }, category)

	access = UCL.NormalizeAccess(access)
	comment = comment or ""
	if groups == nil then groups = {} end
	if type(groups) == "string" then groups = { groups } end

	local definition = UCL.AccessStrings[access] or {}
	if comment ~= "" then
		definition.Description = comment
	end
	if category ~= nil then
		definition.Category = category
	end
	UCL.AccessStrings[access] = definition

	-- ULX3 registerAccess behavior: only grant the default groups when the access is
	-- not already allowed in any existing group.
	local presentAnywhere = false
	for _, groupInfo in pairs(UCL.Groups) do
		if groupInfo.Allows and groupInfo.Allows[access] ~= nil then
			presentAnywhere = true
			break
		end
	end

	local dirty = false
	if not presentAnywhere then
		for i = 1, #groups do
			local groupName = groups[i]
			local groupInfo = UCL.Groups[groupName]
			if not groupInfo then
				groupInfo = UCL.NewGroup(groupName)
				UCL.Groups[groupName] = groupInfo
				dirty = true
			end
			if groupInfo.Allows[access] == nil then
				groupInfo.Allows[access] = true
				dirty = true
			end
		end
	end

	if dirty then saveGroupsIfNeeded() end
	return definition
end

-------------------------------------------------------------------------------
-- Group queries
-------------------------------------------------------------------------------

function UCL.GetGroup(name)
	checkArg("ulx.UCL.GetGroup", 1, "string", name)
	return UCL.Groups[name]
end

function UCL.HasGroup(name)
	checkArg("ulx.UCL.HasGroup", 1, "string", name)
	return UCL.Groups[name] ~= nil
end

-- Builds a nested tree keyed by group name, rooted at "user":
--   tree["user"][childGroup][grandChildGroup]...
function UCL.GetInheritanceTree()
	local tree = { [UCL.ACCESS_ALL] = {} }
	local find = { [UCL.ACCESS_ALL] = tree[UCL.ACCESS_ALL] }

	for group in pairs(UCL.Groups) do
		if group ~= UCL.ACCESS_ALL then
			local inheritsFrom = UCL.GroupInheritsFrom(group)
			if not inheritsFrom then
				inheritsFrom = UCL.ACCESS_ALL
			end

			find[inheritsFrom] = find[inheritsFrom] or {}
			find[group] = find[group] or {}
			find[inheritsFrom][group] = find[group]
		end
	end

	return tree
end

function UCL.GetGroupCanTarget(group)
	checkArg("ulx.UCL.GetGroupCanTarget", 1, "string", group)
	if not UCL.Groups[group] then
		error("unknown group: " .. tostring(group), 2)
	end
	return UCL.Groups[group].CanTarget
end

-------------------------------------------------------------------------------
-- Group management (mirrors ULib.ucl semantics)
-------------------------------------------------------------------------------

-- addGroup(name, allows, inherit_from) in ULX3.
function UCL.AddGroup(name, allows, inheritFrom)
	checkArg("ulx.UCL.AddGroup", 1, "string", name)
	checkArg("ulx.UCL.AddGroup", 2, { "nil", "table" }, allows)
	checkArg("ulx.UCL.AddGroup", 3, { "nil", "string" }, inheritFrom)

	if UCL.Groups[name] then
		error("group already exists: " .. name, 2)
	end
	local parent = inheritFrom or UCL.ACCESS_ALL
	if parent == name then
		error("a group cannot inherit from itself", 2)
	end
	if not UCL.Groups[parent] then
		error("parent group does not exist: " .. tostring(parent), 2)
	end

	local created = UCL.NewGroup(name, parent)
	created.Allows = normalizeAccessTable(allows or {})
	local locked = UCL.GetCanTargetLock(name)
	if locked ~= nil then created.CanTarget = locked end
	UCL.Groups[name] = created
	saveGroupsIfNeeded()
	return created
end

-- groupAllow(name, access, revoke) in ULX3:
--   access may be a string, an array of strings, or a map { [access] = tag }
--   revoke == true removes the accesses instead of granting them
-- Returns true if anything changed.
function UCL.GroupAllow(name, access, revoke)
	checkArg("ulx.UCL.GroupAllow", 1, "string", name)
	checkArg("ulx.UCL.GroupAllow", 2, { "string", "table" }, access)
	checkArg("ulx.UCL.GroupAllow", 3, { "nil", "boolean" }, revoke)

	local target = UCL.Groups[name]
	if not target then
		error("unknown group for permission update: " .. tostring(name), 2)
	end
	if type(access) == "string" then access = { access } end

	local allowMap = target.Allows
	local mutated = false
	for key, value in pairs(access) do
		local accessName, tag
		if type(key) == "string" and (value == true or type(value) == "string") then
			accessName = string.lower(key)
			tag = value
		elseif type(key) ~= "string" and type(value) == "string" then
			accessName = string.lower(value)
		end

		if accessName then
			if revoke then
				if allowMap[accessName] ~= nil then
					allowMap[accessName] = nil
					mutated = true
				end
			else
				local assigned = tag == nil and true or tag
				if allowMap[accessName] ~= assigned then
					allowMap[accessName] = assigned
					mutated = true
				end
			end
		end
	end

	if mutated then saveGroupsIfNeeded() end
	return mutated
end

-- setGroupInheritance(group, inherit_from) in ULX3 (with cycle detection).
-- Returns true if the inheritance changed.
function UCL.SetGroupInheritance(group, inheritFrom)
	checkArg("ulx.UCL.SetGroupInheritance", 1, "string", group)
	checkArg("ulx.UCL.SetGroupInheritance", 2, { "nil", "string" }, inheritFrom)

	local parent = inheritFrom or UCL.ACCESS_ALL
	local target = UCL.Groups[group]
	if group == UCL.ACCESS_ALL then
		error("the root group's inheritance is fixed", 2)
	end
	if not target then
		error("unknown group: " .. tostring(group), 2)
	end
	if not UCL.Groups[parent] then
		error("unknown parent group: " .. tostring(parent), 2)
	end

	local previous = target.InheritFrom
	if previous == parent then return false end

	-- Walk the chain under the proposed link to reject cycles before committing.
	target.InheritFrom = parent
	local walker, visited = group, {}
	local cycle = false
	while walker do
		if visited[walker] then break end
		visited[walker] = true
		local info = UCL.Groups[walker]
		if not info or not info.InheritFrom then break end
		walker = info.InheritFrom
		if walker == group then
			cycle = true
			break
		end
	end
	if cycle then
		target.InheritFrom = previous
		error("inheritance change from " .. group .. " to " .. parent .. " creates a cycle", 2)
	end
	target.InheritFrom = previous

	target.InheritFrom = parent
	saveGroupsIfNeeded()
	return true
end

-- setGroupCanTarget(group, can_target) in ULX3 (nil/"" clears the restriction).
function UCL.SetGroupCanTarget(group, canTarget)
	checkArg("ulx.UCL.SetGroupCanTarget", 1, "string", group)
	checkArg("ulx.UCL.SetGroupCanTarget", 2, { "nil", "string" }, canTarget)
	if not UCL.Groups[group] then
		error("unknown group: " .. tostring(group), 2)
	end

	-- data/ulib/can_target.txt lock overrides and protects the group's can_target
	local locked = UCL.GetCanTargetLock(group)
	if locked ~= nil then
		local matches = (canTarget == locked) or (locked == "*" and (canTarget == nil or canTarget == "" or canTarget == "*"))
		if not matches then
			Msg("[ULX4] group " .. tostring(group) .. " targeting is locked to " .. tostring(locked) .. "\n")
			if UCL.Groups[group].CanTarget ~= locked then
				UCL.Groups[group].CanTarget = locked
			end
			return false
		end
		canTarget = locked
	end

	if UCL.Groups[group].CanTarget == canTarget then
		return false
	end
	UCL.Groups[group].CanTarget = canTarget
	saveGroupsIfNeeded()
	return true
end

-- renameGroup(orig, new) in ULX3: migrates user records and patches inherit references.
function UCL.RenameGroup(orig, new)
	checkArg("ulx.UCL.RenameGroup", 1, "string", orig)
	checkArg("ulx.UCL.RenameGroup", 2, "string", new)

	if orig == UCL.ACCESS_ALL then
		error("the root group cannot be renamed", 2)
	end
	if not UCL.Groups[orig] then
		error("unknown group for rename: " .. tostring(orig), 2)
	end
	if UCL.Groups[new] then
		error("rename target already exists: " .. tostring(new), 2)
	end

	for _, userInfo in pairs(UCL.Users) do
		if userInfo.Group == orig then
			userInfo.Group = new
		end
	end
	for _, info in pairs(UCL.Authed) do
		if info and info.Group == orig then
			info.Group = new
		end
	end

	local group = UCL.Groups[orig]
	UCL.Groups[orig] = nil
	UCL.Groups[new] = group
	group.Name = new

	for _, groupInfo in pairs(UCL.Groups) do
		if groupInfo.InheritFrom == orig then
			groupInfo.InheritFrom = new
		end
	end

	saveGroupsIfNeeded()
	saveUsersIfNeeded()
	return group
end

-- removeGroup(name) in ULX3: members fall back to the removed group's parent and
-- groups inheriting from it are repointed to that parent.
function UCL.RemoveGroup(name)
	checkArg("ulx.UCL.RemoveGroup", 1, "string", name)

	if name == UCL.ACCESS_ALL then
		error("the root group cannot be removed", 2)
	end
	if not UCL.Groups[name] then
		error("unknown group for removal: " .. tostring(name), 2)
	end

	local inheritsFrom = UCL.GroupInheritsFrom(name)
	if inheritsFrom == UCL.ACCESS_ALL then
		inheritsFrom = nil
	end

	for _, userInfo in pairs(UCL.Users) do
		if userInfo.Group == name then
			userInfo.Group = inheritsFrom
		end
	end
	for _, info in pairs(UCL.Authed) do
		if info and info.Group == name then
			info.Group = inheritsFrom or UCL.ACCESS_ALL
		end
	end

	local oldGroup = UCL.Groups[name]
	UCL.Groups[name] = nil

	for _, groupInfo in pairs(UCL.Groups) do
		if groupInfo.InheritFrom == name then
			groupInfo.InheritFrom = inheritsFrom
		end
	end

	saveGroupsIfNeeded()
	saveUsersIfNeeded()
	return oldGroup
end

-------------------------------------------------------------------------------
-- Default groups and Player helpers
-------------------------------------------------------------------------------

-- ULX3 default group structure (fresh ULX3 install: four groups, empty allow lists
-- and this inheritance chain). No access is granted by default.
UCL.Groups[UCL.ACCESS_ALL] = UCL.NewGroup(UCL.ACCESS_ALL)
UCL.Groups[UCL.ACCESS_OPERATOR] = UCL.NewGroup(UCL.ACCESS_OPERATOR)
UCL.Groups[UCL.ACCESS_ADMIN] = UCL.NewGroup(UCL.ACCESS_ADMIN, UCL.ACCESS_OPERATOR)
UCL.Groups[UCL.ACCESS_SUPERADMIN] = UCL.NewGroup(UCL.ACCESS_SUPERADMIN, UCL.ACCESS_ADMIN)
UCL.ApplyDefaultCanTargets()

-- Player helpers (ULX3 exposes these methods from its UCL file).
if FindMetaTable then
	local meta = FindMetaTable("Player")
	if meta then
		meta.query = function(ply, access, hide)
			return UCL.Query(ply, access, hide)
		end

		meta.GetUserGroup = function(ply)
			return UCL.GetUserGroup(ply)
		end

		meta.CheckGroup = function(ply, group)
			return UCL.CheckGroup(ply, group)
		end

		-- Fall back to the engine checks if UCL groups have not been created.
		local engineIsAdmin = meta.IsAdmin
		local engineIsSuperAdmin = meta.IsSuperAdmin

		meta.IsAdmin = function(ply)
			if UCL.Groups[UCL.ACCESS_ADMIN] then return UCL.IsAdmin(ply) end
			if engineIsAdmin then return engineIsAdmin(ply) end
			return false
		end

		meta.IsSuperAdmin = function(ply)
			if IsValid and not IsValid(ply) then return false end
			if UCL.Groups[UCL.ACCESS_SUPERADMIN] or UCL.Groups["developer"] then
				return UCL.IsSuperAdmin(ply)
			end
			if engineIsSuperAdmin then return engineIsSuperAdmin(ply) end
			return false
		end
	end
end
