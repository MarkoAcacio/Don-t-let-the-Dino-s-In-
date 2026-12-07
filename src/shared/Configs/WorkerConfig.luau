--!strict

-- Hired carriers (GDD §5.6): each walks its camp's `PathName` waypoints (a Model of parts named 1..n, CanQuery off,
-- from beside the From machine's output to the cash strip) and back, carrying cooked food to the tables. The server
-- runs every worker's phase on the shared tick and writes it on the plot; WorkerController draws them from it.
local WorkerConfig = {
	-- [TUNE]
	Max = 3,
	Capacity = 8,
	Speed = 12,
	LoadTime = 0.5,
	UnloadTime = 0.5,
	-- Seconds a worker waits at the output for a full load before leaving with less; keeps workers out of lockstep so
	-- they don't all unload at once and leave the last table the scraps.
	FullLoadWait = 3,
	From = "Grill",
	PathName = "WorkerPath",
	-- Plot attributes per worker i: `Worker{i}Phase` (Load / Out / Unload / Back), `Worker{i}Since` (server time the
	-- phase began) and `Worker{i}Carry` (items carried).
	AttributePrefix = "Worker",

	-- Client walker (placeholder body until worker art): studs between workers side by side, size, colours, the walk
	-- bob, and the carried stack in front (studs ahead of the body, item spacing as in CarryConfig.StackSpacing).
	Spacing = 1.8,
	BodySize = Vector3.new(1.6, 2.2, 1),
	HeadSize = 1.3,
	ShirtColor = Color3.fromRGB(225, 150, 60),
	SkinColor = Color3.fromRGB(240, 200, 160),
	BobHeight = 0.25,
	BobSpeed = 12,
	CarryAhead = 1.4,
	-- Shows at most this many carried items (the real count can be higher).
	CarryShown = 8,
}

return table.freeze(WorkerConfig)
