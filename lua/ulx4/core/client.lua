--[[
	Client-side helpers for the built-in modules:
	- MOTD viewer (network message "ulx4_motd")
	- Over-the-shoulder third-person camera toggles
	- Blindness screen overlay
]]

-- Client preference used by the physgun-player feature.
if CreateClientConVar then
	CreateClientConVar("cl_pickupplayers", "1", true, false)
end

local function showMotdWindow(mode, payload)
	if mode == 3 then
		if gui and gui.OpenURL then
			gui.OpenURL(tostring(payload or ""))
		end
		return
	end

	if IsValid(ulx and ulx._motdFrame) then
		ulx._motdFrame:Remove()
	end

	local panel = vgui.Create("DFrame")
	ulx = ulx or {}
	ulx._motdFrame = panel
	panel:SetSize(math.min(ScrW() * 0.9, 900), math.min(ScrH() * 0.9, 640))
	panel:Center()
	panel:SetTitle("服务器信息 / MOTD")
	panel:MakePopup()
	panel:SetDeleteOnClose(true)

	local view = vgui.Create("DHTML", panel)
	view:Dock(FILL)
	view:DockMargin(8, 4, 8, 8)
	view:SetHTML(tostring(payload or ""))

	local dismiss = vgui.Create("DButton", panel)
	dismiss:SetText("关闭")
	dismiss:SetTall(26)
	dismiss:Dock(BOTTOM)
	dismiss:DockMargin(8, 0, 8, 8)
	dismiss.DoClick = function()
		panel:Remove()
	end
end

net.Receive("ulx4_motd", function()
	local mode = net.ReadUInt(8)
	local payload = net.ReadString()
	showMotdWindow(mode, payload)
end)

local CAMERA_HOOK_ID = "ULX4_ThirdPersonCamera"

local function thirdPersonCamera(ply, viewPos, viewAng)
	local desired = viewPos - viewAng:Forward() * 70 + viewAng:Right() * 24 + viewAng:Up() * 4
	local canUseTrace = util and util.TraceHull and MASK_VISIBLE
	local origin = desired
	if canUseTrace then
		local hit = util.TraceHull({
			start = viewPos,
			endpos = desired,
			mins = Vector(-5, -5, -5),
			maxs = Vector(5, 5, 5),
			filter = ply,
			mask = MASK_VISIBLE,
		})
		if hit and hit.Hit then origin = hit.HitPos end
	end
	return {
		origin = origin,
		drawviewer = true,
	}
end

net.Receive("ulx4_view_third", function()
	hook.Add("CalcView", CAMERA_HOOK_ID, thirdPersonCamera)
	local lp = LocalPlayer and LocalPlayer() or nil
	if IsValid(lp) then lp.IsInThirdPerson = true end
end)

net.Receive("ulx4_view_first", function()
	hook.Remove("CalcView", CAMERA_HOOK_ID)
	local lp = LocalPlayer and LocalPlayer() or nil
	if IsValid(lp) then lp.IsInThirdPerson = false end
end)

hook.Add("HUDPaint", "ULX4_CoreBlind", function()
	local lp = LocalPlayer and LocalPlayer() or nil
	if not IsValid(lp) then return end
	if lp.GetNWBool and lp:GetNWBool("ulx_blinded", false) then
		draw.RoundedBox(0, 0, 0, ScrW(), ScrH(), Color(0, 0, 0, 255))
		draw.DrawText("视线已被遮挡", "DermaDefaultBold", ScrW() * 0.5, ScrH() * 0.5, Color(255, 255, 255, 255), TEXT_ALIGN_CENTER)
	end
end)
