--[[
	Console command bridge and tab completion (ulx4.console).

	Server side:
	  - Builds compact per-player command metadata (allowed commands and
	    their argument descriptions) and sends it in chunks.
	  - Handles console requests (NET_RUN) through ulx4.commands.execute so
	    access and can_target checks always run on the server.

	Client side:
	  - Caches server metadata alongside locally registered commands.
	  - Routes the client "ulx" concommand to the server.
	  - Provides a routed autocomplete tree for "ulx ..." input, with
	    argument hints/completions for player, string, number and boolean
	    parameters (including access-tag restrictions and opposite args).
]]

ulx4 = ulx4 or {}
local API = ulx4
local UCL = ulx.UCL

local Console = API.console or {}
API.console = Console

Console.NET_META = "ulx4_console_meta"
Console.NET_RUN = "ulx4_console_run"
Console.NET_REQ = "ulx4_console_req"
Console.commands = Console.commands or {}

local function specHas(spec, marker)
	if spec[marker] == true then return true end
	for i = 1, #spec do
		if spec[i] == marker then return true end
	end
	return false
end

local function trimStr(s)
	return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Resolves the player whose access/context should be used for autocompletion.
-- On listen server / singleplayer host consoles the engine runs the "ulx"
-- console command in the SERVER Lua state where LocalPlayer() is unavailable
-- (ULX3 handles this the same way by falling back to the listen server host).
local function getCallerPly()
	if CLIENT then
		if LocalPlayer then
			local lp = LocalPlayer()
			if IsValid(lp) then return lp end
		end
		return nil
	end
	if player then
		if player.GetListenServerHost then
			local ok, host = pcall(player.GetListenServerHost)
			if ok and IsValid(host) then return host end
		end
		local humans = player.GetHumans and player.GetHumans() or player.GetAll()
		if humans then
			for i = 1, #humans do
				local p = humans[i]
				if IsValid(p) and p.IsListenServerHost then
					local ok, isHost = pcall(p.IsListenServerHost, p)
					if ok and isHost then return p end
				end
			end
			if #humans == 1 and IsValid(humans[1]) and not (game and game.IsDedicated and game.IsDedicated()) then return humans[1] end
		end
	end
	return nil
end

-- Quote-aware parser used by client autocomplete (also handy for tests)
function Console.splitInput(str)
	str = tostring(str or "")
	local tokens = {}
	local i, len = 1, #str
	local trailing = (len == 0) or (str:match("%s$") ~= nil)
	while i <= len do
		while i <= len and str:sub(i, i):match("%s") do i = i + 1 end
		if i > len then break end
		local q = str:sub(i, i)
		local quoted = (q == '"' or q == "'")
		if quoted then i = i + 1 end
		local buf = {}
		while i <= len do
			local c = str:sub(i, i)
			if quoted then
				if c == q then i = i + 1; break end
			else
				if c:match("%s") then break end
			end
			buf[#buf + 1] = c
			i = i + 1
		end
		tokens[#tokens + 1] = table.concat(buf)
	end
	return tokens, trailing
end

-------------------------------------------------------------------------------
-- Server side
-------------------------------------------------------------------------------

if SERVER then
	if util and util.AddNetworkString then
		util.AddNetworkString(Console.NET_META)
		util.AddNetworkString(Console.NET_RUN)
		util.AddNetworkString(Console.NET_REQ)
	end

	local function convertParamSpec(spec, forced, ARG, includeCalling)
		local argType = spec.type
		local t = "string"
		if argType == ARG.CallingPlayerArg then t = "calling"
		elseif argType == ARG.PlayerArg then t = "player"
		elseif argType == ARG.PlayersArg then t = "players"
		elseif argType == ARG.NumArg then t = "num"
		elseif argType == ARG.BoolArg then t = "bool"
		elseif argType == ARG.StringArg then t = "string" end
		local invisible = spec.invisible == true or (argType and argType.invisible) == true

		local completes
		if type(spec.completes) == "table" then
			completes = {}
			for j = 1, #spec.completes do
				if type(spec.completes[j]) == "string" then
					completes[#completes + 1] = spec.completes[j]
				end
			end
			if #completes == 0 then completes = nil end
		end

		local out = { type = t }
		local hint = tostring(spec.hint or "")
		if hint ~= "" then out.hint = hint end
		if specHas(spec, ARG.optional) or spec.optional == true then out.optional = true end
		if specHas(spec, ARG.takeRestOfLine) or spec.takeRestOfLine == true then out.takeRest = true end
		if invisible then out.invisible = true end
		if spec.default ~= nil then out.default = tostring(spec.default) end
		local min = tonumber(spec.min)
		if min ~= nil then out.min = min end
		local max = tonumber(spec.max)
		if max ~= nil then out.max = max end
		if completes then out.completes = completes end
		local repeatMin = tonumber(spec.repeat_min or spec.repeatMin)
		if repeatMin ~= nil then out.repeatMin = repeatMin end
		local repeatMax = tonumber(spec.repeat_max or spec.repeatMax)
		if repeatMax ~= nil then out.repeatMax = repeatMax end
		if type(spec.target) == "string" then out.target = spec.target end
		if spec.ignoreCanTarget == true or (ARG.ignoreCanTarget ~= nil and specHas(spec, ARG.ignoreCanTarget)) then out.ignoreCanTarget = true end
		if forced == true then out.forced = true end
		if specHas(spec, ARG.restrictToCompletes) or spec.restrictToCompletes == true then out.restrictToCompletes = true end
		return out
	end

	local function buildMeta(ply)
		local list = {}
		local cmds = API.commands
		if not cmds or type(cmds.translatedCmds) ~= "table" then return list end

		local ARG = cmds.args or {}
		for invokedName, cmdObj in pairs(cmds.translatedCmds) do
			if type(cmdObj) == "table" and not cmdObj.raw and type(cmdObj.callback) == "function" then
				local lower = string.lower(tostring(invokedName))
				local ok, allowed, accessTag = pcall(UCL.Query, ply, lower)
				if ok and allowed then
					local isOpp = cmdObj.opposite ~= nil and string.lower(tostring(cmdObj.opposite)) == lower
					local argsList = cmdObj.args or {}
					local oppositeArgs = cmdObj.oppositeArgs
					local argsOut = {}
					local oppArgsOut
					if isOpp and type(oppositeArgs) == "table" then
						oppArgsOut = {}
						for idx, value in pairs(oppositeArgs) do
							if type(value) == "string" or type(value) == "number" or type(value) == "boolean" then
								oppArgsOut[idx] = tostring(value)
							end
						end
					end
				
					for i = 1, #argsList do
						local spec = argsList[i]
						local forced = isOpp and oppositeArgs and oppositeArgs[i] ~= nil
						argsOut[i] = convertParamSpec(spec, forced, ARG, true)
					end

					local cat = cmdObj.category
					if not cat or cat == "" then cat = "Uncategorized" end
					local display = tostring(cmdObj.cmd or lower)
					if isOpp then display = tostring(cmdObj.opposite) end

					local entry = {
						name = lower,
						cmd = display,
						category = tostring(cat),
						args = argsOut,
					}
					local helpText = tostring(cmdObj.helpString or "")
					if helpText ~= "" then entry.help = helpText end
					if isOpp then entry.opposite = true end
					if oppArgsOut then entry.oppositeArgs = oppArgsOut end
					if type(accessTag) == "string" and accessTag ~= "" then entry.accessTag = accessTag end
					list[#list + 1] = entry
				end
			end
		end

		table.sort(list, function(a, b) return a.name < b.name end)
		return list
	end

	local META_CHUNK_BYTES = 20000
	local metaSession = 0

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

	local function tablesEqual(a, b)
		if a == b then return true end
		if type(a) ~= "table" or type(b) ~= "table" then return false end
		for k, v in pairs(a) do
			if not tablesEqual(v, b[k]) then return false end
		end
		for k in pairs(b) do
			if a[k] == nil then return false end
		end
		return true
	end

	local sentMetaCache = setmetatable({}, { __mode = "k" })
	local metaJobs = setmetatable({}, { __mode = "k" })

	local function splitMetaChunks(meta)
		local chunks = {}
		local current, currentSize = {}, 0
		for i = 1, #meta do
			local item = meta[i]
			local itemSize = estimateSize(item, {})
			if #current > 0 and currentSize + itemSize > META_CHUNK_BYTES then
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

	-- ULX3-style queued delivery: send one chunk per tick per player so a large
	-- metadata sync can never dump everything into the reliable buffer at once.
	local function pumpMetaJobs()
		local pendingAfter = {}
		for ply, job in pairs(metaJobs) do
			if not IsValid(ply) or not ply:IsPlayer() then
				metaJobs[ply] = nil
			else
				local chunk = job.chunks[job.index]
				if chunk then
					net.Start(Console.NET_META)
					net.WriteUInt(job.session, 16)
					net.WriteUInt(job.index, 16)
					net.WriteUInt(#job.chunks, 16)
					net.WriteTable(chunk)
					net.Send(ply)
					job.index = job.index + 1
				else
					sentMetaCache[ply] = job.meta
					metaJobs[ply] = nil
					if job.pending then pendingAfter[#pendingAfter + 1] = ply end
				end
			end
		end
		for i = 1, #pendingAfter do
			Console.syncMeta(pendingAfter[i])
		end
	end

	if hook and hook.Add then
		hook.Add("Think", "ULX4_ConsoleMetaPump", function()
			if next(metaJobs) == nil then return end
			pumpMetaJobs()
		end)
	end

	function Console.syncMeta(ply)
		if not ply then return end
		local pt = type(ply)
		if pt ~= "Player" and pt ~= "Entity" and pt ~= "table" then return end
		if not IsValid(ply) or not ply:IsPlayer() then return end

		local active = metaJobs[ply]
		if active then
			active.pending = true
			return
		end

		local meta = buildMeta(ply)
		local cached = sentMetaCache[ply]
		if cached and tablesEqual(cached, meta) then return end

		metaSession = (metaSession % 65535) + 1
		metaJobs[ply] = {
			chunks = splitMetaChunks(meta),
			index = 1,
			session = metaSession,
			meta = meta,
			pending = false,
		}
	end

	function Console.syncAll()
		local recipients = player.GetHumans and player.GetHumans() or player.GetAll()
		if #recipients == 0 then return end
		for i = 1, #recipients do
			local ply = recipients[i]
			if IsValid(ply) then Console.syncMeta(ply) end
		end
	end

	if net and net.Receive then
		net.Receive(Console.NET_REQ, function(_, ply)
			if IsValid(ply) then Console.syncMeta(ply) end
		end)

		net.Receive(Console.NET_RUN, function(_, ply)
			if not IsValid(ply) then return end
			local name = string.lower(trimStr(net.ReadString() or ""))
			local argv = net.ReadTable() or {}
			local cleanArgv = {}
			if type(argv) == "table" then
				for i = 1, #argv do cleanArgv[i] = tostring(argv[i]) end
			end

			local cmds = API.commands
			local cmdObj = cmds and cmds.translatedCmds[name]
			if not cmdObj then
				if API.chat and API.chat.error then
					API.chat.error(ply, "Unknown command: " .. name)
				end
				return
			end
			cmds.execute(ply, name, cmdObj, cleanArgv, false)
		end)
	end

	if hook and hook.Add then
		hook.Add("PlayerInitialSpawn", "ULX4_ConsoleSync", function(ply)
			timer.Simple(0, function()
				if IsValid(ply) then Console.syncMeta(ply) end
			end)
		end)
		hook.Add("UCLChanged", "ULX4_ConsoleSync_UCL", function()
			Console.syncAll()
		end)
	end

	if timer and timer.Simple then
		timer.Simple(1, function()
			if API.console and API.console.syncAll then API.console.syncAll() end
		end)
	end
end

-------------------------------------------------------------------------------
-- Shared console bridge (ULX3-style local command tree + translateAutocompleteCallback)
-------------------------------------------------------------------------------
-- Runs on both realms: on listen servers / singleplayer the host console uses
-- the server-side "ulx" concommand (including its autocomplete callback), so
-- the routed tree and the "ulx menu" entry must exist on SERVER as well.

do
	local function trimStrLocal(s)
		return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
	end

	local PATTERN_SPECIALS = "^$()%.[]*+-?"

	local function makePatternSafe(str)
		local text = tostring(str or "")
		return (text:gsub(".", function(ch)
			if PATTERN_SPECIALS:find(ch, 1, true) then return "%" .. ch end
			return ch
		end))
	end

	local function stripQuotesULib(s)
		return (tostring(s or ""):gsub('^%s*"*(.-)"*%s*$', "%1"))
	end

	local function tableHasValue(tbl, value)
		for i = 1, #tbl do
			if tbl[i] == value then return true end
		end
		return false
	end

	-- Splits an argument line into words while honouring quoted segments.
	-- Returns tokens, unclosedQuote.
	local function splitArgsTokens(rawLine, openMarker, closeMarker)
		local input = trimStrLocal(rawLine or "")
		local tokens = {}
		local cursor, length = 1, #input
		local insideQuote = false
		openMarker = openMarker or '"'
		closeMarker = closeMarker or openMarker
		while insideQuote or cursor <= length do
			local marker = insideQuote and closeMarker or openMarker
			local hitPos = input:find(marker, cursor, true)
			local spanEnd = hitPos and (hitPos - 1) or length
			local segment = input:sub(cursor, spanEnd)
			if insideQuote then
				tokens[#tokens + 1] = segment
			else
				local trimmed = trimStrLocal(segment)
				for word in string.gmatch(trimmed, "%S+") do
					tokens[#tokens + 1] = word
				end
			end
			if not hitPos then break end
			cursor = hitPos + #marker
			insideQuote = not insideQuote
		end
		return tokens, insideQuote
	end

	local function splitArgsULib(argsStr)
		return splitArgsTokens(argsStr, '"', '"')
	end

	local function normalizeEntries(list)
		for i = 1, #list do
			local entry = list[i]
			local words = {}
			for w in string.gmatch(tostring(entry.name or ""), "%S+") do
				words[#words + 1] = string.lower(w)
			end
			entry._words = words
			entry._prefix = words[1] or ""
			local sub = {}
			for j = 2, #words do sub[#sub + 1] = words[j] end
			entry._subwords = sub
		end
	end

	local function newMenuEntry()
		return {
			name = "ulx menu",
			cmd = "ulx menu",
			localOnly = true,
			args = {
				{ type = "calling", hint = "", invisible = true },
				{ type = "string", hint = "tab", optional = true, completes = { "cmds", "groups", "maps", "settings", "bans", "mutes", "reload" } }
			},
			params = {
				{ type = "string", hint = "tab", optional = true, completes = { "cmds", "groups", "maps", "settings", "bans", "mutes", "reload" } }
			},
		}
	end

	if CLIENT then
		Console.metaList = Console.metaList or {}

		function Console.setMeta(list)
			list = type(list) == "table" and list or {}
			local serverList = {}
			local hasMenu = false
			for i = 1, #list do
				local entry = list[i]
				if type(entry) == "table" then
					serverList[#serverList + 1] = entry
					if string.lower(tostring(entry.name or "")) == "ulx menu" then hasMenu = true end
				end
			end
			Console.metaList = serverList

			local cmdList = {}
			for i = 1, #serverList do cmdList[#cmdList + 1] = serverList[i] end
			if not hasMenu then cmdList[#cmdList + 1] = newMenuEntry() end
			normalizeEntries(cmdList)
			Console.commands = cmdList
		end

		-- Always have the local client-only command available even before server metadata arrives
		Console.setMeta({})

		if net and net.Receive then
			local metaPending = { session = nil, total = 0, parts = {} }
			net.Receive(Console.NET_META, function()
				local session = net.ReadUInt(16)
				local index = net.ReadUInt(16)
				local total = net.ReadUInt(16)
				local chunk = net.ReadTable() or {}
				if metaPending.session ~= session or metaPending.total ~= total then
					metaPending.session = session
					metaPending.total = total
					metaPending.parts = {}
				end
				metaPending.parts[index] = chunk
				local received = 0
				for i = 1, total do
					if metaPending.parts[i] then received = received + 1 end
				end
				if received >= total then
					local full = {}
					for i = 1, total do
						local part = metaPending.parts[i]
						if type(part) == "table" then
							for j = 1, #part do full[#full + 1] = part[j] end
						end
					end
					metaPending.session = nil
					metaPending.total = 0
					metaPending.parts = {}
					Console.setMeta(full)
				end
			end)
		end

		local function requestMeta()
			if net and net.Start then
				net.Start(Console.NET_REQ)
				net.SendToServer()
			end
		end

		if timer and timer.Simple then
			timer.Simple(0.5, requestMeta)
			timer.Simple(2.0, requestMeta)
		end
		if hook and hook.Add then
			hook.Add("InitPostEntity", "ULX4_ConsoleRequestMeta", requestMeta)
		end
	end

	-------------------------------------------------------------------------------
	-- ULX3-style argument specs / completions
	-------------------------------------------------------------------------------

	local function specOptional(spec)
		return spec.optional == true
	end

	local function queryAllowed(name, ply)
		if not UCL or not UCL.Query then return false end
		if ply == nil then ply = getCallerPly() end
		if not IsValid(ply) then
			-- Server console / no local context: expose all commands.
			if SERVER then return true end
			return false
		end
		local ok, allowed, tag = pcall(UCL.Query, ply, name)
		if not ok then return false end
		return allowed, tag
	end

	local function convertLocalSpec(spec, forced, ARG)
		local argType = spec.type
		local t = "string"
		if argType == ARG.CallingPlayerArg then t = "calling"
		elseif argType == ARG.PlayerArg then t = "player"
		elseif argType == ARG.PlayersArg then t = "players"
		elseif argType == ARG.NumArg then t = "num"
		elseif argType == ARG.BoolArg then t = "bool"
		elseif argType == ARG.StringArg then t = "string" end

		local invisible = spec.invisible == true or (argType and argType.invisible) == true
		local completes = spec.completes
		if type(completes) == "function" then completes = nil end
		local autocomplete_fn = spec.autocomplete_fn
		if type(spec.completes) == "function" and not autocomplete_fn then
			autocomplete_fn = spec.completes
		end

		return {
			type = t,
			hint = tostring(spec.hint or ""),
			optional = specHas(spec, ARG.optional) or spec.optional == true,
			takeRest = specHas(spec, ARG.takeRestOfLine) or spec.takeRestOfLine == true,
			invisible = invisible,
			default = spec.default,
			min = tonumber(spec.min),
			max = tonumber(spec.max),
			completes = type(completes) == "table" and completes or nil,
			autocomplete_fn = autocomplete_fn,
			target = type(spec.target) == "string" and spec.target or nil,
			ignoreCanTarget = spec.ignoreCanTarget == true or (ARG.ignoreCanTarget ~= nil and specHas(spec, ARG.ignoreCanTarget)),
			repeatMin = tonumber(spec.repeat_min or spec.repeatMin),
			repeatMax = tonumber(spec.repeat_max or spec.repeatMax),
			forced = forced == true,
			restrictToCompletes = specHas(spec, ARG.restrictToCompletes) or spec.restrictToCompletes == true,
			rawSpec = spec,
		}
	end

	local function metaArgToSpec(a)
		return {
			type = a.type or "string",
			hint = tostring(a.hint or ""),
			optional = a.optional == true,
			takeRest = a.takeRest == true,
			invisible = a.invisible == true,
			default = a.default,
			min = tonumber(a.min),
			max = tonumber(a.max),
			completes = type(a.completes) == "table" and a.completes or nil,
			target = type(a.target) == "string" and a.target or nil,
			ignoreCanTarget = a.ignoreCanTarget == true,
			repeatMin = tonumber(a.repeatMin),
			repeatMax = tonumber(a.repeatMax),
			forced = a.forced == true,
			restrictToCompletes = a.restrictToCompletes == true,
		}
	end

	local function entryFromMeta(meta)
		local entry = {
			name = string.lower(tostring(meta.name or "")),
			cmd = tostring(meta.cmd or meta.name or ""),
			args = {},
			isOpposite = meta.opposite == true,
			oppositeArgs = type(meta.oppositeArgs) == "table" and meta.oppositeArgs or nil,
			accessTag = type(meta.accessTag) == "string" and meta.accessTag or nil,
		}
		if type(meta.args) == "table" and #meta.args > 0 then
			for i = 1, #meta.args do
				entry.args[i] = metaArgToSpec(meta.args[i])
			end
		else
			entry.args[1] = { type = "calling", hint = "", invisible = true }
			local params = type(meta.params) == "table" and meta.params or {}
			for i = 1, #params do
				local p = params[i]
				entry.args[#entry.args + 1] = {
					type = p.type or "string",
					hint = tostring(p.hint or ""),
					optional = p.optional == true,
					takeRest = p.takeRest == true,
					invisible = false,
					default = p.default,
					min = tonumber(p.min),
					max = tonumber(p.max),
					completes = type(p.completes) == "table" and p.completes or nil,
					target = type(p.target) == "string" and p.target or nil,
					ignoreCanTarget = p.ignoreCanTarget == true,
					repeatMin = tonumber(p.repeatMin),
					repeatMax = tonumber(p.repeatMax),
					restrictToCompletes = p.restrictToCompletes == true,
				}
			end
		end
		return entry
	end

	local function mergeMetaIntoEntry(entry, meta)
		if meta.accessTag and not entry.accessTag then entry.accessTag = meta.accessTag end
		if meta.opposite then entry.isOpposite = true end
		if type(meta.oppositeArgs) == "table" and entry.oppositeArgs == nil then entry.oppositeArgs = meta.oppositeArgs end

		if type(meta.args) == "table" and #meta.args > 0 then
			for i = 1, #entry.args do
				local a = entry.args[i]
				local ma = meta.args[i]
				if a and ma then
					if type(ma.completes) == "table" and #ma.completes > 0 then
						a.completes = ma.completes
					end
					if (not a.hint or a.hint == "") and ma.hint and ma.hint ~= "" then a.hint = tostring(ma.hint) end
					if a.target == nil then a.target = ma.target end
					if ma.ignoreCanTarget then a.ignoreCanTarget = true end
					if a.min == nil then a.min = tonumber(ma.min) end
					if a.max == nil then a.max = tonumber(ma.max) end
					if a.default == nil and ma.default ~= nil then a.default = ma.default end
					if not a.repeatMin and ma.repeatMin then a.repeatMin = tonumber(ma.repeatMin) end
					if not a.repeatMax and ma.repeatMax then a.repeatMax = tonumber(ma.repeatMax) end
					if ma.optional and not a.optional then a.optional = true end
					if ma.invisible and not a.invisible then a.invisible = true end
					if ma.takeRest and not a.takeRest then a.takeRest = true end
					if ma.restrictToCompletes and not a.restrictToCompletes then a.restrictToCompletes = true end
				end
			end
		elseif type(meta.params) == "table" then
			local visibleLocalIdx = {}
			for i = 1, #entry.args do
				local a = entry.args[i]
				if not a.invisible and a.type ~= "calling" then visibleLocalIdx[#visibleLocalIdx + 1] = i end
			end
			for j = 1, #meta.params do
				local ma = meta.params[j]
				local li = visibleLocalIdx[j]
				if li and ma then
					local a = entry.args[li]
					if type(ma.completes) == "table" and #ma.completes > 0 then
						a.completes = ma.completes
					end
					if (not a.hint or a.hint == "") and ma.hint and ma.hint ~= "" then a.hint = tostring(ma.hint) end
					if a.target == nil then a.target = ma.target end
					if ma.ignoreCanTarget then a.ignoreCanTarget = true end
					if a.min == nil then a.min = tonumber(ma.min) end
					if a.max == nil then a.max = tonumber(ma.max) end
					if a.default == nil and ma.default ~= nil then a.default = ma.default end
					if ma.optional and not a.optional then a.optional = true end
					if ma.takeRest and not a.takeRest then a.takeRest = true end
					if ma.restrictToCompletes and not a.restrictToCompletes then a.restrictToCompletes = true end
				end
			end
		end
	end

	local function collectEntries()
		local ARG = (API.commands and API.commands.args) or {}
		local callerPly = getCallerPly()
		local metaList = Console.metaList or {}
		local metaBy, metaAllowed = {}, {}
		local hasMeta = #metaList > 0
		for i = 1, #metaList do
			local m = metaList[i]
			if type(m) == "table" and type(m.name) == "string" then
				local lower = string.lower(m.name)
				metaAllowed[lower] = true
				metaBy[lower] = m
			end
		end

		local entries = {}
		local seen = {}
		local localCmds = API.commands and API.commands.translatedCmds
		if type(localCmds) == "table" then
			for invokedName, cmdObj in pairs(localCmds) do
				if type(cmdObj) == "table" and not cmdObj.raw and type(cmdObj.callback) == "function" then
					local lower = string.lower(tostring(invokedName))
					if not seen[lower] then
						local meta = metaBy[lower]
						local allowed, tag
						if metaAllowed[lower] then
							allowed = true
							tag = meta and meta.accessTag
						elseif not hasMeta then
							allowed, tag = queryAllowed(lower, callerPly)
						end
						if allowed then
							local isOpp = cmdObj.opposite ~= nil and string.lower(tostring(cmdObj.opposite)) == lower
							local display = isOpp and tostring(cmdObj.opposite) or tostring(cmdObj.cmd or invokedName)
							local argsList = cmdObj.args or {}
							local argsOut = {}
							for i = 1, #argsList do
								local spec = argsList[i]
								local forced = isOpp and cmdObj.oppositeArgs and cmdObj.oppositeArgs[i] ~= nil
								argsOut[i] = convertLocalSpec(spec, forced, ARG)
							end
							local entry = { name = lower, cmd = display, args = argsOut, isOpposite = isOpp, oppositeArgs = cmdObj.oppositeArgs, accessTag = tag }
							if meta then mergeMetaIntoEntry(entry, meta) end
							seen[lower] = true
							entries[#entries + 1] = entry
						end
					end
				end
			end
		end

		for i = 1, #metaList do
			local m = metaList[i]
			if type(m) == "table" and type(m.name) == "string" then
				local lower = string.lower(m.name)
				if not seen[lower] and lower ~= "ulx menu" then
					seen[lower] = true
					entries[#entries + 1] = entryFromMeta(m)
				end
			end
		end

		if not seen["ulx menu"] then
			seen["ulx menu"] = true
			entries[#entries + 1] = newMenuEntry()
		end
		normalizeEntries(entries)
		return entries
	end

	-------------------------------------------------------------------------------
	-- ULX3 ULib.getUsers equivalent (keywords + substring name match)
	-------------------------------------------------------------------------------

	local function getPlyByIDClient(id)
		id = tostring(id or "")
		if id == "" then return nil end
		local upper = string.upper(id)
		local all = player and player.GetAll and player.GetAll() or {}
		for i = 1, #all do
			local p = all[i]
			if IsValid(p) and p:IsPlayer() then
				local sid = p.SteamID and p:SteamID() or ""
				local uid = p.UniqueID and p:UniqueID() or ""
				local userid = p.UserID and p:UserID() or nil
				local botID = (userid ~= nil) and ("BOT" .. tostring(userid)) or nil
				if (sid ~= "" and (sid == id or string.upper(sid) == upper))
					or (uid ~= "" and uid == id)
					or (userid ~= nil and tostring(userid) == id)
					or (botID ~= nil and (botID == id or string.upper(botID) == upper)) then
					return p
				end
			end
		end
		return nil
	end

	local function getPickerClient(ply)
		if not IsValid(ply) then return nil end
		if not (util and util.GetPlayerTrace and util.TraceLine) then return nil end
		local ok, picked = pcall(function()
			local hit = util.TraceLine(util.GetPlayerTrace(ply))
			if hit and IsValid(hit.Entity) and hit.Entity:IsPlayer() then return hit.Entity end
			return nil
		end)
		if ok then return picked end
		return nil
	end

	local function clientKeywordHit(piece, ply, players, inverted)
		local found = {}
		local lead = piece:sub(1, 1)
		if lead == "$" then
			local p = getPlyByIDClient(piece:sub(2))
			if p then found[#found + 1] = p end
		elseif piece == "*" then
			for i = 1, #players do found[#found + 1] = players[i] end
		elseif piece == "^" then
			if ply then
				if IsValid(ply) then
					found[1] = ply
				elseif not inverted then
					return nil, "A console caller cannot use ^ as a target."
				end
			end
		elseif lead == "@" then
			if #piece == 1 then
				if IsValid(ply) then
					local target = getPickerClient(ply)
					if target then found[1] = target end
				end
			else
				local key = piece:sub(2)
				local numeric = tonumber(key)
				if numeric then
					if team and team.GetPlayers then
						local list = team.GetPlayers(numeric) or {}
						for i = 1, #list do found[#found + 1] = list[i] end
					end
				elseif team and team.GetAllTeams then
					for id, info in pairs(team.GetAllTeams() or {}) do
						if info.Name == key then
							local list = team.GetPlayers(id) or {}
							for i = 1, #list do found[#found + 1] = list[i] end
							break
						end
					end
				end
			end
		elseif lead == "#" or lead == "%" then
			local groupName = piece:sub(2)
			if UCL and UCL.Groups and UCL.Groups[groupName] then
				for i = 1, #players do
					local p = players[i]
					if IsValid(p) then
						local matched
						if lead == "#" then
							matched = UCL.GetUserGroup(p) == groupName
						else
							matched = UCL.CheckGroup(p, groupName)
						end
						if matched then found[#found + 1] = p end
					end
				end
			end
		end
		return found
	end

	local function getUsersClient(target, enableKeywords, ply)
		if type(target) ~= "string" or target == "" then return false, "Empty target string." end
		local players = (player and player.GetAll and player.GetAll()) or {}

		local exact = string.lower(target)
		for i = 1, #players do
			local p = players[i]
			if IsValid(p) and p:IsPlayer() and string.lower(p:Nick()) == exact then
				return { p }
			end
		end

		local collected = {}
		for rawPiece in string.gmatch(target, "[^,]+") do
			local piece = trimStrLocal(rawPiece)
			if piece ~= "" then
				local resolved = false
				if enableKeywords then
					local inverted = false
					if piece:sub(1, 1) == "!" and #piece > 1 then
						inverted = true
						piece = piece:sub(2)
					end
					local matches, fatal = clientKeywordHit(piece, ply, players, inverted)
					if fatal then return false, fatal end
					if inverted then
						resolved = true
						local omitted = {}
						for i = 1, #matches do omitted[matches[i]] = true end
						for i = 1, #players do
							local p = players[i]
							if not omitted[p] then collected[#collected + 1] = p end
						end
					elseif #matches > 0 then
						resolved = true
						for i = 1, #matches do collected[#collected + 1] = matches[i] end
					end
				end
				if not resolved then
					local needle = string.lower(piece)
					for i = 1, #players do
						local p = players[i]
						if IsValid(p) and string.lower(p:Nick()):find(needle, 1, true) then
							collected[#collected + 1] = p
						end
					end
				end
			end
		end

		local output, present = {}, {}
		for i = 1, #collected do
			local p = collected[i]
			if not present[p] then
				present[p] = true
				output[#output + 1] = p
			end
		end
		if #output == 0 then return false, "No matching target could be resolved." end
		return output
	end

	local function splitCommaList(str)
		local out = {}
		if type(str) ~= "string" or str == "" then return out end
		for piece in string.gmatch(str, "[^,]+") do
			piece = trimStrLocal(piece)
			if piece ~= "" then out[#out + 1] = piece end
		end
		return out
	end

	local function toBoolClient(value)
		if type(value) == "boolean" then return value end
		if value == nil then return false end
		local num = tonumber(value)
		if num ~= nil then return num ~= 0 end
		local lower = string.lower(tostring(value))
		return lower == "t" or lower == "true" or lower == "yes" or lower == "y"
	end

	-- ULX3 PlayerArg: filter by access-tag restriction, command target and can_target.
	local function filterAllowedTargets(ply, spec, targets, accessRestriction)
		local ignoreCanTarget = spec.ignoreCanTarget == true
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

		local callerPattern
		if not ignoreCanTarget and not (UCL and UCL.IsOwner and UCL.IsOwner(ply))
			and UCL and UCL.GetGroupCanTarget and UCL.GetUserGroup and IsValid(ply) then
			callerPattern = UCL.GetGroupCanTarget(UCL.GetUserGroup(ply))
		end
		local targetPattern = type(spec.target) == "string" and spec.target ~= "" and spec.target or nil

		local function patternBlocks(pattern, target)
			if type(pattern) ~= "string" or pattern == "" then return false end
			if UCL and UCL.PatternBlocksPlayer then
				return UCL.PatternBlocksPlayer(pattern, target, ply) == true
			end
			return UCL and UCL.PatternBlocksTarget and UCL.PatternBlocksTarget(pattern, target, ply) == true
		end

		local out = {}
		for i = 1, #targets do
			local p = targets[i]
			local allowed = true
			if IsValid(p) then
				if IsValid(ply) and p ~= ply and not ignoreCanTarget and callerPattern
					and UCL.PatternBlocksTarget and UCL.PatternBlocksTarget(callerPattern, p, ply) then
					allowed = false
				end
				if allowed and patternBlocks(targetPattern, p) then allowed = false end
				if allowed and patternBlocks(restriction, p) then allowed = false end
			end
			if allowed then out[#out + 1] = p end
		end
		return out
	end

	-------------------------------------------------------------------------------
	-- ULX3 usage strings
	-------------------------------------------------------------------------------

	local function playerUsage(spec, isPlayers)
		local label = isPlayers and "players" or "player"
		if specOptional(spec) then
			local def = spec.default
			if def == nil or def == "" or def == "^" then
				return "[<" .. label .. ", defaults to self>]"
			end
			return "[<" .. label .. ', defaults to "' .. tostring(def) .. '">]'
		end
		return "<" .. label .. ">"
	end

	local function wrapOptional(text, optionalFlag)
		if optionalFlag then return "[" .. text .. "]" end
		return text
	end

	local function stringUsage(spec)
		local label = (spec.hint and spec.hint ~= "") and spec.hint or "string"
		local body
		if spec.repeatMin or spec.takeRest then
			body = "{" .. label .. "}"
		else
			body = "<" .. label .. ">"
		end
		return wrapOptional(body, specOptional(spec))
	end

	local function numUsage(spec, plyRestriction)
		local lowerBound, upperBound = spec.min, spec.max
		if type(plyRestriction) == "string" and plyRestriction ~= "" and plyRestriction ~= "*" then
			local lowText, highText
			if plyRestriction:find(":", 1, true) then
				lowText, highText = plyRestriction:match("^([^:]*):([^:]*)$")
			else
				lowText, highText = plyRestriction, plyRestriction
			end
			lowerBound = tonumber(lowText)
			upperBound = tonumber(highText)
		end
		if spec.min then
			local explicitMin = tonumber(spec.min)
			if not lowerBound or lowerBound < explicitMin then lowerBound = explicitMin end
		end
		if spec.max then
			local explicitMax = tonumber(spec.max)
			if not upperBound or upperBound > explicitMax then upperBound = explicitMax end
		end

		local optionalFlag = specOptional(spec)
		local label = (spec.hint and spec.hint ~= "") and spec.hint or "number"
		if lowerBound ~= nil and upperBound ~= nil and lowerBound == upperBound then
			return "<" .. label .. ": " .. tostring(lowerBound) .. ">"
		end

		local hasDefault = spec.default ~= nil and spec.default ~= false
		local out = "<" .. label
		if lowerBound ~= nil or upperBound ~= nil or hasDefault or optionalFlag then out = out .. ": " end
		if lowerBound ~= nil then out = out .. tostring(lowerBound) .. "<=" end
		if lowerBound ~= nil or upperBound ~= nil then out = out .. "x" end
		if upperBound ~= nil then out = out .. "<=" .. tostring(upperBound) end
		if hasDefault or optionalFlag then
			if lowerBound ~= nil or upperBound ~= nil then out = out .. ", " end
			out = out .. "default " .. tostring(spec.default or 0)
		end
		out = out .. ">"
		return wrapOptional(out, optionalFlag)
	end

	local function boolRestrictedTo(plyRestriction)
		if type(plyRestriction) == "string" and plyRestriction ~= "" and plyRestriction ~= "*" then
			return toBoolClient(plyRestriction)
		end
		return nil
	end

	local function boolUsage(spec, plyRestriction)
		local forced = boolRestrictedTo(plyRestriction)
		local out = "<"
		if spec.hint and spec.hint ~= "" then out = out .. spec.hint .. ": " end
		if forced ~= nil then
			out = out .. (forced and "1>" or "0>")
		else
			out = out .. "0/1>"
		end
		return wrapOptional(out, specOptional(spec))
	end

	local function completePlayerArg(ply, spec, arg, isPlayers, plyRestriction)
		local allPlayers = (player and player.GetAll and player.GetAll()) or {}
		local targets
		if arg == "" then
			targets = {}
			for i = 1, #allPlayers do
				local p = allPlayers[i]
				if IsValid(p) and p:IsPlayer() then targets[#targets + 1] = p end
			end
		else
			local queryResult = getUsersClient(arg, true, ply)
			targets = type(queryResult) == "table" and queryResult or {}
		end
		targets = filterAllowedTargets(ply, spec, targets, plyRestriction)
		local labels = {}
		for i = 1, #targets do labels[i] = string.format('"%s"', targets[i]:Nick()) end
		table.sort(labels)
		if #labels == 0 then return { playerUsage(spec, isPlayers) } end
		return labels
	end

	local function resolveCompletes(spec, plyRestriction)
		local completes = spec.completes
		if type(plyRestriction) == "string" and plyRestriction ~= "" and plyRestriction ~= "*" then
			local allowed = splitCommaList(plyRestriction)
			if type(completes) ~= "table" or #completes == 0 or not spec.restrictToCompletes then
				return allowed
			end
			local allowedSet = {}
			for i = 1, #allowed do allowedSet[allowed[i]] = true end
			local intersection = {}
			for i = 1, #completes do
				if allowedSet[completes[i]] then intersection[#intersection + 1] = completes[i] end
			end
			return intersection
		end
		return completes
	end

	local function completeArg(ply, spec, arg, plyRestriction)
		local kind = spec.type
		if kind == "player" then
			return completePlayerArg(ply, spec, arg, false, plyRestriction)
		end
		if kind == "players" then
			return completePlayerArg(ply, spec, arg, true, plyRestriction)
		end
		if kind == "string" then
			if type(spec.autocomplete_fn) == "function" then
				local ok, custom = pcall(spec.autocomplete_fn, ply, arg, spec.rawSpec or spec, plyRestriction)
				if ok and type(custom) == "table" then return custom end
			end
			local options = resolveCompletes(spec, plyRestriction)
			if type(options) == "table" and #options > 0 then
				local filtered = {}
				local prefix = string.lower(arg or "")
				for i = 1, #options do
					local option = options[i]
					if type(option) == "string" and string.lower(option):sub(1, #prefix) == prefix then
						if option:find("%s") then option = '"' .. option .. '"' end
						filtered[#filtered + 1] = option
					end
				end
				if #filtered == 0 then return { stringUsage(spec) } end
				return filtered
			end
			return { stringUsage(spec) }
		end
		if kind == "num" then
			return { numUsage(spec, plyRestriction) }
		end
		if kind == "bool" then
			local forced = boolRestrictedTo(plyRestriction)
			local values = { boolUsage(spec, plyRestriction) }
			if forced ~= true then values[#values + 1] = "0" end
			if forced ~= false then values[#values + 1] = "1" end
			return values
		end
		return {}
	end

	local function findLastVisible(args)
		for i = #args, 1, -1 do
			local spec = args[i]
			if spec and not spec.invisible then return spec, i end
		end
		return args[#args], #args
	end

	local function needsQuotes(token)
		return token:find("%s") ~= nil
	end

	local function completeTranslated(entry, commandName, argsStr)
		argsStr = tostring(argsStr or "")
		local specs = entry.args or {}
		local lastVisible, lastVisibleIndex = findLastVisible(specs)
		local restConsumesAll = lastVisible and (lastVisible.takeRest or lastVisible.repeatMin) or false

		local accessTokens = {}
		if type(entry.accessTag) == "string" and entry.accessTag ~= "" then
			accessTokens = splitArgsTokens(entry.accessTag, "<", ">")
		end

		local words, quoteOpen = splitArgsULib(argsStr)
		local argumentNumber = #words
		local endsWithSeparator = argsStr == "" or (argsStr:sub(-1) == " " and not quoteOpen)
		if endsWithSeparator then argumentNumber = argumentNumber + 1 end

		local currentIndex = argumentNumber
		for i = 1, argumentNumber do
			if specs[i] and specs[i].invisible then currentIndex = currentIndex + 1 end
		end
		while specs[currentIndex] and specs[currentIndex].invisible do
			currentIndex = currentIndex + 1
		end

		if currentIndex > #specs and restConsumesAll then
			currentIndex = lastVisibleIndex
			argumentNumber = currentIndex
			for i = 1, argumentNumber do
				if specs[i] and specs[i].invisible then argumentNumber = argumentNumber - 1 end
			end
		end

		local finished = {}
		local pending = {}
		local repeating = lastVisible and lastVisible.repeatMin
		local boundary = argumentNumber
		if repeating then boundary = #words + (endsWithSeparator and 1 or 0) end
		for i = 1, #words do
			local piece = words[i]
			if needsQuotes(piece) then piece = '"' .. piece .. '"' end
			if i < argumentNumber or (repeating and i < boundary) then
				finished[#finished + 1] = piece
			else
				pending[#pending + 1] = piece
			end
		end
		local completedPrefix = trimStrLocal(table.concat(finished, " "))
		local partialText = stripQuotesULib(trimStrLocal(table.concat(pending, " ")))

		if entry.isOpposite and type(entry.oppositeArgs) == "table" and entry.oppositeArgs[currentIndex] ~= nil then
			local prefix = commandName .. " "
			if #completedPrefix > 0 then prefix = prefix .. completedPrefix .. " " end
			return { prefix .. tostring(entry.oppositeArgs[currentIndex]) }
		end

		local spec = currentIndex >= 1 and specs[currentIndex] or nil
		if not spec then return {} end

		if repeating then
			partialText = words[#words] or ""
			if argsStr == "" or (argsStr:sub(-1) == " " and not quoteOpen) then partialText = "" end
		end

		local caller = getCallerPly()
		local options = completeArg(caller, spec, partialText or "", accessTokens[argumentNumber])
		local commandPrefix = commandName .. " "
		if #completedPrefix > 0 then commandPrefix = commandPrefix .. completedPrefix .. " " end
		for i = 1, #options do
			options[i] = commandPrefix .. options[i]
		end
		return options
	end

	-------------------------------------------------------------------------------
	-- ULX3 routed command tree
	-------------------------------------------------------------------------------

	local function addEntryToTree(root, entry)
		local words = {}
		for w in string.gmatch(tostring(entry.cmd or entry.name or ""), "%S+") do
			words[#words + 1] = w
		end
		if #words == 0 or string.lower(words[1]) ~= "ulx" then return end

		local node = root
		for i = 1, #words do
			local lw = string.lower(words[i])
			node.children[lw] = node.children[lw] or { children = {}, __word = words[i] }
			node = node.children[lw]
			node.__word = words[i]
			node.__visible = true
		end
		node.entry = entry
		node.__autocomplete = function(cmdName, argStr)
			return completeTranslated(entry, cmdName, argStr)
		end
	end

	local function buildTree()
		local root = { children = {} }
		local entries = collectEntries()
		for i = 1, #entries do
			addEntryToTree(root, entries[i])
		end
		return root
	end

	-- ULX3 autocompleteCallback equivalent
	local function complete(commandName, argsStr)
		commandName = tostring(commandName or "ulx")
		argsStr = tostring(argsStr or ""):gsub("^%s*", "")

		local root = buildTree()
		local currTable = root.children[string.lower(commandName)]
		if not currTable then return {} end

		local fullName = commandName
		local remaining = argsStr
		local _, _, nextWord = remaining:find("^(%S+)%s")
		while nextWord and currTable.children[nextWord:lower()] do
			fullName = fullName .. " " .. nextWord
			currTable = currTable.children[nextWord:lower()]
			remaining = remaining:gsub(makePatternSafe(nextWord) .. "%s+", "", 1)
			_, _, nextWord = remaining:find("^(%S+)%s")
		end

		if not currTable.__autocomplete then
			local ret = {}
			for key, child in pairs(currTable.children) do
				if key:sub(1, remaining:len()) == remaining and child.__visible then
					ret[#ret + 1] = fullName .. " " .. child.__word
				end
			end
			table.sort(ret)
			return ret
		end
		return currTable.__autocomplete(fullName, remaining)
	end

	Console.complete = complete
	Console.splitArgsULib = splitArgsULib

	local function resolveEntry(args, entries)
		entries = entries or Console.commands or {}
		local best, bestConsumed
		for i = 1, #entries do
			local entry = entries[i]
			if entry._prefix == "ulx" then
				local sub = entry._subwords
				if #args >= #sub and (#sub > 0 or #args == 0) then
					local matched = true
					for j = 1, #sub do
						if string.lower(tostring(args[j])) ~= sub[j] then
							matched = false
							break
						end
					end
					if matched then
						if not best or #sub > bestConsumed then
							best = entry
							bestConsumed = #sub
						end
					end
				end
			end
		end
		return best, bestConsumed or 0
	end

	local function openMenuFromServer(ply, argv)
		local target = ply
		if not IsValid(target) or not target:IsPlayer() then target = getCallerPly() end
		if not IsValid(target) or not target:IsPlayer() then return end
		local guiNet = (ulx and ulx.GUI and ulx.GUI.NET) or "ulx4_gui"
		if not net or not net.Start then return end
		local tab = string.lower(tostring(argv and argv[1] or ""))
		if tab == "reload" then
			net.Start(guiNet)
			net.WriteString("reset_layout")
			net.Send(target)
			return
		end
		local validTabs = { cmds = true, groups = true, maps = true, settings = true, bans = true, mutes = true }
		if tab == "commands" then tab = "cmds" end
		if not validTabs[tab] then tab = "" end

		net.Start(guiNet)
		net.WriteString("open_tab")
		net.WriteString(tab)
		net.Send(target)
	end

	-- Tell ulx4/api.lua's Commands.ensureConsolePrefix that the "ulx" root command
	-- is already registered here with the full routed autocomplete.
	if API.console then
		API.console._bridgePrefixes = API.console._bridgePrefixes or {}
		API.console._bridgePrefixes["ulx"] = true
	end

	if concommand and concommand.Add then
		concommand.Add("ulx", function(ply, cmd, args)
			args = type(args) == "table" and args or {}

			if SERVER then
				local first = args[1] and string.lower(tostring(args[1])) or ""
				if first == "menu" then
					local argv = {}
					for i = 2, #args do argv[#argv + 1] = tostring(args[i]) end
					openMenuFromServer(ply, argv)
					return
				end
				local caller = ply
				if not IsValid(caller) then caller = getCallerPly() end
				if API.commands and API.commands.dispatchConsole then
					API.commands.dispatchConsole(caller, "ulx", args)
				end
				return
			end

			local entry, consumed = resolveEntry(args)
			if not entry then
				print("[ULX] Unknown command: ulx " .. table.concat(args, " "))
				return
			end
			local argv = {}
			for i = consumed + 1, #args do
				argv[#argv + 1] = tostring(args[i])
			end

			if entry.localOnly then
				if entry.name == "ulx menu" then
					local gui = ulx and ulx.GUI
					if not gui then return end
					local firstArg = string.lower(tostring(argv[1] or ""))
					if firstArg == "reload" then
						if gui.ResetLayout then gui.ResetLayout() end
						return
					end
					local validTabs = { cmds = true, groups = true, maps = true, settings = true, bans = true, mutes = true }
					local tab = firstArg
					if tab == "commands" then tab = "cmds" end
					if not validTabs[tab] then tab = "" end

					if tab == "" then
						if gui.Toggle then
							gui.Toggle()
						elseif not IsValid(gui.Frame) then
							gui.Open()
						else
							gui.Close()
						end
					elseif not IsValid(gui.Frame) then
						gui.ActiveTab = tab
						if gui.Open then gui.Open(nil, true) end
						if IsValid(gui.Frame) and gui.SelectTab then gui.SelectTab(tab) end
					else
						gui.SelectTab(tab)
					end
				end
				return
			end

			net.Start(Console.NET_RUN)
			net.WriteString(entry.name)
			net.WriteTable(argv)
			net.SendToServer()
		end, function(commandName, argsStr)
			return complete(commandName, argsStr)
		end, "ULX command")
	end
end
