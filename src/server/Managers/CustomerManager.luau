--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage.Packages
local Signal = require(Packages.Signal)

local Shared = ReplicatedStorage.Shared
local Pads = require(Shared.Pads)
local CustomerConfig = require(Shared.Configs.CustomerConfig)
local LevelConfig = require(Shared.Configs.LevelConfig)

local CashManager
local DataManager
local PlotManager
local ZoneManager

-- Feeding tables eat their stock at a fixed rate and pay the plot owner's cash pile. Dinos come in M3.
local CustomerManager = {
	-- (plot, owner): one item was eaten and paid; ThreatManager calms the camp with it.
	Served = Signal.new() :: Signal.Signal<Model, Player>,

	_timers = setmetatable({}, { __mode = "k" }) :: { [BasePart]: number },
}

function CustomerManager:OnInit()
	CashManager = require(script.Parent.CashManager)
	DataManager = require(script.Parent.DataManager)
	PlotManager = require(script.Parent.PlotManager)
	ZoneManager = require(script.Parent.ZoneManager)
end

function CustomerManager:OnStart()
	if CustomerConfig.EatInterval <= 0 then
		warn("CustomerManager: CustomerConfig.EatInterval must be positive")
	end
	if CustomerConfig.TableStockFactor <= 0 then
		warn("CustomerManager: CustomerConfig.TableStockFactor must be positive")
	end
	ZoneManager.Ticked:Connect(function(dt: number)
		self:_Tick(dt)
	end)
end

function CustomerManager:_Tick(dt: number)
	for _, pad in ZoneManager:GetPadsOfType("Table") do
		local plot = ZoneManager:GetPlotOf(pad)
		local owner = plot and PlotManager:GetOwner(plot)
		-- No owner or no data yet: hold the stock, nobody could be paid.
		if Pads.GetCount(pad) <= 0 or not owner or not DataManager:IsLoaded(owner) then
			self._timers[pad] = nil
			continue
		end
		local timer = (self._timers[pad] or 0) + dt
		local level = LevelConfig.Levels[DataManager:Get(owner, "Level")] or LevelConfig.Levels[1]
		-- A loop, so a long tick (server hitch) still eats and pays everything that was due.
		while timer >= CustomerConfig.EatInterval and ZoneManager:TakeCount(pad, 1) > 0 do
			timer -= CustomerConfig.EatInterval
			CashManager:AddToPile(owner, level.ProductValue * CashManager:GetCashMultiplier(owner))
			self.Served:Fire(plot :: Model, owner)
		end
		self._timers[pad] = if Pads.GetCount(pad) > 0 then timer else nil
	end
end

return CustomerManager
