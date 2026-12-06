--!strict

local HudConfig = {
	-- Cash label: size (px) and gap from the bottom-left corner.
	CashSize = Vector2.new(220, 48),
	Margin = 12,
	-- [TUNE] On touch screens the label sits this many px higher, above Roblox's movement thumbstick. Screens whose short
	-- side is at most SmallScreen px get the small-stick lift (the PlayerModule uses the same split).
	SmallScreen = 500,
	TouchLiftSmall = 100,
	TouchLiftLarge = 195,
}

return table.freeze(HudConfig)
