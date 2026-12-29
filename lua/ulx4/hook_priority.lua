--[[
	ULX4 hook priority compatibility layer (restores ULib's hook.lua behavior)

	ULib/ULX3 replaced GMod's global `hook` module with a priority aware version:

		HOOK_MONITOR_HIGH = -2  (runs first, return value ignored)
		HOOK_HIGH         = -1  (runs before normal hooks, may short-circuit)
		HOOK_NORMAL       =  0
		HOOK_LOW          =  1  (runs after normal hooks, may short-circuit)
		HOOK_MONITOR_LOW  =  2  (runs last, return value ignored)

	`-1`, `0` and `1` stop execution when a hook returns a non-nil value, just like
	the original ULib hook module. `-2` and `2` are monitor hooks whose return
	values are discarded.

	If another implementation (the server's Lithium hook_lithium module, which
	also exposes hook.GetULibTable) is already active, we leave it untouched and
	only make sure the HOOK_* globals exist.
]]

HOOK_MONITOR_HIGH = -2
HOOK_HIGH = -1
HOOK_NORMAL = 0
HOOK_LOW = 1
HOOK_MONITOR_LOW = 2

-- Lithium (or another priority hook implementation) already installed.
if hook and hook.GetULibTable then return end
if not hook or not isfunction(hook.GetTable) then return end

-- Snapshot hooks that were registered before this file loaded (e.g. by the
-- gamemode or addons loaded earlier) so they are not lost when replacing the
-- module functions.
local OldHooks = {}
do
	local ok, existing = pcall(hook.GetTable)
	if ok and type(existing) == "table" then
		OldHooks = existing
	end
end

local Hooks = {}          -- [event][priority][name] = { fn = func, isstring = bool }
local BackwardsHooks = {} -- [event][name] = func (classic GetTable layout)

local function removeHookInternal(event_name, name)
	if not isstring(event_name) then return end
	local eventTable = Hooks[event_name]
	if not eventTable then return end
	for priority = -2, 2 do
		eventTable[priority][name] = nil
	end
	if BackwardsHooks[event_name] then
		BackwardsHooks[event_name][name] = nil
	end
end

local function addHookInternal(event_name, name, func, priority)
	if not isstring(event_name) then return end
	if not isfunction(func) then return end
	if priority == nil then priority = 0 end
	if not isnumber(priority) then return end

	priority = math.floor(priority)
	if priority < -2 then
		priority = -2
	elseif priority > 2 then
		priority = 2
	end

	-- Keep the event/name pair unique across all priorities, matching ULib.
	removeHookInternal(event_name, name)

	local eventTable = Hooks[event_name]
	if eventTable == nil then
		eventTable = { [-2] = {}, [-1] = {}, [0] = {}, [1] = {}, [2] = {} }
		Hooks[event_name] = eventTable
		BackwardsHooks[event_name] = {}
	end
	if eventTable[priority] == nil then
		eventTable[priority] = {}
	end

	eventTable[priority][name] = { fn = func, isstring = isstring(name) }
	if BackwardsHooks[event_name] == nil then
		BackwardsHooks[event_name] = {}
	end
	BackwardsHooks[event_name][name] = func
end

local function callHookInternal(name, gm, ...)
	local eventTable = Hooks[name]
	if eventTable ~= nil then
		for priority = -2, 2 do
			local bucket = eventTable[priority]
			for key, entry in pairs(bucket) do
				if entry.isstring then
					local a, b, c, d, e, f = entry.fn(...)
					if a ~= nil and priority > -2 and priority < 2 then
						return a, b, c, d, e, f
					end
				else
					if IsValid(key) then
						local a, b, c, d, e, f = entry.fn(key, ...)
						if a ~= nil and priority > -2 and priority < 2 then
							return a, b, c, d, e, f
						end
					else
						bucket[key] = nil
						if BackwardsHooks[name] then
							BackwardsHooks[name][key] = nil
						end
					end
				end
			end
		end
	end

	if not gm then return end
	local gamemodeFunction = gm[name]
	if gamemodeFunction == nil then return end
	return gamemodeFunction(gm, ...)
end

-- Replace the functions on the existing `hook` module table (instead of
-- creating a new table) so code that cached the `hook` global keeps working.
function hook.Add(event_name, name, func, priority)
	return addHookInternal(event_name, name, func, priority)
end

function hook.Remove(event_name, name)
	return removeHookInternal(event_name, name)
end

function hook.GetTable()
	return BackwardsHooks
end

function hook.GetULibTable()
	return Hooks
end

function hook.Call(name, gm, ...)
	return callHookInternal(name, gm, ...)
end

function hook.Run(name, ...)
	local gm = nil
	if gmod and gmod.GetGamemode then
		gm = gmod.GetGamemode()
	end
	return callHookInternal(name, gm, ...)
end

-- Bring in every hook that was registered before this module replaced `hook`.
for event_name, eventHooks in pairs(OldHooks) do
	if type(eventHooks) == "table" then
		for name, func in pairs(eventHooks) do
			if isfunction(func) then
				addHookInternal(event_name, name, func, 0)
			end
		end
	end
end
