--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage.Packages
local Signal = require(Packages.Signal)

local Shared = ReplicatedStorage.Shared
local Pads = require(Shared.Pads)
local Upgrades = require(Shared.Upgrades)
local LevelConfig = require(Shared.Configs.LevelConfig)
local ThreatConfig = require(Shared.Configs.ThreatConfig)

local CashManager
local CustomerManager
local DataManager
local PlotManager
local ZoneManager

type FenceState = "Calm" | "Restless" | "Breaking" | "Broken"

type Camp = {
	Owner: Player,
	Hunger: number,
	State: FenceState,
	BrokenUntil: number,
	SessionStart: number,
}

-- Each owned camp's hunger: rises every tick, falls with each serving. At max the fence breaks (soft fail).
local ThreatManager = {
	-- (plot, state): the fence state changed.
	StateChanged = Signal.new() :: Signal.Signal<Model, FenceState>,
	-- (plot, owner): the fence broke; tables were eaten and part of the pile was lost.
	FenceBroken = Signal.new() :: Signal.Signal<Model, Player>,

	_camps = {} :: { [Model]: Camp },
}

local function getLevel(player: Player)
	return LevelConfig.Levels[DataManager:Get(player, "Level")] or LevelConfig.Levels[1]
end

local function stateFor(hunger: number): FenceState
	if hunger >= ThreatConfig.BreakingAt then
		return "Breaking"
	elseif hunger >= ThreatConfig.RestlessAt then
		return "Restless"
	end
	return "Calm"
end

function ThreatManager:OnInit()
	CashManager = require(script.Parent.CashManager)
	CustomerManager = require(script.Parent.CustomerManager)
	DataManager = require(script.Parent.DataManager)
	PlotManager = require(script.Parent.PlotManager)
	ZoneManager = require(script.Parent.ZoneManager)
end

function ThreatManager:OnStart()
	self:_Validate()

	PlotManager.PlotClaimed:Connect(function(player: Player, plot: Model)
		self:_StartCamp(player, plot)
	end)
	PlotManager.PlotReleased:Connect(function(_player: Player, plot: Model)
		self._camps[plot] = nil
		plot:SetAttribute(ThreatConfig.HungerAttribute, nil)
		plot:SetAttribute(ThreatConfig.StateAttribute, nil)
	end)
	-- Claimed before this OnStart ran (CLAUDE.md boot-order rule).
	for _, player in Players:GetPlayers() do
		local plot = PlotManager:GetPlot(player)
		if plot and not self._camps[plot] then
			self:_StartCamp(player, plot)
		end
	end

	CustomerManager.Served:Connect(function(plot: Model)
		local camp = self._camps[plot]
		if camp and camp.State ~= "Broken" then
			camp.Hunger = math.max(0, camp.Hunger - ThreatConfig.ServingRelief)
			self:_Publish(plot, camp)
		end
	end)
	ZoneManager.Ticked:Connect(function(dt: number)
		for plot, camp in self._camps do
			self:_Tick(plot, camp, dt)
		end
	end)
end

function ThreatManager:GetState(plot: Model): FenceState?
	local camp = self._camps[plot]
	return camp and camp.State
end

function ThreatManager:_StartCamp(player: Player, plot: Model)
	local camp: Camp = {
		Owner = player,
		Hunger = 0,
		State = "Calm",
		BrokenUntil = 0,
		SessionStart = os.clock(),
	}
	self._camps[plot] = camp
	plot:SetAttribute(ThreatConfig.StateAttribute, camp.State)
	plot:SetAttribute(ThreatConfig.HungerAttribute, 0)
end

-- shortcut: "first session" isn't saved, so every session of a level-1 camp without workers gets the grace.
-- Track first-session time in data when tutorial/onboarding (M7) lands.
function ThreatManager:_InGrace(camp: Camp): boolean
	local owner = camp.Owner
	if (DataManager:Get(owner, "Level") or 1) ~= ThreatConfig.GraceLevel then
		return false
	end
	local workers = Upgrades.Count(DataManager:Get(owner, "LevelState"), ThreatConfig.GraceLevel, "Worker")
	return workers == 0 and os.clock() - camp.SessionStart < ThreatConfig.GraceSeconds
end

function ThreatManager:_Tick(plot: Model, camp: Camp, dt: number)
	if camp.State == "Broken" then
		if os.clock() >= camp.BrokenUntil then
			camp.Hunger = ThreatConfig.AfterBreakHunger
			self:_Publish(plot, camp)
		end
		return
	end
	-- No data yet: nothing to lose and no level to read, so the camp waits.
	if not DataManager:IsLoaded(camp.Owner) then
		return
	end

	camp.Hunger = math.min(ThreatConfig.MaxHunger, camp.Hunger + getLevel(camp.Owner).HungerPerSecond * dt)
	if camp.Hunger >= ThreatConfig.MaxHunger and not self:_InGrace(camp) then
		self:_Break(plot, camp)
		return
	end
	self:_Publish(plot, camp)
end

function ThreatManager:_Break(plot: Model, camp: Camp)
	for _, pad in ZoneManager:GetPads(plot) do
		if Pads.GetType(pad) == "Table" then
			ZoneManager:TakeCount(pad, Pads.GetCount(pad))
		end
	end
	CashManager:TakeFromPile(camp.Owner, ThreatConfig.PileLoss)
	camp.BrokenUntil = os.clock() + ThreatConfig.BreakDuration
	self:_SetState(plot, camp, "Broken")
	self.FenceBroken:Fire(plot, camp.Owner)
end

function ThreatManager:_Publish(plot: Model, camp: Camp)
	local whole = math.floor(camp.Hunger + 0.5)
	-- Whole numbers only, so the attribute replicates a few times a second, not every tick.
	if plot:GetAttribute(ThreatConfig.HungerAttribute) ~= whole then
		plot:SetAttribute(ThreatConfig.HungerAttribute, whole)
	end
	self:_SetState(plot, camp, stateFor(camp.Hunger))
end

function ThreatManager:_SetState(plot: Model, camp: Camp, state: FenceState)
	if camp.State == state then
		return
	end
	camp.State = state
	plot:SetAttribute(ThreatConfig.StateAttribute, state)
	self.StateChanged:Fire(plot, state)
end

function ThreatManager:_Validate()
	local c = ThreatConfig
	if not (0 < c.RestlessAt and c.RestlessAt < c.BreakingAt and c.BreakingAt < c.MaxHunger) then
		warn("ThreatManager: ThreatConfig needs 0 < RestlessAt < BreakingAt < MaxHunger")
	end
	if c.AfterBreakHunger < 0 or c.AfterBreakHunger >= c.BreakingAt then
		warn("ThreatManager: ThreatConfig.AfterBreakHunger must be below BreakingAt, or the fence re-breaks at once")
	end
	if c.PileLoss < 0 or c.PileLoss > 1 then
		warn("ThreatManager: ThreatConfig.PileLoss must be between 0 and 1")
	end
	for _, name in { "FenceLean", "FenceBulge", "JoltLean", "JoltBulge", "JoltSpeed" } do
		for state, value in (c :: any)[name] do
			if value < 0 then
				warn(`ThreatManager: ThreatConfig.{name}.{state} must not be negative, or the fence moves out into the dinos`)
			end
		end
	end
	for level, data in LevelConfig.Levels do
		if typeof(data.HungerPerSecond) ~= "number" or data.HungerPerSecond < 0 then
			warn(`ThreatManager: level {level} has no valid HungerPerSecond`)
		end
		if typeof(data.CrowdSize) ~= "number" or data.CrowdSize < 1 then
			warn(`ThreatManager: level {level} has no valid CrowdSize`)
		end
		local dinos = ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage.Assets:FindFirstChild("Dinosaurs")
		if not dinos or not dinos:FindFirstChild(data.Dino) then
			warn(`ThreatManager: level {level} dino ReplicatedStorage.Assets.Dinosaurs.{data.Dino} is missing`)
		end
	end
end

return ThreatManager
