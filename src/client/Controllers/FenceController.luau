--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Packages = ReplicatedStorage.Packages
local CameraShaker = require(Packages.CameraShaker)
local Signal = require(Packages.Signal)
local Spr = require(Packages.Spr)
local Trove = require(Packages.Trove)

local Shared = ReplicatedStorage.Shared
local PlotConfig = require(Shared.Configs.PlotConfig)
local ThreatConfig = require(Shared.Configs.ThreatConfig)

local player = Players.LocalPlayer

type Fence = {
	Plot: Model,
	Model: Model,
	Home: CFrame,
	BaseScale: number,
	Highlight: Highlight,
	Scale: NumberValue,
	State: string?,
	Trove: Trove.Trove,
}

-- Fence state on every nearby camp: tint, shake while Breaking, gone while Broken, a green pop when fed back to Calm.
-- Your own camp also shakes the camera.
local FenceController = {
	-- Juice hooks (sounds/VFX in M9), for your own camp only. (state): Calm, Restless, Breaking or Broken.
	StateChanged = Signal.new() :: Signal.Signal<string>,
	-- The fence broke and the dinos are in.
	FenceBroken = Signal.new(),

	_fences = {} :: { [Model]: Fence },
	_shaker = nil :: any,
	_lastStomp = 0,
}

local function isOwn(plot: Model): boolean
	return plot.Name == tostring(player:GetAttribute(PlotConfig.PlayerPlotAttribute))
end

local function setHidden(fence: Model, hidden: boolean)
	for _, part in fence:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

function FenceController:OnInit() end

function FenceController:OnStart()
	-- After the top-down camera (Camera + 1) has placed the camera this frame.
	self._shaker = CameraShaker.new(Enum.RenderPriority.Camera.Value + 2, function(shake: CFrame)
		local camera = Workspace.CurrentCamera
		camera.CFrame *= shake
	end)
	self._shaker:Start()

	local sinceCheck = math.huge
	RunService.Heartbeat:Connect(function(dt)
		sinceCheck += dt
		if sinceCheck >= 0.5 then
			sinceCheck = 0
			self:_UpdateFences()
		end
		for _, fence in self._fences do
			if fence.State == "Breaking" then
				local shake = ThreatConfig.FenceShake
				fence.Model:PivotTo(fence.Home * CFrame.new((math.random() * 2 - 1) * shake, 0, (math.random() * 2 - 1) * shake))
			end
		end
		self:_Stomp()
	end)
end

function FenceController:_UpdateFences()
	local plots = Workspace:FindFirstChild(PlotConfig.PlotsFolderName)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not plots or not root or not root:IsA("BasePart") then
		return
	end
	for _, plot in plots:GetChildren() do
		if not plot:IsA("Model") then
			continue
		end
		local near = (plot:GetPivot().Position - root.Position).Magnitude <= ThreatConfig.VisualRadius
		local fence = self._fences[plot]
		if near and not fence then
			self:_Watch(plot)
		elseif fence and not near then
			fence.Trove:Destroy()
			self._fences[plot] = nil
		end
	end
end

function FenceController:_Watch(plot: Model)
	local greybox = plot:FindFirstChild("Greybox")
	local model = greybox and greybox:FindFirstChild("DinoFence")
	if not model or not model:IsA("Model") then
		return
	end
	local trove = Trove.new()
	local home = model:GetPivot()
	local baseScale = model:GetScale()

	local highlight = trove:Add(Instance.new("Highlight"))
	highlight.Adornee = model
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.OutlineTransparency = 1
	highlight.FillTransparency = 1
	highlight.Parent = model

	-- Spr can't drive Model:ScaleTo, so it springs this multiplier on the fence's own scale.
	local scale = trove:Add(Instance.new("NumberValue"))
	scale.Value = 1
	trove:Connect(scale.Changed, function(multiplier: number)
		model:ScaleTo(baseScale * multiplier)
	end)

	local fence: Fence = {
		Plot = plot,
		Model = model,
		Home = home,
		BaseScale = baseScale,
		Highlight = highlight,
		Scale = scale,
		State = nil,
		Trove = trove,
	}
	self._fences[plot] = fence
	trove:Add(function()
		Spr.stop(scale)
		if model.Parent then
			model:ScaleTo(baseScale)
			model:PivotTo(home)
			setHidden(model, false)
		end
	end)

	local function apply()
		self:_Apply(fence, plot:GetAttribute(ThreatConfig.StateAttribute) :: string?)
	end
	trove:Connect(plot:GetAttributeChangedSignal(ThreatConfig.StateAttribute), apply)
	apply()
end

function FenceController:_Apply(fence: Fence, state: string?)
	local previous = fence.State
	fence.State = state
	local model = fence.Model
	model:PivotTo(fence.Home)
	setHidden(model, state == "Broken")

	local highlight = fence.Highlight
	if not state then
		highlight.FillTransparency = 1
		return
	end
	highlight.FillColor = ThreatConfig.FenceColors[state]
	local tint = ThreatConfig.FenceTint[state]
	if state == "Calm" and (previous == "Restless" or previous == "Breaking") then
		-- Fed back to calm: the reward moment (GDD §5.4). Flash green and pop.
		highlight.FillTransparency = ThreatConfig.CalmFlash
		TweenService:Create(highlight, TweenInfo.new(ThreatConfig.CalmFlashTime), { FillTransparency = tint }):Play()
		fence.Scale.Value = ThreatConfig.CalmPopScale
		Spr.target(fence.Scale, ThreatConfig.CalmPopDamping, ThreatConfig.CalmPopFrequency, { Value = 1 })
	else
		highlight.FillTransparency = tint
	end

	if previous ~= nil and previous ~= state and isOwn(fence.Plot) then
		self.StateChanged:Fire(state)
		if state == "Broken" then
			self._shaker:ShakeOnce(table.unpack(ThreatConfig.BreakShake))
			self.FenceBroken:Fire()
		end
	end
end

-- While your own fence is Breaking, the dinos' stomps shake your camera.
function FenceController:_Stomp()
	local now = os.clock()
	if now - self._lastStomp < ThreatConfig.StompInterval then
		return
	end
	for plot, fence in self._fences do
		if fence.State == "Breaking" and isOwn(plot) then
			self._lastStomp = now
			self._shaker:ShakeOnce(table.unpack(ThreatConfig.StompShake))
			return
		end
	end
end

return FenceController
