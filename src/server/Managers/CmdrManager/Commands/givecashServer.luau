--!strict

local Managers = script.Parent.Parent.Parent
local DataManager = require(Managers.DataManager)

return function(_context: any, player: Player, amount: number): string
	if not DataManager:IsLoaded(player) then
		return `Failed: {player.Name}'s data isn't loaded.`
	end
	if not DataManager:Increment(player, "Cash", amount) then
		return `Failed to give {player.Name} Cash.`
	end
	return `Gave {player.Name} {amount} Cash.`
end
