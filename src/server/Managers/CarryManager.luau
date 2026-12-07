--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage.Packages
local BridgeNet2 = require(Packages.BridgeNet2)
local Trove = require(Packages.Trove)

local Shared = ReplicatedStorage.Shared
local Bridges = require(Shared.Bridges)
local Pads = require(Shared.Pads)
local Upgrades = require(Shared.Upgrades)
local CarryConfig = require(Shared.Configs.CarryConfig)
local LevelConfig = require(Shared.Configs.LevelConfig)
local MachineConfig = require(Shared.Configs.MachineConfig)

local DataManager
local ZoneManager

-- The client runs the stack (user's call). The server keeps a budget of what each player could really be carrying
-- and only credits deposits up to it, so a cheating client can save walking time but never make items.
type Budget = { Item: string?, Amount: number }

local CarryManager = {
	_budgets = {} :: { [Player]: Budget },
	-- Per player, per bridge, so a drop and the pickup right after it don't limit each other.
	_lastRequest = {} :: { [Player]: { [string]: number } },
	_troves = {} :: { [Player]: Trove.Trove },
}

local function getLevel(player: Player): number
	return DataManager:Get(player, "Level") or 1
end

local function getCapacity(player: Player): number
	return Upgrades.GetCapacity(DataManager:Get(player, "LevelState"), getLevel(player))
end

local function readRequest(content: any, capacity: number): (BasePart?, number?)
	if typeof(content) ~= "table" then
		return nil, nil
	end
	local pad, count = content.Pad, content.Count
	if typeof(pad) ~= "Instance" or not pad:IsA("BasePart") then
		return nil, nil
	end
	if typeof(count) ~= "number" or count ~= count or count < 1 then
		return nil, nil
	end
	return pad, math.min(math.floor(count), capacity)
end

function CarryManager:OnInit()
	DataManager = require(script.Parent.DataManager)
	ZoneManager = require(script.Parent.ZoneManager)
end

function CarryManager:OnStart()
	self:_Validate()

	Players.PlayerAdded:Connect(function(player)
		self:_OnPlayerAdded(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		local trove = self._troves[player]
		if trove then
			trove:Destroy()
		end
		self._troves[player] = nil
		self._budgets[player] = nil
		self._lastRequest[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		self:_OnPlayerAdded(player)
	end

	ZoneManager.Ticked:Connect(function(dt: number)
		self:_AccrueSources(dt)
	end)

	BridgeNet2.ReferenceBridge(Bridges.CarryDeposit):Connect(function(player: Player, content: any)
		self:_OnDeposit(player, content)
	end)
	BridgeNet2.ReferenceBridge(Bridges.CarryDrop):Connect(function(player: Player)
		-- Only ever empties the player's own budget, so it needs no payload checks.
		if self._budgets[player] and not self:_IsRateLimited(player, Bridges.CarryDrop) then
			self._budgets[player] = { Item = nil, Amount = 0 }
		end
	end)
	-- Must not yield: it runs inside BridgeNet2's receive loop.
	BridgeNet2.ReferenceBridge(Bridges.CarryPickup).OnServerInvoke = function(player: Player, content: any)
		return self:_OnPickup(player, content)
	end
end

function CarryManager:_OnPlayerAdded(player: Player)
	if self._troves[player] then
		return
	end
	local trove = Trove.new()
	self._troves[player] = trove
	self._budgets[player] = { Item = nil, Amount = 0 }
	-- The client's stack resets with the character, so the budget does too.
	trove:Connect(player.CharacterAdded, function()
		self._budgets[player] = { Item = nil, Amount = 0 }
	end)
end

function CarryManager:_IsRateLimited(player: Player, bridge: string): boolean
	local now = os.clock()
	local last = self._lastRequest[player] or {}
	self._lastRequest[player] = last
	if now - (last[bridge] or 0) < CarryConfig.RequestInterval then
		return true
	end
	last[bridge] = now
	return false
end

function CarryManager:_AccrueSources(dt: number)
	for player, budget in self._budgets do
		local pad = ZoneManager:GetCurrentPad(player)
		if not pad or Pads.GetType(pad) ~= "Source" then
			continue
		end
		local item = Pads.GetOutputItem(pad, getLevel(player))
		if not item or (budget.Item ~= nil and budget.Item ~= item) then
			continue
		end
		if budget.Item == nil then
			-- The client takes its first item the moment it steps on.
			budget.Item = item
			budget.Amount = 1 + CarryConfig.SourceSlack
		else
			budget.Amount += dt / CarryConfig.PickupInterval
		end
		budget.Amount = math.min(budget.Amount, getCapacity(player) + CarryConfig.SourceSlack)
	end
end

function CarryManager:_OnDeposit(player: Player, content: any)
	local budget = self._budgets[player]
	if not budget then
		return
	end
	-- A deposit means the client's stack is now empty, whatever we credit; reset before any early return so a
	-- refused deposit can't leave a budget the client no longer matches.
	self._budgets[player] = { Item = nil, Amount = 0 }
	local capacity = getCapacity(player)
	local pad, count = readRequest(content, capacity)
	local item = budget.Item
	if not pad or not count or self:_IsRateLimited(player, Bridges.CarryDeposit) then
		return
	end

	local amount = math.min(count, math.floor(budget.Amount), capacity)
	if not item or amount <= 0 or Pads.GetInputItem(pad, getLevel(player)) ~= item then
		return
	end
	-- Tables stop at their cap; the client flashes instead of depositing, so only a race lands here.
	local function room(): number
		if Pads.GetType(pad) ~= "Table" then
			return amount
		end
		local cap = Upgrades.GetTableCap(DataManager:Get(player, "LevelState"), getLevel(player))
		return math.clamp(cap - Pads.GetCount(pad), 0, amount)
	end
	if ZoneManager:IsOnPad(player, pad) then
		ZoneManager:AddCount(pad, room())
		return
	end
	-- The server sees the character a moment late; give it one more look before refusing. Not in the player's
	-- trove (it would collect a dead thread per deposit); everything it needs is re-checked after the wait.
	local character = player.Character
	task.delay(CarryConfig.DepositRecheckDelay, function()
		if player.Parent ~= Players or player.Character ~= character then
			return
		end
		if Pads.GetInputItem(pad, getLevel(player)) == item and ZoneManager:IsOnPad(player, pad) then
			ZoneManager:AddCount(pad, room())
		end
	end)
end

function CarryManager:_OnPickup(player: Player, content: any): number
	local capacity = getCapacity(player)
	local pad, count = readRequest(content, capacity)
	local budget = self._budgets[player]
	if not pad or not count or not budget or self:_IsRateLimited(player, Bridges.CarryPickup) then
		return 0
	end
	if Pads.GetType(pad) ~= "MachineOutput" or not ZoneManager:IsOnPad(player, pad) then
		return 0
	end
	local item = Pads.GetOutputItem(pad, getLevel(player))
	if not item then
		return 0
	end
	if budget.Item ~= item then
		-- The client only asks with an empty stack or the same item, so a different budget is stale.
		budget.Item = item
		budget.Amount = 0
	end
	local space = capacity - math.floor(budget.Amount)
	local taken = ZoneManager:TakeCount(pad, math.min(count, space))
	budget.Amount += taken
	return taken
end

function CarryManager:_Validate()
	local function checkItem(where: string, item: any)
		if not CarryConfig.Items[item] then
			warn(`CarryManager: {where} uses item "{tostring(item)}", not in CarryConfig.Items`)
		end
	end
	for level, data in LevelConfig.Levels do
		checkItem(`level {level} SourceItem`, data.SourceItem)
		checkItem(`level {level} Product`, data.Product)
		if typeof(data.ProductValue) ~= "number" or data.ProductValue <= 0 then
			warn(`CarryManager: level {level} has no positive ProductValue`)
		end
	end
	for id, machine in MachineConfig.Machines do
		checkItem(`machine "{id}" Input`, machine.Input)
		checkItem(`machine "{id}" Output`, machine.Output)
		if typeof(machine.CookTime) ~= "number" or machine.CookTime <= 0 then
			warn(`CarryManager: machine "{id}" has no positive CookTime`)
		end
	end
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	for id, item in CarryConfig.Items do
		local node: Instance? = assets
		for _, name in string.split(item.Asset, ".") do
			node = node and node:FindFirstChild(name)
		end
		if not node then
			warn(`CarryManager: item "{id}" asset ReplicatedStorage.Assets.{item.Asset} is missing`)
		end
	end
end

return CarryManager
