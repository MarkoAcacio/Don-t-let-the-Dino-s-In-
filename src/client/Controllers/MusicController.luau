--!strict

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Packages = ReplicatedStorage.Packages
local BridgeNet2 = require(Packages.BridgeNet2)

local Shared = ReplicatedStorage.Shared
local Bridges = require(Shared.Bridges)
local Pads = require(Shared.Pads)
local PlotConfig = require(Shared.Configs.PlotConfig)
local SoundConfig = require(Shared.Configs.SoundConfig)

local CarryController = require(script.Parent.CarryController)
local CashTowerController = require(script.Parent.CashTowerController)
local FenceController = require(script.Parent.FenceController)
local MachineController = require(script.Parent.MachineController)

local player = Players.LocalPlayer

-- Background music (one looping track, crossfaded) and one-shot SFX, played locally.
-- Other controllers call it directly; the server asks through the PlaySound bridge (SoundManager).
local MusicController = {
	_music = nil :: Sound?,
	_musicName = nil :: string?,
	_lastPlayed = {} :: { [string]: number },
	_musicGroup = nil :: SoundGroup?,
	_sfxGroup = nil :: SoundGroup?,
}

local function validateConfig()
	for group, sounds in { Music = SoundConfig.Music, SFX = SoundConfig.SFX } do
		for name, sound in sounds do
			if typeof(sound.Id) ~= "string" or sound.Id == "" then
				warn(`MusicController: SoundConfig.{group}.{name} has no Id`)
			end
			if typeof(sound.Volume) ~= "number" then
				warn(`MusicController: SoundConfig.{group}.{name} has no Volume`)
			end
			if sound.Cooldown ~= nil and typeof(sound.Cooldown) ~= "number" then
				warn(`MusicController: SoundConfig.{group}.{name} Cooldown must be a number`)
			end
		end
	end
	if not SoundConfig.Music[SoundConfig.DefaultMusic] then
		warn(`MusicController: SoundConfig.DefaultMusic "{SoundConfig.DefaultMusic}" is not in SoundConfig.Music`)
	end
end

local function getGroup(name: string): SoundGroup
	local group = SoundService:FindFirstChild(name)
	if group and group:IsA("SoundGroup") then
		return group
	end
	local created = Instance.new("SoundGroup")
	created.Name = name
	created.Parent = SoundService
	return created
end

local function makeSound(config: SoundConfig.Sound): Sound
	local sound = Instance.new("Sound")
	sound.SoundId = config.Id
	sound.Volume = config.Volume
	return sound
end

function MusicController:OnInit()
	validateConfig()
	-- Separate groups so a settings menu can set music and SFX volume independently later.
	self._musicGroup = getGroup("Music")
	self._sfxGroup = getGroup("SFX")
end

function MusicController:OnStart()
	local preload = {}
	for _, sounds in { SoundConfig.Music, SoundConfig.SFX } do
		for _, config in sounds do
			table.insert(preload, makeSound(config))
		end
	end
	task.spawn(function()
		ContentProvider:PreloadAsync(preload)
		for _, sound in preload do
			sound:Destroy()
		end
	end)

	BridgeNet2.ReferenceBridge(Bridges.PlaySound):Connect(function(content: any)
		if typeof(content) ~= "table" or typeof(content.Name) ~= "string" then
			return
		end
		if content.Kind == "Music" then
			self:PlayMusic(content.Name)
		elseif content.Kind == "SFX" then
			self:PlaySFX(content.Name, content.At)
		end
	end)

	CarryController.ItemPickedUp:Connect(function()
		self:PlaySFX("Pickup")
	end)
	CarryController.ItemDeposited:Connect(function()
		self:PlaySFX("Deposit")
	end)
	CarryController.WrongItem:Connect(function()
		self:PlaySFX("WrongItem")
	end)
	MachineController.CookFinished:Connect(function(pad: BasePart)
		-- Fires for every streamed-in plot; a neighbour's cook would also use up the cooldown.
		local plot = Pads.GetPlot(pad)
		if plot and plot.Name == tostring(player:GetAttribute(PlotConfig.PlayerPlotAttribute)) then
			self:PlaySFX("Cook")
		end
	end)
	CashTowerController.CashCollected:Connect(function()
		self:PlaySFX("CashCollect")
	end)
	local fenceState: string? = nil
	FenceController.StateChanged:Connect(function(state: string)
		if state == "Breaking" then
			self:PlaySFX("FenceBreaking")
		elseif state == "Calm" and (fenceState == "Restless" or fenceState == "Breaking") then
			self:PlaySFX("FenceCalm")
		end
		fenceState = state
	end)

	self:PlayMusic(SoundConfig.DefaultMusic)
end

function MusicController:PlayMusic(name: string)
	if name == self._musicName then
		return
	end
	local config = SoundConfig.Music[name]
	if not config then
		warn(`MusicController: no music "{name}"`)
		return
	end
	self:StopMusic()

	local sound = makeSound(config)
	sound.Name = name
	sound.Looped = true
	sound.Volume = 0
	sound.SoundGroup = self._musicGroup
	sound.Parent = SoundService
	sound:Play()
	TweenService:Create(sound, TweenInfo.new(SoundConfig.MusicFadeTime), { Volume = config.Volume }):Play()
	self._music = sound
	self._musicName = name
end

function MusicController:StopMusic()
	local sound = self._music
	if not sound then
		return
	end
	self._music = nil
	self._musicName = nil
	local fade = TweenService:Create(sound, TweenInfo.new(SoundConfig.MusicFadeTime), { Volume = 0 })
	fade.Completed:Once(function()
		sound:Destroy()
	end)
	fade:Play()
end

-- at: a world position or a part to play from; nil plays it flat.
function MusicController:PlaySFX(name: string, at: (Vector3 | BasePart)?)
	local config = SoundConfig.SFX[name]
	if not config then
		warn(`MusicController: no SFX "{name}"`)
		return
	end
	local now = os.clock()
	if config.Cooldown and now - (self._lastPlayed[name] or -math.huge) < config.Cooldown then
		return
	end
	self._lastPlayed[name] = now

	local sound = makeSound(config)
	sound.SoundGroup = self._sfxGroup
	sound.RollOffMinDistance = SoundConfig.SFXRollOffMin
	sound.RollOffMaxDistance = SoundConfig.SFXRollOffMax
	-- PlayOnRemove lets the engine play and clean up the one-shot, so nothing waits on Ended.
	sound.PlayOnRemove = true

	if typeof(at) == "Vector3" then
		local attachment = Instance.new("Attachment")
		attachment.Parent = Workspace.Terrain
		attachment.WorldPosition = at
		sound.Parent = attachment
		attachment:Destroy()
	elseif typeof(at) == "Instance" and at:IsA("BasePart") and at:IsDescendantOf(Workspace) then
		sound.Parent = at
		sound:Destroy()
	else
		sound.Parent = SoundService
		sound:Destroy()
	end
end

return MusicController
