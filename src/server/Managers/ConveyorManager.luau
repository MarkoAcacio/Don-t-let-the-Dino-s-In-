--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Pads = require(Shared.Pads)
local Upgrades = require(Shared.Upgrades)
local ConveyorConfig = require(Shared.Configs.ConveyorConfig)
local MachineConfig = require(Shared.Configs.MachineConfig)

local DataManager
local MachineManager
local PlotManager
local ZoneManager

type Belt = { Timer: number, Arrivals: { number } }

-- Runs each owned camp's bought conveyor: takes from the From machine's output, delivers to the To machine's input
-- TravelTime later, holding back while MaxQueued items wait at the input. Items in transit when the owner leaves are lost.
local ConveyorManager = {
	_belts = {} :: { [Model]: Belt },
}

function ConveyorManager:OnInit()
	DataManager = require(script.Parent.DataManager)
	MachineManager = require(script.Parent.MachineManager)
	PlotManager = require(script.Parent.PlotManager)
	ZoneManager = require(script.Parent.ZoneManager)
end

function ConveyorManager:OnStart()
	for _, id in { ConveyorConfig.From, ConveyorConfig.To } do
		if not MachineConfig.Machines[id] then
			warn(`ConveyorManager: machine "{id}" is not in MachineConfig.Machines`)
		end
	end
	if ConveyorConfig.Interval <= 0 or ConveyorConfig.TravelTime < 0 then
		warn("ConveyorManager: ConveyorConfig.Interval must be positive and TravelTime not negative")
	end
	if ConveyorConfig.MaxQueued < 1 or ConveyorConfig.BackedUpQueue < ConveyorConfig.MaxQueued then
		warn("ConveyorManager: ConveyorConfig.MaxQueued must be at least 1 and BackedUpQueue at least MaxQueued")
	end
	PlotManager.PlotReleased:Connect(function(_player: Player, plot: Model)
		self._belts[plot] = nil
	end)
	ZoneManager.Ticked:Connect(function(dt: number)
		self:_Tick(dt)
	end)
end

function ConveyorManager:_Tick(dt: number)
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local plot = PlotManager:GetPlot(player)
		if not plot or not DataManager:IsLoaded(player) then
			continue
		end
		local level = DataManager:Get(player, "Level") or 1
		local model = plot:FindFirstChild(ConveyorConfig.ModelName)
		local from = MachineManager:FindPad(plot, "MachineOutput", ConveyorConfig.From)
		local to = MachineManager:FindPad(plot, "MachineInput", ConveyorConfig.To)
		if Upgrades.Count(DataManager:Get(player, "LevelState"), level, "Conveyor") == 0 or not model or not from or not to then
			self._belts[plot] = nil
			continue
		end

		local cookTime = Upgrades.GetCookTime(DataManager:Get(player, "LevelState"), level, ConveyorConfig.To)
		local belt = self._belts[plot] or { Timer = 0, Arrivals = {} }
		self._belts[plot] = belt
		belt.Timer += dt
		while belt.Timer >= ConveyorConfig.Interval do
			-- What will be waiting when this item lands: the input now, plus the belt, minus what cooks meanwhile.
			-- A blocked machine cooks nothing, and then the backup may stack higher.
			local blocked = MachineManager:IsBlocked(to)
			local queued = Pads.GetCount(to) + #belt.Arrivals - (if blocked then 0 else ConveyorConfig.TravelTime / cookTime)
			local limit = if blocked then ConveyorConfig.BackedUpQueue else ConveyorConfig.MaxQueued
			if queued >= limit or ZoneManager:TakeCount(from, 1) == 0 then
				belt.Timer = ConveyorConfig.Interval
				break
			end
			belt.Timer -= ConveyorConfig.Interval
			table.insert(belt.Arrivals, now + ConveyorConfig.TravelTime)
			model:SetAttribute(ConveyorConfig.SentAttribute, ((model:GetAttribute(ConveyorConfig.SentAttribute) :: number?) or 0) + 1)
		end
		while belt.Arrivals[1] and belt.Arrivals[1] <= now do
			table.remove(belt.Arrivals, 1)
			ZoneManager:AddCount(to, 1)
		end
	end
end

return ConveyorManager
