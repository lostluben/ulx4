local _scrap_0 = [=[Class: UtilX
A static class used for utility functions that are not specific to Garry's Mod.

Depends On:
	* <TableX>
]=]
do
  local _class_0
  local VardumpHelper, timeCodesRaw, timeCodeLanguageMapping, timeCodes, fillTimeCodes, expectedToStrings
  local _base_0 = { }
  _base_0.__index = _base_0
  _class_0 = setmetatable({
    __init = function() end,
    __base = _base_0,
    __name = "UtilX"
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
  local _scrap_1 = [=[	Function: Type
	Taken from Moonscript's library (moon.type). This is identical to Lua's type, just made Moonscript class-aware.

	Parameters:
		value - The value of *any type* to check.

	Returns:
		If value is a Moonscript class, returns a *table* of the class table. Otherwise returns a *string* describing the type (just like standard Lua).
	]=]
  self.Type = function(value)
    local base_type = type(value)
    if base_type == "table" then
      local cls = value.__class
      if cls then
        return cls
      end
    end
    return base_type
  end
  _scrap_1 = [=[	Function: Trim
	Trims leading and tailing whitespace from a string.

	Parameters:
		str - The *string* to trim.

	Returns:
		The trimmed *string*.

	Notes:
		* This is 'trim6' from <http://lua-users.org/wiki/StringTrim>.
	]=]
  self.Trim = function(str)
    return str:match("^()%s*$") and "" or str:match("^%s*(.*%S)")
  end
  _scrap_1 = [=[	Function: LTrim
	Exactly like <Trim> except it only trims the left side. Taken from <http://lua-users.org/wiki/CommonFunctions>
	]=]
  self.LTrim = function(str)
    return (str:gsub("^%s*", ""))
  end
  _scrap_1 = [=[	Function: RTrim
	Exactly like <Trim> except it only trims the right side. Taken from <http://lua-users.org/wiki/CommonFunctions>
	]=]
  self.RTrim = function(str)
    local n = #str
    while n > 0 and str:find("^%s", n) do
      n = n - 1
    end
    return str:sub(1, n)
  end
  VardumpHelper = function(value, depth, key, done)
    local str = string.rep("  ", depth)
    if key ~= nil then
      local t = type(key)
      if t == "string" then
        str = str .. string.format("%q", key)
      else
        str = str .. tostring(key)
      end
      str = str .. " = "
    end
    local t = type(value)
    if t == "table" and not done[value] then
      done[value] = true
      str = str .. string.format("(table: array size=%i, total values=%i)\n", #value, ulx.TableX.Count(value))
      for k, v in pairs(value) do
        str = str .. VardumpHelper(v, depth + 1, k, done)
      end
    elseif t == "string" then
      str = str .. string.format("%q\n", value)
    else
      str = str .. (tostring(value) .. "\n")
    end
    return str
  end
  _scrap_1 = [=[	Function: Vardump
	Returns useful, readable information about variables.

	Parameters:
		... - Accepts any number of parameters of *any type* and prints them one by one.

	Returns:
		A readable *string* serialization of the data passed in.

	Example:
		:Vardump( { "foo", apple="green", floor=41, shopping={ "milk", "cookies" } } )

		returns the string...

		:(table: array size=1, total values=4)
		:  1 = "foo"
		:  "apple" = "green"
		:  "floor" = 41
		:  "shopping" = (table: array size=2, total values=2)
		:    1 = "milk"
		:    2 = "cookies"

	Notes:
		* A string will always be surrounded by quotes and a number will always stand by itself. This is to make it easier to identify numbers stored as strings.
		* Array size and total size are shown in the table header. Array size is the result of the pound operator (#) on the table, total size is the result of <Count>.
		  Array size is useful debug information when iterating over a table with ipairs or fori.
	]=]
  self.Vardump = function(...)
    local str = ""
    local t = {
      ...
    }
    for i = 1, select("#", ...) do
      str = str .. VardumpHelper(t[i], 0, nil, { })
    end
    return str:sub(1, -2)
  end
  _scrap_1 = [=[	Function: Raise
	TODO
	]=]
  self.Raise = function(str, level)
    if level == nil then
      level = 1
    end
    return error(str, level + 1)
  end
  _scrap_1 = [=[	Function: RaiseUnimplemented
	TODO
	]=]
  self.RaiseUnimplemented = function(str, level)
    if level == nil then
      level = 1
    end
    return self.Raise(str .. " called, but unimplemented", level + 1)
  end
  _scrap_1 = [=[	Function: Round
	Rounds a number to a given decimal place.

	Parameters:
		num    - The *number* to round.
		places - The *optional number* of places to round to. Defaults to _0_.
		         0 rounds to the nearest whole number, 1 rounds to the nearest tenth, 2 rounds to the nearest thousandth, etc.
		         Negative numbers round into the non-fractional places; -1 rounds to the nearest tens, -2 rounds to the nearest hundreds, etc.

	Returns:
		The rounded *number*.
	]=]
  self.Round = function(num, places)
    if places == nil then
      places = 0
    end
    local mult = 10 ^ places
    return math.floor(num * mult + 0.5) / mult
  end
  timeCodesRaw = {
    second = 1,
    minute = 60,
    hour = 60 * 60,
    day = 60 * 60 * 24,
    week = 60 * 60 * 24 * 7,
    month = 60 * 60 * 24 * 30,
    year = 60 * 60 * 24 * 365
  }
  timeCodeLanguageMapping = {
    MINUTES = timeCodesRaw.minute,
    MINUTE = timeCodesRaw.minute,
    MINUTE_SHORT = timeCodesRaw.minute,
    HOURS = timeCodesRaw.hour,
    HOUR = timeCodesRaw.hour,
    HOUR_SHORT = timeCodesRaw.hour,
    DAYS = timeCodesRaw.day,
    DAY = timeCodesRaw.day,
    DAY_SHORT = timeCodesRaw.day,
    WEEKS = timeCodesRaw.week,
    WEEK = timeCodesRaw.week,
    WEEK_SHORT = timeCodesRaw.week,
    MONTHS = timeCodesRaw.month,
    MONTH = timeCodesRaw.month,
    MONTH_SHORT = timeCodesRaw.month,
    YEARS = timeCodesRaw.year,
    YEAR = timeCodesRaw.year,
    YEAR_SHORT = timeCodesRaw.year
  }
  timeCodes = { }
  fillTimeCodes = function()
    timeCodes = { }
    timeCodes.CurrentLanguage = ulx.Lang.StaticLanguage.CurrentLanguage
    for phraseName, value in pairs(timeCodeLanguageMapping) do
      local phrase = ulx.Lang.GetPhrase(phraseName)
      timeCodes[phrase] = value
    end
  end
  _scrap_1 = [=[	Function: TimeStringToNumber
	A natural language time string to convert into a number of time units (like seconds).
	Can accept minutes, hours, days, weeks, months, or years in the time string.
	Amounts can be fractional and positive or negative. See examples below.

	Parameters:
		str - The *string* or *number* to convert to a time unit. If it's a number, it's simply passed back.
		unit - The *string* time unit to conver to, defaults to _"second"_.
		        Must one of the following values -- "second", "minute", "hour", "day", "week", "month", "year".

	Returns:
		The *number* of time units.

	Examples:
		All of the following return the same number of seconds...
		* "1M7d5h3m11s"
		* "1M 7d 5h 3m 11"
		* "1M, 7d, 5h, 3m 11s"
		* "1 month  7 days, 5h 3minute, 11 seconds"

		You can use negative and fractional times, or even repeat a time span...
		* "1 year - 6.5 hours"
		* "1 year - 6 hours + 5 minutes - 3 minutes"

	Notes:
		* Commas and spacing are ignored.
		* Any time multiplier that isn't recognized or supported (E.G., milliseconds) will be considered to be seconds.
	]=]
  self.TimeStringToNumber = function(str, unit)
    if unit == nil then
      unit = "second"
    end
    self.CheckArg("TimeStringToNumber", 1, {
      "string",
      "number"
    }, str)
    self.CheckArg("TimeStringToNumber", 2, "string", unit)
    assert(timeCodesRaw[unit], "TimeStringToNumber given an invalid time unit to convert to")
    if timeCodes.CurrentLanguage ~= ulx.Lang.StaticLanguage.CurrentLanguage then
      fillTimeCodes()
    end
    do
      local num = tonumber(str)
      if num then
        return num
      end
    end
    str = self.Trim(str:gsub("[+,]", ""):gsub("-%s+", "-"))
    local len = #str
    local num = 0
    local startIdx = 1
    local codeIdx = str:find("[^-\\.%d]", startIdx)
    while codeIdx do
      local nextIdx = (str:find("[-\\.%d]", codeIdx)) or len + 1
      local units = str:sub(startIdx, codeIdx - 1)
      units = tonumber(units)
      local code = self.Trim(str:sub(codeIdx, nextIdx - 1))
      local multiplier = timeCodes[code] or 1
      num = num + (units * multiplier)
      startIdx = nextIdx
      codeIdx = str:find("[^-\\.%d]", startIdx)
      if not codeIdx and startIdx < len then
        num = num + (tonumber(str:sub(startIdx)) * timeCodesRaw[unit])
      end
    end
    return num / timeCodesRaw[unit]
  end
  expectedToStrings = function(expected)
    local _accum_0 = { }
    local _len_0 = 1
    for _index_0 = 1, #expected do
      local v = expected[_index_0]
      _accum_0[_len_0] = type(v) == "string" and v or v.__name
      _len_0 = _len_0 + 1
    end
    return _accum_0
  end
  _scrap_1 = [=[	Function: RaiseBadArg
	Raises an error similar to the Lua standard error of "bad argument #x to <fn_name> (<type> expected, got <type>)".
	This function intelligently figures out how best to word the error with the given information.

	Parameters:
		fnName   - The *optional string* of the function name being called.
		argnum   - The *optional number* of the argument that was bad.
		expected - The *optional string, class (via <Type>), or list* of the type(s) you expected.
		data     - *Optional and any type*, the actual data you got.
		level    - The *optional number* of how many levels up (from this function) to throw the error. Defaults to _1_.

	Returns:
		Always returns using *<Raise()>*.
	]=]
  self.RaiseBadArg = function(fnName, argnum, expected, data, level)
    if level == nil then
      level = 1
    end
    if expected and self.Type(expected) ~= "table" then
      expected = {
        expected
      }
    end
    local dataStr = self.Type(data)
    if type(dataStr) ~= "string" then
      dataStr = data.__class.__name
    end
    local str = "bad argument"
    if argnum then
      str = str .. (" #" .. tostring(argnum))
    end
    if fnName then
      str = str .. (" to " .. fnName)
    end
    if expected or data then
      str = str .. " ("
      if expected then
        str = str .. (table.concat(expectedToStrings(expected), " or ") .. " expected")
      end
      if expected and data then
        str = str .. ", "
      end
      if data then
        str = str .. ("got " .. dataStr)
      end
      str = str .. ")"
    end
    self.Raise(str, level + 1)
    return false
  end
  _scrap_1 = [=[	Function: CheckArg
	Used to check to see if a function argument matches what is expected. If it doesn't, calls <RaiseBadArg()>.
	This function is primarily useful at the beginning of a function definition to ensure that the correct type of data was passed in.

	Parameters:
		fnName   - The *optional string* of the function name being called.
		argnum   - The *optional number* of the argument that was bad.
		expected - The *optional string, class (via <Type>), or list* of the type(s) you expected.
		data     - *Optional and any type*, the actual data you got.
		level    - The *optional number* of how many levels up (from this function) to throw the error. Defaults to _1_.

	Returns:
		Returns using *<Raise()>* if the argument doesn't match what's expected, otherwise returns *true*.

	Example:
		:CheckArg("test", 1, "number", 41)

		returns...

		:true
	]=]
  self.CheckArg = function(fnName, argnum, expected, data, level)
    if level == nil then
      level = 1
    end
    if expected == nil then
      return true
    end
    if self.Type(expected) ~= "table" then
      if expected == self.Type(data) then
        return true
      end
    elseif ulx.TableX.HasValueI(expected, self.Type(data)) then
      return true
    end
    self.RaiseBadArg(fnName, argnum, expected, data, level + 1)
    return false
  end
  _scrap_1 = [=[	Function: CheckArgs
	A shortcut for checking all the arguments passed into a function via <CheckArg>.

	Parameters:
		fnName - The *optional string* of the function name being called.
		args   - The *array* containing one *array* for each argument.
		         In each sub-array, the first argument is the expected arg in <CheckArg>.
		         The second argument is the data arg in <CheckArg>.
		level  - The *optional number* of how many levels up (from this function) to throw the error. Defaults to _1_.

	Returns:
		Returns using *<Raise()>* if the arguments don't match what's expected, otherwise returns *true*.

	Example:
		:CheckArgs("test", {{"boolean", true}, {"string", "41"}})

		returns...

		:true
	]=]
  self.CheckArgs = function(fnName, args, level)
    if level == nil then
      level = 1
    end
    for argnum = 1, #args do
      local _continue_0 = false
      repeat
        if args[argnum] == nil then
          _continue_0 = true
          break
        end
        local expected, data
        do
          local _obj_0 = args[argnum]
          expected, data = _obj_0[1], _obj_0[2]
        end
        if not self.CheckArg(fnName, argnum, expected, data, level + 1) then
          return false
        end
        _continue_0 = true
      until true
      if not _continue_0 then
        break
      end
    end
    return true
  end
  _scrap_1 = [=[	Function: Explode
	Split a string by a separator.

	Parameters:
		separator - The *string* separator. This can be RegEx.
		str - The *string* to explode.
		limit - The *optional number* specifying the maximum times to explode.

	Returns:
		A *list of strings*.

	Example:
		:Explode( " ", "This is a sentence" )

		returns...

		:{ "This", "is", "a", "sentence" }
	]=]
  self.Explode = function(separator, str, limit)
    local t = { }
    local curpos = 1
    while true do
      local newpos, endpos = str:find(separator, curpos)
      if newpos ~= nil then
        table.insert(t, str:sub(curpos, newpos - 1))
        curpos = endpos + 1
      else
        if limit and #t > limit then
          return t
        end
        table.insert(t, str:sub(curpos))
        break
      end
    end
    return t
  end
  _scrap_1 = [=[	Function: SplitArgs
	This is similar to a string explode function on whitespace, except that it also allows for grouping with startToken and endToken.

	Parameters:
		args - The *string* to split into individual arguments.
		startToken - The *string* character to start a string with, default to _'"'_ (double quotes).
		endToken - The *string* character to end a string with, default to _'"'_ (double quotes).

	Returns:
		1 - A *list of strings*. Each item is one argument.
		2 - A *boolean*, which is true if the start and end tokens were mismatched (parsing ended while looking for an endToken).

	Example:
		:SplitArgs('This is a "Cool sentence to" make "split up"')

		returns...

		:{'This', 'is', 'a', 'Cool sentence to', 'make', 'split up'}

	Notes:
		* Mismatched quotes will result in having the last quote grouping the remaining input into one argument.
		* Args outside of quotes are trimmed (via string.Trim), while args inside quotes is not trimmed at all.
	]=]
  self.SplitArgs = function(args, startToken, endToken)
    if startToken == nil then
      startToken = '"'
    end
    if endToken == nil then
      endToken = '"'
    end
    args = self.Trim(args)
    local argv = { }
    local currentPos = 1
    local inQuote = false
    local argsLen = #args
    while inQuote or currentPos <= argsLen do
      local tokenToLookFor = inQuote and endToken or startToken
      local tokenPos = args:find(tokenToLookFor, currentPos, true)
      local prefix = args:sub(currentPos, (tokenPos or 0) - 1)
      if not inQuote then
        local trimmedPrefix = self.Trim(prefix)
        if trimmedPrefix ~= "" then
          local arg = self.Explode("%s+", trimmedPrefix)
          ulx.TableX.Append(argv, arg, true)
        end
      else
        table.insert(argv, prefix)
      end
      if tokenPos ~= nil then
        currentPos = tokenPos + 1
        inQuote = not inQuote
      else
        break
      end
    end
    return argv, inQuote
  end
  ulx.UtilX = _class_0
  return _class_0
end
