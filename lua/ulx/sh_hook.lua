--[[
	Class: Hook

	Small priority-aware hook helper (ulx.Hook). The real ULib priority hook
	implementation lives in ulx4/hook_priority.lua, which replaces GMod's
	global `hook` module with HOOK_MONITOR_HIGH / HOOK_HIGH / HOOK_NORMAL /
	HOOK_LOW / HOOK_MONITOR_LOW support.
]]

local Hook = {}
Hook.__index = Hook

function Hook.new(event)
	if type(event) == "table" then
		return setmetatable(event, Hook)
	end
	return setmetatable({ event = event }, Hook)
end

-- Hook:Add(priority[, name, func]) (legacy ULib style) or
-- Hook:Add(name, func, priority) (GMod style)
function Hook:Add(a, b, c)
	if isnumber(a) then
		self.priority = a
		if b ~= nil then self.name = b end
		if c ~= nil then self.func = c end
	elseif isstring(a) and isfunction(b) then
		self.name = a
		self.func = b
		if c ~= nil then self.priority = c end
	elseif isfunction(a) then
		self.func = a
	end
	if self.event and self.name and self.func and hook and hook.Add then
		hook.Add(self.event, self.name, self.func, self.priority or HOOK_NORMAL or 0)
	end
	return self
end

function Hook:Remove()
	if self.event and self.name and hook and hook.Remove then
		hook.Remove(self.event, self.name)
	end
end

ulx = ulx or {}
ulx.Hook = Hook
return Hook
