--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Pads = require(Shared.Pads)
local Upgrades = require(Shared.Upgrades)
local MachineConfig = require(Shared.Configs.MachineConfig)
local PlotConfig = require(Shared.Configs.PlotConfig)
local ZoneConfig = require(Shared.Configs.ZoneConfig)

local DataManager
local PlotManager
local ZoneManager

-- Cooks items from each machine input pad to the output pad with the same MachineId in that plot. Manual machines
-- (the stump) only work while the owner stands at them, unless the Butcher is bought, who also feeds them chickens.
local MachineManager = {
	_timers = setmetatable({}, { __mode = "k" }) :: { [BasePart]: number },
	_feedTimers = setmetatable({}, { __mode = "k" }) :: { [BasePart]: number },
}

function MachineManager:OnInit()
	DataManager = require(script.Parent.DataManager)
	PlotManager = require(script.Parent.PlotManager)
	ZoneManager = require(script.Parent.ZoneManager)
end

function MachineManager:OnStart()
	if not MachineConfig.Machines[MachineConfig.ButcherMachine] then
		warn(`MachineManager: ButcherMachine "{MachineConfig.ButcherMachine}" is not in MachineConfig.Machines`)
	end
	for id, machine in MachineConfig.Machines do
		if typeof(machine.OutputCap) ~= "number" or machine.OutputCap < 0 then
			warn(`MachineManager: machine "{id}" needs an OutputCap of 0 (no cap) or more`)
		end
	end
	-- Deferred until ZoneManager's OnStart has indexed the pads.
	task.defer(self._ValidatePlots, self)
	ZoneManager.Ticked:Connect(function(dt: number)
		self:_Tick(dt)
	end)
end

-- The loop needs every machine in every camp (the grill only takes the stump's raw meat).
function MachineManager:_ValidatePlots()
	local plots = Workspace:FindFirstChild(PlotConfig.PlotsFolderName)
	for _, plot in if plots then plots:GetChildren() else {} do
		if not plot:IsA("Model") or not tonumber(plot.Name) then
			continue
		end
		for machineId in MachineConfig.Machines do
			for _, padType in { "MachineInput", "MachineOutput" } do
				if not self:FindPad(plot, padType, machineId) then
					warn(`MachineManager: plot {plot.Name} has no {padType} pad for machine "{machineId}"`)
				end
			end
		end
	end
end

-- The machine's output is at its OutputCap (0 = no cap), so it stops cooking.
function MachineManager:IsBlocked(input: BasePart, output: BasePart?): boolean
	local machine = MachineConfig.Machines[input:GetAttribute(ZoneConfig.MachineAttribute) :: any]
	local out = output or self:FindOutput(input)
	local cap = machine and machine.OutputCap
	return out ~= nil and typeof(cap) == "number" and cap > 0 and Pads.GetCount(out) >= cap
end

-- The machine's output pad in the same plot.
function MachineManager:FindOutput(input: BasePart): BasePart?
	return self:FindPad(ZoneManager:GetPlotOf(input), "MachineOutput", input:GetAttribute(ZoneConfig.MachineAttribute))
end

function MachineManager:FindPad(plot: Model?, padType: string, machineId: any): BasePart?
	if not plot then
		return nil
	end
	for _, pad in ZoneManager:GetPads(plot) do
		if Pads.GetType(pad) == padType and pad:GetAttribute(ZoneConfig.MachineAttribute) == machineId then
			return pad
		end
	end
	return nil
end

function MachineManager:_Tick(dt: number)
	for _, input in ZoneManager:GetPadsOfType("MachineInput") do
		local machineId = input:GetAttribute(ZoneConfig.MachineAttribute) :: string
		local machine = MachineConfig.Machines[machineId]
		local plot = ZoneManager:GetPlotOf(input)
		local owner = plot and PlotManager:GetOwner(plot)
		local output = self:FindOutput(input)
		if not machine or not output or not owner or not DataManager:IsLoaded(owner) then
			self._timers[input] = nil
			continue
		end
		local levelState = DataManager:Get(owner, "LevelState")
		local level = DataManager:Get(owner, "Level") or 1
		local butcher = machineId == MachineConfig.ButcherMachine and Upgrades.Count(levelState, level, "Butcher") > 0
		if butcher then
			self:_Feed(input, output, dt)
		end
		if Pads.GetCount(input) <= 0 then
			self._timers[input] = nil
			continue
		end
		if machine.Manual and not butcher then
			local at = ZoneManager:GetCurrentPad(owner)
			if at ~= input and at ~= output then
				continue
			end
		end

		if self:IsBlocked(input, output) then
			continue
		end
		local cookTime = Upgrades.GetCookTime(levelState, level, machineId)
		local timer = (self._timers[input] or 0) + dt
		-- A loop, so a long tick (server hitch) still cooks every item that was due.
		while timer >= cookTime and not self:IsBlocked(input, output) and ZoneManager:TakeCount(input, 1) > 0 do
			timer -= cookTime
			ZoneManager:AddCount(output, 1)
		end
		self._timers[input] = if Pads.GetCount(input) > 0 then timer else nil
	end
end

-- The butcher brings chickens from the coop (free, like the coop pad) while the stump isn't backed up.
function MachineManager:_Feed(input: BasePart, output: BasePart, dt: number)
	local timer = (self._feedTimers[input] or 0) + dt
	while timer >= MachineConfig.ButcherInterval
		and Pads.GetCount(input) + Pads.GetCount(output) < MachineConfig.ButcherBuffer
	do
		timer -= MachineConfig.ButcherInterval
		ZoneManager:AddCount(input, 1)
	end
	self._feedTimers[input] = math.min(timer, MachineConfig.ButcherInterval)
end

return MachineManager
