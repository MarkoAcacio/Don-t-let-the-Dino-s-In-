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
local CreatureConfig = require(Shared.Configs.CreatureConfig)
local PlotConfig = require(Shared.Configs.PlotConfig)
local ThreatConfig = require(Shared.Configs.ThreatConfig)

local player = Players.LocalPlayer

type Fence = {
	Plot: Model,
	Model: Model,
	-- The fence's ground line (plot axes): every part leans about its X axis.
	Line: CFrame,
	Parts: { BasePart },
	-- Each part's home relative to Line.
	Rest: { CFrame },
	CFrames: { CFrame },
	Highlight: Highlight,
	-- Lean in degrees, sprung toward the camp's hunger.
	Lean: NumberValue,
	State: string?,
	Animate: boolean,
	Trove: Trove.Trove,
}

-- Fence state on every nearby camp, client-only (the fence is server-owned; only this client's copy moves): it leans
-- toward the camp as hunger rises, waves and blinks its state colour harder while Breaking, is gone while Broken and
-- flashes green when fed back to Calm. Your own camp also shakes the camera.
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
		if sinceCheck >= CreatureConfig.CheckInterval then
			sinceCheck = 0
			self:_UpdateFences()
		end
		local now = os.clock()
		for _, fence in self._fences do
			if fence.Animate and fence.State ~= "Broken" then
				self:_Animate(fence, now)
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
		local distance = (plot:GetPivot().Position - root.Position).Magnitude
		local fence = self._fences[plot]
		-- A streamed-out fence comes back as a new Model, so the old record is dropped.
		if fence and (distance > ThreatConfig.VisualRadius or not fence.Model:IsDescendantOf(plot)) then
			fence.Trove:Destroy()
			self._fences[plot] = nil
			fence = nil
		end
		if distance <= ThreatConfig.VisualRadius and not fence then
			fence = self:_Watch(plot)
		end
		if fence then
			fence.Animate = distance <= CreatureConfig.AnimateRadius
		end
	end
end

function FenceController:_Watch(plot: Model): Fence?
	local greybox = plot:FindFirstChild("Greybox")
	local model = greybox and greybox:FindFirstChild("DinoFence")
	if not model or not model:IsA("Model") then
		return nil
	end
	local trove = Trove.new()
	local plotFrame = plot:GetPivot()

	local parts: { BasePart } = {}
	local bottom, lineZ = math.huge, 0
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			table.insert(parts, part)
			local cframe = plotFrame:ToObjectSpace(part.CFrame)
			local size = part.Size
			local halfY = (math.abs(cframe.RightVector.Y) * size.X + math.abs(cframe.UpVector.Y) * size.Y + math.abs(cframe.LookVector.Y) * size.Z) / 2
			bottom = math.min(bottom, cframe.Y - halfY)
			lineZ += cframe.Z
		end
	end
	if #parts == 0 then
		return nil
	end
	local line = plotFrame * CFrame.new(0, bottom, lineZ / #parts)
	local rest, homes = {}, {}
	for index, part in parts do
		homes[index] = part.CFrame
		rest[index] = line:ToObjectSpace(part.CFrame)
	end

	local highlight = trove:Add(Instance.new("Highlight"))
	highlight.Adornee = model
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.OutlineTransparency = 1
	highlight.FillTransparency = 1
	highlight.Parent = model

	local lean = trove:Add(Instance.new("NumberValue"))
	local fence: Fence = {
		Plot = plot,
		Model = model,
		Line = line,
		Parts = parts,
		Rest = rest,
		CFrames = table.clone(homes),
		Highlight = highlight,
		Lean = lean,
		State = nil,
		Animate = false,
		Trove = trove,
	}
	self._fences[plot] = fence
	trove:Add(function()
		Spr.stop(lean)
		if model.Parent then
			Workspace:BulkMoveTo(parts, homes, Enum.BulkMoveMode.FireCFrameChanged)
			setHidden(model, false)
		end
	end)

	local function applyHunger()
		local hunger = (plot:GetAttribute(ThreatConfig.HungerAttribute) :: number?) or 0
		local target = ThreatConfig.FenceLean * math.clamp(hunger / ThreatConfig.MaxHunger, 0, 1)
		Spr.target(lean, ThreatConfig.LeanDamping, ThreatConfig.LeanFrequency, { Value = target })
	end
	local function applyState()
		self:_Apply(fence, plot:GetAttribute(ThreatConfig.StateAttribute) :: string?)
	end
	trove:Connect(plot:GetAttributeChangedSignal(ThreatConfig.HungerAttribute), applyHunger)
	trove:Connect(plot:GetAttributeChangedSignal(ThreatConfig.StateAttribute), applyState)
	applyHunger()
	applyState()
	return fence
end

-- Leans every part about the ground line, toward the camp (+Z), with a wave running along the fence.
function FenceController:_Animate(fence: Fence, now: number)
	local state = fence.State or "Calm"
	local wave = ThreatConfig.LeanWave[state] or 0
	local speed = ThreatConfig.LeanWaveSpeed[state] or 0
	local k = 2 * math.pi / ThreatConfig.LeanWaveLength
	local lean = fence.Lean.Value
	for index, rest in fence.Rest do
		local angle = math.rad(lean * (1 + wave * math.sin(rest.X * k - now * speed)) / (1 + wave))
		fence.CFrames[index] = fence.Line * CFrame.Angles(angle, 0, 0) * rest
	end
	Workspace:BulkMoveTo(fence.Parts, fence.CFrames, Enum.BulkMoveMode.FireCFrameChanged)

	local blink = ThreatConfig.Blink[state]
	if blink then
		local tint = ThreatConfig.FenceTint[state]
		fence.Highlight.FillTransparency = tint + blink * (0.5 + 0.5 * math.sin(now * ThreatConfig.BlinkRate[state] * 2 * math.pi))
	end
end

function FenceController:_Apply(fence: Fence, state: string?)
	local previous = fence.State
	fence.State = state
	local model = fence.Model
	setHidden(model, state == "Broken")

	local highlight = fence.Highlight
	if not state then
		highlight.FillTransparency = 1
		return
	end
	highlight.FillColor = ThreatConfig.FenceColors[state]
	local tint = ThreatConfig.FenceTint[state]
	if state == "Calm" and (previous == "Restless" or previous == "Breaking") then
		-- Fed back to calm: the reward moment (GDD §5.4). Flash green while the lean springs back.
		highlight.FillTransparency = ThreatConfig.CalmFlash
		TweenService:Create(highlight, TweenInfo.new(ThreatConfig.CalmFlashTime), { FillTransparency = tint }):Play()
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
