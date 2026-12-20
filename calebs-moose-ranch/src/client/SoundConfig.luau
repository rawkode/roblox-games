--!strict

local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")

export type SoundEntry = {
	SoundId: string,
	Volume: number,
	Pitch: number,
}

local SoundConfig = {
	Enabled = true,

	-- Pre-wired with verified public Roblox Creator Store sound effects.
	-- Swap any SoundId to customize, or set Enabled = false to mute all SFX.
	Sounds = {
		-- Apple Chew 1 (SFX) by @ProSoundEffects
		Feed = { SoundId = "rbxassetid://9113138343", Volume = 0.55, Pitch = 0.95 },
		-- Brush Hair 4 (SFX) by @ProSoundEffects
		Brush = { SoundId = "rbxassetid://9113593812", Volume = 0.45, Pitch = 0.95 },
		-- Water_Plants_01 by @Roblox
		Water = { SoundId = "rbxassetid://103840356233584", Volume = 0.5, Pitch = 1.0 },
		-- Hoof steps / gallop by @NickySergal
		Hooves = { SoundId = "rbxassetid://108771044697744", Volume = 0.45, Pitch = 0.88 },
		-- Low-pitched friendly moose call/grunt
		Pet = { SoundId = "rbxassetid://609578817", Volume = 0.48, Pitch = 0.68 },
		-- Roblox_UI_Whoosh_03 by @Roblox
		Jump = { SoundId = "rbxassetid://15674975792", Volume = 0.5, Pitch = 0.95 },
		-- Roblox GUI - Notification High by @Roblox
		Hurdle = { SoundId = "rbxassetid://17208361335", Volume = 0.55, Pitch = 1.05 },
		-- CoinTransfer_01 by @Roblox
		Coin = { SoundId = "rbxassetid://127645268874265", Volume = 0.5, Pitch = 1.05 },
		-- Whistle Calling 4 (SFX) by @ProSoundEffects
		Whistle = { SoundId = "rbxassetid://9120675895", Volume = 0.5, Pitch = 0.95 },
		-- Magic Glows Soft Clusters Of Chiming Hits 1 (SFX) by @ProSoundEffects
		Adopt = { SoundId = "rbxassetid://9116394545", Volume = 0.6, Pitch = 1.0 },
		-- victory.wav by @Roblox
		LevelUp = { SoundId = "rbxassetid://12222253", Volume = 0.55, Pitch = 1.05 },
		-- Roblox_UI_Small_Click by @Roblox
		ButtonClick = { SoundId = "rbxassetid://15675032796", Volume = 0.35, Pitch = 1.0 },
		-- Small Splash Shallow Water Fountain Pool 1 (SFX) by @ProSoundEffects (low-pitched soggy squish!)
		Muck = { SoundId = "rbxassetid://9119293555", Volume = 0.65, Pitch = 0.65 },
	} :: { [string]: SoundEntry },
}

function SoundConfig.SetSoundId(soundName: string, soundId: string)
	local entry = SoundConfig.Sounds[soundName]
	if entry then
		entry.SoundId = soundId
	end
end

function SoundConfig.Play(soundName: string, parent: Instance?, pitchOverride: number?)
	if not SoundConfig.Enabled then
		return
	end

	local entry = SoundConfig.Sounds[soundName]
	if not entry or entry.SoundId == "" then
		return
	end

	pcall(function()
		local sound = Instance.new("Sound")
		sound.Name = "SFX_" .. soundName
		sound.SoundId = entry.SoundId
		sound.Volume = entry.Volume
		sound.PlaybackSpeed = if pitchOverride ~= nil then pitchOverride else entry.Pitch
		sound.Parent = parent or SoundService
		sound.Ended:Once(function()
			sound:Destroy()
		end)
		Debris:AddItem(sound, 6)
		sound:Play()
	end)
end

return SoundConfig
