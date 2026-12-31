--[[
	ULX 4 GUI (client-side core) - XGUI-style layout

	Independent VGUI rewrite shaped after classic ULX3 XGUI:
	- 600x420 centered draggable window (no standard title bar)
	- top property tabs with icons (Groups / Settings) + globe language + close
	- bottom infobar with version info and clock
	- dark background, pink-purple buttons/accents, white text
	- opens via chat "!menu" (server PlayerSay -> net "open")

	Groups module layout follows XGUI's Groups/Players module:
		top-left group combo ("Select a group..." / "Manage Groups...")
		G1 Users in group panel + Manage Permissions >> toggle
		G2 Manage Groups panel (group list + Name/Inherits from/Can Target)
		G4 Has access to: categories with checkbox access list
]]

local GUI = ulx.GUI

GUI.Frame = nil
GUI.Content = nil
GUI.Infobar = nil
GUI.TabButtons = {}
GUI.ActiveTab = GUI.ActiveTab or "cmds"
GUI.StatusText = ""
GUI.StatusColor = GUI.COLOR_TEXT_DIM
GUI.HasState = false
GUI.State = GUI.State or { groups = {}, access = {}, players = {}, perms = {}, stats = {} }

GUI.SelectedGroup = GUI.SelectedGroup
GUI.GroupsMode = GUI.GroupsMode or "none" -- "none" | "users" | "manage"
GUI.PermOpen = GUI.PermOpen or false
GUI.ExpandedCats = GUI.ExpandedCats or {}
GUI.SelectedUserID = GUI.SelectedUserID
GUI.ManageSelected = GUI.ManageSelected
GUI.SelectedSettingTab = GUI.SelectedSettingTab or "client"
GUI.SelectedSettingCat = GUI.SelectedSettingCat or "general"

GUI.Accounts = GUI.Accounts -- nil = not loaded, table = loaded list {id,name,group}
GUI.AccountsLoading = GUI.AccountsLoading or false

-- Commands / Maps / Bans module data
GUI.Commands = GUI.Commands
GUI.CommandsLoading = GUI.CommandsLoading or false
GUI.ExpandedCmdCats = GUI.ExpandedCmdCats or {}
GUI.SelectedCommand = GUI.SelectedCommand
GUI.CmdSelectedPlayers = GUI.CmdSelectedPlayers or {}
GUI.CmdArgValues = GUI.CmdArgValues or {}
GUI.MapsData = GUI.MapsData
GUI.MapsLoading = GUI.MapsLoading or false
GUI.SelectedMap = GUI.SelectedMap
GUI.SelectedGamemode = GUI.SelectedGamemode or ""
GUI.SelectedNextlevel = GUI.SelectedNextlevel
GUI.BansData = GUI.BansData
GUI.BansLoading = GUI.BansLoading or false
GUI.BansSearch = GUI.BansSearch or ""
GUI.BansSort = GUI.BansSort or 1
GUI.BansSortAsc = GUI.BansSortAsc or false
GUI.BansPermaFilter = GUI.BansPermaFilter or 0
GUI.BansPage = GUI.BansPage or 1
GUI.MutesData = GUI.MutesData
GUI.MutesLoading = GUI.MutesLoading or false

-- Window size (resizable, persisted in cookies)
GUI.MIN_WIDTH = 580
GUI.MIN_HEIGHT = 420
GUI.Width = 600
GUI.Height = 420

-------------------------------------------------------------------------------
-- UI scale (client cookie ulx4_gui_scale)
-------------------------------------------------------------------------------

GUI.Scale = nil
GUI._ScaledFonts = GUI._ScaledFonts or {}

function GUI.GetScale()
	if GUI.Scale ~= nil then return GUI.Scale end
	local scale = 1
	if cookie and cookie.GetString then
		local raw = tonumber(cookie.GetString("ulx4_gui_scale", "1"))
		if raw and raw > 0 then scale = raw end
	end
	GUI.Scale = math.Clamp(scale, 0.75, 1.75)
	return GUI.Scale
end

function GUI.GetAnimTime()
	if cookie and cookie.GetString then
		local v = tonumber(cookie.GetString("ulx4_gui_animtime", "0.22"))
		if v and v >= 0 then return v end
	end
	return 0.22
end

function GUI.S(v)
	return (tonumber(v) or 0) * GUI.GetScale()
end

function GUI.FontName(base)
	base = base or "DermaDefault"
	local scale = GUI.GetScale()
	if math.abs(scale - 1) < 0.001 then return base end
	local size, weight
	if base == "DermaDefault" then
		size, weight = 13, 500
	elseif base == "DermaDefaultBold" then
		size, weight = 13, 800
	elseif base == "DermaLarge" then
		size, weight = 32, 600
	else
		return base
	end
	local pct = math.floor(scale * 100 + 0.5)
	local name = string.format("ULX4_%s_%d", base, pct)
	if not GUI._ScaledFonts[name] and surface and surface.CreateFont then
		GUI._ScaledFonts[name] = true
		surface.CreateFont(name, {
			font = "Tahoma",
			size = math.max(4, math.floor(size * scale + 0.5)),
			weight = weight,
			extended = true,
			antialias = true,
		})
	end
	return name
end

function GUI.WrapPanel(pnl)
	if not IsValid(pnl) or pnl._ulxScaled then return pnl end
	pnl._ulxScaled = true
	pnl._rawSetPos = pnl.SetPos
	pnl._rawSetSize = pnl.SetSize
	pnl._rawSetWide = pnl.SetWide
	pnl._rawSetTall = pnl.SetTall
	pnl.SetPos = function(self, x, y) return self._rawSetPos(self, GUI.S(x), GUI.S(y)) end
	pnl.SetSize = function(self, w, h) return self._rawSetSize(self, GUI.S(w), GUI.S(h)) end
	pnl.SetWide = function(self, w) return self._rawSetWide(self, GUI.S(w)) end
	pnl.SetTall = function(self, h) return self._rawSetTall(self, GUI.S(h)) end
	return pnl
end

function GUI.CreateVGUI(class, parent)
	return GUI.WrapPanel(vgui.Create(class, parent))
end

local function rawSetPos(pnl, x, y)
	if not IsValid(pnl) then return end
	if pnl._rawSetPos then return pnl._rawSetPos(pnl, x, y) end
	return pnl:SetPos(x, y)
end

local function rawSetSize(pnl, w, h)
	if not IsValid(pnl) then return end
	if pnl._rawSetSize then return pnl._rawSetSize(pnl, w, h) end
	return pnl:SetSize(w, h)
end

local function rawSetWide(pnl, w)
	if not IsValid(pnl) then return end
	if pnl._rawSetWide then return pnl._rawSetWide(pnl, w) end
	return pnl:SetWide(w)
end

local function rawSetTall(pnl, h)
	if not IsValid(pnl) then return end
	if pnl._rawSetTall then return pnl._rawSetTall(pnl, h) end
	return pnl:SetTall(h)
end

function GUI.CreateComboBox(parent, opts)
	opts = opts or {}
	local combo = GUI.CreateVGUI("DComboBox", parent)
	combo._ulxNoDrag = true
	if combo.SetMouseInputEnabled then combo:SetMouseInputEnabled(true) end
	if combo.SetFont then
		pcall(function() combo:SetFont(GUI.FontName("DermaDefault")) end)
	end
	-- Callers (e.g. Commands tab argument fields) read values with GetValue()
	combo.GetValue = function(self)
		if self.TextEntry and IsValid(self.TextEntry) then return self.TextEntry:GetValue() end
		if self.GetSelected then
			local selected = self:GetSelected()
			if selected ~= nil and selected ~= "" then return selected end
		end
		return self:GetText() or ""
	end
	if opts.editable then
		-- Editable combobox (classic XGUI xlib.makecombobox enableinput behaviour):
		-- an embedded DTextEntry accepts free typing while the arrow button on the
		-- right opens the choice menu.
		local entry = GUI.CreateTextEntry(combo, opts.placeholder or "")
		combo.TextEntry = entry
		combo.GetText = function(self)
			if IsValid(self.TextEntry) then return self.TextEntry:GetText() end
			return ""
		end
		combo.SetText = function(self, value)
			if IsValid(self.TextEntry) then self.TextEntry:SetText(tostring(value or "")) end
		end
		combo.ChooseOption = function(self, value, index)
			if self.CloseMenu then self:CloseMenu() end
			if IsValid(self.TextEntry) then self.TextEntry:SetText(tostring(value or "")) end
			self.selected = index
			if self.OnSelect then self:OnSelect(index, value, self.Data and self.Data[index]) end
		end
		entry.OnGetFocus = function(self)
			if hook and hook.Run then hook.Run("OnTextEntryGetFocus", self) end
			if IsValid(combo.Menu) and combo.CloseMenu then combo:CloseMenu() end
		end
		combo.PerformLayout = function(self, w, h)
			local drop = self.DropButton
			local dropSize = math.max(8, math.floor(GUI.S(13)))
			local margin = math.max(2, math.floor(GUI.S(4)))
			if IsValid(drop) then
				rawSetSize(drop, dropSize, dropSize)
				rawSetPos(drop, math.max(0, w - dropSize - margin), math.floor((h - dropSize) / 2))
			end
			if IsValid(self.TextEntry) then
				rawSetPos(self.TextEntry, 0, 0)
				rawSetSize(self.TextEntry, math.max(1, w - dropSize - margin * 2), h)
			end
		end
	end
	return combo
end

function GUI.SetScale(newScale)
	newScale = tonumber(newScale) or 1
	newScale = math.Clamp(newScale, 0.75, 1.75)
	newScale = math.floor(newScale * 20 + 0.5) / 20
	local old = GUI.GetScale()
	if math.abs(newScale - old) < 0.001 then return end

	-- UI scale only affects content (fonts/controls); window size stays independent
	if cookie and cookie.Set then
		cookie.Set("ulx4_gui_scale", tostring(newScale))
	end
	GUI.Scale = newScale
	if timer and timer.Simple then
		timer.Simple(0, function()
			if GUI and GUI.Rebuild then GUI.Rebuild() end
		end)
	elseif GUI.Rebuild then
		GUI.Rebuild()
	end
end

function GUI.ResetLayout()
	if cookie then
		local keys = {
			"ulx4_gui_scale", "ulx4_gui_w", "ulx4_gui_h", "ulx4_gui_x", "ulx4_gui_y",
			"ulx4_gui_split_sidebar", "ulx4_gui_split_players",
		}
		for i = 1, #keys do
			if cookie.Delete then
				cookie.Delete(keys[i])
			elseif cookie.Set then
				cookie.Set(keys[i], "")
			end
		end
	end
	GUI.Scale = 1
	GUI.Width = 600
	GUI.Height = 420
	GUI._MotdDraft = nil
	GUI._MotdDraftSig = nil
	if IsValid(GUI.Frame) and GUI.Rebuild then
		GUI.Rebuild()
	end
end

local tabDefs = {
	{ id = "cmds", key = "tab_cmds", icon = "icon16/user_gray.png", builder = "BuildCmdsTab" },
	{ id = "groups", key = "tab_groups", icon = "icon16/group_gear.png", builder = "BuildGroupsTab" },
	{ id = "maps", key = "tab_maps", icon = "icon16/map.png", builder = "BuildMapsTab" },
	{ id = "settings", key = "tab_settings", icon = "icon16/wrench.png", builder = "BuildSettingsTab" },
	{ id = "bans", key = "tab_bans", icon = "icon16/exclamation.png", builder = "BuildBansTab" },
	{ id = "mutes", key = "tab_mutes", icon = "icon16/sound_mute.png", builder = "BuildMutesTab" },
}

-------------------------------------------------------------------------------
-- Widget helpers
-------------------------------------------------------------------------------

function GUI.HasPerm(perm)
	return GUI.State ~= nil and GUI.State.perms ~= nil and GUI.State.perms[perm] == true
end

function GUI.ClearPanel(pnl)
	if not IsValid(pnl) then return end
	local children = pnl:GetChildren()
	for i = 1, #children do
		local child = children[i]
		if IsValid(child) then
			child:Remove()
		end
	end
end

function GUI.CreateButton(parent, text, opts)
	opts = opts or {}
	local btn = GUI.CreateVGUI("DButton", parent)
	btn._ulxNoDrag = true
	if btn.SetMouseInputEnabled then btn:SetMouseInputEnabled(true) end
	btn:SetText("")
	btn.LabelText = text
	btn.StyleOpts = opts

	if opts.onClick then
		btn.DoClick = function(self)
			if opts.disabled or (self.StyleOpts and self.StyleOpts.disabled) then return end
			opts.onClick(self)
		end
	end

	btn.Paint = function(self, w, h)
		local disabled = opts.disabled or (self.StyleOpts and self.StyleOpts.disabled)
		local hover = self:IsHovered() and not disabled
		local style = opts.style
		local primary = (style == nil or style == "" or style == "primary")
		local bg

		if style == "flat" then
			bg = hover and GUI.COLOR_ACCENT_DIM or GUI.COLOR_PANEL_ALT
		elseif style == "ghost" then
			bg = hover and GUI.COLOR_PANEL_ALT or GUI.COLOR_PANEL
		elseif style == "row" then
			bg = hover and GUI.COLOR_ACCENT_DIM or GUI.COLOR_PANEL_ALT
		else
			bg = hover and GUI.COLOR_ACCENT_HOVER or GUI.COLOR_ACCENT
		end

		if disabled then
			bg = GUI.COLOR_PANEL
		elseif opts.active then
			bg = hover and GUI.COLOR_ACCENT_HOVER or GUI.COLOR_ACCENT
		end

		draw.RoundedBox(3, 0, 0, w, h, bg)
		surface.SetDrawColor(GUI.COLOR_BORDER)
		surface.DrawOutlinedRect(0, 0, w, h, 1)

		local textColor
		if disabled then
			textColor = GUI.COLOR_TEXT_DIM
		elseif opts.active then
			textColor = GUI.COLOR_WHITE
		elseif primary then
			textColor = GUI.COLOR_WHITE
		else
			textColor = opts.textColor or GUI.COLOR_TEXT
		end
		local label = self.LabelText or ""
		local font = GUI.FontName(opts.font or "DermaDefault")

		if opts.alignLeft then
			draw.SimpleText(label, font, GUI.S(8), math.floor(h / 2), textColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		else
			draw.SimpleText(label, font, math.floor(w / 2), math.floor(h / 2), textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	return btn
end

function GUI.CreatePanel(parent, color)
	local pnl = GUI.CreateVGUI("DPanel", parent)
	-- Containers must keep mouse input enabled so their interactive children
	-- receive pointer events (a mouse-disabled parent blocks its whole subtree).
	if pnl.SetMouseInputEnabled then pnl:SetMouseInputEnabled(true) end
	pnl.color = color or GUI.COLOR_PANEL
	pnl.Paint = function(self, w, h)
		draw.RoundedBox(3, 0, 0, w, h, self.color)
		surface.SetDrawColor(GUI.COLOR_BORDER)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
	end
	return pnl
end

function GUI.CreateFlatPanel(parent, color)
	local pnl = GUI.CreateVGUI("DPanel", parent)
	if pnl.SetMouseInputEnabled then pnl:SetMouseInputEnabled(true) end
	pnl.color = color
	pnl.Paint = function(self, w, h)
		if self.color then
			draw.RoundedBox(2, 0, 0, w, h, self.color)
		end
		if self.border then
			surface.SetDrawColor(GUI.COLOR_BORDER)
			surface.DrawOutlinedRect(0, 0, w, h, 1)
		end
	end
	return pnl
end

function GUI.CreateLabel(parent, text, color, font)
	local lbl = GUI.CreateVGUI("DLabel", parent)
	lbl:SetText(text or "")
	lbl:SetFont(GUI.FontName(font or "DermaDefault"))
	lbl:SetTextColor(color or GUI.COLOR_TEXT)
	return lbl
end

function GUI.CreateTextEntry(parent, placeholder)
	local ent = GUI.CreateVGUI("DTextEntry", parent)
	ent._ulxNoDrag = true
	if ent.SetMouseInputEnabled then ent:SetMouseInputEnabled(true) end
	ent:SetFont(GUI.FontName("DermaDefault"))
	if ent.SetDrawBackground then
		ent:SetDrawBackground(false)
	end
	ent.Placeholder = placeholder or ""

	ent.Paint = function(self, w, h)
		draw.RoundedBox(2, 0, 0, w, h, GUI.COLOR_PANEL_ALT)
		surface.SetDrawColor(GUI.COLOR_BORDER)
		surface.DrawOutlinedRect(0, 0, w, h, 1)

		local text = self:GetText()
		if (not text or text == "") and self.Placeholder ~= "" then
			draw.SimpleText(self.Placeholder, GUI.FontName("DermaDefault"), GUI.S(5), math.floor(h / 2), GUI.COLOR_TEXT_DIM, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end

		self:DrawTextEntryText(GUI.COLOR_TEXT, GUI.COLOR_ACCENT, GUI.COLOR_TEXT)
	end

	return ent
end

function GUI.CreateScrollPanel(parent, x, y, w, h)
	local pnl = GUI.CreatePanel(parent, GUI.COLOR_BG)
	pnl._ulxNoDrag = true
	pnl:SetPos(x, y)
	pnl:SetSize(w, h)
	local scroll = vgui.Create("DScrollPanel", pnl)
	scroll._ulxNoDrag = true
	if scroll.SetMouseInputEnabled then scroll:SetMouseInputEnabled(true) end
	scroll:Dock(FILL)
	scroll:DockMargin(math.floor(GUI.S(2)), math.floor(GUI.S(2)), math.floor(GUI.S(2)), math.floor(GUI.S(2)))
	local list = vgui.Create("DListLayout")
	list._ulxNoDrag = true
	if list.SetMouseInputEnabled then list:SetMouseInputEnabled(true) end
	scroll:AddItem(list)
	list.PerformLayout = function(self)
		self:SizeToChildren(false, true)
		self:SetWide(scroll:GetWide() - (scroll.VBar and scroll.VBar.Enabled and GUI.S(16) or 0))
	end
	return scroll, list
end

function GUI.OpenChoiceMenu(options, onSelect, current)
	local menu = DermaMenu()
	for i = 1, #options do
		local opt = options[i]
		if opt.spacer then
			menu:AddSpacer()
		else
			local label = tostring(opt.label)
			if current ~= nil and opt.value == current then
				label = "> " .. label
			end
			menu:AddOption(label, function()
				onSelect(opt.value, opt)
			end)
		end
	end
	menu:Open()
	return menu
end

function GUI.DisplayNotice(key, text)
	if not key or key == "" then
		if text and text ~= "" then
			GUI.StatusText = text
			GUI.StatusColor = GUI.COLOR_TEXT_DIM
		else
			GUI.StatusText = ""
		end
		return
	end

	if key == "no_permission" then
		GUI.StatusText = GUI.T("notice_no_permission")
		GUI.StatusColor = GUI.COLOR_ERR
	elseif key == "error" then
		GUI.StatusText = GUI.T("notice_error", text or "")
		GUI.StatusColor = GUI.COLOR_ERR
	else
		GUI.StatusText = GUI.T("notice_" .. key)
		GUI.StatusColor = GUI.COLOR_OK
	end
end

-- Sorts group names in inheritance order (user first, parents before children),
-- matching XGUI's inheritance-tree ordered group list.
function GUI.GetSortedGroups()
	local groups = (GUI.State and GUI.State.groups) or {}
	local byName = {}
	for i = 1, #groups do
		byName[groups[i].name] = groups[i]
	end

	local children = {}
	for i = 1, #groups do
		local g = groups[i]
		local parent = g.inherit
		if not parent or parent == "" or parent == g.name or not byName[parent] then
			parent = "__root"
		end
		children[parent] = children[parent] or {}
		children[parent][#children[parent] + 1] = g.name
	end
	for parent, list in pairs(children) do
		table.sort(list, function(a, b) return string.lower(a) < string.lower(b) end)
	end

	local out = {}
	local seen = {}
	local function walk(name)
		if seen[name] then return end
		seen[name] = true
		out[#out + 1] = name
		local list = children[name]
		if list then
			for i = 1, #list do walk(list[i]) end
		end
	end

	-- Ensure "user" root exists in the output even if groups are custom
	if byName["user"] then
		walk("user")
	end
	local rootList = children["__root"]
	if rootList then
		for i = 1, #rootList do walk(rootList[i]) end
	end
	for i = 1, #groups do
		if not seen[groups[i].name] then walk(groups[i].name) end
	end
	return out, byName
end

function GUI.GetGroupData(groupName)
	local groups = (GUI.State and GUI.State.groups) or {}
	for i = 1, #groups do
		if groups[i].name == groupName then return groups[i] end
	end
	return nil
end

-- Returns foundAccess, fromGroup, restrictionTag (mirrors XGUI groupHasAccess/checkInheritedAccess)
function GUI.GroupHasAccess(groupName, access, byName)
	local g = byName and byName[groupName] or GUI.GetGroupData(groupName)
	if not g then return false, "", "" end
	local allows = g.allows or {}
	for i = 1, #allows do
		if allows[i] == access then return true, groupName, "" end
	end
	-- allows list only stores access names (tags not exposed by current state)
	return false, "", ""
end

function GUI.CheckInheritedAccess(groupName, access, byName)
	local seen = {}
	while groupName and not seen[groupName] do
		seen[groupName] = true
		local g = byName and byName[groupName] or GUI.GetGroupData(groupName)
		if not g then break end
		local found, from, tag = GUI.GroupHasAccess(groupName, access, byName)
		if found then return true, from, tag end
		local parent = g.inherit
		if not parent or parent == "" or parent == groupName then break end
		groupName = parent
	end
	return false, "", ""
end

-------------------------------------------------------------------------------
-- Networking helpers
-------------------------------------------------------------------------------

function GUI.RequestData()
	net.Start(GUI.NET)
	net.WriteString("action")
	net.WriteString("request")
	net.WriteTable({})
	net.SendToServer()
end

function GUI.RequestAccounts()
	if GUI.Accounts ~= nil or GUI.AccountsLoading then return end
	GUI.AccountsLoading = true
	net.Start(GUI.NET)
	net.WriteString("action")
	net.WriteString("request_accounts")
	net.WriteTable({})
	net.SendToServer()
end

function GUI.RequestCommands()
	if GUI.Commands ~= nil or GUI.CommandsLoading then return end
	GUI.CommandsLoading = true
	net.Start(GUI.NET)
	net.WriteString("action")
	net.WriteString("request_commands")
	net.WriteTable({})
	net.SendToServer()
end

function GUI.RequestMaps()
	if GUI.MapsData ~= nil or GUI.MapsLoading then return end
	GUI.MapsLoading = true
	net.Start(GUI.NET)
	net.WriteString("action")
	net.WriteString("request_maps")
	net.WriteTable({})
	net.SendToServer()
end

function GUI.RequestBans()
	if GUI.BansData ~= nil or GUI.BansLoading then return end
	GUI.BansLoading = true
	net.Start(GUI.NET)
	net.WriteString("action")
	net.WriteString("request_bans")
	net.WriteTable({})
	net.SendToServer()
end

function GUI.RequestMutes()
	if GUI.MutesData ~= nil or GUI.MutesLoading then return end
	GUI.MutesLoading = true
	net.Start(GUI.NET)
	net.WriteString("action")
	net.WriteString("request_mutes")
	net.WriteTable({})
	net.SendToServer()
end

function GUI.SendAction(action, data)
	net.Start(GUI.NET)
	net.WriteString("action")
	net.WriteString(action)
	net.WriteTable(data or {})
	net.SendToServer()
end

-------------------------------------------------------------------------------
-- Tabs / frame
-------------------------------------------------------------------------------

function GUI.CreateIconButton(parent, icon, onClick)
	local btn = GUI.CreateButton(parent, "", { onClick = onClick, style = "ghost" })
	local mat = Material(icon)
	btn.IconMat = mat
	btn.Paint = function(self, w, h)
		local hover = self:IsHovered()
		draw.RoundedBox(3, 0, 0, w, h, hover and GUI.COLOR_ACCENT or GUI.COLOR_PANEL_ALT)
		surface.SetDrawColor(255, 255, 255, 255)
		surface.SetMaterial(self.IconMat)
		local size = math.min(w, h) - GUI.S(10)
		surface.DrawTexturedRect((w - size) / 2, (h - size) / 2, size, size)
	end
	return btn
end

function GUI.CreateTabButton(parent, label, icon, opts)
	local btn = GUI.CreateButton(parent, nil, opts)
	local mat = Material(icon)
	btn.LabelText = label
	btn.IconMat = mat
	btn.Paint = function(self, w, h)
		local hover = self:IsHovered()
		local active = self.StyleOpts and self.StyleOpts.active
		local bg = active and GUI.COLOR_ACCENT or (hover and GUI.COLOR_ACCENT_DIM or GUI.COLOR_PANEL_ALT)
		draw.RoundedBoxEx(3, 0, 0, w, h, bg, true, true, false, false)
		surface.SetDrawColor(255, 255, 255, active and 255 or 220)
		surface.SetMaterial(self.IconMat)
		local iconSize = GUI.S(16)
		surface.DrawTexturedRect(GUI.S(7), math.floor((h - iconSize) / 2), iconSize, iconSize)
		draw.SimpleText(self.LabelText or "", GUI.FontName("DermaDefault"), iconSize + GUI.S(12), math.floor(h / 2), active and GUI.COLOR_WHITE or GUI.COLOR_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	return btn
end

GUI.ActiveTweens = GUI.ActiveTweens or {}
GUI.LastAnimatedTab = GUI.LastAnimatedTab

local function animTime()
	if RealTime then return RealTime() end
	if CurTime then return CurTime() end
	return 0
end

-- XGUI-style tween animation helper (position / alpha easing)
function GUI.AnimatePanel(panel, from, to, duration, delay, onDone)
	if not IsValid(panel) then return end
	from = from or {}
	to = to or {}
	local unit = panel._ulxScaled and GUI.GetScale() or 1
	local function scaleCoords(t)
		local out = {}
		for k, v in pairs(t) do
			if k == "x" or k == "y" then
				out[k] = (tonumber(v) or 0) * unit
			else
				out[k] = v
			end
		end
		return out
	end
	from = scaleCoords(from)
	to = scaleCoords(to)
	local a = {
		panel = panel,
		from = {},
		to = {},
		duration = math.max(0.01, tonumber(duration) or 0.15),
		start = animTime() + (tonumber(delay) or 0),
		done = onDone,
	}
	local animFactor = GUI.GetAnimTime() / 0.22
	a.duration = math.max(0.01, a.duration * animFactor)
	for k, v in pairs(from) do a.from[k] = v end
	for k, v in pairs(to) do a.to[k] = v end
	local x = a.from.x or a.to.x
	local y = a.from.y or a.to.y
	-- Cancel an in-flight position/fade tween on the same panel so rapid
	-- toggles never fight each other.
	for i = #GUI.ActiveTweens, 1, -1 do
		local existing = GUI.ActiveTweens[i]
		if existing.panel == panel and not existing.hasHeight then
			table.remove(GUI.ActiveTweens, i)
		end
	end
	if x ~= nil and y ~= nil then rawSetPos(panel, x, y) end
	if a.from.alpha ~= nil and panel.SetAlpha then panel:SetAlpha(a.from.alpha) end
	GUI.ActiveTweens[#GUI.ActiveTweens + 1] = a
end

-- Height tween used by collapsible categories (cancels previous height tween on same panel)
function GUI.AnimateHeight(panel, toHeight, duration, delay, onDone)
	if not IsValid(panel) then return end
	toHeight = math.max(0, GUI.S(tonumber(toHeight) or 0))
	for i = #GUI.ActiveTweens, 1, -1 do
		local a = GUI.ActiveTweens[i]
		if a.panel == panel and a.hasHeight then
			table.remove(GUI.ActiveTweens, i)
		end
	end
	local a = {
		panel = panel,
		from = { h = tonumber(panel:GetTall()) or 0 },
		to = { h = toHeight },
		hasHeight = true,
		duration = math.max(0.01, tonumber(duration) or 0.2),
		start = animTime() + (tonumber(delay) or 0),
		done = onDone,
	}
	a.duration = math.max(0.01, a.duration * (GUI.GetAnimTime() / 0.22))
	GUI.ActiveTweens[#GUI.ActiveTweens + 1] = a
end

function GUI.TickAnimations()
	local now = animTime()
	local list = GUI.ActiveTweens or {}
	for i = #list, 1, -1 do
		local a = list[i]
		local panel = a.panel
		if not IsValid(panel) then
			table.remove(list, i)
		elseif now >= a.start then
			local t = math.Clamp((now - a.start) / a.duration, 0, 1)
			local e = 1 - (1 - t) ^ 3
			if a.to.x ~= nil or a.to.y ~= nil then
				local fx = a.from.x or a.to.x or 0
				local fy = a.from.y or a.to.y or 0
				local tx = a.to.x or fx
				local ty = a.to.y or fy
				local x = fx + (tx - fx) * e
				local y = fy + (ty - fy) * e
				rawSetPos(panel, math.floor(x + 0.5), math.floor(y + 0.5))
			end
			if a.to.alpha ~= nil and panel.SetAlpha then
				local fa = a.from.alpha or 0
				local ta = a.to.alpha
				panel:SetAlpha(math.floor(fa + (ta - fa) * e + 0.5))
			end
			if a.hasHeight then
				local fh = a.from.h or 0
				local th = a.to.h or fh
				local newH = math.floor(fh + (th - fh) * e + 0.5)
				if (tonumber(panel:GetTall()) or 0) ~= newH then
					rawSetTall(panel, newH)
					if panel.InvalidateParent then panel:InvalidateParent() end
					local parent = panel.GetParent and panel:GetParent() or nil
					if IsValid(parent) and parent.InvalidateLayout then parent:InvalidateLayout() end
				end
			end
			if t >= 1 then
				table.remove(list, i)
				if a.done then pcall(a.done, panel) end
			end
		end
	end
end

if hook and hook.Add then
	hook.Add("Think", "ULX4_GUI_Animations", GUI.TickAnimations)
end

-- Animated expand/collapse category for DListLayout scroll lists (XGUI uses
-- DCollapsibleCategory for the same smooth height animation).
function GUI.CreateCollapsibleCategory(parentList, label, opts)
	opts = opts or {}
	local headerH = tonumber(opts.headerHeight) or 18
	local defaultRowH = tonumber(opts.rowHeight) or 18
	local duration = tonumber(opts.animTime) or 0.2

	local cat = {
		Expanded = false,
		Rows = {},
		ContentHeight = 0,
		Label = tostring(label or ""),
	}

	local panel = GUI.CreateVGUI("DPanel")
	panel:SetTall(headerH)
	panel.Paint = function() end
	if parentList and parentList.Add then
		parentList:Add(panel)
	elseif parentList then
		panel:SetParent(parentList)
	end
	cat.Panel = panel

	local header = GUI.CreateButton(panel, "+ " .. cat.Label, {
		style = "primary",
		alignLeft = true,
		font = "DermaDefaultBold",
		onClick = function()
			cat:Toggle()
		end,
	})
	if header.Dock then header:Dock(TOP) end
	header:SetPos(0, 0)
	header:SetTall(headerH)
	cat.Header = header

	local content = GUI.CreateVGUI("DPanel", panel)
	if content.Dock then content:Dock(TOP) end
	content:SetPos(0, headerH)
	content:SetTall(0)
	if content.SetVisible then content:SetVisible(false) end
	content.Paint = function() end
	cat.Content = content

	function cat:SetLabel(text)
		cat.Label = tostring(text or "")
		header.LabelText = (cat.Expanded and "- " or "+ ") .. cat.Label
	end

	function cat:AddRow(row, height)
		height = tonumber(height) or defaultRowH
		row:SetTall(height)
		if row.SetParent then row:SetParent(content) end
		if row.Dock then row:Dock(TOP) end
		cat.Rows[#cat.Rows + 1] = row
		cat.ContentHeight = cat.ContentHeight + height
		content:SetTall(cat.ContentHeight)
		if cat.Expanded then
			panel:SetTall(headerH + cat.ContentHeight)
			if panel.InvalidateParent then panel:InvalidateParent() end
		end
		return row
	end

	function cat:SetExpanded(expanded, animate)
		expanded = expanded == true
		cat.Expanded = expanded
		header.LabelText = (expanded and "- " or "+ ") .. cat.Label
		local targetH = headerH + (expanded and cat.ContentHeight or 0)
		if expanded then
			if content.SetVisible then content:SetVisible(true) end
		end
		if animate and GUI.AnimateHeight then
			GUI.AnimateHeight(panel, targetH, duration, 0, function()
				if not cat.Expanded then
					if content.SetVisible then content:SetVisible(false) end
				end
				if parentList and parentList.InvalidateLayout then parentList:InvalidateLayout() end
			end)
		else
			panel:SetTall(targetH)
			if content.SetVisible then content:SetVisible(expanded) end
			if panel.InvalidateParent then panel:InvalidateParent() end
		end
		if parentList and parentList.InvalidateLayout then parentList:InvalidateLayout() end
		if cat.OnToggle then cat.OnToggle(expanded) end
	end

	function cat:Toggle()
		cat:SetExpanded(not cat.Expanded, true)
	end

	return cat
end

function GUI.SelectTab(id)
	GUI.ActiveTab = id

	for i = 1, #GUI.TabButtons do
		local btn = GUI.TabButtons[i]
		if IsValid(btn) and btn.StyleOpts then
			btn.StyleOpts.active = (btn.TabID == id)
		end
	end

	if not IsValid(GUI.Content) then return end
	if type(GUI.PageClose) == "function" then pcall(GUI.PageClose) end
	GUI.PageClose = nil
	GUI.ClearPanel(GUI.Content)
	GUI.PageRefresh = nil

	local tabChanged = (GUI.LastAnimatedTab ~= id)
	GUI.LastAnimatedTab = id

	local page = vgui.Create("DPanel", GUI.Content)
	if page.SetMouseInputEnabled then page:SetMouseInputEnabled(true) end
	page:SetPos(0, 0)
	local cw = GUI.Content:GetWide()
	local ch = GUI.Content:GetTall()
	if not cw or cw <= 0 then cw = GUI.Width or 600 * GUI.GetScale() end
	if not ch or ch <= 0 then ch = (GUI.Height or 420 * GUI.GetScale()) - GUI.S(52) end
	page:SetSize(cw, ch)
	page.Paint = function() end
	GUI.Page = page

	for i = 1, #tabDefs do
		local def = tabDefs[i]
		if def.id == id then
			local builder = GUI[def.builder]
			if builder then builder(page) end
			if tabChanged then
				GUI.AnimatePanel(page, { x = 0, y = GUI.S(12), alpha = 0 }, { x = 0, y = 0, alpha = 255 }, 0.14)
			end
			return
		end
	end
end

-- Calls the current page's in-place refresh handler (set by the tab builder)
-- so server data updates never have to destroy/rebuild the whole page.
function GUI.RefreshActivePage(kind, noticeKey)
	if not IsValid(GUI.Frame) then return end
	if type(GUI.PageRefresh) == "function" then
		GUI.PageRefresh(kind, noticeKey)
	end
end

function GUI.OpenLanguageMenu()
	local current = GUI.GetLanguage()
	local options = {}
	for i = 1, #GUI.Languages do
		local lang = GUI.Languages[i]
		options[#options + 1] = { value = lang, label = GUI.T("language_name_" .. lang) }
	end

	GUI.OpenChoiceMenu(options, function(lang)
		if lang ~= current then
			GUI.SetLanguage(lang)
			GUI.Rebuild()
		end
	end, current)
end

function GUI.Close()
	if type(GUI.PageClose) == "function" then pcall(GUI.PageClose) end
	GUI.PageClose = nil
	if IsValid(GUI.Frame) then
		if GUI.Frame.SetKeyboardInputEnabled then GUI.Frame:SetKeyboardInputEnabled(false) end
		GUI.Frame:Remove()
	end
	GUI.Frame = nil
	GUI.Content = nil
	GUI.Page = nil
	GUI.Infobar = nil
	GUI.TabButtons = {}
	GUI.TabBar = nil
	GUI.CloseButton = nil
	GUI.GlobeButton = nil
	GUI.ClockLabel = nil
	GUI.ResizeGrip = nil
end

function GUI.Rebuild()
	GUI.Close()
	GUI.Open(true)
end

-- XGUI-style keyboard focus handling: only enable keyboard input on the frame
-- while a DTextEntry inside the GUI is focused, so movement keys keep working.
if hook and hook.Add then
	hook.Add("OnTextEntryGetFocus", "ULX4_GUI_TextFocus", function(pnl)
		if not IsValid(GUI.Frame) or not pnl or not pnl.HasParent then return end
		local ok, isChild = pcall(pnl.HasParent, pnl, GUI.Frame)
		if ok and isChild then GUI.Frame:SetKeyboardInputEnabled(true) end
	end)
	hook.Add("OnTextEntryLoseFocus", "ULX4_GUI_TextBlur", function()
		if IsValid(GUI.Frame) then GUI.Frame:SetKeyboardInputEnabled(false) end
	end)
end

local function readCookieNum(key, def)
	if not cookie or not cookie.GetString then return def end
	local raw = cookie.GetString(key, tostring(def))
	local num = tonumber(raw)
	if not num or num <= 0 then return def end
	return num
end

local function writeCookieNum(key, val)
	if cookie and cookie.Set then
		cookie.Set(key, tostring(math.floor(val)), 60 * 60 * 24 * 365)
	end
end

local function readCookieCoord(key)
	if not cookie or not cookie.GetString then return nil end
	local raw = cookie.GetString(key, "")
	if raw == nil or raw == "" then return nil end
	local num = tonumber(raw)
	return num
end

function GUI.ClampFrameToScreen(frame, save)
	if not IsValid(frame) then return 0, 0 end
	local screenW, screenH = ScrW(), ScrH()
	local w, h = frame:GetWide(), frame:GetTall()
	local px, py = frame:GetPos()
	local x = tonumber(px) or 0
	local y = tonumber(py) or 0
	local maxX = math.max(0, screenW - w)
	local maxY = math.max(0, screenH - h)
	x = math.Clamp(x, 0, maxX)
	y = math.Clamp(y, 0, maxY)
	if x ~= (tonumber(px) or 0) or y ~= (tonumber(py) or 0) then
		rawSetPos(frame, x, y)
	end
	if save then
		writeCookieNum("ulx4_gui_x", x)
		writeCookieNum("ulx4_gui_y", y)
	end
	return x, y
end

function GUI.LayoutFrameChrome(w, h)
	GUI.Width = w
	GUI.Height = h
	if IsValid(GUI.TabBar) then rawSetSize(GUI.TabBar, w, GUI.S(30)) end
	if IsValid(GUI.CloseButton) then rawSetPos(GUI.CloseButton, w - GUI.S(30), GUI.S(2)) end
	if IsValid(GUI.GlobeButton) then rawSetPos(GUI.GlobeButton, w - GUI.S(60), GUI.S(2)) end

	local count = math.max(1, #GUI.TabButtons)
	local tabW = math.floor((w - GUI.S(76) - (count - 1) * GUI.S(2)) / count)
	local maxTab = GUI.S(100)
	if tabW > maxTab then tabW = maxTab end
	if tabW < 1 then tabW = 1 end
	for i = 1, #GUI.TabButtons do
		local btn = GUI.TabButtons[i]
		if IsValid(btn) then
			rawSetPos(btn, GUI.S(4) + (i - 1) * (tabW + GUI.S(2)), GUI.S(3))
			rawSetSize(btn, tabW, GUI.S(24))
		end
	end

	if IsValid(GUI.Content) then
		rawSetPos(GUI.Content, 0, GUI.S(30))
		rawSetSize(GUI.Content, w, h - GUI.S(52))
	end
	if IsValid(GUI.Infobar) then
		rawSetPos(GUI.Infobar, GUI.S(10), h - GUI.S(21))
		rawSetSize(GUI.Infobar, w - GUI.S(20), GUI.S(20))
	end
	if IsValid(GUI.ClockLabel) and IsValid(GUI.Infobar) then
		rawSetPos(GUI.ClockLabel, GUI.Infobar:GetWide() - GUI.ClockLabel:GetWide() - GUI.S(8), math.floor((GUI.S(20) - GUI.ClockLabel:GetTall()) / 2))
	end
	if IsValid(GUI.ResizeGrip) then
		rawSetPos(GUI.ResizeGrip, w - GUI.S(20), h - GUI.S(20))
	end
end

function GUI.HandleFrameResize(frame, w, h)
	if GUI._InResize or not IsValid(frame) then return end
	GUI._InResize = true

	local minW, minH = GUI.MIN_WIDTH, GUI.MIN_HEIGHT
	local targetW = math.max(minW, math.floor(w or frame:GetWide()))
	local targetH = math.max(minH, math.floor(h or frame:GetTall()))
	if frame:GetWide() ~= targetW or frame:GetTall() ~= targetH then
		rawSetSize(frame, targetW, targetH)
	end

	GUI.LayoutFrameChrome(targetW, targetH)
	writeCookieNum("ulx4_gui_w", targetW)
	writeCookieNum("ulx4_gui_h", targetH)
	GUI.ClampFrameToScreen(frame, true)
	GUI._InResize = false

	local function rebuildTab()
		GUI._ResizePending = false
		if IsValid(GUI.Frame) and IsValid(GUI.Content) then
			GUI.LayoutFrameChrome(GUI.Frame:GetWide(), GUI.Frame:GetTall())
			GUI.SelectTab(GUI.ActiveTab)
		end
	end

	GUI._ResizePending = true
	if timer and timer.Create then
		if timer.Exists and timer.Exists("ULX4_GUI_ResizeRebuild") and timer.Remove then
			timer.Remove("ULX4_GUI_ResizeRebuild")
		end
		timer.Create("ULX4_GUI_ResizeRebuild", 0.05, 1, rebuildTab)
	else
		rebuildTab()
	end
end

local function isLeftMouseDown()
	if input and input.IsMouseDown then
		local ok, down = pcall(input.IsMouseDown, MOUSE_LEFT)
		if ok then return down == true end
	end
	if gui and gui.IsMouseDown then
		local ok, down = pcall(gui.IsMouseDown, MOUSE_LEFT)
		if ok then return down == true end
	end
	return false
end

local function isControlHovered(root)
	if not (vgui and vgui.GetHoveredPanel) then return false end
	local hovered = vgui.GetHoveredPanel()
	if not IsValid(hovered) or hovered == root then return false end
	local cur = hovered
	while IsValid(cur) do
		if cur._ulxNoDrag then return true end
		if cur == root then break end
		cur = cur.GetParent and cur:GetParent() or nil
	end
	return false
end

function GUI.Open(skipRequest, skipTabSelect)
	if IsValid(GUI.Frame) then
		if type(GUI.PageClose) == "function" then pcall(GUI.PageClose) end
		GUI.PageClose = nil
		GUI.Frame:Remove()
	end
	GUI.TabButtons = {}

	local screenW, screenH = ScrW(), ScrH()
	local minW, minH = GUI.MIN_WIDTH, GUI.MIN_HEIGHT
	local w = math.floor(readCookieNum("ulx4_gui_w", 600))
	local h = math.floor(readCookieNum("ulx4_gui_h", 420))
	w = math.Clamp(w, minW, math.max(minW, screenW - 20))
	h = math.Clamp(h, minH, math.max(minH, screenH - 20))
	local savedX = readCookieCoord("ulx4_gui_x")
	local savedY = readCookieCoord("ulx4_gui_y")
	local startX, startY
	if savedX ~= nil and savedY ~= nil then
		startX = math.Clamp(savedX, 0, math.max(0, screenW - w))
		startY = math.Clamp(savedY, 0, math.max(0, screenH - h))
	else
		startX = math.max(0, math.floor((screenW - w) / 2))
		startY = math.max(0, math.floor((screenH - h) / 2) - 30)
	end
	local frame = vgui.Create("DFrame")
	GUI.Frame = frame
	frame:SetSize(w, h)
	frame:SetMinWidth(minW)
	frame:SetMinHeight(minH)
	frame:SetSizable(true)
	frame:SetPos(startX, startY)
	frame:SetTitle("")
	frame:ShowCloseButton(false)
	frame:SetDraggable(false)
	frame:MakePopup()
	-- Keep keyboard input disabled while just browsing the panel so WASD/movement
	-- still works (XGUI only enables it while a text entry has focus).
	frame:SetKeyboardInputEnabled(false)
	frame:SetMouseInputEnabled(true)

	-- Window dragging is handled by top-bar mouse polling in frame.Think (see below).
	-- No frame-level OnMousePressed/OnMouseReleased drag handler: clicks anywhere
	-- inside the window must reach the actual controls underneath.
	GUI.AnimatePanel(frame, { x = startX, y = startY + GUI.S(18), alpha = 0 }, { x = startX, y = startY, alpha = 255 }, 0.16)
	frame.Paint = function(self, pw, ph)
		draw.RoundedBox(4, 0, 0, pw, ph, GUI.COLOR_BG)
		surface.SetDrawColor(GUI.COLOR_BORDER)
		surface.DrawOutlinedRect(0, 0, pw, ph, 1)
	end

	-- Top tab strip (XGUI property sheet tabs)
	local tabBar = vgui.Create("DPanel", frame)
	if tabBar.SetMouseInputEnabled then tabBar:SetMouseInputEnabled(true) end
	GUI.TabBar = tabBar
	tabBar:SetPos(0, 0)
	tabBar:SetSize(w, GUI.S(30))
	tabBar.Paint = function(self, pw, ph)
		draw.RoundedBoxEx(4, 0, 0, pw, ph, GUI.COLOR_HEADER, true, true, false, false)
		surface.SetDrawColor(GUI.COLOR_BORDER)
		surface.DrawLine(0, ph - 1, pw, ph - 1)
	end

	for i = 1, #tabDefs do
		local def = tabDefs[i]
		local tabBtn = GUI.CreateTabButton(tabBar, GUI.T(def.key), def.icon, {
			onClick = function() GUI.SelectTab(def.id) end,
		})
		tabBtn.TabID = def.id
		GUI.TabButtons[#GUI.TabButtons + 1] = tabBtn
	end

	-- Globe (language) + close (X) at top-right
	local closeBtn = GUI.CreateIconButton(tabBar, "icon16/cancel.png", function()
		GUI.Close()
	end)
	rawSetPos(closeBtn, w - GUI.S(30), GUI.S(2))
	rawSetSize(closeBtn, GUI.S(26), GUI.S(26))
	GUI.CloseButton = closeBtn

	local globeBtn = GUI.CreateIconButton(tabBar, "icon16/globe.png", function()
		GUI.OpenLanguageMenu()
	end)
	rawSetPos(globeBtn, w - GUI.S(60), GUI.S(2))
	rawSetSize(globeBtn, GUI.S(26), GUI.S(26))
	GUI.GlobeButton = globeBtn
	-- Draw the globe icon ourselves so it stays crisp white instead of the
	-- dark/purple-tinted default icon16/globe.png texture in the dark theme.
	globeBtn.Paint = function(self, gw, gh)
		local hover = self:IsHovered()
		draw.RoundedBox(3, 0, 0, gw, gh, hover and GUI.COLOR_ACCENT or GUI.COLOR_PANEL_ALT)
		surface.SetDrawColor(255, 255, 255, 255)
		if draw.NoTexture then draw.NoTexture() end
		local sc = GUI.GetScale()
		local cx, cy = gw / 2, gh / 2
		local r = 7 * sc
		local function line(x1, y1, x2, y2)
			if surface.DrawLine then surface.DrawLine(x1, y1, x2, y2) end
		end
		local seg = 24
		local px, py
		for i = 0, seg do
			local a = (i / seg) * math.pi * 2
			local x, y = cx + math.cos(a) * r, cy + math.sin(a) * r
			if px then line(px, py, x, y) end
			px, py = x, y
		end
		line(cx - r, cy, cx + r, cy)
		for _, dy in ipairs({ -3.2 * sc, 3.2 * sc }) do
			local half = math.sqrt(math.max(0, r * r - dy * dy))
			line(cx - half, cy + dy, cx + half, cy + dy)
		end
		local mpx, mpy
		for i = 0, seg do
			local a = (i / seg) * math.pi * 2
			local x, y = cx + math.cos(a) * r * 0.45, cy + math.sin(a) * r
			if mpx then line(mpx, mpy, x, y) end
			mpx, mpy = x, y
		end
	end

	-- Content area
	local content = vgui.Create("DPanel", frame)
	if content.SetMouseInputEnabled then content:SetMouseInputEnabled(true) end
	content:SetPos(0, GUI.S(30))
	content:SetSize(w, h - GUI.S(52))
	content.Paint = function() end
	GUI.Content = content

	-- Bottom infobar (XGUI infobar: info string + clock; also shows action notices)
	local infobar = vgui.Create("DPanel", frame)
	if infobar.SetMouseInputEnabled then infobar:SetMouseInputEnabled(false) end
	infobar:SetPos(GUI.S(10), h - GUI.S(21))
	infobar:SetSize(w - GUI.S(20), GUI.S(20))
	infobar.Paint = function(self, pw, ph)
		draw.RoundedBoxEx(3, 0, 0, pw, ph, GUI.COLOR_PANEL_ALT, false, false, true, true)
		surface.SetDrawColor(GUI.COLOR_ACCENT_DIM)
		surface.DrawOutlinedRect(0, 0, pw, ph, 1)
		local text, color
		if GUI.StatusText and GUI.StatusText ~= "" then
			text = GUI.StatusText
			color = GUI.StatusColor or GUI.COLOR_TEXT
		else
			text = GUI.T("infobar", tostring((ulx4 and ulx4.version) or ulx.VERSION or "4"))
			color = GUI.COLOR_TEXT_DIM
		end
		draw.SimpleText(text, GUI.FontName("DermaDefault"), GUI.S(6), math.floor(ph / 2), color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	GUI.Infobar = infobar

	local clockLbl = GUI.CreateLabel(infobar, os.date("%I:%M:%S %p"), GUI.COLOR_TEXT_DIM, "DermaDefault")
	clockLbl:SizeToContents()
	rawSetPos(clockLbl, infobar:GetWide() - clockLbl:GetWide() - GUI.S(8), math.floor((GUI.S(20) - clockLbl:GetTall()) / 2))
	GUI.ClockLabel = clockLbl

	frame.LastClock = os.date("%I:%M:%S %p")
	frame.Think = function(self)
		-- Drag the window only when the press started in the top bar, and only
		-- after the cursor moved past a small threshold (so normal clicks on
		-- tabs/buttons are never eaten by a drag).
		if gui then
			local mx, my = gui.MouseX(), gui.MouseY()
			local down = isLeftMouseDown()
			local wasDown = self._prevMouseDown == true
			self._prevMouseDown = down
			if down then
				if not wasDown and not self._topBarPress then
					local fx, fy = self:GetPos()
					fx = tonumber(fx) or 0
					fy = tonumber(fy) or 0
					local fw = self:GetWide() or 0
					local topH = GUI.S(30)
					-- Only empty top-bar area starts a drag; pressing a tab or chrome
					-- button (marked _ulxNoDrag) must always stay a click.
					if not isControlHovered(self) and mx >= fx and mx <= fx + fw and my >= fy and my <= fy + topH then
						self._topBarPress = { startX = mx, startY = my, frameX = fx, frameY = fy, dragging = false }
					end
				end
				if self._topBarPress then
					local press = self._topBarPress
					if not press.dragging and not press.cancelled then
						local threshold = math.max(3, GUI.S(4))
						if math.abs(mx - press.startX) >= threshold or math.abs(my - press.startY) >= threshold then
							if isControlHovered(self) then
								press.cancelled = true
							else
								press.dragging = true
								self._DraggingWindow = true
								press.offX = press.startX - press.frameX
								press.offY = press.startY - press.frameY
								for i = #(GUI.ActiveTweens or {}), 1, -1 do
									local tw = GUI.ActiveTweens[i]
									if tw.panel == self then table.remove(GUI.ActiveTweens, i) end
								end
								if self.MouseCapture then self:MouseCapture(true) end
							end
						end
					end
					if press.dragging then
						local nx = mx - (press.offX or 0)
						local ny = my - (press.offY or 0)
						local maxX = math.max(0, ScrW() - self:GetWide())
						local maxY = math.max(0, ScrH() - self:GetTall())
						nx = math.Clamp(nx, 0, maxX)
						ny = math.Clamp(ny, 0, maxY)
						local cx, cy = self:GetPos()
						if math.floor(tonumber(cx) or 0) ~= math.floor(nx) or math.floor(tonumber(cy) or 0) ~= math.floor(ny) then
							rawSetPos(self, nx, ny)
						end
					end
				end
			elseif self._topBarPress then
				local wasDragging = self._topBarPress.dragging
				self._topBarPress = nil
				self._DraggingWindow = false
				if wasDragging then
					if self.MouseCapture then self:MouseCapture(false) end
					GUI.ClampFrameToScreen(self, true)
				end
			end
		end
		local now = os.date("%I:%M:%S %p")
		if now ~= self.LastClock then
			self.LastClock = now
			if IsValid(clockLbl) then
				clockLbl:SetText(now)
				clockLbl:SizeToContents()
				rawSetPos(clockLbl, infobar:GetWide() - clockLbl:GetWide() - GUI.S(8), math.floor((GUI.S(20) - clockLbl:GetTall()) / 2))
			end
		end
	end

	-- Resize grip at the bottom-right corner (in addition to DFrame sizable edges)
	local grip = vgui.Create("DPanel", frame)
	grip._ulxNoDrag = true
	if grip.SetMouseInputEnabled then grip:SetMouseInputEnabled(true) end
	grip:SetPos(w - GUI.S(20), h - GUI.S(20))
	grip:SetSize(GUI.S(20), GUI.S(20))
	grip.Paint = function(self, gw, gh)
		draw.RoundedBox(3, 0, 0, gw, gh, GUI.COLOR_PANEL_ALT)
		surface.SetDrawColor(GUI.COLOR_ACCENT)
		if surface.DrawLine then
			local pad = GUI.S(4)
			local step = GUI.S(4)
			for k = 1, 3 do
				surface.DrawLine(gw - pad - k * step, gh - pad, gw - pad, gh - pad - k * step)
			end
		end
	end
	grip.OnMousePressed = function(self, code)
		if code ~= MOUSE_LEFT or not gui then return end
		self.Dragging = true
		self.StartW = frame:GetWide()
		self.StartH = frame:GetTall()
		self.StartX = gui.MouseX()
		self.StartY = gui.MouseY()
		self:MouseCapture(true)
		return true
	end
	grip.OnMouseReleased = function(self)
		if self.Dragging then
			self.Dragging = false
			self:MouseCapture(false)
		end
	end
	grip.Think = function(self)
		if not self.Dragging or not gui or not IsValid(frame) then return end
		local dx = gui.MouseX() - self.StartX
		local dy = gui.MouseY() - self.StartY
		local frameX, frameY = 0, 0
		if frame.GetPos then
			local px, py = frame:GetPos()
			frameX = tonumber(px) or 0
			frameY = tonumber(py) or 0
		end
		local maxW = math.max(GUI.MIN_WIDTH, ScrW() - frameX)
		local maxH = math.max(GUI.MIN_HEIGHT, ScrH() - frameY)
		local nw = math.Clamp(self.StartW + dx, GUI.MIN_WIDTH, maxW)
		local nh = math.Clamp(self.StartH + dy, GUI.MIN_HEIGHT, maxH)
		if frame:GetWide() ~= nw or frame:GetTall() ~= nh then
			rawSetSize(frame, nw, nh)
		end
	end
	GUI.ResizeGrip = grip

	frame.OnSizeChanged = function(self, nw, nh)
		GUI.HandleFrameResize(self, nw, nh)
	end

	GUI.LayoutFrameChrome(w, h)
	if not skipTabSelect then
		GUI.SelectTab(GUI.ActiveTab)
	end

	if not skipRequest then
		GUI.RequestData()
	end
	if GUI.HasPerm("managegroups") and GUI.Accounts == nil then
		GUI.RequestAccounts()
	end
end

function GUI.Toggle()
	if IsValid(GUI.Frame) and GUI.Frame:IsVisible() then
		GUI.Close()
	else
		GUI.Open()
	end
end

-------------------------------------------------------------------------------
-- Incoming net
-------------------------------------------------------------------------------

local commandsPending = { session = nil, total = 0, parts = {} }

local function applyCommandsList(list)
        GUI.Commands = list or {}
        GUI.CommandsLoading = false
        if IsValid(GUI.Frame) and GUI.ActiveTab == "cmds" then
                GUI.RefreshActivePage("commands")
        end
end

net.Receive(GUI.NET, function()
	local kind = net.ReadString()

	if kind == "open" then
		GUI.Toggle()

	elseif kind == "reset_layout" then
		if GUI.ResetLayout then GUI.ResetLayout() end

	elseif kind == "open_tab" then
		local tab = string.lower(tostring(net.ReadString() or ""))
		local validTabs = { cmds = true, groups = true, maps = true, settings = true, bans = true, mutes = true }
		if tab == "commands" then tab = "cmds" end
		if not validTabs[tab] then tab = "" end
		if tab == "" then
			GUI.Toggle()
		elseif not IsValid(GUI.Frame) then
			GUI.ActiveTab = tab
			GUI.Open()
		else
			GUI.SelectTab(tab)
		end

	elseif kind == "data" then
		GUI.State = net.ReadTable() or { groups = {}, access = {}, players = {}, perms = {}, stats = {} }
		GUI.HasState = true
		local noticeKey = net.ReadString()
		local noticeText = net.ReadString()

		if noticeKey == "reloaded" or noticeKey == "user_updated" or noticeKey == "group_renamed" or noticeKey == "group_removed" or noticeKey == "group_added" then
			GUI.Accounts = nil
			GUI.AccountsLoading = false
		end
		if noticeKey == "reloaded" or noticeKey == "user_updated" or noticeKey == "group_renamed" or noticeKey == "group_removed" or noticeKey == "group_added" or noticeKey == "group_updated" then
			GUI.Commands = nil
			GUI.CommandsLoading = false
		end
		if noticeKey == "ban_added" or noticeKey == "ban_updated" or noticeKey == "ban_removed" or noticeKey == "reloaded" then
			GUI.BansData = nil
			GUI.BansLoading = false
		end
		if noticeKey == "mute_added" or noticeKey == "mute_updated" or noticeKey == "mute_removed" or noticeKey == "reloaded" then
			GUI.MutesData = nil
			GUI.MutesLoading = false
		end
		if noticeKey == "reloaded" then
			GUI.MapsData = nil
			GUI.MapsLoading = false
		end

		--validate selections
		if GUI.SelectedGroup and not GUI.GetGroupData(GUI.SelectedGroup) then
			GUI.SelectedGroup = nil
			GUI.GroupsMode = "none"
			GUI.PermOpen = false
			GUI.SelectedUserID = nil
		end
		if GUI.ManageSelected and not GUI.GetGroupData(GUI.ManageSelected) then
			GUI.ManageSelected = nil
		end

		if GUI.HasPerm("managegroups") and GUI.Accounts == nil then
			GUI.RequestAccounts()
		end
		if IsValid(GUI.Frame) then
			if GUI.ActiveTab == "cmds" and GUI.Commands == nil and GUI.RequestCommands then GUI.RequestCommands() end
			if GUI.ActiveTab == "maps" and GUI.MapsData == nil and GUI.RequestMaps then GUI.RequestMaps() end
			if GUI.ActiveTab == "bans" and GUI.BansData == nil and GUI.RequestBans then GUI.RequestBans() end
			if GUI.ActiveTab == "mutes" and GUI.MutesData == nil and GUI.RequestMutes then GUI.RequestMutes() end
		end

		GUI.RefreshActivePage("data", noticeKey)
		GUI.DisplayNotice(noticeKey, noticeText)

	elseif kind == "accounts" then
		GUI.Accounts = net.ReadTable() or {}
		GUI.AccountsLoading = false
		if IsValid(GUI.Frame) and GUI.ActiveTab == "groups" then
			GUI.RefreshActivePage("accounts")
		end

	elseif kind == "commands" then
		applyCommandsList(net.ReadTable() or {})

	elseif kind == "commands_chunk" then
		local session = net.ReadUInt(16)
		local index = net.ReadUInt(16)
		local total = net.ReadUInt(16)
		local chunk = net.ReadTable() or {}
		if commandsPending.session ~= session or commandsPending.total ~= total then
			commandsPending.session = session
			commandsPending.total = total
			commandsPending.parts = {}
		end
		commandsPending.parts[index] = chunk
		local received = 0
		for i = 1, total do
			if commandsPending.parts[i] then received = received + 1 end
		end
		if received >= total then
			local full = {}
			for i = 1, total do
				local part = commandsPending.parts[i]
				if type(part) == "table" then
					for j = 1, #part do full[#full + 1] = part[j] end
				end
			end
			commandsPending.session = nil
			commandsPending.total = 0
			commandsPending.parts = {}
			applyCommandsList(full)
		end

	elseif kind == "maps" then
		GUI.MapsData = net.ReadTable() or {}
		GUI.MapsLoading = false
		if IsValid(GUI.Frame) and GUI.ActiveTab == "maps" then
			GUI.RefreshActivePage("maps")
		end

	elseif kind == "bans" then
		GUI.BansData = net.ReadTable() or {}
		GUI.BansLoading = false
		if IsValid(GUI.Frame) and GUI.ActiveTab == "bans" then
			GUI.RefreshActivePage("bans")
		end

	elseif kind == "mutes" then
		GUI.MutesData = net.ReadTable() or {}
		GUI.MutesLoading = false
		if IsValid(GUI.Frame) and GUI.ActiveTab == "mutes" then
			GUI.RefreshActivePage("mutes")
		end
	end
end)

if hook and hook.Add then
	hook.Add("UCLChanged", "ULX4_GUI_InvalidateCommands", function()
		GUI.Commands = nil
		GUI.CommandsLoading = false
		if IsValid(GUI.Frame) and GUI.ActiveTab == "cmds" and GUI.RequestCommands then
			GUI.RequestCommands()
		end
	end)
end

-- XGUI console command (matches ULX3 XGUI: xgui show/hide/toggle)
concommand.Add("xgui", function(ply, cmd, args)
	local action = type(args) == "table" and string.lower(tostring(args[1] or "")) or ""
	if action == "show" then
		if not IsValid(GUI.Frame) then GUI.Open() end
	elseif action == "hide" then
		if IsValid(GUI.Frame) then GUI.Close() end
	else
		GUI.Toggle()
	end
end, nil, "ULX XGUI: show/hide/toggle")
