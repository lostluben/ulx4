--[[
	ULX 4 GUI - Bans tab (XGUI-style Bans module)

	Layout follows classic ULX3 XGUI bans.lua:
		search box (5,6,175), sort combo (185,6,150), Permabans toggle (355,6,95),
		Incomplete toggle (455,6,95), ban table (5,30,577,~305),
		Ban... (5,340,70), Freeze Ban... (80,340,95), info label, result count,
		page controls at bottom-right
]]

local GUI = ulx.GUI

GUI.BansIncompleteFilter = GUI.BansIncompleteFilter or 0

local function truncate(str, maxLen)
	str = tostring(str or "")
	if #str > maxLen then
		return str:sub(1, math.max(1, maxLen - 1)) .. "."
	end
	return str
end

local function isValidSteamID(id)
	if ulx4 and ulx4.util and ulx4.util.isValidSteamID then
		return ulx4.util.isValidSteamID(id)
	end
	return type(id) == "string" and id:match("^STEAM_[0-5]:[01]:%d+$") ~= nil
end

local SORT_KEYS = {
	"bans_sort_date",
	"bans_sort_name",
	"bans_sort_steamid",
	"bans_sort_admin",
	"bans_sort_reason",
	"bans_sort_unban",
	"bans_sort_length",
}

local COLS = {
	{ ratio = 0.22, key = "bans_col_name" },
	{ ratio = 0.20, key = "bans_col_steamid" },
	{ ratio = 0.16, key = "bans_col_admin" },
	{ ratio = 0.20, key = "bans_col_reason" },
	{ ratio = 0.12, key = "bans_col_unban" },
	{ ratio = 0.10, key = "bans_col_length" },
}

local function getColLayout(totalW)
	local out = {}
	local cursor = 0
	for i = 1, #COLS do
		local col = COLS[i]
		local w = math.floor(totalW * col.ratio)
		out[i] = { x = cursor + 4, w = math.max(20, w - 4), key = col.key }
		cursor = cursor + w
	end
	return out
end

function GUI.BuildBansTab(parent)
	if GUI.BansData == nil then
		GUI.RequestBans()
		local loading = GUI.CreateLabel(parent, GUI.T("bans_loading"), GUI.COLOR_TEXT_DIM, "DermaDefaultBold")
		loading:SizeToContents()
		loading:SetPos(10, 10)
		GUI.PageRefresh = function()
			if GUI.BansData ~= nil then GUI.SelectTab("bans") end
		end
		return
	end

	local data = GUI.BansData or {}
	if not data.can_manage then
		local denied = GUI.CreateLabel(parent, string.format(GUI.T("no_permission"), "xgui_managebans"), GUI.COLOR_ERR, "DermaDefaultBold")
		denied:SetSize(560, 24)
		denied:SetPos(10, 10)
		GUI.PageRefresh = function() end
		return
	end

	local players = (GUI.State and GUI.State.players) or {}
	local pageW = parent:GetWide() / GUI.GetScale()
	local pageH = parent:GetTall() / GUI.GetScale()
	if not pageW or pageW <= 0 then pageW = 600 end
	if not pageH or pageH <= 0 then pageH = 368 end
	local tableW = math.max(340, pageW - 23)
	local footerY = pageH - 28

	-------------------------------------------------------------------------------
	-- Ban window (shared by Ban... buttons and Edit Ban... context menu)
	-------------------------------------------------------------------------------
	local function showBanWindow(opts)
		opts = opts or {}
		local existing = opts.existing

		local frame = GUI.CreateVGUI("DFrame")
		frame:SetSize(300, 245)
		frame:Center()
		frame:SetTitle(GUI.T("bans_window_title"))
		frame:MakePopup()
		frame:SetDraggable(true)
		frame:SetSizable(false)
		frame:SetDeleteOnClose(true)

		local function addField(labelText, y, initial)
			local lbl = GUI.CreateLabel(frame, labelText, GUI.COLOR_TEXT, "DermaDefault")
			lbl:SizeToContents()
			lbl:SetPos(10, y)
			local entry = GUI.CreateTextEntry(frame, "")
			entry:SetPos(10, y + 16)
			entry:SetSize(280, 20)
			entry:SetText(initial or "")
			return entry
		end

		local initSteamID = opts.steamid or (existing and existing.steamID) or ""
		local initName = opts.name or (existing and existing.name) or ""
		local initMinutes = 0
		if existing then
			local unban = tonumber(existing.unban) or 0
			if unban > 0 then
				initMinutes = math.max(0, math.ceil((unban - os.time()) / 60))
			end
		end

		local steamEntry = addField(GUI.T("bans_window_steamid"), 32, initSteamID)
		local nameEntry = addField(GUI.T("bans_window_name"), 70, initName)
		local minutesEntry = addField(GUI.T("bans_window_length"), 108, tostring(initMinutes))
		local reasonEntry = addField(GUI.T("bans_window_reason"), 146, existing and existing.reason or "")

		local submit = GUI.CreateButton(frame, GUI.T(existing and "bans_window_update" or "bans_window_submit"), {
			onClick = function()
				local steamid = string.Trim(steamEntry:GetValue() or "")
				if not isValidSteamID(steamid) then
					Derma_Message(GUI.T("bans_invalid_steamid"), "XGUI NOTICE")
					return
				end
				local minutes = tonumber(string.Trim(minutesEntry:GetValue() or "")) or 0
				if minutes < 0 then minutes = 0 end
				GUI.SendAction(existing and "update_ban" or "add_ban", {
					steamid = steamid,
					minutes = minutes,
					reason = string.Trim(reasonEntry:GetValue() or ""),
					name = string.Trim(nameEntry:GetValue() or ""),
				})
				frame:Remove()
			end,
		})
		submit:SetPos(10, 208)
		submit:SetSize(120, 22)
	end

	-------------------------------------------------------------------------------
	-- Top controls (responsive so UI scale does not push them off-screen)
	-------------------------------------------------------------------------------
	local searchW = math.Clamp(math.floor(pageW * 0.26), 90, 160)
	local sortW = math.Clamp(math.floor(pageW * 0.24), 90, 140)
	local incompleteW = math.Clamp(math.floor(pageW * 0.20), 80, 115)
	local permaW = math.Clamp(math.floor(pageW * 0.18), 80, 100)
	local incompleteX = pageW - 5 - incompleteW
	local permaX = incompleteX - 4 - permaW
	local searchX = 5
	local sortX = searchX + searchW + 4
	if sortX + sortW > permaX - 4 then
		local availLeft = math.max(120, permaX - 4 - searchX - 8)
		searchW = math.max(55, math.floor(availLeft * 0.52))
		sortW = math.max(50, availLeft - searchW - 4)
		sortX = searchX + searchW + 4
	end

	local searchEntry = GUI.CreateTextEntry(parent, GUI.T("bans_search"))
	searchEntry:SetPos(searchX, 6)
	searchEntry:SetSize(searchW, 20)
	searchEntry:SetText(GUI.BansSearch or "")

	local sortNames = {}
	for i = 1, #SORT_KEYS do sortNames[i] = GUI.T(SORT_KEYS[i]) end

	local sortCombo = GUI.CreateComboBox(parent)
	sortCombo:SetPos(sortX, 6)
	sortCombo:SetSize(sortW, 20)
	for i = 1, #sortNames do sortCombo:AddChoice(sortNames[i]) end

	local function updateSortText()
		local name = sortNames[GUI.BansSort] or sortNames[1]
		sortCombo:SetText(GUI.T("bans_sort_prefix", name .. " " .. GUI.T(GUI.BansSortAsc and "bans_sort_asc" or "bans_sort_desc")))
	end

	local permaLabels = { "bans_permabans_show", "bans_permabans_hide", "bans_permabans_only" }
	local permaBtn
	local incompleteLabels = { "bans_incomplete_show", "bans_incomplete_hide", "bans_incomplete_only" }
	local incompleteBtn
	local refreshAll

	permaBtn = GUI.CreateButton(parent, GUI.T(permaLabels[GUI.BansPermaFilter + 1]), {
		style = "flat",
		onClick = function(self)
			GUI.BansPermaFilter = (GUI.BansPermaFilter + 1) % 3
			self.LabelText = GUI.T(permaLabels[GUI.BansPermaFilter + 1])
			GUI.BansPage = 1
			refreshAll()
		end,
	})
	permaBtn:SetPos(permaX, 6)
	permaBtn:SetSize(permaW, 20)

	incompleteBtn = GUI.CreateButton(parent, GUI.T(incompleteLabels[GUI.BansIncompleteFilter + 1]), {
		style = "flat",
		onClick = function(self)
			GUI.BansIncompleteFilter = (GUI.BansIncompleteFilter + 1) % 3
			self.LabelText = GUI.T(incompleteLabels[GUI.BansIncompleteFilter + 1])
			GUI.BansPage = 1
			refreshAll()
		end,
	})
	incompleteBtn:SetPos(incompleteX, 6)
	incompleteBtn:SetSize(incompleteW, 20)

	-------------------------------------------------------------------------------
	-- Table header + list
	-------------------------------------------------------------------------------
	local header = GUI.CreateVGUI("DPanel", parent)
	header._ulxNoDrag = true
	if header.SetMouseInputEnabled then header:SetMouseInputEnabled(false) end
	header:SetPos(5, 30)
	header:SetSize(tableW, 18)
	header.Paint = function(self, w, h)
		draw.RoundedBox(2, 0, 0, w, h, GUI.COLOR_HEADER)
		local cols = getColLayout(w)
		for i = 1, #cols do
			local col = cols[i]
			draw.SimpleText(GUI.T(col.key), GUI.FontName("DermaDefaultBold"), col.x, math.floor(h / 2), GUI.COLOR_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end

	local _, banList = GUI.CreateScrollPanel(parent, 5, 49, tableW, math.max(60, footerY - 51))

	-------------------------------------------------------------------------------
	-- Footer controls (y=340)
	-------------------------------------------------------------------------------
	local banBtn = GUI.CreateButton(parent, GUI.T("bans_ban"), {
		onClick = function()
			local menu = DermaMenu()
			for i = 1, #players do
				local pl = players[i]
				menu:AddOption(string.format("%s  |  %s", tostring(pl.name), tostring(pl.group)), function()
					showBanWindow({ steamid = pl.id, name = pl.name })
				end)
			end
			menu:AddSpacer()
			menu:AddOption(GUI.T("bans_ban_by_id"), function()
				showBanWindow({})
			end)
			menu:Open()
		end,
	})
	banBtn:SetPos(5, footerY)
	banBtn:SetSize(70, 20)

	local freezeBanBtn = GUI.CreateButton(parent, GUI.T("bans_freeze_ban"), {
		onClick = function()
			local menu = DermaMenu()
			for i = 1, #players do
				local pl = players[i]
				menu:AddOption(string.format("%s  |  %s", tostring(pl.name), tostring(pl.group)), function()
					showBanWindow({ steamid = pl.id, name = pl.name })
				end)
			end
			menu:AddSpacer()
			menu:AddOption(GUI.T("bans_ban_by_id"), function()
				showBanWindow({})
			end)
			menu:Open()
		end,
	})
	freezeBanBtn:SetPos(80, footerY)
	freezeBanBtn:SetSize(95, 20)

	local infoLbl = GUI.CreateLabel(parent, GUI.T("bans_info"), GUI.COLOR_TEXT_DIM, "DermaDefault")
	infoLbl:SizeToContents()
	infoLbl:SetPos(185, footerY + 4)
	if pageW < 540 and infoLbl.SetVisible then infoLbl:SetVisible(false) end

	local resultLabel = GUI.CreateLabel(parent, "", GUI.COLOR_TEXT, "DermaDefault")
	resultLabel:SizeToContents()
	resultLabel:SetPos(pageW - 130, footerY + 4)

	local pageLabel = GUI.CreateLabel(parent, "1/1", GUI.COLOR_TEXT, "DermaDefault")
	pageLabel:SizeToContents()
	pageLabel:SetPos(pageW - 70, footerY + 4)

	local prevBtn = GUI.CreateButton(parent, "<", {
		style = "flat",
		disabled = true,
		onClick = function()
			if GUI.BansPage > 1 then
				GUI.BansPage = GUI.BansPage - 1
				refreshAll()
			end
		end,
	})
	prevBtn:SetPos(pageW - 115, footerY)
	prevBtn:SetSize(20, 20)

	local nextBtn = GUI.CreateButton(parent, ">", {
		style = "flat",
		disabled = true,
		onClick = function()
			GUI.BansPage = GUI.BansPage + 1
			refreshAll()
		end,
	})
	nextBtn:SetPos(pageW - 33, footerY)
	nextBtn:SetSize(20, 20)

	-------------------------------------------------------------------------------
	-- Table building / filtering / sorting / pagination
	-------------------------------------------------------------------------------
	local function openRowMenu(ban)
		local menu = DermaMenu()
		menu:AddOption(GUI.T("bans_remove"), function()
			GUI.SendAction("remove_ban", { steamid = ban.steamID })
		end)
		menu:AddOption(GUI.T("bans_edit"), function()
			showBanWindow({ existing = ban })
		end)
		menu:Open()
	end

	local function formatLength(ban)
		local unban = tonumber(ban.unban) or 0
		if unban <= 0 then return GUI.T("bans_permanent") end
		local banTime = tonumber(ban.time) or 0
		local duration = math.max(0, unban - banTime)
		if ulx4 and ulx4.util and ulx4.util.secondsToStringTime then
			return ulx4.util.secondsToStringTime(duration)
		end
		return string.format("%d s", duration)
	end

	local function formatUnban(ban)
		local unban = tonumber(ban.unban) or 0
		if unban <= 0 then return GUI.T("bans_permanent") end
		return os.date("%Y-%m-%d %H:%M", unban)
	end

	local function sortValue(ban)
		local mode = GUI.BansSort
		if mode == 2 then return string.lower(tostring(ban.name ~= "" and ban.name or ban.steamID)) end
		if mode == 3 then return string.lower(tostring(ban.steamID)) end
		if mode == 4 then return string.lower(tostring(ban.admin or "")) end
		if mode == 5 then return string.lower(tostring(ban.reason or "")) end
		if mode == 6 then return tonumber(ban.unban) or 0 end
		if mode == 7 then
			local unban = tonumber(ban.unban) or 0
			if unban <= 0 then return math.huge end
			return unban - (tonumber(ban.time) or 0)
		end
		return tonumber(ban.time) or 0
	end

	refreshAll = function()
		updateSortText()

		local bans = (GUI.BansData or data).bans or {}
		local search = string.lower(string.Trim(GUI.BansSearch or ""))
		local filtered = {}

		for i = 1, #bans do
			local ban = bans[i]
			local unban = tonumber(ban.unban) or 0
			local banTime = tonumber(ban.time) or 0
			local incomplete = (tostring(ban.admin or "") == "" and tostring(ban.reason or "") == "" and banTime == 0)

			local keep = true
			if GUI.BansPermaFilter == 1 and unban > 0 then keep = false end
			if GUI.BansPermaFilter == 2 and unban <= 0 then keep = false end
			if GUI.BansIncompleteFilter == 1 and incomplete then keep = false end
			if GUI.BansIncompleteFilter == 2 and not incomplete then keep = false end

			if keep and search ~= "" then
				local hay = string.lower(tostring(ban.name or "") .. " " .. tostring(ban.steamID or "") .. " " .. tostring(ban.admin or "") .. " " .. tostring(ban.reason or ""))
				if not string.find(hay, search, 1, true) then keep = false end
			end

			if keep then filtered[#filtered + 1] = ban end
		end

		table.sort(filtered, function(a, b)
			local va, vb = sortValue(a), sortValue(b)
			if va == vb then
				return tostring(a.steamID) < tostring(b.steamID)
			end
			if GUI.BansSortAsc then return va < vb end
			return va > vb
		end)

		local perPage = 50
		local totalPages = math.max(1, math.ceil(#filtered / perPage))
		GUI.BansPage = math.Clamp(GUI.BansPage or 1, 1, totalPages)
		local page = GUI.BansPage
		local startIdx = (page - 1) * perPage + 1
		local endIdx = math.min(#filtered, startIdx + perPage - 1)

		banList:Clear()
		for i = startIdx, endIdx do
			local ban = filtered[i]
			local row = GUI.CreateVGUI("DButton")
			row:SetTall(18)
			row:SetText("")
			row.banData = ban
			row.Paint = function(self, w, h)
				local hover = self:IsHovered()
				draw.RoundedBox(2, 0, 0, w, h, hover and GUI.COLOR_ACCENT_DIM or GUI.COLOR_PANEL_ALT)
				local values = {
					truncate(ban.name ~= "" and ban.name or "(unknown)", 18),
					truncate(ban.steamID, 16),
					truncate(ban.admin ~= "" and ban.admin or "(unknown)", 14),
					truncate(ban.reason ~= "" and ban.reason or "", 16),
					truncate(formatUnban(ban), 12),
					truncate(formatLength(ban), 12),
				}
				local cols = getColLayout(w)
				for c = 1, #cols do
					local col = cols[c]
					draw.SimpleText(values[c] or "", GUI.FontName("DermaDefault"), col.x, math.floor(h / 2), GUI.COLOR_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				end
			end
			row.OnMousePressed = function(self, code)
				if code == MOUSE_RIGHT then
					openRowMenu(self.banData)
					return true
				end
				return false
			end
			banList:Add(row)
		end

		if #filtered == 0 then
			local empty = GUI.CreateLabel(nil, GUI.T("bans_empty"), GUI.COLOR_TEXT_DIM, "DermaDefault")
			empty:SetTall(18)
			banList:Add(empty)
		end
		banList:InvalidateLayout()

		resultLabel:SetText(GUI.T("bans_results", #filtered))
		resultLabel:SizeToContents()
		resultLabel:SetPos(pageW - 125 - resultLabel:GetWide() / GUI.GetScale(), footerY + 4)

		pageLabel:SetText(string.format("%d/%d", page, totalPages))
		pageLabel:SizeToContents()
		pageLabel:SetPos(pageW - 74 - math.floor(pageLabel:GetWide() / GUI.GetScale() / 2), footerY + 4)

		prevBtn.StyleOpts.disabled = (page <= 1)
		nextBtn.StyleOpts.disabled = (page >= totalPages)
		if prevBtn.InvalidateLayout then prevBtn:InvalidateLayout() end
		if nextBtn.InvalidateLayout then nextBtn:InvalidateLayout() end
	end

	-- Search live update
	searchEntry.LastText = GUI.BansSearch or ""
	searchEntry.Think = function(self)
		local text = self:GetText() or ""
		if text ~= self.LastText then
			self.LastText = text
			GUI.BansSearch = text
			GUI.BansPage = 1
			refreshAll()
		end
	end

	-- Sort combo
	sortCombo.OnSelect = function(self, index, value, dataArg)
		index = tonumber(index) or 1
		if index == GUI.BansSort then
			GUI.BansSortAsc = not GUI.BansSortAsc
		else
			GUI.BansSort = index
			GUI.BansSortAsc = false
		end
		GUI.BansPage = 1
		refreshAll()
	end

	refreshAll()

	GUI.PageRefresh = function(kind)
		if kind == "bans" then
			refreshAll()
		end
	end
end
