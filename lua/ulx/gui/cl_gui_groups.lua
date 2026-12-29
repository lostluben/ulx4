--[[
	ULX 4 GUI - Groups tab (XGUI-style Groups/Players module)

	Layout follows classic ULX3 XGUI:
		combo (5,5,175): group list / --* (spacer, not a real group) / Manage Groups...
		G1 (0,0,170,335): "Users in group:" list, Add.../Change..., Team (disabled),
			Manage Teams >> (disabled), Manage Permissions >> toggle
		G2 (0,0,350,200): group list (130x170) + Name/Inherits from/Can Target
			+ Delete / Update / Create New... buttons
		G4 (175,0,200,335): "Has access to:" collapsible category list with checkbox rows

	All interactions update widgets in place (like XGUI) and panel transitions use
	the same slide animations: G1/G2 slide vertically from the top, G4 slides in
	from the left, categories animate open/closed (single open category).
]]

local GUI = ulx.GUI

local function isValidSteamID(id)
	if ulx4 and ulx4.util and ulx4.util.isValidSteamID then
		return ulx4.util.isValidSteamID(id)
	end
	return type(id) == "string" and id:match("^STEAM_[0-5]:[01]:%d+$") ~= nil
end

local function buildAccountsLookup()
	local lookup = {}
	if GUI.Accounts then
		for i = 1, #GUI.Accounts do
			local acc = GUI.Accounts[i]
			lookup[string.upper(acc.id)] = acc
		end
	end
	return lookup
end

function GUI.BuildGroupsTab(parent)
	if not GUI.HasState then
		local loading = GUI.CreateLabel(parent, GUI.T("loading"), GUI.COLOR_TEXT_DIM, "DermaDefaultBold")
		loading:SetPos(10, 10)
		loading:SizeToContents()
		GUI.PageRefresh = function()
			if GUI.HasState then GUI.SelectTab("groups") end
		end
		return
	end

	if not GUI.HasPerm("managegroups") then
		local denied = GUI.CreateLabel(parent, string.format(GUI.T("no_permission"), "xgui_managegroups"), GUI.COLOR_ERR, "DermaDefaultBold")
		denied:SetPos(10, 10)
		denied:SizeToContents()
		GUI.PageRefresh = function() end
		return
	end

	if GUI.Accounts == nil then
		GUI.RequestAccounts()
	end

	local state = { sortedNames = {}, byName = {} }
	local scale = GUI.GetScale()
	local pageW = parent:GetWide() / scale
	local pageH = parent:GetTall() / scale
	if not pageW or pageW <= 0 then pageW = 600 end
	if not pageH or pageH <= 0 then pageH = 368 end
	local clipW = math.max(300, pageW - 10)
	local clipH = math.max(150, pageH - 35)
	local accountsLookup = buildAccountsLookup()
	local function refreshStateTables()
		state.sortedNames, state.byName = GUI.GetSortedGroups()
		accountsLookup = buildAccountsLookup()
	end
	refreshStateTables()

	local isOnlineID = function(id)
		local players = (GUI.State and GUI.State.players) or {}
		for i = 1, #players do
			if players[i].id == id or string.upper(players[i].id) == string.upper(id) then
				return true
			end
		end
		return false
	end

	local G4_X = 175
	local G4_HIDDEN_X = G4_X - 210
	local g1, g2, g4
	local togglePerm

	-------------------------------------------------------------------------------
	-- Top-left group combo (mimics XGUI's DComboBox)
	-------------------------------------------------------------------------------
	local manageLabel = GUI.T("manage_groups")
	local selectLabel = GUI.T("select_group")
	local combo = GUI.CreateComboBox(parent)
	combo:SetPos(5, 5)
	combo:SetSize(175, 22)
	local comboChoicesSig = nil

	-- ULX3 xlib.makecombobox behaviour: "--*" is not a selectable choice, it is
	-- rendered as a DermaMenu spacer separating groups from "Manage Groups...".
	if DermaMenu and combo.OpenMenu then
		combo.OpenMenu = function(self)
			if #self.Choices == 0 then return end
			if IsValid and IsValid(self.Menu) then
				self.Menu:Remove()
				self.Menu = nil
			end
			self.Menu = DermaMenu()
			for k, v in pairs(self.Choices) do
				if v == "--*" then
					self.Menu:AddSpacer()
				else
					self.Menu:AddOption(v, function()
						self:ChooseOption(v, k)
					end)
				end
			end
			local x, y = self:LocalToScreen(0, self:GetTall())
			self.Menu:SetMinimumWidth(self:GetWide())
			self.Menu:Open(x, y, false, self)
		end
	end

	local function comboText()
		if GUI.GroupsMode == "manage" then
			return manageLabel
		elseif GUI.SelectedGroup then
			return GUI.SelectedGroup
		end
		return selectLabel
	end

	local function populateCombo(force)
		local sig = table.concat(state.sortedNames, "\n")
		if force or comboChoicesSig ~= sig then
			comboChoicesSig = sig
			combo:Clear()
			for i = 1, #state.sortedNames do
				combo:AddChoice(state.sortedNames[i])
			end
			combo:AddChoice("--*")
			combo:AddChoice(manageLabel)
		end
		combo:SetText(comboText())
	end
	populateCombo(true)

	-- Clip container matching XGUI clippanela/clippanelb (5,30,580,335)
	local clip = GUI.CreateVGUI("DPanel", parent)
	if clip.SetMouseInputEnabled then clip:SetMouseInputEnabled(true) end
	clip:SetPos(5, 30)
	clip:SetSize(clipW, clipH)
	clip.Paint = function() end

	-------------------------------------------------------------------------------
	-- Mode / panel transitions
	-------------------------------------------------------------------------------
	local function canShowG4()
		return GUI.PermOpen and GUI.GroupsMode == "users" and GUI.SelectedGroup ~= nil and state.byName[GUI.SelectedGroup] ~= nil
	end

	local function hideG4(animate)
		if not g4 or not IsValid(g4.panel) or not g4.shown then return end
		if animate then
			GUI.AnimatePanel(g4.panel, { x = G4_X, y = 0, alpha = 255 }, { x = G4_HIDDEN_X, y = 0, alpha = 0 }, 0.22, 0, function()
				if not canShowG4() and IsValid(g4.panel) then
					if g4.panel.SetVisible then g4.panel:SetVisible(false) end
				end
			end)
		else
			if g4.panel.SetVisible then g4.panel:SetVisible(false) end
			g4.panel:SetPos(G4_X, 0)
			if g4.panel.SetAlpha then g4.panel:SetAlpha(255) end
		end
		g4.shown = false
	end

	-------------------------------------------------------------------------------
	-- G1: Users in group
	-------------------------------------------------------------------------------
	local function selectUser(id)
		GUI.SelectedUserID = id
		if g1 then
			for memberID, row in pairs(g1.rows) do
				if row.StyleOpts then row.StyleOpts.active = (memberID == id) end
			end
			if g1.changeBtn and g1.changeBtn.StyleOpts then
				g1.changeBtn.StyleOpts.disabled = (id == nil)
			end
		end
	end

	local function refreshG1Users()
		if not g1 then return end
		local groupName = GUI.SelectedGroup
		local players = (GUI.State and GUI.State.players) or {}
		local members = {}
		if not groupName or not state.byName[groupName] then
			members = {}
		elseif groupName == "user" then
			for i = 1, #players do
				if players[i].group == "user" then
					members[#members + 1] = { id = players[i].id, name = players[i].name, group = "user" }
				end
			end
		elseif groupName then
			-- Online players are authoritative (from fresh state.players); stale
			-- cached Accounts entries must not keep them listed in their old group.
			local onlineIDs = {}
			for i = 1, #players do
				onlineIDs[string.upper(tostring(players[i].id))] = players[i]
			end
			if GUI.Accounts then
				for i = 1, #GUI.Accounts do
					local acc = GUI.Accounts[i]
					if acc.group == groupName and not onlineIDs[string.upper(tostring(acc.id))] then
						members[#members + 1] = { id = acc.id, name = (acc.name ~= "" and acc.name or acc.id), group = acc.group }
					end
				end
			end
			for i = 1, #players do
				local pl = players[i]
				if pl.group == groupName then
					members[#members + 1] = { id = pl.id, name = pl.name, group = pl.group }
				end
			end
			table.sort(members, function(a, b)
				return string.lower(tostring(a.name)) < string.lower(tostring(b.name))
			end)
		end

		local selectedStillValid = false
		for i = 1, #members do
			if members[i].id == GUI.SelectedUserID then selectedStillValid = true break end
		end
		if not selectedStillValid then
			GUI.SelectedUserID = nil
		end

		-- Only rebuild the row widgets when membership actually changed
		local sigParts = {}
		for i = 1, #members do
			sigParts[#sigParts + 1] = tostring(members[i].id) .. ":" .. tostring(members[i].name) .. ":" .. tostring(members[i].group)
		end
		local membersSig = table.concat(sigParts, "|")
		if membersSig ~= g1.membersSig or not g1.rowList.GetChildren then
			g1.membersSig = membersSig
			g1.rowList:Clear()
			g1.rows = {}
			for i = 1, #members do
				local member = members[i]
				local row = GUI.CreateButton(nil, tostring(member.name or member.id), {
					style = "row",
					active = (member.id == GUI.SelectedUserID),
					alignLeft = true,
					font = "DermaDefault",
					onClick = function()
						selectUser(member.id)
					end,
				})
				row:SetTall(18)
				if row.SetTooltip then row:SetTooltip(tostring(member.id)) end
				row.MemberID = member.id
				g1.rowList:Add(row)
				g1.rows[member.id] = row
			end
			if #members == 0 then
				local empty = GUI.CreateLabel(nil, GUI.T("users_in_group_empty"), GUI.COLOR_TEXT_DIM)
				empty:SetTall(18)
				g1.rowList:Add(empty)
			end
			g1.rowList:InvalidateLayout()
		else
			for memberID, row in pairs(g1.rows) do
				if row.StyleOpts then row.StyleOpts.active = (memberID == GUI.SelectedUserID) end
			end
		end

		if g1.addBtn and g1.addBtn.StyleOpts then
			g1.addBtn.StyleOpts.disabled = (groupName == nil or groupName == "user")
		end
		if g1.changeBtn and g1.changeBtn.StyleOpts then
			g1.changeBtn.StyleOpts.disabled = (GUI.SelectedUserID == nil)
		end
	end

	local showMode

	local function ensureG1Built()
		if g1 then return end
		local panel = GUI.CreatePanel(clip, GUI.COLOR_PANEL)
		panel:SetPos(0, 0)
		panel:SetSize(170, clipH)
		if panel.SetVisible then panel:SetVisible(false) end
		g1 = { panel = panel, rows = {}, shown = false }
		local g1ScrollH = math.max(40, clipH - 145)
		local g1BtnY = 20 + g1ScrollH + 4
		local g1TeamLblY = g1BtnY + 34
		local g1TeamBoxY = g1TeamLblY + 15
		local g1TeamBtnY = g1TeamBoxY + 20
		local g1PermY = clipH - 28
		local hideTeam = (g1TeamBtnY + 20) > (g1PermY - 4)

		local usersLbl = GUI.CreateLabel(panel, GUI.T("users_in_group"), GUI.COLOR_TEXT, "DermaDefault")
		usersLbl:SizeToContents()
		usersLbl:SetPos(5, 5)
		g1.title = usersLbl

		local userScroll, userList = GUI.CreateScrollPanel(panel, 5, 20, 160, g1ScrollH)
		g1.listScroll = userScroll
		g1.rowList = userList

		local addBtn = GUI.CreateButton(panel, GUI.T("users_add"), {
			disabled = true,
			onClick = function()
				local groupName = GUI.SelectedGroup
				if not groupName then return end
				local players = (GUI.State and GUI.State.players) or {}
				local options = {}
				local online = {}
				for i = 1, #players do
					local pl = players[i]
					online[string.upper(pl.id)] = true
					if pl.group ~= groupName then
						options[#options + 1] = {
							label = string.format("%s  |  %s", tostring(pl.name), tostring(pl.group)),
							value = function()
								GUI.SendAction("user_setgroup", { id = pl.id, group = groupName })
							end,
						}
					end
				end
				options[#options + 1] = { spacer = true }
				if GUI.Accounts then
					for i = 1, #GUI.Accounts do
						local acc = GUI.Accounts[i]
						if acc.group ~= groupName and not online[string.upper(acc.id)] then
							options[#options + 1] = {
								label = string.format("%s  |  %s", tostring(acc.name ~= "" and acc.name or acc.id), tostring(acc.group)),
								value = function()
									GUI.SendAction("user_setgroup", { id = acc.id, group = groupName })
								end,
							}
						end
					end
				end
				options[#options + 1] = { spacer = true }
				options[#options + 1] = {
					label = GUI.T("users_add_by_id"),
					value = function()
						Derma_StringRequest(
							GUI.T("users_add_by_id"),
							GUI.T("users_add_id_prompt"),
							"",
							function(val)
								val = string.Trim(val or "")
								if not isValidSteamID(val) then
									Derma_Message(GUI.T("users_invalid_id"), "XGUI NOTICE")
									return
								end
								GUI.SendAction("user_addid", { id = val, group = groupName })
							end
						)
					end,
				}
				GUI.OpenChoiceMenu(options, function(fn)
					if type(fn) == "function" then fn() end
				end, nil)
			end,
		})
		addBtn:SetPos(5, g1BtnY)
		addBtn:SetSize(80, 20)
		g1.addBtn = addBtn

		local changeBtn = GUI.CreateButton(panel, GUI.T("users_change"), {
			disabled = true,
			onClick = function()
				local selID = GUI.SelectedUserID
				if not selID then return end
				local groupName = GUI.SelectedGroup
				local options = {}
				for i = 1, #state.sortedNames do
					local targetGroup = state.sortedNames[i]
					if targetGroup ~= "user" and targetGroup ~= groupName then
						options[#options + 1] = {
							label = targetGroup,
							value = function()
								GUI.SendAction("user_setgroup", { id = selID, group = targetGroup })
							end,
						}
					end
				end
				options[#options + 1] = { spacer = true }
				options[#options + 1] = {
					label = GUI.T("users_remove"),
					value = function()
						GUI.SendAction("user_removeid", { id = selID })
					end,
				}
				GUI.OpenChoiceMenu(options, function(fn)
					if type(fn) == "function" then fn() end
				end, nil)
			end,
		})
		changeBtn:SetPos(85, g1BtnY)
		changeBtn:SetSize(80, 20)
		g1.changeBtn = changeBtn

		local teamLbl = GUI.CreateLabel(panel, GUI.T("users_team"), GUI.COLOR_TEXT, "DermaDefault")
		teamLbl:SizeToContents()
		teamLbl:SetPos(5, g1TeamLblY)

		local teamBox = GUI.CreateComboBox(panel)
		teamBox:SetPos(5, g1TeamBoxY)
		teamBox:SetSize(160, 20)
		teamBox:AddChoice("<None>")
		teamBox:SetText("<None>")
		teamBox:SetDisabled(true)

		local teamBtn = GUI.CreateButton(panel, GUI.T("users_manage_teams"), { style = "flat", disabled = true })
		teamBtn:SetPos(5, g1TeamBtnY)
		teamBtn:SetSize(160, 20)

		local permBtn = GUI.CreateButton(panel, GUI.T(GUI.PermOpen and "users_manage_perms_close" or "users_manage_perms"), {
			onClick = function()
				togglePerm()
			end,
		})
		permBtn:SetPos(5, g1PermY)
		permBtn:SetSize(160, 20)
		g1.permBtn = permBtn
		if hideTeam then
			if teamLbl.SetVisible then teamLbl:SetVisible(false) end
			if teamBox.SetVisible then teamBox:SetVisible(false) end
			if teamBtn.SetVisible then teamBtn:SetVisible(false) end
		end
	end

	-------------------------------------------------------------------------------
	-- G2: Manage Groups panel
	-------------------------------------------------------------------------------
	local function selectManageGroup(name)
		if not g2 then return end
		GUI.ManageSelected = name
		local selected = name and state.byName[name] or nil
		local isUserGroup = (name == "user")

		for groupName2, row in pairs(g2.rows) do
			if row.StyleOpts then row.StyleOpts.active = (groupName2 == name) end
		end

		if selected then
			g2.nameEntry:SetText(selected.name)
			local inherit = selected.inherit
			if not inherit or inherit == "" then inherit = "user" end
			g2.chosenInherit = inherit
			g2.inheritCombo:SetText(inherit)
			local canTarget = selected.can_target
			if not canTarget or canTarget == "" then canTarget = "*" end
			g2.canTargetEntry:SetText(canTarget)
			if g2.canTargetEntry.SetEditable then g2.canTargetEntry:SetEditable(not selected.can_target_locked) end
			if g2.canTargetEntry.SetTooltip then
				g2.canTargetEntry:SetTooltip(selected.can_target_locked and GUI.T("group_cantarget_locked") or "")
			end
			if g2.deleteBtn.StyleOpts then g2.deleteBtn.StyleOpts.disabled = isUserGroup end
			if g2.updateBtn.StyleOpts then g2.updateBtn.StyleOpts.disabled = isUserGroup end
		else
			g2.nameEntry:SetText("new_group")
			g2.chosenInherit = "user"
			g2.inheritCombo:SetText("user")
			g2.canTargetEntry:SetText("*")
			if g2.canTargetEntry.SetEditable then g2.canTargetEntry:SetEditable(true) end
			if g2.canTargetEntry.SetTooltip then g2.canTargetEntry:SetTooltip("") end
			if g2.deleteBtn.StyleOpts then g2.deleteBtn.StyleOpts.disabled = true end
			if g2.updateBtn.StyleOpts then g2.updateBtn.StyleOpts.disabled = true end
		end
	end

	local function refreshG2Choices()
		if not g2 then return end
		local sig = table.concat(state.sortedNames, "\n")
		if g2.choicesSig ~= sig then
			g2.choicesSig = sig
			g2.inheritCombo:Clear()
			for i = 1, #state.sortedNames do
				g2.inheritCombo:AddChoice(state.sortedNames[i])
			end
		end
		local inherit = g2.chosenInherit or "user"
		g2.inheritCombo:SetText(inherit)
	end

	local function refreshG2List(reselect)
		if not g2 then return end
		local listSig = table.concat(state.sortedNames, "\n")
		if g2.listSig ~= listSig then
			g2.listSig = listSig
			g2.rowList:Clear()
			g2.rows = {}
			for i = 1, #state.sortedNames do
				local groupName = state.sortedNames[i]
				local row = GUI.CreateButton(nil, groupName, {
					style = "row",
					active = (groupName == GUI.ManageSelected),
					alignLeft = true,
					font = "DermaDefault",
					onClick = function()
						if GUI.ManageSelected ~= groupName then
							selectManageGroup(groupName)
						end
					end,
				})
				row:SetTall(18)
				g2.rowList:Add(row)
				g2.rows[groupName] = row
			end
			g2.rowList:InvalidateLayout()
		else
			for groupName, row in pairs(g2.rows) do
				if row.StyleOpts then row.StyleOpts.active = (groupName == GUI.ManageSelected) end
			end
		end
		if reselect then
			if GUI.ManageSelected and state.byName[GUI.ManageSelected] then
				selectManageGroup(GUI.ManageSelected)
			else
				selectManageGroup(nil)
			end
		end
	end

	local function ensureG2Built()
		if g2 then return end
		local m = GUI.CreatePanel(clip, GUI.COLOR_PANEL)
		local g2H = math.max(150, math.min(200, clipH))
		m:SetPos(0, 0)
		m:SetSize(350, g2H)
		if m.SetVisible then m:SetVisible(false) end
		g2 = { panel = m, rows = {}, chosenInherit = "user", shown = false }

		local groupScroll, groupList = GUI.CreateScrollPanel(m, 5, 5, 130, math.max(60, g2H - 30))
		g2.listScroll = groupScroll
		g2.rowList = groupList

		local nameLbl = GUI.CreateLabel(m, GUI.T("users_group_name"), GUI.COLOR_TEXT, "DermaDefault")
		nameLbl:SizeToContents()
		nameLbl:SetPos(145, 10)

		local inheritLbl = GUI.CreateLabel(m, GUI.T("users_group_inherits"), GUI.COLOR_TEXT, "DermaDefault")
		inheritLbl:SizeToContents()
		inheritLbl:SetPos(145, 35)

		local canTargetLbl = GUI.CreateLabel(m, GUI.T("users_group_cantarget"), GUI.COLOR_TEXT, "DermaDefault")
		canTargetLbl:SizeToContents()
		canTargetLbl:SetPos(145, 60)

		local nameEntry = GUI.CreateTextEntry(m, "")
		nameEntry:SetPos(180, 5)
		nameEntry:SetSize(165, 20)
		nameEntry:SetText("new_group")
		g2.nameEntry = nameEntry

		local inheritCombo = GUI.CreateComboBox(m)
		inheritCombo:SetPos(215, 30)
		inheritCombo:SetSize(130, 20)
		inheritCombo:SetText("user")
		inheritCombo.OnSelect = function(self, index, value, dataArg)
			if value and value ~= "" then g2.chosenInherit = value end
		end
		g2.inheritCombo = inheritCombo

		local canTargetEntry = GUI.CreateTextEntry(m, "")
		canTargetEntry:SetPos(205, 55)
		canTargetEntry:SetSize(140, 20)
		canTargetEntry:SetText("*")
		g2.canTargetEntry = canTargetEntry

		local deleteBtn = GUI.CreateButton(m, GUI.T("group_delete"), {
			style = "flat",
			disabled = true,
			onClick = function()
				local groupName = GUI.ManageSelected
				if not groupName then return end
				local function doDelete()
					GUI.SendAction("group_remove", { name = groupName })
				end
				if groupName == "superadmin" or groupName == "admin" then
					Derma_Query(
						string.format(GUI.T("users_remove_warn"), groupName),
						"XGUI WARNING",
						GUI.T("yes"), doDelete,
						GUI.T("no"), function() end
					)
				else
					Derma_Query(
						string.format(GUI.T("users_delete_confirm"), groupName),
						"XGUI WARNING",
						GUI.T("yes"), doDelete,
						GUI.T("no"), function() end
					)
				end
			end,
		})
		deleteBtn:SetPos(5, g2H - 25)
		deleteBtn:SetSize(130, 20)
		g2.deleteBtn = deleteBtn

		local updateBtn = GUI.CreateButton(m, GUI.T("users_update"), {
			disabled = true,
			onClick = function()
				local oldName = GUI.ManageSelected
				local selected = oldName and state.byName[oldName] or nil
				if not selected then return end
				local newName = string.Trim(nameEntry:GetValue() or "")
				if newName == "" then newName = oldName end

				local oldInherit = selected.inherit or ""
				if oldInherit == "" then oldInherit = "user" end
				local newInherit = g2.chosenInherit or "user"
				if newInherit == "" then newInherit = "user" end

				local oldCanTarget = selected.can_target or ""
				if oldCanTarget == "*" then oldCanTarget = "" end
				local newCanTarget = string.Trim(canTargetEntry:GetValue() or "")
				if newCanTarget == "*" then newCanTarget = "" end

				local function applyChanges(targetName, inheritChanged, canTargetChanged)
					if inheritChanged then
						GUI.SendAction("group_setinherit", { group = targetName, inherit = newInherit })
					end
					if canTargetChanged then
						GUI.SendAction("group_setcantarget", { group = targetName, can_target = newCanTarget })
					end
				end

				if newName ~= oldName then
					if state.byName[newName] then
						Derma_Message(GUI.T("users_group_exists"), "XGUI NOTICE")
						return
					end
					local function doRename()
						GUI.SendAction("group_rename", { old = oldName, new = newName })
						GUI.ManageSelected = newName
						applyChanges(newName, newInherit ~= oldInherit, newCanTarget ~= oldCanTarget)
					end
					if oldName == "superadmin" or oldName == "admin" then
						Derma_Query(
							string.format(GUI.T("users_rename_warn"), oldName),
							"XGUI WARNING",
							GUI.T("yes"), doRename,
							GUI.T("no"), function() end
						)
					else
						doRename()
					end
				else
					local inheritChanged = newInherit ~= oldInherit
					local canTargetChanged = newCanTarget ~= oldCanTarget
					if inheritChanged or canTargetChanged then
						applyChanges(oldName, inheritChanged, canTargetChanged)
					end
				end
			end,
		})
		updateBtn:SetPos(140, g2H - 25)
		updateBtn:SetSize(100, 20)
		g2.updateBtn = updateBtn

		local newBtn = GUI.CreateButton(m, GUI.T("users_create_new"), {
			onClick = function()
				local groupName = string.Trim(nameEntry:GetValue() or "")
				if groupName == "" then groupName = "new_group" end
				if state.byName[groupName] then
					Derma_Message(GUI.T("users_group_exists"), "XGUI NOTICE")
					return
				end
				local canTarget = string.Trim(canTargetEntry:GetValue() or "")
				if canTarget == "*" then canTarget = "" end
				GUI.SendAction("group_add", {
					name = groupName,
					inherit = g2.chosenInherit or "user",
					can_target = canTarget,
				})
			end,
		})
		newBtn:SetPos(245, g2H - 25)
		newBtn:SetSize(100, 20)
		g2.newBtn = newBtn

		refreshG2Choices()
		refreshG2List(true)
	end

	-------------------------------------------------------------------------------
	-- G4: Access Management panel (Has access to:)
	-------------------------------------------------------------------------------
	local function rebuildAccessRows()
		if not g4 then return end
		g4.rows = {}
		g4.cats = {}
		g4.openCat = nil
		g4.rowList:Clear()

		local ownAllows = {}
		local accessDefs = (GUI.State and GUI.State.access) or {}
		local categories = {}
		local catOrder = {}
		local catPriority = {}
		local rawPriority = { Command = 1, Cvar = 2, Other = 3, XGUI = 4 }
		local function accessCatPriority(rawCat)
			if rawPriority[rawCat] then return rawPriority[rawCat] end
			if type(rawCat) == "string" and string.sub(rawCat, 1, 7) == "Cmds - " then return 1 end
			return 99
		end
		for i = 1, #accessDefs do
			local item = accessDefs[i]
			local rawCat = item.category
			if not rawCat or rawCat == "" then rawCat = "Other" end
			local cat = GUI.LocAccessCategory(rawCat)
			local priority = accessCatPriority(rawCat)
			if not categories[cat] then
				categories[cat] = {}
				catOrder[#catOrder + 1] = cat
				catPriority[cat] = priority
			else
				if priority < (catPriority[cat] or 99) then catPriority[cat] = priority end
			end
			categories[cat][#categories[cat] + 1] = item
		end
		table.sort(catOrder, function(a, b)
			local pa = catPriority[a] or 99
			local pb = catPriority[b] or 99
			if pa == pb then return string.lower(a) < string.lower(b) end
			return pa < pb
		end)

		local function openAccessMenu(groupName, access, ownStatus, inheritedStatus, inheritedFrom)
			local menu = DermaMenu()
			if ownStatus then
				menu:AddOption(GUI.T("access_revoke"), function()
					GUI.SendAction("group_revoke", { group = groupName, access = access })
				end)
			elseif inheritedStatus then
				menu:AddOption(GUI.T("access_grant_at", groupName), function()
					GUI.SendAction("group_allow", { group = groupName, access = access })
				end)
				menu:AddOption(GUI.T("access_revoke_from", inheritedFrom), function()
					GUI.SendAction("group_revoke", { group = inheritedFrom, access = access })
				end)
			else
				menu:AddOption(GUI.T("access_grant"), function()
					GUI.SendAction("group_allow", { group = groupName, access = access })
				end)
			end
			menu:Open()
		end

		local function localPlayerGroup()
			if not (LocalPlayer and IsValid(LocalPlayer())) then return nil end
			local lp = LocalPlayer()
			local sid = lp.SteamID and lp:SteamID() or nil
			if not sid then return nil end
			local players = (GUI.State and GUI.State.players) or {}
			for i = 1, #players do
				if players[i].id == sid then return players[i].group end
			end
			return nil
		end

		local function revokeAccess(groupName, access)
			local critical = access == "ulx groupallow" or access == "ulx groupdeny" or access == "ulx userallow" or access == "ulx userdeny" or access == "xgui_managegroups"
			if critical and groupName == localPlayerGroup() then
				local parent = state.byName[groupName] and state.byName[groupName].inherit
				local inherited = false
				if parent and parent ~= "" then
					inherited = GUI.CheckInheritedAccess(parent, access, state.byName)
				end
				if not inherited then
					Derma_Query(
						string.format(GUI.T("access_revoke_self_warning"), access),
						"XGUI WARNING",
						GUI.T("access_revoke"), function()
							GUI.SendAction("group_revoke", { group = groupName, access = access })
						end,
						GUI.T("no"), function() end
					)
					return
				end
			end
			GUI.SendAction("group_revoke", { group = groupName, access = access })
		end

		if catOrder[1] == nil then
			local empty = GUI.CreateLabel(nil, GUI.T("cmds_no_commands"), GUI.COLOR_TEXT_DIM)
			empty:SetTall(18)
			g4.rowList:Add(empty)
			g4.rowList:InvalidateLayout()
			return
		end

		-- Enforce a single open category (like XGUI's access_expandedcat)
		local initialOpenCat
		for c = 1, #catOrder do
			local catName = catOrder[c]
			if GUI.ExpandedCats[catName] == true and not initialOpenCat then
				initialOpenCat = catName
			elseif initialOpenCat then
				GUI.ExpandedCats[catName] = nil
			end
		end

		for c = 1, #catOrder do
			local catName = catOrder[c]
			local items = categories[catName]
			local cat = GUI.CreateCollapsibleCategory(g4.rowList, catName, {
				headerHeight = 18,
				rowHeight = 18,
				animTime = 0.2,
			})
			g4.cats[catName] = cat

			for j = 1, #items do
				local item = items[j]
				local access = item.name
				local row = GUI.CreateVGUI("DButton")
				row:SetTall(18)
				row:SetText("")
				local cnName = GUI.LocAccessName(access)
				local displayText = access
				if cnName and cnName ~= "" then displayText = access .. " · " .. cnName end
				local cnDesc = GUI.LocAccessDescription(item.description, access)
				row.LabelText = displayText
				if row.SetTooltip and cnDesc and cnDesc ~= "" then row:SetTooltip(cnDesc) end
				row.AccessName = access
				row._ownStatus = false
				row._inheritedStatus = false
				row._inheritedFrom = ""

				row.Paint = function(self, w, h)
					local hover = self:IsHovered()
					draw.RoundedBox(2, 0, 0, w, h, hover and GUI.COLOR_ACCENT_DIM or GUI.COLOR_PANEL_ALT)
					local boxSize = GUI.S(11)
					local bx = GUI.S(4)
					local by = math.floor((h - boxSize) / 2)
					local ownStatus = self._ownStatus
					local inheritedStatus = self._inheritedStatus
					local checked = ownStatus or inheritedStatus
					draw.RoundedBox(2, bx, by, boxSize, boxSize, checked and (ownStatus and GUI.COLOR_ACCENT or GUI.COLOR_ACCENT_DIM) or GUI.COLOR_BG)
					surface.SetDrawColor(GUI.COLOR_BORDER)
					surface.DrawOutlinedRect(bx, by, boxSize, boxSize, 1)
					if checked then
						draw.SimpleText("x", GUI.FontName("DermaDefaultBold"), bx + boxSize / 2, by + boxSize / 2, GUI.COLOR_TEXT, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
					end
					local color = GUI.COLOR_TEXT
					if inheritedStatus and not ownStatus then color = GUI.COLOR_TEXT_DIM end
					if not checked then color = GUI.COLOR_TEXT_DIM end
					draw.SimpleText(displayText, GUI.FontName("DermaDefault"), GUI.S(20), math.floor(h / 2), color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				end

				row.DoClick = function()
					local groupName = GUI.SelectedGroup
					if not groupName or not state.byName[groupName] then return end
					if row._ownStatus then
						revokeAccess(groupName, access)
					elseif row._inheritedStatus then
						-- inherited accesses are locked at child level, right click for options
						return
					else
						GUI.SendAction("group_allow", { group = groupName, access = access })
					end
				end
				row.OnMousePressed = function(self, code)
					if code == MOUSE_RIGHT then
						local groupName = GUI.SelectedGroup
						if groupName and state.byName[groupName] then
							openAccessMenu(groupName, access, row._ownStatus, row._inheritedStatus, row._inheritedFrom)
						end
						return true
					end
					self:DoClick()
					return true
				end

				cat:AddRow(row, 18)
				g4.rows[access] = row
			end

			cat.OnToggle = function(expanded)
				GUI.ExpandedCats[catName] = expanded or nil
				if expanded then
					local prev = g4.openCat
					if prev and prev ~= cat then
						g4.openCat = nil
						prev:SetExpanded(false, true)
						GUI.ExpandedCats[prev.Label] = nil
					end
					g4.openCat = cat
				elseif g4.openCat == cat then
					g4.openCat = nil
				end
			end

			local initiallyExpanded = (initialOpenCat == catName)
			if initiallyExpanded then
				g4.openCat = cat
				GUI.ExpandedCats[catName] = true
			end
			cat:SetExpanded(initiallyExpanded, false)
		end

		g4.rowList:InvalidateLayout()
	end

	local function refreshAccessStates()
		if not g4 then return end
		local groupData = GUI.SelectedGroup and state.byName[GUI.SelectedGroup] or nil
		local ownAllows = {}
		if groupData and groupData.allows then
			for i = 1, #groupData.allows do
				ownAllows[groupData.allows[i]] = true
			end
		end
		local inheritFrom = groupData and groupData.inherit or nil
		for access, row in pairs(g4.rows) do
			local ownStatus = ownAllows[access] == true
			local inheritedStatus, inheritedFrom = false, ""
			if not ownStatus and inheritFrom and inheritFrom ~= "" then
				inheritedStatus, inheritedFrom = GUI.CheckInheritedAccess(inheritFrom, access, state.byName)
			end
			row._ownStatus = ownStatus
			row._inheritedStatus = inheritedStatus
			row._inheritedFrom = inheritedFrom or ""
		end
	end

	local function accessSignature()
		local defs = (GUI.State and GUI.State.access) or {}
		local names = {}
		for i = 1, #defs do
			names[#names + 1] = tostring(defs[i].name or "") .. "|" .. tostring(defs[i].category or "") .. "|" .. tostring(defs[i].description or "")
		end
		table.sort(names)
		return table.concat(names, "\n")
	end

	local function ensureG4Built(forceRebuild)
		local sig = accessSignature()
		if g4 and g4.sig == sig and not forceRebuild then return end
		if not g4 then
			local panel = GUI.CreatePanel(clip, GUI.COLOR_PANEL)
			panel:SetPos(G4_X, 0)
			panel:SetSize(200, clipH)
			if panel.SetVisible then panel:SetVisible(false) end
			local hasLbl = GUI.CreateLabel(panel, GUI.T("access_has"), GUI.COLOR_TEXT, "DermaDefault")
			hasLbl:SizeToContents()
			hasLbl:SetPos(5, 5)
			local _, list = GUI.CreateScrollPanel(panel, 5, 20, 190, math.max(50, clipH - 25))
			g4 = { panel = panel, rowList = list, rows = {}, cats = {}, shown = false }
		end
		-- Rebuild category list contents for new access definitions
		if g4.rowList.Clear then g4.rowList:Clear() end
		g4.sig = sig
		rebuildAccessRows()
	end

	local function showG4(animate)
		if not canShowG4() then
			hideG4(animate)
			return
		end
		ensureG4Built(false)
		refreshAccessStates()
		if g4.shown then return end
		g4.shown = true
		if g4.panel.SetVisible then g4.panel:SetVisible(true) end
		if animate then
			GUI.AnimatePanel(g4.panel, { x = G4_HIDDEN_X, y = 0, alpha = 0 }, { x = G4_X, y = 0, alpha = 255 }, 0.22)
		else
			g4.panel:SetPos(G4_X, 0)
			if g4.panel.SetAlpha then g4.panel:SetAlpha(255) end
		end
	end

	togglePerm = function()
		GUI.PermOpen = not GUI.PermOpen
		ensureG1Built()
		if g1 and g1.permBtn then
			g1.permBtn.LabelText = GUI.T(GUI.PermOpen and "users_manage_perms_close" or "users_manage_perms")
		end
		if canShowG4() then
			showG4(true)
		else
			hideG4(true)
		end
	end

	-------------------------------------------------------------------------------
	-- Mode switching
	-------------------------------------------------------------------------------
	showMode = function(animate)
		local isUsers = GUI.GroupsMode == "users" and GUI.SelectedGroup ~= nil
		local isManage = GUI.GroupsMode == "manage"

		if isUsers then
			if g2 and g2.shown then
				if animate then
					GUI.AnimatePanel(g2.panel, { x = 0, y = 0, alpha = 255 }, { x = 0, y = -200, alpha = 0 }, 0.22, 0, function()
						if GUI.GroupsMode ~= "manage" and IsValid(g2.panel) and g2.panel.SetVisible then g2.panel:SetVisible(false) end
					end)
				else
					if g2.panel.SetVisible then g2.panel:SetVisible(false) end
					g2.panel:SetPos(0, 0)
					if g2.panel.SetAlpha then g2.panel:SetAlpha(255) end
				end
				g2.shown = false
			end

			ensureG1Built()
			refreshG1Users()
			if g1.permBtn then
				g1.permBtn.LabelText = GUI.T(GUI.PermOpen and "users_manage_perms_close" or "users_manage_perms")
			end
			if not g1.shown then
				g1.shown = true
				if g1.panel.SetVisible then g1.panel:SetVisible(true) end
				if animate then
					GUI.AnimatePanel(g1.panel, { x = 0, y = -335, alpha = 0 }, { x = 0, y = 0, alpha = 255 }, 0.22)
				else
					g1.panel:SetPos(0, 0)
					if g1.panel.SetAlpha then g1.panel:SetAlpha(255) end
				end
			end
			if canShowG4() then
				showG4(animate)
			else
				hideG4(animate)
			end

		elseif isManage then
			if g1 and g1.shown then
				if animate then
					GUI.AnimatePanel(g1.panel, { x = 0, y = 0, alpha = 255 }, { x = 0, y = -335, alpha = 0 }, 0.22, 0, function()
						if GUI.GroupsMode ~= "users" and IsValid(g1.panel) and g1.panel.SetVisible then g1.panel:SetVisible(false) end
					end)
				else
					if g1.panel.SetVisible then g1.panel:SetVisible(false) end
					g1.panel:SetPos(0, 0)
					if g1.panel.SetAlpha then g1.panel:SetAlpha(255) end
				end
				g1.shown = false
			end
			hideG4(animate)

			ensureG2Built()
			if not g2.shown then
				g2.shown = true
				refreshG2List(false)
				if GUI.ManageSelected and state.byName[GUI.ManageSelected] then
					selectManageGroup(GUI.ManageSelected)
				else
					refreshG2Choices()
				end
				if g2.panel.SetVisible then g2.panel:SetVisible(true) end
				if animate then
					GUI.AnimatePanel(g2.panel, { x = 0, y = -200, alpha = 0 }, { x = 0, y = 0, alpha = 255 }, 0.22)
				else
					g2.panel:SetPos(0, 0)
					if g2.panel.SetAlpha then g2.panel:SetAlpha(255) end
				end
			end

		else
			if g1 and g1.shown then
				if g1.panel.SetVisible then g1.panel:SetVisible(false) end
				g1.shown = false
			end
			if g2 and g2.shown then
				if g2.panel.SetVisible then g2.panel:SetVisible(false) end
				g2.shown = false
			end
			hideG4(false)
		end
	end

	local function enterMode(mode, groupName)
		local oldMode = GUI.GroupsMode
		local oldGroup = GUI.SelectedGroup
		if mode == "manage" then
			if oldMode == "manage" then
				combo:SetText(comboText())
				return
			end
			GUI.GroupsMode = "manage"
			GUI.SelectedGroup = nil
			GUI.SelectedUserID = nil
		elseif mode == "users" then
			if oldMode == "users" and oldGroup == groupName then
				combo:SetText(comboText())
				return
			end
			GUI.GroupsMode = "users"
			GUI.SelectedGroup = groupName
			if oldGroup ~= groupName or oldMode ~= "users" then
				GUI.SelectedUserID = nil
			end
		else
			GUI.GroupsMode = "none"
			GUI.SelectedGroup = nil
			GUI.SelectedUserID = nil
		end
		combo:SetText(comboText())
		showMode(oldMode ~= mode)
	end

	combo.OnSelect = function(self, index, value, dataArg)
		if value == manageLabel then
			enterMode("manage")
		elseif value == "--*" then
			-- Spacer marker: never a real group, just restore the current text.
			combo:SetText(comboText())
		elseif value and state.byName[value] then
			enterMode("users", value)
		else
			combo:SetText(comboText())
		end
	end

	-- Initial layout for restored state
	if GUI.GroupsMode == "users" and GUI.SelectedGroup then
		showMode(false)
	elseif GUI.GroupsMode == "manage" then
		showMode(false)
	else
		hideG4(false)
	end

	-------------------------------------------------------------------------------
	-- In-place refresh on data/accounts updates (never rebuilds the page)
	-------------------------------------------------------------------------------
	GUI.PageRefresh = function(kind, noticeKey)
		refreshStateTables()
		if combo and IsValid(combo) then
			populateCombo()
		end

		if kind == "reloaded" or noticeKey == "reloaded" then
			if g4 and g4.shown then ensureG4Built(true) end
		end

		if GUI.GroupsMode == "users" and GUI.SelectedGroup then
			if state.byName[GUI.SelectedGroup] then
				refreshG1Users()
			else
				-- Selected group disappeared
				GUI.GroupsMode = "none"
				GUI.SelectedGroup = nil
				GUI.PermOpen = false
				GUI.SelectedUserID = nil
				combo:SetText(comboText())
				showMode(false)
				return
			end
			if canShowG4() then
				if g4 and g4.shown then
					refreshAccessStates()
				else
					showG4(false)
				end
			else
				hideG4(false)
			end

		elseif GUI.GroupsMode == "manage" then
			if GUI.ManageSelected and not state.byName[GUI.ManageSelected] then
				GUI.ManageSelected = nil
			end
			if g2 and g2.shown then
				refreshG2List(false)
				refreshG2Choices()
				if GUI.ManageSelected and state.byName[GUI.ManageSelected] then
					selectManageGroup(GUI.ManageSelected)
				end
			end
		end
	end
end
