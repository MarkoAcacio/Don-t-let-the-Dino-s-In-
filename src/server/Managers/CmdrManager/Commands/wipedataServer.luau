--!strict

local Managers = script.Parent.Parent.Parent
local CashManager = require(Managers.CashManager)
local DataManager = require(Managers.DataManager)
local PlotManager = require(Managers.PlotManager)
local ZoneManager = require(Managers.ZoneManager)

return function(_context: any, player: Player): string
	if not DataManager:IsLoaded(player) then
		return `Failed: {player.Name}'s data isn't loaded.`
	end
	DataManager:Wipe(player)
	CashManager:ClearPile(player)
	local plot = PlotManager:GetPlot(player)
	if plot then
		ZoneManager:ClearCounts(plot)
	end
	-- A new character resets the server's carry budget and the client's stack.
	task.spawn(player.LoadCharacterAsync, player)
	return `Wiped {player.Name}'s data and camp.`
end
