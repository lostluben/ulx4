local _scrap_0 = [=[File: Mutators
A file containing mutators which are added to <Lang>.
]=]
local Mutators
do
  local _class_0
  local _base_0 = {
    NonZero = function(numToCheck, strIfNonZero, strOtherwise)
      if strIfNonZero == nil then
        strIfNonZero = ""
      end
      if strOtherwise == nil then
        strOtherwise = ""
      end
      local typ = type(toCheck)
      if typ ~= "number" and typ ~= "nil" then
        return ""
      end
      if numToCheck == nil or numToCheck == 0 then
        return strOtherwise:format(numToCheck)
      else
        return strIfNonZero:format(numToCheck)
      end
    end,
    Single = function(toCheck, strIfSingle, strOtherwise)
      if strIfSingle == nil then
        strIfSingle = ""
      end
      if strOtherwise == nil then
        strOtherwise = ""
      end
      local typ = type(toCheck)
      if typ ~= "table" and typ ~= "string" then
        return ""
      end
      return #toCheck == 1 and strIfSingle or strOtherwise
    end
  }
  _base_0.__index = _base_0
  _class_0 = setmetatable({
    __init = function() end,
    __base = _base_0,
    __name = "Mutators"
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
  local _scrap_1 = [=[	Mutator: NonZero
	Tests for non-nil and non-zero.

	Accepts:
		A *number*.

	Parameters:
		1 - A *string* which is formatted with the passed number, if the number is non-zero. Defaults to _""_ (an empty string).
		2 - A *string* which is formatted with the passed number, if the number is zero or nil. Defaults to _""_ (an empty string).

	Example:
		"Slap {DAMAGE|NonZero:for %i damage}" -> Shows "Slap for 3 damage" if 3 is passed for DAMAGE.

		"Slap {DAMAGE|NonZero:for %i damage}" -> Shows "Slap" if 0 or nil is passed for DAMAGE.
	]=]
  _scrap_1 = [=[	Mutator: Single
	TODO
	]=]
  Mutators = _class_0
end
for name, fn in pairs(Mutators.__base) do
  if name:sub(1, 1) ~= "_" then
    ulx.Lang.AddMutator(name, fn)
  end
end
