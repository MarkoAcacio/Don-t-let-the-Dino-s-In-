--!strict

-- Pure pad rules shared by the server's checks and the client's stack, so both agree on what a pad does.
local Workspace = game:GetService("Workspace")

local Configs = script.Parent.Configs
local LevelConfig = require(Configs.LevelConfig)
local MachineConfig = require(Configs.MachineConfig)
local PlotConfig = require(Configs.PlotConfig)
local ZoneConfig = require(Configs.ZoneConfig)

local Pads = {}

-- The numbered plot Model a pad sits in, or nil (e.g. a template in ServerStorage).
function Pads.GetPlot(pad: Instance): Model?
	local plots = Workspace:FindFirstChild(PlotConfig.PlotsFolderName)
	local node: Instance? = pad
	while node and node.Parent ~= plots do
		node = node.Parent
	end
	return if node and node:IsA("Model") then node else nil
end

function Pads.GetType(pad: Instance): string?
	return pad:GetAttribute(ZoneConfig.TypeAttribute) :: string?
end

function Pads.GetCount(pad: Instance): number
	return (pad:GetAttribute(ZoneConfig.CountAttribute) :: number?) or 0
end

-- A table pad is the table itself (it holds the stock); food reaches it from the cash strip, never by standing there.
function Pads.IsStandable(pad: Instance): boolean
	return Pads.GetType(pad) ~= "Table"
end

function Pads.Contains(pad: BasePart, position: Vector3, slack: number): boolean
	local margin = ((pad:GetAttribute(ZoneConfig.MarginAttribute) :: number?) or ZoneConfig.DefaultMargin) + slack
	local offset = pad.CFrame:PointToObjectSpace(position)
	return math.abs(offset.X) <= pad.Size.X / 2 + margin
		and math.abs(offset.Z) <= pad.Size.Z / 2 + margin
		and offset.Y >= ZoneConfig.MinHeight
		and offset.Y <= ZoneConfig.MaxHeight
end

-- The cash strip feeds the camp's tables (user's call); food goes to the one with the least stock.
function Pads.GetEmptiestTable(pads: { BasePart }): BasePart?
	local best: BasePart? = nil
	for _, pad in pads do
		if Pads.GetType(pad) == "Table" and (not best or Pads.GetCount(pad) < Pads.GetCount(best)) then
			best = pad
		end
	end
	return best
end

-- Where a pad's items sit: the "Top" of the table model the pad belongs to (and that model), else the pad itself.
function Pads.GetSurface(pad: BasePart): (BasePart, Model?)
	local parent = pad.Parent
	local top = parent and parent:FindFirstChild("Top")
	if parent and parent:IsA("Model") and top and top:IsA("BasePart") then
		return top, parent
	end
	return pad, nil
end

local function getMachine(pad: Instance)
	return MachineConfig.Machines[pad:GetAttribute(ZoneConfig.MachineAttribute) :: any]
end

-- The item this pad takes off a stack, or nil.
function Pads.GetInputItem(pad: Instance, level: number): string?
	local padType = Pads.GetType(pad)
	if padType == "MachineInput" then
		local machine = getMachine(pad)
		return machine and machine.Input
	elseif padType == "Table" then
		local levelData = LevelConfig.Levels[level]
		return levelData and levelData.Product
	end
	return nil
end

-- The item this pad gives to a stack, or nil.
function Pads.GetOutputItem(pad: Instance, level: number): string?
	local padType = Pads.GetType(pad)
	if padType == "Source" then
		local levelData = LevelConfig.Levels[level]
		return levelData and levelData.SourceItem
	elseif padType == "MachineOutput" then
		local machine = getMachine(pad)
		return machine and machine.Output
	end
	return nil
end

return Pads
