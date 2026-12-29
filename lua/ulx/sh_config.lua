local _scrap_0 = [=[Class: Config
A class used for configuration setting management.
]=]
do
  local _class_0
  local _base_0 = {
    LoadAndUseDefaults = function(self, defaults)
      local success, msg = self:Load()
      self.Values = self.Values or { }
      self.Values = ulx.TableX.UnionByKey(defaults, self.Values)
      return success, msg
    end,
    LoadAndUseDefaultsIfBadFile = function(self, defaults)
      local success, msg = self:Load()
      if not success then
        self.Values = defaults
      end
      return success, msg
    end,
    Load = function(self)
      if not ulx.File.Exists(self.Path) then
        return false, "File does not exist"
      end
      local txt = ulx.File.ReadAllText(self.Path)
      local data = util.JSONToTable(txt)
      if not data then
        return false, "File is not valid JSON"
      end
      if self.Shape then
        local valid, msg = self.Shape.check_value(data)
        if not valid then
          return false, msg
        end
      end
      self.Values = data
    end,
    Save = function(self)
      local txt = util.TableToJSON(self.Values)
      return ulx.File.WriteAllText(self.Path, txt)
    end
  }
  _base_0.__index = _base_0
  _class_0 = setmetatable({
    __init = function(self, Name, Shape)
      self.Name, self.Shape = Name, Shape
      ulx.UtilX.CheckArg("Config", 1, "string", self.Name)
      ulx.UtilX.CheckArg("Config", 2, {
        "nil",
        tableshape.BaseType
      }, self.Shape)
      self.Path = "data/ulx/config/" .. tostring(self.Name) .. ".json.txt"
    end,
    __base = _base_0,
    __name = "Config"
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
  self.__base.__index = function(self, key)
    local base = getmetatable(self)
    local fromBase = base[key]
    if fromBase ~= nil then
      return fromBase
    end
    local values = rawget(self, "Values")
    if values then
      return values[key]
    end
  end
  self.__base.__newindex = function(self, key, value)
    local values = self.Values
    if values and not ulx.TableX.HasValueI({
      "Name",
      "Shape",
      "Values",
      "Path"
    }, key) then
      values[key] = value
    else
      return rawset(self, key, value)
    end
  end
  local _scrap_1 = [=[	Function: new
	TODO
	]=]
  _scrap_1 = [=[	Function: LoadAndUseDefaults
	TODO
	]=]
  _scrap_1 = [=[	Function: LoadAndUseDefaultsIfBadFile
	TODO
	]=]
  _scrap_1 = [=[	Function: Load
	TODO
	]=]
  _scrap_1 = [=[	Function: Save
	TODO
	]=]
  ulx.Config = _class_0
  return _class_0
end
