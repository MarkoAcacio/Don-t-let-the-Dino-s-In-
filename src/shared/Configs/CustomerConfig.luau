--!strict

local CustomerConfig = {
	-- [TUNE] Seconds for a feeding table to eat one item. 0.45 = a full stack of 8 gone in ~3.6 s (user's call: eating
	-- feels instant, like pickup and delivery).
	EatInterval = 0.45,
	-- [TUNE] A table holds at most this many times the owner's stack capacity; past it players can't deposit (red
	-- flash) and workers wait at the grill output, so stock never piles up and the tables can run dry.
	TableStockFactor = 2,

	-- Dino horde (client visuals only; the server keeps no dinos). LevelConfig CrowdSize dinos fill rows across the
	-- camp's CrowdArea, front row first, each row a step further back from the fence.
	-- Size mix: each dino is scaled between these.
	MinScale = 0.8,
	MaxScale = 1.2,
	-- Spacing as a multiple of the largest dino's width (side by side) and length (row to row; below 1 overlaps).
	SideSpacing = 1.35,
	RowSpacing = 0.8,
	SideJitter = 0.2,
	RowJitter = 1.5,
	YawJitter = 10,
	-- Studs between the front row's nose and the fence/table at full press, and how far the dinos press forward.
	ClearOfFence = 0.3,
	Press = 2,
	-- Jostle at Jostle = 1: sideways sway (studs) and yaw wobble (degrees).
	WobbleSide = 0.35,
	WobbleYaw = 5,
	-- Per fence state: Press = average 0..1 of the press distance, Surge = how far it swings around that, Lunge = extra
	-- press when the fence's jolt wave (ThreatConfig) passes the dino, Speed = motion rate, Hop = hop height (studs),
	-- Jostle = sway/wobble amount.
	Motion = table.freeze({
		Calm = table.freeze({ Press = 0.15, Surge = 0.1, Lunge = 0, Speed = 1.2, Hop = 0.08, Jostle = 0.5 }),
		Restless = table.freeze({ Press = 0.35, Surge = 0.15, Lunge = 0.45, Speed = 2.5, Hop = 0.3, Jostle = 1 }),
		Breaking = table.freeze({ Press = 0.45, Surge = 0.1, Lunge = 0.55, Speed = 4.5, Hop = 0.6, Jostle = 1.5 }),
		Broken = table.freeze({ Press = 1, Surge = 0, Lunge = 0, Speed = 4, Hop = 0.3, Jostle = 1 }),
	}),
	-- Back rows lunge this fraction of the front row's lunge (they push behind it).
	BackRowLunge = 0.5,
	-- Break: dinos in front of a table bob while eating.
	EatBob = 0.5,

	-- Queue: each item a table eats feeds the nearest idle front-row dino within EaterReach studs (along the fence) of
	-- that table. It eats for EatTime (bobbing at EatBobRate rad/s), fades out over FadeTime and leaves; the dino
	-- behind walks up into its spot (WalkSpeed studs/s, hopping WalkHop studs at WalkHopRate rad/s), the next one
	-- QueueDelay s later, and a newcomer fades in EnterBack studs behind the back row. RetryDelay: wait for a spot
	-- behind that is still being refilled.
	EaterReach = 12,
	EatTime = 0.5,
	EatBobRate = 14,
	FadeTime = 0.5,
	WalkSpeed = 9,
	WalkHop = 0.3,
	WalkHopRate = 16,
	QueueDelay = 0.12,
	RetryDelay = 0.2,
	EnterBack = 6,
}

return table.freeze(CustomerConfig)
