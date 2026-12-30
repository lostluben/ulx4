if not SERVER then return end

local UCL = ulx.UCL
local API = ulx4

local ACCESS = "ulx reservedslots"

UCL.RegisterAccess(ACCESS, UCL.ACCESS_ADMIN, "Access reserved slots", "Other")

local function getCvarNumber(name, default)
	local cv = GetConVar(name)
	if not cv then return default end
	return tonumber(cv:GetString()) or default
end

local function getCvarBool(name, default)
	local cv = GetConVar(name)
	if not cv then return default end
	return (tonumber(cv:GetString()) or 0) ~= 0
end

local function isReservedPlayer(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return false end
	if not UCL.Authed[tostring(ply:UniqueID())] then return false end
	return UCL.Query(ply, ACCESS) == true
end

local function calcSlots(disconnect)
	local mode = getCvarNumber("ulx_rslotsMode", 0)
	if mode == 3 then return 1 end

	local slots = getCvarNumber("ulx_rslots", 2)
	if mode == 2 then return slots end

	if mode == 1 then
		local admins = 0
		local players = player.GetAll()
		for i = 1, #players do
			local target = players[i]
			if IsValid(target) and target:IsConnected() and isReservedPlayer(target) then
				admins = admins + 1
			end
		end
		if disconnect then admins = admins - 1 end
		if admins < 0 then admins = 0 end
		local reserved = slots - admins
		if reserved < 0 then reserved = 0 end
		return reserved
	end

	return 0
end

local function updateSlots(disconnect)
	local visible = getCvarBool("ulx_rslotsVisible", true)
	if not visible then
		local slots = calcSlots(disconnect)
		local max = game.MaxPlayers()
		game.ConsoleCommand("sv_visiblemaxplayers " .. (max - slots) .. "\n")
	end
end

hook.Add("PlayerDisconnected", "ULX4_RSlotsDisconnect", function(ply)
	updateSlots(false)
end)

hook.Add("ULXLoaded", "ULX4_RSlotsUpdate", function()
	updateSlots(false)
end)

local function checkPlayerAccess(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	local mode = getCvarNumber("ulx_rslotsMode", 0)
	if mode == 0 then return end

	local visible = getCvarBool("ulx_rslotsVisible", true)
	local slots = calcSlots(false)
	local cur = #player.GetAll()
	local max = game.MaxPlayers()

	if isReservedPlayer(ply) then
		if not visible then updateSlots(false) end

		if mode == 3 and cur + slots > max then
			local shortestPly
			local shortestTime = math.huge
			local players = player.GetAll()
			for i = 1, #players do
				local candidate = players[i]
				if IsValid(candidate) and candidate ~= ply and not isReservedPlayer(candidate) then
					if candidate:TimeConnected() < shortestTime then
						shortestTime = candidate:TimeConnected()
						shortestPly = candidate
					end
				end
			end
			if not shortestPly then return end
			if API.bans and API.bans.kick then
				API.bans.kick(shortestPly, "[ULX] Freeing slot. Sorry, you had the shortest connection time.")
			else
				shortestPly:Kick("[ULX] Freeing slot. Sorry, you had the shortest connection time.")
			end
		end
		return
	end

	if cur + slots > max then
		if API.util and API.util.queueFunctionCall and API.bans and API.bans.kick then
			API.util.queueFunctionCall(API.bans.kick, ply, "[ULX] Reserved slot, sorry!")
		else
			ply:Kick("[ULX] Reserved slot, sorry!")
		end
	end
end

hook.Add("PlayerAuthed", "ULX4_RSlotsAuth", checkPlayerAccess, HOOK_LOW)

hook.Add("PlayerInitialSpawn", "ULX4_RSlotsAuthBot", function(ply)
	if IsValid(ply) and ply:IsBot() then checkPlayerAccess(ply) end
end, HOOK_LOW)
