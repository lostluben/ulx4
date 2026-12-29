--[[
	Ban storage and enforcement (ulx4.bans).

	Keeps the existing SQLite table name and column layout ("ulib_bans") so
	old data/sv.db files remain usable.

	Exports: list, BanMessage, getMessage, refresh, find, add, ban, kickban,
	unban and kick.
]]

ulx4 = ulx4 or {}
local API = ulx4
local Util = API.util

local Bans = {}
API.bans = Bans

Bans.list = Bans.list or {}

Bans.BanMessage = [[
==================== ACCESS DENIED ====================

Reason:
{{REASON}}

Remaining time:
{{TIME_LEFT}}

=======================================================
]]

local function steamIDTo64Safe(steamid)
	if util and util.SteamIDTo64 then
		local ok, result = pcall(util.SteamIDTo64, tostring(steamid))
		if ok and result then return tostring(result) end
	end
	return tostring(steamid or "")
end

function Bans.getMessage(steamid, banData, templateMessage)
	steamid = tostring(steamid or "")
	banData = banData or Bans.list[steamid] or Bans.find(steamid)
	if not banData then return nil end
	templateMessage = templateMessage or Bans.BanMessage

	local replacements = {
		BANNED_BY = "(not recorded)",
		BAN_START = "(unknown date)",
		REASON = "(no reason supplied)",
		TIME_LEFT = "(permanent)",
		STEAMID = steamid,
		STEAMID64 = steamIDTo64Safe(steamid),
	}

	if banData.admin and banData.admin ~= "" then
		replacements.BANNED_BY = tostring(banData.admin)
	end

	local banTime = tonumber(banData.time)
	if banTime and banTime > 0 then
		replacements.BAN_START = os.date("%c", banTime)
	end

	if banData.reason and banData.reason ~= "" then
		replacements.REASON = tostring(banData.reason)
	end

	local unban = tonumber(banData.unban)
	if unban and unban > 0 then
		replacements.TIME_LEFT = Util.secondsToStringTime(math.max(0, unban - os.time()))
	end

	local message = tostring(templateMessage):gsub("{{([%w_]+)}}", function(key)
		return replacements[key] or ("{{" .. key .. "}}")
	end)
	return message
end

local function steamIDFrom64Safe(steamid)
	if util and util.SteamIDFrom64 and type(steamid) == "string" and #steamid >= 17 and steamid:match("^%d+$") then
		local ok, result = pcall(util.SteamIDFrom64, steamid)
		if ok and result and result ~= "" then return result end
	end
	return nil
end

local function normalizeBanKey(steamid)
	steamid = tostring(steamid or "")
	if #steamid >= 17 and steamid:match("^%d+$") then
		local converted = steamIDFrom64Safe(steamid)
		if converted then return string.upper(converted) end
	end
	if string.upper(steamid:sub(1, 6)) == "STEAM_" then
		return string.upper(steamid)
	end
	return steamid
end

function Bans.find(steamid)
	local raw = tostring(steamid or "")
	if raw == "" then return nil end
	local candidates = {}
	local function addCandidate(v)
		if type(v) == "string" and v ~= "" then
			candidates[string.upper(v)] = true
		end
	end
	addCandidate(raw)
	local normalized = normalizeBanKey(raw)
	addCandidate(normalized)
	local as64 = steamIDTo64Safe(normalized)
	if as64 and as64 ~= normalized then addCandidate(as64) end
	local raw64 = steamIDTo64Safe(raw)
	if raw64 and raw64 ~= raw then addCandidate(raw64) end

	if Bans.list[raw] then return Bans.list[raw] end
	if Bans.list[normalized] then return Bans.list[normalized] end
	for key, data in pairs(Bans.list) do
		if candidates[string.upper(tostring(key))] then
			return data
		end
	end
	return nil
end

if SERVER then
	local tableReady = false

	local function sqlAvailable()
		return sql ~= nil and sql.Query ~= nil and sql.TableExists ~= nil
	end

	local function ensureTable()
		if tableReady or not sqlAvailable() then return end
		if not sql.TableExists("ulib_bans") then
			local columns = {
				"steamid INTEGER NOT NULL PRIMARY KEY",
				"time INTEGER NOT NULL",
				"unban INTEGER NOT NULL",
				"reason TEXT",
				"name TEXT",
				"admin TEXT",
				"modified_admin TEXT",
				"modified_time INTEGER",
			}
			sql.Query("CREATE TABLE IF NOT EXISTS ulib_bans (" .. table.concat(columns, ", ") .. ")")
			sql.Query("CREATE INDEX IF NOT EXISTS ULX4_BANS_BY_TIME ON ulib_bans (time)")
			sql.Query("CREATE INDEX IF NOT EXISTS ULX4_BANS_BY_UNBAN ON ulib_bans (unban)")
		end
		tableReady = true
	end

	local function sqlStr(value)
		if value == nil then return "NULL" end
		if sql and sql.SQLStr then return sql.SQLStr(tostring(value)) end
		return "'" .. tostring(value):gsub("'", "''") .. "'"
	end

	local function nilIfNull(value)
		if value == nil or value == "NULL" then return nil end
		return value
	end

	local function writeBanRow(data)
		if not sqlAvailable() then return end
		ensureTable()
		local query = string.format(
			"REPLACE INTO ulib_bans (steamid, time, unban, reason, name, admin, modified_admin, modified_time) VALUES (%s, %i, %i, %s, %s, %s, %s, %s)",
			steamIDTo64Safe(data.steamID),
			tonumber(data.time) or 0,
			tonumber(data.unban) or 0,
			sqlStr(data.reason),
			sqlStr(data.name),
			sqlStr(data.admin),
			sqlStr(data.modified_admin),
			sqlStr(data.modified_time)
		)
		sql.Query(query)
	end

	local function deleteBanRow(steamid)
		if not sqlAvailable() then return end
		ensureTable()
		sql.Query(string.format("DELETE FROM ulib_bans WHERE steamid = %s", steamIDTo64Safe(steamid)))
	end

	function Bans.refresh()
		for key in pairs(Bans.list) do
			Bans.list[key] = nil
		end
		if not sqlAvailable() then return end
		ensureTable()

		local results = sql.Query("SELECT steamid, time, unban, reason, name, admin, modified_admin, modified_time FROM ulib_bans") or {}
		for i = 1, #results do
			local row = results[i]
			local steamID
			if util and util.SteamIDFrom64 then
				local ok, result = pcall(util.SteamIDFrom64, row.steamid)
				if ok then steamID = result end
			end
			if steamID then
				local data = {
					steamID = steamID,
					time = tonumber(row.time) or 0,
					unban = tonumber(row.unban) or 0,
					reason = nilIfNull(row.reason),
					name = nilIfNull(row.name),
					admin = nilIfNull(row.admin),
					modified_admin = nilIfNull(row.modified_admin),
					modified_time = tonumber(row.modified_time),
				}
				Bans.list[steamID] = data
			end
		end
	end

	function Bans.kick(ply, reason, calling_ply, wasValid)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		local nick
		if calling_ply and IsValid(calling_ply) then
			nick = string.format("%s(%s)", calling_ply:Nick(), calling_ply:SteamID())
		end
		local steamid = ply:SteamID()
		local defaultReason = "[ULX4] Removed by server staff"
		local message
		if reason and nick then
			message = string.format("Removal by %s: %s", nick, reason)
		elseif nick then
			message = "Removal requested by " .. nick
		else
			message = reason or defaultReason
		end
		ply:Kick(message)
		if hook and hook.Run then
			pcall(hook.Run, API.hooks.UserKicked, steamid, reason or defaultReason, calling_ply)
		end
	end

	function Bans.add(steamid, minutes, reason, name, admin)
		if not steamid or steamid == "" then return end
		steamid = normalizeBanKey(tostring(steamid))
		if reason == "" then reason = nil end
		local timeMinutes = tonumber(minutes) or 0

		local adminName
		if admin then
			if type(admin) == "string" then
				adminName = admin
			elseif not IsValid(admin) then
				adminName = "(Console)"
			elseif admin:IsPlayer() then
				adminName = string.format("%s(%s)", admin:Nick(), admin:SteamID())
			end
		end

		local now = os.time()
		local existing = Bans.find(steamid)
		local data
		if existing then
			data = existing
			data.steamID = steamid
			data.modified_admin = adminName
			data.modified_time = now
		else
			data = { admin = adminName }
		end
		data.time = data.time or now
		if timeMinutes > 0 then
			data.unban = now + timeMinutes * 60
		else
			data.unban = 0
		end
		data.reason = reason
		data.name = name
		data.steamID = steamid

		Bans.list[steamid] = data
		for key, value in pairs(Bans.list) do
			if value == data and key ~= steamid then
				Bans.list[key] = nil
			end
		end

		local strTime = timeMinutes ~= 0 and Util.secondsToStringTime(timeMinutes * 60) or nil
		local shortReason = "Ban duration: " .. (strTime or "indefinite")
		if reason then
			shortReason = shortReason .. " | " .. reason
		end
		local longReason = shortReason
		if reason or strTime or adminName then
			longReason = "\n" .. tostring(Bans.getMessage(steamid, data)) .. "\n"
		end

		local ply = API.ucl.getPlyByID(steamid)
		if ply then
			Bans.kick(ply, longReason, nil, true)
		end
		if game and game.KickID then
			pcall(game.KickID, steamid, shortReason or "")
		end

		writeBanRow(data)
		if hook and hook.Run then
			pcall(hook.Run, API.hooks.UserBanned, steamid, data)
		end
	end

	function Bans.ban(ply, minutes, reason, admin)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		if ply.IsListenServerHost and ply:IsListenServerHost() then return end
		Bans.add(ply:SteamID(), minutes, reason, ply:Nick(), admin)
	end

	Bans.kickban = Bans.ban

	function Bans.unban(steamid, admin)
		if not steamid then return end
		steamid = tostring(steamid)
		if RunConsoleCommand then
			pcall(RunConsoleCommand, "removeid", steamid)
			pcall(RunConsoleCommand, "writeid")
		end

		local data = Bans.find(steamid)
		local key = data and data.steamID or steamid
		Bans.list[key] = nil
		-- remove any case-variant keys
		for existingKey in pairs(Bans.list) do
			if string.upper(tostring(existingKey)) == string.upper(steamid) then
				Bans.list[existingKey] = nil
			end
		end

		deleteBanRow(key)
		if hook and hook.Run then
			pcall(hook.Run, API.hooks.UserUnbanned, key, admin)
		end
	end

	-- Enforce bans on connect (compatible with ULib's CheckPassword hook)
	hook.Add("CheckPassword", "ULX4BanCheck", function(steamid64, ip, password, clpassword, name)
		if not util or not util.SteamIDFrom64 then return end
		local ok, steamid = pcall(util.SteamIDFrom64, steamid64)
		if not ok or not steamid then return end

		local data = Bans.find(steamid)
		if not data then return end

		local unban = tonumber(data.unban)
		if unban and unban > 0 and unban <= os.time() then
			-- Expired ban: clean up and allow connection
			Bans.list[data.steamID or steamid] = nil
			deleteBanRow(data.steamID or steamid)
			return
		end

		if not data.admin and not data.reason and not data.unban and not data.time then
			return
		end

		local message = Bans.getMessage(steamid, data)
		if Msg then
			Msg(string.format("Rejected banned client %s (%s) from %s\n", tostring(name), tostring(steamid), tostring(ip)))
		end
		return false, message
	end, 1)

	hook.Add("Initialize", "ULX4_LoadBans", function()
		tableReady = false
		Bans.refresh()
	end, -2)

	-- Legacy ban list migration is not needed on fresh installs; keep API available
	function Bans.getLegacyBans()
		return {}
	end
else
	function Bans.refresh() end
	function Bans.add() end
	function Bans.ban() end
	Bans.kickban = Bans.ban
	function Bans.unban() end
	function Bans.kick() end
	function Bans.getLegacyBans() return {} end
end
