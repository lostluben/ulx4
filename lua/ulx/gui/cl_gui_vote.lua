--[[
	Client-side vote display.

	Draws the active ballot directly on the HUD through Player:AddPlayerOption
	(title plus numbered choices, no separate frame). Number keys 1-9 and 0
	submit "ulx_vote <choice>" to the server.
]]

local GUI = ulx.GUI

local activeBallot
local activeOptionTag

local function drawBallotHud()
	local ballot = activeBallot
	if not ballot then return end
	if CurTime() > ballot.expires then return end

	local title = ballot.title
	local choices = ballot.options
	surface.SetFont("Default")
	local titleWidth, lineHeight = surface.GetTextSize(title)
	local boxWidth = math.max(200, titleWidth)
	local boxHeight = lineHeight * 12 + 20
	local top = ScrH() * 0.4
	draw.RoundedBox(8, 10, top - 10, boxWidth + 20, boxHeight, Color(111, 124, 138, 200))

	local lines = { title, "" }
	for slot = 1, 10 do
		local label = choices[slot]
		if label and label ~= "" then
			lines[#lines + 1] = tostring(slot) .. ". " .. tostring(label)
		else
			lines[#lines + 1] = ""
		end
	end
	lines[#lines + 1] = ""
	draw.DrawText(table.concat(lines, "\n"), "Default", 20, top, Color(255, 255, 255, 255), TEXT_ALIGN_LEFT)
end

local function retireOldOption()
	if activeOptionTag and LocalPlayer then
		local lp = LocalPlayer()
		if IsValid(lp) and lp.AddPlayerOption then
			-- The engine has no removal call, so replace the previous HUD
			-- option with an immediately expired one sharing drawBallotHud.
			lp:AddPlayerOption(activeOptionTag, 0, function() return true end, drawBallotHud)
		end
	end
	activeOptionTag = nil
end

function GUI.CloseVoteWindow()
	activeBallot = nil
	GUI.ActiveVote = nil
	retireOldOption()
end

function GUI.ShowVoteWindow(title, timeout, voters, choices)
	choices = type(choices) == "table" and choices or {}
	timeout = tonumber(timeout) or 20
	title = tostring(title or "Vote")

	local lp = LocalPlayer and LocalPlayer() or nil
	if not IsValid(lp) or not lp.AddPlayerOption then return end

	local function onChoicePressed(slot)
		if slot == 0 then slot = 10 end
		if not choices[slot] then return end -- keep listening until a valid key
		RunConsoleCommand("ulx_vote", slot)
		activeBallot = nil
		GUI.ActiveVote = nil
		activeOptionTag = nil
		return true
	end

	activeOptionTag = title
	lp:AddPlayerOption(title, timeout, onChoicePressed, drawBallotHud)

	activeBallot = { title = title, options = choices, expires = CurTime() + timeout }
	GUI.ActiveVote = activeBallot
end

if net and net.Receive then
	net.Receive("ulx4_vote_start", function()
		local title = net.ReadString()
		local timeout = net.ReadUInt(20)
		local voters = net.ReadUInt(16)
		local choices = net.ReadTable() or {}
		GUI.ShowVoteWindow(title, timeout, voters, choices)
	end)

	net.Receive("ulx4_vote_progress", function()
		-- Progress counters are not shown in this HUD; consume both fields.
		net.ReadUInt(16)
		net.ReadUInt(16)
	end)

	net.Receive("ulx4_vote_end", function()
		GUI.CloseVoteWindow()
	end)
end
