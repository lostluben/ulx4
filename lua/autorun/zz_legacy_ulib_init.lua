--[[
	[admin]_ulx4 legacy ULib loader

	Loads the ULib / ULX3 legacy API translation layer after the ulx4 core has
	initialised. The filename starts with "zz_" so it sorts after "ulx_init.lua"
	when autorun files are loaded alphabetically.
]]

AddCSLuaFile("ulx4/compat/legacy_ulib.lua")
AddCSLuaFile("ulx4/compat/cami_global.lua")
AddCSLuaFile("ulx4/compat/cami_ulib.lua")
AddCSLuaFile("ulx4/modules/uteam_cl.lua")

local loaded = false

local function ensureUlx4Loaded()
	if ulx4 then return true end
	-- Addon load order is not guaranteed: load ulx4's autorun entry synchronously
	-- so ULib exists before other addons' autorun scripts check for it.
	if include then
		pcall(include, "autorun/ulx_init.lua")
	end
	return ulx4 ~= nil
end

local function tryLoad()
	if loaded then return true end
	if not ensureUlx4Loaded() then return false end
	loaded = true
	include("ulx4/compat/legacy_ulib.lua")
	include("ulx4/compat/cami_global.lua")
	include("ulx4/compat/cami_ulib.lua")
	if SERVER then
		include("ulx4/modules/uteam.lua")
	else
		include("ulx4/modules/uteam_cl.lua")
	end
	if ulx4.modules and ulx4.modules.loadAll then
		ulx4.modules.loadAll()
	end
	if hook and hook.Run then
		pcall(hook.Run, "ULXLoaded")
	end
	if ulx and ulx.RegisterInitCallback then
		ulx.RegisterInitCallback(function()
			if hook and hook.Run then
				hook.Run(ULib.HOOK_LOCALPLAYERREADY)
			end
		end)
	end
	return true
end

if not tryLoad() then
	if timer and timer.Create then
		timer.Create("LegacyULib_WaitForULX4", 0.05, 60, function()
			if tryLoad() then
				timer.Remove("LegacyULib_WaitForULX4")
			end
		end)
	else
		hook.Add("InitPostEntity", "LegacyULib_WaitForULX4", function()
			if tryLoad() then
				hook.Remove("InitPostEntity", "LegacyULib_WaitForULX4")
			end
		end)
	end
end
