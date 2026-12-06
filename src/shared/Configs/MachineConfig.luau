--!strict

local MachineConfig = {
	-- Keyed by the pads' `MachineId`. Input/Output are CarryConfig.Items keys.
	Machines = table.freeze({
		-- [TUNE] CookTime: seconds per item.
		Grill = table.freeze({ Input = "Chicken", Output = "Cooked", CookTime = 0.4 }),
	}),

	-- Items shown on a pad's display (grill input, output table, feeding tables); the real count can be higher.
	DisplayMax = 12,
	-- Table pop when food lands on it: Spr up to PopScale, held PopHold seconds after the last landing, then back.
	PopScale = 1.12,
	PopHold = 0.1,
	-- Rise: slow enough to read as a swell, damped so it doesn't wobble while items keep landing.
	PopUpFrequency = 3.5,
	PopUpDamping = 0.7,
	PopDamping = 0.35,
	PopFrequency = 3,
	-- Sparkles burst on the output table when an item finishes cooking.
	CookBurst = 10,
}

return table.freeze(MachineConfig)
