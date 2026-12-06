--!strict

local ThreatConfig = {
	-- Hunger runs 0..MaxHunger per camp; the fence breaks when it reaches MaxHunger.
	MaxHunger = 100,
	-- Fence states by hunger: Calm below RestlessAt, Restless below BreakingAt, Breaking above; Broken during a break.
	RestlessAt = 40,
	BreakingAt = 75,
	-- [TUNE] Hunger removed per serving (a table eating one item). One stocked table (1 per 2 s) out-feeds level 1.
	ServingRelief = 8,

	-- Soft fail (user's call, open question #2): for BreakDuration seconds the dinos are in, every feeding table's
	-- stock is eaten and PileLoss of the cash pile is lost (never the wallet); then hunger restarts at AfterBreakHunger.
	BreakDuration = 10,
	PileLoss = 0.3,
	AfterBreakHunger = 30,

	-- Level 1 grace (GDD §5.4): no break until the first worker or GraceSeconds into the session, whichever is first.
	GraceLevel = 1,
	GraceSeconds = 180,

	-- Replicated on each plot Model: hunger as a whole number (sent only when it changes) and the fence state.
	HungerAttribute = "Hunger",
	StateAttribute = "FenceState",

	-- Client visuals. Fence tint per state (a Highlight on DinoFence), and how see-through that tint is.
	FenceColors = table.freeze({
		Calm = Color3.fromRGB(90, 210, 90),
		Restless = Color3.fromRGB(245, 200, 60),
		Breaking = Color3.fromRGB(235, 60, 50),
		Broken = Color3.fromRGB(235, 60, 50),
	}),
	FenceTint = table.freeze({ Calm = 0.85, Restless = 0.6, Breaking = 0.4, Broken = 1 }),
	-- Fed back to Calm: the tint flashes to this, and the fence pops (Spr) to CalmPopScale and back.
	CalmFlash = 0.3,
	CalmFlashTime = 0.6,
	CalmPopScale = 1.06,
	CalmPopDamping = 0.4,
	CalmPopFrequency = 3,
	-- Studs the fence logs jitter while Breaking.
	FenceShake = 0.25,
	-- Camps farther than this from your character get no fence or crowd effects.
	VisualRadius = 140,
	-- Camera shake on your own camp (CameraShaker.ShakeOnce: magnitude, roughness, fade in, fade out).
	StompInterval = 1.2,
	StompShake = table.freeze({ 0.8, 6, 0.05, 0.4 }),
	BreakShake = table.freeze({ 3, 10, 0.05, 1.2 }),
}

return table.freeze(ThreatConfig)
