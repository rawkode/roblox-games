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

	-- Optional sound asset ID hooks. Leave SoundId empty until you upload/pick
	-- approved Roblox audio assets in Studio (zero broken asset IDs by default).
	Sounds = {
		Feed = { SoundId = "", Volume = 0.55, Pitch = 1.0 },
		Brush = { SoundId = "", Volume = 0.45, Pitch = 1.0 },
		Water = { SoundId = "", Volume = 0.5, Pitch = 1.0 },
		Hooves = { SoundId = "", Volume = 0.5, Pitch = 1.0 },
		Pet = { SoundId = "", Volume = 0.45, Pitch = 1.05 },
		Jump = { SoundId = "", Volume = 0.55, Pitch = 1.0 },
		Hurdle = { SoundId = "", Volume = 0.6, Pitch = 1.05 },
		Coin = { SoundId = "", Volume = 0.5, Pitch = 1.1 },
		Whistle = { SoundId = "", Volume = 0.5, Pitch = 1.0 },
		Adopt = { SoundId = "", Volume = 0.65, Pitch = 1.0 },
		LevelUp = { SoundId = "", Volume = 0.65, Pitch = 1.05 },
		ButtonClick = { SoundId = "", Volume = 0.35, Pitch = 1.0 },
	} :: { [string]: SoundEntry },
}

function SoundConfig.SetSoundId(soundName: string, soundId: string)
	local entry = SoundConfig.Sounds[soundName]
	if entry then
		entry.SoundId = soundId
	end
end

function SoundConfig.Play(soundName: string, parent: Instance?)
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
		sound.PlaybackSpeed = entry.Pitch
		sound.Parent = parent or SoundService
		sound.Ended:Once(function()
			sound:Destroy()
		end)
		Debris:AddItem(sound, 6)
		sound:Play()
	end)
end

return SoundConfig
