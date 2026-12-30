if ulx then
  return
end
ulx = { }
local initCallbacks = { }
ulx.RegisterInitCallback = function(callback)
  return table.insert(initCallbacks, callback)
end
local IncludeAndAddCSLuaFile
IncludeAndAddCSLuaFile = function(filename)
  include(filename)
  return AddCSLuaFile(filename)
end

-- Shared bootstrap: compatibility helpers, core libraries, ULX4 API and services.
IncludeAndAddCSLuaFile("ulx4/hook_priority.lua")
IncludeAndAddCSLuaFile("lib/tableshape.lua")
IncludeAndAddCSLuaFile("ulx/sh_consts.lua")
IncludeAndAddCSLuaFile("ulx/sh_tablex.lua")
IncludeAndAddCSLuaFile("ulx/sh_utilx.lua")
IncludeAndAddCSLuaFile("ulx/sh_filesystem.lua")
IncludeAndAddCSLuaFile("ulx/sh_config.lua")
IncludeAndAddCSLuaFile("ulx/sh_lang.lua")
IncludeAndAddCSLuaFile("ulx/sh_arguments.lua")
IncludeAndAddCSLuaFile("ulx/sh_command.lua")
IncludeAndAddCSLuaFile("ulx/sh_messaging.lua")
IncludeAndAddCSLuaFile("ulx/sh_player.lua")
IncludeAndAddCSLuaFile("ulx/sh_ucl.lua")
IncludeAndAddCSLuaFile("ulx4/api.lua")
IncludeAndAddCSLuaFile("ulx4/cn.lua")
IncludeAndAddCSLuaFile("ulx4/net/net.lua")
IncludeAndAddCSLuaFile("ulx4/modules/bans.lua")
IncludeAndAddCSLuaFile("ulx4/net/sync.lua")
IncludeAndAddCSLuaFile("ulx4/modules/loader.lua")
IncludeAndAddCSLuaFile("ulx4/net/console.lua")
IncludeAndAddCSLuaFile("ulx4/modules/vote.lua")

-- Shared GUI core and locales.
IncludeAndAddCSLuaFile("ulx/gui/sh_gui.lua")
IncludeAndAddCSLuaFile("ulx/gui/locales/english.lua")
IncludeAndAddCSLuaFile("ulx/gui/locales/sh_chinese.lua")

-- Client files (always sent to clients).
AddCSLuaFile("autorun/ulx_init.lua")
AddCSLuaFile("ulx/cl_init.lua")
AddCSLuaFile("ulx4/modules/builtin_cmds.lua")
AddCSLuaFile("ulx4/core/client.lua")
AddCSLuaFile("ulx/gui/cl_gui.lua")
AddCSLuaFile("ulx/gui/cl_gui_cmds.lua")
AddCSLuaFile("ulx/gui/cl_gui_groups.lua")
AddCSLuaFile("ulx/gui/cl_gui_maps.lua")
AddCSLuaFile("ulx/gui/cl_gui_settings.lua")
AddCSLuaFile("ulx/gui/cl_gui_bans.lua")
AddCSLuaFile("ulx/gui/cl_gui_mutes.lua")
AddCSLuaFile("ulx/gui/cl_gui_vote.lua")
AddCSLuaFile("ulx/gui/cl_xgui_compat.lua")
AddCSLuaFile("ulx/gui/cl_xlib.lua")

if SERVER then
  include("ulx/sv_init.lua")
  include("ulx/sv_ucl.lua")
  include("ulx/sv_permissions.lua")
  include("ulx/sv_chat.lua")
  include("ulx/gui/sv_gui.lua")
  include("ulx4/modules/builtin_cmds.lua")
  include("ulx4/core/cvars.lua")
  include("ulx4/core/user.lua")
  include("ulx4/core/fun.lua")
  include("ulx4/core/misc.lua")
  include("ulx4/core/settings.lua")
  include("ulx4/modules/sandbox.lua")
  include("ulx4/modules/mutes.lua")
  include("ulx4/modules/rslots.lua")
else
  include("ulx/cl_init.lua")
  include("ulx4/modules/builtin_cmds.lua")
  include("ulx4/core/client.lua")
  include("ulx/gui/cl_gui.lua")
  include("ulx/gui/cl_gui_cmds.lua")
  include("ulx/gui/cl_gui_groups.lua")
  include("ulx/gui/cl_gui_maps.lua")
  include("ulx/gui/cl_gui_settings.lua")
  include("ulx/gui/cl_gui_bans.lua")
  include("ulx/gui/cl_gui_mutes.lua")
  include("ulx/gui/cl_gui_vote.lua")
  include("ulx/gui/cl_xgui_compat.lua")
  include("ulx/gui/cl_xlib.lua")
end
for _index_0 = 1, #initCallbacks do
  local callback = initCallbacks[_index_0]
  callback()
end
