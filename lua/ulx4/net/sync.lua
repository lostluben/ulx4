--[[
	ULX 4 client UCL synchronization (new API: ulx4.ucl.syncPlayer / syncAll)

	Server sends a compact snapshot of UCL.Groups and online UCL.Authed entries
	to clients so that client-side UCL checks (SpawnMenu permissions, legacy
	ULib.ucl.groups/authed readers, LocalPlayer():query, ...) work.

	Net protocol ("ulx4_ucl_sync"): WriteTable({ groups = {...}, authed = {...} })
]]

ulx4 = ulx4 or {}
local API = ulx4
local UCL = ulx.UCL
local Ucl = API.ucl

local NET = "ulx4_ucl_sync"
API.NET_UCL_SYNC = NET

local function copyMap(src)
	local out = {}
	if src then
		for k, v in pairs(src) do
			if type(k) == "string" and (v == true or type(v) == "string") then
				out[k] = v
			end
		end
	end
	return out
end

local function buildSnapshot()
	local groupsOut = {}
	for name, group in pairs(UCL.Groups) do
		groupsOut[name] = {
			allow = copyMap(group.Allows),
			inherit_from = group.InheritFrom or "",
			can_target = group.CanTarget or "",
		}
	end

	local authedOut = {}
	for uid, user in pairs(UCL.Authed) do
		local entry = {
			id = user.ID or "",
			group = user.Group or UCL.ACCESS_ALL,
			name = user.Name or "",
			allow = copyMap(user.Allows),
			deny = copyMap(user.Denies),
			guest = user.Guest and true or false,
		}
		authedOut[tostring(uid)] = entry
	end

	-- Mark listen host / singleplayer host ownership for client-side ownership checks
	local function markOwner(ply)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		local uid = tostring(ply:UniqueID())
		local user = UCL.Authed[uid]
		local entry = authedOut[uid]
		if not entry then
			entry = {
				id = (user and user.ID) or (ply.SteamID and ply:SteamID() or ""),
				group = (user and user.Group) or UCL.ACCESS_ALL,
				name = (user and user.Name) or (ply.Nick and ply:Nick() or ""),
				allow = copyMap(user and user.Allows),
				deny = copyMap(user and user.Denies),
				guest = user and user.Guest and true or false,
			}
			authedOut[uid] = entry
		end
		entry.owner = true
		if uid ~= "1" and not authedOut["1"] then
			authedOut["1"] = entry
		end
	end

	local allPlayers = (player and player.GetAll and player.GetAll()) or {}
	local markedOwner = false
	for i = 1, #allPlayers do
		local p = allPlayers[i]
		if IsValid(p) and p:IsPlayer() and p.IsListenServerHost then
			local ok, isHost = pcall(p.IsListenServerHost, p)
			if ok and isHost then
				markOwner(p)
				markedOwner = true
			end
		end
	end
	if not markedOwner and game and game.SinglePlayer and game.SinglePlayer() then
		local humans = (player and player.GetHumans and player.GetHumans()) or allPlayers
		if humans and humans[1] then markOwner(humans[1]) end
	end

	return { groups = groupsOut, authed = authedOut }
end

if SERVER then
	util.AddNetworkString(NET)

	function Ucl.syncPlayer(ply)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		local snapshot = buildSnapshot()
		net.Start(NET)
		net.WriteTable(snapshot)
		net.Send(ply)
	end

	function Ucl.syncAll()
		local recipients = player.GetHumans and player.GetHumans() or player.GetAll()
		if #recipients == 0 then return end
		local snapshot = buildSnapshot()
		net.Start(NET)
		net.WriteTable(snapshot)
		net.Send(recipients)
	end

	hook.Add("PlayerAuthed", "ULX4_UCLSyncAuthed", function(ply)
		timer.Simple(0, function()
			if IsValid(ply) then Ucl.syncPlayer(ply) end
		end)
	end)

	hook.Add("PlayerInitialSpawn", "ULX4_UCLSyncSpawn", function(ply)
		timer.Simple(0, function()
			if IsValid(ply) then Ucl.syncPlayer(ply) end
		end)
	end)

	hook.Add("PlayerDisconnected", "ULX4_UCLSyncLeave", function(ply)
		local uid = IsValid(ply) and ply:UniqueID() or nil
		if uid then UCL.Authed[tostring(uid)] = nil end
		timer.Simple(0, function()
			if Ucl.syncAll then Ucl.syncAll() end
		end)
	end)
else
	function Ucl.applyClientData(snapshot)
		if type(snapshot) ~= "table" then return end
		local groups = snapshot.groups or {}
		local authed = snapshot.authed or {}

		-- Groups: update UCL.Groups in place so ULib.ucl.groups references stay valid
		local removeGroups = {}
		for name in pairs(UCL.Groups) do
			if not groups[name] then removeGroups[#removeGroups + 1] = name end
		end
		for i = 1, #removeGroups do
			UCL.Groups[removeGroups[i]] = nil
		end

		for name, gd in pairs(groups) do
			local group = UCL.Groups[name]
			if not group then
				local inherit = gd.inherit_from ~= "" and gd.inherit_from or nil
				group = UCL.NewGroup(name, inherit)
			end
			group.Name = name
			group.Allows = copyMap(gd.allow)
			group.InheritFrom = (gd.inherit_from ~= "" and gd.inherit_from) or nil
			group.CanTarget = (gd.can_target ~= "" and gd.can_target) or nil
			UCL.Groups[name] = group
		end

		-- Authed: rebuilt in place so ULib.ucl.authed references stay valid
		for uid in pairs(UCL.Authed) do
			UCL.Authed[uid] = nil
		end
		for uid, ud in pairs(authed) do
			local record
			if ud.guest then
				record = UCL.NewGuest()
			else
				record = UCL.NewUser(ud.id or "", ud.group, ud.name)
			end
			record.ID = ud.id
			record.Group = ud.group or UCL.ACCESS_ALL
			record.Name = ud.name
			record.Allows = copyMap(ud.allow)
			record.Denies = copyMap(ud.deny)
			if ud.guest then record.Guest = true end
			if ud.owner then record.Owner = true end
			UCL.Authed[tostring(uid)] = record
		end

		-- Local host ownership (singleplayer / listen server host)
		if LocalPlayer and IsValid(LocalPlayer()) then
			local lp = LocalPlayer()
			local lpUID = tostring(lp:UniqueID())
			local rec = UCL.Authed[lpUID] or UCL.Authed["1"]
			local localOwner = false
			if rec and rec.Owner then localOwner = true end
			if game and game.SinglePlayer and game.SinglePlayer() then localOwner = true end
			if lp.IsListenServerHost then
				local ok, isHost = pcall(lp.IsListenServerHost, lp)
				if ok and isHost then localOwner = true end
			end

			if localOwner then
				local ownerRec = UCL.Authed[lpUID] or UCL.Authed["1"]
				if ownerRec then
					ownerRec.Owner = true
					UCL.Authed[lpUID] = ownerRec
					UCL.Authed["1"] = ownerRec
					if type(ownerRec.Allows) == "table" then
						setmetatable(ownerRec.Allows, { __index = function() return true end })
					end
				end
				for _, group in pairs(UCL.Groups) do
					if type(group.Allows) == "table" then
						setmetatable(group.Allows, { __index = function() return true end })
					end
				end
			end
		end

		if hook and hook.Run then
			pcall(hook.Run, "UCLChanged")
			if LocalPlayer then
				local lp = LocalPlayer()
				if IsValid(lp) then
					pcall(hook.Run, "UCLAuthed", lp)
				end
			end
		end
	end

	net.Receive(NET, function()
		local snapshot = net.ReadTable()
		if snapshot then
			Ucl.applyClientData(snapshot)
		end
	end)
end
