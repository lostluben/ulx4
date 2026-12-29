--[[
	ULX 4 mutes / gags data layer (server-side)

	Powers the GUI Mutes page. Uses the server's existing punishment system when
	available (MBreach: BREACH.Punishment.Mutes / BREACH.Punishment.Gags, which is
	also what ulx mute/gag/muteid/gagid commands write to), and falls back to a
	simple persisted data/ulx/mutes.txt store on other servers.
]]

if not SERVER then return end

ulx4 = ulx4 or {}
local API = ulx4
local Files = API.files
local Util = API.util

local Mutes = {}
API.mutes = Mutes

local FALLBACK_FILE = "ulx/mutes.txt"
local fallback = { mute = {}, gag = {} }

local function trim(s)
	return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function getBreachStore(kind)
	local breach = rawget(_G, "BREACH")
	local punishment = type(breach) == "table" and breach.Punishment or nil
	if type(punishment) ~= "table" then return nil, nil end
	local store = kind == "gag" and punishment.Gags or punishment.Mutes
	if type(store) ~= "table" then return nil, nil end
	return store, punishment
end

local function steamIDTo64(sid32)
	if util and util.SteamIDTo64 then
		local ok, value = pcall(util.SteamIDTo64, sid32)
		if ok and value then return tostring(value) end
	end
	local y, z = tostring(sid32):match("^STEAM_[0-5]:(%d):(%d+)$")
	if y and z then
		return tostring(76561197960265728 + tonumber(z) * 2 + tonumber(y))
	end
	return ""
end

-- Accepts STEAM_0:X:Y or a 17 digit SteamID64. Returns (steamID32, steamID64).
local function normalizeSteamID(input)
	input = trim(input)
	if input == "" then return nil, nil end

	if input:match("^%d+$") and #input >= 17 then
		local id64 = input
		local sid
		if util and util.SteamIDFrom64 then
			local ok, value = pcall(util.SteamIDFrom64, id64)
			if ok and type(value) == "string" and value ~= "" then
				sid = string.upper(trim(value))
			end
		end
		if not sid then
			local account = tonumber(id64) - 76561197960265728
			if not account or account < 0 then return nil, nil end
			local y = account % 2
			local z = (account - y) / 2
			sid = string.format("STEAM_0:%d:%d", y, z)
		end
		if sid:match("^STEAM_[0-5]:[01]:%d+$") then
			return sid, id64
		end
		return nil, nil
	end

	input = string.upper(input)
	if input:match("^STEAM_[0-5]:[01]:%d+$") then
		return input, steamIDTo64(input)
	end
	return nil, nil
end

local function findEntry(store, steamKey)
	if type(store) ~= "table" or type(steamKey) ~= "string" then return nil, nil end
	local upper = string.upper(steamKey)
	if type(store[steamKey]) == "table" then return steamKey, store[steamKey] end
	if type(store[upper]) == "table" then return upper, store[upper] end
	for key, entry in pairs(store) do
		if type(entry) == "table" then
			if type(entry.steamID) == "string" and string.upper(entry.steamID) == upper then
				return key, entry
			end
			if type(key) == "string" and string.upper(key) == upper then
				return key, entry
			end
		end
	end
	return nil, nil
end

local function resolvePlayerName(steamKey)
	if not steamKey or steamKey == "" then return "" end
	local ply = API.ucl and API.ucl.getPlyByID and API.ucl.getPlyByID(steamKey) or nil
	if IsValid(ply) and ply.IsPlayer and ply:IsPlayer() then
		return ply:Nick()
	end
	if ULib and type(ULib.bans) == "table" and type(ULib.bans[steamKey]) == "table" then
		local name = ULib.bans[steamKey].name
		if name and name ~= "" then return tostring(name) end
	end
	return ""
end

local function resolveAdminName(admin, adminName)
	if adminName and adminName ~= "" then return tostring(adminName) end
	admin = tostring(admin or "")
	if admin == "" or admin == "CONSOLE" or admin == "SERVER" then return admin end
	local ply = API.ucl and API.ucl.getPlyByID and API.ucl.getPlyByID(admin) or nil
	if IsValid(ply) and ply.IsPlayer and ply:IsPlayer() then
		return ply:Nick()
	end
	return admin
end

local function saveFallback()
	local out = {}
	for kind, store in pairs(fallback) do
		local copy = {}
		for key, entry in pairs(store) do
			local e = {}
			for field, value in pairs(entry) do
				local t = type(value)
				if t == "string" or t == "number" or t == "boolean" then e[field] = value end
			end
			copy[tostring(key)] = e
		end
		out[kind] = copy
	end
	pcall(Files.write, FALLBACK_FILE, "; ULX4 mute/gag data (fallback store)\n" .. Files.makeKeyValues(out))
end

local function loadFallback()
	if not Files.exists(FALLBACK_FILE) then return end
	local raw = Files.read(FALLBACK_FILE)
	if not raw or raw == "" then return end
	local parsed = Files.parseKeyValues(Util.stripComments(raw, ";"))
	if type(parsed) ~= "table" then return end
	for _, kind in ipairs({ "mute", "gag" }) do
		local src = parsed[kind]
		if type(src) == "table" then
			for key, entry in pairs(src) do
				if type(key) == "string" and type(entry) == "table" then
					entry.unban = tonumber(entry.unban) or 0
					entry.time = tonumber(entry.time)
					entry.modified_time = tonumber(entry.modified_time)
					if entry.steamID then entry.steamID = string.upper(trim(entry.steamID)) end
					fallback[kind][string.upper(trim(key))] = entry
				end
			end
		end
	end
end

-------------------------------------------------------------------------------
-- Public API
-------------------------------------------------------------------------------

function Mutes.list()
	local out = {}
	local seen = {}

	local function collect(kind)
		local breachStore, punishment = getBreachStore(kind)
		local store = breachStore or fallback[kind]
		if type(store) ~= "table" then return end
		for inputKey, entry in pairs(store) do
			if type(entry) == "table" then
				local steamRaw = type(entry.steamID) == "string" and entry.steamID or (type(inputKey) == "string" and inputKey or "")
				if steamRaw ~= "" then
					local key32, id64 = normalizeSteamID(steamRaw)
					if not key32 then key32 = string.upper(trim(steamRaw)) end
					local dedupe = kind .. "|" .. key32
					if not seen[dedupe] then
						seen[dedupe] = true
						local admin = tostring(entry.admin or "")
						local modifiedAdmin = tostring(entry.modified_admin or "")
						out[#out + 1] = {
							kind = kind,
							steamID = key32,
							steamID64 = id64 or steamIDTo64(key32),
							name = (entry.name and entry.name ~= "" and tostring(entry.name)) or resolvePlayerName(key32),
							admin = admin,
							admin_name = resolveAdminName(admin, entry.admin_name),
							reason = tostring(entry.reason or ""),
							unban = tonumber(entry.unban) or 0,
							time = tonumber(entry.time) or 0,
							modified_time = tonumber(entry.modified_time) or 0,
							modified_admin = modifiedAdmin,
							modified_admin_name = modifiedAdmin ~= "" and resolveAdminName(modifiedAdmin, entry.modified_admin_name) or "",
						}
					end
				end
			end
		end
	end

	collect("mute")
	collect("gag")

	table.sort(out, function(a, b)
		local ta, tb = tonumber(a.time) or 0, tonumber(b.time) or 0
		if ta == tb then
			if a.kind == b.kind then return tostring(a.steamID) < tostring(b.steamID) end
			return a.kind < b.kind
		end
		return ta > tb
	end)
	return out
end

local function cleanReason(reason)
	reason = trim(reason)
	if reason == "" then reason = "No reason given." end
	return reason
end

local function applyRuntimeFlags(kind, steamKey, enabled)
	local ply = API.ucl and API.ucl.getPlyByID and API.ucl.getPlyByID(steamKey) or nil
	if not (IsValid(ply) and ply.IsPlayer and ply:IsPlayer()) then return end
	if kind == "gag" then
		ply.ulx_gagged = enabled or nil
		if ply.SetNWBool then pcall(ply.SetNWBool, ply, "ulx_gagged", enabled == true) end
	else
		ply.ulx_muted = enabled or nil
		if ply.SetNWBool then pcall(ply.SetNWBool, ply, "ulx_muted", enabled == true) end
	end
end

local function applyAdd(kind, steamKey, id64, name, minutes, reason, adminPly)
	local store, punishment = getBreachStore(kind)
	local isBreach = store ~= nil
	if not isBreach then store = fallback[kind] end
	if type(store) ~= "table" then return nil, "Mute storage unavailable" end

	local unban = 0
	if minutes and minutes > 0 then
		unban = os.time() + math.floor(minutes * 60)
	end

	if punishment then
		local method = kind == "gag" and punishment.Gag or punishment.Mute
		if type(method) == "function" then
			local ok, err = pcall(method, punishment, steamKey, adminPly, unban, reason)
			if not ok then
				if ErrorNoHalt then
					ErrorNoHalt("[ULX4] mutes: Punishment method failed, applying runtime entry: " .. tostring(err) .. "\n")
				end
			end
		end
	end

	local key, entry = findEntry(store, steamKey)
	if type(entry) ~= "table" then
		key = steamKey
		entry = {}
		store[key] = entry
	end

	entry.admin = entry.admin or (IsValid(adminPly) and adminPly:SteamID() or "CONSOLE")
	if IsValid(adminPly) then entry.admin_name = adminPly:Nick() end
	entry.unban = unban
	entry.reason = reason
	entry.steamID = entry.steamID or steamKey
	if name and name ~= "" then entry.name = name end
	entry.time = os.time()
	entry.modified_time = nil
	entry.modified_admin = nil
	entry.modified_admin_name = nil

	if not isBreach then
		applyRuntimeFlags(kind, steamKey, true)
		saveFallback()
	end
	return true, key
end

local function applyUpdate(kind, steamKey, minutes, reason, name, adminPly)
	local store, punishment = getBreachStore(kind)
	local isBreach = store ~= nil
	if not isBreach then store = fallback[kind] end
	if type(store) ~= "table" then return nil, "Mute storage unavailable" end

	local key, entry = findEntry(store, steamKey)
	if not entry then return nil, "Mute not found" end

	local keyToUse = (type(entry.steamID) == "string" and entry.steamID ~= "" and entry.steamID) or key or steamKey
	local unban = 0
	if minutes and minutes > 0 then
		unban = os.time() + math.floor(minutes * 60)
	end

	if punishment then
		local method = kind == "gag" and punishment.Gag or punishment.Mute
		if type(method) == "function" then
			local ok, err = pcall(method, punishment, keyToUse, adminPly, unban, reason)
			if not ok then
				if ErrorNoHalt then
					ErrorNoHalt("[ULX4] mutes: Punishment update failed, applying runtime entry: " .. tostring(err) .. "\n")
				end
			end
		end
	end

	key, entry = findEntry(store, steamKey)
	if not entry then
		entry = { steamID = keyToUse }
		store[keyToUse] = entry
	end
	entry.unban = unban
	entry.reason = reason
	if name and name ~= "" then entry.name = name end
	if IsValid(adminPly) then
		entry.modified_admin = adminPly:SteamID()
		entry.modified_admin_name = adminPly:Nick()
		entry.admin_name = entry.admin_name or adminPly:Nick()
	else
		entry.modified_admin = "CONSOLE"
		entry.modified_admin_name = nil
	end
	entry.modified_time = os.time()
	if not entry.time or entry.time == 0 then entry.time = os.time() end

	if not isBreach then saveFallback() end
	return true
end

local function applyRemove(kind, steamKey, adminPly)
	local store, punishment = getBreachStore(kind)
	local isBreach = store ~= nil
	if not isBreach then store = fallback[kind] end
	if type(store) ~= "table" then return nil, "Mute storage unavailable" end

	local key, entry = findEntry(store, steamKey)
	if not entry then return nil, "Mute not found" end
	local keyToUse = (type(entry.steamID) == "string" and entry.steamID ~= "" and entry.steamID) or key or steamKey

	if punishment then
		local method = kind == "gag" and punishment.UnGag or punishment.UnMute
		if type(method) == "function" then
			local ok, err = pcall(method, punishment, keyToUse, adminPly, nil)
			if not ok then
				if ErrorNoHalt then
					ErrorNoHalt("[ULX4] mutes: Punishment remove failed: " .. tostring(err) .. "\n")
				end
			end
		end
	end

	local k2 = findEntry(store, steamKey)
	if k2 then store[k2] = nil end

	if not isBreach then
		applyRuntimeFlags(kind, steamKey, false)
		saveFallback()
	end
	return true
end

function Mutes.applyAction(ply, action, data)
	data = data or {}
	local kind = data.kind == "gag" and "gag" or "mute"

	if action == "add_mute" then
		local steamKey, id64 = normalizeSteamID(data.steamid or data.id)
		if not steamKey then error("Invalid SteamID") end
		local minutes = tonumber(data.minutes) or 0
		if minutes < 0 then minutes = 0 end
		local reason = cleanReason(data.reason)
		local name = trim(data.name)
		local ok, err = applyAdd(kind, steamKey, id64, name, minutes, reason, ply)
		if not ok then error(err or "Failed to add mute") end
		return "mute_added"

	elseif action == "update_mute" then
		local steamKey = normalizeSteamID(data.steamid or data.id)
		if not steamKey then error("Invalid SteamID") end
		local minutes = tonumber(data.minutes) or 0
		if minutes < 0 then minutes = 0 end
		local reason = cleanReason(data.reason)
		local name = trim(data.name)
		local ok, err = applyUpdate(kind, steamKey, minutes, reason, name, ply)
		if not ok then error(err or "Failed to update mute") end
		return "mute_updated"

	elseif action == "remove_mute" then
		local steamKey = normalizeSteamID(data.steamid or data.id)
		if not steamKey then error("Invalid SteamID") end
		local ok, err = applyRemove(kind, steamKey, ply)
		if not ok then error(err or "Failed to remove mute") end
		return "mute_removed"
	end

	error("Unknown mutes action: " .. tostring(action))
end

loadFallback()
