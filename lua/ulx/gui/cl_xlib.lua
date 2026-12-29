--[[
	ULX4 - lightweight legacy xlib compatibility layer (client-side)

	Clean-room reimplementation of the classic single-line Derma widget helpers
	(makepanel / makebutton / makelabel / ...). Kept small and dependency free:
	everything is built directly on standard Garry's Mod VGUI panels.
]]

if not CLIENT then return end
if xlib then return end

xlib = {}
xlib.animTypes = xlib.animTypes or {}

local function applyBounds(pnl, t)
	if not pnl then return pnl end
	if t.x or t.y then pnl:SetPos(t.x or 0, t.y or 0) end
	if t.w or t.h then pnl:SetSize(t.w or pnl:GetWide(), t.h or pnl:GetTall()) end
	if t.zpos ~= nil and pnl.SetZPos then pnl:SetZPos(t.zpos) end
	return pnl
end

local function applyTooltip(pnl, t)
	if not pnl or not t.tooltip then return end
	local text = tostring(t.tooltip)
	local width = tonumber(t.tooltipwidth) or 250
	if width ~= 0 then text = xlib.wordWrap(text, width, "DermaDefault") end
	if pnl.SetTooltip then pnl:SetTooltip(text) end
end

local function withDisabled(pnl, disabled)
	if not disabled then return end
	if pnl.SetDisabled then
		pnl:SetDisabled(true)
	elseif pnl.SetMouseInputEnabled then
		pnl:SetMouseInputEnabled(false)
		if pnl.SetAlpha then pnl:SetAlpha(140) end
	end
end

function xlib.wordWrap(text, width, font)
	text = tostring(text or "")
	width = tonumber(width)
	if not width or width <= 0 or not surface or not surface.GetTextSize then
		return text
	end
	surface.SetFont(font or "DermaDefault")
	local lines = {}
	for paragraph in (text .. "\n"):gmatch("(.-)\n") do
		local current = ""
		for word in paragraph:gmatch("%S+") do
			local try = current == "" and word or (current .. " " .. word)
			local w = surface.GetTextSize(try)
			if current ~= "" and w > width then
				lines[#lines + 1] = current
				current = word
			else
				current = try
			end
		end
		lines[#lines + 1] = current
	end
	return table.concat(lines, "\n")
end

function xlib.checkRepCvarCreated(cvar)
	if not cvar or cvar == "" then return end
	if GetConVar(cvar) then return end
	if CreateClientConVar then
		CreateClientConVar(string.lower(cvar), "0", false, false)
	end
end

local function bindReplicatedCvar(pnl, cvarName, onUpdate)
	if not cvarName or cvarName == "" then return end
	xlib.checkRepCvarCreated(cvarName)
	local hookName = "ULX4_XLIB_" .. cvarName
	hook.Add("ULibReplicatedCvarChanged", hookName, function(_, clientCvar, _, _, newValue)
		if string.lower(tostring(clientCvar or "")) == string.lower(cvarName) then
			if IsValid(pnl) and onUpdate then onUpdate(newValue) end
		end
	end)
	pnl._XlibRepCvar = cvarName
end

function xlib.makepanel(t)
	t = t or {}
	local pnl = vgui.Create("DPanel", t.parent)
	applyBounds(pnl, t)
	if t.color and pnl.SetBackgroundColor then pnl:SetBackgroundColor(t.color) end
	if t.visible ~= nil and pnl.SetVisible then pnl:SetVisible(t.visible) end
	return pnl
end

function xlib.makeXpanel(t)
	t = t or {}
	local pnl = vgui.Create("EditablePanel", t.parent)
	applyBounds(pnl, t)
	if t.visible ~= nil and pnl.SetVisible then pnl:SetVisible(t.visible) end
	return pnl
end

function xlib.makelabel(t)
	t = t or {}
	local pnl = vgui.Create("DLabel", t.parent)
	applyBounds(pnl, t)
	pnl:SetText(t.label or t.text or "")
	if t.font then pnl:SetFont(t.font) end
	if t.textcolor then pnl:SetTextColor(t.textcolor) end
	if t.w and t.wordwrap then
		pnl:SetText(xlib.wordWrap(pnl:GetText(), t.w, t.font or "DermaDefault"))
	end
	if pnl.SizeToContents then pnl:SizeToContents() end
	if t.w then pnl:SetWide(t.w) end
	if t.h then pnl:SetTall(t.h) end
	applyTooltip(pnl, t)
	return pnl
end

function xlib.makebutton(t)
	t = t or {}
	local pnl = vgui.Create("DButton", t.parent)
	applyBounds(pnl, t)
	pnl:SetText(t.label or "")
	if t.icon and pnl.SetIcon then pnl:SetIcon(t.icon) end
	if t.font and pnl.SetFont then pnl:SetFont(t.font) end
	if t.tooltip then pnl:SetMouseInputEnabled(true) end
	applyTooltip(pnl, t)
	pnl.SetDisabled = pnl.SetDisabled or function(self, state)
		self._XlibDisabled = state
		self:SetMouseInputEnabled(not state)
		if self.SetAlpha then self:SetAlpha(state and 140 or 255) end
	end
	withDisabled(pnl, t.disabled)
	return pnl
end

function xlib.makeframe(t)
	t = t or {}
	local pnl = vgui.Create("DFrame", t.parent)
	pnl:SetSize(t.w or 400, t.h or 300)
	pnl:SetPos(t.x or math.floor((ScrW() - pnl:GetWide()) / 2), t.y or math.floor((ScrH() - pnl:GetTall()) / 2))
	pnl:SetTitle(t.label or "")
	if t.draggable ~= nil then pnl:SetDraggable(t.draggable) end
	if t.showclose ~= nil then pnl:ShowCloseButton(t.showclose) end
	if t.skin and pnl.SetSkin then pnl:SetSkin(t.skin) end
	if t.visible ~= nil then pnl:SetVisible(t.visible) end
	if t.nopopup ~= true then pnl:MakePopup() end
	return pnl
end

function xlib.maketextbox(t)
	t = t or {}
	local pnl = vgui.Create("DTextEntry", t.parent)
	if t.x or t.y then pnl:SetPos(t.x or 0, t.y or 0) end
	pnl:SetSize(t.w or 100, t.h or 20)
	if t.text then pnl:SetText(t.text) end
	if t.placeholder and pnl.SetPlaceholderText then pnl:SetPlaceholderText(t.placeholder) end
	if t.multiline then pnl:SetMultiline(true) end
	if t.convar then pnl:SetConVar(t.convar) end
	if t.selectall then pnl._XlibSelectAll = true end
	applyTooltip(pnl, t)
	withDisabled(pnl, t.disabled)
	return pnl
end

function xlib.makecheckbox(t)
	t = t or {}
	local pnl = vgui.Create("DCheckBoxLabel", t.parent)
	applyBounds(pnl, t)
	pnl:SetText(t.label or "")
	if t.value then pnl:SetValue(t.value) end
	if t.convar then pnl:SetConVar(t.convar) end
	if t.textcolor then pnl:SetTextColor(t.textcolor) end
	if pnl.SizeToContents then pnl:SizeToContents() end
	applyTooltip(pnl, t)
	pnl.SetDisabled = pnl.SetDisabled or function(self, state)
		self._XlibDisabled = state
		self:SetMouseInputEnabled(not state)
		if self.SetAlpha then self:SetAlpha(state and 140 or 255) end
	end
	pnl.GetValue = pnl.GetValue or function(self)
		return self:GetChecked() and 1 or 0
	end
	if t.repconvar then
		xlib.checkRepCvarCreated(t.repconvar)
		local cv = GetConVar(t.repconvar)
		if cv then pnl:SetValue(cv:GetBool()) end
		bindReplicatedCvar(pnl, t.repconvar, function(newValue)
			local b = newValue == "1" or newValue == "true" or newValue == true
			pnl:SetValue(b)
		end)
		pnl.OnChange = function(self, value)
			RunConsoleCommand(t.repconvar, value and "1" or "0")
		end
	end
	withDisabled(pnl, t.disabled)
	return pnl
end

function xlib.makelistlayout(t)
	t = t or {}
	local list = vgui.Create("DListLayout")
	list.scroll = vgui.Create("DScrollPanel", t.parent)
	list.scroll:SetPos(t.x or 0, t.y or 0)
	list.scroll:SetSize(t.w or 100, t.h or 100)
	list.scroll:AddItem(list)
	list:SetSize(t.w or 100, t.h or 100)
	list.PerformLayout = function(self)
		self:SizeToChildren(false, true)
		local bar = self.scroll.VBar
		local reserve = (bar and bar.Enabled) and 16 or 0
		self:SetWide(math.max(1, self.scroll:GetWide() - reserve))
	end
	return list
end

function xlib.makelistview(t)
	t = t or {}
	local pnl = vgui.Create("DListView", t.parent)
	applyBounds(pnl, t)
	if t.multiselect ~= nil and pnl.SetMultiSelect then pnl:SetMultiSelect(t.multiselect) end
	if t.headerheight and pnl.SetHeaderHeight then pnl:SetHeaderHeight(t.headerheight) end
	return pnl
end

function xlib.makecat(t)
	t = t or {}
	local pnl = vgui.Create("DCollapsibleCategory", t.parent)
	applyBounds(pnl, t)
	pnl:SetLabel(t.label or "")
	if t.contents and pnl.AddItem then pnl:AddItem(t.contents) end
	if t.expanded ~= nil and pnl.SetActive then pnl:SetExpanded(t.expanded) end
	return pnl
end

function xlib.makecombobox(t)
	t = t or {}
	local pnl = vgui.Create("DComboBox", t.parent)
	applyBounds(pnl, t)
	if t.text then pnl:SetText(t.text) end
	if t.choices then
		for i = 1, #t.choices do
			local choice = t.choices[i]
			if choice ~= "--*" then pnl:AddChoice(choice) end
		end
	end
	applyTooltip(pnl, t)
	pnl.SetDisabled = pnl.SetDisabled or function(self, state)
		self._XlibDisabled = state
		self:SetMouseInputEnabled(not state)
		if self.SetAlpha then self:SetAlpha(state and 140 or 255) end
	end
	pnl.GetValue = pnl.GetValue or function(self)
		if self.GetSelected then return self:GetSelected() end
		return self:GetValue()
	end
	if t.repconvar then
		xlib.checkRepCvarCreated(t.repconvar)
		local cv = GetConVar(t.repconvar)
		if cv then pnl:SetText(cv:GetString()) end
		bindReplicatedCvar(pnl, t.repconvar, function(newValue)
			if t.convarblanklabel and newValue == "" then return end
			pnl:SetText(tostring(newValue))
		end)
		pnl.OnSelect = function(self, _, value)
			if t.convarblanklabel and value == "<not specified>" then value = "" end
			RunConsoleCommand(t.repconvar, tostring(value))
		end
	end
	withDisabled(pnl, t.disabled)
	return pnl
end

function xlib.makenumberwang(t)
	t = t or {}
	local pnl = vgui.Create("DTextEntry", t.parent)
	applyBounds(pnl, t)
	if t.text then pnl:SetText(t.text) end
	if t.value ~= nil then pnl:SetText(tostring(t.value)) end
	pnl.GetValue = function(self)
		return tonumber(self:GetText()) or tonumber(t.value) or 0
	end
	return pnl
end

function xlib.maketree(t)
	t = t or {}
	local pnl = vgui.Create("DTree", t.parent)
	applyBounds(pnl, t)
	return pnl
end

function xlib.makecolorpicker(t)
	t = t or {}
	local pnl = vgui.Create("DColorMixer", t.parent)
	applyBounds(pnl, t)
	if t.color and pnl.SetColor then pnl:SetColor(t.color) end
	if t.alpha ~= nil and pnl.SetAlphaBar then pnl:SetAlphaBar(t.alpha) end
	if t.visible ~= nil and pnl.SetVisible then pnl:SetVisible(t.visible) end
	return pnl
end

function xlib.makeprogressbar(t)
	t = t or {}
	local pnl = vgui.Create("DProgressBar", t.parent)
	applyBounds(pnl, t)
	if t.fraction and pnl.SetFraction then pnl:SetFraction(t.fraction) end
	if t.visible ~= nil and pnl.SetVisible then pnl:SetVisible(t.visible) end
	return pnl
end

function xlib.makeslider(t)
	t = t or {}
	local pnl = vgui.Create("DNumSlider", t.parent)
	applyBounds(pnl, t)
	if t.label then pnl:SetText(t.label) end
	pnl:SetMinMax(tonumber(t.min) or 0, tonumber(t.max) or 100)
	if t.decimal then pnl:SetDecimals(t.decimal) end
	if t.value ~= nil then pnl:SetValue(t.value) end
	if t.convar then pnl:SetConVar(t.convar) end
	applyTooltip(pnl, t)
	pnl.SetDisabled = pnl.SetDisabled or function(self, state)
		self._XlibDisabled = state
		self:SetMouseInputEnabled(not state)
		if self.SetAlpha then self:SetAlpha(state and 140 or 255) end
	end
	pnl.GetValue = function(self)
		return tonumber(self:GetValue()) or 0
	end
	if t.repconvar then
		xlib.checkRepCvarCreated(t.repconvar)
		local cv = GetConVar(t.repconvar)
		if cv then pnl:SetValue(cv:GetFloat()) end
		bindReplicatedCvar(pnl, t.repconvar, function(newValue)
			local n = tonumber(newValue)
			if n ~= nil then pnl:SetValue(n) end
		end)
		pnl.OnValueChanged = function(_, value)
			RunConsoleCommand(t.repconvar, tostring(value))
		end
	end
	withDisabled(pnl, t.disabled)
	return pnl
end

function xlib.makepropertysheet(t)
	t = t or {}
	local sheet = vgui.Create("DPropertySheet", t.parent)
	applyBounds(sheet, t)
	function sheet:Clear()
		if self.Items then
			for i = #self.Items, 1, -1 do
				local item = self.Items[i]
				if item.Tab then item.Tab:Remove() end
				if item.Panel and t.offloadparent then item.Panel:SetParent(t.offloadparent) end
				self.Items[i] = nil
			end
		end
		if self.SetActiveTab then self:SetActiveTab(nil) end
	end
	return sheet
end

-- Legacy animation helpers ----------------------------------------------------

local animClock = 0
local animQueue = {}
local animHooked = false

local function animNow()
	if RealTime then return RealTime() end
	if CurTime then return CurTime() end
	return os.clock()
end

function xlib.registerAnimType(name, runFunc, startFunc, endFunc)
	xlib.animTypes[name] = { run = runFunc, start = startFunc, stop = endFunc }
end

function xlib.anim(runFunc, startFunc, endFunc)
	return {
		run = runFunc,
		start = startFunc,
		stop = endFunc,
		Start = function(self, length, data)
			startFunc(data)
			self._start = animNow()
			self._length = tonumber(length) or 0
			self._data = data
			xlib._activeAnim = self
		end,
		Stop = function(self)
			if endFunc then endFunc(self._data) end
		end,
	}
end

function xlib.addToAnimQueue(item, ...)
	if type(item) == "string" then
		local info = xlib.animTypes[item]
		if not info then return end
		animQueue[#animQueue + 1] = { kind = item, info = info, data = ({ ... })[1] }
	elseif type(item) == "function" then
		animQueue[#animQueue + 1] = { kind = "func", fn = item }
	end
	if not animHooked and hook and hook.Add then
		animHooked = true
		hook.Add("Think", "ULX4_XLIB_Anim", function()
			local entry = table.remove(animQueue, 1)
			if not entry then
				hook.Remove("Think", "ULX4_XLIB_Anim")
				animHooked = false
				return
			end
			if entry.kind == "func" then
				pcall(entry.fn)
			elseif entry.info then
				if entry.info.start then pcall(entry.info.start, entry.data) end
				if entry.info.run then pcall(entry.info.run, 1, entry.data) end
				if entry.info.stop then pcall(entry.info.stop, entry.data) end
			end
		end, HOOK_MONITOR_HIGH or -2)
	end
end

function xlib.registerAnimTypeCompat(name, runFunc, startFunc, endFunc)
	return xlib.registerAnimType(name, runFunc, startFunc, endFunc)
end

function xlib.isSquare(x)
	if type(x) ~= "table" then return false end
	local mt = getmetatable(x)
	return mt == nil
end
