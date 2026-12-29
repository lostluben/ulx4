--[[
	XGUI compatibility surface for the client (xgui.*).

	Restores the module-registration, data-type hook, queue, time-formatting
	and panel visibility helpers that legacy XGUI addons call. Widget helpers
	live in cl_xlib.lua; the actual interface is the ULX4 GUI (ulx.GUI).
]]

if not CLIENT then return end

xgui = xgui or {}

local function ensureTable(container, key, fallback)
	if container[key] == nil then container[key] = fallback or {} end
	return container[key]
end

ensureTable(xgui, "data")
if xgui.hook == nil then
	xgui.hook = { onProcessModules = {}, onOpen = {}, onClose = {} }
end
ensureTable(xgui, "modules")
local moduleLists = xgui.modules
ensureTable(moduleLists, "tab")
ensureTable(moduleLists, "setting")
ensureTable(moduleLists, "submodule")
ensureTable(xgui, "tabcompletes")
ensureTable(xgui, "ulxmenucompletes")
ensureTable(xgui, "dataTypes")

xgui.settings = xgui.settings or {}
if not xgui.settings.moduleOrder then xgui.settings.moduleOrder = { "Cmds", "Groups", "Maps", "Settings", "Bans", "Mutes" } end
if not xgui.settings.settingOrder then xgui.settings.settingOrder = { "Sandbox", "Server", "Client" } end
if not xgui.settings.animTime then xgui.settings.animTime = 0.22 else xgui.settings.animTime = tonumber(xgui.settings.animTime) or 0.22 end
if not xgui.settings.infoColor then xgui.settings.infoColor = Color(100, 255, 255, 128) end
if not xgui.settings.showLoadMsgs then xgui.settings.showLoadMsgs = false end
if not xgui.settings.skin then xgui.settings.skin = "Default" end
if not xgui.settings.xguipos then xgui.settings.xguipos = { pos = 5, xoff = 0, yoff = 0 } end

-- Off-screen hidden parent for modules the player can't access (used by xlib).
-- vgui.Create is not usable while addon Lua files are still loading, so the
-- panel is created lazily once the client has entered the game.
local function ensureNullPanel()
	if IsValid(xgui.null) then return xgui.null end
	if not vgui or not vgui.Create then return nil end
	local ok, null = pcall(vgui.Create, "DPanel")
	if ok and IsValid(null) then
		null:SetSize(0, 0)
		null:SetVisible(false)
		xgui.null = null
		return null
	end
	return nil
end
xgui.ensureNullPanel = ensureNullPanel
if hook and hook.Add then
	-- Must not return the created panel from the hook: a non-nil hook return
	-- value short-circuits the hook chain (vanilla GMod and Lithium alike),
	-- which would skip later InitPostEntity hooks such as cl_mainmenu's
	-- StartBreachIntro and prevent the main menu from being created.
	hook.Add("InitPostEntity", "ULX4_XGUI_NullPanel", function()
		ensureNullPanel()
	end)
end
if timer and timer.Simple then
	timer.Simple(0, ensureNullPanel)
end

-- Old xlib uses SKIN.text_dark for label colors.
SKIN = SKIN or {}
if not SKIN.text_dark then
	SKIN.text_dark = Color(240, 240, 240, 255)
end

-- Make sure hook tables exist for legacy modules that register before
-- prepareDataType is called.
local function ensureDataTypeHooks(dtype)
	if not xgui.hook[dtype] then
		xgui.hook[dtype] = { clear = {}, process = {}, done = {}, add = {}, update = {}, remove = {}, data = {} }
	end
	return xgui.hook[dtype]
end

function xgui.prepareDataType(dtype, location)
	if not xgui.data[dtype] then
		xgui.data[dtype] = location or {}
	end
	ensureDataTypeHooks(dtype)
end

function xgui.hookEvent(dtype, event, func, name)
	local hooks = ensureDataTypeHooks(dtype)
	if not name then name = "FixMe" .. math.floor(math.random() * 100000) end
	if not event then
		hooks[name] = func
	else
		hooks[event] = hooks[event] or {}
		hooks[event][name] = func
	end
end

function xgui.callUpdate(dtype, event, data)
	local hooks = xgui.hook[dtype]
	if not hooks then return end
	if not event then
		for _, func in pairs(hooks) do
			if type(func) == "function" then pcall(func, data) end
		end
	elseif type(hooks[event]) == "table" then
		for _, func in pairs(hooks[event]) do
			if type(func) == "function" then pcall(func, data) end
		end
	end
end

function xgui.queueFunctionCall(fn, tag, ...)
	if type(fn) ~= "function" then
		error("xgui.queueFunctionCall needs a function, got " .. type(fn), 2)
	end
	local stack = xgui._queueStack or {}
	xgui._queueStack = stack
	local args = { ... }
	args.n = select("#", ...)
	stack[#stack + 1] = { fn = fn, tag = tag, args = args }
	if not xgui._queueHooked and hook and hook.Add then
		xgui._queueHooked = true
		hook.Add("Think", "XGUIQueueThink", function()
			local q = xgui._queueStack
			if not q or #q == 0 then
				hook.Remove("Think", "XGUIQueueThink")
				xgui._queueHooked = false
				return
			end
			local item = table.remove(q, 1)
			local ok, err = pcall(item.fn, unpack(item.args, 1, item.args.n))
			if not ok then ErrorNoHalt("[XGUI] queue error: " .. tostring(err) .. "\n") end
		end, HOOK_MONITOR_HIGH or -2)
	end
end

function xgui.flushQueue(tag)
	local stack = xgui._queueStack
	if not stack then return end
	local removeIndices = {}
	for i, fncall in ipairs(stack) do
		if fncall.tag == tag then removeIndices[#removeIndices + 1] = i end
	end
	for i = #removeIndices, 1, -1 do
		table.remove(stack, removeIndices[i])
	end
end

local function replaceModuleEntry(listName, moduleName, entry)
	local list = xgui.modules[listName]
	local replaced = false
	for i = #list, 1, -1 do
		if list[i].name == moduleName then
			table.remove(list, i)
			replaced = true
		end
	end
	list[#list + 1] = entry
	if replaced and xgui.processModules then xgui.processModules() end
end

function xgui.addModule(name, panel, icon, access, tooltip)
	replaceModuleEntry("tab", name, {
		name = name, panel = panel, icon = icon, access = access, tooltip = tooltip,
	})
end

function xgui.addSettingModule(name, panel, icon, access, tooltip)
	replaceModuleEntry("setting", name, {
		name = name, panel = panel, icon = icon, access = access, tooltip = tooltip,
	})
end

function xgui.addSubModule(name, panel, access, mtype)
	replaceModuleEntry("submodule", name, {
		name = name, panel = panel, access = access, mtype = mtype,
	})
end

function xgui.addDataType(name, retrievalFunc, access, maxChunkSize, priority)
	xgui.dataTypes[name] = { getData = retrievalFunc, access = access, maxchunk = maxChunkSize }
end

function xgui.addSVModule() end

function xgui.processModules()
	xgui.callUpdate("onProcessModules")
end

function xgui.show(tabname)
	local gui = ulx and ulx.GUI
	if not gui then return end
	local tab = type(tabname) == "table" and tabname[1] or tabname
	if IsValid(gui.Frame) then
		if type(tab) == "string" and tab ~= "" and gui.SelectTab then
			gui.SelectTab(string.lower(tab))
		end
	else
		if type(tab) == "string" and tab ~= "" then gui.ActiveTab = string.lower(tab) end
		if gui.Open then gui.Open() end
	end
	xgui.callUpdate("onOpen")
end

function xgui.hide()
	local gui = ulx and ulx.GUI
	if gui and gui.Close then gui.Close() end
	xgui.callUpdate("onClose")
end

function xgui.toggle(tabname)
	local gui = ulx and ulx.GUI
	if not gui then return end
	local tab = type(tabname) == "table" and tabname[1] or tabname
	if IsValid(gui.Frame) and gui.Frame:IsVisible() and (type(tab) ~= "string" or tab == "") then
		if gui.Close then gui.Close() end
		xgui.callUpdate("onClose")
	else
		xgui.show(tab)
	end
end

local function zeroPad(value)
	if value < 10 then return "0" .. value end
	return tostring(value)
end

function xgui.ConvertTime(seconds)
	local remaining = math.max(0, tonumber(seconds) or 0)
	local pieces = {}
	local largeUnits = {
		{ 31536000, "year" },
		{ 604800, "week" },
		{ 86400, "day" },
	}
	for i = 1, #largeUnits do
		local span, label = largeUnits[i][1], largeUnits[i][2]
		local amount = math.floor(remaining / span)
		if amount ~= 0 then
			remaining = remaining - amount * span
			pieces[#pieces + 1] = tostring(amount) .. " " .. label .. (amount > 1 and "s, " or ", ")
		end
	end
	local hours = math.floor(remaining / 3600)
	remaining = remaining - hours * 3600
	local minutes = math.floor(remaining / 60)
	remaining = remaining - minutes * 60
	pieces[#pieces + 1] = zeroPad(hours) .. ":" .. zeroPad(minutes) .. ":" .. zeroPad(remaining)
	return table.concat(pieces)
end

function xgui.init() xgui.initialized = true end

-- Legacy XGUI settings save helper (kept for compatibility; uses data folder)
function xgui.saveClientSettings()
	if ULib and ULib.fileWrite then
		local ok, data = pcall(ULib.makeKeyValues, xgui.settings)
		if ok and data then
			ULib.fileWrite("data/ulx/xgui_settings.txt", "# Saved XGUI client preferences\n" .. data)
		end
	end
end
