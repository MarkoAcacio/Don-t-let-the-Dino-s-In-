return {
	Name = "givecash",
	Description = "Adds Cash to a player in this server.",
	Group = "Admin",
	Args = {
		{ Type = "player", Name = "Player", Description = "The player to pay. Use . for yourself." },
		{ Type = "positiveInteger", Name = "Amount", Description = "How much Cash to give." },
	},
}
