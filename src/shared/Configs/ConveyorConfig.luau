--!strict

-- The bought conveyor (a `ModelName` Model cloned into the plot by UnlockManager) moves items from the From machine's
-- output to the To machine's input. The server moves counts; the client draws each item riding the belt.
local ConveyorConfig = {
	ModelName = "Conveyor",
	From = "Stump",
	To = "Grill",
	-- [TUNE] Seconds between items leaving, and seconds an item rides the belt.
	Interval = 0.15,
	TravelTime = 2,
	-- The belt holds back while more than this many items would be waiting at the To input when the next one lands
	-- (counting what the machine cooks meanwhile), so nothing piles up there.
	MaxQueued = 4,
	-- While the To machine is blocked (its output full because the tables are), the belt keeps going until this many
	-- wait at its input, so the backup stacks up there visibly (user's call), then the stump backs up too.
	BackedUpQueue = 12,
	-- Bumped by the server on the plot's Conveyor model for every item sent.
	SentAttribute = "Sent",
}

return table.freeze(ConveyorConfig)
