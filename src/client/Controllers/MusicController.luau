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

-- Background music (SoundConfig.Playlist, crossfaded) and one-shot SFX, played locally from clones of the
-- Sound instances in SoundService.Music / SoundService.SFX. The server asks through the PlaySound bridge.
local MusicController = {
	_music = nil :: Sound?,
	_musicName = nil :: string?,
	_lastPlayed = {} :: { [string]: number },
	_musicGroup = nil :: SoundGroup?,
	_sfxGroup = nil :: SoundGroup?,
}

local function getTemplate(group: SoundGroup?, name: string): Sound?
	local template = group and group:FindFirstChild(name)
	return if template and template:IsA("Sound") then template else nil
end

function MusicController:OnInit() end

function MusicController:OnStart()
	self._musicGroup = SoundService:WaitForChild("Music") :: SoundGroup
	self._sfxGroup = SoundService:WaitForChild("SFX") :: SoundGroup
	for _, name in SoundConfig.Playlist do
		if not getTemplate(self._musicGroup, name) then
			warn(`MusicController: playlist track "{name}" is not a Sound in SoundService.Music`)
		end
	end
	for name in SoundConfig.Cooldowns do
		if not getTemplate(self._sfxGroup, name) then
			warn(`MusicController: SoundConfig.Cooldowns has "{name}", which is not a Sound in SoundService.SFX`)
		end
	end
	task.spawn(function()
		ContentProvider:PreloadAsync({ self._musicGroup :: Instance, self._sfxGroup :: Instance })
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

	local first = SoundConfig.Playlist[1]
	if first then
		self:PlayMusic(first)
	end
end

-- Plays a track from SoundService.Music; when it ends, the playlist continues after it.
function MusicController:PlayMusic(name: string)
	if name == self._musicName then
		return
	end
	local template = getTemplate(self._musicGroup, name)
	if not template then
		warn(`MusicController: no music "{name}" in SoundService.Music`)
		return
	end
	self:StopMusic()

	local sound = template:Clone()
	sound.Looped = false
	sound.Volume = 0
	sound.SoundGroup = self._musicGroup
	sound.Parent = SoundService
	sound.Ended:Once(function()
		if self._music ~= sound then
			return
		end
		local index = table.find(SoundConfig.Playlist, name) or 0
		local nextName = SoundConfig.Playlist[index % #SoundConfig.Playlist + 1] or name
		if nextName == name then
			-- Only one track to play: clear the name so PlayMusic doesn't treat it as already playing.
			self._musicName = nil
		end
		self:PlayMusic(nextName)
	end)
	sound:Play()
	TweenService:Create(sound, TweenInfo.new(SoundConfig.MusicFadeTime), { Volume = template.Volume }):Play()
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

-- Plays a Sound from SoundService.SFX. at: a world position or a part to play from; nil plays it flat.
-- speed: multiplies the Sound's PlaybackSpeed (pitch).
function MusicController:PlaySFX(name: string, at: (Vector3 | BasePart)?, speed: number?)
	local template = getTemplate(self._sfxGroup, name)
	if not template then
		warn(`MusicController: no SFX "{name}" in SoundService.SFX`)
		return
	end
	local cooldown = SoundConfig.Cooldowns[name]
	local now = os.clock()
	if cooldown and now - (self._lastPlayed[name] or -math.huge) < cooldown then
		return
	end
	self._lastPlayed[name] = now

	local sound = template:Clone()
	sound.SoundGroup = self._sfxGroup
	sound.PlaybackSpeed *= speed or 1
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
