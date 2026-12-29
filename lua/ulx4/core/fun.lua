--[[
	Fun, weapon, teleport and moderation commands (server side).

	Fun:        sslay, blind/unblind, cloak/uncloak, jail/unjail/jailtp,
	            maul, whip, ragdoll/unragdoll, unigniteall, playsound
	Weapons:    giveweapon (!give/!giveweapon), sgiveweapon
	Teleport:   adminzone, send, return
	Moderation: banid, spectate, debuginfo, resettodefaults
]]

if not SERVER then return end

ulx4 = ulx4 or {}
local API = ulx4
local Cmd = API.commands
local ARG = Cmd and Cmd.args
local Chat = API.chat
local Util = API.util
local UCL = ulx.UCL
local Bans = API.bans

if not Cmd or not ARG or not Chat then return end

local function addPlayers(cmd, optional, hint)
	local spec = { type = ARG.PlayersArg, hint = hint or "target(s)" }
	if optional then spec[ARG.optional] = true end
	cmd:addParam(spec)
	return spec
end

local function addPlayer(cmd, optional, hint, default, target, ignoreCanTarget)
	local spec = { type = ARG.PlayerArg, hint = hint or "player", default = default }
	if optional then spec[ARG.optional] = true end
	if target then spec.target = target end
	if ignoreCanTarget then spec.ignoreCanTarget = true end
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

local function addNum(cmd, hint, optional, default, min, max, allowTime)
	local spec = { type = ARG.NumArg, hint = hint or "number", default = default }
	if min then spec.min = min end
	if max then spec.max = max end
	if optional then spec[ARG.optional] = true end
	if allowTime then spec[ARG.allowTimeString] = true end
	cmd:addParam(spec)
	return spec
end

local function validPly(ply)
	return IsValid(ply) and ply:IsPlayer()
end

local function eachTarget(targets, fn)
	if type(targets) ~= "table" then return end
	for i = 1, #targets do
		local target = targets[i]
		if IsValid(target) then
			local ok, err = pcall(fn, target)
			if not ok then
				ErrorNoHalt("[ULX4] target error: " .. tostring(err) .. "\n")
			end
		end
	end
end

local function logAction(calling_ply, formatStr, ...)
	if ulx.fancyLogAdmin then
		local ok = pcall(ulx.fancyLogAdmin, calling_ply, formatStr, ...)
		if ok then return end
	end
	if print then
		print("[ULX] " .. tostring(formatStr))
	end
end

local function safeCall(target, method, ...)
	if type(target) ~= "table" and type(target) ~= "userdata" then return end
	local fn = target[method]
	if type(fn) == "function" then
		local ok = pcall(fn, target, ...)
		return ok
	end
	return false
end

-------------------------------------------------------------------------------
-- Fun commands
-------------------------------------------------------------------------------

do
	local cmd = Cmd.new("Fun", "ulx sslay", function(calling_ply, target_plys)
		eachTarget(target_plys, function(target)
			if target.InVehicle and target:InVehicle() then
				pcall(function() target:ExitVehicle() end)
			end
			if target.SetSpectator then
				pcall(function() target:SetSpectator() end)
			else
				target:Kill()
			end
		end)
		logAction(calling_ply, "#A quietly eliminated #T", target_plys)
	end, "!sslay")
	addPlayers(cmd, false, "target(s)")
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Silently slays the target player(s).")
end

do
	local cmd = Cmd.new("Fun", "ulx blind", function(calling_ply, target_plys, should_unblind)
		eachTarget(target_plys, function(target)
			if should_unblind then
				if target.SetNWBool then target:SetNWBool("ulx_blinded", false) end
				if target.SetDSP then pcall(function() target:SetDSP(0, true) end) end
			else
				if target.SetNWBool then target:SetNWBool("ulx_blinded", true) end
				if target.SetDSP then pcall(function() target:SetDSP(1, true) end) end
			end
		end)
	end, "!blind")
	addPlayers(cmd, false, "target(s)")
	cmd:addParam({ type = ARG.BoolArg, invisible = true })
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Blinds the target player(s).")
	local opp = {}
	opp[3] = true
	cmd:setOpposite("ulx unblind", opp, "!unblind")
end

do
	local cmd = Cmd.new("Fun", "ulx cloak", function(calling_ply, target_plys, should_uncloak)
		eachTarget(target_plys, function(target)
			if should_uncloak then
				if API.players and API.players.invisible then
					API.players.invisible(target, false, 255)
				elseif target.SetMaterial then
					target:SetMaterial("")
				end
				if target.SetNWBool then target:SetNWBool("ulx_cloaked", false) end
			else
				if API.players and API.players.invisible then
					API.players.invisible(target, true, 0)
				else
					if target.SetMaterial then target:SetMaterial("models/effects/vol_light001") end
					if target.SetRenderMode then target:SetRenderMode(RENDERMODE_TRANSALPHA) end
				end
				if target.SetNWBool then target:SetNWBool("ulx_cloaked", true) end
			end
		end)
	end, "!cloak")
	addPlayers(cmd, false, "target(s)")
	cmd:addParam({ type = ARG.BoolArg, invisible = true })
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Cloaks the target player(s).")
	local opp = {}
	opp[3] = true
	cmd:setOpposite("ulx uncloak", opp, "!uncloak")
end

do
	local cmd = Cmd.new("Fun", "ulx jail", function(calling_ply, target_plys, should_unjail)
		eachTarget(target_plys, function(target)
			if should_unjail then
				target.ulx_jailed = nil
				if target.Freeze then target:Freeze(false) end
				if target.SetNWBool then target:SetNWBool("ulx_jailed", false) end
			else
				target.ulx_jailed = true
				if target.Freeze then target:Freeze(true) end
				if target.SetNWBool then target:SetNWBool("ulx_jailed", true) end
			end
		end)
		if should_unjail then
			logAction(calling_ply, "#A released #T from jail", target_plys)
		else
			logAction(calling_ply, "#A locked #T in jail", target_plys)
		end
	end, "!jail")
	addPlayers(cmd, false, "target(s)")
	cmd:addParam({ type = ARG.BoolArg, invisible = true })
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Jails (freezes) the target player(s).")
	local opp = {}
	opp[3] = true
	cmd:setOpposite("ulx unjail", opp, "!unjail")
end

do
	local cmd = Cmd.new("Fun", "ulx jailtp", function(calling_ply, target_plys, should_unjail)
		local dest
		if validPly(calling_ply) then
			local trace = calling_ply.GetEyeTrace and calling_ply:GetEyeTrace() or nil
			if trace and trace.HitPos then
				dest = trace.HitPos
			else
				dest = calling_ply:GetPos()
			end
		end
		eachTarget(target_plys, function(target)
			if should_unjail then
				target.ulx_jailed = nil
				if target.Freeze then target:Freeze(false) end
				return
			end
			if dest then
				if target.InVehicle and target:InVehicle() then pcall(function() target:ExitVehicle() end) end
				target.ulx_prevpos = target:GetPos()
				target.ulx_prevang = target:EyeAngles()
				target:SetPos(dest)
			end
			target.ulx_jailed = true
			if target.Freeze then target:Freeze(true) end
			if target.SetNWBool then target:SetNWBool("ulx_jailed", true) end
		end)
	end, "!jailtp")
	addPlayers(cmd, false, "target(s)")
	cmd:addParam({ type = ARG.BoolArg, invisible = true })
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Teleports and jails the target player(s) at your crosshair.")
end

do
	local cmd = Cmd.new("Fun", "ulx maul", function(calling_ply, target_plys)
		eachTarget(target_plys, function(target)
			if target.Alive and not target:Alive() then return end
			local attacker = validPly(calling_ply) and calling_ply or target
			if target.SetHealth then target:SetHealth(1) end
			if target.TakeDamage then
				target:TakeDamage(1000, attacker, attacker)
			end
		end)
		logAction(calling_ply, "#A ripped apart #T", target_plys)
	end, "!maul")
	addPlayers(cmd, false, "target(s)")
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Mauls the target player(s).")
end

do
	local cmd = Cmd.new("Fun", "ulx whip", function(calling_ply, target_plys)
		eachTarget(target_plys, function(target)
			if target.SetVelocity then
				target:SetVelocity(Vector(math.random(-150, 150), math.random(-150, 150), math.random(250, 500)))
			end
			if target.TakeDamage then
				target:TakeDamage(5, validPly(calling_ply) and calling_ply or target, target)
			end
		end)
	end, "!whip")
	addPlayers(cmd, false, "target(s)")
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Whips the target player(s) into the air.")
end

do
	local cmd = Cmd.new("Fun", "ulx ragdoll", function(calling_ply, target_plys, should_unragdoll)
		eachTarget(target_plys, function(target)
			if should_unragdoll then
				if not safeCall(target, "UnRagdoll") then
					if target.Freeze then target:Freeze(false) end
					if target.SetMoveType then pcall(function() target:SetMoveType(MOVETYPE_WALK) end) end
				end
				if target.SetNWBool then target:SetNWBool("ulx_ragdolled", false) end
			else
				if not safeCall(target, "Ragdoll") then
					if target.Freeze then target:Freeze(true) end
				end
				if target.SetNWBool then target:SetNWBool("ulx_ragdolled", true) end
			end
		end)
	end, "!ragdoll")
	addPlayers(cmd, false, "target(s)")
	cmd:addParam({ type = ARG.BoolArg, invisible = true })
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Ragdolls the target player(s).")
	local opp = {}
	opp[3] = true
	cmd:setOpposite("ulx unragdoll", opp, "!unragdoll")
end

do
	local cmd = Cmd.new("Fun", "ulx unigniteall", function(calling_ply)
		for _, p in ipairs(player.GetAll()) do
			if IsValid(p) and p:IsPlayer() and p.Extinguish then
				pcall(function() p:Extinguish() end)
			end
		end
	end, "!unigniteall")
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Extinguishes all players.")
end

do
	local cmd = Cmd.new("Fun", "ulx playsound", function(calling_ply, soundPath)
		soundPath = string.Trim(tostring(soundPath or ""))
		if soundPath == "" then
			Chat.error(calling_ply, "未指定音效。")
			return
		end
		for _, p in ipairs(player.GetAll()) do
			if IsValid(p) and p:IsPlayer() and p.EmitSound then
				pcall(function() p:EmitSound(soundPath) end)
			end
		end
	end, "!playsound")
	addRest(cmd, "sound", false)
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Plays a sound for all players.")
end

-------------------------------------------------------------------------------
-- Weapons
-------------------------------------------------------------------------------

local BLOCKED_GIVE_LIST = {
	"ent_gocm_terminal",
	"ent_gocm_circle",
	"weapon_physgun",
	"gmod_tool",
	"weapon_flechettegun",
	"manhack_welder",
	"obr_call",
}
local blockedGiveLookup = {}
for i = 1, #BLOCKED_GIVE_LIST do
	local id = BLOCKED_GIVE_LIST[i]
	blockedGiveLookup[id] = true
	blockedGiveLookup[string.lower(id)] = true
end

local function isRestrictedGive(calling_ply, item)
	if validPly(calling_ply) then
		local ok, super = pcall(function() return UCL.IsSuperAdmin(calling_ply) end)
		if ok and super then return false end
		if calling_ply.IsSuperAdmin then
			local ok2, super2 = pcall(function() return calling_ply:IsSuperAdmin() end)
			if ok2 and super2 then return false end
		end
	end
	if type(item) ~= "string" then return false end
	return blockedGiveLookup[item] == true or blockedGiveLookup[string.lower(item)] == true
end

do
	local cmd = Cmd.new("Fun", "ulx giveweapon", function(calling_ply, target_plys, weapon)
		weapon = tostring(weapon or "")
		if weapon == "" then
			Chat.error(calling_ply, "未指定武器。")
			return
		end
		if isRestrictedGive(calling_ply, weapon) then
			Chat.error(calling_ply, "你无权发放该武器。")
			return
		end
		local affected = {}
		eachTarget(target_plys, function(target)
			if target.Alive and not target:Alive() then
				Chat.error(calling_ply, target:Nick() .. " 已死亡！")
				return
			end
			target.IsLooting = true
			local wep = target.Give and target:Give(weapon) or nil
			if IsValid(wep) and weapon == "weapon_physgun" then
				if wep.SetHoldType then pcall(function() wep:SetHoldType("gauss") end) end
			end
			target.IsLooting = false
			affected[#affected + 1] = target
		end)
		if #affected > 0 then
			logAction(calling_ply, "#A handed #T weapon #s", affected, weapon)
		end
	end, { "!give", "!giveweapon" })
	addPlayers(cmd, false, "target(s)")
	addString(cmd, "weapon name", false)
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Gives a weapon to the target player(s).")
end

do
	local cmd = Cmd.new("Fun", "ulx sgiveweapon", function(calling_ply, target_plys, weapon)
		weapon = tostring(weapon or "")
		if weapon == "" then
			Chat.error(calling_ply, "未指定武器。")
			return
		end
		if isRestrictedGive(calling_ply, weapon) then return end
		eachTarget(target_plys, function(target)
			if target.Alive and not target:Alive() then return end
			target.IsLooting = true
			if target.Give then target:Give(weapon) end
			target.IsLooting = false
		end)
	end, nil)
	addPlayers(cmd, false, "target(s)")
	addString(cmd, "weapon name", false)
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Silently gives a weapon to the target player(s).")
end

-------------------------------------------------------------------------------
-- Teleport: adminzone / send / return
-------------------------------------------------------------------------------

do
	local cmd = Cmd.new("Teleport", "ulx adminzone", function(calling_ply, target)
		if not validPly(target) then
			Chat.error(calling_ply, "目标玩家无效。")
			return
		end
		target.ulx_prevpos = target:GetPos()
		target.ulx_prevang = target:EyeAngles()
		if target.InVehicle and target:InVehicle() then pcall(function() target:ExitVehicle() end) end
		target:SetPos(Vector(math.random(-1826, -1994), math.random(-5950, -6188), 14963.031250))
	end, "!adminzone")
	addPlayer(cmd, false, "player", "^")
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Teleports a player to the admin zone.")
end

local function findSpotAround(dest, mover)
	if not validPly(dest) then return nil end
	local base = dest.GetPos and dest:GetPos() or Vector(0, 0, 0)
	local yaw = dest.EyeAngles and dest:EyeAngles().yaw or 0
	local dirs = {
		math.NormalizeAngle(yaw - 180),
		math.NormalizeAngle(yaw + 90),
		math.NormalizeAngle(yaw - 90),
		yaw,
	}
	for i = 1, #dirs do
		local offset = Angle(0, dirs[i], 0):Forward() * 47
		local pos = base + offset
		local blocked = false
		if util and util.TraceHull then
			local tr = util.TraceHull({
				start = base + Vector(0, 0, 32),
				endpos = pos + Vector(0, 0, 32),
				mins = Vector(-16, -16, 0),
				maxs = Vector(16, 16, 72),
				filter = { dest, mover },
			})
			blocked = tr and tr.Hit
		end
		if not blocked then return pos end
	end
	return base + Angle(0, dirs[1], 0):Forward() * 47
end

do
	local cmd = Cmd.new("Teleport", "ulx send", function(calling_ply, target_from, target_to)
		if not validPly(target_from) or not validPly(target_to) then
			Chat.error(calling_ply, "目标玩家无效。")
			return
		end
		if target_from == target_to then
			Chat.error(calling_ply, "不能将同一玩家同时作为起点和终点。")
			return
		end
		if target_from.InVehicle and target_from:InVehicle() then pcall(function() target_from:ExitVehicle() end) end
		local newpos = findSpotAround(target_to, target_from)
		if not newpos then
			Chat.error(calling_ply, "周围找不到合适的放置位置。")
			return
		end
		target_from.ulx_prevpos = target_from:GetPos()
		target_from.ulx_prevang = target_from:EyeAngles()
		target_from:SetPos(newpos)
		if target_from.SetEyeAngles then
			target_from:SetEyeAngles((target_from:GetPos() - target_to:GetPos()):Angle())
		end
		if target_from.SetLocalVelocity then target_from:SetLocalVelocity(Vector(0, 0, 0)) end
		logAction(calling_ply, "#A moved #T next to #T", target_from, target_to)
	end, "!send")
	addPlayer(cmd, false, "target", "^")
	addPlayer(cmd, false, "destination", "^", nil, true)
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Transports one player to another player.")
end

do
	local cmd = Cmd.new("Teleport", "ulx return", function(calling_ply, target_plys)
		eachTarget(target_plys or {}, function(target)
			if not target.ulx_prevpos then
				Chat.error(calling_ply, target:Nick() .. " 没有可返回的历史位置。")
				return
			end
			if ulx.getExclusive and ulx.getExclusive(target, calling_ply) then
				Chat.error(calling_ply, ulx.getExclusive(target, calling_ply))
				return
			end
			if target.InVehicle and target:InVehicle() then pcall(function() target:ExitVehicle() end) end
			target:SetPos(target.ulx_prevpos)
			if target.ulx_prevang and target.SetEyeAngles then
				target:SetEyeAngles(target.ulx_prevang)
			end
			target.ulx_prevpos = nil
			target.ulx_prevang = nil
			if target.SetLocalVelocity then target:SetLocalVelocity(Vector(0, 0, 0)) end
		end)
		logAction(calling_ply, "#A restored #T to their prior position", target_plys or {})
	end, "!return")
	addPlayers(cmd, true, "target(s)")
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Returns target(s) to their previous position before being teleported.")
end

-------------------------------------------------------------------------------
-- Spectate
-------------------------------------------------------------------------------

do
	local function stopSpectateFor(calling_ply, target_ply, pos, ang)
		if not validPly(calling_ply) then return end
		local idx = calling_ply:EntIndex()
		if hook and hook.Remove then
			hook.Remove("PlayerSpawn", "ulx4_spectate_spawn_" .. idx)
			hook.Remove("KeyPress", "ulx4_spectate_key_" .. idx)
			hook.Remove("PlayerDisconnected", "ulx4_spectate_leave_" .. idx)
		end
		if calling_ply.UnSpectate then pcall(function() calling_ply:UnSpectate() end) end
		if pos then pcall(function() calling_ply:SetPos(pos) end) end
		if ang then pcall(function() calling_ply:SetAngles(ang) end) end
		if ulx.setExclusive then ulx.setExclusive(calling_ply, nil) end
		logAction(calling_ply, "#A ended spectating #T", target_ply)
	end

	local cmd = Cmd.new("Utility", "ulx spectate", function(calling_ply, target_ply)
		if not validPly(calling_ply) then
			Chat.error(calling_ply, "专用服务器控制台无法观战。")
			return
		end
		if not validPly(target_ply) then
			Chat.error(calling_ply, "目标玩家无效。")
			return
		end
		local idx = calling_ply:EntIndex()
		local hookTable = hook and hook.GetTable and hook.GetTable()["KeyPress"] or nil
		if hookTable and hookTable["ulx4_spectate_key_" .. idx] then
			local old = hookTable["ulx4_spectate_key_" .. idx]
			if type(old) == "function" then pcall(old, calling_ply, IN_FORWARD) end
		end
		if ulx.getExclusive and ulx.getExclusive(calling_ply, calling_ply) then
			Chat.error(calling_ply, ulx.getExclusive(calling_ply, calling_ply))
			return
		end

		local pos = calling_ply:GetPos()
		local ang = calling_ply:GetAngles()

		hook.Add("PlayerSpawn", "ulx4_spectate_spawn_" .. idx, function(pl)
			if pl ~= calling_ply then return end
			stopSpectateFor(calling_ply, target_ply, pos, ang)
		end, HOOK_MONITOR_HIGH or 3)
		hook.Add("KeyPress", "ulx4_spectate_key_" .. idx, function(pl, key)
			if pl ~= calling_ply then return end
			if key ~= IN_FORWARD and key ~= IN_BACK and key ~= IN_MOVELEFT and key ~= IN_MOVERIGHT then return end
			stopSpectateFor(calling_ply, target_ply, pos, ang)
		end, HOOK_MONITOR_LOW or 1)
		hook.Add("PlayerDisconnected", "ulx4_spectate_leave_" .. idx, function(pl)
			if pl == target_ply or pl == calling_ply then
				stopSpectateFor(calling_ply, target_ply, pos, ang)
			end
		end, HOOK_MONITOR_HIGH or 3)

		calling_ply:Spectate(OBS_MODE_IN_EYE)
		calling_ply:SpectateEntity(target_ply)
		if calling_ply.StripWeapons then pcall(function() calling_ply:StripWeapons() end) end
		Chat.tsay(calling_ply, "按前进键（W）即可退出观战。")
		if ulx.setExclusive then ulx.setExclusive(calling_ply, "spectating") end
		logAction(calling_ply, "#A started spectating #T", target_ply)
	end, "!spectate", true)
	addPlayer(cmd, false, "player", "^", nil, true)
	cmd:defaultAccess(API.access.ADMIN)
	cmd:help("Spectates a target player.")
end

-------------------------------------------------------------------------------
-- Ban by SteamID
-------------------------------------------------------------------------------

do
	local cmd = Cmd.new("User Management", "ulx banid", function(calling_ply, steamid, minutes, reason)
		steamid = string.upper(string.Trim(tostring(steamid or "")))
		if not Util.isValidSteamID(steamid) then
			Chat.error(calling_ply, "SteamID 无效。")
			return
		end
		minutes = tonumber(minutes) or 0
		local name, target_ply
		for _, p in ipairs(player.GetAll()) do
			if IsValid(p) and p:IsPlayer() and p.SteamID() == steamid then
				target_ply = p
				name = p:Nick()
				break
			end
		end
		if validPly(target_ply) then
			local host = target_ply.IsListenServerHost and target_ply:IsListenServerHost()
			local bot = target_ply.IsBot and target_ply:IsBot()
			if host or bot then
				Chat.error(calling_ply, "该玩家受保护，无法封禁。")
				return
			end
		end
		local reasonText = tostring(reason or "")
		local displayid = steamid
		if name then displayid = displayid .. "(" .. name .. ") " end
		logAction(calling_ply, "#A banned ID #s " .. (minutes == 0 and "indefinitely" or "for #s") .. (reasonText ~= "" and " (#4s)" or ""),
			displayid, minutes ~= 0 and Util.secondsToStringTime(minutes * 60) or reasonText, reasonText)
		local function doBan()
			if Bans and Bans.add then
				Bans.add(steamid, minutes, reasonText ~= "" and reasonText or nil, name, calling_ply)
			end
		end
		if timer and timer.Simple then
			timer.Simple(0, doBan)
		else
			doBan()
		end
	end, "!banid", false, false, true)
	addString(cmd, "steamid", false)
	addNum(cmd, "minutes, 0 for perma", true, 0, 0, nil, true)
	addRest(cmd, "reason", true)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Bans a SteamID.")
end

-------------------------------------------------------------------------------
-- debuginfo / resettodefaults
-------------------------------------------------------------------------------

local function dumpTable(tbl, indent, seen)
	indent = indent or 0
	seen = seen or {}
	if type(tbl) ~= "table" then return tostring(tbl) end
	if seen[tbl] then return "<recursive>" end
	seen[tbl] = true
	local out = {}
	for k, v in pairs(tbl) do
		local prefix = string.rep("  ", indent)
		if type(v) == "table" then
			out[#out + 1] = prefix .. tostring(k) .. ":\n" .. dumpTable(v, indent + 1, seen)
		else
			out[#out + 1] = prefix .. tostring(k) .. " = " .. tostring(v)
		end
	end
	return table.concat(out, "\n")
end

do
	local cmd = Cmd.new("Utility", "ulx debuginfo", function(calling_ply)
		local str = string.format("ULX4 version: %s\n", tostring(API.version))
		local gmName = (GAMEMODE and GAMEMODE.Name) or ""
		local mapName = (game and game.GetMap and game:GetMap()) or ""
		str = str .. string.format("当前游戏模式：%s\n当前地图：%s\n", tostring(gmName), tostring(mapName))
		str = str .. "Dedicated server: " .. tostring(game and game.IsDedicated and game:IsDedicated()) .. "\n\n"

		str = str .. "Currently connected players:\n"
		for _, p in ipairs(player.GetAll()) do
			if IsValid(p) and p:IsPlayer() then
				str = str .. string.format("%s | %s | %s | %s\n", tostring(p:Nick()), tostring(p:SteamID()), tostring(p:UniqueID()), tostring(p:EntIndex()))
			end
		end
		str = str .. "\nUCL users:\n" .. dumpTable(UCL.Users, 1) .. "\n\n"
		str = str .. "UCL groups:\n" .. dumpTable(UCL.Groups, 1) .. "\n\n"
		str = str .. "UCL authed:\n" .. dumpTable(UCL.Authed, 1) .. "\n"

		if file and file.CreateDir then pcall(file.CreateDir, "ulx") end
		if file and file.Write then pcall(file.Write, "ulx/debugdump.txt", str) end
		local notice = "调试信息已写入 garrysmod/data/ulx/debugdump.txt。"
		if validPly(calling_ply) then
			Chat.tsay(calling_ply, notice)
		end
		if print then print(notice .. "\n") end
	end)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Stores debugging information.")
end

do
	local cmd = Cmd.new("Utility", "ulx resettodefaults", function(calling_ply, param)
		param = tostring(param or "")
		if param ~= "FORCE" then
			local str = "确定要重置吗？这会清除临时封禁、配置、权限组等全部 ULX 数据！"
			local str2 = '确认的话请输入 "ulx resettodefaults FORCE"'
			if validPly(calling_ply) then
				Chat.error(calling_ply, str)
				Chat.error(calling_ply, str2)
			else
				print(str .. "\n" .. str2)
			end
			return
		end
		local files = {
			"ulx/adverts.txt",
			"ulx/banreasons.txt",
			"ulx/config.txt",
			"ulx/downloads.txt",
			"ulx/gimps.txt",
			"ulx/sbox_limits.txt",
			"ulx/votemaps.txt",
			"ulib/bans.txt",
			"ulib/groups.txt",
			"ulib/misc_registered.txt",
			"ulib/users.txt",
		}
		for i = 1, #files do
			if file and file.Delete then pcall(file.Delete, files[i]) end
		end
		local str = "请切换地图以完成重置。"
		if validPly(calling_ply) then
			Chat.error(calling_ply, str)
		else
			print(str)
		end
		logAction(calling_ply, "#A cleared all ULX and ULib configuration")
	end)
	addString(cmd, "confirmation", true)
	cmd:defaultAccess(API.access.SUPERADMIN)
	cmd:help("Resets all ULX and ULib configuration (requires FORCE).")
end
