local _scrap_0 = [=[File: Player
Helpers for dealing with player objects
]=]
_scrap_0 = [=[Function: IsServerConsole
TODO
]=]
ulx.IsServerConsole = function(obj)
  return obj and obj.EntIndex and obj:EntIndex() == 0
end
