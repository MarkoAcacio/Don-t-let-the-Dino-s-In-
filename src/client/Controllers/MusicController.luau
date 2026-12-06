--!strict

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Packages = ReplicatedStorage.Packages
local BridgeNet2 = require(Packages.BridgeNet2)

local Shared = ReplicatedStorage.Shared
local Bridges = require(Shared.Bridges)
local SoundConfig = require(Shared.Configs.SoundConfig)

-- Background music (one looping track, crossfaded) and one-shot SFX, played locally.
-- Other controllers call it directly; the server asks through the PlaySound bridge (SoundManager).
local MusicController = {
	_music = nil :: Sound?,
	_musicName = nil :: string?,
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
		end
	end
end

local function makeSound(config: SoundConfig.Sound): Sound
	local sound = Instance.new("Sound")
	sound.SoundId = config.Id
	sound.Volume = config.Volume
	return sound
end

function MusicController:OnInit()
	validateConfig()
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
	local sound = makeSound(config)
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
