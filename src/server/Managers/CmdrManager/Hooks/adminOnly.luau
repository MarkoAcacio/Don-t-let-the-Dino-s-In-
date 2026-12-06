--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IsAdmin = require(ReplicatedStorage.Shared.IsAdmin)

-- Cmdr replicates this module, so it runs on both realms; the server's copy is the one that protects commands.
return function(registry: any)
	registry:RegisterHook("BeforeRun", function(context: any): string?
		if IsAdmin(context.Executor.UserId) then
			return nil
		end
		return "You don't have permission to run this command."
	end)
end
