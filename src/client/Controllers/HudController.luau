--!strict

local Players = game:GetService("Players")

local DataController = require(script.Parent.DataController)

local player = Players.LocalPlayer

-- M2 HUD: just the wallet.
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
end

return HudController
