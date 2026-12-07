--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local CarryConfig = require(Shared.Configs.CarryConfig)
local CreatureConfig = require(Shared.Configs.CreatureConfig)
local MachineConfig = require(Shared.Configs.MachineConfig)
local PlotConfig = require(Shared.Configs.PlotConfig)
local WorkerConfig = require(Shared.Configs.WorkerConfig)

local CarryController = require(script.Parent.CarryController)

local player = Players.LocalPlayer

type Walker = { Model: Model, Carry: number, Facing: Vector3 }
type Path = { Points: { Vector3 }, Length: number }

-- Draws every camp's hired workers from the phase the server writes on the plot (WorkerConfig), one Heartbeat for all.
-- Walkers are pooled; camps beyond CreatureConfig.AnimateRadius are frozen.
-- shortcut: placeholder body (two parts, no animation, no Humanoid) until worker art lands.
local WorkerController = {
	_walkers = {} :: { [Instance]: { [number]: Walker } },
	_paths = {} :: { [Instance]: Path },
	_pool = {} :: { Model },
}

local function makeWalker(): Model
	local model = Instance.new("Model")
	model.Name = "Worker"
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = WorkerConfig.BodySize
	body.Color = WorkerConfig.ShirtColor
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Shape = Enum.PartType.Ball
	head.Size = Vector3.one * WorkerConfig.HeadSize
	head.Color = WorkerConfig.SkinColor
	for _, part in { body, head } do
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Material = Enum.Material.SmoothPlastic
		part.Parent = model
	end
	-- Pivot at the feet.
	body.CFrame = CFrame.new(0, WorkerConfig.BodySize.Y / 2, 0)
	head.CFrame = CFrame.new(0, WorkerConfig.BodySize.Y + WorkerConfig.HeadSize / 2 - 0.1, 0)
	model.PrimaryPart = body
	model.WorldPivot = CFrame.new()
	return model
end

-- The point `distance` studs along the path, and the direction of travel there.
local function along(points: { Vector3 }, distance: number): (Vector3, Vector3)
	for index = 1, #points - 1 do
		local from, to = points[index], points[index + 1]
		local segment = (to - from).Magnitude
		if distance <= segment or index == #points - 1 then
			local unit = if segment > 0 then (to - from) / segment else Vector3.zAxis
			return from + unit * math.clamp(distance, 0, segment), unit
		end
		distance -= segment
	end
	return points[1], Vector3.zAxis
end

function WorkerController:OnInit() end

function WorkerController:OnStart()
	RunService.Heartbeat:Connect(function()
		self:_Step()
	end)
end

function WorkerController:_GetPath(plot: Model): Path?
	local cached = self._paths[plot]
	if cached then
		return cached
	end
	local folder = plot:FindFirstChild(WorkerConfig.PathName, true)
	if not folder then
		return nil
	end
	local points, length = {}, 0
	for index = 1, #folder:GetChildren() do
		local point = folder:FindFirstChild(tostring(index))
		if not point or not point:IsA("BasePart") then
			return nil
		end
		if index > 1 then
			length += (point.Position - points[index - 1]).Magnitude
		end
		table.insert(points, point.Position)
	end
	if #points < 2 then
		return nil
	end
	local path = { Points = points, Length = length }
	self._paths[plot] = path
	return path
end

function WorkerController:_Release(walkers: { [number]: Walker }, index: number)
	local walker = walkers[index]
	walkers[index] = nil
	self:_SetCarry(walker, 0)
	walker.Model.Parent = nil
	table.insert(self._pool, walker.Model)
end

function WorkerController:_Step()
	local plots = Workspace:FindFirstChild(PlotConfig.PlotsFolderName)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not plots or not root or not root:IsA("BasePart") then
		return
	end
	local now = Workspace:GetServerTimeNow()
	for _, plot in plots:GetChildren() do
		if not plot:IsA("Model") or (plot:GetPivot().Position - root.Position).Magnitude > CreatureConfig.AnimateRadius then
			continue
		end
		local walkers = self._walkers[plot] or {}
		self._walkers[plot] = walkers
		local path = self:_GetPath(plot)
		for index = 1, WorkerConfig.Max do
			local prefix = WorkerConfig.AttributePrefix .. index
			local phase = plot:GetAttribute(prefix .. "Phase")
			local walker = walkers[index]
			if not phase or not path then
				if walker then
					self:_Release(walkers, index)
				end
				continue
			end
			if not walker then
				local model = table.remove(self._pool) or makeWalker()
				local points = (path :: Path).Points
				walker = { Model = model, Carry = 0, Facing = (points[2] - points[1]).Unit }
				model.Parent = plot
				walkers[index] = walker
			end
			local since = (plot:GetAttribute(prefix .. "Since") :: number?) or now
			self:_Place(plot, walker :: Walker, index, path :: Path, phase, now - since)
			self:_SetCarry(walker :: Walker, (plot:GetAttribute(prefix .. "Carry") :: number?) or 0)
		end
	end
end

function WorkerController:_Place(plot: Model, walker: Walker, index: number, path: Path, phase: any, elapsed: number)
	local walked = math.min(elapsed * WorkerConfig.Speed, path.Length)
	local position, direction
	if phase == "Out" then
		position, direction = along(path.Points, walked)
	elseif phase == "Back" then
		position, direction = along(path.Points, path.Length - walked)
		direction = -direction
	elseif phase == "Unload" then
		position, direction = path.Points[#path.Points], walker.Facing
	else
		position, direction = path.Points[1], walker.Facing
	end
	walker.Facing = direction
	local walking = (phase == "Out" or phase == "Back") and walked < path.Length
	local bob = if walking then math.abs(math.sin(elapsed * WorkerConfig.BobSpeed)) * WorkerConfig.BobHeight else 0
	local side = plot:GetPivot().RightVector * (index - (WorkerConfig.Max + 1) / 2) * WorkerConfig.Spacing
	local flat = Vector3.new(direction.X, 0, direction.Z)
	local look = if flat.Magnitude > 0.01 then flat.Unit else Vector3.zAxis
	local feet = position + side + Vector3.yAxis * bob
	walker.Model:PivotTo(CFrame.lookAt(feet, feet + look))
end

-- Rebuilds the carried stack (in front, like the player's) when the count changes.
function WorkerController:_SetCarry(walker: Walker, carry: number)
	if carry == walker.Carry then
		return
	end
	walker.Carry = carry
	for _, child in walker.Model:GetChildren() do
		if child.Name == "Carried" then
			child:Destroy()
		end
	end
	local item = MachineConfig.Machines[WorkerConfig.From].Output
	local pivot = walker.Model:GetPivot()
	local base = WorkerConfig.BodySize.Y * 0.45
	for _ = 1, math.min(carry, WorkerConfig.CarryShown) do
		local visual = CarryController:CreateItemVisual(item)
		if not visual then
			break
		end
		local height = (visual:GetAttribute("StackHeight") :: number?) or 1
		visual.Name = "Carried"
		visual.Anchored = true
		visual.CFrame = pivot * CFrame.new(0, base + height / 2, -WorkerConfig.CarryAhead) * visual.CFrame.Rotation
		visual.Parent = walker.Model
		base += height * CarryConfig.StackSpacing
	end
end

return WorkerController
