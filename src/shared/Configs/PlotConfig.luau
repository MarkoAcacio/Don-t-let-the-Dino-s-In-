--!strict

local PlotConfig = {
	PlotsFolderName = "Plots",
	-- Plots the map must have (Workspace.Plots/1..MaxPlots); match the server's max players to this.
	MaxPlots = 6,
	OwnerSpawnName = "OwnerSpawn",
	OwnerLabelName = "OwnerName",

	OwnerAttribute = "OwnerUserId",
	PlayerPlotAttribute = "PlotId",

	VacantText = "Empty",
	OwnerTextFormat = "%s's Camp",
	SpawnHeightOffset = 3,
}

return table.freeze(PlotConfig)
