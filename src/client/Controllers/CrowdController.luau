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
local CreatureConfig = require(Shared.Configs.CreatureConfig)
local CustomerConfig = require(Shared.Configs.CustomerConfig)
local LevelConfig = require(Shared.Configs.LevelConfig)
local PlotConfig = require(Shared.Configs.PlotConfig)
local ThreatConfig = require(Shared.Configs.ThreatConfig)
local ZoneConfig = require(Shared.Configs.ZoneConfig)

local DataController = require(script.Parent.DataController)
local FenceController = require(script.Parent.FenceController)

local player = Players.LocalPlayer
local Dinosaurs = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Dinosaurs")

type Dino = {
	Part: BasePart,
	-- Standing spot behind the fence, facing the camp; pressing moves it forward by up to Press studs.
	Home: CFrame,
	Press: number,
	-- Plot-local x along the fence (for the shared jolt wave) and whether it's in the front row.
	X: number,
	Front: boolean,
	-- The part's offset from the dino's pose (template pivot and scale baked in).
	Offset: CFrame,
	Phase: number,
	Eats: boolean,
}

type Crowd = {
	Plot: Model,
	Species: string,
	Dinos: { Dino },
	Parts: { BasePart },
	CFrames: { CFrame },
	Animate: boolean,
	Trove: Trove.Trove,
}

type Species = {
	Template: BasePart,
	-- Part offset from the pose (bounding-box centre at ground, facing the template's LookVector).
	Offset: CFrame,
	Size: Vector3,
	Pool: { BasePart },
}

-- A horde of dinos behind each nearby camp's fence, client-only: pooled single parts moved with one BulkMoveTo per
-- camp, never past the fence or a table (the front row only presses up to them). Camps beyond
-- CreatureConfig.AnimateRadius are frozen.
local CrowdController = {
	_crowds = {} :: { [Model]: Crowd },
	_species = {} :: { [string]: Species },
	_folder = nil :: Folder?,
}

local function noise(t: number): number
	return math.sin(t) * 0.6 + math.sin(t * 2.3 + 1.7) * 0.4
end

-- The plot-local outer (-Z) face of every part in `models`, as x-intervals: nothing may cross them.
local function collectWalls(plotFrame: CFrame, models: { Instance }): { { number } }
	local walls = {}
	for _, model in models do
		for _, part in if model:IsA("BasePart") then { model } else model:GetDescendants() do
			if not part:IsA("BasePart") then
				continue
			end
			local cframe = plotFrame:ToObjectSpace(part.CFrame)
			local size = part.Size
			local halfX = (math.abs(cframe.RightVector.X) * size.X + math.abs(cframe.UpVector.X) * size.Y + math.abs(cframe.LookVector.X) * size.Z) / 2
			local halfZ = (math.abs(cframe.RightVector.Z) * size.X + math.abs(cframe.UpVector.Z) * size.Y + math.abs(cframe.LookVector.Z) * size.Z) / 2
			table.insert(walls, { cframe.X - halfX, cframe.X + halfX, cframe.Z - halfZ })
		end
	end
	return walls
end

local function frontLimit(walls: { { number } }, x: number, halfWidth: number): number?
	local limit: number? = nil
	for _, wall in walls do
		if wall[1] <= x + halfWidth and wall[2] >= x - halfWidth then
			limit = math.min(limit or math.huge, wall[3])
		end
	end
	return limit
end

function CrowdController:OnInit() end

function CrowdController:OnStart()
	local folder = Instance.new("Folder")
	folder.Name = "DinoCrowds"
	folder.Parent = Workspace
	self._folder = folder

	local sinceCheck = math.huge
	RunService.Heartbeat:Connect(function(dt)
		sinceCheck += dt
		if sinceCheck >= CreatureConfig.CheckInterval then
			sinceCheck = 0
			self:_UpdateCrowds()
		end
		local now = os.clock()
		for _, crowd in self._crowds do
			if crowd.Animate then
				self:_Animate(crowd, now)
			end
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
		local distance = (plot:GetPivot().Position - root.Position).Magnitude
		local crowd = self._crowds[plot]
		if claimed and distance <= ThreatConfig.VisualRadius and not crowd then
			crowd = self:_Build(plot)
		elseif crowd and (not claimed or distance > ThreatConfig.VisualRadius) then
			crowd.Trove:Destroy()
			self._crowds[plot] = nil
			crowd = nil
		end
		if crowd then
			crowd.Animate = distance <= CreatureConfig.AnimateRadius
		end
	end
end

function CrowdController:_GetSpecies(name: string): Species?
	local species = self._species[name]
	if species then
		return species
	end
	local template = Dinosaurs:FindFirstChild(name)
	local part = template and template:FindFirstChildWhichIsA("BasePart", true)
	if not template or not template:IsA("Model") or not part then
		return nil
	end
	local pivot = template:GetPivot()
	local size = template:GetExtentsSize()
	local box = template:GetBoundingBox()
	local centre = pivot:PointToObjectSpace(box.Position) - Vector3.yAxis * size.Y / 2
	species = {
		Template = part,
		Offset = CFrame.new(-centre) * pivot:ToObjectSpace(part.CFrame),
		Size = size,
		Pool = {},
	}
	self._species[name] = species
	return species
end

function CrowdController:_Take(species: Species): BasePart
	local part = table.remove(species.Pool)
	if part then
		return part
	end
	part = species.Template:Clone()
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	return part
end

function CrowdController:_Build(plot: Model): Crowd?
	local greybox = plot:FindFirstChild("Greybox")
	local area = greybox and greybox:FindFirstChild("CrowdArea")
	local barrier = plot:FindFirstChild("Barrier")
	-- The static wall on the fence line, not the fence itself: the fence leans and bulges in on this client.
	local fenceWall = barrier and barrier:FindFirstChild("FenceWall")
	if not area or not area:IsA("BasePart") or not fenceWall or not fenceWall:IsA("BasePart") then
		return nil
	end
	-- shortcut: every camp shows your own level's dino; fine while everyone is on level 1, revisit in M5.
	local level = LevelConfig.Levels[DataController:Get("Level") or 1] or LevelConfig.Levels[1]
	local species = self:_GetSpecies(level.Dino)
	if not species then
		return nil
	end

	local c = CustomerConfig
	local plotFrame = plot:GetPivot()
	local tables: { Instance } = {}
	for _, pad in CollectionService:GetTagged(ZoneConfig.Tag) do
		if pad:IsA("BasePart") and Pads.GetType(pad) == "Table" and Pads.GetPlot(pad) == plot then
			local _, tableModel = Pads.GetSurface(pad)
			table.insert(tables, tableModel or pad)
		end
	end
	local fenceWalls = collectWalls(plotFrame, { fenceWall })
	local tableWalls = collectWalls(plotFrame, tables)
	local fenceLine = frontLimit(fenceWalls, 0, math.huge)
	if not fenceLine then
		return nil
	end

	local trove = Trove.new()
	local crowd: Crowd = {
		Plot = plot,
		Species = level.Dino,
		Dinos = {},
		Parts = {},
		CFrames = {},
		Animate = false,
		Trove = trove,
	}
	self._crowds[plot] = crowd
	trove:Add(function()
		for _, part in crowd.Parts do
			part.Parent = nil
			table.insert(species.Pool, part)
		end
	end)

	-- Dinos face +Z (into the camp); plot-local -Z is the front.
	local facing = CFrame.Angles(0, math.pi, 0)
	local areaLocal = plotFrame:PointToObjectSpace(area.Position)
	local groundY = areaLocal.Y + area.Size.Y / 2
	local width = area.Size.X
	local pitchX = species.Size.X * c.MaxScale * c.SideSpacing
	local pitchZ = species.Size.Z * c.MaxScale * c.RowSpacing
	local perRow = math.max(1, math.floor(width / pitchX))
	local count = level.CrowdSize
	local maxJostle = 0
	for _, motion in c.Motion do
		maxJostle = math.max(maxJostle, motion.Jostle)
	end
	local maxYaw = math.rad(c.YawJitter + c.WobbleYaw * maxJostle)

	for index = 1, count do
		local row = (index - 1) // perRow
		local column = (index - 1) % perRow
		local scale = c.MinScale + math.random() * (c.MaxScale - c.MinScale)
		local halfWidth = species.Size.X * scale / 2
		local halfLength = species.Size.Z * scale / 2
		-- Stagger every other row half a pitch, so heads sit between the tails in front.
		local stagger = if row % 2 == 1 then pitchX / 2 else 0
		local x = areaLocal.X + (column - (perRow - 1) / 2) * pitchX + stagger + (math.random() * 2 - 1) * pitchX * c.SideJitter
		x = math.clamp(x, areaLocal.X - width / 2 + halfWidth, areaLocal.X + width / 2 - halfWidth)
		-- Clearance so the turned and swaying body's corner still stays behind its wall at full press; turning also
		-- swings the nose sideways, which matters beside a table that sticks out past the fence.
		local reach = halfWidth + c.WobbleSide * maxJostle + halfLength * math.sin(maxYaw)
		local clear = c.ClearOfFence + halfWidth * math.sin(maxYaw)
		-- The nearest wall in front: the fence, or a table where one sticks out past it.
		local tableWall = frontLimit(tableWalls, x, reach)
		local wall = math.min(fenceLine, tableWall or math.huge)
		local z = wall - clear - c.Press - halfLength - pitchZ * row
		if row > 0 then
			z -= math.random() * c.RowJitter
		end

		local yaw = math.rad((math.random() * 2 - 1) * c.YawJitter)
		local home = plotFrame * CFrame.new(x, groundY, z) * facing * CFrame.Angles(0, yaw, 0)
		local offset = species.Offset
		local part = self:_Take(species)
		part.Size = species.Template.Size * scale
		part.Parent = self._folder
		table.insert(crowd.Parts, part)
		table.insert(crowd.CFrames, home * CFrame.new(offset.Position * scale) * offset.Rotation)
		table.insert(crowd.Dinos, {
			Part = part,
			Home = home,
			Press = c.Press,
			X = x,
			Front = row == 0,
			Offset = CFrame.new(offset.Position * scale) * offset.Rotation,
			Phase = math.random() * 100,
			Eats = row == 0 and tableWall ~= nil,
		})
	end
	Workspace:BulkMoveTo(crowd.Parts, crowd.CFrames, Enum.BulkMoveMode.FireCFrameChanged)
	return crowd
end

function CrowdController:_Animate(crowd: Crowd, now: number)
	local state = (crowd.Plot:GetAttribute(ThreatConfig.StateAttribute) :: string?) or "Calm"
	local motion = CustomerConfig.Motion[state] or CustomerConfig.Motion.Calm
	local c = CustomerConfig
	for index, dino in crowd.Dinos do
		local t = now * motion.Speed + dino.Phase
		-- Lunges ride the fence's jolt wave, so a dino hits the fence as the section in front of it jolts.
		local lunge = FenceController.GetJolt(state, dino.X, now) * motion.Lunge * (if dino.Front then 1 else c.BackRowLunge)
		-- 0..1 of the press distance; the front row touches its wall at 1, never past it.
		local press = math.clamp(motion.Press + noise(t * 0.5) * motion.Surge + lunge, 0, 1)
		local hop = if dino.Eats and state == "Broken"
			then math.abs(math.sin(t * 2)) * c.EatBob
			else math.abs(math.sin(t * 1.3)) * motion.Hop
		local pose = dino.Home
			* CFrame.new(noise(t * 0.7 + 3) * c.WobbleSide * motion.Jostle, hop, -press * dino.Press)
			* CFrame.Angles(0, math.rad(noise(t * 0.9 + 7) * c.WobbleYaw * motion.Jostle), 0)
		crowd.CFrames[index] = pose * dino.Offset
	end
	Workspace:BulkMoveTo(crowd.Parts, crowd.CFrames, Enum.BulkMoveMode.FireCFrameChanged)
end

return CrowdController
