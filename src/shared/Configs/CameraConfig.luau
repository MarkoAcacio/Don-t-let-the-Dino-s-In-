--!strict

-- Zoom limits go with the plot gap (Workspace.Plots PlotSize = 79.2, PlotGap = 24). On 16:9, visible half-width
-- ≈ zoom × tan(FOV/2) × 1.78: DefaultZoom 25 ≈ 21 studs, MaxZoom 45 ≈ 37 studs (own camp; the neighbour's edge is
-- 63.6 studs from your plot centre). Retune both if the gap or FOV changes.
local CameraConfig = {
	FieldOfView = 50,
	-- Degrees below the horizon.
	Pitch = 45,
	-- Degrees the camera is turned around the player off the camp's front-to-back line, for a diagonal view.
	-- 0 = straight from the front; a negative value mirrors it to the other side.
	YawOffset = -30,
	-- Distance from the character, in studs.
	DefaultZoom = 35,
	MinZoom = 15,
	MaxZoom = 45,
	-- Studs per mouse-wheel notch.
	ZoomStep = 8,
	-- Higher = snappier. Exponential smoothing rate per second.
	FollowSpeed = 12,
	ZoomSpeed = 10,
	-- Aim this far above the HumanoidRootPart.
	FocusHeight = 1.5,
}

return table.freeze(CameraConfig)
