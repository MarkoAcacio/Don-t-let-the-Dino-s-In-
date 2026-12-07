--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Packages = ReplicatedStorage.Packages
local Trove = require(Packages.Trove)

local Shared = ReplicatedStorage.Shared
local Pads = require(Shared.Pads)
local ConveyorConfig = require(Shared.Configs.ConveyorConfig)
local MachineConfig = require(Shared.Configs.MachineConfig)
local UnlockConfig = require(Shared.Configs.UnlockConfig)
local PlotConfig = require(Shared.Configs.PlotConfig)
local ZoneConfig = require(Shared.Configs.ZoneConfig)

local CarryController = require(script.Parent.CarryController)

-- Draws an item riding each streamed-in conveyor every time the server sends one.
local ConveyorController = {
	_troves = {} :: { [Instance]: Trove.Trove },
}

function ConveyorController:OnInit() end

function ConveyorController:OnStart()
	local plots = Workspace:WaitForChild(PlotConfig.PlotsFolderName)
	for _, plot in plots:GetChildren() do
		-- Plots live for the whole session, so these connections are this controller's for good.
		plot.ChildAdded:Connect(function(child)
			self:_Watch(plot, child)
		end)
		plot.ChildRemoved:Connect(function(child)
			local trove = self._troves[child]
			if trove then
				trove:Destroy()
			end
			self._troves[child] = nil
		end)
		local existing = plot:FindFirstChild(ConveyorConfig.ModelName)
		if existing then
			self:_Watch(plot, existing)
		end
	end
end

-- The belt's two ends along its long side, the one nearer the From machine's output first.
local function getEnds(plot: Instance, model: Model): (Vector3, Vector3)
	local cframe, size = model:GetBoundingBox()
	local along = if size.X >= size.Z then cframe.RightVector * size.X / 2 else cframe.LookVector * size.Z / 2
	local top = cframe.Position + cframe.UpVector * size.Y / 2
	local a, b = top - along, top + along
	for _, pad in CollectionService:GetTagged(ZoneConfig.Tag) do
		if pad:IsA("BasePart") and pad:IsDescendantOf(plot) and Pads.GetType(pad) == "MachineOutput"
			and pad:GetAttribute(ZoneConfig.MachineAttribute) == ConveyorConfig.From
		then
			if (pad.Position - b).Magnitude < (pad.Position - a).Magnitude then
				a, b = b, a
			end
			break
		end
	end
	return a, b
end

function ConveyorController:_Watch(plot: Instance, child: Instance)
	if child.Name ~= ConveyorConfig.ModelName or not child:IsA("Model") or self._troves[child] then
		return
	end
	local trove = Trove.new()
	self._troves[child] = trove
	local item = MachineConfig.Machines[ConveyorConfig.From].Output
	local watchedAt = os.clock()
	local start: Vector3?, finish: Vector3? = nil, nil
	trove:Connect(child:GetAttributeChangedSignal(ConveyorConfig.SentAttribute), function()
		-- A just-bought belt is still scaling in (UnlockController); its box isn't the belt yet.
		if os.clock() - watchedAt < UnlockConfig.ModelPopTime then
			return
		end
		if not start or not finish then
			start, finish = getEnds(plot, child)
		end
		local visual = CarryController:CreateItemVisual(item)
		if not visual then
			return
		end
		local lift = Vector3.yAxis * ((visual:GetAttribute("StackHeight") :: number?) or 1) / 2
		visual.Anchored = true
		visual.CFrame = CFrame.new(start :: Vector3 + lift) * visual.CFrame.Rotation
		-- Not inside the belt model: it would grow the bounding box the next item's path is read from.
		visual.Parent = Workspace
		trove:Add(visual)
		local tween = trove:Add(TweenService:Create(visual, TweenInfo.new(ConveyorConfig.TravelTime, Enum.EasingStyle.Linear), {
			CFrame = CFrame.new(finish :: Vector3 + lift) * visual.CFrame.Rotation,
		}))
		tween.Completed:Once(function()
			trove:Remove(tween)
			trove:Remove(visual)
		end)
		tween:Play()
	end)
end

return ConveyorController
