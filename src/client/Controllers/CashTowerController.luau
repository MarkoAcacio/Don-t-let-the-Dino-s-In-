--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage.Packages
local Trove = require(Packages.Trove)

local Shared = ReplicatedStorage.Shared
local Pads = require(Shared.Pads)
local EconomyConfig = require(Shared.Configs.EconomyConfig)
local ZoneConfig = require(Shared.Configs.ZoneConfig)

local DataController = require(script.Parent.DataController)

local player = Players.LocalPlayer

-- Bills on every cash pile (from its Cash attribute) and a bill tower on your back (from your Cash).
local CashTowerController = {
	_pileTroves = {} :: { [Instance]: Trove.Trove },
	_towerTrove = Trove.new(),
}

local function billCount(cash: number, max: number): number
	return math.clamp(math.ceil(cash / EconomyConfig.BillValue), 0, max)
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

	local function render()
		bills:Clean()
		local count = billCount((pad:GetAttribute(EconomyConfig.PileAttribute) :: number?) or 0, EconomyConfig.PileMaxBills)
		local perStack = EconomyConfig.PileBillsPerStack
		local stacks = math.ceil(count / perStack)
		local spacing = EconomyConfig.BillSize.X * 1.4
		for index = 0, count - 1 do
			local stack = index // perStack
			local bill = bills:Add(newBill(true))
			bill.CFrame = pad.CFrame
				* CFrame.new(
					(stack - (stacks - 1) / 2) * spacing,
					pad.Size.Y / 2 + EconomyConfig.BillSize.Y * ((index % perStack) + 0.5),
					0
				)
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
	local count = billCount(DataController:Get("Cash") or 0, EconomyConfig.TowerMaxBills)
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
