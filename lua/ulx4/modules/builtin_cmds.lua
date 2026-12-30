--[[
	Built-in command definitions registered through the ULX4 command engine.

	These commands show up in the Commands tab and can be invoked from the
	console or through chat aliases. They only rely on ulx4.* modules.
]]

ulx4 = ulx4 or {}
local API = ulx4
local Cmd = API.commands
local ARG = Cmd.args
local Chat = API.chat
local UCL = ulx.UCL
local Bans = API.bans

if not Cmd or not ARG or not Chat then return end

-------------------------------------------------------------------------------
-- Parameter helpers
-------------------------------------------------------------------------------

local function addPlayers(cmd, optional, hint)
	local spec = { type = ARG.PlayersArg, hint = hint or "target(s)" }
	if optional then spec[ARG.optional] = true end
	cmd:addParam(spec)
	return spec
end

local function addPlayer(cmd, optional, hint, default)
	local spec = { type = ARG.PlayerArg, hint = hint or "player", default = default or "^" }
	if optional then spec[ARG.optional] = true end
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

local function eachTarget(targets, fn)
	if type(targets) ~= "table" then return end
	for i = 1, #targets do
		local target = targets[i]
		if IsValid(target) then
			local ok, err = pcall(fn, target)
			if not ok then
				ErrorNoHalt("[ULX4] command target error: " .. tostring(err) .. "\n")
			end
		end
	end
end

local function getServerMaps()
	local out = {}
	if file and file.Find then
		local ok, maps = pcall(file.Find, "maps/*.bsp", "GAME")
		if ok and type(maps) == "table" then
			for i = 1, #maps do
				out[#out + 1] = tostring(maps[i]):gsub("%.bsp$", "")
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

local function mapExists(name)
	local maps = getServerMaps()
	for i = 1, #maps do
		if maps[i] == name then return true end
	end
	return false
end

local function isPlayerValid(ply)
	return IsValid(ply) and ply:IsPlayer()
end

-------------------------------------------------------------------------------
-- Utility
-------------------------------------------------------------------------------

do
	local cmd = Cmd.new("Utility", "ulx help", function(calling_ply)
		local names = {}
		local seen = {}
		for invokedName, cmdObj in pairs(Cmd.translatedCmds) do
			if type(cmdObj) == "table" and not cmdObj.raw and type(cmdObj.callback) == "function" then
				local lower = string.lower(tostring(invokedName))
				local isOpp = cmdObj.opposite and string.lower(tostring(cmdObj.opposite)) == lower
				if not isOpp and not seen[cmdObj] then
					local ok, allowed = pcall(UCL.Query, calling_ply, lower)
					if ok and allowed then
						seen[cmdObj] = true
						names[#names + 1] = lower
					end
				end
			end
		end
		table.sort(names)
		Chat.tsay(calling_ply, "ULX4 v" .. tostring(API.version) .. " commands: " .. ( #names > 0 and table.concat(names, ", ") or "none" ))
	end, "!help")
	cmd:defaultAccess(API.access.ALL)
	cmd:help("Lists commands you have access to.")
end

do
	local cmd = Cmd.new("Utility", "ulx version", function(calling_ply)
		Chat.tsay(calling_ply, "ULX4 v" .. tostring(API.version))
	end, "!version")
	cmd:defaultAccess(API.access.ALL)
	cmd:help("Prints the ULX4 version.")
end

do
	local cmd = Cmd.new("Utility", "ulx who", function(calling_ply)
		local parts = {}
		local humans = player.GetHumans and player.GetHumans() or player.GetAll()
		for i = 1, #humans do
			local p = humans[i]
			if isPlayerValid(p) then
				parts[#parts + 1] = string.format("%s (%s)", p:Nick(), tostring(UCL.GetUserGroup(p)))
			end
		end
		table.sort(parts)
		Chat.console(calling_ply, "Players (" .. #parts .. "): " .. table.concat(parts, ", "))
	end, "!who")
	cmd:defaultAccess(API.access.ALL)
	cmd:help("Lists connected players and their groups.")
end

do
	local cmd = Cmd.new("Utility", "ulx thetime", function(calling_ply)
		Chat.tsay(calling_ply, "Server time: " .. os.date("%c"))
	end, "!thetime")
	cmd:defaultAccess(API.access.ALL)
	cmd:help("Prints the server time.")
end

do
	local function reportNoclipError(calling_ply, message)
		if IsValid(calling_ply) and calling_ply.IsPlayer and calling_ply:IsPlayer() then
			Chat.error(calling_ply, message)
		elseif Msg then
			Msg("[ULX4] " .. message .. "\n")
		end
	end

	local function observerTimerName(target)
		local id
		if target.SteamID64 then
			local ok, value = pcall(target.SteamID64, target)
			if ok and value and value ~= "" then id = tostring(value) end
		end
		if not id and target.SteamID then id = tostring(target:SteamID() or "") end
		return "AdminObserver_" .. tostring(id)
	end

	local function setTreeTransmit(ent, viewer, blocked)
		if ent == viewer or not IsValid(ent) or not IsValid(viewer) then return end
		if ent.SetPreventTransmit then
			pcall(ent.SetPreventTransmit, ent, viewer, blocked)
		end
		if ent.GetChildren then
			local ok, children = pcall(ent.GetChildren, ent)
			if ok and type(children) == "table" then
				for i = 1, #children do
					setTreeTransmit(children[i], viewer, blocked)
				end
			end
		end
	end

	local function setObserverTransmit(target, blocked)
		local everyone = player.GetAll()
		for i = 1, #everyone do
			setTreeTransmit(target, everyone[i], blocked)
		end
	end

	local function leaveAdminObserver(target)
		local tKey = observerTimerName(target)
		if timer and timer.Remove then timer.Remove(tKey) end
		if target.SetMoveType then pcall(target.SetMoveType, target, MOVETYPE_WALK) end
		if not target.Was_GodEnabled and target.GodDisable then
			pcall(target.GodDisable, target)
		end
		target.Was_GodEnabled = nil

		local roleName
		if target.GetRoleName then
			local ok, value = pcall(target.GetRoleName, target)
			if ok then roleName = value end
		end
		if roleName ~= "SCP173" and target.SetNoDraw then
			pcall(target.SetNoDraw, target, false)
		end
		if target.SetNoCollideWithTeammates then pcall(target.SetNoCollideWithTeammates, target, false) end
		if target.SetNoTarget then pcall(target.SetNoTarget, target, false) end
		setObserverTransmit(target, false)
	end

	local function enterAdminObserver(target)
		target.Was_GodEnabled = false
		if target.HasGodMode then
			local ok, enabled = pcall(target.HasGodMode, target)
			if ok and enabled then target.Was_GodEnabled = true end
		end
		if target.SetMoveType then pcall(target.SetMoveType, target, MOVETYPE_NOCLIP) end
		if target.GodEnable then pcall(target.GodEnable, target) end
		if target.SetNoDraw then pcall(target.SetNoDraw, target, true) end
		if target.SetNoTarget then pcall(target.SetNoTarget, target, true) end
		if target.SetNoCollideWithTeammates then pcall(target.SetNoCollideWithTeammates, target, true) end
		setObserverTransmit(target, true)

		if timer and timer.Create then
			local tKey = observerTimerName(target)
			if timer.Remove then timer.Remove(tKey) end
			timer.Create(tKey, 1, 0, function()
				if not IsValid(target) then
					if timer and timer.Remove then timer.Remove(tKey) end
					return
				end
				if target:GetMoveType() ~= MOVETYPE_NOCLIP then
					setObserverTransmit(target, false)
					if timer and timer.Remove then timer.Remove(tKey) end
					return
				end
				setObserverTransmit(target, true)
			end)
		end
	end

	local function toggleNoclip(calling_ply, targets)
		eachTarget(targets, function(target)
			if target.NoNoclip then
				reportNoclipError(calling_ply, target:Nick() .. " 当前禁止使用穿墙。")
				return
			end
			local moveType = target:GetMoveType()
			if moveType == MOVETYPE_NOCLIP then
				leaveAdminObserver(target)
			elseif moveType == MOVETYPE_WALK then
				enterAdminObserver(target)
			else
				reportNoclipError(calling_ply, target:Nick() .. " 当前状态无法切换穿墙。")
			end
		end)
	end
	if ulx then ulx.noclip = toggleNoclip end
	local cmd = Cmd.new("Utility", "ulx noclip", toggleNoclip, "!noclip")
	addPlayers(cmd, true, "target(s)")
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Toggles noclip on the target player(s).")
end

do
	local cmd = Cmd.new("Utility", "ulx map", function(calling_ply, mapName, gamemode)
		mapName = tostring(mapName or "")
		gamemode = tostring(gamemode or "")
		if mapName == "" or not mapExists(mapName) then
			Chat.error(calling_ply, "地图无效：" .. mapName)
			return
		end
		if gamemode ~= "" and not gamemode:match("^[%w_]+$") then
			Chat.error(calling_ply, "游戏模式无效：" .. gamemode)
			return
		end
		if SERVER and game and game.ConsoleCommand then
			if gamemode ~= "" then game.ConsoleCommand("gamemode " .. gamemode .. "\n") end
			game.ConsoleCommand("changelevel " .. mapName .. "\n")
		end
	end, "!map")
	addString(cmd, "map", false, nil, getServerMaps())
	addString(cmd, "gamemode", true, nil, getServerGamemodes())
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Changes the map (optional gamemode).")
end

do
	local cmd = Cmd.new("Utility", "ulx kick", function(calling_ply, target_plys, reason)
		local kicked = 0
		eachTarget(target_plys, function(target)
			Bans.kick(target, reason and reason ~= "" and reason or nil, calling_ply)
			kicked = kicked + 1
		end)
		if kicked > 0 then
			Chat.tsay(calling_ply, "Kicked " .. kicked .. " player(s).")
		end
	end, "!kick")
	addPlayers(cmd, false, "target(s)")
	addRest(cmd, "reason", true)
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Kicks the target player(s).")
end

-------------------------------------------------------------------------------
-- Fun
-------------------------------------------------------------------------------

do
	local cmd = Cmd.new("Fun", "ulx slap", function(calling_ply, target_plys, damage)
		damage = tonumber(damage) or 0
		eachTarget(target_plys, function(target)
			local vel = Vector(math.random(-200, 200), math.random(-200, 200), 220)
			target:SetVelocity(vel)
			if damage > 0 then
				target:TakeDamage(damage, isPlayerValid(calling_ply) and calling_ply or target, target)
			end
		end)
	end, "!slap")
	addPlayers(cmd, false, "target(s)")
	addNum(cmd, "damage", true, 0, 0, 100)
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Slaps the target player(s) (optional damage).")
end

do
	local cmd = Cmd.new("Fun", "ulx slay", function(calling_ply, target_plys)
		eachTarget(target_plys, function(target)
			target:Kill()
		end)
	end, "!slay")
	addPlayers(cmd, false, "target(s)")
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Kills the target player(s).")
end

do
	local cmd = Cmd.new("Fun", "ulx freeze", function(calling_ply, target_plys)
		eachTarget(target_plys, function(target) target:Freeze(true) end)
	end, "!freeze")
	addPlayers(cmd, false, "target(s)")
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Freezes the target player(s).")
end

do
	local cmd = Cmd.new("Fun", "ulx unfreeze", function(calling_ply, target_plys)
		eachTarget(target_plys, function(target) target:Freeze(false) end)
	end, "!unfreeze")
	addPlayers(cmd, false, "target(s)")
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Unfreezes the target player(s).")
end

do
	local cmd = Cmd.new("Fun", "ulx god", function(calling_ply, target_plys)
		eachTarget(target_plys, function(target) target:GodEnable() end)
	end, "!god")
	addPlayers(cmd, true, "target(s)")
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Enables god mode on the target player(s).")
end

do
	local cmd = Cmd.new("Fun", "ulx ungod", function(calling_ply, target_plys)
		eachTarget(target_plys, function(target) target:GodDisable() end)
	end, "!ungod")
	addPlayers(cmd, true, "target(s)")
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Disables god mode on the target player(s).")
end

do
	local cmd = Cmd.new("Fun", "ulx ignite", function(calling_ply, target_plys)
		eachTarget(target_plys, function(target) target:Ignite(30) end)
	end, "!ignite")
	addPlayers(cmd, false, "target(s)")
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Ignites the target player(s).")
end

do
	local cmd = Cmd.new("Fun", "ulx unignite", function(calling_ply, target_plys)
		eachTarget(target_plys, function(target) target:Extinguish() end)
	end, "!unignite")
	addPlayers(cmd, false, "target(s)")
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Extinguishes the target player(s).")
end

do
	local cmd = Cmd.new("Fun", "ulx hp", function(calling_ply, target_plys, amount)
		amount = math.floor(tonumber(amount) or 100)
		eachTarget(target_plys, function(target) target:SetHealth(amount) end)
	end, "!hp")
	addPlayers(cmd, false, "target(s)")
	addNum(cmd, "health", false, 100, 1, 100000)
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Sets the target player(s)' health.")
end

do
	local cmd = Cmd.new("Fun", "ulx armor", function(calling_ply, target_plys, amount)
		amount = math.floor(tonumber(amount) or 0)
		eachTarget(target_plys, function(target) target:SetArmor(amount) end)
	end, "!armor")
	addPlayers(cmd, false, "target(s)")
	addNum(cmd, "armor", false, 0, 0, 100000)
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Sets the target player(s)' armor.")
end

do
	local cmd = Cmd.new("Fun", "ulx strip", function(calling_ply, target_plys)
		eachTarget(target_plys, function(target) target:StripWeapons() end)
	end, "!strip")
	addPlayers(cmd, false, "target(s)")
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Strips weapons from the target player(s).")
end

-------------------------------------------------------------------------------
-- Teleport
-------------------------------------------------------------------------------

do
	local cmd = Cmd.new("Teleport", "ulx goto", function(calling_ply, target)
		if not isPlayerValid(calling_ply) then return end
		if not isPlayerValid(target) then
			Chat.error(calling_ply, "目标玩家无效。")
			return
		end
		calling_ply:SetPos(target:GetPos())
	end, "!goto")
	addPlayer(cmd, false, "target")
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Teleports you to the target player.")
end

do
	local cmd = Cmd.new("Teleport", "ulx bring", function(calling_ply, target_plys)
		if not isPlayerValid(calling_ply) then return end
		local pos = calling_ply:GetPos()
		eachTarget(target_plys, function(target)
			target:SetPos(pos)
		end)
	end, "!bring")
	addPlayers(cmd, false, "target(s)")
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Brings the target player(s) to you.")
end

do
	local cmd = Cmd.new("Teleport", "ulx teleport", function(calling_ply, target_plys, destination)
		local pos
		if isPlayerValid(destination) then
			pos = destination:GetPos()
		elseif isPlayerValid(calling_ply) then
			pos = calling_ply:GetPos()
		end
		if not pos then return end
		eachTarget(target_plys, function(target)
			target:SetPos(pos)
		end)
	end, "!teleport")
	addPlayers(cmd, false, "target(s)")
	addPlayer(cmd, true, "destination", "^")
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Teleports target player(s) to a destination player.")
end

-------------------------------------------------------------------------------
-- Chat
-------------------------------------------------------------------------------

do
	local cmd = Cmd.new("Chat", "ulx asay", function(calling_ply, message)
		if ulx.asay then
			ulx.asay(calling_ply, message)
		else
			Chat.tsay(calling_ply, message)
		end
	end, "!asay", true)
	addRest(cmd, "message", false)
	cmd:defaultAccess(API.access.ALL)
	cmd:help("Sends a message to online admins.")
end

do
	local cmd = Cmd.new("Chat", "ulx psay", function(calling_ply, target, message)
		if not isPlayerValid(target) then
			Chat.error(calling_ply, "目标玩家无效。")
			return
		end
		local senderName = isPlayerValid(calling_ply) and calling_ply:Nick() or "Console"
		Chat.noPrefix(target, "(PM) " .. senderName .. ": " .. tostring(message))
		if isPlayerValid(calling_ply) then
			Chat.noPrefix(calling_ply, "(PM -> " .. target:Nick() .. ") " .. tostring(message))
		end
	end, "!psay", true)
	addPlayer(cmd, false, "player")
	addRest(cmd, "message", false)
	cmd:defaultAccess(API.access.ALL)
	cmd:help("Sends a private message to a player.")
end

do
	local cmd = Cmd.new("Chat", "ulx csay", function(calling_ply, message)
		if ulx.csay then
			ulx.csay(calling_ply, message)
		else
			Chat.csay(nil, message, Color(255, 255, 255, 255), 5, 0.5)
		end
	end, "!csay", true)
	addRest(cmd, "message", false)
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Shows a message in the center of everyone's screen.")
end

do
	local cmd = Cmd.new("Chat", "ulx tsay", function(calling_ply, message)
		if ulx.tsay then
			ulx.tsay(calling_ply, message)
		else
			local senderName = isPlayerValid(calling_ply) and calling_ply:Nick() or "Console"
			Chat.tsay(nil, "[ADMIN] " .. senderName .. ": " .. tostring(message))
		end
	end, "!tsay", true)
	addRest(cmd, "message", false)
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Sends an admin message to all players.")
end

-------------------------------------------------------------------------------
-- User Management / Superadmin
-------------------------------------------------------------------------------

do
	local cmd = Cmd.new("User Management", "ulx ban", function(calling_ply, target_plys, minutes, reason)
		minutes = tonumber(minutes) or 0
		if Bans and Bans.ban then
			eachTarget(target_plys, function(target)
				Bans.ban(target, minutes, reason and reason ~= "" and reason or nil, calling_ply)
			end)
		end
	end, "!ban")
	addPlayers(cmd, false, "target(s)")
	addNum(cmd, "time (0 = permanent)", true, 0, 0, nil, true)
	addRest(cmd, "reason", true)
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Bans the target player(s).")
end

do
	local cmd = Cmd.new("User Management", "ulx unban", function(calling_ply, steamid)
		steamid = string.Trim(tostring(steamid or ""))
		if not API.util.isValidSteamID(steamid) then
			Chat.error(calling_ply, "Invalid SteamID: " .. steamid)
			return
		end
		if Bans and Bans.unban then
			Bans.unban(steamid, calling_ply)
			Chat.tsay(calling_ply, "Unbanned " .. steamid)
		end
	end, "!unban")
	addString(cmd, "steamid", false)
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Removes a ban by SteamID.")
end

do
	local cmd = Cmd.new("Rcon", "ulx rcon", function(calling_ply, command)
		command = tostring(command or "")
		if command == "" then
			Chat.error(calling_ply, "No command specified.")
			return
		end
		if SERVER and game and game.ConsoleCommand then
			game.ConsoleCommand(command .. "\n")
			Chat.tsay(calling_ply, "Executed server command.")
		end
	end, "!rcon")
	addRest(cmd, "command", false)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Executes a command on the server console.")
end

do
	local cmd = Cmd.new("Rcon", "ulx luarun", function(calling_ply, command)
		command = tostring(command or "")
		if command == "" then
			Chat.error(calling_ply, "No Lua code specified.")
			return
		end
		local returnResults = false
		if command:sub(1, 1) == "=" then
			command = "ulx4_eval_result" .. command
			returnResults = true
		end
		local ok, err = pcall(RunString, command)
		if not ok then
			Chat.error(calling_ply, "Lua error: " .. tostring(err))
			return
		end
		if returnResults then
			local result = rawget(_G, "ulx4_eval_result")
			local text
			if type(result) == "table" then
				local parts = {}
				for k, v in pairs(result) do
					parts[#parts + 1] = tostring(k) .. " = " .. tostring(v)
				end
				text = table.concat(parts, "\n")
			else
				text = tostring(result)
			end
			if IsValid(calling_ply) then
				Chat.console(calling_ply, "Result: " .. text)
			else
				print("Result: " .. text)
			end
		end
	end, "!luarun")
	addRest(cmd, "command", false)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Runs a Lua string on the server. Prefix '=' to print the result.")
end

do
	local cmd = Cmd.new("Rcon", "ulx exec", function(calling_ply, config)
		config = tostring(config or "")
		if config == "" then
			Chat.error(calling_ply, "No config specified.")
			return
		end
		if string.lower(config:sub(-4)) ~= ".cfg" then config = config .. ".cfg" end
		if not (file and file.Exists and file.Exists("cfg/" .. config, "GAME")) then
			Chat.error(calling_ply, "That config does not exist: " .. config)
			return
		end
		if SERVER and API.util and API.util.execFile then
			API.util.execFile(config)
		elseif SERVER and game and game.ConsoleCommand then
			game.ConsoleCommand("exec " .. config .. "\n")
		end
	end, "!exec")
	addString(cmd, "file", false)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Executes a config file from the server cfg directory.")
end

do
	local cmd = Cmd.new("Rcon", "ulx cexec", function(calling_ply, target_plys, command)
		command = tostring(command or "")
		if command == "" then
			Chat.error(calling_ply, "No command specified.")
			return
		end
		eachTarget(target_plys, function(target)
			target:ConCommand(command)
		end)
	end, "!cexec")
	addPlayers(cmd, false, "target(s)")
	addRest(cmd, "command", false)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Runs a console command on the target player(s).")
end

do
	local cmd = Cmd.new("Rcon", "ulx ent", function(calling_ply, classname, params)
		if not isPlayerValid(calling_ply) then
			Chat.error(calling_ply, "Can't create entities from dedicated server console.")
			return
		end
		classname = string.lower(tostring(classname or ""))
		local ent = ents and ents.Create and ents.Create(classname)
		if not IsValid(ent) then
			Chat.error(calling_ply, "Unknown entity type (" .. classname .. "), aborting.")
			return
		end
		local trace = calling_ply:GetEyeTrace()
		local vector = trace and trace.HitPos or calling_ply:GetPos()
		vector.z = vector.z + 20
		ent:SetPos(vector)
		params = tostring(params or "")
		if params ~= "" then
			params:gsub("([^|:\"]+)\"?:\"?([^|]+)", function(key, value)
				key = string.Trim(key)
				value = string.Trim(value)
				ent:SetKeyValue(key, value)
			end)
		end
		ent:Spawn()
		ent:Activate()
		if undo and undo.Create then
			undo.Create("ulx_ent")
			undo.AddEntity(ent)
			undo.SetPlayer(calling_ply)
			undo.Finish()
		end
	end, nil)
	addString(cmd, "classname", false)
	addRest(cmd, "<flag> : <value> |", true)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Spawns an entity at your crosshair position.")
end

do
	local cmd = Cmd.new("Rcon", "ulx sendlua", function(calling_ply, target_plys, code, bSilent)
		code = tostring(code or "")
		if code == "" or string.lower(code) == "lua" then
			Chat.error(calling_ply, "Please send a valid Lua string.")
			return
		end
		if type(target_plys) ~= "table" or #target_plys < 1 then
			Chat.error(calling_ply, "Please select one or more players.")
			return
		end
		for i = 1, #target_plys do
			local target = target_plys[i]
			if IsValid(target) then
				local ok, err = pcall(function() target:SendLua(code) end)
				if not ok then ErrorNoHalt("[ULX4] sendlua error: " .. tostring(err) .. "\n") end
			end
		end
		if not bSilent and IsValid(calling_ply) then
			Chat.tsay(calling_ply, "Sent Lua to " .. #target_plys .. " player(s).")
		end
	end, { "!slua", "!sendlua" })
	addPlayers(cmd, false, "target(s)")
	addRest(cmd, "lua", false)
	cmd:addParam({ type = ARG.BoolArg, invisible = true })
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Runs a Lua string on the target player(s).")
	local oppArgs = {}
	oppArgs[4] = true
	cmd:setOpposite("ulx ssendlua", oppArgs, "!ssendlua")
end

do
	local cmd = Cmd.new("Rcon", "ulx url", function(calling_ply, target_plys, url, bSilent)
		url = tostring(url or "")
		if url == "" then
			Chat.error(calling_ply, "No URL specified.")
			return
		end
		if string.find(string.lower(url), "porn", 1, true) then
			Chat.error(calling_ply, "Nice try...")
			return
		end
		local escaped = url:gsub("\\", "\\\\"):gsub('"', '\\"')
		for i = 1, #target_plys do
			local target = target_plys[i]
			if IsValid(target) then
				local ok, err = pcall(function() target:SendLua('gui.OpenURL("' .. escaped .. '")') end)
				if not ok then ErrorNoHalt("[ULX4] SendLua error: " .. tostring(err) .. "\n") end
			end
		end
		if not bSilent and IsValid(calling_ply) then
			Chat.tsay(calling_ply, "Opened URL on " .. #target_plys .. " player(s).")
		end
	end, { "!url", "!sendurl", "!openurl" })
	addPlayers(cmd, false, "target(s)")
	addRest(cmd, "url", false)
	cmd:addParam({ type = ARG.BoolArg, invisible = true })
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Opens a URL on the target player(s).")
	local oppArgs = {}
	oppArgs[4] = true
	cmd:setOpposite("ulx surl", oppArgs, "!surl")
end

-------------------------------------------------------------------------------
-- Voting commands (uses ulx4.vote + cl_gui_vote voting window)
-------------------------------------------------------------------------------

do
	local Vote = API.vote
	if not Vote then return end

	local function parseVoteOptions(raw)
		raw = tostring(raw or "")
		local opts = {}
		if raw:find("|", 1, true) then
			for part in string.gmatch(raw, "[^|]+") do
				part = string.Trim(part)
				if part ~= "" then opts[#opts + 1] = part end
			end
		elseif raw:find(",", 1, true) then
			for part in string.gmatch(raw, "[^,]+") do
				part = string.Trim(part)
				if part ~= "" then opts[#opts + 1] = part end
			end
		else
			local tokens
			if API.console and API.console.splitInput then
				tokens = API.console.splitInput(raw)
			else
				tokens = {}
				for w in string.gmatch(raw, "%S+") do tokens[#tokens + 1] = w end
			end
			for i = 1, #tokens do
				local part = string.Trim(tokens[i])
				if part ~= "" then opts[#opts + 1] = part end
			end
		end
		return opts
	end

	local function topResults(voteData)
		if not voteData or type(voteData.results) ~= "table" then return nil, 0, 0 end
		local winner, maxVotes, secondVotes = nil, 0, 0
		for id, count in pairs(voteData.results) do
			count = tonumber(count) or 0
			if count > maxVotes then
				secondVotes = maxVotes
				maxVotes = count
				winner = id
			elseif count > secondVotes then
				secondVotes = count
			end
		end
		return winner, maxVotes, secondVotes
	end

	local function cvarNum(name, default)
		local cv = GetConVar and GetConVar(name)
		if cv and cv.GetFloat then
			local ok, v = pcall(cv.GetFloat, cv)
			if ok and tonumber(v) then return tonumber(v) end
		end
		return default
	end

	local function cvarEnabled(name, default)
		local cv = GetConVar and GetConVar(name)
		if cv and cv.GetString then
			local ok, v = pcall(cv.GetString, cv)
			if ok then
				local s = string.lower(string.Trim(tostring(v or "")))
				if s == "0" or s == "false" or s == "" then return false end
				return true
			end
		end
		return default
	end

	local function yesPassed(voteData, ratio, minVotes)
		ratio = tonumber(ratio) or 0.5
		minVotes = tonumber(minVotes) or 0
		local yes = tonumber(voteData.results[1]) or 0
		local no = tonumber(voteData.results[2]) or 0
		return yes > no and yes > 0 and yes >= math.ceil((tonumber(voteData.voters) or 0) * ratio) and yes >= minVotes
	end

	local function mapAllowedForVote(mapName)
		if type(ulx.votemaps) == "table" and #ulx.votemaps > 0 then
			for i = 1, #ulx.votemaps do
				if ulx.votemaps[i] == mapName then return true end
			end
			return false
		end
		return true
	end

	local function scheduleMapChange(mapName, calling_ply)
		local vetotime = 30
		local cv = GetConVar and GetConVar("ulx_votemapVetotime")
		if cv and cv.GetString then
			local ok, val = pcall(cv.GetString, cv)
			if ok and tonumber(val) then vetotime = tonumber(val) end
		end

		local allHumans = (player.GetHumans and player.GetHumans()) or player.GetAll() or {}
		local humans = {}
		local admins = {}
		for i = 1, #allHumans do
			local p = allHumans[i]
			local isBot = false
			if IsValid(p) and p.IsBot then
				local okBot, botVal = pcall(p.IsBot, p)
				isBot = okBot and botVal == true
			end
			if IsValid(p) and p:IsPlayer() and not isBot then
				humans[#humans + 1] = p
				local ok, allowed = pcall(UCL.Query, p, "ulx veto")
				if ok and allowed then admins[#admins + 1] = p end
			end
		end

		local singlePlayer = game and game.SinglePlayer and game.SinglePlayer()
		if vetotime < 1 or #admins == 0 or singlePlayer or #humans <= 1 then
			Chat.tsay(nil, "地图投票通过：即将切换到 " .. mapName .. "。")
			if SERVER and game and game.ConsoleCommand then
				game.ConsoleCommand("changelevel " .. mapName .. "\n")
			end
			return
		end

		Vote.timedVeto = { map = mapName }
		Chat.tsay(nil, string.format("地图投票通过：%s。等待管理员确认（%d 秒）。", mapName, vetotime))
		for i = 1, #admins do
			Chat.tsay(admins[i], "如需否决本次换图，请说 \"!veto\"。")
		end
		if timer and timer.Create then
			timer.Create("ULX4_VotemapVeto", vetotime, 1, function()
				if Vote.timedVeto and Vote.timedVeto.map == mapName then
					Vote.timedVeto = nil
					if SERVER and game and game.ConsoleCommand then
						game.ConsoleCommand("changelevel " .. mapName .. "\n")
					end
				end
			end)
		end
	end

	local voteCmd = Cmd.new("Voting", "ulx vote", function(calling_ply, title, optionsRaw)
		local options = parseVoteOptions(optionsRaw)
		if #options < 2 then
			Chat.error(calling_ply, "Provide at least 2 options (separate with | or spaces).")
			return
		end
		if Vote.active then
			Chat.error(calling_ply, "当前已有投票正在进行。")
			return
		end
		local ok, err = Vote.doVote(tostring(title or "Vote"), options, function(t)
			local winner, maxVotes = topResults(t)
			if winner then
				Chat.tsay(nil, string.format("投票结果：'%s' 胜出（%d/%d）。", tostring(t.options[winner]), maxVotes, t.voters))
			else
				Chat.tsay(nil, "投票结果：无人投票。")
			end
		end, 20)
		if not ok then Chat.error(calling_ply, tostring(err or "无法发起投票")) end
	end, "!vote")
	addString(voteCmd, "title", false)
	addRest(voteCmd, "options (a|b|c)", false)
	voteCmd:defaultAccess(API.access.ADMIN)
	voteCmd:help("Starts a public vote with custom options (e.g. Yes|No or A|B|C).")

	local stopvote = Cmd.new("Voting", "ulx stopvote", function(calling_ply)
		if not Vote.active then
			Chat.error(calling_ply, "当前没有正在进行的投票。")
			return
		end
		Vote.cancel()
		Chat.tsay(nil, "投票已停止。")
	end, "!stopvote")
	stopvote:defaultAccess(API.access.SUPERADMIN)
	stopvote:help("Stops the currently running vote.")

	local votemap = Cmd.new("Voting", "ulx votemap", function(calling_ply, mapName)
		if not cvarEnabled("ulx_votemapEnabled", true) then
			Chat.error(calling_ply, "服务器管理员已禁用换图投票命令。")
			return
		end
		mapName = string.Trim(tostring(mapName or ""))
		if mapName == "" then
			local maps = getServerMaps()
			if IsValid(calling_ply) then
				Chat.console(calling_ply, "Maps: " .. table.concat(maps, ", "))
			end
			return
		end
		mapName = mapName:gsub("%.bsp$", "")
		if not mapExists(mapName) then
			Chat.error(calling_ply, "地图无效：" .. mapName)
			return
		end
		if not mapAllowedForVote(mapName) then
			Chat.error(calling_ply, "该地图不在可投票列表内。")
			return
		end
		if Vote.active then
			Chat.error(calling_ply, "当前已有投票正在进行。")
			return
		end
		local ratio = cvarNum("ulx_votemapSuccessratio", 0.5)
		local minvotes = cvarNum("ulx_votemapMinvotes", 3)
		local ok, err = Vote.doVote("是否将地图切换为 " .. mapName .. "？", { "Yes", "No" }, function(t)
			if yesPassed(t, ratio, minvotes) then
				scheduleMapChange(mapName, calling_ply)
			else
				Chat.tsay(nil, "投票未通过：地图不变。")
			end
		end, 20)
		if not ok then Chat.error(calling_ply, tostring(err or "无法发起投票")) end
	end, "!votemap")
	addString(votemap, "map", true, nil, getServerMaps())
	votemap:defaultAccess(API.access.ALL)
	votemap:help("Starts a vote to change the map.")

	local votemap2 = Cmd.new("Voting", "ulx votemap2", function(calling_ply, mapsRaw)
		local rawList = parseVoteOptions(mapsRaw)
		local maps = {}
		local seen = {}
		for i = 1, #rawList do
			local name = string.Trim(rawList[i]):gsub("%.bsp$", "")
			if name ~= "" then
				if not mapExists(name) then
					Chat.error(calling_ply, "地图无效：" .. name)
					return
				end
				if not seen[name] then
					seen[name] = true
					maps[#maps + 1] = name
				end
			end
		end
		if #maps == 0 then
			Chat.error(calling_ply, "没有指定有效的地图。")
			return
		end
		if Vote.active then
			Chat.error(calling_ply, "当前已有投票正在进行。")
			return
		end

		local single = #maps == 1
		local options = single and { "Yes", "No" } or maps
		local title = single and ("是否将地图切换为 " .. maps[1] .. "？") or "是否从候选地图中切换一张？"
		local ratio = cvarNum("ulx_votemap2Successratio", 0.5)
		local minvotes = cvarNum("ulx_votemap2Minvotes", 3)
		local ok, err = Vote.doVote(title, options, function(t)
			if single then
				if yesPassed(t, ratio, minvotes) then
					scheduleMapChange(maps[1], calling_ply)
				else
					Chat.tsay(nil, "投票未通过：地图不变。")
				end
			else
				local winner, maxVotes, secondVotes = topResults(t)
				if winner and maxVotes > 0 and maxVotes > secondVotes and maxVotes >= math.ceil((tonumber(t.voters) or 0) * ratio) and maxVotes >= minvotes then
					scheduleMapChange(t.options[winner], calling_ply)
				else
					Chat.tsay(nil, "投票未通过：票数不足。")
				end
			end
		end, 30)
		if not ok then Chat.error(calling_ply, tostring(err or "无法发起投票")) end
	end, "!votemap2")
	addRest(votemap2, "map(s)", false, getServerMaps())
	votemap2:defaultAccess(API.access.ADMIN)
	votemap2:help("Starts a vote to change the map (one or multiple choices).")

	local veto = Cmd.new("Voting", "ulx veto", function(calling_ply)
		if not Vote.timedVeto then
			Chat.error(calling_ply, "当前没有可否决的换图决议。")
			return
		end
		Vote.timedVeto = nil
		if timer and timer.Remove then timer.Remove("ULX4_VotemapVeto") end
		Chat.tsay(nil, "已取消本次换图。")
	end, "!veto")
	veto:defaultAccess(API.access.ADMIN)
	veto:help("Cancels a successful map vote before the map changes.")

	local votekick = Cmd.new("Voting", "ulx votekick", function(calling_ply, target, reason)
		if not isPlayerValid(target) then
			Chat.error(calling_ply, "目标玩家无效。")
			return
		end
		local isHost = false
		local okHost, host = pcall(function() return target:IsListenServerHost() end)
		if okHost and host then isHost = true end
		if isHost then
			Chat.error(calling_ply, "该玩家不能被投票踢出。")
			return
		end
		if Vote.active then
			Chat.error(calling_ply, "当前已有投票正在进行。")
			return
		end
		reason = tostring(reason or "")
		local title = "是否踢出 " .. target:Nick() .. "？"
		if reason ~= "" then title = title .. " (" .. reason .. ")" end
		local ok, err = Vote.doVote(title, { "Yes", "No" }, function(t)
			if yesPassed(t, cvarNum("ulx_votekickSuccessratio", 0.6), cvarNum("ulx_votekickMinvotes", 2)) then
				if Bans and Bans.kick then Bans.kick(target, reason ~= "" and reason or nil, calling_ply) end
			else
				Chat.tsay(nil, "投票未通过：" .. target:Nick() .. " 不会被踢出。")
			end
		end, 20)
		if not ok then Chat.error(calling_ply, tostring(err or "无法发起投票")) end
	end, "!votekick")
	addPlayer(votekick, false, "player")
	addRest(votekick, "reason", true)
	votekick:defaultAccess(API.access.ADMIN)
	votekick:help("Starts a vote to kick a player.")

	local voteban = Cmd.new("Voting", "ulx voteban", function(calling_ply, target, minutes, reason)
		if not isPlayerValid(target) then
			Chat.error(calling_ply, "目标玩家无效。")
			return
		end
		local isHost, isBot = false, false
		local okHost, host = pcall(function() return target:IsListenServerHost() end)
		if okHost and host then isHost = true end
		local okBot, bot = pcall(function() return target:IsBot() end)
		if okBot and bot then isBot = true end
		if isHost or isBot then
			Chat.error(calling_ply, "该玩家不能被投票封禁。")
			return
		end
		if Vote.active then
			Chat.error(calling_ply, "当前已有投票正在进行。")
			return
		end
		minutes = tonumber(minutes) or 1440
		reason = tostring(reason or "")
		local title = string.format("是否封禁 %s %d 分钟？", target:Nick(), minutes)
		if reason ~= "" then title = title .. " (" .. reason .. ")" end
		local ok, err = Vote.doVote(title, { "Yes", "No" }, function(t)
			if yesPassed(t, cvarNum("ulx_votebanSuccessratio", 0.7), cvarNum("ulx_votebanMinvotes", 3)) then
				if Bans and Bans.ban then Bans.ban(target, minutes, reason ~= "" and reason or nil, calling_ply) end
			else
				Chat.tsay(nil, "投票未通过：" .. target:Nick() .. " 不会被封禁。")
			end
		end, 20)
		if not ok then Chat.error(calling_ply, tostring(err or "无法发起投票")) end
	end, "!voteban")
	addPlayer(voteban, false, "player")
	addNum(voteban, "time", true, 1440, 0, nil, true)
	addRest(voteban, "reason", true)
	voteban:defaultAccess(API.access.ADMIN)
	voteban:help("Starts a vote to ban a player.")
end
