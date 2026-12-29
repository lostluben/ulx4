local _scrap_0 = [=[Class: Command
Used to create a new command. Commands are always tied to the console, and optionally to chat as well.
]=]
do
  local _class_0
  local lang, splitCommandNameAndArgv
  local _base_0 = {
    _Name = nil,
    _Callback = nil,
    _Hint = "",
    _Access = { },
    _Category = "unknown",
    _ChatAlias = { },
    _ConsoleAlias = { },
    _Args = { },
    _Restrictions = { },
    _Plugin = { },
    UnregisterCommands = function(self)
      local _list_0 = self._ConsoleAlias
      for _index_0 = 1, #_list_0 do
        local alias = _list_0[_index_0]
        self.__class.CmdMap[alias] = nil
        concommand.Remove(alias)
      end
    end,
    ConsoleAlias = function(self, aliases)
      ulx.UtilX.CheckArg(tostring(self.__class.__name) .. ".ConsoleAlias", 1, {
        "string",
        "table"
      }, aliases, 2)
      self:UnregisterCommands()
      if type(aliases) == "string" then
        aliases = {
          aliases
        }
      end
      for _index_0 = 1, #aliases do
        local alias = aliases[_index_0]
        self.__class.CmdMap[alias] = self
        concommand.Add(alias, self.__class.ConsoleRouter, nil, self._Hint)
      end
      self._ConsoleAlias = aliases
    end,
    Execute = function(self, ply, argvRaw)
      local argvParsed = { }
      local cmdArgs = self._Args
      for i = 1, #cmdArgs do
        local cmdArg = cmdArgs[i]
        local argRaw = argvRaw[i]
        local argParsed = argRaw
        if type(argRaw) == "string" then
          local parsed, returned = cmdArg:Parse(argRaw)
          if not parsed then
            return false, i, returned
          end
          argParsed = returned
        end
        local permissible, msg = cmdArg:IsPermissible(argParsed)
        if not permissible then
          return false, i, msg
        end
        argvParsed[i] = argParsed
      end
      self._Callback(ply, unpack(argvParsed))
      return true
    end
  }
  _base_0.__index = _base_0
  _class_0 = setmetatable({
    __init = function(self, name, callback, plugin)
      ulx.UtilX.CheckArgs("Command", {
        {
          "string",
          name
        },
        {
          "function",
          callback
        },
        {
          {
            "nil",
            ulx.Plugin
          },
          plugin
        }
      }, 3)
      self:Name(name)
      self:Callback(callback)
      self:ChatAlias("!" .. name)
      self:ConsoleAlias(name)
      return self:Plugin(plugin)
    end,
    __base = _base_0,
    __name = "Command"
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
  self.CmdMap = { }
  lang = ulx.Lang
  local _scrap_1 = [=[	Function: ShortcutFn
	Only available statically, meant for internal use only.
	]=]
  self.ShortcutFn = function(name, typ, default)
    self.__base[name] = function(self, val)
      if val == nil then
        val = default
      end
      ulx.UtilX.CheckArg(tostring(self.__class.__name) .. "." .. tostring(name), 1, typ, val)
      self["_" .. name] = val
      return self
    end
  end
  splitCommandNameAndArgv = function(initialCommandStr, argv)
    local commandStr = initialCommandStr
    while #argv > 0 do
      local newCommandStr = commandStr .. " " .. argv[1]
      if not self.CmdMap[newCommandStr] then
        break
      end
      commandStr = newCommandStr
      table.remove(argv, 1)
    end
    return commandStr, argv
  end
  _scrap_1 = [=[	Function: ConsoleRouter
	This static callback function is primarily meant to act as the buffer between the Source console and ULX. *You probably should not call this directly*.
	This function is called by the engine, executes the appropriate callback, and prints any errors back to the caller.

	Parameters:
		ply - The *player* calling the command.
		commandStr - A *string* containing the first word of whatever was specified on console.
		argv - A *list of strings* as parsed by the Source engine but is *ignored* in this function, since Source parses these oddly.
		args - A *string* of everything but the first word of whatever was specified on console. This is used to build our own argv.
	]=]
  self.ConsoleRouter = function(ply, commandFirstWord, argv, args)
    argv = ulx.UtilX.SplitArgs(args)
    local commandName
    commandName, argv = splitCommandNameAndArgv(commandFirstWord, argv)
    local success, argNum, msg = self.ExecutionRouter(ply, commandName, argv)
    if not success then
      local fullMsg = lang.GetMutatedPhrase("COMMAND_ARG_MESSAGE", {
        COMMANDNAME = commandName,
        ARGNUM = argNum,
        MESSAGE = msg
      })
      ulx.TSayRed(ply, fullMsg)
      return false, fullMsg
    end
    return true
  end
  _scrap_1 = [=[	Function: ExecutionRouter
	TODO
	]=]
  self.ExecutionRouter = function(ply, commandName, argv)
    local cmd = self.CmdMap[commandName]
    if not cmd then
      return false, lang.GetMutatedPhrase("COMMAND_UNKNOWN", {
        COMMANDNAME = commandName
      })
    end
    return cmd:Execute(ply, argv)
  end
  _scrap_1 = [=[	Variables: Command Variables
	All these variables are optional, with sensible defaults. *Do not set these directly*. Instead, call the setter
	function of the same name without the underscore. E.G., call `Name("Billy Bob")`.

		_Name         - A *string* of the name of the command.
		_Callback     - A *function* to callback when the command is called.
		_Hint         - A one-line hint *string* for the command.
		_Access       - A *string* or *table* of the groups that get access to the command by default.
		_Category     - A *string* category for the command. See <Plugin.Category>.
		               This is normally set by the plugin, but you can override it here.
		_ChatAlias    - A *string* or *table* of the chat command alias(es) for the command.
		               _Defaults to the command parameter passed to <new()>, prefixed with the default chat prefix_.
		_ConsoleAlias - A *string* or *table* of the console command alias(es) for the command.
		               _Defaults to the command parameter passed to <new()>_.
		_Args         - A *list of <Arguments>* for the command.
		_Restrictions - A *list of <Restrictions>* for the command.
		_Plugin       - TODO
	]=]
  self.ShortcutFn("Name", "string")
  self.ShortcutFn("Callback", "function")
  self.ShortcutFn("Hint", "string")
  self.ShortcutFn("Access", {
    "string",
    "table"
  })
  self.ShortcutFn("Category", "string")
  self.ShortcutFn("ChatAlias", {
    "string",
    "table"
  })
  self.ShortcutFn("Args", "table")
  self.ShortcutFn("Restrictions", "table")
  self.ShortcutFn("Plugin", {
    "nil",
    "Plugin"
  })
  _scrap_1 = [=[	Function: new
	Creates a new command.

	Parameters:
		name     - A *string* command name (E.G., "slap").
		callback - A *function* to call when the command is invoked.
		           The callback gets called with the arguments specified in the <Args> variable.
		plugin   - TODO
	]=]
  _scrap_1 = [=[	Function: Execute
	TODO
	]=]
  ulx.Command = _class_0
end
return [=[with plugin\Command( "command", ulx.command ) -- Chat alias is automatically assumed, can override with .ChatAlias = ...
	\Hint "Hint text"
	\Access "admin"
	--\Category "fun" -- Only need to specify if differing from plugin category
	--\ChatAlias "command" or {"!cmd", "!command"} for multiple - if unspecified, "!command" from first line is assumed
	--\ConsoleAlias "cmd" or {"cmd1", "cmd2"} for multiple
	\Args{
		ArgPlayer! -- help text for arguments automatically contains "player to <command name>"
		ArgTime!\Optional!\min 0 -- help text "time (in minutes) to <command name>"
		ArgString!\Optional!\Greedy!\RestrictToCompletes!\Completes tbl
	}
	\Restrictions{
		RestrictToOnceEvery "1 hour"
		RestrictToTime "1500-1700" --???
		RestrictToAbsenceOf "%superadmin"
		RestrictToPresenceOf "#user"
		RestrictToCustom (ply, ...) -> if not ply\IsAlive() then return false, "you must be alive to run this command" else return true
	}
]=]
