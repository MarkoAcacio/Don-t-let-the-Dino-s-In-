--!strict

local ServerScriptService = game:GetService("ServerScriptService")

local Cmdr = require(ServerScriptService.ServerPackages.Cmdr) :: any

local CmdrManager = {}

function CmdrManager:OnInit()
	local registry = Cmdr.Registry
	-- Live servers refuse every command until a BeforeRun hook exists.
	-- Once a custom arg type exists, add registry:RegisterTypesIn(script.Types) before the commands.
	registry:RegisterHooksIn(script.Hooks)
	registry:RegisterCommandsIn(script.Commands)
	registry:RegisterDefaultCommands({ "Help" })
end

return CmdrManager
