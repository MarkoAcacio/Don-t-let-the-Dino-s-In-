--!strict

local CustomerConfig = {
	-- [TUNE] Seconds for a feeding table to eat one item.
	EatInterval = 2,

	-- Dino crowd (client visuals only; the server keeps no dinos). One dino per LevelConfig CrowdSize slot, spread
	-- along the camp's CrowdArea, ClearOfFence studs back from the fence, jittered.
	ClearOfFence = 1.5,
	CrowdJitter = 1.5,
	-- Motion per fence state: hop height (studs) and speed (rad/s); Breaking adds a lunge toward the fence.
	CalmBob = 0.12,
	CalmSpeed = 1.6,
	RestlessHop = 0.5,
	RestlessSpeed = 7,
	BreakingHop = 0.9,
	BreakingSpeed = 11,
	BreakingLunge = 1,
	-- Break: seconds to rush to the tables (and back at the end); eating bob while there.
	RushTime = 1.5,
	EatBob = 0.35,
	EatSpeed = 9,
}

return table.freeze(CustomerConfig)
