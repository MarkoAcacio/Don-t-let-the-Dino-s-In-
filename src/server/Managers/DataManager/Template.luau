--!strict

-- Default data for a new player. ProfileStore's Reconcile fills any key missing from an existing save from here,
-- and DataManager only lets keys listed here be written, with the same value type.
-- Every change to this table must be recorded in .claude/DataStore.md.
local Template = {
	-- Current camp's wallet; set to 0 on NEXT.
	Cash = 0,
	-- Lifetime cash earned, never reset; the main leaderboard.
	TotalCashEarned = 0,
	Level = 1,
	-- Highest level finished; drives the camp map and jump-to-new-level.
	HighestLevelCleared = 0,
	-- Finished camps: { [tostring(level)]: true }.
	Trophies = table.freeze({}),
	-- Current camp only; reset on NEXT. Unlocks/PadProgress: { [UnlockConfig entry Id]: true / paid so far }.
	-- Workers is unused: the worker count is the bought Worker entries (shared/Upgrades).
	LevelState = table.freeze({
		Unlocks = table.freeze({}),
		PadProgress = table.freeze({}),
		Workers = 0,
	}),
	Rebirths = 0,
	-- Owned chicks: { [uid]: { Id: string, Rarity: string } }.
	Companions = table.freeze({}),
	-- Equipped chick uids, in slot order.
	EquippedCompanions = table.freeze({}),
	Eggs = 0,
	Index = table.freeze({
		Chicks = table.freeze({}),
		Dishes = table.freeze({}),
	}),
	Goals = table.freeze({ Step = 1 }),
	-- os.time() of the last leave, for offline earnings.
	LastOnline = 0,
	TutorialStep = 0,
	IsTutorialFinish = false,
	-- Timed boosts: { [boostId]: endsAt (os.time()) }.
	Boosts = table.freeze({}),
	StarterPackBought = false,
	-- Last ~100 receipt PurchaseIds, newest last. Wipe keeps it so a retried receipt can't pay out twice.
	PurchaseIdCache = table.freeze({}),
	Settings = table.freeze({ Music = true, Sfx = true }),
}

return table.freeze(Template)
