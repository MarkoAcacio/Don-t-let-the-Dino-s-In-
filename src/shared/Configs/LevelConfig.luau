--!strict

local LevelConfig = {
	-- [level] = what the coop gives, what the tables take, and what one table item pays. Items are CarryConfig.Items keys.
	Levels = table.freeze({
		[1] = table.freeze({ SourceItem = "Chicken", Product = "Cooked", ProductValue = 5 }),
	}),
}

return table.freeze(LevelConfig)
