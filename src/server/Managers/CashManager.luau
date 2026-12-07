--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Pads = require(Shared.Pads)
local EconomyConfig = require(Shared.Configs.EconomyConfig)

local DataManager
local PlotManager
local ZoneManager

-- Each player's cash pile: filled by their tables, collected into Cash by walking the CashPile pad,
-- and added to the saved wallet on leave (user's call).
local CashManager = {
	_piles = {} :: { [Player]: number },
}

function CashManager:OnInit()
	DataManager = require(script.Parent.DataManager)
	PlotManager = require(script.Parent.PlotManager)
	ZoneManager = require(script.Parent.ZoneManager)
end

function CashManager:OnStart()
	if EconomyConfig.MaxCashMultiplier < 1 then
		warn("CashManager: EconomyConfig.MaxCashMultiplier must be at least 1")
	end

	ZoneManager.Ticked:Connect(function()
		for player, pile in self._piles do
			local pad = ZoneManager:GetCurrentPad(player)
			if pile > 0 and pad and Pads.GetType(pad) == "CashPile" then
				self:_Collect(player)
			end
		end
	end)
	-- Must not yield (see DataManager.PlayerLeaving); Increment doesn't.
	DataManager.PlayerLeaving:Connect(function(player: Player)
		self:_Collect(player)
		self._piles[player] = nil
	end)
	Players.PlayerRemoving:Connect(function(player)
		-- Deferred so DataManager's leave handler (and the pile -> wallet above) runs first, whatever the order.
		task.defer(function()
			self._piles[player] = nil
		end)
	end)
	PlotManager.PlotReleased:Connect(function(_player: Player, plot: Model)
		self:_ShowPile(plot, nil)
	end)
end

-- Product of every cash term (rebirth, chicks, boosts...), capped. No terms exist yet.
function CashManager:GetCashMultiplier(_player: Player): number
	local multiplier = 1
	return math.min(multiplier, EconomyConfig.MaxCashMultiplier)
end

function CashManager:AddToPile(player: Player, amount: number)
	if not DataManager:IsLoaded(player) or amount <= 0 then
		return
	end
	local pile = (self._piles[player] or 0) + amount
	self._piles[player] = pile
	local plot = PlotManager:GetPlot(player)
	if plot then
		self:_ShowPile(plot, pile)
	end
end

-- Removes a fraction of the player's pile (fence break); the wallet is never touched. Returns the amount lost.
function CashManager:TakeFromPile(player: Player, fraction: number): number
	local pile = self._piles[player]
	if not pile or pile <= 0 then
		return 0
	end
	local lost = math.floor(pile * math.clamp(fraction, 0, 1))
	local left = pile - lost
	self._piles[player] = left
	local plot = PlotManager:GetPlot(player)
	if plot then
		self:_ShowPile(plot, if left > 0 then left else nil)
	end
	return lost
end

-- Drops the pile without paying it (data wipe).
function CashManager:ClearPile(player: Player)
	self._piles[player] = 0
	local plot = PlotManager:GetPlot(player)
	if plot then
		self:_ShowPile(plot, nil)
	end
end

function CashManager:_Collect(player: Player)
	local amount = self._piles[player]
	if not amount or amount <= 0 then
		return
	end
	if not DataManager:Increment(player, "Cash", amount) then
		return
	end
	DataManager:Increment(player, "TotalCashEarned", amount)
	self._piles[player] = 0
	local plot = PlotManager:GetPlot(player)
	if plot then
		self:_ShowPile(plot, nil)
	end
end

function CashManager:_ShowPile(plot: Model, amount: number?)
	for _, pad in ZoneManager:GetPads(plot) do
		if Pads.GetType(pad) == "CashPile" then
			pad:SetAttribute(EconomyConfig.PileAttribute, amount)
		end
	end
end

return CashManager
