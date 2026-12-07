--!strict

-- Unlock pads (GDD §5.5). Each level has a fixed list; the first VisibleCount unbought entries show, one per spot, so
-- a spot hosts its entries one after another. Spots are Models in the plot (found by name) with a `Base` part tagged
-- `Pad` (PadType "Unlock"). Types:
--   Capacity     Effect = extra stack capacity
--   WalkSpeed    Effect = extra walk speed (studs/s)
--   MachineSpeed Effect = extra cooking speed for `Machine` (1 = twice as fast)
--   Worker       hires one carrier (WorkerConfig)
--   Butcher      the stump works on its own (MachineConfig.ButcherMachine)
--   Conveyor     clones `Template` and runs the belt (ConveyorConfig)
--   Table        clones `Template`, a feeding table whose Top is a Table pad
--   Next         the NEXT pad; does nothing until M5
-- `Template` (optional) is a Model in ServerStorage.PlotUnlocks, stored plot-local, cloned into the plot once bought.
-- `Label` is shown on the pad. Anything in a plot with an `OpensAttribute` naming an entry's Id (the fence logs in a
-- side table's gap) is taken out of the plot once that entry is bought.
export type Entry = {
	Id: string,
	Spot: string,
	Type: string,
	Price: number,
	Effect: number?,
	Machine: string?,
	Template: string?,
	Label: string,
}

local function entry(fields: Entry): Entry
	return table.freeze(fields)
end

local UnlockConfig = {
	Types = table.freeze({ "Capacity", "WalkSpeed", "MachineSpeed", "Worker", "Butcher", "Conveyor", "Table", "Next" }),
	OpensAttribute = "OpenedBy",
	VisibleCount = 2,
	-- [TUNE] Seconds a pad takes to drain its full price (when the wallet covers it).
	DrainTime = 1.5,
	BaseWalkSpeed = 16,
	TemplatesFolder = "PlotUnlocks",
	SpotBaseName = "Base",
	-- Set by the server on a shown spot's Base.
	IdAttribute = "UpgradeId",
	PriceAttribute = "Price",
	PaidAttribute = "Paid",

	-- Client effects (CatchAFarm pads + RunAPizzaShop cash flight). While you pay: bills leave your HumanoidRootPart
	-- and get sucked into the pad on a random arc, the corners float up green and a tick speeds up as it fills.
	-- On a buy (any camp): a copy of the pad pops, wiggles and bursts, then shrinks away; the bought model scales in.
	BillsPerPayment = 1,
	BillFlyTime = 0.45,
	-- > 1 leaves your hand slowly and speeds into the pad (the "suck in").
	BillEasePower = 1.6,
	BillArcRadius = table.freeze({ 2, 5 }),
	BillArcHeight = table.freeze({ 3, 6 }),
	BillSpin = 8,
	-- Seconds without a payment before the pad counts as no longer being paid.
	ChargeTimeout = 0.35,
	FloatHeight = 0.6,
	FloatTime = 0.3,
	ChargeColor = Color3.fromRGB(60, 255, 60),
	-- Each payment bumps the pad's labels to this scale and springs them back.
	PaymentPop = 1.08,
	PaymentPopDamping = 0.5,
	PaymentPopFrequency = 5,
	-- A bill shrinks to this fraction of its size as it lands.
	BillEndScale = 0.5,
	TickSpeed = table.freeze({ 1, 2 }),
	PopScale = 1.2,
	PopTime = 0.3,
	WiggleAngle = 3,
	WiggleSpeed = 40,
	WiggleTime = 0.35,
	BurstCount = 40,
	-- The popped copy shrinks away after this long.
	VanishDelay = 0.35,
	VanishTime = 0.3,
	ModelPopTime = 0.5,
	-- A bought model that arrives within this many seconds of its buy announcement (either order) scales in.
	ModelPopWindow = 3,
	PadTemplate = "Pads.Pad",
	TickSound = "PadTick",
	BuySound = "PadBought",

	-- [TUNE] Prices: geometric, 100 × 1.43 per pad, from tools/income_sim.py and a measured bot run (GAME_CONTEXT M4).
	Levels = table.freeze({
		[1] = table.freeze({
			entry({ Id = "Capacity1", Spot = "UpgradePad1", Type = "Capacity", Effect = 4, Price = 100, Label = "+4 STACK" }),
			entry({ Id = "Boots", Spot = "UpgradePad2", Type = "WalkSpeed", Effect = 6, Price = 140, Label = "BOOTS" }),
			entry({ Id = "Worker1", Spot = "UpgradePad3", Type = "Worker", Price = 200, Label = "WORKER" }),
			entry({ Id = "Butcher", Spot = "HireButcherPad", Type = "Butcher", Price = 290, Label = "BUTCHER" }),
			entry({ Id = "Conveyor", Spot = "ConveyorPad", Type = "Conveyor", Template = "Conveyor", Price = 420, Label = "CONVEYOR" }),
			entry({ Id = "FeedingTable1", Spot = "UpgradePad1", Type = "Table", Template = "FeedingTable1", Price = 600, Label = "TABLE" }),
			entry({ Id = "GrillSpeed", Spot = "UpgradePad4", Type = "MachineSpeed", Machine = "Grill", Effect = 2, Price = 860, Label = "FAST GRILL" }),
			entry({ Id = "Worker2", Spot = "UpgradePad3", Type = "Worker", Price = 1200, Label = "WORKER" }),
			entry({ Id = "FeedingTable3", Spot = "UpgradePad2", Type = "Table", Template = "FeedingTable3", Price = 1700, Label = "TABLE" }),
			entry({ Id = "Capacity2", Spot = "UpgradePad1", Type = "Capacity", Effect = 4, Price = 2500, Label = "+4 STACK" }),
			entry({ Id = "Worker3", Spot = "UpgradePad3", Type = "Worker", Price = 3600, Label = "WORKER" }),
			entry({ Id = "NextSection", Spot = "NextSectionPad", Type = "Next", Price = 5100, Label = "NEXT" }),
		}),
	}),
}

return table.freeze(UnlockConfig)
