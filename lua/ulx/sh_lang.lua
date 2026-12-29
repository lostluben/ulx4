local _scrap_0 = [=[Class: Lang
A class used for dealing with translated messages.
]=]
do
  local _class_0
  local parseAndVerifyLangTxt, loadPhrasesForLang, init
  local _base_0 = {
    CurrentLanguage = nil,
    BackupLanguage = nil,
    Phrases = { },
    SetLanguage = function(self, language, backupLanguage)
      ulx.UtilX.CheckArg("Language.SetLanguage", 1, "string", language)
      ulx.UtilX.CheckArg("Language.SetLanguage", 2, {
        "string",
        "nil"
      }, backupLanguage)
      self.CurrentLanguage = language:lower()
      if backupLanguage then
        self.BackupLanguage = backupLanguage:lower()
      end
      local primaryPhrases, errPrimary = loadPhrasesForLang(self.CurrentLanguage)
      if self.BackupLanguage and self.BackupLanguage ~= self.CurrentLanguage then
        local secondaryPhrases, errSecondary = loadPhrasesForLang(self.BackupLanguage)
        if secondaryPhrases then
          primaryPhrases = ulx.TableX.UnionByKey(secondaryPhrases, primaryPhrases or { }, true)
        end
      end
      if not primaryPhrases then
        return false, errPrimary
      end
      self.Phrases = primaryPhrases
      return true
    end,
    GetPhrase = function(self, phraseName)
      return self.Phrases[phraseName]
    end,
    GetMutatedPhrase = function(self, phraseName, data)
      local phrase = self:GetPhrase(phraseName)
      if not phrase then
        return nil
      end
      local mutatedPhrase = phrase:gsub("{.-}", function(placeholder)
        return self:processPlaceholder(placeholder, data)
      end)
      return ulx.UtilX.Trim(mutatedPhrase)
    end,
    GetColoredMutatedPhrase = function(self, phraseName, data)
      local phrase = self:GetPhrase(phraseName)
      if not phrase then
        return nil
      end
      local default = data.COLOR_DEFAULT
      local default_replaced = data.COLOR_DEFAULT_REPLACED
      local len = #phrase
      local curIdx = 1
      local pieces = { }
      local color = nil
      local lastColor = false
      local txt = nil
      while curIdx <= len do
        local start, stop = phrase:find("{.-}", curIdx)
        if not start or start > curIdx then
          txt = phrase:sub(curIdx, (start or 0) - 1)
          color = default
          lastColor = self:insertColoredString(pieces, color, txt, lastColor)
          if not start then
            break
          end
        end
        local placeholder = phrase:sub(start, stop)
        local placeholderName
        txt, placeholderName = self:processPlaceholder(placeholder, data)
        color = data["COLOR_" .. tostring(placeholderName)] or default_replaced or default
        lastColor = self:insertColoredString(pieces, color, txt, lastColor)
        curIdx = stop + 1
      end
      return pieces
    end,
    insertColoredString = function(self, pieces, color, txt, lastColor)
      if color ~= lastColor and txt:find("%S") then
        table.insert(pieces, color)
        table.insert(pieces, txt)
        return color
      else
        local _update_0 = #pieces
        pieces[_update_0] = pieces[_update_0] .. txt
        return lastColor
      end
    end,
    processPlaceholder = function(self, placeholder, data)
      local curPos = placeholder:find("|", 3, true) or #placeholder
      local placeholderName = placeholder:sub(2, curPos - 1)
      local mutatorFnsAndArgs = { }
      while placeholder:sub(curPos, curPos) == "|" do
        local nextPos = placeholder:find("|", curPos + 2, true) or #placeholder
        local functionBlock = placeholder:sub(curPos + 1, nextPos - 1)
        local fn, args = self:getFnAndArgs(functionBlock, mutated)
        table.insert(mutatorFnsAndArgs, {
          fn,
          args
        })
        curPos = nextPos
      end
      local replacement = data[placeholderName]
      local mutated = self:pipeMutators(replacement, mutatorFnsAndArgs)
      if type(mutated) == "table" then
        mutated = self:listPipeMutators(replacement, mutatorFnsAndArgs)
      end
      return mutated, placeholderName
    end,
    getFnAndArgs = function(self, functionBlock, txt)
      local curPos = functionBlock:find(":", 2, true) or #functionBlock + 1
      local functionName = functionBlock:sub(1, curPos - 1)
      local args = { }
      while functionBlock:sub(curPos, curPos) == ":" do
        local nextPos = functionBlock:find(":", curPos + 1, true) or #functionBlock + 1
        local arg = functionBlock:sub(curPos + 1, nextPos - 1)
        table.insert(args, arg)
        curPos = nextPos
      end
      return self.__class.Mutators[functionName], args
    end,
    listPipeMutators = function(self, list, ...)
      local str = ""
      for i = 1, #list - 2 do
        str = str .. (self:pipeMutators(list[i], ...) .. ", ")
      end
      if #list > 1 then
        local mutated = self:pipeMutators(list[#list - 1], ...)
        local conjuction = " " .. self:GetPhrase("AND") .. " "
        str = str .. (mutated .. conjuction)
      end
      str = str .. self:pipeMutators(list[#list], ...)
      return str
    end,
    pipeMutators = function(self, replacement, mutatorFnsAndArgs)
      for _index_0 = 1, #mutatorFnsAndArgs do
        local mutatorFnAndArgs = mutatorFnsAndArgs[_index_0]
        local fn = mutatorFnAndArgs[1]
        local args = mutatorFnAndArgs[2]
        replacement = fn(replacement, unpack(args))
      end
      return replacement
    end
  }
  _base_0.__index = _base_0
  _class_0 = setmetatable({
    __init = function(self, language, backupLanguage)
      return self:SetLanguage(language, backupLanguage)
    end,
    __base = _base_0,
    __name = "Lang"
  }, {
    __index = _base_0,
    __call = function(cls, ...)
      local _self_0 = setmetatable({}, _base_0)
      cls.__init(_self_0, ...)
      return _self_0
    end
  })
  _base_0.__class = _class_0
  local self = _class_0
  self.StaticLanguage = nil
  self.Mutators = { }
  parseAndVerifyLangTxt = function(txt)
    local phrases = util.JSONToTable(txt)
    if not phrases then
      return false, "Unable to parse JSON"
    end
    local types = tableshape.types
    local dictionary = types.map_of(types.string, types.string)
    local valid, err = dictionary:check_value(phrases)
    if not valid then
      return false, err
    end
    return phrases
  end
  loadPhrasesForLang = function(lang)
    local langFiles = ulx.Directory.GetFiles("locale", lang .. ".json", true)
    local phraseAccum = { }
    if #langFiles == 0 then
      return false, "Language files do not exist"
    end
    for _index_0 = 1, #langFiles do
      local _continue_0 = false
      repeat
        local langFile = langFiles[_index_0]
        local txt = ulx.File.ReadAllText(langFile)
        local phrases, err = parseAndVerifyLangTxt(txt)
        if not phrases then
          print(err)
          _continue_0 = true
          break
        end
        ulx.TableX.UnionByKey(phraseAccum, phrases, true)
        _continue_0 = true
      until true
      if not _continue_0 then
        break
      end
    end
    return phraseAccum
  end
  init = function()
    local lang = ulx.CoreConfig.Language
    self.__class.StaticLanguage = ulx.Lang(lang, "english")
  end
  ulx.RegisterInitCallback(init)
  local _scrap_1 = [=[	Function: AddMutator
	TODO
	]=]
  self.AddMutator = function(name, func)
    self.Mutators[name] = func
  end
  self.GetPhrase = function(phraseName)
    return self.StaticLanguage:GetPhrase(phraseName)
  end
  self.GetMutatedPhrase = function(phraseName, data)
    return self.StaticLanguage:GetMutatedPhrase(phraseName, data)
  end
  self.GetColoredMutatedPhrase = function(phraseName, data)
    return self.StaticLanguage:GetColoredMutatedPhrase(phraseName, data)
  end
  _scrap_1 = [=[	Function: SetLanguage
	TODO
	]=]
  _scrap_1 = [=[	Function: GetPhrase
	TODO
	]=]
  _scrap_1 = [=[	Function: GetMutatedPhrase
	TODO
	]=]
  _scrap_1 = [=[	Function: GetColoredMutatedPhrase
	TODO
	COLOR_DEFAULT
	COLOR_DEFAULT_REPLACED
	COLOR_<place holder name>
	]=]
  ulx.Lang = _class_0
  return _class_0
end
