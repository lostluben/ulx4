--[[
	Group teams (uteam) - server side

	Reads the optional `team` descriptor stored on UCL groups and maps it onto
	GMod's team table (starting at engine index 21). Players are moved to the
	team belonging to their current UCL group and receive related Set* fields.
]]

if not SERVER then return end

local FIRST_TEAM_SLOT = 21
local UNASSIGNED_TEAM = 1001
local nextSlot = FIRST_TEAM_SLOT

ulx = ulx or {}
ulx.teams = ulx.teams or {}

local byName = {}

local function orderBefore(a, b)
	local ao, bo = a.order, b.order
	if ao ~= nil or bo ~= nil then
		if ao == nil then return false end
		if bo == nil then return true end
		if ao ~= bo then return ao < bo end
	end
	return tostring(a.name or "") < tostring(b.name or "")
end

local function plainTeamList()
	local result = {}
	for i = 1, #ulx.teams do
		local src = ulx.teams[i]
		if type(src) == "table" then
			local entry = {}
			for key, value in pairs(src) do
				local kind = type(value)
				if kind == "number" or kind == "string" or kind == "boolean" then
					entry[key] = value
				elseif key == "color" and kind == "table" then
					entry.color = {
						r = tonumber(value.r) or 255,
						g = tonumber(value.g) or 255,
						b = tonumber(value.b) or 255,
						a = tonumber(value.a) or 255,
					}
				elseif key == "groups" and kind == "table" then
					local names = {}
					for j = 1, #value do names[j] = tostring(value[j]) end
					entry.groups = names
				end
			end
			result[#result + 1] = entry
		end
	end
	return result
end

local function pushTeams(ply)
	if not IsValid(ply) then return end
	local payload = plainTeamList()
	if ulx4 and ulx4.rpc and ulx4.rpc.send then
		ulx4.rpc.send(ply, "ulx.populateClTeams", payload)
	elseif ULib and ULib.clientRPC then
		ULib.clientRPC(ply, "ulx.populateClTeams", payload)
	end
end

local function applySetFields(ply, descriptor)
	for field, value in pairs(descriptor) do
		if type(field) == "string" and field ~= "index" and type(value) == "number" then
			local method = "Set" .. field:sub(1, 1):upper() .. field:sub(2)
			local fn = ply[method]
			if type(fn) == "function" then fn(ply, value) end
		end
	end
end

local function syncPlayerTeam(ply)
	if not IsValid(ply) then return end
	local groupName = ply:GetUserGroup()
	local group = ULib and ULib.ucl and ULib.ucl.groups and ULib.ucl.groups[groupName]
	local wanted = group and group.team
	if wanted then
		local descriptor = byName[wanted.name]
		if not descriptor then return end
		ULib.queueFunctionCall(function()
			if not IsValid(ply) then return end
			ply:SetTeam(descriptor.index)
			if descriptor.model then ply:SetModel(descriptor.model) end
			applySetFields(ply, descriptor)
		end)
	elseif ply.Team and ply:Team() >= FIRST_TEAM_SLOT and ply:Team() < nextSlot then
		ULib.queueFunctionCall(ply.SetTeam, ply, UNASSIGNED_TEAM)
	end
end

function ulx.saveTeams()
	for _, groupInfo in pairs(ULib.ucl.groups) do
		groupInfo.team = nil
	end

	local emptySlots = {}
	for i = 1, #ulx.teams do
		local snapshot = table.Copy(ulx.teams[i])
		local members = snapshot.groups
		if not members or #members == 0 then
			emptySlots[#emptySlots + 1] = i
		else
			local descriptor = {}
			snapshot.groups = nil
			if snapshot.color then
				descriptor.color_red = snapshot.color.r
				descriptor.color_green = snapshot.color.g
				descriptor.color_blue = snapshot.color.b
				snapshot.color = nil
			end
			table.Merge(descriptor, snapshot)

			local primary = ULib.ucl.groups[members[1]]
			if primary then primary.team = descriptor end

			for j = 2, #members do
				local secondary = ULib.ucl.groups[members[j]]
				if secondary then
					secondary.team = { name = snapshot.name, order = snapshot.order }
				end
			end
		end
	end

	for i = #emptySlots, 1, -1 do
		table.remove(ulx.teams, emptySlots[i])
	end

	ULib.ucl.saveGroups()
end

function ulx.refreshTeams()
	if not ulx.uteamEnabled() then return end

	nextSlot = FIRST_TEAM_SLOT
	ulx.teams = {}
	byName = {}

	for groupName, groupInfo in pairs(ULib.ucl.groups) do
		local spec = groupInfo.team
		if spec then
			local name = spec.name or ("Team" .. tostring(nextSlot))
			spec.name = name

			local color
			if spec.color_red or spec.color_green or spec.color_blue then
				color = Color(
					tonumber(spec.color_red) or 255,
					tonumber(spec.color_green) or 255,
					tonumber(spec.color_blue) or 255
				)
			end

			local model = spec.model
			if model and not ULib.fileExists(model) and player_manager and player_manager.TranslatePlayerModel then
				local ok, translated = pcall(player_manager.TranslatePlayerModel, model)
				if ok and translated then model = translated end
			end

			local teamDef = { name = name, color = color, model = model }
			for key, value in pairs(spec) do
				if type(key) == "string" and key ~= "name" and key ~= "model" and not key:find("color", 1, true) then
					teamDef[key] = tonumber(value)
				end
			end

			local existing = byName[name]
			if existing then
				existing.groups[#existing.groups + 1] = groupName
				table.Merge(existing, teamDef)
			else
				teamDef.color = teamDef.color or Color(255, 255, 255, 255)
				teamDef.groups = { groupName }
				ulx.teams[#ulx.teams + 1] = teamDef
				byName[name] = teamDef
			end
		end
	end

	table.sort(ulx.teams, orderBefore)
	for i = 1, #ulx.teams do
		local entry = ulx.teams[i]
		if team and team.SetUp then
			team.SetUp(nextSlot, entry.name, entry.color)
		end
		entry.index = nextSlot
		nextSlot = nextSlot + 1
	end

	local online = player.GetAll()
	for i = 1, #online do
		pushTeams(online[i])
		syncPlayerTeam(online[i])
	end

	hook.Add("PlayerInitialSpawn", "UTeamInitialSpawn", pushTeams, HOOK_MONITOR_HIGH)
	hook.Add("PlayerSpawn", "UTeamSpawnAuth", syncPlayerTeam, HOOK_MONITOR_HIGH)
	hook.Add("UCLAuthed", "UTeamAuth", syncPlayerTeam, HOOK_MONITOR_HIGH)
end

hook.Add("Initialize", "UTeamInitialize", ulx.refreshTeams, HOOK_MONITOR_HIGH)
