--!strict

-- The sounds themselves (id, volume, roll-off) are Sound instances in Studio: SoundService.Music (BGM) and
-- SoundService.SFX (one-shots), each a SoundGroup. Names here must match those instances.
local SoundConfig = {
	-- BGM plays in this order, then starts over. Instrumental only, no vocals (user's rule).
	Playlist = { "RelaxedScene", "HappyAndCarefree" },
	-- Minimum seconds between plays of an SFX; calls inside it are skipped.
	Cooldowns = {
		-- Fires every 0.12 s on the coop, so this keeps 8 pickups from stacking into noise.
		Pickup = 0.3,
		-- One item cooks every 0.4 s; the 1.4 s sizzle would overlap itself.
		Cook = 1.2,
		WrongItem = 0.5,
	} :: { [string]: number },
	-- Seconds to fade one track out and the next in.
	MusicFadeTime = 1,
}

return table.freeze(SoundConfig)
