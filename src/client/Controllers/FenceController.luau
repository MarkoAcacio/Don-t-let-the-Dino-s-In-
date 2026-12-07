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
	-- A part was added or removed (a side table's gap opened): rebuilt on the next check.
	Stale: boolean,
	-- The fence's ground line (plot axes): every part leans about its X axis.
	Line: CFrame,
	Parts: { BasePart },
	-- Each part's home relative to Line, and its bulge weight (1 mid-run, 0 at the run's ends).
	Rest: { CFrame },
	Bulge: { number },
	CFrames: { CFrame },
	Highlight: Highlight,
	-- Lean (degrees) and bulge (studs), sprung toward the state's targets.
	Lean: NumberValue,
	Push: NumberValue,
	State: string?,
	Animate: boolean,
	Trove: Trove.Trove,
}

-- Fence state on every nearby camp, client-only (the fence is server-owned; only this client's copy moves): Restless
-- and Breaking tilt it toward the camp and bulge the middle of each run in, jolts run along it (the dinos lunge with
-- them), Breaking jitters it sideways and blinks its colour harder, it's gone while Broken, and it springs back past
-- upright with a green flash when fed back to Calm. Your own camp also shakes the camera.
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

-- 0..1: how hard the jolt wave hits the fence at plot-local `x` right now. Shared with CrowdController, so the dinos
-- lunge exactly when the section in front of them jolts.
function FenceController.GetJolt(state: string, x: number, now: number): number
	local speed = ThreatConfig.JoltSpeed[state]
	if not speed or speed == 0 then
		return 0
	end
	local wave = math.sin(x * 2 * math.pi / ThreatConfig.JoltWaveLength - now * speed)
	return math.max(0, wave) ^ ThreatConfig.JoltSharpness
end

-- 0..1 per part: a sine hump over each fence run; a gap wider than `gap` studs between parts starts a new run.
local function bulgeWeights(rest: { CFrame }, halfWidths: { number }, gap: number): { number }
	local order = {}
	for index in rest do
		table.insert(order, index)
	end
	table.sort(order, function(a, b)
		return rest[a].X < rest[b].X
	end)
	local weights = {}
	local start = 1
	local reach = -math.huge
	for position = 1, #order + 1 do
		local index = order[position]
		if not index or rest[index].X - halfWidths[index] > reach + gap then
			if position > start then
				local first, last = order[start], order[position - 1]
				local a = rest[first].X - halfWidths[first]
				local b = rest[last].X + halfWidths[last]
				for i = start, position - 1 do
					local x = rest[order[i]].X
					weights[order[i]] = if b > a then math.sin(math.pi * math.clamp((x - a) / (b - a), 0, 1)) else 0
				end
			end
			start = position
			reach = -math.huge
		end
		if index then
			reach = math.max(reach, rest[index].X + halfWidths[index])
		end
	end
	return weights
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
			-- A stale fence may hold parts the server just removed; it's rebuilt on the next check.
			if fence.Animate and not fence.Stale and fence.State ~= "Broken" then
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
		if fence and (distance > ThreatConfig.VisualRadius or fence.Stale or not fence.Model:IsDescendantOf(plot)) then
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
	local rest, homes, halfWidths = {}, {}, {}
	for index, part in parts do
		homes[index] = part.CFrame
		local cframe = line:ToObjectSpace(part.CFrame)
		rest[index] = cframe
		local size = part.Size
		halfWidths[index] = (math.abs(cframe.RightVector.X) * size.X + math.abs(cframe.UpVector.X) * size.Y + math.abs(cframe.LookVector.X) * size.Z) / 2
	end

	local highlight = trove:Add(Instance.new("Highlight"))
	highlight.Adornee = model
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.OutlineTransparency = 1
	highlight.FillTransparency = 1
	highlight.Parent = model

	local lean = trove:Add(Instance.new("NumberValue"))
	local push = trove:Add(Instance.new("NumberValue"))
	local fence: Fence = {
		Plot = plot,
		Model = model,
		Stale = false,
		Line = line,
		Parts = parts,
		Rest = rest,
		Bulge = bulgeWeights(rest, halfWidths, ThreatConfig.FenceRunGap),
		CFrames = table.clone(homes),
		Highlight = highlight,
		Lean = lean,
		Push = push,
		State = nil,
		Animate = false,
		Trove = trove,
	}
	self._fences[plot] = fence
	trove:Add(function()
		Spr.stop(lean)
		Spr.stop(push)
		if model.Parent then
			local present, presentHomes = {}, {}
			for index, part in parts do
				if part:IsDescendantOf(Workspace) then
					table.insert(present, part)
					table.insert(presentHomes, homes[index])
				end
			end
			Workspace:BulkMoveTo(present, presentHomes, Enum.BulkMoveMode.FireCFrameChanged)
			setHidden(model, false)
		end
	end)
	local function markStale(descendant: Instance)
		if descendant:IsA("BasePart") then
			fence.Stale = true
		end
	end
	trove:Connect(model.DescendantAdded, markStale)
	trove:Connect(model.DescendantRemoving, markStale)

	local function applyState()
		self:_Apply(fence, plot:GetAttribute(ThreatConfig.StateAttribute) :: string?)
	end
	trove:Connect(plot:GetAttributeChangedSignal(ThreatConfig.StateAttribute), applyState)
	applyState()
	return fence
end

-- Every part: shifted sideways (Breaking), pushed toward the camp (+Z) by the bulge, then tilted about the ground line.
function FenceController:_Animate(fence: Fence, now: number)
	local state = fence.State or "Calm"
	local c = ThreatConfig
	local lean = fence.Lean.Value
	local push = fence.Push.Value
	local joltLean = c.JoltLean[state] or 0
	local joltBulge = c.JoltBulge[state] or 0
	local rate = c.FenceShakeRate * 2 * math.pi
	local shake = if state == "Breaking" then c.FenceShake * (math.sin(now * rate) * 0.6 + math.sin(now * rate * 1.7) * 0.4) else 0
	for index, rest in fence.Rest do
		local jolt = FenceController.GetJolt(state, rest.X, now)
		local angle = math.rad(lean + joltLean * jolt)
		local inward = fence.Bulge[index] * (push + joltBulge * jolt)
		fence.CFrames[index] = fence.Line * CFrame.new(shake, 0, inward) * CFrame.Angles(angle, 0, 0) * rest
	end
	Workspace:BulkMoveTo(fence.Parts, fence.CFrames, Enum.BulkMoveMode.FireCFrameChanged)

	local blink = c.Blink[state]
	if blink then
		local tint = c.FenceTint[state]
		fence.Highlight.FillTransparency = tint + blink * (0.5 + 0.5 * math.sin(now * c.BlinkRate[state] * 2 * math.pi))
	end
end

function FenceController:_Apply(fence: Fence, state: string?)
	local previous = fence.State
	fence.State = state
	local model = fence.Model
	setHidden(model, state == "Broken")
	local target = state or "Calm"
	Spr.target(fence.Lean, ThreatConfig.LeanDamping, ThreatConfig.LeanFrequency, { Value = ThreatConfig.FenceLean[target] or 0 })
	Spr.target(fence.Push, ThreatConfig.LeanDamping, ThreatConfig.LeanFrequency, { Value = ThreatConfig.FenceBulge[target] or 0 })

	local highlight = fence.Highlight
	if not state then
		highlight.FillTransparency = 1
		return
	end
	highlight.FillColor = ThreatConfig.FenceColors[state]
	local tint = ThreatConfig.FenceTint[state]
	if state == "Calm" and (previous == "Restless" or previous == "Breaking") then
		-- Fed back to calm: the reward moment (GDD §5.4). Flash green while the fence springs back past upright.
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
