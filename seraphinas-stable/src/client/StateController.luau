--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

type PlayerData = Types.PlayerData
type HorseData = Types.HorseData
type RemoteMap = Remotes.RemoteMap

export type NotificationPayload = string | { Message: string, Kind: string? }
export type StateSyncPayload = {
	Data: PlayerData,
	PlotIndex: number?,
	MountedHorseId: string?,
	LedHorseId: string?,
	IsOwner: boolean?,
	DirtyStalls: { [any]: boolean }?,
}

type StateListener = (PlayerData?) -> ()
type NotificationListener = (NotificationPayload) -> ()
type OpenUIListener = (string) -> ()

local StateController = {}

local initialized = false
local remotesRef: RemoteMap? = nil
local readySent = false
local currentData: PlayerData? = nil
local currentPlotIndex: number? = nil
local currentMountedHorseId: string? = nil
local currentLedHorseId: string? = nil
local currentIsOwner = false
local currentDirtyStalls: { [number]: boolean } = {}
local selectedHorseId: string? = nil

local stateListeners: { StateListener } = {}
local notificationListeners: { NotificationListener } = {}
local openUIListeners: { OpenUIListener } = {}

local function addListener<T>(list: { T }, callback: T): () -> ()
	table.insert(list, callback)
	local disconnected = false
	return function()
		if disconnected then
			return
		end
		disconnected = true
		local idx = table.find(list, callback)
		if idx then
			table.remove(list, idx)
		end
	end
end

local function fireStateChanged()
	local snapshot = table.clone(stateListeners)
	for _, cb in snapshot do
		task.spawn(cb, currentData)
	end
end

local function fireNotification(payload: NotificationPayload)
	local snapshot = table.clone(notificationListeners)
	for _, cb in snapshot do
		task.spawn(cb, payload)
	end
end

local function fireOpenUI(panelName: string)
	local snapshot = table.clone(openUIListeners)
	for _, cb in snapshot do
		task.spawn(cb, panelName)
	end
end

local function hasHorseId(data: PlayerData?, horseId: string?): boolean
	if not data or not horseId then
		return false
	end
	for _, horse in data.Horses do
		if horse.Id == horseId then
			return true
		end
	end
	return false
end

local function reconcileSelectedHorse()
	if not currentData then
		selectedHorseId = nil
		return
	end

	if selectedHorseId and hasHorseId(currentData, selectedHorseId) then
		return
	end

	if currentMountedHorseId and hasHorseId(currentData, currentMountedHorseId) then
		selectedHorseId = currentMountedHorseId
		return
	end

	if currentData.ActiveHorseId and hasHorseId(currentData, currentData.ActiveHorseId) then
		selectedHorseId = currentData.ActiveHorseId
		return
	end

	if #currentData.Horses > 0 then
		selectedHorseId = currentData.Horses[1].Id
	else
		selectedHorseId = nil
	end
end

function StateController.Init(remotes: RemoteMap)
	remotesRef = remotes
	if initialized then
		return
	end
	initialized = true

	remotes.StateSync.OnClientEvent:Connect(function(payload: any)
		if typeof(payload) ~= "table" then
			return
		end

		local sync = payload :: StateSyncPayload
		if sync.Data ~= nil then
			currentData = sync.Data
		end
		currentPlotIndex = sync.PlotIndex
		currentMountedHorseId = sync.MountedHorseId
		currentLedHorseId = sync.LedHorseId
		if typeof(sync.IsOwner) == "boolean" then
			currentIsOwner = sync.IsOwner
		end
		if type(sync.DirtyStalls) == "table" then
			local normalized: { [number]: boolean } = {}
			for key, val in sync.DirtyStalls do
				local num = tonumber(key)
				if num and val == true then
					normalized[num] = true
				end
			end
			currentDirtyStalls = normalized
		end

		reconcileSelectedHorse()
		fireStateChanged()
	end)

	remotes.Notification.OnClientEvent:Connect(function(payload: any)
		if typeof(payload) == "string" then
			fireNotification(payload)
		elseif typeof(payload) == "table" and typeof(payload.Message) == "string" then
			fireNotification({
				Message = payload.Message,
				Kind = if typeof(payload.Kind) == "string" then payload.Kind else "info",
			})
		elseif payload ~= nil then
			fireNotification(tostring(payload))
		end
	end)

	remotes.OpenUI.OnClientEvent:Connect(function(payload: any)
		if typeof(payload) == "string" and payload ~= "" then
			fireOpenUI(payload)
		elseif typeof(payload) == "table" and typeof(payload.Panel) == "string" then
			fireOpenUI(payload.Panel)
		end
	end)
end

function StateController.NotifyReady()
	if readySent or not remotesRef then
		return
	end
	readySent = true

	local remotes = remotesRef
	remotes.ClientReady:FireServer()

	task.spawn(function()
		for _ = 1, 3 do
			task.wait(2.5)
			if currentData ~= nil then
				return
			end
			remotes.ClientReady:FireServer()
		end
	end)
end

function StateController.GetData(): PlayerData?
	return currentData
end

function StateController.GetPlotIndex(): number?
	return currentPlotIndex
end

function StateController.GetMountedHorseId(): string?
	return currentMountedHorseId
end

function StateController.GetLedHorseId(): string?
	return currentLedHorseId
end

function StateController.IsOwner(): boolean
	return currentIsOwner
end

function StateController.GetDirtyStalls(): { [number]: boolean }
	return table.clone(currentDirtyStalls)
end

function StateController.IsStallDirty(stallIndex: number): boolean
	return currentDirtyStalls[stallIndex] == true
end

function StateController.GetSelectedHorseId(): string?
	return selectedHorseId
end

function StateController.SetSelectedHorseId(horseId: string?)
	if horseId == selectedHorseId then
		return
	end
	if horseId ~= nil and currentData ~= nil and not hasHorseId(currentData, horseId) then
		return
	end
	selectedHorseId = horseId
	fireStateChanged()
end

function StateController.GetHorseById(horseId: string?): HorseData?
	if not currentData or not horseId then
		return nil
	end
	for _, horse in currentData.Horses do
		if horse.Id == horseId then
			return horse
		end
	end
	return nil
end

function StateController.GetActiveHorse(): HorseData?
	local horse = StateController.GetHorseById(selectedHorseId)
	if horse then
		return horse
	end
	if currentMountedHorseId then
		horse = StateController.GetHorseById(currentMountedHorseId)
		if horse then
			return horse
		end
	end
	if currentData and currentData.ActiveHorseId then
		horse = StateController.GetHorseById(currentData.ActiveHorseId)
		if horse then
			return horse
		end
	end
	if currentData and #currentData.Horses > 0 then
		return currentData.Horses[1]
	end
	return nil
end

function StateController.OnStateChanged(cb: StateListener): () -> ()
	return addListener(stateListeners, cb)
end

function StateController.OnNotification(cb: NotificationListener): () -> ()
	return addListener(notificationListeners, cb)
end

function StateController.OnOpenUI(cb: OpenUIListener): () -> ()
	return addListener(openUIListeners, cb)
end

return StateController
