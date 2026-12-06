--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage.Packages
local BridgeNet2 = require(Packages.BridgeNet2)

local Shared = ReplicatedStorage.Shared
local Bridges = require(Shared.Bridges)
local SoundConfig = require(Shared.Configs.SoundConfig)

type Target = Player | { Player } | any

-- Tells clients to play music or SFX (MusicController plays them). Pass a Player or BridgeNet2.AllPlayers().
local SoundManager = {}

function SoundManager:OnInit()
	self._bridge = BridgeNet2.ReferenceBridge(Bridges.PlaySound)
end

function SoundManager:OnStart() end

function SoundManager:PlayMusic(target: Target, name: string)
	if not SoundConfig.Music[name] then
		warn(`SoundManager: no music "{name}" in SoundConfig.Music`)
		return
	end
	self._bridge:Fire(target, { Kind = "Music", Name = name })
end

-- at: a world position or a part to play from; nil plays it flat (UI-style).
function SoundManager:PlaySFX(target: Target, name: string, at: (Vector3 | BasePart)?)
	if not SoundConfig.SFX[name] then
		warn(`SoundManager: no SFX "{name}" in SoundConfig.SFX`)
		return
	end
	self._bridge:Fire(target, { Kind = "SFX", Name = name, At = at })
end

return SoundManager
