--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local PlotConfig = require(Shared.Configs.PlotConfig)
local ThreatConfig = require(Shared.Configs.ThreatConfig)

local DataController = require(script.Parent.DataController)

local player = Players.LocalPlayer

-- HUD: the wallet, and your camp's hunger bar (coloured by fence state).
local HudController = {}

local function formatCash(amount: number): string
	local digits = tostring(math.floor(amount))
	local grouped = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return "$" .. grouped:gsub("^,", "")
end

function HudController:OnInit() end

function HudController:OnStart()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false

	local label = Instance.new("TextLabel")
	label.Name = "Cash"
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, 8)
	label.Size = UDim2.fromOffset(240, 48)
	label.BackgroundTransparency = 1
	-- The default TextLabel font at weight Black (user's call).
	label.FontFace = Font.new(label.FontFace.Family, Enum.FontWeight.Heavy)
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = formatCash(0)

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = label

	label.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")

	DataController:Observe("Cash", function(cash: number?)
		label.Text = formatCash(cash or 0)
	end)

	self:_CreateHungerBar(gui, label.FontFace)
end

function HudController:_CreateHungerBar(gui: ScreenGui, font: Font)
	local bar = Instance.new("Frame")
	bar.Name = "Hunger"
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 0, 60)
	bar.Size = UDim2.fromOffset(220, 16)
	bar.BackgroundColor3 = Color3.fromRGB(40, 30, 25)
	bar.BackgroundTransparency = 0.3
	local barCorner = Instance.new("UICorner")
	barCorner.CornerRadius = UDim.new(1, 0)
	barCorner.Parent = bar

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BorderSizePixel = 0
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = fill
	fill.Parent = bar

	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.FontFace = font
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Parent = text
	text.Parent = bar
	bar.Parent = gui

	local connections: { RBXScriptConnection } = {}
	local function watch()
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		local plots = Workspace:FindFirstChild(PlotConfig.PlotsFolderName)
		local plot = plots and plots:FindFirstChild(tostring(player:GetAttribute(PlotConfig.PlayerPlotAttribute)))
		bar.Visible = plot ~= nil
		if not plot then
			return
		end
		local function render()
			local hunger = (plot:GetAttribute(ThreatConfig.HungerAttribute) :: number?) or 0
			local state = (plot:GetAttribute(ThreatConfig.StateAttribute) :: string?) or "Calm"
			fill.Size = UDim2.fromScale(math.clamp(hunger / ThreatConfig.MaxHunger, 0, 1), 1)
			fill.BackgroundColor3 = ThreatConfig.FenceColors[state] or ThreatConfig.FenceColors.Calm
			text.Text = if state == "Broken" then "THE DINOS GOT IN!" else `Dinos: {state}`
		end
		table.insert(connections, plot:GetAttributeChangedSignal(ThreatConfig.HungerAttribute):Connect(render))
		table.insert(connections, plot:GetAttributeChangedSignal(ThreatConfig.StateAttribute):Connect(render))
		render()
	end
	-- Lives as long as the HUD (ResetOnSpawn off), so these connections are this controller's for the session.
	player:GetAttributeChangedSignal(PlotConfig.PlayerPlotAttribute):Connect(watch)
	watch()
end

return HudController
