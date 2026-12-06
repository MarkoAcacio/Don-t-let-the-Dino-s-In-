--!strict

local CarryConfig = {
	-- [TUNE] Items on your back at once (one item type at a time).
	Capacity = 8,
	-- [TUNE] Seconds per item picked up on a source pad.
	PickupInterval = 0.12,
	-- Items the server allows above what it counted on a source pad, for client/server timing jitter.
	SourceSlack = 1,
	-- Seconds the client waits after a pickup reply before asking again (lets the Count attribute catch up).
	PickupRetryDelay = 0.25,
	-- Seconds before the client gives up on an unanswered pickup request.
	PickupTimeout = 3,
	-- Seconds the server waits before re-checking a deposit that arrived before it saw the player on the pad.
	DepositRecheckDelay = 0.5,
	-- Seconds between server requests from one player (rate limit).
	RequestInterval = 0.05,

	-- Item visuals: `Asset` is a path under ReplicatedStorage.Assets (a Folder means a random child each time);
	-- `Size` is the visual's longest side in studs.
	Items = table.freeze({
		Chicken = table.freeze({ Asset = "BaseColored", Size = 1.6 }),
		RawMeat = table.freeze({ Asset = "Models.RawChicken", Size = 1.3 }),
		-- One grill skewer (stick + 3 meat cubes unioned into one part), so raw and cooked differ at a glance.
		Cooked = table.freeze({ Asset = "Models.CookedSkewer", Size = 1.8 }),
	}),

	-- Bottom of the stack in the character's HumanoidRootPart space (-Z = in front); Y 0 = the HRP's own height.
	StackOffset = Vector3.new(0, 0, -1.9),
	-- Arms-out hold played while carrying (user's call: carried in front). Publish the pose
	-- ServerStorage.Animations.CarryHold and put its "rbxassetid://..." here; empty = no hold pose.
	HoldAnimationId = "",
	HoldFadeTime = 0.15,
	-- Fraction of an item's height between stacked items.
	StackSpacing = 0.85,
	-- Seconds for an item to fly between a pad and the stack (both ways), and the stagger between items.
	FlyTime = 0.45,
	FlyStagger = 0.08,
	-- Stagger for items flying off the output table onto the stack (slower, so the stack visibly builds up).
	PickupStagger = 0.15,
	-- Switching items drops the old stack: up to DropMax items fall with physics, the rest vanish.
	DropMax = 5,
	-- Seconds a dropped item lies on the ground, then the seconds it takes to shrink away.
	DropLifetime = 4,
	DropFadeTime = 0.3,
	-- Fraction of gravity a dropped item still feels (an upward force cancels the rest), so it drifts down.
	DropGravityScale = 0.15,
	-- Toss: studs/s forward and up, random sideways spread, and random spin (rad/s).
	DropForwardSpeed = 4,
	DropUpSpeed = 3,
	DropSpread = 2,
	-- Dropped items start in front of you at the HRP's height, scattered this many studs so they don't overlap.
	DropScatter = 0.8,
	DropSpin = 4,
	-- Collision groups registered in the place: dropped items don't collide with characters.
	DropCollisionGroup = "DroppedItems",
	CharacterCollisionGroup = "Characters",
	-- Wrong item on a pad (GDD §5.1): the pad flashes this colour for this long, and nothing moves.
	WrongFlashColor = Color3.fromRGB(255, 60, 60),
	WrongFlashTime = 0.4,
	-- "MAX" shown this many studs above the top of a full stack.
	MaxLabelHeight = 1.2,
	-- Spr spring for an item popping onto the stack.
	PopDamping = 0.5,
	PopFrequency = 4,
}

return table.freeze(CarryConfig)
