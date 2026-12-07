--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UnlockConfig = require(ReplicatedStorage.Shared.Configs.UnlockConfig)

local Managers = script.Parent.Parent.Parent
local DataManager = require(Managers.DataManager)

return function(_context: any, player: Player, upgrade: string): string
	if not DataManager:IsLoaded(player) then
		return `Failed: {player.Name}'s data isn't loaded.`
	end
	local levelState = table.clone(DataManager:Get(player, "LevelState"))
	local unlocks = table.clone(levelState.Unlocks)
	local progress = table.clone(levelState.PadProgress)
	local given = {}
	for _, entry in UnlockConfig.Levels[DataManager:Get(player, "Level") or 1] or {} do
		if upgrade == "all" or entry.Id == upgrade then
			unlocks[entry.Id] = true
			progress[entry.Id] = nil
			table.insert(given, entry.Id)
		end
	end
	if #given == 0 then
		return `Failed: no upgrade "{upgrade}" on {player.Name}'s level.`
	end
	levelState.Unlocks = unlocks
	levelState.PadProgress = progress
	if not DataManager:Set(player, "LevelState", levelState) then
		return `Failed to unlock for {player.Name}.`
	end
	return `Unlocked {table.concat(given, ", ")} for {player.Name}.`
end
