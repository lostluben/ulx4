--[[
	Chat output helpers.

	Messages are delivered through chat.AddText on the client (so the Lounge
	Chatbox override works transparently) using the "ulx4_chat_msg" net
	message. Most outputs carry the pink-purple [ULX4] prefix; callers may
	also supply raw colour parts or skip the prefix.

	Entry points: ulx.TSay, ulx.TSayError, ulx.TSayNoPrefix, ulx.TSayColor,
	ulx.TSayRed (alias of TSayError) and ulx.Console.

	Target may be nil (everyone), one Player or a table of players; invalid
	targets on the server fall back to console output.
]]

ulx = ulx or {}

ulx.MSG_PREFIX = "[ULX4]"
ulx.MSG_PREFIX_COLOR = Color(255, 105, 220) -- pink-purple
ulx.MSG_TEXT_COLOR = Color(255, 255, 255)
ulx.MSG_ERROR_COLOR = Color(255, 140, 39) -- orange text for error responses

ulx.NET_MSG = "ulx4_chat_msg"

local function writePart(part)
	if type(part) == "string" then
		net.WriteUInt(1, 2)
		net.WriteString(part)
	elseif IsColor(part) then
		net.WriteUInt(2, 2)
		net.WriteColor(part)
	else
		net.WriteUInt(1, 2)
		net.WriteString(tostring(part))
	end
end

local function partsToPlainText(parts)
	local out = {}
	for i = 1, #parts do
		if type(parts[i]) == "string" then
			out[#out + 1] = parts[i]
		end
	end
	return table.concat(out)
end

local function isPlayerEntity(target)
	if not target then return false end
	local tt = type(target)
	if tt == "table" then
		if not target.IsPlayer then return false end
	elseif tt ~= "Player" and tt ~= "Entity" then
		return false
	end
	return IsValid(target) and target:IsPlayer() == true
end

local function sendParts(target, parts)
	if CLIENT then
		chat.AddText(unpack(parts))
		return
	end

	if target == nil then
		-- Errors/messages emitted by a command invoked from the server console
		-- belong in the server console, not broadcast to every player.
		if ulx._consoleCommandActive then
			Msg(partsToPlainText(parts) .. "\n")
			return
		end
		net.Start(ulx.NET_MSG)
		net.WriteUInt(#parts, 8)
		for i = 1, #parts do
			writePart(parts[i])
		end
		net.Broadcast()
		return
	end

	if type(target) == "table" and target.IsPlayer then
		if isPlayerEntity(target) then
			net.Start(ulx.NET_MSG)
			net.WriteUInt(#parts, 8)
			for i = 1, #parts do
				writePart(parts[i])
			end
			net.Send(target)
			return
		end
		Msg(partsToPlainText(parts) .. "\n")
		return
	end

	if type(target) == "table" then
		if #target == 0 then return end
		net.Start(ulx.NET_MSG)
		net.WriteUInt(#parts, 8)
		for i = 1, #parts do
			writePart(parts[i])
		end
		net.Send(target)
		return
	end

	if isPlayerEntity(target) then
		net.Start(ulx.NET_MSG)
		net.WriteUInt(#parts, 8)
		for i = 1, #parts do
			writePart(parts[i])
		end
		net.Send(target)
		return
	end

	-- Invalid player / console target: print plain text to the server console
	Msg(partsToPlainText(parts) .. "\n")
end

-- Sends arbitrary color/string parts to a player (or nil for everyone) without
-- adding the [ULX4] prefix. Each extra argument is a colour or text piece.
function ulx.TSayColor(target, ...)
	sendParts(target, { ... })
end

-- Default ULX output: pink-purple [ULX4] prefix followed by white text.
function ulx.TSay(target, msg)
	if CLIENT and type(target) == "string" then
		target, msg = nil, target
	end
	sendParts(target, { ulx.MSG_PREFIX_COLOR, ulx.MSG_PREFIX, ulx.MSG_TEXT_COLOR, tostring(msg) })
end

-- Same as TSay but without the [ULX4] prefix.
function ulx.TSayNoPrefix(target, msg)
	if CLIENT and type(target) == "string" then
		target, msg = nil, target
	end
	sendParts(target, { ulx.MSG_TEXT_COLOR, tostring(msg) })
end

-- Prefixed error output (prefix stays pink-purple, message uses the error color).
function ulx.TSayError(target, msg)
	if CLIENT and type(target) == "string" then
		target, msg = nil, target
	end
	sendParts(target, { ulx.MSG_PREFIX_COLOR, ulx.MSG_PREFIX, ulx.MSG_ERROR_COLOR, tostring(msg) })
end

-- Backwards-compatible name from the original ULX4 stub / ULX3 tsayError.
ulx.TSayRed = ulx.TSayError

-- Console output (ULX3 ULib.console equivalent).
function ulx.Console(target, msg)
	msg = tostring(msg)
	if CLIENT then
		Msg(msg .. "\n")
		return
	end
	if isPlayerEntity(target) then
		target:PrintMessage(HUD_PRINTCONSOLE, msg .. "\n")
	else
		Msg(msg .. "\n")
	end
end

if SERVER then
	util.AddNetworkString(ulx.NET_MSG)
else
	net.Receive(ulx.NET_MSG, function()
		local count = net.ReadUInt(8)
		local parts = {}
		for i = 1, count do
			local kind = net.ReadUInt(2)
			if kind == 2 then
				parts[i] = net.ReadColor()
			else
				parts[i] = net.ReadString()
			end
		end
		chat.AddText(unpack(parts))
	end)
end
