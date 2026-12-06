--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Packages = ReplicatedStorage.Packages
local Signal = require(Packages.Signal)
local Trove = require(Packages.Trove)

local Shared = ReplicatedStorage.Shared
local PlotConfig = require(Shared.Configs.PlotConfig)

type Plot = {
	Id: number,
	Model: Model,
	Spawn: BasePart?,
	OwnerLabel: TextLabel?,
	Owner: Player?,
	Trove: Trove.Trove,
}

local PlotManager = {
	PlotClaimed = Signal.new() :: Signal.Signal<Player, Model>,
	PlotReleased = Signal.new() :: Signal.Signal<Player, Model>,

	_plots = {} :: { Plot },
	_plotByPlayer = {} :: { [Player]: Plot },
	_playerTroves = {} :: { [Player]: Trove.Trove },
}

local function setOwnerText(plot: Plot, text: string)
	if plot.OwnerLabel then
		plot.OwnerLabel.Text = text
	end
end

function PlotManager:OnInit()
	local plots = Workspace:FindFirstChild(PlotConfig.PlotsFolderName)
	assert(plots, `PlotManager: Workspace.{PlotConfig.PlotsFolderName} is missing`)

	for _, plotModel in plots:GetChildren() do
		local id = tonumber(plotModel.Name)
		if not plotModel:IsA("Model") or not id then
			warn(`PlotManager: skipping {plotModel:GetFullName()}, plots must be Models named by number`)
			continue
		end

		local spawn = plotModel:FindFirstChild(PlotConfig.OwnerSpawnName)
		local label = plotModel:FindFirstChild(PlotConfig.OwnerLabelName, true)
		local plot: Plot = {
			Id = id,
			Model = plotModel,
			Spawn = if spawn and spawn:IsA("BasePart") then spawn else nil,
			OwnerLabel = if label and label:IsA("TextLabel") then label else nil,
			Owner = nil,
			Trove = Trove.new(),
		}
		if not plot.Spawn then
			warn(`PlotManager: plot {id} has no {PlotConfig.OwnerSpawnName} part`)
		end
		setOwnerText(plot, PlotConfig.VacantText)
		table.insert(self._plots, plot)
	end

	table.sort(self._plots, function(a, b)
		return a.Id < b.Id
	end)
	if #self._plots ~= PlotConfig.MaxPlots then
		warn(`PlotManager: found {#self._plots} plots, PlotConfig.MaxPlots is {PlotConfig.MaxPlots}`)
	end
end

function PlotManager:OnStart()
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

function PlotManager:GetPlot(player: Player): Model?
	local plot = self._plotByPlayer[player]
	return plot and plot.Model
end

function PlotManager:GetPlotId(player: Player): number?
	local plot = self._plotByPlayer[player]
	return plot and plot.Id
end

function PlotManager:GetOwner(model: Model): Player?
	for _, plot in self._plots do
		if plot.Model == model then
			return plot.Owner
		end
	end
	return nil
end

function PlotManager:IsOwner(player: Player, model: Model): boolean
	local plot = self._plotByPlayer[player]
	return plot ~= nil and plot.Model == model
end

function PlotManager:_OnPlayerAdded(player: Player)
	if self._playerTroves[player] then
		return
	end
	local trove = Trove.new()
	self._playerTroves[player] = trove

	if not self:_Claim(player) then
		warn(`PlotManager: no free plot for {player.Name}`)
		return
	end

	trove:Connect(player.CharacterAdded, function(character: Model)
		self:_SendToPlot(player, character)
	end)
	if player.Character then
		self:_SendToPlot(player, player.Character)
	end
end

function PlotManager:_OnPlayerRemoving(player: Player)
	self:_Release(player)

	local trove = self._playerTroves[player]
	if trove then
		trove:Destroy()
	end
	self._playerTroves[player] = nil
end

function PlotManager:_Claim(player: Player): Plot?
	for _, plot in self._plots do
		if plot.Owner then
			continue
		end

		plot.Owner = player
		plot.Model:SetAttribute(PlotConfig.OwnerAttribute, player.UserId)
		setOwnerText(plot, string.format(PlotConfig.OwnerTextFormat, player.DisplayName))
		plot.Trove:Add(function()
			plot.Owner = nil
			plot.Model:SetAttribute(PlotConfig.OwnerAttribute, nil)
			setOwnerText(plot, PlotConfig.VacantText)
		end)

		self._plotByPlayer[player] = plot
		player:SetAttribute(PlotConfig.PlayerPlotAttribute, plot.Id)
		self.PlotClaimed:Fire(player, plot.Model)
		return plot
	end
	return nil
end

function PlotManager:_Release(player: Player)
	local plot = self._plotByPlayer[player]
	if not plot then
		return
	end
	self._plotByPlayer[player] = nil

	plot.Trove:Clean()
	player:SetAttribute(PlotConfig.PlayerPlotAttribute, nil)
	self.PlotReleased:Fire(player, plot.Model)
end

function PlotManager:_SendToPlot(player: Player, character: Model)
	local plot = self._plotByPlayer[player]
	if not plot then
		return
	end

	local root = character:WaitForChild("HumanoidRootPart", 5)
	-- Re-check after the yield: the player may have left, respawned or lost the plot meanwhile.
	if not root or character.Parent == nil or player.Character ~= character then
		return
	end
	if self._plotByPlayer[player] ~= plot or not plot.Spawn then
		return
	end

	character:PivotTo(plot.Spawn.CFrame + Vector3.yAxis * PlotConfig.SpawnHeightOffset)
end

return PlotManager
