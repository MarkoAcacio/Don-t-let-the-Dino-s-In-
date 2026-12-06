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
	-- Fed back to Calm: the tint flashes to this.
	CalmFlash = 0.3,
	CalmFlashTime = 0.6,
	-- The fence leans toward the camp (pushed by the dinos): FenceLean degrees at MaxHunger, sprung (Spr), so it
	-- springs back past upright when fed. Per state, a wave runs along it: LeanWave = fraction of the lean (0..1, so
	-- it never leans out), LeanWaveSpeed = rad/s; LeanWaveLength = studs per wave.
	FenceLean = 14,
	LeanDamping = 0.35,
	LeanFrequency = 2,
	LeanWave = table.freeze({ Calm = 0.2, Restless = 0.5, Breaking = 1 }),
	LeanWaveSpeed = table.freeze({ Calm = 1.5, Restless = 4, Breaking = 9 }),
	LeanWaveLength = 18,
	-- Tint blink per state: how much more see-through it gets at the low point, and blinks per second.
	Blink = table.freeze({ Restless = 0.3, Breaking = 0.5 }),
	BlinkRate = table.freeze({ Restless = 1, Breaking = 3 }),
	-- Camps farther than this from your character get no fence or crowd effects.
	VisualRadius = 140,
	-- Camera shake on your own camp (CameraShaker.ShakeOnce: magnitude, roughness, fade in, fade out).
	StompInterval = 1.2,
	StompShake = table.freeze({ 0.8, 6, 0.05, 0.4 }),
	BreakShake = table.freeze({ 3, 10, 0.05, 1.2 }),
}

return table.freeze(ThreatConfig)
