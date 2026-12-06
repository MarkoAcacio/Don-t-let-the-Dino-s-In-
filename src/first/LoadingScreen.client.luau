--!strict

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

-- Tuning lives here, not in Configs: ReplicatedFirst runs before ReplicatedStorage.Shared has replicated.
local MIN_SHOW_TIME = 1.5
-- While the game loads the bar eases toward this, then fills the rest once loaded.
local LOADING_CAP = 0.85
local FILL_SPEED = 4
local FADE_TIME = 0.5
local BAR_SIZE = UDim2.fromOffset(320, 8)
local TEXT = "Loading Game..."

ReplicatedFirst:RemoveDefaultLoadingScreen()

local gui = Instance.new("ScreenGui")
gui.Name = "LoadingScreen"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 1000

local background = Instance.new("Frame")
background.Size = UDim2.fromScale(1, 1)
background.BackgroundColor3 = Color3.new(0, 0, 0)
background.BorderSizePixel = 0
background.Parent = gui

local label = Instance.new("TextLabel")
label.AnchorPoint = Vector2.new(0.5, 1)
label.Position = UDim2.new(0.5, 0, 0.5, -12)
label.Size = UDim2.fromOffset(400, 40)
label.BackgroundTransparency = 1
label.Font = Enum.Font.GothamBold
label.Text = TEXT
label.TextColor3 = Color3.new(1, 1, 1)
label.TextSize = 28
label.Parent = background

local track = Instance.new("Frame")
track.AnchorPoint = Vector2.new(0.5, 0)
track.Position = UDim2.new(0.5, 0, 0.5, 8)
track.Size = BAR_SIZE
track.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
track.BorderSizePixel = 0
track.Parent = background

local fill = Instance.new("Frame")
fill.Size = UDim2.fromScale(0, 1)
fill.BackgroundColor3 = Color3.new(1, 1, 1)
fill.BorderSizePixel = 0
fill.Parent = track

for _, frame in { track, fill } do
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = frame
end

gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local startedAt = os.clock()
local progress = 0
local connection = RunService.RenderStepped:Connect(function(deltaTime)
	local target = if game:IsLoaded() then 1 else LOADING_CAP
	progress += (target - progress) * math.min(deltaTime * FILL_SPEED, 1)
	fill.Size = UDim2.fromScale(progress, 1)
end)

if not game:IsLoaded() then
	game.Loaded:Wait()
end
local remaining = MIN_SHOW_TIME - (os.clock() - startedAt)
if remaining > 0 then
	task.wait(remaining)
end
-- Let the bar visibly reach the end before fading.
while progress < 0.99 do
	task.wait()
end
connection:Disconnect()
fill.Size = UDim2.fromScale(1, 1)

local info = TweenInfo.new(FADE_TIME)
for instance, goal in {
	[background] = { BackgroundTransparency = 1 },
	[label] = { TextTransparency = 1 },
	[track] = { BackgroundTransparency = 1 },
	[fill] = { BackgroundTransparency = 1 },
} :: { [Instance]: { [string]: any } } do
	TweenService:Create(instance, info, goal):Play()
end
task.wait(FADE_TIME)
gui:Destroy()
