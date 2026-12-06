--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Packages = ReplicatedStorage.Packages
local Replica = require(Packages.Replica) :: any
local Signal = require(Packages.Signal)
local Trove = require(Packages.Trove)

local ProfileStore = require(ServerScriptService.ServerPackages.ProfileStore) :: any

local Shared = ReplicatedStorage.Shared
local DataConfig = require(Shared.Configs.DataConfig)

local Loader = require(script.Loader)
local Template = require(script.Template)

local replicaToken = Replica.Token(DataConfig.ReplicaToken)

-- All player data goes through this module, on the server only. Clients read their copy through DataController.
local DataManager = {
	-- (player): their profile is loaded and Get/Set/Increment work.
	PlayerLoaded = Signal.new() :: Signal.Signal<Player>,
	-- (player, key, newValue)
	DataChanged = Signal.new() :: Signal.Signal<Player, string, any>,
	-- (player): fires on leave while their data is still writable, right before the final save.
	-- Handlers must not yield: writes made after a yield land after the session has ended and are refused.
	PlayerLeaving = Signal.new() :: Signal.Signal<Player>,

	_store = nil :: any,
	_profiles = {} :: { [Player]: any },
	_replicas = {} :: { [Player]: any },
	_stats = {} :: { [Player]: { [string]: IntValue } },
	_troves = {} :: { [Player]: Trove.Trove },
	_loading = {} :: { [Player]: boolean },
}

local function isInGame(player: Player): boolean
	return player.Parent == Players
end

-- Template tables are frozen and nested; a save needs its own unfrozen copy at every level.
local function deepCopy(value: any): any
	if typeof(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in value do
		copy[key] = deepCopy(inner)
	end
	return copy
end

local function isValidNumber(value: any): boolean
	return typeof(value) == "number" and value == value and math.abs(value) ~= math.huge
end

function DataManager:OnInit()
	ProfileStore.SetConstant("AUTO_SAVE_PERIOD", DataConfig.AutoSavePeriod)
	self._store = ProfileStore.New(DataConfig.StoreName, Template)

	for _, key in DataConfig.Leaderstats do
		assert(typeof(Template[key]) == "number", `DataManager: leaderstat "{key}" must be a number key in Template`)
	end
end

function DataManager:OnStart()
	Players.PlayerAdded:Connect(function(player)
		self:_OnPlayerAdded(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		self:_OnPlayerRemoving(player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(self._OnPlayerAdded, self, player)
	end
end

function DataManager:IsLoaded(player: Player): boolean
	return self._profiles[player] ~= nil and isInGame(player)
end

-- Yields until the player's data is loaded. False if they left (or failed to load) first.
function DataManager:WaitForLoaded(player: Player): boolean
	if self._profiles[player] then
		return isInGame(player)
	end
	if not isInGame(player) then
		return false
	end

	local thread = coroutine.running()
	local trove = Trove.new()
	local function finish()
		trove:Destroy()
		task.spawn(thread)
	end
	trove:Connect(self.PlayerLoaded, function(loaded: Player)
		if loaded == player then
			finish()
		end
	end)
	trove:Connect(player.AncestryChanged, function()
		if not isInGame(player) then
			finish()
		end
	end)
	coroutine.yield()
	return self:IsLoaded(player)
end

function DataManager:Get(player: Player, key: string): any
	local profile = self._profiles[player]
	return if profile then profile.Data[key] else nil
end

-- A shallow copy, so callers can't write to the profile without going through Set.
function DataManager:GetData(player: Player): { [string]: any }?
	local profile = self._profiles[player]
	return if profile then table.clone(profile.Data) else nil
end

-- Writes one top-level Template key. Refuses unknown keys, wrong types, and players not loaded or no longer in game.
function DataManager:Set(player: Player, key: string, value: any): boolean
	local replica = self._replicas[player]
	if not self:IsLoaded(player) or not replica then
		warn(`DataManager:Set({player.Name}, {key}) refused: data not loaded or player left`)
		return false
	end
	local default = Template[key]
	if default == nil then
		warn(`DataManager:Set refused: "{key}" is not in Template`)
		return false
	end
	if typeof(value) ~= typeof(default) or (typeof(value) == "number" and not isValidNumber(value)) then
		warn(`DataManager:Set refused: "{key}" expects {typeof(default)}, got {typeof(value)} ({tostring(value)})`)
		return false
	end

	-- The Replica's Data is the profile's Data table, so this saves and replicates in one write.
	replica:Set({ key }, value)
	local stat = self._stats[player] and self._stats[player][key]
	if stat then
		stat.Value = value
	end
	self.DataChanged:Fire(player, key, value)
	return true
end

-- Adds `amount` (negative to subtract) to a number key. Refuses if the result would drop below 0, so it doubles as
-- a spend check: `if DataManager:Increment(player, "Cash", -price) then ... end`.
function DataManager:Increment(player: Player, key: string, amount: number): boolean
	if not isValidNumber(amount) then
		warn(`DataManager:Increment refused: invalid amount {tostring(amount)} for "{key}"`)
		return false
	end
	local current = self:Get(player, key)
	if typeof(current) ~= "number" then
		warn(`DataManager:Increment refused: "{key}" is not a loaded number key for {player.Name}`)
		return false
	end
	local result = current + amount
	if result < 0 then
		return false
	end
	return self:Set(player, key, result)
end

-- Back to Template defaults, like a new player. Saved by the normal auto-save or on leave.
function DataManager:Wipe(player: Player): boolean
	if not self:IsLoaded(player) then
		return false
	end
	for key, default in Template :: { [string]: any } do
		-- Kept, or a receipt retried after the wipe would be granted twice.
		if key == "PurchaseIdCache" then
			continue
		end
		self:Set(player, key, deepCopy(default))
	end
	return true
end

function DataManager:_OnPlayerAdded(player: Player)
	if self._loading[player] or self._troves[player] then
		return
	end
	self._loading[player] = true
	local profile = Loader.Load(self._store, player)
	self._loading[player] = nil
	if not profile then
		return
	end

	local trove = Trove.new()
	self._troves[player] = trove
	self._profiles[player] = profile

	-- Fires on leave (after the final save) and when another server takes the session over.
	-- ProfileStore and Replica use their own signal type, which Trove:Connect rejects, so connect directly.
	trove:Add(profile.OnSessionEnd:Connect(function()
		self:_Unload(player)
		if isInGame(player) then
			player:Kick(DataConfig.SessionEndedKickMessage)
		end
	end))

	self:_CreateLeaderstats(player, profile, trove)

	local replica = Replica.New({
		Token = replicaToken,
		Tags = { Player = player },
		Data = profile.Data,
	})
	self._replicas[player] = replica
	trove:Add(function()
		replica:Destroy()
	end)
	-- Replica only accepts subscribers whose client has asked for data (DataController does on start).
	if Replica.ReadyPlayers[player] then
		replica:Subscribe(player)
	else
		trove:Add(Replica.NewReadyPlayer:Connect(function(ready: Player)
			if ready == player and replica:IsActive() then
				replica:Subscribe(player)
			end
		end))
	end

	self.PlayerLoaded:Fire(player)
end

function DataManager:_CreateLeaderstats(player: Player, profile: any, trove: Trove.Trove)
	local folder = trove:Add(Instance.new("Folder"))
	folder.Name = "leaderstats"
	local stats = {}
	for _, key in DataConfig.Leaderstats do
		local value = Instance.new("IntValue")
		value.Name = key
		value.Value = profile.Data[key]
		value.Parent = folder
		stats[key] = value
	end
	self._stats[player] = stats
	folder.Parent = player
end

function DataManager:_OnPlayerRemoving(player: Player)
	local profile = self._profiles[player]
	if profile then
		-- Signal:Fire runs handlers synchronously up to their first yield, so their writes make the final save.
		self.PlayerLeaving:Fire(player)
	end
	self:_Unload(player)
	if profile then
		-- Saves the final data and releases the session lock.
		profile:EndSession()
	end
end

function DataManager:_Unload(player: Player)
	self._profiles[player] = nil
	self._replicas[player] = nil
	self._stats[player] = nil
	local trove = self._troves[player]
	self._troves[player] = nil
	if trove then
		trove:Destroy()
	end
end

return DataManager
