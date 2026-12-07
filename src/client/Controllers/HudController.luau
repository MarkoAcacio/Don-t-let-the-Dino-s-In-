--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local HudConfig = require(Shared.Configs.HudConfig)

local DataController = require(script.Parent.DataController)

local player = Players.LocalPlayer

-- HUD: the wallet, bottom-left (above the thumbstick on touch). The fence is the only hunger indicator (user's call).
local HudController = {}

function HudController.FormatCash(amount: number): string
	local digits = tostring(math.floor(amount))
	local grouped = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return "$" .. grouped:gsub("^,", "")
end
local formatCash = HudController.FormatCash

function HudController:OnInit() end

function HudController:OnStart()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false

	local label = Instance.new("TextLabel")
	label.Name = "Cash"
	label.AnchorPoint = Vector2.new(0, 1)
	label.Size = UDim2.fromOffset(HudConfig.CashSize.X, HudConfig.CashSize.Y)
	label.BackgroundTransparency = 1
	-- The default TextLabel font at weight Black (user's call).
	label.FontFace = Font.new(label.FontFace.Family, Enum.FontWeight.Heavy)
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = formatCash(0)

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = label

	label.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")

	local function place()
		local viewport = Workspace.CurrentCamera.ViewportSize
		local lift = 0
		if UserInputService.TouchEnabled then
			local small = math.min(viewport.X, viewport.Y) <= HudConfig.SmallScreen
			lift = if small then HudConfig.TouchLiftSmall else HudConfig.TouchLiftLarge
		end
		label.Position = UDim2.new(0, HudConfig.Margin, 1, -HudConfig.Margin - lift)
	end
	-- Lives as long as the HUD (ResetOnSpawn off), so these connections are this controller's for the session.
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(place)
	place()

	DataController:Observe("Cash", function(cash: number?)
		label.Text = formatCash(cash or 0)
	end)
end

return HudController
