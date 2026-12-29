print("ULX v" .. tostring(ulx.VERSION) .. " loading client-side...")
ulx.CoreConfig = ulx.Config("client")
ulx.CoreConfig:LoadAndUseDefaults({
  Language = ""
})
local rcvUlxCmd
rcvUlxCmd = function(len)
  local cmd = net.ReadString()
  local _exp_0 = cmd
  if "start" == _exp_0 then
    return print("Instructed to boot ULX")
  else
    return print("Unknown command! " .. cmd)
  end
end
return net.Receive(ulx.NET_CMDS, rcvUlxCmd)
