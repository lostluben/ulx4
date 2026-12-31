--[[
	ULX 4 UCL persistence + player authentication (server-side)

	Stores/loads UCL groups and users as KeyValues files compatible with ULX3:
		data/ulib/groups.txt
		data/ulib/users.txt

	Also binds connected players to their user records (Probe) and maintains the
	online Authed alias table:

		UCL.LoadGroups() / UCL.SaveGroups()
		UCL.LoadUsers()  / UCL.SaveUsers()
		UCL.Probe(ply)

	Group data is stored as:
		"groupname"
		{
			"allow"
			{
				"access"
				"accessWithTag"	"tag value"
			}
			"can_target"	"!%admin"
			"inherit_from"	"operator"
		}

	User data is stored as:
		"steamid/uniqueid/ip"
		{
			"name"	"Player name"
			"deny"	{ "access" }
			"allow"	{ "access" }
			"group"	"admin"
		}
]]

local UCL = ulx.UCL

local GROUPS_DIR = "ulib"
local GROUPS_FILE = "ulib/groups.txt"
local USERS_FILE = "ulib/users.txt"
local CANTARGET_FILE = "ulib/can_target.txt"

UCL.GROUPS_FILE = GROUPS_FILE
UCL.USERS_FILE = USERS_FILE
UCL.CANTARGET_FILE = CANTARGET_FILE

-------------------------------------------------------------------------------
-- KeyValues tokenizer / parser / writer
-------------------------------------------------------------------------------

local function tokenizeKV(text)
	local tokens = {}
	local i, len = 1, #text
	local line = 1

	while i <= len do
		local c = text:sub(i, i)

		if c == "\n" then
			line = line + 1
			i = i + 1
		elseif c == "\r" or c == " " or c == "\t" then
			i = i + 1
		elseif c == "/" and text:sub(i, i + 1) == "//" then
			local nl = text:find("\n", i + 2, true)
			if not nl then break end
			i = nl
		elseif c == "{" or c == "}" then
			tokens[#tokens + 1] = { t = c, line = line }
			i = i + 1
		elseif c == "\"" then
			local buf = {}
			local startLine = line
			i = i + 1
			local closed = false

			while i <= len do
				local ch = text:sub(i, i)
				if ch == "\\" then
					local nxt = text:sub(i + 1, i + 1)
					if nxt == "n" then
						buf[#buf + 1] = "\n"
					elseif nxt == "t" then
						buf[#buf + 1] = "\t"
					elseif nxt == "r" then
						buf[#buf + 1] = "\r"
					else
						buf[#buf + 1] = nxt
					end
					i = i + 2
				elseif ch == "\"" then
					closed = true
					i = i + 1
					break
				else
					if ch == "\n" then line = line + 1 end
					buf[#buf + 1] = ch
					i = i + 1
				end
			end

			if not closed then
				return nil, "unterminated string at line " .. startLine
			end

			tokens[#tokens + 1] = { t = "s", v = table.concat(buf), line = startLine }
		else
			local start = i
			while i <= len do
				local ch = text:sub(i, i)
				if ch == " " or ch == "\t" or ch == "\r" or ch == "\n" or ch == "{" or ch == "}" or ch == "\"" then
					break
				end
				if ch == "/" and text:sub(i, i + 1) == "//" then
					break
				end
				i = i + 1
			end

			local value = text:sub(start, i - 1)
			if value == "" then
				return nil, "unexpected character at line " .. line
			end
			tokens[#tokens + 1] = { t = "s", v = value, line = line }
		end
	end

	return tokens
end

local function parseKVBlock(tokens, pos, expectClose)
	local out = {}
	local count = #tokens

	while pos <= count do
		local tok = tokens[pos]
		if tok.t == "}" then
			if expectClose then
				return out, pos + 1
			end
			return nil, "unexpected '}' at line " .. tok.line
		elseif tok.t == "{" then
			return nil, "unexpected '{' at line " .. tok.line
		end

		local key = tok.v
		local keyLine = tok.line
		pos = pos + 1
		local nxt = tokens[pos]

		if nxt and nxt.t == "{" then
			local child, newPos = parseKVBlock(tokens, pos + 1, true)
			if not child then return nil, newPos end
			out[key] = child
			pos = newPos
		elseif nxt and nxt.t == "s" and nxt.line == keyLine then
			out[key] = nxt.v
			pos = pos + 1
		else
			-- A bare quoted token (used for entries in allow/deny blocks)
			out[#out + 1] = key
		end
	end

	if expectClose then
		return nil, "unexpected end of file (missing '}')"
	end

	return out, pos
end

local function parseKV(text)
	local tokens, err = tokenizeKV(text)
	if not tokens then
		return nil, err
	end
	local root, posOrErr = parseKVBlock(tokens, 1, false)
	if not root then
		return nil, posOrErr
	end
	return root
end

local function escapeKV(value)
	value = tostring(value)
	value = value:gsub("\\", "\\\\"):gsub("\"", "\\\""):gsub("\n", "\\n"):gsub("\r", "\\r")
	return "\"" .. value .. "\""
end

local function writeAccessBlock(lines, indent, allows)
	lines[#lines + 1] = indent .. "\"allow\""
	lines[#lines + 1] = indent .. "{"

	local accesses = {}
	for access in pairs(allows or {}) do
		accesses[#accesses + 1] = access
	end
	table.sort(accesses)

	for i = 1, #accesses do
		local access = accesses[i]
		local value = allows[access]
		if value == true then
			lines[#lines + 1] = indent .. "\t" .. escapeKV(access)
		elseif type(value) == "string" then
			lines[#lines + 1] = indent .. "\t" .. escapeKV(access) .. "\t" .. escapeKV(value)
		end
	end

	lines[#lines + 1] = indent .. "}"
end

local function blockToAccessMap(block)
	local map = {}
	if type(block) ~= "table" then
		return map
	end

	-- Bare entries: for i = 1, #block
	for i = 1, #block do
		local value = block[i]
		if type(value) == "string" then
			map[string.lower(value)] = true
		end
	end

	-- Key/value entries (access tags)
	for key, value in pairs(block) do
		if type(key) == "string" then
			if value == "" then
				map[string.lower(key)] = true
			elseif type(value) == "string" then
				map[string.lower(key)] = value
			end
		end
	end

	return map
end

local function blockToDenyMap(block)
	local map = {}
	if type(block) ~= "table" then
		return map
	end

	for i = 1, #block do
		local value = block[i]
		if type(value) == "string" then
			map[string.lower(value)] = true
		end
	end
	for key in pairs(block) do
		if type(key) == "string" then
			map[string.lower(key)] = true
		end
	end

	return map
end

local function ensureGroupsDir()
	if file.CreateDir then
		file.CreateDir(GROUPS_DIR)
	end
end

-------------------------------------------------------------------------------
-- Load / save groups
-------------------------------------------------------------------------------

local function writeExtraGroupFields(lines, group)
	-- Preserve arbitrary group fields used by extensions (e.g. uteam's "team" block)
	local keys = {}
	for key in pairs(group) do
		if type(key) == "string"
			and key ~= "Name" and key ~= "Allows" and key ~= "InheritFrom" and key ~= "CanTarget" then
			local value = group[key]
			if type(value) == "string" or type(value) == "number" or type(value) == "boolean" or type(value) == "table" then
				keys[#keys + 1] = key
			end
		end
	end
	table.sort(keys)

	local function writeValue(indent, key, value)
		if type(value) == "table" then
			if key ~= nil then
				lines[#lines + 1] = indent .. escapeKV(key)
			end
			lines[#lines + 1] = indent .. "{"
			local subKeys = {}
			for k in pairs(value) do
				if type(k) == "string" or type(k) == "number" then subKeys[#subKeys + 1] = k end
			end
			table.sort(subKeys, function(a, b)
				if type(a) == type(b) then return a < b end
				return type(a) == "number"
			end)
			for i = 1, #subKeys do
				local k = subKeys[i]
				local v = value[k]
				if type(k) == "number" then
					if type(v) == "table" then
						writeValue(indent .. "\t", nil, v)
					elseif v ~= nil then
						lines[#lines + 1] = indent .. "\t" .. escapeKV(tostring(v))
					end
				elseif type(v) == "table" then
					writeValue(indent .. "\t", k, v)
				elseif v ~= nil then
					if type(v) == "boolean" then v = v and "1" or "0" end
					lines[#lines + 1] = indent .. "\t" .. escapeKV(k) .. "\t" .. escapeKV(tostring(v))
				end
			end
			lines[#lines + 1] = indent .. "}"
		elseif value ~= nil and key ~= nil then
			if type(value) == "boolean" then value = value and "1" or "0" end
			lines[#lines + 1] = indent .. escapeKV(key) .. "\t" .. escapeKV(tostring(value))
		end
	end

	for i = 1, #keys do
		local key = keys[i]
		writeValue("\t", key, group[key])
	end
end

function UCL.SaveGroups()
	local lines = {}
	local names = {}
	for name in pairs(UCL.Groups) do
		names[#names + 1] = name
	end
	table.sort(names)

	for i = 1, #names do
		local name = names[i]
		local group = UCL.Groups[name]

		lines[#lines + 1] = escapeKV(name)
		lines[#lines + 1] = "{"
		writeAccessBlock(lines, "\t", group.Allows)

		if name ~= UCL.ACCESS_ALL and group.InheritFrom and group.InheritFrom ~= "" then
			lines[#lines + 1] = "\t\"inherit_from\"\t" .. escapeKV(group.InheritFrom)
		end
		local locked = UCL.GetCanTargetLock and UCL.GetCanTargetLock(name)
		if locked ~= nil then
			lines[#lines + 1] = "\t\"can_target\"\t" .. escapeKV(locked)
		elseif group.CanTarget and group.CanTarget ~= "" then
			lines[#lines + 1] = "\t\"can_target\"\t" .. escapeKV(group.CanTarget)
		end
		writeExtraGroupFields(lines, group)

		lines[#lines + 1] = "}"
	end

	ensureGroupsDir()
	file.Write(GROUPS_FILE, table.concat(lines, "\n") .. "\n")
end

local function groupsFromKV(root)
	if type(root) ~= "table" then
		return nil, "invalid root"
	end

	local groups = {}
	for name, block in pairs(root) do
		if type(name) == "string" and type(block) == "table" then
			local inheritFrom = block.inherit_from
			if type(inheritFrom) ~= "string" or inheritFrom == "" then
				inheritFrom = nil
			end
			local canTarget = block.can_target
			if type(canTarget) ~= "string" or canTarget == "" then
				canTarget = nil
			end

			local group = nil
			if UCL.NewGroup then
				group = UCL.NewGroup(name, inheritFrom)
			end
			if type(group) ~= "table" then
				group = { Name = name, Allows = {}, InheritFrom = inheritFrom }
			end
			group.Name = name
			group.Allows = blockToAccessMap(block.allow)
			group.InheritFrom = inheritFrom
			group.CanTarget = canTarget

			-- Preserve unknown group fields (e.g. uteam's "team" table)
			for key, value in pairs(block) do
				if type(key) == "string" and key ~= "allow" and key ~= "inherit_from" and key ~= "can_target" then
					if type(value) ~= "table" or #value == 0 then
						group[key] = value
					end
				end
			end
			
			groups[name] = group
		end
	end

	if not groups[UCL.ACCESS_ALL] then
		return nil, "missing root group '" .. UCL.ACCESS_ALL .. "'"
	end

	groups[UCL.ACCESS_ALL].InheritFrom = nil

	for name, group in pairs(groups) do
		if name ~= UCL.ACCESS_ALL then
			if not group.InheritFrom or not groups[group.InheritFrom] then
				group.InheritFrom = UCL.ACCESS_ALL
			end
		end
	end

	-- Break inheritance cycles by falling back to the root group
	for name in pairs(groups) do
		local seen = {}
		local current = name
		while current and current ~= UCL.ACCESS_ALL do
			if seen[current] then
				if groups[name] then
					groups[name].InheritFrom = UCL.ACCESS_ALL
				end
				break
			end
			seen[current] = true
			local group = groups[current]
			if not group then break end
			current = group.InheritFrom
		end
	end

	return groups
end

function UCL.LoadCanTargetLocks()
	UCL.CanTargetLocks = {}
	return UCL.CanTargetLocks
end

function UCL.ApplyCanTargetLocks()
	local locks = UCL.LoadCanTargetLocks()
	for group, locked in pairs(locks) do
		local g = UCL.Groups[group]
		if g then
			g.CanTarget = locked
		end
	end
	return locks
end

function UCL.LoadGroups()
	if not file.Exists(GROUPS_FILE, "DATA") then
		return false
	end
	local text = file.Read(GROUPS_FILE, "DATA")
	if not text or text == "" then
		return false
	end

	local root, err = parseKV(text)
	if not root then
		Msg("[ULX4] Failed to parse " .. GROUPS_FILE .. ": " .. tostring(err) .. "\n")
		return false
	end

	local groups, gerr = groupsFromKV(root)
	if not groups then
		Msg("[ULX4] Invalid " .. GROUPS_FILE .. ": " .. tostring(gerr) .. "\n")
		return false
	end

	UCL.Groups = UCL.Groups or {}
	local groupsTable = UCL.Groups
	for name in pairs(groupsTable) do
		groupsTable[name] = nil
	end
	for name, group in pairs(groups) do
		groupsTable[name] = group
	end
	if UCL.ApplyCanTargetLocks then
		UCL.ApplyCanTargetLocks()
	end
	if ulx4 and ulx4.ucl and ulx4.ucl.syncLoadedAccesses then
		ulx4.ucl.syncLoadedAccesses()
	end
	return true
end

-------------------------------------------------------------------------------
-- Load / save users
-------------------------------------------------------------------------------

function UCL.SaveUsers()
	local lines = {}
	local ids = {}
	for id in pairs(UCL.Users) do
		ids[#ids + 1] = id
	end
	table.sort(ids)

	for i = 1, #ids do
		local id = ids[i]
		local user = UCL.Users[id]

		lines[#lines + 1] = escapeKV(id)
		lines[#lines + 1] = "{"

		if user.Name and user.Name ~= "" then
			lines[#lines + 1] = "\t\"name\"\t" .. escapeKV(user.Name)
		end

		lines[#lines + 1] = "\t\"deny\""
		lines[#lines + 1] = "\t{"
		local denies = {}
		for access in pairs(user.Denies or {}) do
			denies[#denies + 1] = access
		end
		table.sort(denies)
		for j = 1, #denies do
			lines[#lines + 1] = "\t\t" .. escapeKV(denies[j])
		end
		lines[#lines + 1] = "\t}"

		writeAccessBlock(lines, "\t", user.Allows)

		if user.Group and user.Group ~= "" then
			lines[#lines + 1] = "\t\"group\"\t" .. escapeKV(user.Group)
		end

		lines[#lines + 1] = "}"
	end

	ensureGroupsDir()
	file.Write(USERS_FILE, table.concat(lines, "\n") .. "\n")
end

local function usersFromKV(root)
	local users = {}

	for id, block in pairs(root) do
		if type(id) == "string" and type(block) == "table" then
			local group = block.group
			if type(group) ~= "string" or group == "" then
				group = nil
			end
			local name = block.name
			if type(name) ~= "string" then
				name = nil
			end

			local user
			if UCL.NewUser then
				user = UCL.NewUser(id, group, name)
			end
			if type(user) ~= "table" then
				user = { ID = id, Group = group, Name = name }
			end
			user.ID = id
			user.Group = group
			user.Name = name
			user.Allows = blockToAccessMap(block.allow)
			user.Denies = blockToDenyMap(block.deny)
			
			users[id] = user
		end
	end

	return users
end

function UCL.LoadUsers()
	local function replaceUsers(newUsers)
		UCL.Users = UCL.Users or {}
		local usersTable = UCL.Users
		for key in pairs(usersTable) do
			usersTable[key] = nil
		end
		for key, user in pairs(newUsers) do
			usersTable[key] = user
		end
	end
	if not file.Exists(USERS_FILE, "DATA") then
		replaceUsers({})
		return false
	end
	local text = file.Read(USERS_FILE, "DATA")
	if not text or text == "" then
		replaceUsers({})
		return false
	end

	local root, err = parseKV(text)
	if not root then
		Msg("[ULX4] Failed to parse " .. USERS_FILE .. ": " .. tostring(err) .. "\n")
		return false
	end

	replaceUsers(usersFromKV(root))
	return true
end

-------------------------------------------------------------------------------
-- Player authentication / UCL probe
-------------------------------------------------------------------------------

local function splitPort(address)
	if not address then return "" end
	address = tostring(address)
	return address:match("^([^:]+)") or address
end

-- Binds an online player to their Users record (by UniqueID, IP or SteamID), or a
-- fresh guest record.
function UCL.Probe(ply)
	if not IsValid(ply) then return end

	local uid = ply:UniqueID()
	if not uid then return end
	uid = tostring(uid)

	local candidates = { uid, string.upper(uid) }
	local ip = splitPort(ply:IPAddress())
	if ip ~= "" then
		candidates[#candidates + 1] = ip
		candidates[#candidates + 1] = string.upper(ip)
	end
	local steamID = ply:SteamID()
	if steamID and steamID ~= "" then
		candidates[#candidates + 1] = steamID
		candidates[#candidates + 1] = string.upper(steamID)
	end
	local ok64, steamID64 = pcall(function() return ply:SteamID64() end)
	if ok64 and steamID64 and steamID64 ~= "" then
		steamID64 = tostring(steamID64)
		candidates[#candidates + 1] = steamID64
		candidates[#candidates + 1] = string.upper(steamID64)
	end

	local matchedUser
	for i = 1, #candidates do
		local user = UCL.Users[candidates[i]]
		if user then
			matchedUser = user
			break
		end
	end
	if not matchedUser then
		local wanted = {}
		for i = 1, #candidates do wanted[string.upper(candidates[i])] = true end
		for key, user in pairs(UCL.Users) do
			if wanted[string.upper(tostring(key))] then
				matchedUser = user
				break
			end
		end
	end

	if matchedUser then
		UCL.Authed[uid] = matchedUser

		local nick = ply.Nick and ply:Nick() or nil
		if nick and matchedUser.Name ~= nick then
			matchedUser.Name = nick
			UCL.SaveUsers()
		end

		local group = matchedUser.Group or UCL.ACCESS_ALL
		if ply.SetUserGroup then
			pcall(function() ply:SetUserGroup(group, true) end)
		end
	else
		local guest = UCL.NewGuest()
		if ply.tmp_group then
			guest.Group = ply.tmp_group
			ply.tmp_group = nil
		end
		UCL.Authed[uid] = guest
		if ply.SetUserGroup then
			pcall(function() ply:SetUserGroup(guest.Group, true) end)
		end
	end

	if hook and hook.Run then
		pcall(hook.Run, "UCLChanged")
		pcall(hook.Run, "UCLAuthed", ply)
	end
end

local meta = FindMetaTable("Player")
if meta then
	local oldSetUserGroup = meta.SetUserGroup
	function meta:SetUserGroup(group, dontCall)
		if type(group) == "string" and group ~= "" and not UCL.Groups[group] and UCL.AddGroup then
			UCL.AddGroup(group)
		end

		local oldGroup = self:GetUserGroup()
		if oldSetUserGroup then oldSetUserGroup(self, group) end

		local uid = tostring(self:UniqueID())
		local info = UCL.Authed[uid]
		if info then
			info.Group = group
		else
			self.tmp_group = group
		end

		if not dontCall and self:GetUserGroup() ~= oldGroup then
			if hook and hook.Run then
				hook.Run("UCLChanged")
				hook.Run("UCLAuthed", self)
			end
		end
	end
end

local playerAuth
if hook and hook.GetTable then
	local hookTable = hook.GetTable()
	local spawnHooks = hookTable.PlayerInitialSpawn
	if spawnHooks and spawnHooks.PlayerAuthSpawn then
		playerAuth = spawnHooks.PlayerAuthSpawn
		hook.Remove("PlayerInitialSpawn", "PlayerAuthSpawn")
	end
end

hook.Add("PlayerAuthed", "ULX4_UCLProbe", function(ply)
	local uid = tostring(ply:UniqueID())
	UCL.Authed[uid] = nil
	if playerAuth then pcall(playerAuth, ply) end
	UCL.Probe(ply)
end, HOOK_MONITOR_HIGH)

hook.Add("PlayerInitialSpawn", "ULX4_UCLProbeBot", function(ply)
	if ply:IsBot() then
		UCL.Probe(ply)
	end
end, HOOK_MONITOR_HIGH)

hook.Add("PlayerDisconnected", "ULX4_UCLCleanup", function(ply)
	local uid = ply:UniqueID()
	if uid then
		UCL.Authed[tostring(uid)] = nil
	end
end, HOOK_MONITOR_HIGH)

-------------------------------------------------------------------------------
-- Initial load
-------------------------------------------------------------------------------

local hadUsersFile = file.Exists(USERS_FILE, "DATA")

UCL.SuppressSave = true
local groupsLoaded = UCL.LoadGroups()
if not groupsLoaded then
	if UCL.ApplyDefaultCanTargets then UCL.ApplyDefaultCanTargets() end
end
if UCL.ApplyCanTargetLocks then UCL.ApplyCanTargetLocks() end
UCL.LoadUsers()
UCL.SuppressSave = false

if not hadUsersFile then
	UCL.SaveUsers()
end
