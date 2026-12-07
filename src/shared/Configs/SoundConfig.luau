--!strict

-- Cooldown: minimum seconds between plays of that sound; calls inside it are skipped.
export type Sound = { Id: string, Volume: number, Cooldown: number? }

-- Every sound by name: Music loops (one at a time, crossfaded), SFX play once.
-- All ids are free Creator Store audio, checked to load on 2026-12-07.
local SoundConfig = {
	Music = {
		Camp = { Id = "rbxassetid://1839578771", Volume = 0.3 }, -- APM "Charming View Ukulele", 64 s loop
	} :: { [string]: Sound },
	SFX = {
		-- Fires every 0.12 s on the coop, so the cooldown keeps 8 pickups from stacking into noise.
		Pickup = { Id = "rbxassetid://106984966606682", Volume = 0.35, Cooldown = 0.3 },
		Deposit = { Id = "rbxassetid://127438224839678", Volume = 0.5 },
		-- One item cooks every 0.4 s; the 1.4 s sizzle would overlap itself.
		Cook = { Id = "rbxassetid://9119165650", Volume = 0.35, Cooldown = 1.2 },
		CashCollect = { Id = "rbxassetid://1319346243", Volume = 0.6 },
		WrongItem = { Id = "rbxassetid://117724084168887", Volume = 0.5, Cooldown = 0.5 },
		FenceBreaking = { Id = "rbxassetid://86547343520576", Volume = 0.6 },
		FenceCalm = { Id = "rbxassetid://99465753537158", Volume = 0.5 },
	} :: { [string]: Sound },
	-- Played on join.
	DefaultMusic = "Camp",
	-- Seconds to fade one track out and the next in.
	MusicFadeTime = 1,
	-- Studs at which a positioned SFX starts to fade, and where it goes silent.
	SFXRollOffMin = 10,
	SFXRollOffMax = 80,
}

return table.freeze(SoundConfig)
