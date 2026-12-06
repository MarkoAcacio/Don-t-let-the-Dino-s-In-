--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage.Packages
local Replica = require(Packages.Replica) :: any
local Signal = require(Packages.Signal)
local Trove = require(Packages.Trove)

local Shared = ReplicatedStorage.Shared
local DataConfig = require(Shared.Configs.DataConfig)

local player = Players.LocalPlayer

-- Read-only view of this player's saved data, mirrored from the server's DataManager. For UI and visuals only:
-- nothing here can change saved data, and the server ignores anything the client does to its copy.
local DataController = {
	Loaded = Signal.new(),
	-- (key, newValue)
	Changed = Signal.new() :: Signal.Signal<string, any>,

	_trove = Trove.new(),
	_replica = nil :: any,
}

function DataController:OnInit() end

function DataController:OnStart()
	self._trove:Add(Replica.OnNew(DataConfig.ReplicaToken, function(replica: any)
		if replica.Tags.Player ~= player then
			return
		end
		self._replica = replica
		replica:OnChange(function(_action: string, path: { any })
			local key = path[1]
			self.Changed:Fire(key, replica.Data[key])
		end)
		self.Loaded:Fire()
	end))
	-- The one place the client asks the server to start sending Replica data; must only be called once.
	Replica.RequestData()
end

function DataController:IsLoaded(): boolean
	return self._replica ~= nil and self._replica:IsActive()
end

-- Yields until the server has sent this player's data.
function DataController:WaitForLoaded()
	if not self:IsLoaded() then
		self.Loaded:Wait()
	end
end

function DataController:Get(key: string): any
	local replica = self._replica
	return if replica then replica.Data[key] else nil
end

-- A shallow copy of all data, so UI code can't edit the mirrored table by accident.
function DataController:GetData(): { [string]: any }?
	local replica = self._replica
	return if replica then table.clone(replica.Data) else nil
end

-- Calls fn(value) now (once loaded) and on every change to `key`; returns a connection to disconnect when the UI closes.
function DataController:Observe(key: string, fn: (any) -> ()): any
	local connection = self.Changed:Connect(function(changedKey: string, value: any)
		if changedKey == key then
			fn(value)
		end
	end)
	if self:IsLoaded() then
		task.spawn(fn, self:Get(key))
	else
		self.Loaded:Once(function()
			if connection.Connected then
				fn(self:Get(key))
			end
		end)
	end
	return connection
end

return DataController
