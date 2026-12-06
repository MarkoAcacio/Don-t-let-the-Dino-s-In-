--!strict

local EconomyConfig = {
	-- Cap on GetCashMultiplier. Worst case today: no terms exist yet, so it is always 1.
	MaxCashMultiplier = 10,

	-- Cash waiting on a plot's cash pile, set by the server on the CashPile pad.
	PileAttribute = "Cash",

	-- Visuals: one bill per BillValue cash, capped.
	BillValue = 10,
	PileMaxBills = 40,
	PileBillsPerStack = 5,
	-- Keeps the tower below a neighbour's view (see GAME_CONTEXT Camera).
	TowerMaxBills = 30,
	BillSize = Vector3.new(1.2, 0.15, 0.6),
	BillColor = Color3.fromRGB(95, 175, 85),
	-- Tower base in the character's HumanoidRootPart space (+Z = behind).
	TowerOffset = Vector3.new(0, -0.8, 0.85),
}

return table.freeze(EconomyConfig)
