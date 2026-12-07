--!strict

local MachineConfig = {
	-- Keyed by the pads' `MachineId`. Input/Output are CarryConfig.Items keys. A Manual machine only works while its
	-- owner stands at its input or output pad (chopping by hand), until the Butcher upgrade is bought.
	Machines = table.freeze({
		-- [TUNE] CookTime: seconds per item.
		-- OutputCap: the machine stops while this many items wait at its output, so a backup (full tables) shows as
		-- raw items stacking at its input (user's call) instead of a hidden pile of cooked food.
		Stump = table.freeze({ Input = "Chicken", Output = "RawMeat", CookTime = 0.15, Manual = true, OutputCap = 0 }),
		Grill = table.freeze({ Input = "RawMeat", Output = "Cooked", CookTime = 0.4, Manual = false, OutputCap = 16 }),
	}),
	-- The machine the Butcher upgrade runs. The butcher also fetches a chicken from the coop every ButcherInterval
	-- seconds while fewer than ButcherBuffer items wait at the stump (input + output).
	ButcherMachine = "Stump",
	-- [TUNE]
	ButcherInterval = 0.15,
	ButcherBuffer = 8,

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
