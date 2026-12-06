return {
	Name = "wipedata",
	Description = "Resets a player in this server to new-player data.",
	Group = "Admin",
	Args = {
		{ Type = "player", Name = "Player", Description = "The player to wipe. Use . for yourself." },
	},
}
