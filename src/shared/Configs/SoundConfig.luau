--!strict

export type Sound = { Id: string, Volume: number }

-- Every sound by name: Music loops (one at a time, crossfaded), SFX play once.
-- Entry shape: Grill = { Id = "rbxassetid://123", Volume = 0.5 }.
local SoundConfig = {
	Music = {} :: { [string]: Sound },
	SFX = {} :: { [string]: Sound },
	-- Seconds to fade one track out and the next in.
	MusicFadeTime = 1,
	-- Studs at which a positioned SFX starts to fade, and where it goes silent.
	SFXRollOffMin = 10,
	SFXRollOffMax = 80,
}

return table.freeze(SoundConfig)
