local _scrap_0 = [=[Class: Plugin

Used to create a new ULX plugin. Stores plugin configuration information as well and offers an API to interact with ULX.
]=]
do
  local _class_0
  local _base_0 = {
    Name = "Unknown",
    Author = "Unknown",
    Description = "Not set",
    Category = "Unknown",
    ReleaseVersion = "0.0.0",
    AddCommand = function(self, name, callback)
      do
        local _with_0 = Commmand()
        _with_0.Category = self.Category
        return _with_0
      end
    end
  }
  _base_0.__index = _base_0
  _class_0 = setmetatable({
    __init = function() end,
    __base = _base_0,
    __name = "Plugin"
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
  local _scrap_1 = [=[	Variables: Plugin Variables
	All these variables are optional.

		Name           - A *string* name of the plugin.
		Author         - A *string* author of the plugin.
		Description    - A *string* description of the plugin.
		Category       - A *string* category of the plugin. Use a single word category for grouping similar plugins together.
		                 E.G., "Fun", "Utility", "Teleport". Use the singular version of whatever word you use.
		ReleaseVersion - A *string* version of the plugin. We recommend using <Semantic Versioning at http://semver.org>.
	]=]
  ulx.Plugin = _class_0
  return _class_0
end
