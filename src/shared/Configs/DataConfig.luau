--!strict

local DataConfig = {
	-- Changing StoreName starts every player on fresh data; only do it on purpose (see .claude/DataStore.md).
	StoreName = "PlayerData",
	KeyPrefix = "Player_",

	-- Seconds between ProfileStore auto-saves of each loaded profile.
	AutoSavePeriod = 300,

	-- Name of the Replica that mirrors a player's profile data to that player only.
	ReplicaToken = "PlayerData",

	-- Template keys shown on the player list, in display order. Must be number keys.
	Leaderstats = table.freeze({ "Cash" }) :: { string },

	LoadFailedKickMessage = "Your data could not be loaded. Please rejoin.",
	SessionEndedKickMessage = "Your data was opened on another server. Please rejoin.",
}

return table.freeze(DataConfig)
