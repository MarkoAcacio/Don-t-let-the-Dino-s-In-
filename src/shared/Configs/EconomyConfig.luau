--!strict

local EconomyConfig = {
	-- Cap on GetCashMultiplier. Worst case today: no terms exist yet, so it is always 1.
	MaxCashMultiplier = 10,

	-- Cash waiting on a plot's cash pile, set by the server on the CashPile pad.
	PileAttribute = "Cash",

	-- Cash pile visuals, log scale: bills = ceil(PileBillsPerDecade * log10(cash + 1)), so $40 shows 17, $400 27,
	-- $4K 37, $100K 50, capped at PileMaxBills ($1M).
	PileBillsPerDecade = 10,
	PileMaxBills = 60,
	PileBillsPerStack = 5,
	-- Pile bills are this many times BillSize (the back tower's), so the pile reads from the camera.
	PileBillScale = 2,
	-- Tower on your back is log scale (GDD §5.2): bills = ceil(TowerBillsPerDecade * log10(cash + 1)), so $5 shows 4,
	-- $40 shows 7, $1K shows 13, $1M shows 25. Capped to keep it below a neighbour's view (see GAME_CONTEXT Camera).
	TowerBillsPerDecade = 4,
	TowerMaxBills = 30,
	BillSize = Vector3.new(1.2, 0.15, 0.6),
	BillColor = Color3.fromRGB(95, 175, 85),
	-- Tower base in the character's HumanoidRootPart space (+Z = behind).
	TowerOffset = Vector3.new(0, -0.8, 0.85),
}

return table.freeze(EconomyConfig)
