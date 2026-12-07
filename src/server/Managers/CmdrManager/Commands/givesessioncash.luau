return {
	Name = "givesessioncash",
	Description = "Adds cash to a player's cash pile (session cash, collected by walking the strip).",
	Group = "Admin",
	Args = {
		{ Type = "player", Name = "Player", Description = "The player. Use . for yourself." },
		{ Type = "positiveInteger", Name = "Amount", Description = "How much to put on the pile." },
	},
}
