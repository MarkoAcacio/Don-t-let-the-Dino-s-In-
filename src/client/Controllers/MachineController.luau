--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage.Packages
local Signal = require(Packages.Signal)
local Spr = require(Packages.Spr)
local Trove = require(Packages.Trove)

local Shared = ReplicatedStorage.Shared
local Pads = require(Shared.Pads)
local MachineConfig = require(Shared.Configs.MachineConfig)
local ZoneConfig = require(Shared.Configs.ZoneConfig)

local CarryController = require(script.Parent.CarryController)
local DataController = require(script.Parent.DataController)

type State = {
	Shown: { BasePart },
	-- Items still flying here from a stack; the display holds them back until each lands.
	Incoming: number,
	Pop: () -> (),
	Render: () -> (),
}

-- Shows the items on every counted pad (grill input, output table, feeding tables), pops a table with Spr when food
-- lands on it, and bursts sparkles when an item finishes cooking.
local MachineController = {
	-- Juice hook (sounds/VFX in M9). (outputPad): a machine finished an item (any streamed-in plot).
	CookFinished = Signal.new() :: Signal.Signal<BasePart>,

	_troves = {} :: { [Instance]: Trove.Trove },
	_states = {} :: { [Instance]: State },
}

function MachineController:OnInit() end

function MachineController:OnStart()
	CollectionService:GetInstanceAddedSignal(ZoneConfig.Tag):Connect(function(pad)
		self:_Watch(pad)
	end)
	CollectionService:GetInstanceRemovedSignal(ZoneConfig.Tag):Connect(function(pad)
		local trove = self._troves[pad]
		if trove then
			trove:Destroy()
		end
		self._troves[pad] = nil
		self._states[pad] = nil
	end)
	for _, pad in CollectionService:GetTagged(ZoneConfig.Tag) do
		self:_Watch(pad)
	end
end

function MachineController:GetShownCount(pad: BasePart): number
	local state = self._states[pad]
	return if state then #state.Shown else 0
end

function MachineController:ExpectIncoming(pad: BasePart, amount: number)
	local state = self._states[pad]
	if state then
		state.Incoming += amount
	end
end

-- One delivered item reached the pad: show it and pop the table.
function MachineController:Land(pad: BasePart)
	local state = self._states[pad]
	if not state then
		return
	end
	state.Incoming = math.max(0, state.Incoming - 1)
	state.Render()
	state.Pop()
end

-- Where the display puts its `slot`-th item: a grid on the surface's top face, filling layer by layer.
function MachineController:GetSlotCFrame(pad: BasePart, visual: BasePart, slot: number): CFrame
	local surface = Pads.GetSurface(pad)
	local height = (visual:GetAttribute("StackHeight") :: number?) or 1
	local cell = math.max(visual.Size.X, visual.Size.Z) * 0.9
	local columns = math.max(1, math.floor(surface.Size.X / cell))
	local rows = math.max(1, math.floor(surface.Size.Z / cell))
	local index = math.clamp(slot, 1, MachineConfig.DisplayMax) - 1
	local layer = index // (columns * rows)
	local column = index % columns
	local row = (index // columns) % rows
	local offset = Vector3.new(
		(column - (columns - 1) / 2) * cell,
		surface.Size.Y / 2 + height * (layer + 0.5),
		(row - (rows - 1) / 2) * cell
	)
	return surface.CFrame * CFrame.new(offset) * visual.CFrame.Rotation
end

function MachineController:_Watch(pad: Instance)
	local padType = Pads.GetType(pad)
	if self._troves[pad] or not pad:IsA("BasePart") then
		return
	end
	if padType ~= "MachineInput" and padType ~= "MachineOutput" and padType ~= "Table" then
		return
	end
	local trove = Trove.new()
	self._troves[pad] = trove

	local surface, tableModel = Pads.GetSurface(pad)
	local shown: { BasePart } = {}
	local lastCount = Pads.GetCount(pad)

	-- Spr can't drive Model:ScaleTo, so it springs this multiplier on the table's own scale (the map's are 0.6).
	local scale: NumberValue? = nil
	if tableModel then
		local baseScale = tableModel:GetScale()
		local value = trove:Add(Instance.new("NumberValue"))
		value.Value = 1
		trove:Connect(value.Changed, function(multiplier: number)
			tableModel:ScaleTo(baseScale * multiplier)
		end)
		trove:Add(function()
			Spr.stop(value)
			if tableModel.Parent then
				tableModel:ScaleTo(baseScale)
			end
		end)
		scale = value
	end

	-- Springs up, holds while more items keep landing, then springs back. Retargeting keeps the spring's velocity,
	-- so back-to-back pops stay smooth instead of snapping.
	local settle: thread? = nil
	trove:Add(function()
		if settle then
			task.cancel(settle)
		end
	end)
	local function pop()
		local value = scale
		if not value then
			return
		end
		if settle then
			task.cancel(settle)
		end
		Spr.target(value, MachineConfig.PopUpDamping, MachineConfig.PopUpFrequency, { Value = MachineConfig.PopScale })
		settle = task.delay(MachineConfig.PopHold, function()
			settle = nil
			Spr.target(value, MachineConfig.PopDamping, MachineConfig.PopFrequency, { Value = 1 })
		end)
	end

	local burst: ParticleEmitter? = nil
	if padType == "MachineOutput" then
		local attachment = trove:Add(Instance.new("Attachment"))
		attachment.Position = Vector3.yAxis * surface.Size.Y
		local emitter = Instance.new("ParticleEmitter")
		emitter.Enabled = false
		emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 220, 120))
		emitter.LightEmission = 0.6
		emitter.Size = NumberSequence.new(0.5, 0)
		emitter.Lifetime = NumberRange.new(0.4, 0.7)
		emitter.Speed = NumberRange.new(6, 10)
		emitter.SpreadAngle = Vector2.new(40, 40)
		emitter.Parent = attachment
		attachment.Parent = surface
		burst = emitter
	end

	local state: State

	local function render()
		local level = DataController:Get("Level") or 1
		-- shortcut: neighbours' pads use your own level's items; fine while everyone is on level 1, revisit in M5.
		local item = if padType == "MachineOutput" then Pads.GetOutputItem(pad, level) else Pads.GetInputItem(pad, level)
		local count = Pads.GetCount(pad)
		local target = math.clamp(count - state.Incoming, 0, MachineConfig.DisplayMax)
		local cooked = padType == "MachineOutput" and count > lastCount
		lastCount = count

		while #shown > target do
			trove:Remove(table.remove(shown) :: BasePart)
		end
		while item and #shown < target do
			local visual = CarryController:CreateItemVisual(item)
			if not visual then
				break
			end
			visual.Anchored = true
			-- Sized for the table's current pop scale, so it matches once the table springs back.
			visual.Size *= if scale then scale.Value else 1
			visual.CFrame = self:GetSlotCFrame(pad, visual, #shown + 1)
			visual.Parent = tableModel or surface
			trove:Add(visual)
			table.insert(shown, visual)
		end

		-- Deliveries pop as each item lands (CarryController); only cooking pops from the count.
		if cooked then
			self.CookFinished:Fire(pad)
			pop()
			if burst then
				burst:Emit(MachineConfig.CookBurst)
			end
		end
	end

	state = { Shown = shown, Incoming = 0, Pop = pop, Render = render }
	self._states[pad] = state
	trove:Connect(pad:GetAttributeChangedSignal(ZoneConfig.CountAttribute), render)
	render()
end

return MachineController
