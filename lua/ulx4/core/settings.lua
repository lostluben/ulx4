--[[
	ULX4 settings storage (server side)

	Manages the editable text/KeyValues files under data/ulx/: gimp lines,
	kick and ban reasons, the ban message, MOTD page settings, votemap
	selection and rotating adverts.
]]

if not SERVER then return end

ulx4 = ulx4 or {}
local API = ulx4
local Util = API.util
local Files = API.files
local UCL = ulx.UCL
local Bans = API.bans
local Chat = API.chat

local Settings = {}
API.settings = Settings

-------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------

local function trim(s)
	return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function splitLines(text)
	local lines = {}
	for line in (tostring(text or "") .. "\n"):gmatch("(.-)\r?\n") do
		lines[#lines + 1] = line
	end
	return lines
end

local function getCommentHeader(text)
	local lines = splitLines(text)
	local last = 0
	for i = 1, #lines do
		local t = trim(lines[i])
		if t == "" or t:sub(1, 1) == ";" then
			last = i
		else
			break
		end
	end
	if last == 0 then return "" end
	return table.concat(lines, "\n", 1, last) .. "\n"
end

local function quoteKV(value)
	local s = tostring(value or "")
	s = s:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\r", ""):gsub("\n", "\\n"):gsub("\t", "\\t")
	return '"' .. s .. '"'
end

local function copyArray(list)
	local out = {}
	if type(list) == "table" then
		for i = 1, #list do out[i] = list[i] end
	end
	return out
end

local function sanitizeForNet(v, depth)
	depth = depth or 0
	if depth > 12 then return nil end
	local t = type(v)
	if t == "string" or t == "number" or t == "boolean" then return v end
	if t == "table" then
		local out = {}
		for k, val in pairs(v) do
			if type(k) == "string" or type(k) == "number" then
				local cv = sanitizeForNet(val, depth + 1)
				if cv ~= nil then out[k] = cv end
			end
		end
		return out
	end
	return nil
end

local function splitDisplayLines(message)
	local lines = {}
	message = tostring(message or "")
	local start = 1
	while true do
		local s, e = string.find(message, "\\n", start, true)
		if not s then
			lines[#lines + 1] = string.sub(message, start)
			break
		end
		lines[#lines + 1] = string.sub(message, start, s - 1)
		start = e + 1
	end
	return lines
end

local function getServerMaps()
	local out, seen = {}, {}
	if file and file.Find then
		local ok, maps = pcall(file.Find, "maps/*.bsp", "GAME")
		if ok and type(maps) == "table" then
			for i = 1, #maps do
				local name = tostring(maps[i]):gsub("%.bsp$", "")
				if name ~= "" and not seen[name] then
					seen[name] = true
					out[#out + 1] = name
				end
			end
		end
	end
	table.sort(out)
	return out
end

ulx.maps = ulx.maps or getServerMaps()

-------------------------------------------------------------------------------
-- Gimp sayings (data/ulx/gimps.txt)
-------------------------------------------------------------------------------

local GIMPS_FILE = "ulx/gimps.txt"
local DEFAULT_GIMPS_HEADER = "; One gimp line per row.\n; Rows that begin with ';' are treated as comments.\n"

local function saveGimps()
	local old = Files.exists(GIMPS_FILE) and Files.read(GIMPS_FILE) or nil
	local header = old and getCommentHeader(old) or ""
	if header == "" then header = DEFAULT_GIMPS_HEADER end
	local list = ulx.gimpSays or {}
	Files.write(GIMPS_FILE, header .. table.concat(list, "\n") .. (#list > 0 and "\n" or ""))
end

local function loadGimps()
	local raw
	if Files.exists(GIMPS_FILE) then
		raw = Files.read(GIMPS_FILE)
	else
		local list = {}
		for _, line in ipairs(ulx.gimpSays or {}) do list[#list + 1] = tostring(line) end
		raw = DEFAULT_GIMPS_HEADER .. table.concat(list, "\n") .. "\n"
		Files.write(GIMPS_FILE, raw)
	end
	if ulx.clearGimpSays then ulx.clearGimpSays() end
	for _, line in ipairs(splitLines(raw)) do
		local l = trim(line)
		if l ~= "" and l:sub(1, 1) ~= ";" then
			local say = Util.stripQuotes(l)
			if say ~= "" then
				if ulx.addGimpSay then ulx.addGimpSay(say) else table.insert(ulx.gimpSays, say) end
			end
		end
	end
end

-------------------------------------------------------------------------------
-- Kick/ban reasons (data/ulx/banreasons.txt)
-------------------------------------------------------------------------------

local BANREASONS_FILE = "ulx/banreasons.txt"
local DEFAULT_BANREASONS_HEADER = "; Preset kick/ban reasons.\n; Entries appear in console completion and the moderation dialogs.\n"
local DEFAULT_BANREASONS = {
	"Breaking server rules",
	"Griefing builds",
	"Spam or advertising",
	"Abusive language",
	"Team killing",
	"Ignoring staff instructions",
}

ulx.common_kick_reasons = ulx.common_kick_reasons or {}

function ulx.clearKickReasons()
	for i = #ulx.common_kick_reasons, 1, -1 do ulx.common_kick_reasons[i] = nil end
end

function ulx.addKickReason(reason)
	reason = trim(reason)
	if reason == "" then return end
	for i = 1, #ulx.common_kick_reasons do
		if ulx.common_kick_reasons[i] == reason then return end
	end
	ulx.common_kick_reasons[#ulx.common_kick_reasons + 1] = reason
	table.sort(ulx.common_kick_reasons)
end

local function saveKickReasons()
	local old = Files.exists(BANREASONS_FILE) and Files.read(BANREASONS_FILE) or nil
	local header = old and getCommentHeader(old) or ""
	if header == "" then header = DEFAULT_BANREASONS_HEADER end
	local list = ulx.common_kick_reasons
	Files.write(BANREASONS_FILE, header .. table.concat(list, "\n") .. (#list > 0 and "\n" or ""))
end

local function loadKickReasons()
	local raw
	if Files.exists(BANREASONS_FILE) then
		raw = Files.read(BANREASONS_FILE)
	else
		raw = DEFAULT_BANREASONS_HEADER .. table.concat(DEFAULT_BANREASONS, "\n") .. "\n"
		Files.write(BANREASONS_FILE, raw)
	end
	ulx.clearKickReasons()
	for _, line in ipairs(splitLines(raw)) do
		local l = trim(line)
		if l ~= "" and l:sub(1, 1) ~= ";" then
			ulx.addKickReason(Util.stripQuotes(l))
		end
	end
	if #ulx.common_kick_reasons == 0 then
		for _, reason in ipairs(DEFAULT_BANREASONS) do ulx.addKickReason(reason) end
	end
end

-------------------------------------------------------------------------------
-- Ban message (data/ulx/banmessage.txt)
-------------------------------------------------------------------------------

local BANMESSAGE_FILE = "ulx/banmessage.txt"
local DEFAULT_BANMESSAGE_HEADER = "; Placeholders available in this message:\n" ..
	"; {{BANNED_BY}} - staff member who issued the ban, with SteamID\n" ..
	"; {{BAN_START}} - when the ban began (server local time)\n" ..
	"; {{REASON}} - recorded reason for the ban\n" ..
	"; {{TIME_LEFT}} - remaining duration\n" ..
	"; {{STEAMID}} - numeric SteamID of the banned player\n" ..
	"; {{STEAMID64}} - 64-bit SteamID of the banned player\n" ..
	"; Both SteamID fields can be used in appeal links.\n"

local function applyBanMessage(msg)
	Bans.BanMessage = msg
	if ULib then ULib.BanMessage = msg end
end

local function saveBanMessage(msg)
	msg = trim(msg)
	if msg == "" then error("Ban message cannot be empty") end
	local old = Files.exists(BANMESSAGE_FILE) and Files.read(BANMESSAGE_FILE) or nil
	local header = old and getCommentHeader(old) or ""
	if header == "" then header = DEFAULT_BANMESSAGE_HEADER end
	Files.write(BANMESSAGE_FILE, header .. msg .. "\n")
	applyBanMessage(msg)
end

local function loadBanMessage()
	local raw
	if Files.exists(BANMESSAGE_FILE) then
		raw = Files.read(BANMESSAGE_FILE)
	else
		raw = DEFAULT_BANMESSAGE_HEADER .. tostring(Bans.BanMessage or "")
		Files.write(BANMESSAGE_FILE, raw)
	end
	local message = trim(Util.stripComments(raw, ";"))
	if message ~= "" then applyBanMessage(message) end
end

-------------------------------------------------------------------------------
-- MOTD generator (data/ulx/motd.txt)
-------------------------------------------------------------------------------

local MOTD_FILE = "ulx/motd.txt"
local DEFAULT_MOTD = [=[
; Default page shown when ulx showMotd is 1.
; Values in "style" are injected into the generated CSS.
; The info array accepts text, ordered_list, list, mods and admins sections.
; For mods/admins the contents list can name groups whose members are displayed.

"info"
{
	"description" "Welcome to the server. Read the rules below before joining the round."
	{
		"title" "About This Server"
		"type" "text"
		"contents"
		{
			"Administration for this server is provided by ULX4."
			"Edit this page in the ULX menu under Settings -> Server, or change data/ulx/motd.txt directly."
		}
	}
	{
		"title" "Rules"
		"type" "ordered_list"
		"contents"
		{
			"Respect other players and their roleplay."
			"Do not cheat, exploit or abuse bugs."
			"Follow staff instructions."
		}
	}
}
"style"
{
	"borders"
	{
		"border_color" "#223344"
		"border_thickness" "1px"
	}
	"colors"
	{
		"background_color" "#eef2f5"
		"header_color" "#3c5b7a"
		"header_text_color" "#f7fbff"
		"section_text_color" "#1b2733"
		"text_color" "#263238"
	}
	"fonts"
	{
		"server_name"
		{
			"family" "Arial"
			"size" "30px"
			"weight" "bold"
		}
		"subtitle"
		{
			"family" "Arial"
			"size" "18px"
			"weight" "normal"
		}
		"section_title"
		{
			"family" "Arial"
			"size" "24px"
			"weight" "bold"
		}
		"regular"
		{
			"family" "Verdana"
			"size" "13px"
			"weight" "normal"
		}
	}
}
]=]

function ulx.populateMotdData()
	local settings = ulx.motdSettings
	if settings == nil or settings.info == nil then return end
	settings.admins = {}

	local getAddonInfo = false
	for i = 1, #settings.info do
		local sectionInfo = settings.info[i]
		if type(sectionInfo) == "table" then
			if sectionInfo.type == "mods" and not settings.addons then
				getAddonInfo = true
			elseif sectionInfo.type == "admins" and type(sectionInfo.contents) == "table" then
				for a = 1, #sectionInfo.contents do
					settings.admins[sectionInfo.contents[a]] = true
				end
			end
		end
	end

	if getAddonInfo then
		settings.addons = {}
		if engine and engine.GetAddons then
			local ok, addons = pcall(engine.GetAddons)
			if ok and type(addons) == "table" then
				for i = 1, #addons do
					local addon = addons[i]
					if addon and addon.mounted then
						settings.addons[#settings.addons + 1] = {
							title = addon.title,
							workshop_id = tostring(addon.file or ""):gsub("%D", ""),
						}
					end
				end
			end
		end
		if file and file.Find then
			local ok, _, possibleaddons = pcall(file.Find, "addons/*", "GAME")
			if ok and type(possibleaddons) == "table" then
				for _, addon in ipairs(possibleaddons) do
					if Files.exists("addons/" .. addon .. "/addon.txt", "GAME") then
						local raw = file.Read("addons/" .. addon .. "/addon.txt", "GAME") or ""
						local t = Files.parseKeyValues(Util.stripComments(raw, "//"))
						if t and type(t.AddonInfo) == "table" then
							local name = t.AddonInfo.name or addon
							settings.addons[#settings.addons + 1] = {
								title = name,
								author = t.AddonInfo.author_name,
							}
						end
					end
				end
			end
		end
		table.sort(settings.addons, function(a, b) return string.lower(tostring(a.title or "")) < string.lower(tostring(b.title or "")) end)
	end

	for group in pairs(settings.admins) do
		settings.admins[group] = {}
		for _, data in pairs(UCL.Users or {}) do
			if data.Group == group and data.Name then
				settings.admins[group][#settings.admins[group] + 1] = data.Name
			end
		end
	end
end

local function escapeHTML(str)
	str = tostring(str or "")
	str = str:gsub("&", "&amp;")
	str = str:gsub("<", "&lt;")
	str = str:gsub(">", "&gt;")
	str = str:gsub('"', "&quot;")
	return str
end

local MOTD_CSS_STYLE = [=[
* { box-sizing: border-box; }
html, body { margin: 0; padding: 0; min-height: 100%; }
body {
	font-family: @@regular_family@@;
	font-size: @@regular_size@@;
	font-weight: @@regular_weight@@;
	color: @@text_color@@;
	background: @@background_color@@;
}
.ulx4-shell { min-height: 100vh; display: flex; flex-direction: column; }
.ulx4-banner {
	padding: 26px 20px;
	text-align: center;
	background: @@header_color@@;
	color: @@header_text_color@@;
	border-bottom: @@border_thickness@@ solid @@border_color@@;
}
.ulx4-banner h1 {
	margin: 0;
	font-family: @@title_family@@;
	font-size: @@title_size@@;
	font-weight: @@title_weight@@;
}
.ulx4-banner .ulx4-tagline {
	margin: 10px 0 0;
	font-family: @@subtitle_family@@;
	font-size: @@subtitle_size@@;
	font-weight: @@subtitle_weight@@;
}
.ulx4-main {
	flex: 1;
	width: 90%;
	max-width: 980px;
	margin: 0 auto;
	padding: 22px 6px 36px;
}
.ulx4-card { margin: 0 0 24px; }
.ulx4-card h2 {
	margin: 0 0 10px;
	font-family: @@section_family@@;
	font-size: @@section_size@@;
	font-weight: @@section_weight@@;
	color: @@section_text_color@@;
}
.ulx4-card p { margin: 6px 0; line-height: 1.5; }
.ulx4-card ul, .ulx4-card ol { margin: 6px 0; padding-left: 28px; line-height: 1.5; }
.ulx4-card li { margin: 3px 0; }
.ulx4-card a { color: inherit; }
.ulx4-footer {
	padding: 14px 16px;
	text-align: center;
	font-size: 90%;
	background: @@header_color@@;
	color: @@header_text_color@@;
	border-top: @@border_thickness@@ solid @@border_color@@;
}
]=]

local function motdStyleValue(settings, path, fallback)
	local ok, value = Util.findVar(path, settings)
	if ok and value ~= nil and tostring(value) ~= "" then
		return tostring(value)
	end
	return fallback
end

local function buildMotdCSS(settings)
	local replacements = {
		regular_family = motdStyleValue(settings, "style.fonts.regular.family", "Tahoma, sans-serif"),
		regular_size = motdStyleValue(settings, "style.fonts.regular.size", "13px"),
		regular_weight = motdStyleValue(settings, "style.fonts.regular.weight", "normal"),
		title_family = motdStyleValue(settings, "style.fonts.server_name.family", "Arial, sans-serif"),
		title_size = motdStyleValue(settings, "style.fonts.server_name.size", "32px"),
		title_weight = motdStyleValue(settings, "style.fonts.server_name.weight", "bold"),
		subtitle_family = motdStyleValue(settings, "style.fonts.subtitle.family", "Arial, sans-serif"),
		subtitle_size = motdStyleValue(settings, "style.fonts.subtitle.size", "18px"),
		subtitle_weight = motdStyleValue(settings, "style.fonts.subtitle.weight", "normal"),
		section_family = motdStyleValue(settings, "style.fonts.section_title.family", "Arial, sans-serif"),
		section_size = motdStyleValue(settings, "style.fonts.section_title.size", "24px"),
		section_weight = motdStyleValue(settings, "style.fonts.section_title.weight", "bold"),
		text_color = motdStyleValue(settings, "style.colors.text_color", "#222222"),
		section_text_color = motdStyleValue(settings, "style.colors.section_text_color", "#111111"),
		background_color = motdStyleValue(settings, "style.colors.background_color", "#f2f2f2"),
		header_color = motdStyleValue(settings, "style.colors.header_color", "#4b78a8"),
		header_text_color = motdStyleValue(settings, "style.colors.header_text_color", "#ffffff"),
		border_color = motdStyleValue(settings, "style.borders.border_color", "#333333"),
		border_thickness = motdStyleValue(settings, "style.borders.border_thickness", "1px"),
	}
	local css = string.gsub(MOTD_CSS_STYLE, "@@([%w_]+)@@", function(key)
		local value = replacements[key]
		if value == nil then return "" end
		return tostring(value):gsub("[<>]", "")
	end)
	return css
end

local function renderMotdBulletList(items, ordered)
	if type(items) ~= "table" then return "" end
	local tag = ordered and "ol" or "ul"
	local rows = {}
	for i = 1, #items do
		rows[#rows + 1] = "<li>" .. escapeHTML(items[i] or "") .. "</li>"
	end
	if #rows == 0 then return "" end
	return "<" .. tag .. ">" .. table.concat(rows) .. "</" .. tag .. ">"
end

local function renderMotdParagraphs(items)
	if type(items) ~= "table" then return "" end
	local rows = {}
	for i = 1, #items do
		rows[#rows + 1] = escapeHTML(items[i] or "")
	end
	if #rows == 0 then return "" end
	return "<p>" .. table.concat(rows, "<br>") .. "</p>"
end

local function renderMotdAddons(settings)
	local rows = {}
	local addons = settings.addons or {}
	for i = 1, #addons do
		local addon = addons[i]
		local title = escapeHTML(addon.title or "")
		if addon.workshop_id then
			local id = escapeHTML(addon.workshop_id or "")
			local href = "https://steamcommunity.com/sharedfiles/filedetails/?id=" .. id
			rows[#rows + 1] = '<li><strong>' .. title .. '</strong> &mdash; <a href="' .. href .. '">Steam Workshop</a></li>'
		else
			rows[#rows + 1] = '<li><strong>' .. title .. "</strong> &mdash; " .. escapeHTML(addon.author or "") .. "</li>"
		end
	end
	if #rows == 0 then return "" end
	return "<ul>" .. table.concat(rows) .. "</ul>"
end

local function renderMotdAdmins(settings, groups)
	local names = {}
	if type(groups) == "table" then
		for i = 1, #groups do
			local list = settings.admins and settings.admins[groups[i]]
			if type(list) == "table" then
				for j = 1, #list do names[#names + 1] = list[j] end
			end
		end
	end
	table.sort(names)
	local rows = {}
	for i = 1, #names do
		rows[#rows + 1] = "<li>" .. escapeHTML(names[i]) .. "</li>"
	end
	if #rows == 0 then return "" end
	return "<ul>" .. table.concat(rows) .. "</ul>"
end

local function renderMotdError()
	return '<!DOCTYPE html><html><head><meta charset="utf-8"><title>MOTD</title></head>' ..
		'<body style="margin:0;padding:24px;background:#ffffff;color:#333333;font-family:sans-serif;">' ..
		"<h1>ULX4 MOTD</h1><p>Could not render the MOTD settings file.</p></body></html>"
end

function ulx.generateMotdHTML()
	local settings = ulx.motdSettings
	if settings == nil or settings.info == nil then return renderMotdError() end
	if not settings.admins or not settings.addons then ulx.populateMotdData() end

	local hostname = ""
	if GetConVar then
		local cv = GetConVar("hostname")
		if cv and cv.GetString then hostname = cv:GetString() or "" end
	end

	local out = {}
	out[#out + 1] = '<!DOCTYPE html><html><head><meta charset="utf-8">'
	out[#out + 1] = "<title>" .. escapeHTML(hostname) .. "</title>"
	out[#out + 1] = "<style>" .. buildMotdCSS(settings) .. "</style>"
	out[#out + 1] = '</head><body><div class="ulx4-shell">'
	out[#out + 1] = '<header class="ulx4-banner"><h1>' .. escapeHTML(hostname) .. "</h1>"
	local description = settings.info.description
	if description and description ~= "" then
		out[#out + 1] = '<p class="ulx4-tagline">' .. escapeHTML(description) .. "</p>"
	end
	out[#out + 1] = '</header><main class="ulx4-main">'

	for i = 1, #settings.info do
		local section = settings.info[i]
		if type(section) == "table" and section.type then
			local bodyHTML = ""
			if section.type == "text" then
				bodyHTML = renderMotdParagraphs(section.contents)
			elseif section.type == "ordered_list" then
				bodyHTML = renderMotdBulletList(section.contents, true)
			elseif section.type == "list" then
				bodyHTML = renderMotdBulletList(section.contents, false)
			elseif section.type == "mods" then
				bodyHTML = renderMotdAddons(settings)
			elseif section.type == "admins" then
				bodyHTML = renderMotdAdmins(settings, section.contents)
			end
			if section.title and section.title ~= "" then
				out[#out + 1] = '<section class="ulx4-card"><h2>' .. escapeHTML(section.title) .. "</h2>" .. bodyHTML .. "</section>"
			elseif bodyHTML ~= "" then
				out[#out + 1] = '<section class="ulx4-card">' .. bodyHTML .. "</section>"
			end
		end
	end

	out[#out + 1] = '</main><footer class="ulx4-footer">'
	out[#out + 1] = 'Server administration powered by ULX4 &middot; MIT License'
	out[#out + 1] = "</footer></div></body></html>"
	return table.concat(out)
end

function ulx.motdUpdated()
end

local function saveMotdSettings()
	local settings = ulx.motdSettings or {}
	local old = Files.exists(MOTD_FILE) and Files.read(MOTD_FILE) or nil
	local header = old and getCommentHeader(old) or ""
	if header == "" then header = getCommentHeader(DEFAULT_MOTD) end
	local data = {
		info = settings.info or {},
		style = settings.style or {},
	}
	Files.write(MOTD_FILE, header .. Files.makeKeyValues(data))
end

local function loadMotd()
	local raw
	if Files.exists(MOTD_FILE) then
		raw = Files.read(MOTD_FILE)
	else
		raw = DEFAULT_MOTD
		Files.write(MOTD_FILE, raw)
	end
	local parsed = Files.parseKeyValues(Util.stripComments(raw, ";"))
	if not parsed or type(parsed.info) ~= "table" or type(parsed.style) ~= "table" then
		parsed = Files.parseKeyValues(Util.stripComments(DEFAULT_MOTD, ";")) or { info = {}, style = {} }
	end
	ulx.motdSettings = parsed
	ulx.populateMotdData()
end

-------------------------------------------------------------------------------
-- Player votemap list (data/ulx/votemaps.txt)
-------------------------------------------------------------------------------

local VOTEMAPS_FILE = "ulx/votemaps.txt"
local DEFAULT_VOTEMAPS_HEADER = "; Map names listed here can act as either an allow-list or a deny-list\n; depending on the ulx_votemapMapmode setting.\n"
local specifiedMaps = {}

local function getCurrentMapMode()
	local cv = GetConVar and GetConVar("ulx_votemapMapmode") or nil
	if cv and cv.GetInt then
		local ok, v = pcall(cv.GetInt, cv)
		if ok and tonumber(v) then return tonumber(v) end
	end
	return 1
end

local function loadSpecifiedVotemaps(raw)
	for k in pairs(specifiedMaps) do specifiedMaps[k] = nil end
	for _, line in ipairs(splitLines(raw or "")) do
		local l = trim(line)
		if l ~= "" and l:sub(1, 1) ~= ";" then
			l = Util.stripQuotes(l):gsub("%.bsp$", "")
			if l ~= "" then specifiedMaps[l] = true end
		end
	end
end

local function rebuildAllowedVotemaps()
	local maps = ulx.maps or {}
	local mode = getCurrentMapMode()
	local allowed = {}
	local mapSet = {}
	for _, m in ipairs(maps) do mapSet[m] = true end
	if mode == 1 then
		for _, map in ipairs(maps) do
			if not specifiedMaps[map] then allowed[#allowed + 1] = map end
		end
	else
		for map in pairs(specifiedMaps) do
			local exists = mapSet[map]
			if not exists and file and file.Exists then
				local ok, yes = pcall(file.Exists, "maps/" .. map .. ".bsp", "GAME")
				exists = ok and yes == true
			end
			if exists then allowed[#allowed + 1] = map end
		end
		table.sort(allowed)
	end
	ulx.votemaps = allowed
end

local function saveVotemaps(mode)
	mode = tonumber(mode) or getCurrentMapMode()
	local allowed = ulx.votemaps or {}
	local allowedSet = {}
	for _, m in ipairs(allowed) do allowedSet[m] = true end
	local old = Files.exists(VOTEMAPS_FILE) and Files.read(VOTEMAPS_FILE) or nil
	local header = old and getCommentHeader(old) or ""
	if header == "" then header = DEFAULT_VOTEMAPS_HEADER end
	local out = {}
	if mode == 1 then
		-- mode 1 stores the excluded maps
		for _, m in ipairs(ulx.maps or {}) do
			if not allowedSet[m] then out[#out + 1] = m end
		end
	else
		for _, m in ipairs(allowed) do out[#out + 1] = m end
	end
	Files.write(VOTEMAPS_FILE, header .. table.concat(out, "\n") .. (#out > 0 and "\n" or ""))

	for k in pairs(specifiedMaps) do specifiedMaps[k] = nil end
	if mode == 1 then
		for _, m in ipairs(ulx.maps or {}) do
			if not allowedSet[m] then specifiedMaps[m] = true end
		end
	else
		for _, m in ipairs(allowed) do specifiedMaps[m] = true end
	end
end

function ulx.votemapAddMap(map)
	if type(map) == "string" and map ~= "" then
		specifiedMaps[map:gsub("%.bsp$", "")] = true
	end
end

function ulx.clearVotemaps()
	for k in pairs(specifiedMaps) do specifiedMaps[k] = nil end
end

local function loadVotemaps()
	local raw
	if Files.exists(VOTEMAPS_FILE) then
		raw = Files.read(VOTEMAPS_FILE)
	else
		raw = DEFAULT_VOTEMAPS_HEADER
		Files.write(VOTEMAPS_FILE, raw)
	end
	loadSpecifiedVotemaps(raw)
	rebuildAllowedVotemaps()
end

-------------------------------------------------------------------------------
-- Adverts (data/ulx/adverts.txt)
-------------------------------------------------------------------------------

local ADVERTS_FILE = "ulx/adverts.txt"
local DEFAULT_ADVERTS_HEADER = "; Rotating announcements are stored as KeyValues blocks.\n" ..
	"; Include time_on_screen to show the entry as a centre announcement;\n" ..
	"; omit it for regular chat adverts.\n"
local DEFAULT_ADVERTS_BODY = [[
{
	"text" "Welcome to %curmap% on %host%. Have a good game!"
	"red" "120"
	"green" "220"
	"blue" "255"
	"time_on_screen" "8"
	"time" "240"
}
]]

ulx.adverts = ulx.adverts or {}

local function advertTimerName(group)
	return "ULXAdvert" .. type(group) .. tostring(group)
end

local function resolveAdvertMessage(message)
	message = tostring(message or "")
	message = string.gsub(message, "%%curmap%%", tostring((game and game.GetMap and game:GetMap()) or ""))
	local hostname = ""
	if GetConVar then
		local cv = GetConVar("hostname")
		if cv and cv.GetString then hostname = cv:GetString() or "" end
	end
	message = string.gsub(message, "%%host%%", hostname)
	message = string.gsub(message, "%%ulx_version%%", Util.pluginVersionStr("ULX"))
	return message
end

local function doAdvert(group, id)
	local adverts = ulx.adverts
	local list = adverts[group]
	if not list then return end
	if list[id] == nil then
		if list.removed_last then
			list.removed_last = nil
			id = 1
		else
			id = #list
		end
	end
	local info = list[id]
	if not info then return end

	local message = resolveAdvertMessage(info.message)
	if not info.len then
		local lines = splitDisplayLines(message)
		for i = 1, #lines do
			local trimmed = trim(lines[i])
			if trimmed ~= "" then
				if Chat and Chat.color then
					Chat.color(nil, info.color or Color(151, 211, 255), trimmed)
				end
			end
		end
	else
		if Chat and Chat.csay then
			Chat.csay(nil, message, info.color or Color(151, 211, 255), info.len)
		end
	end

	if timer and timer.Create then
		local nextid = math.fmod(id, #list) + 1
		local nextInfo = list[nextid] or list[1]
		if nextInfo then
			timer.Remove(advertTimerName(group))
			timer.Create(advertTimerName(group), tonumber(nextInfo.rpt) or 300, 1, function()
				doAdvert(group, nextid)
			end)
		end
	end
end

function ulx.addAdvert(message, rpt, group, color, len)
	local adverts = ulx.adverts
	local t
	if group then
		t = adverts[tostring(group)]
		if not t then
			t = {}
			adverts[tostring(group)] = t
		end
		group = tostring(group)
	else
		local maxIdx = 0
		for k in pairs(adverts) do
			if type(k) == "number" and k > maxIdx then maxIdx = k end
		end
		group = maxIdx + 1
		adverts[group] = {}
		t = adverts[group]
	end

	table.insert(t, {
		message = tostring(message or ""),
		rpt = tonumber(rpt) or 300,
		color = color or Color(151, 211, 255),
		len = tonumber(len),
	})
	local id = #t

	if timer and timer.Create and not timer.Exists(advertTimerName(group)) then
		timer.Create(advertTimerName(group), tonumber(rpt) or 300, 1, function()
			doAdvert(group, id)
		end)
	end
end

function ulx.clearAdverts()
	local keys = {}
	for key in pairs(ulx.adverts or {}) do keys[#keys + 1] = key end
	if timer and timer.Remove then
		for i = 1, #keys do timer.Remove(advertTimerName(keys[i])) end
	end
	for i = 1, #keys do ulx.adverts[keys[i]] = nil end
end

local function stopAdvertTimers()
	if not timer or not timer.Remove then return end
	for key in pairs(ulx.adverts or {}) do
		timer.Remove(advertTimerName(key))
	end
end

local function startAdvertTimers()
	if not timer or not timer.Create then return end
	for key, list in pairs(ulx.adverts or {}) do
		if type(list) == "table" and #list > 0 then
			timer.Create(advertTimerName(key), tonumber(list[1].rpt) or 300, 1, function()
				doAdvert(key, 1)
			end)
		end
	end
end

local function restartAdvertTimers()
	stopAdvertTimers()
	startAdvertTimers()
end

function ulx.saveAdverts()
	local old = Files.exists(ADVERTS_FILE) and Files.read(ADVERTS_FILE) or nil
	local header = old and getCommentHeader(old) or ""
	if header == "" then header = DEFAULT_ADVERTS_HEADER end

	local keys = {}
	for key in pairs(ulx.adverts or {}) do keys[#keys + 1] = key end
	table.sort(keys, function(a, b)
		local ta, tb = type(a), type(b)
		if ta ~= tb then return ta == "number" end
		if ta == "number" then return a < b end
		return tostring(a) < tostring(b)
	end)

	local chunks = {}
	for _, key in ipairs(keys) do
		local list = ulx.adverts[key]
		local out = {}
		for i = 1, #list do
			local data = list[i]
			local color = data.color or {}
			local r = tonumber(color.r) or 151
			local g = tonumber(color.g) or 211
			local b = tonumber(color.b) or 255
			local block
			if data.len then
				block = "{\n\t\"text\" " .. quoteKV(data.message) ..
					"\n\t\"red\" " .. quoteKV(r) ..
					"\n\t\"green\" " .. quoteKV(g) ..
					"\n\t\"blue\" " .. quoteKV(b) ..
					"\n\t\"time_on_screen\" " .. quoteKV(tonumber(data.len) or 10) ..
					"\n\t\"time\" " .. quoteKV(tonumber(data.rpt) or 300) .. "\n}\n"
			else
				block = "{\n\t\"text\" " .. quoteKV(data.message) ..
					"\n\t\"red\" " .. quoteKV(r) ..
					"\n\t\"green\" " .. quoteKV(g) ..
					"\n\t\"blue\" " .. quoteKV(b) ..
					"\n\t\"time\" " .. quoteKV(tonumber(data.rpt) or 300) .. "\n}\n"
			end
			out[#out + 1] = block
		end
		local chunk = table.concat(out)
		if type(key) == "string" then
			chunk = quoteKV(key) .. "\n{\n\t" .. string.gsub(chunk, "\n", "\n\t") .. "}\n"
		end
		chunks[#chunks + 1] = chunk
	end

	Files.write(ADVERTS_FILE, header .. table.concat(chunks))
end

local function loadAdverts()
	ulx.clearAdverts()
	local raw
	if Files.exists(ADVERTS_FILE) then
		raw = Files.read(ADVERTS_FILE)
	else
		raw = DEFAULT_ADVERTS_HEADER .. DEFAULT_ADVERTS_BODY
		Files.write(ADVERTS_FILE, raw)
	end
	local data_root = Files.parseKeyValues(Util.stripComments(raw, ";"))
	if type(data_root) ~= "table" then
		ulx.saveAdverts()
		return
	end

	local numericKeys, stringKeys = {}, {}
	for key, value in pairs(data_root) do
		if type(key) == "number" and type(value) == "table" then
			numericKeys[#numericKeys + 1] = key
		elseif type(key) == "string" and type(value) == "table" then
			stringKeys[#stringKeys + 1] = key
		end
	end
	table.sort(numericKeys)
	table.sort(stringKeys)

	local function loadRow(row, group)
		if type(row) ~= "table" then return end
		local color = Color(
			tonumber(row.red) or 151,
			tonumber(row.green) or 211,
			tonumber(row.blue) or 255
		)
		ulx.addAdvert(row.text or "(empty announcement)", tonumber(row.time) or 300, group, color, tonumber(row.time_on_screen))
	end

	for _, key in ipairs(numericKeys) do
		loadRow(data_root[key], nil)
	end
	for _, key in ipairs(stringKeys) do
		local group = data_root[key]
		for i = 1, #group do
			loadRow(group[i], key)
		end
	end
end

-------------------------------------------------------------------------------
-- Settings state for the GUI + mutation actions
-------------------------------------------------------------------------------

local function serializeAdverts()
	local singles, groups = {}, {}
	for key in pairs(ulx.adverts or {}) do
		if type(key) == "number" then singles[#singles + 1] = key
		elseif type(key) == "string" then groups[#groups + 1] = key end
	end
	table.sort(singles)
	table.sort(groups)

	local function serializeList(key)
		local list = ulx.adverts[key]
		local items = {}
		for i = 1, #list do
			local it = list[i]
			local color = it.color or {}
			items[#items + 1] = {
				index = i,
				message = tostring(it.message or ""),
				rpt = tonumber(it.rpt) or 300,
				len = tonumber(it.len),
				r = tonumber(color.r) or 151,
				g = tonumber(color.g) or 211,
				b = tonumber(color.b) or 255,
			}
		end
		return items
	end

	local out = {}
	-- Sort single adverts alphabetically by their message.
	table.sort(singles, function(a, b)
		local ma = ulx.adverts[a] and ulx.adverts[a][1] and ulx.adverts[a][1].message or ""
		local mb = ulx.adverts[b] and ulx.adverts[b][1] and ulx.adverts[b][1].message or ""
		return string.lower(ma) < string.lower(mb)
	end)
	for _, key in ipairs(singles) do
		out[#out + 1] = { key = key, is_string = false, items = serializeList(key) }
	end
	for _, key in ipairs(groups) do
		out[#out + 1] = { key = key, is_string = true, items = serializeList(key) }
	end
	return out
end

function Settings.getState()
	local motd = ulx.motdSettings or {}
	return {
		gimps = copyArray(ulx.gimpSays),
		banreasons = copyArray(ulx.common_kick_reasons),
		banmessage = tostring(Bans.BanMessage or ""),
		motd = {
			info = sanitizeForNet(motd.info) or {},
			style = sanitizeForNet(motd.style) or {},
		},
		votemaps = copyArray(ulx.votemaps),
		allmaps = copyArray(ulx.maps),
		mapmode = getCurrentMapMode(),
		adverts = serializeAdverts(),
		sandbox = (API.sandbox and API.sandbox.getState) and API.sandbox.getState() or { enabled = false },
	}
end

function Settings.getMotdHTML()
	return ulx.generateMotdHTML()
end

local function clampColor(v)
	v = math.floor(tonumber(v) or 0)
	if v < 0 then v = 0 elseif v > 255 then v = 255 end
	return v
end

local function resolveAdvertKey(data)
	if data.group_is_string then
		return tostring(data.group or "")
	end
	return tonumber(data.group)
end

function Settings.applyAction(ply, action, data)
	data = data or {}

	if action == "add_gimp" then
		local text = trim(data.text)
		if text == "" then error("Gimp saying cannot be empty") end
		if ulx.addGimpSay then ulx.addGimpSay(text) else table.insert(ulx.gimpSays, text) end
		saveGimps()
		return "saved"

	elseif action == "remove_gimp" then
		local index = tonumber(data.index)
		if not index or not ulx.gimpSays[index] then error("Invalid gimp saying") end
		table.remove(ulx.gimpSays, index)
		saveGimps()
		return "saved"

	elseif action == "add_banreason" then
		local text = trim(data.text)
		if text == "" then error("Kick/ban reason cannot be empty") end
		ulx.addKickReason(text)
		saveKickReasons()
		return "saved"

	elseif action == "remove_banreason" then
		local index = tonumber(data.index)
		if not index or not ulx.common_kick_reasons[index] then error("Invalid kick/ban reason") end
		table.remove(ulx.common_kick_reasons, index)
		saveKickReasons()
		return "saved"

	elseif action == "save_banmessage" then
		saveBanMessage(data.message)
		return "saved"

	elseif action == "save_motdsettings" then
		local incoming = data.settings
		if type(incoming) ~= "table" or type(incoming.info) ~= "table" or type(incoming.style) ~= "table" then
			error("Invalid MOTD settings")
		end
		ulx.motdSettings = {
			info = sanitizeForNet(incoming.info) or {},
			style = sanitizeForNet(incoming.style) or {},
		}
		ulx.populateMotdData()
		saveMotdSettings()
		ulx.motdUpdated()
		return "saved"

	elseif action == "set_votemaps" then
		local incoming = data.maps
		if type(incoming) ~= "table" then error("Invalid votemap list") end
		local allowedSet = {}
		for i = 1, #incoming do
			local name = trim(incoming[i]):gsub("%.bsp$", "")
			if name ~= "" then allowedSet[name] = true end
		end
		local newAllowed = {}
		for _, m in ipairs(ulx.maps or {}) do
			if allowedSet[m] then newAllowed[#newAllowed + 1] = m end
		end
		ulx.votemaps = newAllowed
		saveVotemaps(getCurrentMapMode())
		return "saved"

	elseif action == "add_advert" then
		local message = trim(data.message)
		if message == "" then error("Advert message cannot be empty") end
		local rpt = math.max(1, math.floor(tonumber(data.rpt) or 300))
		local len = tonumber(data.len)
		if len and len <= 0 then len = nil end
		local color = Color(clampColor(data.r), clampColor(data.g), clampColor(data.b))
		local key
		if data.group_is_string and tostring(data.group or "") ~= "" then
			key = tostring(data.group)
			ulx.adverts[key] = ulx.adverts[key] or {}
			table.insert(ulx.adverts[key], { message = message, rpt = rpt, color = color, len = len })
		else
			local maxIdx = 0
			for k in pairs(ulx.adverts) do
				if type(k) == "number" and k > maxIdx then maxIdx = k end
			end
			key = maxIdx + 1
			ulx.adverts[key] = {}
			table.insert(ulx.adverts[key], { message = message, rpt = rpt, color = color, len = len })
		end
		restartAdvertTimers()
		ulx.saveAdverts()
		return "saved"

	elseif action == "update_advert" then
		local key = resolveAdvertKey(data)
		local index = tonumber(data.index)
		local list = key ~= nil and ulx.adverts[key] or nil
		local entry = list and list[index]
		if not entry then error("Invalid advert") end
		local message = trim(data.message)
		if message == "" then error("Advert message cannot be empty") end
		entry.message = message
		entry.rpt = math.max(1, math.floor(tonumber(data.rpt) or entry.rpt or 300))
		entry.len = tonumber(data.len)
		if entry.len and entry.len <= 0 then entry.len = nil end
		entry.color = Color(clampColor(data.r), clampColor(data.g), clampColor(data.b))
		restartAdvertTimers()
		ulx.saveAdverts()
		return "saved"

	elseif action == "remove_advert" then
		local key = resolveAdvertKey(data)
		local index = tonumber(data.index)
		local list = key ~= nil and ulx.adverts[key] or nil
		if not list or not list[index] then error("Invalid advert") end
		if index == #list then list.removed_last = true end
		table.remove(list, index)
		if #list == 0 then
			ulx.adverts[key] = nil
			if timer and timer.Remove then timer.Remove(advertTimerName(key)) end
		end
		restartAdvertTimers()
		ulx.saveAdverts()
		return "saved"

	elseif action == "move_advert" then
		local key = resolveAdvertKey(data)
		local index = tonumber(data.index)
		local direction = tonumber(data.direction) or 0
		local list = key ~= nil and ulx.adverts[key] or nil
		if not list or not list[index] then error("Invalid advert") end
		local target = index + (direction < 0 and -1 or 1)
		if target >= 1 and target <= #list then
			list[index], list[target] = list[target], list[index]
			restartAdvertTimers()
			ulx.saveAdverts()
		end
		return "saved"

	elseif action == "save_gimps" then
		saveGimps()
		return "saved"
	elseif action == "save_banreasons" then
		saveKickReasons()
		return "saved"
	end

	error("Unknown settings action: " .. tostring(action))
end

-------------------------------------------------------------------------------
-- Initialization
-------------------------------------------------------------------------------

-- Legacy config.txt format: "ulx <setting> <value>" lines (optionally per map/gamemode).
local function applyConfigText(raw)
	if not raw then return end
	raw = string.gsub(tostring(raw), ";[^\n]*", "")
	for line in (raw .. "\n"):gmatch("(.-)\r?\n") do
		local tokens = Util.splitArgs(line)
		if #tokens >= 3 and string.lower(tokens[1]) == "ulx" then
			local cvarName = "ulx_" .. string.lower(tokens[2])
			local cv = GetConVar and GetConVar(cvarName)
			if cv and cv.SetString then
				pcall(cv.SetString, cv, tokens[3])
			end
		end
	end
end

local function formatConfigValue(value)
	value = tostring(value or "")
	if value == "" then return '""' end
	if value:find("[%s;\"]") then
		return '"' .. value .. '"'
	end
	return value
end

local function splitConfigValue(rest)
	if rest:sub(1, 1) == '"' then
		local closeAt = rest:find('"', 2, true)
		if not closeAt then return nil, nil end
		return rest:sub(1, closeAt), rest:sub(closeAt + 1)
	end
	return rest:match("^([^%s;]+)(.*)$")
end

-- Persist a cvar changed from the GUI back into data/ulx/config.txt so the
-- legacy config loader does not revert it on the next map load.
function Settings.writeConfigValue(svName, value)
	svName = string.lower(tostring(svName or ""))
	if svName:sub(1, 4) ~= "ulx_" then return false end
	local name = svName:sub(5)
	local entry = ulx.cvars and ulx.cvars[name] or nil
	if not entry then return false end
	local displayName = tostring(entry.original or name)
	local configKey = string.lower(displayName)

	local lines = {}
	if Files.exists("ulx/config.txt") then
		for line in (Files.read("ulx/config.txt") .. "\n"):gmatch("(.-)\r?\n") do
			lines[#lines + 1] = line
		end
		if #lines > 0 and lines[#lines] == "" then lines[#lines] = nil end
	end

	local formatted = formatConfigValue(value)
	local found, changed = false, false
	for i = 1, #lines do
		local line = lines[i]
		local prefix, key, sep, rest = line:match("^(%s*[Uu][Ll][Xx]%s+)([^%s;]+)(%s+)(.-)$")
		if prefix and (string.lower(key) == name or string.lower(key) == configKey) then
			local _, tail = splitConfigValue(rest)
			if tail ~= nil then
				local newLine = prefix .. key .. sep .. formatted .. tail
				if newLine ~= line then
					lines[i] = newLine
					changed = true
				end
				found = true
			end
		end
	end

	if not found then
		lines[#lines + 1] = "ulx " .. displayName .. " " .. formatted
		changed = true
	end

	if not changed then return true end
	Files.write("ulx/config.txt", table.concat(lines, "\n") .. "\n")
	return true
end

local function loadConfigs()
	if Files.exists("ulx/config.txt") then
		applyConfigText(Files.read("ulx/config.txt"))
	end
	local gm = (GAMEMODE and GAMEMODE.Name and string.lower(tostring(GAMEMODE.Name))) or ""
	if gm ~= "" then
		local path = "ulx/gamemodes/" .. gm .. "/config.txt"
		if Files.exists(path, "DATA") then applyConfigText(Files.read(path, "DATA")) end
	end
	local map = (game and game.GetMap and game:GetMap()) or ""
	if map ~= "" then
		local path = "ulx/maps/" .. map .. "/config.txt"
		if Files.exists(path, "DATA") then applyConfigText(Files.read(path, "DATA")) end
	end
end

if file and file.CreateDir then
	pcall(file.CreateDir, "ulx")
end

loadConfigs()
loadGimps()
loadKickReasons()
loadBanMessage()
loadMotd()
loadVotemaps()
loadAdverts()

hook.Add(API.hooks.ReplicatedCvarChanged, "ULX4_SettingsVotemapMode", function(sv, cl, ply, old, new)
	if string.lower(tostring(cl or "")) == "ulx_votemapmapmode" then
		saveVotemaps(tonumber(new) or 1)
	end
end)
