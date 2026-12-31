--[[
	ULX 4 GUI (server-side)

	- Handles chat "!menu" / "!xgui" / "!ulxmenu" by telling the client to toggle the GUI
	- Serves UCL state (groups, access definitions, online players) to permitted players
	- Applies GUI group/user mutations with server-side permission checks:
		xgui_managegroups for groups/users management
		xgui_svsettings   for saving/reloading UCL

	Net protocol ("ulx4_gui"):
		S->C: WriteString("open")
		S->C: WriteString("data"); WriteTable(state); WriteString(noticeKey); WriteString(noticeText)
		C->S: WriteString("action"); WriteString(action); WriteTable(data)
]]

local GUI = ulx.GUI
local UCL = ulx.UCL
local NET = GUI.NET
local API = ulx4

-- Set while a GUI action is already sending its own state update so the global
-- UCLChanged hook does not queue a duplicate broadcast.
local suppressUCLBroadcast = false

util.AddNetworkString(NET)

local function ensureAuthed(ply)
	local uid = UCL.GetUniqueID(ply)
	if uid and not UCL.Authed[uid] then
		UCL.Probe(ply)
	end
end

local function hasAccess(ply, access)
	ensureAuthed(ply)
	local ok, allowed = pcall(UCL.Query, ply, access)
	return ok and allowed and true or false
end

local function canManage(ply)
	return hasAccess(ply, "xgui_managegroups")
end

local function canSettings(ply)
	return hasAccess(ply, "xgui_svsettings")
end

local function canMutes(ply)
	return hasAccess(ply, "xgui_managemutes")
end

local function sortedKeys(tbl)
	local keys = {}
	for key in pairs(tbl) do
		keys[#keys + 1] = key
	end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	return keys
end

local function buildState(ply)
	local manage = canManage(ply)
	local settings = canSettings(ply)
	local gameSettings = hasAccess(ply, "xgui_gmsettings")
	local showSettingsState = settings or gameSettings

	local state = {
		perms = {
			managegroups = manage,
			svsettings = settings,
			gmsettings = gameSettings,
			managemutes = canMutes(ply),
			managebans = hasAccess(ply, "xgui_managebans"),
			showmotd = hasAccess(ply, "ulx showmotd"),
			physgunplayer = hasAccess(ply, "ulx physgunplayer"),
		},
		groups = {},
		access = {},
		players = {},
		stats = {
			groups = 0,
			users = 0,
			version = tostring(ulx.VERSION or "4"),
		},
	}

	local groupCount = 0
	for _ in pairs(UCL.Groups) do groupCount = groupCount + 1 end
	local userCount = 0
	for _ in pairs(UCL.Users) do userCount = userCount + 1 end
	state.stats.groups = groupCount
	state.stats.users = userCount

	if showSettingsState and API and API.settings and API.settings.getState then
		state.settings = API.settings.getState()
	end

	if manage then
		-- Groups
		local groupNames = sortedKeys(UCL.Groups)
		for i = 1, #groupNames do
			local name = groupNames[i]
			local group = UCL.Groups[name]
			local allows = {}
			for access in pairs(group.Allows or {}) do
				allows[#allows + 1] = access
			end
			table.sort(allows)

			state.groups[#state.groups + 1] = {
				name = name,
				inherit = group.InheritFrom or "",
				can_target = group.CanTarget or "",
				can_target_locked = (UCL.CanTargetIsLocked and UCL.CanTargetIsLocked(name)) or false,
				allows = allows,
			}
		end

		-- Access definitions
		local accessNames = sortedKeys(UCL.AccessStrings)
		local translatedCmds = API and API.commands and API.commands.translatedCmds or nil
		for i = 1, #accessNames do
			local name = accessNames[i]
			local def = UCL.AccessStrings[name] or {}
			local category = def.Category or ""
			if category == "Command" then
				-- ULX3 XGUI: split command accesses by the command's category
				-- ("Cmds - <category>") instead of one flat "Command" group.
				local cmdObj = translatedCmds and translatedCmds[string.lower(tostring(name))]
				local cmdCategory = cmdObj and cmdObj.category
				if cmdCategory and cmdCategory ~= "" then
					category = "Cmds - " .. tostring(cmdCategory)
				else
					category = "_Uncategorized Cmds"
				end
			end
			state.access[#state.access + 1] = {
				name = name,
				category = category,
				description = def.Description or "",
			}
		end
	end

	-- Online players (including bots, matching ULX3 XGUI player lists).
	-- Always populated: the Commands tab needs target players even for admins
	-- who do not have xgui_managegroups.
	local viewerGroup = IsValid(ply) and UCL.GetUserGroup(ply) or nil
	local viewerCanTarget = viewerGroup and UCL.Groups[viewerGroup] and UCL.Groups[viewerGroup].CanTarget or nil
	local viewerIsOwner = IsValid(ply) and UCL.IsOwner and UCL.IsOwner(ply) or false
	local players = player.GetAll()
	for i = 1, #players do
		local target = players[i]
		if IsValid(target) and target:IsPlayer() then
			ensureAuthed(target)
			local isBot = false
			if target.IsBot then
				local okBot, botVal = pcall(target.IsBot, target)
				isBot = okBot and botVal == true
			end
			local id
			if isBot then
				local uid = nil
				if target.UserID then
					local okUid, value = pcall(target.UserID, target)
					if okUid then uid = value end
				end
				local idx = nil
				if target.EntIndex then
					local okIdx, value = pcall(target.EntIndex, target)
					if okIdx then idx = value end
				end
				id = "BOT" .. tostring(uid ~= nil and uid or idx or "")
			else
				id = target:SteamID()
				if not id or id == "" then
					id = target:UniqueID()
				end
			end
			local group = UCL.GetUserGroup(target)
			local entry = {
				id = id,
				name = target:Nick(),
				group = group,
				bot = isBot,
			}
			if IsValid(ply) and target == ply then entry.is_viewer = true end
			if not viewerIsOwner and viewerCanTarget and IsValid(ply) and target ~= ply and UCL.PatternBlocksTarget then
				local okBlock, blocked = pcall(UCL.PatternBlocksTarget, viewerCanTarget, target, ply)
				if okBlock and blocked then entry.can_target_blocked = true end
			end
			state.players[#state.players + 1] = entry
		end
	end

	table.sort(state.players, function(a, b)
		return string.lower(tostring(a.name)) < string.lower(tostring(b.name))
	end)

	return state
end

local function sendState(ply, noticeKey, noticeText)
	net.Start(NET)
	net.WriteString("data")
	net.WriteTable(buildState(ply))
	net.WriteString(noticeKey or "")
	net.WriteString(noticeText or "")
	net.Send(ply)
end

-- Lua's error() prepends "file.lua:line: "; strip it so players see a clean
-- denial/error message instead of an internal source location.
local function cleanErrorText(err)
	local text = tostring(err or "Unknown error")
	while true do
		local stripped = text:gsub("^[^\n]-%.lua:%d+:%s*", "", 1)
		if stripped == text then break end
		text = stripped
	end
	return text
end

-- GUI action errors (including anti-escalation denials) are shown in the GUI
-- and also sent to the player's chat bar as an error line.
local function sendActionError(ply, err)
	local message = cleanErrorText(err)
	sendState(ply, "error", message)
	if IsValid(ply) and API and API.chat and API.chat.error then
		pcall(API.chat.error, ply, message)
	end
end

-- Only players who actually opened/have the GUI state should receive state
-- updates (ULX3 XGUI only sent data to ready XGUI clients).
local stateViewers = setmetatable({}, { __mode = "k" })

-- Push state updates to other admins that may have the GUI open (keeps player
-- lists / groups / permissions fresh without reopening the panel).
local function broadcastState(noticeKey, noticeText, exclude)
	local recipients = (player.GetHumans and player.GetHumans()) or player.GetAll() or {}
	for i = 1, #recipients do
		local target = recipients[i]
		if IsValid(target) and target ~= exclude and stateViewers[target] and (canManage(target) or canSettings(target) or canMutes(target) or hasAccess(target, "xgui_gmsettings")) then
			sendState(target, noticeKey, noticeText)
		end
	end
end

local pendingStateBroadcast = nil
local stateBroadcastQueued = false
local function queueStateBroadcast(noticeKey, noticeText, exclude)
	pendingStateBroadcast = { noticeKey = noticeKey, noticeText = noticeText, exclude = exclude }
	if stateBroadcastQueued then return end
	stateBroadcastQueued = true
	local function flush()
		stateBroadcastQueued = false
		local pending = pendingStateBroadcast
		pendingStateBroadcast = nil
		if pending then broadcastState(pending.noticeKey, pending.noticeText, pending.exclude) end
	end
	if timer and timer.Simple then
		timer.Simple(0.2, flush)
	else
		flush()
	end
end

local function sendAccounts(ply)
	local list = {}
	for id, user in pairs(UCL.Users) do
		list[#list + 1] = {
			id = tostring(id),
			name = user.Name or "",
			group = user.Group or UCL.ACCESS_ALL,
		}
	end
	table.sort(list, function(a, b)
		local an = string.lower(a.name ~= "" and a.name or a.id)
		local bn = string.lower(b.name ~= "" and b.name or b.id)
		if an == bn then return string.lower(a.id) < string.lower(b.id) end
		return an < bn
	end)

	net.Start(NET)
	net.WriteString("accounts")
	net.WriteTable(list)
	net.Send(ply)
end

local function canBans(ply)
	return hasAccess(ply, "xgui_managebans")
end

local function specHasMarker(spec, marker)
	if spec[marker] == true then return true end
	for i = 1, #spec do
		if spec[i] == marker then return true end
	end
	return false
end

-- ULib.splitArgs(tag, "<", ">") for access tags: "<a,b> <c>" -> {"a,b", "c"}
-- (used for per-player StringArg restrictions, old XGUI ulx.getTagArgNum)
local function splitTagPieces(tag)
	local pieces = {}
	if type(tag) ~= "string" or tag == "" or tag == "*" then return pieces end
	local pos, len = 1, #tag
	while pos <= len do
		local openPos = tag:find("<", pos, true)
		if not openPos then
			for word in string.gmatch(tag:sub(pos), "%S+") do pieces[#pieces + 1] = word end
			break
		end
		local before = tag:sub(pos, openPos - 1)
		for word in string.gmatch(before, "%S+") do pieces[#pieces + 1] = word end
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

local function splitCommaList(str)
	local out = {}
	if type(str) ~= "string" or str == "" then return out end
	for piece in string.gmatch(str, "[^,]+") do
		piece = piece:gsub("^%s+", ""):gsub("%s+$", "")
		if piece ~= "" then out[#out + 1] = piece end
	end
	return out
end

local CMD_CHUNK_BYTES = 14000
local commandSession = 0
local commandJobs = setmetatable({}, { __mode = "k" })

local function estimateSize(value, seen)
	local tv = type(value)
	if tv == "string" then return #value + 3 end
	if tv == "number" then return 8 end
	if tv == "boolean" then return 2 end
	if tv ~= "table" then return 0 end
	if seen[value] then return 0 end
	seen[value] = true
	local size = 4
	for k, v in pairs(value) do
		if type(k) == "string" then size = size + #k + 3 else size = size + 4 end
		size = size + estimateSize(v, seen)
	end
	return size
end

local function splitCommandsChunks(list)
	local chunks = {}
	local current, currentSize = {}, 0
	for i = 1, #list do
		local item = list[i]
		local itemSize = estimateSize(item, {})
		if #current > 0 and currentSize + itemSize > CMD_CHUNK_BYTES then
			chunks[#chunks + 1] = current
			current = {}
			currentSize = 0
		end
		current[#current + 1] = item
		currentSize = currentSize + itemSize
	end
	if #current > 0 or #chunks == 0 then chunks[#chunks + 1] = current end
	return chunks
end

local function sendCommands(ply)
	local active = commandJobs[ply]
	if active then
		active.pending = true
		return
	end
	local list = {}
	local cmds = ulx4 and ulx4.commands
	if cmds and type(cmds.translatedCmds) == "table" then
		local ARGS = cmds.args or {}
		local seenObj = {}
		for invokedName, cmdObj in pairs(cmds.translatedCmds) do
			if type(cmdObj) == "table" and not cmdObj.raw and type(cmdObj.callback) == "function" then
				local lower = string.lower(tostring(invokedName))
				local isOppositeEntry = cmdObj.opposite and string.lower(tostring(cmdObj.opposite)) == lower
				if not isOppositeEntry and not seenObj[cmdObj] then
					local ok, allowed, accessTag = pcall(UCL.Query, ply, lower)
					if ok and allowed then
						seenObj[cmdObj] = true
						local params = {}
						local argsList = cmdObj.args or {}
						local tagPieces = splitTagPieces(type(accessTag) == "string" and accessTag or nil)
						local visibleArgNum = 0
						for i = 2, #argsList do
							local spec = argsList[i]
							local argType = spec.type
							local invisible = spec.invisible or (argType and argType.invisible) == true
							if argType ~= ARGS.CallingPlayerArg and not invisible then
								visibleArgNum = visibleArgNum + 1
								local t = "string"
								if argType == ARGS.PlayerArg then t = "player"
								elseif argType == ARGS.PlayersArg then t = "players"
								elseif argType == ARGS.NumArg then t = "num"
								elseif argType == ARGS.BoolArg then t = "bool"
								elseif argType == ARGS.StringArg then t = "string" end

								local completes
								if type(spec.completes) == "table" then
									local listOut = {}
									for j = 1, #spec.completes do
										local v = spec.completes[j]
										if type(v) == "string" and v ~= "" and v ~= "--*" then
											listOut[#listOut + 1] = v
										end
									end
									if #listOut > 0 then completes = listOut end
								end

								local restrictToCompletes = specHasMarker(spec, ARGS.restrictToCompletes) or spec.restrictToCompletes == true
								local playerLevelRestriction = false
								if t == "string" then
									local plyRestriction = tagPieces[visibleArgNum]
									if type(plyRestriction) == "string" and plyRestriction ~= "" and plyRestriction ~= "*" then
										playerLevelRestriction = true
										local restricted = splitCommaList(plyRestriction)
										if type(completes) ~= "table" or #completes == 0 or not restrictToCompletes then
											completes = (#restricted > 0) and restricted or nil
										else
											local allowedSet = {}
											for j = 1, #restricted do allowedSet[restricted[j]] = true end
											local narrowed = {}
											for j = 1, #completes do
												if allowedSet[completes[j]] then narrowed[#narrowed + 1] = completes[j] end
											end
											completes = (#narrowed > 0) and narrowed or nil
										end
									end
								end

								local paramOut = { type = t }
								if t == "player" or t == "players" then
									if type(spec.target) == "string" and spec.target ~= "" then paramOut.target = spec.target end
									if spec.ignoreCanTarget == true or (ARGS.ignoreCanTarget ~= nil and specHasMarker(spec, ARGS.ignoreCanTarget)) then
										paramOut.ignoreCanTarget = true
									end
									local plyRestriction = tagPieces[visibleArgNum]
									if type(plyRestriction) == "string" and plyRestriction ~= "" and plyRestriction ~= "*" then
										paramOut.restriction = plyRestriction
									end
								end
								local hint = tostring(spec.hint or "")
								if hint ~= "" then paramOut.hint = hint end
								if specHasMarker(spec, ARGS.optional) or spec.optional == true then paramOut.optional = true end
								if specHasMarker(spec, ARGS.takeRestOfLine) or spec.takeRestOfLine == true then paramOut.takeRest = true end
								if spec.default ~= nil then paramOut.default = tostring(spec.default) end
								local min = tonumber(spec.min)
								if min ~= nil then paramOut.min = min end
								local max = tonumber(spec.max)
								if max ~= nil then paramOut.max = max end
								if completes ~= nil then paramOut.completes = completes end
								if restrictToCompletes or playerLevelRestriction then paramOut.restrictToCompletes = true end
								params[#params + 1] = paramOut
							end
						end
						local oppositeName
						if cmdObj.opposite then
							local okOpp, allowedOpp = pcall(UCL.Query, ply, string.lower(tostring(cmdObj.opposite)))
							if okOpp and allowedOpp then oppositeName = tostring(cmdObj.opposite) end
						end
						local cat = cmdObj.category
						if not cat or cat == "" then cat = "Uncategorized" end
						local entry = {
							name = lower,
							cmd = tostring(cmdObj.cmd or lower),
							category = tostring(cat),
							params = params,
						}
						local helpText = tostring(cmdObj.helpString or "")
						if helpText ~= "" then entry.help = helpText end
						if oppositeName then entry.opposite = oppositeName end
						list[#list + 1] = entry
					end
				end
			end
		end
	end
	table.sort(list, function(a, b)
		local ca, cb = string.lower(a.category), string.lower(b.category)
		if ca == cb then return string.lower(a.name) < string.lower(b.name) end
		return ca < cb
	end)

	if estimateSize(list, {}) <= CMD_CHUNK_BYTES then
		net.Start(NET)
		net.WriteString("commands")
		net.WriteTable(list)
		net.Send(ply)
		return
	end

	commandSession = (commandSession % 65535) + 1
	commandJobs[ply] = {
		chunks = splitCommandsChunks(list),
		index = 1,
		session = commandSession,
		pending = false,
	}
end

-- ULX3-style queued delivery: send one commands chunk per tick per player.
local function pumpCommandJobs()
	local pendingAfter = {}
	for target, job in pairs(commandJobs) do
		if not IsValid(target) or not target:IsPlayer() then
			commandJobs[target] = nil
		else
			local chunk = job.chunks[job.index]
			if chunk then
				net.Start(NET)
				net.WriteString("commands_chunk")
				net.WriteUInt(job.session, 16)
				net.WriteUInt(job.index, 16)
				net.WriteUInt(#job.chunks, 16)
				net.WriteTable(chunk)
				net.Send(target)
				job.index = job.index + 1
			else
				commandJobs[target] = nil
				if job.pending then pendingAfter[#pendingAfter + 1] = target end
			end
		end
	end
	for i = 1, #pendingAfter do sendCommands(pendingAfter[i]) end
end

if hook and hook.Add then
	hook.Add("Think", "ULX4_GUI_CommandsPump", function()
		if next(commandJobs) == nil then return end
		pumpCommandJobs()
	end)
end

local function getServerMapList()
	local out = {}
	local seen = {}
	if file and file.Find then
		local maps = file.Find("maps/*.bsp", "GAME") or {}
		for i = 1, #maps do
			local name = tostring(maps[i]):gsub("%.bsp$", "")
			if name ~= "" and not seen[name] then
				seen[name] = true
				out[#out + 1] = name
			end
		end
	end
	table.sort(out)
	return out
end

local function getServerGamemodes()
	local out = {}
	if file and file.Find then
		local ok, _, dirs = pcall(file.Find, "gamemodes/*", "GAME")
		if ok and type(dirs) == "table" then
			for i = 1, #dirs do
				if type(dirs[i]) == "string" and dirs[i] ~= "" then out[#out + 1] = dirs[i] end
			end
		end
	end
	table.sort(out)
	return out
end

local function sendMaps(ply)
	local maps = getServerMapList()
	local votemaps = {}
	local gUlx = rawget(_G, "ulx")
	if gUlx and type(gUlx.votemaps) == "table" then
		for k, v in pairs(gUlx.votemaps) do
			if type(v) == "string" then votemaps[#votemaps + 1] = v
			elseif type(k) == "string" then votemaps[#votemaps + 1] = k end
		end
	end
	local nextlevel = ""
	local cv = GetConVar and GetConVar("nextlevel")
	if cv and cv.GetString then
		local ok, val = pcall(cv.GetString, cv)
		if ok and val then nextlevel = val end
	end
	local curGamemode = ""
	if engine and engine.ActiveGamemode then
		local ok, val = pcall(engine.ActiveGamemode)
		if ok and val then curGamemode = val end
	end

	net.Start(NET)
	net.WriteString("maps")
	net.WriteTable({
		maps = maps,
		votemaps = votemaps,
		gamemodes = getServerGamemodes(),
		current = (game and game.GetMap and game.GetMap()) or "",
		nextlevel = nextlevel,
		current_gamemode = curGamemode,
		can_change = hasAccess(ply, "ulx map"),
	})
	net.Send(ply)
end

local function sendBans(ply)
	local can = canBans(ply)
	local list = {}
	if can and ulx4 and ulx4.bans and type(ulx4.bans.list) == "table" then
		for steamID, data in pairs(ulx4.bans.list) do
			list[#list + 1] = {
				steamID = tostring(steamID),
				name = data.name or "",
				admin = data.admin or "",
				reason = data.reason or "",
				time = tonumber(data.time) or 0,
				unban = tonumber(data.unban) or 0,
				modified_admin = data.modified_admin or "",
				modified_time = tonumber(data.modified_time) or 0,
			}
		end
		table.sort(list, function(a, b) return (a.time or 0) > (b.time or 0) end)
	end

	net.Start(NET)
	net.WriteString("bans")
	net.WriteTable({ can_manage = can, bans = list })
	net.Send(ply)
end

local function sendMutes(ply)
	local can = canMutes(ply)
	local list = {}
	if can and API and API.mutes and API.mutes.list then
		local ok, result = pcall(API.mutes.list)
		if ok and type(result) == "table" then list = result end
	end

	net.Start(NET)
	net.WriteString("mutes")
	net.WriteTable({ can_manage = can, mutes = list })
	net.Send(ply)
end

local function broadcastMutes(exclude)
	local recipients = (player.GetHumans and player.GetHumans()) or player.GetAll() or {}
	for i = 1, #recipients do
		local target = recipients[i]
		if IsValid(target) and target ~= exclude and canMutes(target) then
			sendMutes(target)
		end
	end
end

local function applyMapAction(ply, action, data)
	if not hasAccess(ply, "ulx map") then return "no_permission" end

	local maps = getServerMapList()
	local function mapExists(name)
		for i = 1, #maps do
			if maps[i] == name then return true end
		end
		return false
	end

	if action == "change_map" then
		local map = tostring(data.map or "")
		if map == "" or not mapExists(map) then error("Invalid map: " .. map) end
		local gm = tostring(data.gamemode or "")
		if gm ~= "" and not gm:match("^[%w_]+$") then error("Invalid gamemode") end
		if gm ~= "" then game.ConsoleCommand("gamemode " .. gm .. "\n") end
		game.ConsoleCommand("changelevel " .. map .. "\n")
		return "map_changed"

	elseif action == "set_nextlevel" then
		local map = tostring(data.map or "")
		if map ~= "" and not mapExists(map) then error("Invalid map: " .. map) end
		if game and game.ConsoleCommand then
			game.ConsoleCommand("nextlevel \"" .. map .. "\"\n")
		end
		return "saved"
	end
	return "saved"
end

-------------------------------------------------------------------------------
-- Anti-escalation (防越权) helpers
-------------------------------------------------------------------------------

local function isSuperPly(ply)
	return UCL.IsOwner(ply) or UCL.IsSuperAdmin(ply)
end

local function lookupOnlineByID(id)
	id = tostring(id or "")
	local upper = string.upper(id)
	local players = player.GetAll() or {}
	for i = 1, #players do
		local p = players[i]
		if IsValid(p) then
			local sid = p.SteamID and p:SteamID() or ""
			local uid = p.UniqueID and p:UniqueID() or ""
			local botID = nil
			if p.UserID then
				local okUid, value = pcall(p.UserID, p)
				if okUid and value ~= nil then botID = "BOT" .. tostring(value) end
			end
			if sid ~= "" and (sid == id or string.upper(sid) == upper) then return p end
			if uid ~= "" and uid == id then return p end
			if botID and (botID == id or string.upper(botID) == upper) then return p end
		end
	end
	return nil
end

local function lookupUserGroupByID(id)
	local p = lookupOnlineByID(id)
	if p then return UCL.GetUserGroup(p), p end
	id = tostring(id or "")
	local upper = string.upper(id)
	local user = UCL.Users[id] or UCL.Users[upper]
	if user then return user.Group or UCL.ACCESS_ALL, nil end
	return nil, nil
end

local function pgIsBypass(group)
	if ulx and ulx.pgIsBypass then return ulx.pgIsBypass(group) end
	return group == "developer" or group == "superadmin"
end

local function pgCanControlGroup(callerGroup, targetGroup)
	if ulx and ulx.pgCanControlGroup then return ulx.pgCanControlGroup(callerGroup, targetGroup) end
	if not callerGroup or not targetGroup then return false end
	if pgIsBypass(callerGroup) then return true end
	if targetGroup == "developer" then return false end
	return UCL.GroupInheritsGroup(targetGroup, callerGroup) or targetGroup == callerGroup
end

local function pgCanAddUserGroup(callerGroup, targetGroup)
	if ulx and ulx.pgCanAddUserGroup then return ulx.pgCanAddUserGroup(callerGroup, targetGroup) end
	if not targetGroup or targetGroup == "" or not UCL.Groups[targetGroup] then return false end
	if targetGroup == "developer" then
		local pattern = UCL.GetGroupCanTarget and UCL.GetGroupCanTarget(callerGroup) or nil
		return not (pattern and UCL.PatternBlocksGroup(pattern, targetGroup, nil))
	end
	if pgIsBypass(callerGroup) then return true end
	return pgCanControlGroup(callerGroup, targetGroup)
end

local function pgCanEditGroupAccess(ply, groupName, access, isGrant)
	if ulx and ulx.pgCanEditGroupAccess then
		return ulx.pgCanEditGroupAccess(ply, groupName, access, isGrant)
	end
	if not IsValid(ply) then return true end
	local callerGroup = UCL.GetUserGroup(ply)
	if not callerGroup or not UCL.Groups[callerGroup] then return false, "权限组无效" end
	if not UCL.Groups[groupName] then return false, "指定的权限组不存在" end
	if pgIsBypass(callerGroup) then return true end
	if not pgCanControlGroup(callerGroup, groupName) then
		return false, "该权限组高于自身级别或位于 can_target 限制内，无法编辑"
	end
	if groupName == callerGroup and isGrant and not pgIsBypass(callerGroup) then
		return false, "对自己所在的权限组只能撤销权限，不能添加"
	end
	local ok, allowed = pcall(UCL.Query, ply, access)
	if not ok or not allowed then
		return false, "你尚未持有这项权限，无法对它进行授权或撤销"
	end
	return true
end

local function isPrivilegedPly(ply)
	return not IsValid(ply) or (UCL.IsOwner and UCL.IsOwner(ply))
end

local function guardAssignUserGroup(ply, id, groupName)
	if not UCL.Groups[groupName] then error("权限组无效：" .. tostring(groupName)) end
	if isPrivilegedPly(ply) then return end
	local callerGroup = UCL.GetUserGroup(ply)
	if not pgCanAddUserGroup(callerGroup, groupName) then
		error("你不能将玩家分配到高于自身级别、受保护或位于 can_target 限制内的权限组")
	end
	local curGroup = lookupUserGroupByID(id) or UCL.ACCESS_ALL
	if not pgCanControlGroup(callerGroup, curGroup) then
		error("你不能操作级别高于自身或受保护的玩家")
	end
end

local function guardRemoveUserID(ply, id)
	if isPrivilegedPly(ply) then return end
	local callerGroup = UCL.GetUserGroup(ply)
	local curGroup = lookupUserGroupByID(id) or UCL.ACCESS_ALL
	if not pgCanControlGroup(callerGroup, curGroup) then
		error("你不能移除级别高于自身或受保护玩家的权限")
	end
end

local function guardCanManageGroup(ply, groupName)
	if not UCL.Groups[groupName] then error("该权限组不存在") end
	if isPrivilegedPly(ply) then return end
	local callerGroup = UCL.GetUserGroup(ply)
	if not pgCanControlGroup(callerGroup, groupName) then
		error("该权限组高于自身级别或位于 can_target 限制内，无法修改")
	end
end

local function protectedGroupsFor(ply)
	local callerGroup = UCL.GetUserGroup(ply)
	local protected = {}
	for name in pairs(UCL.Groups) do
		if name == callerGroup or UCL.GroupInheritsGroup(name, callerGroup) then
			protected[#protected + 1] = name
		end
	end
	table.sort(protected)
	return protected
end

local function guardCanTargetPattern(ply, pattern)
	if isSuperPly(ply) then return end
	if not pattern or pattern == "" or pattern == "*" then
		error("你不能解除自身的 can_target 保护限制")
	end
	local protected = protectedGroupsFor(ply)
	for i = 1, #protected do
		if not UCL.PatternBlocksGroup(pattern, protected[i], nil) then
			error("can_target 必须排除不低于自身级别的权限组：" .. protected[i])
		end
	end
end

local function guardCanTargetLock(groupName, value)
	if not (UCL.CanTargetIsLocked and UCL.CanTargetIsLocked(groupName)) then return end
	local locked = UCL.GetCanTargetLock(groupName)
	local requested = value
	if requested == "" or requested == "*" then requested = nil end
	local same = (requested == locked) or (locked == "*" and requested == nil)
	if not same then
		error("该权限组的 can_target 已受还原点保护，无法改动")
	end
end

local function safeDefaultCanTarget(ply)
	local protected = protectedGroupsFor(ply)
	local parts = {}
	for i = 1, #protected do parts[#parts + 1] = "!%" .. protected[i] end
	return table.concat(parts, ",")
end

local function applyBanAction(ply, action, data)
	if not canBans(ply) then return "no_permission" end
	if not (ulx4 and ulx4.bans) then error("封禁系统不可用") end

	local targetGroup = lookupUserGroupByID(tostring(data.steamid or ""))
	if targetGroup and not isSuperPly(ply) and not UCL.CanManageGroup(ply, targetGroup) then
		error("你不能封禁或解封该权限组的玩家：" .. targetGroup)
	end

	if action == "remove_ban" then
		local steamid = string.Trim(tostring(data.steamid or ""))
		if steamid == "" then error("SteamID 不能为空") end
		ulx4.bans.unban(steamid, ply)
		return "ban_removed"

	elseif action == "add_ban" or action == "update_ban" then
		local steamid = string.Trim(tostring(data.steamid or ""))
		if steamid == "" then error("SteamID 不能为空") end
		if string.upper(steamid:sub(1, 6)) == "STEAM_" then steamid = string.upper(steamid) end
		if not ulx4.util.isValidSteamID(steamid) then error("SteamID 无效：" .. steamid) end
		local minutes = tonumber(data.minutes) or 0
		if minutes < 0 then minutes = 0 end
		local reason = string.Trim(tostring(data.reason or ""))
		if reason == "" then reason = nil end
		local name = string.Trim(tostring(data.name or ""))
		if name == "" then name = nil end
		ulx4.bans.add(steamid, minutes, reason, name, ply)
		return action == "update_ban" and "ban_updated" or "ban_added"
	end
	return "saved"
end

local function applyCommandAction(ply, data)
	local name = string.lower(string.Trim(tostring(data.name or "")))
	if name == "" then error("命令名称不能为空") end
	local cmds = ulx4 and ulx4.commands
	local cmdObj = cmds and cmds.translatedCmds and cmds.translatedCmds[name]
	if not cmdObj then error("未知命令：" .. name) end
	local argv = {}
	if type(data.argv) == "table" then
		for i = 1, #data.argv do argv[#argv + 1] = tostring(data.argv[i]) end
	end
	local ok, result = pcall(cmds.execute, ply, name, cmdObj, argv)
	if not ok then error(result) end
	return result and true or false
end

local function findUserKey(id)
	id = tostring(id or "")
	if UCL.Users[id] then return id end
	local upper = string.upper(id)
	if UCL.Users[upper] then return upper end
	for key in pairs(UCL.Users) do
		if string.upper(key) == upper then return key end
	end
	return nil
end

local function findOnlinePlayerByID(id)
	local players = player.GetAll() or {}
	for i = 1, #players do
		local target = players[i]
		if IsValid(target) then
			local steamID = target:SteamID()
			local uniqueID = target:UniqueID()
			local steam64
			if target.SteamID64 then
				local ok, value = pcall(target.SteamID64, target)
				if ok then steam64 = value end
			end
			local ip = target:IPAddress()
			local bareIP = ip and ip:match("^([^:]+)") or nil
			local botID = nil
			if target.UserID then
				local okUid, value = pcall(target.UserID, target)
				if okUid and value ~= nil then botID = "BOT" .. tostring(value) end
			end
			local candidates = { steamID, uniqueID, steam64, ip, bareIP, botID }
			for c = 1, #candidates do
				local candidate = candidates[c]
				if candidate and candidate ~= "" and (candidate == id or string.lower(candidate) == string.lower(id)) then
					return target
				end
			end
		end
	end
	return nil
end

local function applyAction(ply, action, data)
	local noticeKey = "saved"
	local noticeText = ""

	local ok, err = pcall(function()
		if action == "group_add" then
			local name = string.Trim(tostring(data.name or ""))
			if name == "" then error("权限组名称不能为空") end
			if UCL.Groups[name] then error("该权限组已经存在") end
			local inherit = tostring(data.inherit or "")
			if inherit == "" then inherit = "user" end
			if not UCL.Groups[inherit] then error("指定的继承权限组不存在") end
			if not isPrivilegedPly(ply) then
				local callerGroup = UCL.GetUserGroup(ply)
				if (inherit == "developer" and not pgIsBypass(callerGroup)) or not pgCanControlGroup(callerGroup, inherit) then
					error("你不能创建继承自高于自身级别或位于 can_target 限制内权限组的新组")
				end
			end
			local canTarget = string.Trim(tostring(data.can_target or ""))
			if canTarget == "*" then canTarget = "" end
			guardCanTargetLock(name, canTarget)
			if not isSuperPly(ply) then
				if canTarget == "" then
					canTarget = safeDefaultCanTarget(ply)
				else
					guardCanTargetPattern(ply, canTarget)
				end
			end
			API.ucl.addGroup(name, nil, inherit)
			if canTarget ~= "" and canTarget ~= "*" then
				if API and API.ucl and API.ucl.setGroupCanTarget then
					API.ucl.setGroupCanTarget(name, canTarget)
				else
					UCL.SetGroupCanTarget(name, canTarget)
				end
			end
			noticeKey = "group_added"

		elseif action == "group_remove" then
			local groupName = string.Trim(tostring(data.name or ""))
			if not UCL.Groups[groupName] then error("该权限组不存在") end
			if groupName == UCL.ACCESS_ALL then error("这个权限组不能删除") end
			if not isPrivilegedPly(ply) then
				local callerGroup = UCL.GetUserGroup(ply)
				if groupName == "developer" and not pgIsBypass(callerGroup) then
					error("developer 是受保护的权限组，无法删除")
				end
				if not pgCanControlGroup(callerGroup, groupName) then
					error("该权限组高于自身级别或位于 can_target 限制内，无法删除")
				end
				if groupName == callerGroup and not pgIsBypass(callerGroup) then
					error("无法删除自己所在的权限组")
				end
			end
			API.ucl.removeGroup(groupName)
			noticeKey = "group_removed"

		elseif action == "group_rename" then
			local oldName = string.Trim(tostring(data.old or ""))
			local newName = string.Trim(tostring(data.new or ""))
			if newName == "" then error("权限组名称不能为空") end
			if not UCL.Groups[oldName] then error("该权限组不存在") end
			if oldName == UCL.ACCESS_ALL then error("根权限组不能重命名") end
			if UCL.Groups[newName] then error("目标权限组名称已被占用") end
			if not isPrivilegedPly(ply) then
				local callerGroup = UCL.GetUserGroup(ply)
				if not pgCanControlGroup(callerGroup, oldName) then
					error("该权限组高于自身级别或位于 can_target 限制内，无法重命名")
				end
				if oldName == callerGroup and not pgIsBypass(callerGroup) then
					error("无法重命名自己所在的权限组")
				end
			end
			API.ucl.renameGroup(oldName, newName)
			noticeKey = "group_renamed"

		elseif action == "group_allow" then
			local groupName = tostring(data.group or "")
			local access = tostring(data.access or "")
			if not UCL.Groups[groupName] then error("该权限组不存在") end
			if access == "" then error("未指定权限项。") end
			local pgok, pgerr = pgCanEditGroupAccess(ply, groupName, access, true)
			if not pgok then error(pgerr or "你没有权限修改该权限组的这项权限") end
			API.ucl.groupAllow(groupName, access)
			noticeKey = "group_updated"

		elseif action == "group_revoke" then
			local groupName = tostring(data.group or "")
			local access = tostring(data.access or "")
			if not UCL.Groups[groupName] then error("该权限组不存在") end
			if access == "" then error("未指定权限项。") end
			local pgok, pgerr = pgCanEditGroupAccess(ply, groupName, access, false)
			if not pgok then error(pgerr or "你没有权限修改该权限组的这项权限") end
			API.ucl.groupAllow(groupName, access, true)
			noticeKey = "group_updated"

		elseif action == "group_setinherit" then
			local groupName = tostring(data.group or "")
			local inherit = tostring(data.inherit or "")
			if not UCL.Groups[groupName] then error("该权限组不存在") end
			if inherit == "" or not UCL.Groups[inherit] then error("指定的继承权限组不存在") end
			if not isPrivilegedPly(ply) then
				local callerGroup = UCL.GetUserGroup(ply)
				if not pgCanControlGroup(callerGroup, groupName) then
					error("不能修改该权限组的继承（高于自身级别或位于 can_target 限制内）")
				end
				if (inherit == "developer" and not pgIsBypass(callerGroup)) or not pgCanControlGroup(callerGroup, inherit) then
					error("不能继承高于自身级别或位于 can_target 限制内的权限组")
				end
				if groupName == callerGroup and not pgIsBypass(callerGroup) then
					error("无法修改自己所在权限组的继承")
				end
			end
			API.ucl.setGroupInheritance(groupName, inherit)
			noticeKey = "group_updated"

		elseif action == "group_setcantarget" then
			local groupName = tostring(data.group or "")
			local value = string.Trim(tostring(data.can_target or ""))
			if value == "" or value == "*" then value = nil end
			if not UCL.Groups[groupName] then error("该权限组不存在") end
			if UCL.CanTargetIsLocked and UCL.CanTargetIsLocked(groupName) then
				local locked = UCL.GetCanTargetLock(groupName)
				local requested = value or "*"
				if requested ~= locked then
					error("该权限组的 can_target 已受还原点保护，无法改动")
				end
				noticeKey = "group_updated"
				return
			end
			if not isPrivilegedPly(ply) then
				local callerGroup = UCL.GetUserGroup(ply)
				if not pgCanControlGroup(callerGroup, groupName) then
					error("你不能修改级别高于自身、受保护或位于 can_target 限制内的权限组")
				end
				if groupName == callerGroup and not pgIsBypass(callerGroup) then
					error("无法修改自己所在权限组的 can_target")
				end
			end
			guardCanTargetPattern(ply, value)
			API.ucl.setGroupCanTarget(groupName, value)
			noticeKey = "group_updated"

		elseif action == "user_setgroup" then
			local id = tostring(data.id or "")
			local groupName = tostring(data.group or "")
			guardAssignUserGroup(ply, id, groupName)

			local target = findOnlinePlayerByID(id)
			local key = findUserKey(id)
			if not key and target then
				local sid = target:SteamID()
				if sid and sid ~= "" then key = findUserKey(sid) end
				if not key then key = findUserKey(target:UniqueID()) end
			end

			local oldGroup
			if key and UCL.Users[key] then oldGroup = UCL.Users[key].Group end
			if not oldGroup and target then oldGroup = UCL.GetUserGroup(target) end

			local user
			if key then
				user = UCL.Users[key]
				user.Group = groupName
				if target then user.Name = target:Nick() end
			else
				local newKey = id
				if target then
					local sid = target:SteamID()
					if sid and sid ~= "" then newKey = sid end
				end
				newKey = string.upper(newKey)
				user = UCL.NewUser(newKey, groupName, target and target:Nick() or nil)
				UCL.Users[newKey] = user
				key = newKey
			end
			UCL.SaveUsers()

			if target then
				UCL.Authed[UCL.GetUniqueID(target)] = user
				if target.SetUserGroup then
					local ok, err = pcall(function() target:SetUserGroup(groupName) end)
					if not ok then ErrorNoHalt("[ULX4] SetUserGroup error: " .. tostring(err) .. "\n") end
				end
			end
			if API.cami and API.cami.signalUserGroupChanged then
				local prevGroup = oldGroup or UCL.ACCESS_ALL
				if prevGroup ~= groupName then
					API.cami.signalUserGroupChanged(target or key or id, prevGroup, groupName)
				end
			end
			noticeKey = "user_updated"

		elseif action == "user_addid" then
			local id = string.Trim(tostring(data.id or ""))
			local groupName = tostring(data.group or "")
			if id == "" then error("用户 ID 不能为空") end
			if string.upper(id:sub(1, 6)) == "STEAM_" then id = string.upper(id) end
			guardAssignUserGroup(ply, id, groupName)

			local target = findOnlinePlayerByID(id)
			local key = findUserKey(id)
			if not key and target then
				local sid = target:SteamID()
				if sid and sid ~= "" then key = findUserKey(sid) end
				if not key then key = findUserKey(target:UniqueID()) end
			end
			if target and not key then
				local sid = target:SteamID()
				if sid and sid ~= "" then id = sid end
			end

			local oldGroup
			if key and UCL.Users[key] then oldGroup = UCL.Users[key].Group end
			if not oldGroup and target then oldGroup = UCL.GetUserGroup(target) end

			local user = key and UCL.Users[key] or nil
			local newKey = key or id
			if not user then
				user = UCL.NewUser(newKey, groupName, target and target:Nick() or nil)
			else
				user.Group = groupName
				if target then user.Name = target:Nick() end
			end
			UCL.Users[newKey] = user
			UCL.SaveUsers()

			if target then
				UCL.Authed[UCL.GetUniqueID(target)] = user
				if target.SetUserGroup then
					local ok, err = pcall(function() target:SetUserGroup(groupName) end)
					if not ok then ErrorNoHalt("[ULX4] SetUserGroup error: " .. tostring(err) .. "\n") end
				end
			end
			if API.cami and API.cami.signalUserGroupChanged then
				local prevGroup = oldGroup or UCL.ACCESS_ALL
				if prevGroup ~= groupName then
					API.cami.signalUserGroupChanged(target or newKey or id, prevGroup, groupName)
				end
			end
			noticeKey = "user_updated"

		elseif action == "user_removeid" then
			local id = tostring(data.id or "")
			guardRemoveUserID(ply, id)
			local key = findUserKey(id)
			local target = findOnlinePlayerByID(id)
			local record = key and UCL.Users[key] or nil
			local oldGroup
			if record then oldGroup = record.Group end
			if not oldGroup and target then oldGroup = UCL.GetUserGroup(target) end
			if key then UCL.Users[key] = nil end

			if record then
				for uid, authed in pairs(UCL.Authed) do
					if authed == record then
						UCL.Authed[uid] = UCL.NewGuest()
					end
				end
			end
			if target then
				UCL.Authed[UCL.GetUniqueID(target)] = UCL.NewGuest()
				if target.SetUserGroup then
					local ok, err = pcall(function() target:SetUserGroup(UCL.ACCESS_ALL) end)
					if not ok then ErrorNoHalt("[ULX4] SetUserGroup error: " .. tostring(err) .. "\n") end
				end
			end
			UCL.SaveUsers()
			if API.cami and API.cami.signalUserGroupChanged and oldGroup and oldGroup ~= UCL.ACCESS_ALL then
				API.cami.signalUserGroupChanged(target or key or id, oldGroup, UCL.ACCESS_ALL)
			end
			noticeKey = "user_updated"

		elseif action == "save_ucl" then
			UCL.SaveGroups()
			UCL.SaveUsers()
			noticeKey = "saved"

		elseif action == "reload_ucl" then
			UCL.LoadGroups()
			UCL.LoadUsers()
			local humans = player.GetHumans()
			for i = 1, #humans do
				if IsValid(humans[i]) then
					UCL.Probe(humans[i])
				end
			end
			noticeKey = "reloaded"

		else
			error("未知操作：" .. tostring(action))
		end
	end)

	if not ok then
		return "error", tostring(err)
	end
	return noticeKey, noticeText
end

net.Receive(NET, function(_, ply)
	if not IsValid(ply) then return end

	local mode = net.ReadString()
	if mode ~= "action" then return end

	local action = net.ReadString()
	local data = net.ReadTable() or {}

	if action == "request" then
		stateViewers[ply] = true
		sendState(ply)
		return
	end

	ensureAuthed(ply)

	if action == "request_accounts" then
		if canManage(ply) then
			sendAccounts(ply)
		end
		return
	end

	if action == "request_commands" then
		sendCommands(ply)
		return
	end

	if action == "request_maps" then
		sendMaps(ply)
		return
	end

	if action == "request_bans" then
		sendBans(ply)
		return
	end

	if action == "request_mutes" then
		sendMutes(ply)
		return
	end

	if action == "run_command" then
		local okCmd, result = pcall(applyCommandAction, ply, data)
		if not okCmd then
			sendActionError(ply, result)
		else
			sendState(ply, result and "command_sent" or "")
			if result then broadcastState("", "", ply) end
		end
		return
	end

	if action == "change_map" or action == "set_nextlevel" then
		local okMap, result = pcall(applyMapAction, ply, action, data)
		if not okMap then
			sendActionError(ply, result)
		else
			sendState(ply, result)
		end
		return
	end

	if action == "add_ban" or action == "update_ban" or action == "remove_ban" then
		local okBan, result = pcall(applyBanAction, ply, action, data)
		if not okBan then
			sendActionError(ply, result)
		else
			sendState(ply, result)
		end
		sendBans(ply)
		return
	end

	if action == "add_mute" or action == "update_mute" or action == "remove_mute" then
		if not canMutes(ply) then
			sendState(ply, "no_permission")
			sendMutes(ply)
			return
		end
		local targetGroup = lookupUserGroupByID(tostring(data.steamid or data.id or ""))
		if targetGroup and not isSuperPly(ply) and not UCL.CanManageGroup(ply, targetGroup) then
			sendActionError(ply, "你不能管理该权限组玩家的禁言状态：" .. targetGroup)
			sendMutes(ply)
			return
		end
		if not (API and API.mutes and API.mutes.applyAction) then
			sendActionError(ply, "禁言模块不可用")
			return
		end
		local okMute, result = pcall(API.mutes.applyAction, ply, action, data)
		if not okMute then
			sendActionError(ply, result)
		else
			sendState(ply, result)
			broadcastState(result, "", ply)
		end
		sendMutes(ply)
		broadcastMutes(ply)
		return
	end

	if action == "set_cvar" then
		ensureAuthed(ply)
		local cvarName = string.lower(tostring(data.name or ""))
		local rep = API and API.cvars and API.cvars._replicated and API.cvars._replicated[cvarName] or nil
		if not rep and API and API.cvars and API.cvars._replicated then
			for _, entry in pairs(API.cvars._replicated) do
				if string.lower(tostring(entry.clName or "")) == cvarName then
					rep = entry
					break
				end
			end
		end
		if not rep then
			sendActionError(ply, "未知设置项：" .. cvarName)
			return
		end
		local allowed = true
		if rep.access and rep.access ~= "" then
			allowed = hasAccess(ply, rep.access)
		end
		if not allowed then
			sendState(ply, "no_permission")
			return
		end
		local value = tostring(data.value or "")
		if rep.cvar and rep.cvar.GetString and rep.cvar:GetString() ~= value then
			rep._changingPly = ply
			if RunConsoleCommand then RunConsoleCommand(rep.svName, value) end
		end
		if API and API.settings and API.settings.writeConfigValue then
			local okCfg, cfgErr = pcall(API.settings.writeConfigValue, rep.svName, value)
			if not okCfg then ErrorNoHalt("[ULX4] 写入 config.txt 失败：" .. tostring(cfgErr) .. "\n") end
		end
		return
	end

	if action == "preview_motd" then
		if not canSettings(ply) then
			sendState(ply, "no_permission")
			return
		end
		if API and API.settings and API.settings.getMotdHTML then
			net.Start("ulx4_motd")
			net.WriteUInt(2, 8)
			net.WriteString(tostring(API.settings.getMotdHTML() or ""))
			net.Send(ply)
		end
		return
	end

	local settingsActions = {
		add_gimp = true, remove_gimp = true,
		add_banreason = true, remove_banreason = true,
		save_banmessage = true, save_motdsettings = true,
		set_votemaps = true,
		add_advert = true, update_advert = true, remove_advert = true, move_advert = true,
	}
	if settingsActions[action] then
		if not canSettings(ply) then
			sendState(ply, "no_permission")
			return
		end
		if not (API and API.settings and API.settings.applyAction) then
			sendActionError(ply, "设置模块不可用")
			return
		end
		local okSet, errSet = pcall(API.settings.applyAction, ply, action, data)
		if not okSet then
			sendActionError(ply, errSet)
		else
			sendState(ply, "saved")
			broadcastState("saved", "", ply)
		end
		return
	end

	local needsSettings = (action == "save_ucl" or action == "reload_ucl")
	local allowed = needsSettings and canSettings(ply) or canManage(ply)
	if not allowed then
		sendState(ply, "no_permission")
		return
	end

	local noticeKey, noticeText
	suppressUCLBroadcast = true
	noticeKey, noticeText = applyAction(ply, action, data)
	if noticeKey ~= "error" and action ~= "save_ucl" then
		if ulx4 and ulx4.ucl and ulx4.ucl.syncAll then ulx4.ucl.syncAll() end
		if hook and hook.Run then
			local ok, err = pcall(hook.Run, "UCLChanged")
			if not ok then ErrorNoHalt("[ULX4] UCLChanged hook error: " .. tostring(err) .. "\n") end
		end
	end
	suppressUCLBroadcast = false
	if noticeKey == "error" then
		sendActionError(ply, noticeText)
	else
		sendState(ply, noticeKey, noticeText)
	end
	if noticeKey ~= "error" and noticeKey ~= "no_permission" then
		broadcastState(noticeKey, noticeText, ply)
	end
end)

-- Chat command: !menu / !xgui / !ulxmenu toggles the GUI
hook.Add("PlayerSay", "ULX4_GUIMenu", function(ply, text, teamChat)
	if type(text) ~= "string" then return end
	local lower = string.lower(string.Trim(text))
	if lower == "!menu" or lower == "!xgui" or lower == "!ulxmenu" then
		net.Start(NET)
		net.WriteString("open")
		net.Send(ply)
		return ""
	end
end, HOOK_HIGH)

-- Live player list updates: push updated state to open admin GUIs when players
-- spawn / authenticate / leave / rename so target lists refresh in place.
local function schedulePlayerListBroadcast()
	queueStateBroadcast("", "")
end
hook.Add("PlayerInitialSpawn", "ULX4_GUI_BroadcastSpawn", function()
	schedulePlayerListBroadcast()
end)
hook.Add("PlayerAuthed", "ULX4_GUI_BroadcastAuthed", function()
	schedulePlayerListBroadcast()
end)
hook.Add("PlayerDisconnected", "ULX4_GUI_BroadcastLeave", function(ply)
	if ply then stateViewers[ply] = nil end
	schedulePlayerListBroadcast()
end)
-- Console/UCL commands (ulx adduser, groupallow, ...) also change group
-- membership; refresh open GUIs so online players don't stay under an old group.
hook.Add("UCLChanged", "ULX4_GUI_BroadcastUCL", function()
	if suppressUCLBroadcast then return end
	schedulePlayerListBroadcast()
end)
if gameevent and gameevent.Listen then
	gameevent.Listen("player_changename")
	hook.Add("player_changename", "ULX4_GUI_BroadcastName", function()
		schedulePlayerListBroadcast()
	end)
end
