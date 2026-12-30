--[[
	ULX 4 GUI - Settings tab (XGUI-style Settings module)

	Restores ULX3 XGUI's settings modules:
	- Client -> General Settings, Interface Settings (language, UI scale,
	  animation speed, physgun player pickup, refresh buttons)
	- Server & UCL -> UCL Data, ULX General Settings, Logs, Command/Event
	  Echoes, Admin Votemaps, Player Votemap Settings/List, Reserved Slots,
	  Votekick/Voteban, Gimps, Kick/Ban Reasons, Ban Message, MOTD, Adverts
]]

local GUI = ulx.GUI

-------------------------------------------------------------------------------
-- Generic helpers
-------------------------------------------------------------------------------

local function trim(s)
	return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function copyDeep(v, depth)
	depth = depth or 0
	if depth > 12 then return nil end
	local t = type(v)
	if t == "string" or t == "number" or t == "boolean" then return v end
	if t == "table" then
		local out = {}
		for k, val in pairs(v) do
			if type(k) == "string" or type(k) == "number" then
				out[k] = copyDeep(val, depth + 1)
			end
		end
		return out
	end
	return nil
end

local function tableSignature(v, depth)
	depth = depth or 0
	if depth > 12 then return "..." end
	local t = type(v)
	if t == "string" then return string.format("%q", v) end
	if t == "number" or t == "boolean" then return tostring(v) end
	if t ~= "table" then return "" end
	local keys = {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b)
		if type(a) == type(b) then return tostring(a) < tostring(b) end
		return type(a) == "number"
	end)
	local parts = {}
	for i = 1, #keys do
		local k = keys[i]
		parts[#parts + 1] = tostring(k) .. "=" .. tableSignature(v[k], depth + 1)
	end
	return "{" .. table.concat(parts, ",") .. "}"
end

local function splitTextLines(text)
	local lines = {}
	for line in (tostring(text or "") .. "\n"):gmatch("(.-)\r?\n") do
		lines[#lines + 1] = line
	end
	if #lines > 1 and lines[#lines] == "" then lines[#lines] = nil end
	return lines
end

local function getCvarRaw(name)
	local cv = GetConVar and GetConVar(name) or nil
	if cv and cv.GetString then
		local ok, v = pcall(cv.GetString, cv)
		if ok and v ~= nil then return tostring(v) end
	end
	return nil
end

local function cvarString(name, default)
	local v = getCvarRaw(name)
	if v == nil then return default or "" end
	return v
end

local function cvarNumber(name, default)
	local v = tonumber(getCvarRaw(name) or "")
	if v == nil then return default end
	return v
end

local function cvarBool(name, default)
	local v = getCvarRaw(name)
	if v == nil then return default == true or default == "1" or default == 1 end
	v = string.lower(trim(v))
	if v == "" or v == "0" or v == "false" then return false end
	return true
end

local function setServerCvar(name, value)
	GUI.SendAction("set_cvar", { name = name, value = tostring(value) })
end

local function parseRGB(str)
	local r, g, b = tostring(str or ""):match("(%d+)%s+(%d+)%s+(%d+)")
	return tonumber(r) or 255, tonumber(g) or 255, tonumber(b) or 255
end

local function formatRGB(r, g, b)
	return string.format("%d %d %d", math.floor(r or 255), math.floor(g or 255), math.floor(b or 255))
end

-------------------------------------------------------------------------------
-- Form widgets (all coordinates/sizes are base units, scaled by GUI wrappers)
-------------------------------------------------------------------------------

local function addRow(list, height)
	local row = GUI.CreateVGUI("DPanel", nil)
	row:SetTall(height or 22)
	row.Paint = function() end
	list:Add(row)
	return row
end

local function addHeader(list, text)
	local row = addRow(list, 22)
	local lbl = GUI.CreateLabel(row, text, GUI.COLOR_ACCENT, "DermaDefaultBold")
	lbl:SizeToContents()
	lbl:SetPos(0, 3)
	return row, lbl
end

local function addHint(list, formW, text, height)
	height = height or 20
	local row = addRow(list, height)
	local lbl = GUI.CreateLabel(row, text, GUI.COLOR_TEXT_DIM, "DermaDefault")
	if lbl.SetWrap then lbl:SetWrap(true) end
	lbl:SetPos(0, 1)
	lbl:SetSize(formW, height - 2)
	return row, lbl
end

local function createCheckbox(row, x, y, width, text, checked, opts)
	opts = opts or {}
	local btn = GUI.CreateButton(row, "", {
		style = "row",
		onClick = function(self)
			if self.Disabled then return end
			self.Checked = not self.Checked
			if opts.onChange then opts.onChange(self.Checked) end
		end,
	})
	btn:SetPos(x, y)
	btn:SetSize(width, 18)
	btn.Checked = checked == true
	btn.LabelText = text
	btn.Disabled = opts.disabled == true
	btn.Paint = function(self, w, h)
		local hover = self:IsHovered() and not self.Disabled
		draw.RoundedBox(2, 0, 0, w, h, hover and GUI.COLOR_ACCENT_DIM or GUI.COLOR_PANEL_ALT)
		local boxSize = GUI.S(11)
		local bx = GUI.S(4)
		local by = math.floor((h - boxSize) / 2)
		draw.RoundedBox(2, bx, by, boxSize, boxSize, self.Checked and GUI.COLOR_ACCENT or GUI.COLOR_BG)
		surface.SetDrawColor(GUI.COLOR_BORDER)
		surface.DrawOutlinedRect(bx, by, boxSize, boxSize, 1)
		if self.Checked then
			draw.SimpleText("x", GUI.FontName("DermaDefaultBold"), bx + boxSize / 2, by + boxSize / 2, GUI.COLOR_WHITE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		local col = self.Disabled and GUI.COLOR_TEXT_DIM or GUI.COLOR_TEXT
		draw.SimpleText(self.LabelText or "", GUI.FontName("DermaDefault"), GUI.S(20), math.floor(h / 2), col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	return btn
end

local function checkboxRow(list, formW, text, cvarName, default)
	local row = addRow(list, 20)
	return createCheckbox(row, 0, 1, formW, text, cvarBool(cvarName, default), {
		onChange = function(v) setServerCvar(cvarName, v and "1" or "0") end,
	})
end

local function createSlider(parent, x, y, width, label, minVal, maxVal, decimal, value, onChange, formatter)
	decimal = tonumber(decimal) or 0
	local container = GUI.CreateVGUI("DPanel", parent)
	container._ulxNoDrag = true
	container:SetPos(x, y)
	container:SetSize(width, 34)
	container.Paint = function() end

	local lbl = GUI.CreateLabel(container, label, GUI.COLOR_TEXT, "DermaDefault")
	lbl:SizeToContents()
	lbl:SetPos(0, 0)

	local valLbl = GUI.CreateLabel(container, "", GUI.COLOR_TEXT_DIM, "DermaDefault")
	valLbl:SetPos(width - 70, 0)
	valLbl:SetWide(70)
	if valLbl.SetContentAlignment then valLbl:SetContentAlignment(6) end

	local cur = minVal
	local function updateText()
		if formatter then
			valLbl:SetText(formatter(cur))
		else
			valLbl:SetText(string.format("%." .. decimal .. "f", cur))
		end
	end

	local track = GUI.CreateVGUI("DPanel", container)
	track._ulxNoDrag = true
	if track.SetMouseInputEnabled then track:SetMouseInputEnabled(true) end
	track:SetPos(0, 17)
	track:SetSize(width, 14)

	local function setValue(v, fire)
		v = math.Clamp(tonumber(v) or minVal, minVal, maxVal)
		local mult = 10 ^ decimal
		if decimal > 0 then
			v = math.floor(v * mult + 0.5) / mult
		else
			v = math.floor(v + 0.5)
		end
		cur = v
		updateText()
		if fire and onChange then onChange(v) end
	end
	container.SetValue = function(_, v, fire) setValue(v, fire) end
	container.GetValue = function() return cur end

	track.Paint = function(self, w, h)
		draw.RoundedBox(3, 0, 2, w, h - 4, GUI.COLOR_BG)
		surface.SetDrawColor(GUI.COLOR_BORDER)
		surface.DrawOutlinedRect(0, 2, w, h - 4, 1)
		local frac = 0
		if maxVal > minVal then frac = (cur - minVal) / (maxVal - minVal) end
		frac = math.Clamp(frac, 0, 1)
		local pad = GUI.S(5)
		local span = math.max(1, w - pad * 2)
		local fx = math.floor(pad + span * frac)
		if fx > pad then
			draw.RoundedBox(3, pad, 3, fx - pad, h - 6, GUI.COLOR_ACCENT_DIM)
		end
		local knobW = GUI.S(8)
		draw.RoundedBox(3, math.floor(fx - knobW / 2), 1, knobW, h - 2, GUI.COLOR_ACCENT)
	end

	local function updateFromMouse(self)
		local cx = 0
		if self.LocalCursorPos then
			local ok, x = pcall(self.LocalCursorPos, self)
			if ok then cx = tonumber(x) or 0 end
		end
		local w = self:GetWide()
		local pad = GUI.S(5)
		local frac = math.Clamp((cx - pad) / math.max(1, w - pad * 2), 0, 1)
		setValue(minVal + (maxVal - minVal) * frac, false)
	end
	track.OnMousePressed = function(self, code)
		if code ~= MOUSE_LEFT then return end
		self.Dragging = true
		if self.MouseCapture then self:MouseCapture(true) end
		updateFromMouse(self)
		return true
	end
	track.OnMouseDragged = function(self)
		if self.Dragging then updateFromMouse(self) end
	end
	track.OnMouseReleased = function(self, code)
		if self.Dragging then
			self.Dragging = false
			if self.MouseCapture then self:MouseCapture(false) end
			updateFromMouse(self)
			if onChange then onChange(cur) end
		end
	end
	track.OnMouseWheeled = function(self, delta)
		local step = (maxVal - minVal) / (decimal > 0 and 20 or 10)
		setValue(cur + (delta > 0 and step or -step), true)
	end

	setValue(value ~= nil and value or minVal, false)
	return container
end

local function sliderRow(list, formW, label, cvarName, minV, maxV, decimal, default)
	local row = addRow(list, 36)
	return createSlider(row, 0, 0, formW, label, minV, maxV, decimal, cvarNumber(cvarName, default), function(v)
		if (decimal or 0) == 0 then
			setServerCvar(cvarName, tostring(math.floor(v + 0.5)))
		else
			setServerCvar(cvarName, string.format("%." .. decimal .. "f", v))
		end
	end)
end

local function createCombo(parent, x, y, width, choices, selected, onSelect)
	local combo = GUI.CreateComboBox(parent)
	combo:SetPos(x, y)
	combo:SetSize(width, 20)
	for i = 1, #choices do combo:AddChoice(choices[i]) end
	if selected and choices[selected] then combo:SetText(choices[selected]) end
	combo.OnSelect = function(self, index, value, dataArg)
		if onSelect then onSelect(tonumber(index) or 1, value) end
	end
	return combo
end

local function comboRow(list, formW, label, cvarName, choices, values, default)
	local row = addRow(list, 40)
	local lbl = GUI.CreateLabel(row, label, GUI.COLOR_TEXT, "DermaDefault")
	lbl:SizeToContents()
	lbl:SetPos(0, 0)
	local cur = tonumber(getCvarRaw(cvarName) or "")
	if cur == nil then cur = default end
	local sel = 1
	if values then
		for i = 1, #values do
			if values[i] == cur then sel = i break end
		end
	end
	createCombo(row, 0, 18, formW, choices, sel, function(index)
		local v
		if values then v = values[index] else v = index - 1 end
		if v ~= nil then setServerCvar(cvarName, tostring(v)) end
	end)
	return row
end

local function createEntry(parent, x, y, width, text, onCommit, height)
	local ent = GUI.CreateTextEntry(parent, "")
	ent:SetPos(x, y)
	ent:SetSize(width, height or 20)
	ent:SetText(tostring(text or ""))
	local last = ent:GetText()
	local function commit(self)
		local v = self:GetText() or ""
		if v ~= last then
			last = v
			if onCommit then onCommit(v) end
		end
	end
	ent.OnEnter = function(self) commit(self) end
	ent.OnLoseFocus = function(self)
		if hook and hook.Call then hook.Call("OnTextEntryLoseFocus", nil, self) end
		commit(self)
	end
	return ent
end

local function entryRow(list, formW, label, cvarName, default, hint)
	local height = hint and 54 or 40
	local row = addRow(list, height)
	local lbl = GUI.CreateLabel(row, label, GUI.COLOR_TEXT, "DermaDefault")
	lbl:SizeToContents()
	lbl:SetPos(0, 0)
	createEntry(row, 0, 18, formW, cvarString(cvarName, default), function(v)
		setServerCvar(cvarName, trim(v))
	end)
	if hint then
		local hintLbl = GUI.CreateLabel(row, hint, GUI.COLOR_TEXT_DIM, "DermaDefault")
		hintLbl:SizeToContents()
		hintLbl:SetPos(0, 40)
	end
	return row
end

local function inlineEntry(list, formW, label, value, onCommit, labelW)
	labelW = labelW or 130
	local row = addRow(list, 22)
	local lbl = GUI.CreateLabel(row, label, GUI.COLOR_TEXT, "DermaDefault")
	lbl:SizeToContents()
	lbl:SetPos(0, 3)
	createEntry(row, labelW, 1, math.max(60, formW - labelW), value, onCommit)
	return row
end

local function createMultilineEntry(parent, x, y, width, height, text)
	local ent = GUI.CreateVGUI("DTextEntry", parent)
	ent._ulxNoDrag = true
	ent:SetPos(x, y)
	ent:SetSize(width, height)
	ent:SetFont(GUI.FontName("DermaDefault"))
	ent:SetMultiline(true)
	ent:SetText(tostring(text or ""))
	if ent.SetDrawBackground then ent:SetDrawBackground(false) end
	ent.Paint = function(self, w, h)
		draw.RoundedBox(2, 0, 0, w, h, GUI.COLOR_PANEL_ALT)
		surface.SetDrawColor(GUI.COLOR_BORDER)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		self:DrawTextEntryText(GUI.COLOR_TEXT, GUI.COLOR_ACCENT, GUI.COLOR_TEXT)
	end
	return ent
end

local function openColorPicker(current, onApply)
	local frame = GUI.CreateVGUI("DFrame")
	frame:SetSize(280, 270)
	frame:Center()
	frame:SetTitle(GUI.T("settings_color_picker"))
	frame:MakePopup()
	frame:SetDeleteOnClose(true)
	local mixer = vgui.Create("DColorMixer", frame)
	mixer:SetPos(GUI.S(10), GUI.S(30))
	mixer:SetSize(GUI.S(260), GUI.S(190))
	if mixer.SetPalette then mixer:SetPalette(false) end
	if current and mixer.SetColor then mixer:SetColor(current) end
	local ok = GUI.CreateButton(frame, GUI.T("yes"), {
		onClick = function()
			local c = mixer.GetColor and mixer:GetColor() or current
			if onApply and c then onApply(c) end
			frame:Remove()
		end,
	})
	ok:SetPos(10, 228)
	ok:SetSize(120, 24)
	local cancel = GUI.CreateButton(frame, GUI.T("no"), {
		style = "flat",
		onClick = function() frame:Remove() end,
	})
	cancel:SetPos(150, 228)
	cancel:SetSize(120, 24)
end

local function colorCvarRow(list, formW, label, cvarName, defaultRGB)
	local row = addRow(list, 20)
	local r, g, b = parseRGB(cvarString(cvarName, defaultRGB or "255 255 255"))
	local lbl = GUI.CreateLabel(row, label, GUI.COLOR_TEXT, "DermaDefault")
	lbl:SizeToContents()
	lbl:SetPos(0, 2)
	local btn = GUI.CreateButton(row, "", {
		style = "flat",
		onClick = function(self)
			openColorPicker(Color(r, g, b), function(c)
				r, g, b = math.floor(c.r or 0), math.floor(c.g or 0), math.floor(c.b or 0)
				self.ColorSwatch = Color(r, g, b)
				self.LabelText = formatRGB(r, g, b)
				setServerCvar(cvarName, formatRGB(r, g, b))
			end)
		end,
	})
	btn:SetPos(formW - 120, 0)
	btn:SetSize(120, 18)
	btn.ColorSwatch = Color(r, g, b)
	btn.LabelText = formatRGB(r, g, b)
	btn.Paint = function(self, w, h)
		local hover = self:IsHovered()
		draw.RoundedBox(2, 0, 0, w, h, hover and GUI.COLOR_ACCENT_DIM or GUI.COLOR_PANEL_ALT)
		surface.SetDrawColor(GUI.COLOR_BORDER)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		draw.RoundedBox(2, GUI.S(3), GUI.S(3), GUI.S(12), h - GUI.S(6), self.ColorSwatch or GUI.COLOR_ACCENT)
		draw.SimpleText(self.LabelText or "", GUI.FontName("DermaDefault"), GUI.S(20), math.floor(h / 2), GUI.COLOR_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	return row
end

-------------------------------------------------------------------------------
-- Category builders
-------------------------------------------------------------------------------

local BUILDERS = {}

-- UCL Data ---------------------------------------------------------------
BUILDERS.ucl = function(list, formW)
	local stats = GUI.State.stats or {}
	local lines = {
		string.format(GUI.T("settings_version"), tostring(stats.version or (ulx4 and ulx4.version) or ulx.VERSION or "?")),
		string.format(GUI.T("settings_info_groups"), stats.groups or 0),
		string.format(GUI.T("settings_info_users"), stats.users or 0),
		GUI.T("settings_info_files"),
	}
	for i = 1, #lines do
		local row = addRow(list, 20)
		local lbl = GUI.CreateLabel(row, lines[i], GUI.COLOR_TEXT, "DermaDefault")
		lbl:SizeToContents()
		lbl:SetPos(0, 2)
	end
	local row = addRow(list, 28)
	local saveBtn = GUI.CreateButton(row, GUI.T("settings_save_ucl"), {
		onClick = function() GUI.SendAction("save_ucl", {}) end,
	})
	saveBtn:SetPos(0, 2)
	saveBtn:SetSize(120, 22)
	local reloadBtn = GUI.CreateButton(row, GUI.T("settings_reload_ucl"), {
		onClick = function()
			Derma_Query(GUI.T("settings_reload_confirm"), GUI.T("settings_reload_ucl"),
				GUI.T("yes"), function() GUI.SendAction("reload_ucl", {}) end,
				GUI.T("no"), function() end)
		end,
	})
	reloadBtn:SetPos(128, 2)
	reloadBtn:SetSize(120, 22)
end

-- Client: General --------------------------------------------------------
BUILDERS.client_general = function(list, formW)
	local row = addRow(list, 46)
	local langLbl = GUI.CreateLabel(row, GUI.T("settings_language") .. ":", GUI.COLOR_TEXT, "DermaDefaultBold")
	langLbl:SizeToContents()
	langLbl:SetPos(0, 0)
	local currentLang = GUI.GetLanguage()
	local langBtn = GUI.CreateButton(row, GUI.T("language_name_" .. currentLang), {
		style = "flat",
		alignLeft = true,
		onClick = function()
			local options = {}
			for i = 1, #GUI.Languages do
				local lang = GUI.Languages[i]
				options[#options + 1] = { value = lang, label = GUI.T("language_name_" .. lang) }
			end
			GUI.OpenChoiceMenu(options, function(lang)
				if lang ~= GUI.GetLanguage() then
					GUI.SelectedSettingTab = "client"
					GUI.SetLanguage(lang)
					GUI.Rebuild()
				end
			end, currentLang)
		end,
	})
	langBtn:SetPos(0, 18)
	langBtn:SetSize(formW, 22)
	local hintRow = addHint(list, formW, GUI.T("settings_language_hint"), 18)

	local scaleRow = addRow(list, 36)
	createSlider(scaleRow, 0, 0, formW, GUI.T("settings_ui_scale"), 0.75, 1.75, 2, GUI.GetScale(), function(v)
		GUI.SetScale(v)
	end, function(v) return string.format("%.0f%%", v * 100) end)
	addHint(list, formW, GUI.T("settings_ui_scale_hint"), 18)
end

-- Client: Interface ------------------------------------------------------
BUILDERS.client_interface = function(list, formW)
	local canPickup = GUI.HasPerm("physgunplayer")
	local pickupVal = true
	local cv = GetConVar and GetConVar("cl_pickupplayers") or nil
	if cv and cv.GetBool then
		local ok, v = pcall(cv.GetBool, cv)
		if ok then pickupVal = v end
	end
	local row = addRow(list, 20)
	createCheckbox(row, 0, 1, formW, GUI.T("settings_pickup_players"), pickupVal, {
		disabled = not canPickup,
		onChange = function(v) RunConsoleCommand("cl_pickupplayers", v and "1" or "0") end,
	})
	if not canPickup then
		addHint(list, formW, GUI.T("settings_pickup_players_need_perm"), 18)
	end

	local animRow = addRow(list, 36)
	createSlider(animRow, 0, 0, formW, GUI.T("settings_anim_time"), 0, 2, 2, GUI.GetAnimTime(), function(v)
		if cookie and cookie.Set then
			cookie.Set("ulx4_gui_animtime", string.format("%.2f", v), 60 * 60 * 24 * 365)
		end
	end)
	addHint(list, formW, GUI.T("settings_anim_time_hint"), 18)

	local btnRow = addRow(list, 28)
	local refreshModules = GUI.CreateButton(btnRow, GUI.T("settings_refresh_modules"), {
		onClick = function() GUI.Rebuild() end,
	})
	refreshModules:SetPos(0, 2)
	refreshModules:SetSize(140, 22)
	local refreshData = GUI.CreateButton(btnRow, GUI.T("settings_refresh_data"), {
		style = "flat",
		onClick = function()
			GUI.RequestData()
			GUI.SendAction("request", {})
		end,
	})
	refreshData:SetPos(148, 2)
	refreshData:SetSize(140, 22)
end

-- ULX General Settings ---------------------------------------------------
BUILDERS.general_ulx = function(list, formW)
	sliderRow(list, formW, GUI.T("settings_chattime"), "ulx_chattime", 0, 5, 1, 1.5)
	comboRow(list, formW, GUI.T("settings_mechat"), "ulx_meChatEnabled",
		{ GUI.T("settings_mechat_off"), GUI.T("settings_mechat_sandbox"), GUI.T("settings_mechat_on") },
		{ 0, 1, 2 }, 1)
	entryRow(list, formW, GUI.T("settings_welcomemessage"), "ulx_welcomemessage", "", GUI.T("settings_welcomemessage_hint"))
	sliderRow(list, formW, GUI.T("settings_namechange_count"), "ulx_kickAfterNameChanges", 0, 10, 0, 0)
	sliderRow(list, formW, GUI.T("settings_namechange_cooldown"), "ulx_kickAfterNameChangesCooldown", 0, 600, 0, 60)
	checkboxRow(list, formW, GUI.T("settings_namechange_warning"), "ulx_kickAfterNameChangesWarning", 1)
	checkboxRow(list, formW, GUI.T("settings_gravity_protection"), "ulx_gravityProtection", 1)
end

-- ULX Logs ---------------------------------------------------------------
BUILDERS.logs = function(list, formW)
	checkboxRow(list, formW, GUI.T("settings_logfile"), "ulx_logFile", 1)
	checkboxRow(list, formW, GUI.T("settings_logchat"), "ulx_logChat", 1)
	checkboxRow(list, formW, GUI.T("settings_logevents"), "ulx_logEvents", 1)
	checkboxRow(list, formW, GUI.T("settings_logspawns"), "ulx_logSpawns", 1)
	checkboxRow(list, formW, GUI.T("settings_logjoinleave"), "ulx_logJoinLeaveEcho", 1)
	entryRow(list, formW, GUI.T("settings_logdir"), "ulx_logDir", "ulx_logs", GUI.T("settings_logdir_hint"))
end

-- ULX Command/Event Echoes ----------------------------------------------
BUILDERS.echoes = function(list, formW)
	comboRow(list, formW, GUI.T("settings_logecho"), "ulx_logEcho",
		{ GUI.T("settings_logecho_0"), GUI.T("settings_logecho_1"), GUI.T("settings_logecho_2") },
		{ 0, 1, 2 }, 2)
	comboRow(list, formW, GUI.T("settings_logspawnsecho"), "ulx_logSpawnsEcho",
		{ GUI.T("settings_logspawnsecho_m1"), GUI.T("settings_logspawnsecho_0"), GUI.T("settings_logspawnsecho_1"), GUI.T("settings_logspawnsecho_2") },
		{ -1, 0, 1, 2 }, 1)
	checkboxRow(list, formW, GUI.T("settings_voteecho"), "ulx_voteEcho", 0)
	checkboxRow(list, formW, GUI.T("settings_logechocolors"), "ulx_logEchoColors", 1)
	colorCvarRow(list, formW, GUI.T("settings_color_default"), "ulx_logEchoColorDefault", "151 211 255")
	colorCvarRow(list, formW, GUI.T("settings_color_console"), "ulx_logEchoColorConsole", "0 0 0")
	colorCvarRow(list, formW, GUI.T("settings_color_self"), "ulx_logEchoColorSelf", "75 0 130")
	colorCvarRow(list, formW, GUI.T("settings_color_everyone"), "ulx_logEchoColorEveryone", "0 128 128")
	checkboxRow(list, formW, GUI.T("settings_color_playerasgroup"), "ulx_logEchoColorPlayerAsGroup", 1)
	colorCvarRow(list, formW, GUI.T("settings_color_player"), "ulx_logEchoColorPlayer", "255 255 0")
	colorCvarRow(list, formW, GUI.T("settings_color_misc"), "ulx_logEchoColorMisc", "0 255 0")
end

-- Admin Votemaps ---------------------------------------------------------
BUILDERS.adminvotemaps = function(list, formW)
	sliderRow(list, formW, GUI.T("settings_votemap2_ratio"), "ulx_votemap2Successratio", 0, 1, 2, 0.5)
	sliderRow(list, formW, GUI.T("settings_votemap2_minvotes"), "ulx_votemap2Minvotes", 0, 10, 0, 3)
end

-- Player Votemap Settings ------------------------------------------------
BUILDERS.votemapsettings = function(list, formW)
	checkboxRow(list, formW, GUI.T("settings_votemap_enabled"), "ulx_votemapEnabled", 1)
	sliderRow(list, formW, GUI.T("settings_votemap_mintime"), "ulx_votemapMintime", 0, 300, 0, 10)
	sliderRow(list, formW, GUI.T("settings_votemap_waittime"), "ulx_votemapWaittime", 0, 60, 1, 5)
	sliderRow(list, formW, GUI.T("settings_votemap_ratio"), "ulx_votemapSuccessratio", 0, 1, 2, 0.5)
	sliderRow(list, formW, GUI.T("settings_votemap_minvotes"), "ulx_votemapMinvotes", 0, 10, 0, 3)
	sliderRow(list, formW, GUI.T("settings_votemap_vetotime"), "ulx_votemapVetotime", 0, 300, 0, 30)
end

-- Player Votemap List ----------------------------------------------------
BUILDERS.votemaplist = function(list, formW, stateSettings)
	addHint(list, formW, GUI.T("settings_votemap_list_hint"), 18)
	comboRow(list, formW, GUI.T("settings_votemap_mode"), "ulx_votemapMapmode",
		{ GUI.T("settings_votemap_mode_1"), GUI.T("settings_votemap_mode_2") },
		{ 1, 2 }, 1)

	local allowed = stateSettings and stateSettings.votemaps or {}
	local allMaps = stateSettings and stateSettings.allmaps or {}
	local allowedSet = {}
	for i = 1, #allowed do allowedSet[allowed[i]] = true end
	local excluded = {}
	for i = 1, #allMaps do
		if not allowedSet[allMaps[i]] then excluded[#excluded + 1] = allMaps[i] end
	end

	local row = addRow(list, 232)
	local colW = math.floor((formW - 8) / 2)
	local selected = {}
	local updateButtons

	local function buildColumn(x, titleKey, maps, kind)
		local title = GUI.CreateLabel(row, GUI.T(titleKey), GUI.COLOR_TEXT, "DermaDefaultBold")
		title:SizeToContents()
		title:SetPos(x, 0)
		local cf = GUI.CreatePanel(row, GUI.COLOR_BG)
		cf:SetPos(x, 16)
		cf:SetSize(colW, 174)
		local sc = vgui.Create("DScrollPanel", cf)
		sc:Dock(FILL)
		local m = math.floor(GUI.S(2))
		sc:DockMargin(m, m, m, m)
		local lay = vgui.Create("DListLayout")
		sc:AddItem(lay)
		lay.PerformLayout = function(self)
			self:SizeToChildren(false, true)
			self:SetWide(sc:GetWide() - (sc.VBar and sc.VBar.Enabled and GUI.S(16) or 0))
		end
		local buttons = {}
		local function refreshVisuals()
			for i = 1, #buttons do
				local b = buttons[i]
				if b.StyleOpts then b.StyleOpts.active = (selected[kind] == b.MapName) end
			end
		end
		for i = 1, #maps do
			local mapName = maps[i]
			local b = GUI.CreateButton(nil, mapName, {
				style = "row",
				alignLeft = true,
				font = "DermaDefault",
				onClick = function()
					if selected[kind] == mapName then selected[kind] = nil else selected[kind] = mapName end
					refreshVisuals()
					if updateButtons then updateButtons() end
				end,
			})
			b:SetTall(17)
			b.MapName = mapName
			buttons[#buttons + 1] = b
			lay:Add(b)
		end
		if #maps == 0 then
			local empty = GUI.CreateLabel(nil, GUI.T("settings_votemap_empty"), GUI.COLOR_TEXT_DIM, "DermaDefault")
			empty:SetTall(17)
			lay:Add(empty)
		end
		return refreshVisuals
	end

	local updateAllowed = buildColumn(0, "settings_votemap_allowed", allowed, "allowed")
	local updateExcluded = buildColumn(colW + 8, "settings_votemap_excluded", excluded, "excluded")

	local removeBtn, addBtn
	updateButtons = function()
		if removeBtn and removeBtn.StyleOpts then removeBtn.StyleOpts.disabled = (selected.allowed == nil) end
		if addBtn and addBtn.StyleOpts then addBtn.StyleOpts.disabled = (selected.excluded == nil) end
	end

	removeBtn = GUI.CreateButton(row, GUI.T("settings_votemap_remove"), {
		style = "flat",
		disabled = true,
		onClick = function()
			local mapName = selected.allowed
			if not mapName then return end
			local newAllowed = {}
			for i = 1, #allowed do
				if allowed[i] ~= mapName then newAllowed[#newAllowed + 1] = allowed[i] end
			end
			GUI.SendAction("set_votemaps", { maps = newAllowed })
		end,
	})
	removeBtn:SetPos(0, 200)
	removeBtn:SetSize(colW, 22)
	addBtn = GUI.CreateButton(row, GUI.T("settings_votemap_add"), {
		style = "flat",
		disabled = true,
		onClick = function()
			local mapName = selected.excluded
			if not mapName then return end
			local newAllowed = {}
			for i = 1, #allowed do newAllowed[#newAllowed + 1] = allowed[i] end
			newAllowed[#newAllowed + 1] = mapName
			table.sort(newAllowed)
			GUI.SendAction("set_votemaps", { maps = newAllowed })
		end,
	})
	addBtn:SetPos(colW + 8, 200)
	addBtn:SetSize(colW, 22)
	updateButtons()
end

-- Reserved Slots ---------------------------------------------------------
BUILDERS.rslots = function(list, formW)
	local maxPlayers = 32
	if game and game.MaxPlayers then
		local ok, mp = pcall(game.MaxPlayers, game)
		if ok and tonumber(mp) and tonumber(mp) > 0 then maxPlayers = tonumber(mp) end
	end
	comboRow(list, formW, GUI.T("settings_rslots_mode"), "ulx_rslotsMode",
		{ GUI.T("settings_rslots_mode_0"), GUI.T("settings_rslots_mode_1"), GUI.T("settings_rslots_mode_2"), GUI.T("settings_rslots_mode_3") },
		{ 0, 1, 2, 3 }, 0)
	sliderRow(list, formW, GUI.T("settings_rslots_count"), "ulx_rslots", 0, maxPlayers, 0, 2)
	checkboxRow(list, formW, GUI.T("settings_rslots_visible"), "ulx_rslotsVisible", 1)
	addHint(list, formW, GUI.T("settings_rslots_info"), 96)
end

-- Votekick/Voteban -------------------------------------------------------
BUILDERS.votekick = function(list, formW)
	sliderRow(list, formW, GUI.T("settings_votekick_ratio"), "ulx_votekickSuccessratio", 0, 1, 2, 0.6)
	sliderRow(list, formW, GUI.T("settings_votekick_minvotes"), "ulx_votekickMinvotes", 0, 10, 0, 2)
	sliderRow(list, formW, GUI.T("settings_voteban_ratio"), "ulx_votebanSuccessratio", 0, 1, 2, 0.7)
	sliderRow(list, formW, GUI.T("settings_voteban_minvotes"), "ulx_votebanMinvotes", 0, 10, 0, 3)
end

-- Gimps ------------------------------------------------------------------
local function buildStringList(list, formW, items, addAction, removeAction, hintKey, placeholderKey)
	addHint(list, formW, GUI.T(hintKey), 18)
	local inputRow = addRow(list, 24)
	local ent = GUI.CreateTextEntry(inputRow, GUI.T(placeholderKey))
	ent:SetPos(0, 1)
	ent:SetSize(formW - 66, 20)
	local addBtn = GUI.CreateButton(inputRow, GUI.T("settings_add"), {
		onClick = function()
			local text = trim(ent:GetText())
			if text == "" then return end
			GUI.SendAction(addAction, { text = text })
			ent:SetText("")
		end,
	})
	addBtn:SetPos(formW - 60, 0)
	addBtn:SetSize(60, 20)
	ent.OnEnter = function(self) addBtn.DoClick(addBtn) end
	ent.OnLoseFocus = function(self)
		if hook and hook.Call then hook.Call("OnTextEntryLoseFocus", nil, self) end
	end

	for i = 1, #items do
		local row = addRow(list, 20)
		local lbl = GUI.CreateLabel(row, tostring(items[i]), GUI.COLOR_TEXT, "DermaDefault")
		lbl:SizeToContents()
		lbl:SetPos(0, 2)
		local btn = GUI.CreateButton(row, GUI.T("settings_remove"), {
			style = "flat",
			onClick = function() GUI.SendAction(removeAction, { index = i }) end,
		})
		btn:SetPos(formW - 60, 0)
		btn:SetSize(60, 18)
	end
	if #items == 0 then
		addHint(list, formW, GUI.T("settings_list_empty"), 18)
	end
end

BUILDERS.gimps = function(list, formW, stateSettings)
	buildStringList(list, formW, stateSettings and stateSettings.gimps or {}, "add_gimp", "remove_gimp", "settings_gimp_hint", "settings_gimp_placeholder")
end

BUILDERS.banreasons = function(list, formW, stateSettings)
	buildStringList(list, formW, stateSettings and stateSettings.banreasons or {}, "add_banreason", "remove_banreason", "settings_banreason_hint", "settings_banreason_placeholder")
end

-- Ban Message ------------------------------------------------------------
BUILDERS.banmessage = function(list, formW, stateSettings)
	addHint(list, formW, GUI.T("settings_banmessage_label"), 18)
	local editRow = addRow(list, 186)
	local ent = createMultilineEntry(editRow, 0, 0, formW, 184, stateSettings and stateSettings.banmessage or "")

	local varRow = addRow(list, 40)
	local varLbl = GUI.CreateLabel(varRow, GUI.T("settings_banmessage_var_label"), GUI.COLOR_TEXT, "DermaDefault")
	varLbl:SizeToContents()
	varLbl:SetPos(0, 0)
	local varKeys = {
		{ key = "settings_banmessage_var_1", token = "{{BANNED_BY}}" },
		{ key = "settings_banmessage_var_2", token = "{{BAN_START}}" },
		{ key = "settings_banmessage_var_3", token = "{{REASON}}" },
		{ key = "settings_banmessage_var_4", token = "{{TIME_LEFT}}" },
		{ key = "settings_banmessage_var_5", token = "{{STEAMID}}" },
		{ key = "settings_banmessage_var_6", token = "{{STEAMID64}}" },
	}
	local varChoices = {}
	for i = 1, #varKeys do varChoices[i] = GUI.T(varKeys[i].key) end
	createCombo(varRow, 0, 18, formW, varChoices, nil, function(index)
		local info = varKeys[index]
		if not info then return end
		local cur = ent:GetText() or ""
		ent:SetText(cur .. info.token)
	end)

	local btnRow = addRow(list, 28)
	local previewBtn = GUI.CreateButton(btnRow, GUI.T("settings_banmessage_preview"), {
		style = "flat",
		onClick = function()
			if not (ulx4 and ulx4.bans and ulx4.bans.getMessage) then return end
			local now = os.time()
			local message = ulx4.bans.getMessage("STEAM_1:1:1111111", {
				admin = "Sample Moderator (STEAM_1:1:0000001)",
				name = "Example Player",
				reason = "Rule violation example",
				time = now,
				unban = now + 1654654,
			}, ent:GetText() or "")
			Derma_Message(tostring(message or ""), GUI.T("settings_ulx_banmessage"))
		end,
	})
	previewBtn:SetPos(0, 2)
	previewBtn:SetSize(120, 22)
	local saveBtn = GUI.CreateButton(btnRow, GUI.T("settings_save"), {
		onClick = function()
			GUI.SendAction("save_banmessage", { message = ent:GetText() or "" })
		end,
	})
	saveBtn:SetPos(128, 2)
	saveBtn:SetSize(120, 22)
end

-- MOTD -------------------------------------------------------------------
local MOTD_SECTION_TYPES = {
	{ type = "text", key = "settings_motd_section_text" },
	{ type = "ordered_list", key = "settings_motd_section_ordered_list" },
	{ type = "list", key = "settings_motd_section_list" },
	{ type = "mods", key = "settings_motd_section_mods" },
	{ type = "admins", key = "settings_motd_section_admins" },
}

local function motdTypeLabel(sectionType)
	for i = 1, #MOTD_SECTION_TYPES do
		if MOTD_SECTION_TYPES[i].type == sectionType then return GUI.T(MOTD_SECTION_TYPES[i].key) end
	end
	return tostring(sectionType or "")
end

local function sortedSectionIndices(info)
	local idx = {}
	for k, v in pairs(info or {}) do
		if type(k) == "number" and type(v) == "table" then idx[#idx + 1] = k end
	end
	table.sort(idx)
	return idx
end

local function compactSections(info)
	local idx = sortedSectionIndices(info)
	local out = {}
	for i = 1, #idx do out[i] = info[idx[i]] end
	for k in pairs(info) do
		if type(k) == "number" then info[k] = nil end
	end
	for i = 1, #out do info[i] = out[i] end
	return out
end

local function newMotdSection(sectionType)
	if sectionType == "text" then
		return { title = "New Section", type = "text", contents = { "Enter text here!" } }
	elseif sectionType == "ordered_list" then
		return { title = "New List", type = "ordered_list", contents = { "First item", "Second item" } }
	elseif sectionType == "list" then
		return { title = "New List", type = "list", contents = { "First item", "Second item" } }
	elseif sectionType == "mods" then
		return { title = "Installed Addons", type = "mods" }
	elseif sectionType == "admins" then
		return { title = "Our Admins", type = "admins", contents = { "superadmin", "admin" } }
	end
	return { title = "New Section", type = "text", contents = {} }
end

BUILDERS.motd = function(list, formW, stateSettings)
	comboRow(list, formW, GUI.T("settings_motd_mode"), "ulx_showMotd",
		{ GUI.T("settings_motd_mode_0"), GUI.T("settings_motd_mode_1"), GUI.T("settings_motd_mode_2"), GUI.T("settings_motd_mode_3") },
		{ 0, 1, 2, 3 }, 2)
	entryRow(list, formW, GUI.T("settings_motd_file"), "ulx_motdfile", "ulx_motd.txt")
	entryRow(list, formW, GUI.T("settings_motd_url"), "ulx_motdurl", "ulyssesmod.net")
	entryRow(list, formW, GUI.T("settings_motd_disabled_msg"), "ulx_motddisabledmessage", "")
	local previewRow = addRow(list, 28)
	local previewBtn = GUI.CreateButton(previewRow, GUI.T("settings_motd_preview"), {
		style = "flat",
		onClick = function() GUI.SendAction("preview_motd", {}) end,
	})
	previewBtn:SetPos(0, 2)
	previewBtn:SetSize(140, 22)

	-- Generator editor (uses a local draft persisted until server state changes)
	local stateMotd = (stateSettings and stateSettings.motd) or { info = {}, style = {} }
	local sig = tableSignature(stateMotd)
	if GUI._MotdDraftSig ~= sig then
		GUI._MotdDraftSig = sig
		GUI._MotdDraft = copyDeep(stateMotd) or { info = {}, style = {} }
	end
	local draft = GUI._MotdDraft
	draft.info = draft.info or {}
	draft.style = draft.style or {}
	draft.style.colors = draft.style.colors or {}
	draft.style.borders = draft.style.borders or {}
	draft.style.fonts = draft.style.fonts or {}

	addHeader(list, GUI.T("settings_motd_generator"))
	inlineEntry(list, formW, GUI.T("settings_motd_description"), draft.info.description or "", function(v)
		draft.info.description = v
	end)

	local sectionIdx = sortedSectionIndices(draft.info)
	for _, si in ipairs(sectionIdx) do
		local section = draft.info[si]
		local headRow = addRow(list, 22)
		local headLbl = GUI.CreateLabel(headRow, string.format(GUI.T("settings_motd_section_header"), si, motdTypeLabel(section.type)), GUI.COLOR_ACCENT, "DermaDefaultBold")
		headLbl:SizeToContents()
		headLbl:SetPos(0, 3)
		local btnUp = GUI.CreateButton(headRow, "^", {
			style = "flat",
			onClick = function()
				local arr = compactSections(draft.info)
				for i = 1, #arr do
					if arr[i] == section and i > 1 then
						arr[i], arr[i - 1] = arr[i - 1], arr[i]
						break
					end
				end
				for i = 1, #arr do draft.info[i] = arr[i] end
				GUI.SelectTab("settings")
			end,
		})
		btnUp:SetPos(formW - 84, 0)
		btnUp:SetSize(24, 20)
		local btnDown = GUI.CreateButton(headRow, "v", {
			style = "flat",
			onClick = function()
				local arr = compactSections(draft.info)
				for i = 1, #arr do
					if arr[i] == section and i < #arr then
						arr[i], arr[i + 1] = arr[i + 1], arr[i]
						break
					end
				end
				for i = 1, #arr do draft.info[i] = arr[i] end
				GUI.SelectTab("settings")
			end,
		})
		btnDown:SetPos(formW - 56, 0)
		btnDown:SetSize(24, 20)
		local btnRemove = GUI.CreateButton(headRow, GUI.T("settings_remove"), {
			style = "flat",
			onClick = function()
				local arr = compactSections(draft.info)
				for i = 1, #arr do
					if arr[i] == section then table.remove(arr, i) break end
				end
				for i = 1, #arr do draft.info[i] = arr[i] end
				GUI.SelectTab("settings")
			end,
		})
		btnRemove:SetPos(formW - 150, 0)
		btnRemove:SetSize(62, 20)

		inlineEntry(list, formW, GUI.T("settings_motd_section_title"), section.title or "", function(v)
			section.title = v
		end)

		local typeRow = addRow(list, 40)
		local typeLbl = GUI.CreateLabel(typeRow, GUI.T("settings_motd_section_type"), GUI.COLOR_TEXT, "DermaDefault")
		typeLbl:SizeToContents()
		typeLbl:SetPos(0, 0)
		local typeChoices, selType = {}, 1
		for i = 1, #MOTD_SECTION_TYPES do
			typeChoices[i] = GUI.T(MOTD_SECTION_TYPES[i].key)
			if MOTD_SECTION_TYPES[i].type == section.type then selType = i end
		end
		createCombo(typeRow, 0, 18, formW, typeChoices, selType, function(index)
			local def = MOTD_SECTION_TYPES[index]
			if not def then return end
			section.type = def.type
			if def.type == "mods" then
				section.contents = nil
			elseif type(section.contents) ~= "table" then
				section.contents = {}
			end
			GUI.SelectTab("settings")
		end)

		if section.type ~= "mods" then
			local contentsLabel = section.type == "admins" and GUI.T("settings_motd_section_groups") or GUI.T("settings_motd_section_contents")
			addHint(list, formW, contentsLabel, 18)
			local contentRow = addRow(list, 108)
			local initialText
			if type(section.contents) == "table" then
				initialText = table.concat(section.contents, "\n")
			else
				initialText = tostring(section.contents or "")
			end
			local ent = createMultilineEntry(contentRow, 0, 0, formW, 104, initialText)
			ent.OnLoseFocus = function(self)
				if hook and hook.Call then hook.Call("OnTextEntryLoseFocus", nil, self) end
				local newContents = splitTextLines(self:GetText())
				if section.type == "admins" then
					local groups = {}
					for i = 1, #newContents do
						local g = trim(newContents[i])
						if g ~= "" then groups[#groups + 1] = g end
					end
					section.contents = groups
				else
					section.contents = newContents
				end
			end
		end
	end

	local addSecRow = addRow(list, 26)
	local addSecBtn = GUI.CreateButton(addSecRow, GUI.T("settings_motd_add_section"), {
		style = "flat",
		onClick = function()
			local options = {}
			for i = 1, #MOTD_SECTION_TYPES do
				options[#options + 1] = { value = MOTD_SECTION_TYPES[i].type, label = GUI.T(MOTD_SECTION_TYPES[i].key) }
			end
			GUI.OpenChoiceMenu(options, function(secType)
				compactSections(draft.info)
				draft.info[#draft.info + 1] = newMotdSection(secType)
				GUI.SelectTab("settings")
			end)
		end,
	})
	addSecBtn:SetPos(0, 2)
	addSecBtn:SetSize(150, 22)

	addHeader(list, GUI.T("settings_motd_style_colors"))
	inlineEntry(list, formW, GUI.T("settings_motd_color_background"), draft.style.colors.background_color or "", function(v) draft.style.colors.background_color = v end)
	inlineEntry(list, formW, GUI.T("settings_motd_color_header"), draft.style.colors.header_color or "", function(v) draft.style.colors.header_color = v end)
	inlineEntry(list, formW, GUI.T("settings_motd_color_header_text"), draft.style.colors.header_text_color or "", function(v) draft.style.colors.header_text_color = v end)
	inlineEntry(list, formW, GUI.T("settings_motd_color_section_text"), draft.style.colors.section_text_color or "", function(v) draft.style.colors.section_text_color = v end)
	inlineEntry(list, formW, GUI.T("settings_motd_color_text"), draft.style.colors.text_color or "", function(v) draft.style.colors.text_color = v end)

	addHeader(list, GUI.T("settings_motd_style_borders"))
	inlineEntry(list, formW, GUI.T("settings_motd_border_color"), draft.style.borders.border_color or "", function(v) draft.style.borders.border_color = v end)
	inlineEntry(list, formW, GUI.T("settings_motd_border_thickness"), draft.style.borders.border_thickness or "", function(v) draft.style.borders.border_thickness = v end)

	addHeader(list, GUI.T("settings_motd_style_fonts"))
	local fontGroups = {
		{ key = "server_name", labelKey = "settings_motd_font_title" },
		{ key = "subtitle", labelKey = "settings_motd_font_subtitle" },
		{ key = "section_title", labelKey = "settings_motd_font_section" },
		{ key = "regular", labelKey = "settings_motd_font_regular" },
	}
	for _, fg in ipairs(fontGroups) do
		addHint(list, formW, GUI.T(fg.labelKey), 18)
		local font = draft.style.fonts[fg.key] or {}
		draft.style.fonts[fg.key] = font
		inlineEntry(list, formW, GUI.T("settings_motd_font_family"), font.family or "", function(v) font.family = v end)
		inlineEntry(list, formW, GUI.T("settings_motd_font_size"), font.size or "", function(v) font.size = v end)
		inlineEntry(list, formW, GUI.T("settings_motd_font_weight"), font.weight or "", function(v) font.weight = v end)
	end

	local saveRow = addRow(list, 28)
	local saveBtn = GUI.CreateButton(saveRow, GUI.T("settings_motd_save"), {
		onClick = function()
			GUI.SendAction("save_motdsettings", { settings = { info = draft.info, style = draft.style } })
		end,
	})
	saveBtn:SetPos(0, 2)
	saveBtn:SetSize(160, 22)
end

-- Adverts ----------------------------------------------------------------
BUILDERS.adverts = function(list, formW, stateSettings)
	local groups = (stateSettings and stateSettings.adverts) or {}
	local addRowBtn = addRow(list, 28)
	local addBtn = GUI.CreateButton(addRowBtn, GUI.T("settings_advert_add"), {
		onClick = function()
			GUI.SendAction("add_advert", { message = "New advert", rpt = 300, r = 151, g = 211, b = 255 })
		end,
	})
	addBtn:SetPos(0, 2)
	addBtn:SetSize(140, 22)
	addHint(list, formW, GUI.T("settings_advert_fields_hint"), 18)

	if #groups == 0 then
		addHint(list, formW, GUI.T("settings_list_empty"), 18)
	end

	for gi = 1, #groups do
		local group = groups[gi]
		local headRow = addRow(list, 20)
		local headText
		if group.is_string then
			headText = string.format(GUI.T("settings_advert_group"), tostring(group.key))
		else
			headText = GUI.T("settings_advert_no_group")
		end
		local headLbl = GUI.CreateLabel(headRow, headText, GUI.COLOR_ACCENT, "DermaDefaultBold")
		headLbl:SizeToContents()
		headLbl:SetPos(0, 2)

		local items = group.items or {}
		for ii = 1, #items do
			local item = items[ii]
			local block = addRow(list, 92)
			local itemLbl = GUI.CreateLabel(block, string.format(GUI.T("settings_advert_item"), item.index, item.len and GUI.T("settings_advert_type_csay") or GUI.T("settings_advert_type_tsay")), GUI.COLOR_TEXT_DIM, "DermaDefault")
			itemLbl:SizeToContents()
			itemLbl:SetPos(0, 0)

			local msgEnt = GUI.CreateTextEntry(block, GUI.T("settings_advert_message"))
			msgEnt:SetPos(0, 18)
			msgEnt:SetSize(formW, 20)
			msgEnt:SetText(tostring(item.message or ""))

			local repLbl = GUI.CreateLabel(block, GUI.T("settings_advert_repeat"), GUI.COLOR_TEXT, "DermaDefault")
			repLbl:SizeToContents()
			repLbl:SetPos(0, 44)
			local repEnt = GUI.CreateTextEntry(block, "")
			repEnt:SetPos(34, 41)
			repEnt:SetSize(40, 20)
			repEnt:SetText(tostring(item.rpt or 300))

			local lenLbl = GUI.CreateLabel(block, GUI.T("settings_advert_len"), GUI.COLOR_TEXT, "DermaDefault")
			lenLbl:SizeToContents()
			lenLbl:SetPos(82, 44)
			local lenEnt = GUI.CreateTextEntry(block, "")
			lenEnt:SetPos(116, 41)
			lenEnt:SetSize(36, 20)
			lenEnt:SetText(item.len and tostring(item.len) or "")

			local rgbLbl = GUI.CreateLabel(block, "RGB", GUI.COLOR_TEXT, "DermaDefault")
			rgbLbl:SizeToContents()
			rgbLbl:SetPos(160, 44)
			local rEnt = GUI.CreateTextEntry(block, "R")
			rEnt:SetPos(190, 41)
			rEnt:SetSize(30, 20)
			rEnt:SetText(tostring(item.r or 151))
			local gEnt = GUI.CreateTextEntry(block, "G")
			gEnt:SetPos(222, 41)
			gEnt:SetSize(30, 20)
			gEnt:SetText(tostring(item.g or 211))
			local bEnt = GUI.CreateTextEntry(block, "B")
			bEnt:SetPos(254, 41)
			bEnt:SetSize(30, 20)
			bEnt:SetText(tostring(item.b or 255))

			local function sendUpdate()
				local rpt = math.max(1, math.floor(tonumber(trim(repEnt:GetText())) or item.rpt or 300))
				local lenVal = tonumber(trim(lenEnt:GetText()))
				if lenVal and lenVal <= 0 then lenVal = nil end
				local r = math.Clamp(math.floor(tonumber(trim(rEnt:GetText())) or item.r or 151), 0, 255)
				local g = math.Clamp(math.floor(tonumber(trim(gEnt:GetText())) or item.g or 211), 0, 255)
				local b = math.Clamp(math.floor(tonumber(trim(bEnt:GetText())) or item.b or 255), 0, 255)
				GUI.SendAction("update_advert", {
					group = group.key,
					group_is_string = group.is_string,
					index = item.index,
					message = msgEnt:GetText() or "",
					rpt = rpt, len = lenVal,
					r = r, g = g, b = b,
				})
			end

			local saveBtn = GUI.CreateButton(block, GUI.T("settings_save"), {
				onClick = sendUpdate,
			})
			saveBtn:SetPos(0, 68)
			saveBtn:SetSize(70, 20)
			local delBtn = GUI.CreateButton(block, GUI.T("settings_remove"), {
				style = "flat",
				onClick = function()
					Derma_Query(GUI.T("settings_advert_delete_confirm"), GUI.T("settings_ulx_adverts"),
						GUI.T("yes"), function()
							GUI.SendAction("remove_advert", { group = group.key, group_is_string = group.is_string, index = item.index })
						end,
						GUI.T("no"), function() end)
				end,
			})
			delBtn:SetPos(76, 68)
			delBtn:SetSize(70, 20)
			local upBtn = GUI.CreateButton(block, "^", {
				style = "flat",
				onClick = function()
					GUI.SendAction("move_advert", { group = group.key, group_is_string = group.is_string, index = item.index, direction = -1 })
				end,
			})
			upBtn:SetPos(154, 68)
			upBtn:SetSize(26, 20)
			local downBtn = GUI.CreateButton(block, "v", {
				style = "flat",
				onClick = function()
					GUI.SendAction("move_advert", { group = group.key, group_is_string = group.is_string, index = item.index, direction = 1 })
				end,
			})
			downBtn:SetPos(184, 68)
			downBtn:SetSize(26, 20)
		end
	end
end

-------------------------------------------------------------------------------
-- Sandbox settings page
-------------------------------------------------------------------------------

BUILDERS.sandbox = function(list, formW, stateSettings)
	local sandboxState = (stateSettings and stateSettings.sandbox) or {}
	if not sandboxState.enabled then
		addHint(list, formW, GUI.T("settings_sandbox_disabled"), 18)
		return
	end

	local function sboxCheck(labelKey, clCvar)
		local row = addRow(list, 20)
		return createCheckbox(row, 0, 1, formW, GUI.T(labelKey), cvarBool(clCvar, false), {
			onChange = function(v) setServerCvar(clCvar, v and "1" or "0") end,
		})
	end

	sboxCheck("settings_sandbox_noclip", "rep_sbox_noclip")
	sboxCheck("settings_sandbox_godmode", "rep_sbox_godmode")
	sboxCheck("settings_sandbox_pvp", "rep_sbox_playershurtplayers")
	sboxCheck("settings_sandbox_weapons", "rep_sbox_weapons")
	sboxCheck("settings_sandbox_physgun", "rep_physgun_limited")
	addRow(list, 8)
	sboxCheck("settings_sandbox_persist", "rep_sbox_persist")
	sboxCheck("settings_sandbox_bonemanip_misc", "rep_sbox_bonemanip_misc")
	sboxCheck("settings_sandbox_bonemanip_npc", "rep_sbox_bonemanip_npc")
	sboxCheck("settings_sandbox_bonemanip_player", "rep_sbox_bonemanip_player")

	addHint(list, formW, GUI.T("settings_sandbox_note"), 36)
	addHeader(list, GUI.T("settings_sandbox_limits"))

	local limits = sandboxState.limits or {}
	if #limits == 0 then
		addHint(list, formW, GUI.T("settings_sandbox_empty"), 18)
		return
	end

	for gi = 1, #limits do
		local group = limits[gi]
		local cvars = group.cvars or {}
		if #cvars > 0 then
			addHeader(list, string.format(GUI.T("settings_sandbox_group_title"), tostring(group.title or ""), #cvars))
			for ci = 1, #cvars do
				local item = cvars[ci]
				if item and item.name then
					local repName = "rep_" .. tostring(item.name)
					local shortName = tostring(item.name):gsub("^sbox_max", "")
					local row = addRow(list, 36)
					createSlider(row, 0, 0, formW,
						string.format(GUI.T("settings_sandbox_limit_label"), shortName),
						0, tonumber(item.max) or 100, 0, cvarNumber(repName, 0),
						function(v) setServerCvar(repName, tostring(math.floor(v + 0.5))) end
					)
				end
			end
		end
	end
end

-------------------------------------------------------------------------------
-- Settings tab shell
-------------------------------------------------------------------------------

local CLIENT_CATS = {
	{ id = "client_general", titleKey = "settings_general" },
	{ id = "client_interface", titleKey = "settings_interface" },
}

local SERVER_CATS = {
	{ id = "sandbox", titleKey = "settings_sandbox", perm = "gmsettings" },
	{ id = "ucl", titleKey = "settings_ucl_data" },
	{ id = "general_ulx", titleKey = "settings_ulx_general" },
	{ id = "logs", titleKey = "settings_ulx_logs" },
	{ id = "echoes", titleKey = "settings_ulx_echoes" },
	{ id = "adminvotemaps", titleKey = "settings_ulx_admin_votemaps" },
	{ id = "votemapsettings", titleKey = "settings_ulx_votemap_settings" },
	{ id = "votemaplist", titleKey = "settings_ulx_votemap_list" },
	{ id = "rslots", titleKey = "settings_ulx_reserved_slots" },
	{ id = "votekick", titleKey = "settings_ulx_votekick" },
	{ id = "gimps", titleKey = "settings_ulx_gimps" },
	{ id = "banreasons", titleKey = "settings_ulx_banreasons", perm = "managebans" },
	{ id = "banmessage", titleKey = "settings_ulx_banmessage" },
	{ id = "motd", titleKey = "settings_ulx_motd", perm = "showmotd" },
	{ id = "adverts", titleKey = "settings_ulx_adverts" },
}

local settingTabs = {
	{ id = "client", key = "settings_client", icon = "icon16/layout_content.png" },
	{ id = "server", key = "settings_server", icon = "icon16/database.png" },
}

function GUI.BuildSettingsTab(parent)
	local scale = GUI.GetScale()
	local pageW = parent:GetWide() / scale
	local pageH = parent:GetTall() / scale
	if not pageW or pageW <= 0 then pageW = 600 end
	if not pageH or pageH <= 0 then pageH = 368 end
	local bodyH = pageH - 26
	local selectedTab = GUI.SelectedSettingTab or "client"
	GUI._SettingsHasRenderedState = false

	GUI.PageRefresh = function(kind, noticeKey)
		if kind ~= "data" then return end
		if noticeKey ~= "" or not GUI._SettingsHasRenderedState then
			GUI.SelectTab("settings")
		end
	end

	-------------------------------------------------------------------------------
	-- Inner property tab strip
	-------------------------------------------------------------------------------
	local tabBar = GUI.CreateVGUI("DPanel", parent)
	if tabBar.SetMouseInputEnabled then tabBar:SetMouseInputEnabled(true) end
	tabBar:SetPos(0, 0)
	tabBar:SetSize(pageW, 26)
	tabBar.Paint = function(self, w, h)
		draw.RoundedBox(0, 0, 0, w, h, GUI.COLOR_PANEL)
	end

	for i = 1, #settingTabs do
		local def = settingTabs[i]
		local btn = GUI.CreateTabButton(tabBar, GUI.T(def.key), def.icon, {
			active = (def.id == selectedTab),
			onClick = function()
				GUI.SelectedSettingTab = def.id
				GUI.SelectedSettingCat = nil
				GUI.SelectTab("settings")
			end,
		})
		btn:SetPos(5 + (i - 1) * 104, 2)
		btn:SetSize(98, 22)
	end

	local body = GUI.CreateVGUI("DPanel", parent)
	if body.SetMouseInputEnabled then body:SetMouseInputEnabled(true) end
	body:SetPos(0, 26)
	body:SetSize(pageW, bodyH)
	body.Paint = function() end

	-------------------------------------------------------------------------------
	-- Left category list + right content panel
	-------------------------------------------------------------------------------
	local rawCats = (selectedTab == "client") and CLIENT_CATS or SERVER_CATS
	local visibleCats = {}
	for i = 1, #rawCats do
		local def = rawCats[i]
		local perm = def.perm
		if selectedTab == "server" and not perm and def.id ~= "sandbox" then perm = "svsettings" end
		local show = (not perm or GUI.HasPerm(perm))
		if def.id == "sandbox" then
			local sb = GUI.State and GUI.State.settings and GUI.State.settings.sandbox
			if not (sb and sb.enabled) then show = false end
		end
		if show then
			visibleCats[#visibleCats + 1] = def
		end
	end

	local listPanel = GUI.CreatePanel(body, GUI.COLOR_BG)
	listPanel:SetPos(5, 5)
	listPanel:SetSize(150, bodyH - 10)

	local listHeader = GUI.CreateFlatPanel(listPanel, GUI.COLOR_HEADER)
	listHeader.border = true
	listHeader:SetPos(0, 0)
	listHeader:SetSize(150, 20)
	local headerLbl = GUI.CreateLabel(listHeader, GUI.T(selectedTab == "client" and "settings_clientside" or "settings_serverside"), GUI.COLOR_TEXT, "DermaDefaultBold")
	headerLbl:SizeToContents()
	headerLbl:SetPos(5, 3)

	local catId = GUI.SelectedSettingCat
	local catDef
	for i = 1, #visibleCats do
		if visibleCats[i].id == catId then catDef = visibleCats[i] break end
	end
	if not catDef then
		catDef = visibleCats[1]
		catId = catDef and catDef.id or nil
		GUI.SelectedSettingCat = catId
	end

	for i = 1, #visibleCats do
		local def = visibleCats[i]
		local row = GUI.CreateButton(listPanel, GUI.T(def.titleKey), {
			style = "row",
			alignLeft = true,
			font = "DermaDefault",
			active = (def.id == catId),
			onClick = function()
				GUI.SelectedSettingCat = def.id
				GUI.SelectTab("settings")
			end,
		})
		row:SetPos(1, 21 + (i - 1) * 18)
		row:SetSize(148, 18)
	end

	local right = GUI.CreatePanel(body, GUI.COLOR_PANEL)
	right:SetPos(160, 5)
	right:SetSize(pageW - 165, bodyH - 10)

	if not catDef then
		local denied = GUI.CreateLabel(right, GUI.T("settings_no_perm"), GUI.COLOR_ERR, "DermaDefault")
		if denied.SetWrap then denied:SetWrap(true) end
		denied:SetPos(12, 36)
		denied:SetSize(pageW - 165 - 24, 60)
		return
	end

	local titleLbl = GUI.CreateLabel(right, GUI.T(catDef.titleKey), GUI.COLOR_ACCENT, "DermaDefaultBold")
	titleLbl:SizeToContents()
	titleLbl:SetPos(12, 8)

	if not GUI.HasState then
		local loading = GUI.CreateLabel(right, GUI.T("loading"), GUI.COLOR_TEXT_DIM, "DermaDefault")
		loading:SizeToContents()
		loading:SetPos(12, 36)
		return
	end

	if selectedTab == "server" and not (GUI.HasPerm("svsettings") or GUI.HasPerm("gmsettings")) then
		local denied = GUI.CreateLabel(right, GUI.T("settings_no_perm"), GUI.COLOR_ERR, "DermaDefault")
		if denied.SetWrap then denied:SetWrap(true) end
		denied:SetPos(12, 36)
		denied:SetSize(pageW - 165 - 24, 60)
		return
	end

	local builder = BUILDERS[catId]
	if not builder then return end

	local scroll = vgui.Create("DScrollPanel", right)
	scroll:Dock(FILL)
	local sm = math.floor(GUI.S(8))
	scroll:DockMargin(sm, math.floor(GUI.S(30)), sm, sm)
	local list = vgui.Create("DListLayout")
	scroll:AddItem(list)
	list.PerformLayout = function(self)
		self:SizeToChildren(false, true)
		self:SetWide(scroll:GetWide() - (scroll.VBar and scroll.VBar.Enabled and GUI.S(16) or 0))
	end

	local formW = math.max(120, pageW - 165 - 40)
	-- Client-side settings do not need the server settings state
	local stateSettings = GUI.State and GUI.State.settings
	builder(list, formW, stateSettings)
	GUI._SettingsHasRenderedState = true
end
