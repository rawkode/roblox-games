--!strict

local FOLDER_NAME = "Remotes"

local REMOTE_NAMES = {
	-- Server -> Client
	"StateSync",
	"CareFX",
	"Notification",
	"OpenUI",
	"TrailCoinCollected",
	"SchoolCircuitState",

	-- Client -> Server
	"ClientReady",
	"ClaimStarter",
	"PerformCare",
	"AdoptHorse",
	"UnlockStall",
	"BuyTreat",
	"BuyTackItem",
	"UpdateHorseTack",
	"RenameHorse",
	"SetHorseLocation",
	"MountHorse",
	"DismountHorse",
	"WhistleHorse",
	"TeleportHome",
	"SetHorseAnimState",
	"HurdleCleared",
	"RequestProductPurchase",
	"SchoolCircuitAction",
	"ToggleLeadHorse",
	"ReturnHorseToStall",
}

export type RemoteMap = {
	StateSync: RemoteEvent,
	CareFX: RemoteEvent,
	Notification: RemoteEvent,
	OpenUI: RemoteEvent,
	TrailCoinCollected: RemoteEvent,
	SchoolCircuitState: RemoteEvent,

	ClientReady: RemoteEvent,
	ClaimStarter: RemoteEvent,
	PerformCare: RemoteEvent,
	AdoptHorse: RemoteEvent,
	UnlockStall: RemoteEvent,
	BuyTreat: RemoteEvent,
	BuyTackItem: RemoteEvent,
	UpdateHorseTack: RemoteEvent,
	RenameHorse: RemoteEvent,
	SetHorseLocation: RemoteEvent,
	MountHorse: RemoteEvent,
	DismountHorse: RemoteEvent,
	WhistleHorse: RemoteEvent,
	TeleportHome: RemoteEvent,
	SetHorseAnimState: RemoteEvent,
	HurdleCleared: RemoteEvent,
	RequestProductPurchase: RemoteEvent,
	SchoolCircuitAction: RemoteEvent,
	ToggleLeadHorse: RemoteEvent,
	ReturnHorseToStall: RemoteEvent,
}

local Remotes = {
	FOLDER_NAME = FOLDER_NAME,
	REMOTE_NAMES = REMOTE_NAMES,
}

function Remotes.InitServer(): RemoteMap
	local ReplicatedStorage = game:GetService("ReplicatedStorage")

	local existingFolder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	local folder: Folder
	if existingFolder and existingFolder:IsA("Folder") then
		folder = existingFolder
	else
		local newFolder = Instance.new("Folder")
		newFolder.Name = FOLDER_NAME
		newFolder.Parent = ReplicatedStorage
		folder = newFolder
	end

	local map: { [string]: RemoteEvent } = {}
	for _, remoteName in REMOTE_NAMES do
		local existing = folder:FindFirstChild(remoteName)
		if existing and existing:IsA("RemoteEvent") then
			map[remoteName] = existing
		else
			local remote = Instance.new("RemoteEvent")
			remote.Name = remoteName
			remote.Parent = folder
			map[remoteName] = remote
		end
	end

	return (map :: any) :: RemoteMap
end

function Remotes.WaitClient(): RemoteMap
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)

	local map: { [string]: RemoteEvent } = {}
	for _, remoteName in REMOTE_NAMES do
		map[remoteName] = folder:WaitForChild(remoteName) :: RemoteEvent
	end

	return (map :: any) :: RemoteMap
end

return Remotes
