--[[
	ULX 4 GUI - Maps tab (XGUI-style Maps module)

	Layout follows classic ULX3 XGUI maps.lua:
		title (10,13), map list (5,30,175,310), map preview DImage (185,30,192,192),
		current map label (187,223), buttons at (185, 245/270/295/320),
		nextlevel combo (382,30,180), gamemode combo (70,340,110)

	Selecting a map updates the list/preview/buttons in place (no full refresh).
]]

local GUI = ulx.GUI

function GUI.BuildMapsTab(parent)
	if GUI.MapsData == nil then
		GUI.RequestMaps()
		local loading = GUI.CreateLabel(parent, GUI.T("maps_loading"), GUI.COLOR_TEXT_DIM, "DermaDefaultBold")
		loading:SizeToContents()
		loading:SetPos(10, 10)
		GUI.PageRefresh = function()
			if GUI.MapsData ~= nil then GUI.SelectTab("maps") end
		end
		return
	end

	local data = GUI.MapsData or {}
	local pageW = parent:GetWide() / GUI.GetScale()
	local pageH = parent:GetTall() / GUI.GetScale()
	if not pageW or pageW <= 0 then pageW = 600 end
	if not pageH or pageH <= 0 then pageH = 368 end

	-- Responsive columns so the page stays usable when the window is independent of UI scale
	local leftX, gap = 5, 8
	local listW = math.Clamp(math.floor(pageW * 0.29), 110, 175)
	local rightColW = math.Clamp(math.floor(pageW * 0.30), 130, 180)
	local rightX = math.max(leftX + listW + 70, pageW - rightColW - leftX)
	local centerX = leftX + listW + gap
	local centerW = math.max(60, math.min(192, rightX - centerX - gap))
	local previewSize = math.max(30, math.min(centerW, pageH - 166))
	local buttonStep = math.max(18, math.min(25, (pageH - 101 - previewSize) / 3))
	local maps = data.maps or {}
	local votemapList = data.votemaps or {}
	local votemapsSet = {}
	for i = 1, #votemapList do votemapsSet[votemapList[i]] = true end

	local canChange = data.can_change == true
	local listMaps = {}
	if canChange then
		listMaps = maps
	else
		for i = 1, #votemapList do listMaps[#listMaps + 1] = votemapList[i] end
	end

	local function mapInList(name)
		for i = 1, #listMaps do
			if listMaps[i] == name then return true end
		end
		return false
	end

	if GUI.SelectedMap and not mapInList(GUI.SelectedMap) then
		GUI.SelectedMap = nil
	end

	-- Title label (XGUI: x=10, y=13)
	local title = GUI.CreateLabel(parent, GUI.T(canChange and "maps_title_maps" or "maps_title_votemaps"), GUI.COLOR_TEXT, "DermaDefault")
	title:SizeToContents()
	title:SetPos(10, 13)

	-- Map list (XGUI: x=5, y=30, w=175, h=310)
	local _, mapList = GUI.CreateScrollPanel(parent, leftX, 30, listW, math.max(120, pageH - 58))
	local mapRows = {}
	local updateSelectionVisuals
	for i = 1, #listMaps do
		local mapName = listMaps[i]
		local isVotemap = votemapsSet[mapName]
		local row = GUI.CreateButton(nil, mapName, {
			style = "row",
			alignLeft = true,
			font = "DermaDefault",
			active = (GUI.SelectedMap == mapName),
			textColor = (GUI.SelectedMap == mapName or isVotemap) and GUI.COLOR_TEXT or GUI.COLOR_TEXT_DIM,
			onClick = function()
				if GUI.SelectedMap ~= mapName then
					GUI.SelectedMap = mapName
					if updateSelectionVisuals then updateSelectionVisuals() end
				end
			end,
		})
		row:SetTall(18)
		row.MapName = mapName
		row.IsVotemap = isVotemap
		mapRows[#mapRows + 1] = row
		mapList:Add(row)
	end
	if #listMaps == 0 then
		local empty = GUI.CreateLabel(nil, GUI.T("maps_empty"), GUI.COLOR_TEXT_DIM)
		empty:SetTall(18)
		mapList:Add(empty)
	end
	mapList:InvalidateLayout()

	-- Preview image (XGUI: DImage at 185, 30, 192x192)
	local disp = GUI.CreateVGUI("DImage", parent)
	disp._ulxNoDrag = true
	disp:SetPos(centerX, 30)
	disp:SetSize(previewSize, previewSize)

	-- Current map label (XGUI: 187, 223, w=192)
	local curLbl = GUI.CreateLabel(parent, GUI.SelectedMap or GUI.T("maps_no_map"), GUI.COLOR_TEXT, "DermaDefault")
	curLbl:SetPos(centerX, 30 + previewSize + 2)
	curLbl:SetWide(previewSize)

	local selValid = false

	local btnBaseY = 30 + previewSize + 23

	-- Vote button
	local voteBtn = GUI.CreateButton(parent, GUI.T("maps_vote"), {
		disabled = true,
		onClick = function()
			if not selValid or not GUI.SelectedMap then return end
			GUI.SendAction("run_command", { name = "ulx votemap", argv = { GUI.SelectedMap } })
		end,
	})
	voteBtn:SetPos(centerX, btnBaseY)
	voteBtn:SetSize(previewSize, 20)

	-- Server-wide vote button
	local svoteBtn = GUI.CreateButton(parent, GUI.T("maps_svote"), {
		disabled = true,
		onClick = function()
			if not selValid or not GUI.SelectedMap then return end
			GUI.SendAction("run_command", { name = "ulx votemap2", argv = { GUI.SelectedMap } })
		end,
	})
	svoteBtn:SetPos(centerX, btnBaseY + buttonStep)
	svoteBtn:SetSize(previewSize, 20)

	-- Force changelevel button
	local changeBtn = GUI.CreateButton(parent, GUI.T("maps_change"), {
		disabled = true,
		onClick = function()
			if not selValid or not canChange or not GUI.SelectedMap then return end
			local mapName = GUI.SelectedMap
			Derma_Query(
				string.format(GUI.T("maps_change_confirm"), mapName),
				"XGUI WARNING",
				GUI.T("maps_change_yes"), function()
					GUI.SendAction("change_map", { map = mapName, gamemode = GUI.SelectedGamemode or "" })
				end,
				GUI.T("maps_cancel"), function() end
			)
		end,
	})
	changeBtn:SetPos(centerX, btnBaseY + buttonStep * 2)
	changeBtn:SetSize(previewSize, 20)

	-- Veto button
	local vetoBtn = GUI.CreateButton(parent, GUI.T("maps_veto"), {
		onClick = function()
			GUI.SendAction("run_command", { name = "ulx veto", argv = {} })
		end,
	})
	vetoBtn:SetPos(centerX, btnBaseY + buttonStep * 3)
	vetoBtn:SetSize(previewSize, 20)

	local function updatePreview()
		local tex = "maps/thumb/noicon.png"
		if GUI.SelectedMap then
			local thumbPath = "maps/thumb/" .. GUI.SelectedMap .. ".png"
			if file and file.Exists and file.Exists(thumbPath, "GAME") then
				tex = thumbPath
			end
		end
		if disp.SetMaterial then disp:SetMaterial(Material(tex)) end
	end

	updateSelectionVisuals = function()
		selValid = GUI.SelectedMap ~= nil and mapInList(GUI.SelectedMap)
		for i = 1, #mapRows do
			local row = mapRows[i]
			local selected = (row.MapName == GUI.SelectedMap)
			if row.StyleOpts then
				row.StyleOpts.active = selected
				row.StyleOpts.textColor = (selected or row.IsVotemap) and GUI.COLOR_TEXT or GUI.COLOR_TEXT_DIM
			end
		end
		updatePreview()
		if curLbl and curLbl.SetText then curLbl:SetText(GUI.SelectedMap or GUI.T("maps_no_map")) end
		if voteBtn.StyleOpts then voteBtn.StyleOpts.disabled = not selValid end
		if svoteBtn.StyleOpts then svoteBtn.StyleOpts.disabled = not selValid end
		if changeBtn.StyleOpts then changeBtn.StyleOpts.disabled = (not selValid or not canChange) end
	end
	updateSelectionVisuals()

	-- Nextlevel cvar label + combo
	local nlLabel = GUI.CreateLabel(parent, GUI.T("maps_nextlevel"), GUI.COLOR_TEXT, "DermaDefault")
	nlLabel:SizeToContents()
	nlLabel:SetPos(rightX, 13)

	local notSpecified = GUI.T("maps_not_specified")
	local nlCombo = GUI.CreateComboBox(parent)
	nlCombo:SetPos(rightX, 30)
	nlCombo:SetSize(rightColW, 20)
	nlCombo:AddChoice(notSpecified)
	for i = 1, #maps do nlCombo:AddChoice(maps[i]) end
	local curNext = data.nextlevel or ""
	if curNext == "" then
		nlCombo:SetText(notSpecified)
	else
		nlCombo:SetText(curNext)
	end
	nlCombo:SetDisabled(not canChange)
	nlCombo.OnSelect = function(self, index, value, dataArg)
		GUI.SelectedNextlevel = value
		local chosen = value
		if chosen == notSpecified then chosen = "" end
		GUI.SendAction("set_nextlevel", { map = chosen })
	end

	-- Gamemode label + combo
	local footerY = pageH - 28
	local gmLabel = GUI.CreateLabel(parent, GUI.T("maps_gamemode"), GUI.COLOR_TEXT, "DermaDefault")
	gmLabel:SizeToContents()
	gmLabel:SetPos(leftX, footerY + 3)

	local defaultGm = GUI.T("maps_default_gamemode")
	local gmCombo = GUI.CreateComboBox(parent)
	local gmX = leftX + 65
	local gmW = math.max(80, math.min(110, pageW - gmX - leftX))
	gmCombo:SetPos(gmX, footerY)
	gmCombo:SetSize(gmW, 20)
	gmCombo:AddChoice(defaultGm)
	local gamemodes = data.gamemodes or {}
	for i = 1, #gamemodes do gmCombo:AddChoice(gamemodes[i]) end
	local currentGm = GUI.SelectedGamemode or ""
	if currentGm == "" then
		gmCombo:SetText(defaultGm)
	else
		gmCombo:SetText(currentGm)
	end
	gmCombo:SetDisabled(not canChange)
	gmCombo.OnSelect = function(self, index, value, dataArg)
		if value == defaultGm then
			GUI.SelectedGamemode = ""
		else
			GUI.SelectedGamemode = tostring(value or "")
		end
	end

	GUI.PageRefresh = function(kind)
		if kind == "maps" then
			GUI.SelectTab("maps")
		end
	end
end
