--!strict

-- Stats derived from a camp's bought unlocks (LevelState.Unlocks), shared so the server's checks and the client's
-- stack agree. Pure: pass the LevelState you read (DataManager:Get / DataController:Get).
local Configs = script.Parent.Configs
local CarryConfig = require(Configs.CarryConfig)
local CustomerConfig = require(Configs.CustomerConfig)
local MachineConfig = require(Configs.MachineConfig)
local UnlockConfig = require(Configs.UnlockConfig)

local Upgrades = {}

local function getUnlocks(levelState: any): { [string]: any }
	local unlocks = if typeof(levelState) == "table" then levelState.Unlocks else nil
	return if typeof(unlocks) == "table" then unlocks else {}
end

-- Bought entries of a type (for MachineSpeed, of that machine): how many, and their summed Effect.
function Upgrades.Count(levelState: any, level: number, upgradeType: string, machineId: string?): (number, number)
	local unlocks = getUnlocks(levelState)
	local count, total = 0, 0
	for _, entry in UnlockConfig.Levels[level] or {} do
		if entry.Type == upgradeType and unlocks[entry.Id] and (machineId == nil or entry.Machine == machineId) then
			count += 1
			total += entry.Effect or 0
		end
	end
	return count, total
end

function Upgrades.GetCapacity(levelState: any, level: number): number
	local _, extra = Upgrades.Count(levelState, level, "Capacity")
	return CarryConfig.Capacity + extra
end

-- Most items a feeding table may hold.
function Upgrades.GetTableCap(levelState: any, level: number): number
	return CustomerConfig.TableStockFactor * Upgrades.GetCapacity(levelState, level)
end

function Upgrades.GetWalkSpeed(levelState: any, level: number): number
	local _, extra = Upgrades.Count(levelState, level, "WalkSpeed")
	return UnlockConfig.BaseWalkSpeed + extra
end

function Upgrades.GetCookTime(levelState: any, level: number, machineId: string): number
	local _, speed = Upgrades.Count(levelState, level, "MachineSpeed", machineId)
	return MachineConfig.Machines[machineId].CookTime / (1 + speed)
end

return Upgrades
