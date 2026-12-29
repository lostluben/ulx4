--[[
	ULX 4 GUI - Commands tab (XGUI-style Commands module)

	Matches classic ULX3 XGUI behavior:
		left command list (5,30,150,330) with single-open collapsible categories
		mask (160,30,425,330):
			- target player list (250 wide, slides in from the left)
			- arguments / execute panel (165-170 wide, slides in from the right
			  or from the left when there is no player argument)
	Selecting a command again deselects it and closes the panels (like XGUI).
	Everything updates in place; only the search filter rebuilds the left list.
]]

local GUI = ulx.GUI

GUI.CmdSearch = GUI.CmdSearch or ""
GUI.CmdScrollPos = GUI.CmdScrollPos or 0

function GUI.BuildCmdsTab(parent)
	if GUI.Commands == nil then
		GUI.RequestCommands()
		local loading = GUI.CreateLabel(parent, GUI.T("loading"), GUI.COLOR_TEXT_DIM, "DermaDefaultBold")
		loading:SizeToContents()
		loading:SetPos(10, 10)
		GUI.PageRefresh = function(kind)
			if GUI.Commands ~= nil then GUI.SelectTab("cmds") end
		end
		return
	end

	local commands = GUI.Commands or {}
	local pageW = parent:GetWide() / GUI.GetScale()
	local pageH = parent:GetTall() / GUI.GetScale()
	if not pageW or pageW <= 0 then pageW = 600 end
	if not pageH or pageH <= 0 then pageH = 368 end

	local function readSplitCookie(key, def)
		if cookie and cookie.GetString then
			local v = tonumber(cookie.GetString(key, ""))
			if v and v > 0 then return v end
		end
		return def
	end
	local function writeSplitCookie(key, value)
		if cookie and cookie.Set then
			cookie.Set(key, string.format("%.5f", value))
		end
	end

	local maskH = math.max(180, pageH - 38)
	local leftX = 5
	local splitW = 6
	local usableW = math.max(280, pageW - leftX * 2)
	local sidebarRatio = math.Clamp(readSplitCookie("ulx4_gui_split_sidebar", 0.255), 0.12, 0.60)
	local leftW = math.Clamp(math.floor(usableW * sidebarRatio), 90, math.max(90, usableW - 240 - splitW - 4))
	local sidebarSplitX = leftX + leftW + 2
	local maskX = sidebarSplitX + splitW + 2
	local maskW = math.max(180, pageW - maskX - leftX)
	local playerRatio = math.Clamp(readSplitCookie("ulx4_gui_split_players", 0.585), 0.2, 0.8)
	local function calcPlayerLayout()
		local minPlayer = math.min(90, math.max(60, math.floor(maskW * 0.35)))
		local minArgs = math.min(90, math.max(60, math.floor(maskW * 0.35)))
		local maxPlayer = math.max(minPlayer, maskW - minArgs - splitW)
		local pw = math.Clamp(math.floor(maskW * playerRatio), minPlayer, maxPlayer)
		return pw, pw + splitW, math.max(50, maskW - pw - splitW)
	end
	local playerW, argsXWithPlayers, argsWWithPlayers = calcPlayerLayout()

	local byName = {}
	local categories = {}
	local catOrder = {}
	for i = 1, #commands do
		local cmdType = commands[i]
		byName[string.lower(cmdType.name)] = cmdType
		local rawCat = cmdType.category
		if not rawCat or rawCat == "" then rawCat = GUI.T("cmds_uncategorized") end
		local cat = GUI.LocCategory(rawCat)
		if not categories[cat] then
			categories[cat] = {}
			catOrder[#catOrder + 1] = cat
		end
		categories[cat][#categories[cat] + 1] = cmdType
	end
	table.sort(catOrder, function(a, b) return string.lower(a) < string.lower(b) end)

	-- Keep related command pairs next to each other: "unX" follows "X",
	-- and "unXall"-style variants stay in the same family as X.
	local function commandTail(cmdType)
		local full = string.lower(tostring(cmdType.name or cmdType.cmd or ""))
		return full:match("^ulx%s+(.+)$") or full
	end
	local function sortCategoryCommands(items)
		if #items < 2 then return end
		local tails = {}
		for i = 1, #items do tails[i] = commandTail(items[i]) end
		local meta = {}
		for i = 1, #items do
			local tail = tails[i]
			local family, variant = tail, 0
			if tail:sub(1, 2) == "un" and #tail > 2 then
				local rest = tail:sub(3)
				local bestLen = 0
				for j = 1, #tails do
					local candidate = tails[j]
					if candidate ~= tail and #candidate >= 3 and #candidate <= #rest
						and rest:sub(1, #candidate) == candidate and #candidate > bestLen then
						bestLen = #candidate
					end
				end
				if bestLen > 0 then
					family = rest:sub(1, bestLen)
					variant = 1
				end
			end
			meta[items[i]] = { family = family, variant = variant, tail = tail }
		end
		table.sort(items, function(a, b)
			local ma, mb = meta[a], meta[b]
			if ma.family ~= mb.family then return ma.family < mb.family end
			if ma.variant ~= mb.variant then return ma.variant < mb.variant end
			return ma.tail < mb.tail
		end)
	end
	for _, items in pairs(categories) do
		sortCategoryCommands(items)
	end

	if GUI.SelectedCommand and not byName[string.lower(GUI.SelectedCommand)] then
		GUI.SelectedCommand = nil
		GUI.CmdSelectedPlayers = {}
		GUI.CmdArgValues = {}
	end
	local initialSelected = GUI.SelectedCommand and byName[string.lower(GUI.SelectedCommand)] or nil
	if initialSelected then
		local rawCat = initialSelected.category
		if not rawCat or rawCat == "" then rawCat = GUI.T("cmds_uncategorized") end
		GUI.ExpandedCmdCats[GUI.LocCategory(rawCat)] = true
	end

	local page = {
		cmdRows = {},
		cats = {},
		openCat = nil,
		selectedCmd = nil,
		playerRows = {},
		playerOrder = {},
		playerAnchor = nil,
		argEntries = {},
		playerShown = false,
		argsShown = false,
		argsLayoutHasPlayers = false,
		argsX = 0,
		currentHasPlayerParam = false,
		currentPlayerParam = nil,
	}

	local selectCommand
	local updateArgsVisibilityForSelection

	-------------------------------------------------------------------------------
	-- Right side: sliding player list and arguments panels (XGUI layout)
	-------------------------------------------------------------------------------
	local function hasPlayerParamFor(cmd)
		if not cmd then return false, nil end
		local params = cmd.params or {}
		for i = 1, #params do
			local p = params[i]
			if p.type == "player" or p.type == "players" then
				return true, p
			end
		end
		return false, nil
	end

	local mask = GUI.CreateVGUI("DPanel", parent)
	if mask.SetMouseInputEnabled then mask:SetMouseInputEnabled(true) end
	mask:SetPos(maskX, 30)
	mask:SetSize(maskW, maskH)
	mask.Paint = function() end

	local function createSlidingListPanel(parentPanel, headerTitleFunc)
		local outer = GUI.CreatePanel(parentPanel, GUI.COLOR_BG)
		outer._ulxNoDrag = true
		outer:SetPos(0, 0)
		outer:SetMouseInputEnabled(true)
		if headerTitleFunc then
			local header = GUI.CreateVGUI("DPanel", outer)
			if header.Dock then header:Dock(TOP) end
			header:SetTall(20)
			header.Paint = function(self, w, h)
				draw.RoundedBox(0, 0, 0, w, h, GUI.COLOR_HEADER)
				surface.SetDrawColor(GUI.COLOR_BORDER)
				surface.DrawOutlinedRect(0, 0, w, h, 1)
				local nameCol, groupCol = headerTitleFunc()
				local groupX = math.floor(w * 0.58)
				draw.SimpleText(nameCol, GUI.FontName("DermaDefaultBold"), GUI.S(6), math.floor(h / 2), GUI.COLOR_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				draw.SimpleText(groupCol, GUI.FontName("DermaDefaultBold"), groupX, math.floor(h / 2), GUI.COLOR_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
		end
		local scroll = vgui.Create("DScrollPanel", outer)
		scroll:Dock(FILL)
		scroll:DockMargin(2, 2, 2, 2)
		local list = vgui.Create("DListLayout")
		scroll:AddItem(list)
		list.PerformLayout = function(self)
			self:SizeToChildren(false, true)
			self:SetWide(scroll:GetWide() - (scroll.VBar and scroll.VBar.Enabled and GUI.S(16) or 0))
		end
		return outer, scroll, list
	end

	-- Target player list uses ULX3 XGUI's two columns (Name | Group)
	local playerPanel, playerScroll, pList = createSlidingListPanel(mask, function()
		return GUI.T("cmds_players_col_name"), GUI.T("cmds_players_col_group")
	end)
	playerPanel:SetSize(playerW, maskH)
	playerPanel:SetPos(0, 0)
	if playerPanel.SetVisible then playerPanel:SetVisible(false) end

	local argsPanel, argsScroll, argsList = createSlidingListPanel(mask)
	argsPanel:SetSize(maskW, maskH)
	argsPanel:SetPos(0, 0)
	if argsPanel.SetVisible then argsPanel:SetVisible(false) end

	-- Draggable divider between player list and args/execution panel
	local innerSplitter = GUI.CreateVGUI("DPanel", mask)
	innerSplitter._ulxNoDrag = true
	innerSplitter.SplitterKind = "players"
	innerSplitter:SetMouseInputEnabled(true)
	innerSplitter.Paint = function(self, w, h)
		local active = self.Dragging or self:IsHovered()
		draw.RoundedBox(2, math.floor(w / 2) - GUI.S(1), GUI.S(2), GUI.S(2), math.max(1, h - GUI.S(4)), active and GUI.COLOR_ACCENT or GUI.COLOR_BORDER)
	end
	innerSplitter:SetPos(playerW, 0)
	innerSplitter:SetSize(splitW, maskH)
	if innerSplitter.SetVisible then innerSplitter:SetVisible(false) end

	local function refreshInnerSplitter()
		playerW, argsXWithPlayers, argsWWithPlayers = calcPlayerLayout()
		innerSplitter:SetPos(playerW, 0)
		innerSplitter:SetSize(splitW, maskH)
		local showSplit = (page.currentHasPlayerParam == true) and (page.argsShown == true) and (page.argsLayoutHasPlayers == true)
		if innerSplitter.SetVisible then innerSplitter:SetVisible(showSplit) end
	end

	local function relayoutVisiblePanels()
		playerW, argsXWithPlayers, argsWWithPlayers = calcPlayerLayout()
		playerPanel:SetSize(playerW, maskH)
		innerSplitter:SetPos(playerW, 0)
		innerSplitter:SetSize(splitW, maskH)
		if page.currentHasPlayerParam then
			argsPanel:SetSize(argsWWithPlayers, maskH)
			if page.argsShown and page.argsLayoutHasPlayers then
				argsPanel:SetPos(argsXWithPlayers, 0)
			end
		else
			argsPanel:SetSize(maskW, maskH)
			if page.argsShown then argsPanel:SetPos(0, 0) end
		end
		local showSplit = (page.currentHasPlayerParam == true) and (page.argsShown == true) and (page.argsLayoutHasPlayers == true)
		if innerSplitter.SetVisible then innerSplitter:SetVisible(showSplit) end
		if playerPanel.InvalidateLayout then playerPanel:InvalidateLayout() end
		if argsPanel.InvalidateLayout then argsPanel:InvalidateLayout() end
	end

	local function maskBaseCursorX()
		local mx = (gui and gui.MouseX) and gui.MouseX() or 0
		local sx = 0
		if mask.LocalToScreen then
			local ok, lx = pcall(mask.LocalToScreen, mask, 0, 0)
			if ok then sx = tonumber(lx) or 0 end
		end
		return (mx - sx) / GUI.GetScale()
	end

	innerSplitter.OnMousePressed = function(self, code)
		if code ~= MOUSE_LEFT or not gui then return end
		self.Dragging = true
		self.DragGrab = maskBaseCursorX() - playerW
		if self.MouseCapture then self:MouseCapture(true) end
		return true
	end
	innerSplitter.OnMouseReleased = function(self, code)
		if self.Dragging then
			self.Dragging = false
			if self.MouseCapture then self:MouseCapture(false) end
			if maskW > 0 then writeSplitCookie("ulx4_gui_split_players", playerW / maskW) end
		end
	end
	innerSplitter.Think = function(self)
		if not self.Dragging or not gui then return end
		local cx = maskBaseCursorX()
		local newPw = math.floor(cx - (self.DragGrab or 0))
		local minPlayer = math.min(90, math.max(60, math.floor(maskW * 0.35)))
		local minArgs = math.min(90, math.max(60, math.floor(maskW * 0.35)))
		local maxPlayer = math.max(minPlayer, maskW - minArgs - splitW)
		newPw = math.Clamp(newPw, minPlayer, maxPlayer)
		if newPw ~= playerW then
			playerRatio = newPw / math.max(1, maskW)
			relayoutVisiblePanels()
		end
	end

	local function cancelPanelTweens(panel)
		for i = #GUI.ActiveTweens, 1, -1 do
			local a = GUI.ActiveTweens[i]
			if a.panel == panel and not a.hasHeight then table.remove(GUI.ActiveTweens, i) end
		end
	end

	local function showPanelSlide(panel, fromX, toX, animate)
		cancelPanelTweens(panel)
		if panel.SetVisible then panel:SetVisible(true) end
		if animate then
			GUI.AnimatePanel(panel, { x = fromX, y = 0, alpha = 0 }, { x = toX, y = 0, alpha = 255 }, 0.22)
		else
			panel:SetPos(toX, 0)
			if panel.SetAlpha then panel:SetAlpha(255) end
		end
	end

	local function hidePanelSlide(panel, fromX, toX, animate)
		if not IsValid(panel) then return end
		cancelPanelTweens(panel)
		if animate then
			GUI.AnimatePanel(panel, { x = fromX, y = 0, alpha = 255 }, { x = toX, y = 0, alpha = 0 }, 0.22, 0, function()
				if panel.SetVisible then panel:SetVisible(false) end
			end)
		else
			if panel.SetVisible then panel:SetVisible(false) end
			panel:SetPos(toX, 0)
			if panel.SetAlpha then panel:SetAlpha(255) end
		end
	end

	local function showPlayerPanel(animate)
		playerPanel:SetSize(playerW, maskH)
		if page.playerShown then
			playerPanel:SetPos(0, 0)
			if playerPanel.SetAlpha then playerPanel:SetAlpha(255) end
			if playerPanel.SetVisible then playerPanel:SetVisible(true) end
			return
		end
		page.playerShown = true
		showPanelSlide(playerPanel, -250, 0, animate)
	end

	local function hidePlayerPanel(animate)
		if not page.playerShown then return end
		page.playerShown = false
		hidePanelSlide(playerPanel, 0, -250, animate)
	end

	local function showArgsPanel(cmd, hasPlayers, animate)
		local finalX, w
		if hasPlayers then
			finalX, w = argsXWithPlayers, argsWWithPlayers
		else
			finalX, w = 0, maskW
		end
		argsPanel:SetSize(w, maskH)
		page.argsLayoutHasPlayers = hasPlayers
		page.argsX = finalX
		if page.argsShown then
			argsPanel:SetPos(finalX, 0)
			if argsPanel.SetAlpha then argsPanel:SetAlpha(255) end
			if argsPanel.SetVisible then argsPanel:SetVisible(true) end
			refreshInnerSplitter()
			return
		end
		page.argsShown = true
		local fromX
		if hasPlayers then
			fromX = 80
		else
			fromX = -170
		end
		showPanelSlide(argsPanel, fromX, finalX, animate)
		refreshInnerSplitter()
	end

	local function hideArgsPanel(animate)
		if not page.argsShown then return end
		page.argsShown = false
		refreshInnerSplitter()
		local fromX = page.argsX or 0
		local toX
		if page.argsLayoutHasPlayers then
			toX = 80
		else
			toX = -170
		end
		hidePanelSlide(argsPanel, fromX, toX, animate)
	end

	local function argsHasSelection()
		for id, selected in pairs(GUI.CmdSelectedPlayers) do
			if selected then return true end
		end
		return false
	end

	updateArgsVisibilityForSelection = function(animate)
		local cmd = page.selectedCmd
		if not cmd or not page.currentHasPlayerParam then return end
		if argsHasSelection() then
			if not page.argsShown then
				showArgsPanel(cmd, true, animate ~= false)
			end
		elseif page.argsShown then
			hideArgsPanel(animate ~= false)
		end
	end

	local function isKeyDownClient(key)
		if key == nil or not input or not input.IsKeyDown then return false end
		local ok, down = pcall(input.IsKeyDown, key)
		return ok and down == true
	end
	
	local function isCtrlDown()
		return isKeyDownClient(KEY_LCONTROL) or isKeyDownClient(KEY_RCONTROL)
	end
	
	local function isShiftDown()
		return isKeyDownClient(KEY_LSHIFT) or isKeyDownClient(KEY_RSHIFT)
	end
	
	local function updatePlayerRowStates()
		for id, r in pairs(page.playerRows) do
			if r.StyleOpts then r.StyleOpts.active = GUI.CmdSelectedPlayers[id] == true end
		end
	end
	
	local function applyPlayerSelectionClick(pl, isMulti, shiftDown, ctrlDown)
		if not isMulti then
			GUI.CmdSelectedPlayers = { [pl.id] = true }
			page.playerAnchor = pl.id
		elseif shiftDown and page.playerAnchor then
			local fromIdx, toIdx
			for idx = 1, #page.playerOrder do
				local id = page.playerOrder[idx]
				if id == page.playerAnchor then fromIdx = idx end
				if id == pl.id then toIdx = idx end
			end
			if fromIdx and toIdx then
				if not ctrlDown then GUI.CmdSelectedPlayers = {} end
				local a, b = math.min(fromIdx, toIdx), math.max(fromIdx, toIdx)
				for idx = a, b do
					GUI.CmdSelectedPlayers[page.playerOrder[idx]] = true
				end
			else
				if not ctrlDown then GUI.CmdSelectedPlayers = {} end
				GUI.CmdSelectedPlayers[pl.id] = true
				page.playerAnchor = pl.id
			end
		elseif ctrlDown then
			-- Ctrl+Click toggles this player in multi-select mode
			local newVal = not GUI.CmdSelectedPlayers[pl.id]
			GUI.CmdSelectedPlayers[pl.id] = newVal or nil
			if newVal then page.playerAnchor = pl.id end
		else
			-- Plain click replaces the selection (like GMod DListView)
			GUI.CmdSelectedPlayers = { [pl.id] = true }
			page.playerAnchor = pl.id
		end
		updatePlayerRowStates()
		updateArgsVisibilityForSelection(true)
	end
	
	local function dragSelectPlayer(pl, isMulti)
		if not isMulti then return end
		if not (input and input.IsMouseDown) then return end
		local ok, down = pcall(input.IsMouseDown, MOUSE_LEFT)
		if not ok or not down then return end
		if GUI.CmdSelectedPlayers[pl.id] then return end
		GUI.CmdSelectedPlayers[pl.id] = true
		updatePlayerRowStates()
		updateArgsVisibilityForSelection(true)
	end
	
	local function targetInfoForStatePlayer(pl)
		local ucl = ulx and ulx.UCL
		local group = pl.group
		if (not group or group == "") and ucl then group = ucl.ACCESS_ALL end
		local isCaller = pl.is_viewer == true
		if pl.is_viewer == nil then
			local lp = LocalPlayer and LocalPlayer() or nil
			if IsValid(lp) then
				local sid = lp.SteamID and lp:SteamID() or nil
				if sid and sid ~= "" and tostring(pl.id) == tostring(sid) then isCaller = true end
			end
		end
		return {
			group = group,
			nick = tostring(pl.name or ""),
			ids = { tostring(pl.id or "") },
			isCaller = isCaller,
		}
	end

	local function targetPatternBlocksStatePlayer(pattern, pl)
		if type(pattern) ~= "string" or pattern == "" then return false end
		local ucl = ulx and ulx.UCL
		if ucl and ucl.PatternBlocksInfo then
			return ucl.PatternBlocksInfo(pattern, targetInfoForStatePlayer(pl)) == true
		end
		return false
	end

	-- ULX3 calculateValidPlayers: hide targets excluded by the selected command's
	-- target/access-tag restriction or by the caller's group can_target.
	local function filterTargetPlayers(allPlayers, playerParam)
		if type(allPlayers) ~= "table" then return {} end
		if type(playerParam) ~= "table" then return allPlayers end
		local ignoreCanTarget = playerParam.ignoreCanTarget == true
		local restriction = type(playerParam.restriction) == "string" and playerParam.restriction or nil
		if restriction and restriction ~= "" then
			if restriction:sub(1, 1) == "$" then
				ignoreCanTarget = true
				restriction = restriction:sub(2)
			end
			if restriction == "*" or restriction == "" then restriction = nil end
		else
			restriction = nil
		end
		local targetPattern = type(playerParam.target) == "string" and playerParam.target ~= "" and playerParam.target or nil
		local out = {}
		for i = 1, #allPlayers do
			local pl = allPlayers[i]
			local allowed = true
			if not ignoreCanTarget and pl.can_target_blocked then allowed = false end
			if allowed and targetPattern and targetPatternBlocksStatePlayer(targetPattern, pl) then allowed = false end
			if allowed and restriction and targetPatternBlocksStatePlayer(restriction, pl) then allowed = false end
			if allowed then out[#out + 1] = pl end
		end
		return out
	end

	local function buildPlayerRows(cmd, playerParam, force)
		local allPlayers = (GUI.State and GUI.State.players) or {}
		local players = filterTargetPlayers(allPlayers, playerParam)
		local valid = {}
		local sigParts = {}
		for i = 1, #players do
			valid[players[i].id] = true
			sigParts[#sigParts + 1] = tostring(players[i].id) .. ":" .. tostring(players[i].name) .. ":" .. tostring(players[i].group)
		end
		local sig = table.concat(sigParts, "|")
		local isMulti = playerParam.type == "players"
		for id in pairs(GUI.CmdSelectedPlayers) do
			if not valid[id] then GUI.CmdSelectedPlayers[id] = nil end
		end
		if not isMulti then
			local keepID
			for i = 1, #players do
				local id = players[i].id
				if GUI.CmdSelectedPlayers[id] then
					if keepID then
						GUI.CmdSelectedPlayers[id] = nil
					else
						keepID = id
					end
				end
			end
		end
		if page.playerAnchor and not valid[page.playerAnchor] then page.playerAnchor = nil end
	
		if not force and page.playersSig == sig and page.playerRowsBuilt then
			-- Only selection/validity might have changed; update styles in place
			updatePlayerRowStates()
			return
		end
		page.playersSig = sig
		page.playerRowsBuilt = true
	
		pList:Clear()
		page.playerRows = {}
		page.playerOrder = {}
		if force then page.playerAnchor = nil end
		for i = 1, #players do
			local pl = players[i]
			page.playerOrder[#page.playerOrder + 1] = pl.id
			local row = GUI.CreateButton(nil, tostring(pl.name), {
				style = "row",
				alignLeft = true,
				font = "DermaDefault",
				active = GUI.CmdSelectedPlayers[pl.id] == true,
				onClick = function()
					applyPlayerSelectionClick(pl, isMulti, isShiftDown(), isCtrlDown())
				end,
			})
			-- Select on press (like DListView) so drag-select works; DoClick is
			-- neutralized to avoid selecting twice on mouse release.
			row.OnMousePressed = function(self, code)
				if code == MOUSE_LEFT then
					applyPlayerSelectionClick(pl, isMulti, isShiftDown(), isCtrlDown())
					return true
				end
				return false
			end
			row.DoClick = function() end
			row.OnCursorMoved = function()
				dragSelectPlayer(pl, isMulti)
			end
			row:SetTall(18)
			row.PlayerID = pl.id
			row.NameText = tostring(pl.name)
			row.GroupText = tostring(pl.group or "")
			row.Paint = function(self, w, h)
				local opts = self.StyleOpts or {}
				local disabled = opts.disabled
				local hover = self:IsHovered() and not disabled
				local active = GUI.CmdSelectedPlayers[self.PlayerID] == true
				local bg
				if disabled then
					bg = GUI.COLOR_PANEL
				elseif active then
					bg = hover and GUI.COLOR_ACCENT_HOVER or GUI.COLOR_ACCENT
				else
					bg = hover and GUI.COLOR_ACCENT_DIM or GUI.COLOR_PANEL_ALT
				end
				draw.RoundedBox(3, 0, 0, w, h, bg)
				surface.SetDrawColor(GUI.COLOR_BORDER)
				surface.DrawOutlinedRect(0, 0, w, h, 1)
				local textColor = active and GUI.COLOR_WHITE or (disabled and GUI.COLOR_TEXT_DIM or GUI.COLOR_TEXT)
				local groupColor = active and GUI.COLOR_WHITE or GUI.COLOR_TEXT_DIM
				local groupX = math.floor(w * 0.58)
				draw.SimpleText(self.NameText or self.LabelText or "", GUI.FontName("DermaDefault"), GUI.S(8), math.floor(h / 2), textColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				draw.SimpleText(self.GroupText or "", GUI.FontName("DermaDefault"), groupX, math.floor(h / 2), groupColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
			if row.SetTooltip then row:SetTooltip(string.format("%s  |  %s", tostring(pl.name), tostring(pl.group))) end
			page.playerRows[pl.id] = row
			pList:Add(row)
		end
		pList:InvalidateLayout()
	end

	local executeCommand
	executeCommand = function(invokedName)
		local cmd = page.selectedCmd
		if not cmd then return end
		local params = cmd.params or {}
		local argv = {}

		if page.currentHasPlayerParam then
			local players = (GUI.State and GUI.State.players) or {}
			local tokens = {}
			for i = 1, #players do
				local pl = players[i]
				if GUI.CmdSelectedPlayers[pl.id] then
					tokens[#tokens + 1] = "#" .. tostring(pl.id)
				end
			end
			if #tokens == 0 and not (page.currentPlayerParam and page.currentPlayerParam.optional) then
				GUI.DisplayNotice("error", GUI.T("cmds_target_required"))
				return
			end
			for i = 1, #tokens do argv[#argv + 1] = tokens[i] end
		end

		for i = 1, #params do
			local param = params[i]
			if param.type ~= "player" and param.type ~= "players" then
				local entry = page.argEntries[i]
				local value = string.Trim(entry and entry:GetValue() or "")
				if value ~= "" then
					argv[#argv + 1] = value
				end
			end
		end

		GUI.SendAction("run_command", { name = invokedName, argv = argv })
	end

	local function buildArgsList(cmd)
		argsList:Clear()
		page.argEntries = {}
		local cmdKey = string.lower(tostring(cmd.name or ""))
		local storedValues = GUI.CmdArgValues[cmdKey]
		local function storeArgValue(idx, val)
			if type(GUI.CmdArgValues[cmdKey]) ~= "table" then
				GUI.CmdArgValues[cmdKey] = {}
			end
			GUI.CmdArgValues[cmdKey][idx] = tostring(val or "")
		end
		local params = cmd.params or {}
		for i = 1, #params do
			local param = params[i]
			if param.type ~= "player" and param.type ~= "players" then
				local row = GUI.CreateVGUI("DPanel")
				row:SetTall(40)
				row.Paint = function() end

				local defaultText = param.default or ""
				local hintText = GUI.LocHint(param.hint or "")
				local fallbackType = GUI.T("param_type_" .. tostring(param.type))
				local labelText = hintText ~= "" and hintText or fallbackType
				if param.optional then labelText = labelText .. " " .. GUI.T("cmds_optional") end

				local lbl = GUI.CreateLabel(row, labelText, GUI.COLOR_TEXT_DIM, "DermaDefault")
				lbl:SizeToContents()

				local inputHint = hintText ~= "" and hintText or fallbackType
				local choices = param.completes
				local hasChoices = type(choices) == "table" and #choices > 0
				local restricted = param.restrictToCompletes == true
				local isCombo = param.type == "string" and (hasChoices or restricted)
				local entry
				if isCombo then
					-- Classic XGUI StringArg behaviour: completes + restrictToCompletes is a
					-- fixed dropdown; plain completes is an editable dropdown (free typing).
					entry = GUI.CreateComboBox(row, {
						editable = not restricted,
						placeholder = inputHint,
					})
					if hasChoices then
						for ci = 1, #choices do
							local choice = choices[ci]
							if type(choice) == "string" and choice ~= "" and choice ~= "--*" then
								entry:AddChoice(choice)
							end
						end
					end
				else
					entry = GUI.CreateTextEntry(row, inputHint)
				end

				-- Restore content typed before the panel was closed/rebuilt. Switching
				-- commands clears the cache, so only reopening keeps the execution bar.
				local initialText = defaultText
				if storedValues and storedValues[i] ~= nil then
					initialText = tostring(storedValues[i])
				end
				if initialText ~= "" then entry:SetText(initialText) end

				if not isCombo then
					entry.OnChange = function(self)
						storeArgValue(i, self:GetText())
					end
				else
					if entry.TextEntry then
						entry.TextEntry.OnChange = function(self)
							storeArgValue(i, self:GetText())
						end
					end
					local baseOnSelect = entry.OnSelect
					entry.OnSelect = function(self, index, value, data)
						storeArgValue(i, value ~= nil and value or self:GetValue())
						if baseOnSelect then baseOnSelect(self, index, value, data) end
					end
				end

				row.PerformLayout = function(self, w, h)
					local baseW = (tonumber(w) or 0) / GUI.GetScale()
					lbl:SetPos(2, 1)
					entry:SetPos(2, 19)
					entry:SetSize(math.max(40, baseW - 4), 19)
				end
				row:InvalidateLayout()
				argsList:Add(row)
				page.argEntries[i] = entry
			end
		end

		local runLabel = cmd.cmd or cmd.name
		local runBtn = GUI.CreateButton(nil, runLabel, {
			onClick = function()
				executeCommand(cmd.name)
			end,
		})
		runBtn:SetTall(20)
		argsList:Add(runBtn)

		if cmd.opposite and cmd.opposite ~= "" then
			local oppBtn = GUI.CreateButton(nil, cmd.opposite, {
				onClick = function()
					executeCommand(cmd.opposite)
				end,
			})
			oppBtn:SetTall(20)
			argsList:Add(oppBtn)
		end

		local helpText = GUI.LocCommandHelp(cmd)
		if helpText and helpText ~= "" then
			local helpLbl = GUI.CreateLabel(nil, helpText, GUI.COLOR_TEXT_DIM, "DermaDefault")
			helpLbl:SetTall(20)
			argsList:Add(helpLbl)
		end

		argsList:InvalidateLayout()
	end

	-------------------------------------------------------------------------------
	-- Left command list (x=5, y=30, w=150, h=maskH) + search box above
	-------------------------------------------------------------------------------
	local hintLabel
	local function updateHint()
		if not IsValid(hintLabel) then return end
		if hintLabel.SetVisible then hintLabel:SetVisible(page.selectedCmd == nil) end
	end

	local function updateCmdRowStates()
		for name, row in pairs(page.cmdRows) do
			if row.StyleOpts then
				row.StyleOpts.active = (GUI.SelectedCommand ~= nil and string.lower(GUI.SelectedCommand) == name)
			end
		end
	end

	local function applyCommandSelection(cmd, animate)
		page.selectedCmd = cmd
		if cmd then
			-- Expand the command's category (single open, animated like XGUI)
			local rawCat = cmd.category
			if not rawCat or rawCat == "" then rawCat = GUI.T("cmds_uncategorized") end
			local catName = GUI.LocCategory(rawCat)
			local cat = page.cats[catName]
			if cat and not cat.Expanded then
				cat:SetExpanded(true, animate ~= false)
			end

			local hasPlayers, playerParam = hasPlayerParamFor(cmd)
			page.currentHasPlayerParam = hasPlayers
			page.currentPlayerParam = playerParam

			buildArgsList(cmd)

			if hasPlayers then
				buildPlayerRows(cmd, playerParam, true)
				showPlayerPanel(animate ~= false)
				if argsHasSelection() then
					showArgsPanel(cmd, true, animate ~= false)
				elseif page.argsShown then
					hideArgsPanel(animate ~= false)
				end
			else
				pList:Clear()
				page.playerRows = {}
				page.playerOrder = {}
				page.playerAnchor = nil
				hidePlayerPanel(animate ~= false)
				showArgsPanel(cmd, false, animate ~= false)
			end
		else
			page.currentHasPlayerParam = false
			page.currentPlayerParam = nil
			page.argEntries = {}
			argsList:Clear()
			pList:Clear()
			page.playerRows = {}
			page.playerOrder = {}
			page.playerAnchor = nil
			hidePlayerPanel(animate ~= false)
			hideArgsPanel(animate ~= false)
		end
		updateHint()
	end

	selectCommand = function(cmd)
		if not cmd then return end
		if GUI.SelectedCommand and string.lower(GUI.SelectedCommand) == string.lower(cmd.name) then
			-- Clicking the selected command again deselects it and closes panels
			GUI.SelectedCommand = nil
			GUI.CmdArgValues = {}
			updateCmdRowStates()
			applyCommandSelection(nil, true)
			return
		end
		GUI.SelectedCommand = cmd.name
		GUI.CmdArgValues = {}
		updateCmdRowStates()
		applyCommandSelection(cmd, true)
	end

	local function makeCmdRow(cmd)
		local row = GUI.CreateButton(nil, GUI.LocCommandTitle(cmd), {
			style = "row",
			alignLeft = true,
			font = "DermaDefault",
			active = (GUI.SelectedCommand ~= nil and string.lower(GUI.SelectedCommand) == string.lower(cmd.name)),
			onClick = function()
				selectCommand(cmd)
			end,
		})
		row:SetTall(17)
		row.CommandName = cmd.name
		page.cmdRows[string.lower(cmd.name)] = row
		return row
	end

	local searchEntry = GUI.CreateTextEntry(parent, GUI.T("cmds_search"))
	searchEntry:SetPos(leftX, 5)
	searchEntry:SetSize(leftW, 20)
	searchEntry:SetText(GUI.CmdSearch or "")

	local leftScroll, cmdList = GUI.CreateScrollPanel(parent, leftX, 30, leftW, maskH)
	local leftPanel = leftScroll:GetParent()

	local function getLeftVBar()
		if not IsValid(leftScroll) then return nil end
		if leftScroll.GetVBar then
			local ok, bar = pcall(leftScroll.GetVBar, leftScroll)
			if ok and bar then return bar end
		end
		return leftScroll.VBar
	end

	local function readLeftScroll()
		local bar = getLeftVBar()
		if not bar then return nil end
		if bar.GetScroll then
			local ok, pos = pcall(bar.GetScroll, bar)
			if ok and tonumber(pos) then return tonumber(pos) end
		end
		local raw = bar.scroll or bar.Scroll
		if tonumber(raw) then return tonumber(raw) end
		return nil
	end

	local function writeLeftScroll(pos)
		local bar = getLeftVBar()
		if not bar or not pos or pos <= 0 then return end
		if bar.SetScroll then pcall(bar.SetScroll, bar, pos) end
	end

	GUI.PageClose = function()
		local pos = readLeftScroll()
		if pos ~= nil then GUI.CmdScrollPos = pos end
	end

	-- Draggable divider between command list (sidebar) and workspace
	local sideSplitter = GUI.CreateVGUI("DPanel", parent)
	sideSplitter._ulxNoDrag = true
	sideSplitter.SplitterKind = "sidebar"
	sideSplitter:SetZPos(5)
	sideSplitter:SetMouseInputEnabled(true)
	sideSplitter.Paint = function(self, w, h)
		local active = self.Dragging or self:IsHovered()
		draw.RoundedBox(2, math.floor(w / 2) - GUI.S(1), GUI.S(2), GUI.S(2), math.max(1, h - GUI.S(4)), active and GUI.COLOR_ACCENT or GUI.COLOR_BORDER)
	end
	sideSplitter:SetPos(sidebarSplitX, 30)
	sideSplitter:SetSize(splitW, maskH)

	local function parentBaseCursorX()
		local mx = (gui and gui.MouseX) and gui.MouseX() or 0
		local sx = 0
		if parent.LocalToScreen then
			local ok, lx = pcall(parent.LocalToScreen, parent, 0, 0)
			if ok then sx = tonumber(lx) or 0 end
		end
		return (mx - sx) / GUI.GetScale()
	end

	sideSplitter.OnMousePressed = function(self, code)
		if code ~= MOUSE_LEFT or not gui then return end
		self.Dragging = true
		self.DragGrab = parentBaseCursorX() - sidebarSplitX
		if self.MouseCapture then self:MouseCapture(true) end
		return true
	end
	sideSplitter.OnMouseReleased = function(self, code)
		if self.Dragging then
			self.Dragging = false
			if self.MouseCapture then self:MouseCapture(false) end
			writeSplitCookie("ulx4_gui_split_sidebar", leftW / usableW)
		end
	end
	sideSplitter.Think = function(self)
		if not self.Dragging or not gui then return end
		local cx = parentBaseCursorX()
		local newSplitX = cx - (self.DragGrab or 0)
		local newLeftW = math.Clamp(math.floor(newSplitX - leftX - 2), 90, math.max(90, usableW - 240 - splitW - 4))
		if newLeftW == leftW then return end
		leftW = newLeftW
		sidebarRatio = leftW / usableW
		sidebarSplitX = leftX + leftW + 2
		maskX = sidebarSplitX + splitW + 2
		maskW = math.max(180, pageW - maskX - leftX)
		searchEntry:SetPos(leftX, 5)
		searchEntry:SetSize(leftW, 20)
		if leftPanel then
			leftPanel:SetPos(leftX, 30)
			leftPanel:SetSize(leftW, maskH)
			if leftPanel.InvalidateLayout then leftPanel:InvalidateLayout() end
		end
		sideSplitter:SetPos(sidebarSplitX, 30)
		mask:SetPos(maskX, 30)
		mask:SetSize(maskW, maskH)
		relayoutVisiblePanels()
		if mask.InvalidateLayout then mask:InvalidateLayout() end
	end

	local function rebuildLeft()
		cmdList:Clear()
		page.cmdRows = {}
		page.cats = {}
		page.openCat = nil
		local filter = string.lower(GUI.CmdSearch or "")
		local anyShown = false

		local function catMatchesFilter(cat, filterStr)
			if filterStr == "" then return true end
			if string.find(string.lower(cat), filterStr, 1, true) ~= nil then return true end
			return false
		end

		if filter ~= "" then
			for c = 1, #catOrder do
				local catName = catOrder[c]
				local catMatches = catMatchesFilter(catName, filter)
				local items = categories[catName]
				local matched = {}
				for i = 1, #items do
					local cmdType = items[i]
					local title = GUI.LocCommandTitle(cmdType)
					local helpText = GUI.LocCommandHelp(cmdType)
					local matches = catMatches
						or string.find(string.lower(tostring(cmdType.name or "")), filter, 1, true) ~= nil
						or string.find(string.lower(tostring(cmdType.cmd or "")), filter, 1, true) ~= nil
						or string.find(string.lower(tostring(title)), filter, 1, true) ~= nil
						or string.find(string.lower(tostring(helpText)), filter, 1, true) ~= nil
						or string.find(string.lower(tostring(cmdType.help or "")), filter, 1, true) ~= nil
					if matches then matched[#matched + 1] = cmdType end
				end
				if #matched > 0 then
					anyShown = true
					local cat = GUI.CreateCollapsibleCategory(cmdList, catName, {
						headerHeight = 18,
						rowHeight = 17,
						animTime = 0.18,
					})
					for i = 1, #matched do
						cat:AddRow(makeCmdRow(matched[i]), 17)
					end
					cat.OnToggle = function(expanded)
						GUI.ExpandedCmdCats[catName] = expanded or nil
					end
					page.cats[catName] = cat
					cat:SetExpanded(true, false)
				end
			end
		else
			-- Single-open categories (XGUI behavior)
			local initialOpenName
			for c = 1, #catOrder do
				local catName = catOrder[c]
				if GUI.ExpandedCmdCats[catName] == true and not initialOpenName then
					initialOpenName = catName
				end
			end
			for c = 1, #catOrder do
				local catName = catOrder[c]
				local items = categories[catName]
				anyShown = true
				local cat = GUI.CreateCollapsibleCategory(cmdList, catName, {
					headerHeight = 18,
					rowHeight = 17,
					animTime = 0.18,
				})
				for i = 1, #items do
					cat:AddRow(makeCmdRow(items[i]), 17)
				end
				cat.OnToggle = function(expanded)
					GUI.ExpandedCmdCats[catName] = expanded or nil
					if expanded then
						local prev = page.openCat
						if prev and prev ~= cat then
							page.openCat = nil
							prev:SetExpanded(false, true)
							GUI.ExpandedCmdCats[prev.Label] = nil
						end
						page.openCat = cat
					elseif page.openCat == cat then
						page.openCat = nil
					end
				end
				page.cats[catName] = cat
				local initExpanded = (initialOpenName == catName)
				if initExpanded then
					page.openCat = cat
					GUI.ExpandedCmdCats[catName] = true
				elseif GUI.ExpandedCmdCats[catName] == true then
					GUI.ExpandedCmdCats[catName] = nil
				end
				cat:SetExpanded(initExpanded, false)
			end
		end

		if not anyShown then
			local noCmd = GUI.CreateLabel(nil, GUI.T("cmds_no_commands"), GUI.COLOR_TEXT_DIM)
			noCmd:SetTall(18)
			cmdList:Add(noCmd)
		end
		updateCmdRowStates()
		cmdList:InvalidateLayout()
	end

	searchEntry.LastText = GUI.CmdSearch or ""
	searchEntry.Think = function(self)
		local text = self:GetText() or ""
		if text ~= self.LastText then
			self.LastText = text
			GUI.CmdSearch = text
			rebuildLeft()
		end
	end

	rebuildLeft()

	hintLabel = GUI.CreateLabel(mask, GUI.T("cmds_select_command"), GUI.COLOR_TEXT_DIM, "DermaDefault")
	hintLabel:SizeToContents()
	hintLabel:SetPos(5, 5)

	if initialSelected then
		-- Restore the persisted selection without resetting the execution bar or
		-- selected target players (matching ULX3 XGUI panel reuse).
		applyCommandSelection(initialSelected, false)
		updateArgsVisibilityForSelection(false)
	else
		updateHint()
	end

	local function restoreLeftScroll()
		local target = tonumber(GUI.CmdScrollPos) or 0
		if target <= 0 then return end
		local done = false
		local tries = 0
		local hookName = "ULX4_GUI_CmdScrollRestore"
		local function finish()
			done = true
			if hook and hook.Remove then hook.Remove("Think", hookName) end
		end
		local function tryApply()
			if done then return end
			if not IsValid(leftScroll) then
				finish()
				return
			end
			tries = tries + 1
			local bar = getLeftVBar()
			-- VBar.Enabled becomes true after the scroll panel performs its layout.
			if bar and (bar.Enabled == true or tries >= 20) then
				writeLeftScroll(target)
				finish()
			end
		end
		if hook and hook.Add then
			if hook.Remove then hook.Remove("Think", hookName) end
			hook.Add("Think", hookName, tryApply)
		end
		tryApply()
	end
	restoreLeftScroll()

	-------------------------------------------------------------------------------
	-- In-place refresh on data updates (never rebuilds the page)
	-------------------------------------------------------------------------------
	GUI.PageRefresh = function(kind, noticeKey)
		if kind == "commands" then
			-- New command list arrived (initial load / UCL reload): rebuild once
			GUI.SelectTab("cmds")
			return
		end
		if GUI.Commands == nil then
			if GUI.RequestCommands then GUI.RequestCommands() end
			return
		end
		-- Refresh displayed target player rows in place, keeping selection/scroll
		if page.selectedCmd and page.currentHasPlayerParam and page.playerShown then
			buildPlayerRows(page.selectedCmd, page.currentPlayerParam, false)
			updateArgsVisibilityForSelection(false)
		end
	end
end
