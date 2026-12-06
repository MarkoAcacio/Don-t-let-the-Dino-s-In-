--!strict

local RunService = game:GetService("RunService")

local Shared = script.Parent
local CmdrConfig = require(Shared.Configs.CmdrConfig)

local function IsAdmin(userId: number): boolean
	return RunService:IsStudio() or table.find(CmdrConfig.AdminUserIds, userId) ~= nil
end

return IsAdmin
