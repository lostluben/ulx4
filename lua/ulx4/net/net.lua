--[[
	Networking and replicated-setting helpers.

	Exposes csay output, player pseudo-invisibility, server-to-client RPC,
	replicated writable cvars, config execution and IP parsing helpers.
]]

ulx4 = ulx4 or {}
local API = ulx4
local Chat = API.chat
local Util = API.util

function Util.splitPort(ip)
	ip = tostring(ip or "")
	return ip:match("^([^:]+)") or ip
end

function Util.execFile(path)
	path = tostring(path or "")
	if CLIENT then
		if RunConsoleCommand then RunConsoleCommand("exec", path) end
	else
		if game and game.ConsoleCommand then
			local ok, err = pcall(game.ConsoleCommand, "exec " .. path .. "\n")
			if not ok then ErrorNoHalt("[ULX4] execFile error: " .. tostring(err) .. "\n") end
		elseif RunConsoleCommand then
			RunConsoleCommand("exec", path)
		end
	end
end

-------------------------------------------------------------------------------
-- Player helpers
-------------------------------------------------------------------------------

API.players = API.players or {}

function API.players.invisible(ply, bool, visibility)
	if not IsValid(ply) or not ply:IsPlayer() then return end

	if bool then
		visibility = tonumber(visibility) or 0
		pcall(function() ply:DrawShadow(false) end)
		pcall(function() ply:SetMaterial("models/effects/vol_light001") end)
		pcall(function() ply:SetRenderMode(RENDERMODE_TRANSALPHA) end)
		pcall(function() ply:Fire("alpha", visibility, 0) end)
		if ply.GetTable then
			local tbl = ply:GetTable()
			if tbl then tbl.ulx4_invis = { vis = visibility } end
		end
		local wep = ply.GetActiveWeapon and ply:GetActiveWeapon() or nil
		if IsValid(wep) then
			pcall(function() wep:SetRenderMode(RENDERMODE_TRANSALPHA) end)
			pcall(function() wep:Fire("alpha", visibility, 0) end)
			pcall(function() wep:SetMaterial("models/effects/vol_light001") end)
		end
	else
		pcall(function() ply:SetMaterial("") end)
		pcall(function() ply:SetRenderMode(RENDERMODE_NORMAL) end)
		pcall(function() ply:Fire("alpha", 255, 0) end)
		pcall(function() ply:DrawShadow(true) end)
		if ply.GetTable then
			local tbl = ply:GetTable()
			if tbl then tbl.ulx4_invis = nil end
		end
		local wep = ply.GetActiveWeapon and ply:GetActiveWeapon() or nil
		if IsValid(wep) then
			pcall(function() wep:SetMaterial("") end)
			pcall(function() wep:SetRenderMode(RENDERMODE_NORMAL) end)
			pcall(function() wep:Fire("alpha", 255, 0) end)
		end
	end
end

-------------------------------------------------------------------------------
-- csay (center screen message)
-------------------------------------------------------------------------------

local NET_CSAY = "ulx4_csay"
local csayState = nil

if SERVER then
	if util and util.AddNetworkString then util.AddNetworkString(NET_CSAY) end

	function Chat.csay(target, msg, color, duration, fade)
		msg = tostring(msg or "")
		color = color or Color(255, 255, 255, 255)
		duration = tonumber(duration) or 5
		fade = tonumber(fade) or 0.5

		net.Start(NET_CSAY)
		net.WriteString(msg)
		net.WriteColor(color)
		net.WriteFloat(duration)
		net.WriteFloat(fade)
		if target then
			net.Send(target)
		else
			net.Broadcast()
		end

		Chat.console(target, msg)
	end
else
	hook.Add("HUDPaint", "ULX4_CSayDraw", function()
		if not csayState then return end
		local dtime = CurTime() - csayState.start
		if dtime > csayState.duration then
			csayState = nil
			return
		end
		local alpha = 255
		local fade = csayState.fade
		if fade > 0 then
			if dtime < fade then
				alpha = (dtime / fade) * 255
			elseif csayState.duration - dtime < fade then
				alpha = ((csayState.duration - dtime) / fade) * 255
			end
		end
		local base = csayState.color
		local col = Color(base.r, base.g, base.b, math.Clamp(math.floor(alpha), 0, 255))
		draw.DrawText(csayState.msg, "TargetID", ScrW() * 0.5, ScrH() * 0.25, col, TEXT_ALIGN_CENTER)
	end)

	net.Receive(NET_CSAY, function()
		local msg = net.ReadString()
		local color = net.ReadColor()
		local duration = net.ReadFloat()
		local fade = net.ReadFloat()
		csayState = { msg = msg, color = color, duration = duration, fade = fade, start = CurTime() }
	end)

	function Chat.csay(target, msg, color, duration, fade)
		msg = tostring(msg or "")
		csayState = {
			msg = msg,
			color = color or Color(255, 255, 255, 255),
			duration = tonumber(duration) or 5,
			fade = tonumber(fade) or 0.5,
			start = CurTime(),
		}
		Msg(msg .. "\n")
	end
end

-------------------------------------------------------------------------------
-- Client RPC (server -> client function call)
-------------------------------------------------------------------------------

local NET_RPC = "ulx4_rpc"
API.rpc = API.rpc or {}

local function resolveGlobalPath(path)
	local current = _G
	for part in string.gmatch(tostring(path or ""), "[^%.]+") do
		if type(current) ~= "table" then return nil end
		current = current[part]
		if current == nil then return nil end
	end
	return current
end

if SERVER then
	if util and util.AddNetworkString then util.AddNetworkString(NET_RPC) end

	function API.rpc.send(targets, fnName, ...)
		net.Start(NET_RPC)
		net.WriteString(tostring(fnName))
		net.WriteTable({ ... })
		if targets == nil then
			net.Broadcast()
		else
			net.Send(targets)
		end
	end
else
	net.Receive(NET_RPC, function()
		local fnName = net.ReadString()
		local args = net.ReadTable() or {}
		local fn = resolveGlobalPath(fnName)
		if type(fn) ~= "function" then
			ErrorNoHalt("[ULX4] clientRPC: function not found: " .. tostring(fnName) .. "\n")
			return
		end
		local ok, err = pcall(fn, unpack(args))
		if not ok then
			ErrorNoHalt("[ULX4] clientRPC error in " .. tostring(fnName) .. ": " .. tostring(err) .. "\n")
		end
	end)
end

-------------------------------------------------------------------------------
-- Replicated writable (server owned) cvars
-- Replicated writable cvars (legacy update command: ulib_update_cvar)
-------------------------------------------------------------------------------

local NET_CVAR = "ulx4_cvar_sync"
API.cvars = API.cvars or {}

if SERVER then
	if util and util.AddNetworkString then util.AddNetworkString(NET_CVAR) end
	API.cvars._replicated = API.cvars._replicated or {}

	local function sendCvar(ply, data)
		net.Start(NET_CVAR)
		net.WriteString(data.svName)
		net.WriteString(data.clName)
		net.WriteString(tostring(data.default))
		net.WriteString(data.cvar:GetString())
		if ply then net.Send(ply) else net.Broadcast() end
	end

	function API.cvars.replicated(svName, clName, defaultValue, save, notify, access)
		svName = string.lower(tostring(svName))
		clName = string.lower(tostring(clName or svName))
		defaultValue = tostring(defaultValue == nil and "" or defaultValue)

		local flags = 0
		if save then flags = flags + FCVAR_ARCHIVE end
		if notify then flags = flags + FCVAR_NOTIFY end

		local cvar = GetConVar(svName) or CreateConVar(svName, defaultValue, flags)
		local data = API.cvars._replicated[svName]
		if not data then
			data = { svName = svName }
			API.cvars._replicated[svName] = data
		end
		data.clName = clName
		data.cvar = cvar
		data.default = defaultValue
		data.access = access

		sendCvar(nil, data)

		if not data._callbackAdded and cvars and cvars.AddChangeCallback then
			data._callbackAdded = true
			cvars.AddChangeCallback(svName, function(name, old, new)
				local d = API.cvars._replicated[svName]
				if not d then return end
				sendCvar(nil, d)
				local changedBy = d._changingPly
				d._changingPly = nil
				if hook and hook.Run then
					pcall(hook.Run, API.hooks.ReplicatedCvarChanged, svName, clName, changedBy, old, new)
				end
			end, "ULX4_RepCvar_" .. svName)
		end

		if hook and hook.Run then
			pcall(hook.Run, API.hooks.ReplicatedCvarChanged, svName, clName, nil, nil, cvar:GetString())
		end
		return cvar
	end

	hook.Add("PlayerInitialSpawn", "ULX4_SendRepCvars", function(ply)
		timer.Simple(1, function()
			if not IsValid(ply) then return end
			for _, data in pairs(API.cvars._replicated) do
				sendCvar(ply, data)
			end
		end)
	end)

	local function clientChangeCvar(ply, command, argv)
		local svName = string.lower(tostring(argv and argv[1] or ""))
		local newValue = argv and argv[2]
		if svName == "" or newValue == nil then return end
		local data = API.cvars._replicated[svName]
		if not data then return end
		local cvar = data.cvar
		local oldValue = cvar:GetString()
		if oldValue == newValue then return end

		local allowed = true
		if data.access and data.access ~= "" then
			local ok, has = pcall(function() return ulx.UCL.Query(ply, data.access) end)
			if not ok then ErrorNoHalt("[ULX4] cvar access check error: " .. tostring(has) .. "\n") end
			allowed = ok and has == true
		end
		if IsValid(ply) and not allowed then
			if API.chat and API.chat.error then
				API.chat.error(ply, "你没有权限修改该设置项（" .. svName .. "）：" .. tostring(ply.Nick and ply:Nick() or ""))
			end
			sendCvar(ply, data)
			return
		end

		data._changingPly = IsValid(ply) and ply or nil
		if RunConsoleCommand then RunConsoleCommand(svName, newValue) end
	end
	if concommand and concommand.Add then
		concommand.Add("ulib_update_cvar", clientChangeCvar, nil, nil, FCVAR_SERVER_CAN_EXECUTE or 0)
	end
else
	API.cvars._client = API.cvars._client or {}
	local clCvars = API.cvars._client

	function API.cvars.replicated(svName, clName, defaultValue)
		clName = string.lower(tostring(clName or svName))
		local cv = GetConVar(clName)
		if not cv and CreateClientConVar then
			cv = CreateClientConVar(clName, tostring(defaultValue == nil and "" or defaultValue), true, false)
		end
		return cv
	end

	local function clCvarChanged(clName, oldValue, newValue)
		local entry = clCvars[clName]
		if not entry or not entry.svName then return end
		if entry.ignore then
			entry.ignore = nil
			return
		end
		if RunConsoleCommand then
			RunConsoleCommand("ulib_update_cvar", entry.svName, newValue)
		end
	end

	net.Receive(NET_CVAR, function()
		local svName = net.ReadString()
		local clName = string.lower(net.ReadString())
		local default = net.ReadString()
		local current = net.ReadString()

		local entry = clCvars[clName]
		if not entry then
			entry = {}
			clCvars[clName] = entry
		end
		entry.svName = svName
		entry.default = default

		local cv = GetConVar(clName)
		if not cv and CreateClientConVar then
			CreateClientConVar(clName, default, true, false)
			cv = GetConVar(clName)
		end
		local oldValue = cv and cv:GetString() or nil

		if cv and oldValue ~= current then
			entry.ignore = true
			if RunConsoleCommand then RunConsoleCommand(clName, current) end
		end

		if not entry.hooked and cvars and cvars.AddChangeCallback then
			entry.hooked = true
			cvars.AddChangeCallback(clName, clCvarChanged, "ULX4_ClCvar_" .. clName)
		end

		if hook and hook.Run then
			pcall(hook.Run, API.hooks.ReplicatedCvarChanged, svName, clName, nil, oldValue, current)
		end
	end)
end
