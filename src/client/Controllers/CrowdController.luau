--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Packages = ReplicatedStorage.Packages
local Trove = require(Packages.Trove)

local Shared = ReplicatedStorage.Shared
local Pads = require(Shared.Pads)
local CustomerConfig = require(Shared.Configs.CustomerConfig)
local LevelConfig = require(Shared.Configs.LevelConfig)
local PlotConfig = require(Shared.Configs.PlotConfig)
local ThreatConfig = require(Shared.Configs.ThreatConfig)
local ZoneConfig = require(Shared.Configs.ZoneConfig)

local DataController = require(script.Parent.DataController)

local player = Players.LocalPlayer
local Dinosaurs = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Dinosaurs")

type Dino = {
	Model: Model,
	-- Standing spot behind the fence, facing the camp.
	Home: CFrame,
	-- Where it eats during a break (in front of a feeding table), facing the table.
	Feed: CFrame?,
	Phase: number,
}

type Crowd = {
	Plot: Model,
	Dinos: { Dino },
	BrokenAt: number,
	Trove: Trove.Trove,
}

-- The dinos behind each nearby camp's fence, drawn on this client only; they move with the camp's fence state.
local CrowdController = {
	_crowds = {} :: { [Model]: Crowd },
}

local function smooth(alpha: number): number
	local t = math.clamp(alpha, 0, 1)
	return t * t * (3 - 2 * t)
end

function CrowdController:OnInit() end

function CrowdController:OnStart()
	local sinceCheck = math.huge
	RunService.Heartbeat:Connect(function(dt)
		sinceCheck += dt
		if sinceCheck >= 0.5 then
			sinceCheck = 0
			self:_UpdateCrowds()
		end
		local now = os.clock()
		for _, crowd in self._crowds do
			self:_Animate(crowd, now)
		end
	end)
end

-- Builds crowds for claimed camps within VisualRadius (and whose fence has streamed in); drops the rest.
function CrowdController:_UpdateCrowds()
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
		local claimed = plot:GetAttribute(ThreatConfig.StateAttribute) ~= nil
		local near = (plot:GetPivot().Position - root.Position).Magnitude <= ThreatConfig.VisualRadius
		local crowd = self._crowds[plot]
		if claimed and near and not crowd then
			self:_Build(plot)
		elseif crowd and (not claimed or not near) then
			crowd.Trove:Destroy()
			self._crowds[plot] = nil
		end
	end
end

function CrowdController:_Build(plot: Model)
	local greybox = plot:FindFirstChild("Greybox")
	local fence = greybox and greybox:FindFirstChild("DinoFence")
	local area = greybox and greybox:FindFirstChild("CrowdArea")
	if not fence or not fence:IsA("Model") or not area or not area:IsA("BasePart") then
		return
	end
	-- shortcut: every camp shows your own level's dino; fine while everyone is on level 1, revisit in M5.
	local level = LevelConfig.Levels[DataController:Get("Level") or 1] or LevelConfig.Levels[1]
	local template = Dinosaurs:FindFirstChild(level.Dino)
	if not template or not template:IsA("Model") then
		return
	end

	local trove = Trove.new()
	local crowd: Crowd = { Plot = plot, Dinos = {}, BrokenAt = 0, Trove = trove }
	self._crowds[plot] = crowd

	local plotFrame = plot:GetPivot()
	-- Plot-local -Z is the front (fence side); dinos face +Z, into the camp.
	local facing = CFrame.Angles(0, math.pi, 0)
	local fenceZ = plotFrame:PointToObjectSpace(fence:GetPivot().Position).Z
	local areaLocal = plotFrame:PointToObjectSpace(area.Position)
	local size = template:GetExtentsSize()
	local groundY = area.Position.Y + area.Size.Y / 2 + size.Y / 2
	local count = level.CrowdSize
	local spacing = area.Size.X / count
	for index = 1, count do
		local jitter = CustomerConfig.CrowdJitter
		local x = areaLocal.X + (index - (count + 1) / 2) * spacing + (math.random() * 2 - 1) * jitter
		local z = fenceZ - CustomerConfig.ClearOfFence - size.Z / 2 - math.random() * jitter
		local spot = plotFrame * CFrame.new(x, 0, z)
		local model = trove:Clone(template)
		local home = CFrame.new(spot.X, groundY, spot.Z) * (plotFrame * facing).Rotation
		model:PivotTo(home)
		model.Parent = Workspace
		table.insert(crowd.Dinos, { Model = model, Home = home, Feed = nil, Phase = math.random() * math.pi * 2 })
	end

	trove:Connect(plot:GetAttributeChangedSignal(ThreatConfig.StateAttribute), function()
		if plot:GetAttribute(ThreatConfig.StateAttribute) == "Broken" then
			crowd.BrokenAt = os.clock()
			self:_PickFeedSpots(crowd)
		end
	end)
end

-- Each dino heads for a feeding table in front of the fence line (round-robin), stopping just short of it.
function CrowdController:_PickFeedSpots(crowd: Crowd)
	local tables = {}
	for _, pad in CollectionService:GetTagged(ZoneConfig.Tag) do
		if pad:IsA("BasePart") and Pads.GetType(pad) == "Table" and Pads.GetPlot(pad) == crowd.Plot then
			table.insert(tables, (Pads.GetSurface(pad)))
		end
	end
	for index, dino in crowd.Dinos do
		local surface = tables[(index - 1) % math.max(1, #tables) + 1]
		if not surface then
			dino.Feed = nil
			continue
		end
		local home = dino.Home.Position
		local target = Vector3.new(surface.Position.X, home.Y, surface.Position.Z)
		local away = (home - target) * Vector3.new(1, 0, 1)
		local stop = target + (if away.Magnitude > 0 then away.Unit else Vector3.zAxis) * (surface.Size.Z / 2 + 2)
		dino.Feed = CFrame.lookAt(stop, target)
	end
end

function CrowdController:_Animate(crowd: Crowd, now: number)
	local state = crowd.Plot:GetAttribute(ThreatConfig.StateAttribute)
	local c = CustomerConfig
	for _, dino in crowd.Dinos do
		local t = now + dino.Phase
		local pose = dino.Home
		if state == "Broken" and dino.Feed then
			local elapsed = now - crowd.BrokenAt
			local out = smooth(elapsed / c.RushTime)
			local back = smooth((elapsed - (ThreatConfig.BreakDuration - c.RushTime)) / c.RushTime)
			local amount = out * (1 - back)
			local position = dino.Home.Position:Lerp(dino.Feed.Position, amount)
			local look = if back > 0 then dino.Home.LookVector else dino.Feed.LookVector
			pose = CFrame.lookAt(position, position + look) * CFrame.new(0, math.abs(math.sin(t * c.EatSpeed)) * c.EatBob, 0)
		elseif state == "Breaking" then
			pose *= CFrame.new(0, math.abs(math.sin(t * c.BreakingSpeed)) * c.BreakingHop, -math.max(0, math.sin(t * c.BreakingSpeed * 0.5)) * c.BreakingLunge)
		elseif state == "Restless" then
			pose *= CFrame.new(0, math.abs(math.sin(t * c.RestlessSpeed)) * c.RestlessHop, 0)
		else
			pose *= CFrame.new(0, math.sin(t * c.CalmSpeed) * c.CalmBob, 0)
		end
		dino.Model:PivotTo(pose)
	end
end

return CrowdController
