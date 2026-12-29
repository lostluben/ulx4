--[[
	ULX 4 GUI shared core

	Defines the shared namespace, network string, dark theme palette and the
	built-in bilingual locale helpers ("english" / "sh_chinese").
]]

ulx = ulx or {}
ulx.GUI = ulx.GUI or {}

local GUI = ulx.GUI

GUI.NET = "ulx4_gui"

GUI.Locales = GUI.Locales or {}
GUI.Languages = { "english", "sh_chinese" }

-- Dark theme palette (buttons use pink-purple accent, text is white)
GUI.COLOR_BG = Color(20, 20, 25)
GUI.COLOR_PANEL = Color(31, 31, 39)
GUI.COLOR_PANEL_ALT = Color(40, 40, 50)
GUI.COLOR_HEADER = Color(26, 26, 33)
GUI.COLOR_ACCENT = Color(255, 105, 220)
GUI.COLOR_ACCENT_HOVER = Color(255, 148, 238)
GUI.COLOR_ACCENT_DIM = Color(126, 60, 112)
GUI.COLOR_TEXT = Color(246, 246, 252)
GUI.COLOR_WHITE = Color(255, 255, 255)
GUI.COLOR_TEXT_DIM = Color(168, 168, 184)
GUI.COLOR_BORDER = Color(62, 62, 80)
GUI.COLOR_OK = Color(132, 232, 152)
GUI.COLOR_ERR = Color(255, 118, 118)

local function detectDefaultLanguage()
	if CLIENT and GetConVar then
		local cv = GetConVar("gmod_language")
		if cv then
			local lang = string.lower(tostring(cv:GetString() or ""))
			if lang:find("zh", 1, true) or lang:find("chinese", 1, true) or lang == "cn" or lang:find("chs", 1, true) then
				return "sh_chinese"
			end
		end
	end
	return "english"
end

function GUI.GetLanguage()
	if CLIENT then
		local lang = cookie.GetString("ulx4_language", detectDefaultLanguage())
		if not GUI.Locales[lang] then
			lang = detectDefaultLanguage()
		end
		return lang
	end
	return "english"
end

function GUI.SetLanguage(lang)
	if not GUI.Locales[lang] then return end
	if CLIENT then
		cookie.Set("ulx4_language", lang, 60 * 60 * 24 * 365)
	end
end

-- Locale lookup with English fallback.
function GUI.T(key, ...)
	local lang = GUI.GetLanguage()
	local loc = GUI.Locales[lang] or GUI.Locales.english or {}
	local str = loc[key]
	if str == nil then
		str = (GUI.Locales.english or {})[key] or key
	end
	local argc = select("#", ...)
	if argc > 0 then
		local ok, formatted = pcall(string.format, str, ...)
		if ok then return formatted end
	end
	return str
end

function GUI.IsChinese()
	return GUI.GetLanguage() == "sh_chinese"
end

local function cnAPI()
	return ulx4 and ulx4.cn or nil
end

-- Chinese localization helpers for concrete command/permission options
function GUI.LocCategory(cat)
	if type(cat) ~= "string" then return cat end
	local cn = cnAPI()
	if GUI.IsChinese() and cn and cn.category then
		return cn.category(cat)
	end
	return cat
end

function GUI.LocCommandTitle(cmd)
	local cn = cnAPI()
	local name = type(cmd) == "table" and (cmd.name or cmd.cmd) or cmd
	if GUI.IsChinese() and cn and cn.commandTitle then
		local title = cn.commandTitle(name)
		if title and title ~= "" then return title end
	end
	if type(cmd) == "table" then
		return (string.gsub(tostring(cmd.cmd or cmd.name or ""), "^ulx%s+", ""))
	end
	return tostring(name or "")
end

function GUI.LocCommandHelp(cmd)
	local cn = cnAPI()
	local name = type(cmd) == "table" and (cmd.name or cmd.cmd) or cmd
	local fallback = type(cmd) == "table" and (cmd.help or "") or ""
	if GUI.IsChinese() and cn and cn.commandHelp then
		local text = cn.commandHelp(name, nil)
		if text and text ~= "" then return text end
	end
	return fallback
end

function GUI.LocHint(hint)
	if type(hint) ~= "string" then return hint or "" end
	local cn = cnAPI()
	if GUI.IsChinese() and cn and cn.hint then
		return cn.hint(hint)
	end
	return hint
end

function GUI.LocParamType(t)
	local cn = cnAPI()
	if GUI.IsChinese() and cn and cn.paramType then
		return cn.paramType(t)
	end
	return tostring(t or "")
end

function GUI.LocAccessCategory(cat)
	local cn = cnAPI()
	if GUI.IsChinese() and cn and cn.accessCategory then
		return cn.accessCategory(cat or "Other")
	end
	if not cat or cat == "" then return "Other" end
	return cat
end

function GUI.LocAccessName(access)
	local cn = cnAPI()
	if GUI.IsChinese() and cn and cn.accessName then
		return cn.accessName(access)
	end
	return nil
end

function GUI.LocAccessDescription(desc, access)
	local cn = cnAPI()
	if GUI.IsChinese() and cn and cn.accessDescription then
		return cn.accessDescription(desc, access)
	end
	return desc or ""
end
