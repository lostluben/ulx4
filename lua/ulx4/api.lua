--[[
	ULX4 public API.

	All supported entry points live under the ulx4 table; the legacy_ulib.lua
	module maps older ULib / ULX3 names onto these functions.

	Namespaces:
		ulx4.access     access level constants
		ulx4.hooks      event name constants
		ulx4.ucl        user/group/permission operations
		ulx4.chat       chat output helpers
		ulx4.commands   command registration and argument parsing
		ulx4.files      DATA storage and KeyValues utilities
		ulx4.util       shared utilities

	Each namespace delegates to the core modules in lua/ulx/*.
]]

ulx4 = ulx4 or {}
local API = ulx4
local UCL = ulx.UCL

API.version = tostring(ulx.VERSION or "4.0.0")

API.access = {
	ALL = UCL.ACCESS_ALL,
	OPERATOR = UCL.ACCESS_OPERATOR,
	ADMIN = UCL.ACCESS_ADMIN,
	SUPERADMIN = UCL.ACCESS_SUPERADMIN,
}

-- Hook event identifiers. The ULib* event names are kept for addon compatibility.
API.hooks = {
	UCLChanged = "UCLChanged",
	UCLAuthed = "UCLAuthed",
	AccessRegistered = "UCLAccessRegistered",
	GroupCreated = "ULibGroupCreated",
	GroupRemoved = "ULibGroupRemoved",
	GroupAccessChanged = "ULibGroupAccessChanged",
	GroupRenamed = "ULibGroupRenamed",
	GroupInheritanceChanged = "ULibGroupInheritanceChanged",
	GroupCanTargetChanged = "ULibGroupCanTargetChanged",
	UserGroupChanged = "ULibUserGroupChange",
	UserAccessChanged = "ULibUserAccessChange",
	UserRemoved = "ULibUserRemoved",
	UserKicked = "ULibPlayerKicked",
	UserBanned = "ULibPlayerBanned",
	UserUnbanned = "ULibPlayerUnBanned",
	CommandCalled = "ULibCommandCalled",
	PlayerTarget = "ULibPlayerTarget",
	PlayerTargets = "ULibPlayerTargets",
	PostTranslatedCommand = "ULibPostTranslatedCommand",
	PlayerNameChanged = "ULibPlayerNameChanged",
	LocalPlayerReady = "ULibLocalPlayerReady",
	ReplicatedCvarChanged = "ULibReplicatedCvarChanged",
	GetUsersCustomKeyword = "ULibGetUsersCustomKeyword",
	GetUserCustomKeyword = "ULibGetUserCustomKeyword",
}

local function callHook(name, ...)
	if hook and hook.Run then
		local ok, err = pcall(hook.Run, name, ...)
		if not ok then ErrorNoHalt("[ULX4] hook " .. tostring(name) .. " error: " .. tostring(err) .. "\n") end
	elseif hook and hook.Call then
		local ok, err = pcall(hook.Call, name, nil, ...)
		if not ok then ErrorNoHalt("[ULX4] hook " .. tostring(name) .. " error: " .. tostring(err) .. "\n") end
	end
end

-------------------------------------------------------------------------------
-- Utility helpers
-------------------------------------------------------------------------------

local Util = {}
API.util = Util

local function trimStr(str)
	str = tostring(str or "")
	if string.Trim then return string.Trim(str) end
	return (str:gsub("^%s+", ""):gsub("%s+$", ""))
end

function Util.trim(str)
	return trimStr(str)
end

function Util.explode(separator, str, limit)
	local out = {}
	if type(str) ~= "string" then return out end
	if separator == nil or separator == "" then return { str } end
	if separator == "%s" then separator = "%s+" end

	local pos = 1
	while true do
		local s, e = string.find(str, separator, pos)
		if not s then
			out[#out + 1] = string.sub(str, pos)
			break
		end
		out[#out + 1] = string.sub(str, pos, s - 1)
		pos = e + 1
		if limit and #out >= limit - 1 then
			out[#out + 1] = string.sub(str, pos)
			break
		end
		if pos > #str then
			out[#out + 1] = ""
			break
		end
	end
	return out
end

function Util.splitArgs(str, startToken, endToken)
	str = tostring(str or "")
	if ulx.UtilX and ulx.UtilX.SplitArgs then
		return ulx.UtilX.SplitArgs(str, startToken, endToken)
	end
	local argv = {}
	for token in string.gmatch(str, "%S+") do
		argv[#argv + 1] = token
	end
	return argv
end

function Util.stripQuotes(str)
	str = tostring(str or "")
	local first = str:sub(1, 1)
	if #str >= 2 and (first == '"' or first == "'") and str:sub(-1) == first then
		return str:sub(2, -2)
	end
	return str
end

function Util.stripComments(text, lineMarker, blockOpen, blockClose)
	local source = tostring(text or "")
	lineMarker = lineMarker or "/"
	local function escaped(s)
		if Util.makePatternSafe then return Util.makePatternSafe(s) end
		return Util.makePatternSafe(s)
	end
	local linePattern = escaped(lineMarker) .. "[^\n]*"
	if blockOpen and blockClose and blockOpen:sub(1, #lineMarker) == lineMarker then
		-- Block comments starting with the line marker must be removed before
		-- line comments, otherwise only the first line would disappear.
		source = source:gsub(escaped(blockOpen) .. ".-" .. escaped(blockClose), "")
		source = source:gsub(linePattern, "")
	else
		source = source:gsub(linePattern, "")
		if blockOpen and blockClose then
			source = source:gsub(escaped(blockOpen) .. ".-" .. escaped(blockClose), "")
		end
	end
	return source
end

function Util.unescapeBackslash(s)
	return tostring(s or ""):gsub("\\\\", "\\")
end

function Util.findInTable(tbl, value)
	if type(tbl) ~= "table" then return false end
	for _, v in pairs(tbl) do
		if v == value then return true end
	end
	return false
end

function Util.toBool(value)
	local t = type(value)
	if t == "boolean" then return value end
	if t == "number" then return value ~= 0 end
	if t == "string" then
		local lower = string.lower(trimStr(value))
		if lower == "true" or lower == "yes" or lower == "1" or lower == "on" then return true end
		if lower == "false" or lower == "no" or lower == "0" or lower == "off" or lower == "" then return false end
	end
	return nil
end

local LUA_PATTERN_MAGIC = "^$()%.[]*+-?"

function Util.makePatternSafe(str)
	local input = tostring(str or "")
	return (input:gsub(".", function(ch)
		if LUA_PATTERN_MAGIC:find(ch, 1, true) then return "%" .. ch end
		return ch
	end))
end

local function getVarCrumbs(varLocation)
	local crumbs = {}
	for part in string.gmatch(tostring(varLocation or ""), "[^%.%[%]]+") do
		if part:match("^%d+$") then
			crumbs[#crumbs + 1] = tonumber(part)
		else
			crumbs[#crumbs + 1] = part
		end
	end
	return crumbs
end

function Util.findVar(varLocation, rootTable)
	if rootTable == nil then rootTable = _G end
	local crumbs = getVarCrumbs(varLocation)
	if #crumbs == 0 then return false end
	local node = rootTable
	for i = 1, #crumbs do
		if type(node) ~= "table" then return false end
		local key = crumbs[i]
		if i == #crumbs then return true, node[key] end
		node = node[key]
	end
	return false
end

function Util.setVar(varLocation, varValue, rootTable)
	if rootTable == nil then rootTable = _G end
	local crumbs = getVarCrumbs(varLocation)
	if #crumbs == 0 then return false end
	local node = rootTable
	for i = 1, #crumbs - 1 do
		if type(node) ~= "table" then return false end
		node = node[crumbs[i]]
	end
	if type(node) ~= "table" then return false end
	local leaf = crumbs[#crumbs]
	local oldValue = node[leaf]
	node[leaf] = varValue
	return true, oldValue
end

function Util.checkArg(argnum, fnName, expected, data)
	if ulx.UtilX and ulx.UtilX.CheckArg then
		return ulx.UtilX.CheckArg(fnName, argnum, expected, data, 2)
	end
	return true
end

local queuedFunctions = {}
local queuedNamed = {}
local queueHooked = false

local function ensureQueueHook()
	if queueHooked then return end
	queueHooked = true
	local function flush()
		while #queuedFunctions > 0 do
			local item = table.remove(queuedFunctions, 1)
			local ok, err = pcall(item.fn, unpack(item.args, 1, item.args.n))
			if not ok then
				ErrorNoHalt("[ULX4] queueFunctionCall error: " .. tostring(err) .. "\n")
			end
		end
		for name, item in pairs(queuedNamed) do
			queuedNamed[name] = nil
			local ok, err = pcall(item.fn, unpack(item.args, 1, item.args.n))
			if not ok then
				ErrorNoHalt("[ULX4] namedQueueFunctionCall error: " .. tostring(err) .. "\n")
			end
		end
	end
	if hook and hook.Add then
		hook.Add("Think", "ULX4_QueueFunctionCall", flush)
	end
end

function Util.queueFunctionCall(fn, ...)
	ensureQueueHook()
	local args = { ... }
	args.n = select("#", ...)
	queuedFunctions[#queuedFunctions + 1] = { fn = fn, args = args }
end

function Util.namedQueueFunctionCall(name, fn, ...)
	ensureQueueHook()
	if queuedNamed[name] then return end
	local args = { ... }
	args.n = select("#", ...)
	queuedNamed[name] = { fn = fn, args = args }
end

local TIME_UNITS = {
	s = 1 / 60, sec = 1 / 60, secs = 1 / 60, second = 1 / 60, seconds = 1 / 60,
	m = 1, min = 1, mins = 1, minute = 1, minutes = 1,
	h = 60, hour = 60, hours = 60,
	d = 1440, day = 1440, days = 1440,
	w = 10080, week = 10080, weeks = 10080,
	mo = 43200, month = 43200, months = 43200,
	y = 525600, year = 525600, years = 525600,
}

function Util.stringTimeToMinutes(str)
	str = trimStr(str)
	if str == "" then return nil end
	local amount, unit = str:match("^(%-?%d+%.?%d*)%s*(%a+)$")
	if not amount then return nil end
	local mult = TIME_UNITS[string.lower(unit)]
	if not mult then return nil end
	return tonumber(amount) * mult
end

function Util.secondsToStringTime(seconds)
	seconds = tonumber(seconds) or 0
	if seconds < 60 then
		return string.format("%d second%s", seconds, seconds == 1 and "" or "s")
	end
	local units = {
		{ 86400, "day" },
		{ 3600, "hour" },
		{ 60, "minute" },
		{ 1, "second" },
	}
	local parts = {}
	seconds = math.floor(seconds)
	for _, unit in ipairs(units) do
		local count = math.floor(seconds / unit[1])
		if count > 0 then
			parts[#parts + 1] = string.format("%d %s%s", count, unit[2], count == 1 and "" or "s")
			seconds = seconds - count * unit[1]
		end
	end
	return table.concat(parts, ", ")
end

function Util.isValidSteamID(id)
	return type(id) == "string" and id:match("^STEAM_[0-5]:[01]:%d+$") ~= nil
end

function Util.isValidIP(ip)
	return type(ip) == "string" and ip:match("^%d+%.%d+%.%d+%.%d+:%d+$") ~= nil
end

function Util.pluginVersionStr(plugin)
	if ULib and ULib.plugins and ULib.plugins[plugin] and type(ULib.pluginVersionStr) == "function" then
		return ULib.pluginVersionStr(plugin)
	end
	return string.format("%s v%s (ULX4)", tostring(plugin or "ULib"), API.version)
end

function Util.error(msg, level)
	ErrorNoHalt("[ULX4] " .. tostring(msg) .. "\n")
end

function Util.pcallError(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then
		Util.error(err)
	end
	return ok, err
end

-------------------------------------------------------------------------------
-- File helpers
-------------------------------------------------------------------------------

local Files = {}
API.files = Files

local function dataPath(path)
	path = tostring(path or "")
	if path:sub(1, 5) == "data/" then
		path = path:sub(6)
	end
	return path
end

function Files.exists(path, mount)
	return file.Exists(dataPath(path), mount or "DATA")
end

function Files.read(path, mount)
	return file.Read(dataPath(path), mount or "DATA") or ""
end

function Files.write(path, content, mount)
	return file.Write(dataPath(path), tostring(content or ""))
end

function Files.delete(path, mount)
	return file.Delete(dataPath(path))
end

local function splitKVLines(str)
	local lines = {}
	for line in (tostring(str or "") .. "\n"):gmatch("(.-)\r?\n") do
		lines[#lines + 1] = line
	end
	return lines
end

local KV_QUOTE_SENTINEL = string.char(1, 2, 3)

local function tokenizeKVLine(rawLine)
	local tokens = Util.splitArgs((rawLine:gsub('\\"', KV_QUOTE_SENTINEL)))
	for i = 1, #tokens do
		tokens[i] = Util.unescapeBackslash(tokens[i]):gsub(KV_QUOTE_SENTINEL, '"')
	end
	return tokens
end

local function applyKVTokens(tokens, ctx, lineNo, convert)
	local count = #tokens
	if count == 0 then return true end

	if count == 1 then
		local token = tokens[1]
		if token == "{" then
			local child = {}
			if ctx.pendingKey then
				local previousKey = table.remove(ctx.current)
				ctx.current[previousKey] = child
			else
				ctx.current[#ctx.current + 1] = child
			end
			ctx.pendingKey = false
			ctx.stack[#ctx.stack + 1] = ctx.current
			ctx.current = child
		elseif token == "}" then
			ctx.pendingKey = false
			local parent = table.remove(ctx.stack)
			if parent == nil then
				return false, "unexpected closing brace on line " .. lineNo
			end
			ctx.current = parent
		else
			ctx.pendingKey = true
			ctx.current[#ctx.current + 1] = token
		end
		return true
	end

	if count == 2 then
		ctx.pendingKey = false
		local key = tokens[1]
		if convert and tonumber(key) then key = tonumber(key) end
		ctx.current[key] = tokens[2]
		return true
	end

	return false, "too many tokens on line " .. lineNo
end

-- Parses Source-style KeyValues into nested Lua tables (numeric keys optional).
function Files.parseKeyValues(str, convert)
	local lines = splitKVLines(str)
	local ctx = { stack = {}, current = {}, pendingKey = false }
	for lineNo = 1, #lines do
		local tokens = tokenizeKVLine(lines[lineNo])
		local ok, err = applyKVTokens(tokens, ctx, lineNo, convert)
		if not ok then return nil, err end
	end
	if #ctx.stack > 0 then
		return nil, "unterminated KeyValues block"
	end
	local root = ctx.current
	if convert and type(root.Out) == "table" then
		local entries = 0
		for _ in pairs(root) do entries = entries + 1 end
		if entries == 1 then root = root.Out end
	end
	return root
end

local function kvQuote(value)
	local s = tostring(value)
	s = s:gsub("\\", "\\\\"):gsub('"', '\\"')
	s = s:gsub("\r", ""):gsub("\n", "\\n"):gsub("\t", "\\t")
	return '"' .. s .. '"'
end

-- Serializes a nested table into KeyValues text. Array keys become anonymous
-- blocks; nested tables emit a named block followed by braces.
function Files.makeKeyValues(t, indentation, completed)
	if type(t) ~= "table" then return "" end
	indentation = indentation or ""
	completed = completed or {}
	if completed[t] then return "" end
	completed[t] = true

	local arrayKeys, namedKeys = {}, {}
	for key in pairs(t) do
		if type(key) == "number" then
			arrayKeys[#arrayKeys + 1] = key
		else
			namedKeys[#namedKeys + 1] = tostring(key)
		end
	end
	table.sort(arrayKeys)
	table.sort(namedKeys)

	local pieces = {}
	local function writeNode(key, value)
		local indent = indentation
		local header = key ~= nil and (indent .. kvQuote(key) .. "\t") or indent
		if type(value) == "table" then
			pieces[#pieces + 1] = header .. "\n" .. indent .. "{\n"
			pieces[#pieces + 1] = Files.makeKeyValues(value, indent .. "\t", completed)
			pieces[#pieces + 1] = indent .. "}\n"
		else
			pieces[#pieces + 1] = header .. kvQuote(value) .. "\n"
		end
	end
	for i = 1, #arrayKeys do
		writeNode(nil, t[arrayKeys[i]])
	end
	for i = 1, #namedKeys do
		local key = namedKeys[i]
		writeNode(key, t[key])
	end
	return table.concat(pieces)
end

-------------------------------------------------------------------------------
-- UCL (users / groups / permissions)
-------------------------------------------------------------------------------

local Ucl = {}
API.ucl = Ucl
Ucl.groups = UCL.Groups
Ucl.users = UCL.Users
Ucl.authed = UCL.Authed
Ucl.registered = UCL.AccessStrings

local function normalizeAccessTable(accesses)
	local out = {}
	if not accesses then return out end
	for _, value in ipairs(accesses) do
		if type(value) == "string" then out[string.lower(value)] = true end
	end
	for key, value in pairs(accesses) do
		if type(key) == "string" and (value == true or type(value) == "string") then
			out[string.lower(key)] = value
		end
	end
	return out
end

local function getPlyByID(id)
	if not player or not player.GetAll then return nil end
	id = tostring(id)
	local upper = string.upper(id)
	for _, p in ipairs(player.GetAll()) do
		if IsValid(p) and p:IsPlayer() then
			local candidates = { p:SteamID(), p:UniqueID() }
			local ok, sid64 = pcall(p.SteamID64, p)
			if ok and sid64 then candidates[#candidates + 1] = sid64 end
			if p.UserID then
			        local okUid, userid = pcall(p.UserID, p)
			        if okUid and userid ~= nil then candidates[#candidates + 1] = "BOT" .. tostring(userid) end
			end
			local ip = p:IPAddress()
			if ip then
				candidates[#candidates + 1] = ip
				candidates[#candidates + 1] = ip:match("^([^:]+)") or ip
			end
			for _, candidate in ipairs(candidates) do
				if candidate and (candidate == id or string.upper(candidate) == upper) then
					return p
				end
			end
		end
	end
	return nil
end

local function findUserKey(id)
	id = tostring(id)
	if UCL.Users[id] then return id end
	local upper = string.upper(id)
	if UCL.Users[upper] then return upper end
	for key in pairs(UCL.Users) do
		if string.upper(key) == upper then return key end
	end
	return nil
end

local function getUserRecord(id)
	local key = findUserKey(id)
	if key then return UCL.Users[key], key end

	local ply = getPlyByID(id)
	if ply then
		local session = UCL.Authed[ply:UniqueID()]
		if session then return session, nil, ply end
	end

	return nil, nil, ply
end

local function ensureUserRecord(id)
	local record, key, ply = getUserRecord(id)
	if record and key then return record, key, ply end
	if record and not key and ply then
		-- guest/authed record without a persistent entry
		local newKey = ply:SteamID()
		if not newKey or newKey == "" then newKey = ply:UniqueID() end
		newKey = string.upper(newKey)
		local existing = UCL.Users[newKey]
		if existing then
			UCL.Authed[ply:UniqueID()] = existing
			return existing, newKey, ply
		end
		local created = UCL.NewUser(newKey, record.Group or UCL.ACCESS_ALL, ply:Nick())
		created.Allows = record.Allows or {}
		created.Denies = record.Denies or {}
		UCL.Users[newKey] = created
		UCL.Authed[ply:UniqueID()] = created
		return created, newKey, ply
	end
	if not record and ply then
		local newKey = ply:SteamID()
		if not newKey or newKey == "" then newKey = ply:UniqueID() end
		newKey = string.upper(newKey)
		local created = UCL.NewUser(newKey, UCL.ACCESS_ALL, ply:Nick())
		UCL.Users[newKey] = created
		UCL.Authed[ply:UniqueID()] = created
		return created, newKey, ply
	end
	return nil, nil, ply
end

local function syncUserToPlayer(record, ply)
	if not SERVER or not IsValid(ply) then return end
	UCL.Authed[ply:UniqueID()] = record
	if ply.SetUserGroup then
		local ok, err = pcall(function() ply:SetUserGroup(record.Group or UCL.ACCESS_ALL) end)
		if not ok then ErrorNoHalt("[ULX4] SetUserGroup error: " .. tostring(err) .. "\n") end
	end
end

function Ucl.query(ply, access, hide)
	return UCL.Query(ply, access, hide)
end

function Ucl.registerAccess(access, groups, comment, category)
	local result = UCL.RegisterAccess(access, groups, comment, category)
	callHook(API.hooks.AccessRegistered, string.lower(tostring(access)))
	return result
end

function Ucl.groupInheritsFrom(group)
	return UCL.GroupInheritsFrom(group)
end

function Ucl.getInheritanceTree()
	return UCL.GetInheritanceTree()
end

local function finishUclMutation()
	callHook(API.hooks.UCLChanged)
	if Ucl.syncAll then Ucl.syncAll() end
end

function Ucl.addGroup(name, allows, inheritFrom)
	local group = UCL.AddGroup(name, allows, inheritFrom)
	callHook(API.hooks.GroupCreated, name, group)
	finishUclMutation()
	return group
end

function Ucl.removeGroup(name)
	local removed = UCL.RemoveGroup(name)
	callHook(API.hooks.GroupRemoved, name)
	finishUclMutation()
	return removed
end

function Ucl.renameGroup(oldName, newName)
	local renamed = UCL.RenameGroup(oldName, newName)
	callHook(API.hooks.GroupRenamed, oldName, newName)
	finishUclMutation()
	return renamed
end

function Ucl.groupAllow(name, access, revoke)
	local changed = UCL.GroupAllow(name, access, revoke)
	if changed then
		callHook(API.hooks.GroupAccessChanged, name, access, revoke)
		finishUclMutation()
	end
	return changed
end

function Ucl.setGroupInheritance(group, inheritFrom)
	local changed = UCL.SetGroupInheritance(group, inheritFrom)
	if changed then
		callHook(API.hooks.GroupInheritanceChanged, group, inheritFrom)
		finishUclMutation()
	end
	return changed
end

function Ucl.setGroupCanTarget(group, canTarget)
	local changed = UCL.SetGroupCanTarget(group, canTarget)
	if changed then
		callHook(API.hooks.GroupCanTargetChanged, group, canTarget)
		finishUclMutation()
	end
	return changed
end

function Ucl.getGroupCanTarget(group)
	return UCL.GetGroupCanTarget(group)
end

function Ucl.canTargetIsLocked(group)
	return (UCL.CanTargetIsLocked and UCL.CanTargetIsLocked(group)) or false
end

function Ucl.getCanTargetLock(group)
	return UCL.GetCanTargetLock and UCL.GetCanTargetLock(group) or nil
end

function Ucl.applyCanTargetLocks()
	return UCL.ApplyCanTargetLocks and UCL.ApplyCanTargetLocks()
end

function Ucl.getUserGroup(target)
	if type(target) == "string" then
		local record = getUserRecord(target)
		return record and (record.Group or UCL.ACCESS_ALL) or nil
	end
	return UCL.GetUserGroup(target)
end

function Ucl.checkGroup(ply, group)
	return UCL.CheckGroup(ply, group)
end

function Ucl.isAdmin(ply)
	return UCL.IsAdmin(ply)
end

function Ucl.isSuperAdmin(ply)
	return UCL.IsSuperAdmin(ply)
end

function Ucl.getPlyByID(id)
	return getPlyByID(id)
end

function Ucl.getUniqueIDForPlayer(ply)
	return ply:UniqueID()
end

function Ucl.addUser(id, allows, denies, group)
	local userKey = string.upper(tostring(id))
	local oldKey = findUserKey(userKey)
	local previous = oldKey and UCL.Users[oldKey] or nil
	if group and not UCL.Groups[group] then
		error("Cannot add user: unknown group " .. tostring(group), 2)
	end

	local online = getPlyByID(userKey)
	local displayName = (previous and previous.Name) or (online and online:Nick()) or nil
	local record = UCL.NewUser(userKey, group or UCL.ACCESS_ALL, displayName)
	record.Allows = normalizeAccessTable(allows)
	record.Denies = normalizeAccessTable(denies)
	if oldKey and oldKey ~= userKey then UCL.Users[oldKey] = nil end
	UCL.Users[userKey] = record
	if online then syncUserToPlayer(record, online) end
	if SERVER and UCL.SaveUsers then UCL.SaveUsers() end
	callHook(API.hooks.UserGroupChanged, userKey, record.Allows, record.Denies, record.Group, previous and previous.Group)
	finishUclMutation()
	return record
end

function Ucl.removeUser(id)
	local key = findUserKey(id)
	if not key then return false end
	local removed = UCL.Users[key]
	UCL.Users[key] = nil
	if SERVER and UCL.Authed then
		for session, record in pairs(UCL.Authed) do
			if record == removed then UCL.Authed[session] = UCL.NewGuest() end
		end
	end
	local online = getPlyByID(id)
	if online and SERVER then
		local session = online:UniqueID()
		if UCL.Authed[session] == removed or not UCL.Authed[session] then
			UCL.Authed[session] = UCL.NewGuest()
		end
		if online.SetUserGroup then
			local ok, err = pcall(function() online:SetUserGroup(UCL.ACCESS_ALL) end)
			if not ok then ErrorNoHalt("[ULX4] SetUserGroup error: " .. tostring(err) .. "\n") end
		end
	end
	if SERVER and UCL.SaveUsers then UCL.SaveUsers() end
	callHook(API.hooks.UserRemoved, key, removed)
	finishUclMutation()
	return true
end

function Ucl.userAllow(id, access, revoke, deny)
	local record = ensureUserRecord(id)
	if not record then error("Cannot update permissions: unknown user " .. tostring(id), 2) end

	local incoming
	if type(access) == "string" then
		incoming = { [access] = true }
	elseif type(access) == "table" then
		incoming = normalizeAccessTable(access)
	else
		error("Invalid access argument", 2)
	end

	local target = deny and record.Denies or record.Allows
	local opposite = deny and record.Allows or record.Denies
	local mutated = false

	for key, value in pairs(incoming) do
		local name
		local setting
		if type(key) == "string" then
			name = string.lower(key)
			setting = value
		else
			name = string.lower(tostring(value))
			setting = true
		end
		if revoke then
			if target[name] ~= nil then
				target[name] = nil
				mutated = true
			end
		elseif target[name] ~= setting then
			target[name] = setting
			opposite[name] = nil
			mutated = true
		end
	end

	if mutated then
		if SERVER and UCL.SaveUsers then UCL.SaveUsers() end
		callHook(API.hooks.UserAccessChanged, record.ID, access, revoke, deny)
		finishUclMutation()
	end
	return mutated
end

function Ucl.getUser(id)
	local record = getUserRecord(id)
	return record
end

function Ucl.getUsers(keyword)
	local out = {}
	local lower = keyword and string.lower(tostring(keyword)) or nil
	for id, record in pairs(UCL.Users) do
		if not lower or string.find(string.lower(id), lower, 1, true)
			or (record.Name and string.find(string.lower(record.Name), lower, 1, true)) then
			out[#out + 1] = record
		end
	end
	table.sort(out, function(a, b) return tostring(a.ID or "") < tostring(b.ID or "") end)
	return out
end

function Ucl.probe(ply)
	if UCL.Probe then return UCL.Probe(ply) end
end

-- Registers metadata for every access already present in loaded groups so
-- permissions from an existing groups.txt (gamemode/addon permissions that are
-- not currently loaded) remain visible in the Groups permission list.
function Ucl.syncLoadedAccesses()
	local count = 0
	for _, group in pairs(UCL.Groups or {}) do
		for access in pairs(group.Allows or {}) do
			if type(access) == "string" and access ~= "" and not UCL.AccessStrings[access] then
				local ok, err = pcall(UCL.RegisterAccess, access, nil, "Loaded from groups.txt", "Other")
				if ok then
					count = count + 1
				else
					ErrorNoHalt("[ULX4] RegisterAccess error for " .. tostring(access) .. ": " .. tostring(err) .. "\n")
				end
			end
		end
	end
	return count
end

function Ucl.saveGroups()
	if SERVER and UCL.SaveGroups then return UCL.SaveGroups() end
end

function Ucl.saveUsers()
	if SERVER and UCL.SaveUsers then return UCL.SaveUsers() end
end

-------------------------------------------------------------------------------
-- Chat / messaging
-------------------------------------------------------------------------------

local Chat = {}
API.chat = Chat

function Chat.tsay(target, msg)
	ulx.TSay(target, tostring(msg))
end

function Chat.error(target, msg)
	ulx.TSayError(target, tostring(msg))
end

function Chat.color(target, ...)
	ulx.TSayColor(target, ...)
end

function Chat.noPrefix(target, msg)
	ulx.TSayNoPrefix(target, tostring(msg))
end

function Chat.console(target, msg)
	ulx.Console(target, tostring(msg))
end

-------------------------------------------------------------------------------
-- Command engine
-------------------------------------------------------------------------------

local Commands = {}
API.commands = Commands

local ARG = {}
Commands.args = ARG

-- Argument types (identity tables)
ARG.PlayerArg = { isArgType = true }
ARG.PlayersArg = { isArgType = true }
ARG.StringArg = { isArgType = true }
ARG.NumArg = { isArgType = true }
ARG.BoolArg = { isArgType = true }
ARG.CallingPlayerArg = { isArgType = true, invisible = true }

-- Argument modifiers (placed as values inside the param spec table, or as boolean fields)
ARG.optional = {}
ARG.restrictToCompletes = {}
ARG.takeRestOfLine = {}
ARG.allowTimeString = {}
ARG.round = {}
ARG.ignoreCanTarget = {}
ARG.BaseArg = {}

Commands.byCategory = Commands.byCategory or {}
Commands.translatedCmds = {}
Commands.sayAliases = {}
Commands._consolePrefixes = {}

local function specHas(spec, marker)
	if spec[marker] == true then return true end
	for i = 1, #spec do
		if spec[i] == marker then return true end
	end
	return false
end

local function isOptionalSpec(spec)
	return specHas(spec, ARG.optional) or spec.optional == true
end

local function isTakeRestSpec(spec)
	return specHas(spec, ARG.takeRestOfLine) or spec.takeRestOfLine == true
end

local function isAllowTimeSpec(spec)
	return specHas(spec, ARG.allowTimeString) or spec.allowTimeString == true
end

local function isRoundSpec(spec)
	return specHas(spec, ARG.round) or spec.round == true
end

local function resolvePlayer(callingPly, token)
	if type(token) ~= "string" then return nil end
	local tok = trimStr(token)
	if tok == "" then return nil end
	if tok == "^" then return callingPly end
	if tok == "*" then return nil, "wildcard" end

	if tok:sub(1, 1) == "#" then
		local id = tok:sub(2)
		local target = getPlyByID(id)
		if target then return target end
		local num = tonumber(id)
		if num then
			local ent = Entity(num)
			if IsValid(ent) and ent:IsPlayer() then return ent end
		end
		return nil
	end

	local name = tok
	if name:sub(1, 1) == "@" then name = name:sub(2) end
	local lower = string.lower(name)
	local matches = {}

	for _, p in ipairs(player.GetAll()) do
		if IsValid(p) and p:IsPlayer() then
			local nick = p:Nick()
			if string.lower(nick) == lower then
				return p
			end
			if string.find(string.lower(nick), lower, 1, true) then
				matches[#matches + 1] = p
			end
		end
	end

	if #matches == 1 then return matches[1] end
	return nil
end

local function isPlayerEntity(ply)
	if not ply then return false end
	local tt = type(ply)
	if tt == "table" then
		if not ply.IsPlayer then return false end
	elseif tt ~= "Player" and tt ~= "Entity" then
		return false
	end
	if not IsValid(ply) then return false end
	return ply:IsPlayer() == true
end

local function splitAccessTag(tag)
	local pieces = {}
	if type(tag) ~= "string" or tag == "" or tag == "*" then return pieces end
	local pos, len = 1, #tag
	while pos <= len do
		local openPos = tag:find("<", pos, true)
		if not openPos then
			for word in string.gmatch(tag:sub(pos), "%S+") do pieces[#pieces + 1] = word end
			break
		end
		for word in string.gmatch(tag:sub(pos, openPos - 1), "%S+") do pieces[#pieces + 1] = word end
		local closePos = tag:find(">", openPos + 1, true)
		if not closePos then
			pieces[#pieces + 1] = tag:sub(openPos + 1)
			break
		end
		pieces[#pieces + 1] = tag:sub(openPos + 1, closePos - 1)
		pos = closePos + 1
	end
	return pieces
end

local function isTargetAllowed(callingPly, target, spec, accessRestriction)
	if not IsValid(target) or not IsValid(callingPly) then return true end

	local targetPattern, ignoreCanTarget = nil, false
	if type(spec) == "table" then
		targetPattern = spec.target
		ignoreCanTarget = spec.ignoreCanTarget == true
			or (ARG.ignoreCanTarget ~= nil and specHas(spec, ARG.ignoreCanTarget))
	elseif type(spec) == "string" then
		targetPattern = spec
	end

	local restriction = accessRestriction
	if type(restriction) == "string" and restriction ~= "" then
		if restriction:sub(1, 1) == "$" then
			ignoreCanTarget = true
			restriction = restriction:sub(2)
		end
		if restriction == "*" or restriction == "" then restriction = nil end
	else
		restriction = nil
	end

	local function patternBlocks(pattern)
		if type(pattern) ~= "string" or pattern == "" then return false end
		if UCL.PatternBlocksPlayer then
			return UCL.PatternBlocksPlayer(pattern, target, callingPly) == true
		end
		return UCL.PatternBlocksTarget(pattern, target, callingPly) == true
	end

	-- Command target patterns and access-tag restrictions also apply to self
	-- (e.g. target="!^") and to the local host.
	if patternBlocks(targetPattern) then return false end
	if patternBlocks(restriction) then return false end

	-- Self is always allowed by can_target; the local host bypasses can_target.
	if target == callingPly then return true end
	if UCL.IsOwner and UCL.IsOwner(callingPly) then return true end

	if not ignoreCanTarget then
		local callerGroup = UCL.GetUserGroup(callingPly)
		local groupPattern = UCL.GetGroupCanTarget(callerGroup)
		if groupPattern and UCL.PatternBlocksTarget(groupPattern, target, callingPly) then
			return false
		end
	end

	return true
end

local CommandMeta = {}
CommandMeta.__index = CommandMeta

function CommandMeta:addParam(spec)
	if type(spec) ~= "table" then
		error("addParam expects a table", 2)
	end
	if spec.type == nil and spec.isArgType then
		spec = { type = spec }
	end
	-- Mirror hash-style marker flags into array entries so legacy code using
	-- table.HasValue(spec, ULib.cmds.optional) (e.g. cl_hud) sees them too.
	local markers = { ARG.optional, ARG.restrictToCompletes, ARG.takeRestOfLine, ARG.allowTimeString, ARG.round, ARG.ignoreCanTarget }
	for m = 1, #markers do
		local marker = markers[m]
		if spec[marker] == true then
			local found = false
			for i = 1, #spec do
				if spec[i] == marker then found = true break end
			end
			if not found then spec[#spec + 1] = marker end
		end
	end
	self.args[#self.args + 1] = spec
	return self
end

function CommandMeta:defaultAccess(access)
	if CLIENT then return self end
	UCL.RegisterAccess(self.cmd, access, "Allows use of " .. self.cmd, "Command")
	if self.opposite ~= nil then
		UCL.RegisterAccess(self.opposite, access, "Allows use of " .. self.opposite, "Command")
	end
	self.default_access = access
	return self
end

function CommandMeta:help(helpStr)
	local text = tostring(helpStr or "")
	self.helpString = text
	self.helpStr = text
	return self
end

function CommandMeta:setCategory(category)
	local displayCategory = (API.cn and API.cn.category) and API.cn.category(category) or category
	self.category = displayCategory
	Commands.byCategory[displayCategory] = Commands.byCategory[displayCategory] or {}
	table.insert(Commands.byCategory[displayCategory], self)
	return self
end

function CommandMeta:getUsage()
	local parts = {}
	for _, spec in ipairs(self.args) do
		if not spec.invisible and not (spec.type and spec.type.invisible) then
			parts[#parts + 1] = "<" .. tostring(spec.hint or "arg") .. ">"
		end
	end
	return table.concat(parts, " ")
end

function CommandMeta:setOpposite(oppositeCmd, oppositeArgs, sayCmd, hideSay)
	self.opposite = oppositeCmd
	self.oppositeArgs = oppositeArgs or {}
	Commands.translatedCmds[string.lower(oppositeCmd)] = self

	local entryInfo = {
		cmdObj = self,
		invokedName = oppositeCmd,
		hideSay = hideSay,
		noSpace = self.noSpace,
	}
	if SERVER and sayCmd then
		local aliases = type(sayCmd) == "string" and { sayCmd } or sayCmd
		for i = 1, #aliases do
			local alias = string.lower(trimStr(aliases[i]))
			if alias ~= "" then
				Commands.sayAliases[alias] = entryInfo
			end
		end
	end

	Commands.ensureConsolePrefix(oppositeCmd)

	if self.default_access then
		UCL.RegisterAccess(oppositeCmd, self.default_access, "Allows use of " .. oppositeCmd, "Command")
	end
	return self
end

function CommandMeta:call(isOpposite, ...)
	if isOpposite then
		return self.callback(...)
	end
	return self.callback(...)
end

local function normalizeSayAliases(sayCmd)
	if type(sayCmd) == "string" then return { sayCmd } end
	if type(sayCmd) == "table" then return sayCmd end
	return {}
end

function Commands.new(category, commandName, callback, sayCmd, hideSay, noSpace, unsafe)
	local rawCategory = category or "unknown"
	local displayCategory = (API.cn and API.cn.category) and API.cn.category(rawCategory) or rawCategory
	local aliases = normalizeSayAliases(sayCmd)
	local cmdObj = setmetatable({
		cmd = commandName,
		category = displayCategory,
		rawCategory = rawCategory,
		callback = callback,
		args = { { type = ARG.CallingPlayerArg } },
		helpString = "",
		helpStr = "",
		say_cmd = (#aliases > 0) and aliases or nil,
		hide_say = hideSay,
		noSpace = noSpace,
		unsafe = unsafe,
	}, CommandMeta)

	Commands.translatedCmds[string.lower(commandName)] = cmdObj

	if SERVER then
		if #aliases > 0 then
			local entryInfo = {
				cmdObj = cmdObj,
				invokedName = commandName,
				hideSay = hideSay,
				noSpace = noSpace,
			}
			for i = 1, #aliases do
				local alias = string.lower(trimStr(aliases[i]))
				if alias ~= "" then
					Commands.sayAliases[alias] = entryInfo
				end
			end
		end
	end

	Commands.ensureConsolePrefix(commandName)

	-- ULX3 semantics: re-registering a command (e.g. a gamemode overriding "ulx mute")
	-- removes the previous registration from every category before adding the new one.
	local lowerName = string.lower(tostring(commandName))
	for cat, list in pairs(Commands.byCategory) do
		for i = #list, 1, -1 do
			local existing = list[i]
			if type(existing) == "table" and string.lower(tostring(existing.cmd or "")) == lowerName then
				table.remove(list, i)
			end
		end
	end

	Commands.byCategory[displayCategory] = Commands.byCategory[displayCategory] or {}
	Commands.byCategory[displayCategory][#Commands.byCategory[displayCategory] + 1] = cmdObj
	return cmdObj
end

function Commands.get(commandName)
	return Commands.translatedCmds[string.lower(tostring(commandName or ""))]
end

function Commands.addRaw(commandName, callback, opts)
	opts = opts or {}
	local cmdObj = {
		cmd = commandName,
		raw = true,
		callback = callback,
		args = {},
		opts = opts,
	}
	Commands.translatedCmds[string.lower(commandName)] = cmdObj

	if SERVER then
		local aliases = normalizeSayAliases(opts.sayCmd)
		local entryInfo = {
			cmdObj = cmdObj,
			invokedName = commandName,
			hideSay = opts.hideSay,
			noSpace = opts.noSpace,
		}
		for i = 1, #aliases do
			local alias = string.lower(trimStr(aliases[i]))
			if alias ~= "" then
				Commands.sayAliases[alias] = entryInfo
			end
		end
	end

	Commands.ensureConsolePrefix(commandName)
	return cmdObj
end

function Commands.ensureConsolePrefix(commandName)
	if not SERVER then return end
	if Commands._creatingRouter then return end
	local prefix = string.lower(tostring(commandName)):match("^(%S+)")
	if not prefix or Commands._consolePrefixes[prefix] then return end
	Commands._consolePrefixes[prefix] = true
	-- ulx4/net/console.lua registers the "ulx" root command on both realms with the
	-- full ULX3-style routed autocomplete (and handles "ulx menu"); a plain
	-- server-only dispatcher here would overwrite it on listen servers.
	if API.console and API.console._bridgePrefixes and API.console._bridgePrefixes[prefix] then return end
	if concommand and concommand.Add then
		concommand.Add(prefix, function(ply, commandWord, args)
			Commands.dispatchConsole(ply, commandWord, args)
		end, function(commandWord, args)
			return {}
		end, "ULX command")
	end
end

local function splitConsoleArgs(args)
	local argv = {}
	if type(args) == "table" then
		for i = 1, #args do argv[#argv + 1] = tostring(args[i]) end
	elseif type(args) == "string" then
		argv = Util.splitArgs(args)
	end
	return argv
end

-- Registers a standalone chat command (no console command / argument parser).
-- callback(ply, alias, argv, rawText)
function Commands.addSay(alias, callback, accessName, hideSay, noSpace)
	local lower = string.lower(trimStr(alias))
	local entryInfo = {
		invokedName = accessName or alias,
		hideSay = hideSay,
		noSpace = noSpace,
		rawSayCallback = callback,
		alias = alias,
	}
	Commands.sayAliases[lower] = entryInfo
	return entryInfo
end

function Commands.dispatchConsole(ply, commandFirstWord, args)
	local tokens = splitConsoleArgs(args)
	local name = string.lower(tostring(commandFirstWord or ""))
	local best = Commands.translatedCmds[name]
	local consumed = 0

	local maxCheck = math.min(#tokens, 5)
	for i = 1, maxCheck do
		local nextName = name .. " " .. string.lower(tostring(tokens[i]))
		if Commands.translatedCmds[nextName] then
			name = nextName
			best = Commands.translatedCmds[nextName]
			consumed = i
		else
			break
		end
	end

	if not best then
		return
	end

	local rest = {}
	for i = consumed + 1, #tokens do
		rest[#rest + 1] = tokens[i]
	end

	Commands.execute(ply, name, best, rest, false)
end

local function parseArgForType(callingPly, spec, argv, cursor, plyRestriction)
	local argType = spec.type
	local optional = isOptionalSpec(spec)
	local invisible = spec.invisible or (argType and argType.invisible)

	if argType == ARG.CallingPlayerArg then
		return true, callingPly, cursor
	end

	if argType == ARG.PlayersArg then
		local targets = {}
		local maxCount = tonumber(spec.max) or 999
		local startCursor = cursor

		if cursor <= #argv then
			local first = argv[cursor]
			if first == "*" then
				cursor = cursor + 1
				for _, p in ipairs(player.GetAll()) do
					if IsValid(p) and p:IsPlayer() and isTargetAllowed(callingPly, p, spec, plyRestriction) then
						targets[#targets + 1] = p
					end
				end
			else
				while cursor <= #argv and #targets < maxCount do
					local token = argv[cursor]
					local resolved = resolvePlayer(callingPly, token)
					if resolved then
						if not isTargetAllowed(callingPly, resolved, spec, plyRestriction) then
							return false, "target not permitted: " .. resolved:Nick(), cursor
						end
						targets[#targets + 1] = resolved
						cursor = cursor + 1
					else
						if #targets == 0 then
							if optional then break end
							return false, string.format("unknown player token: %s", tostring(token)), cursor
						end
						break
					end
				end
			end
		end

		if #targets == 0 then
			if optional then
				if type(spec.default) == "table" then
					targets = spec.default
				elseif type(spec.default) == "string" then
					local defTarget = resolvePlayer(callingPly, spec.default)
					if defTarget then targets = { defTarget } end
				elseif isPlayerEntity(callingPly) then
					targets = { callingPly }
				else
					targets = {}
				end
				if #targets == 0 and spec.default == nil then
					return false, "a target player is required", cursor
				end
			else
				return false, "no player argument supplied", cursor
			end
		end

		return true, targets, cursor
	end

	if argType == ARG.PlayerArg then
		local token = argv[cursor]
		local target

		if token ~= nil then
			local resolved, err = resolvePlayer(callingPly, token)
			if resolved then
				if not isTargetAllowed(callingPly, resolved, spec, plyRestriction) then
					return false, "You may not target " .. resolved:Nick() .. "!", cursor
				end
				target = resolved
				cursor = cursor + 1
			elseif not optional then
				return false, string.format("invalid player \"%s\" specified", tostring(token)), cursor
			end
		end

		if not target and optional then
			local def = spec.default
			if type(def) == "string" then
				if def == "^" then
					if isPlayerEntity(callingPly) then target = callingPly end
				else
					target = resolvePlayer(callingPly, def)
				end
			elseif isPlayerEntity(callingPly) then
				target = callingPly
			end
			if not target then
				return false, "a target player is required", cursor
			end
		end

		if not target and not optional then
			return false, "missing player argument", cursor
		end

		return true, target, cursor
	end

	if argType == ARG.NumArg then
		local token = argv[cursor]
		local num

		if token ~= nil then
			num = tonumber(token)
			if not num and isAllowTimeSpec(spec) then
				num = Util.stringTimeToMinutes(token)
			end
			if num == nil then
				if optional then
					num = tonumber(spec.default) or 0
				else
					return false, string.format("invalid numeric value: %s", tostring(token)), cursor
				end
			else
				cursor = cursor + 1
			end
		elseif optional then
			num = tonumber(spec.default) or 0
		else
			return false, "no number argument supplied", cursor
		end

		if isRoundSpec(spec) and num then
			num = math.floor(num + 0.5)
		end

		if spec.min and num < tonumber(spec.min) then
			return false, string.format("value below minimum %s", tostring(spec.min)), cursor
		end
		if spec.max and num > tonumber(spec.max) then
			return false, string.format("value above maximum %s", tostring(spec.max)), cursor
		end

		return true, num, cursor
	end

	if argType == ARG.BoolArg then
		local token = argv[cursor]
		local bool

		if token ~= nil then
			bool = Util.toBool(token)
			if bool ~= nil then
				cursor = cursor + 1
			elseif optional or invisible then
				bool = false
			else
				return false, string.format("invalid boolean value: %s", tostring(token)), cursor
			end
		elseif optional or invisible then
			if spec.default ~= nil then
				bool = spec.default and true or false
			else
				bool = false
			end
		else
			return false, "no boolean argument supplied", cursor
		end

		return true, bool, cursor
	end

	-- StringArg (default fallback)
	if isTakeRestSpec(spec) then
		if cursor <= #argv then
			local parts = {}
			for i = cursor, #argv do
				parts[#parts + 1] = argv[i]
			end
			cursor = #argv + 1
			local str = table.concat(parts, " ")
			if str:sub(1, 1) == '"' and str:sub(-1) == '"' and #str >= 2 then
				str = str:sub(2, -2)
			end
			return true, str, cursor
		elseif optional then
			return true, spec.default or "", cursor
		end
		return false, "no string argument supplied", cursor
	end

	local token = argv[cursor]
	if token ~= nil then
		cursor = cursor + 1
		return true, tostring(token), cursor
	elseif optional then
		return true, spec.default or "", cursor
	end
	return false, "missing string argument", cursor
end

function Commands.execute(callingPly, invokedName, cmdObj, argv, isSay)
	if not cmdObj then return end

	local accessName = invokedName
	local accessAllowed, accessTag
	if SERVER and not IsValid(callingPly) then
		accessAllowed = true
	else
		local okQuery, allowed, tag = pcall(UCL.Query, callingPly, accessName)
		accessAllowed = okQuery and allowed
		if okQuery then accessTag = tag end
	end

	if not accessAllowed then
		if IsValid(callingPly) then
			Chat.error(callingPly, "Permission denied for command use: " .. callingPly:Nick())
		end
		return false
	end

	if cmdObj.raw then
		local opts = cmdObj.opts or {}
		local prevConsole = ulx._consoleCommandActive
		if SERVER and not isPlayerEntity(callingPly) then ulx._consoleCommandActive = true end
		local ok, err = pcall(cmdObj.callback, callingPly, invokedName, argv)
		ulx._consoleCommandActive = prevConsole
		if not ok then
			Util.error("Command '" .. tostring(invokedName) .. "' error: " .. tostring(err))
		end
		return ok
	end

	local isOpposite = cmdObj.opposite ~= nil and string.lower(cmdObj.opposite) == string.lower(invokedName)
	local oppositeArgs = cmdObj.oppositeArgs

	local args = {}
	local cursor = 1
	local accessPieces = splitAccessTag(accessTag)
	local visibleArgNum = 0

	for i = 1, #cmdObj.args do
		local spec = cmdObj.args[i]
		local visible = not (spec.invisible or (spec.type and spec.type.invisible))
		if visible then visibleArgNum = visibleArgNum + 1 end
		if isOpposite and oppositeArgs and oppositeArgs[i] ~= nil then
			args[i] = oppositeArgs[i]
		else
			local plyRestriction = visible and accessPieces[visibleArgNum] or nil
			local ok, value, newCursor = parseArgForType(callingPly, spec, argv, cursor, plyRestriction)
			if not ok then
				if IsValid(callingPly) and isPlayerEntity(callingPly) then
					Chat.error(callingPly, string.format("Command \"%s\", argument #%d: %s", tostring(invokedName), i, tostring(value)))
				else
					Util.error(string.format("Command \"%s\", argument #%d: %s", tostring(invokedName), i, tostring(value)))
				end
				return false
			end
			args[i] = value
			cursor = newCursor
		end
	end

	callHook(API.hooks.CommandCalled, callingPly, invokedName, argv)

	local prevConsole = ulx._consoleCommandActive
	if SERVER and not isPlayerEntity(callingPly) then ulx._consoleCommandActive = true end
	local ok, err = pcall(cmdObj.callback, unpack(args, 1, #cmdObj.args))
	ulx._consoleCommandActive = prevConsole
	if not ok then
		Util.error("Command '" .. tostring(invokedName) .. "' error: " .. tostring(err))
		return false
	end

	callHook(API.hooks.PostTranslatedCommand, callingPly, invokedName, args)
	return true
end

-- Chat say-command routing (server only)
if SERVER and hook and hook.Add then
	hook.Add("PlayerSay", "ULX4_SayCommands", function(ply, text, teamChat)
		if type(text) ~= "string" then return end
		local lower = string.lower(text)

		local bestAlias
		local bestInfo
		for alias, info in pairs(Commands.sayAliases) do
			if lower:sub(1, #alias) == alias then
				local nextChar = lower:sub(#alias + 1, #alias + 1)
				if info.noSpace or nextChar == "" or nextChar == " " then
					if not bestAlias or #alias > #bestAlias then
						bestAlias = alias
						bestInfo = info
					end
				end
			end
		end

		if bestAlias and bestInfo then
			local restText = trimStr(text:sub(#bestAlias + 1))
			local argv = Util.splitArgs(restText)
			if bestInfo.rawSayCallback then
				local okQuery, allowed = pcall(UCL.Query, ply, bestInfo.invokedName)
				if okQuery and allowed then
					pcall(bestInfo.rawSayCallback, ply, bestAlias, argv, restText)
				end
			else
				Commands.execute(ply, bestInfo.invokedName, bestInfo.cmdObj, argv, true)
			end
			if bestInfo.hideSay then
				return ""
			end
		end
	end, HOOK_HIGH)
end
