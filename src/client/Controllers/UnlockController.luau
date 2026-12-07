--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Packages = ReplicatedStorage.Packages
local BridgeNet2 = require(Packages.BridgeNet2)
local Spr = require(Packages.Spr)
local Trove = require(Packages.Trove)

local Shared = ReplicatedStorage.Shared
local Bridges = require(Shared.Bridges)
local Pads = require(Shared.Pads)
local EconomyConfig = require(Shared.Configs.EconomyConfig)
local PlotConfig = require(Shared.Configs.PlotConfig)
local UnlockConfig = require(Shared.Configs.UnlockConfig)
local ZoneConfig = require(Shared.Configs.ZoneConfig)

local HudController = require(script.Parent.HudController)
local MusicController = require(script.Parent.MusicController)

local player = Players.LocalPlayer

type View = {
	Pad: BasePart,
	Corners: { BasePart },
	CornerOffsets: { [BasePart]: CFrame },
	CornerColors: { [BasePart]: Color3 },
	Lift: NumberValue,
	Charging: boolean,
	LastPaidAt: number,
	Effects: Trove.Trove,
}
type Flight = { Bill: BasePart, From: Vector3, Via: Vector3, To: BasePart, Spin: Vector3, Start: number }

-- Draws every shown unlock pad (name, price left, fill) and its effects: bills sucked from your character into the
-- pad you pay, floating green corners and a rising tick while paying, and a pop + burst + scale-in on every buy.
local UnlockController = {
	_troves = {} :: { [Instance]: Trove.Trove },
	_views = {} :: { [Instance]: View },
	_flights = {} :: { Flight },
	_freeBills = {} :: { BasePart },
	_recentBuys = {} :: { [Instance]: { Template: string, At: number } },
	_recentModels = {} :: { [Instance]: { Model: Model, At: number } },
}

local function findLabel(id: any): string
	for _, entries in UnlockConfig.Levels do
		for _, entry in entries do
			if entry.Id == id then
				return entry.Label
			end
		end
	end
	return ""
end

-- Names of the models a buy can clone into a plot.
local templateNames: { [string]: true } = {}
for _, entries in UnlockConfig.Levels do
	for _, entry in entries do
		if entry.Template then
			templateNames[entry.Template] = true
		end
	end
end

local function lerp(range: { number }, t: number): number
	return range[1] + (range[2] - range[1]) * t
end

local function play(trove: Trove.Trove, instance: Instance, info: TweenInfo, goal: { [string]: any }): Tween
	local tween = TweenService:Create(instance, info, goal)
	trove:Add(tween, "Cancel")
	tween:Play()
	return tween
end

local function getCorners(pad: BasePart): { BasePart }
	local corners = {}
	local folder = pad.Parent and pad.Parent:FindFirstChild("Corners")
	for _, corner in if folder then folder:GetChildren() else {} do
		if corner:IsA("BasePart") then
			table.insert(corners, corner)
		end
	end
	return corners
end

local function getOwnPlot(): Instance?
	local plots = Workspace:FindFirstChild(PlotConfig.PlotsFolderName)
	return plots and plots:FindFirstChild(tostring(player:GetAttribute(PlotConfig.PlayerPlotAttribute)))
end

-- Grows a model from nothing to its own scale with a Back ease (owned by the model's lifetime).
local function popIn(model: Model, time: number)
	local trove = Trove.new()
	trove:AttachToInstance(model)
	local baseScale = model:GetScale()
	local scale = trove:Add(Instance.new("NumberValue"))
	scale.Value = 0.01
	model:ScaleTo(baseScale * scale.Value)
	trove:Connect(scale.Changed, function(value: number)
		model:ScaleTo(baseScale * math.max(value, 0.01))
	end)
	local tween = play(trove, scale, TweenInfo.new(time, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Value = 1 })
	trove:Connect(tween.Completed, function()
		trove:Destroy()
	end)
end

function UnlockController:OnInit() end

function UnlockController:OnStart()
	CollectionService:GetInstanceAddedSignal(ZoneConfig.Tag):Connect(function(pad)
		self:_Watch(pad)
	end)
	CollectionService:GetInstanceRemovedSignal(ZoneConfig.Tag):Connect(function(pad)
		local trove = self._troves[pad]
		if trove then
			trove:Destroy()
		end
		self._troves[pad] = nil
	end)
	for _, pad in CollectionService:GetTagged(ZoneConfig.Tag) do
		self:_Watch(pad)
	end

	BridgeNet2.ReferenceBridge(Bridges.UnlockBought):Connect(function(content: any)
		self:_OnBought(content)
	end)
	-- Bought models arrive in the plot right around the announcement; scale them in.
	local plots = Workspace:WaitForChild(PlotConfig.PlotsFolderName)
	for _, plot in plots:GetChildren() do
		plot.ChildAdded:Connect(function(child)
			if not child:IsA("Model") or not templateNames[child.Name] then
				return
			end
			-- The clone often replicates before the announcement; whichever comes second pops it.
			self._recentModels[plot] = { Model = child, At = os.clock() }
			local buy = self._recentBuys[plot]
			if buy and child.Name == buy.Template and os.clock() - buy.At < UnlockConfig.ModelPopWindow then
				self._recentBuys[plot] = nil
				self._recentModels[plot] = nil
				popIn(child, UnlockConfig.ModelPopTime)
			end
		end)
	end

	RunService.Heartbeat:Connect(function()
		self:_Step()
	end)
end

function UnlockController:_Watch(pad: Instance)
	if self._troves[pad] or not pad:IsA("BasePart") or Pads.GetType(pad) ~= "Unlock" then
		return
	end
	local priceGui = pad:FindFirstChild("PriceGui")
	local price = priceGui and priceGui:FindFirstChild("Price", true)
	local amount = price and price:FindFirstChild("Amount")
	local fill = pad:FindFirstChild("Fill", true)
	if not priceGui or not priceGui:IsA("SurfaceGui") or not price or not price:IsA("GuiObject")
		or not amount or not amount:IsA("TextLabel")
	then
		warn(`UnlockController: {pad:GetFullName()} has no PriceGui with a Price.Amount label`)
		return
	end
	local trove = Trove.new()
	self._troves[pad] = trove

	local title = trove:Clone(price) :: GuiObject
	title.Name = "Title"
	title.Position = UDim2.new(price.Position.X, UDim.new(1 - price.Position.Y.Scale, 0))
	title.Parent = price.Parent
	local titleText = title:FindFirstChild("Amount") :: TextLabel
	priceGui.Enabled = true
	if fill and fill:IsA("GuiObject") then
		fill.AnchorPoint = Vector2.new(0, 1)
		fill.Position = UDim2.fromScale(0, 1)
	end
	local pops: { UIScale } = {}
	for _, gui in { priceGui, pad:FindFirstChild("PadGui") } do
		local pop = gui and gui:FindFirstChild("Pop", true)
		if pop and pop:IsA("UIScale") then
			table.insert(pops, pop)
		end
	end

	local view: View = {
		Pad = pad,
		Corners = getCorners(pad),
		CornerOffsets = {},
		CornerColors = {},
		Lift = trove:Add(Instance.new("NumberValue")),
		Charging = false,
		LastPaidAt = 0,
		Effects = trove:Extend(),
	}
	for _, corner in view.Corners do
		view.CornerOffsets[corner] = pad.CFrame:ToObjectSpace(corner.CFrame)
		view.CornerColors[corner] = corner.Color
	end
	trove:Connect(view.Lift.Changed, function(lift: number)
		for corner, offset in view.CornerOffsets do
			corner.CFrame = pad.CFrame * CFrame.new(0, lift, 0) * offset
		end
	end)
	self._views[pad] = view
	trove:Add(function()
		self._views[pad] = nil
		for _, pop in pops do
			Spr.stop(pop)
		end
		for corner, offset in view.CornerOffsets do
			corner.CFrame = pad.CFrame * offset
			corner.Color = view.CornerColors[corner]
		end
	end)

	local lastPaid: number? = nil
	local function render()
		local total = pad:GetAttribute(UnlockConfig.PriceAttribute) :: number?
		local paid = (pad:GetAttribute(UnlockConfig.PaidAttribute) :: number?) or 0
		if not total then
			lastPaid = nil
			return
		end
		titleText.Text = findLabel(pad:GetAttribute(UnlockConfig.IdAttribute))
		amount.Text = HudController.FormatCash(total - paid)
		if fill and fill:IsA("GuiObject") then
			fill.Size = UDim2.fromScale(1, paid / total)
		end
		if lastPaid and paid > lastPaid then
			for _, pop in pops do
				pop.Scale = UnlockConfig.PaymentPop
				Spr.target(pop, UnlockConfig.PaymentPopDamping, UnlockConfig.PaymentPopFrequency, { Scale = 1 })
			end
			self:_OnPaid(view, paid / total)
		end
		lastPaid = paid
	end
	trove:Connect(pad:GetAttributeChangedSignal(UnlockConfig.PriceAttribute), render)
	trove:Connect(pad:GetAttributeChangedSignal(UnlockConfig.PaidAttribute), render)
	render()
end

-- A payment landed on this pad. Only the payer's client (the camp owner) flies bills and ticks.
function UnlockController:_OnPaid(view: View, progress: number)
	view.LastPaidAt = os.clock()
	if Pads.GetPlot(view.Pad) ~= getOwnPlot() then
		return
	end
	if not view.Charging then
		view.Charging = true
		view.Effects:Clean()
		local info = TweenInfo.new(UnlockConfig.FloatTime, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
		play(view.Effects, view.Lift, info, { Value = UnlockConfig.FloatHeight })
		for _, corner in view.Corners do
			play(view.Effects, corner, info, { Color = UnlockConfig.ChargeColor })
		end
	end
	MusicController:PlaySFX(UnlockConfig.TickSound, view.Pad, lerp(UnlockConfig.TickSpeed, progress))
	for _ = 1, UnlockConfig.BillsPerPayment do
		self:_LaunchBill(view.Pad)
	end
end

function UnlockController:_StopCharging(view: View)
	view.Charging = false
	view.Effects:Clean()
	local info = TweenInfo.new(UnlockConfig.FloatTime, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out)
	play(view.Effects, view.Lift, info, { Value = 0 })
	for _, corner in view.Corners do
		play(view.Effects, corner, info, { Color = view.CornerColors[corner] })
	end
end

function UnlockController:_LaunchBill(pad: BasePart)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local bill = table.remove(self._freeBills)
	if not bill then
		local part = Instance.new("Part")
		part.Size = EconomyConfig.BillSize
		part.Color = EconomyConfig.BillColor
		part.Material = Enum.Material.SmoothPlastic
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		bill = part
	end
	local billPart = bill :: BasePart
	billPart.Transparency = 0
	billPart.Size = EconomyConfig.BillSize
	billPart.CFrame = root.CFrame
	billPart.Parent = Workspace
	local angle = math.random() * math.pi * 2
	local radius = lerp(UnlockConfig.BillArcRadius, math.random())
	local via = root.Position
		+ Vector3.new(math.cos(angle) * radius, lerp(UnlockConfig.BillArcHeight, math.random()), math.sin(angle) * radius)
	local spin = UnlockConfig.BillSpin
	table.insert(self._flights, {
		Bill = billPart,
		From = root.Position,
		Via = via,
		To = pad,
		Spin = Vector3.new(math.random() * 2 - 1, math.random() * 2 - 1, math.random() * 2 - 1) * spin,
		Start = os.clock(),
	})
end

-- One loop for every flying bill and every pad's charge timeout.
function UnlockController:_Step()
	local now = os.clock()
	for i = #self._flights, 1, -1 do
		local flight = self._flights[i]
		local bill = flight.Bill
		local t = (now - flight.Start) / UnlockConfig.BillFlyTime
		if t >= 1 or not flight.To.Parent then
			bill.Parent = nil
			table.insert(self._freeBills, bill)
			table.remove(self._flights, i)
			continue
		end
		-- Eased so it leaves slowly and is sucked in fast; the end follows the pad's live top.
		local eased = t ^ UnlockConfig.BillEasePower
		local target = flight.To.Position + Vector3.yAxis * flight.To.Size.Y / 2
		local a = flight.From:Lerp(flight.Via, eased)
		local b = flight.Via:Lerp(target, eased)
		local spin = flight.Spin * t
		bill.CFrame = CFrame.new(a:Lerp(b, eased)) * CFrame.Angles(spin.X, spin.Y, spin.Z)
		bill.Size = EconomyConfig.BillSize * (1 - (1 - UnlockConfig.BillEndScale) * eased)
	end
	for _, view in self._views do
		if view.Charging and now - view.LastPaidAt > UnlockConfig.ChargeTimeout then
			self:_StopCharging(view)
		end
	end
end

-- A copy of the bought pad pops, wiggles and bursts where it was, then shrinks away.
function UnlockController:_OnBought(content: any)
	if typeof(content) ~= "table" or typeof(content.CFrame) ~= "CFrame" or typeof(content.Size) ~= "Vector3" then
		return
	end
	local plot = content.Plot
	if typeof(plot) == "Instance" and typeof(content.Template) == "string" then
		local arrived = self._recentModels[plot]
		if arrived and arrived.Model.Name == content.Template and arrived.Model.Parent == plot
			and os.clock() - arrived.At < UnlockConfig.ModelPopWindow
		then
			self._recentModels[plot] = nil
			popIn(arrived.Model, UnlockConfig.ModelPopTime)
		else
			self._recentBuys[plot] = { Template = content.Template, At = os.clock() }
		end
	end
	local isMine = typeof(plot) == "Instance" and plot == getOwnPlot()
	if isMine then
		MusicController:PlaySFX(UnlockConfig.BuySound, content.CFrame.Position)
	end

	local node: Instance? = ReplicatedStorage:FindFirstChild("Assets")
	for _, name in string.split(UnlockConfig.PadTemplate, ".") do
		node = node and node:FindFirstChild(name)
	end
	local base = node and node:FindFirstChild("Base")
	if not node or not node:IsA("Model") or not base or not base:IsA("BasePart") then
		return
	end
	local copy = node:Clone()
	local trove = Trove.new()
	trove:Add(copy)
	local copyBase = copy:FindFirstChild("Base") :: BasePart
	copy:ScaleTo(copy:GetScale() * content.Size.X / copyBase.Size.X)
	copy:PivotTo(content.CFrame * copyBase.CFrame:ToObjectSpace(copy:GetPivot()))
	for _, gui in copyBase:GetChildren() do
		if gui:IsA("SurfaceGui") and gui.Name == "PriceGui" then
			gui.Enabled = false
		end
	end
	local fill = copy:FindFirstChild("Fill", true)
	if fill and fill:IsA("GuiObject") then
		fill.AnchorPoint = Vector2.new(0, 1)
		fill.Position = UDim2.fromScale(0, 1)
		fill.Size = UDim2.fromScale(1, 1)
		play(trove, fill, TweenInfo.new(UnlockConfig.PopTime, Enum.EasingStyle.Quint, Enum.EasingDirection.In), { BackgroundTransparency = 1 })
	end
	copy.Parent = Workspace

	for _, pop in copy:GetDescendants() do
		if pop:IsA("UIScale") then
			pop.Scale = UnlockConfig.PopScale
			play(trove, pop, TweenInfo.new(UnlockConfig.PopTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		end
	end
	-- On its own attachment: particles die with their emitter, and the copy is gone before they land.
	local burst = copyBase:FindFirstChild("Burst")
	if burst and burst:IsA("ParticleEmitter") then
		local attachment = Instance.new("Attachment")
		attachment.WorldPosition = content.CFrame.Position
		local emitter = burst:Clone()
		emitter.Parent = attachment
		attachment.Parent = Workspace.Terrain
		emitter:Emit(UnlockConfig.BurstCount)
		Debris:AddItem(attachment, emitter.Lifetime.Max)
	end

	local start = os.clock()
	local pivot = copy:GetPivot()
	local scale = trove:Add(Instance.new("NumberValue"))
	scale.Value = copy:GetScale()
	trove:Connect(scale.Changed, function(value: number)
		copy:ScaleTo(math.max(value, 0.01))
	end)
	trove:Connect(RunService.Heartbeat, function()
		local elapsed = os.clock() - start
		local fade = math.max(0, 1 - elapsed / UnlockConfig.WiggleTime)
		local twist = math.rad(UnlockConfig.WiggleAngle) * fade * math.sin(elapsed * UnlockConfig.WiggleSpeed)
		copy:PivotTo(pivot * CFrame.Angles(0, twist, 0))
	end)
	trove:Add(task.delay(UnlockConfig.VanishDelay, function()
		local vanish = play(trove, scale, TweenInfo.new(UnlockConfig.VanishTime, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Value = 0.01 })
		trove:Connect(vanish.Completed, function()
			trove:Destroy()
		end)
	end))
end

return UnlockController
