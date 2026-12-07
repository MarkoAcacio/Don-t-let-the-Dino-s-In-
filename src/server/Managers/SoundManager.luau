--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Packages = ReplicatedStorage.Packages
local BridgeNet2 = require(Packages.BridgeNet2)

local Shared = ReplicatedStorage.Shared
local Bridges = require(Shared.Bridges)

type Target = Player | { Player } | any

local function hasSound(groupName: string, name: string): boolean
	local group = SoundService:FindFirstChild(groupName)
	local sound = group and group:FindFirstChild(name)
	return sound ~= nil and sound:IsA("Sound")
end

-- Tells clients to play a Sound from SoundService.Music / SoundService.SFX (MusicController plays it).
-- Pass a Player or BridgeNet2.AllPlayers().
local SoundManager = {}

function SoundManager:OnInit()
	self._bridge = BridgeNet2.ReferenceBridge(Bridges.PlaySound)
end

function SoundManager:OnStart() end

function SoundManager:PlayMusic(target: Target, name: string)
	if not hasSound("Music", name) then
		warn(`SoundManager: no music "{name}" in SoundService.Music`)
		return
	end
	self._bridge:Fire(target, { Kind = "Music", Name = name })
end

-- at: a world position or a part to play from; nil plays it flat (UI-style).
function SoundManager:PlaySFX(target: Target, name: string, at: (Vector3 | BasePart)?)
	if not hasSound("SFX", name) then
		warn(`SoundManager: no SFX "{name}" in SoundService.SFX`)
		return
	end
	self._bridge:Fire(target, { Kind = "SFX", Name = name, At = at })
end

return SoundManager
