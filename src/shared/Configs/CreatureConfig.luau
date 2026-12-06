--!strict

local CreatureConfig = {
	-- Pen chickens: Models tagged this, inside their pen Model (the pen's bounding box is where they wander).
	PenChickenTag = "PenChicken",

	-- Creatures animate and move only within this many studs of your character (other camps stay frozen).
	AnimateRadius = 90,
	-- Seconds between radius checks.
	CheckInterval = 0.5,

	-- [TUNE] Wander: studs/s, chance a trip is a run, idle seconds between trips.
	WalkSpeed = 3,
	RunSpeed = 7,
	RunChance = 0.15,
	IdleMin = 1.5,
	IdleMax = 4.5,
	-- How fast a chicken turns toward where it walks (higher = snappier).
	TurnSpeed = 8,
	-- Studs kept clear of the fence posts' centres.
	PenMargin = 1.5,
	-- Degrees added if the model's beak isn't along its mesh's LookVector.
	FacingYawOffset = 0,
	AnimationFade = 0.2,
}

return table.freeze(CreatureConfig)
