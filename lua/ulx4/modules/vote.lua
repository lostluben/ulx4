--[[
	Generic server-side vote engine (ulx4.vote).

	Public operations:
	  doVote(title, options, callback, timeout, filter, noecho, ...)
	  cast(ply, optionID), finish(cancelled), cancel(), get()

	Start/progress/end updates are sent to the voting panel in cl_gui_vote.lua.
	Legacy hooks ulx.doVote / ulx.voteInProgress / ulx.voteDone remain available.
]]

ulx = ulx or {}
ulx4 = ulx4 or {}
local API = ulx4
local Chat = API.chat

local Vote = API.vote or {}
API.vote = Vote

Vote.NET_START = "ulx4_vote_start"
Vote.NET_PROGRESS = "ulx4_vote_progress"
Vote.NET_END = "ulx4_vote_end"
Vote.NET_CAST = "ulx4_vote_cast"

Vote.active = nil
Vote.recipients = nil
Vote.recipientSet = nil
Vote.timedVeto = nil

if not SERVER then return end

if util and util.AddNetworkString then
	util.AddNetworkString(Vote.NET_START)
	util.AddNetworkString(Vote.NET_PROGRESS)
	util.AddNetworkString(Vote.NET_END)
	util.AddNetworkString(Vote.NET_CAST)
end

local function sendRecipients(netName, writer)
	local recipients = Vote.recipients
	if not recipients or #recipients == 0 then return end
	net.Start(netName)
	if writer then writer() end
	net.Send(recipients)
end

-- Bots cannot vote/click the vote UI; they must not be recipients or count towards
-- voteData.voters (otherwise a vote with any bot never completes early).
local function isHumanVoter(p)
	if not IsValid(p) or not p:IsPlayer() then return false end
	if p.IsBot then
		local ok, isBot = pcall(p.IsBot, p)
		if ok and isBot then return false end
	end
	return true
end

function Vote.doVote(title, options, callback, timeout, filter, noecho, ...)
	if Vote.active then
		return false, "投票已在进行中"
	end
	if type(options) ~= "table" or #options < 2 then
		return false, "至少需要两个选项"
	end

	timeout = math.max(1, math.floor(tonumber(timeout) or 20))

	local recipients = {}
	if filter then
		local seen = {}
		for i = 1, #filter do
			local p = filter[i]
			if isHumanVoter(p) and not seen[p] then
				seen[p] = true
				recipients[#recipients + 1] = p
			end
		end
	else
		local all = (player.GetHumans and player.GetHumans()) or player.GetAll() or {}
		for i = 1, #all do
			local p = all[i]
			if isHumanVoter(p) then recipients[#recipients + 1] = p end
		end
	end

	if #recipients == 0 then
		return false, "没有可参与投票的玩家"
	end

	for i = 1, #recipients do
		recipients[i].ulxVoted = nil
	end

	local voteData = {
		title = tostring(title or "Vote"),
		options = options,
		callback = callback,
		results = {},
		voters = #recipients,
		votes = 0,
		noecho = noecho,
		args = { ... },
	}

	Vote.active = voteData
	Vote.recipients = recipients
	Vote.recipientSet = {}
	for i = 1, #recipients do
		Vote.recipientSet[recipients[i]] = true
	end
	ulx.voteInProgress = voteData

	net.Start(Vote.NET_START)
	net.WriteString(voteData.title)
	net.WriteUInt(timeout, 20)
	net.WriteUInt(voteData.voters, 16)
	net.WriteTable(options)
	net.Send(recipients)

	if timer and timer.Create then
		timer.Create("ULX4_VoteTimeout", timeout, 1, function()
			if Vote.active == voteData then
				Vote.finish(false)
			end
		end)
	end

	return true
end

function Vote.cast(ply, optionID)
	local voteData = Vote.active
	if not voteData then
		if IsValid(ply) then Chat.error(ply, "当前没有正在进行的投票。") end
		return false
	end
	if not Vote.recipientSet or not Vote.recipientSet[ply] then
		return false
	end

	optionID = tonumber(optionID)
	if not optionID or not voteData.options[optionID] then
		if IsValid(ply) then Chat.error(ply, "无效的投票选项。") end
		return false
	end

	if ply.ulxVoted then
		if IsValid(ply) then Chat.error(ply, "你已经投过票了！") end
		return false
	end

	ply.ulxVoted = optionID
	voteData.results[optionID] = (voteData.results[optionID] or 0) + 1
	voteData.votes = voteData.votes + 1

	sendRecipients(Vote.NET_PROGRESS, function()
		net.WriteUInt(voteData.votes, 16)
		net.WriteUInt(voteData.voters, 16)
	end)

	if not voteData.noecho then
		local echo = GetConVar and GetConVar("ulx_voteEcho")
		if echo and echo:GetString() ~= "0" and echo:GetString() ~= "" then
			Chat.tsay(nil, string.format("%s 把票投给了 %s", ply:Nick(), tostring(voteData.options[optionID])))
		end
	end

	if voteData.votes >= voteData.voters then
		Vote.finish(false)
	end
	return true
end

function Vote.finish(cancelled)
	local voteData = Vote.active
	if not voteData then return end

	local recipients = Vote.recipients
	Vote.active = nil
	Vote.recipients = nil
	Vote.recipientSet = nil
	ulx.voteInProgress = nil

	if timer and timer.Remove then
		timer.Remove("ULX4_VoteTimeout")
	end

	local all = player.GetAll()
	for i = 1, #all do
		if IsValid(all[i]) then all[i].ulxVoted = nil end
	end

	if recipients and #recipients > 0 then
		net.Start(Vote.NET_END)
		net.Send(recipients)
	end

	if not cancelled and voteData.callback then
		local ok, err = pcall(voteData.callback, voteData, unpack(voteData.args, 1, 10))
		if not ok and ErrorNoHalt then
			ErrorNoHalt("[ULX4] vote callback error: " .. tostring(err) .. "\n")
		end
	end
end

function Vote.cancel()
	Vote.finish(true)
end

function Vote.get()
	return Vote.active
end

if net and net.Receive then
	net.Receive(Vote.NET_CAST, function(_, ply)
		if not IsValid(ply) then return end
		local optionID = net.ReadUInt(8)
		Vote.cast(ply, optionID)
	end)
end

if concommand and concommand.Add then
	concommand.Add("ulx_vote", function(ply, cmd, args)
		if not IsValid(ply) then return end
		Vote.cast(ply, args and args[1])
	end)
end

-- Legacy global aliases
ulx.doVote = Vote.doVote
ulx.voteDone = function(cancelled) Vote.finish(cancelled) end
ulx.voteCallback = function(ply, command, argv)
	if not IsValid(ply) then return end
	Vote.cast(ply, argv and argv[1])
end
