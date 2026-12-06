--!strict

local Managers = script.Parent.Parent.Parent
local DataManager = require(Managers.DataManager)

return function(_context: any, player: Player): string
	if not DataManager:IsLoaded(player) then
		return `Failed: {player.Name}'s data isn't loaded.`
	end
	DataManager:Wipe(player)
	return `Wiped {player.Name}'s data.`
end
