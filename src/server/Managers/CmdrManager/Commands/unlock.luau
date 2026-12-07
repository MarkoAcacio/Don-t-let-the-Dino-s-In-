return {
	Name = "unlock",
	Description = "Marks unlock pads as bought for a player (an UnlockConfig entry id of their level, or all).",
	Group = "Admin",
	Args = {
		{ Type = "player", Name = "Player", Description = "The player. Use . for yourself." },
		{ Type = "string", Name = "Upgrade", Description = "An UnlockConfig entry id (e.g. Conveyor), or all." },
	},
}
