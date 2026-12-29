local dataFolder = "data/"
local verifyAndRemoveDataFolder
verifyAndRemoveDataFolder = function(path)
  assert(path:sub(1, #dataFolder) == dataFolder, "cannot write outside of data directory")
  return path:sub(#dataFolder + 1)
end
local _scrap_0 = [=[Class: File

An adapter class used for file accesses. This is necessary because Garry's API changes frequently.
]=]
do
  local _class_0
  local _base_0 = { }
  _base_0.__index = _base_0
  _class_0 = setmetatable({
    __init = function() end,
    __base = _base_0,
    __name = "File"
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
  local _scrap_1 = [=[	Function: Exists
	TODO
	]=]
  self.Exists = function(path, mount)
    if mount == nil then
      mount = "GAME"
    end
    return file.Exists(path, mount)
  end
  _scrap_1 = [=[	Function: ReadAllText
	TODO
	]=]
  self.ReadAllText = function(path, mount)
    if mount == nil then
      mount = "GAME"
    end
    return file.Read(path, mount)
  end
  _scrap_1 = [=[	Function: WriteAllText
	TODO
	]=]
  self.WriteAllText = function(path, txt, mount)
    if mount == nil then
      mount = "GAME"
    end
    if mount == "GAME" then
      path = verifyAndRemoveDataFolder(path)
    end
    return file.Write(path, txt)
  end
  _scrap_1 = [=[	Function: Delete
	TODO
	]=]
  self.Delete = function(path, mount)
    if mount == nil then
      mount = "GAME"
    end
    if mount == "GAME" then
      path = verifyAndRemoveDataFolder(path)
    end
    return file.Delete(path)
  end
  ulx.File = _class_0
end
_scrap_0 = [=[Class: Directory

An adapter class used for directory accesses. This is necessary because Garry's API changes frequently.
]=]
do
  local _class_0
  local GetFilesHelper
  local _base_0 = { }
  _base_0.__index = _base_0
  _class_0 = setmetatable({
    __init = function() end,
    __base = _base_0,
    __name = "Directory"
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
  local _scrap_1 = [=[	Function: GetFiles
	TODO
	]=]
  self.GetFiles = function(path, searchPattern, searchRecursive, mount)
    if path == nil then
      path = ""
    end
    if searchPattern == nil then
      searchPattern = "*"
    end
    if searchRecursive == nil then
      searchRecursive = false
    end
    if mount == nil then
      mount = "GAME"
    end
    local files = GetFilesHelper(path, searchPattern, searchRecursive, mount, { })
    return files
  end
  _scrap_1 = [=[	Function: CreateDirectory
	TODO
	]=]
  self.CreateDirectory = function(path)
    path = verifyAndRemoveDataFolder(path)
    return file.CreateDir(path)
  end
  GetFilesHelper = function(path, searchPattern, searchRecursive, mount, filesAccum)
    if path ~= "" and path:sub(-1) ~= "\\" then
      path = path .. "/"
    end
    local files = file.Find(path .. searchPattern, mount)
    local dummy, dirs = file.Find(path .. "*", mount)
    for _index_0 = 1, #files do
      local file = files[_index_0]
      table.insert(filesAccum, path .. file)
    end
    if searchRecursive then
      for _index_0 = 1, #dirs do
        local dir = dirs[_index_0]
        GetFilesHelper(path .. dir, searchPattern, searchRecursive, mount, filesAccum)
      end
    end
    return filesAccum
  end
  ulx.Directory = _class_0
end
_scrap_0 = [=[Class: Path

A static class used for path helper utilities.
]=]
do
  local _class_0
  local _base_0 = { }
  _base_0.__index = _base_0
  _class_0 = setmetatable({
    __init = function() end,
    __base = _base_0,
    __name = "Path"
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
  local _scrap_1 = [=[	Function: GetFileNameWithoutExtension
	TODO
	]=]
  self.GetFileNameWithoutExtension = function(path)
    local reversedPath = path:reverse()
    local posLastSlash = -(reversedPath:find("/", 1, true) or 0)
    if posLastSlash == -1 then
      return ""
    end
    local posLastDot = -(reversedPath:find(".", 1, true) or 0)
    return path:sub(posLastSlash + 1, posLastDot - 1)
  end
  ulx.Path = _class_0
  return _class_0
end
