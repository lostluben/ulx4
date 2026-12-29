--[[
	Group teams (uteam) - client side

	Receives the serialized team list sent by the server over
	"ulx.populateClTeams" and registers each entry with the engine team table
	so scoreboard colours and team names follow the configured UCL groups.
]]

if not CLIENT then return end

ulx = ulx or {}
ulx.teams = ulx.teams or {}

local function toColor(raw)
	if type(raw) ~= "table" then
		return Color(255, 255, 255, 255)
	end
	return Color(
		tonumber(raw.r) or 255,
		tonumber(raw.g) or 255,
		tonumber(raw.b) or 255,
		tonumber(raw.a) or 255
	)
end

function ulx.populateClTeams(incoming)
	incoming = type(incoming) == "table" and incoming or {}
	local parsed = {}
	for i = 1, #incoming do
		local source = incoming[i]
		if type(source) == "table" then
			local entry = {}
			for key, value in pairs(source) do entry[key] = value end
			entry.color = toColor(entry.color)
			parsed[i] = entry
		end
	end
	ulx.teams = parsed

	for i = 1, #parsed do
		local entry = parsed[i]
		if entry.index then
			team.SetUp(entry.index, entry.name or ("Team " .. tostring(entry.index)), entry.color)
		end
	end
end
