--!strict

local Managers = script.Parent.Parent.Parent
local CashManager = require(Managers.CashManager)
local DataManager = require(Managers.DataManager)

return function(_context: any, player: Player, amount: number): string
	if not DataManager:IsLoaded(player) then
		return `Failed: {player.Name}'s data isn't loaded.`
	end
	CashManager:AddToPile(player, amount)
	return `Put {amount} on {player.Name}'s cash pile.`
end
