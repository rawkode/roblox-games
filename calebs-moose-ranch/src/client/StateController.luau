--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

type PlayerData = Types.PlayerData
type MooseData = Types.MooseData
type RemoteMap = Remotes.RemoteMap

export type NotificationPayload = string | {
	Message: string,
	Kind: string?,
	Icon: string?,
}
export type StateSyncPayload = {
	Data: PlayerData,
	PlotIndex: number?,
	MountedMooseId: string?,
	LedMooseId: string?,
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
local currentMountedMooseId: string? = nil
local currentLedMooseId: string? = nil
local currentIsOwner = false
local currentDirtyStalls: { [number]: boolean } = {}
local selectedMooseId: string? = nil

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

local function hasMooseId(data: PlayerData?, mooseId: string?): boolean
	if not data or not mooseId then
		return false
	end
	for _, moose in data.Moose do
		if moose.Id == mooseId then
			return true
		end
	end
	return false
end

local function reconcileSelectedMoose()
	if not currentData then
		selectedMooseId = nil
		return
	end

	if selectedMooseId and hasMooseId(currentData, selectedMooseId) then
		return
	end

	if currentMountedMooseId and hasMooseId(currentData, currentMountedMooseId) then
		selectedMooseId = currentMountedMooseId
		return
	end

	if currentData.ActiveMooseId and hasMooseId(currentData, currentData.ActiveMooseId) then
		selectedMooseId = currentData.ActiveMooseId
		return
	end

	if #currentData.Moose > 0 then
		selectedMooseId = currentData.Moose[1].Id
	else
		selectedMooseId = nil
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
		currentMountedMooseId = sync.MountedMooseId
		currentLedMooseId = sync.LedMooseId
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

		reconcileSelectedMoose()
		fireStateChanged()
	end)

	remotes.Notification.OnClientEvent:Connect(function(payload: any)
		if typeof(payload) == "string" then
			fireNotification(payload)
		elseif typeof(payload) == "table" and typeof(payload.Message) == "string" then
			fireNotification({
				Message = payload.Message,
				Kind = if typeof(payload.Kind) == "string" then payload.Kind else "info",
				Icon = if typeof(payload.Icon) == "string" then payload.Icon else nil,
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

function StateController.GetMountedMooseId(): string?
	return currentMountedMooseId
end

function StateController.GetLedMooseId(): string?
	return currentLedMooseId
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

function StateController.GetSelectedMooseId(): string?
	return selectedMooseId
end

function StateController.SetSelectedMooseId(mooseId: string?)
	if mooseId == selectedMooseId then
		return
	end
	if mooseId ~= nil and currentData ~= nil and not hasMooseId(currentData, mooseId) then
		return
	end
	selectedMooseId = mooseId
	fireStateChanged()
end

function StateController.GetMooseById(mooseId: string?): MooseData?
	if not currentData or not mooseId then
		return nil
	end
	for _, moose in currentData.Moose do
		if moose.Id == mooseId then
			return moose
		end
	end
	return nil
end

function StateController.GetActiveMoose(): MooseData?
	local moose = StateController.GetMooseById(selectedMooseId)
	if moose then
		return moose
	end
	if currentMountedMooseId then
		moose = StateController.GetMooseById(currentMountedMooseId)
		if moose then
			return moose
		end
	end
	if currentData and currentData.ActiveMooseId then
		moose = StateController.GetMooseById(currentData.ActiveMooseId)
		if moose then
			return moose
		end
	end
	if currentData and #currentData.Moose > 0 then
		return currentData.Moose[1]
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
