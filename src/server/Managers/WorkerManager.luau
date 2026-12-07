--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Pads = require(Shared.Pads)
local Upgrades = require(Shared.Upgrades)
local MachineConfig = require(Shared.Configs.MachineConfig)
local PlotConfig = require(Shared.Configs.PlotConfig)
local WorkerConfig = require(Shared.Configs.WorkerConfig)

local DataManager
local MachineManager
local PlotManager
local ZoneManager

type Phase = "Load" | "Out" | "Unload" | "Back"
type Worker = { Phase: Phase, Since: number, Carry: number }

-- Hired workers: load cooked food at the grill output, walk the camp's path to the cash strip, feed the
-- least-stocked table and walk back. Counts and timing only, written on the plot (nothing draws them yet).
local WorkerManager = {
	_workers = {} :: { [Model]: { Worker } },
	_lengths = {} :: { [Model]: number },
}

local function getPathLength(plot: Model): number?
	local path = plot:FindFirstChild(WorkerConfig.PathName, true)
	if not path then
		return nil
	end
	local length, previous = 0, nil :: Vector3?
	for index = 1, #path:GetChildren() do
		local point = path:FindFirstChild(tostring(index))
		if not point or not point:IsA("BasePart") then
			return nil
		end
		if previous then
			length += (point.Position - previous).Magnitude
		end
		previous = point.Position
	end
	return if length > 0 then length else nil
end

function WorkerManager:OnInit()
	DataManager = require(script.Parent.DataManager)
	MachineManager = require(script.Parent.MachineManager)
	PlotManager = require(script.Parent.PlotManager)
	ZoneManager = require(script.Parent.ZoneManager)
end

function WorkerManager:OnStart()
	if not MachineConfig.Machines[WorkerConfig.From] then
		warn(`WorkerManager: WorkerConfig.From "{WorkerConfig.From}" is not in MachineConfig.Machines`)
	end
	if WorkerConfig.Speed <= 0 or WorkerConfig.Capacity < 1 then
		warn("WorkerManager: WorkerConfig.Speed and Capacity must be positive")
	end
	local plots = Workspace:FindFirstChild(PlotConfig.PlotsFolderName)
	for _, plot in if plots then plots:GetChildren() else {} do
		if plot:IsA("Model") and tonumber(plot.Name) then
			local length = getPathLength(plot)
			if not length then
				warn(`WorkerManager: plot {plot.Name} has no {WorkerConfig.PathName} with parts named 1..n`)
			end
			self._lengths[plot] = length
		end
	end

	PlotManager.PlotReleased:Connect(function(_player: Player, plot: Model)
		self:_SetCount(plot, 0, 0)
	end)
	ZoneManager.Ticked:Connect(function()
		self:_Tick()
	end)
end

function WorkerManager:_Write(plot: Model, index: number, worker: Worker?)
	local prefix = WorkerConfig.AttributePrefix .. index
	plot:SetAttribute(prefix .. "Phase", worker and worker.Phase)
	plot:SetAttribute(prefix .. "Since", worker and worker.Since)
	plot:SetAttribute(prefix .. "Carry", worker and worker.Carry)
end

function WorkerManager:_SetCount(plot: Model, count: number, now: number)
	local workers = self._workers[plot] or {}
	self._workers[plot] = workers
	while #workers < count do
		local worker: Worker = { Phase = "Load", Since = now, Carry = 0 }
		table.insert(workers, worker)
		self:_Write(plot, #workers, worker)
	end
	while #workers > count do
		self:_Write(plot, #workers, nil)
		table.remove(workers)
	end
end

function WorkerManager:_Tick()
	local now = Workspace:GetServerTimeNow()
	for _, player in Players:GetPlayers() do
		local plot = PlotManager:GetPlot(player)
		local length = plot and self._lengths[plot]
		if not plot or not length or not DataManager:IsLoaded(player) then
			continue
		end
		local level = DataManager:Get(player, "Level") or 1
		local levelState = DataManager:Get(player, "LevelState")
		local cap = Upgrades.GetTableCap(levelState, level)
		self:_SetCount(plot, math.min(Upgrades.Count(levelState, level, "Worker"), WorkerConfig.Max), now)
		for index, worker in self._workers[plot] do
			self:_Step(plot, index, worker, length / WorkerConfig.Speed, cap, now)
		end
	end
end

function WorkerManager:_Step(plot: Model, index: number, worker: Worker, walkTime: number, cap: number, now: number)
	local elapsed = now - worker.Since
	local function enter(phase: Phase, carry: number)
		worker.Phase = phase
		worker.Since = now
		worker.Carry = carry
		self:_Write(plot, index, worker)
	end
	-- The emptiest table and its room left, only for the phases that need them.
	local function findRoom(): (BasePart?, number)
		local target = Pads.GetEmptiestTable(ZoneManager:GetPads(plot))
		return target, if target then math.max(0, cap - Pads.GetCount(target)) else 0
	end
	-- Waits at the grill output while every table is full.
	if worker.Phase == "Load" and elapsed >= WorkerConfig.LoadTime and select(2, findRoom()) > 0 then
		local output = MachineManager:FindPad(plot, "MachineOutput", WorkerConfig.From)
		local ready = output ~= nil
			and (Pads.GetCount(output) >= WorkerConfig.Capacity or elapsed >= WorkerConfig.FullLoadWait)
		local taken = if output and ready then ZoneManager:TakeCount(output, WorkerConfig.Capacity) else 0
		if taken > 0 then
			enter("Out", taken)
		end
	elseif worker.Phase == "Out" and elapsed >= walkTime then
		enter("Unload", worker.Carry)
	elseif worker.Phase == "Unload" and elapsed >= WorkerConfig.UnloadTime then
		local target, room = findRoom()
		if not target or room <= 0 then
			return
		end
		local given = math.min(room, worker.Carry)
		ZoneManager:AddCount(target, given)
		if given == worker.Carry then
			enter("Back", 0)
		else
			worker.Carry -= given
			self:_Write(plot, index, worker)
		end
	elseif worker.Phase == "Back" and elapsed >= walkTime then
		enter("Load", 0)
	end
end

return WorkerManager
