--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Packages = ReplicatedStorage.Packages
local Trove = require(Packages.Trove)

local Shared = ReplicatedStorage.Shared
local CreatureConfig = require(Shared.Configs.CreatureConfig)

local player = Players.LocalPlayer

type State = "Idle" | "Walk" | "Run"

type Creature = {
	Model: Model,
	Mesh: BasePart,
	-- The model's pivot relative to its mesh (the chicken pivots are rotated oddly; the mesh stands upright).
	PivotOffset: CFrame,
	Bounds: CFrame,
	BoundsSize: Vector3,
	Height: number,
	Position: Vector3,
	Yaw: number,
	State: State,
	Target: Vector3,
	Timer: number,
	Active: boolean,
	Tracks: { [string]: AnimationTrack }?,
	Trove: Trove.Trove,
}

-- Pen chickens wander their pen with their own Idle/Walk/Run animations, all on this client. Anything farther than
-- AnimateRadius from your character is frozen, so other camps' creatures cost nothing.
local CreatureController = {
	_creatures = {} :: { [Instance]: Creature },
}

local function yawOf(look: Vector3): number
	return math.atan2(-look.X, -look.Z)
end

-- The pen's fenced area: the spread of everything in the pen that isn't a creature (the fence posts). Its bounding
-- box can't be used, since it includes the chickens, some of which start outside the posts.
local function getFencedArea(pen: Model): (CFrame, Vector3)
	-- shortcut: world-aligned, since plots only turn 0/180° (the pen's own pivot is turned 47°); use the plot's
	-- frame if plots ever rotate otherwise.
	local frame = CFrame.new(pen:GetBoundingBox().Position)
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, child in pen:GetChildren() do
		if (child:IsA("Model") or child:IsA("BasePart")) and not child:HasTag(CreatureConfig.PenChickenTag) then
			local point = frame:PointToObjectSpace(child:GetPivot().Position)
			low = low:Min(point)
			high = high:Max(point)
		end
	end
	if low.X > high.X then
		return frame, Vector3.zero
	end
	return frame * CFrame.new((low + high) / 2), high - low
end

function CreatureController:OnInit() end

function CreatureController:OnStart()
	local tag = CreatureConfig.PenChickenTag
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(model)
		self:_Add(model)
	end)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(model)
		local creature = self._creatures[model]
		if creature then
			creature.Trove:Destroy()
		end
		self._creatures[model] = nil
	end)
	for _, model in CollectionService:GetTagged(tag) do
		self:_Add(model)
	end

	local sinceCheck = math.huge
	RunService.Heartbeat:Connect(function(dt)
		sinceCheck += dt
		if sinceCheck >= CreatureConfig.CheckInterval then
			sinceCheck = 0
			self:_UpdateActive()
		end
		for _, creature in self._creatures do
			if creature.Active then
				self:_Step(creature, dt)
			end
		end
	end)
end

function CreatureController:_Add(model: Instance)
	if self._creatures[model] or not model:IsA("Model") then
		return
	end
	local mesh = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
	local pen = model.Parent
	if not mesh or not pen or not pen:IsA("Model") then
		return
	end
	local bounds, boundsSize = getFencedArea(pen)
	local position = mesh.Position
	self._creatures[model] = {
		Model = model,
		Mesh = mesh,
		PivotOffset = mesh.CFrame:ToObjectSpace(model:GetPivot()),
		Bounds = bounds,
		BoundsSize = boundsSize,
		Height = position.Y,
		Position = position,
		Yaw = yawOf(mesh.CFrame.LookVector),
		State = "Idle",
		Target = position,
		-- Random start so the pen doesn't move in lockstep.
		Timer = math.random() * CreatureConfig.IdleMax,
		Active = false,
		Tracks = nil,
		Trove = Trove.new(),
	}
end

function CreatureController:_UpdateActive()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local center = if root and root:IsA("BasePart") then root.Position else nil
	for _, creature in self._creatures do
		local active = center ~= nil and (creature.Position - center).Magnitude <= CreatureConfig.AnimateRadius
		if active == creature.Active then
			continue
		end
		creature.Active = active
		if active then
			self:_Play(creature, creature.State)
		elseif creature.Tracks then
			for _, track in creature.Tracks do
				track:Stop(CreatureConfig.AnimationFade)
			end
		end
	end
end

-- Loaded on first activation only, so frozen creatures never load animations.
function CreatureController:_GetTracks(creature: Creature): { [string]: AnimationTrack }
	if creature.Tracks then
		return creature.Tracks
	end
	local tracks = {}
	local controller = creature.Model:FindFirstChildOfClass("AnimationController")
	if controller then
		local animator = controller:FindFirstChildOfClass("Animator")
		if not animator then
			animator = creature.Trove:Add(Instance.new("Animator"))
			animator.Parent = controller
		end
		for _, animation in controller:GetChildren() do
			if animation:IsA("Animation") then
				local track = (animator :: Animator):LoadAnimation(animation)
				track.Looped = true
				creature.Trove:Add(track)
				tracks[animation.Name] = track
			end
		end
	end
	creature.Tracks = tracks
	return tracks
end

function CreatureController:_Play(creature: Creature, state: State)
	for name, track in self:_GetTracks(creature) do
		if name == state then
			if not track.IsPlaying then
				track:Play(CreatureConfig.AnimationFade)
			end
		elseif track.IsPlaying then
			track:Stop(CreatureConfig.AnimationFade)
		end
	end
end

function CreatureController:_PickTarget(creature: Creature): Vector3
	local margin = CreatureConfig.PenMargin
	local halfX = math.max(0, creature.BoundsSize.X / 2 - margin)
	local halfZ = math.max(0, creature.BoundsSize.Z / 2 - margin)
	local point = creature.Bounds * Vector3.new((math.random() * 2 - 1) * halfX, 0, (math.random() * 2 - 1) * halfZ)
	return Vector3.new(point.X, creature.Height, point.Z)
end

function CreatureController:_Step(creature: Creature, dt: number)
	if creature.State == "Idle" then
		creature.Timer -= dt
		if creature.Timer > 0 then
			return
		end
		creature.Target = self:_PickTarget(creature)
		creature.State = if math.random() < CreatureConfig.RunChance then "Run" else "Walk"
		self:_Play(creature, creature.State)
		return
	end

	local toTarget = creature.Target - creature.Position
	local distance = toTarget.Magnitude
	local speed = if creature.State == "Run" then CreatureConfig.RunSpeed else CreatureConfig.WalkSpeed
	if distance <= speed * dt then
		creature.Position = creature.Target
		creature.State = "Idle"
		creature.Timer = CreatureConfig.IdleMin + math.random() * (CreatureConfig.IdleMax - CreatureConfig.IdleMin)
		self:_Play(creature, "Idle")
	else
		local direction = toTarget / distance
		creature.Position += direction * speed * dt
		-- Shortest turn toward the walking direction.
		local delta = (yawOf(direction) - creature.Yaw + math.pi) % (2 * math.pi) - math.pi
		creature.Yaw += delta * math.min(1, CreatureConfig.TurnSpeed * dt)
	end

	local facing = creature.Yaw + math.rad(CreatureConfig.FacingYawOffset)
	creature.Model:PivotTo(CFrame.new(creature.Position) * CFrame.Angles(0, facing, 0) * creature.PivotOffset)
end

return CreatureController
