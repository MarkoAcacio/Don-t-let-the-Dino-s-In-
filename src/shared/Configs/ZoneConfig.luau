--!strict

-- Pads are BaseParts tagged `Tag` with a `PadType` attribute, placed in Studio (or cloned in from
-- ServerStorage.PlotUnlocks). MachineInput/MachineOutput pads also carry `MachineId` (a MachineConfig key).
local ZoneConfig = {
	Tag = "Pad",
	TypeAttribute = "PadType",
	MachineAttribute = "MachineId",
	-- Optional per-pad override of DefaultMargin (e.g. the grill's output table, which you stand beside).
	MarginAttribute = "PadMargin",
	-- Items on a pad (machine input/output, table stock); set by the server only.
	CountAttribute = "Count",

	PadTypes = table.freeze({ "Source", "MachineInput", "MachineOutput", "Table", "CashPile", "Unlock" }),
	-- Every plot's starting camp needs one of each.
	RequiredPadTypes = table.freeze({ "Source", "MachineInput", "MachineOutput", "Table", "CashPile" }),

	-- Studs past a pad's edge that still count as standing on it.
	DefaultMargin = 0.5,
	-- Extra server margin on deposit/pickup checks: the server sees the character late (~7 studs in a Studio test).
	ServerSlack = 6,
	-- Character root height above the pad's centre that counts as on it.
	MinHeight = -4,
	MaxHeight = 8,

	-- Server pad checks per second (one loop for every pad system).
	TickRate = 10,
}

return table.freeze(ZoneConfig)
