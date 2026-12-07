--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Packages = ReplicatedStorage.Packages
local BridgeNet2 = require(Packages.BridgeNet2)
local Signal = require(Packages.Signal)
local Trove = require(Packages.Trove)

local Shared = ReplicatedStorage.Shared
local Bridges = require(Shared.Bridges)
local Pads = require(Shared.Pads)
local Upgrades = require(Shared.Upgrades)
local MachineConfig = require(Shared.Configs.MachineConfig)
local PlotConfig = require(Shared.Configs.PlotConfig)
local UnlockConfig = require(Shared.Configs.UnlockConfig)

local DataManager
local PlotManager
local ZoneManager

type Spot = { Model: Model, Parent: Instance, Base: BasePart }
type Opening = { Instance: Instance, Parent: Instance, Id: string }

-- Unlock pads: shows the next pads of the owner's level, drains the wallet into the one they stand on (partial
-- payments persist in LevelState.PadProgress), records buys in LevelState.Unlocks, clones bought templates into the
-- plot and applies walk speed. Capacity and machine speed are read from Unlocks where they're used (Upgrades).
local UnlockManager = {
	-- (player, entry): an upgrade was paid in full.
	Bought = Signal.new() :: Signal.Signal<Player, UnlockConfig.Entry>,

	_spots = {} :: { [Model]: { [string]: Spot } },
	_clones = {} :: { [Model]: { [string]: Model } },
	_openings = {} :: { [Model]: { Opening } },
	_templates = nil :: Instance?,
	_troves = {} :: { [Player]: Trove.Trove },
	_boughtBridge = nil :: any,
}

local function getLevel(player: Player): number
	return DataManager:Get(player, "Level") or 1
end

function UnlockManager:OnInit()
	DataManager = require(script.Parent.DataManager)
	PlotManager = require(script.Parent.PlotManager)
	ZoneManager = require(script.Parent.ZoneManager)
end

function UnlockManager:OnStart()
	self._templates = ServerStorage:FindFirstChild(UnlockConfig.TemplatesFolder)
	self._boughtBridge = BridgeNet2.ReferenceBridge(Bridges.UnlockBought)
	self:_Validate()
	self:_CollectSpots()

	local function refreshPlayer(player: Player)
		local plot = PlotManager:GetPlot(player)
		if plot then
			self:_Refresh(plot)
		end
		self:_ApplyWalkSpeed(player)
	end
	PlotManager.PlotClaimed:Connect(function(_player: Player, plot: Model)
		self:_Refresh(plot)
	end)
	PlotManager.PlotReleased:Connect(function(_player: Player, plot: Model)
		self:_Refresh(plot)
	end)
	DataManager.PlayerLoaded:Connect(refreshPlayer)
	-- Covers buys, wipes and (M5) level changes in one place.
	DataManager.DataChanged:Connect(function(player: Player, key: string)
		if key == "LevelState" or key == "Level" then
			refreshPlayer(player)
		end
	end)

	Players.PlayerAdded:Connect(function(player)
		self:_OnPlayerAdded(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		local trove = self._troves[player]
		if trove then
			trove:Destroy()
		end
		self._troves[player] = nil
	end)
	-- Claimed or loaded before this OnStart.
	for _, player in Players:GetPlayers() do
		self:_OnPlayerAdded(player)
		refreshPlayer(player)
	end

	ZoneManager.Ticked:Connect(function(dt: number)
		self:_Drain(dt)
	end)
end

function UnlockManager:_OnPlayerAdded(player: Player)
	if self._troves[player] then
		return
	end
	local trove = Trove.new()
	self._troves[player] = trove
	trove:Connect(player.CharacterAdded, function()
		self:_ApplyWalkSpeed(player)
	end)
end

function UnlockManager:_ApplyWalkSpeed(player: Player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid and DataManager:IsLoaded(player) then
		humanoid.WalkSpeed = Upgrades.GetWalkSpeed(DataManager:Get(player, "LevelState"), getLevel(player))
	end
end

function UnlockManager:_FindEntry(level: number, id: any): UnlockConfig.Entry?
	for _, entry in UnlockConfig.Levels[level] or {} do
		if entry.Id == id then
			return entry
		end
	end
	return nil
end

function UnlockManager:_Drain(dt: number)
	for _, player in Players:GetPlayers() do
		local pad = ZoneManager:GetCurrentPad(player)
		if not pad or Pads.GetType(pad) ~= "Unlock" or not DataManager:IsLoaded(player) then
			continue
		end
		local plot = ZoneManager:GetPlotOf(pad)
		if not plot or not PlotManager:IsOwner(player, plot) then
			continue
		end
		-- The id is only ever set by _Refresh on a shown spot, so it is the owner's current, unbought entry.
		local entry = self:_FindEntry(getLevel(player), pad:GetAttribute(UnlockConfig.IdAttribute))
		if entry then
			self:_Pay(player, entry, dt)
		end
	end
end

-- Spend -> give -> refund. Nothing here yields, so no other request can interleave between the steps.
function UnlockManager:_Pay(player: Player, entry: UnlockConfig.Entry, dt: number)
	local levelState = DataManager:Get(player, "LevelState")
	if levelState.Unlocks[entry.Id] then
		return
	end
	local paid = levelState.PadProgress[entry.Id] or 0
	local rate = math.max(1, math.ceil(entry.Price * dt / UnlockConfig.DrainTime))
	local step = math.floor(math.min(DataManager:Get(player, "Cash"), entry.Price - paid, rate))
	if step <= 0 or not DataManager:Increment(player, "Cash", -step) then
		return
	end

	local unlocks = table.clone(levelState.Unlocks)
	local progress = table.clone(levelState.PadProgress)
	local done = paid + step >= entry.Price
	if done then
		unlocks[entry.Id] = true
		progress[entry.Id] = nil
	else
		progress[entry.Id] = paid + step
	end
	local newState = table.clone(levelState)
	newState.Unlocks = unlocks
	newState.PadProgress = progress
	if not DataManager:Set(player, "LevelState", newState) then
		DataManager:Increment(player, "Cash", step)
		return
	end
	if done then
		self:_Announce(player, entry)
		self.Bought:Fire(player, entry)
	end
end

-- Every client plays the buy effect where the (now hidden) pad was.
function UnlockManager:_Announce(player: Player, entry: UnlockConfig.Entry)
	local plot = PlotManager:GetPlot(player)
	local spot = plot and self._spots[plot] and self._spots[plot][entry.Spot]
	if plot and spot then
		self._boughtBridge:Fire(BridgeNet2.AllPlayers(), {
			Plot = plot,
			CFrame = spot.Base.CFrame,
			Size = spot.Base.Size,
			Template = entry.Template,
		})
	end
end

-- Shows the owner's next pads and the templates they bought; hides everything for an empty or unloaded plot.
function UnlockManager:_Refresh(plot: Model)
	local spots = self._spots[plot]
	if not spots then
		return
	end
	local owner = PlotManager:GetOwner(plot)
	local loaded = owner ~= nil and DataManager:IsLoaded(owner)
	local levelState = if owner and loaded then DataManager:Get(owner, "LevelState") else nil
	local unlocks = if levelState then levelState.Unlocks else {}
	local progress = if levelState then levelState.PadProgress else {}
	local entries = if owner and loaded then UnlockConfig.Levels[getLevel(owner)] or {} else {}

	local clones = self._clones[plot] or {}
	self._clones[plot] = clones
	for id, clone in clones do
		if not unlocks[id] then
			clone:Destroy()
			clones[id] = nil
		end
	end
	for _, entry in entries do
		local template = entry.Template and self._templates and self._templates:FindFirstChild(entry.Template)
		if unlocks[entry.Id] and template and template:IsA("Model") and not clones[entry.Id] then
			local clone = template:Clone()
			-- Templates are stored plot-local: their pivot is their offset from the plot pivot.
			clone:PivotTo(plot:GetPivot() * template:GetPivot())
			clone.Parent = plot
			clones[entry.Id] = clone
		end
	end

	-- The first unbought entries in order; one that waits for a busy spot stops the reveal, keeping the order fixed.
	local shown: { [string]: UnlockConfig.Entry } = {}
	local count = 0
	for _, entry in entries do
		if count >= UnlockConfig.VisibleCount then
			break
		end
		if not unlocks[entry.Id] then
			if shown[entry.Spot] then
				break
			end
			shown[entry.Spot] = entry
			count += 1
		end
	end

	for _, opening in self._openings[plot] or {} do
		opening.Instance.Parent = if unlocks[opening.Id] then nil else opening.Parent
	end

	for name, spot in spots do
		local entry = shown[name]
		spot.Base:SetAttribute(UnlockConfig.IdAttribute, entry and entry.Id)
		spot.Base:SetAttribute(UnlockConfig.PriceAttribute, entry and entry.Price)
		spot.Base:SetAttribute(UnlockConfig.PaidAttribute, entry and (progress[entry.Id] or 0))
		spot.Model.Parent = if entry then spot.Parent else nil
	end
end

-- Takes every spot any level uses out of each plot; _Refresh puts back the ones to show.
function UnlockManager:_CollectSpots()
	local plots = Workspace:FindFirstChild(PlotConfig.PlotsFolderName)
	if not plots then
		return
	end
	local names: { [string]: true } = {}
	local ids: { [string]: true } = {}
	for _, entries in UnlockConfig.Levels do
		for _, entry in entries do
			names[entry.Spot] = true
			ids[entry.Id] = true
		end
	end
	for _, plot in plots:GetChildren() do
		if not plot:IsA("Model") or not tonumber(plot.Name) then
			continue
		end
		local spots: { [string]: Spot } = {}
		for name in names do
			local model = plot:FindFirstChild(name, true)
			local base = model and model:FindFirstChild(UnlockConfig.SpotBaseName)
			if not model or not model:IsA("Model") or not base or not base:IsA("BasePart") then
				warn(`UnlockManager: plot {plot.Name} has no spot Model "{name}" with a {UnlockConfig.SpotBaseName} part`)
				continue
			end
			if Pads.GetType(base) ~= "Unlock" then
				warn(`UnlockManager: plot {plot.Name} spot "{name}" Base is not a PadType "Unlock" pad`)
			end
			spots[name] = { Model = model, Parent = model.Parent :: Instance, Base = base }
			model.Parent = nil
		end
		self._spots[plot] = spots

		local openings: { Opening } = {}
		for _, instance in plot:GetDescendants() do
			local id = instance:GetAttribute(UnlockConfig.OpensAttribute)
			if typeof(id) ~= "string" then
				continue
			end
			if not ids[id] then
				warn(`UnlockManager: {instance:GetFullName()} {UnlockConfig.OpensAttribute} "{id}" is no UnlockConfig entry`)
			end
			table.insert(openings, { Instance = instance, Parent = instance.Parent :: Instance, Id = id })
		end
		self._openings[plot] = openings
	end
end

function UnlockManager:_Validate()
	if not self._templates then
		warn(`UnlockManager: ServerStorage.{UnlockConfig.TemplatesFolder} is missing`)
	end
	for level, entries in UnlockConfig.Levels do
		local ids: { [string]: true } = {}
		for index, entry in entries do
			local name = `level {level} entry {index} "{tostring(entry.Id)}"`
			if typeof(entry.Id) ~= "string" or ids[entry.Id] then
				warn(`UnlockManager: {name} needs a unique string Id`)
			else
				ids[entry.Id] = true
			end
			if typeof(entry.Spot) ~= "string" then
				warn(`UnlockManager: {name} has no Spot`)
			end
			if not table.find(UnlockConfig.Types, entry.Type) then
				warn(`UnlockManager: {name} has unknown Type "{tostring(entry.Type)}"`)
			end
			if typeof(entry.Price) ~= "number" or entry.Price < 1 or entry.Price ~= math.floor(entry.Price) then
				warn(`UnlockManager: {name} needs a whole positive Price`)
			end
			if (entry.Type == "Capacity" or entry.Type == "WalkSpeed" or entry.Type == "MachineSpeed")
				and (typeof(entry.Effect) ~= "number" or entry.Effect <= 0)
			then
				warn(`UnlockManager: {name} needs a positive Effect`)
			end
			if entry.Type == "MachineSpeed" and not MachineConfig.Machines[entry.Machine :: any] then
				warn(`UnlockManager: {name} has no valid Machine`)
			end
			if entry.Template then
				local template = self._templates and self._templates:FindFirstChild(entry.Template)
				if not template or not template:IsA("Model") then
					warn(`UnlockManager: {name} template ServerStorage.{UnlockConfig.TemplatesFolder}.{entry.Template} is missing`)
				end
			end
		end
	end
end

return UnlockManager
