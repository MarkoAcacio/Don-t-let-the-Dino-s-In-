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

-- Idle: standing in its slot. Walk: moving up the queue to a freed slot. Enter: a newcomer walking in at the back,
-- fading in. Eat: was fed at a table, eats, then fades out and leaves.
type Mode = "Idle" | "Walk" | "Enter" | "Eat"

type Dino = {
	Part: BasePart,
	-- The part's offset from the dino's pose (template pivot and scale baked in).
	Offset: CFrame,
	HalfLength: number,
	Phase: number,
	Slot: Slot?,
	Mode: Mode,
	-- Walk/Enter: where the move started and how long it takes. Eat: where it eats.
	From: CFrame,
	Start: number,
	Duration: number,
	-- The pose drawn last frame, so a new move starts from wherever the dino is.
	Pose: CFrame,
}

-- A standing spot in the horde. Spots are fixed; dinos move between them.
type Slot = {
	X: number,
	-- Plot-local z the occupant's nose stands at (before pressing).
	NoseZ: number,
	Yaw: number,
	Front: boolean,
	-- In front of a table: eats during a break.
	Eats: boolean,
	-- The nearest slot in the row behind, whose dino steps up when this one frees.
	Behind: Slot?,
	Dino: Dino?,
	-- A fill is already queued for this slot.
	Pending: boolean,
}

type Crowd = {
	Plot: Model,
	-- The camp's tables changed (a side table bought, or a wipe): rebuilt on the next check.
	Stale: boolean,
	TablePads: { BasePart },
	PlotFrame: CFrame,
	GroundY: number,
	Species: Species,
	Slots: { Slot },
	Dinos: { Dino },
	-- Queued slot fills: { Time, Slot }.
	Events: { { any } },
	-- Walls in front (plot-local), and the largest dino's clearance from them.
	FenceLine: number,
	TableWalls: { { number } },
	Reach: number,
	Clear: number,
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
-- camp, never past the fence or a table (the front row only presses up to them). It behaves like a queue: each item
-- a table eats feeds the nearest front-row dino, which eats and fades out; the dinos behind step up one by one and a
-- newcomer walks in at the back. Camps beyond CreatureConfig.AnimateRadius are frozen.
local CrowdController = {
	_crowds = {} :: { [Model]: Crowd },
	_species = {} :: { [string]: Species },
	_folder = nil :: Folder?,
}

-- Dinos face +Z (into the camp); plot-local -Z is the front.
local FACING = CFrame.Angles(0, math.pi, 0)

local function noise(t: number): number
	return math.sin(t) * 0.6 + math.sin(t * 2.3 + 1.7) * 0.4
end

local function smooth(alpha: number): number
	local t = math.clamp(alpha, 0, 1)
	return t * t * (3 - 2 * t)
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

-- The furthest plot-local z a nose may reach at `x`: the fence line, or a table where one sticks out past it.
local function noseLimit(crowd: Crowd, x: number): number
	return math.min(crowd.FenceLine, frontLimit(crowd.TableWalls, x, crowd.Reach) or math.huge) - crowd.Clear
end

local function homeOf(crowd: Crowd, slot: Slot, dino: Dino): CFrame
	return crowd.PlotFrame
		* CFrame.new(slot.X, crowd.GroundY, slot.NoseZ - dino.HalfLength)
		* FACING
		* CFrame.Angles(0, slot.Yaw, 0)
end

function CrowdController:OnInit() end

function CrowdController:OnStart()
	local folder = Instance.new("Folder")
	folder.Name = "DinoCrowds"
	folder.Parent = Workspace
	self._folder = folder

	local function onTableChanged(pad: Instance)
		if Pads.GetType(pad) ~= "Table" then
			return
		end
		for plot, crowd in self._crowds do
			if Pads.GetPlot(pad) == plot or table.find(crowd.TablePads, pad :: BasePart) then
				crowd.Stale = true
			end
		end
	end
	CollectionService:GetInstanceAddedSignal(ZoneConfig.Tag):Connect(onTableChanged)
	CollectionService:GetInstanceRemovedSignal(ZoneConfig.Tag):Connect(onTableChanged)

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
		if crowd and (not claimed or distance > ThreatConfig.VisualRadius or crowd.Stale) then
			crowd.Trove:Destroy()
			self._crowds[plot] = nil
			crowd = nil
		end
		if claimed and distance <= ThreatConfig.VisualRadius and not crowd then
			crowd = self:_Build(plot)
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

-- A pooled dino of random size, parented and visible.
function CrowdController:_NewDino(crowd: Crowd): Dino
	local c = CustomerConfig
	local species = crowd.Species
	local part = table.remove(species.Pool)
	if not part then
		part = species.Template:Clone()
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
	end
	local scale = c.MinScale + math.random() * (c.MaxScale - c.MinScale)
	part.Size = species.Template.Size * scale
	part.LocalTransparencyModifier = 0
	part.Parent = self._folder
	local offset = species.Offset
	local dino: Dino = {
		Part = part,
		Offset = CFrame.new(offset.Position * scale) * offset.Rotation,
		HalfLength = species.Size.Z * scale / 2,
		Phase = math.random() * 100,
		Slot = nil,
		Mode = "Idle",
		From = CFrame.identity,
		Start = 0,
		Duration = 0,
		Pose = CFrame.identity,
	}
	table.insert(crowd.Dinos, dino)
	return dino
end

function CrowdController:_Release(crowd: Crowd, dino: Dino)
	local index = table.find(crowd.Dinos, dino)
	if index then
		table.remove(crowd.Dinos, index)
	end
	dino.Part.Parent = nil
	dino.Part.LocalTransparencyModifier = 0
	table.insert(crowd.Species.Pool, dino.Part)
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
	local tablePads: { BasePart } = {}
	local tables: { Instance } = {}
	for _, pad in CollectionService:GetTagged(ZoneConfig.Tag) do
		if pad:IsA("BasePart") and Pads.GetType(pad) == "Table" and Pads.GetPlot(pad) == plot then
			local _, tableModel = Pads.GetSurface(pad)
			table.insert(tablePads, pad)
			table.insert(tables, tableModel or pad)
		end
	end
	local fenceLine = frontLimit(collectWalls(plotFrame, { fenceWall }), 0, math.huge)
	if not fenceLine then
		return nil
	end

	-- Clearances for the largest dino, so any dino fits any slot: the turned and swaying body's corner stays behind
	-- its wall at full press, and turning swings the nose sideways (matters beside a table that sticks out).
	local maxJostle = 0
	for _, motion in c.Motion do
		maxJostle = math.max(maxJostle, motion.Jostle)
	end
	local maxYaw = math.rad(c.YawJitter + c.WobbleYaw * maxJostle)
	local maxHalf = species.Size * c.MaxScale / 2
	local areaLocal = plotFrame:PointToObjectSpace(area.Position)

	local trove = Trove.new()
	local crowd: Crowd = {
		Plot = plot,
		Stale = false,
		TablePads = tablePads,
		PlotFrame = plotFrame,
		GroundY = areaLocal.Y + area.Size.Y / 2,
		Species = species,
		Slots = {},
		Dinos = {},
		Events = {},
		FenceLine = fenceLine,
		TableWalls = collectWalls(plotFrame, tables),
		Reach = maxHalf.X + c.WobbleSide * maxJostle + maxHalf.Z * math.sin(maxYaw),
		Clear = c.ClearOfFence + maxHalf.X * math.sin(maxYaw),
		Animate = false,
		Trove = trove,
	}
	self._crowds[plot] = crowd
	trove:Add(function()
		for _, dino in table.clone(crowd.Dinos) do
			self:_Release(crowd, dino)
		end
	end)

	local width = area.Size.X
	local pitchX = species.Size.X * c.MaxScale * c.SideSpacing
	local pitchZ = species.Size.Z * c.MaxScale * c.RowSpacing
	local perRow = math.max(1, math.floor(width / pitchX))
	local rows: { { Slot } } = {}
	for index = 1, level.CrowdSize do
		local row = (index - 1) // perRow
		local column = (index - 1) % perRow
		-- Stagger every other row half a pitch, so heads sit between the tails in front.
		local stagger = if row % 2 == 1 then pitchX / 2 else 0
		local x = areaLocal.X + (column - (perRow - 1) / 2) * pitchX + stagger + (math.random() * 2 - 1) * pitchX * c.SideJitter
		x = math.clamp(x, areaLocal.X - width / 2 + maxHalf.X, areaLocal.X + width / 2 - maxHalf.X)
		local noseZ = noseLimit(crowd, x) - c.Press - pitchZ * row
		if row > 0 then
			noseZ -= math.random() * c.RowJitter
		end
		local slot: Slot = {
			X = x,
			NoseZ = noseZ,
			Yaw = math.rad((math.random() * 2 - 1) * c.YawJitter),
			Front = row == 0,
			Eats = row == 0 and frontLimit(crowd.TableWalls, x, crowd.Reach) ~= nil,
			Behind = nil,
			Dino = nil,
			Pending = false,
		}
		rows[row + 1] = rows[row + 1] or {}
		table.insert(rows[row + 1], slot)
		table.insert(crowd.Slots, slot)
		local dino = self:_NewDino(crowd)
		dino.Slot = slot
		dino.Pose = homeOf(crowd, slot, dino)
		slot.Dino = dino
	end
	for row, slots in rows do
		for _, slot in slots do
			local best: Slot? = nil
			for _, candidate in rows[row + 1] or {} do
				if not best or math.abs(candidate.X - slot.X) < math.abs(best.X - slot.X) then
					best = candidate
				end
			end
			slot.Behind = best
		end
	end

	-- Every item a table eats (the server's count dropping) feeds one dino; a break empties the tables, not a feed.
	for _, pad in tablePads do
		local tableX = plotFrame:PointToObjectSpace(pad.Position).X
		local last = Pads.GetCount(pad)
		trove:Connect(pad:GetAttributeChangedSignal(ZoneConfig.CountAttribute), function()
			local count = Pads.GetCount(pad)
			if count < last and crowd.Animate and plot:GetAttribute(ThreatConfig.StateAttribute) ~= "Broken" then
				self:_Feed(crowd, last - count, tableX)
			end
			last = count
		end)
	end
	self:_Animate(crowd, os.clock())
	return crowd
end

-- The idle front-row dinos nearest the table eat; their slots are refilled from behind once they start to fade.
function CrowdController:_Feed(crowd: Crowd, amount: number, tableX: number)
	local c = CustomerConfig
	local now = os.clock()
	for _ = 1, amount do
		local best: Slot? = nil
		for _, slot in crowd.Slots do
			local dino = slot.Dino
			if slot.Front and dino and dino.Mode == "Idle" and math.abs(slot.X - tableX) <= c.EaterReach
				and (not best or math.abs(slot.X - tableX) < math.abs(best.X - tableX))
			then
				best = slot
			end
		end
		local dino = best and best.Dino
		if not best or not dino then
			return
		end
		dino.Mode = "Eat"
		dino.From = homeOf(crowd, best, dino)
		dino.Start = now
		dino.Slot = nil
		best.Dino = nil
		self:_QueueFill(crowd, best, now + c.EatTime + c.FadeTime / 2)
	end
end

function CrowdController:_QueueFill(crowd: Crowd, slot: Slot, at: number)
	if slot.Pending then
		return
	end
	slot.Pending = true
	table.insert(crowd.Events, { at, slot })
end

-- The dino behind steps up into `slot` (and its own slot is refilled next); the back row takes a newcomer.
function CrowdController:_Fill(crowd: Crowd, slot: Slot, now: number)
	local c = CustomerConfig
	slot.Pending = false
	if slot.Dino then
		return
	end
	local behind = slot.Behind
	if not behind then
		local dino = self:_NewDino(crowd)
		local home = homeOf(crowd, slot, dino)
		dino.Mode = "Enter"
		dino.From = home * CFrame.new(0, 0, c.EnterBack)
		dino.Pose = dino.From
		dino.Start = now
		dino.Duration = c.EnterBack / c.WalkSpeed
		dino.Slot = slot
		dino.Part.LocalTransparencyModifier = 1
		slot.Dino = dino
		return
	end
	local dino = behind.Dino
	if not dino then
		-- The slot behind is waiting for its own fill; try again once it has stepped up.
		self:_QueueFill(crowd, slot, now + c.RetryDelay)
		return
	end
	behind.Dino = nil
	slot.Dino = dino
	dino.Slot = slot
	dino.From = dino.Pose
	dino.Start = now
	dino.Duration = math.max(0.2, (homeOf(crowd, slot, dino).Position - dino.Pose.Position).Magnitude / c.WalkSpeed)
	-- A newcomer keeps fading in while it moves up.
	if dino.Mode ~= "Enter" then
		dino.Mode = "Walk"
	end
	self:_QueueFill(crowd, behind, now + c.QueueDelay)
end

function CrowdController:_Animate(crowd: Crowd, now: number)
	local events = crowd.Events
	local index = 1
	while index <= #events do
		local event = events[index]
		if event[1] <= now then
			table.remove(events, index)
			self:_Fill(crowd, event[2], now)
		else
			index += 1
		end
	end

	local state = (crowd.Plot:GetAttribute(ThreatConfig.StateAttribute) :: string?) or "Calm"
	local motion = CustomerConfig.Motion[state] or CustomerConfig.Motion.Calm
	local c = CustomerConfig
	local parts, cframes = {}, {}
	for _, dino in table.clone(crowd.Dinos) do
		local t = now * motion.Speed + dino.Phase
		local slot = dino.Slot
		local pose: CFrame
		if dino.Mode == "Eat" then
			local elapsed = now - dino.Start
			if elapsed >= c.EatTime + c.FadeTime then
				self:_Release(crowd, dino)
				continue
			end
			dino.Part.LocalTransparencyModifier = math.clamp((elapsed - c.EatTime) / c.FadeTime, 0, 1)
			pose = dino.From * CFrame.new(0, math.abs(math.sin(elapsed * c.EatBobRate)) * c.EatBob, -c.Press)
		elseif (dino.Mode == "Walk" or dino.Mode == "Enter") and slot then
			local alpha = (now - dino.Start) / dino.Duration
			local target = homeOf(crowd, slot, dino)
			local position = dino.From.Position:Lerp(target.Position, smooth(alpha))
			-- Never past the fence or a table on the way, whatever line it walks.
			local plotLocal = crowd.PlotFrame:PointToObjectSpace(position)
			local maxZ = noseLimit(crowd, plotLocal.X) - dino.HalfLength
			if plotLocal.Z > maxZ then
				position = crowd.PlotFrame * Vector3.new(plotLocal.X, plotLocal.Y, maxZ)
			end
			local hop = math.abs(math.sin(now * c.WalkHopRate + dino.Phase)) * c.WalkHop
			pose = CFrame.new(position) * target.Rotation * CFrame.new(0, hop, 0)
			if dino.Mode == "Enter" then
				dino.Part.LocalTransparencyModifier = 1 - math.clamp(alpha, 0, 1)
			end
			if alpha >= 1 then
				dino.Mode = "Idle"
				dino.Part.LocalTransparencyModifier = 0
			end
		elseif slot then
			-- Lunges ride the fence's jolt wave, so a dino hits the fence as the section in front of it jolts.
			local lunge = FenceController.GetJolt(state, slot.X, now) * motion.Lunge * (if slot.Front then 1 else c.BackRowLunge)
			-- 0..1 of the press distance; the front row touches its wall at 1, never past it.
			local press = math.clamp(motion.Press + noise(t * 0.5) * motion.Surge + lunge, 0, 1)
			local hop = if slot.Eats and state == "Broken"
				then math.abs(math.sin(t * 2)) * c.EatBob
				else math.abs(math.sin(t * 1.3)) * motion.Hop
			pose = homeOf(crowd, slot, dino)
				* CFrame.new(noise(t * 0.7 + 3) * c.WobbleSide * motion.Jostle, hop, -press * c.Press)
				* CFrame.Angles(0, math.rad(noise(t * 0.9 + 7) * c.WobbleYaw * motion.Jostle), 0)
		else
			pose = dino.Pose
		end
		dino.Pose = pose
		table.insert(parts, dino.Part)
		table.insert(cframes, pose * dino.Offset)
	end
	Workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

return CrowdController
