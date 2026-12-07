--!strict

-- Hired carriers (GDD §5.6): each walks its camp's `PathName` waypoints (a Model of parts named 1..n, CanQuery off,
-- from beside the From machine's output to the cash strip) and back, carrying cooked food to the tables. The server
-- runs every worker's phase on the shared tick and writes it on the plot.
-- shortcut: nothing draws the workers yet (worker visuals are a separate task); the plot attributes are its input.
local WorkerConfig = {
	-- [TUNE]
	Max = 3,
	Capacity = 8,
	Speed = 12,
	LoadTime = 0.5,
	UnloadTime = 0.5,
	From = "Grill",
	PathName = "WorkerPath",
	-- Plot attributes per worker i: `Worker{i}Phase` (Load / Out / Unload / Back), `Worker{i}Since` (server time the
	-- phase began) and `Worker{i}Carry` (items carried).
	AttributePrefix = "Worker",
}

return table.freeze(WorkerConfig)
