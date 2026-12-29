--[[
	ULX 4 addon module loader (new API: ulx4.modules)

	Scans and loads ULX3-style external addon modules across all mounted Lua paths:
		server: ulib/modules/*.lua, ulx/modules/*.lua, ulx/modules/sh/*.lua
		client: ulib/modules/*.lua, ulib/modules/client/*.lua,
		        ulx/modules/cl/*.lua, ulx/modules/sh/*.lua

	Legacy ULX3 core module filenames (the old [admin]_ulx_ulib addon) are skipped
	so that external addon modules (custom_ulx_commands, ulx_prop, ulxplaysoundurl,
	...) can be loaded without double-loading the replaced ULX3 core modules.
]]

ulx4 = ulx4 or {}
local API = ulx4

local Modules = {}
API.modules = Modules

Modules.loaded = {}
Modules.serverLoaded = false
Modules.clientLoaded = false

local SKIP_FILES = {
	-- old [admin]_ulx_ulib/lua/ulx/modules/sh/*
	["chat.lua"] = true,
	["fun.lua"] = true,
	["giveweapon.lua"] = true,
	["menus.lua"] = true,
	["rcon.lua"] = true,
	["sh_chinese.lua"] = true,
	["sh_overtheshoulder.lua"] = true,
	["teleport.lua"] = true,
	["ulxtempuser.lua"] = true,
	["user.lua"] = true,
	["userhelp.lua"] = true,
	["util.lua"] = true,
	["vote.lua"] = true,
	["zz_protect.lua"] = true,
	-- old [admin]_ulx_ulib/lua/ulx/modules/*
	["slots.lua"] = true,
	["uteam.lua"] = true,
	["votemap.lua"] = true,
	["xgui_server.lua"] = true,
	-- old [admin]_ulx_ulib/lua/ulx/modules/cl/*
	["motdmenu.lua"] = true,
	["xgui_client.lua"] = true,
	["xgui_helpers.lua"] = true,
	["xlib.lua"] = true,
}

function Modules.scan(pattern)
	if not file or not file.Find then return {} end
	local files = file.Find(pattern, "LUA")
	if type(files) ~= "table" then return {} end

	local out = {}
	local seen = {}
	for i = 1, #files do
		local name = files[i]
		if type(name) == "string" and name:sub(-4) == ".lua" and not seen[name] then
			seen[name] = true
			if not SKIP_FILES[string.lower(name)] then
				out[#out + 1] = name
			else
				Modules.loaded["skip:" .. string.lower(name)] = true
			end
		end
	end
	table.sort(out)
	return out
end

local function loadOne(path, key)
	if Modules.loaded[key] then return true end
	Modules.loaded[key] = true

	local ok, err = pcall(include, path)
	if not ok then
		if ErrorNoHalt then
			ErrorNoHalt("[ULX4] Failed to load module " .. path .. ": " .. tostring(err) .. "\n")
		end
		if print then
			print("[ULX4] Failed to load module " .. path .. ": " .. tostring(err))
		end
		return false
	end

	if print then
		print("[ULX4] Loaded module: " .. path)
	end
	if SERVER and API.console and API.console.syncAll then
		API.console.syncAll()
	end
	return true
end

function Modules.loadServer()
	if Modules.serverLoaded or not SERVER then return end
	Modules.serverLoaded = true

	-- ULib shared modules (server side)
	for _, name in ipairs(Modules.scan("ulib/modules/*.lua")) do
		if AddCSLuaFile then AddCSLuaFile("ulib/modules/" .. name) end
		loadOne("ulib/modules/" .. name, "sv:ulib:" .. name)
	end

	-- ULX server modules
	for _, name in ipairs(Modules.scan("ulx/modules/*.lua")) do
		loadOne("ulx/modules/" .. name, "sv:ulx:" .. name)
	end

	-- ULX shared modules (loaded on server, sent to clients)
	for _, name in ipairs(Modules.scan("ulx/modules/sh/*.lua")) do
		if AddCSLuaFile then AddCSLuaFile("ulx/modules/sh/" .. name) end
		loadOne("ulx/modules/sh/" .. name, "sv:sh:" .. name)
	end

	-- Send client-only modules to clients
	for _, name in ipairs(Modules.scan("ulx/modules/cl/*.lua")) do
		if AddCSLuaFile then AddCSLuaFile("ulx/modules/cl/" .. name) end
	end
	for _, name in ipairs(Modules.scan("ulib/modules/client/*.lua")) do
		if AddCSLuaFile then AddCSLuaFile("ulib/modules/client/" .. name) end
	end
end

function Modules.loadClient()
	if Modules.clientLoaded or not CLIENT then return end
	Modules.clientLoaded = true

	for _, name in ipairs(Modules.scan("ulib/modules/*.lua")) do
		loadOne("ulib/modules/" .. name, "cl:ulib:" .. name)
	end
	for _, name in ipairs(Modules.scan("ulib/modules/client/*.lua")) do
		loadOne("ulib/modules/client/" .. name, "cl:ulibcl:" .. name)
	end
	for _, name in ipairs(Modules.scan("ulx/modules/cl/*.lua")) do
		loadOne("ulx/modules/cl/" .. name, "cl:ulxcl:" .. name)
	end
	for _, name in ipairs(Modules.scan("ulx/modules/sh/*.lua")) do
		loadOne("ulx/modules/sh/" .. name, "cl:sh:" .. name)
	end
end

function Modules.loadAll()
	if SERVER then Modules.loadServer() end
	if CLIENT then Modules.loadClient() end
end

-- Fallback: if the legacy addon does not trigger loading explicitly, load next frame.
if timer and timer.Simple then
	timer.Simple(0, function()
		Modules.loadAll()
	end)
end
