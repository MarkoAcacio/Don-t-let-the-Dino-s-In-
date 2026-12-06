--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IsAdmin = require(ReplicatedStorage.Shared.IsAdmin)

local CmdrController = {}

function CmdrController:OnStart()
	if not IsAdmin(Players.LocalPlayer.UserId) then
		return
	end
	-- Requiring it builds the console; F2 (Cmdr's default) toggles it.
	require(ReplicatedStorage:WaitForChild("CmdrClient") :: ModuleScript)
end

return CmdrController
