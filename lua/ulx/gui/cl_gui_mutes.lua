--[[
	Mutes and gags page (client side).

	Reads and writes punishment records through ulx4.mutes, which prefers
	MBreach's BREACH.Punishment tables and falls back to its own file store.
	Includes search, kind filter, sort selection, permanent/incomplete filters,
	a row list with context menu and details dialog, action buttons and pages.
]]

local GUI = ulx.GUI

GUI.MutesSearch = GUI.MutesSearch or ""
GUI.MutesSort = GUI.MutesSort or 1
GUI.MutesSortAsc = GUI.MutesSortAsc or false
GUI.MutesPermaFilter = GUI.MutesPermaFilter or 0
GUI.MutesIncompleteFilter = GUI.MutesIncompleteFilter or 0
GUI.MutesKindFilter = GUI.MutesKindFilter or "all"
GUI.MutesPage = GUI.MutesPage or 1

local function truncate(str, maxLen)
	str = tostring(str or "")
	if #str > maxLen then
		return str:sub(1, math.max(1, maxLen - 1)) .. "."
	end
	return str
end

local SORT_KEYS = {
	"mutes_sort_date",
	"mutes_sort_name",
	"mutes_sort_steamid",
	"mutes_sort_admin",
	"mutes_sort_reason",
	"mutes_sort_unban",
	"mutes_sort_length",
}

local COLS = {
	{ ratio = 0.24, key = "mutes_col_name" },
	{ ratio = 0.09, key = "mutes_col_type" },
	{ ratio = 0.18, key = "mutes_col_admin" },
	{ ratio = 0.21, key = "mutes_col_unban" },
	{ ratio = 0.28, key = "mutes_col_reason" },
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

local KIND_CYCLE = { all = "mute", mute = "gag", gag = "all" }
local KIND_LABEL = { all = "mutes_kind_all", mute = "mutes_kind_mute", gag = "mutes_kind_gag" }

function GUI.BuildMutesTab(parent)
	if GUI.MutesData == nil then
		GUI.RequestMutes()
		local loading = GUI.CreateLabel(parent, GUI.T("mutes_loading"), GUI.COLOR_TEXT_DIM, "DermaDefaultBold")
		loading:SizeToContents()
		loading:SetPos(10, 10)
		GUI.PageRefresh = function(kind)
			if kind == "mutes" and GUI.MutesData ~= nil then GUI.SelectTab("mutes") end
		end
		return
	end

	local data = GUI.MutesData or {}
	if not data.can_manage then
		local denied = GUI.CreateLabel(parent, string.format(GUI.T("no_permission"), "xgui_managemutes"), GUI.COLOR_ERR, "DermaDefaultBold")
		denied:SetSize(560, 24)
		denied:SetPos(10, 10)
		GUI.PageRefresh = function() end
		return
	end

	local players = (GUI.State and GUI.State.players) or {}
	local scale = GUI.GetScale()
	local pageW = parent:GetWide() / scale
	local pageH = parent:GetTall() / scale
	if not pageW or pageW <= 0 then pageW = 600 end
	if not pageH or pageH <= 0 then pageH = 368 end
	local listW = math.max(340, pageW - 23)
	local footerY = pageH - 28

	local function kindLabel(kind)
		return GUI.T(kind == "gag" and "mutes_type_gag" or "mutes_type_mute")
	end

	local function formatUnban(m)
		local unban = tonumber(m.unban) or 0
		if unban <= 0 then return GUI.T("mutes_permanent") end
		return os.date("%Y-%m-%d %H:%M", unban)
	end

	local function formatLength(m)
		local unban = tonumber(m.unban) or 0
		if unban <= 0 then return GUI.T("mutes_permanent") end
		local startTime = tonumber(m.time) or 0
		if startTime <= 0 then return "?" end
		local duration = math.max(0, unban - startTime)
		if ulx4 and ulx4.util and ulx4.util.secondsToStringTime then
			return ulx4.util.secondsToStringTime(duration)
		end
		return string.format("%d s", duration)
	end

	local function formatTimeLeft(m)
		local unban = tonumber(m.unban) or 0
		if unban <= 0 then return GUI.T("mutes_permanent") end
		local left = math.max(0, unban - os.time())
		if ulx4 and ulx4.util and ulx4.util.secondsToStringTime then
			return ulx4.util.secondsToStringTime(left)
		end
		return string.format("%d s", left)
	end

	-------------------------------------------------------------------------------
	-- Mute window (new + edit)
	-------------------------------------------------------------------------------
	local function showMuteWindow(opts)
		opts = opts or {}
		local existing = opts.existing
		local isUpdate = existing ~= nil

		local frame = GUI.CreateVGUI("DFrame")
		frame:SetSize(310, 268)
		frame:Center()
		frame:SetTitle(GUI.T(isUpdate and "mutes_window_edit" or "mutes_window_title"))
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
			entry:SetSize(290, 20)
			entry:SetText(initial or "")
			return entry
		end

		local kind = isUpdate and existing.kind or opts.kind
		if kind ~= "gag" then kind = "mute" end

		local kindLabelLbl = GUI.CreateLabel(frame, GUI.T("mutes_field_type"), GUI.COLOR_TEXT, "DermaDefault")
		kindLabelLbl:SizeToContents()
		kindLabelLbl:SetPos(10, 28)

		local kindCombo = GUI.CreateComboBox(frame)
		kindCombo:SetPos(10, 44)
		kindCombo:SetSize(140, 20)
		kindCombo:AddChoice(GUI.T("mutes_type_mute"), "mute")
		kindCombo:AddChoice(GUI.T("mutes_type_gag"), "gag")
		kindCombo:SetText(kindLabel(kind))
		if isUpdate and kindCombo.SetDisabled then
			if kindCombo.SetDisabled then kindCombo:SetDisabled(true) end
			if kindCombo.SetMouseInputEnabled then kindCombo:SetMouseInputEnabled(false) end
		else
			kindCombo.OnSelect = function(_, _, _, dataArg)
				if dataArg == "gag" or dataArg == "mute" then kind = dataArg end
			end
		end

		local initSteam = opts.steamid or (existing and (existing.steamID64 ~= "" and existing.steamID64 or existing.steamID)) or ""
		local initName = opts.name or (existing and existing.name) or ""
		local initMinutes = 0
		if existing then
			local unban = tonumber(existing.unban) or 0
			if unban > 0 then
				initMinutes = math.max(0, math.ceil((unban - os.time()) / 60))
			end
		end

		local steamEntry = addField(GUI.T("mutes_field_steamid"), 70, initSteam)
		if isUpdate then
			if steamEntry.SetMouseInputEnabled then steamEntry:SetMouseInputEnabled(false) end
			if steamEntry.SetAlpha then steamEntry:SetAlpha(160) end
		end
		local nameEntry = addField(GUI.T("mutes_field_name"), 108, initName)
		local minutesEntry = addField(GUI.T("mutes_field_length"), 146, tostring(initMinutes))
		local reasonEntry = addField(GUI.T("mutes_field_reason"), 184, existing and existing.reason or "")

		local submit = GUI.CreateButton(frame, GUI.T(isUpdate and "mutes_window_update" or "mutes_window_submit"), {
			onClick = function()
				local steamid = string.Trim(steamEntry:GetValue() or "")
				if not isUpdate and steamid == "" then
					Derma_Message(GUI.T("mutes_invalid_steamid"), "XGUI NOTICE")
					return
				end
				local minutes = tonumber(string.Trim(minutesEntry:GetValue() or "")) or 0
				if minutes < 0 then minutes = 0 end
				local payload = {
					kind = kind,
					steamid = isUpdate and (existing.steamID64 ~= "" and existing.steamID64 or existing.steamID) or steamid,
					minutes = minutes,
					reason = string.Trim(reasonEntry:GetValue() or ""),
					name = string.Trim(nameEntry:GetValue() or ""),
				}
				GUI.SendAction(isUpdate and "update_mute" or "add_mute", payload)
				frame:Remove()
			end,
		})
		submit:SetPos(10, 234)
		submit:SetSize(120, 22)

		local cancel = GUI.CreateButton(frame, GUI.T("mutes_cancel"), {
			style = "flat",
			onClick = function()
				if opts.freezeId then
					GUI.SendAction("run_command", { name = "ulx unfreeze", argv = { "#" .. opts.freezeId } })
				end
				frame:Remove()
			end,
		})
		cancel:SetPos(140, 234)
		cancel:SetSize(100, 22)
	end

	-------------------------------------------------------------------------------
	-- Details window
	-------------------------------------------------------------------------------
	local function showDetailsWindow(m)
		if not m then return end
		local frame = GUI.CreateVGUI("DFrame")
		frame:SetSize(310, 320)
		frame:Center()
		frame:SetTitle(GUI.T("mutes_details_title"))
		frame:MakePopup()
		frame:SetDraggable(true)
		frame:SetSizable(false)
		frame:SetDeleteOnClose(true)

		local rows = {
			{ "mutes_field_name", (m.name and m.name ~= "" and m.name or "-") },
			{ "mutes_field_steamid", m.steamID .. (m.steamID64 ~= "" and (" / " .. m.steamID64) or "") },
			{ "mutes_field_type", kindLabel(m.kind) },
			{ "mutes_details_mute_date", tonumber(m.time) > 0 and os.date("%Y-%m-%d %H:%M:%S", tonumber(m.time)) or GUI.T("mutes_details_no_meta") },
			{ "mutes_details_unmute_date", formatUnban(m) },
			{ "mutes_details_length", formatLength(m) },
			{ "mutes_details_time_left", formatTimeLeft(m) },
			{ "mutes_details_muted_by", (m.admin_name and m.admin_name ~= "" and m.admin_name or m.admin or "-") },
			{ "mutes_field_reason", (m.reason and m.reason ~= "" and m.reason or "-") },
			{ "mutes_details_last_updated", tonumber(m.modified_time) > 0 and os.date("%Y-%m-%d %H:%M:%S", tonumber(m.modified_time)) or GUI.T("mutes_details_never") },
			{ "mutes_details_updated_by", (m.modified_admin_name and m.modified_admin_name ~= "" and m.modified_admin_name or m.modified_admin or "-") },
		}
		for i = 1, #rows do
			local y = 30 + (i - 1) * 19
			local lbl = GUI.CreateLabel(frame, GUI.T(rows[i][1]), GUI.COLOR_TEXT_DIM, "DermaDefault")
			lbl:SizeToContents()
			lbl:SetPos(10, y)
			local val = GUI.CreateLabel(frame, truncate(rows[i][2], 44), GUI.COLOR_TEXT, "DermaDefault")
			val:SizeToContents()
			val:SetPos(110, y)
		end

		local editBtn = GUI.CreateButton(frame, GUI.T("mutes_edit"), {
			style = "flat",
			onClick = function()
				frame:Remove()
				showMuteWindow({ existing = m })
			end,
		})
		editBtn:SetPos(10, 285)
		editBtn:SetSize(90, 22)

		local unmuteBtn = GUI.CreateButton(frame, GUI.T(m.kind == "gag" and "mutes_ungag" or "mutes_unmute"), {
			onClick = function()
				GUI.SendAction("remove_mute", { kind = m.kind, steamid = m.steamID })
				frame:Remove()
			end,
		})
		unmuteBtn:SetPos(106, 285)
		unmuteBtn:SetSize(94, 22)

		local closeBtn = GUI.CreateButton(frame, GUI.T("close"), {
			style = "flat",
			onClick = function() frame:Remove() end,
		})
		closeBtn:SetPos(206, 285)
		closeBtn:SetSize(94, 22)
	end

	-------------------------------------------------------------------------------
	-- Top controls (responsive)
	-------------------------------------------------------------------------------
	local searchW = math.Clamp(math.floor(pageW * 0.22), 80, 140)
	local kindW = math.Clamp(math.floor(pageW * 0.13), 55, 80)
	local sortW = math.Clamp(math.floor(pageW * 0.20), 85, 130)
	local permaW = math.Clamp(math.floor(pageW * 0.18), 75, 105)
	local incomW = math.Clamp(math.floor(pageW * 0.21), 80, 110)
	local totalW = searchW + kindW + sortW + permaW + incomW + 16
	if totalW > pageW - 10 then
		local avail = pageW - 10 - 16
		local ratio = avail / totalW
		searchW = math.max(50, math.floor(searchW * ratio))
		kindW = math.max(40, math.floor(kindW * ratio))
		sortW = math.max(50, math.floor(sortW * ratio))
		permaW = math.max(50, math.floor(permaW * ratio))
		incomW = math.max(50, math.floor(incomW * ratio))
	end
	local searchX = 5
	local kindX = searchX + searchW + 4
	local sortX = kindX + kindW + 4
	local permaX = sortX + sortW + 4
	local incomX = permaX + permaW + 4

	local searchEntry = GUI.CreateTextEntry(parent, GUI.T("mutes_search"))
	searchEntry:SetPos(searchX, 6)
	searchEntry:SetSize(searchW, 20)
	searchEntry:SetText(GUI.MutesSearch or "")

	local refreshAll
	local kindBtn
	kindBtn = GUI.CreateButton(parent, GUI.T("mutes_kind_prefix", GUI.T(KIND_LABEL[GUI.MutesKindFilter] or "mutes_kind_all")), {
		style = "flat",
		onClick = function(self)
			GUI.MutesKindFilter = KIND_CYCLE[GUI.MutesKindFilter] or "all"
			self.LabelText = GUI.T("mutes_kind_prefix", GUI.T(KIND_LABEL[GUI.MutesKindFilter]))
			GUI.MutesPage = 1
			refreshAll()
		end,
	})
	kindBtn:SetPos(kindX, 6)
	kindBtn:SetSize(kindW, 20)

	local sortNames = {}
	for i = 1, #SORT_KEYS do sortNames[i] = GUI.T(SORT_KEYS[i]) end

	local sortCombo = GUI.CreateComboBox(parent)
	sortCombo:SetPos(sortX, 6)
	sortCombo:SetSize(sortW, 20)
	for i = 1, #sortNames do sortCombo:AddChoice(sortNames[i]) end

	local permaLabels = { "mutes_permamutes_show", "mutes_permamutes_hide", "mutes_permamutes_only" }
	local permaBtn
	local incomLabels = { "mutes_incomplete_show", "mutes_incomplete_hide", "mutes_incomplete_only" }
	local incomBtn

	local function updateSortText()
		local name = sortNames[GUI.MutesSort] or sortNames[1]
		sortCombo:SetText(GUI.T("mutes_sort_prefix", name .. " " .. GUI.T(GUI.MutesSortAsc and "mutes_sort_asc" or "mutes_sort_desc")))
	end

	permaBtn = GUI.CreateButton(parent, GUI.T(permaLabels[GUI.MutesPermaFilter + 1] or permaLabels[1]), {
		style = "flat",
		onClick = function(self)
			GUI.MutesPermaFilter = (GUI.MutesPermaFilter + 1) % 3
			self.LabelText = GUI.T(permaLabels[GUI.MutesPermaFilter + 1])
			GUI.MutesPage = 1
			refreshAll()
		end,
	})
	permaBtn:SetPos(permaX, 6)
	permaBtn:SetSize(permaW, 20)

	incomBtn = GUI.CreateButton(parent, GUI.T(incomLabels[GUI.MutesIncompleteFilter + 1] or incomLabels[1]), {
		style = "flat",
		onClick = function(self)
			GUI.MutesIncompleteFilter = (GUI.MutesIncompleteFilter + 1) % 3
			self.LabelText = GUI.T(incomLabels[GUI.MutesIncompleteFilter + 1])
			GUI.MutesPage = 1
			refreshAll()
		end,
	})
	incomBtn:SetPos(incomX, 6)
	incomBtn:SetSize(incomW, 20)

	-------------------------------------------------------------------------------
	-- Table header + list
	-------------------------------------------------------------------------------
	local header = GUI.CreateVGUI("DPanel", parent)
	header._ulxNoDrag = true
	if header.SetMouseInputEnabled then header:SetMouseInputEnabled(false) end
	header:SetPos(5, 30)
	header:SetSize(listW, 18)
	header.Paint = function(self, w, h)
		draw.RoundedBox(2, 0, 0, w, h, GUI.COLOR_HEADER)
		local cols = getColLayout(w)
		for i = 1, #cols do
			local col = cols[i]
			draw.SimpleText(GUI.T(col.key), GUI.FontName("DermaDefaultBold"), col.x, math.floor(h / 2), GUI.COLOR_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end

	local _, muteList = GUI.CreateScrollPanel(parent, 5, 49, listW, math.max(60, footerY - 51))

	-------------------------------------------------------------------------------
	-- Footer controls
	-------------------------------------------------------------------------------
	local muteBtn = GUI.CreateButton(parent, GUI.T("mutes_mute"), {
		onClick = function()
			local menu = DermaMenu()
			for i = 1, #players do
				local pl = players[i]
				if not pl.bot then
					menu:AddOption(string.format("%s  |  %s", tostring(pl.name), tostring(pl.group)), function()
						if GUI.MutesKindFilter == "gag" then
							showMuteWindow({ steamid = pl.id, name = pl.name, kind = "gag" })
						else
							showMuteWindow({ steamid = pl.id, name = pl.name, kind = "mute" })
						end
					end)
				end
			end
			menu:AddSpacer()
			menu:AddOption(GUI.T("mutes_by_steamid"), function()
				showMuteWindow({})
			end)
			menu:Open()
		end,
	})
	muteBtn:SetPos(5, footerY)
	muteBtn:SetSize(70, 20)

	local freezeBtn = GUI.CreateButton(parent, GUI.T("mutes_freeze_mute"), {
		onClick = function()
			local menu = DermaMenu()
			for i = 1, #players do
				local pl = players[i]
				if not pl.bot then
					menu:AddOption(string.format("%s  |  %s", tostring(pl.name), tostring(pl.group)), function()
						local okFreeze = false
						if GUI.State and GUI.State.players then
							for j = 1, #players do
								if players[j].id == pl.id then okFreeze = true break end
							end
						end
						if okFreeze then
							GUI.SendAction("run_command", { name = "ulx freeze", argv = { "#" .. pl.id } })
						end
						showMuteWindow({
							steamid = pl.id,
							name = pl.name,
							kind = GUI.MutesKindFilter == "gag" and "gag" or "mute",
							freezeId = pl.id,
						})
					end)
				end
			end
			menu:Open()
		end,
	})
	freezeBtn:SetPos(80, footerY)
	freezeBtn:SetSize(95, 20)

	local infoLbl = GUI.CreateLabel(parent, GUI.T("mutes_info"), GUI.COLOR_TEXT_DIM, "DermaDefault")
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
			if GUI.MutesPage > 1 then
				GUI.MutesPage = GUI.MutesPage - 1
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
			GUI.MutesPage = GUI.MutesPage + 1
			refreshAll()
		end,
	})
	nextBtn:SetPos(pageW - 33, footerY)
	nextBtn:SetSize(20, 20)

	-------------------------------------------------------------------------------
	-- Filtering / sorting / pagination
	-------------------------------------------------------------------------------
	local function openRowMenu(m)
		local menu = DermaMenu()
		menu:AddOption(GUI.T("mutes_details"), function()
			showDetailsWindow(m)
		end)
		menu:AddOption(GUI.T("mutes_edit"), function()
			showMuteWindow({ existing = m })
		end)
		menu:AddOption(GUI.T("mutes_remove"), function()
			local name = m.name ~= "" and m.name or m.steamID
			Derma_Query(GUI.T("mutes_remove_confirm", name), "XGUI",
				GUI.T("yes"), function()
					GUI.SendAction("remove_mute", { kind = m.kind, steamid = m.steamID })
				end,
				GUI.T("no"), function() end)
		end)
		menu:Open()
	end

	local function sortValue(m)
		local mode = GUI.MutesSort
		if mode == 2 then return string.lower(tostring(m.name ~= "" and m.name or m.steamID)) end
		if mode == 3 then return string.lower(tostring(m.steamID)) end
		if mode == 4 then return string.lower(tostring(m.admin_name or m.admin or "")) end
		if mode == 5 then return string.lower(tostring(m.reason or "")) end
		if mode == 6 then return tonumber(m.unban) or 0 end
		if mode == 7 then
			local unban = tonumber(m.unban) or 0
			if unban <= 0 then return math.huge end
			return unban - (tonumber(m.time) or 0)
		end
		return tonumber(m.time) or 0
	end

	refreshAll = function()
		updateSortText()

		local mutes = (GUI.MutesData or data).mutes or {}
		local search = string.lower(string.Trim(GUI.MutesSearch or ""))
		local filtered = {}

		for i = 1, #mutes do
			local m = mutes[i]
			local unban = tonumber(m.unban) or 0
			local incomplete = (tostring(m.admin or "") == "" or tostring(m.reason or "") == "")

			local keep = true
			if GUI.MutesKindFilter ~= "all" and m.kind ~= GUI.MutesKindFilter then keep = false end
			if GUI.MutesPermaFilter == 1 and unban > 0 then keep = false end
			if GUI.MutesPermaFilter == 2 and unban <= 0 then keep = false end
			if GUI.MutesIncompleteFilter == 1 and incomplete then keep = false end
			if GUI.MutesIncompleteFilter == 2 and not incomplete then keep = false end

			if keep and search ~= "" then
				local hay = string.lower(
					tostring(m.name or "") .. " " .. tostring(m.steamID or "") .. " " .. tostring(m.steamID64 or "") ..
					" " .. tostring(m.admin or "") .. " " .. tostring(m.admin_name or "") .. " " ..
					tostring(m.reason or "")
				)
				if not string.find(hay, search, 1, true) then keep = false end
			end

			if keep then filtered[#filtered + 1] = m end
		end

		table.sort(filtered, function(a, b)
			local va, vb = sortValue(a), sortValue(b)
			if va == vb then
				return tostring(a.steamID) < tostring(b.steamID)
			end
			if GUI.MutesSortAsc then return va < vb end
			return va > vb
		end)

		local perPage = 20
		local totalPages = math.max(1, math.ceil(#filtered / perPage))
		GUI.MutesPage = math.Clamp(GUI.MutesPage or 1, 1, totalPages)
		local page = GUI.MutesPage
		local startIdx = (page - 1) * perPage + 1
		local endIdx = math.min(#filtered, startIdx + perPage - 1)

		muteList:Clear()
		for i = startIdx, endIdx do
			local m = filtered[i]
			local row = GUI.CreateVGUI("DButton")
			row:SetTall(18)
			row:SetText("")
			row.muteData = m
			row.Paint = function(self, w, h)
				local hover = self:IsHovered()
				draw.RoundedBox(2, 0, 0, w, h, hover and GUI.COLOR_ACCENT_DIM or GUI.COLOR_PANEL_ALT)
				local values = {
					truncate(m.name ~= "" and m.name or m.steamID, 20),
					kindLabel(m.kind),
					truncate(m.admin_name ~= "" and m.admin_name or m.admin ~= "" and m.admin or "(unknown)", 16),
					truncate(formatUnban(m), 16),
					truncate(m.reason ~= "" and m.reason or "", 20),
				}
				local cols = getColLayout(w)
				for c = 1, #cols do
					local col = cols[c]
					draw.SimpleText(values[c] or "", GUI.FontName("DermaDefault"), col.x, math.floor(h / 2), GUI.COLOR_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				end
			end
			row.LastLeftClick = 0
			row.OnMousePressed = function(self, code)
				if code == MOUSE_RIGHT then
					openRowMenu(self.muteData)
					return true
				elseif code == MOUSE_LEFT then
					local now = CurTime and CurTime() or 0
					if now - (self.LastLeftClick or 0) < 0.35 then
						showDetailsWindow(self.muteData)
						self.LastLeftClick = 0
					else
						self.LastLeftClick = now
					end
					return true
				end
				return false
			end
			muteList:Add(row)
		end

		if #filtered == 0 then
			local empty = GUI.CreateLabel(nil, GUI.T("mutes_empty"), GUI.COLOR_TEXT_DIM, "DermaDefault")
			empty:SetTall(18)
			muteList:Add(empty)
		end
		muteList:InvalidateLayout()

		resultLabel:SetText(GUI.T("mutes_results", #filtered))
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

	searchEntry.LastText = GUI.MutesSearch or ""
	searchEntry.Think = function(self)
		local text = self:GetText() or ""
		if text ~= self.LastText then
			self.LastText = text
			GUI.MutesSearch = text
			GUI.MutesPage = 1
			refreshAll()
		end
	end

	sortCombo.OnSelect = function(self, index, value, dataArg)
		index = tonumber(index) or 1
		if index == GUI.MutesSort then
			GUI.MutesSortAsc = not GUI.MutesSortAsc
		else
			GUI.MutesSort = index
			GUI.MutesSortAsc = false
		end
		GUI.MutesPage = 1
		refreshAll()
	end

	refreshAll()

	GUI.PageRefresh = function(kind)
		if kind == "mutes" or kind == "data" then
			refreshAll()
		end
	end
end
