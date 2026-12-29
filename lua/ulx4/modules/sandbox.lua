--[[
	Sandbox settings backend (server side).

	- When the current gamemode is Sandbox or derives from it, exposes the core
	  sandbox gameplay cvars as replicated writable settings gated by the
	  xgui_gmsettings permission.
	- Parses data/ulx/sbox_limits.txt and publishes each sbox_max* limit so the
	  Sandbox settings page can draw sliders with accurate bounds.
]]

if not SERVER then return end

ulx4 = ulx4 or {}
local API = ulx4
local Files = API.files

local Sandbox = {}
API.sandbox = Sandbox

local function trim(s)
	return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function isSandboxGamemode()
	if GAMEMODE and GAMEMODE.IsSandboxDerived ~= nil then
		return GAMEMODE.IsSandboxDerived == true
	end
	if GAMEMODE and GAMEMODE.FolderName and GAMEMODE.FolderName ~= "" then
		if string.lower(tostring(GAMEMODE.FolderName)) == "sandbox" then return true end
		if type(GAMEMODE.DerivedFrom) == "table" then
			for i = 1, #GAMEMODE.DerivedFrom do
				if string.lower(tostring(GAMEMODE.DerivedFrom[i])) == "sandbox" then return true end
			end
		end
		return false
	end
	local gm = (engine and engine.ActiveGamemode and engine.ActiveGamemode()) or ""
	gm = string.lower(tostring(gm))
	if gm == "sandbox" then return true end
	if GAMEMODE and type(GAMEMODE.DerivedFrom) == "table" then
		for i = 1, #GAMEMODE.DerivedFrom do
			if string.lower(tostring(GAMEMODE.DerivedFrom[i])) == "sandbox" then return true end
		end
	end
	return false
end

local SBOX_CVARS = {
	"physgun_limited",
	"sbox_noclip",
	"sbox_godmode",
	"sbox_playershurtplayers",
	"sbox_weapons",
	"sbox_persist",
	"sbox_bonemanip_misc",
	"sbox_bonemanip_npc",
	"sbox_bonemanip_player",
}

local sboxLimits = {}
local registeredCvars = {}

local function registerSandboxCvar(svName)
	if not svName or svName == "" then return false end
	if registeredCvars[svName] then return true end
	local cv = GetConVar and GetConVar(svName) or nil
	local default = cv and cv.GetString and cv:GetString() or "0"
	local ok = pcall(API.cvars.replicated, svName, "rep_" .. svName, default, false, false, "xgui_gmsettings")
	if ok then registeredCvars[svName] = true end
	return ok
end

local function loadSboxLimits()
	sboxLimits = {}
	local path = "ulx/sbox_limits.txt"
	if not Files.exists(path) then return end
	local raw = Files.read(path)
	if not raw or raw == "" then return end

	local curGroup
	for line in (raw .. "\n"):gmatch("(.-)\r?\n") do
		local l = trim(line)
		if l ~= "" and l:sub(1, 1) ~= ";" then
			if l:sub(1, 1) == "|" then
				curGroup = { title = trim(l:sub(2)), cvars = {} }
				sboxLimits[#sboxLimits + 1] = curGroup
			elseif curGroup then
				local name, maxVal = l:match("^(%S+)%s+(%S+)")
				if name then
					local maxNum = tonumber(maxVal) or 100
					local exists = (GetConVar and GetConVar(name) ~= nil) or (ConVarExists and ConVarExists(name))
					if exists then
						registerSandboxCvar(name)
						curGroup.cvars[#curGroup.cvars + 1] = { name = name, max = maxNum }
					end
				end
			end
		end
	end
end

Sandbox.enabled = isSandboxGamemode()
Sandbox.limits = sboxLimits

if Sandbox.enabled then
	for i = 1, #SBOX_CVARS do
		registerSandboxCvar(SBOX_CVARS[i])
	end
	loadSboxLimits()
	Sandbox.limits = sboxLimits
end

function Sandbox.getState()
	return {
		enabled = Sandbox.enabled,
		limits = Sandbox.limits,
	}
end

function Sandbox.getLimits()
	return Sandbox.limits
end
