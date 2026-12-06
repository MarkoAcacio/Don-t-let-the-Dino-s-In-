--!strict

local LevelConfig = {
	-- [level] = what the coop gives, what the tables take, and what one table item pays (items are CarryConfig.Items
	-- keys); the dino species behind the fence (a child of ReplicatedStorage.Assets.Dinosaurs), how many queue, and how
	-- fast the camp's hunger rises.
	Levels = table.freeze({
		[1] = table.freeze({
			SourceItem = "Chicken",
			Product = "Cooked",
			ProductValue = 5,
			Dino = "Raptor",
			-- [TUNE]
			CrowdSize = 56,
			-- [TUNE] Hunger points per second (out of ThreatConfig.MaxHunger). 1.2 = an unfed camp fills in ~83 s.
			HungerPerSecond = 1.2,
		}),
	}),
}

return table.freeze(LevelConfig)
