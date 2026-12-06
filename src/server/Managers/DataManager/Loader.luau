--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local DataConfig = require(Shared.Configs.DataConfig)

local Loader = {}

local function isInGame(player: Player): boolean
	return player.Parent == Players
end

-- Starts the player's profile session. Returns nil if they left while it loaded, or if it failed (they are kicked).
function Loader.Load(store: any, player: Player): any?
	if not isInGame(player) then
		return nil
	end

	local ok, profile = pcall(store.StartSessionAsync, store, DataConfig.KeyPrefix .. player.UserId, {
		-- Stops retrying the session lock as soon as the player leaves.
		Cancel = function()
			return not isInGame(player)
		end,
	})
	if not ok then
		warn(`DataManager: loading {player.Name}'s data errored: {profile}`)
		profile = nil
	end
	if not profile then
		if isInGame(player) then
			player:Kick(DataConfig.LoadFailedKickMessage)
		end
		return nil
	end

	profile:AddUserId(player.UserId)
	profile:Reconcile()

	-- StartSessionAsync yields; the player may have left in the meantime.
	if not isInGame(player) then
		profile:EndSession()
		return nil
	end
	return profile
end

return Loader
