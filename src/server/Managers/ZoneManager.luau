--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Packages = ReplicatedStorage.Packages
local Signal = require(Packages.Signal)

local Shared = ReplicatedStorage.Shared
local Pads = require(Shared.Pads)
local MachineConfig = require(Shared.Configs.MachineConfig)
local PlotConfig = require(Shared.Configs.PlotConfig)
local ZoneConfig = require(Shared.Configs.ZoneConfig)

local PlotManager

-- Indexes every tagged pad by plot, tracks which of their own pads each player stands on, and owns pad counts.
local ZoneManager = {
	-- (dt): the one server tick every pad system runs on.
	Ticked = Signal.new() :: Signal.Signal<number>,

	_padsByPlot = {} :: { [Model]: { BasePart } },
	_plotByPad = {} :: { [BasePart]: Model },
	_padsByType = {} :: { [string]: { BasePart } },
	_current = {} :: { [Player]: BasePart },
}

function ZoneManager:OnInit()
	PlotManager = require(script.Parent.PlotManager)
end

function ZoneManager:OnStart()
	CollectionService:GetInstanceAddedSignal(ZoneConfig.Tag):Connect(function(pad)
		self:_AddPad(pad)
	end)
	CollectionService:GetInstanceRemovedSignal(ZoneConfig.Tag):Connect(function(pad)
		self:_RemovePad(pad)
	end)
	for _, pad in CollectionService:GetTagged(ZoneConfig.Tag) do
		self:_AddPad(pad)
	end
	self:_Validate()

	PlotManager.PlotReleased:Connect(function(_player: Player, plot: Model)
		self:ClearCounts(plot)
	end)
	Players.PlayerRemoving:Connect(function(player)
		self._current[player] = nil
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 1 / ZoneConfig.TickRate then
			return
		end
		self:_UpdateCurrent()
		self.Ticked:Fire(elapsed)
		elapsed = 0
	end)
end

function ZoneManager:GetPads(plot: Model): { BasePart }
	return self._padsByPlot[plot] or {}
end

function ZoneManager:GetPlotOf(pad: BasePart): Model?
	return self._plotByPad[pad]
end

-- Every plot's pads of a type. The live index: read it, don't change it.
function ZoneManager:GetPadsOfType(padType: string): { BasePart }
	return self._padsByType[padType] or {}
end

-- The pad in their own plot the player stood on at the last tick.
function ZoneManager:GetCurrentPad(player: Player): BasePart?
	return self._current[player]
end

-- For request checks: the pad is in the player's own plot and their live character is on it (with server slack).
function ZoneManager:IsOnPad(player: Player, pad: BasePart): boolean
	local plot = self._plotByPad[pad]
	if not plot or not PlotManager:IsOwner(player, plot) then
		return false
	end
	local root = self:_GetRoot(player)
	if not root then
		return false
	end
	if Pads.GetType(pad) ~= "Table" then
		return Pads.Contains(pad, root.Position, ZoneConfig.ServerSlack)
	end
	-- Tables are fed from the camp's cash strip (user's call), so a table deposit needs the player on a CashPile pad.
	for _, spot in self:GetPads(plot) do
		if Pads.GetType(spot) == "CashPile" and Pads.Contains(spot, root.Position, ZoneConfig.ServerSlack) then
			return true
		end
	end
	return false
end

function ZoneManager:AddCount(pad: BasePart, amount: number)
	pad:SetAttribute(ZoneConfig.CountAttribute, Pads.GetCount(pad) + amount)
end

-- Empties every machine and table in the plot.
function ZoneManager:ClearCounts(plot: Model)
	for _, pad in self:GetPads(plot) do
		pad:SetAttribute(ZoneConfig.CountAttribute, nil)
	end
end

-- Removes up to `amount`; returns how many were taken.
function ZoneManager:TakeCount(pad: BasePart, amount: number): number
	local current = Pads.GetCount(pad)
	local taken = math.clamp(amount, 0, current)
	if taken > 0 then
		pad:SetAttribute(ZoneConfig.CountAttribute, current - taken)
	end
	return taken
end

function ZoneManager:_GetRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return humanoid.RootPart
end

function ZoneManager:_UpdateCurrent()
	for _, player in Players:GetPlayers() do
		local plot = PlotManager:GetPlot(player)
		local root = self:_GetRoot(player)
		local found: BasePart? = nil
		if plot and root then
			for _, pad in self:GetPads(plot) do
				if Pads.IsStandable(pad) and Pads.Contains(pad, root.Position, 0) then
					found = pad
					break
				end
			end
		end
		self._current[player] = found
	end
end

function ZoneManager:_AddPad(pad: Instance)
	if not pad:IsA("BasePart") or self._plotByPad[pad] then
		return
	end
	local plot = Pads.GetPlot(pad)
	if not plot then
		return
	end
	self._plotByPad[pad] = plot
	local pads = self._padsByPlot[plot] or {}
	self._padsByPlot[plot] = pads
	table.insert(pads, pad)
	local padType = Pads.GetType(pad)
	if padType then
		local ofType = self._padsByType[padType] or {}
		self._padsByType[padType] = ofType
		table.insert(ofType, pad)
	end
end

function ZoneManager:_RemovePad(pad: Instance)
	local plot = self._plotByPad[pad :: BasePart]
	if not plot then
		return
	end
	self._plotByPad[pad :: BasePart] = nil
	for _, list in { self._padsByPlot[plot], self._padsByType[Pads.GetType(pad) or ""] } do
		local index = list and table.find(list, pad :: BasePart)
		if index then
			table.remove(list, index)
		end
	end
end

function ZoneManager:_Validate()
	for _, pad in CollectionService:GetTagged(ZoneConfig.Tag) do
		local padType = Pads.GetType(pad)
		if not pad:IsA("BasePart") then
			warn(`ZoneManager: pad {pad:GetFullName()} is a {pad.ClassName}, must be a BasePart`)
		elseif not padType or not table.find(ZoneConfig.PadTypes, padType) then
			warn(`ZoneManager: pad {pad:GetFullName()} has unknown {ZoneConfig.TypeAttribute} "{tostring(padType)}"`)
		elseif (padType == "MachineInput" or padType == "MachineOutput")
			and not MachineConfig.Machines[pad:GetAttribute(ZoneConfig.MachineAttribute) :: any]
		then
			warn(`ZoneManager: pad {pad:GetFullName()} has no valid {ZoneConfig.MachineAttribute}`)
		end
	end

	local plots = Workspace:FindFirstChild(PlotConfig.PlotsFolderName)
	if not plots then
		return
	end
	for _, plot in plots:GetChildren() do
		if not plot:IsA("Model") then
			continue
		end
		for _, padType in ZoneConfig.RequiredPadTypes do
			local found = false
			for _, pad in self:GetPads(plot) do
				if Pads.GetType(pad) == padType then
					found = true
					break
				end
			end
			if not found then
				warn(`ZoneManager: plot {plot.Name} has no {padType} pad`)
			end
		end
	end
end

return ZoneManager
