--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage.Packages
local Signal = require(Packages.Signal)
local Trove = require(Packages.Trove)

local Shared = ReplicatedStorage.Shared
local Pads = require(Shared.Pads)
local EconomyConfig = require(Shared.Configs.EconomyConfig)
local PlotConfig = require(Shared.Configs.PlotConfig)
local ZoneConfig = require(Shared.Configs.ZoneConfig)

local DataController = require(script.Parent.DataController)

local player = Players.LocalPlayer

-- Bills on every cash pile (from its Cash attribute) and a bill tower on your back (from your Cash).
local CashTowerController = {
	-- Juice hook (sounds/VFX in M9). (amount): your cash pile was collected into your wallet.
	CashCollected = Signal.new() :: Signal.Signal<number>,

	_pileTroves = {} :: { [Instance]: Trove.Trove },
	_towerTrove = Trove.new(),
}

-- Log scale, so a first $5 already shows a few bills, each x10 adds the same number, and millions fit under the cap.
local function logBillCount(cash: number, perDecade: number, max: number): number
	if cash <= 0 then
		return 0
	end
	return math.min(math.ceil(perDecade * math.log10(cash + 1)), max)
end

local function towerBillCount(cash: number): number
	return logBillCount(cash, EconomyConfig.TowerBillsPerDecade, EconomyConfig.TowerMaxBills)
end

local function newBill(anchored: boolean): Part
	local bill = Instance.new("Part")
	bill.Size = EconomyConfig.BillSize
	bill.Color = EconomyConfig.BillColor
	bill.Material = Enum.Material.SmoothPlastic
	bill.Anchored = anchored
	bill.CanCollide = false
	bill.CanQuery = false
	bill.CanTouch = false
	bill.Massless = true
	return bill
end

function CashTowerController:OnInit() end

function CashTowerController:OnStart()
	CollectionService:GetInstanceAddedSignal(ZoneConfig.Tag):Connect(function(pad)
		self:_WatchPile(pad)
	end)
	CollectionService:GetInstanceRemovedSignal(ZoneConfig.Tag):Connect(function(pad)
		local trove = self._pileTroves[pad]
		if trove then
			trove:Destroy()
		end
		self._pileTroves[pad] = nil
	end)
	for _, pad in CollectionService:GetTagged(ZoneConfig.Tag) do
		self:_WatchPile(pad)
	end

	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart", 5)
		self:_RenderTower()
	end)
	DataController:Observe("Cash", function()
		self:_RenderTower()
	end)
end

function CashTowerController:_WatchPile(pad: Instance)
	if self._pileTroves[pad] or not pad:IsA("BasePart") or Pads.GetType(pad) ~= "CashPile" then
		return
	end
	local trove = Trove.new()
	self._pileTroves[pad] = trove
	local bills = trove:Extend()

	local lastCash = 0
	local shown = -1
	local function render()
		local cash = (pad:GetAttribute(EconomyConfig.PileAttribute) :: number?) or 0
		-- The server clears the pile when its owner collects it (or leaves, but then this client is gone).
		local plot = Pads.GetPlot(pad)
		local isOwn = plot ~= nil and plot.Name == tostring(player:GetAttribute(PlotConfig.PlayerPlotAttribute))
		if cash == 0 and lastCash > 0 and isOwn then
			self.CashCollected:Fire(lastCash)
		end
		lastCash = cash
		local count = logBillCount(cash, EconomyConfig.PileBillsPerDecade, EconomyConfig.PileMaxBills)
		-- Every serving changes the cash, but on a log scale rarely the bill count.
		if count == shown then
			return
		end
		shown = count
		bills:Clean()
		local perStack = EconomyConfig.PileBillsPerStack
		local stacks = math.ceil(count / perStack)
		local size = EconomyConfig.BillSize * EconomyConfig.PileBillScale
		local spacing = size.X * 1.4
		for index = 0, count - 1 do
			local stack = index // perStack
			local bill = bills:Add(newBill(true))
			bill.Size = size
			bill.CFrame = pad.CFrame
				* CFrame.new((stack - (stacks - 1) / 2) * spacing, pad.Size.Y / 2 + size.Y * ((index % perStack) + 0.5), 0)
			bill.Parent = pad
		end
	end
	trove:Connect(pad:GetAttributeChangedSignal(EconomyConfig.PileAttribute), render)
	render()
end

function CashTowerController:_RenderTower()
	self._towerTrove:Clean()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local count = towerBillCount(DataController:Get("Cash") or 0)
	for index = 0, count - 1 do
		local bill = self._towerTrove:Add(newBill(false))
		bill.CFrame = root.CFrame
			* CFrame.new(EconomyConfig.TowerOffset + Vector3.yAxis * EconomyConfig.BillSize.Y * (index + 0.5))
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = bill
		weld.Parent = bill
		bill.Parent = character
	end
end

return CashTowerController
