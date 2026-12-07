--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Packages = ReplicatedStorage.Packages
local BridgeNet2 = require(Packages.BridgeNet2)
local Signal = require(Packages.Signal)
local Spr = require(Packages.Spr)
local Trove = require(Packages.Trove)

local Shared = ReplicatedStorage.Shared
local Bridges = require(Shared.Bridges)
local Pads = require(Shared.Pads)
local Upgrades = require(Shared.Upgrades)
local CarryConfig = require(Shared.Configs.CarryConfig)
local PlotConfig = require(Shared.Configs.PlotConfig)
local ZoneConfig = require(Shared.Configs.ZoneConfig)

local DataController = require(script.Parent.DataController)
local MachineController -- required in OnInit: it requires this module too

local player = Players.LocalPlayer

local Assets = ReplicatedStorage:WaitForChild("Assets")

-- Runs the carry stack locally so pickups feel instant (user's call); the server checks every deposit and pickup.
local CarryController = {
	-- Juice hooks (sounds/VFX in M9). (item, amount): items joined the stack (before the server confirms a pickup).
	ItemPickedUp = Signal.new() :: Signal.Signal<string, number>,
	-- (pad, item, amount): the stack was dropped on a machine input or table.
	ItemDeposited = Signal.new() :: Signal.Signal<BasePart, string, number>,
	-- (pad, item): stepped on a pad that doesn't take the item you carry.
	WrongItem = Signal.new() :: Signal.Signal<BasePart, string>,

	_item = nil :: string?,
	_visuals = {} :: { BasePart },
	-- Bumped on every reset, so a late pickup reply can't edit a newer stack.
	_generation = 0,
	_pending = false,
	_pickupTimer = 0,
	_lastPad = nil :: BasePart?,
	_pads = {} :: { [BasePart]: Model },
	_templates = {} :: { [string]: { BasePart } },
	_characterTrove = Trove.new(),
	_holdTrack = nil :: AnimationTrack?,
	_maxLabel = nil :: Attachment?,
	-- The pad already flashed for the wrong item, so standing on it flashes once.
	_flashedPad = nil :: BasePart?,
	_depositBridge = nil :: any,
	_pickupBridge = nil :: any,
	_dropBridge = nil :: any,
}

local function resolveAsset(path: string): Instance?
	local node: Instance? = Assets
	for _, name in string.split(path, ".") do
		node = node and node:FindFirstChild(name)
	end
	return node
end

-- A light, non-colliding copy of an asset's mesh (the chicken assets carry thousands of animation instances).
local function makeTemplate(model: Instance, size: number): BasePart?
	local source = if model:IsA("Model") then model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
		else model:FindFirstChildWhichIsA("BasePart", true)
	if not source then
		return nil
	end
	local part = source:Clone()
	for _, child in part:GetDescendants() do
		if not child:IsA("SurfaceAppearance") then
			child:Destroy()
		end
	end
	part.Size *= size / math.max(part.Size.X, part.Size.Y, part.Size.Z)
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	-- Height once standing in its asset's orientation, for stacking.
	local up = part.CFrame:VectorToObjectSpace(Vector3.yAxis)
	part:SetAttribute("StackHeight", math.abs(up.X * part.Size.X) + math.abs(up.Y * part.Size.Y) + math.abs(up.Z * part.Size.Z))
	return part
end

function CarryController:OnInit()
	MachineController = require(script.Parent.MachineController)
end

function CarryController:OnStart()
	self._depositBridge = BridgeNet2.ReferenceBridge(Bridges.CarryDeposit)
	self._pickupBridge = BridgeNet2.ReferenceBridge(Bridges.CarryPickup)
	self._dropBridge = BridgeNet2.ReferenceBridge(Bridges.CarryDrop)

	CollectionService:GetInstanceAddedSignal(ZoneConfig.Tag):Connect(function(pad)
		self:_AddPad(pad)
	end)
	CollectionService:GetInstanceRemovedSignal(ZoneConfig.Tag):Connect(function(pad)
		self._pads[pad :: BasePart] = nil
	end)
	for _, pad in CollectionService:GetTagged(ZoneConfig.Tag) do
		self:_AddPad(pad)
	end

	player.CharacterAdded:Connect(function(character)
		self:_Reset()
		self:_SetCharacterGroup(character)
		self:_LoadHold(character)
	end)
	if player.Character then
		self:_SetCharacterGroup(player.Character)
		task.spawn(self._LoadHold, self, player.Character)
	end
	RunService.Heartbeat:Connect(function(dt)
		self:_Step(dt)
	end)
end

-- Local only: dropped items exist only on this client, so only this client's physics needs the group.
function CarryController:_SetCharacterGroup(character: Model)
	local function apply(part: Instance)
		if part:IsA("BasePart") and not part:GetAttribute("StackHeight") then
			part.CollisionGroup = CarryConfig.CharacterCollisionGroup
		end
	end
	for _, part in character:GetDescendants() do
		apply(part)
	end
	self._characterTrove:Connect(character.DescendantAdded, apply)
end

function CarryController:_LoadHold(character: Model)
	-- shortcut: no hold pose until ServerStorage.Animations.CarryHold is published and its id is in CarryConfig.
	if CarryConfig.HoldAnimationId == "" then
		return
	end
	local humanoid = character:WaitForChild("Humanoid", 5)
	local animator = humanoid and humanoid:WaitForChild("Animator", 5)
	-- Re-check after the yields: the character may have respawned meanwhile.
	if not animator or not animator:IsA("Animator") or player.Character ~= character then
		return
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = CarryConfig.HoldAnimationId
	local track = animator:LoadAnimation(animation)
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = true
	self._characterTrove:Add(track)
	self._characterTrove:Add(animation)
	self._holdTrack = track
	self:_OnStackChanged()
end

-- Hold pose while carrying, "MAX" above a full stack.
function CarryController:_OnStackChanged()
	local count = #self._visuals
	local track = self._holdTrack
	if track then
		if count > 0 and not track.IsPlaying then
			track:Play(CarryConfig.HoldFadeTime)
		elseif count == 0 and track.IsPlaying then
			track:Stop(CarryConfig.HoldFadeTime)
		end
	end

	local full = count >= self:_GetCapacity()
	local label = self._maxLabel
	if not full then
		if label then
			(label:FindFirstChildOfClass("BillboardGui") :: BillboardGui).Enabled = false
		end
		return
	end
	local root = self:_GetRoot()
	if not root then
		return
	end
	if not label or label.Parent ~= root then
		label = self:_CreateMaxLabel(root)
	end
	local top = (self._visuals[count]:GetAttribute("NextBase") :: number?) or 0
	label.Position = Vector3.new(CarryConfig.StackOffset.X, top + CarryConfig.MaxLabelHeight, CarryConfig.StackOffset.Z);
	(label:FindFirstChildOfClass("BillboardGui") :: BillboardGui).Enabled = true
end

function CarryController:_CreateMaxLabel(root: BasePart): Attachment
	local attachment = self._characterTrove:Add(Instance.new("Attachment"))
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(90, 36)
	gui.AlwaysOnTop = true
	gui.Enabled = false
	gui.Adornee = attachment
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	-- The default TextLabel font at weight Black, like the HUD (user's call).
	text.FontFace = Font.new(text.FontFace.Family, Enum.FontWeight.Heavy)
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	text.Text = "MAX"
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = text
	text.Parent = gui
	gui.Parent = attachment
	attachment.Parent = root
	self._maxLabel = attachment
	return attachment
end

-- A fresh unanchored, non-colliding copy of an item's visual. Nil if the asset is missing.
function CarryController:CreateItemVisual(item: string): BasePart?
	local templates = self._templates[item]
	if not templates then
		templates = {}
		local info = CarryConfig.Items[item]
		local asset = info and resolveAsset(info.Asset)
		if asset then
			local sources = if asset:IsA("Folder") then asset:GetChildren() else { asset }
			for _, source in sources do
				local template = makeTemplate(source, info.Size)
				if template then
					table.insert(templates, template)
				end
			end
		end
		self._templates[item] = templates
	end
	if #templates == 0 then
		return nil
	end
	return templates[math.random(#templates)]:Clone()
end

function CarryController:GetItem(): (string?, number)
	return self._item, #self._visuals
end

function CarryController:_AddPad(pad: Instance)
	if not pad:IsA("BasePart") then
		return
	end
	local plot = Pads.GetPlot(pad)
	if plot then
		self._pads[pad] = plot
	end
end

function CarryController:_GetCapacity(): number
	return Upgrades.GetCapacity(DataController:Get("LevelState"), DataController:Get("Level") or 1)
end

function CarryController:_GetOwnPlot(): Model?
	local plotId = player:GetAttribute(PlotConfig.PlayerPlotAttribute)
	local plots = Workspace:FindFirstChild(PlotConfig.PlotsFolderName)
	local plot = plotId and plots and plots:FindFirstChild(tostring(plotId))
	return if plot and plot:IsA("Model") then plot else nil
end

function CarryController:_GetRoot(): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return humanoid.RootPart
end

function CarryController:_Step(dt: number)
	local root = self:_GetRoot()
	local plot = self:_GetOwnPlot()
	if not root or not plot then
		return
	end

	local pad: BasePart? = nil
	for candidate, candidatePlot in self._pads do
		if candidatePlot == plot and Pads.IsStandable(candidate) and Pads.Contains(candidate, root.Position, 0) then
			pad = candidate
			break
		end
	end
	if pad ~= self._lastPad then
		self._lastPad = pad
		self._flashedPad = nil
		-- Full timer, so the first item comes the moment you step on.
		self._pickupTimer = CarryConfig.PickupInterval
	end
	if not pad then
		return
	end

	local level = DataController:Get("Level") or 1
	local count = #self._visuals
	local padType = Pads.GetType(pad)
	if padType == "Source" then
		local item = Pads.GetOutputItem(pad, level)
		if item and self._item ~= nil and self._item ~= item then
			self:_Drop(root)
			return
		end
		if item and (self._item == nil or self._item == item) and count < self:_GetCapacity() then
			self._pickupTimer += dt
			if self._pickupTimer >= CarryConfig.PickupInterval then
				self._pickupTimer = 0
				self:_Add(item, 1, root, Pads.GetSurface(pad))
			end
		end
	elseif padType == "MachineOutput" then
		local item = Pads.GetOutputItem(pad, level)
		if item and self._item ~= nil and self._item ~= item and Pads.GetCount(pad) > 0 then
			self:_Drop(root)
			return
		end
		local want = math.min(self:_GetCapacity() - count, Pads.GetCount(pad))
		if not self._pending and item and (self._item == nil or self._item == item) and want > 0 then
			self:_RequestPickup(pad, item, want, root)
		end
	elseif count > 0 and self._item ~= nil then
		local target = if padType == "CashPile" then self:_GetEmptiestTable(plot) else pad
		local accepts = target and Pads.GetInputItem(target, level)
		-- A table past its stock cap refuses the stack like a wrong item.
		local full = target ~= nil and Pads.GetType(target) == "Table"
			and Pads.GetCount(target) + count > Upgrades.GetTableCap(DataController:Get("LevelState"), level)
		if target and accepts == self._item and not full then
			self:_Deposit(target)
		elseif target and accepts ~= nil and self._flashedPad ~= pad then
			self._flashedPad = pad
			self:_FlashWrong(target, self._item)
		end
	end
end

function CarryController:_GetEmptiestTable(plot: Model): BasePart?
	local pads = {}
	for candidate, candidatePlot in self._pads do
		if candidatePlot == plot then
			table.insert(pads, candidate)
		end
	end
	return Pads.GetEmptiestTable(pads)
end

function CarryController:_RequestPickup(pad: BasePart, item: string, want: number, root: BasePart)
	self._pending = true
	local generation = self._generation
	self:_Add(item, want, root, Pads.GetSurface(pad))

	local done = false
	local function finish()
		if done then
			return
		end
		done = true
		task.delay(CarryConfig.PickupRetryDelay, function()
			if self._generation == generation then
				self._pending = false
			end
		end)
	end
	task.delay(CarryConfig.PickupTimeout, finish)
	task.spawn(function()
		local granted = self._pickupBridge:InvokeServerAsync({ Pad = pad, Count = want })
		if self._generation ~= generation or done then
			return
		end
		if typeof(granted) == "number" and granted < want then
			self:_RemoveTop(want - granted)
		end
		finish()
	end)
end

-- Client-only red flash on the pad (and its table); nothing moves.
function CarryController:_FlashWrong(pad: BasePart, item: string)
	local _, tableModel = Pads.GetSurface(pad)
	local highlight = Instance.new("Highlight")
	highlight.Adornee = tableModel or pad
	highlight.FillColor = CarryConfig.WrongFlashColor
	highlight.OutlineColor = CarryConfig.WrongFlashColor
	highlight.FillTransparency = 0.4
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = pad
	local fade = TweenService:Create(highlight, TweenInfo.new(CarryConfig.WrongFlashTime), { FillTransparency = 1, OutlineTransparency = 1 })
	fade.Completed:Once(function()
		highlight:Destroy()
	end)
	fade:Play()
	self.WrongItem:Fire(pad, item)
end

function CarryController:_Deposit(pad: BasePart)
	local item = self._item :: string
	local amount = #self._visuals
	self._depositBridge:Fire({ Pad = pad, Count = amount })
	self.ItemDeposited:Fire(pad, item, amount)
	local firstSlot = MachineController:GetShownCount(pad) + 1
	MachineController:ExpectIncoming(pad, #self._visuals)
	for index, visual in self._visuals do
		Spr.stop(visual)
		local cframe = visual.CFrame
		visual.Anchored = true
		local weld = visual:FindFirstChildOfClass("Weld")
		if weld then
			weld:Destroy()
		end
		visual.CFrame = cframe
		-- Lands where the pad's display will show it, and the display takes over from there.
		local tween = TweenService:Create(
			visual,
			TweenInfo.new(CarryConfig.FlyTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, (index - 1) * CarryConfig.FlyStagger),
			{ CFrame = MachineController:GetSlotCFrame(pad, visual, firstSlot + index - 1) }
		)
		tween.Completed:Once(function()
			visual:Destroy()
			MachineController:Land(pad)
		end)
		tween:Play()
	end
	-- Flying items are no longer the stack's; they destroy themselves on landing.
	for _, visual in self._visuals do
		self._characterTrove:Pop(visual)
	end
	self._visuals = {}
	self._item = nil
	self:_OnStackChanged()
end

-- Drops the stack to switch items: the top DropMax tumble to the ground with physics and fade after a while.
function CarryController:_Drop(root: BasePart)
	self._dropBridge:Fire({})
	local count = #self._visuals
	for index, visual in self._visuals do
		Spr.stop(visual)
		self._characterTrove:Pop(visual)
		if index <= count - CarryConfig.DropMax then
			visual:Destroy()
			continue
		end
		local weld = visual:FindFirstChildOfClass("Weld")
		if weld then
			weld:Destroy()
		end
		local scatter = CarryConfig.DropScatter
		local start = root.CFrame
			* CFrame.new((math.random() * 2 - 1) * scatter, 0, CarryConfig.StackOffset.Z + (math.random() * 2 - 1) * scatter)
		visual.CFrame = CFrame.new(start.Position) * visual.CFrame.Rotation
		visual.CollisionGroup = CarryConfig.DropCollisionGroup
		visual.CanCollide = true
		visual.Massless = false
		visual.Parent = Workspace

		-- Cancels part of gravity so the item drifts down instead of dropping like a stone.
		local attachment = Instance.new("Attachment")
		attachment.Parent = visual
		local lift = Instance.new("VectorForce")
		lift.Attachment0 = attachment
		lift.RelativeTo = Enum.ActuatorRelativeTo.World
		lift.ApplyAtCenterOfMass = true
		lift.Force = Vector3.yAxis * visual.AssemblyMass * Workspace.Gravity * (1 - CarryConfig.DropGravityScale)
		lift.Parent = visual

		local spread = CarryConfig.DropSpread
		visual.AssemblyLinearVelocity = root.CFrame.LookVector * CarryConfig.DropForwardSpeed
			+ Vector3.yAxis * CarryConfig.DropUpSpeed
			+ Vector3.new((math.random() * 2 - 1) * spread, 0, (math.random() * 2 - 1) * spread)
		local spin = CarryConfig.DropSpin
		visual.AssemblyAngularVelocity = Vector3.new(math.random() * 2 - 1, math.random() * 2 - 1, math.random() * 2 - 1) * spin

		task.delay(CarryConfig.DropLifetime, function()
			if not visual.Parent then
				return
			end
			local shrink = TweenService:Create(visual, TweenInfo.new(CarryConfig.DropFadeTime), { Size = visual.Size * 0.05 })
			shrink.Completed:Once(function()
				visual:Destroy()
			end)
			shrink:Play()
		end)
	end
	self._visuals = {}
	self._item = nil
	self:_OnStackChanged()
end

-- Adds items to the top of the stack; with `from`, each flies there from that part's top, one after another.
function CarryController:_Add(item: string, amount: number, root: BasePart, from: BasePart?)
	self._item = item
	for index = 1, amount do
		local visual = self:CreateItemVisual(item)
		if not visual then
			break
		end
		local height = (visual:GetAttribute("StackHeight") :: number?) or 1
		local below = self._visuals[#self._visuals]
		local base = if below then (below:GetAttribute("NextBase") :: number) else CarryConfig.StackOffset.Y
		visual:SetAttribute("NextBase", base + height * CarryConfig.StackSpacing)
		local slot = CFrame.new(CarryConfig.StackOffset.X, base + height / 2, CarryConfig.StackOffset.Z)
			* CFrame.Angles(0, math.random() * 0.4 - 0.2, 0)
			* visual.CFrame.Rotation

		local weld = Instance.new("Weld")
		weld.Part0 = root
		weld.Part1 = visual
		weld.C0 = slot
		local delay = if from then (index - 1) * CarryConfig.PickupStagger else 0
		if from then
			local start = from.CFrame * CFrame.new(0, from.Size.Y / 2 + height / 2, 0)
			weld.C0 = root.CFrame:ToObjectSpace(CFrame.new(start.Position)) * visual.CFrame.Rotation
			TweenService:Create(
				weld,
				TweenInfo.new(CarryConfig.FlyTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, delay),
				{ C0 = slot }
			):Play()
		end
		weld.Parent = visual

		local size = visual.Size
		visual.Size = size * 0.2
		visual.Parent = root.Parent
		self._characterTrove:Add(visual)
		local function grow()
			if visual.Parent then
				Spr.target(visual, CarryConfig.PopDamping, CarryConfig.PopFrequency, { Size = size })
			end
		end
		-- Stays tiny until its turn to fly, so waiting items don't pile up on the table. Not in the trove: it ends
		-- within a second and skips a removed visual, while a trove entry per item would grow all session.
		if delay > 0 then
			task.delay(delay, grow)
		else
			grow()
		end
		table.insert(self._visuals, visual)
	end
	self.ItemPickedUp:Fire(item, amount)
	self:_OnStackChanged()
end

function CarryController:_RemoveTop(amount: number)
	for _ = 1, math.min(amount, #self._visuals) do
		local visual = table.remove(self._visuals) :: BasePart
		Spr.stop(visual)
		self._characterTrove:Remove(visual)
	end
	if #self._visuals == 0 then
		self._item = nil
	end
	self:_OnStackChanged()
end

function CarryController:_Reset()
	for _, visual in self._visuals do
		Spr.stop(visual)
	end
	self._characterTrove:Clean()
	self._holdTrack = nil
	self._maxLabel = nil
	self._flashedPad = nil
	self._visuals = {}
	self._item = nil
	self._generation += 1
	self._pending = false
	self._lastPad = nil
end

return CarryController
