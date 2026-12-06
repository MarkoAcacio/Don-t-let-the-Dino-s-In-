--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local CameraConfig = require(Shared.Configs.CameraConfig)
local PlotConfig = require(Shared.Configs.PlotConfig)

local player = Players.LocalPlayer

-- Fixed-angle top-down follow camera. It looks from the camp's back toward the dino fence, so the crowd is
-- never between the camera and the player, and the view turns with whichever plot the player owns.
local CameraController = {
	_forward = Vector3.new(0, 0, -1),
	_focus = nil :: Vector3?,
	_zoom = CameraConfig.DefaultZoom,
	_targetZoom = CameraConfig.DefaultZoom,
	_pinchStartZoom = CameraConfig.DefaultZoom,
	_plotToken = 0,
}

local function validateConfig()
	if not (CameraConfig.MinZoom <= CameraConfig.DefaultZoom and CameraConfig.DefaultZoom <= CameraConfig.MaxZoom) then
		warn("CameraController: CameraConfig needs MinZoom <= DefaultZoom <= MaxZoom")
	end
	if CameraConfig.Pitch <= 0 or CameraConfig.Pitch >= 90 then
		warn(`CameraController: CameraConfig.Pitch {CameraConfig.Pitch} must be between 0 and 90`)
	end
end

local function clampZoom(zoom: number): number
	return math.clamp(zoom, CameraConfig.MinZoom, CameraConfig.MaxZoom)
end

function CameraController:OnInit()
	validateConfig()
end

function CameraController:OnStart()
	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = CameraConfig.FieldOfView

	player:GetAttributeChangedSignal(PlotConfig.PlayerPlotAttribute):Connect(function()
		self:_UpdateForward()
	end)
	self:_UpdateForward()

	UserInputService.InputChanged:Connect(function(input, gameProcessed)
		if gameProcessed or input.UserInputType ~= Enum.UserInputType.MouseWheel then
			return
		end
		self._targetZoom = clampZoom(self._targetZoom - input.Position.Z * CameraConfig.ZoomStep)
	end)
	UserInputService.TouchPinch:Connect(function(_positions, scale, _velocity, state, gameProcessed)
		if gameProcessed then
			return
		end
		if state == Enum.UserInputState.Begin then
			self._pinchStartZoom = self._targetZoom
		elseif scale > 0 then
			self._targetZoom = clampZoom(self._pinchStartZoom / scale)
		end
	end)

	RunService:BindToRenderStep("TopDownCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
		self:_Step(Workspace.CurrentCamera, dt)
	end)
end

-- Faces the camp's front: plot-local -Z is the fence side (every plot is pivoted that way).
function CameraController:_UpdateForward()
	self._plotToken += 1
	local token = self._plotToken
	local plotId = player:GetAttribute(PlotConfig.PlayerPlotAttribute)
	if typeof(plotId) ~= "number" then
		return
	end
	task.spawn(function()
		local plots = Workspace:WaitForChild(PlotConfig.PlotsFolderName)
		local plot = plots:WaitForChild(tostring(plotId))
		-- Streaming: the plot Model exists before its parts do, so read the facing from its PrimaryPart.
		local base = (plot :: Model).PrimaryPart or plot:WaitForChild("Base")
		if token ~= self._plotToken or not base:IsA("BasePart") then
			return
		end
		local front = base.CFrame.LookVector
		self._forward = Vector3.new(front.X, 0, front.Z).Unit
	end)
end

function CameraController:_Step(camera: Camera, dt: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end

	-- The default camera scripts reset this on respawn.
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = CameraConfig.FieldOfView
	end

	local target = root.Position + Vector3.yAxis * CameraConfig.FocusHeight
	local focus = self._focus
	-- Snap after a respawn or teleport instead of gliding across the map.
	if not focus or (focus - target).Magnitude > CameraConfig.MaxZoom then
		focus = target
	else
		focus = focus:Lerp(target, 1 - math.exp(-CameraConfig.FollowSpeed * dt))
	end
	self._focus = focus
	self._zoom += (self._targetZoom - self._zoom) * (1 - math.exp(-CameraConfig.ZoomSpeed * dt))

	local pitch = math.rad(CameraConfig.Pitch)
	local forward = CFrame.Angles(0, math.rad(CameraConfig.YawOffset), 0):VectorToWorldSpace(self._forward)
	local offset = -forward * math.cos(pitch) * self._zoom + Vector3.yAxis * math.sin(pitch) * self._zoom
	camera.CFrame = CFrame.lookAt((focus :: Vector3) + offset, focus :: Vector3)
end

return CameraController
