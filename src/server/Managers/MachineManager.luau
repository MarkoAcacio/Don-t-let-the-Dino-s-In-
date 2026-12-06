--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Pads = require(Shared.Pads)
local MachineConfig = require(Shared.Configs.MachineConfig)
local ZoneConfig = require(Shared.Configs.ZoneConfig)

local ZoneManager

-- Cooks items from each machine input pad to the output pad with the same MachineId in that plot.
local MachineManager = {
	_timers = setmetatable({}, { __mode = "k" }) :: { [BasePart]: number },
}

function MachineManager:OnInit()
	ZoneManager = require(script.Parent.ZoneManager)
end

function MachineManager:OnStart()
	ZoneManager.Ticked:Connect(function(dt: number)
		self:_Tick(dt)
	end)
end

function MachineManager:_FindOutput(input: BasePart): BasePart?
	local plot = ZoneManager:GetPlotOf(input)
	if not plot then
		return nil
	end
	local machineId = input:GetAttribute(ZoneConfig.MachineAttribute)
	for _, pad in ZoneManager:GetPads(plot) do
		if Pads.GetType(pad) == "MachineOutput" and pad:GetAttribute(ZoneConfig.MachineAttribute) == machineId then
			return pad
		end
	end
	return nil
end

function MachineManager:_Tick(dt: number)
	for _, input in ZoneManager:GetPadsOfType("MachineInput") do
		local machine = MachineConfig.Machines[input:GetAttribute(ZoneConfig.MachineAttribute) :: any]
		if not machine or Pads.GetCount(input) <= 0 then
			self._timers[input] = nil
			continue
		end
		local timer = (self._timers[input] or 0) + dt
		local output = self:_FindOutput(input)
		-- A loop, so a long tick (server hitch) still cooks every item that was due.
		while output and timer >= machine.CookTime and ZoneManager:TakeCount(input, 1) > 0 do
			timer -= machine.CookTime
			ZoneManager:AddCount(output, 1)
		end
		self._timers[input] = if Pads.GetCount(input) > 0 then timer else nil
	end
end

return MachineManager
